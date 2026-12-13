class_name TacticalNavigation
extends RefCounted
## Tactical navigation over Tribola's NavGrid, Valley, and Terrain.
## Provides destination reachability validation (with clear player-facing reasons),
## A* routing, local corridor width probing for narrow passages, and safe fallback points.

const PLAY_MARGIN := 3.0
const MAX_DEST_SNAP := 3.2

var nav: NavGrid
var valley: Valley
var terrain: Terrain

func _init(p_nav: NavGrid, p_valley: Valley, p_terrain: Terrain) -> void:
	nav = p_nav
	valley = p_valley
	terrain = p_terrain

## Validates whether `to` is a reachable, passable destination from `from`.
## Returns {valid: bool, reason: String, point: Vector2, path: PackedVector2Array, slope_deg: float}.
func validate_destination(from: Vector2, to: Vector2) -> Dictionary:
	if to.x < PLAY_MARGIN or to.x > Valley.W - PLAY_MARGIN or to.y < PLAY_MARGIN or to.y > Valley.H - PLAY_MARGIN:
		return {"valid": false, "reason": "Outside playable valley", "point": to, "path": PackedVector2Array(), "slope_deg": 0.0}
	var nrm := terrain.normal_at(to.x, to.y)
	var slope_deg := rad_to_deg(acos(clampf(nrm.y, -1.0, 1.0)))
	if not nav.passable(to.x, to.y):
		var reason := "Steep cliff (%.0f°)" % slope_deg if nrm.y < 0.7 else "Blocked by granite"
		return {"valid": false, "reason": reason, "point": to, "path": PackedVector2Array(), "slope_deg": slope_deg}
	if not nav.reachable(to.x, to.y):
		return {"valid": false, "reason": "Unreachable cliff ledge", "point": to, "path": PackedVector2Array(), "slope_deg": slope_deg}
	var path := find_path_checked(from, to)
	if path.is_empty():
		return {"valid": false, "reason": "No passable route", "point": to, "path": PackedVector2Array(), "slope_deg": slope_deg}
	var end_pt := path[path.size() - 1]
	if end_pt.distance_to(to) > MAX_DEST_SNAP:
		return {"valid": false, "reason": "Blocked route to target", "point": to, "path": PackedVector2Array(), "slope_deg": slope_deg}
	return {"valid": true, "reason": "", "point": end_pt, "path": path, "slope_deg": slope_deg}

## Exact A* route that returns an empty array if `to` cannot actually be reached.
func find_path_checked(from: Vector2, to: Vector2) -> PackedVector2Array:
	if nav._clear_line(from, to) and nav.passable(to.x, to.y):
		return PackedVector2Array([to])
	var s := nav._nearest_open(nav._cell(from.x, from.y))
	var g := nav._cell(to.x, to.y)
	if nav.cost[g.y * NavGrid.NX + g.x] <= 0.0:
		return PackedVector2Array()
	var si := s.y * NavGrid.NX + s.x
	var gi := g.y * NavGrid.NX + g.x
	var gcost := {si: 0.0}
	var came := {}
	var heap: Array = [[0.0, si]]
	var closed := {}
	while not heap.is_empty():
		var cur: int = NavGrid._pop(heap)[1]
		if cur == gi:
			break
		if closed.has(cur):
			continue
		closed[cur] = true
		var cx := cur % NavGrid.NX
		var cz := cur / NavGrid.NX
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			var nx_: int = cx + d.x
			var nz_: int = cz + d.y
			if nx_ < 0 or nz_ < 0 or nx_ >= NavGrid.NX or nz_ >= NavGrid.NZ:
				continue
			var ni := nz_ * NavGrid.NX + nx_
			var k := nav.cost[ni]
			if k <= 0.0 or closed.has(ni):
				continue
			if d.x != 0 and d.y != 0 and (nav.cost[cz * NavGrid.NX + nx_] <= 0.0 or nav.cost[nz_ * NavGrid.NX + cx] <= 0.0):
				continue
			var ng: float = gcost[cur] + k * (1.414 if d.x != 0 and d.y != 0 else 1.0)
			if not gcost.has(ni) or ng < gcost[ni]:
				gcost[ni] = ng
				came[ni] = cur
				NavGrid._push(heap, [ng + Vector2(nx_ - g.x, nz_ - g.y).length(), ni])
	if gi != si and not came.has(gi):
		return PackedVector2Array()
	var cells := []
	var c := gi
	while c != si:
		cells.push_front(c)
		c = came[c]
	var pts := PackedVector2Array()
	for ci in cells:
		pts.append(Vector2(NavGrid.X0 + (ci % NavGrid.NX + 0.5) * NavGrid.CELL, NavGrid.Z0 + (ci / NavGrid.NX + 0.5) * NavGrid.CELL))
	if pts.is_empty() or pts[pts.size() - 1].distance_to(to) > 0.25:
		pts.append(to)
	# String-pull smoothing while preserving clearance
	var out := PackedVector2Array()
	var anchor := from
	var i := 0
	while i < pts.size():
		var j := pts.size() - 1
		while j > i and not nav._clear_line(anchor, pts[j]):
			j -= 1
		out.append(pts[j])
		anchor = pts[j]
		i = j + 1
	return out

