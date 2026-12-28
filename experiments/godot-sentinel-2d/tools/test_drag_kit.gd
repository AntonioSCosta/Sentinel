extends SceneTree
## R5A: kit dragged with the mouse in the company window, through the real scene and the real rules. Nothing here calls a
## command: every change is a press, a move and a release on what is on the screen.
##   godot --headless --path . -s res://tools/test_drag_kit.gd        (without --headless it also saves pictures: -- --pictures)

var g
var checks := 0
var failures := 0
var shots := false


func _initialize() -> void:
	_go()


func check(ok: bool, what: String) -> void:
	checks += 1
	if ok:
		print("  [PASS] ", what)
	else:
		failures += 1
		print("  [FAIL] ", what)


func _go() -> void:
	shots = "--pictures" in OS.get_cmdline_user_args()
	var size := Vector2i(1600, 900)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--res="): size = Vector2i(int(a.get_slice("=", 1).get_slice("x", 0)), int(a.get_slice("x", 1)))
	root.size = size
	g = load("res://scenes/micro.tscn").instantiate()
	g.save_path = "user://drag_test.save"
	g.autosave_path = "user://drag_test_auto.save"
	root.add_child(g)
	for i in 6: await process_frame
	root.size = size
	g.strings.set_locale("en")
	g._start(WorldGen.new_campaign(147, g.ctx))
	var s: Dictionary = g.state
	for i in 6: await process_frame
	if g.hud.war.reading(): g.hud.war.put_away()
	for kind in ["gladius", "scutum", "scutum"]: Company.add_item(s, kind)
	g.hud.toggle_roster()
	var all := _ids(s)
	var a: Dictionary = s.company.warriors.filter(func(w): return w.archetype == "espadeiro" and w.equipment.weapon != "")[0]
	var b: Dictionary = s.company.warriors.filter(func(w): return w.id != a.id and w.archetype != "chefe" and w.equipment.weapon != "")[0]
	g.hud._roster.who = a.id
	g.hud._roster.rebuild()
	for i in 4: await process_frame
	await _shot("drag_before")
	var had: String = a.equipment.weapon

	# from the stores to the slot it belongs in; what he had goes back to the stores
	var blade: Dictionary = Company.spare_items(s, g.ctx, "weapon").filter(func(it): return it.kind == "gladius")[0]
	await _press(_at("Piece_gladius"))
	await _move(_at("Slot_weapon"))
	check(root.gui_is_dragging(), "a piece from the stores comes away in the hand")
	var look := func(slot: String) -> StyleBoxFlat: return _node("Slot_" + slot).get_theme_stylebox("panel")
	check(look.call("weapon").border_color == Pane.GOLD and look.call("shield").border_color != Pane.GOLD and look.call("armor").border_color != Pane.GOLD, "only the slot it fits is lit")
	await _shot("drag_during")
	await _release(_at("Slot_weapon"))
	check(a.equipment.weapon == blade.id, "dropped on his weapon slot, he has it")
	check(_spare(s, had) and _ids(s) == all, "and what he had is in the stores; nothing was made or lost")
	await _shot("drag_after")
	check(look.call("weapon").border_color != Pane.GOLD, "the light goes out with the drop")

	# a shield is not a weapon
	var before := _kit(s)
	await _drag("Piece_scutum", "Slot_weapon")
	check(_kit(s) == before, "a shield dropped on the weapon slot does nothing")
	await _drag("Piece_scutum", "Slot_shield")
	check(Company.item(s, a.equipment.shield).get("kind", "") == "scutum", "on the shield slot it is his")

	# onto a man in the list, and man to man
	await _drag("Piece_scutum", "Man_" + b.id)
	check(Company.item(s, b.equipment.shield).get("kind", "") == "scutum", "dropped on another man's line, it goes to him")
	var of_a: String = a.equipment.weapon
	var of_b: String = b.equipment.weapon
	await _drag("Slot_weapon", "Man_" + b.id)
	check(b.equipment.weapon == of_a and a.equipment.weapon == of_b, "from one man to another the two change weapons")
	check(_ids(s) == all, "every piece is still there, once")

	# back to the stores
	var shield: String = a.equipment.shield
	await _drag("Slot_shield", "Shelf")
	check(a.equipment.shield == "" and _spare(s, shield), "dropped on the stores, it is put away")
	before = _kit(s)
	await _drag("Slot_shield", "Shelf")
	check(_kit(s) == before and not root.gui_is_dragging(), "an empty slot has nothing to drag")

	# changing one's mind: let go outside, press Escape, close the window
	await _press(_at("Slot_weapon"))
	await _move(Vector2(40, 890))
	await _release(Vector2(40, 890))
	check(_kit(s) == before, "let go outside, nothing changes")
	await _press(_at("Slot_weapon"))
	await _move(_at("Shelf"))
	await _key(KEY_ESCAPE)
	check(not root.gui_is_dragging() and g.hud.window() != null, "Escape drops the thought, not the window")
	await _release(_at("Shelf"))
	check(_kit(s) == before, "and the drop that follows does nothing")
	await _press(_at("Slot_weapon"))
	await _move(_at("Shelf"))
	var there := _at("Shelf")
	g.hud.close_window()
	await process_frame
	check(not root.gui_is_dragging(), "closing the window with something in the hand cancels it")
	await _release(there)
	check(_kit(s) == before and _ids(s) == all, "and it stays where it was")

	# what can change while a piece is in the hand: the man dies, a battle is waiting
	g.hud.toggle_roster()
	for i in 4: await process_frame
	await _press(_at("Slot_weapon"))
	await _move(_at("Man_" + b.id))
	s.company.warriors.erase(b)
	var left := _kit(s)
	await _release(_at("Man_" + b.id))
	check(_kit(s) == left, "a man who is no longer there takes nothing")
	s.company.warriors.append(b)
	g.hud._roster.rebuild()
	for i in 3: await process_frame
	s.encounter.pending = {"encounter_id": "x"}
	check(Commands.equip(s, g.ctx, a.id, of_a).why == "encounter_pending", "with a battle waiting the rules refuse, however it was asked")
	s.encounter.pending = null

	# nothing in the stores
	for w in s.company.warriors:
		for slot in w.equipment: w.equipment[slot] = ""
	s.company.items = []
	g.hud._roster.rebuild()
	for i in 3: await process_frame
	check(_node("Shelf") != null and g.hud._roster.find_children("Piece_*", "", true, false).is_empty(), "with nothing in the stores the shelf says so")
	await _shot("drag_empty")

	# sixty clumsy drags
	seed(5)
	s.company.items = []
	for kind in g.ctx.rules.items:
		for i in 2: Company.add_item(s, kind)
	all = _ids(s)
	for n in 60:
		g.hud._roster.who = s.company.warriors[randi() % s.company.warriors.size()].id
		g.hud._roster.rebuild()
		await process_frame
		var names: Array = g.hud._roster.find_children("Piece_*", "", true, false).map(func(c): return str(c.name)) + ["Slot_weapon", "Slot_shield", "Slot_armor", "Shelf"]
		var to: Array = names + s.company.warriors.slice(0, 5).map(func(w): return "Man_" + str(w.id))
		await _drag(names[randi() % names.size()], to[randi() % to.size()])
	var worn := []
	for w in s.company.warriors:
		for slot in w.equipment:
			if w.equipment[slot] != "":
				worn.append(w.equipment[slot])
				if g.ctx.rules.items[Company.item(s, w.equipment[slot]).kind].slot != slot: check(false, "something is worn in the wrong place")
	var once := {}
	for id in worn: once[id] = true
	check(_ids(s) == all and once.size() == worn.size() and not worn.is_empty(), "after sixty random drags every piece is there, in one place, in the right slot (%d worn)" % worn.size())
	print("\nDRAG KIT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _ids(s: Dictionary) -> Array:
	var out: Array = s.company.items.map(func(it): return it.id)
	out.sort()
	return out


func _spare(s: Dictionary, id: String) -> bool:
	return Company.spare_items(s, g.ctx, "").any(func(it): return it.id == id)


func _kit(s: Dictionary) -> String:
	return str(s.company.warriors.map(func(w): return w.equipment)) + str(s.company.items)


func _node(name: String) -> Control:
	return g.hud._roster.find_child(name, true, false)


func _at(name: String) -> Vector2:
	var c := _node(name)
	if c == null:
		check(false, "there is a " + name + " on the screen")
		return Vector2.ZERO
	var r := c.get_global_rect()
	return r.position + Vector2(r.size.x * 0.5, minf(12.0, r.size.y * 0.5))     # by its top edge: a slot's buttons are lower down


func _mouse(at: Vector2, pressed: Variant) -> void:
	var real: Vector2 = root.get_final_transform() * at
	var e: InputEventMouse
	if pressed == null:
		e = InputEventMouseMotion.new()
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
		e.relative = Vector2(20, 0)
	else:
		e = InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	e.position = real
	e.global_position = real
	root.push_input(e)
	await process_frame


func _press(at: Vector2) -> void:
	await _mouse(at, true)
	await _mouse(at + Vector2(9, 0), null)
	await _mouse(at + Vector2(18, 0), null)


func _move(to: Vector2) -> void:
	await _mouse(to - Vector2(6, 0), null)
	await _mouse(to, null)


func _release(at: Vector2) -> void:
	await _mouse(at, false)
	for i in 2: await process_frame


func _drag(from: String, to: String) -> void:
	await _press(_at(from))
	await _move(_at(to))
	await _release(_at(to))


func _key(k: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		root.push_input(e)
	await process_frame


func _shot(n: String) -> void:
	if not shots: return
	for i in 10: await process_frame
	root.get_texture().get_image().save_png("user://r2_%s.png" % n)
