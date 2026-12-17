extends SceneTree
## Exercise the same scene, commands, battle and save paths as the Windows playtest.
var failures := 0
var game: GameRoot
const CAMP := Vector2(4.5, 6.5)


func _initialize():
	_run.call_deferred()


func check(condition: bool, label: String):
	if not condition:
		failures += 1
		print("FAIL ", label)


func _run():
	game = load("res://scenes/micro.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.autosave_path = "user://micro_test_auto.save"
	game.save_path = "user://micro_test.save"
	var ctx := game.ctx
	var valley := ctx.region
	check(valley.width == 14 and valley.height == 11, "scenario extent")
	for pair in [[Vector2(3.5, 5.5), "ribeira", [7.5, 3.5]], [Vector2(0.5, 7.5), "fort_alta", [8.5, 7.5]]]:
		var path := valley.path(pair[0], valley.site_pos(pair[1]), "rom")
		check(path.has(pair[2]), "route over " + str(pair[2]))
	var base := SimContext.load_from()
	var large := WorldGen.new_campaign(147, base)
	check(base.region.width == 280 and base.region.height == 256, "R2-H")
	check(WorldSim.step(large, base, 8) == 8, "R2-H time")
	check(not SaveGame.deserialize(SaveGame.serialize(large), ctx).ok, "isolate R2-H")
	for n in [12, 23, 147, 741, 941, 3001, 1999, 43217]:
		var camp := WorldGen.new_campaign(n, ctx)
		check(Commands.move_to(camp, ctx, valley.site_pos("penedo")).ok, "avoid the road")
		WorldSim.step(camp, ctx, 960)
		check(camp.ticks == 960 and camp.over == null and SaveGame.deserialize(SaveGame.serialize(camp), ctx).ok,
			"ten days at Penedo " + str(n))
	await _panel()
	for n in [147, 23, 941]:
		await _play(n)
	print("Micro failures = ", failures)
	game.queue_free()
	await process_frame
	quit(1 if failures else 0)


func _panel():
	var panel := game.hud._acts
	var bounds_limit := Rect2(8, 44, 1584, 760)
	for speed in [1, 2, 3, 4]:
		game._start(WorldGen.new_campaign(147, game.ctx))
		game.hud.speed = speed
		game.hud.paused = false
		game._process(0.0)
		var bounds := panel.get_rect()
		var title := panel._box.get_child(0)
		var jumps := 0
		for i in 120:
			if i % 17 == 0:
				game._on_command("rest", [])
			game._process(0.05)
			await process_frame
			if not panel.visible or panel.get_rect() != bounds or not is_instance_valid(title):
				jumps += 1
		print("speed ", speed, " ticks ", game.state.ticks, " jumps ", jumps)
		check(jumps == 0 and game.state.ticks > 0, "panel speed " + str(speed))
	game.hud.paused = true
	for zoom in [0.1, 4.0, 0.6]:
		game._zoom_at(GameRoot.VIEW.get_center(), zoom)
		for frame in 50:
			game._process(0.02)
			check(panel.visible and bounds_limit.encloses(panel.get_rect()), "visible through zoom")
	var current := panel.get_rect()
	for action in ["recruit", "trade", "ask"]:
		game._on_command("act", ["vau", action])
		for frame in 5:
			game._process(0.02)
			await process_frame
			check(panel.visible and panel.get_rect() == current, "stable after " + action)
	for x in [1250, 1198, 1192, 1198, 1192]:
		panel.show_for(game.state, game.ctx, game.strings, "vau", Vector2(x, 450), bounds_limit)
		check(panel.position.x < x and bounds_limit.encloses(panel.get_rect()), "edge hysteresis")


func _play(n: int):
	var ctx := game.ctx
	var s := WorldGen.new_campaign(n, ctx)
	game._start(s)
	check(s.romans.filter(func(p): return p.active).size() == 3 and s.forts.size() == 1, "forces")
	var c: Dictionary = s.company
	game._on_command("act", ["vau", "recruit"])
	game._on_command("act", ["vau", "trade"])
	check(c.warriors.size() > 13 and c.food > 15 and c.silver < 20, "recruit and supply")
	game._on_map_clicked(CAMP, MOUSE_BUTTON_LEFT)
	check(not game.hud.paused, "march")
	for i in 6:
		WorldSim.step(s, ctx, 1)
		if c.path.is_empty():
			break
	check(s.intel.known.has("convoy_1"), "observe")
	game._on_command("ambush", [])
	check(c.stance == "ambush", "cover")
	WorldSim.step(s, ctx, 20)
	game._process(0.0)
	if s.encounter.pending == null:
		check(false, "contact")
		return
	var req: Dictionary = s.encounter.pending
	check(req.initiative == "prepared" and req.sides[1].source.id == "convoy_1", "convoy")
	var freeze := SaveGame.read(game.autosave_path, ctx)
	check(freeze.ok and freeze.state.encounter.pending.encounter_id == req.encounter_id, "freeze saved")
	check(not SaveGame.read(game.autosave_path).ok, "isolate micro")
	check(Encounters.withdraw(freeze.state, ctx).ok and freeze.state.encounter.pending == null, "avoid")
	var fame: float = c.fame
	if n == 23:
		_hybrid(req)
		await process_frame
		return
	game.fight()
	var b := game.battle as TacticalMain
	b.set_process(false)
	var sim := b.sim
	check(sim.mode == "prep", "prepare")
	b._begin_ambush()
	for i in 16000:
		if sim.mode == "ended":
			break
		if i == 480:
			b._spring_ambush()
		if n == 941 and i == 600:
			sim.cmd_withdraw(sim.lus_groups)
		sim.step(BattleSim2D.FIXED_DT)
	check(sim.mode == "ended" and s.encounter.pending == null, "battle resolved")
	if not s.encounter.receipts.has(req.encounter_id):
		check(false, "receipt")
		return
	var result: Dictionary = s.encounter.receipts[req.encounter_id]
	print("seed ", n, " ", result.outcome, " duration ", sim.sim_time, " lost ", c.fallen.size(), " fame ", fame, " -> ", c.fame)
	b.hud.campaign_return_clicked.emit()
	check(game.world.visible and game.battle == null and game.hud.paused, "return")
	var after := SaveGame.read(game.autosave_path, ctx)
	check(after.ok and after.state.encounter.pending == null and after.state.encounter.receipts.size() == 1 and after.state.company.fame == c.fame, "persist")
	check(not Encounters.apply(s, ctx, b._canonical).ok, "no double result")
	if n == 147:
		check(result.outcome == "derrota" and c.fame < fame, "defeat consequences")
		game._on_map_clicked(ctx.region.site_pos("vau"), MOUSE_BUTTON_LEFT)
		for i in 24:
			WorldSim.step(s, ctx, 1)
			if c.path.is_empty():
				break
		check(s.over == null and Vision.company_pos(s).distance_to(ctx.region.site_pos("vau")) <= 1.0, "return to village")
		var tired: float = c.fatigue
		game._on_command("act", ["vau", "rest"])
		WorldSim.step(s, ctx, 4)
		check(c.fatigue < tired, "rest recovers fatigue")
		print("recovery ", c.pos, " fatigue ", tired, " -> ", c.fatigue, " pending ", s.encounter.pending != null)
		check(Commands.move_to(s, ctx, ctx.region.site_pos("penedo")).ok, "continue after defeat")
	game._on_command("save", [])
	game._on_command("load", [])
	check(not is_same(game.state, s), "reloaded from disk")
	check(game.state != null and game.state.encounter.receipts.size() == 1, "manual save")
	await process_frame


func _hybrid(req: Dictionary):
	game._on_command("fight_hybrid", [])
	var b := game.battle as HybridMain
	b.set_process(false)
	b._start_battle(HybridSim.ControlMode.MODE_A_TACTICAL)
	var sim := b.sim
	sim.select_all()
	print("Hybrid ", req.battlefield, " strength ", sim.stats.lus_total, " vs ", sim.stats.rom_total)
	for i in 16000:
		if sim.ended:
			break
		if i % 240 == 0:
			for squad in sim.rom_squads:
				if not squad.routed and squad.alive_count() > 0:
					sim.cmd_attack_area(sim.selected_squads(), squad.centroid())
					break
		sim.step()
	print("Hybrid end ", sim.stats)
	check(sim.ended and game.state.encounter.pending == null, "hybrid battle")
	check(sim.stats.cart_captured and game.state.company.food > 20 and game.state.company.fame > 20, "convoy consequences")
	b.hud.quit_requested.emit()
	var loaded := SaveGame.read(game.autosave_path, game.ctx)
	check(loaded.ok and loaded.state.encounter.receipts.has(req.encounter_id), "hybrid autosave")
	check(game.world.visible and game.battle == null and game.hud.paused, "hybrid return")
