class_name MapCanvas
extends Node2D
## Sombre, historically restrained 2D cartographic renderer for SENTINEL's regional map.
## Bakes static terrain and elevation relief once into an ImageTexture (zero per-frame terrain work),
## updates the fog-of-war texture only when exploration changes, and draws dynamic sites, routes,
## and moving company markers cleanly on top.

const CELL_PX := 36.0
const BAKE_SUB := 6   ## pixels per km in baked terrain texture (smooth organic transitions, fast bake)

const COL_PLAIN     := Color("585e43")
const COL_PLAIN_DRY := Color("696548")
const COL_HILLS     := Color("6e6448")
const COL_MOUNTAIN  := Color("6c6b63")
const COL_PEAK      := Color("87847a")
const COL_FOREST    := Color("2f3d29")
const COL_REFUGE    := Color("263424")
const COL_RIVER     := Color("294857")
const COL_RIVER_RIM := Color("4b5c52")
const COL_FORD      := Color("918264")
const COL_BRIDGE    := Color("a69b84")
const COL_ROAD      := Color("96886d")
const COL_TRACK     := Color("7d7056")
const COL_INK       := Color("ebe2cc")
const COL_INK_DIM   := Color("b5aa92")
const COL_GOLD      := Color("d8b764")
const COL_ROMAN     := Color("b44236")
const COL_LUS       := Color("7fa25a")
const COL_POI       := Color("c69b54")
const COL_FOG_UNEXP := Color(0.09, 0.095, 0.085, 0.72)

var world: WorldPrototypeData
var company_pos := Vector2(6.5, 13.5)
var company_sight_km := 4.5
var active_path: Array[Vector2] = []
var hover_preview: Dictionary = {}
var site_intel: Dictionary = {}         ## id -> "unknown" | "rumoured" | "known"
var open_paths: Dictionary = {}         ## id -> true
var explored: PackedByteArray = PackedByteArray()
var selected_site_id := ""
var show_fog := true

var _terrain_tex: ImageTexture
var _fog_tex: ImageTexture
var _fog_dirty := true
var _font: Font
var _time := 0.0


func _ready() -> void:
	_font = ThemeDB.fallback_font


func setup(p_world: WorldPrototypeData) -> void:
	world = p_world
	_bake_terrain()
	_fog_dirty = true
	queue_redraw()


func world_size_px() -> Vector2:
	if world == null:
		return Vector2(1600, 900)
	return Vector2(float(world.width) * CELL_PX, float(world.height) * CELL_PX)


func km_to_px(km: Vector2) -> Vector2:
	return km * CELL_PX


func px_to_km(px: Vector2) -> Vector2:
	return px / CELL_PX


func mark_fog_dirty() -> void:
	_fog_dirty = true
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	if _fog_dirty and world != null:
		_rebuild_fog_texture()
		_fog_dirty = false
	queue_redraw()


