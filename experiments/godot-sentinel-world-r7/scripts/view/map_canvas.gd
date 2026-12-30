class_name MapCanvas
extends Node2D
## R7-B.1 Overhauled 2D Historical World Renderer.
##
## Architecture (presentation layer strictly separated from WorldDefinition & simulation):
##   - Static terrain: 16x16 km SubViewport chunks (UPDATE_ONCE) painted by TerrainChunkPainter
##     with MARGIN=4 seamless overlap, frustum-culled each frame so invisible static chunks cost zero GPU work.
##   - Static landmarks: LandmarksLayer redrawn only when discovery changes.
##   - Shared WorldAtmosphere shader (world_atmosphere.gdshader): directional sun/cloud drift,
##     time-of-day grading (dawn/dusk/night/mist), and soft-edged cartographic fog of war.
##   - Dynamic overlay (_draw): animated water glints, discovered hidden paths, route previews,
##     animated living entities (Viriato's company, civilian merchants, Roman patrols & convoys,
##     bandits, local travellers), night hearth lights, restrained rain streaks, and LOD serif labels.

const CELL_PX := 56.0
const CHUNK_CELLS := 16     ## 16x16 km chunks (896x896 px each)
const ATMOSPHERE_SHADER := preload("res://scripts/view/world_atmosphere.gdshader")

const COL_GOLD      := Color("e2c26b")
const COL_ROMAN     := Color("c9483b")
const COL_INK       := Color("f3e8cc")
const COL_INK_DIM   := Color("c7bca0")
const COL_TAG_BG    := Color(0.065, 0.058, 0.046, 0.84)
const COL_TAG_TRIM  := Color("5f523a")

var world: WorldDefinition
var trace: WorldLandscapeTrace
var lang := "en"
var hours := 8.0
var weather_mood := "auto"   ## "auto" | "day" | "dusk" | "night" | "rain"
var company_pos := Vector2.ZERO
var company_prev_pos := Vector2.ZERO
var company_facing_left := false
var company_moving := false
var company_sight_km := 4.5
var active_path: Array[Vector2] = []
var hover_preview: Dictionary = {}
var site_intel: Dictionary = {}
var open_paths: Dictionary = {}
var explored: PackedByteArray = PackedByteArray()
var ambient_entities: Array[Dictionary] = []
var selected_site_id := ""
var show_fog := true
var camera_zoom := 1.0

var _chunks: Array[Dictionary] = []     ## [{rect: Rect2, vp: SubViewport, sprite: Sprite2D}]
var _landmarks: LandmarksLayer
var _atmosphere_mat: ShaderMaterial
var _knowledge_tex: ImageTexture
var _knowledge_dirty := true
var _landmarks_dirty := true
var _time := 0.0
var _dusk := 0.0
var _amber := 0.0
var _mist := 0.0
var last_bake_ms := 0.0
var last_visible_chunks := 0


func _ready() -> void:
	z_index = 3
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_atmosphere_mat = ShaderMaterial.new()
	_atmosphere_mat.shader = ATMOSPHERE_SHADER
	_landmarks = LandmarksLayer.new()
	_landmarks.cell_px = CELL_PX
	_landmarks.material = _atmosphere_mat
	_landmarks.z_as_relative = false
	_landmarks.z_index = 1
	add_child(_landmarks)


func setup(p_world: WorldDefinition) -> void:
	world = p_world
	var t0 := Time.get_ticks_usec()
	trace = WorldLandscapeTrace.build(world, CELL_PX)
	_build_chunk_viewports()
	if _landmarks != null:
		_landmarks.world = world
		_landmarks.cell_px = CELL_PX
	_landmarks_dirty = true
	_knowledge_dirty = true
	if _atmosphere_mat != null:
		_atmosphere_mat.set_shader_parameter("extent", world_size_px())
	last_bake_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	queue_redraw()


func world_size_px() -> Vector2:
	if world == null:
		return Vector2(1600, 900)
	return Vector2(float(world.width) * CELL_PX, float(world.height) * CELL_PX)


