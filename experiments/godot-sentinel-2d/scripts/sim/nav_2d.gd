class_name Nav2D
extends RefCounted
## 2D tactical navigation over EaglesRoadMap (16px tiles).
## Adapted from TacticalNavigation (commit 2337e0d): A* with binary heap, string-pull smoothing,
## destination accessibility validation with explicit reasons, and corridor width probing.

const _DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]

var map: EaglesRoadMap

func _init(p_map: EaglesRoadMap) -> void:
	map = p_map

func validate_destination(from: Vector2, to: Vector2) -> Dictionary:
	if to.x < 10.0 or to.y < 10.0 or to.x > map.width_px - 10.0 or to.y > map.height_px - 10.0:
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

func clear_line(a: Vector2, b: Vector2) -> bool:
	# map.passable() written out: this is asked tens of thousands of times a second
	const T := EaglesRoadMap.TILE
	var cost := map.cost
	var w := map.width_tiles
	var right := map.width_px - 8.0
	var bottom := map.height_px - 8.0
	var dist := a.distance_to(b)
	var steps := int(dist / 6.0) + 1
	for i in steps + 1:
		var p := a.lerp(b, float(i) / float(steps))
		if p.x < 8.0 or p.y < 8.0 or p.x > right or p.y > bottom or cost[int(p.y / T) * w + int(p.x / T)] <= 0.0:
			return false
	return true

func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	if clear_line(from, to) and map.passable(to):
		return PackedVector2Array([to])
	var s := _nearest_open(map.world_to_tile(from))
	var g := map.world_to_tile(to)
	if not map.passable_tile(g.x, g.y):
		return PackedVector2Array()
	var si := map.idx(s.x, s.y)
	var gi := map.idx(g.x, g.y)
	var w := map.width_tiles
	var h := map.height_tiles
	var cost := map.cost
	var gcost := PackedFloat64Array()
	gcost.resize(w * h)
	gcost.fill(INF)
	gcost[si] = 0.0
	var came := PackedInt32Array()
	came.resize(w * h)
	came.fill(-1)
	var closed := PackedByteArray()
	closed.resize(w * h)
	var heap: Array = [[0.0, si]]
	while not heap.is_empty():
		var cur: int = _pop(heap)[1]
		if cur == gi:
			break
		if closed[cur] == 1:
			continue
		closed[cur] = 1
		var cx := cur % w
		var cy := cur / w
		var here := gcost[cur]
		for d: Vector2i in _DIRS:
			var nx := cx + d.x; var ny := cy + d.y
			if nx < 0 or ny < 0 or nx >= w or ny >= h: continue
			var ni := ny * w + nx
			var k := cost[ni]
			if k <= 0.0 or closed[ni] == 1: continue
			var diagonal := d.x != 0 and d.y != 0
			if diagonal and (cost[cy * w + nx] <= 0.0 or cost[ny * w + cx] <= 0.0):
				continue
			var ng: float = here + k * (1.414 if diagonal else 1.0)
			if ng < gcost[ni]:
				gcost[ni] = ng
				came[ni] = cur
				_push(heap, [ng + Vector2(nx - g.x, ny - g.y).length(), ni])
	if gi != si and came[gi] < 0:
		return PackedVector2Array()
	var cells: Array[int] = []
	var c := gi
	while c != si:
		cells.push_front(c)
		c = came[c]
	var pts := PackedVector2Array()
	for ci in cells:
		pts.append(map.tile_to_world(ci % map.width_tiles, ci / map.width_tiles))
	if pts.is_empty() or pts[pts.size() - 1].distance_to(to) > 4.0:
		pts.append(to)
	# String-pull smoothing
	var out := PackedVector2Array()
	var anchor := from
	var i := 0
	while i < pts.size():
		var j := pts.size() - 1
		while j > i and not clear_line(anchor, pts[j]):
			j -= 1
		out.append(pts[j])
		anchor = pts[j]
		i = j + 1
	return out

## Every tile that can be walked to from `from` (1), with the tiles in `shut` closed.
func region_from(from: Vector2, shut := PackedInt32Array()) -> PackedByteArray:
	var w := map.width_tiles
	var out := PackedByteArray()
	out.resize(w * map.height_tiles)
	for i in shut: out[i] = 2
	var start := _nearest_open(map.world_to_tile(from))
	var queue := PackedInt32Array([map.idx(start.x, start.y)])
	out[queue[0]] = 1
	var k := 0
	while k < queue.size():
		var at := queue[k]
		k += 1
		var x := at % w
		for n: int in [at - 1 if x > 0 else -1, at + 1 if x < w - 1 else -1, at - w, at + w]:
			if n < 0 or n >= out.size() or out[n] != 0 or map.cost[n] <= 0.0: continue
			out[n] = 1
			queue.append(n)
	for i in shut: out[i] = 0
	return out

func corridor_width_at(pos: Vector2, heading: float, max_half := 34.0) -> float:
	var fwd := Vector2(cos(heading), sin(heading))
	var right := Vector2(-fwd.y, fwd.x)
	var min_w := max_half * 2.0
	for look: float in [0.0, 18.0]:
		var probe: Vector2 = pos + fwd * look
		if not map.passable(probe): continue
		var rc := 0.0; var lc := 0.0
		var s := 5.0
		while s <= max_half:
			if map.passable(probe + right * s): rc = s
			else: break
			s += 5.0
		s = 5.0
		while s <= max_half:
			if map.passable(probe - right * s): lc = s
			else: break
			s += 5.0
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
				var q := Vector2i(clampi(t.x + dx, 0, map.width_tiles - 1), clampi(t.y + dy, 0, map.height_tiles - 1))
				if map.passable_tile(q.x, q.y): return q
	return t

static func _push(h: Array, e: Array) -> void:
	h.append(e)
	var i := h.size() - 1
	while i > 0:
		var p := (i - 1) / 2
		if h[p][0] <= h[i][0]: break
		var tmp = h[p]; h[p] = h[i]; h[i] = tmp; i = p

static func _pop(h: Array) -> Array:
	var top: Array = h[0]
	var last: Array = h.pop_back()
	if not h.is_empty():
		h[0] = last
		var i := 0
		while true:
			var l := i * 2 + 1; var r := l + 1; var m := i
			if l < h.size() and h[l][0] < h[m][0]: m = l
			if r < h.size() and h[r][0] < h[m][0]: m = r
			if m == i: break
			var tmp = h[m]; h[m] = h[i]; h[i] = tmp; i = m
	return top

