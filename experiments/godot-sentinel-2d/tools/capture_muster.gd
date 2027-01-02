extends "res://tools/capture_resistance.gd"
## R9-B.1 in a real window: two sworn villages call out their sons, both warbands join the company, they meet Vetilius once he has the
## men from the Via Romana with him, the battle is fought, and the villages count who came back. Automated, no human player.
##   godot --path . -s res://tools/capture_muster.gd -- [--out=DIR] [--locale=pt-PT] [--size=1280x720]


const Hands := preload("res://tools/measure_viriato.gd")

func _run() -> void:
	var size := Vector2i(1600, 900)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.get_slice("=", 1)
		if a.begins_with("--locale="): tag = a.get_slice("=", 1)
		if a.begins_with("--size="): size = Vector2i(int(a.get_slice("=", 1).get_slice("x", 0)), int(a.get_slice("x", 1)))
	g = load("res://scenes/micro.tscn").instantiate()
	g.save_path = "user://muster.save"
	g.autosave_path = "user://muster_auto.save"
	root.add_child(g)
	for i in 10: await process_frame
	root.size = size
	g.strings.set_locale(tag)
	var s := WorldGen.new_campaign(147, g.ctx)
	s.war.next_levy = 999
	s.company.food = 60.0
	g._start(s)
	for i in 10: await process_frame
	await press(g.strings.t("war.intro.go"))
	for x in s.romans: x.active = false
	for x in s.settlements: s.intel.sites[x.id] = "known"
	# 1 two villages sworn to us and owing us favours; Vetilius in the valley
	for id in ["ribeira", "penedo"]:
		var v := Settlements.by_id(s, id)
		v.merge({"food": 90.0, "trust": 85.0, "fear": 10.0}, true)
		Settlements.refresh_posture(s, g.ctx, v)
		s.war.pacts[id] = 1
		s.resist.owed[id] = 4
	var called := 0
	for id in ["ribeira", "penedo"]:
		_go(id)
		g._on_command("select", [id])
		g.hud.refresh(0.0)
		await key(KEY_V)
		await click("Village_" + id)
		await fits("the villages, before (%s)" % id)
		if id == "ribeira": await shot("mu_1_ask")
		check(await click("res_muster"), "%s is asked with a button" % id)
		var b := Warbands.of(s, id)
		called += int(b.get("men", 0))
		await fits("the villages, after (%s)" % id)
		await shot("mu_2_called_" + id)
		await key(KEY_V)
		await create_timer(0.5).timeout
		check(await press(g.strings.option(g.ctx, War.options(s, g.ctx, id).filter(func(o): return o.id == "war_band_with")[0])), "the chief's card sends them along with us")
	# 2 the men from the depot join him, and the two meet
	var p := Rome.party(s, "praetor")
	var d := Clock.day_of(s.hours)
	s.war.merge({"came": true, "men0": 48, "arrive": 0}, true)
	p.merge({"active": true, "men": 48, "pos": [3.0, 9.0]}, true)
	Rome.set_goal(p, {"kind": "rest", "until": 1e9})
	War._host(s, g.ctx, d)
	check(s.war.host.state == ("road" if called >= int(g.ctx.rules.war.host.called) else "camp"), "%d villagers under arms are %s" % [called, "too many to miss" if called >= int(g.ctx.rules.war.host.called) else "too few to worry him"])
	s.war.host.merge({"state": "road", "day": d}, true)
	War._host(s, g.ctx, d)
	g.hud.refresh(0.0)
	await shot("mu_3_map")
	s.company.pos = [5.5, 6.5]
	for b in s.warbands: b.pos = [5.5, 6.5]
	p.pos = [5.9, 6.5]
	for x in s.romans: x.active = x.id == p.id
	s.encounter.pending = Encounters.freeze(s, g.ctx, p, "meeting")
	var req: Dictionary = s.encounter.pending
	g.hud.refresh(0.0)
	await create_timer(0.6).timeout
	check(req.sides[0].allies.filter(func(a): return a.has("band")).size() == 2, "both warbands are in it: %s" % str(req.sides[0].allies))
	await shot("mu_4_card")
	await press(g.strings.t("ui.enc.fight_real"))
	await create_timer(1.0).timeout
	var sim: HybridSim = g.battle.sim
	print("  %d people on the field" % sim.fighters.size())
	await shot("mu_5_field")
	check(await press("To battle"), "to battle")
	var hands := Hands.new()
	var b: HybridMain = g.battle
	b.set_process(false)
	var t := 0
	while not sim.ended and t < 60 * 330:
		if t == 60 * 150: sim.cmd_retreat([sim.hero_squad] + sim.lus_squads)     # long enough: everybody off the field
		elif t % 120 == 0 and t < 60 * 150: sim.cmd_attack_nearest(sim.lus_squads.filter(func(q): return q.alive_count() > 0 and not q.routed and not sim.in_melee(q)))
		if sim.hero.alive and not sim.hero.extracted and t < 60 * 150: hands._hands(sim, "captain", t)
		sim.step()
		t += 1
		if t % 20 == 0:
			b.battle_renderer.step_visuals(20.0 / 60.0)
			b.hud.sync(sim)
			b.cam.goal_pos = b.cam._clamp_pos(sim.hero.pos, b.cam.goal_zoom)
			b.cam.step(20.0 / 60.0, Vector2.ZERO, false)
			await process_frame
		if t in [60 * 8, 60 * 25, 60 * 50]: await shot("mu_6_fight_%d" % (t / 60))
	b.set_process(true)
	hands.free()
	print("  %s after %d s, ours dead %d, theirs %d" % [sim.stats.verdict, int(sim.sim_time), sim.stats.get("lus_dead", 0), sim.stats.rom_dead])
	check(sim.ended, "the battle ends")
	await create_timer(1.0).timeout
	b.hud.quit_requested.emit()
	await create_timer(1.0).timeout
	await shot("mu_7_report")
	s = g.state
	var told: Array = s.encounter.receipts.values()[-1].get("allies", [])
	check(s.encounter.pending == null, "the campaign has the result (%s)" % str(told))
	for id in ["ribeira", "penedo"]: print("  %s: %s" % [id, str(Warbands.of(s, id))])
	# 3 the days go by, and they go home
	g._on_command("select", ["ribeira"])
	_go("ribeira")
	for b2 in s.warbands: b2.merge({"task": "", "pos": [g.ctx.region.site_pos(b2.home).x, g.ctx.region.site_pos(b2.home).y], "path": []}, true)
	s.hours = float(s.hours) + 8 * 24.0
	Warbands.day(s, g.ctx)
	check(s.warbands.is_empty() and s.chronicle.any(func(e): return e.code == "muster_home"), "the living go back to their fields")
	g.hud.refresh(0.0)
	await key(KEY_J)
	await shot("mu_8_journal")
	print("\nCAPTURE_MUSTER: %d failures" % failed)
	quit(1 if failed > 0 else 0)
