class_name TerrainChunkPainter
extends Node2D
## Renders a single 16x16 km static terrain chunk into an offscreen SubViewport (UPDATE_ONCE).
## Uses SENTINEL's approved hand-painted Iberian sprites (meadow, oaks, holm oaks, pines, firs,
## peaks, ridges, hills, granite, textured rivers, roads, trails, fords, bridges, wheat, vines).
## Paints MARGIN=4 cells beyond chunk bounds using cell-deterministic seeds so chunk seams vanish.

const MARGIN := 4
const WATER_KINDS := ["river", "ford", "bridge"]
const ROAD_KINDS := ["road", "track", "ford", "bridge"]

var world: WorldDefinition
var trace: WorldLandscapeTrace
var bounds := Rect2()
var cell_px := 56.0

var _placements: Array[Array] = []   ## [[tex_key, pos_px, width_px, tint, flip], ...]


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED


func _stamp(key: String, p: Vector2, width: float, tint := Color.WHITE, flip := false) -> void:
	var t := WorldAssets.tex(key)
	if t == null:
		return
	var h := float(t.get_height()) * width / maxf(1.0, float(t.get_width()))
	var sz := Vector2(roundf(width), roundf(h))
	var rect := Rect2((p - sz * 0.5).round(), sz)
	if flip:
		rect.size.x *= -1.0
	draw_texture_rect(t, rect, false, tint)


func _prop(key: String, p: Vector2, width: float, tint := Color.WHITE, flip := false) -> void:
	var t := WorldAssets.tex(key)
	if t == null:
		return
	var h := float(t.get_height()) * width / maxf(1.0, float(t.get_width()))
	_stamp("shadow", p + Vector2(0.08 * width, 0.31 * h), width * 1.24, Color(1, 1, 1, 0.72))
	_stamp(key, p, width, tint, flip)


func _cell_seed(c: Vector2i, salt: int) -> int:
	return (world.seed_value * 16777619) ^ (c.x * 73856093) ^ (c.y * 19349663) ^ salt


func _cells_rect() -> Rect2i:
	var a := Vector2i(floori(bounds.position.x / cell_px), floori(bounds.position.y / cell_px)) - Vector2i(MARGIN, MARGIN)
	var b := Vector2i(ceili(bounds.end.x / cell_px), ceili(bounds.end.y / cell_px)) + Vector2i(MARGIN, MARGIN)
	a = a.clamp(Vector2i.ZERO, Vector2i(world.width, world.height))
	b = b.clamp(Vector2i.ZERO, Vector2i(world.width, world.height))
	return Rect2i(a, b - a)


func _draw() -> void:
	if world == null or trace == null:
		return
	_placements.clear()
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	var full_size := Vector2(float(world.width), float(world.height)) * cell_px
	var meadow := WorldAssets.tex("meadow")
	if meadow != null:
		draw_texture_rect(meadow, Rect2(Vector2.ZERO, full_size), true)
	else:
		draw_rect(Rect2(Vector2.ZERO, full_size), Color("5b6546"), true)

	var cells := _cells_rect()
	var near := bounds.grow(float(MARGIN) * cell_px)

	# 1. Subtle organic soil / elevation / subregion ground washes (soft overlapping radial discs, ZERO grid squares)
	_draw_ground_washes(cells)

	# 2. Agricultural & settled countryside around known farming/rural areas (pre-river/roads)
	_draw_countryside_plots(near)

	# 3. Organic forests, hills, mountains, scrub, rocks & clearings (softened across cell boundaries!)
	_collect_landscape_props(cells)

	# 4. Textured meandering rivers & pools
	for path in trace.rivers:
		_draw_river_ribbon(path, near)
	for pool_c in trace.pools:
		if near.has_point(pool_c):
			_draw_pool(pool_c)

	# 5. Riverbank reeds, stones, and poplars (merge poplars into Y-sorted props for proper depth)
	for b in trace.banks:
		var bp: Vector2 = b[1]
		if not near.has_point(bp):
			continue
		if str(b[0]) == "poplar":
			_placements.append(["poplar", bp, float(b[2]), Color.WHITE, bool(b[3])])
		else:
			_stamp(str(b[0]), bp, float(b[2]), Color.WHITE, bool(b[3]))

	# 6. Integrated textured Roman military roads & rural trails
	for i in trace.roads.size():
		_draw_road_ribbon(trace.roads[i], i, near)

	# 7. Rock-strewn fords & road-aligned stone/timber bridges
	_draw_crossings(cells)

	# 8. Y-sorted trees, hills, ridges, peaks, granite outcrops & boulders (natural depth layering!)
	_placements.sort_custom(func(a: Array, b: Array): return (a[1] as Vector2).y < (b[1] as Vector2).y)
	for item in _placements:
		_prop(str(item[0]), item[1], float(item[2]), item[3], bool(item[4]))


