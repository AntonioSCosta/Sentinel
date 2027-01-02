class_name MapRenderer2D
extends Node2D
## Draws Eagles' Road with the "O Vau" art pack. Every drawn obstacle is read from the simulation's own tile data
## (EaglesRoadMap): the river is the water mask, the cliff walls are the CLIFF_FACE bands, the huts are the blocked
## 3x3 footprints, the ford and the bridge are the FORD and BRIDGE tiles. Nothing here decides where a soldier can walk.
##
## Layers (bottom to top): ground (-10) · preparation props (-2) · depth (0, y-sorted: props AND the soldiers, added by
## BattleRenderer2D) · weather (20).

const SHADOW := preload("res://assets/vau/shadow.png")
const LIGHT := preload("res://assets/vau/light.png")
const GRADE := preload("res://assets/vau/grade.gdshader")
const Ruins = preload("res://scripts/world/oxthraca_ruin_art.gd")
const AtmosphereFx := preload("res://scripts/world/atmosphere_fx.gd")

const TILE := EaglesRoadMap.TILE
const MARGIN := 176.0
const GroundArt = preload("res://scripts/world/valley_ground.gd")
const Profile = preload("res://scripts/world/landscape_profile.gd")
@export var profile:Profile = preload("res://assets/vau/valley.tres")
var landscape: GroundArt

const TREE_KINDS := {"tree_cork_oak": ["oak", "holm", "copper"], "tree_pine": ["pine", "fir", "pine"]}

## Preparation markers composed from the same pack: [texture, offset, scale]
const PREP_PIECES := {
	"obstruction": [["logs", Vector2(-11, 3), 0.9], ["logs", Vector2(10, 4), 0.9], ["fence", Vector2(-19, -1), 1.0],
		["fence", Vector2(0, -3), 1.0], ["fence", Vector2(19, -1), 1.0]],
	"screen": [["scrub", Vector2(-15, 3), 0.9], ["heather", Vector2(0, -1), 0.9], ["scrub", Vector2(15, 2), 0.9],
		["scrub", Vector2(1, 9), 0.7]],
	"falseTrail": [["basket", Vector2(-7, 2), 1.0], ["jar", Vector2(7, 3), 1.0], ["jar", Vector2(0, -5), 1.0]],
	"slingPosition": [["granite", Vector2(0, 0), 0.55], ["rock", Vector2(-15, 4), 0.6], ["rock", Vector2(14, 3), 0.5]],
	"withdrawalMark": [["rock", Vector2(0, 2), 0.5], ["rock", Vector2(-9, 5), 0.4], ["rock", Vector2(9, 5), 0.4],
		["reed", Vector2(-13, 0), 1.0], ["reed", Vector2(13, 1), 1.0]],
}

class _Painter extends Node2D:
	var cb: Callable
	func _draw() -> void:
		if cb.is_valid():
			cb.call(self)

var map: EaglesRoadMap
var sky := VauArt.SKY_DAY
var depth: Node2D                   # y-sorted: scenery sprites and, via BattleRenderer2D, the soldiers
var ground: _Painter
var prep_layer: Node2D
var fx: Node2D
var stream_fx: AtmosphereFx
var grade := ShaderMaterial.new()

var _t := 0.0
var _canopies: Array = []           # [Sprite2D, Rect2]
var _wind: Array = []               # [Sprite2D, phase, amplitude]
var _glows: Array = []              # Sprite2D with additive blend
var _prep_nodes := {}
var _fade_clock := 0.0
var _river: Array = []              # per row: [centre x, width] of the full simulation channel
var _has_water := false             # imported maps may have no river at all
var _ford_rect := Rect2()
var _bridge_rect := Rect2()
var _faces: Array[Dictionary] = []  # cliff wall segments {x, y, w, h}
var _stairs: Array[Rect2] = []

var _rng := RandomNumberGenerator.new()
var _house_pos: Array[Vector2] = []
var ruin_layer: _Painter
var _ruin_walls: Array = []
var _ruin_footings: Array = []
var _ruin_hearths: Array = []
var _authored_ground: Texture2D
var _o3_ruins := false
var _roman_camp := false
var battle_lighting := false
var tree_grade := ShaderMaterial.new()
var _shade_layers := {}
var _gust := 0
var _crowns := {}                    ## 32 px square -> the crowns over it, as [rect, number in _canopies]
var _fade := PackedFloat32Array()    ## per crown, how solid it is to be, and how solid it is
var _alpha := PackedFloat32Array()
var open_country := false           # the scene composes its own surroundings: no wall of trees around the map
var _ambient: CanvasModulate
var _battle_lights: Array[Dictionary] = []
const BATTLE_AMBIENT := [Color(1.0, 0.94, 0.87), Color(0.91, 0.95, 1.0), Color(0.79, 0.85, 0.96)]
var _o3_wall_shadows: Array = []
var _ruin_occluders: Array = []

