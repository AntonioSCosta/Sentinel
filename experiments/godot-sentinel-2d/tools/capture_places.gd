extends SceneTree
## R5B: the two battles for a place, played in a real window from the campaign and back: Rome sends the raid and walks it to the
## village, the company attacks the camp from its own panel, the buttons are pressed where they stand on the screen, and the
## report at the end is the campaign's. Automated: scripted orders for the bands and scripted hands for Viriato, no human player.
##   godot --path . -s res://tools/capture_places.gd -- [--only=village_won|village_left|fort_won|fort_left|allies_won|saved_won|dead_left|natural] [--out=DIR] [--locale=pt-PT]

const Play := preload("res://tools/play_places.gd")
const Hands := preload("res://tools/measure_viriato.gd")
## name, place, plan of the bands, company, Romans in the fort, side, pictures at these seconds
const RUNS := [["village_won", "village", "fight", "good", 0, "", [12, 40]], ["village_left", "village", "evacuate_go", "start", 0, "", [10, 22]],
	["fort_won", "fort", "storm", "good", 18, "south", [6, 30, 60]], ["fort_left", "fort", "burn", "start", 30, "east", [8, 30, 60]],
	# R5C: sworn people and Penedo's warband beside us; Viriato struck down by the script at ten seconds, on a field his men win and on one they leave
	["allies_won", "village", "fight", "good", 0, "", [4, 14, 30]], ["saved_won", "village", "fight", "good", 0, "", [11, 24]], ["dead_left", "village", "fall_back", "start", 0, "", [11, 16]]]

var g: Node
var out := ""
var failed := 0


func _initialize() -> void:
	_run()


func check(ok: bool, what: String) -> void:
	if not ok: failed += 1
	print("  [PASS] " if ok else "  [FAIL] ", what)


func shot(name: String) -> void:
	for i in 14: await process_frame
	if out != "": root.get_texture().get_image().save_png(out.path_join(name + ".png"))


func press(text: String, from: Node = null) -> bool:
	for b in (from if from != null else root).find_children("*", "Button", true, false):
		if not b.is_visible_in_tree() or b.disabled or b.text != text: continue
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
		return true
	return false


func _run() -> void:
	var only := ""
	var locale := "en"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = a.get_slice("=", 1)
		if a.begins_with("--out="): out = a.get_slice("=", 1)
		if a.begins_with("--locale="): locale = a.get_slice("=", 1)
	root.size = Vector2i(1600, 900)
	for q in RUNS:
		if only not in ["", q[0]]: continue
		print("\n", q[0])
		g = load("res://scenes/micro.tscn").instantiate()
		g.save_path = "user://places.save"
		g.autosave_path = "user://places_auto.save"
		root.add_child(g)
		for i in 10: await process_frame
		root.size = Vector2i(1600, 900)
		g.strings.set_locale(locale)
		g._start(Play.campaign(g.ctx, 147, q[3]))
		for i in 10: await process_frame
		await press(g.strings.t("war.intro.go"))
		await _one(q)
		g.queue_free()
		for i in 4: await process_frame
	if only == "natural":
		print("\nnatural")
		g = load("res://scenes/micro.tscn").instantiate()
		g.save_path = "user://places.save"
		g.autosave_path = "user://places_auto.save"
		root.add_child(g)
		for i in 10: await process_frame
		root.size = Vector2i(1600, 900)
		g.strings.set_locale(locale)
		await _natural()
	print("\nCAPTURE_PLACES: %d failures" % failed)
	quit(1 if failed > 0 else 0)