func _draw_ground_washes(cells: Rect2i) -> void:
	for y in range(cells.position.y, cells.end.y):
		for x in range(cells.position.x, cells.end.x):
			var c := Vector2i(x, y)
			var kind := world.kind_at(c)
			var p := world.km_to_px(world.cell_center_km(c), cell_px)
			var elev := world.elevation_at(c)
			if kind in ["forest", "refuge"]:
				_stamp("shadow", p, cell_px * 2.15, Color(0.75, 0.85, 0.72, 0.34))
			elif kind == "mountain":
				_stamp("shadow", p, cell_px * 2.35, Color(0.84, 0.86, 0.92, 0.36))
			elif kind == "hills":
				_stamp("shadow", p, cell_px * 1.9, Color(0.92, 0.88, 0.78, 0.22))
			elif kind == "plain":
				# Subtle warm dry Iberian earth wash in the southern Roman frontier lowlands
				var south_t := smoothstep(0.56, 0.92, float(y) / maxf(1.0, float(world.height)))
				if south_t > 0.08:
					draw_circle(p, cell_px * 1.15, Color(0.68, 0.58, 0.38, south_t * 0.14))
				elif elev > 0.35:
					draw_circle(p, cell_px * 1.0, Color(0.52, 0.49, 0.39, 0.09))


func _draw_countryside_plots(near: Rect2) -> void:
	var candidate_offsets: Array[Vector2] = [
		Vector2(-66, -24), Vector2(-56, 26), Vector2(64, -22), Vector2(54, 28),
		Vector2(-24, 52), Vector2(28, -48), Vector2(-88, 6), Vector2(88, 10),
		Vector2(-40, -56), Vector2(40, 56),
	]
	for s in world.settlements:
		var arch := str(s.get("economy_archetype", ""))
		if not (arch in ["farming", "trading", "roman_frontier", "livestock"]):
			continue
		var center := world.km_to_px(world.site_pos_km(s.id), cell_px)
		if not near.grow(cell_px * 2.5).has_point(center):
			continue
		var rng := WorldRng.new(_cell_seed(Vector2i(int(s.cell[0]), int(s.cell[1])), 701))
		var target_plots := 7 if arch == "farming" else (4 if arch in ["trading", "roman_frontier"] else 3)
		var placed := 0
		for i in candidate_offsets.size():
			if placed >= target_plots:
				break
			var off := candidate_offsets[i]
			var q: Vector2 = center + off + Vector2(rng.range_f(-8, 8), rng.range_f(-6, 6))
			var qc := world.km_to_cell(world.px_to_km(q, cell_px))
			if world.in_bounds(qc) and world.kind_at(qc) in ["plain", "hills"]:
				var crop := "vine" if (placed % 3 == 1) else "wheat"
				draw_circle(q + Vector2(0, 4), 26.0, Color(0.46, 0.42, 0.24, 0.20))
				_stamp("shadow", q + Vector2(3, 9), 54.0, Color(1, 1, 1, 0.30))
				_stamp(crop, q, rng.range_f(44.0, 56.0), Color(0.98, 0.95, 0.88, 0.96), rng.chance(0.5))
				placed += 1

	# Untended grain terraces POI gets fallow wheat plots
	if world.pois_by_id.has("resource_seara_abandonada"):
		var sp := world.km_to_px(world.site_pos_km("resource_seara_abandonada"), cell_px)
		if near.grow(cell_px * 2.0).has_point(sp):
			for d: Vector2 in [Vector2(-26, -12), Vector2(24, 8), Vector2(-10, 22)]:
				_stamp("wheat", sp + d, 42.0, Color(0.86, 0.82, 0.68, 0.92), d.x > 0)