func setup(p_map: EaglesRoadMap) -> void:
	var issues = profile.errors()
	if not issues.is_empty():
		push_error("\n".join(issues))
		return
	map = p_map
	if not map.ground_texture_path.is_empty() and ResourceLoader.exists(map.ground_texture_path):
		_authored_ground = load(map.ground_texture_path) as Texture2D
	_o3_ruins = map.ground_texture_path.ends_with("/oxthraca-o3-ground.jpg")
	_roman_camp = map.ground_texture_path.contains("/roman_camp/")
	if map.art_seed >= 0:
		profile = profile.duplicate()
		profile.seed_value = map.art_seed
	_rng.seed = profile.seed_value
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	grade.shader = GRADE
	grade.set_shader_parameter("sky", sky)
	grade.set_shader_parameter("ruin_grade", _o3_ruins)
	tree_grade.shader = GRADE
	tree_grade.set_shader_parameter("sky", sky)
	tree_grade.set_shader_parameter("ruin_grade", _o3_ruins)
	tree_grade.set_shader_parameter("dapple", 0.14)

	ground = _Painter.new()
	ground.name = "Ground"
	ground.z_index = -10
	ground.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	ground.material = grade
	ground.cb = _paint_ground
	add_child(ground)

	prep_layer = Node2D.new()
	prep_layer.name = "PrepLayer"
	prep_layer.z_index = -2
	add_child(prep_layer)

	# Provisional ruin masonry is drawn above the ground and below props and soldiers. Astra replaces it later.
	ruin_layer = _Painter.new()
	ruin_layer.name = "RuinMasonry"
	ruin_layer.z_index = -1
	ruin_layer.cb = _paint_ruins
	if _o3_ruins:
		ruin_layer.material = grade
	add_child(ruin_layer)

	depth = Node2D.new()
	depth.name = "Depth"
	depth.y_sort_enabled = true
	add_child(depth)

	if battle_lighting:
		_ambient = CanvasModulate.new()
		_ambient.name = "BattleAmbient"
		_ambient.color = BATTLE_AMBIENT[sky]
		add_child(_ambient)
	_scan_terrain()
	_build_scenery()

	fx = AtmosphereFx.new()
	fx.name = "Weather"
	fx.z_index = 20
	fx.map_renderer = self
	add_child(fx)
	if _o3_ruins and not map.authored_stream.is_empty():
		stream_fx = AtmosphereFx.new()
		stream_fx.name = "StreamCurrent"
		stream_fx.stream_only = true
		stream_fx.map_renderer = self
		stream_fx.z_index = -5 # water highlights go below all characters, foliage and walls
		add_child(stream_fx)
	set_sky(sky)

func set_sky(value: int) -> void:
	sky = clampi(value, 0, 2)
	for g: ShaderMaterial in [grade, tree_grade]: g.set_shader_parameter("sky", sky)
	if is_instance_valid(_ambient):
		_ambient.color = BATTLE_AMBIENT[sky]
	_update_battle_lights()
	for g in _glows:
		var gl: Sprite2D = g[0]
		var on_day: float = [0.17, 0.43, 0.98][sky]
		gl.set_meta("base", on_day)
	if fx != null:
		fx.queue_redraw()
	if stream_fx != null:
		stream_fx.queue_redraw()

func get_time() -> float:
	return _t

# ───────────────────────────── terrain scan (simulation data -> drawable shapes) ─────────────────────────────

func _scan_terrain() -> void:
	_has_water = false
	var rows := map.height_tiles
	var raw_c: Array[float] = []
	var raw_w: Array[float] = []
	for ty in rows:
		var lo := 999
		var hi := -1
		for tx in map.width_tiles:
			var tk := map.tile_kind(tx, ty)
			if tk == EaglesRoadMap.TileKind.WATER or tk == EaglesRoadMap.TileKind.FORD or tk == EaglesRoadMap.TileKind.BRIDGE:
				_has_water = true
				lo = mini(lo, tx)
				hi = maxi(hi, tx)
		if hi < 0:
			raw_c.append(raw_c[raw_c.size() - 1] if not raw_c.is_empty() else 0.0)
			raw_w.append(0.0)
		else:
			raw_c.append((float(lo + hi + 1) * 0.5) * TILE)
			raw_w.append(float(hi - lo + 1) * TILE)
	_river.clear()
	for ty in rows:
		_river.append([raw_c[ty],raw_w[ty]])

	var ford_min := Vector2(1e9, 1e9)
	var ford_max := Vector2(-1e9, -1e9)
	var br_min := Vector2(1e9, 1e9)
	var br_max := Vector2(-1e9, -1e9)
	for ty in rows:
		for tx in map.width_tiles:
			var tk := map.tile_kind(tx, ty)
			var p := Vector2(tx * TILE, ty * TILE)
			if tk == EaglesRoadMap.TileKind.FORD:
				ford_min = ford_min.min(p)
				ford_max = ford_max.max(p + Vector2(TILE, TILE))
			elif tk == EaglesRoadMap.TileKind.BRIDGE:
				br_min = br_min.min(p)
				br_max = br_max.max(p + Vector2(TILE, TILE))
			elif tk == EaglesRoadMap.TileKind.STAIRS:
				_stairs.append(Rect2(p, Vector2(TILE, TILE)))
	if ford_max.x > ford_min.x:
		_ford_rect = Rect2(ford_min, ford_max - ford_min)
	if br_max.x > br_min.x:
		_bridge_rect = Rect2(br_min, br_max - br_min)

	# Cliff walls: every vertical run of CLIFF_FACE tiles is a band; neighbouring columns with the same band form one wall.
	_faces.clear()
	var open_walls := {}            # "lo:hi" -> index into _faces being extended
	for tx in map.width_tiles + 1:
		var bands: Array[Vector2i] = []
		if tx < map.width_tiles:
			bands = _face_bands(tx)
		var still := {}
		for band in bands:
			var key := "%d:%d" % [band.x, band.y]
			if open_walls.has(key):
				var f: Dictionary = _faces[open_walls[key]]
				f["w"] = (tx * TILE) - int(f["x"]) + TILE
				still[key] = open_walls[key]
			else:
				_faces.append({"x": tx * TILE, "y": band.x * TILE, "w": TILE, "h": (band.y - band.x + 1) * TILE})
				still[key] = _faces.size() - 1
		open_walls = still

	landscape = GroundArt.new(map,_river,_stairs,_ford_rect,_bridge_rect,profile)

