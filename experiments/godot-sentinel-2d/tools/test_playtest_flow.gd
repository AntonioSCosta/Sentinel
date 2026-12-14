extends SceneTree
## End-to-end flow for the imported Mountain Pass playtest, without rendering:
## preparation -> battle -> withdraw every squad through the imported exits -> encounter result.
##   godot --headless --path . --script res://tools/test_playtest_flow.gd
## It proves the encounter can be finished, not that the map is balanced or looks right.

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
	var map := EaglesRoadMap.new()
	var report := ScenarioMapLoader.apply(map, data)
	_check("Scenario imports", bool(report["ok"]))
	if not bool(report["ok"]):
		_finish()
		return
	var sim := BattleSim2D.new(map, Nav2D.new(map), G4Planner2D.new(map))
	sim.start_new(147, false, "", ScenarioSource2D.battle_scenario(data, map))
	_check("Preparation phase starts", sim.mode == "prep")

	var planner := sim.planner
	var preset: Array = (data["presets"][0]["ids"] as Array) if not (data["presets"] as Array).is_empty() else []
	planner.apply_ids(preset)
	_check("Preparation preset applied", planner.selected.size() >= 1, "%d anchors" % planner.selected.size())

	sim.begin_battle()
	_check("Battle begins", sim.mode == "battle")

	# Every squad leaves by an imported exit. The encounter must end with a real result.
	sim.cmd_withdraw(sim.lus_groups)
	var steps := 0
	while sim.mode == "battle" and steps < 60 * 100:
		sim.step(BattleSim2D.FIXED_DT)
		steps += 1
	var extracted := 0
	var left := 0
	for g in sim.lus_groups:
		extracted += g.extracted_count()
		left += g.alive_count()
	_check("No squad remains on the field", left == 0, "%d still standing" % left)
	_check("The band leaves through the imported exits", extracted >= int(sim.stats["lus_total"]) - 2, "%d of %d extracted" % [extracted, int(sim.stats["lus_total"])])
	_check("Encounter finishes on extraction", sim.mode == "ended", "mode=%s after %.0fs" % [sim.mode, sim.sim_time])
	_check("Result carries a verdict", not sim.last_result.is_empty() and str(sim.last_result.get("verdict", "")) != "", str(sim.last_result.get("verdict", "")))
	_check("Time limit was not needed", sim.sim_time < 100.0, "%.1fs" % sim.sim_time)
	sim.dispose()
	_finish()


func _finish() -> void:
	print("\n%d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)
