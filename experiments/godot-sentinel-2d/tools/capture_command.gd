extends SceneTree
## R5C: commanding the bands in a real window. Keys and mouse go in as window events, the battle runs in real time, the pictures
## are what the player sees. Automated: a script gives the orders and moves Viriato, no human player.
##   godot --path . -s res://tools/capture_command.gd -- --only=woodland|open|palisade|ball|big|stress [--out=DIR] [--locale=pt-PT]
const Perf := preload("res://tools/perf_battle.gd")

var main: HybridMain
var out := ""
var locale := "en"
var failed := 0
var name_ := ""


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	if not ok: failed += 1
	print("  [PASS] " if ok else "  [FAIL] ", what)


func shot(what: String) -> void:
	for i in 4: await process_frame
	if out != "": root.get_texture().get_image().save_png(out.path_join("%s_%s.png" % [name_, what]))


func wait(seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until: await process_frame


func key(code: Key, held := 0.0) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = down
		Input.parse_input_event(ev)
		if down and held > 0.0: await wait(held)
		await process_frame
	await process_frame


func point(world: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = root.get_final_transform() * main.cam.world_to_screen(world)
	ev.global_position = ev.position
	Input.parse_input_event(ev)
	await process_frame
	await process_frame


func click(world: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	await point(world)
	await click_at(root.get_final_transform() * main.cam.world_to_screen(world), button)


func click_at(at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = button
		ev.pressed = down
		ev.position = at
		ev.global_position = at
		Input.parse_input_event(ev)
		await process_frame


func press(b: Button) -> void:
	await click_at(root.get_final_transform() * b.get_global_rect().get_center())


func orders() -> Array:
	return main.sim.lus_squads.map(func(q): return q.order)


func open_field(ground: String, men: int, seed: int, initiative := "player") -> void:
	var ctx := SimContext.micro_valley()
	var req := Perf.request(ctx, men, seed)
	Perf.place(req, ground, "track" if ground == "woodland" else "road")
	req.initiative = initiative
	req.sides[0]["works"] = {"stakes": 1, "fire_roll": 1}     # R5E: only what the company carries can be set down
	req["deployment"] = {"mode": "full", "why": "ambush"}
	main = HybridMain.new()
	main.campaign_request = req
	main.campaign_rules = ctx.rules
	main.dev = false
	root.add_child(main)
	for i in 10: await process_frame
	for b in main.hud.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.text in ["To battle", "Form up"]:
			await press(b)
			break
	for i in 6: await process_frame


func _run() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = a.get_slice("=", 1)
		if a.begins_with("--out="): out = a.get_slice("=", 1)
		if a.begins_with("--locale="): locale = a.get_slice("=", 1)
	root.size = Vector2i(1600, 900)
	var strings := Strings.new()
	strings.set_locale(locale)
	TranslationServer.set_locale("pt" if locale == "pt-PT" else "en")
	for n in ["woodland", "open", "palisade", "ball", "big", "stress"]:
		if only not in ["", n]: continue
		name_ = n
		print("\n", n)
		await call("_" + n)
		main.queue_free()
		for i in 4: await process_frame
	print("\nCOMMAND %d failures" % failed)
	quit(1 if failed else 0)


func _woodland() -> void:
	await open_field("woodland", 40, 211)
	await key(KEY_SPACE)
	await wait(0.6)
	var sim := main.sim
	await key(KEY_6)
	check(sim.selected_squads().size() > 0 and sim.selected_squads().all(func(q): return not sim.is_ranged(q)), "6 takes the men who fight hand to hand")
	await key(KEY_TAB)
	await key(KEY_TAB)
	await wait(0.5)
	await shot("1_chosen")
	await point(main.cam.position + Vector2(120, 60))
	await key(KEY_C)
	check(sim.selected_squads().all(func(q): return q.order == "attack"), "C with the pointer on empty ground attacks: %s" % str(orders()))
	await wait(1.4)
	await shot("2_attack")
	await key(KEY_7)
	await key(KEY_V)
	check(sim.selected_squads().all(func(q): return q.order == "defend"), "7 and V: the slingers hold")
	await wait(6.0)
	await shot("3_fight")


func _open() -> void:
	await open_field("open", 64, 147)
	await key(KEY_SPACE)
	await wait(0.4)
	var sim := main.sim
	await key(KEY_QUOTELEFT)
	for form in ["line", "compact", "loose"]:
		var want: int = ["line", "compact", "loose"].find(form)
		while sim.lus_squads[0].formation != want: await key(KEY_TAB)
		await key(KEY_V)
		await wait(2.2)
		await shot("form_" + form)
	while sim.lus_squads[0].formation != 0: await key(KEY_TAB)
	await press(main.hud._btn_order.move)
	await wait(0.3)
	await shot("move_asks")
	var to := sim.hero.pos + (sim.rom_squads[0].centroid() - sim.hero.pos).limit_length(110.0)
	await click(to)
	check(sim.lus_squads.all(func(q): return q.order in ["move", "defend"] and q.path.size() > 0), "the Move button and a click send them there: %s" % str(orders()))
	await wait(1.0)
	await shot("moving")
	await click_at(root.get_final_transform() * main.cam.world_to_screen(to), MOUSE_BUTTON_RIGHT)
	await key(KEY_C)
	await wait(5.0)
	await shot("attack")
	await key(KEY_SPACE)
	await wait(0.4)
	await shot("paused")


func _palisade() -> void:
	await open_field("open", 40, 160)
	var sim := main.sim
	var mid := (sim.hero.pos + sim.rom_squads[0].centroid()) * 0.5
	await shot("1_before")
	await press(main.hud._prep_stakes)
	await point(mid)
	await wait(0.3)
	await shot("2_in_hand")
	for i in 3: await key(KEY_E)
	await press(main.hud._prep_turn.get_child(3))
	await wait(0.3)
	await shot("3_turned")
	await point(sim.hero.pos)
	await wait(0.3)
	check(main.battle_renderer.trap_preview.problem != "", "on top of the men it is refused: " + main.battle_renderer.trap_preview.problem)
	await shot("4_refused")
	await click(mid)
	check(sim.prepared_trap() != null, "a click sets it down")
	await wait(0.3)
	await shot("5_standing")
	await key(KEY_SPACE)
	await key(KEY_QUOTELEFT)
	await key(KEY_V)
	await wait(9.0)
	await shot("6_battle")


func _ball() -> void:
	await open_field("woodland", 40, 178)
	var sim := main.sim
	var mid := (sim.hero.pos + sim.rom_squads[0].centroid()) * 0.5
	await press(main.hud._prep_fire)
	await point(mid)
	await wait(0.3)
	check(main.battle_renderer.trap_preview.problem == "", "level woodland takes the ball: " + main.battle_renderer.trap_preview.problem)
	await shot("1_fits")
	var bad := Vector2.INF
	for y in range(4, sim.map.height_tiles - 4):
		for x in range(4, sim.map.width_tiles - 4):
			var p := sim.map.tile_to_world(x, y)
			if not sim.map.passable(p) and p.distance_to(mid) < 260.0 and (bad == Vector2.INF or p.distance_to(mid) < bad.distance_to(mid)): bad = p
	if bad != Vector2.INF:
		await point(bad)
		await wait(0.3)
		await shot("2_refused")
	await click(mid)
	await wait(0.3)
	await shot("3_ready")
	await key(KEY_SPACE)
	sim.hero.pos = sim.prepared_trap().pos      # the walk there is not what is being shown
	await wait(0.6)
	await shot("4_at_the_mark")
	await key(KEY_E)
	await wait(1.1)
	await shot("5_rolling")
	check(sim.prepared_trap().used, "E sets it off")
	await wait(2.0)
	await shot("6_burning")


func _big() -> void:
	await _battle("open", 75, 233)


func _stress() -> void:
	await _battle("woodland", 120, 171)


func _battle(ground: String, men: int, seed: int) -> void:
	await open_field(ground, men, seed)
	await key(KEY_SPACE)
	var sim := main.sim
	print("  %d men on the field" % sim.fighters.size())
	await key(KEY_QUOTELEFT)
	await key(KEY_C)
	var frames := 0
	var t0 := Time.get_ticks_msec()
	for i in 5:
		await wait(4.0)
		if sim.ended: break
		await shot("%ds" % ((i + 1) * 4))
		if not sim.hero.alive: break
	print("  after %d s: %d and %d men, orders %s" % [int(sim.sim_time), sim.stats.lus_alive, sim.stats.rom_alive, str(orders())])
	print("  %d frames a second at the end" % Engine.get_frames_per_second())
	await wait(0.1)
