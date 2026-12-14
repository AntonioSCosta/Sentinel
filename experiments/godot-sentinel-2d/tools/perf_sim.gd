extends SceneTree
## Cost of the bare simulation per fixed step (no scene, no rendering), real fight at 25 / 75 / 150 people.
##   godot --headless --path . --script res://tools/perf_sim.gd
func _initialize() -> void:
	for roster in [25, 75, 150]:
		var m := EaglesRoadMap.new()
		var s := BattleSim2D.new(m, Nav2D.new(m), G4Planner2D.new(m))
		s.start_new(147, false, "", ScenarioConfig2D.benchmark(m, roster))
		s.planner.apply_ids(["obstruction_defile", "sling_perch_north"])
		s.begin_battle()
		var ts: Array[float] = []
		for t in 1800:
			if t == 120:
				s.spring_ambush()
			var t0 := Time.get_ticks_usec()
			s.step(BattleSim2D.FIXED_DT)
			ts.append(float(Time.get_ticks_usec() - t0) / 1000.0)
		var late: Array[float] = ts.slice(300)       # once the fight is on
		late.sort()
		var avg := 0.0
		for v in late: avg += v
		avg /= late.size()
		print("SIM roster %3d | step avg %.2f ms | p95 %.2f | worst %.2f | budget at 60 steps/s = 16.7 ms" % [roster, avg, late[int(late.size() * 0.95)], late[-1]])
	quit()
