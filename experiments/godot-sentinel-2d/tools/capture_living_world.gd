extends "res://tools/capture_campaign.gd"
## R6A in a real window with real clicks and keys (scripted hands, no human player), one route at a time:
##   hunt     the hunting ground found, the window, a hunt that brings meat, one that ends badly, the ground emptied
##   bandits  a band met on the road, the card, a fight on generated ground, the report, the band gone from the map
##   talk     the same card settled without a fight, travellers spoken to
##   gored    a boar that turned on the hunters
##   campaign four days of an ordinary campaign, nobody put anywhere: hunting, drill, marching, an ambush on the road, the hills
##   save     wildlife, hunters out and a band written to disk and read back
##   godot --path . -s res://tools/capture_living_world.gd -- --only=hunt [--out=DIR] [--locale=pt-PT] [--size=1280x720]


func _run() -> void:
	var locale := "en"
	var only := "hunt"
	var size := Vector2i(1600, 900)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.get_slice("=", 1)
		if a.begins_with("--only="): only = a.get_slice("=", 1)
		if a.begins_with("--locale="): locale = a.get_slice("=", 1)
		if a.begins_with("--size="): size = Vector2i(int(a.get_slice("=", 1).get_slice("x", 0)), int(a.get_slice("x", 1)))
	root.size = size
	g = load("res://scenes/micro.tscn").instantiate()
	g.save_path = "user://living_ui_%s.save" % only
	g.autosave_path = "user://living_ui_%s_auto.save" % only
	root.add_child(g)
	for i in 10: await process_frame
	root.size = size
	g.strings.set_locale(locale)
	await begin("start")
	await call("_" + only)
	print("\nCAPTURE_LIVING_WORLD %s: %d failures" % [only, failed])
	quit(1 if failed > 0 else 0)


## Romans and bandits kept out of the way of what is being shown.
func _quiet() -> void:
	for x in g.state.romans: x.active = false
	for b in g.state.bands: b.active = false


func _fits(name: String) -> void:
	var w: Pane = g.hud.window()
	check(w != null and Rect2(Vector2.ZERO, Vector2(1600, 900)).encloses(w.get_global_rect()), "%s fits the screen (%s)" % [name, str(w.get_global_rect()) if w != null else "not open"])


func _hunt() -> void:
	_quiet()
	var s: Dictionary = g.state
	await shot("lw_hunt_1map")
	await key(KEY_G)
	check(g.hud.window() is HuntPanel, "G opens the hunt")
	_fits("the hunt")
	await shot("lw_hunt_2window")
	await click("Close")
	# the woods between Penedo and the road, a morning's march away
	check(Commands.move_to(s, g.ctx, Vector2(4.5, 1.5)).ok, "the company marches to the woods")
	check(await _live(func(): return s.company.path.is_empty(), 25.0), "and gets there")
	while Clock.is_night(g.ctx, float(s.hours)) or Clock.hour_of(s.hours) > 12: WorldSim.step(s, g.ctx, 1)
	await shot("lw_hunt_3woods")
	await key(KEY_G)
	await click("Game_boar" if s.intel.game[Hunting.key(Hunting.ground_of(g.ctx, Vision.company_pos(s)))].boar != "none" else "Game_deer")
	await shot("lw_hunt_4boar")
	await click("Game_deer")
	await shot("lw_hunt_5deer")
	var food := float(s.company.food)
	check(await click("GoHunt") and Hunting.away(s).size() == 4, "four men are sent out")
	await create_timer(0.5).timeout
	await key(KEY_G)
	await shot("lw_hunt_6out")
	await click("Close")
	var seen := {}
	for n in 14:     # hunt after hunt on the same ground until it is empty
		if not Hunting.away(s).is_empty():
			while not Hunting.away(s).is_empty(): await create_timer(0.1).timeout if n == 0 and not g.hud.paused else _tick(s)
		var l: Dictionary = s.company.get("hunted_last", {})
		if l.is_empty(): break
		var is_bad: bool = not l.hurt.is_empty()
		print("    hunt %d: %s, %d of %d %s, %.1f rations, hurt %d" % [n + 1, l.outcome, l.killed, l.found, l.kind, l.food, l.hurt.size()])
		for what in ["good", "partial", "escaped", "none", "hurt"]:
			if not seen.has(what) and (l.outcome == what and not is_bad or what == "hurt" and is_bad):
				seen[what] = true
				g._living(-2.0)
				await shot("lw_hunt_7%s" % what)
		if s.company.food < 6.0: s.company.food = 8.0
		while Clock.is_night(g.ctx, float(s.hours)) or Clock.hour_of(s.hours) > 15: _tick(s)
		var here := Hunting.ground_of(g.ctx, Vision.company_pos(s))
		var next := ""
		for k in ["boar", "deer"]:
			if next == "" and Hunting.level(s, g.ctx, here, k) != "none": next = k
		if next == "" or s.encounter.pending != null: break
		var men: Array = Hunting.hunters(s, g.ctx, next).slice(0, 5).map(func(w): return w.id)
		if not Commands.hunt(s, g.ctx, next, men).ok: break
	check(seen.has("good") or seen.has("partial"), "some hunts brought meat")
	check(seen.has("escaped") or seen.has("none") or seen.has("hurt"), "and some did not go well")
	await key(KEY_G)
	await shot("lw_hunt_8empty")
	_fits("the emptied ground")
	await click("Close")


