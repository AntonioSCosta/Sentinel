class_name Nav2D
extends RefCounted
## 2D tactical navigation over EaglesRoadMap (16px tiles).
## Adapted from TacticalNavigation (commit 2337e0d): A* with binary heap, string-pull smoothing,
## destination accessibility validation with explicit reasons, and corridor width probing.

var map: EaglesRoadMap
var searches := 0                    ## ways searched for so far, for the tests and the benchmark
var _astar: AStarGrid2D
var _open := PackedInt32Array()
var _seen := PackedFloat32Array()    ## map.cost as it was when the two above were made
var _stale := true

func _init(p_map: EaglesRoadMap) -> void:
	map = p_map

func validate_destination(from: Vector2, to: Vector2) -> Dictionary:
	look_for_changes()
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
	if _stale: _look_again()
	var cost := map.cost
	var open := _open
	var w := map.width_tiles
	var right := map.width_px - 8.0
	var bottom := map.height_px - 8.0
	var dist := a.distance_to(b)
	var steps := int(dist / 6.0) + 1
	var pace := dist / float(steps)
	var i := 0
	while i <= steps:
		var p := a.lerp(b, float(i) / float(steps))
		if p.x < 8.0 or p.y < 8.0 or p.x > right or p.y > bottom:
			return false
		var t := int(p.y / T) * w + int(p.x / T)
		if cost[t] <= 0.0:
			return false
		# R10-A: with nothing in the way for so many tiles around, the samples inside them need no looking at.
		i += maxi(1, int((open[t] - 1) * T / pace)) if pace > 0.0 else 1
	return true

## R10-A: the engine's own A* (the same steps and the same costs as the one in GDScript it replaces, some thirty times faster).
func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	look_for_changes()
	if clear_line(from, to) and map.passable(to):
		return PackedVector2Array([to])
	if _stale: _look_again()
	var s := _nearest_open(map.world_to_tile(from))
	var g := map.world_to_tile(to)
	if not map.passable_tile(g.x, g.y):
		return PackedVector2Array()
	searches += 1
	var cells := _astar.get_id_path(s, g)
	if cells.is_empty():
		return PackedVector2Array()
	var pts := PackedVector2Array()
	for i in range(1, cells.size()):
		pts.append(map.tile_to_world(cells[i].x, cells[i].y))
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

## The ground changed (a palisade went up or came down), or has not been looked at yet: `_open` is how many tiles away the
## nearest tile nobody can stand on is, the outermost ring of the map counting as one, and `_astar` the same ground for the engine.
func _look_again() -> void:
	var w := map.width_tiles
	var h := map.height_tiles
	var cost := map.cost
	if _astar == null:
		_astar = AStarGrid2D.new()
		_astar.region = Rect2i(0, 0, w, h)
		_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		_astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_EUCLIDEAN
		_astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_EUCLIDEAN
		_astar.update()
	for i in cost.size():
		if _seen.size() == cost.size() and _seen[i] == cost[i]: continue
		var at := Vector2i(i % w, i / w)
		_astar.set_point_solid(at, cost[i] <= 0.0)
		_astar.set_point_weight_scale(at, maxf(cost[i], 0.0))
	_open.resize(w * h)
	for y in h:
		for x in w:
			var i := y * w + x
			_open[i] = 0 if cost[i] <= 0.0 else (1 if x == 0 or y == 0 or x == w - 1 or y == h - 1 else mini(mini(_open[i - 1], _open[i - w]), mini(_open[i - w - 1], _open[i - w + 1])) + 1)
	for y in range(h - 2, 0, -1):
		for x in range(w - 2, 0, -1):
			var i := y * w + x
			if _open[i] > 1: _open[i] = mini(_open[i], mini(mini(_open[i + 1], _open[i + w]), mini(_open[i + w - 1], _open[i + w + 1])) + 1)
	_seen = cost.duplicate()
	_stale = false

## To be called by whoever writes in map.cost.
func ground_changed() -> void:
	_stale = true

## R10-B: for whoever wrote there and did not say so (an authored wall, a test): asked at every step and before every order, not at every look.
func look_for_changes() -> void:
	if _seen != map.cost: _stale = true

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
	look_for_changes()
	var fwd := Vector2(cos(heading), sin(heading))
	var right := Vector2(-fwd.y, fwd.x)
	var min_w := max_half * 2.0
	for look: float in [0.0, 18.0]:
		var probe: Vector2 = pos + fwd * look
		if not map.passable(probe): continue
		min_w = minf(min_w, _room(probe, right, max_half) + _room(probe, -right, max_half))
	return min_w

## How far one can go that way, in paces of 5 px, before something bars it. R10-A: over open ground in as few looks as there are.
func _room(from: Vector2, dir: Vector2, max_half: float) -> float:
	if _stale: _look_again()
	var free := 0.0
	var s := 5.0
	while s <= max_half:
		var p := from + dir * s
		if not map.passable(p): break
		var t := map.idx(int(p.x / EaglesRoadMap.TILE), int(p.y / EaglesRoadMap.TILE))
		var more := maxi(0, int((_open[t] - 1) * EaglesRoadMap.TILE / 5.0))
		free = minf(s + more * 5.0, floorf(max_half / 5.0) * 5.0)
		s += (more + 1) * 5.0
	return free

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
