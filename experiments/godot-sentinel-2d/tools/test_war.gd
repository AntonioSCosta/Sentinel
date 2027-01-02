extends SceneTree
## R2: the valley campaign (War) and the defects it repaired. godot --headless --path . -s res://tools/test_war.gd
var bad := 0
var ctx: SimContext


func check(ok: bool, label: String) -> void:
	if not ok:
		bad += 1
		print("FAIL ", label)


func fresh(seed := 147) -> Dictionary:
	return WorldGen.new_campaign(seed, ctx)


func at(s: Dictionary, id: String) -> void:
	var p := ctx.region.site_pos(id)
	s.company.pos = [p.x, p.y]
	s.company.path = []
	s.company.busy_until = 0.0


func opt(s: Dictionary, id: String, action: String) -> Dictionary:
	for o in War.options(s, ctx, id):
		if o.id == action:
			return o
	return {}


## Time goes by for a band that always steps aside.
func wait(s: Dictionary, ticks: int) -> void:
	while ticks > 0 and s.over == null:
		if s.encounter.pending != null and not Encounters.withdraw(s, ctx).ok:
			s.encounter.pending = null
		ticks -= maxi(1, WorldSim.step(s, ctx, ticks))


## The world as JSON reads it back (a loaded save holds 4016 where the running game holds 4016.0).
func world(s: Dictionary) -> String:
	return JSON.stringify(SaveGame.normalize(JSON.parse_string(JSON.stringify(s, "", true, true))), "", true, true)


func said(s: Dictionary, code: String) -> bool:
	return s.chronicle.any(func(e): return e.code == code)


func _initialize() -> void:
	ctx = SimContext.micro_valley()
	_pacts()
	_levy()
	_answers()
	_offers()
	_carts()
	_no_leash()
	_eve_of_battle()
	_endings()
	_overrun()
	_rome_is_finite()
	_saves()
	_words()
	print("WAR: %s" % ("PASSED" if bad == 0 else "%d failed" % bad))
	quit(1 if bad else 0)


func _pacts() -> void:
	var s := fresh()
	check(War.stage(s) == 0 and War.status(s, "vau") == "ask", "the band begins alone")
	at(s, "vau")
	check(not War.act(s, ctx, "vau", "war_swear").ok, "no oath without a deed")
	check(War.act(s, ctx, "vau", "war_boats_work").ok and s.company.busy_until == s.hours + 20.0, "work costs its hours")
	check(not War.act(s, ctx, "vau", "war_swear").ok, "busy men swear nothing")
	s.company.busy_until = 0.0
	check(War.act(s, ctx, "vau", "war_swear").ok and War.stage(s) == 1, "Vau sworn")
	var p := {"path": [], "pos": [12.0, 7.0], "id": "x", "kind": "patrol"}
	Rome.head_to(s, ctx, p, ctx.region.site_pos("penedo"))
	check(not p.path.is_empty() and not p.path.any(func(k): return k[0] == 7.5 and k[1] == 3.5), "Vau closes the ford to Rome")
	at(s, "penedo")
	check(opt(s, "penedo", "war_swear").is_empty() and not opt(s, "penedo", "war_arms").is_empty(), "Penedo wants arms or a deed")
	s.war.deeds.penedo = true
	var ribeira: float = Settlements.by_id(s, "ribeira").trust
	check(War.act(s, ctx, "penedo", "war_swear").ok and Warbands.of(s, "penedo").men == ctx.rules.resistance.band_men, "Penedo's men march")
	check(Settlements.by_id(s, "ribeira").trust < ribeira, "one pact costs another's trust")
	at(s, "vau")
	check(opt(s, "penedo", "war_band_road").enabled, "the warband takes orders from afar")
	s.war.pacts.ribeira = 1
	s.company.food = 20.0
	check(War.act(s, ctx, "vau", "war_council").ok and War.stage(s) == 4, "council of three")


func _levy() -> void:
	for action in ["war_pay", "war_refuse", "war_hide"]:
		var s := fresh()
		while s.war.levy == null and s.ticks < 400:
			WorldSim.step(s, ctx, 1)
		var id: String = s.war.levy.id
		at(s, id)
		s.company.silver = 40
		check(War.act(s, ctx, id, action).ok, action)
		check((s.war.levy == null) == (action != "war_hide"), action + " settles the levy")
		check((s.war.reprisal != null) == (action == "war_refuse"), action + " reprisal")