func km_to_px(km: Vector2) -> Vector2:
	return km * (CELL_PX / maxf(0.01, world.km_per_cell)) if world != null else km * CELL_PX


func px_to_km(px: Vector2) -> Vector2:
	return px * (world.km_per_cell / CELL_PX) if world != null else px / CELL_PX


func mark_fog_dirty() -> void:
	_knowledge_dirty = true
	_landmarks_dirty = true
	queue_redraw()


func _build_chunk_viewports() -> void:
	for ch in _chunks:
		if is_instance_valid(ch.sprite):
			ch.sprite.queue_free()
		if is_instance_valid(ch.vp):
			ch.vp.queue_free()
	_chunks.clear()

	# In headless CLI runs (no rendering device), skip SubViewport creation cleanly
	if DisplayServer.get_name() == "headless":
		return

	var cx_count := ceili(float(world.width) / float(CHUNK_CELLS))
	var cy_count := ceili(float(world.height) / float(CHUNK_CELLS))
	for cy in cy_count:
		for cx in cx_count:
			var x0 := cx * CHUNK_CELLS
			var y0 := cy * CHUNK_CELLS
			var cw := mini(CHUNK_CELLS, world.width - x0)
			var ch := mini(CHUNK_CELLS, world.height - y0)
			var rect := Rect2(Vector2(x0, y0) * CELL_PX, Vector2(cw, ch) * CELL_PX)

			var vp := SubViewport.new()
			vp.disable_3d = true
			vp.size = Vector2i(int(rect.size.x), int(rect.size.y))
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST

			var painter := TerrainChunkPainter.new()
			painter.world = world
			painter.trace = trace
			painter.cell_px = CELL_PX
			painter.bounds = rect
			painter.position = -rect.position
			vp.add_child(painter)
			add_child(vp)

			var sp := Sprite2D.new()
			sp.texture = vp.get_texture()
			sp.centered = false
			sp.offset = rect.position
			sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			sp.material = _atmosphere_mat
			sp.z_as_relative = false
			sp.z_index = 0
			add_child(sp)
			_chunks.append({"rect": rect, "vp": vp, "sprite": sp})


func _process(delta: float) -> void:
	if world == null:
		return
	_time += delta
	_update_atmosphere_uniforms()
	if _knowledge_dirty:
		_rebuild_knowledge_texture()
		_knowledge_dirty = false
	if _landmarks_dirty:
		_landmarks.site_intel = site_intel
		_landmarks.reveal_all = not show_fog
		_landmarks.queue_redraw()
		_landmarks_dirty = false
	_cull_chunks()
	queue_redraw()


func _update_atmosphere_uniforms() -> void:
	var hr := fposmod(hours, 24.0)
	match weather_mood:
		"day":
			_dusk = 0.0; _amber = 0.08; _mist = 0.04
		"dusk":
			_dusk = 0.28; _amber = 0.72; _mist = 0.14
		"night":
			_dusk = 0.88; _amber = 0.05; _mist = 0.16
		"rain":
			_dusk = 0.34; _amber = 0.0; _mist = 0.38
		_:
			# Natural 24h cycle matching western Iberian light (dawn 5-8h, warm evening 17-21h, moonlit night 21-5h)
			_dusk = 0.0
			if hr >= 20.0 or hr < 5.0:
				_dusk = 0.82
			elif hr >= 18.0:
				_dusk = smoothstep(18.0, 20.0, hr) * 0.82
			elif hr < 7.0:
				_dusk = (1.0 - smoothstep(5.0, 7.0, hr)) * 0.82
			var dawn_a := 1.0 - absf(hr - 6.8) / 2.2
			var eve_a := 1.0 - absf(hr - 18.2) / 2.4
			_amber = clampf(maxf(dawn_a, eve_a), 0.0, 1.0) * 0.65
			_mist = 0.12 if hr < 8.5 else 0.04

	_atmosphere_mat.set_shader_parameter("company", km_to_px(company_pos))
	_atmosphere_mat.set_shader_parameter("sight", company_sight_km * (CELL_PX / maxf(0.01, world.km_per_cell)))
	_atmosphere_mat.set_shader_parameter("dusk", _dusk)
	_atmosphere_mat.set_shader_parameter("amber", _amber)
	_atmosphere_mat.set_shader_parameter("mist", _mist)
	_atmosphere_mat.set_shader_parameter("atlas", not show_fog)


