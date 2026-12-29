extends "res://tools/capture_command.gd"
## R5E: forming up, in a real window with real mouse and keys. Automated input, no human player.
##   godot --path . -s res://tools/capture_deployment.gd -- --only=ambush|open|village|fort|warned|surprised|works [--out=DIR] [--locale=pt-PT]
const Play := preload("res://tools/play_places.gd")

var ctx: SimContext


func _run() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = a.get_slice("=", 1)
		if a.begins_with("--out="): out = a.get_slice("=", 1)
		if a.begins_with("--locale="): locale = a.get_slice("=", 1)
		if a.begins_with("--size="): root.size = Vector2i(int(a.get_slice("=", 1).get_slice("x", 0)), int(a.get_slice("x", 1)))
	if root.size.x < 1000: root.size = Vector2i(1600, 900)
	Strings.new().set_locale(locale)
	TranslationServer.set_locale("pt" if locale == "pt-PT" else "en")
	ctx = SimContext.micro_valley()
	for n in ["ambush", "open", "village", "fort", "warned", "surprised", "works"]:
		if only not in ["", n]: continue
		name_ = n
		print("\n", n)
		await call("_" + n)
		main.queue_free()
		for i in 4: await process_frame
	print("\nDEPLOYMENT WINDOW %d failures" % failed)
	quit(1 if failed else 0)


func open_battle(req: Dictionary) -> void:
	main = HybridMain.new()
	main.campaign_request = req
	main.campaign_rules = ctx.rules
	main.dev = false
	root.add_child(main)
	for i in 10: await process_frame
	await shot("0_start")
	for b in main.hud.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.text in ["Form up", "To battle"]:
			await press(b)
			break
	for i in 6: await process_frame


func field(family: String, men: int, seed: int, initiative: String, terms: Dictionary, works := {}) -> Dictionary:
	var req := Perf.request(ctx, men, seed)
	Perf.place(req, family, "road")
	req.initiative = initiative
	req.deployment = terms
	if not works.is_empty(): req.sides[0]["works"] = works
	return req


func drag(from: Vector2, to: Vector2, button := MOUSE_BUTTON_LEFT, drop := true) -> void:
	await point(from)
	await _button(from, button, true)
	for i in 8:
		var ev := InputEventMouseMotion.new()
		var at := from.lerp(to, (i + 1) / 8.0)
		ev.position = root.get_final_transform() * main.cam.world_to_screen(at)
		ev.global_position = ev.position
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
		Input.parse_input_event(ev)
		await process_frame
	if drop: await _button(to, button, false)


