extends "res://tools/capture_living_world.gd"
## R6A.1 in a real window with real clicks and keys (scripted hands, no human player), one route at a time:
##   convoy   carts seen from Vau, the panel, a place chosen, the wait, the card, the deployment; then one that never comes
##   godot --path . -s res://tools/capture_refinement.gd -- --only=convoy [--out=DIR] [--locale=pt-PT] [--size=1280x720]


## The convoy on the road with the clock running, until `until` holds.
func _run_on(until: Callable, most := 30.0) -> bool:
	g.hud.paused = false
	g.hud.speed = 4
	var t := 0.0
	while not until.call() and t < most:
		await create_timer(0.05).timeout
		t += 0.05
	return until.call()


func _convoy() -> void:
	var s: Dictionary = g.state
	for x in s.romans:
		if x.kind != "convoy": x.active = false
	for b in s.bands: b.active = false
	Settlements.by_id(s, "vau").talk_day = -1
	await shot("rf_convoy_0start")
	check(await _run_on(func(): return s.intel.known.has("convoy_1") and s.intel.known.convoy_1.loaded and s.intel.known.convoy_1.has("dir")), "carts are seen on the road, and which way they go")
	g.hud.paused = true
	for i in 6: await process_frame
	check(labels().has(say("alert.convoy", {"men": s.intel.known.convoy_1.men})), "the alert says so and offers an ambush")
	await shot("rf_convoy_1alert")
	check(await click("Alert_convoy"), "a click on it")
	check(g.hud.convoy.visible and g.hud.paused, "opens what is known of them, and time holds")
	check(clipped().is_empty(), "all of it on the screen %s" % str(clipped()))
	print("    ", " | ".join(Array(g.hud.convoy.find_children("*", "", true, false).filter(func(n): return n is Label or n is Button).map(func(n): return n.text))))
	await shot("rf_convoy_2panel")
	check(g.hud.convoy.spots.size() >= 1, "%d places to wait" % g.hud.convoy.spots.size())
	check(await click("Spot_1") and s.company.has("waylay"), "one is chosen: %s" % g.hud.doing())
	await create_timer(0.2).timeout
	await shot("rf_convoy_3going")
	check(await _run_on(func(): return s.company.stance == "ambush" or s.encounter.pending != null), "the company gets there and hides without another order")
	g.hud.paused = true
	for i in 6: await process_frame
	await shot("rf_convoy_4hidden")
	check(await _run_on(func(): return s.encounter.pending != null), "the carts walk into it")
	check(s.encounter.pending != null and s.encounter.pending.initiative == "prepared", "as a prepared ambush")
	for i in 20: await process_frame
	await shot("rf_convoy_5card")
	g._on_command("withdraw", [])
	check(not s.company.has("waylay"), "let go, the order is over")
	# a second one that turns off its road
	var c := Rome.party(s, "convoy_1")
	Rome.load_convoy(s, g.ctx, c)
	Rome.set_goal(c, {"kind": "travel"})
	s.company.pos = [5.5, 6.5]
	s.company.busy_until = 0.0
	s.company.path = []
	WorldSim.step(s, g.ctx, 3)
	g._on_command("quarry", ["convoy_1"])
	for i in 6: await process_frame
	check(await click("Spot_1"), "another ambush is laid")
	c.active = false     # it goes where nobody sees it
	check(await _run_on(func(): return not s.company.has("waylay"), 40.0) and g.hud.paused, "nobody comes: the company says so and time holds")
	for i in 6: await process_frame
	check(said("waylay_nobody").size() == 1, "and why: %s" % g.hud._toast.text)
	await shot("rf_convoy_6nobody")


## A battle of the campaign with a Roman patrol, up to the forming up.
func _battle(men: int) -> HybridMain:
	var s: Dictionary = g.state
	for x in s.romans: x.active = x.id == "patrol_1"
	for b in s.bands: b.active = false
	var p := Rome.party(s, "patrol_1")
	p.men = men
	s.company.pos = [4.5, 6.5]
	p.pos = [4.5, 7.0]
	Encounters.freeze(s, g.ctx, p, "prepared")
	for i in 6: await process_frame
	await press(say("ui.enc.fight_real"))
	await create_timer(0.8).timeout
	if g.battle.hud._start_overlay.visible: await press("Form up")
	return g.battle


## Fought by orders until `until`, as fast as the machine goes.
func _fight_until(bt: HybridMain, until: Callable, most := 60 * 240) -> void:
	bt.set_process(false)
	var t := 0
	while not until.call() and t < most:
		if t % 60 == 0 and bt.sim.aftermath.is_empty(): PlayPlaces.command(bt.sim, "fight", false)
		bt.sim.step()
		t += 1
		if t % 120 == 0: await process_frame
	bt.set_process(true)


const PlayPlaces := preload("res://tools/play_places.gd")


