class_name Nav2D
extends RefCounted
## High-performance 2D tactical navigation over EaglesRoadMap (16px tiles).
## Uses zero-allocation flat PackedArrays + generation counters for A*, a deterministic 256-entry
## tile-pair path cache, and direct integer grid stepping for clear_line().

const TOTAL_CELLS := EaglesRoadMap.W_TILES * EaglesRoadMap.H_TILES
const INV_TILE := 1.0 / float(EaglesRoadMap.TILE)
const CACHE_CAP := 256
const DIRS_X := [1, -1, 0, 0, 1, -1, 1, -1]
const DIRS_Y := [0, 0, 1, -1, 1, 1, -1, -1]
const DIRS_C := [1.0, 1.0, 1.0, 1.0, 1.4142135, 1.4142135, 1.4142135, 1.4142135]

var map: EaglesRoadMap

# Pre-allocated A* scratch buffers (ZERO per-call Dictionary/Array allocations!)
var _g_arr := PackedFloat32Array()
var _came_arr := PackedInt32Array()
var _seen_gen := PackedInt32Array()
var _closed_gen := PackedInt32Array()
var _heap_f := PackedFloat32Array()
var _heap_id := PackedInt32Array()
var _heap_n := 0
var _gen := 0

# Deterministic FIFO tile-pair path cache
var _path_cache := {}
var _cache_order := PackedInt32Array()
var _cache_head := 0

func _init(p_map: EaglesRoadMap) -> void:
	map = p_map
	_g_arr.resize(TOTAL_CELLS)
	_came_arr.resize(TOTAL_CELLS)
	_seen_gen.resize(TOTAL_CELLS)
	_closed_gen.resize(TOTAL_CELLS)
	_seen_gen.fill(0)
	_closed_gen.fill(0)
	_heap_f.resize(TOTAL_CELLS * 2)
	_heap_id.resize(TOTAL_CELLS * 2)
	_cache_order.resize(CACHE_CAP)
	_cache_order.fill(-1)

func clear_cache() -> void:
	_path_cache.clear()
	_cache_order.fill(-1)
	_cache_head = 0

func validate_destination(from: Vector2, to: Vector2) -> Dictionary:
	if to.x < 10.0 or to.y < 10.0 or to.x > EaglesRoadMap.W_PX - 10.0 or to.y > EaglesRoadMap.H_PX - 10.0:
		return {"valid": false, "reason": "Outside valley bounds", "point": to, "path": PackedVector2Array()}
	var t := map.world_to_tile(to)
	var tk := map.tile_kind(t.x, t.y)
	if not map.passable_tile(t.x, t.y):
		var reason := "Deep mountain stream" if tk == EaglesRoadMap.TileKind.WATER else (
			"Sheer granite cliff" if tk == EaglesRoadMap.TileKind.CLIFF_FACE else (
				"Granite crag" if tk == EaglesRoadMap.TileKind.CRAG else "Blocked obstacle"))
		return {"valid": false, "reason": reason, "point": to, "path": PackedVector2Array()}
	if not map.reachable(to):
		return {"valid": false, "reason": "Unreachable ledge", "point": to, "path": PackedVector2Array()}
	var path := find_path(from, to)
	if path.is_empty():
		return {"valid": false, "reason": "No passable route", "point": to, "path": PackedVector2Array()}
	var end_p := path[path.size() - 1]
	if end_p.distance_to(to) > 24.0:
		return {"valid": false, "reason": "Route blocked", "point": to, "path": PackedVector2Array()}
	return {"valid": true, "reason": "", "point": end_p, "path": path}