func _tick(s: Dictionary) -> void:
	WorldSim.step(s, g.ctx, 1)


## A band of `men` on its way to the company, met by the simulation itself.
func _meet(men: int, robbed := []) -> Dictionary:
	_quiet()
	var s: Dictionary = g.state
	s.company.pos = [3.5, 5.5]
	s.company.path = []
	var b: Dictionary = s.bands[0]
	b.active = true
	while b.arms.size() < men: b.arms.append(["lanca", "falcata", "funda"][b.arms.size() % 3])
	b.men = men
	b.robbed = robbed
	b.pos = [5.5, 6.5]
	b.goal = {"kind": "lair", "until": float(s.hours) + 90.0}
	b.path = []
	while Clock.is_night(g.ctx, float(s.hours)) or Clock.hour_of(s.hours) < 9: _tick(s)
	b.pos = [5.5, 6.5]
	b.goal = {"kind": "lair", "until": float(s.hours) + 90.0}
	b.path = []
	s.company.pos = [3.5, 5.5]
	Vision.update_intel(s, g.ctx)
	return b


func _bandits() -> void:
	var s: Dictionary = g.state
	var b := _meet(17, ["vau"])
	s.company.food = 12.0
	await shot("lw_band_1sight")
	check(s.intel.known.get(b.id, {}).get("kind", "") == "bandit", "the band is seen on the map: %d men" % int(b.men))
	check(Commands.follow(s, g.ctx, b.id).ok, "the company goes after it")
	var guard := 0
	while s.encounter.pending == null and guard < 160:     # they run, and are run down
		if s.company.target == null: Commands.follow(s, g.ctx, b.id)
		_tick(s)
		guard += 1
	print("  caught after %.1f h" % (guard * 0.25))
	check(s.encounter.pending != null and s.encounter.pending.sides[1].source.kind == "bandit", "contact")
	if s.encounter.pending == null: return
	await create_timer(0.4).timeout
	await shot("lw_band_2card")
	var arms: Array = b.arms.duplicate()
	var stores := float(b.food)
	var food := float(s.company.food)
	var ours: Array = s.company.items.map(func(it): return it.id)
	await press(say("ui.enc.fight_real"))
	await create_timer(0.8).timeout
	await shot("lw_band_3briefing")
	if not await press("Form up"): await press("To battle")
	var bt: HybridMain = g.battle
	var sim := bt.sim
	check(sim.wild and sim.rom_squads.all(func(q): return q.role in ["espadeiro", "lanceiro", "fundeiro"]), "bandits, in no Roman's clothes")
	await shot("lw_band_4deploy")
	if sim.deployment != null: await key(KEY_SPACE)
	await _play(bt, "lw_band_5fight")
	await create_timer(0.8).timeout
	await shot("lw_band_6end")
	bt.hud.quit_requested.emit()
	await create_timer(1.0).timeout
	await shot("lw_band_7report")
	var got: Array = s.company.items.filter(func(it): return not ours.has(it.id)).map(func(it): return it.kind)
	check(got.all(func(k): return arms.has(k)), "nothing was taken that they did not have: %s" % str(got))
	check(float(s.company.food) <= food + stores, "nor more food than they carried: %.0f of %.0f" % [float(s.company.food) - food, stores])
	await click("Close")
	for i in 200: _tick(s)
	check(s.encounter.receipts.size() == 1, "the beaten band is not met twice")
	await shot("lw_band_8after")