## Vertical runs of CLIFF_FACE tiles in a column, as (first row, last row).
func _face_bands(tx: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var lo := -1
	for ty in map.height_tiles + 1:
		var face := ty < map.height_tiles and map.tile_kind(tx, ty) == EaglesRoadMap.TileKind.CLIFF_FACE
		if face and lo < 0:
			lo = ty
		elif not face and lo >= 0:
			out.append(Vector2i(lo, ty - 1))
			lo = -1
	return out

# ───────────────────────────── ground ─────────────────────────────

## Draw the authored apron in world coordinates, not stretched into the playable
## terrain. This removes the grass seam while retaining the original collision bounds.
func authored_ground_rect() -> Rect2:
	var pad := float(map.ground_padding)
	return Rect2(-pad, -pad, map.width_px + pad * 2.0, map.height_px + pad * 2.0)

func _paint_ground(c: CanvasItem) -> void:
	var full := Rect2(-MARGIN, -MARGIN, map.width_px + MARGIN * 2.0, map.height_px + MARGIN * 2.0)
	if _authored_ground != null and map.ground_padding >= MARGIN and Vector2(_authored_ground.get_size()) == authored_ground_rect().size:
		# No tiled meadow behind the authored surface, even at the four corners.
		c.draw_texture_rect(_authored_ground, authored_ground_rect(), false)
		return
	var meadow := VauArt.tex("meadow")
	c.draw_texture_rect(meadow, full, true)
	if _authored_ground != null:
		c.draw_texture_rect(_authored_ground, authored_ground_rect(), false)
		return
	landscape.draw(c)
	if _bridge_rect.has_area():
		_paint_bridge(c)

func _paint_bridge(c: CanvasItem) -> void:
	var tex := VauArt.tex("bridge")
	var span := _bridge_rect.grow_individual(10.0, 0.0, 10.0, 0.0)
	var h := float(tex.get_height())
	var dst := Rect2(span.position.x, span.get_center().y - h * 0.5, span.size.x, h)
	var src := Rect2(0, 0, minf(span.size.x, float(tex.get_width())), h)
	c.draw_texture_rect_region(tex, dst, src)

# ───────────────────────────── scenery ─────────────────────────────

func _sprite(parent: Node, id: String, p: Vector2, k := 1.0) -> Sprite2D:
	var sp := Sprite2D.new()
	sp.texture = VauArt.tex(id)
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sp.position = p
	sp.scale = Vector2.ONE * k
	parent.add_child(sp)
	return sp

## R10-A: one layer of the ground for each colour of shadow. The engine draws neighbours in one call only while their colour stays
## the same: soft shadows and crowns in turns cost a call each, thousands in a wood.
func _shades(colour: Color) -> Node2D:
	if not _shade_layers.has(colour):
		_shade_layers[colour] = Node2D.new()
		ground.add_child(_shade_layers[colour])
	return _shade_layers[colour]

## A standing prop: sprite in the depth layer (origin = base), soft shadow on the ground.
func _prop(id: String, p: Vector2, k: float, kind := "") -> Sprite2D:
	var tex := VauArt.tex(id)
	var w := float(tex.get_width()) * k
	var h := float(tex.get_height()) * k
	var tree := kind == "tree"
	var soft := 0.77 if tree else 0.6
	var shadow := _sprite(_shades(Color(1, 1, 1, soft)), "shadow", p + Vector2(w * 0.13, -h * 0.075))
	shadow.scale = Vector2(w * (1.64 if tree else 1.24) / 128.0, w * 0.51 / 64.0)
	shadow.modulate.a = soft
	var sp := _sprite(depth, id, p, k)
	sp.material = tree_grade if tree or kind == "shrub" else grade
	sp.offset.y = -float(tex.get_height()) * 0.5
	if kind in ["tree", "shrub", "rock"]:
		sp.flip_h = _rng.randf() < 0.5
	if tree or kind == "shrub":
		_rng.randf()      # R10-A: how dark each one is now comes from its place, in the shader (`dapple`)
		# O3's surviving vegetation is muted; bright flowers and golden foliage
		# should not compete with the blackened ruins and ancient stone.
		if _o3_ruins:
			sp.modulate *= Color(0.78, 0.85, 0.79) if tree else Color(0.72, 0.77, 0.70)
		_wind.append([sp, _rng.randf() * 6.0, 0.015 if tree else 0.042])
	if tree:
		# A shadow of the actual crown ties the trunk to the forest floor.
		var cast = _sprite(_shades(Color(.07,.10,.16,.29)),id,p)
		cast.flip_h = sp.flip_h
		cast.offset.y = sp.offset.y
		cast.transform = Transform2D(Vector2(k*.98,0),Vector2(-k*.66,k*.39),p)
		cast.modulate = Color(.07,.10,.16,.29)
		for f in landscape.flights:
			var gap = f.grow(6)
			if Rect2(p-Vector2(w*.46,h),Vector2(w*.92,h)).intersects(gap):
				var side = -1 if p.x<f.get_center().x else 1
				sp.skew = -.32*side
				sp.scale*=.68
				cast.scale*=.68
				_wind.pop_back()
		_canopies.append([sp, Rect2(p - Vector2(w * 0.44, h * 0.91), Vector2(w * 0.88, h * 0.91))])
	return sp

## Texture-backed O3 buildings. Bottom of the silhouette sits at its footprint;
## only tall occluding ruins fade when the avatar is behind them.
func _ruin_sprite(id: String, anchor: Vector2, width: float, tone: float, flip := false, low := false) -> Sprite2D:
	var texture: Texture2D = Ruins.tex(id)
	var sp := Sprite2D.new()
	sp.name = "O3_" + id
	sp.set_meta("o3_texture", id)
	sp.texture = texture
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sp.material = grade
	var k := width / float(texture.get_width())
	sp.scale = Vector2.ONE * k
	sp.offset.y = -float(texture.get_height()) * 0.5
	sp.position = anchor
	sp.flip_h = flip
	sp.modulate = Color(0.91 + tone * 0.09, 0.94 + tone * 0.06, 0.88 + tone * 0.1)
	depth.add_child(sp)
	if not low:
		var tall := float(texture.get_height()) * k
		_ruin_occluders.append([sp, Rect2(anchor - Vector2(width * 0.52,tall),Vector2(width * 1.04,tall))])
	var shadow := _sprite(ground, "shadow", anchor - Vector2(0, width * 0.16))
	shadow.scale = Vector2(width * 1.07 / 128.0, width * 0.38 / 64.0)
	shadow.modulate.a = 0.58
	return sp

func _build_o3_ruin(p: Dictionary, h: float) -> void:
	var kind: String = p.kind
	var pos: Vector2 = p.pos
	if Ruins.STRUCTURES.has(kind):
		var variants: Array = Ruins.STRUCTURES[kind]
		var id: String = str(p.get("model", ""))
		if id.is_empty():
			id = variants[mini(variants.size()-1,int(h * variants.size()))]
		var burned: bool = bool(p.get("burned", false))
		var width: float = float(Ruins.WIDTHS[kind]) * (0.90 + h * 0.20)
		# Public/ritual buildings are distinct silhouettes; only the small houses
		# are mirrored so the planned entrances to the larger landmarks remain consistent.
		var monumental: bool = kind in ["ruin_hearth","ruin_bath","ruin_altar","ruin_store","ruin_forge"]
		var building := _ruin_sprite(id, pos + Vector2(0, 18.0 if monumental else 12.0), width, h, h < 0.48 and not monumental, kind == "ruin_footing")
		building.set_meta("o3_building", true)
		building.set_meta("o3_burned", burned)
		# Broken pottery and low fallen stone fill the edges of abandoned courtyards.
		if h > 0.43 and kind != "ruin_tower":
			var off := Vector2.from_angle(h * TAU) * (width * 0.49)
			var detail := _ruin_sprite("pottery" if h > 0.78 and not burned else "debris", pos + off + Vector2(0, 7), 15.0 + h * 9.0, h, h < 0.68, true)
			if burned:
				detail.modulate *= Color(0.57, 0.55, 0.51)
	elif kind == "ruin_field_wall":
		var edge := _ruin_sprite("field_boundary", pos + Vector2(0,4), 35.0 + h*9.0, h, h < .5, true)
		edge.rotation = float(p.rot)
	elif kind == "ruin_wall":
		var wall := _Painter.new()
		wall.name = "O3_Wall"
		wall.set_meta("o3_wall", true)
		wall.position = pos
		wall.material = grade
		wall.cb = func(c): Ruins.draw_wall(c, p, h)
		depth.add_child(wall)
		_o3_wall_shadows.append(p)
		# Scatter small fallen stones on the ground, with no extra invisible blockers.
		if h > 0.58:
			var n := Vector2.from_angle(float(p.rot)).orthogonal()
			_ruin_sprite("rubble" if h > 0.83 else "debris", pos + n * (10.0 if h > 0.76 else -10.0) + Vector2(0,3), 13.0 + h * 7.0, h, h < 0.9, true)
		# Small uneven loose stones sit on the wall's crest. They share the wall root
		# and its sort position, so they cannot float in front of Viriato independently.
		if h > 0.33 and h < 0.80:
			var stone := Sprite2D.new()
			stone.texture = Ruins.tex("stone_a" if h > 0.55 else "stone_b")
			stone.scale = Vector2.ONE * (0.48 + h * 0.12)
			stone.position = Vector2.from_angle(float(p.rot)) * (h - 0.5) * 8.0 + Vector2.UP * Ruins.height_at(pos,float(p.wall_width))
			stone.material = grade
			stone.modulate = Color(0.87,0.89,0.83)
			wall.add_child(stone)
	elif kind == "ruin_gate":
		var dir := Vector2.from_angle(float(p.rot))
		# The single southern gate's pier centres are derived from the exact
		# authored opening, so their outer edges meet the adjoining masonry.
		var gap_length := float(p.get("length", 34.0))
		var pier_width := 23.0 if gap_length >= 60.0 else 15.0
		for side in [-1, 1]:
			var anchor := pos + dir * (float(side) * (gap_length * 0.5 - pier_width * 0.42))
			_ruin_sprite("gate_left" if side < 0 else "gate_right", anchor + Vector2(0,6), pier_width, h, false)
	elif kind == "ruin_outcrop":
		var outcrop := _ruin_sprite(str(p.model), pos + Vector2(0,7), 65.0 + h*39.0, h, h<.5)
		# The ruined masonry stands in front of / above its rock foundations,
		# not behind a floating cluster that hides the continuous wall.
		outcrop.z_index = -1
		outcrop.modulate *= Color(.83,.85,.82)
	elif kind == "ruin_scree":
		_ruin_sprite("rubble" if h > .47 else "debris", pos + Vector2(0,4), 12.0 + h*12.0, h, h<.5, true)
	elif kind == "ruin_cairn":
		_ruin_sprite("cairn", pos + Vector2(0,5), 27.0, h, false, true)
	elif kind == "ruin_cart":
		_ruin_sprite("cart", pos + Vector2(0,10), 46.0, h, false, true)

func _camp_sprite(p: Dictionary, tone: float) -> void:
	var model: String = p.model
	var pos: Vector2 = p.pos
	var width: float = p.length
	var sp := Sprite2D.new()
	sp.name = "Camp_" + model
	sp.set_meta("camp_prop", true)
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sp.material = grade
	if p.kind == "camp_wall":
		# Upright timber remains upright on both sides of the perspective.
		var side := absf(float(p.rot)) > 1.0
		model = "palisade_front"
		sp.texture = RomanCampArt.tex(model)
		var region := (sp.texture as AtlasTexture).region
		# Use a continuous subsection of the textured stockade rather than squeezing all stakes into 16 px.
		var strip := AtlasTexture.new()
		strip.atlas = RomanCampArt.ATLAS
		strip.region = Rect2(region.position + Vector2(region.size.x * (0.44 if side else 0.30), 0), Vector2(region.size.x * (0.25 if side else 0.39), region.size.y))
		strip.filter_clip = true
		sp.texture = strip
		sp.scale = Vector2((13.0 if side else 18.0) / strip.get_width(), (34.0 if side else 29.0) / strip.get_height())
		sp.flip_h = side and pos.x > map.width_px * 0.5
	else:
		sp.texture = RomanCampArt.tex(model)
		sp.scale = Vector2.ONE * (width / sp.texture.get_width())
		sp.flip_h = model.begins_with("tent") and tone > 0.5
		var shade := _sprite(ground, "shadow", pos - Vector2(0, width * 0.12))
		shade.scale = Vector2(width / 128.0, width * 0.4 / 64.0)
		shade.modulate.a = 0.58
	sp.position = pos + Vector2(0, 7)
	sp.offset.y = -float(sp.texture.get_height()) * 0.5
	sp.modulate = Color(0.94 + tone * 0.06, 0.93 + tone * 0.07, 0.86 + tone * 0.08)
	depth.add_child(sp)
	if battle_lighting and p.kind != "camp_wall":
		# Footprint-only silhouettes keep shadows grounded. Limit occluders to
		# the actual built structures; no expensive per-soldier shadow meshes.
		if model != "hearth" and model != "supplies":
			var occluder := LightOccluder2D.new()
			occluder.position = pos + Vector2(0, -2)
			var polygon := OccluderPolygon2D.new()
			var w := width * 0.36
			var h := maxf(4.0, width * 0.13)
			polygon.polygon = PackedVector2Array([Vector2(-w,-h), Vector2(w,-h),Vector2(w,h),Vector2(-w,h)])
			occluder.occluder = polygon
			depth.add_child(occluder)
		if model == "command" or model.begins_with("gate"):
			# Low-energy reflected torch light on standards, not a glowing flag.
			_add_battle_light(pos + Vector2(0, 5), 0.50, 0.36, false)
	if model == "hearth":
		var fire := _prop("fire", pos + Vector2(0, 6), 0.34)
		fire.set_meta("fire", true)
		_glow(pos, 0.38, -1)

func _build_scenery() -> void:
	# 1) everything the simulation knows about
	for p: Dictionary in map.props:
		var kind: String = p["kind"]
		var pos: Vector2 = p["pos"]
		var tile: Vector2i = p["tile"]
		var h := map._hash(tile.x, tile.y, 5)
		if _roman_camp and kind.begins_with("camp_"):
			_camp_sprite(p, h)
		elif _o3_ruins and kind.begins_with("ruin_"):
			_build_o3_ruin(p, h)
		elif TREE_KINDS.has(kind):
			var ids: Array = TREE_KINDS[kind]
			_prop(ids[int(h * 3.0) % 3], pos + Vector2(0, 6), 0.52 + h * 0.26, "tree")
		elif kind == "bush_heather":
			_prop("heather" if h < 0.55 else "scrub", pos + Vector2(0, 4), 0.62 + h * 0.3, "shrub")
		elif kind == "boulder_granite":
			var rock := _prop("granite" if h > .34 else "rock", pos + Vector2(0, 6), 0.52 + h * 0.26, "rock")
			if _o3_ruins:
				rock.modulate *= Color(.80,.80,.79)
		elif kind == "outcrop":   # R5A: rock as wide as the tiles it stops, so what blocks is what is seen
			var rock_id := "bluff" if h < 0.4 else "granite"
			_prop(rock_id, pos + Vector2(0, 8), float(p.tiles) * TILE * 1.24 / VauArt.tex(rock_id).get_width(), "rock")
		elif kind == "wall_h":
			_prop("v_wall_a" if h < 0.6 else "v_wall_b", pos + Vector2(0, 7), 0.42)
		elif kind == "wall_v":
			_prop("v_wall_side", pos + Vector2(0, 9), 0.95)
		elif kind == "roundhouse":
			var hut := _prop("hut", pos + Vector2(0, 22), 0.75)
			_house_pos.append(pos + Vector2(0, 8))
			hut.set_meta("house", true)
		elif kind == "ruin_hut":
			# The two least-damaged houses. Desaturated, no hearth light, stones fallen at the base.
			var hut := _prop("hut", pos + Vector2(0, 22), 0.56)
			hut.modulate = Color(0.64, 0.62, 0.57)
			for i in 2:
				var hut_angle := h * 3.0 + float(i) * 2.4
				_prop("bluff", pos + Vector2(cos(hut_angle) * 22.0, sin(hut_angle) * 11.0 + 15.0), 0.16, "rock").modulate = Color(0.78, 0.76, 0.69)
		elif kind == "ruin_footing" or kind == "ruin_rafters":
			# A broken ring of masonry: the footprint of a roundhouse, not a standing hut.
			_ruin_footings.append([pos, 18.0 + h * 4.0, h])
			if kind == "ruin_rafters":
				for i in 3:
					var rafter := _prop("logs", pos + Vector2(-9 + i * 8, 6 + i * 3), 0.37)
					rafter.rotation = h * 2.0 + i * 0.38
					rafter.modulate = Color(0.65, 0.62, 0.55)
			var floor_shadow := _sprite(ground, "shadow", pos + Vector2(0, 8))
			floor_shadow.scale = Vector2(0.24, 0.12)
			floor_shadow.modulate = Color(0.2, 0.18, 0.15, 0.65)
			for i in 3:
				var rubble_angle := h * 4.0 + float(i) * 2.1
				_prop("granite", pos + Vector2(cos(rubble_angle) * 13.0, sin(rubble_angle) * 8.0 + 10.0), 0.18, "rock").modulate = Color(0.7, 0.68, 0.62)
		elif kind == "ruin_wall":
			# A collapsed wall line, drawn as broken masonry rather than natural boulders.
			_ruin_walls.append([pos + Vector2(0, 7), float(p.get("rot", 0.0)), float(p.get("length", 34.0)), h, float(p.get("wall_width", 5.0))])
		elif kind == "ruin_gate":
			# Two standing gate posts with a fallen lintel between them.
			var gate_rot := float(p.get("rot", 0.0))
			var gate_dir := Vector2(cos(gate_rot), sin(gate_rot))
			for side in [-1.0, 1.0]:
				var post := _prop("bluff", pos + gate_dir * (side * 13.0) + Vector2(0, 10.0), 0.22, "rock")
				post.rotation = gate_rot
				post.modulate = Color(0.72, 0.7, 0.64)
			var lintel := _prop("logs", pos + Vector2(0, 9.0), 0.34, "")
			lintel.rotation = gate_rot + 0.12
			lintel.modulate = Color(0.58, 0.55, 0.48)
		elif kind == "ruin_tower":
			_prop("bluff", pos + Vector2(0, 14), 0.52, "rock")
			for i in 3:
				var tower_angle := TAU * float(i) / 3.0 + 0.4
				_prop("granite", pos + Vector2(cos(tower_angle) * 17.0, sin(tower_angle) * 10.0 + 11.0), 0.3, "rock")
		elif kind == "ruin_store" or kind == "ruin_forge" or kind == "ruin_bath":
			_ruin_footings.append([pos, 19.0, h])
			var remnant := _prop("bluff" if kind == "ruin_bath" else ("granite" if kind == "ruin_forge" else "logs"), pos + Vector2(4, 9), 0.4)
			remnant.modulate = Color(0.7, 0.68, 0.61)
		elif kind == "ruin_cairn":
			for i in 4:
				_prop("granite", pos + Vector2((i % 2 - 0.5) * 9, (i / 2 - 0.5) * 7), 0.25, "rock")
		elif kind == "ruin_cart":
			_prop("logs", pos + Vector2(-4, 5), 0.5)
			_prop("basket", pos + Vector2(9, 8), 0.55)
		elif kind == "ruin_hearth":
			_ruin_hearths.append([pos + Vector2(0, 6), 12.0])
	if _roman_camp:
		return # the authored terrain and props completely describe the camp
	# 2) cliff walls
	for f: Dictionary in _faces:
		_build_wall(f)
	# 3) Outcrops lead into smaller stones and pockets of marsh vegetation.
	if not landscape.channels.is_empty() and _authored_ground == null:
		_build_banks()
	# 4) the border of the valley: a wall of trees outside the playable area
	for i in 0 if open_country else map.border_trees:
		var side := i % 4
		var q := Vector2.ZERO
		match side:
			0: q = Vector2(_rng.randf_range(-150.0, map.width_px + 150.0), _rng.randf_range(-130.0, -6.0))
			1: q = Vector2(_rng.randf_range(-150.0, map.width_px + 150.0), _rng.randf_range(map.height_px + 8.0, map.height_px + 150.0))
			2: q = Vector2(_rng.randf_range(-150.0, -6.0), _rng.randf_range(-130.0, map.height_px + 150.0))
			_: q = Vector2(_rng.randf_range(map.width_px + 6.0, map.width_px + 150.0), _rng.randf_range(-130.0, map.height_px + 150.0))
		var channel := landscape.channel(q.y)
		if (channel.y > channel.x and absf(q.x - channel.x) < 60) or Array(landscape.road).any(func(point): return q.distance_to(point) < 46):
			continue
		_prop(_pick(profile.border_trees), q, _rng.randf_range(0.6, 1.0), "tree")
	for stair in landscape.flights:
		for side in [-1,1]:
			for i in 3:
				var p = Vector2(stair.get_center().x+side*(stair.size.x*.5+3),stair.position.y+stair.size.y*(.24+.32*i))
				_prop("rock" if i%2==0 else "heather",p,_rng.randf_range(.27,.44),"shrub" if i%2 else "rock")
	for site in landscape.planted:
		if site[1]!=0 or not site[2]:
			continue
		var q:Vector2 = site[0]
		_prop(_pick(profile.low_scrub),q,_rng.randf_range(.33,.64),"shrub")
	for p in _house_pos:
		_prop("jar",p+Vector2(-24,17),.66)
		_prop("basket",p+Vector2(25,11),.61)
		_prop("logs",p+Vector2(-36,0),.55)
		var yard = _sprite(ground,"shadow",p)
		yard.scale = Vector2(.84,.72)
		yard.modulate.a=.4
	# 6) hearths
	for i in _house_pos.size():
		var hp := _house_pos[i]
		_glow(hp + Vector2(10, -2), 0.48, -1)
	var hamlet := hearth()
	if _house_pos.is_empty():
		return
	var fire := _prop("fire", hamlet, 1.0)
	fire.set_meta("fire", true)
	_glow(hamlet - Vector2(0, 8), 1.23, 0)

func hearth() -> Vector2:
	var p = Vector2.ZERO
	for house in _house_pos:
		p += house
	return p/maxi(1,_house_pos.size())+Vector2(6,1)

func _on_road_or_bridge(p: Vector2) -> bool:
	var t := map.world_to_tile(p)
	var tk := map.tile_kind(t.x, t.y)
	return tk in [EaglesRoadMap.TileKind.ROAD, EaglesRoadMap.TileKind.ROAD_COBBLE, EaglesRoadMap.TileKind.FORD,
		EaglesRoadMap.TileKind.BRIDGE, EaglesRoadMap.TileKind.GOAT_TRAIL]

func _pick(family:PackedStringArray) -> String:
	return family[_rng.randi_range(0,family.size()-1)] if family.size()>1 else family[0]

func _build_banks():
	for side in [-1,1]:
		var y = -140
		while y < map.height_px+156:
			y += _rng.randi_range(profile.bank_interval.x,profile.bank_interval.y)
			var edges = landscape.channel(y)
			if edges.x>=edges.y:
				continue
			var p = Vector2(edges[0 if side==-1 else 1],y)
			if _ford_rect.grow(21).has_point(p) or _bridge_rect.grow(21).has_point(p):
				continue
			var stone = _rng.randf()<.66
			var base = p+Vector2(side*_rng.randf_range(7,14),4)
			if stone:
				if y>0 and y<map.height_px and _rng.randf()<.53:
					var cluster = p+Vector2(side*22,-4)
					if landscape.site_allowed(cluster):
						_prop(_pick(profile.low_scrub),cluster,_rng.randf_range(.62,.95),"shrub")
				_prop(_pick(profile.bank_stones),base,_rng.randf_range(.37,.68),"rock")
			for k in _rng.randi_range(1,3):
				var q = p+Vector2(side*_rng.randf_range(1,14),_rng.randf_range(-10,14))
				if _on_road_or_bridge(q):
					continue
				_prop(_pick(profile.rushes) if k<2 else _pick(profile.low_scrub),q,_rng.randf_range(.4,.91),"shrub")

func _build_wall(f: Dictionary) -> void:
	var x:float=f.x
	var y:float=f.y
	var length:float=f.w
	var bottom:float=y+float(f.h)
	var left=x
	var whole = _sprite(ground,"shadow",Vector2(x+length*.5,bottom+1))
	whole.scale=Vector2(length/101.0,.62)
	whole.modulate.a=.62
	while left<x+length:
		var span = minf(_rng.randf_range(42,91),x+length-left)
		if x+length-left-span<25:
			span=x+length-left
		var centre = left+span*.5
		var base=bottom+_rng.randf_range(2,8)
		var target_h = float(f.h)+_rng.randf_range(10,25)+sin(centre*.045)*5
		var id = _pick(profile.cliff_short if span<65 or _rng.randf()<.36 else profile.cliff_wide)
		var sp = _sprite(depth,id,Vector2(centre,y+1))
		sp.scale = Vector2((span+minf(24,span*.48))/sp.texture.get_width(),target_h/sp.texture.get_height())
		sp.offset.y = (base-y-1)/sp.scale.y-sp.texture.get_height()*.5
		sp.flip_h = _rng.randf()<.48
		sp.modulate = Color.WHITE.darkened(_rng.randf_range(.0,.13))
		sp.material = grade
		var foot = Vector2(centre+span*_rng.randf_range(-.37,.37),base)
		_prop("rock" if _rng.randf()<.6 else "granite",foot,_rng.randf_range(.32,.68),"rock")
		_prop("heather" if _rng.randf()<.57 else "scrub",Vector2(centre-span*.44,base+3),_rng.randf_range(.38,.84),"shrub")
		var lip = Vector2(centre+_rng.randf_range(-9,9),base-target_h*.81)
		if not _on_road_or_bridge(lip):
			_prop("heather" if _rng.randf()<.37 else "scrub",lip,_rng.randf_range(.32,.67),"shrub")
		left += span

func _glow(p: Vector2, k: float, index: int) -> void:
	if battle_lighting:
		_add_battle_light(p, maxf(0.75, k * 1.35), 1.0, true)
		return
	var sp := _sprite(fx if fx != null else self, "light", p, k)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	sp.material = mat
	sp.set_meta("index", index)
	_glows.append([sp, index])

func _add_battle_light(p: Vector2, size: float, power: float, fire: bool) -> void:
	var light := PointLight2D.new()
	light.name = "HearthLight" if fire else "StandardLight"
	light.texture = LIGHT
	light.texture_scale = size
	light.position = p
	light.color = Color(1.0, 0.83, 0.65)
	light.shadow_enabled = fire and _roman_camp
	light.shadow_filter = Light2D.SHADOW_FILTER_PCF5
	light.shadow_filter_smooth = 2.0
	add_child(light)
	_battle_lights.append({"node": light, "power": power, "fire": fire, "phase": float(_battle_lights.size()) * 1.7})

func _update_battle_lights() -> void:
	for entry in _battle_lights:
		var light: PointLight2D = entry.node
		var strength: float = [0.19, 0.43, 0.95][sky]
		var flicker := 1.0 + (sin(_t * 13.0 + entry.phase) * 0.09 if entry.fire else 0.0)
		light.energy = strength * float(entry.power) * flicker

# ───────────────────────────── preparations ─────────────────────────────

## Places or clears the scenery of the active G4 ambush preparations.
func sync_preparations(active_preps: Dictionary) -> void:
	for k in _prep_nodes.keys():
		if not active_preps.has(k):
			if is_instance_valid(_prep_nodes[k]):
				_prep_nodes[k].queue_free()
			_prep_nodes.erase(k)
	for anchor_id in active_preps:
		if _prep_nodes.has(anchor_id):
			continue
		var anc: Dictionary = active_preps[anchor_id]
		var root := Node2D.new()
		root.position = anc["pos"]
		var pieces: Array = PREP_PIECES.get(str(anc["kind"]), PREP_PIECES["obstruction"])
		for pc: Array in pieces:
			var id: String = pc[0]
			var off: Vector2 = pc[1]
			var sp := _sprite(root, id, off, float(pc[2]))
			sp.offset.y = -float(sp.texture.get_height()) * 0.5
		depth.add_child(root)
		_prep_nodes[anchor_id] = root

## One dry-stone block. Rotation follows the wall; the light top edge makes the course readable.
func _ruin_stone(c: CanvasItem, p: Vector2, angle: float, w: float, h: float, tone: float) -> void:
	c.draw_set_transform(p + Vector2(0, 2.0), angle, Vector2.ONE)
	c.draw_rect(Rect2(-w * 0.5, -h * 0.5, w, h), Color(0.12, 0.11, 0.09, 0.4))
	c.draw_set_transform(p, angle, Vector2.ONE)
	var base := Color(0.48 + tone, 0.46 + tone, 0.4 + tone)
	c.draw_rect(Rect2(-w * 0.5, -h * 0.5, w, h), base)
	c.draw_line(Vector2(-w * 0.5 + 1, -h * 0.5), Vector2(w * 0.5 - 1, -h * 0.5), Color(0.7, 0.67, 0.58), 1.0)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## Provisional masonry: broken wall courses and footings drawn with stone blocks. No collision, no gameplay.
func _paint_ruins(c: CanvasItem) -> void:
	if _o3_ruins:
		for p: Dictionary in _o3_wall_shadows:
			var d := Vector2.from_angle(float(p.rot))
			var n := d.orthogonal()
			var a: Vector2 = p.pos - d * float(p.length) * 0.5 + Vector2(2, 3)
			var b: Vector2 = p.pos + d * float(p.length) * 0.5 + Vector2(2, 3)
			var r := n * float(p.wall_width) * 0.95
			c.draw_colored_polygon(PackedVector2Array([a-r,b-r,b+r,a+r]),Color(0.09,0.10,0.06,0.32))
		# All O3 masonry has its own textured sprites. Do not draw the pale legacy blocks.
		return
	for ring in _ruin_footings:
		var ring_centre: Vector2 = ring[0]
		var ring_radius: float = ring[1]
		var phase: float = ring[2]
		for segment in [[-0.1, 1.3], [1.75, 3.25], [3.7, 5.1]]:
			var a0: float = float(segment[0]) + phase
			var a1: float = float(segment[1]) + phase
			for i in 5:
				var t := float(i) / 4.0
				var angle := lerpf(a0, a1, t)
				var p := ring_centre + Vector2(cos(angle) * ring_radius, sin(angle) * ring_radius * 0.62)
				_ruin_stone(c, p, angle + PI * 0.5, 8.0, 4.5, sin(float(i) * 2.7 + phase) * 0.035)
	for wall in _ruin_walls:
		var origin: Vector2 = wall[0]
		var rot: float = wall[1]
		var wall_length: float = wall[2]
		var seed: float = wall[3]
		var dir := Vector2(cos(rot), sin(rot))
		if _authored_ground == null:
			for i in 4:
				var mid := origin + dir * ((float(i) - 1.5) * 9.0 + (seed - 0.5) * 3.0)
				_ruin_stone(c, mid, rot, wall_length * 0.22, 5.0, sin(float(i) * 3.1 + seed) * 0.04)
			continue
		var block_count := maxi(2, roundi(wall_length / 8.5))
		var block_span := wall_length / float(block_count)
		for i in block_count:
			var mid := origin + dir * ((float(i) + 0.5) * block_span - wall_length * 0.5 + (seed - 0.5) * 1.5)
			_ruin_stone(c, mid, rot, block_span * 0.94, float(wall[4]), sin(float(i) * 3.1 + seed) * 0.04)
	for hearth in _ruin_hearths:
		var hearth_centre: Vector2 = hearth[0]
		var hearth_radius: float = hearth[1]
		c.draw_set_transform(hearth_centre, 0.0, Vector2(1.0, 0.62))
		c.draw_circle(Vector2.ZERO, hearth_radius * 0.72, Color(0.14, 0.12, 0.1, 0.92))
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		for i in 9:
			if i == 4:
				continue
			var hearth_angle := TAU * float(i) / 9.0
			var hp := hearth_centre + Vector2(cos(hearth_angle) * hearth_radius, sin(hearth_angle) * hearth_radius * 0.62)
			_ruin_stone(c, hp, hearth_angle + PI * 0.5, 6.0, 4.0, 0.02)

# ───────────────────────────── per-frame ─────────────────────────────

## Wind, hearth flicker and the fade of tree crowns above soldiers standing beneath them.
func update_visuals(dt: float, unit_positions: Array) -> void:
	_t += dt
	for g: ShaderMaterial in [grade, tree_grade]: g.set_shader_parameter("time", _t)
	_update_battle_lights()
	_gust = (_gust + 1) % 3
	for i in range(_gust, _wind.size(), 3):     # R10-A: a third of the trees a frame; they sway slowly
		var item: Array = _wind[i]
		var sp: Sprite2D = item[0]
		sp.skew = sin(_t * 1.7 + float(item[1])) * float(item[2]) * (2.1 if sky == VauArt.SKY_RAIN else 1.0)
	for g in _glows:
		var gl: Sprite2D = g[0]
		var base: float = [0.055, 0.28, 0.82][sky]
		gl.modulate.a = base + sin(_t * 12.0 + float(g[1])) * 0.05
	_fade_clock += dt
	var recompute := _fade_clock >= 0.066
	if recompute:
		_fade_clock = 0.0
	if recompute or _fade.size() != _canopies.size(): _look_under(unit_positions)
	for i in _canopies.size():
		var goal := _fade[i]
		if _alpha[i] == goal: continue
		_alpha[i] = move_toward(_alpha[i], goal, dt * (10.0 if goal < 1.0 else 4.0))
		(_canopies[i][0] as Sprite2D).modulate.a = _alpha[i]
	for pair in _ruin_occluders:
		var sp: Sprite2D = pair[0]
		if recompute:
			var rect: Rect2 = pair[1]
			var behind := false
			for up in unit_positions:
				if rect.has_point(up) and up.y < sp.position.y:
					behind = true
					break
			sp.set_meta("fade", 0.38 if behind else 1.0)
		sp.modulate.a = move_toward(sp.modulate.a, float(sp.get_meta("fade",1.0)), dt * 7.0)
	fx.queue_redraw()
	if stream_fx != null:
		stream_fx.queue_redraw()

## Which crowns have somebody under them. R10-A: asked of the men (which crowns reach the square he is in), not of every crown
## about every man.
func _look_under(unit_positions: Array) -> void:
	const SQUARE := 32.0
	if _fade.size() != _canopies.size():
		_crowns.clear()
		_alpha.resize(_canopies.size())
		_fade.resize(_canopies.size())
		for i in _canopies.size():
			_alpha[i] = (_canopies[i][0] as Sprite2D).modulate.a
			# The whole silhouette, including head and shoulders.
			var rect: Rect2 = _canopies[i][1].grow_individual(10, 0, 10, 30)
			for y in range(floori(rect.position.y / SQUARE), floori(rect.end.y / SQUARE) + 1):
				for x in range(floori(rect.position.x / SQUARE), floori(rect.end.x / SQUARE) + 1):
					_crowns.get_or_add(Vector2i(x, y), []).append([rect, i])
	_fade.fill(1.0)
	for p: Vector2 in unit_positions:
		for c: Array in _crowns.get(Vector2i((p / SQUARE).floor()), []):
			if _fade[c[1]] == 1.0 and (c[0] as Rect2).has_point(p): _fade[c[1]] = 0.19

func house_positions() -> Array[Vector2]:
	return _house_pos