## Fast direct-array line-of-sight passability check (zero Vector2/tile-helper allocations).
func clear_line(a: Vector2, b: Vector2) -> bool:
	var dx := b.x - a.x
	var dy := b.y - a.y
	var dist := sqrt(dx * dx + dy * dy)
	var steps := int(dist * 0.1666667) + 1
	var inv_s := 1.0 / float(steps)
	var sx := dx * inv_s
	var sy := dy * inv_s
	var px := a.x
	var py := a.y
	var costs := map.cost
	var w := EaglesRoadMap.W_TILES
	var h := EaglesRoadMap.H_TILES
	var max_x := float(EaglesRoadMap.W_PX) - 8.0
	var max_y := float(EaglesRoadMap.H_PX) - 8.0
	for _i in steps + 1:
		if px < 8.0 or py < 8.0 or px > max_x or py > max_y:
			return false
		var tx := clampi(int(px * INV_TILE), 0, w - 1)
		var ty := clampi(int(py * INV_TILE), 0, h - 1)
		if costs[ty * w + tx] <= 0.0:
			return false
		px += sx
		py += sy
	return true

func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	if clear_line(from, to) and map.passable(to):
		return PackedVector2Array([to])
	var s := _nearest_open(map.world_to_tile(from))
	var g := map.world_to_tile(to)
	if not map.passable_tile(g.x, g.y):
		return PackedVector2Array()
	var w := EaglesRoadMap.W_TILES
	var h := EaglesRoadMap.H_TILES
	var si := s.y * w + s.x
	var gi := g.y * w + g.x
	if si == gi:
		return PackedVector2Array([to])

	# Deterministic tile-pair path cache lookup
	var ckey := (si << 12) | gi
	if _path_cache.has(ckey):
		var cached: PackedVector2Array = _path_cache[ckey]
		if cached.is_empty():
			return PackedVector2Array()
		var res := cached.duplicate()
		res[res.size() - 1] = to
		return res

	# Flat-array generation-stamped A* (zero Dictionary/Array allocations!)
	_gen += 1
	if _gen >= 1000000000:
		_gen = 1
		_seen_gen.fill(0)
		_closed_gen.fill(0)
	var gen := _gen
	var costs := map.cost
	var gx := g.x
	var gy := g.y

	_seen_gen[si] = gen
	_g_arr[si] = 0.0
	_came_arr[si] = -1
	_heap_n = 0
	_heap_push(0.0, si)

	var found := false
	while _heap_n > 0:
		var cur := _heap_pop()
		if cur == gi:
			found = true
			break
		if _closed_gen[cur] == gen:
			continue
		_closed_gen[cur] = gen
		var cx := cur % w
		var cy := cur / w
		var base_g := _g_arr[cur]
		for di in 8:
			var dx: int = DIRS_X[di]
			var dy: int = DIRS_Y[di]
			var nx := cx + dx
			var ny := cy + dy
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			var ni := ny * w + nx
			if _closed_gen[ni] == gen:
				continue
			var k := costs[ni]
			if k <= 0.0:
				continue
			if dx != 0 and dy != 0:
				if costs[cy * w + nx] <= 0.0 or costs[ny * w + cx] <= 0.0:
					continue
			var ng := base_g + k * float(DIRS_C[di])
			if _seen_gen[ni] != gen or ng < _g_arr[ni]:
				_seen_gen[ni] = gen
				_g_arr[ni] = ng
				_came_arr[ni] = cur
				var hdx := float(nx - gx)
				var hdy := float(ny - gy)
				_heap_push(ng + sqrt(hdx * hdx + hdy * hdy), ni)

	if not found:
		_store_cache(ckey, PackedVector2Array())
		return PackedVector2Array()

	var rev_cells := PackedInt32Array()
	var c := gi
	while c != si and c != -1:
		rev_cells.append(c)
		c = _came_arr[c]
	var pts := PackedVector2Array()
	var tile_f := float(EaglesRoadMap.TILE)
	for ri in range(rev_cells.size() - 1, -1, -1):
		var ci := rev_cells[ri]
		pts.append(Vector2((float(ci % w) + 0.5) * tile_f, (float(ci / w) + 0.5) * tile_f))
	if pts.is_empty() or pts[pts.size() - 1].distance_to(to) > 4.0:
		pts.append(to)

	# String-pull smoothing
	var out := PackedVector2Array()
	var anchor := from
	var i := 0
	var pn := pts.size()
	while i < pn:
		var far := i
		for j in range(i + 1, pn):
			if clear_line(anchor, pts[j]):
				far = j
			else:
				break
		out.append(pts[far])
		anchor = pts[far]
		i = far + 1

	_store_cache(ckey, out)
	var dup := out.duplicate()
	if not dup.is_empty():
		dup[dup.size() - 1] = to
	return dup