func _answers() -> void:
	var s := fresh()
	at(s, "penedo")
	var p := Rome.party(s, ctx.rules.praetor.id)
	p.active = true
	p.men = 28
	s.war.came = true
	s.war.men0 = 28
	var v := Settlements.by_id(s, "vau")
	v.trust = 90.0
	v.fear = 0.0
	s.war.pacts.vau = 1
	War.answer(s, ctx, p, "vau")
	check(s.war.failures == 1 and p.men == 28 - int(ctx.rules.war.refused_men) and said(s, "war_refused"), "a community that trusts us shuts its gates")
	v.trust = 10.0
	v.fear = 90.0
	War.answer(s, ctx, p, "vau")
	check(s.war.submitted.has("vau") and not s.war.pacts.has("vau"), "a frightened one submits and the oath is gone")
	check(not opt(s, "vau", "war_rally").is_empty(), "and can be won back")


## He courts one sworn community, never the one he marches on, and only an answer in person keeps it.
func _offers() -> void:
	for how in ["taken", "match", "remind", "hungry"]:
		var s := fresh()
		var p := _vetilius(s)
		s.war.pacts = {"vau": 1, "ribeira": 1}
		s.war.target = "ribeira"
		s.war.end = Clock.day_of(s.hours) + 20
		var d := Clock.day_of(s.hours)
		War._offers(s, ctx, d)
		check(s.war.offer != null and s.war.offer.id == "vau" and War.status(s, "vau") == "offer", "the envoys go to who is not besieged")
		var back: Dictionary = SaveGame.deserialize(SaveGame.serialize(s), ctx).state
		check(back.war.offer.id == "vau", "terms on the table survive a save")
		at(s, "vau")
		s.company.food = 20.0
		Settlements.by_id(s, "vau").trust = 60.0
		var day := int(s.war.offer.day)
		match how:
			"match":
				check(War.act(s, ctx, "vau", "war_match_food").ok and s.company.food == 8.0, "matching costs what Rome promised")
			"remind":
				check(War.act(s, ctx, "vau", "war_remind").ok, "a survivor of Galba is heard")
				s.war.offer = {"id": "vau", "day": day}
				s.company.busy_until = 0.0
				check(opt(s, "vau", "war_remind").why == "reminded", "once")
				s.war.offer = null
			"hungry":
				Rome.supply(ctx, p).state = "awaiting"
		War._offers(s, ctx, day if how in ["taken", "hungry"] else day - 1)
		check(s.war.pacts.has("vau") == (how != "taken"), "offer " + how)
		check(s.war.offer == null and int(s.war.next_offer) > d, "and Rome takes a while to try again")


## Every convoy lost before he lands is men he leaves behind; nobody meets fewer Romans for doing nothing.
func _carts() -> void:
	var men := []
	for carts in [0, 2]:
		var s := fresh()
		s.war.carts = carts
		War._arrival(s, ctx, int(s.war.arrive))
		men.append(int(Rome.party(s, ctx.rules.praetor.id).men))
	check(men[1] == men[0] - 2 * int(ctx.rules.war.men_per_cart), "carts that never arrived are men who never came: %s" % [men])
	# R5D: Penedo's men sent back to the same road while the same carts are still on it: a convoy is robbed once
	var road := fresh()
	road.war.pacts["penedo"] = 1
	var cv := Rome.party(road, "convoy_1")
	cv.active = true
	cv.men = 12
	cv.cargo = {"food": 40, "silver": 0, "items": []}
	Rome.set_goal(cv, {"kind": "travel"})
	road.warbands = [_band(cv.pos)]
	for i in 3:
		road.warbands[0].task = "road"
		road.warbands[0].until = float(road.hours) + 48.0
		Warbands.tick(road, ctx, 0.25)
	# R5E: and it goes on with what is left, so it is no cart lost: Castra Alta's stores already tell of it
	check(int(road.war.losses) == 1 and int(road.war.get("carts", 0)) == 0 and float(cv.cargo.food) == 12.0, "one convoy sent against three times is robbed once: %.0f food left" % float(cv.cargo.food))
	var post := func() -> Dictionary: return War.options(road, ctx, "penedo").filter(func(o): return o.id == "war_band_road")[0]
	road.warbands = [_band(Array(ctx.rules.war.road_post))]
	road.war.places = []
	check(post.call().enabled, "Penedo's men can be sent to the road")
	road.war.places = [[ctx.rules.war.road_post[0], ctx.rules.war.road_post[1], Clock.day_of(road.hours)]]
	check(post.call().why == "road_searched", "but not where Rome is still searching after the last attack")
	cv.pos = Array(ctx.rules.war.road_post).duplicate()
	cv.cargo = {"food": 40, "silver": 0, "items": []}
	road.warbands[0].task = "road"
	road.warbands[0].until = float(road.hours) + 48.0
	Warbands.tick(road, ctx, 0.25)
	check(float(cv.cargo.food) == 40.0 and Warbands.fit(road.warbands[0]) == 10, "whoever waits there all the same is beaten off")