func _button(world: Vector2, button: MouseButton, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = down
	ev.position = root.get_final_transform() * main.cam.world_to_screen(world)
	ev.global_position = ev.position
	Input.parse_input_event(ev)
	await process_frame
	await process_frame


## Somewhere in the light ground, `away` px from `sq`, that will take it.
func room_for(sq: HybridSim.Squad, away: float, toward: Vector2) -> Vector2:
	var dep := main.sim.deployment
	for r in 6:
		for k in 24:
			var p: Vector2 = sq.anchor + toward.rotated((k + 1) / 2 * (1 if k % 2 else -1) * TAU / 24.0) * (away - r * 14.0)
			if dep.problem([dep.move(sq, {"at": p})]) == "": return p
	return Vector2.INF


func enemy() -> Vector2:
	var seen := main.sim.rom_squads.filter(func(q): return q.members.any(func(m): return m.lus_seen))
	return seen.reduce(func(sum, q): return sum + q.centroid(), Vector2.ZERO) / maxf(1.0, seen.size())


## Every band goes somewhere else, one of them turned, then the battle begins from there.
func form_up() -> void:
	var sim := main.sim
	var bands := sim.lus_squads.filter(func(q): return q.ally == "")
	var spears: HybridSim.Squad = bands.filter(func(q): return not sim.is_ranged(q))[0]
	await click(spears.centroid())
	check(sim.selected_squads() == [spears], "a click chooses %s" % spears.name)
	var to := room_for(spears, 80.0, (enemy() - spears.anchor).normalized())
	check(to != Vector2.INF, "there is room nearer the enemy")
	await drag(spears.centroid(), to, MOUSE_BUTTON_LEFT, false)
	await shot("1_dragging")
	await _button(to, MOUSE_BUTTON_LEFT, false)
	check(spears.anchor.distance_to(to) < 24.0, "dragged there, they stand there (%d px off)" % int(spears.anchor.distance_to(to)))
	var h := spears.heading
	await drag(spears.anchor, spears.anchor + Vector2.from_angle(h + 0.6) * 60.0, MOUSE_BUTTON_RIGHT)
	check(absf(angle_difference(spears.heading, h + 0.6)) < 0.2, "a right drag says which way they face")
	h = spears.heading
	await key(KEY_E)
	check(is_equal_approx(angle_difference(h, spears.heading), PI / 12.0), "E turns them fifteen degrees")
	await key(KEY_Q)
	await key(KEY_TAB)
	check(spears.formation != Formation2D.FormationType.LINE, "Tab changes the formation they start in")
	await key(KEY_TAB)
	await key(KEY_TAB)
	var hero_to := room_for(sim.hero_squad, 50.0, Vector2.RIGHT)
	if hero_to != Vector2.INF:
		await drag(sim.hero.pos, hero_to)
		check(sim.hero.pos.distance_to(hero_to) < 20.0, "and Viriato goes where he is put")
	await point(enemy())
	await click(spears.anchor)
	await drag(spears.anchor, enemy(), MOUSE_BUTTON_LEFT, false)
	await shot("2_refused")
	await _button(enemy(), MOUSE_BUTTON_LEFT, false)
	check(spears.anchor.distance_to(enemy()) > 60.0 and main.hud._prep_status.text != "", "among the Romans they are refused: \"%s\"" % main.hud._prep_status.text)
	await shot("3_formed")


func begin(seconds := 2.0) -> void:
	var sim := main.sim
	fits()
	check(sim.tick_count == 0 and sim.sim_time == 0.0 and sim.fighters.all(func(f): return f.hp == f.max_hp or f.alive), "until now not a moment has passed")
	var stood := sim.fighters.map(func(f): return f.pos)
	await press(main.hud._prep_begin)
	check(sim.deployment == null and not main._paused, "Begin Battle begins it")
	var moved := 0
	for i in stood.size(): moved = maxi(moved, int(stood[i].distance_to(sim.fighters[i].pos)))
	check(moved < 40, "from where they were put (%d px at most in the first frames)" % moved)
	await wait(seconds)
	await shot("4_begun")


func _ambush() -> void:
	await open_battle(field("woodland", 40, 211, "prepared", {"mode": "full", "why": "ambush"}, {"stakes": 2, "fire_roll": 1}))
	await form_up()
	await begin()


func _open() -> void:
	await open_battle(field("open", 60, 11, "player", {"mode": "full", "why": "planned"}))
	await form_up()
	await key(KEY_QUOTELEFT)
	await press(main.hud._deploy_btns.reset)
	await shot("5_reset")
	await begin()


func _village() -> void:
	await open_battle(Play.village(Play.campaign(ctx, 147), ctx, "punish", 20))
	await form_up()
	await begin()


func _fort() -> void:
	await open_battle(Play.fort(Play.campaign(ctx, 147), ctx, 24))
	await key(KEY_0)
	await shot("1_viriato")
	await press(main.hud._deploy_btns.field)
	await shot("2_field")
	check(main.sim.rom_squads.any(func(q): return q.members.any(func(m): return not m.lus_seen)), "whoever is inside is not shown")
	await begin()


func _warned() -> void:
	await open_battle(field("rocky", 50, 147, "meeting", {"mode": "limited", "why": "warned"}, {"stakes": 1}))
	await key(KEY_P)
	await point(main.sim.hero.pos + Vector2(60, 0))
	await shot("1_little_time")
	check(main.hud._prep_status.text != "", "it says why nothing is built: \"%s\"" % main.hud._prep_status.text)
	await key(KEY_ESCAPE)
	await begin()


func _surprised() -> void:
	await open_battle(field("woodland", 50, 147, "roman", {"mode": "none", "why": "surprised"}, {"stakes": 1}))
	check(main.sim.deployment == null and not main.hud._prep_panel.visible, "no time: the battle is on")
	await shot("1_no_time")


func _works() -> void:
	await open_battle(field("woodland", 40, 211, "prepared", {"mode": "full", "why": "ambush"}, {"stakes": 2, "fire_roll": 1}))
	var sim := main.sim
	for what in ["stakes", "fire_roll"]:
		var spot := Vector2.INF
		var best := INF
		for n in sim.deployment.ground.size():
			var p := Vector2((n % sim.map.width_tiles + 0.5) * 16.0, (n / sim.map.width_tiles + 0.5) * 16.0)
			var d := p.distance_to(sim.hero.pos.lerp(enemy(), 0.45))
			if d < best and sim.preparation_trigger(what, p) != Vector2.INF:
				best = d
				spot = p
		check(spot != Vector2.INF, "there is a place for it")
		await press(main.hud._prep_stakes if what == "stakes" else main.hud._prep_fire)
		await point(spot)
		if what == "stakes":
			await key(KEY_E)
			await key(KEY_E)
			await point(spot)
		await shot("%s_1_in_hand" % what)
		await click(spot)
		check(sim.prepared_works(what).size() == 1, "%s set down" % what)
		await key(KEY_ESCAPE)
		await shot("%s_2_down" % what)
	await click(sim.prepared_works("stakes")[0].pos, MOUSE_BUTTON_RIGHT)
	check(sim.prepared_works("stakes").is_empty(), "a right click takes the palisade back")
	await shot("3_taken_back")
	await begin()


## Nothing of the panels off the screen or under one another. Called for every picture of the deployment.
func fits() -> void:
	var hud := main.hud
	var parts: Array[Rect2] = [hud._prep_panel.get_global_rect(), hud._begin_panel.get_global_rect(), hud._bottom_dock.get_global_rect(), hud._top_bar.get_global_rect()]
	var bad := []
	for i in parts.size():
		if not Rect2(Vector2.ZERO, hud.get_viewport().get_visible_rect().size).grow(1.0).encloses(parts[i]): bad.append([i, parts[i]])
		for j in i:
			if parts[i].grow(-1.0).intersects(parts[j].grow(-1.0)): bad.append([j, i, parts[j], parts[i]])
	check(bad.is_empty(), "the panels fit and do not cover each other at %s %s" % [root.size, str(bad)])
