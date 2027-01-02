extends SceneTree
## R10-A: the seven findings of docs/engine-audit.md, asked of the engine itself. Runs on the untouched copy and on the
## changed engine alike, so the two can be compared.
##   godot --headless --path . -s res://tools/audit.gd -- [--part=identity,search,retreat,front,horse,order,missiles]

var parts := ["identity", "search", "retreat", "front", "horse", "order", "missiles"]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="): parts = Array(a.get_slice("=", 1).split(","))
	await process_frame
	for p in parts: call("_" + p)
	quit()


func battle(men: int, lus := [], rom := [], ground := "open", seed := 147, gap := 760.0) -> HybridSim:
	var s := WarField.scenario("open_field")
	s.ground = ground
	s.gap = gap
	if not lus.is_empty(): s.lus = lus
	if not rom.is_empty(): s.rom = rom
	var made := WarField.build(s, men, seed)
	var sim := HybridSim.new(made.map, Nav2D.new(made.map))
	if not sim.start_encounter(made.encounter, HybridSim.ControlMode.MODE_A_TACTICAL, seed).ok: push_error("no battle")
	return sim


func _identity() -> void:
	for men in [100, 198, 200, 300, 500]:
		var sim := battle(men)
		var ids := {}
		var twice := 0
		for f in sim.fighters:
			if ids.has(f.id): twice += 1
			ids[f.id] = true
		print("1 identity   %d people: %d numbers, %d men share theirs with an enemy" % [men, ids.size(), twice])
		sim.dispose()


func _search() -> void:
	for men in [100, 200, 300, 500]:
		var sim := battle(men)
		sim.cmd_attack_nearest(sim.lus_squads)
		for i in 20: sim.step()
		var t := Time.get_ticks_usec()
		for i in 27: sim.step()
		var step := (Time.get_ticks_usec() - t) / 27000.0
		var seekers := sim.fighters.filter(func(f): return f.alive and not f.is_hero)
		t = Time.get_ticks_usec()
		for f in seekers: sim._pick_duel_target(f, 240.0, null)
		print("2 search     %d people out of reach: %.2f ms a step; everybody looking for a foe once: %.2f ms" % [men, step, (Time.get_ticks_usec() - t) / 1000.0])
		sim.dispose()


func _retreat() -> void:
	for ground in ["open", "rocky"]:
		for men in [100, 200, 300, 500]:
			var sim := battle(men, [], [], ground)
			for i in 20: sim.step()
			var t := Time.get_ticks_usec()
			sim.cmd_retreat(sim.lus_squads)
			var order := (Time.get_ticks_usec() - t) / 1000.0
			var worst := order
			for i in 30:
				t = Time.get_ticks_usec()
				sim.step()
				worst = maxf(worst, (Time.get_ticks_usec() - t) / 1000.0)
			for sq in sim.rom_squads: sq.morale = 0.0
			var rout := 0.0
			for i in 30:
				t = Time.get_ticks_usec()
				sim.step()
				rout = maxf(rout, (Time.get_ticks_usec() - t) / 1000.0)
			print("3 retreat    %d people, %s: the order %.1f ms, worst step after it %.1f ms; all the Romans breaking at once, worst step %.1f ms" % [men, ground, order, worst, rout])
			sim.dispose()


func _front() -> void:
	var sim := battle(100)
	for n in [10, 20, 40, 80]:
		print("4 front      %d men: Line %d abreast, Compact %d, Loose %d; asked for 30: %d" % [n, sim.files_of(n, 0), sim.files_of(n, 1), sim.files_of(n, 2), sim.files_of(n, 0, 30)])
	sim.dispose()


func _horse() -> void:
	for foe in [["espadeiro", "Blades"], ["lanceiro", "Spears"]]:
		var tally := [0, 0, 0, 0, 0]
		for seed in 4:
			var sim := battle(37, [{"name": foe[1], "role": foe[0], "share": 1.0}], [{"name": "Equites", "role": "equites", "share": 1.0, "post": "wing"}], "open", seed, 300.0)
			sim.hero.extracted = true
			for i in 60 * 45:
				if i % 300 == 0: sim.cmd_attack_nearest(sim.lus_squads)
				sim.step()
				if sim.ended: break
			tally[0] += sim.stats.cavalry_charges
			tally[1] += sim.stats.cavalry_repulsed
			tally[2] += sim.stats.lus_dead
			tally[3] += sim.stats.rom_dead
			tally[4] += sim.stats.rom_panicked
			sim.dispose()
		print("5 horse      19 Equites on 18 %s, 45 s, four seeds together: %d charges home, %d thrown back, %d of ours dead, %d riders dead, %d fled; a horse is never lost without its rider: the engine has one body for both" % [foe[1], tally[0], tally[1], tally[2], tally[3], tally[4]])


func _order() -> void:
	var sim := battle(83, [{"name": "Blades", "role": "espadeiro", "share": 1.0}], [{"name": "Century", "role": "legionario", "share": 1.0}])
	for i in 60: sim.step()
	for side in [["ours", sim.lus_squads], ["Roman", sim.rom_squads]]:
		print("6 order      standing, %s: cohesion %.2f, morale %.0f, %d men abreast" % [side[0], side[1][0].cohesion, side[1][0].morale, sim.files_of(side[1][0].alive_count(), 0)])
	sim.dispose()
	var won := [0, 0, 0]
	var dead := [0, 0]
	for seed in 6:
		sim = battle(83, [{"name": "Blades", "role": "espadeiro", "share": 1.0}], [{"name": "Century", "role": "legionario", "share": 1.0}], "open", seed, 260.0)
		sim.hero.extracted = true
		sim.hunt = true
		for i in 60 * 100:
			if i % 300 == 0: sim.cmd_attack_nearest(sim.lus_squads.filter(func(q): return q.alive_count() > 0 and not sim.in_melee(q)))
			sim.step()
			if sim.ended or sim.stats.lus_alive == 0 or sim.stats.rom_alive == 0: break
		won[0 if sim.stats.rom_alive == 0 else (1 if sim.stats.lus_alive == 0 else 2)] += 1
		dead[0] += sim.stats.lus_dead
		dead[1] += sim.stats.rom_dead
		sim.dispose()
	print("6 order      41 Blades against 42 legionaries, front to front on open ground, six seeds: we win %d, the Romans %d, undecided after 100 s %d; dead %d of ours, %d Romans" % [won[0], won[1], won[2], dead[0], dead[1]])


func _missiles() -> void:
	var sim := battle(83, [], [{"name": "Velites", "role": "velite", "share": 0.4, "post": "front"}, {"name": "Century", "role": "legionario", "share": 0.6}], "open", 3, 300.0)
	sim.hunt = true
	var thrown := {}
	sim.anim_event.connect(func(e): if e.type == "throw_release" and e.side == "rom": thrown[e.role] = int(thrown.get(e.role, 0)) + 1)
	for i in 60 * 40:
		if i % 300 == 0: sim.cmd_attack_nearest(sim.lus_squads)
		sim.step()
		if sim.ended: break
	print("7 missiles   thrown by the Romans in 40 s, by kind of man: %s (legionaries in the field: %d)" % [str(thrown), sim.rom_squads.reduce(func(n, q): return n + (q.members.size() if q.role == "legionario" else 0), 0)])
	sim.dispose()
