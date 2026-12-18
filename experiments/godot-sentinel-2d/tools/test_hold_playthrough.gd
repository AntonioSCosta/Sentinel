extends SceneTree
## Full scripted player-order playthrough, no position/health/status injection.
func _initialize():
	var map := EaglesRoadMap.new()
	var loaded := HybridEncounterAdapter.load_imported_scenario(HybridEncounterAdapter.MOUNTAIN_PASS_PATH, map)
	var sim := HybridSim.new(map, Nav2D.new(map))
	var enc := HybridEncounterAdapter.mountain_hold_encounter(loaded.encounter)
	if not sim.start_encounter(enc, HybridSim.ControlMode.MODE_A_TACTICAL, 147).ok:
		print("[FAIL] Hold playthrough could not start")
		quit(1)
		return
	sim.select_all()
	sim.cmd_move_or_defend(sim.selected_squads(), sim.mission_zone, 0.0, true)
	var regrouped := false
	for i in ceili(sim.time_limit_s / HybridSim.FIXED_DT) + 1:
		sim.step()
		if not regrouped and sim.sim_time > 50.0 and sim.stats.rom_alive <= 3:
			# Consolidate survivors on the objective rather than chasing routed enemies.
			var groups := sim.lus_squads.filter(func(q): return q.alive_count() > 0)
			var n := mini(3, groups.size())
			for j in n:
				var sq: HybridSim.Squad = groups[j]
				if not sq.ambush_hold: sim.cmd_toggle_ambush([sq])
				var target := sim.mission_zone + Vector2(0, (float(j) - float(n - 1) * 0.5) * 32.0)
				sim.cmd_move_or_defend([sq], target, 0.0, true)
			regrouped = true
		if sim.ended: break
	var ok: bool = sim.ended and sim.stats.verdict == "VICTORY" and regrouped and is_equal_approx(sim.stats.get("hold_seconds", 0.0), sim.mission_hold_s)
	print(("[PASS] " if ok else "[FAIL] ") + "Full Hold the Neck player-order playthrough: " + str(sim.stats.verdict) + " at " + str(snappedf(sim.sim_time, 0.1)) + "s; hold " + str(snappedf(sim.mission_hold_progress, 0.1)) + "s")
	sim.dispose()
	quit(0 if ok else 1)
