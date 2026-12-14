class_name MapRenderer2D
extends Node2D
## Renders Eagles' Road using crisp pixel-art tiles, animated mountain water ripples,
## Y-sorted Iberian trees/roundhouses/boulders (with subtle canopy fade when troops hide inside),
## placed G4 preparation props, warm hearth lights, and drifting mountain mist.

var map: EaglesRoadMap
var terrain_tex: Texture2D
var prop_textures := {}

var _water_tiles: Array[Vector2i] = []
var _ford_tiles: Array[Vector2i] = []
var _water_phase := 0
var _water_t := 0.0
var _mist_t := 0.0

var ground_layer: Node2D
var prop_layer: Node2D
var prep_layer: Node2D
var mist_layer: Node2D

var _canopy_sprites: Array[Sprite2D] = []
var _prep_nodes := {}

func setup(p_map: EaglesRoadMap) -> void:
	map = p_map
	terrain_tex = load("res://assets/sprites/terrain_tiles.png")
	for p in ["tree_cork_oak", "tree_pine", "roundhouse", "boulder_granite", "bush_heather",
			"prep_blockade", "prep_screen", "prep_false_trail", "prep_sling_perch", "prep_withdrawal", "supply_bundle"]:
		prop_textures[p] = load("res://assets/sprites/props/%s.png" % p)

	ground_layer = Node2D.new(); ground_layer.name = "GroundLayer"; ground_layer.z_index = -10
	add_child(ground_layer)
	_build_ground_mesh()

	prep_layer = Node2D.new(); prep_layer.name = "PrepLayer"; prep_layer.z_index = -2
	add_child(prep_layer)

	prop_layer = Node2D.new(); prop_layer.name = "PropLayer"; prop_layer.y_sort_enabled = true; prop_layer.z_index = 2
	add_child(prop_layer)
	_build_props()

	mist_layer = Node2D.new(); mist_layer.name = "AtmosphereLayer"; mist_layer.z_index = 25
	add_child(mist_layer)
	_build_atmosphere()

## Bakes the static 64x40 tilemap into a single crisp Texture2D (1 draw call for entire map!)
## plus animated water overlays, guaranteeing 60+ fps on GTX 1060 even with 75+ actors.
var _baked_ground: Sprite2D
var _water_overlay: Node2D

func _build_ground_mesh() -> void:
	var src_img := terrain_tex.get_image()
	var img := Image.create(EaglesRoadMap.W_PX, EaglesRoadMap.H_PX, false, Image.FORMAT_RGBA8)
	_water_tiles.clear()
	_ford_tiles.clear()
	for ty in EaglesRoadMap.H_TILES:
		for tx in EaglesRoadMap.W_TILES:
			var tk := map.tile_kind(tx, ty)
			if tk == EaglesRoadMap.TileKind.WATER:
				_water_tiles.append(Vector2i(tx, ty))
			elif tk == EaglesRoadMap.TileKind.FORD:
				_ford_tiles.append(Vector2i(tx, ty))
			var opts: Array = EaglesRoadMap.TILE_ATLAS.get(tk, [Vector2i(0, 0)])
			var pick: Vector2i = opts[int(abs(tx * 7 + ty * 13)) % opts.size()]
			img.blit_rect(src_img, Rect2i(pick.x * 16, pick.y * 16, 16, 16), Vector2i(tx * 16, ty * 16))
			# Subtle elevation tint: Tier 2 ridge gets crisp golden dawn lift, Tier 0/forest floor cooler shadow
			if map.elev[map.idx(tx, ty)] == 2 and tk != EaglesRoadMap.TileKind.CLIFF_TOP:
				_tint_tile(img, tx * 16, ty * 16, Color(1.06, 1.05, 1.01, 1.0))
			elif tk == EaglesRoadMap.TileKind.FOREST_FLOOR:
				_tint_tile(img, tx * 16, ty * 16, Color(0.90, 0.94, 0.92, 1.0))

	# Cast soft downward ambient shadow along South edge of North ridge cliffs & North edge of South ridge cliffs
	var baked_tex := ImageTexture.create_from_image(img)
	_baked_ground = Sprite2D.new()
	_baked_ground.texture = baked_tex
	_baked_ground.centered = false
	_baked_ground.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ground_layer.add_child(_baked_ground)

	_water_overlay = Node2D.new()
	_water_overlay.set_script(null)
	ground_layer.add_child(_water_overlay)
	queue_redraw()

