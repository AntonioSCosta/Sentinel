extends SceneTree
## R6A.1: what follows a won battle, in every kind of battle the campaign has. The real scene and the real requests; the enemy
## is broken by hand so that the test is about what comes after.
##   godot --headless --path . -s res://tools/test_aftermath.gd -- [--part=kinds|rules|campaign|screen]

const Play := preload("res://tools/play_places.gd")
const Perf := preload("res://tools/perf_battle.gd")

var failures := 0
var checks := 0
var ctx: SimContext
var results: Array = []


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok: failures += 1
	print("  [%s] %s" % ["PASS" if ok else "FAIL", what])


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var part := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="): part = a.get_slice("=", 1)
	ctx = SimContext.micro_valley()
	if part in ["", "kinds"]: await _kinds()
	if part in ["", "rules"]: await _rules()
	if part in ["", "campaign"]: await _campaign()
	if part in ["", "screen"]: await _screen()
	print("\nAFTERMATH: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


## The scene of a campaign battle, begun, with nothing stepping but us.
func scene(req: Dictionary, rules: Dictionary, approach := "") -> HybridMain:
	results = []
	var m := HybridMain.new()
	m.campaign_request = req.duplicate(true)
	m.campaign_rules = rules
	m.campaign_approach = approach
	m.dev = false
	m.encounter_finished.connect(func(r): results.append(r))
	root.add_child(m)
	m.set_process(false)
	await process_frame
	if m.hud._start_overlay.visible: m.hud.mode_chosen.emit(HybridSim.ControlMode.MODE_B_HYBRID)
	if m.sim.deployment != null: m._begin_battle()
	if m._paused: m._toggle_pause()
	return m


func patrol(men := 24, seed_ := 147) -> Dictionary:
	var req: Dictionary = Perf.request(ctx, men, seed_)
	Perf.place(req, "woodland", "road")
	return req


func convoy() -> Dictionary:
	var s := Play.campaign(ctx, 147)
	var p := Rome.party(s, "convoy_1")
	Rome.set_goal(p, {"kind": "travel"})
	p.pos = [6.5, 7.5]
	s.company.pos = [6.5, 6.5]
	return Encounters.freeze(s, ctx, p, "prepared")


func bandits() -> Dictionary:
	var s := Play.campaign(ctx, 147)
	var b: Dictionary = s.bands.filter(func(x): return Outlaws.is_band(x) and x.active)[0]
	s.company.pos = b.pos.duplicate()
	return Encounters.freeze(s, ctx, b, "player")


## The praetor's camp of the great map, by night: [request, its rules].
func camp() -> Array:
	var wide := SimContext.load_from()
	var s := WorldGen.new_campaign(147, wide)
	var general: Dictionary = s.romans.filter(func(p): return p.kind == "praetor")[0]
	general.active = true
	general.pos = s.company.pos.duplicate()
	Rome.set_goal(general, {"kind": "hunt", "until_day": 5})
	s.rome.praetor_until = 5
	s.hours = 22.0
	Rome._soldiers(s, wide, general, 1.0)
	s.company.target = {"party": general.id}
	Encounters.detect(s, wide)
	return [s.encounter.pending, wide.rules]


## Every enemy loses heart at once.
func rout(sim: HybridSim) -> void:
	for sq in sim.rom_squads:
		sq.morale = 0.0
		for m in sq.alive_members(): sim._trigger_fighter_panic(m)


func until(sim: HybridSim, done: Callable, most := 90.0) -> bool:
	var t := 0.0
	while not done.call() and t < most:
		sim.step()
		t += HybridSim.FIXED_DT
	return done.call()


func _kinds() -> void:
	print("\nevery kind of battle")
	var night := camp()
	var list := [["patrol", patrol(), ctx.rules, "", "ENEMY ROUTED"], ["bandits", bandits(), ctx.rules, "", "ENEMY ROUTED"], ["convoy", convoy(), ctx.rules, "", "SUPPLIES CAPTURED"],
		["village burnt", Play.village(Play.campaign(ctx, 147), ctx, "punish"), ctx.rules, "", "VILLAGE SAVED"], ["village taxed", Play.village(Play.campaign(ctx, 147), ctx, "tribute"), ctx.rules, "", "VILLAGE SAVED"],
		["fort", Play.fort(Play.campaign(ctx, 147), ctx), ctx.rules, "", "CAMP TAKEN"], ["camp", night[0], night[1], "", "CAMP TAKEN"], ["night raid", night[0], night[1], "raid", "ENEMY ROUTED"]]
	for k in list:
		var m := await scene(k[1], k[2], k[3])
		var sim := m.sim
		for i in 30: sim.step()
		if sim.mission_kind == "camp_assault": sim.mission_hold_progress = sim.mission_hold_s
		rout(sim)
		check(await_won(sim), "%s: beaten, and the battle is not over that instant" % k[0])
		if sim.aftermath.is_empty():
			m.free()
			continue
		check(results.is_empty() and not sim.ended and m.hud._outcome.visible and m.hud._btn_end.is_visible_in_tree() and not m.hud.is_overlay_open(), "%s: nothing is counted yet, there is a way out on the screen and nothing in front of the field" % k[0])
		check(HybridHud.outcome_title(sim.stats) == k[4] and str(sim.stats.reason) != "", "%s: %s. %s" % [k[0], HybridHud.outcome_title(sim.stats), sim.stats.reason])
		var settled := str([sim.stats.verdict, sim.stats.reason, sim.stats.get("fort", {}), sim.stats.get("village", {}).get("harm", {}), sim.stats.get("village", {}).get("houses", {})])
		var at := sim.hero.pos
		sim.input_move = Vector2(1, 0) if sim.map.passable(at + Vector2(12, 0)) else Vector2(-1, 0)
		var ran := {}
		for f in sim.fighters:
			if f.side == "rom" and f.alive and not f.extracted: ran[f] = f.pos
		for i in 90: sim.step()
		sim.input_move = Vector2.ZERO
		check(sim.hero.pos.distance_to(at) > 8.0 and ran.keys().any(func(f): return f.pos.distance_to(ran[f]) > 8.0 or f.extracted), "%s: Viriato still answers and they still run" % k[0])
		m._end_battle()
		check(sim.ended and results.size() == 1 and m.hud._end_overlay.visible and not m.hud._outcome.visible, "%s: ended when the player says so, and told to the campaign once" % k[0])
		check(settled == str([sim.stats.verdict, sim.stats.reason, sim.stats.get("fort", {}), sim.stats.get("village", {}).get("harm", {}), sim.stats.get("village", {}).get("houses", {})]) and results[0].outcome == "vitoria" and results[0].field_held, "%s: what was won stays as it was won" % k[0])
		m._end_battle()
		for i in 60: sim.step()
		check(results.size() == 1, "%s: nothing more comes of it afterwards" % k[0])
		m.free()


func await_won(sim: HybridSim) -> bool:
	return until(sim, func(): return not sim.aftermath.is_empty(), 20.0) and not sim.ended


func _rules() -> void:
	print("\nwhat may still change, and what may not")
	var m := await scene(patrol(), ctx.rules)
	var sim := m.sim
	for i in 30: sim.step()
	rout(sim)
	await_won(sim)
	var dead := int(sim.stats.rom_dead)
	var run := sim.fighters.filter(func(f): return f.side == "rom" and f.alive and not f.extracted)
	var fought := sim.fighters.filter(func(f): return f.side == "lus" and f.fought).size()
	for f in sim.rom_squads.reduce(func(a, q): return a + q.alive_members(), []): f.lus_seen = true
	check(sim.cmd_attack_nearest(sim.lus_squads), "the bands can be sent after them")
	var hunter: HybridSim.Squad = sim.lus_squads[0]
	for i in 20:     # and one of them is caught by a man who had not fought
		if i < run.size() and run[i].alive:
			sim._damage_fighter(run[i], 500.0, hunter.alive_members()[0], Vector2.RIGHT)
			break
	check(int(sim.stats.rom_dead) == dead + 1, "a man cut down in flight is dead")
	check(sim.fighters.filter(func(f): return f.side == "lus" and f.fought).size() == fought, "but nobody learns to fight from it")
	for f in run:
		f.morale = 100.0
		if f.group != null: f.group.morale = 100.0
	for i in 240: sim.step()
	check(run.all(func(f): return not f.alive or f.extracted or f.panicking) and not sim.ended, "they do not turn round and begin again")
	var ours := sim.fighters.filter(func(f): return f.warrior_id != "" and f.alive and not f.is_hero)
	var hurt: HybridSim.Fighter = ours[0]
	sim._damage_fighter(hurt, 500.0, null, Vector2.RIGHT)     # their own fire, a last stone
	m._end_battle()
	var r: Dictionary = results[0]
	var told := 0
	for g in r.roman_groups: told += int(g.dead)
	var lying := sim.fighters.filter(func(f): return f.side == "rom" and not f.alive).size()
	check(told == lying and told >= dead + 1, "the campaign hears of every one that lies there: %d" % told)
	check(r.warriors.filter(func(w): return w.id == hurt.warrior_id)[0].status != "fit", "and of ours who fell after it was won")
	check(r.loot.size() <= told, "no more arms than fallen men")
	m.free()

	m = await scene(patrol(), ctx.rules)
	sim = m.sim
	rout(sim)
	await_won(sim)
	var t0 := sim.sim_time
	check(until(sim, func(): return sim.ended, 90.0) and absf(sim.sim_time - t0 - HybridMain.AFTERMATH_S) < 0.5 and results.size() == 1, "left alone it closes by itself after %d s, once" % roundi(sim.sim_time - t0))
	m.free()

	m = await scene(patrol(), ctx.rules)
	sim = m.sim
	rout(sim)
	await_won(sim)
	m._toggle_pause()
	check(m._paused and not sim.ended, "it can be paused like any battle")
	sim._damage_fighter(sim.hero, 9999.0, null, Vector2.RIGHT)
	m._end_battle()
	check(sim.ended and results[0].outcome == "vitoria" and results[0].warriors.filter(func(w): return w.archetype == "chefe" if w.has("archetype") else w.id == sim.hero.warrior_id)[0].status == "wounded", "with Viriato down the field is still held, and he is found on it")
	m.free()

	m = await scene(patrol(), ctx.rules)
	sim = m.sim
	for f in sim.fighters:
		if f.side == "lus": sim._extract_orderly(f)
	sim.step()
	check(sim.ended and sim.aftermath.is_empty() and results.size() == 1 and HybridHud.outcome_title(sim.stats) == "RETREAT" and sim.stats.reason != "", "a retreat has no field to walk: %s %s" % [HybridHud.outcome_title(sim.stats), sim.stats.reason])
	check(m.hud._outcome.visible and not m.hud._end_overlay.visible, "it is said over the field first")
	for i in 90: m._process(0.05)
	check(m.hud._end_overlay.visible and results.size() == 1, "and then the report comes by itself")
	m.free()

	m = await scene(patrol(), ctx.rules)
	sim = m.sim
	for f in sim.fighters:
		if f.side == "lus": sim._damage_fighter(f, 9999.0, null, Vector2.RIGHT)
	sim.step()
	check(sim.ended and sim.aftermath.is_empty() and HybridHud.outcome_title(sim.stats) == "DEFEAT" and results.size() == 1, "nor has a defeat: %s" % sim.stats.reason)
	m._end_battle()
	check(m.hud._end_overlay.visible and results.size() == 1, "whose report can be asked for at once")
	m.free()

	sim = Play.battle(ctx, Play.fort(Play.campaign(ctx, 147), ctx))
	rout(sim)
	until(sim, func(): return sim.ended, 5.0)
	check(sim.ended and sim.aftermath.is_empty(), "a battle nobody watches still ends at once")
	sim.dispose()


func _campaign() -> void:
	print("\napplied once")
	var s := Play.campaign(ctx, 147)
	var p := Rome.party(s, "patrol_1")
	p.pos = s.company.pos.duplicate()
	var req := Encounters.freeze(s, ctx, p, "player")
	var men := int(p.men)
	var m := await scene(req, ctx.rules)
	var sim := m.sim
	rout(sim)
	await_won(sim)
	var caught := 0
	for f in sim.fighters:
		if f.side == "rom" and caught < 3:
			sim._damage_fighter(f, 500.0, sim.hero, Vector2.RIGHT)
			caught += 1
	m._end_battle()
	var r: Dictionary = JSON.parse_string(JSON.stringify(results[0]))
	m.free()
	check(Encounters.apply(s, ctx, r).ok, "the campaign takes the result")
	var left := int(Rome.party(s, "patrol_1").men)
	check(left <= men - 3, "the three caught in flight are gone from the patrol (%d of %d)" % [left, men])
	var after := JSON.stringify(s)
	check(not Encounters.apply(s, ctx, r).ok and JSON.stringify(s) == after, "and it will not take it twice")


func _screen() -> void:
	print("\non the screen")
	root.size = Vector2i(1600, 900)
	for locale in ["en", "pt_PT"]:
		Strings.new().set_locale(locale.replace("_", "-"))
		var m := await scene(patrol(), ctx.rules)
		rout(m.sim)
		await_won(m.sim)
		for i in 4: await process_frame
		var btn := m.hud._btn_end
		check(Rect2(0, 0, 1600, 900).encloses(btn.get_global_rect()) and btn.text != "" and not m.hud.is_overlay_open(), "%s: the way out is on the screen: %s %s" % [locale, btn.text, btn.get_global_rect()])
		check(m._is_direct_active(), "%s: and he is still in the player's hands" % locale)
		var e := InputEventKey.new()
		e.keycode = KEY_ENTER
		e.pressed = true
		m._unhandled_input(e)
		check(m.sim.ended and results.size() == 1, "%s: Enter ends it" % locale)
		m.free()
	Strings.new().set_locale("en")
