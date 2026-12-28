extends "res://tools/capture_places.gd"
## R5D: the campaign's own interface used in a real window, by its buttons where they stand on the screen:
##   wounded     a real battle, the hurt left in a village, the campaign goes on, the company hears they are up, fetches them
##   garrison    men posted from the Villages window, the company leaves without them, sees them from afar, takes them back
##   attacked    Rome raids that village while the company is away: what is told, what it cost, who is fetched
##   navigation  every window, its key, its cross and its fit at the four resolutions, in the language of --locale
## Automated: scripted hands, no human player.
##   godot --path . -s res://tools/capture_campaign.gd -- --only=wounded|garrison|attacked|navigation [--out=DIR] [--locale=pt-PT]

const SIZES := [Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1600, 900), Vector2i(1920, 1080)]


func _run() -> void:
	var only := ""
	var locale := "en"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = a.get_slice("=", 1)
		if a.begins_with("--out="): out = a.get_slice("=", 1)
		if a.begins_with("--locale="): locale = a.get_slice("=", 1)
	root.size = Vector2i(1600, 900)
	for q in [["wounded", _wounded], ["garrison", _garrison], ["attacked", _attacked], ["navigation", _navigation]]:
		if only not in ["", q[0]]: continue
		print("\n", q[0])
		g = load("res://scenes/micro.tscn").instantiate()
		g.save_path = "user://campaign_ui.save"
		g.autosave_path = "user://campaign_ui_auto.save"
		root.add_child(g)
		for i in 10: await process_frame
		root.size = Vector2i(1600, 900)
		g.strings.set_locale(locale)
		await q[1].call()
		g.queue_free()
		for i in 4: await process_frame
	print("\nCAPTURE_CAMPAIGN: %d failures" % failed)
	quit(1 if failed > 0 else 0)


func begin(kind: String, at := "vau") -> void:
	var s := Play.campaign(g.ctx, 147, kind)
	for v in s.settlements:
		v.trust = 70.0
		v.fear = 5.0
		v.food = float(v.families) * 4.0
		Settlements.refresh_posture(s, g.ctx, v)
	var p: Vector2 = g.ctx.region.site_pos(at)
	s.company.pos = [p.x, p.y]
	g._start(s)
	for i in 10: await process_frame
	await press(say("war.intro.go"))


func say(key: String, args := {}) -> String:
	return g.strings.t(key, args)


func click(node: String) -> bool:
	var all: Array = (g.hud.window() if node == "Close" else g.hud).find_children(node, "Control", true, false).filter(func(c): return c.is_visible_in_tree() and not (c is Button and c.disabled))
	if all.is_empty():
		return false
	var n: Control = all[0]
	var up: Node = n.get_parent()
	while up != g.hud and not up is ScrollContainer: up = up.get_parent()
	if up is ScrollContainer:     # as a player would, scroll to it first
		up.ensure_control_visible(n)
		for i in 2: await process_frame
	var at: Vector2 = root.get_final_transform() * n.get_global_rect().get_center()
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.global_position = at
		Input.parse_input_event(e)
		await process_frame
	for i in 4: await process_frame
	return true


func drag(from: String, to: String) -> void:
	var a: Vector2 = g.hud.window().find_child(from, true, false).get_global_rect().get_center()
	var b: Vector2 = g.hud.window().find_child(to, true, false).get_global_rect().get_center()
	for step in [[a, true], [a + Vector2(9, 0), null], [a + Vector2(18, 0), null], [b - Vector2(6, 0), null], [b, null], [b, false]]:
		var e: InputEventMouse
		if step[1] == null:
			e = InputEventMouseMotion.new()
			e.button_mask = MOUSE_BUTTON_MASK_LEFT
			e.relative = Vector2(20, 0)
		else:
			e = InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = step[1]
			e.button_mask = MOUSE_BUTTON_MASK_LEFT if step[1] else 0
		e.position = root.get_final_transform() * step[0]
		e.global_position = e.position
		Input.parse_input_event(e)
		for i in 2: await process_frame