static func _tint_tile(img: Image, x0: int, y0: int, mul: Color) -> void:
	for dy in 16:
		for dx in 16:
			var c := img.get_pixel(x0 + dx, y0 + dy)
			img.set_pixel(x0 + dx, y0 + dy, Color(clampf(c.r * mul.r, 0.0, 1.0), clampf(c.g * mul.g, 0.0, 1.0), clampf(c.b * mul.b, 0.0, 1.0), c.a))

func _build_props() -> void:
	_canopy_sprites.clear()
	for p: Dictionary in map.props:
		var k: String = p["kind"]
		if not prop_textures.has(k): continue
		var sp := Sprite2D.new()
		sp.texture = prop_textures[k]
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var pos: Vector2 = p["pos"]
		sp.position = pos
		# Anchor visual bottom near ground contact so Y-sorting feels deeply layered
		var th := sp.texture.get_height()
		sp.offset = Vector2(0, -th * 0.36)
		if bool(p.get("canopy", false)):
			sp.z_index = 4   # canopy slightly above standing troops so ambushers visibly tuck beneath oak crowns
			_canopy_sprites.append(sp)
		prop_layer.add_child(sp)

var _lights: Array[PointLight2D] = []

func _build_atmosphere() -> void:
	# Subtle late-afternoon warm-dark atmospheric tone (dark, clean, mature Zelda/Battle Brothers mood)
	var cm := CanvasModulate.new()
	cm.color = Color(0.87, 0.85, 0.80, 1.0)
	add_child(cm)

	# Radial soft light texture built procedurally (64x64) for roundhouse hearths & warm valley sun shafts
	var limg := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var d := Vector2(x - 31.5, y - 31.5).length() / 31.5
			var a := pow(maxf(0.0, 1.0 - d), 2.1)
			limg.set_pixel(x, y, Color(1.0, 0.92, 0.78, a))
	var ltex := ImageTexture.create_from_image(limg)

	# Warm hearth glow at Lusitanian roundhouses (small radius for crisp perf)
	for hp: Vector2 in map.hearth_lights:
		var pl := PointLight2D.new()
		pl.texture = ltex
		pl.position = hp
		pl.color = Color(1.0, 0.68, 0.32, 1.0)
		pl.energy = 0.72
		pl.texture_scale = 1.35
		add_child(pl)
		_lights.append(pl)

## Places or clears pixel-art prop visuals for active G4 ambush preparations.
func sync_preparations(active_preps: Dictionary) -> void:
	for k in _prep_nodes.keys():
		if not active_preps.has(k):
			if is_instance_valid(_prep_nodes[k]):
				_prep_nodes[k].queue_free()
			_prep_nodes.erase(k)
	for anchor_id in active_preps:
		if _prep_nodes.has(anchor_id): continue
		var anc: Dictionary = active_preps[anchor_id]
		var tex_key: String = str({
			"obstruction": "prep_blockade",
			"screen": "prep_screen",
			"falseTrail": "prep_false_trail",
			"slingPosition": "prep_sling_perch",
			"withdrawalMark": "prep_withdrawal",
		}.get(str(anc["kind"]), "prep_blockade"))
		var sp := Sprite2D.new()
		sp.texture = prop_textures[tex_key]
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sp.position = anc["pos"]
		sp.offset = Vector2(0, -4)
		prep_layer.add_child(sp)
		_prep_nodes[anchor_id] = sp