func _one(q: Array) -> void:
	var s: Dictionary = g.state
	var ctx: SimContext = g.ctx
	if q[1] == "village":
		var home := Settlements.by_id(s, "vau")
		home.volunteers = 3
		var at := ctx.region.site_pos(home.id)
		s.company.pos = [at.x, at.y]
		if q[0] in ["allies_won", "saved_won"]:
			s.war.pacts["vau"] = 1
			s.war.pacts["penedo"] = 1
			s.war.band = {"men": int(ctx.rules.war.band_men), "pos": [at.x, at.y], "path": [], "task": "with", "target": "", "until": 1e9}
		Rome._send_raid(s, ctx, Rome.party(s, "patrol_1"), home, "punish")
		var h0 := float(s.hours)
		while s.encounter.pending == null and float(s.hours) < h0 + 72.0:
			WorldSim.step(s, ctx, 1)
		check(s.encounter.pending != null and s.encounter.pending.battlefield.id == "village", "Rome's raid walked to the village and found us there (%.0f h)" % (float(s.hours) - h0))
	else:
		var f: Dictionary = Rome.fort(s, "fort_alta")
		f.garrison = q[4]
		var at: Vector2 = ctx.region.site_pos(f.id) + (Vector2(0.0, 0.6) if q[5] == "south" else Vector2(0.6, 0.0))
		s.company.pos = [at.x, at.y]
		WorldSim.step(s, ctx, 1)     # they see the camp
		WorldSim._scouted(s, ctx, f)     # and have watched it long enough
		g.selected = f.id
		g._on_map_clicked(ctx.region.site_pos(f.id), MOUSE_BUTTON_LEFT)
		await shot(q[0] + "_0map")
		check(await press(g.strings.t("act.assault")), "the camp's panel offers the attack")
	for i in 6: await process_frame
	if s.encounter.pending == null:
		check(false, "an encounter is waiting")
		return
	var before: Dictionary = s.duplicate(true)
	await _fight(q)
	check(s.encounter.pending == null and s.encounter.receipts.values()[-1].outcome == ("vitoria" if q[0].ends_with("won") else "retirada"), "the battle ended as planned and the campaign applied it: %s" % s.encounter.receipts.values()[-1].outcome)
	_what_changed(before)
	if q[0] == "dead_left": check(s.over == "defeat" and s.war.ending.id == "fell", "Viriato is dead and the campaign is over")
	elif q[0] == "saved_won": check(s.over == null and Company.grave(ctx, s.company.warriors.filter(func(w): return w.archetype == "chefe")[0]), "Viriato was found alive and the campaign goes on")
	if g.hud.window() != null: g.hud.close_window()
	await shot(q[0] + "_7map")


## From the card to the report: [name, _, plan, _, _, _, pictures at these seconds].
func _fight(q: Array) -> void:
	await shot(q[0] + "_1card")
	await press(g.strings.t("ui.enc.fight_real"))
	await create_timer(0.8).timeout
	var b: HybridMain = g.battle
	await shot(q[0] + "_2briefing")
	if not await press("Form up"): await press("To battle")     # Godot translates a button when it draws it: its text stays English
	b.hud.close_help()
	await shot(q[0] + "_3before")
	if b._paused: b._toggle_pause()
	var sim := b.sim
	var hands := Hands.new()
	var t := 0
	b.set_process(false)
	while not sim.ended and t < 60 * 430:
		if t % 30 == 0:
			if q[2] == "evacuate_go":     # send them off, cover them for a while, then go
				if t == 0: b._on_quick_order("people")
				if sim.sim_time > 26.0: Play.command(sim, "leave", false)
			elif q[2] == "fall_back":
				if sim.sim_time < 14.0: Play.command(sim, "fight", false)
				else: Play.command(sim, "leave", false)
			elif q[0] == "fort_left" and sim.sim_time > 40.0: Play.command(sim, "leave", false)     # the bands may beat this garrison: leaving is what is shown
			else: Play.command(sim, q[2], false)
			if t == 600 and q[0] in ["saved_won", "dead_left"]: sim._damage_fighter(sim.hero, 9999.0, null, Vector2.DOWN)
		if sim.hero.alive and not sim.hero.extracted: _viriato(sim, hands, t, q[2])
		sim.step()
		t += 1
		if t % 8 == 0:
			b.battle_renderer.step_visuals(8.0 / 60.0)
			b.hud.sync(sim)
			b.cam.goal_pos = b.cam._clamp_pos(sim.hero.pos, b.cam.goal_zoom)
			b.cam.step(8.0 / 60.0, Vector2.ZERO, false)
			await process_frame
		for i in q[6].size():
			if t == 60 * int(q[6][i]): await shot("%s_4fight%d" % [q[0], i + 1])
	b.set_process(true)
	hands.free()
	for f in sim.fighters:
		if f.side == "lus" and f.alive and not f.extracted and sim.stats.verdict == "WITHDRAWAL":
			print("  still inside: %s %d at %s, %s, order %s, nearest way out %d px" % [f.role, f.id, f.pos.round(), "running away" if f.panicking else "in hand", f.group.order, roundi(f.pos.distance_to(sim._nearest_exit_for(f.pos)))])
	print("  %s: %s after %d s; Viriato killed %d of %d; ours dead %d; %s" % [q[0], sim.stats.verdict, roundi(sim.sim_time), sim.hero.kills, sim.stats.rom_dead, sim.stats.get("lus_dead", 0), sim.stats.get("village", sim.stats.get("fort", {}))])
	await create_timer(1.0).timeout
	await shot(q[0] + "_5end")
	b.hud.quit_requested.emit()
	await create_timer(1.0).timeout
	await shot(q[0] + "_6report")


