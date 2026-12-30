extends SceneTree
## R9-A in a real window, on the panels themselves: a village asks, a word is given and kept, a favour is called in, men take up
## arms and are sent to guard another village. The buttons are pressed where they stand on the screen. Automated, no human player.
##   godot --path . -s res://tools/capture_resistance.gd -- [--out=DIR] [--locale=pt-PT] [--size=1280x720]

var g: Node
var out := ""
var failed := 0
var tag := "en"


func _initialize() -> void:
	_run()


func check(ok: bool, what: String) -> void:
	if not ok: failed += 1
	print("  [PASS] " if ok else "  [FAIL] ", what)


func shot(name: String) -> void:
	for i in 14: await process_frame
	if out != "": root.get_texture().get_image().save_png(out.path_join("%s_%s.png" % [name, tag]))


func _hit(b: Control) -> void:
	var at: Vector2 = root.get_final_transform() * b.get_global_rect().get_center()
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.global_position = at
		Input.parse_input_event(e)
		await process_frame
	for i in 4: await process_frame


## Presses the button called `id`; false if it is not there, or cannot be pressed.
func click(id: String) -> bool:
	for b in root.find_children(id, "Button", true, false):
		if b.is_visible_in_tree() and not b.disabled:
			await _hit(b)
			return true
	return false


func press(text: String) -> bool:
	for b in root.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and not b.disabled and b.text == text:
			await _hit(b)
			return true
	return false


func key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await process_frame
	for i in 4: await process_frame


## The window lies inside the screen, and no line in it runs out of it.
func fits(name: String) -> void:
	for i in 3: await process_frame
	var w: Control = g.hud.window()
	var r := w.get_global_rect()
	var screen := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	var out_of := w.find_children("*", "Control", true, false).filter(func(c): return c.is_visible_in_tree() and (c is Label or c is Button) and c.get_global_rect().end.x > r.end.x + 1.0)
	check(screen.encloses(r) and out_of.is_empty(), "%s fits the screen (%s in %s) %s" % [name, r, screen.size, str(out_of.map(func(c): return c.text))])


func _go(id: String) -> void:
	var p: Vector2 = g.ctx.region.site_pos(id)
	g.state.company.pos = [p.x, p.y]
	g.state.company.path = []


func _day(s: Dictionary) -> void:
	s.hours = float(s.hours) + 24.0
	Resistance.day(s, g.ctx)
	g.hud.refresh(0.0)


func _run() -> void:
	var size := Vector2i(1600, 900)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.get_slice("=", 1)
		if a.begins_with("--locale="): tag = a.get_slice("=", 1)
		if a.begins_with("--size="): size = Vector2i(int(a.get_slice("=", 1).get_slice("x", 0)), int(a.get_slice("x", 1)))
	g = load("res://scenes/micro.tscn").instantiate()
	g.save_path = "user://resist.save"
	g.autosave_path = "user://resist_auto.save"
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
	# 1 the villages want something: one hungry, one expecting the collectors, one seen with us
	for x in s.settlements: s.intel.sites[x.id] = "known"
	var vau := Settlements.by_id(s, "vau")
	var penedo := Settlements.by_id(s, "penedo")
	vau.merge({"food": 6.0, "hungry": true, "trust": 45.0, "fear": 15.0}, true)
	penedo.merge({"trust": 78.0, "fear": 20.0}, true)
	for x in [vau, penedo]: Settlements.refresh_posture(s, g.ctx, x)
	_go("vau")
	_day(s)
	check(Resistance.ask_of(s, "vau").get("kind", "") == "bread" and Resistance.ask_of(s, "vau").heard, "Vau asks for bread")
	s.war.levy = {"id": "penedo", "day": Clock.day_of(s.hours) + 6, "silver": 5}
	_day(s)
	check(Resistance.ask_of(s, "penedo").get("kind", "") == "guard", "Penedo asks for men")
	check(CampaignAlerts.now(s, g.ctx).any(func(a): return a.key == "ask.new"), "an alert says so")
	g._on_command("select", ["vau"])
	g.hud.refresh(0.0)
	await create_timer(0.8).timeout
	await shot("r9_1_card")
	await key(KEY_V)
	check(g.hud.window() is NetworkPanel, "V opens the villages")
	await click("Village_vau")
	await fits("the villages, with a request")
	await shot("r9_2_request")
	# 2 a word given and kept
	check(await click("res_promise") and Resistance.ask_of(s, "vau").state == "promised", "the word is given with a button")
	await click("Village_penedo")
	check(await click("res_promise"), "and to Penedo too")
	await shot("r9_3_promised")
	await click("Village_vau")
	var trust: float = vau.trust
	check(await click("res_give_bread") and Resistance.owed(s, "vau") == 2 and vau.trust > trust, "the bread is handed over and the promise kept")
	await fits("the villages, with favours")
	await shot("r9_4_favours")
	# 3 a favour called in: men in arms, and an order for them
	await click("Village_penedo")
	_go("penedo")
	s.resist.owed["penedo"] = 2
	g.hud.window().rebuild()
	for i in 3: await process_frame
	check(await click("res_band") and not Warbands.of(s, "penedo").is_empty(), "Penedo takes up arms")
	await fits("the villages, with a warband and a promise")
	await shot("r9_5_warband")
	await key(KEY_V)
	g._on_command("select", ["penedo"])
	g.hud.refresh(0.0)
	await create_timer(0.8).timeout
	check(await press(g.strings.option(g.ctx, War.options(s, g.ctx, "penedo").filter(func(o): return o.id == "war_band_vau")[0])), "the chief's card sends them to guard Vau")
	var b := Warbands.of(s, "penedo")
	check(b.task == "guard" and b.target == "vau", "and they go")
	for i in 14: Warbands.tick(s, g.ctx, 0.25)
	await click("Close")
	g.selected = ""
	g.hud.refresh(0.0)
	await shot("r9_6_map")
	await key(KEY_J)
	await fits("the journal")
	await shot("r9_7_journal")
	await key(KEY_J)
	# 4 saved and loaded with everything pending
	var was := [SaveGame.normalize(s.resist), SaveGame.normalize(s.warbands)]
	await key(KEY_F5)
	s.resist.asks.clear()
	s.warbands.clear()
	await key(KEY_F9)
	check([SaveGame.normalize(g.state.resist), SaveGame.normalize(g.state.warbands)] == was, "F5 and F9 bring back requests, promises and warbands")
	print("\nCAPTURE_RESISTANCE: %d failures" % failed)
	quit(1 if failed > 0 else 0)