func _rebuild_knowledge_texture() -> void:
	var w := world.width
	var h := world.height
	var img := Image.create(w, h, false, Image.FORMAT_L8)
	for y in h:
		for x in w:
			var seen := explored.size() == w * h and explored[y * w + x] == 1
			img.set_pixel(x, y, Color(1, 1, 1) if seen else Color(0, 0, 0))
	if _knowledge_tex == null or _knowledge_tex.get_width() != w or _knowledge_tex.get_height() != h:
		_knowledge_tex = ImageTexture.create_from_image(img)
	else:
		_knowledge_tex.update(img)
	_atmosphere_mat.set_shader_parameter("knowledge", _knowledge_tex)


func _visible_world_rect() -> Rect2:
	var vp := get_viewport_rect().size
	var xform := get_canvas_transform().affine_inverse()
	var tl := xform * Vector2.ZERO
	var br := xform * vp
	return Rect2(tl, br - tl).grow(CELL_PX * 2.0)


func _cull_chunks() -> void:
	var vis := _visible_world_rect()
	var shown := 0
	for ch in _chunks:
		var is_vis := vis.intersects(ch.rect)
		(ch.sprite as Sprite2D).visible = is_vis
		if is_vis:
			shown += 1
	last_visible_chunks = shown


func _draw() -> void:
	if world == null:
		return
	var vis := _visible_world_rect()

	_draw_water_glints(vis)
	_draw_discovered_hidden_paths()
	_draw_subregion_cartography()
	_draw_routes()
	_draw_night_hearths(vis)
	_draw_ambient_entities(vis)
	_draw_company()
	_draw_site_markers_and_labels(vis)
	if weather_mood == "rain":
		_draw_rain(vis)
	draw_rect(Rect2(Vector2.ZERO, world_size_px()), Color("6d5d40"), false, 3.0)


func _draw_water_glints(vis: Rect2) -> void:
	if trace == null or trace.stream_points.size() < 2:
		return
	var pts := trace.stream_points
	var n := pts.size()
	for i in mini(110, n / 3):
		var u := fmod(float(i) * 43.0 + _time * 5.2, float(n - 1))
		var k := int(u)
		var p := pts[k].lerp(pts[mini(n - 1, k + 1)], u - float(k)) + Vector2(sin(float(i) * 71.0) * 5.0, cos(float(i) * 33.0) * 3.0)
		if not vis.has_point(p):
			continue
		var flow := (pts[mini(n - 1, k + 1)] - pts[k]).normalized()
		var a := (0.18 + 0.14 * sin(_time * 2.2 + float(i))) * (1.0 - _dusk * 0.65)
		draw_line(p, p + flow * (5.0 + float(i % 5)), Color(0.76, 0.94, 0.92, a), 1.5, true)


func _draw_discovered_hidden_paths() -> void:
	for c: Vector2i in world.hidden_cells:
		var hp: Dictionary = world.hidden_cells[c]
		if not open_paths.has(hp.id):
			continue
		var ctr := km_to_px(world.cell_center_km(c))
		for o in [-11.0, 0.0, 11.0]:
			draw_circle(ctr + Vector2(o, o * 0.35), 3.0, Color(0.18, 0.15, 0.10, 0.7))
			draw_circle(ctr + Vector2(o, o * 0.35), 2.1, Color("e3cc8c"))


