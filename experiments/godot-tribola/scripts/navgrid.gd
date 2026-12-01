class_name NavGrid
extends RefCounted
## Walkability of the gorge on a 2 m grid: steep granite faces and tors are blocked, water and thick cover are slow.
## A* over the grid (8-neighbour, binary heap) with line-of-walk smoothing gives squad paths. Boulders that come to
## rest block their cells at runtime.

const CELL := 2.0
const X0 := -14.0
const Z0 := -14.0
const NX := 136
const NZ := 96

var cost := PackedFloat32Array()      # <= 0 blocked, else traversal cost multiplier
var valley: Valley
var terrain: Terrain

func _init(p_valley: Valley, p_terrain: Terrain, rocks: Array) -> void:
	valley = p_valley; terrain = p_terrain
	cost.resize(NX * NZ)
	for j in NZ:
		for i in NX:
			var x := X0 + (i + 0.5) * CELL; var z := Z0 + (j + 0.5) * CELL
			var n := terrain.normal_at(x, z)
			var c := 1.0 + (1.0 - n.y) * 5.0
			if n.y < 0.7: c = 0.0
			c *= 1.0 + valley.water_mask(x, z) * 2.0 + valley.forest(x, z) * 0.3
			cost[j * NX + i] = c
	for r: Vector3 in rocks: block_circle(r.x, r.y, r.z, true)   # Vector3(x, z, radius)

func _cell(x: float, z: float) -> Vector2i:
	return Vector2i(clampi(int((x - X0) / CELL), 0, NX - 1), clampi(int((z - Z0) / CELL), 0, NZ - 1))

## Cells connected to the valley floor (flood fill from the road): ledges cut off by the cliff are not reachable.
var reach := PackedByteArray()

func compute_reach(seeds: Array) -> void:
	reach.resize(NX * NZ); reach.fill(0)
	var queue: Array[int] = []
	for p: Vector2 in seeds:
		var c := _nearest_open(_cell(p.x, p.y))
		var i := c.y * NX + c.x
		if reach[i] == 0: reach[i] = 1; queue.append(i)
	var head := 0
	while head < queue.size():
		var cur := queue[head]; head += 1
		var cx := cur % NX; var cz := cur / NX
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx_: int = cx + d.x; var nz_: int = cz + d.y
			if nx_ < 0 or nz_ < 0 or nx_ >= NX or nz_ >= NZ: continue
			var ni := nz_ * NX + nx_
			if reach[ni] == 0 and cost[ni] > 0.0: reach[ni] = 1; queue.append(ni)

## Debug picture of the grid (4 px per cell): red blocked, green reachable, grey open but cut off, blue road.
func save_debug(path: String) -> void:
	var img := Image.create(NX * 4, NZ * 4, false, Image.FORMAT_RGB8)
	for j in NZ:
		for i in NX:
			var k := j * NX + i
			var cx := X0 + (i + 0.5) * CELL; var cz := Z0 + (j + 0.5) * CELL
			var c := Color(0.8, 0.15, 0.1) if cost[k] <= 0.0 else (Color(0.25, 0.7, 0.3) if not reach.is_empty() and reach[k] == 1 else Color(0.35, 0.35, 0.35))
			if absf(cz - valley.road_z(cx)) < 1.0: c = c.lerp(Color(0.2, 0.4, 1.0), 0.6)
			img.fill_rect(Rect2i(i * 4, j * 4, 4, 4), c)
	img.save_png(path)

func reachable(x: float, z: float) -> bool:
	if reach.is_empty(): return passable(x, z)
	if x < X0 or z < Z0 or x > X0 + NX * CELL or z > Z0 + NZ * CELL: return true
	var c := _cell(x, z)
	return reach[c.y * NX + c.x] == 1

func passable(x: float, z: float) -> bool:
	if x < X0 or z < Z0 or x > X0 + NX * CELL or z > Z0 + NZ * CELL: return true   # off-grid margin: exits
	var c := _cell(x, z)
	return cost[c.y * NX + c.x] > 0.0

## Walking speed factor at a point (slope, water, cover).
func speed_factor(x: float, z: float) -> float:
	if x < X0 or z < Z0 or x > X0 + NX * CELL or z > Z0 + NZ * CELL: return 1.0
	var c := _cell(x, z)
	var k := cost[c.y * NX + c.x]
	return 0.4 if k <= 0.0 else clampf(1.0 / sqrt(k), 0.45, 1.0)