func _collect_landscape_props(cells: Rect2i) -> void:
	var rng := WorldRng.new(world.seed_value)
	var site_clear_px := cell_px * 0.78

	for y in range(cells.position.y, cells.end.y):
		for x in range(cells.position.x, cells.end.x):
			var c := Vector2i(x, y)
			var kind := world.kind_at(c)
			var center := world.km_to_px(world.cell_center_km(c), cell_px)
			rng.state = _cell_seed(c, 14703) & WorldRng.M32

			# Keep crossing decks & immediate road/river cores clear of trees
			if kind in WATER_KINDS or kind in ROAD_KINDS:
				if kind in ["road", "track"] and rng.chance(0.35):
					var off := Vector2(rng.range_f(-cell_px * 0.45, cell_px * 0.45), rng.range_f(-cell_px * 0.45, cell_px * 0.45))
					if off.length() > 14.0:
						_stamp("scrub" if rng.chance(0.6) else "rock", center + off, rng.range_f(6.0, 12.0), Color.WHITE, rng.chance(0.5))
				continue

			# Keep immediate settlement yards open so landmark architecture breathes cleanly
			var near_site := false
			for s in world.all_sites:
				if center.distance_to(world.km_to_px(world.site_pos_km(s.id), cell_px)) < site_clear_px:
					near_site = true
					break
			if near_site:
				continue

			# Sub-cell 3x3 organic scatter with jittered neighbour biome lookup:
			# eliminates ALL rectangular forest/hill patches while preserving authoritative cells!
			var sub_step := cell_px / 3.0
			for sy in 3:
				for sx in 3:
					var q := center + (Vector2(sx, sy) - Vector2(1.0, 1.0)) * sub_step \
						+ Vector2(rng.range_f(-sub_step * 0.42, sub_step * 0.42), rng.range_f(-sub_step * 0.42, sub_step * 0.42))
					# Soft organic boundary sampling across neighbouring cells
					var probe := q + Vector2(rng.range_f(-cell_px * 0.55, cell_px * 0.55), rng.range_f(-cell_px * 0.55, cell_px * 0.55))
					var pc := world.km_to_cell(world.px_to_km(probe, cell_px))
					var edge_kind := world.kind_at(pc) if world.in_bounds(pc) else kind
					var biome := edge_kind if (kind in ["forest", "refuge", "plain", "hills"] and edge_kind in ["forest", "refuge", "plain", "hills"]) else kind
					# Never spill heavy mountains onto flat open valley cells or across hidden passes
					if world.hidden_cells.has(c) and str(world.hidden_cells[c].kind) == "pass":
						biome = "hills"
					_scatter_subpoint(q, c, biome, rng)


