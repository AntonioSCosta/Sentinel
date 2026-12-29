class_name MapCanvas
extends Node2D
## R7-B Sombre Historical Cartographic Renderer.
## Consumes WorldDefinition (zero hardcoded dimensions) and bakes static terrain relief,
## organic woodland groves, granite mountain silhouettes, and smooth spline rivers/roads
## ONCE into chunked ImageTextures (16x16 km chunks) with viewport culling — avoiding
## unnecessary continuous updates for invisible static map elements.

const CELL_PX := 36.0
const BAKE_SUB := 4         ## 4 px per km in baked static chunks (fast bake, smooth topographic interpolation)
const CHUNK_CELLS := 16     ## 16x16 km static texture chunks for frustum culling

const COL_PLAIN     := Color("585e43")
const COL_PLAIN_DRY := Color("696446")
const COL_HILLS     := Color("6d6347")
const COL_MOUNTAIN  := Color("696860")
const COL_PEAK      := Color("878479")
const COL_FOREST    := Color("2f3e29")
const COL_REFUGE    := Color("243322")
const COL_RIVER     := Color("274857")
const COL_RIVER_RIM := Color("495a50")
const COL_FORD      := Color("978766")
const COL_BRIDGE    := Color("b5a88d")
const COL_ROAD      := Color("9b8d70")
const COL_TRACK     := Color("7d6f54")
const COL_INK       := Color("ebe2cc")
const COL_INK_DIM   := Color("b5aa92")
const COL_GOLD      := Color("d8b764")
const COL_ROMAN     := Color("b84337")
const COL_LUS       := Color("7fa25a")
const COL_POI       := Color("c99e55")
const COL_MERCHANT  := Color("d4a44f")
const COL_BANDIT    := Color("8f5c4a")
const COL_FOG_UNEXP := Color(0.085, 0.09, 0.08, 0.72)

var world: WorldDefinition
var lang := "en"
var company_pos := Vector2.ZERO
var company_sight_km := 4.5
var active_path: Array[Vector2] = []
var hover_preview: Dictionary = {}
var site_intel: Dictionary = {}
var open_paths: Dictionary = {}
var explored: PackedByteArray = PackedByteArray()
var ambient_entities: Array[Dictionary] = []
var selected_site_id := ""
var show_fog := true

var _chunks: Array[Dictionary] = []     ## [{rect: Rect2, tex: ImageTexture}]
var _river_splines: Array[PackedVector2Array] = []
var _road_splines: Array[Dictionary] = []
var _fog_tex: ImageTexture
var _fog_dirty := true
var _font: Font
var _time := 0.0
var last_bake_ms := 0.0


func _ready() -> void:
	_font = ThemeDB.fallback_font


func setup(p_world: WorldDefinition) -> void:
	world = p_world
	var t0 := Time.get_ticks_usec()
	_precompute_splines()
	_bake_static_chunks()
	last_bake_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	_fog_dirty = true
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
	_fog_dirty = true
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	if _fog_dirty and world != null:
		_rebuild_fog_texture()
		_fog_dirty = false
	queue_redraw()


func _precompute_splines() -> void:
	_river_splines.clear()
	for rv in world.rivers:
		var pts := _catmull_rom_waypoints(rv.get("waypoints", []), 6)
		if pts.size() >= 2:
			_river_splines.append(pts)
	_road_splines.clear()
	for rd in world.roads:
		var pts := _catmull_rom_waypoints(rd.get("waypoints", []), 5)
		if pts.size() >= 2:
			_road_splines.append({"kind": str(rd.kind), "pts": pts})