## A band in plain sight used to lead the column about until it starved with full stores at home.
func _no_leash() -> void:
	var s := fresh()
	var p := _vetilius(s)
	Rome.supply(ctx, p).food = 0.5
	Rome.set_goal(p, {"kind": "march", "village": "vau"})
	Rome._spotted(s, ctx, p)
	check(p.goal.kind != "pursue", "a hungry column does not give chase")
	Rome.supply(ctx, p).food = Rome.supply(ctx, p).carry
	Rome._spotted(s, ctx, p)
	check(p.goal.kind == "pursue", "a fed one does")


## Contact at midnight, then the new day: a man who deserted between the two left a request naming somebody gone.
func _eve_of_battle() -> void:
	var s := fresh()
	var men: int = s.company.warriors.size()
	for w in s.company.warriors:
		w.morale = 1.0
		w.low_days = 5
	s.encounter.pending = {"encounter_id": "x"}
	Company.day(s, ctx)
	check(s.company.warriors.size() == men, "nobody walks out of a battle already joined")
	s.encounter.pending = null
	Company.day(s, ctx)
	check(s.company.warriors.size() < men, "they do the day after")


func _vetilius(s: Dictionary) -> Dictionary:
	var p := Rome.party(s, ctx.rules.praetor.id)
	s.war.came = true
	p.active = true
	p.men = 28
	Rome.supply(ctx, p).food = Rome.supply(ctx, p).carry
	return p


func _endings() -> void:
	var s := fresh()
	s.war.came = true
	var p := Rome.party(s, ctx.rules.praetor.id)
	p.active = true
	p.men = 28
	s.war.submitted = {"ribeira": 1, "vau": 1}
	Settlements.by_id(s, "penedo").trust = 0.0
	War.answer(s, ctx, p, "penedo")
	check(s.over == "defeat" and s.war.ending.id == "submitted", "three submissions lose the valley")
	s = fresh()
	wait(s, 96 * 40)
	check(s.over != null and s.war.ending != null, "doing nothing ends too, and badly")
	check(s.war.came and said(s, "war_arrived"), "Vetilius came")
	for id in ["broken", "starved", "held", "partial", "submitted", "lost"]:
		s = _to_end(id)
		check(s.over != null and s.war.ending != null and s.war.ending.id == id, "the war can end: " + id)
		check(s.war.ending.kind == {"partial": "partial", "submitted": "defeat", "lost": "defeat"}.get(id, "victory"), id + " is graded")
		var back := SaveGame.deserialize(SaveGame.serialize(s), ctx)
		check(back.ok and back.state.war.ending.id == id and back.state.over == s.over, id + " survives a save")
		var ticks: int = s.ticks
		WorldSim.step(s, ctx, 96)
		check(s.ticks == ticks and War.options(s, ctx, "vau").is_empty(), "nothing moves after " + id)


## Vetilius in the field, one day from the ending `id`, reached through the simulation's own clock.
func _to_end(id: String) -> Dictionary:
	var s := fresh()
	wait(s, 96)
	s.war.came = true
	var p := Rome.party(s, ctx.rules.praetor.id)
	p.active = true
	p.men = 28
	Rome.set_goal(p, {"kind": "rest", "until": 1e9})
	Rome.supply(ctx, p).food = Rome.supply(ctx, p).carry
	match id:
		"broken":
			p.men = int(ctx.rules.war.broken_men)
		"starved":
			s.war.hungry = int(ctx.rules.war.hungry_days) - 1
			Rome.supply(ctx, p).food = 0.0
			p.pos = [2.5, 9.5]
		"lost":
			s.company.warriors.clear()
		_:
			s.war.end = Clock.day_of(s.hours) + 1
			for k in {"held": 0, "partial": 1, "submitted": 3}[id]:
				s.war.submitted[War.IDS[k]] = 1
	wait(s, 97)
	return s


