extends "res://tools/capture_campaign.gd"
## R5E: from the campaign to the battle and back: a palisade built and paid for in Stores, an ambush laid on the road, the company
## drawn up by hand with the palisade set down, the battle, and what it left of both. A real window with real clicks; scripted hands,
## no human player.
##   godot --path . -s res://tools/capture_deployment_campaign.gd -- [--out=DIR] [--locale=pt-PT]


func _run() -> void:
	var locale := "en"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.get_slice("=", 1)
		if a.begins_with("--locale="): locale = a.get_slice("=", 1)
	root.size = Vector2i(1600, 900)
	g = load("res://scenes/micro.tscn").instantiate()
	g.save_path = "user://deployment_ui.save"
	g.autosave_path = "user://deployment_ui_auto.save"
	root.add_child(g)
	for i in 10: await process_frame
	root.size = Vector2i(1600, 900)
	g.strings.set_locale(locale)
	await _route()
	print("\nCAPTURE_DEPLOYMENT_CAMPAIGN: %d failures" % failed)
	quit(1 if failed > 0 else 0)


func at(world: Vector2) -> Vector2:
	return root.get_final_transform() * g.battle.cam.world_to_screen(world)


func mouse(p: Vector2, button := 0, down := false, held := 0) -> void:
	var e: InputEventMouse = InputEventMouseMotion.new() if button == 0 else InputEventMouseButton.new()
	if button != 0:
		e.button_index = button
		e.pressed = down
	e.button_mask = held
	e.position = p
	e.global_position = p
	Input.parse_input_event(e)
	for i in 2: await process_frame


func _route() -> void:
	await begin("start")
	var s: Dictionary = g.state
	s.company["materials"] = {"timber": 8}     # where it comes from: capture_trade.gd
	await key(KEY_I)
	await shot("dc_1stores")
	check(await click("Make_stakes_1"), "a palisade is ordered in Stores")
	check(int(g.state.company.materials.timber) == 0 and g.state.company.has("job"), "and paid for in timber")
	await click("Close")
	check(await _live(func(): return not g.state.company.has("job"), 12.0) and int(g.state.company.works.stakes) == 1, "four hours later it is on the cart")
	await key(KEY_I)
	await shot("dc_2built")
	await click("Close")
	g.state.company.pos = [5.5, 6.5]
	await _ambush()