## Blocks the cells under a circle. `keep_road` leaves the road open (scenery never closes it; a fallen boulder does).
func block_circle(x: float, z: float, r: float, keep_road := false) -> void:
	var c0 := _cell(x - r, z - r); var c1 := _cell(x + r, z + r)
	for j in range(c0.y, c1.y + 1):
		for i in range(c0.x, c1.x + 1):
			var cx := X0 + (i + 0.5) * CELL; var cz := Z0 + (j + 0.5) * CELL
			if keep_road and absf(cz - valley.road_z(cx)) < 2.8: continue
			if Vector2(cx - x, cz - z).length() <= r + CELL * 0.35: cost[j * NX + i] = 0.0

func _nearest_open(c: Vector2i) -> Vector2i:
	if cost[c.y * NX + c.x] > 0.0: return c
	for r in range(1, 8):
		for dj in range(-r, r + 1):
			for di in range(-r, r + 1):
				var q := Vector2i(clampi(c.x + di, 0, NX - 1), clampi(c.y + dj, 0, NZ - 1))
				if cost[q.y * NX + q.x] > 0.0: return q
	return c

func _clear_line(a: Vector2, b: Vector2) -> bool:
	var steps := int(a.distance_to(b) / (CELL * 0.5)) + 1
	for s in steps + 1:
		var p := a.lerp(b, float(s) / steps)
		if not passable(p.x, p.y): return false
	return true

## Path of world points (x, z) from `from` to `to`; the last point is `to` (or the nearest open cell).
func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	if _clear_line(from, to): return PackedVector2Array([to])
	var s := _nearest_open(_cell(from.x, from.y)); var g := _nearest_open(_cell(to.x, to.y))
	var si := s.y * NX + s.x; var gi := g.y * NX + g.x
	var gcost := {si: 0.0}; var came := {}
	var heap: Array = [[0.0, si]]
	var closed := {}
	while not heap.is_empty():
		var cur: int = _pop(heap)[1]
		if cur == gi: break
		if closed.has(cur): continue
		closed[cur] = true
		var cx := cur % NX; var cz := cur / NX
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			var nx_: int = cx + d.x; var nz_: int = cz + d.y
			if nx_ < 0 or nz_ < 0 or nx_ >= NX or nz_ >= NZ: continue
			var ni := nz_ * NX + nx_
			var k := cost[ni]
			if k <= 0.0 or closed.has(ni): continue
			if d.x != 0 and d.y != 0 and (cost[cz * NX + nx_] <= 0.0 or cost[nz_ * NX + cx] <= 0.0): continue
			var ng: float = gcost[cur] + k * (1.414 if d.x != 0 and d.y != 0 else 1.0)
			if not gcost.has(ni) or ng < gcost[ni]:
				gcost[ni] = ng; came[ni] = cur
				_push(heap, [ng + Vector2(nx_ - g.x, nz_ - g.y).length(), ni])
	var cells := []
	var c := gi
	if not came.has(gi) and gi != si: return PackedVector2Array([to])
	while c != si:
		cells.push_front(c); c = came[c]
	var pts := PackedVector2Array()
	for ci in cells: pts.append(Vector2(X0 + (ci % NX + 0.5) * CELL, Z0 + (ci / NX + 0.5) * CELL))
	if pts.is_empty() or pts[pts.size() - 1].distance_to(to) > CELL * 1.5 or passable(to.x, to.y): pts.append(to)
	# string pulling: keep only the points needed for straight walks
	var out := PackedVector2Array()
	var anchor := from
	var i := 0
	while i < pts.size():
		var j := pts.size() - 1
		while j > i and not _clear_line(anchor, pts[j]): j -= 1
		out.append(pts[j]); anchor = pts[j]; i = j + 1
	return out

static func _push(h: Array, e: Array) -> void:
	h.append(e)
	var i := h.size() - 1
	while i > 0:
		var p := (i - 1) / 2
		if h[p][0] <= h[i][0]: break
		var t = h[p]; h[p] = h[i]; h[i] = t; i = p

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
			var t = h[m]; h[m] = h[i]; h[i] = t; i = m
	return top
