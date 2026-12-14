class_name SpatialGrid2D
extends RefCounted
## Zero-allocation deterministic intrusive linked-list spatial grid over EaglesRoadMap (1024x640 px).
## Uses flat PackedInt32Arrays (no per-tick Array/Dictionary allocations, single C++ fill(-1) reset).
## Rebuilding backwards (N-1 -> 0) ensures every cell traversal visits unit indices in strict ascending
## order, preserving bit-exact determinism while turning O(N^2) proximity scans into O(1) local lookups.

const CELL_SZ := 24.0
const INV_CELL := 1.0 / CELL_SZ
const GRID_W := 43          # ceil(1024 / 24)
const GRID_H := 27          # ceil(640 / 24)
const GRID_CELLS := GRID_W * GRID_H

var all_head := PackedInt32Array()
var lus_head := PackedInt32Array()
var rom_head := PackedInt32Array()
var all_next := PackedInt32Array()
var side_next := PackedInt32Array()
var unit_count := 0

func _init() -> void:
	all_head.resize(GRID_CELLS)
	lus_head.resize(GRID_CELLS)
	rom_head.resize(GRID_CELLS)
	clear()

func clear() -> void:
	all_head.fill(-1)
	lus_head.fill(-1)
	rom_head.fill(-1)
	unit_count = 0

## O(N) rebuild of all active living soldiers (backwards insertion preserves ascending index order).
func rebuild(units: Array) -> void:
	var n := units.size()
	all_head.fill(-1)
	lus_head.fill(-1)
	rom_head.fill(-1)
	if all_next.size() < n:
		all_next.resize(n)
		side_next.resize(n)
	unit_count = n
	for i in range(n - 1, -1, -1):
		var u = units[i]
		if not u.alive or u.extracted:
			continue
		var cx := clampi(int(u.pos.x * INV_CELL), 0, GRID_W - 1)
		var cy := clampi(int(u.pos.y * INV_CELL), 0, GRID_H - 1)
		var ci := cy * GRID_W + cx
		all_next[i] = all_head[ci]
		all_head[ci] = i
		if u.side == "lus":
			side_next[i] = lus_head[ci]
			lus_head[ci] = i
		else:
			side_next[i] = rom_head[ci]
			rom_head[ci] = i

## Exact count of living soldiers of `side` ("lus" | "rom") within `radius` of `pos`.
func count_side_in_radius(pos: Vector2, radius: float, side: String, units: Array) -> int:
	var heads := lus_head if side == "lus" else rom_head
	var cx0 := clampi(int((pos.x - radius) * INV_CELL), 0, GRID_W - 1)
	var cx1 := clampi(int((pos.x + radius) * INV_CELL), 0, GRID_W - 1)
	var cy0 := clampi(int((pos.y - radius) * INV_CELL), 0, GRID_H - 1)
	var cy1 := clampi(int((pos.y + radius) * INV_CELL), 0, GRID_H - 1)
	var r2 := radius * radius
	var cnt := 0
	for cy in range(cy0, cy1 + 1):
		var row := cy * GRID_W
		for cx in range(cx0, cx1 + 1):
			var idx := heads[row + cx]
			while idx != -1:
				if pos.distance_squared_to(units[idx].pos) <= r2:
					cnt += 1
				idx = side_next[idx]
	return cnt

## Counts both sides within `radius` of `pos` in a single local spatial pass (for morale & outnumbering).
func count_both_in_radius(pos: Vector2, radius: float, units: Array) -> Vector2i:
	var cx0 := clampi(int((pos.x - radius) * INV_CELL), 0, GRID_W - 1)
	var cx1 := clampi(int((pos.x + radius) * INV_CELL), 0, GRID_W - 1)
	var cy0 := clampi(int((pos.y - radius) * INV_CELL), 0, GRID_H - 1)
	var cy1 := clampi(int((pos.y + radius) * INV_CELL), 0, GRID_H - 1)
	var r2 := radius * radius
	var lus_n := 0
	var rom_n := 0
	for cy in range(cy0, cy1 + 1):
		var row := cy * GRID_W
		for cx in range(cx0, cx1 + 1):
			var idx := all_head[row + cx]
			while idx != -1:
				var u = units[idx]
				if pos.distance_squared_to(u.pos) <= r2:
					if u.side == "lus": lus_n += 1
					else: rom_n += 1
				idx = all_next[idx]
	return Vector2i(lus_n, rom_n)

## Fast boolean check: is any living unit (or specific side if non-empty) within `radius` of `pos`?
func has_any_in_radius(pos: Vector2, radius: float, units: Array, side := "") -> bool:
	var heads := all_head if side.is_empty() else (lus_head if side == "lus" else rom_head)
	var nexts := all_next if side.is_empty() else side_next
	var cx0 := clampi(int((pos.x - radius) * INV_CELL), 0, GRID_W - 1)
	var cx1 := clampi(int((pos.x + radius) * INV_CELL), 0, GRID_W - 1)
	var cy0 := clampi(int((pos.y - radius) * INV_CELL), 0, GRID_H - 1)
	var cy1 := clampi(int((pos.y + radius) * INV_CELL), 0, GRID_H - 1)
	var r2 := radius * radius
	for cy in range(cy0, cy1 + 1):
		var row := cy * GRID_W
		for cx in range(cx0, cx1 + 1):
			var idx := heads[row + cx]
			while idx != -1:
				if pos.distance_squared_to(units[idx].pos) <= r2:
					return true
				idx = nexts[idx]
	return false

## Deterministic expanding-ring nearest enemy query with optional `prefer_group` (0.65x effective distance).
## Uses squared distance + early ring cutoff so close melee enemies resolve in 1-2 rings (~4-12 checks).
func find_nearest_enemy(my_pos: Vector2, my_side: String, max_d: float, prefer_group, units: Array):
	var enemy_heads := rom_head if my_side == "lus" else lus_head
	var check_hidden := (my_side == "rom")
	var cx := clampi(int(my_pos.x * INV_CELL), 0, GRID_W - 1)
	var cy := clampi(int(my_pos.y * INV_CELL), 0, GRID_H - 1)
	var max_ring := mini(maxi(GRID_W, GRID_H), int(ceil(max_d * INV_CELL)))
	var best = null
	var best_score2 := max_d * max_d
	var has_pref := (prefer_group != null)

	for ring in range(0, max_ring + 1):
		# Early exit: once we have a candidate strictly closer than the minimum possible score
		# of any unit in this ring (accounting for prefer_group 0.65x weighting), stop immediately!
		if best != null and ring >= 2:
			var min_ring_d := float(ring - 1) * CELL_SZ
			if has_pref:
				min_ring_d *= 0.65
			if min_ring_d * min_ring_d >= best_score2:
				break
		var x0 := maxi(0, cx - ring)
		var x1 := mini(GRID_W - 1, cx + ring)
		var y0 := maxi(0, cy - ring)
		var y1 := mini(GRID_H - 1, cy + ring)
		for gy in range(y0, y1 + 1):
			var row := gy * GRID_W
			var on_y_edge := (gy == cy - ring or gy == cy + ring)
			for gx in range(x0, x1 + 1):
				if ring > 0 and not on_y_edge and gx != cx - ring and gx != cx + ring:
					continue
				var idx := enemy_heads[row + gx]
				while idx != -1:
					var o = units[idx]
					if not check_hidden or not o.group.hidden:
						var d2 := my_pos.distance_squared_to(o.pos)
						var sc2 := d2 * 0.4225 if (has_pref and o.group == prefer_group) else d2
						if sc2 < best_score2:
							best_score2 = sc2
							best = o
					idx = side_next[idx]
	return best