func _catmull_rom_waypoints(wps: Array, subdiv: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	if wps.size() < 2:
		return out
	var ctrl: Array[Vector2] = []
	for wp in wps:
		ctrl.append((Vector2(float(wp[0]), float(wp[1])) + Vector2(0.5, 0.5)) * CELL_PX)
	for i in range(ctrl.size() - 1):
		var p0 := ctrl[maxi(0, i - 1)]
		var p1 := ctrl[i]
		var p2 := ctrl[i + 1]
		var p3 := ctrl[mini(ctrl.size() - 1, i + 2)]
		for s in subdiv:
			var t := float(s) / float(subdiv)
			var t2 := t * t
			var t3 := t2 * t
			var pt := 0.5 * (
				(2.0 * p1) +
				(-p0 + p2) * t +
				(2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 +
				(-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
			)
			out.append(pt)
	out.append(ctrl[-1])
	return out


## Bakes terrain relief, organic woodland canopies, and shaded granite ridges into static 16x16 km chunks once.
func _bake_static_chunks() -> void:
	_chunks.clear()
	var w := world.width
	var h := world.height
	# Precompute per-cell hillshade once (avoids 5x elevation lookups per sub-pixel)
	var shades := PackedFloat32Array()
	shades.resize(w * h)
	for y in h:
		for x in w:
			var el := world.elevation_at(Vector2i(maxi(0, x - 1), y))
			var er := world.elevation_at(Vector2i(mini(w - 1, x + 1), y))
			var eu := world.elevation_at(Vector2i(x, maxi(0, y - 1)))
			var ed := world.elevation_at(Vector2i(x, mini(h - 1, y + 1)))
			shades[y * w + x] = clampf(1.0 - ((er - el) * 0.55 + (ed - eu) * 0.55) * 1.4, 0.72, 1.24)

	var cx_count := ceili(float(w) / float(CHUNK_CELLS))
	var cy_count := ceili(float(h) / float(CHUNK_CELLS))
	for cy in cy_count:
		for cx in cx_count:
			var x0 := cx * CHUNK_CELLS
			var y0 := cy * CHUNK_CELLS
			var cw := mini(CHUNK_CELLS, w - x0)
			var ch := mini(CHUNK_CELLS, h - y0)
			var tex := _bake_chunk_texture(x0, y0, cw, ch, shades)
			_chunks.append({
				"rect": Rect2(Vector2(x0, y0) * CELL_PX, Vector2(cw, ch) * CELL_PX),
				"tex": tex,
			})


func _bake_chunk_texture(x0: int, y0: int, cw: int, ch: int, shades: PackedFloat32Array) -> ImageTexture:
	var pw := cw * BAKE_SUB
	var ph := ch * BAKE_SUB
	var bytes := PackedByteArray()
	bytes.resize(pw * ph * 4)
	var w := world.width
	var h := world.height
	var inv_w := 1.0 / maxf(1.0, float(w))
	var inv_h := 1.0 / maxf(1.0, float(h))
	var inv_sub := 1.0 / float(BAKE_SUB)

	for py in ph:
		var wy := float(y0) + (float(py) + 0.5) * inv_sub
		var gy := clampi(floori(wy), 0, h - 1)
		var y1 := mini(h - 1, gy + 1)
		var fy := clampf(wy - float(gy), 0.0, 1.0)
		for px in pw:
			var wx := float(x0) + (float(px) + 0.5) * inv_sub
			var gx := clampi(floori(wx), 0, w - 1)
			var x1 := mini(w - 1, gx + 1)
			var fx := clampf(wx - float(gx), 0.0, 1.0)

			var kind := world.kind_at(Vector2i(gx, gy))
			var i00 := gy * w + gx
			var i10 := gy * w + x1
			var i01 := y1 * w + gx
			var i11 := y1 * w + x1
			var elev := lerpf(lerpf(world.elevation[i00], world.elevation[i10], fx), lerpf(world.elevation[i01], world.elevation[i11], fx), fy)
			var shade := lerpf(lerpf(shades[i00], shades[i10], fx), lerpf(shades[i01], shades[i11], fx), fy)
			var grain := (WorldRng.hash2d(world.seed_value, x0 * BAKE_SUB + px, y0 * BAKE_SUB + py, 19) - 0.5) * 0.045

			var dry := clampf(wx * inv_w * 0.45 + wy * inv_h * 0.55, 0.0, 1.0)
			var r := lerpf(COL_PLAIN.r, COL_PLAIN_DRY.r, dry)
			var g := lerpf(COL_PLAIN.g, COL_PLAIN_DRY.g, dry)
			var b := lerpf(COL_PLAIN.b, COL_PLAIN_DRY.b, dry)
			match kind:
				"hills":
					var t := clampf((elev - 0.49) * 2.4, 0.0, 1.0)
					r = lerpf(COL_HILLS.r, COL_MOUNTAIN.r, t)
					g = lerpf(COL_HILLS.g, COL_MOUNTAIN.g, t)
					b = lerpf(COL_HILLS.b, COL_MOUNTAIN.b, t)
				"mountain":
					var t := clampf((elev - 0.72) * 3.5, 0.0, 1.0)
					r = lerpf(COL_MOUNTAIN.r, COL_PEAK.r, t)
					g = lerpf(COL_MOUNTAIN.g, COL_PEAK.g, t)
					b = lerpf(COL_MOUNTAIN.b, COL_PEAK.b, t)
				"forest":
					var canopy := WorldRng.hash2d(world.seed_value, x0 * BAKE_SUB + px, y0 * BAKE_SUB + py, 83)
					var dark := 0.74 if canopy > 0.55 else 1.0
					r = COL_FOREST.r * dark
					g = COL_FOREST.g * dark
					b = COL_FOREST.b * dark
				"refuge":
					r = COL_REFUGE.r
					g = COL_REFUGE.g
					b = COL_REFUGE.b
				"river":
					r = lerpf(COL_RIVER_RIM.r, COL_PLAIN.r, 0.5)
					g = lerpf(COL_RIVER_RIM.g, COL_PLAIN.g, 0.5)
					b = lerpf(COL_RIVER_RIM.b, COL_PLAIN.b, 0.5)
				"ford":
					r = COL_FORD.r; g = COL_FORD.g; b = COL_FORD.b
				"bridge":
					r = COL_BRIDGE.r; g = COL_BRIDGE.g; b = COL_BRIDGE.b
				"road":
					r = lerpf(r, COL_ROAD.r, 0.45); g = lerpf(g, COL_ROAD.g, 0.45); b = lerpf(b, COL_ROAD.b, 0.45)
				"track":
					r = lerpf(r, COL_TRACK.r, 0.35); g = lerpf(g, COL_TRACK.g, 0.35); b = lerpf(b, COL_TRACK.b, 0.35)

			r = clampf(r * shade + grain, 0.0, 1.0)
			g = clampf(g * shade + grain, 0.0, 1.0)
			b = clampf(b * shade + grain, 0.0, 1.0)
			if elev > 0.36:
				var contour := absf(fmod(elev * 13.0, 1.0) - 0.5)
				if contour > 0.465:
					r *= 0.87; g *= 0.87; b *= 0.87

			var off := (py * pw + px) * 4
			bytes[off] = int(r * 255.0)
			bytes[off + 1] = int(g * 255.0)
			bytes[off + 2] = int(b * 255.0)
			bytes[off + 3] = 255

	var img := Image.create_from_data(pw, ph, false, Image.FORMAT_RGBA8, bytes)
	return ImageTexture.create_from_image(img)


func _rebuild_fog_texture() -> void:
	var img := Image.create(world.width, world.height, false, Image.FORMAT_RGBA8)
	for y in world.height:
		for x in world.width:
			var seen := explored.size() == world.width * world.height and explored[y * world.width + x] == 1
			img.set_pixel(x, y, Color(0, 0, 0, 0) if seen else COL_FOG_UNEXP)
	_fog_tex = ImageTexture.create_from_image(img)


func _visible_world_rect() -> Rect2:
	var vp := get_viewport_rect().size
	var xform := get_canvas_transform().affine_inverse()
	var tl := xform * Vector2.ZERO
	var br := xform * vp
	return Rect2(tl, br - tl).grow(CELL_PX * 2.0)


func _draw() -> void:
	if world == null:
		return
	var map_rect := Rect2(Vector2.ZERO, world_size_px())
	var vis := _visible_world_rect()

	# 1. Draw ONLY visible static chunks (zero continuous work for offscreen static terrain)
	for ch in _chunks:
		var r: Rect2 = ch.rect
		if vis.intersects(r):
			draw_texture_rect(ch.tex, r, false)

	# 2. Smooth spline rivers, roads, and crossings
	_draw_waterways_and_roads()
	_draw_subregion_watermarks()
	_draw_hidden_paths()

	# 3. Exploration fog veil
	if show_fog and _fog_tex != null:
		draw_texture_rect(_fog_tex, map_rect, false)

	# 4. Dynamic routes, ambient entities, sites, and Viriato's company
	_draw_routes()
	_draw_ambient_entities()
	_draw_sites()
	_draw_company()
	draw_rect(map_rect, Color("4a4335"), false, 3.0)


func _draw_waterways_and_roads() -> void:
	for pts in _river_splines:
		draw_polyline(pts, Color("1d3743"), 13.5, true)
		draw_polyline(pts, Color("2f5769"), 7.8, true)
		draw_polyline(pts, Color(0.46, 0.64, 0.72, 0.35), 2.0, true)

	for rd in _road_splines:
		var pts: PackedVector2Array = rd.pts
		if str(rd.kind) == "road":
			draw_polyline(pts, Color("41392b"), 7.2, true)
			draw_polyline(pts, Color("b2a282"), 3.6, true)
		else:
			draw_polyline(pts, Color("4b4232"), 4.2, true)
			draw_polyline(pts, Color("86785c"), 2.0, true)

	for cr in world.crossings:
		if bool(cr.get("hidden", false)):
			continue
		var p := km_to_px(world.cell_center_km(Vector2i(int(cr.cell[0]), int(cr.cell[1]))))
		if str(cr.kind) == "bridge":
			draw_rect(Rect2(p - Vector2(12, 5.5), Vector2(24, 11)), COL_BRIDGE, true)
			draw_rect(Rect2(p - Vector2(12, 5.5), Vector2(24, 11)), Color("362e22"), false, 1.6)
		else:
			draw_circle(p, 8.5, COL_FORD)
			draw_arc(p, 8.5, 0.0, TAU, 16, Color("453c2b"), 1.3)


func _draw_subregion_watermarks() -> void:
	for sr in world.subregions:
		var b: Array = sr.bounds_km
		var center := km_to_px(Vector2((float(b[0]) + float(b[2])) * 0.5, float(b[1]) + 1.3))
		var title := world.localized_name(sr, lang).to_upper()
		var sz := _font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
		draw_string(_font, center - Vector2(sz.x * 0.5, 0.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.88, 0.84, 0.72, 0.24))


func _draw_hidden_paths() -> void:
	for c: Vector2i in world.hidden_cells:
		var hp: Dictionary = world.hidden_cells[c]
		if not open_paths.has(hp.id):
			continue
		var p := km_to_px(world.cell_center_km(c))
		draw_circle(p, 4.5, Color(0.84, 0.72, 0.40, 0.72))
		draw_arc(p, 7.5, 0.0, TAU, 14, COL_GOLD, 1.3)


func _draw_routes() -> void:
	if hover_preview.get("reachable", false):
		var pts: Array = hover_preview.get("points", [])
		if not pts.is_empty():
			var prev := km_to_px(company_pos)
			for i in pts.size():
				var nxt := km_to_px(pts[i])
				if i % 2 == 0:
					draw_line(prev, nxt, Color(0.92, 0.86, 0.68, 0.66), 2.3, true)
				prev = nxt
			draw_arc(km_to_px(pts[-1]), 7.5, 0.0, TAU, 18, Color(0.92, 0.86, 0.68, 0.78), 1.6)

	if not active_path.is_empty():
		var poly := PackedVector2Array([km_to_px(company_pos)])
		for pt in active_path:
			poly.append(km_to_px(pt))
		draw_polyline(poly, COL_GOLD, 3.0, true)
		draw_circle(poly[-1], 5.0, COL_GOLD)


func _draw_ambient_entities() -> void:
	for e in ambient_entities:
		var pos_km: Vector2 = e.pos
		if show_fog and pos_km.distance_to(company_pos) > company_sight_km + 2.5:
			continue
		var p := km_to_px(pos_km)
		match str(e.kind):
			"merchant":
				# Civilian merchant & pack animal silhouette (no weapons/standards per R6C handoff)
				draw_circle(p, 5.5, Color("2d261a"))
				draw_arc(p, 5.5, 0.0, TAU, 14, COL_MERCHANT, 1.8)
				draw_rect(Rect2(p + Vector2(-4, -3), Vector2(8, 6)), COL_MERCHANT, true)
			"convoy":
				draw_rect(Rect2(p - Vector2(6, 4), Vector2(12, 8)), Color("4a2820"), true)
				draw_rect(Rect2(p - Vector2(6, 4), Vector2(12, 8)), COL_ROMAN, false, 1.6)
			"patrol":
				draw_circle(p, 5.0, Color("3c1814"))
				draw_arc(p, 5.0, 0.0, TAU, 12, COL_ROMAN, 1.8)
				draw_line(p, p + Vector2(0, -10), COL_INK, 1.4)
				draw_colored_polygon(PackedVector2Array([p + Vector2(0, -10), p + Vector2(6, -8), p + Vector2(0, -5)]), COL_ROMAN)
			"bandit":
				draw_colored_polygon(PackedVector2Array([p + Vector2(0, -5), p + Vector2(5, 4), p + Vector2(-5, 4)]), COL_BANDIT)


func _draw_sites() -> void:
	for s in world.all_sites:
		var sid := str(s.id)
		var intel := str(site_intel.get(sid, "unknown"))
		if intel == "unknown" and show_fog:
			continue
		var p := km_to_px(world.site_pos_km(sid))
		var known := intel == "known" or not show_fog
		var alpha := 1.0 if known else 0.58

		if sid == selected_site_id:
			draw_arc(p, 18.0, 0.0, TAU, 24, COL_GOLD, 2.2)

		var skind := str(s.kind)
		if skind == "castro":
			draw_circle(p, 11.5, Color(0.23, 0.21, 0.17, alpha))
			draw_arc(p, 11.5, 0.0, TAU, 20, Color(0.84, 0.78, 0.65, alpha), 2.3)
			draw_arc(p, 7.2, 0.0, TAU, 16, Color(0.65, 0.60, 0.49, alpha), 1.2)
			draw_circle(p + Vector2(-2.5, -1.5), 2.4, Color(0.79, 0.64, 0.44, alpha))
			draw_circle(p + Vector2(2.8, 1.8), 2.4, Color(0.79, 0.64, 0.44, alpha))
		elif skind == "village":
			draw_circle(p, 8.8, Color(0.21, 0.23, 0.17, alpha))
			draw_arc(p, 8.8, 0.0, TAU, 16, Color(COL_LUS.r, COL_LUS.g, COL_LUS.b, alpha), 1.9)
			draw_circle(p + Vector2(-2.5, 0.5), 2.4, Color(0.83, 0.70, 0.50, alpha))
			draw_circle(p + Vector2(2.5, -1.5), 2.2, Color(0.83, 0.70, 0.50, alpha))
		elif skind in ["fort", "depot"]:
			var rect := Rect2(p - Vector2(9.5, 7), Vector2(19, 14))
			draw_rect(rect, Color(0.32, 0.14, 0.12, alpha), true)
			draw_rect(rect, Color(COL_ROMAN.r, COL_ROMAN.g, COL_ROMAN.b, alpha), false, 2.2)
			draw_line(p + Vector2(0, -13), p + Vector2(0, 0), Color(0.9, 0.85, 0.72, alpha), 1.5)
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -13), p + Vector2(8, -10), p + Vector2(0, -7)]), Color(COL_ROMAN.r, COL_ROMAN.g, COL_ROMAN.b, alpha))
		else:
			draw_colored_polygon(PackedVector2Array([
				p + Vector2(0, -7), p + Vector2(7, 0), p + Vector2(0, 7), p + Vector2(-7, 0)
			]), Color(COL_POI.r, COL_POI.g, COL_POI.b, alpha * 0.88))
			draw_polyline(PackedVector2Array([
				p + Vector2(0, -7), p + Vector2(7, 0), p + Vector2(0, 7), p + Vector2(-7, 0), p + Vector2(0, -7)
			]), Color(0.18, 0.15, 0.11, alpha), 1.4)

		var label := world.localized_name(s, lang) + ("" if known else " (?)")
		var label_pos := p + Vector2(-_font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x * 0.5, 24.0)
		draw_string(_font, label_pos + Vector2(1, 1), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.05, 0.05, 0.04, 0.88 * alpha))
		draw_string(_font, label_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(COL_INK.r, COL_INK.g, COL_INK.b, alpha) if known else Color(COL_INK_DIM.r, COL_INK_DIM.g, COL_INK_DIM.b, alpha))


func _draw_company() -> void:
	var p := km_to_px(company_pos)
	var pulse := 1.0 + 0.05 * sin(_time * 4.0)
	draw_arc(p, company_sight_km * (CELL_PX / maxf(0.01, world.km_per_cell)), 0.0, TAU, 48, Color(0.84, 0.76, 0.54, 0.20), 1.2)
	draw_circle(p + Vector2(0, 2), 9.5, Color(0.05, 0.05, 0.04, 0.55))
	draw_circle(p, 8.5 * pulse, Color("3c4e2d"))
	draw_arc(p, 8.5 * pulse, 0.0, TAU, 20, COL_GOLD, 2.2)
	draw_line(p + Vector2(0, 5), p + Vector2(0, -14), COL_INK, 2.0)
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -14), p + Vector2(11, -10), p + Vector2(0, -6)]), COL_GOLD)
