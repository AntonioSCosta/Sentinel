class_name WorldNavigator
extends RefCounted
## Terrain-dependent A* pathfinding, route preview, and precomputed settlement travel matrix
## for any WorldDefinition. Zero rendering dependencies.

const BASE_SPEED_KMH := 4.0
const TRAVEL_PACE := 0.60   ## Matches experiments/godot-sentinel-2d/data/campaign/world_rules.json
const RATIONS_PER_DAY := 1.0

var world: WorldDefinition
var _astar_lus: AStarGrid2D
var _astar_rom: AStarGrid2D
var _travel_matrix_cache := {}


func _init(p_world: WorldDefinition) -> void:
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
			var rule: Dictionary = WorldDefinition.TERRAIN_RULES[world.kind_at(c)]
			var spd := float(rule.speed)
			var rcost := float(rule.roman_cost)
			if spd <= 0.0 or (roman and rcost <= 0.0):
				g.set_point_solid(c, true)
			else:
				g.set_point_weight_scale(c, rcost if roman else 1.0 / spd)
	return g


func nearest_passable(c: Vector2i, open_paths: Dictionary = {}, roman: bool = false) -> Vector2i:
	if world.in_bounds(c) and world.passable(c, open_paths, roman):
		return c
	for r in range(1, 6):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var n := c + Vector2i(dx, dy)
				if world.in_bounds(n) and world.passable(n, open_paths, roman):
					return n
	return c


## Computes A* path in world km coordinates (cell centers, excluding start cell).
func find_path(from_km: Vector2, to_km: Vector2, side: String = "lus", open_paths: Dictionary = {}, shut_kinds: Array = []) -> Array[Vector2]:
	var roman := side == "rom"
	var g: AStarGrid2D = _astar_rom if roman else _astar_lus
	var opened: Array[Vector2i] = []
	var closed: Array[Vector2i] = []
	var start_cell := world.km_to_cell(from_km)

	if not shut_kinds.is_empty():
		for cr in world.crossings:
			if str(cr.kind) in shut_kinds and not bool(cr.get("hidden", false)):
				var cc := Vector2i(int(cr.cell[0]), int(cr.cell[1]))
				if cc != start_cell:
					g.set_point_solid(cc, true)
					closed.append(cc)

	if not roman and not open_paths.is_empty():
		for c: Vector2i in world.hidden_cells:
			var hp: Dictionary = world.hidden_cells[c]
			if open_paths.has(hp.id):
				g.set_point_solid(c, false)
				var spd := float(WorldDefinition.TERRAIN_RULES[hp.kind].speed)
				g.set_point_weight_scale(c, 1.0 / maxf(0.1, spd))
				opened.append(c)

	var a := nearest_passable(start_cell, {} if roman else open_paths, roman)
	var b := nearest_passable(world.km_to_cell(to_km), {} if roman else open_paths, roman)
	var ids: Array[Vector2i] = []
	if world.in_bounds(a) and world.in_bounds(b):
		ids = g.get_id_path(a, b)

	for c in closed:
		g.set_point_solid(c, false)
	for c in opened:
		var base_rule: Dictionary = WorldDefinition.TERRAIN_RULES[world.kind_at(c)]
		var base_spd := float(base_rule.speed)
		g.set_point_solid(c, base_spd <= 0.0)
		if base_spd > 0.0:
			g.set_point_weight_scale(c, 1.0 / base_spd)

	var out: Array[Vector2] = []
	for i in range(1, ids.size()):
		out.append(world.cell_center_km(ids[i]))
	return out


## Full route preview for player navigation and strategic decision-making.
func preview_route(from_km: Vector2, to_km: Vector2, side: String = "lus", open_paths: Dictionary = {}, shut_kinds: Array = [],
		load_factor: float = 1.0, weather_speed: float = 1.0) -> Dictionary:
	var pts := find_path(from_km, to_km, side, open_paths, shut_kinds)
	if pts.is_empty():
		return {
			"reachable": false, "points": [], "distance_km": 0.0, "hours": 0.0,
			"rations": 0.0, "fatigue": 0.0, "crossings": [], "roman_road_cells": 0, "terrains": {}
		}
	var dist := 0.0
	var hours := 0.0
	var fatigue := 0.0
	var prev := from_km
	var crossings_hit: Array[String] = []
	var roman_road_cells := 0
	var terrain_counts := {}
	for p in pts:
		var seg := prev.distance_to(p)
		var c := world.km_to_cell(p)
		var k := world.kind_at(c) if side == "rom" else world.kind_for(c, open_paths)
		var rule: Dictionary = WorldDefinition.TERRAIN_RULES[k]
		var spd := float(rule.speed) * BASE_SPEED_KMH * TRAVEL_PACE * clampf(load_factor, 0.5, 1.2) * clampf(weather_speed, 0.5, 1.2)
		var seg_h := seg / maxf(0.2, spd)
		dist += seg
		hours += seg_h
		fatigue += seg_h * float(rule.fatigue)
		terrain_counts[k] = int(terrain_counts.get(k, 0)) + 1
		if k in ["road", "bridge"]:
			roman_road_cells += 1
		if k in ["ford", "bridge", "shallows", "pass"] and not crossings_hit.has(k):
			crossings_hit.append(k)
		prev = p
	return {
		"reachable": true,
		"points": pts,
		"distance_km": snappedf(dist, 0.1),
		"hours": snappedf(hours, 0.1),
		"rations": snappedf(hours / 24.0 * RATIONS_PER_DAY, 0.1),
		"fatigue": snappedf(fatigue, 0.1),
		"crossings": crossings_hit,
		"roman_road_cells": roman_road_cells,
		"terrains": terrain_counts,
	}


## Computes or returns cached settlement-to-settlement travel distance & time matrix (used by R9-A & AI).
func settlement_travel_matrix(open_paths: Dictionary = {}) -> Dictionary:
	var cache_key := ",".join(open_paths.keys())
	if _travel_matrix_cache.has(cache_key):
		return _travel_matrix_cache[cache_key]
	var matrix := {}
	for a in world.settlements:
		var aid := str(a.id)
		matrix[aid] = {}
		var apos := world.site_pos_km(aid)
		for b in world.settlements:
			var bid := str(b.id)
			if aid == bid:
				matrix[aid][bid] = {"distance_km": 0.0, "lus_hours": 0.0, "rom_hours": 0.0, "crossings": []}
				continue
			var bpos := world.site_pos_km(bid)
			var lus := preview_route(apos, bpos, "lus", open_paths)
			var rom := preview_route(apos, bpos, "rom", {})
			matrix[aid][bid] = {
				"reachable": lus.reachable,
				"distance_km": lus.distance_km,
				"lus_hours": lus.hours,
				"rom_hours": rom.hours if rom.reachable else -1.0,
				"crossings": lus.crossings,
			}
	_travel_matrix_cache[cache_key] = matrix
	return matrix