func _bake_terrain() -> void:
	var w := world.width * BAKE_SUB
	var h := world.height * BAKE_SUB
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)

	for py in h:
		var wy := (float(py) + 0.5) / float(BAKE_SUB)
		var cy := clampi(floori(wy), 0, world.height - 1)
		for px in w:
			var wx := (float(px) + 0.5) / float(BAKE_SUB)
			var cx := clampi(floori(wx), 0, world.width - 1)
			var kind := world.kind_at(Vector2i(cx, cy))
			var elev := _sample_elev(wx, wy)
			var shade := _hillshade(wx, wy)
			var grain := (WorldRng.hash2d(world.seed_value, px, py, 19) - 0.5) * 0.055

			var col := COL_PLAIN.lerp(COL_PLAIN_DRY, clampf((wx / float(world.width)) * 0.5 + (wy / float(world.height)) * 0.5, 0.0, 1.0))
			match kind:
				"hills":
					col = COL_HILLS.lerp(COL_MOUNTAIN, clampf((elev - 0.50) * 2.5, 0.0, 1.0))
				"mountain":
					col = COL_MOUNTAIN.lerp(COL_PEAK, clampf((elev - 0.74) * 3.8, 0.0, 1.0))
				"forest":
					col = COL_FOREST
				"refuge":
					col = COL_REFUGE
				"river":
					col = COL_RIVER
				"ford":
					col = COL_FORD
				"bridge":
					col = COL_BRIDGE
				"road":
					col = COL_ROAD
				"track":
					col = COL_TRACK

			# Smooth organic shoreline / woodland edge blending
			if kind != "river":
				var near_water := false
				for dy in [-1, 0, 1]:
					for dx in [-1, 0, 1]:
						if world.kind_at(Vector2i(cx + dx, cy + dy)) == "river":
							near_water = true
				if near_water and kind in ["plain", "forest", "hills"]:
					col = col.lerp(COL_RIVER_RIM, 0.16)

			# Apply directional topographic hillshading and subtle contour lines
			if kind != "river":
				col = Color(
					clampf(col.r * shade + grain, 0.0, 1.0),
					clampf(col.g * shade + grain, 0.0, 1.0),
					clampf(col.b * shade + grain, 0.0, 1.0),
					1.0
				)
				var contour := absf(fmod(elev * 11.0, 1.0) - 0.5)
				if contour > 0.465 and elev > 0.35:
					col = col.darkened(0.11)
			else:
				var ripple := (WorldRng.hash2d(world.seed_value, px / 2, py, 29) - 0.5) * 0.06
				col = Color(clampf(col.r + ripple, 0.0, 1.0), clampf(col.g + ripple, 0.0, 1.0), clampf(col.b + ripple * 1.2, 0.0, 1.0), 1.0)

			img.set_pixel(px, py, col)

	_terrain_tex = ImageTexture.create_from_image(img)


func _sample_elev(wx: float, wy: float) -> float:
	var x0 := clampi(floori(wx - 0.5), 0, world.width - 1)
	var y0 := clampi(floori(wy - 0.5), 0, world.height - 1)
	var x1 := clampi(x0 + 1, 0, world.width - 1)
	var y1 := clampi(y0 + 1, 0, world.height - 1)
	var fx := clampf(wx - 0.5 - float(x0), 0.0, 1.0)
	var fy := clampf(wy - 0.5 - float(y0), 0.0, 1.0)
	var e00 := world.elevation_at(Vector2i(x0, y0))
	var e10 := world.elevation_at(Vector2i(x1, y0))
	var e01 := world.elevation_at(Vector2i(x0, y1))
	var e11 := world.elevation_at(Vector2i(x1, y1))
	return lerpf(lerpf(e00, e10, fx), lerpf(e01, e11, fx), fy)


func _hillshade(wx: float, wy: float) -> float:
	var dx := _sample_elev(wx + 0.5, wy) - _sample_elev(wx - 0.5, wy)
	var dy := _sample_elev(wx, wy + 0.5) - _sample_elev(wx, wy - 0.5)
	return clampf(1.0 - (dx * 0.95 + dy * 0.95) * 1.35, 0.72, 1.22)


func _rebuild_fog_texture() -> void:
	var img := Image.create(world.width, world.height, false, Image.FORMAT_RGBA8)
	for y in world.height:
		for x in world.width:
			var seen := explored.size() == world.width * world.height and explored[y * world.width + x] == 1
			img.set_pixel(x, y, Color(0, 0, 0, 0) if seen else COL_FOG_UNEXP)
	_fog_tex = ImageTexture.create_from_image(img)


func _draw() -> void:
	if world == null:
		return
	var map_rect := Rect2(Vector2.ZERO, world_size_px())
	if _terrain_tex != null:
		draw_texture_rect(_terrain_tex, map_rect, false)

	_draw_terrain_details()
	_draw_rivers_and_roads()
	_draw_hidden_paths()

	if show_fog and _fog_tex != null:
		draw_texture_rect(_fog_tex, map_rect, false)

	_draw_routes()
	_draw_sites()
	_draw_company()
	# Subtle cartographic border frame
	draw_rect(map_rect, Color("443f33"), false, 3.0)