func _draw_subregion_cartography() -> void:
	# Subtle serif cartographic labels visible in regional overview, fading gently when deeply zoomed in
	var alpha := clampf(1.25 - camera_zoom * 0.65, 0.14, 0.40)
	var f_title := WorldAssets.font_title()
	for sr in world.subregions:
		var b: Array = sr.bounds_km
		var center := km_to_px(Vector2((float(b[0]) + float(b[2])) * 0.5, float(b[1]) + 2.4))
		for s in world.settlements:
			var sp := km_to_px(world.site_pos_km(s.id))
			if center.distance_to(sp) < 135.0:
				center.y += 56.0
		var title := world.localized_name(sr, lang).to_upper()
		var fsz := 20 if camera_zoom < 0.85 else 16
		var sz := f_title.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz)
		var pos := center - Vector2(sz.x * 0.5, 0.0)
		draw_string(f_title, pos + Vector2(1.5, 1.5), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(0.05, 0.04, 0.03, alpha * 0.95))
		draw_string(f_title, pos, title, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(0.95, 0.90, 0.76, alpha))


func _draw_routes() -> void:
	if hover_preview.get("reachable", false):
		var pts: Array = hover_preview.get("points", [])
		if not pts.is_empty():
			var prev := km_to_px(company_pos)
			for i in pts.size():
				var nxt := km_to_px(pts[i])
				draw_dashed_line(prev, nxt, Color(0.96, 0.89, 0.70, 0.72), 2.6, 8.0)
				prev = nxt
			draw_circle(prev, 6.0, Color(0.12, 0.10, 0.07, 0.75))
			draw_arc(prev, 7.5, 0.0, TAU, 18, COL_GOLD, 2.0)

	if not active_path.is_empty():
		var prev := km_to_px(company_pos)
		for pt in active_path:
			var nxt := km_to_px(pt)
			draw_line(prev, nxt, Color(0.14, 0.11, 0.07, 0.55), 5.2, true)
			draw_dashed_line(prev, nxt, COL_GOLD, 2.8, 9.0)
			prev = nxt
		draw_circle(prev, 5.5, COL_GOLD)


func _draw_night_hearths(vis: Rect2) -> void:
	if _dusk <= 0.15:
		return
	var light_tex := WorldAssets.tex("light")
	if light_tex == null:
		return
	for s in world.all_sites:
		var sid := str(s.id)
		if show_fog and str(site_intel.get(sid, "unknown")) != "known":
			continue
		if not (str(s.kind) in ["village", "castro", "fort", "depot"]):
			continue
		var p := km_to_px(world.site_pos_km(sid)) + Vector2(0, -4.0)
		if not vis.has_point(p):
			continue
		var flicker := 0.84 + 0.14 * sin(_time * 4.8 + p.x * 0.07)
		draw_texture_rect(light_tex, Rect2(p - Vector2(22, 22), Vector2(44, 44)), false, Color(1.0, 0.86, 0.58, 0.65 * flicker * _dusk))
		draw_circle(p, 2.4, Color(1.0, 0.78, 0.34, _dusk))


func _draw_actor(sheet_kind: String, role_row: int, p: Vector2, scale_f: float, moving: bool, left: bool, phase: float, tint := Color.WHITE) -> void:
	var sheet := WorldAssets.tex("civil32" if sheet_kind == "civil" else "people32")
	if sheet == null:
		return
	var frame := (int(phase) + role_row) % 8 if moving else WorldAssets.FRAME_IDLE
	var src := Rect2(Vector2(frame * WorldAssets.CELL_W, role_row * 4 * WorldAssets.CELL_H), Vector2(WorldAssets.CELL_W, WorldAssets.CELL_H))
	var dst := Rect2((-Vector2(36, 53) * scale_f).round(), (Vector2(72, 56) * scale_f).round())
	var shad := WorldAssets.tex("shadow")
	if shad != null:
		draw_texture_rect(shad, Rect2(p + Vector2(-14 * scale_f, -4 * scale_f), Vector2(28 * scale_f, 12 * scale_f)), false, Color(1, 1, 1, 0.55 * tint.a))
	draw_set_transform(p.round(), 0.0, Vector2(-1.0 if left else 1.0, 1.0))
	draw_texture_rect_region(sheet, dst, src, tint)
	draw_set_transform(Vector2.ZERO)


