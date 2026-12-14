extends SceneTree
## Oxthraca exploration check: export, map load, reachability, preview scene and ruin renderer.
##   godot --headless --path . --script res://tools/test_oxthraca_scenario.gd
## This checks navigation and presentation wiring. It does not run an exploration engine or award discoveries.

const SCENARIO_PATH := "res://data/scenarios/oxthraca-ruins.json"
const PREVIEW_PATH := "res://scenes/oxthraca_preview.tscn"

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
	_check("Oxthraca export loads", not data.is_empty(), SCENARIO_PATH)
	if data.is_empty():
		_finish()
		return
	_check("Format is sentinel.godot2d.scenario/1", str(data.get("format", "")) == ScenarioMapLoader.SUPPORTED_FORMAT)
	_check("No Roman column is exported", (data.get("roman_column", []) as Array).is_empty())
	_check("No preparation anchors are exported", (data.get("prep_anchors", []) as Array).is_empty())
	_check("Battle type is exploration", str(data.get("battle", {}).get("type", "")) == "exploration")
	_check("Ten discovery ids are exported", (data.get("discoveries", []) as Array).size() == 10)
	_check("Three exits are exported", (data.get("exits", []) as Array).size() == 3)
	var exploration: Dictionary = data.get("exploration", {})
	_check("Location id is oxthraca", str(exploration.get("location", {}).get("id", "")) == "oxthraca")
	_check("Viriato spawn is exported", exploration.has("spawn"))

	var map := EaglesRoadMap.new()
	var report := ScenarioMapLoader.apply(map, data)
	_check("Map data applies to EaglesRoadMap", bool(report["ok"]), str(report.get("errors", [])))
	if not bool(report["ok"]):
		_finish()
		return
	_check("Map has no entrance-side Roman groups", (data.get("roman_column", []) as Array).is_empty())
	_check("Ruin props imported", map.props.size() > 300, "%d props" % map.props.size())
	_check("Ruin wall rotation survives import", map.props.any(func(p): return is_equal_approx(float(p.get("rot", 0.0)), 0.9) or is_equal_approx(float(p.get("rot", 0.0)), -0.9)))
	_check("Cliffs remain in the north scarp", map.kind.has(EaglesRoadMap.TileKind.CLIFF_FACE), "CLIFF_FACE present")

	var nav := Nav2D.new(map)
	var spawn: Vector2 = ScenarioMapLoader.vec2(exploration["spawn"])
	_check("Viriato spawn is walkable", map.passable(spawn), str(spawn))
	var failed_discoveries: Array[String] = []
	for discovery: Dictionary in data.get("discoveries", []):
		var result := nav.validate_destination(spawn, ScenarioMapLoader.vec2(discovery["px"]))
		if not bool(result["valid"]):
			failed_discoveries.append("%s (%s)" % [discovery["id"], result.get("reason", "")])
	_check("Every discovery is reachable from the spawn", failed_discoveries.is_empty(), "; ".join(failed_discoveries))
	var failed_exits: Array[String] = []
	for exit: Dictionary in data.get("exits", []):
		var result := nav.validate_destination(spawn, ScenarioMapLoader.vec2(exit["center"]))
		if not bool(result["valid"]):
			failed_exits.append("%s (%s)" % [exit["id"], result.get("reason", "")])
	_check("Every exit is reachable from the spawn", failed_exits.is_empty(), "; ".join(failed_exits))

	var scene := load(PREVIEW_PATH)
	_check("Preview scene loads", scene is PackedScene, PREVIEW_PATH)
	var preview: Node = null
	if scene is PackedScene:
		preview = (scene as PackedScene).instantiate()
	if preview:
		root.add_child(preview)
		await process_frame
		_check("Preview has the tactical camera", preview.get("cam") != null)
		_check("Preview builds the map renderer", preview.get("map_renderer") != null)
		var renderer := preview.get("map_renderer") as MapRenderer2D
		_check("Preview draws ruin footings", renderer != null and renderer.get("_ruin_footings").size() >= 2, "%d footings" % (renderer.get("_ruin_footings").size() if renderer else 0))
		_check("Preview draws ruin walls", renderer != null and renderer.get("_ruin_walls").size() >= 6, "%d walls" % (renderer.get("_ruin_walls").size() if renderer else 0))
		preview.queue_free()
		await process_frame
	_finish()


func _finish() -> void:
	print("\n%d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)