func _talk() -> void:
	var s: Dictionary = g.state
	var b := _meet(12, ["ribeira"])
	s.company.fame = 20.0
	s.company.food = 14.0
	Commands.follow(s, g.ctx, b.id)
	var guard := 0
	while s.encounter.pending == null and guard < 160:     # they run, and are run down
		if s.company.target == null: Commands.follow(s, g.ctx, b.id)
		_tick(s)
		guard += 1
	print("  caught after %.1f h" % (guard * 0.25))
	await create_timer(0.4).timeout
	await shot("lw_talk_1card")
	var food := float(s.company.food)
	check(await click("Band_pay"), "they are offered food")
	check(s.encounter.pending == null and float(s.company.food) < food and float(b.truce) > float(s.hours), "%.0f rations buy %d days" % [food - float(s.company.food), int((float(b.truce) - float(s.hours)) / 24.0)])
	await create_timer(0.3).timeout
	await shot("lw_talk_2paid")
	# travellers from Vau on the road to Penedo
	b.active = false
	Outlaws._set_out(s, g.ctx, 900)
	var p: Dictionary = s.bands[-1]
	p.pos = [s.company.pos[0] + 2.0, s.company.pos[1]]
	p.path = [[s.company.pos[0] - 6.0, s.company.pos[1]]]
	s.romans[0].active = true
	s.romans[0].pos = [s.company.pos[0] + 5.5, s.company.pos[1]]
	Vision.update_intel(s, g.ctx)
	await shot("lw_talk_3travellers")
	Commands.follow(s, g.ctx, p.id)
	check(await _live(func(): return g.hud.window() is MeetPanel, 10.0), "walked up to, they are spoken to")
	await shot("lw_talk_4window")
	_fits("the travellers' window")
	check(await click("Meet_give"), "bread is given")
	await create_timer(0.3).timeout
	await shot("lw_talk_5told")
	check(bool(p.met) and bool(p.helped), "once: they are on their way")


func _save() -> void:
	_quiet()
	var s: Dictionary = g.state
	s.company.pos = [4.5, 1.5]
	while Clock.hour_of(s.hours) != 9: _tick(s)
	Hunting._take(s, g.ctx, Hunting.ground_of(g.ctx, Vision.company_pos(s)), "deer", 1.5)
	check(Commands.hunt(s, g.ctx, "deer", Hunting.hunters(s, g.ctx, "deer").slice(0, 3).map(func(w): return w.id)).ok, "three men out")
	s.bands[0].active = true
	_tick(s)
	await shot("lw_save_1before")
	await key(KEY_F5)
	var was: Dictionary = s.duplicate(true)
	for i in 60: _tick(s)
	check(Hunting.away(s).is_empty(), "the hunters came back in the time that is about to be undone")
	await key(KEY_F9)
	await create_timer(0.4).timeout
	s = g.state
	check(SaveGame._near(SaveGame.normalize(was), SaveGame.normalize(s)), "the same animals, hunters and bandits are read back")
	await shot("lw_save_2after")


## The battle, by scripted hands: every idle band attacks, and somebody plays Viriato.
func _play(bt: HybridMain, name := "") -> void:
	var sim := bt.sim
	var hands := Hands.new()
	bt.set_process(false)
	var t := 0
	var met := -1
	while not sim.ended and t < 60 * 240:
		if t % 90 == 0:
			var idle: Array = sim.lus_squads.filter(func(q): return q.order in ["defend", "follow"] and q.alive_count() > 0 and not sim.in_melee(q))
			if not idle.is_empty(): sim.cmd_attack_nearest(idle)
		if sim.hero.alive and not sim.hero.extracted: hands._hands(sim, "captain", t)
		sim.step()
		t += 1
		if t % 10 == 0:
			bt.battle_renderer.step_visuals(10.0 / 60.0)
			bt.hud.sync(sim)
			bt.cam.goal_pos = bt.cam._clamp_pos(sim.hero.pos, bt.cam.goal_zoom)
			bt.cam.step(10.0 / 60.0, Vector2.ZERO, false)
			await process_frame
		if met < 0 and sim.rom_squads.any(func(q): return sim.in_melee(q)): met = t
		if name != "" and met >= 0 and t == met + 120: await shot(name)
	bt.set_process(true)
	hands.free()
	print("  %s after %d s, ours dead %d, theirs %d" % [sim.stats.verdict, int(sim.sim_time), sim.stats.get("lus_dead", 0), sim.stats.rom_dead])


func _gored() -> void:
	_quiet()
	var s: Dictionary = g.state
	s.company.pos = [4.5, 1.5]
	while Clock.hour_of(s.hours) != 9: _tick(s)
	Vision.update_intel(s, g.ctx)
	for seed in 60:     # the dice of one of them end badly
		var t := s.duplicate(true)
		t.rng = SimRng.holder(seed * 911).rng
		Commands.hunt(t, g.ctx, "boar", Hunting.hunters(t, g.ctx, "boar").slice(0, 4).map(func(w): return w.id))
		for i in 20: WorldSim.step(t, g.ctx, 1)
		if not t.company.hunted_last.hurt.is_empty():
			s.rng = SimRng.holder(seed * 911).rng
			break
	await key(KEY_G)
	await click("Game_boar")
	await shot("lw_gored_1window")
	await click("GoHunt")
	while not Hunting.away(s).is_empty(): await create_timer(0.05).timeout
	await shot("lw_gored_2back")
	check(not s.company.hunted_last.hurt.is_empty(), "somebody comes back hurt: %s" % str(s.company.hunted_last.hurt))
	await key(KEY_TAB)
	var h: Dictionary = s.company.hunted_last.hurt[0]
	await shot("lw_gored_3company")
	check(float(Company.warrior(s, h.id).health) < 80.0, "%s has health %d" % [h.name, int(Company.warrior(s, h.id).health)])