func _draw_terrain_details() -> void:
	for y in world.height:
		for x in world.width:
			var c := Vector2i(x, y)
			var kind := world.kind_at(c)
			var center := Vector2(float(x) + 0.5, float(y) + 0.5) * CELL_PX
			if kind in ["forest", "refuge"]:
				for i in 3:
					var ox := (WorldRng.hash2d(world.seed_value, x, y, 40 + i * 2) - 0.5) * CELL_PX * 0.7
					var oy := (WorldRng.hash2d(world.seed_value, x, y, 41 + i * 2) - 0.5) * CELL_PX * 0.7
					var rad := 5.0 + WorldRng.hash2d(world.seed_value, x, y, 50 + i) * 4.0
					draw_circle(center + Vector2(ox, oy + 2.0), rad, Color(0.08, 0.11, 0.07, 0.45))
					draw_circle(center + Vector2(ox, oy), rad, Color("24311f") if kind == "forest" else Color("1d2b1c"))
			elif kind == "mountain":
				var h := 10.0 + WorldRng.hash2d(world.seed_value, x, y, 61) * 7.0
				var p1 := center + Vector2(-11.0, 7.0)
				var p2 := center + Vector2(0.0, -h)
				var p3 := center + Vector2(11.0, 7.0)
				draw_colored_polygon(PackedVector2Array([p1, p2, p3]), Color("58574f"))
				draw_colored_polygon(PackedVector2Array([p1, p2, center + Vector2(-1.0, 7.0)]), Color("76746b"))
				draw_polyline(PackedVector2Array([p1, p2, p3]), Color("3c3b35"), 1.2)


func _draw_rivers_and_roads() -> void:
	for r in world.rivers:
		var pts := PackedVector2Array()
		for c: Vector2i in r.cells:
			pts.append((Vector2(c) + Vector2(0.5, 0.5)) * CELL_PX)
		if pts.size() >= 2:
			draw_polyline(pts, Color("1f3a47"), 14.0, true)
			draw_polyline(pts, Color("31586a"), 8.0, true)

	for rd in world.roads:
		var pts := PackedVector2Array()
		for c: Vector2i in rd.cells:
			pts.append((Vector2(c) + Vector2(0.5, 0.5)) * CELL_PX)
		if pts.size() >= 2:
			if rd.kind == "road":
				draw_polyline(pts, Color("484031"), 7.0, true)
				draw_polyline(pts, Color("a99a7b"), 3.6, true)
			else:
				draw_polyline(pts, Color("5a503d"), 3.0, true)

	for cr in world.crossings:
		if cr.hidden:
			continue
		var p := (Vector2(float(cr.cell[0]), float(cr.cell[1])) + Vector2(0.5, 0.5)) * CELL_PX
		if cr.kind == "bridge":
			draw_rect(Rect2(p - Vector2(11, 5), Vector2(22, 10)), Color("b8aa8d"), true)
			draw_rect(Rect2(p - Vector2(11, 5), Vector2(22, 10)), Color("3c3426"), false, 1.5)
		else:
			draw_circle(p, 8.0, Color("9e8d6a"))
			draw_arc(p, 8.0, 0.0, TAU, 16, Color("4a412f"), 1.2)


func _draw_hidden_paths() -> void:
	for c: Vector2i in world.hidden_paths:
		var hp: Dictionary = world.hidden_paths[c]
		if not open_paths.has(hp.id):
			continue
		var p := (Vector2(c) + Vector2(0.5, 0.5)) * CELL_PX
		draw_circle(p, 6.0, Color(0.84, 0.72, 0.40, 0.65))
		draw_arc(p, 9.0, 0.0, TAU, 16, COL_GOLD, 1.5)


func _draw_routes() -> void:
	if hover_preview.get("reachable", false):
		var pts: Array = hover_preview.get("points", [])
		if not pts.is_empty():
			var prev := km_to_px(company_pos)
			for i in pts.size():
				var nxt := km_to_px(pts[i])
				if i % 2 == 0:
					draw_line(prev, nxt, Color(0.92, 0.86, 0.68, 0.62), 2.2, true)
				prev = nxt
			draw_arc(km_to_px(pts[-1]), 7.5, 0.0, TAU, 18, Color(0.92, 0.86, 0.68, 0.75), 1.6)

	if not active_path.is_empty():
		var poly := PackedVector2Array([km_to_px(company_pos)])
		for pt in active_path:
			poly.append(km_to_px(pt))
		draw_polyline(poly, COL_GOLD, 3.0, true)
		draw_circle(poly[-1], 5.0, COL_GOLD)