func _draw_ambient_entities(vis: Rect2) -> void:
	var sky_tint := Color.WHITE.lerp(Color(0.70, 0.79, 0.91, 1.0), _dusk)
	var phase := _time * 7.5
	var basket_tex := WorldAssets.tex("basket")
	var trav_tex := WorldAssets.tex("travellers")

	for e in ambient_entities:
		var pos_km: Vector2 = e.pos
		if show_fog and pos_km.distance_to(company_pos) > company_sight_km + 2.2:
			continue
		var at := km_to_px(pos_km)
		if not vis.has_point(at):
			continue
		var moving: bool = bool(e.get("moving", false))
		var left: bool = bool(e.get("facing_left", false))
		var dir := -1.0 if left else 1.0
		var kind := str(e.kind)

		match kind:
			"merchant":
				# Civilian trader: ox with twin pannier baskets, cloaked elder with staff, porter with sack (zero weapons!)
				_draw_actor("people", WorldAssets.ROLE_ROW["boi"], at + Vector2(-10 * dir, 0), 0.72, moving, left, phase, sky_tint)
				if basket_tex != null:
					draw_texture_rect(basket_tex, Rect2(at + Vector2(-17 * dir - 6, -21), Vector2(13, 13)), false, sky_tint)
					draw_texture_rect(basket_tex, Rect2(at + Vector2(-4 * dir - 6, -21), Vector2(13, 13)), false, sky_tint)
				_draw_actor("civil", WorldAssets.CIVIL_ROW["anciao"], at + Vector2(15 * dir, 6), 0.74, moving, left, phase + 1.0, sky_tint)
				_draw_actor("civil", WorldAssets.CIVIL_ROW["carregador"], at + Vector2(-2 * dir, 13), 0.72, moving, left, phase + 2.0, sky_tint)
			"convoy":
				# Roman supply convoy: ox-drawn cart, cargo basket, escorting legionary
				_draw_actor("people", WorldAssets.ROLE_ROW["carroca"], at + Vector2(-14 * dir, 7), 0.78, moving, left, phase, sky_tint)
				_draw_actor("people", WorldAssets.ROLE_ROW["boi"], at + Vector2(9 * dir, 7), 0.72, moving, left, phase, sky_tint)
				_draw_actor("people", WorldAssets.ROLE_ROW["legionario"], at + Vector2(-8 * dir, 15), 0.62, moving, left, phase + 1.5, sky_tint)
				if basket_tex != null:
					draw_texture_rect(basket_tex, Rect2(at + Vector2(-14 * dir - 7, -18), Vector2(14, 14)), false, sky_tint)
				_draw_count_pip(at + Vector2(22, -20), str(int(e.men)), COL_ROMAN)
			"patrol":
				# Roman military patrol: marching legionary + velite + subtle count badge
				_draw_actor("people", WorldAssets.ROLE_ROW["velite"], at + Vector2(-9 * dir, 2), 0.70, moving, left, phase, sky_tint)
				_draw_actor("people", WorldAssets.ROLE_ROW["legionario"], at + Vector2(9 * dir, 9), 0.72, moving, left, phase + 2.0, sky_tint)
				_draw_count_pip(at + Vector2(20, -18), str(int(e.men)), COL_ROMAN)
			"bandit":
				# Earth-worn Lusitanian outlaws
				var worn := Color(0.86, 0.72, 0.56, 1.0) * sky_tint
				_draw_actor("people", WorldAssets.ROLE_ROW["lanceiro"], at + Vector2(-10 * dir, 1), 0.68, moving, left, phase, worn)
				_draw_actor("people", WorldAssets.ROLE_ROW["espadeiro"], at + Vector2(6 * dir, 8), 0.70, moving, left, phase + 1.0, worn)
				_draw_actor("people", WorldAssets.ROLE_ROW["fundeiro"], at + Vector2(15 * dir, -2), 0.66, moving, left, phase + 2.5, worn)
			"travellers":
				if trav_tex != null:
					for i in 3:
						var src := Rect2((2 * (i % 2) + ((int(_time * 4.0) + i) % 2 if moving else 0)) * 14, 0, 14, 22)
						var sz := Vector2(12, 19) if i == 1 else Vector2(15, 23)
						draw_texture_rect_region(trav_tex, Rect2((at + Vector2(-15 + i * 13, i * 3) - sz * 0.5).round(), sz), src, sky_tint)