## Time passes until `what`, or `hours` go by. A card in the way ends it.
func _pass(hours: float, what: Callable) -> bool:
	var s: Dictionary = g.state
	var h := float(s.hours) + hours
	while float(s.hours) < h and s.encounter.pending == null and not what.call():
		var was: float = s.company.get("hunted_last", {}).get("h", -1.0)
		_tick(s)
		g._living(was)
		if int(s.ticks) % 8 == 0: await process_frame
	g.hud.refresh(0.0)
	return what.call()


func _campaign() -> void:
	var s: Dictionary = g.state
	var did := {}
	# the first hours: hungry, and the alert opens the hunt
	var a: Array = CampaignAlerts.now(s, g.ctx).filter(func(x): return x.key == "game")
	check(a.size() == 1 and await press(CampaignAlerts.say(a[0], g.strings, g.ctx)), "within a minute of a new campaign an alert offers the hunt")
	await shot("lw_camp_1hunt")
	check(await click("GoHunt"), "sent after hares")
	g.hud.paused = true
	await _pass(6.0, func(): return Hunting.away(s).is_empty())
	did["hunts"] = 1
	await shot("lw_camp_2back")
	# a drill
	await key(KEY_TAB)
	await press(say("ui.co.drill.cost", {"hours": g.ctx.rules.training.hours, "food": g.ctx.rules.training.food}))
	await shot("lw_camp_3drill")
	did["drill"] = float(s.company.get("drill_until", 0.0)) > float(s.hours)
	if g.hud.window() != null: await click("Close")
	await _pass(6.0, func(): return float(s.company.busy_until) <= float(s.hours))
	# south, to the road, and an ambush on whoever comes; the hills go on by themselves
	Commands.move_to(s, g.ctx, Vector2(5.5, 6.5))
	await _pass(12.0, func(): return s.company.path.is_empty())
	var fights := 0
	for day in 16:
		if s.over != null: break
		if s.encounter.pending != null:
			var req: Dictionary = s.encounter.pending
			var wild := Outlaws.is_band(req.sides[1].source)
			await create_timer(0.2).timeout
			await shot("lw_camp_4card%d" % fights)
			if fights < 2 and int(req.sides[1].at_start) <= int(req.sides[0].at_start) and await press(say("ui.enc.fight_real")):
				for n in 100:
					if g.battle != null: break
					await create_timer(0.1).timeout
				check(g.battle != null, "the battle opens")
				if g.battle == null: break
				await create_timer(0.8).timeout
				if not await press("Form up"): await press("To battle")
				if g.battle.sim.deployment != null: await key(KEY_SPACE)
				await _play(g.battle, "lw_camp_5fight%d" % fights)
				await create_timer(0.8).timeout
				g.battle.hud.quit_requested.emit()
				await create_timer(1.0).timeout
				await shot("lw_camp_6report%d" % fights)
				did["fought " + ("bandits" if wild else "Rome")] = true
				fights += 1
			else:
				await press(say("ui.enc.withdraw"))
			g.hud.paused = true
			if g.hud.window() != null: await click("Close")
		var here := Hunting.ground_of(g.ctx, Vision.company_pos(s))
		for k in ["deer", "boar"]:     # short of food: a hunt before lying in wait again
			var men: Array = Hunting.hunters(s, g.ctx, k).slice(0, 4).map(func(w): return w.id)
			if float(s.company.food) < 24.0 and s.encounter.pending == null and Hunting.level(s, g.ctx, here, k) != "none" and Commands.hunt(s, g.ctx, k, men).ok:
				await _pass(7.0, func(): return Hunting.away(s).is_empty())
				did.hunts += 1
		if s.encounter.pending == null and s.company.stance != "ambush": await key(KEY_A)
		await _pass(24.0, func(): return Clock.hour_of(s.hours) == 8)
		if Clock.hour_of(s.hours) == 8: await _pass(1.0, func(): return false)
	await key(KEY_J)
	await shot("lw_camp_7journal")
	await click("Close")
	await shot("lw_camp_8map")
	print("  day %d: %s" % [Clock.day_of(s.hours) - 167, str(did)])
	print("  chronicle: %s" % str(s.chronicle.map(func(e): return e.code).filter(func(c): return str(c).begins_with("hunt") or str(c).begins_with("band") or str(c).begins_with("trav") or c == "convoy_robbed_by")))
	check(int(did.hunts) >= 2 and fights >= 1, "hunting, the company and the war in one campaign")
