class_name WorldPathfinder
extends RefCounted
## Terrain-weighted A* pathfinding and route analysis for the R7-A regional prototype.
## Supports Lusitanian vs Roman traversal costs, discovered hidden paths, and route previews.

const BASE_SPEED_KMH := 4.0
const TRAVEL_PACE := 0.60   ## Matches world_rules.json travel.pace (2.4 km/h on plain)
const RATIONS_PER_DAY := 1.0

var world: WorldPrototypeData
var _astar_lus: AStarGrid2D
var _astar_rom: AStarGrid2D


func _init(p_world: WorldPrototypeData) -> void:
	world = p_world
	_astar_lus = _build_grid(false)
	_astar_rom = _build_grid(true)


func _build_grid(roman: bool) -> AStarGrid2D:
	var g := AStarGrid2D.new()
	g.region = Rect2i(0, 0, world.width, world.height)
	g.cell_size = Vector2(1, 1)
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	g.default_compute_heuristic = AStarGrid2D.HEURISTIC_EUCLIDEAN
	g.update()
	for y in world.height:
		for x in world.width:
			var c := Vector2i(x, y)
			var rule: Dictionary = WorldPrototypeData.TERRAIN_RULES[world.kind_at(c)]
			var spd := float(rule.speed)
			var rcost := float(rule.roman_cost)
			if spd <= 0.0 or (roman and rcost <= 0.0):
				g.set_point_solid(c, true)
			else:
				g.set_point_weight_scale(c, rcost if roman else 1.0 / spd)
	return g


static func cell_of(pos_km: Vector2) -> Vector2i:
	return Vector2i(floori(pos_km.x), floori(pos_km.y))


func nearest_passable(c: Vector2i, open_paths: Dictionary = {}) -> Vector2i:
	if world.in_bounds(c) and world.passable(c, open_paths):
		return c
	for r in range(1, 5):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var n := c + Vector2i(dx, dy)
				if world.in_bounds(n) and world.passable(n, open_paths):
					return n
	return c


## Computes A* path in world km coordinates (cell centers, excluding start cell).
func find_path(from_km: Vector2, to_km: Vector2, side: String = "lus", open_paths: Dictionary = {}, shut_kinds: Array = []) -> Array[Vector2]:
	var g: AStarGrid2D = _astar_rom if side == "rom" else _astar_lus
	var opened: Array[Vector2i] = []
	var closed: Array[Vector2i] = []

	if not shut_kinds.is_empty():
		for cr in world.crossings:
			if cr.kind in shut_kinds:
				var cc := Vector2i(cr.cell[0], cr.cell[1])
				if cc != cell_of(from_km):
					g.set_point_solid(cc, true)
					closed.append(cc)

	if side == "lus" and not open_paths.is_empty():
		for c: Vector2i in world.hidden_paths:
			var hp: Dictionary = world.hidden_paths[c]
			if open_paths.has(hp.id):
				g.set_point_solid(c, false)
				var spd := float(WorldPrototypeData.TERRAIN_RULES[hp.kind].speed)
				g.set_point_weight_scale(c, 1.0 / maxf(0.1, spd))
				opened.append(c)

	var a := nearest_passable(cell_of(from_km), open_paths if side == "lus" else {})
	var b := nearest_passable(cell_of(to_km), open_paths if side == "lus" else {})
	var ids: Array[Vector2i] = []
	if world.in_bounds(a) and world.in_bounds(b):
		ids = g.get_id_path(a, b)

	for c in closed:
		g.set_point_solid(c, false)
	for c in opened:
		var base_rule: Dictionary = WorldPrototypeData.TERRAIN_RULES[world.kind_at(c)]
		var base_spd := float(base_rule.speed)
		g.set_point_solid(c, base_spd <= 0.0)
		if base_spd > 0.0:
			g.set_point_weight_scale(c, 1.0 / base_spd)

	var out: Array[Vector2] = []
	for i in range(1, ids.size()):
		out.append(Vector2(ids[i].x + 0.5, ids[i].y + 0.5))
	return out


## Summarizes a route for UI route preview and strategic travel decisions.
func preview_route(from_km: Vector2, to_km: Vector2, open_paths: Dictionary = {}) -> Dictionary:
	var pts := find_path(from_km, to_km, "lus", open_paths)
	if pts.is_empty():
		return {"reachable": false, "points": [], "distance_km": 0.0, "hours": 0.0, "rations": 0.0, "crossings": [], "terrains": {}}
	var dist := 0.0
	var hours := 0.0
	var prev := from_km
	var crossings_hit: Array[String] = []
	var terrain_counts := {}
	for p in pts:
		var seg := prev.distance_to(p)
		var c := cell_of(p)
		var k := world.kind_for(c, open_paths)
		var spd := float(WorldPrototypeData.TERRAIN_RULES[k].speed) * BASE_SPEED_KMH * TRAVEL_PACE
		dist += seg
		hours += seg / maxf(0.2, spd)
		terrain_counts[k] = int(terrain_counts.get(k, 0)) + 1
		if k in ["ford", "bridge", "shallows", "pass"] and not crossings_hit.has(k):
			crossings_hit.append(k)
		prev = p
	return {
		"reachable": true,
		"points": pts,
		"distance_km": snappedf(dist, 0.1),
		"hours": snappedf(hours, 0.1),
		"rations": snappedf(hours / 24.0 * RATIONS_PER_DAY, 0.1),
		"crossings": crossings_hit,
		"terrains": terrain_counts,
	}