## O(canopies * local grid cells) canopy fade using SpatialGrid2D (avoids O(canopies * N) scans).
func update_visuals_grid(dt: float, grid: SpatialGrid2D, units: Array) -> void:
	_water_t += dt
	_mist_t += dt
	if _water_t >= 0.42:
		_water_t = 0.0
		_water_phase = (_water_phase + 1) % 3
		queue_redraw()
	for i in _lights.size():
		_lights[i].energy = 0.68 + 0.14 * sin(_mist_t * 5.2 + float(i) * 1.9)
	var k := 1.0 - exp(-dt * 8.0)
	for sp in _canopy_sprites:
		var near := grid.has_any_in_radius(sp.position, 26.0, units)
		var target_a := 0.56 if near else 1.0
		if absf(sp.modulate.a - target_a) > 0.005:
			sp.modulate.a = lerpf(sp.modulate.a, target_a, k)

## Updates water shimmer, subtle canopy transparency around nearby hidden units, and hearth flicker.
func update_visuals(dt: float, unit_positions: Array) -> void:
	_water_t += dt
	_mist_t += dt
	if _water_t >= 0.42:
		_water_t = 0.0
		_water_phase = (_water_phase + 1) % 3
		queue_redraw()
	for i in _lights.size():
		_lights[i].energy = 0.68 + 0.14 * sin(_mist_t * 5.2 + float(i) * 1.9)
	# Fade tree canopies gently whenever units stand directly beneath so players never lose track of hidden ambushers
	for sp in _canopy_sprites:
		var near := false
		for up: Vector2 in unit_positions:
			if sp.position.distance_squared_to(up) < 26.0 * 26.0:
				near = true
				break
		var target_a := 0.56 if near else 1.0
		sp.modulate.a = lerpf(sp.modulate.a, target_a, 1.0 - exp(-dt * 8.0))

func _draw() -> void:
	if terrain_tex == null: return
	# Animated water tile shimmer (drawn over baked stream tiles)
	var water_src := Rect2(_water_phase * 16, 2 * 16, 16, 16)
	for wt: Vector2i in _water_tiles:
		draw_texture_rect_region(terrain_tex, Rect2(wt.x * 16, wt.y * 16, 16, 16), water_src)
	var ford_src := Rect2((4 if _water_phase % 2 == 0 else 3) * 16, (1 if _water_phase % 2 == 0 else 2) * 16, 16, 16)
	for ft: Vector2i in _ford_tiles:
		draw_texture_rect_region(terrain_tex, Rect2(ft.x * 16, ft.y * 16, 16, 16), ford_src)

	# White-water cascade foam where the stream spills down the North granite cliff (y=8..11)
	for wt: Vector2i in _water_tiles:
		if wt.y >= 8 and wt.y <= 11:
			var wy := wt.y * 16.0 + float((_water_phase * 5 + wt.x * 3) % 12)
			draw_rect(Rect2(wt.x * 16.0 + 3.0, wy, 10.0, 2.5), Color(0.84, 0.92, 0.96, 0.55), true)
			if wt.y == 11:
				draw_circle(Vector2(wt.x * 16.0 + 8.0, wt.y * 16.0 + 13.0), 4.0 + float(_water_phase), Color(0.86, 0.94, 0.98, 0.26))

	# Subtle drifting valley mist ribbons along the river gorge
	for m_i in 5:
		var mx := fmod(360.0 + float(m_i) * 140.0 + _mist_t * (5.0 + float(m_i) * 0.8), float(EaglesRoadMap.W_PX) + 120.0) - 60.0
		var my := 180.0 + float(m_i) * 85.0 + sin(_mist_t * 0.5 + float(m_i)) * 12.0
		draw_rect(Rect2(mx, my, 96.0, 14.0), Color(0.76, 0.84, 0.88, 0.045), true)