func _scatter_subpoint(q: Vector2, c: Vector2i, biome: String, rng: WorldRng) -> void:
	# Avoid overlapping roads or rivers
	var qc := world.km_to_cell(world.px_to_km(q, cell_px))
	if not world.in_bounds(qc) or world.kind_at(qc) in WATER_KINDS or world.kind_at(qc) in ROAD_KINDS:
		return

	# Natural clearing modulation so forests have organic glades and plains have subtle groves
	var patch := sin(q.x * 0.018 + cos(q.y * 0.032)) + cos(q.y * 0.025 + q.x * 0.011)
	var flip := rng.chance(0.45)

	# Ground vegetation & small stones
	if rng.chance(0.20 + 0.12 * patch):
		var gkey: String = rng.pick(["scrub", "heather", "rock", "scrub"])
		_stamp(gkey, q + Vector2(rng.range_f(-6, 6), rng.range_f(-6, 6)), rng.range_f(7.0, 15.0), Color.WHITE, flip)

	match biome:
		"forest", "refuge":
			# Natural clearings where patch < -1.15; dense layered Iberian canopy elsewhere
			var density := 0.86 if biome == "refuge" else clampf(0.62 + 0.20 * patch, 0.22, 0.88)
			if not rng.chance(density):
				return
			var elev := world.elevation_at(qc)
			var is_north_high := elev > 0.44 or float(qc.y) < float(world.height) * 0.34
			var is_south_dry := float(qc.y) > float(world.height) * 0.66
			var tree_pool: Array = ["oak", "holm", "oak", "holm", "copper", "oak"]
			if is_north_high:
				tree_pool = ["pine", "fir", "oak", "pine", "holm"]
			elif is_south_dry:
				tree_pool = ["holm", "holm", "oak", "copper", "pine"]
			var tkey: String = rng.pick(tree_pool)
			var w_px := rng.range_f(24.0, 44.0) * (1.08 if biome == "refuge" else 1.0)
			var tint := Color.WHITE.darkened(rng.range_f(0.0, 0.20))
			if biome == "refuge":
				tint = tint.darkened(0.08)
			_placements.append([tkey, q - Vector2(0, 6.0), w_px, tint, flip])

		"mountain":
			var i := world.idx(qc.x, qc.y)
			var elev := world.elevation[i]
			var prom := trace.ridge_prominence[i]
			var tint := Color("c4cfe6").lerp(Color("f4efe3"), rng.range_f(0.25, 0.82))
			if prom > 0.025:
				if rng.chance(0.42):
					var mkey := "peak" if (prom > 0.065 or elev > 0.84) else "ridge"
					var w_px := rng.range_f(72.0, 118.0)
					_placements.append([mkey, q - Vector2(0, 14.0), w_px, tint, flip])
			elif prom > -0.02:
				if rng.chance(0.28):
					var mkey := "ridge" if rng.chance(0.65) else "granite"
					_placements.append([mkey, q - Vector2(0, 8.0), rng.range_f(48.0, 84.0) if mkey == "ridge" else rng.range_f(22.0, 38.0), tint, flip])
			else:
				if rng.chance(0.20):
					_placements.append([rng.pick(["fir", "pine", "granite"]), q, rng.range_f(18.0, 30.0), Color.WHITE, flip])

		"hills":
			if rng.chance(0.18):
				var hkey := "hill" if rng.chance(0.72) else "granite"
				var w_px := rng.range_f(40.0, 68.0) if hkey == "hill" else rng.range_f(18.0, 34.0)
				_placements.append([hkey, q, w_px, Color("e8e2d2").lerp(Color.WHITE, rng.range_f(0.0, 0.8)), flip])
			elif rng.chance(0.22):
				_placements.append([rng.pick(["pine", "holm", "heather"]), q, rng.range_f(16.0, 28.0), Color.WHITE, flip])

		"plain":
			# Sparse scattered Iberian oaks/holm-oaks & granite rocks so open countryside breathes naturally
			if rng.chance(0.055 + maxf(0.0, patch) * 0.045):
				var pkey: String = rng.pick(["oak", "holm", "holm", "copper", "granite"])
				_placements.append([pkey, q, rng.range_f(16.0, 31.0), Color.WHITE.darkened(rng.range_f(0.0, 0.12)), flip])


func _draw_river_ribbon(path: PackedVector2Array, near: Rect2) -> void:
	var t := WorldAssets.tex("river")
	if t == null or path.size() < 2:
		return
	var dist := 0.0
	var left := Vector2.ZERO
	var right := Vector2.ZERO
	for i in path.size():
		var p := path[i]
		var v := (path[mini(path.size() - 1, i + 1)] - path[maxi(0, i - 1)]).normalized()
		# Natural variable width (narrower in mountain headwaters, wider in lower valley, pinched cleanly at crossings)
		var ny := clampf(p.y / maxf(1.0, float(world.height) * cell_px), 0.0, 1.0)
		var base_w := lerpf(11.5, 22.0, ny)
		var w := base_w + (3.2 * sin(dist * 0.022) + 1.8 * sin(p.x * 0.06 + p.y * 0.04)) * trace.away_from_crossings(p)
		var n := v.orthogonal() * w
		if i > 0:
			var v0 := dist / 256.0
			dist += p.distance_to(path[i - 1])
			if near.has_point(p):
				# Layered soft grassy-moss and damp-earth riverbanks beneath water ribbon
				var prev_dir := (left - path[i - 1]).normalized()
				var prev_rdir := (right - path[i - 1]).normalized()
				var n_outer := v.orthogonal() * (w + 9.0)
				var n_bank := v.orthogonal() * (w + 4.0)
				draw_colored_polygon(PackedVector2Array([left + prev_dir * 7.5, p + n_outer, p - n_outer, right + prev_rdir * 7.5]), Color(0.24, 0.30, 0.19, 0.24))
				draw_colored_polygon(PackedVector2Array([left + prev_dir * 3.5, p + n_bank, p - n_bank, right + prev_rdir * 3.5]), Color(0.22, 0.21, 0.15, 0.38))
				draw_primitive(
					PackedVector2Array([left, p + n, p - n, right]),
					PackedColorArray([Color.WHITE]),
					PackedVector2Array([Vector2(0, v0), Vector2(0, dist / 256.0), Vector2(1, dist / 256.0), Vector2(1, v0)]),
					t
				)
		left = p + n
		right = p - n


