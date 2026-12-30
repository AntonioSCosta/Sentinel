class_name WorldLandscapeTrace
extends RefCounted
## Deterministic geometry tracer shared across all static 16x16 km terrain chunks.
## Computes smooth meandering river centerlines (anchored strictly to authoritative crossings),
## confluence pools, riverbank vegetation/stones, organic road & trail ribbons, and 5x5 local
## elevation ridge prominence so mountains rise naturally on crests while valleys and passes stay open.

var world: WorldDefinition
var cell_px := 56.0
var rivers: Array[PackedVector2Array] = []
var pools: Array[Vector2] = []
var banks: Array[Array] = []                   ## [[tex_key, pos_px, width_px, flip], ...]
var stream_points: PackedVector2Array = PackedVector2Array()
var roads: Array[Dictionary] = []              ## [{kind, pts: PackedVector2Array}, ...]
var ridge_prominence: PackedFloat32Array = PackedFloat32Array()
var crossing_px: Array[Vector2] = []


static func build(p_world: WorldDefinition, p_cell_px: float = 56.0) -> WorldLandscapeTrace:
	var tr := WorldLandscapeTrace.new()
	tr.world = p_world
	tr.cell_px = p_cell_px
	tr._compute_crossings()
	tr._compute_ridge_prominence()
	tr._trace_rivers()
	tr._trace_roads()
	return tr


func _compute_crossings() -> void:
	crossing_px.clear()
	for cr in world.crossings:
		var c := Vector2i(int(cr.cell[0]), int(cr.cell[1]))
		crossing_px.append(world.km_to_px(world.cell_center_km(c), cell_px))


func away_from_crossings(p_px: Vector2) -> float:
	var best := 1.0
	for cp in crossing_px:
		best = minf(best, smoothstep(0.0, cell_px * 1.15, p_px.distance_to(cp)))
	return best


func _compute_ridge_prominence() -> void:
	var w := world.width
	var h := world.height
	ridge_prominence.resize(w * h)
	for y in h:
		for x in w:
			var sum := 0.0
			var n := 0
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var xx := x + dx
					var yy := y + dy
					if xx >= 0 and yy >= 0 and xx < w and yy < h:
						sum += world.elevation[yy * w + xx]
						n += 1
			ridge_prominence[y * w + x] = world.elevation[y * w + x] - (sum / maxf(1.0, float(n)))


func _trace_rivers() -> void:
	rivers.clear()
	pools.clear()
	banks.clear()
	stream_points.clear()
	var rng := WorldRng.new(world.seed_value ^ 0x397B)

	for rv in world.rivers:
		var wps: Array = rv.get("waypoints", [])
		if wps.size() < 2:
			continue
		var ctrl := PackedVector2Array()
		for wp in wps:
			ctrl.append(world.km_to_px(world.cell_center_km(Vector2i(int(wp[0]), int(wp[1]))), cell_px))
		# Extend top/bottom map-edge river tips slightly off-border so rivers flow seamlessly off the map
		if ctrl[0].y <= cell_px:
			ctrl[0].y = -cell_px * 0.5
		if ctrl[-1].y >= float(world.height - 1) * cell_px:
			ctrl[-1].y = float(world.height) * cell_px + cell_px * 0.5

		# Subdivide with Catmull-Rom spline, then add natural meander away from pinned crossings
		var smooth := _catmull_rom(ctrl, 6)
		for i in range(1, smooth.size() - 1):
			var p := smooth[i]
			var tangent := (smooth[i + 1] - smooth[i - 1]).normalized()
			var pin := away_from_crossings(p)
			var bend := (sin(p.y / 68.0 + float(world.seed_value) * 0.1) * 16.0 + sin(p.y / 29.0) * 5.5) * pin
			smooth[i] = p + tangent.orthogonal() * bend

		rivers.append(smooth)
		stream_points.append_array(smooth)
		pools.append(smooth[0])
		pools.append(smooth[-1])

		# Deterministic riverbank vegetation, wet stones, and poplars (hugging the water edges outside crossings)
		for i in range(2, smooth.size() - 2):
			var p := smooth[i]
			if away_from_crossings(p) < 0.38:
				continue
			var ny := clampf(p.y / maxf(1.0, float(world.height) * cell_px), 0.0, 1.0)
			var water_half_w := lerpf(12.0, 22.5, ny)
			var tangent := (smooth[mini(smooth.size() - 1, i + 1)] - smooth[maxi(0, i - 1)]).normalized()
			var perp := tangent.orthogonal()
			for side: float in [-1.0, 1.0]:
				if not rng.chance(0.46):
					continue
				var offset := water_half_w + rng.range_f(2.0, 11.0)
				var q: Vector2 = p + perp * side * offset + Vector2(rng.range_f(-3.0, 3.0), rng.range_f(-3.0, 3.0))
				var qc := world.km_to_cell(world.px_to_km(q, cell_px))
				if not world.in_bounds(qc) or world.kind_at(qc) in ["road", "track", "bridge", "ford"]:
					continue
				var prop_key: String = rng.pick(["reed", "reed", "reed", "rock", "granite", "scrub", "heather"])
				banks.append([prop_key, q, rng.range_f(11.0, 19.0), rng.chance(0.5)])
				if rng.chance(0.18):
					var pq: Vector2 = p + perp * side * (water_half_w + rng.range_f(14.0, 24.0)) - Vector2(0, 7.0)
					var pqc := world.km_to_cell(world.px_to_km(pq, cell_px))
					if world.in_bounds(pqc) and not (world.kind_at(pqc) in ["river", "road", "track", "bridge", "ford"]):
						banks.append(["poplar", pq, rng.range_f(20.0, 32.0), rng.chance(0.5)])


func _trace_roads() -> void:
	roads.clear()
	for rd in world.roads:
		var wps: Array = rd.get("waypoints", [])
		if wps.size() < 2:
			continue
		var ctrl := PackedVector2Array()
		for wp in wps:
			ctrl.append(world.km_to_px(world.cell_center_km(Vector2i(int(wp[0]), int(wp[1]))), cell_px))
		var smooth := _catmull_rom(ctrl, 6)
		var is_track := str(rd.kind) == "track"
		for i in range(1, smooth.size() - 1):
			var p := smooth[i]
			var tangent := (smooth[i + 1] - smooth[i - 1]).normalized()
			var edge_fade := minf(1.0, float(mini(i, smooth.size() - 1 - i)) / 4.0)
			var pin := away_from_crossings(p)
			var amp := 5.5 if is_track else 2.2
			var wave := (sin(float(i) * 0.24) * amp + sin(float(i) * 0.53) * amp * 0.4) * edge_fade * pin
			smooth[i] = p + tangent.orthogonal() * wave
		roads.append({"id": str(rd.id), "kind": str(rd.kind), "pts": smooth})


static func _catmull_rom(ctrl: PackedVector2Array, subdiv: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	if ctrl.size() < 2:
		return out
	for i in range(ctrl.size() - 1):
		var p0 := ctrl[maxi(0, i - 1)]
		var p1 := ctrl[i]
		var p2 := ctrl[i + 1]
		var p3 := ctrl[mini(ctrl.size() - 1, i + 2)]
		for s in subdiv:
			var t := float(s) / float(subdiv)
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * (
				(2.0 * p1) +
				(-p0 + p2) * t +
				(2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 +
				(-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
			))
	out.append(ctrl[-1])
	return out
