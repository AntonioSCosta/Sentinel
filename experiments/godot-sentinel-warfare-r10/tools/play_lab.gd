extends SceneTree
## R10-A: the lab played through its own screens, with real mouse and key events: choose a battle, form up, draw a line, fight by
## orders, fight as Viriato, read the roll. And every word of it has its Portuguese.
##   godot --path . --audio-driver Dummy -s res://tools/play_lab.gd -- [--shot=DIR]
## It needs a window: without one Godot gives no clicks to buttons.

var lab: LabMain
var shot := ""
var fails := 0
var ran := 0
var previewed := 0
var dearest := 0      ## us: working out a line while it is being drawn


func check(ok: bool, what: String) -> void:
	ran += 1
	if not ok:
		fails += 1
		print("FAIL: ", what)


func frames(n: int) -> void:
	for i in n: await process_frame


func mouse(button: int, at: Vector2, down: bool, shift := false, twice := false) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = down
	e.position = at
	e.global_position = at
	e.shift_pressed = shift
	e.double_click = twice
	root.push_input(e, true)


func point(at: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	e.global_position = at
	root.push_input(e, true)


func drag(button: int, from: Vector2, to: Vector2, keep := "") -> void:
	point(from)
	mouse(button, from, true)
	for i in 6:
		point(from.lerp(to, (i + 1) / 6.0))
		if button == MOUSE_BUTTON_RIGHT:
			var t := Time.get_ticks_usec()
			lab._draw_order()
			dearest = maxi(dearest, Time.get_ticks_usec() - t)
		await frames(1)
	previewed = lab.battle_renderer._preview.size()
	if keep != "": await save(keep)
	mouse(button, to, false)
	await frames(2)


func click(button: int, at: Vector2) -> void:
	point(at)
	mouse(button, at, true)
	mouse(button, at, false)
	await frames(2)


func key(k: Key, ctrl := false) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.pressed = down
		e.ctrl_pressed = ctrl
		root.push_input(e, true)
	await frames(1)


func save(name: String) -> void:
	if shot == "": return
	await frames(3)
	root.get_texture().get_image().save_png(shot.path_join(name + ".png"))


## The button that says so, pressed where it is.
func press(text: String) -> void:
	for b in lab.hud.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and not b.is_queued_for_deletion() and b.text == text:
			await click(MOUSE_BUTTON_LEFT, b.get_global_rect().get_center())
			return
	check(false, "there is a button '%s'" % text)



func on_screen(p: Vector2) -> Vector2:
	return lab.cam.world_to_screen(p)


func seconds(t: float) -> void:
	var until := lab.sim.sim_time + t
	while lab.sim.sim_time < until and not lab.sim.ended: await process_frame


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="): shot = a.get_slice("=", 1)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	root.size = Vector2i(1600, 900)
	root.notification(Node.NOTIFICATION_VP_MOUSE_ENTER)      # without a screen nobody tells the window that the pointer is in it
	lab = load("res://scenes/lab.tscn").instantiate()
	root.add_child(lab)
	await frames(4)
	_words()
	await save("01-menu")
	check(lab.hud.find_children("*", "Button", true, false).filter(func(b): return b.toggle_mode).size() == 7, "seven battles to choose from")

	await press("Large open field")
	await press("200")
	check(lab.sim != null and lab.sim.fighters.size() == 200, "the battle that was chosen, with 200 people in it")
	var sim := lab.sim
	var dep := sim.deployment
	check(dep != null, "it waits for the army to form up")
	await frames(20)
	check(sim.tick_count == 0, "and nothing moves until then")
	await save("02-forming-up")
	await key(KEY_A, true)
	check(dep.chosen().size() == sim.lus_squads.size() + 1, "Ctrl+A takes the whole army")
	var was := sim.lus_squads.map(func(q): return q.anchor)
	var mid: Vector2 = was.reduce(func(s, p): return s + p, Vector2.ZERO) / was.size()
	await drag(MOUSE_BUTTON_RIGHT, on_screen(mid + Vector2(-60, -330)), on_screen(mid + Vector2(40, 330)), "03-drawing-the-line")
	check(previewed == sim.lus_squads.size() + 1, "while it is drawn everybody's place is shown (%d bands)" % previewed)
	check(sim.lus_squads.map(func(q): return q.anchor) != was, "a line drawn with the right button moves the army")
	check(sim.lus_squads.all(func(q): return absf(angle_difference(q.heading, 0.0)) < 0.5), "and it faces the enemy")
	await drag(MOUSE_BUTTON_RIGHT, on_screen(mid + Vector2(40, 330)), on_screen(mid + Vector2(-60, -330)))
	check(sim.lus_squads.all(func(q): return absf(angle_difference(q.heading, 0.0)) < 0.5), "also when it is drawn from the other end")
	for order in ["Deep", "With a reserve", "Horns", "One line"]:
		was = sim.lus_squads.map(func(q): return q.anchor)
		await press(order)
		check(sim.lus_squads.map(func(q): return q.anchor) != was, "'%s' moves them" % order)
		if order == "Horns": await save("04-horns")
	var band: HybridSim.Squad = sim.lus_squads[-1]
	await click(MOUSE_BUTTON_LEFT, on_screen(band.members[0].pos - Vector2(0, 12)))
	check(dep.chosen() == [band], "a click on a man takes his band and no other")
	var files := sim.files_of(band.alive_count(), band.formation, band.files)
	await press("Narrower (-)")
	check(sim.files_of(band.alive_count(), band.formation, band.files) < files, "its front can be made narrower")
	await press("Compact")
	check(band.formation == 1, "and it can close up")
	await press("Line")
	var spot := on_screen(band.members[0].pos - Vector2(0, 12))
	await click(MOUSE_BUTTON_LEFT, spot)
	mouse(MOUSE_BUTTON_LEFT, spot, true, false, true)
	mouse(MOUSE_BUTTON_LEFT, spot, false)
	await frames(1)
	var kind := sim.lus_squads.filter(func(q): return q.role == band.role)
	check(kind.size() > 1 and dep.chosen().size() == kind.size() and dep.chosen().all(func(q): return q.role == band.role), "a second click takes all %d bands of its kind" % kind.size())
	await key(KEY_A, true)
	mouse(MOUSE_BUTTON_RIGHT, on_screen(mid + Vector2(-60, -330)), true)      # a line that runs into the others' ground
	point(on_screen(mid + Vector2(900, 330)))
	lab._draw_order()
	var shown: Array = lab.battle_renderer._preview
	check(shown.any(func(m): return m.valid) and shown.any(func(m): return not m.valid), "of a line that does not fit only the bands in the way are shown in red (%d of %d)" % [shown.filter(func(m): return not m.valid).size(), shown.size()])
	check(shown.all(func(m): return m.files >= 1 and m.files <= m.slots.size()), "with how wide each would stand")
	await save("03b-does-not-fit")
	mouse(MOUSE_BUTTON_RIGHT, on_screen(mid + Vector2(900, 330)), false)
	await frames(2)

	await key(KEY_ENTER)
	check(sim.deployment == null, "Enter begins the battle")
	await seconds(0.5)
	check(sim.tick_count > 0, "and time runs")
	await key(KEY_SPACE)
	var tick := sim.tick_count
	await frames(10)
	check(sim.tick_count == tick, "Space stops it")
	await key(KEY_SPACE)
	var all := Rect2(on_screen(sim.hero.pos), Vector2.ZERO)
	for f in sim.fighters:
		if f.side == "lus": all = all.expand(on_screen(f.pos))
	all = all.grow(14).intersection(Rect2(2, 110, 1596, 640))
	await drag(MOUSE_BUTTON_LEFT, all.position, all.end)
	check(sim.selected_squads().size() >= sim.lus_squads.size(), "a box round them takes them all")
	await key(KEY_C)
	check(sim.lus_squads.filter(func(q): return q.order == "attack").size() >= sim.lus_squads.size() - 1, "C sends them at the enemy")
	await seconds(3.0)
	await save("05-the-armies-close")
	await key(KEY_B)
	check(lab.direct(), "B puts Viriato in the player's hands")
	var at := sim.hero.pos
	Input.action_press("ui_right")      # no binding of the lab's: only WASD and the arrows move him
	var e := InputEventKey.new()
	e.keycode = KEY_D
	e.pressed = true
	Input.parse_input_event(e)
	await seconds(1.2)
	e = e.duplicate()
	e.pressed = false
	Input.parse_input_event(e)
	Input.action_release("ui_right")
	check(sim.hero.pos.x > at.x + 20.0, "D walks him east (%.0f px)" % (sim.hero.pos.x - at.x))
	mouse(MOUSE_BUTTON_LEFT, Vector2(1200, 450), true)
	mouse(MOUSE_BUTTON_LEFT, Vector2(1200, 450), false)
	check(sim._buf_attack_t > 0.0, "the left button strikes")
	await seconds(8.0)
	await save("06-viriato")
	if sim.hero.alive: await key(KEY_B)
	check(not lab.direct(), "B again gives the army back")
	for i in 4:
		if sim.ended: break
		await key(KEY_A, true)
		await key(KEY_C)
		await seconds(3.0)
	await save("07-melee")
	if not sim.ended: await press("End battle")
	await frames(3)
	check(sim.ended, "the battle is over")
	var trees := lab.hud.find_children("*", "Tree", true, false)
	check(trees.size() == 1, "and the roll is shown")
	if trees.size() == 1:
		var rows := 0
		for row in trees[0].get_root().get_children(): rows += row.get_child_count()
		check(rows == 200, "with every one of the 200 on it (%d)" % rows)
		trees[0].get_root().get_child(1).collapsed = false
	await save("08-roll")
	await press("Fight it again")
	check(lab.hud.find_children("*", "Tree", true, false).all(func(t): return t.is_queued_for_deletion() or not t.is_visible_in_tree()), "the roll is put away")
	check(lab.hud._bands.all(func(b): return b[0] in lab.sim.lus_squads), "and the cards are of the new bands")
	check(lab.sim != sim and lab.sim.fighters.size() == 200 and lab.sim.deployment != null, "the same battle can be fought again")

	# Every battle on the list can be opened at every size, and the army can stand where it is put.
	for s in lab.hud.scenarios:
		for n in s.men:
			lab.open(s.id, int(n))
			await frames(2)
			check(lab.sim.fighters.size() == int(n), "%s: %d people (%d)" % [s.id, n, lab.sim.fighters.size()])
			check(lab.sim.deployment.drawn_up("line").size() > 0, "%s, %d: there is room for the army in line" % [s.id, n])
			if shot != "" and n == s.men[-1]:
				await frames(6)
				await save("field-" + s.id)
	lab.act("menu")
	lab.act("lang:pt_PT")
	await frames(3)
	check(lab.tr("Large open field") == "Grande campo aberto", "the lab can be read in Portuguese")
	await save("09-menu-pt")
	lab.act("lang:en")
	print("drawing a line of 100 costs %.1f ms a frame at the most" % (dearest / 1000.0))
	print("LAB: %d checks, %d failed" % [ran, fails])
	quit(1 if fails > 0 else 0)


## Whatever is shown has a line in the Portuguese catalogue.
func _words() -> void:
	var said := {}
	for s in lab.hud.scenarios:
		for w in [s.title, s.about] + (s.lus + s.rom).map(func(k): return k.name): said[w] = 1
	for list in [LabHud.FORMS, LabHud.WIDTH, LabHud.FORMING, LabHud.TURNS, LabHud.ORDERS, LabHud.MODE]:
		for a in list: said[a[1]] = 1
	for d: Dictionary in [LabHud.HELP, LabHud.FATES, LabHud.HORSES, LabHud.KINDS]:
		for w in d.values(): said[w] = 1
	var quoted := RegEx.create_from_string("(?:tr|_label|_button|hud\\.say|return|_refuse\\([^\"]*|heads := \\[|: |, )\\(?\"([A-Z%][^\"]{2,})\"")
	for path in ["lab/lab_hud", "lab/lab_main", "standins/hybrid_hud"]:
		for m in quoted.search_all(FileAccess.get_file_as_string("res://scripts/%s.gd" % path)): said[m.get_string(1)] = 1
	for path in ["hybrid_sim", "deployment"]:
		for m in RegEx.create_from_string("_refuse\\([^\"]*\"([^\"]+)\"").search_all(FileAccess.get_file_as_string("res://scripts/hybrid/%s.gd" % path)): said[m.get_string(1)] = 1
	for w in HybridSim.NO_WAY.values() + ["Nobody can stand there.", "Too close to the Romans.", "That is outside the ground you have time to reach.", "Your men already stand there."]: said[w] = 1
	var words := LabText.catalogue("pt_PT")
	for w in said:
		if w not in ["", "VICTORY", "DEFEAT", "BROKEN OFF", "Button", "Label", "Tree", "PanelContainer", "HFlowContainer"] and w != "invalid" and not w.begins_with("%s: %s") and w != "%d%%": check(words.has(w), "no Portuguese for '%s'" % w)