func _draw_pool(center: Vector2) -> void:
	var t := WorldAssets.tex("river")
	if t == null:
		return
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in 14:
		var ang := TAU * float(i) / 14.0
		var q := center + Vector2.from_angle(ang) * 19.0
		pts.append(q)
		uvs.append(Vector2(0.5 + 0.5 * cos(ang), fposmod(q.y / 256.0, 1.0)))
	draw_colored_polygon(pts, Color.WHITE, uvs, t)


func _draw_road_ribbon(rd: Dictionary, rd_index: int, near: Rect2) -> void:
	var is_track := str(rd.kind) == "track"
	var t := WorldAssets.tex("trail" if is_track else "road")
	var path: PackedVector2Array = rd.pts
	if t == null or path.size() < 2:
		return
	var dist := 0.0
	var left := Vector2.ZERO
	var right := Vector2.ZERO
	var rng := WorldRng.new(world.seed_value ^ (rd_index * 9973))
	for i in path.size():
		var p := path[i]
		var v := (path[mini(path.size() - 1, i + 1)] - path[maxi(0, i - 1)]).normalized()
		var half_w := (5.8 if is_track else 10.5) + sin(0.06 * dist) * (0.9 if is_track else 0.5)
		var n := v.orthogonal() * half_w
		var inside := near.has_point(p)
		if inside and i % 3 == 1:
			var pc := world.km_to_cell(world.px_to_km(p, cell_px))
			if world.in_bounds(pc) and not (world.kind_at(pc) in WATER_KINDS):
				var side := -1.0 if rng.chance(0.5) else 1.0
				var edge := p + n * side * rng.range_f(1.25, 2.0)
				_stamp("scrub" if rng.chance(0.62) else "rock", edge, rng.range_f(4.5, 9.0), Color.WHITE, rng.chance(0.5))
		if i > 0:
			var u0 := dist / 96.0
			dist += p.distance_to(path[i - 1])
			if inside:
				var tint := Color("dcc6a5") if is_track else Color("f6e3c2")
				var uvs := PackedVector2Array([Vector2(u0, 0), Vector2(dist / 96.0, 0), Vector2(dist / 96.0, 1), Vector2(u0, 1)])
				draw_primitive(PackedVector2Array([left, p + n, p - n, right]), PackedColorArray([tint]), uvs, t)
		left = p + n
		right = p - n


func _draw_crossings(cells: Rect2i) -> void:
	for cr in world.crossings:
		if bool(cr.get("hidden", false)):
			continue
		var c := Vector2i(int(cr.cell[0]), int(cr.cell[1]))
		if not cells.has_point(c):
			continue
		var p := world.km_to_px(world.cell_center_km(c), cell_px)
		if str(cr.kind) == "ford":
			_stamp("ford", p, 52.0)
			for i in 7:
				var d := Vector2(float(i) * 5.8 - 17.0, sin(float(i) * 2.5) * 3.8)
				_stamp("rock", p + d, 7.0 + float(i % 3))
				draw_line(p + d + Vector2(-3.5, 2.5), p + d + Vector2(3.0, 2.5), Color("b8ded0", 0.72), 1.4)
		elif str(cr.kind) == "bridge":
			# Orient bridge along connected road cells
			var dir := Vector2.ZERO
			for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				if world.in_bounds(c + d) and world.kind_at(c + d) in ["road", "track"]:
					dir += Vector2(d) if (d.x + d.y) > 0 else -Vector2(d)
			var ang := dir.angle() if dir != Vector2.ZERO else 0.0
			draw_set_transform(p, ang)
			_prop("bridge", Vector2.ZERO, 68.0)
			draw_set_transform(Vector2.ZERO)