func _overrun() -> void:
	var s := fresh()
	for w in s.company.warriors:
		w.health = 10.0
	var n: int = s.company.warriors.size()
	s.company.silver = 20
	var p: Dictionary = s.romans.filter(func(x): return x.active and x.kind == "patrol")[0]
	p.pos = Array(s.company.pos).duplicate()
	s.encounter.cooldowns = {}
	WorldSim.step(s, ctx, 1)
	check(said(s, "overrun") and s.company.warriors.size() < n and s.company.silver == 10, "a helpless company is robbed, not stood beside")
	var events: int = s.chronicle.filter(func(e): return e.code == "overrun").size()
	WorldSim.step(s, ctx, 8)
	check(s.chronicle.filter(func(e): return e.code == "overrun").size() == events, "and not again at once")


func _rome_is_finite() -> void:
	var s := fresh()
	var f: Dictionary = s.forts[0]
	var left := Rome.reserve(s, ctx)
	f.garrison = 5
	wait(s, 96 * 12)
	check(int(f.garrison) > 5 or said(s, "replacements"), "convoys bring men to a drained fort")
	check(Rome.reserve(s, ctx) <= left and Rome.reserve(s, ctx) >= 0, "from a reserve that runs out")


func _saves() -> void:
	var a := fresh(23)
	wait(a, 700)
	var b: Dictionary = SaveGame.deserialize(SaveGame.serialize(a), ctx)
	check(b.ok, "save loads")
	wait(a, 900)
	wait(b.state, 900)
	check(world(a) == world(b.state), "same future after loading")
	var again := fresh(23)
	wait(again, 1600)
	check(world(a) == world(again), "same seed, same war")
	var old := fresh(23)
	old.erase("war")
	var o: Dictionary = SaveGame.deserialize(SaveGame.serialize(old), ctx)
	check(o.ok and not War.on(o.state), "a valley saved before R2 loads")
	var gone: int = o.state.ticks
	wait(o.state, 960)     # R5C: a raid now crosses their way in these ten days; they step aside like the others
	check(int(o.state.ticks) >= gone + 960 and War.options(o.state, ctx, "vau").is_empty(), "and plays on without the war")


## Both languages say everything, and every text of the battle has its translation.
func _words() -> void:
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/campaign/strings.json")).locales
	for k in all.en:
		check(all["pt-PT"].has(k), "pt-PT lacks " + k)
	for k in all["pt-PT"]:
		check(all.en.has(k), "en lacks " + k)
	var strip := FileAccess.get_file_as_string("res://scripts/campaign/view/war_strip.gd")
	for m in RegEx.create_from_string("tell\\.call\\(\"(\\w+)\"").search_all(strip):
		check(all.en.has("war.counsel." + m.get_string(1)), "no counsel for " + m.get_string(1))
	var say := Strings.new()
	var first := WarStrip.counsel(fresh(), ctx, say)
	check(first != "" and not "{" in first and not "war." in first, "the first counsel reads as a sentence: " + first)
	var battle: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/campaign/battle_pt.json"))
	var re := RegEx.create_from_string("[^\\w.]tr\\(\"((?:[^\"\\\\]|\\\\.)*)\"")
	for f in ["hybrid/hybrid_hud", "hybrid/hybrid_main", "hybrid/hybrid_renderer", "hybrid/hybrid_sim", "hybrid/raid_watch",
			"campaign/view/valley_feedback", "campaign/view/map_view", "exploration/location_hud", "exploration/location_scene_2d"]:
		for m in re.search_all(FileAccess.get_file_as_string("res://scripts/%s.gd" % f)):
			check(battle.has(m.get_string(1).c_unescape()), "battle_pt lacks " + m.get_string(1))
	var war := FileAccess.get_file_as_string("res://scripts/campaign/sim/war.gd")
	for m in RegEx.create_from_string("_say\\(state, ctx, \"(\\w+)\"").search_all(war):
		var code: String = "chr.war_" + m.get_string(1)
		check(all.en.has(code) or all.en.has(code + ".band") or code.ends_with("_"), "no words for " + code)


## Penedo's twelve, standing at `pos` with no orders.
func _band(pos: Array) -> Dictionary:
	return {"id": "band_penedo", "home": "penedo", "leader": "x", "men": 12, "hurt": 0, "fallen": 0, "food": 9.0, "since": 0, "pos": pos.duplicate(), "path": [], "task": "", "target": "", "until": 0.0}