## Words that stand on the screen without anybody asking for them. Words on buttons are not counted: they are what can be done.
func _words_on(node: Node) -> int:
	var n := 0
	for l: Label in node.find_children("*", "Label", true, false):
		if l.is_visible_in_tree() and l.modulate.a > 0.1: n += l.text.split(" ", false).size()
	return n


func _words() -> void:
	var s: Dictionary = g.state
	s.hours += 26.0
	s.war.arrive += 0
	s.company.busy_until = 0.0
	for i in 8: await process_frame
	print("    WORDS map %d" % _words_on(g.hud))
	await shot("rf_words_1map")
	for w in [["roster", "2company"], ["stores", "3stores"]]:
		g._on_command(w[0], [])
		for i in 6: await process_frame
		print("    WORDS %s %d" % [w[1], _words_on(g.hud.window())])
		await shot("rf_words_" + w[1])
		g.hud.close_top()
	var p := Rome.party(s, "patrol_1")
	p.active = true
	p.pos = s.company.pos.duplicate()
	Encounters.freeze(s, g.ctx, p, "roman")
	for i in 6: await process_frame
	print("    WORDS card %d" % _words_on(g.hud._card))
	await shot("rf_words_4card")


func _village() -> void:
	var s: Dictionary = g.state
	var at: Vector2 = g.ctx.region.site_pos("vau")
	s.company.pos = [at.x, at.y]
	s.company.busy_until = 0.0
	g._on_command("act", ["vau", "enter"])
	await create_timer(1.0).timeout
	var v: Node = g.place
	print("    WORDS village %d" % _words_on(v.hud))
	await shot("rf_village_1in")
	if not v.has_method("ask_leave"): return     # the build before
	await key(KEY_TAB)
	await create_timer(0.3).timeout
	check(v.talking == "leave" and g.place == v, "Tab asks")
	await shot("rf_village_2ask")
	await key(KEY_ESCAPE)
	check(g.place == v and v.talking == "", "Escape stays")
	await key(KEY_TAB)
	await create_timer(0.2).timeout
	await key(KEY_ENTER)
	await create_timer(0.8).timeout
	check(g.place == null and g.hud.window() == null and s.encounter.pending == null, "Enter leaves, and nothing opened on the map")
	await shot("rf_village_3map")


func _won() -> void:
	var bt := await _battle(14)
	var sim := bt.sim
	await key(KEY_T)
	await shot("rf_won_1auto")
	await key(KEY_SPACE)
	await _fight_until(bt, func(): return sim.ended or not sim.aftermath.is_empty())
	check(not sim.aftermath.is_empty() and not sim.ended, "won, and the field is still there: %s" % sim.stats.get("reason", ""))
	bt._on_field_won(sim.stats)     # the words begin when the screen comes back to life
	await create_timer(1.6).timeout
	await shot("rf_won_2victory")
	var at := sim.hero.pos
	var dead := int(sim.stats.rom_dead)
	bt.hud.squad_clicked.emit(-1)
	await key(KEY_C)
	bt.hud.quick_order_clicked.emit("attack")
	Input.action_press("ui_right")
	await create_timer(3.0).timeout
	Input.action_release("ui_right")
	await create_timer(6.5).timeout
	await shot("rf_won_3pursuit")
	print("    %d fallen when it was won, %d after ten seconds; Viriato walked %.0f px" % [dead, int(sim.stats.rom_dead), at.distance_to(sim.hero.pos)])
	check(bt.hud._btn_end.is_visible_in_tree() and not sim.ended, "the way out is still there")
	await key(KEY_ENTER)
	await create_timer(0.5).timeout
	check(sim.ended and bt.hud._end_overlay.visible, "Enter ends it")
	await shot("rf_won_4report")
	bt.hud.quit_requested.emit()
	await create_timer(1.0).timeout
	check(g.battle == null and g.state.encounter.receipts.size() == 1, "back on the map, once")
	await shot("rf_won_5map")


func _lost() -> void:
	var bt := await _battle(40)
	var sim := bt.sim
	await key(KEY_SPACE)
	await create_timer(1.5).timeout
	for sq in sim.lus_squads: sq.selected = true
	sim.hero_squad.selected = true
	bt.set_process(false)
	for f in sim.fighters:
		if f.side == "lus" and f.id % 3 == 0: sim._damage_fighter(f, 900.0, null, Vector2.RIGHT)
		elif f.side == "lus": sim._extract_orderly(f)
	bt.set_process(true)
	await create_timer(1.4).timeout
	check(sim.ended and bt.hud._outcome.visible and not bt.hud._end_overlay.visible, "left to them: %s" % sim.stats.reason)
	await shot("rf_lost_1word")
	await create_timer(2.6).timeout
	check(bt.hud._end_overlay.visible, "the report comes by itself")
	await shot("rf_lost_2report")
