extends SceneTree
## Playtest flow with a real clash before the withdrawal: does the encounter still end cleanly, and with what verdict?
##   godot --headless --path . --script res://tools/test_playtest_combat.gd

const SCENARIO_PATH := "res://data/scenarios/mountain-pass-ambush.json"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var data := ScenarioMapLoader.load_file(SCENARIO_PATH)
	var map := EaglesRoadMap.new()
	ScenarioMapLoader.apply(map, data)
	var sim := BattleSim2D.new(map, Nav2D.new(map), G4Planner2D.new(map))
	sim.start_new(147, false, "", ScenarioSource2D.battle_scenario(data, map))
	sim.begin_battle()
	var g: BattleSim2D.Group2D = sim.lus_groups[0]
	sim.cmd_move([g], Vector2(540, 310))
	for i in 60 * 4:
		sim.step(BattleSim2D.FIXED_DT)
	sim.cmd_attack([g], sim.rom_groups[2], false)
	for i in 60 * 6:
		sim.step(BattleSim2D.FIXED_DT)
	sim.cmd_withdraw(sim.lus_groups)
	var steps := 0
	while sim.mode == "battle" and steps < 60 * 120:
		sim.step(BattleSim2D.FIXED_DT)
		steps += 1
	var extracted := 0
	var dead := 0
	for group in sim.lus_groups:
		extracted += group.extracted_count()
		dead += group.start_count - group.alive_count() - group.extracted_count()
	print("mode=%s verdict=%s after=%.1fs extracted=%d dead=%d romans_dead=%d" % [
		sim.mode, str(sim.last_result.get("verdict", "")), sim.sim_time, extracted, dead, int(sim.stats["rom_dead"])])
	print("PASS" if sim.mode == "ended" and not sim.last_result.is_empty() else "FAIL")
	sim.dispose()
	quit()
