extends SceneTree
## R10-A: where a step of the simulation goes, piece by piece (HybridSim.step written out with a clock on every piece).
##   godot --headless --path . -s res://tools/profile.gd -- [--men=500] [--from=14] [--steps=180]

var spent := {}


func _clock(what: String, t: int) -> int:
	var now := Time.get_ticks_usec()
	spent[what] = int(spent.get(what, 0)) + now - t
	return Time.get_ticks_usec()


func _initialize() -> void:
	var opt := {"gap": 0, "men": 500, "from": 14, "steps": 180}
	for a in OS.get_cmdline_user_args(): opt[a.get_slice("=", 0).trim_prefix("--")] = int(a.get_slice("=", 1))
	await process_frame
	var made := WarField.build(WarField.scenario("open_field"), opt.men, 147)
	var sim := HybridSim.new(made.map, Nav2D.new(made.map))
	sim.start_encounter(made.encounter, HybridSim.ControlMode.MODE_A_TACTICAL, 147)
	sim.hunt = true
	while sim.sim_time < opt.from and not sim.ended:
		if sim.tick_count % 240 == 0: sim.cmd_attack_nearest(sim.lus_squads.filter(func(q): return q.alive_count() > 0 and not sim.in_melee(q)))
		sim.step()
	var dt := HybridSim.FIXED_DT
	var worst := []
	for k in opt.steps:
		if sim.ended: break
		var looked := sim.nav.searches
		var was := spent.duplicate()
		var t0 := Time.get_ticks_usec()
		var t := Time.get_ticks_usec()
		sim.sim_time += dt
		sim.tick_count += 1
		match sim.tick_count % HybridSim.AI_STEPS:
			0: sim._squad_tick(); t = _clock("squad_tick", t)
			2, 4: sim._update_terrain_flags(sim.tick_count / 2 % 2, 2); t = _clock("terrain_flags", t)
			3: sim._men_tick(0); t = _clock("men_tick", t)
			5: sim._men_tick(1); t = _clock("men_tick", t)
			7: sim._men_tick(2); t = _clock("men_tick", t)
		sim.beat = sim.tick_count / sim.turns
		sim._step_bands(dt)
		t = _clock("bands", t)
		if sim.tick_count % 3 == 1:
			sim._find_neighbours()
			t = _clock("squares", t)
			sim._find_neighbours()
			spent["men"] = int(spent.get("men", 0)) - (Time.get_ticks_usec() - t)
			t = Time.get_ticks_usec()
		sim._step_fighters(dt)
		t = _clock("men", t)
		sim._step_projectiles(dt)
		t = _clock("missiles", t)
		sim._check_end()
		t = _clock("end", t)
		var dear := ""
		for w in spent:
			if spent[w] - int(was.get(w, 0)) > 3000: dear += " %s %.1f" % [w, (spent[w] - int(was.get(w, 0))) / 1000.0]
		worst.append([Time.get_ticks_usec() - t0, "%.1f ms at %.2f s, %d ways looked for:%s" % [(Time.get_ticks_usec() - t0) / 1000.0, sim.sim_time, sim.nav.searches - looked, dear]])
	var sum := 0
	for k in spent: sum += spent[k]
	print("%d people from %d s, %.2f ms a step: %d still up, %d with a foe" % [opt.men, opt.from, sum / 1000.0 / opt.steps, sim.fighters.filter(func(f): return f.alive and not f.extracted).size(), sim.fighters.filter(func(f): return f.target != null).size()])
	for k in spent: print("  %-14s %6.2f ms" % [k, spent[k] / 1000.0 / opt.steps])
	worst.sort_custom(func(a, b): return a[0] > b[0])
	for w in worst.slice(0, 8): print("  dearest: ", w[1])
	quit()