## The road east of the ford, the company there, and a patrol about to come down it.
func _ambush() -> void:
	var s: Dictionary = g.state
	var post := Vector2(5.5, 6.5)
	var had := int(s.company.works.stakes)
	var p := Rome.party(s, "patrol_1")
	for x in s.romans: x.active = x.id == p.id
	p.pos = [post.x + 2.4, post.y]     # this side of the river
	p.men = 20
	Rome.set_goal(p, {"kind": "route"})
	check(Commands.ambush(s, g.ctx).ok, "the company lies in wait by the road")
	var h0 := float(s.hours)
	while s.encounter.pending == null and float(s.hours) < h0 + 60.0:
		p.path = [[post.x, post.y]]
		WorldSim.step(s, g.ctx, 1)
	check(s.encounter.pending != null and s.encounter.pending.deployment.why == "ambush", "the patrol walks into it: %s" % str(s.encounter.pending.deployment if s.encounter.pending != null else "nothing"))
	if s.encounter.pending == null: return
	var men: int = s.company.warriors.size()
	await shot("dc_3card")
	await press(say("ui.enc.fight_real"))
	await create_timer(0.8).timeout
	await shot("dc_4briefing")
	var b: HybridMain = g.battle
	check(b.sim.deployment != null, "there is time to form up")     # R6A.1: straight to the ground, with no page to close
	var sim := b.sim
	await shot("dc_5deploy")
	# one band nearer the road
	var foe: Vector2 = sim.rom_squads.reduce(func(sum, q): return sum + q.centroid(), Vector2.ZERO) / sim.rom_squads.size()
	var band: HybridSim.Squad = sim.lus_squads.filter(func(q): return not sim.is_ranged(q))[0]
	var to := Vector2.INF
	for k in 60:
		var spot: Vector2 = band.anchor + (foe - band.anchor).normalized().rotated((k % 12 - 6) * 0.3) * (70.0 - k / 12 * 12.0)
		if to == Vector2.INF and sim.deployment.problem([sim.deployment.move(band, {"at": spot})]) == "": to = spot
	await mouse(at(band.centroid()))
	await mouse(at(band.centroid()), MOUSE_BUTTON_LEFT, true, 1)
	for i in 6: await mouse(at(band.centroid().lerp(to, (i + 1) / 6.0)), 0, false, 1)
	await mouse(at(to), MOUSE_BUTTON_LEFT, false)
	check(band.anchor.distance_to(to) < 24.0, "%s are dragged nearer the road (%s, meant %s)" % [band.name, band.anchor, to])
	var spot := Vector2.INF
	var near := INF
	for n in sim.deployment.ground.size():
		var q := Vector2((n % sim.map.width_tiles + 0.5) * 16.0, (n / sim.map.width_tiles + 0.5) * 16.0)
		var d := q.distance_to(band.anchor.lerp(foe, 0.5))
		if d < near and sim.preparation_trigger("stakes", q) != Vector2.INF and sim.preparation_trigger("stakes", q, sim.stake_axis(q).angle() + PI / 12.0) != Vector2.INF:
			near = d
			spot = q
	await key(KEY_P)
	await mouse(at(spot))
	await key(KEY_E)
	await mouse(at(spot))
	await shot("dc_6palisade")
	await mouse(at(spot), MOUSE_BUTTON_LEFT, true, 1)
	await mouse(at(spot), MOUSE_BUTTON_LEFT, false)
	check(sim.prepared_works("stakes").size() == 1 and int(g.state.company.works.stakes) == had, "the palisade is set down, and is not spent until the battle is fought")
	await shot("dc_7formed")
	var stood := sim.fighters.filter(func(f): return f.side == "lus").map(func(f): return f.pos)
	var hour := float(g.state.hours)
	await key(KEY_SPACE)
	check(sim.deployment == null and hour == float(g.state.hours), "Space begins the battle, and the campaign's clock never moved")
	var hands := Hands.new()
	b.set_process(false)
	var off := 0.0
	for i in stood.size(): off = maxf(off, stood[i].distance_to(sim.fighters.filter(func(f): return f.side == "lus")[i].pos))
	check(off < 20.0 and stood.size() == men, "%d men start from where they were put (%.0f px off at most)" % [stood.size(), off])
	var t := 0
	while not sim.ended and t < 60 * 300:
		if t % 90 == 0:
			var idle: Array = sim.lus_squads.filter(func(q): return q.order in ["defend", "follow"] and q.alive_count() > 0 and not sim.in_melee(q))
			if not idle.is_empty(): sim.cmd_attack_nearest(idle)
		if sim.hero.alive and not sim.hero.extracted: hands._hands(sim, "captain", t)
		sim.step()
		t += 1
		if t % 10 == 0:
			b.battle_renderer.step_visuals(10.0 / 60.0)
			b.hud.sync(sim)
			b.cam.goal_pos = b.cam._clamp_pos(sim.hero.pos, b.cam.goal_zoom)
			b.cam.step(10.0 / 60.0, Vector2.ZERO, false)
			await process_frame
		if t == 60 * 10: await shot("dc_8fight")
	b.set_process(true)
	hands.free()
	var won: bool = sim.stats.verdict == "VICTORY"
	print("  %s after %d s, ours dead %d, theirs %d" % [sim.stats.verdict, int(sim.sim_time), sim.stats.get("lus_dead", 0), sim.stats.rom_dead])
	var used: bool = sim.prepared_works("stakes")[0].used
	await create_timer(1.0).timeout
	b.hud.quit_requested.emit()
	await create_timer(1.0).timeout
	await shot("dc_9report")
	s = g.state
	check(s.encounter.pending == null and s.encounter.receipts.size() >= 1, "the battle is told to the campaign once")
	check(int(s.company.works.stakes) == (had if won and not used else had - 1 if won else s.company.works.stakes), "the palisade %s" % ("comes back: the field is ours and nobody pulled it down" if won and not used else "stays there"))
	check(s.company.warriors.size() + s.company.fallen.size() >= men, "every man is accounted for: %d here, %d fallen" % [s.company.warriors.size(), s.company.fallen.size()])