func _what_changed(before: Dictionary) -> void:
	var s: Dictionary = g.state
	var site: Dictionary = before.encounter.pending.site
	if site.has("fort"):
		var was := Rome.fort(before, "fort_alta")
		var now := Rome.fort(s, "fort_alta")
		print("  garrison %d -> %d, stores %.0f -> %.0f, ours %.0f -> %.0f" % [was.garrison, now.garrison, was.food, now.food, before.company.food, s.company.food])
	elif site.has("village"):
		var was := Settlements.by_id(before, site.settlement_id)
		var now := Settlements.by_id(s, site.settlement_id)
		print("  %s: families %d -> %d, food %.0f -> %.0f, trust %.0f -> %.0f, fear %.0f -> %.0f, %s -> %s" % [site.settlement_id, was.families, now.families, was.food, now.food, was.trust, now.trust, was.fear, now.fear, was.situation, now.situation])


## Lets the campaign's own clock run ("Wait for news", or marching) until `until` says so; meetings on the way are declined.
## `to`: where the company is walking; the order is given again when something stopped it, as a player would.
func _live(until: Callable, hours: float, to := Vector2.INF) -> bool:
	var h0 := float(g.state.hours)
	Engine.time_scale = 5.0     # the same clock, watched faster
	while float(g.state.hours) < h0 + hours and g.state.over == null and not until.call():
		if g.state.encounter.pending != null:
			print("  day %.1f: %s turned down" % [float(g.state.hours) / 24.0 - 167.0, g.state.encounter.pending.encounter_type])
			if not await press(g.strings.t("ui.enc.withdraw")): Encounters.withdraw(g.state, g.ctx)
		elif g.hud.window() != null: g.hud.close_window()
		elif to != Vector2.INF and g.state.company.path.is_empty() and Vision.company_pos(g.state).distance_to(to) > 0.2: g._on_map_clicked(to, MOUSE_BUTTON_LEFT)
		elif g.hud.paused and not await press(g.strings.t("ui.advance")): g.hud.paused = false
		await process_frame
	Engine.time_scale = 1.0
	return until.call()


func _day() -> String:
	return "day %.1f" % (float(g.state.hours) / 24.0 - 167.0)