## Probes lateral passable corridor width (metres) perpendicular to `heading` around `pos` and a little ahead.
func corridor_width_at(pos: Vector2, heading: float, max_half := 4.5) -> float:
	var fwd := Vector2(sin(heading), cos(heading))
	var min_w := max_half * 2.0
	for look: float in [0.0, 2.8]:
		var probe: Vector2 = pos + fwd * look
		if not passable(probe):
			continue
		var right := Vector2(fwd.y, -fwd.x)
		var r_clear := 0.0
		var l_clear := 0.0
		var step := 0.65
		var s := step
		while s <= max_half:
			if passable(probe + right * s): r_clear = s
			else: break
			s += step
		s = step
		while s <= max_half:
			if passable(probe - right * s): l_clear = s
			else: break
			s += step
		min_w = minf(min_w, r_clear + l_clear)
	return min_w

func passable(p: Vector2) -> bool:
	if p.x < PLAY_MARGIN or p.x > Valley.W - PLAY_MARGIN or p.y < PLAY_MARGIN or p.y > Valley.H - PLAY_MARGIN:
		return false
	return nav.passable(p.x, p.y)

func clear_line(a: Vector2, b: Vector2) -> bool:
	return nav._clear_line(a, b)

func speed_factor(p: Vector2) -> float:
	return nav.speed_factor(p.x, p.y)

## Projects `desired` onto nearest passable, reachable point close to `fallback_origin`.
func project_passable(desired: Vector2, fallback_origin: Vector2) -> Vector2:
	if passable(desired) and nav.reachable(desired.x, desired.y) and clear_line(fallback_origin, desired):
		return desired
	for r: float in [0.7, 1.4, 2.1, 2.8, 3.6]:
		for k in 10:
			var cand: Vector2 = desired + Vector2.from_angle(k * TAU / 10.0) * r
			if passable(cand) and nav.reachable(cand.x, cand.y) and clear_line(fallback_origin, cand):
				return cand
	if passable(desired) and nav.reachable(desired.x, desired.y):
		return desired
	# Walk back along segment toward fallback_origin
	for t in [0.75, 0.5, 0.25]:
		var p := fallback_origin.lerp(desired, t)
		if passable(p) and nav.reachable(p.x, p.y):
			return p
	return fallback_origin

## Picks a reachable high-ground/fallback rally spot when quick-withdrawing without a clicked destination.
func safe_retreat_point(from: Vector2, away_from := Vector2.ZERO) -> Vector2:
	var best := from
	var best_score := -INF
	var away_dir := (from - away_from).normalized() if away_from != Vector2.ZERO and from.distance_to(away_from) > 1.0 else Vector2(0.0, 1.0)
	for r: float in [16.0, 24.0, 32.0]:
		for k in 16:
			var ang := k * TAU / 16.0
			var cand: Vector2 = from + Vector2(cos(ang), sin(ang)) * r
			var chk := validate_destination(from, cand)
			if not chk["valid"]:
				continue
			var h := terrain.height_at(cand.x, cand.y)
			var cover := maxf(valley.forest(cand.x, cand.y), valley.heath(cand.x, cand.y))
			var align: float = (cand - from).normalized().dot(away_dir)
			var sc: float = h * 0.45 + cover * 6.0 + align * 8.0 - valley.water_mask(cand.x, cand.y) * 10.0
			if sc > best_score:
				best_score = sc
				best = chk["point"]
	return best