func _store_cache(ckey: int, path: PackedVector2Array) -> void:
	var old_key := _cache_order[_cache_head]
	if old_key != -1:
		_path_cache.erase(old_key)
	_cache_order[_cache_head] = ckey
	_cache_head = (_cache_head + 1) % CACHE_CAP
	_path_cache[ckey] = path

func _heap_push(f: float, id: int) -> void:
	var i := _heap_n
	if i >= _heap_f.size():
		var ns := _heap_f.size() * 2
		_heap_f.resize(ns)
		_heap_id.resize(ns)
	_heap_n += 1
	_heap_f[i] = f
	_heap_id[i] = id
	while i > 0:
		var p := (i - 1) >> 1
		if _heap_f[p] <= _heap_f[i]:
			break
		var tf := _heap_f[p]; _heap_f[p] = _heap_f[i]; _heap_f[i] = tf
		var ti := _heap_id[p]; _heap_id[p] = _heap_id[i]; _heap_id[i] = ti
		i = p

func _heap_pop() -> int:
	var top := _heap_id[0]
	_heap_n -= 1
	if _heap_n > 0:
		_heap_f[0] = _heap_f[_heap_n]
		_heap_id[0] = _heap_id[_heap_n]
		var i := 0
		var n := _heap_n
		while true:
			var l := (i << 1) + 1
			var r := l + 1
			var m := i
			if l < n and _heap_f[l] < _heap_f[m]: m = l
			if r < n and _heap_f[r] < _heap_f[m]: m = r
			if m == i: break
			var tf := _heap_f[m]; _heap_f[m] = _heap_f[i]; _heap_f[i] = tf
			var ti := _heap_id[m]; _heap_id[m] = _heap_id[i]; _heap_id[i] = ti
			i = m
	return top

## Measures local passable width perpendicular to `heading` for narrow-pass column compression.
func corridor_width_at(p: Vector2, heading: float, max_half := 42.0) -> float:
	var fwd := Vector2(cos(heading), sin(heading))
	var right := Vector2(-fwd.y, fwd.x)
	var min_w := max_half * 2.0
	for k in 2:
		var probe := p + fwd * (0.0 if k == 0 else 12.0)
		var rc := 0.0
		var lc := 0.0
		var s := 6.0
		while s <= max_half:
			if map.passable(probe + right * s): rc = s
			else: break
			s += 6.0
		s = 6.0
		while s <= max_half:
			if map.passable(probe - right * s): lc = s
			else: break
			s += 6.0
		min_w = minf(min_w, rc + lc)
	return min_w

func project_passable(desired: Vector2, fallback: Vector2) -> Vector2:
	if map.passable(desired) and map.reachable(desired) and clear_line(fallback, desired):
		return desired
	for r: float in [6.0, 12.0, 18.0, 26.0]:
		for k in 10:
			var cand: Vector2 = desired + Vector2.from_angle(k * TAU / 10.0) * r
			if map.passable(cand) and map.reachable(cand) and clear_line(fallback, cand):
				return cand
	if map.passable(desired) and map.reachable(desired):
		return desired
	for t: float in [0.7, 0.4, 0.2]:
		var p := fallback.lerp(desired, t)
		if map.passable(p) and map.reachable(p):
			return p
	if map.passable(fallback) and map.reachable(fallback):
		return fallback
	var nt := _nearest_open(map.world_to_tile(desired))
	return map.tile_to_world(nt.x, nt.y)

func _nearest_open(t: Vector2i) -> Vector2i:
	if map.passable_tile(t.x, t.y): return t
	for r in range(1, 6):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var q := Vector2i(clampi(t.x + dx, 0, EaglesRoadMap.W_TILES - 1), clampi(t.y + dy, 0, EaglesRoadMap.H_TILES - 1))
				if map.passable_tile(q.x, q.y): return q
	return t