func key(code: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await process_frame
	for i in 4: await process_frame


func labels() -> PackedStringArray:
	var out_ := PackedStringArray()
	for n in g.hud.find_children("*", "", true, false):
		if (n is Label or n is Button) and n.is_visible_in_tree() and n.text != "":
			out_.append(n.text)
	return out_


## What is cut or off the screen among everything the interface is showing now.
func clipped() -> Array:
	var bad := []
	var screen := Rect2(0, 0, 1600, 900)
	for n in g.hud.find_children("*", "Control", true, false):
		if not n.is_visible_in_tree() or not (n is Button or n is Label or n is Pane) or n is Label and n.text == "" or n is Button and n.text == "" and n.icon == null:
			continue
		var inside := false     # what a list scrolls is reached by scrolling
		var up: Node = n.get_parent()
		while up != g.hud and up != null:
			inside = inside or up is ScrollContainer
			up = up.get_parent()
		var r: Rect2 = n.get_global_rect()
		if not inside and not screen.grow(1.0).encloses(r):
			bad.append([n.get_class(), str(n.get("text")).left(30), r])
		if n is Label and n.autowrap_mode == TextServer.AUTOWRAP_OFF and n.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING:
			var wide: float = n.get_theme_font("font").get_multiline_string_size(n.text, HORIZONTAL_ALIGNMENT_LEFT, -1, n.get_theme_font_size("font_size")).x
			if wide > r.size.x + 1.5: bad.append(["cut", n.text, roundi(wide), roundi(r.size.x)])
	return bad


## Two pieces of the interface over one another, of those that share the map at the same time.
func crossing() -> Array:
	var bad := []
	var parts := [g.hud._acts, g.hud._alerts, g.hud._field_row.get_parent(), g.hud._nav.get_parent(), g.hud.get_node("News"), g.hud._clock, g.hud._status, g.hud.war, g.hud._strip].filter(func(c): return c.is_visible_in_tree() and c.size.x > 1.0 and c.size.y > 1.0)
	for i in parts.size():
		for j in range(i + 1, parts.size()):
			var x: Rect2 = parts[i].get_global_rect().intersection(parts[j].get_global_rect())
			if x.size.x > 1.0 and x.size.y > 1.0: bad.append([parts[i].name, parts[j].name, x])
	return bad


func _navigation() -> void:
	await begin("start")
	var s: Dictionary = g.state
	for i in [3, 5, 6]: s.company.warriors[i].health = 30.0
	s.company.food = 40.0
	Commands.station(s, g.ctx, "vau", [s.company.warriors[8].id, s.company.warriors[9].id])
	Commands.leave_wounded(s, g.ctx, "vau", [s.company.warriors[3].id])
	for size in SIZES:
		root.size = size
		for i in 6: await process_frame
		g.selected = "vau"
		for i in 6: await process_frame
		check(clipped().is_empty() and crossing().is_empty(), "%s: the map, everything on the screen and nothing over anything %s %s" % [size, clipped(), crossing()])
		await shot("nav_%d_0map" % size.y)
		for w in [["Nav_roster", KEY_TAB, g.hud._roster], ["Nav_stores", KEY_I, g.hud._roster], ["Nav_villages", KEY_V, g.hud._villages], ["Nav_journal", KEY_J, g.hud._journal]]:
			check(await click(w[0]) and g.hud.window() == w[2], "%s: %s opens with a click" % [size, w[0]])
			for i in 4: await process_frame
			check(clipped().is_empty(), "   and is whole %s" % str(clipped().slice(0, 6)))
			await shot("nav_%d_%s" % [size.y, w[0].get_slice("_", 1)])
			await click("Close")
			check(g.hud.window() == null, "   its cross closes it")
			await key(w[1])
			var opened: bool = g.hud.window() == w[2]
			await key(w[1])
			check(opened and g.hud.window() == null, "   its key opens it and closes it")
			await key(w[1])
			await key(KEY_ESCAPE)
			check(g.hud.window() == null, "   Escape closes it")
	root.size = Vector2i(1600, 900)


## Where a man is in the Villages window, chosen by clicking on him.
func choose(ids: Array) -> bool:
	for id in ids:
		if not await click("Man_" + str(id)): return false
	return true


## Everything about these men that must come back as it went: what time and healing change is left out.
func who(men: Array) -> Array:
	var by := men.duplicate()
	by.sort_custom(func(a, b): return a.id < b.id)
	return by.map(func(w): return [w.id, w.name, w.archetype, w.origin, int(w.xp), w.equipment, w.service, w.get("paths", [])])


func men(ids: Array) -> Array:
	return (g.state.company.warriors + Company.mending(g.state)).filter(func(w): return ids.has(w.id))


## Marches to a village from the Villages window, as a player with it open would.
func travel(to: String) -> bool:
	if g.hud.window() != g.hud._villages: await key(KEY_V)
	await click("Village_" + to)
	await press(say("ui.net.march"))
	return await _live(func(): return Vision.company_pos(g.state).distance_to(g.ctx.region.site_pos(to)) <= 0.3 and g.state.encounter.pending == null, 96.0, g.ctx.region.site_pos(to))


func said(code: String) -> Array:
	return g.state.chronicle.filter(func(e): return e.code == code)


## A: the men hurt in a real battle, left, forgotten, heard of and fetched.
func _wounded() -> void:
	await begin("start")
	var s: Dictionary = g.state
	Rome._send_raid(s, g.ctx, Rome.party(s, "patrol_1"), Settlements.by_id(s, "vau"), "punish")
	var h0 := float(s.hours)
	while s.encounter.pending == null and float(s.hours) < h0 + 72.0: WorldSim.step(s, g.ctx, 1)
	check(s.encounter.pending != null, "a raid finds us at Vau")
	await _fight(["wounded_battle", "village", "fight", "start", 0, "", [20]])
	await press(say("ui.sp.fair"))
	if g.hud.window() != null: await click("Close")
	s = g.state
	var hurt: Array = s.company.warriors.filter(func(w): return not Company.is_fit(g.ctx, w) and w.archetype != "chefe").map(func(w): return w.id)
	check(hurt.size() > 0, "%d of %d came out of it wounded, and the bar says so: %s" % [hurt.size(), s.company.warriors.size(), g.hud._chips.hurt.text])
	if hurt.is_empty(): return
	var before := who(men(hurt))
	var size: int = s.company.warriors.size()
	await shot("wounded_1after")
	g._on_command("select", ["vau"])
	for i in 6: await process_frame
	check(await press(say("ui.our_men", {"n": 0})), "the place panel opens the men of the village")
	var chief_hurt := 0 if Company.fit_count(s, g.ctx) + hurt.size() == size else 1
	check(await press(say("ui.net.pick.hurt", {"n": hurt.size()})), "all the wounded chosen with one click")
	await shot("wounded_2choose")
	check(await click("Leave"), "and left to mend with another")
	s = g.state
	check(Garrison.men_at(s, "vau").size() == hurt.size() and s.company.warriors.size() == size - hurt.size() and who(men(hurt)) == before, "they stay and the company is smaller: %d (chief hurt %d)" % [s.company.warriors.size(), chief_hurt])
	await shot("wounded_3left")
	check(await travel("ribeira"), "the company goes about its war at Ribeira (%s)" % _day())
	await key(KEY_TAB)
	await press("%s %d" % [say("ui.co.tab.away"), hurt.size()])
	await shot("wounded_4away")
	await click("Close")
	await _live(func(): return not said("men_ready").is_empty() and Company.mending(g.state).all(func(w): return Company.is_fit(g.ctx, w)), 24.0 * 9.0)
	s = g.state
	check(not said("men_ready").is_empty(), "word comes that they are up (%s)" % _day())
	g.hud.refresh(0.0)
	await shot("wounded_5ready")
	var there := Garrison.men_at(s, "vau").size()
	var alert: Array = g.hud._alerts.get_children().filter(func(b): return str(b.name).begins_with("Alert_ready"))
	check(alert.size() == 1 and await click(alert[0].name) and g.hud.window() == g.hud._villages and g.hud._villages.site == "vau", "the alert opens their village")
	await shot("wounded_6village")
	check(await press(say("ui.net.march")), "and from there the company marches")
	await _live(func(): return Vision.company_pos(g.state).distance_to(g.ctx.region.site_pos("vau")) <= 0.3, 96.0, g.ctx.region.site_pos("vau"))
	s = g.state
	var n: int = s.company.warriors.size()
	if Garrison.men_at(s, "vau").size() > 0:
		await key(KEY_V)
		await press(say("ui.net.pick.all", {"n": Garrison.men_at(s, "vau").size()}))
		await click("Back")
	s = g.state
	await shot("wounded_7back")
	var now := who(s.company.warriors.filter(func(w): return hurt.has(w.id)))
	check(Company.mending(s).is_empty() and now == before.filter(func(b): return s.company.warriors.any(func(w): return w.id == b[0])) and now.size() == there, "all %d are back, the same men with the same arms and the same past (%d marched, %d now)" % [there, n, s.company.warriors.size()])


## B: a garrison chosen, posted, left, seen from afar and called back.
func _garrison() -> void:
	await begin("good")
	var s: Dictionary = g.state
	Settlements.by_id(s, "vau").volunteers = 3
	Company.add_item(s, "pele")
	g._on_command("select", ["vau"])
	for i in 6: await process_frame
	var known: Array = s.company.warriors.map(func(w): return w.id)
	check(await press(say("act.recruit")), "Vau is asked for men")
	var recruit: Array = g.state.company.warriors.filter(func(w): return not known.has(w.id)).map(func(w): return w.id)
	check(recruit.size() > 0, "and gives %d" % recruit.size())
	if recruit.is_empty(): return
	await key(KEY_TAB)
	check(await click("Man_" + str(recruit[0])), "found in the list")
	await drag("Piece_pele", "Slot_armor")
	check(Company._kind(Company.warrior(g.state, recruit[0]), "armor", g.state) == "pele", "the first of them is given a hide coat, by hand")
	await shot("garrison_0equip")
	await click("Close")
	s = g.state
	var size: int = s.company.warriors.size()
	await press(say("ui.our_men", {"n": 0}))
	var ids: Array = [recruit[0]] + s.company.warriors.filter(func(w): return w.archetype == "lanceiro" and not recruit.has(w.id)).slice(0, 3).map(func(w): return w.id)
	var before := who(men(ids))
	check(ids.size() == 4 and await choose(ids), "the recruit and three spearmen chosen by name")
	await shot("garrison_1choose")
	check(await click("Post"), "and posted")
	s = g.state
	check(Garrison.guards(s, "vau").size() == 4 and s.company.warriors.size() == size - 4, "the company is four men smaller: %s" % g.hud._chips.men.text)
	await shot("garrison_2posted")
	check(await travel("penedo"), "the company leaves without them (%s)" % _day())
	s = g.state
	check(Garrison.guards(s, "vau").size() == 4 and s.company.warriors.size() == size - 4, "they stay where they were put")
	await shot("garrison_3map")
	await key(KEY_V)
	await click("Village_vau")
	check(g.hud._villages.find_children("Post", "Button", true, false).is_empty() and g.hud._villages.find_child("Man_" + str(ids[0]), true, false).disabled, "from afar they are seen, not moved")
	await shot("garrison_4afar")
	await click("Close")
	check(await travel("vau"), "back at Vau (%s)" % _day())
	await key(KEY_V)
	await choose(ids.slice(0, 2))
	await shot("garrison_5recall")
	await click("Back")
	s = g.state
	check(Garrison.guards(s, "vau").size() == 2 and s.company.warriors.size() == size - 2, "two called back, two stay")
	await press(say("ui.net.pick.all", {"n": 2}))
	await click("Back")
	s = g.state
	check(Garrison.guards(s, "vau").is_empty() and who(s.company.warriors.filter(func(w): return ids.has(w.id))) == before, "and then the rest, as they were")


## C: Rome comes to the village while the company is elsewhere.
func _attacked() -> void:
	await begin("good")
	var s: Dictionary = g.state
	Settlements.by_id(s, "vau").trust = 90.0
	Settlements.by_id(s, "vau").posture = "comprometida"
	await key(KEY_V)
	await click("Village_vau")
	var ids: Array = s.company.warriors.filter(func(w): return w.archetype != "chefe").slice(0, 8).map(func(w): return w.id)
	await choose(ids)
	await shot("attacked_1plan")
	check(await click("Post"), "eight men posted at Vau")
	await click("Close")
	check(await travel("ribeira"), "the company is at Ribeira (%s)" % _day())
	s = g.state
	# Rome's own order for a raid, given today: it assembles, walks there and spends its hours as any other
	Rome._send_raid(s, g.ctx, Rome.party(s, "patrol_1"), Settlements.by_id(s, "vau"), "tribute")
	var food := float(Settlements.by_id(s, "vau").food)
	check(await _live(func(): return not said("garrison_attacked").is_empty(), 96.0), "a runner says Vau is attacked (%s)" % _day())
	g.hud.refresh(0.0)
	await shot("attacked_2runner")
	var done := func() -> bool: return not (said("garrison_held") + said("garrison_broken") + said("garrison_hid")).is_empty()
	check(await _live(done, 48.0), "and how it ended (%s)" % _day())
	s = g.state
	for e in s.chronicle.slice(-6): print("      ", g.strings.chronicle(g.ctx, e))
	await shot("attacked_3told")
	var alive := Garrison.guards(s, "vau").size()
	check(alive + s.company.fallen.size() == 8, "eight went in: %d stand, %d fell; stores %.0f -> %.0f" % [alive, s.company.fallen.size(), food, float(Settlements.by_id(s, "vau").food)])
	await key(KEY_J)
	await shot("attacked_4journal")
	await click("Close")
	check(await travel("vau"), "the company goes back (%s)" % _day())
	await key(KEY_V)
	await shot("attacked_5back")
	s = g.state
	var hurt := Garrison.men_at(s, "vau").filter(func(w): return not Company.is_fit(g.ctx, w))
	var fresh: Array = s.company.warriors.filter(func(w): return w.archetype != "chefe" and Company.is_fit(g.ctx, w)).slice(0, 2).map(func(w): return w.id)
	if fresh.size() == 2 and Garrison.why_not(s, g.ctx, Settlements.by_id(s, "vau")) == "":
		await choose(fresh)
		check(await click("Post"), "two fresh men reinforce them")
	check(Garrison.guards(g.state, "vau").size() == alive + 2, "%d on guard, %d of them hurt" % [Garrison.guards(g.state, "vau").size(), hurt.size()])
	await shot("attacked_6reinforced")
