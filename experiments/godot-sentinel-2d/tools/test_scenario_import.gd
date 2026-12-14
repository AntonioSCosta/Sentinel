extends SceneTree
## Compatibility test: consume the exported Mountain Pass Ambush with the active Godot 2D project.
##   godot --headless --path . --script res://tools/test_scenario_import.gd
## Checks the tile map, navigation to objectives and exits, preparation anchors, the battle scenario and the renderer
## setup. It does not test art direction, balance or a playable session.

const SCENARIO_PATH := "res://data/scenarios/mountain-pass-ambush.json"

var _failed := 0
var _passed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(name: String, condition: bool, detail := "") -> void:
	if condition:
		_passed += 1
		print("[PASS] %s%s" % [name, (" — " + detail) if not detail.is_empty() else ""])
	else:
		_failed += 1
		print("[FAIL] %s%s" % [name, (" — " + detail) if not detail.is_empty() else ""])


func _run() -> void:
	var data := ScenarioMapLoader.load_file(SCENARIO_PATH)
	_check("Export file loads", not data.is_empty(), SCENARIO_PATH)
	if data.is_empty():
		_finish()
		return
	_check("Format is sentinel.godot2d.scenario/1", str(data.get("format", "")) == ScenarioMapLoader.SUPPORTED_FORMAT)

	var map := EaglesRoadMap.new()
	var report := ScenarioMapLoader.apply(map, data)
	_check("Map data applies to EaglesRoadMap", bool(report["ok"]), str(report.get("errors", [])))
	if not bool(report["ok"]):
		_finish()
		return
	var counts: Dictionary = report["counts"]
	_check("Grid is 64 x 40 tiles", int(counts["tiles"]) == EaglesRoadMap.W_TILES * EaglesRoadMap.H_TILES)
	var kinds: Dictionary = counts["kinds"]
	_check("Ground kinds imported", int(kinds.get(EaglesRoadMap.TileKind.GRASS, 0)) > 0 and int(kinds.get(EaglesRoadMap.TileKind.FOREST_FLOOR, 0)) > 20, str(kinds.keys()))
	_check("Road is walkable", int(kinds.get(EaglesRoadMap.TileKind.ROAD, 0)) > 20)
	_check("Cliffs and crags are present", int(kinds.get(EaglesRoadMap.TileKind.CLIFF_FACE, 0)) + int(kinds.get(EaglesRoadMap.TileKind.CRAG, 0)) > 10)
	_check("Elevation tiers imported", map.elev.has(2) and map.elev.has(1))
	_check("Road waypoints imported", int(counts["road_waypoints"]) >= 4)
	_check("Props imported", int(counts["props"]) > 20, "%d props" % int(counts["props"]))
	_check("Extraction exits imported", int(counts["exits"]) == 2)
	_check("Preparation anchors imported", int(counts["anchors"]) >= 6, "%d anchors" % int(counts["anchors"]))

	# Navigation: every objective and exit must be reachable from the pass road.
	var nav := Nav2D.new(map)
	var start: Vector2 = map.road_waypoints[2]
	for objective: Dictionary in data.get("objectives", []):
		var result := nav.validate_destination(start, ScenarioSource2D.vec2(objective["px"]))
		_check("Objective reachable: %s" % objective["id"], bool(result["valid"]), str(result.get("reason", "")))
	for exit: Dictionary in map.exits:
		var result := nav.validate_destination(start, exit["center"])
		_check("Exit reachable: %s" % exit["id"], bool(result["valid"]), str(result.get("reason", "")))

	# Preparation: a squad can be placed on an imported anchor, inside the prep zone and on walkable ground.
	var imp := BattleSim2D.new(map, Nav2D.new(map), G4Planner2D.new(map))
	imp.start_new(147, false, "", ScenarioSource2D.battle_scenario(data, map))
	var prep_ok := 0
	for anchor: Dictionary in map.prep_anchors.slice(0, 2):
		var check := imp.place_group_prep(imp.lus_groups[prep_ok], anchor["pos"])
		if bool(check["valid"]):
			prep_ok += 1
	_check("Squads take position on preparation anchors", prep_ok >= 1, "%d of 2 anchors accepted" % prep_ok)
	imp.dispose()

	# Planner: the existing budget and slot rules accept the exported anchors.
	var planner := G4Planner2D.new(map)
	planner.set_anchors(map.prep_anchors)
	var picked := 0
	for anchor: Dictionary in planner.anchors:
		if picked >= 3:
			break
		if bool(planner.toggle(str(anchor["id"]))["ok"]):
			picked += 1
	_check("Planner selects preparations without overspending", picked >= 2 and planner.spent() <= G4Planner2D.BUDGET, "%d selected, %d pts spent" % [picked, planner.spent()])

	# Battle scenario: same dictionary shape as ScenarioConfig2D.
	var scenario := ScenarioSource2D.battle_scenario(data, map)
	_check("Scenario has five band groups", (scenario["lus_spawns"] as Array).size() == 5)
	_check("Scenario has four Roman groups", (scenario["rom_groups"] as Array).size() == 4)
	_check("Scenario carries the preparation anchors", (scenario["prep_anchors"] as Array).size() == map.prep_anchors.size())
	_check("Scenario carries objectives as metadata", (scenario["objectives"] as Array).size() == 3)
	var sim := BattleSim2D.new(map, Nav2D.new(map), G4Planner2D.new(map))
	sim.start_new(147, false, "", scenario)
	_check("BattleSim2D starts the scenario", sim.lus_groups.size() == 5 and sim.rom_groups.size() == 4)
	sim.mode = "battle"
	for i in 120:
		sim.step()
	_check("BattleSim2D runs 120 fixed steps without failing", sim.tick_count >= 120, "%d ticks, %d units" % [sim.tick_count, sim.units.size()])

	# Extraction: a squad ordered to an imported exit leaves the field through it.
	var runner := sim.lus_groups[0]
	sim.cmd_withdraw([runner], map.exits[1]["center"])
	for i in 2400:
		sim.step()
		if runner.extracted_count() > 0:
			break
	_check("Squad withdraws and extracts at an imported exit", runner.extracted_count() > 0, "%d of %d extracted" % [runner.extracted_count(), runner.members.size()])

	# Renderer: setup consumes the props, road and cliff bands. No screenshot is taken here.
	var renderer := MapRenderer2D.new()
	root.add_child(renderer)
	renderer.setup(map)
	_check("MapRenderer2D builds scenery", renderer.depth.get_child_count() > 10, "%d nodes" % renderer.depth.get_child_count())
	_check("MapRenderer2D builds cliff walls", renderer._faces.size() > 0, "%d bands" % renderer._faces.size())
	renderer.queue_free()

	_finish()


func _finish() -> void:
	print("\n%d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)