func _draw_count_pip(p: Vector2, text: String, trim: Color) -> void:
	var f := WorldAssets.font_body_bold()
	var fsz := 12
	var w := ceilf(f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x)
	var rect := Rect2(p.x - w * 0.5 - 5.0, p.y - fsz, w + 10.0, fsz + 5.0)
	draw_rect(rect, COL_TAG_BG, true)
	draw_rect(rect, Color(trim, 0.75), false, 1.0)
	draw_string(f, Vector2(rect.position.x + 5.0, rect.end.y - 4.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, COL_INK)


func _draw_company() -> void:
	var at := km_to_px(company_pos)
	var sky_tint := Color.WHITE.lerp(Color(0.75, 0.83, 0.94, 1.0), _dusk)
	var phase := _time * 8.0

	# Grounded shadow + restrained golden arc under feet (no huge permanent tactical ring!)
	var shad := WorldAssets.tex("shadow")
	if shad != null:
		draw_texture_rect(shad, Rect2(at - Vector2(36, 20), Vector2(72, 44)), false, Color(1, 1, 1, 0.72))
	draw_arc(at + Vector2(0, 6), 22.0, 0.25, PI - 0.25, 20, Color(0.10, 0.08, 0.04, 0.85), 4.0, true)
	draw_arc(at + Vector2(0, 6), 22.0, 0.25, PI - 0.25, 20, COL_GOLD, 1.8, true)

	# Viriato flanked by a spearman and swordsman
	_draw_actor("people", WorldAssets.ROLE_ROW["lanceiro"], at + Vector2(-17, 5), 0.78, company_moving, company_facing_left, phase + 1.0, sky_tint)
	_draw_actor("people", WorldAssets.ROLE_ROW["espadeiro"], at + Vector2(17, 7), 0.76, company_moving, company_facing_left, phase + 2.5, sky_tint)
	_draw_actor("people", WorldAssets.ROLE_ROW["viriato"], at + Vector2(0, 14), 1.02, company_moving, company_facing_left, phase, sky_tint)

	# Fluttering Lusitanian golden pennant (locates company instantly at any zoom)
	draw_line(at + Vector2(-4, -10), at + Vector2(-4, -42), Color("4f3622"), 2.2)
	draw_colored_polygon(PackedVector2Array([
		at + Vector2(-3, -42),
		at + Vector2(16, -37 + sin(_time * 4.5) * 1.8),
		at + Vector2(-3, -31)
	]), COL_GOLD)

	# Rest campfire when halted
	if not company_moving:
		var fire := WorldAssets.tex("fire")
		if fire != null:
			draw_texture_rect(fire, Rect2(at + Vector2(18, 2), Vector2(16, 16)), false)


func _draw_site_markers_and_labels(vis: Rect2) -> void:
	# LOD zoom rules: at wide regional overview, prioritize settlements & Roman camps so labels never clutter;
	# fade in exploration POIs smoothly as player zooms toward local view.
	var poi_alpha := smoothstep(0.78, 0.96, camera_zoom)
	var f_body := WorldAssets.font_body_bold()
	var f_title := WorldAssets.font_title()

	for s in world.all_sites:
		var sid := str(s.id)
		var intel := str(site_intel.get(sid, "unknown"))
		if intel == "unknown" and show_fog:
			continue
		var p := km_to_px(world.site_pos_km(sid))
		if not vis.has_point(p):
			continue
		var known := intel == "known" or not show_fog
		var cat := str(s.get("site_category", ""))

		if sid == selected_site_id:
			draw_arc(p + Vector2(0, -10), 34.0, 0.0, TAU, 32, Color(0.12, 0.10, 0.06, 0.8), 4.0, true)
			draw_arc(p + Vector2(0, -10), 34.0, 0.0, TAU, 32, COL_GOLD, 1.8, true)

		if not known:
			# Rumoured site: restrained cartographic marker, no architecture leaked
			draw_circle(p, 11.0, Color(0.08, 0.07, 0.055, 0.80))
			draw_arc(p, 11.0, 0.0, TAU, 18, Color(COL_GOLD, 0.65), 1.3, true)
			draw_string(f_title, p + Vector2(-4.5, 5.5), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(COL_GOLD, 0.9))
			if cat != "poi" or poi_alpha > 0.35 or sid == selected_site_id:
				_draw_tag(p + Vector2(0, 26), world.localized_name(s, lang), Color(COL_INK_DIM, 0.78), Color.TRANSPARENT, false)
			continue

		if cat == "poi" and poi_alpha < 0.12 and sid != selected_site_id:
			continue

		var dot := Color.TRANSPARENT
		var is_major := false
		if cat == "settlement":
			is_major = str(s.kind) == "castro"
			dot = COL_GOLD if is_major else Color("8cb263")
		elif cat == "roman":
			is_major = str(s.kind) == "fort"
			dot = COL_ROMAN
		else:
			dot = Color("cfa255")

		var lbl_alpha := 1.0 if (cat != "poi" or sid == selected_site_id) else poi_alpha
		var tint := COL_GOLD if sid == selected_site_id else Color(COL_INK, lbl_alpha)
		var y_off := 28.0 if cat == "poi" else 34.0
		_draw_tag(p + Vector2(0, y_off), world.localized_name(s, lang), tint, Color(dot, lbl_alpha), is_major)


func _draw_tag(p: Vector2, label: String, tint: Color, dot: Color, is_major: bool) -> void:
	var font := WorldAssets.font_title() if is_major else WorldAssets.font_body_bold()
	# Scale font gently inversely with zoom so labels stay crisp from overview to max zoom
	var base_sz := 14.0 if is_major else 13.5
	var fsz := clampi(roundi(base_sz / clampf(camera_zoom, 0.65, 1.45)), 11, 19)
	var w := ceilf(font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x)
	var pad_dot := 12.0 if dot.a > 0.05 else 0.0
	var rect := Rect2(roundf(p.x - (w + pad_dot) * 0.5 - 6.0), roundf(p.y - fsz - 2.0), w + pad_dot + 12.0, fsz + 7.0)
	draw_rect(rect, Color(COL_TAG_BG.r, COL_TAG_BG.g, COL_TAG_BG.b, COL_TAG_BG.a * tint.a), true)
	draw_rect(rect, Color(COL_TAG_TRIM.r, COL_TAG_TRIM.g, COL_TAG_TRIM.b, 0.68 * tint.a), false, 1.0)
	if pad_dot > 0.0:
		draw_circle(Vector2(rect.position.x + 8.5, rect.position.y + rect.size.y * 0.5), 3.6, dot)
	draw_string(font, Vector2(rect.position.x + 6.0 + pad_dot, rect.end.y - 5.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, tint)


func _draw_rain(vis: Rect2) -> void:
	for i in 220:
		var rx := vis.position.x + fposmod(float(i) * 373.0 - _time * 115.0, maxf(1.0, vis.size.x))
		var ry := vis.position.y + fposmod(float(i) * 197.0 + _time * 410.0, maxf(1.0, vis.size.y))
		draw_line(Vector2(rx, ry), Vector2(rx - 4.0, ry + 14.0), Color(0.78, 0.86, 0.96, 0.25), 1.2)
