class_name ScenarioMapLoader
extends RefCounted
## Loads a `sentinel.godot2d.scenario/1` export into the existing 2D tactical map.
## Additive: it fills the public arrays of `EaglesRoadMap` and recomputes reachability. It does not replace the map,
## the renderer, navigation, the planner or the battle simulation.

const SUPPORTED_FORMAT := "sentinel.godot2d.scenario/1"

static func load_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed as Dictionary if typeof(parsed) == TYPE_DICTIONARY else {}


static func tile_value(name: String) -> int:
	match name:
		"GRASS": return EaglesRoadMap.TileKind.GRASS
		"MEADOW": return EaglesRoadMap.TileKind.MEADOW
		"HEATHER": return EaglesRoadMap.TileKind.HEATHER
		"FOREST_FLOOR": return EaglesRoadMap.TileKind.FOREST_FLOOR
		"HIGH_GRASS": return EaglesRoadMap.TileKind.HIGH_GRASS
		"ROAD": return EaglesRoadMap.TileKind.ROAD
		"ROAD_COBBLE": return EaglesRoadMap.TileKind.ROAD_COBBLE
		"GOAT_TRAIL": return EaglesRoadMap.TileKind.GOAT_TRAIL
		"FORD": return EaglesRoadMap.TileKind.FORD
		"BRIDGE": return EaglesRoadMap.TileKind.BRIDGE
		"STAIRS": return EaglesRoadMap.TileKind.STAIRS
		"WATER": return EaglesRoadMap.TileKind.WATER
		"CLIFF_TOP": return EaglesRoadMap.TileKind.CLIFF_TOP
		"CLIFF_FACE": return EaglesRoadMap.TileKind.CLIFF_FACE
		"CLIFF_BASE": return EaglesRoadMap.TileKind.CLIFF_BASE
		"CRAG": return EaglesRoadMap.TileKind.CRAG
	return -1


static func vec2(value: Array) -> Vector2:
	return Vector2(float(value[0]), float(value[1]))


## Apply the export to `map`. Returns `{ok, errors, counts}`. The map instance is reused, so callers keep their
## existing Nav2D, G4Planner2D and BattleSim2D wiring.
static func apply(map: EaglesRoadMap, data: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	if str(data.get("format", "")) != SUPPORTED_FORMAT:
		errors.append("Unsupported scenario format: %s" % data.get("format", "(missing)"))
	var grid: Dictionary = data.get("grid", {})
	var width := int(grid.get("w", 0))
	var height := int(grid.get("h", 0))
	var exploration: bool = str(data.get("battle", {}).get("type", "")) == "exploration" and bool(data.get("metadata", {}).get("exploration", false))
	var authored_camp: bool = str(data.get("metadata", {}).get("battlefield_art", "")) == "roman_camp"
	if width != EaglesRoadMap.W_TILES or height != EaglesRoadMap.H_TILES:
		if not (exploration or authored_camp) or width < 16 or height < 16 or width > 256 or height > 192:
			errors.append("Unsupported grid size %d x %d" % [width, height])
	if int(data.get("tile_px", EaglesRoadMap.TILE)) != EaglesRoadMap.TILE:
		errors.append("Unsupported tile scale")
	var count := width * height
	var kinds: Array = grid.get("kinds", [])
	var elev: Array = grid.get("elev", [])
	var cost: Array = grid.get("cost", [])
	var cover: Array = grid.get("cover", [])
	if kinds.size() != count or elev.size() != count or cost.size() != count or cover.size() != count:
		errors.append("Grid arrays must hold %d values" % count)
	if not errors.is_empty():
		return {"ok": false, "errors": errors, "counts": {}}

	map.width_tiles = width
	map.height_tiles = height
	map.ground_texture_path = str(data.get("metadata", {}).get("ground_texture", "")) if exploration or authored_camp else ""
	map.ground_padding = clampi(int(data.get("metadata", {}).get("ground_padding", 0)), 0, 256) if exploration or authored_camp else 0
	map.authored_stream.clear()
	map.authored_ford_y = -1000.0
	if exploration:
		for sample: Array in data.get("metadata", {}).get("stream", []):
			if sample.size() == 3:
				map.authored_stream.append(Vector3(float(sample[0]), float(sample[1]), float(sample[2])))
		map.authored_ford_y = float(data.get("metadata", {}).get("ford_y", -1000.0))
	map.reach.resize(count)
	map.kind.resize(count)
	map.elev.resize(count)
	map.cost.resize(count)
	map.cover.resize(count)
	for i in count:
		var kind := tile_value(str(kinds[i]))
		if kind < 0:
			errors.append("Unknown tile kind: %s" % kinds[i])
			continue
		map.kind[i] = kind
		map.elev[i] = int(elev[i])
		map.cost[i] = float(cost[i])
		map.cover[i] = float(cover[i])
	if not errors.is_empty():
		return {"ok": false, "errors": errors, "counts": {}}

	map.props.clear()
	for p: Dictionary in data.get("props", []):
		var tile: Array = p["tile"]
		map.props.append({
			"kind": str(p["kind"]),
			"pos": vec2(p["px"]),
			"tile": Vector2i(int(tile[0]), int(tile[1])),
			"canopy": bool(p.get("canopy", false)),
			"rot": float(p.get("rot", 0.0)),
			"length": float(p.get("length", 34.0)),
			"wall_width": float(p.get("wall_width", 5.0)),
			"model": str(p.get("model", "")),
			"burned": bool(p.get("burned", false)),
		})

	map.road_waypoints = PackedVector2Array()
	for point: Array in data.get("road", {}).get("waypoints", []):
		map.road_waypoints.append(vec2(point))
	map.trail_waypoints.clear()
	for run: Array in data.get("trails", []):
		var run_pts := PackedVector2Array()
		for point: Array in run:
			run_pts.append(vec2(point))
		if run_pts.size() > 1:
			map.trail_waypoints.append(run_pts)
	if map.road_waypoints.size() < 3:
		errors.append("At least three road waypoints are required")
		return {"ok": false, "errors": errors, "counts": {}}

	map.exits.clear()
	for e: Dictionary in data.get("exits", []):
		var rect: Array = e["rect"]
		map.exits.append({
			"id": str(e["id"]),
			"name": str(e["name"]),
			"rect": Rect2(float(rect[0]), float(rect[1]), float(rect[2]), float(rect[3])),
			"center": vec2(e["center"]),
		})

	map.prep_anchors.clear()
	for a: Dictionary in data.get("prep_anchors", []):
		var anchor := {
			"id": str(a["id"]),
			"kind": str(a["kind"]),
			"name": str(a["name"]),
			"cost": int(a["cost"]),
			"pos": vec2(a["pos"]),
			"radius": float(a["radius"]),
			"desc": str(a.get("desc", "")),
			"effect": (a.get("effect", {}) as Dictionary).duplicate(true),
		}
		if a.has("lane_end"):
			anchor["lane_end"] = vec2(a["lane_end"])
		map.prep_anchors.append(anchor)

	map.hearth_lights.clear()
	map._compute_reachability()

	var kinds_present := {}
	for k in map.kind:
		kinds_present[k] = int(kinds_present.get(k, 0)) + 1
	return {
		"ok": errors.is_empty(),
		"errors": errors,
		"counts": {
			"tiles": count,
			"props": map.props.size(),
			"exits": map.exits.size(),
			"anchors": map.prep_anchors.size(),
			"road_waypoints": map.road_waypoints.size(),
			"kinds": kinds_present,
		},
	}