func _draw_sites() -> void:
	for s in world.sites:
		var intel := str(site_intel.get(s.id, "unknown"))
		if intel == "unknown" and show_fog:
			continue
		var p := km_to_px(world.site_pos(s.id))
		var known := intel == "known" or not show_fog
		var alpha := 1.0 if known else 0.58

		if s.id == selected_site_id:
			draw_arc(p, 18.0, 0.0, TAU, 24, COL_GOLD, 2.2)

		match s.kind:
			"castro":
				draw_circle(p, 11.0, Color(0.24, 0.22, 0.18, alpha))
				draw_arc(p, 11.0, 0.0, TAU, 20, Color(0.82, 0.76, 0.63, alpha), 2.2)
				draw_circle(p + Vector2(-3, -2), 3.0, Color(0.76, 0.61, 0.42, alpha))
				draw_circle(p + Vector2(3, 2), 3.0, Color(0.76, 0.61, 0.42, alpha))
			"village":
				draw_circle(p, 8.5, Color(0.22, 0.24, 0.18, alpha))
				draw_arc(p, 8.5, 0.0, TAU, 16, Color(COL_LUS.r, COL_LUS.g, COL_LUS.b, alpha), 1.8)
				draw_circle(p + Vector2(-2.5, 0), 2.5, Color(0.82, 0.70, 0.50, alpha))
				draw_circle(p + Vector2(2.5, -1.5), 2.2, Color(0.82, 0.70, 0.50, alpha))
			"fort", "depot":
				var rect := Rect2(p - Vector2(9, 7), Vector2(18, 14))
				draw_rect(rect, Color(0.32, 0.14, 0.12, alpha), true)
				draw_rect(rect, Color(COL_ROMAN.r, COL_ROMAN.g, COL_ROMAN.b, alpha), false, 2.2)
				draw_line(p + Vector2(0, -13), p + Vector2(0, 0), Color(0.9, 0.85, 0.72, alpha), 1.5)
				draw_colored_polygon(PackedVector2Array([p + Vector2(0, -13), p + Vector2(8, -10), p + Vector2(0, -7)]), Color(COL_ROMAN.r, COL_ROMAN.g, COL_ROMAN.b, alpha))
			"poi":
				draw_colored_polygon(PackedVector2Array([
					p + Vector2(0, -7), p + Vector2(7, 0), p + Vector2(0, 7), p + Vector2(-7, 0)
				]), Color(COL_POI.r, COL_POI.g, COL_POI.b, alpha * 0.85))
				draw_polyline(PackedVector2Array([
					p + Vector2(0, -7), p + Vector2(7, 0), p + Vector2(0, 7), p + Vector2(-7, 0), p + Vector2(0, -7)
				]), Color(0.18, 0.15, 0.11, alpha), 1.4)

		var label := str(s.name) + ("" if known else " (?)")
		var label_pos := p + Vector2(-_font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x * 0.5, 24.0)
		draw_string(_font, label_pos + Vector2(1, 1), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.05, 0.05, 0.04, 0.85 * alpha))
		draw_string(_font, label_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(COL_INK.r, COL_INK.g, COL_INK.b, alpha) if known else Color(COL_INK_DIM.r, COL_INK_DIM.g, COL_INK_DIM.b, alpha))


func _draw_company() -> void:
	var p := km_to_px(company_pos)
	var pulse := 1.0 + 0.06 * sin(_time * 4.0)
	# Subtle sight halo
	draw_arc(p, company_sight_km * CELL_PX, 0.0, TAU, 48, Color(0.84, 0.76, 0.54, 0.18), 1.2)
	# Company shield & spear banner
	draw_circle(p + Vector2(0, 2), 9.5, Color(0.05, 0.05, 0.04, 0.55))
	draw_circle(p, 8.5 * pulse, Color("3c4e2d"))
	draw_arc(p, 8.5 * pulse, 0.0, TAU, 20, COL_GOLD, 2.2)
	draw_line(p + Vector2(0, 5), p + Vector2(0, -14), COL_INK, 2.0)
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -14), p + Vector2(11, -10), p + Vector2(0, -6)]), COL_GOLD)