## A campaign as anybody would start it, nothing set up: the raid is Rome's, the walk is the map's, the camp is attacked with
## whoever is left. Saved and read back between the two.
func _natural() -> void:
	g._start(WorldGen.new_campaign(147, g.ctx))
	for i in 10: await process_frame
	await press(g.strings.t("war.intro.go"))
	var ctx: SimContext = g.ctx
	var raid := func() -> Array: return g.state.settlements.filter(func(v): return v.raid != null and v.raid.kind in ["punish", "tribute", "requisition"])
	check(await _live(func(): return not raid.call().is_empty(), 24.0 * 12.0), "Rome sends a raid by itself (%s)" % _day())
	if raid.call().is_empty(): return
	var home: String = raid.call()[0].id
	print("  %s: %s against %s" % [_day(), raid.call()[0].raid.kind, home])
	await shot("natural_0threat")
	var met := func() -> bool: return g.state.encounter.pending != null and g.state.encounter.pending.site.get("village") is Dictionary
	check(await _live(met, 60.0, ctx.region.site_pos(home)), "the company walks there and meets it among the houses (%s)" % _day())
	if not met.call(): return
	var before: Dictionary = g.state.duplicate(true)
	await _fight(["natural_village", "", "workers", "", 0, "", [20]])
	print("  outcome: ", g.state.encounter.receipts.values()[-1].outcome, ", company ", g.state.company.warriors.size())
	_what_changed(before)
	await press(g.strings.t("ui.sp.fair"))
	g.hud.close_window()
	g._on_command("save", [])
	var saved := SaveGame.serialize(SaveGame.normalize(g.state))
	g._on_command("load", [])
	check(SaveGame.serialize(SaveGame.normalize(g.state)) == saved, "saved and read back the same")
	for i in 10: await process_frame
	await press(g.strings.t("war.intro.go"))
	await shot("natural_1after")
	# a night's rest, then round to the camp's east gate while the men it sent out are missing from it: watch it, and go in
	var had := [g.state.company.warriors.size(), float(g.state.company.food)]
	for want in ["act.recruit", "act.trade", "act.trade", "act.provisions", "act.treat", "act.rest"]:     # what the village will do for them
		g.selected = home
		for i in 4: await process_frame
		await press(g.strings.t(want))
	print("  %s: warriors %d -> %d, food %.0f -> %.0f, silver left %d" % [_day(), had[0], g.state.company.warriors.size(), had[1], g.state.company.food, g.state.company.silver])
	var since := float(g.state.hours)
	await _live(func(): return float(g.state.hours) >= since + 10.0, 24.0)
	print("  %s: %d fit of %d, food %.0f" % [_day(), Company.fit_count(g.state, ctx), g.state.company.warriors.size(), g.state.company.food])
	var camp := ctx.region.site_pos("fort_alta")
	var there := func() -> bool: return Vision.company_pos(g.state).distance_to(camp) <= 1.05 and g.state.encounter.pending == null
	var watched := func() -> bool: return g.state.intel.get("forts", {}).get("fort_alta", {"how": "rumour"}).get("how", "") != "rumour"
	for go in 5:      # its patrols find a company that lies too long by the walls: then it draws off, and comes back
		check(await _live(there, 96.0, camp + Vector2(1.0, 0.0)), "the company walks to the camp (%s)" % _day())
		if watched.call(): break
		g.selected = "fort_alta"
		for i in 4: await process_frame
		await press(g.strings.t("act.scout"))
		await _live(func(): return watched.call() or not there.call(), 12.0)
	print("  %s: watched %s, %s" % [_day(), watched.call(), str(g.state.intel.get("forts", {}).get("fort_alta", {}))])
	if not there.call(): await _live(there, 96.0, camp + Vector2(1.0, 0.0))
	g.hud.paused = true
	g.selected = "fort_alta"
	for i in 4: await process_frame
	await shot("natural_2camp")
	check(await press(g.strings.t("act.assault")), "and attacks it from its own panel (%s)" % _day())
	if g.state.encounter.pending == null: return
	before = g.state.duplicate(true)
	await _fight(["natural_fort", "", "burn", "", 0, "", [20]])
	print("  outcome: ", g.state.encounter.receipts.values()[-1].outcome, ", company ", g.state.company.warriors.size())
	_what_changed(before)
	if g.hud.window() != null: g.hud.close_window()
	var h := float(g.state.hours)
	await _live(func(): return float(g.state.hours) > h + 24.0, 30.0)
	print("  since then: ", g.state.chronicle.filter(func(e): return float(e.h) >= h).map(func(e): return [e.code, e.get("data", e.get("args", {}))]))
	print("  gone: dead %d, deserted %d, being nursed %d, food %.0f" % [g.state.company.fallen.size(), g.state.company.get("deserted", []).size(), Company.mending(g.state).size(), g.state.company.food])
	check(g.state.over == null or g.state.war.ending != null, "and the campaign goes on (%s, %d warriors)" % [_day(), g.state.company.warriors.size()])
	await shot("natural_3later")


func _viriato(sim: HybridSim, hands: Object, t: int, plan: String) -> void:
	if plan == "evacuate_go" and sim.sim_time > 26.0 or plan == "burn" and (sim.place.progress >= 1.0 or sim.sim_time > 40.0):
		var way: PackedVector2Array = sim.nav.find_path(sim.hero.pos, sim._nearest_exit_for(sim.hero.pos))
		sim.input_move = Vector2.ZERO
		for wp in way:
			if sim.hero.pos.distance_to(wp) > 10.0:
				sim.input_move = sim.hero.pos.direction_to(wp)
				break
		sim.input_sprint = sim.hero.stamina > 30.0
		if sim._inside_any_exit(sim.hero.pos): sim.queue_hero_interact()
		return
	hands._hands(sim, "captain", t)
