extends SceneTree
## R9-A: what communities ask, what is promised, what is owed, and the men they arm.
##   godot --headless --path . -s res://tools/test_resistance.gd [-- --part=NAME]

var ctx: SimContext
var failed := 0
var done := 0


func _initialize() -> void:
	ctx = SimContext.micro_valley()
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="):
			only = a.trim_prefix("--part=")
	for part in ["identity", "wants", "asking", "bread", "promises", "guard", "hills", "captives", "timber", "distance", "favours", "favour_abuse", "warband", "fallen",
			"unwilling", "rome", "repeat_help", "saves", "old_save", "invalid", "population", "food_books", "many", "words", "determinism"]:
		if only == "" or only == part:
			print("-- ", part)
			call("_" + part)
	print("test_resistance: %d checks, %d failed" % [done, failed])
	print("PASS" if failed == 0 else "FAIL")
	quit(1 if failed > 0 else 0)


func check(ok: bool, what: String) -> void:
	done += 1
	if not ok:
		failed += 1
	print(("  ok    " if ok else "  FAIL  ") + what)


func fresh(seed := 147) -> Dictionary:
	var s := WorldGen.new_campaign(seed, ctx)
	s.war.next_levy = 999     # each test brings its own troubles
	s.bands = []
	s.bands_day = 999
	return s


func at(s: Dictionary, id: String) -> void:
	var p := ctx.region.site_pos(id)
	s.company.pos = [p.x, p.y]
	s.company.path = []


func v(s: Dictionary, id: String) -> Dictionary:
	return Settlements.by_id(s, id)


## Makes `id` think this of us.
func feel(s: Dictionary, id: String, trust: float, fear: float) -> void:
	v(s, id).trust = trust
	v(s, id).fear = fear
	Settlements.refresh_posture(s, ctx, v(s, id))


## Midnight, for the resistance alone.
func night(s: Dictionary, days := 1) -> void:
	for i in days:
		s.hours = float(s.hours) + 24.0
		Resistance.day(s, ctx)


func ask(s: Dictionary, kind: String, id: String) -> Dictionary:
	var a := Resistance.ask_of(s, id)
	return a if a.get("kind", "") == kind else {}


## Sons of the village, wherever they are: at home, with us, in its warband, or dead. Never more than were born in it.
func sons(s: Dictionary, id: String) -> int:
	return Settlements.youth(ctx, v(s, id)) + int(v(s, id).away)


func _identity() -> void:
	var s := fresh()
	var net := Resistance.network(s, ctx)
	check(net.size() == 3 and net.all(func(p): return p.leader != "" and p.office != "" and p.families > 0 and p.has("militia") and p.has("owed")), "every community has a leader, a trade, people, men and accounts with us")
	check(net.map(func(p): return p.leader).duplicate().size() == 3 and not net.any(func(p): return p.stance == "lost"), "and nobody is lost to us at the start (%s)" % str(net.map(func(p): return [p.id, p.stance])))
	feel(s, "vau", 90, 0)
	check(Resistance.stance(s, v(s, "vau")) == "supports", "a committed one supports us")
	s.war.levy = {"id": "vau", "day": 999, "silver": 5}
	check(Resistance.stance(s, v(s, "vau")) == "pressed" and "levy" in Resistance.pressure(s, ctx, v(s, "vau")), "a demand from Rome puts it under pressure, and says which")
	s.war.levy = null
	s.war.submitted["vau"] = 1
	check(Resistance.stance(s, v(s, "vau")) == "lost", "and one that submitted is lost, however fond of us")


func _wants() -> void:
	var s := fresh()
	for x in s.settlements:
		check(Resistance.wants(s, ctx, x).is_empty(), "%s wants nothing while nothing is wrong" % x.id)
	v(s, "vau").food = 5.0
	var w := Resistance.wants(s, ctx, v(s, "vau"))
	check(w.size() == 1 and w[0].kind == "bread" and int(w[0].n) >= 6, "empty bins: bread")
	v(s, "vau").situation = "punished"
	v(s, "vau").until = Clock.day_of(s.hours) + 20
	s.rome["captives"] = {"vau": 2}
	check(Resistance.wants(s, ctx, v(s, "vau")).map(func(x): return x.kind) == ["bread", "captives", "timber"], "the most pressing first")
	v(s, "vau").situation = "burnt"
	check(Resistance.wants(s, ctx, v(s, "vau")).is_empty(), "nobody is left to ask in a burnt village")


func _asking() -> void:
	var s := fresh()
	night(s, 6)
	check(s.resist.asks.is_empty() and s.resist.n == 0, "six quiet days: nobody asks for anything")
	for x in s.settlements:
		x.food = 3.0
		x.hungry = true
	night(s)
	check(s.resist.asks.size() == 1, "three hungry villages do not all speak on the same day")
	night(s, 1)
	night(s, 1)
	check(s.resist.asks.size() == 3 and s.resist.asks.map(func(a): return a.id) == ["req_1", "req_2", "req_3"], "one each, with an id of its own")
	night(s, 1)
	check(s.resist.asks.size() <= int(ctx.rules.resistance.most), "and never more than the limit")
	var far := fresh()
	far.company.pos = [0.5, 10.5]
	feel(far, "penedo", 20, 30)
	v(far, "penedo").food = 3.0
	night(far)
	var a := Resistance.ask_of(far, "penedo")
	if Vision.company_pos(far).distance_to(ctx.region.site_pos("penedo")) > float(ctx.rules.resistance.word_km):
		check(not a.heard and Resistance.heard(far).is_empty() and Resistance.answers(far, ctx, "penedo").is_empty(), "what a stranger asks far away is not heard")
		at(far, "penedo")
		night(far)
		check(a.heard, "until we go there")


func _bread() -> void:
	var s := fresh()
	v(s, "vau").food = 5.0
	v(s, "vau").hungry = true
	s.company.food = 60.0
	night(s)
	var a := ask(s, "bread", "vau")
	check(not a.is_empty(), "a hungry village asks for bread")
	at(s, "vau")
	var trust: float = v(s, "vau").trust
	check(Commands.give_food(s, ctx, "vau", 2).ok and int(a.got) == 2 and not Resistance.ask_of(s, "vau").is_empty(), "part of it is part of it")
	check(Resistance.act(s, ctx, "vau", "res_give_bread").ok, "the rest is handed over")
	check(Resistance.ask_of(s, "vau").is_empty() and Resistance.owed(s, "vau") == 1 and v(s, "vau").trust > trust, "it is over, unpromised help is owed once")
	check(s.company.food == 60.0 - int(a.n) and is_equal_approx(v(s, "vau").food, 5.0 + int(a.n)), "every ration that left us is in their bins")
	Commands.give_food(s, ctx, "vau", 20)
	check(Resistance.owed(s, "vau") == 1, "more bread afterwards is a gift, not a second reward")
	check(not Resistance.act(s, ctx, "vau", "res_give_bread").ok, "nor can it be handed over twice")


func _promises() -> void:
	var s := fresh()
	v(s, "vau").food = 5.0
	v(s, "vau").hungry = true
	s.company.food = 60.0
	night(s)
	check(Resistance.act(s, ctx, "vau", "res_promise").ok and Resistance.ask_of(s, "vau").state == "promised", "a word can be given from afar")
	check(Resistance.act(s, ctx, "vau", "res_promise").why == "unknown", "once")
	at(s, "vau")
	Resistance.act(s, ctx, "vau", "res_give_bread")
	check(Resistance.owed(s, "vau") == 2 and s.resist.log[-1].state == "done" and s.resist.log[-1].promised, "a kept promise is worth more than help")
	var b := fresh()
	v(b, "vau").food = 5.0
	v(b, "vau").hungry = true
	b.resist.owed["vau"] = 3
	night(b)
	var trust: float = v(b, "vau").trust
	Resistance.act(b, ctx, "vau", "res_promise")
	night(b, int(ctx.rules.resistance.last_days.bread))
	check(b.resist.log[-1].state == "failed" and v(b, "vau").trust < trust - 5.0 and Resistance.owed(b, "vau") == 0, "a broken one costs trust and all they owed us (%.0f to %.0f)" % [trust, v(b, "vau").trust])
	var c := fresh()
	v(c, "vau").food = 5.0
	v(c, "vau").hungry = true
	night(c)
	trust = v(c, "vau").trust
	check(Resistance.act(c, ctx, "vau", "res_refuse").ok and v(c, "vau").trust == trust and Resistance.ask_of(c, "vau").is_empty(), "an honest no costs nothing")
	night(c, int(ctx.rules.resistance.last_days.bread) + int(ctx.rules.resistance.cool_days) - 1)
	check(Resistance.ask_of(c, "vau").is_empty(), "and they ask again no sooner than if we had kept silent")
	night(c)
	check(not Resistance.ask_of(c, "vau").is_empty(), "but they do, if they are still hungry")
	var d := fresh()
	v(d, "vau").food = 5.0
	v(d, "vau").hungry = true
	night(d)
	trust = v(d, "vau").trust
	night(d, int(ctx.rules.resistance.last_days.bread))
	check(d.resist.log[-1].state == "ignored" and v(d, "vau").trust < trust and v(d, "vau").trust > trust - 5.0, "silence costs a little")
	var e := fresh()
	v(e, "vau").food = 5.0
	v(e, "vau").hungry = true
	night(e)
	Resistance.act(e, ctx, "vau", "res_promise")
	v(e, "vau").food = 60.0
	v(e, "vau").hungry = false
	trust = v(e, "vau").trust
	night(e)
	check(e.resist.log[-1].state == "moot" and v(e, "vau").trust == trust and Resistance.owed(e, "vau") == 0, "a need that passes by itself is nobody's merit or fault")


func _guard() -> void:
	var s := fresh()
	feel(s, "vau", 70, 20)
	s.war.levy = {"id": "vau", "day": 9999, "silver": 5}
	night(s)
	var a := ask(s, "guard", "vau")
	check(not a.is_empty(), "friends expecting collectors ask for men")
	Resistance.act(s, ctx, "vau", "res_promise")
	at(s, "vau")
	var ids: Array = s.company.warriors.filter(func(w): return w.archetype != "chefe" and Company.is_fit(ctx, w)).slice(0, 3).map(func(w): return w.id)
	check(Commands.station(s, ctx, "vau", ids).ok, "three are posted")
	night(s, 2)
	check(int(a.got) == 2 and a.state == "promised", "two nights are not three")
	night(s)
	check(s.resist.log[-1].state == "done" and Resistance.owed(s, "vau") == 2, "the third keeps the promise")
	var t := fresh()
	feel(t, "vau", 20, 60)
	t.war.levy = {"id": "vau", "day": 9999, "silver": 5}
	night(t)
	check(ask(t, "guard", "vau").is_empty(), "people who would not have our men in their houses do not ask for them")
	var u := fresh()
	feel(u, "vau", 70, 20)
	u.war.levy = {"id": "vau", "day": 9999, "silver": 5}
	night(u)
	Resistance.act(u, ctx, "vau", "res_promise")
	var p := ctx.region.site_pos("vau")
	var b := Warbands.raise(u, ctx, "penedo")
	b.merge({"pos": [p.x, p.y], "task": "guard", "target": "vau", "until": 1e9}, true)
	night(u, 3)
	check(u.resist.log[-1].state == "done", "an allied warband on guard keeps it for us")


func _band_of(s: Dictionary, robbed: Array) -> Dictionary:
	var p := {"id": "bandit_9", "kind": "bandit", "home": [9.5, 9.5], "men": 8, "pos": [9.5, 9.5], "path": [], "dest": null, "active": true, "goal": {"kind": "home"}, "food": 9.0,
		"arms": [], "robbed": robbed, "truce": 0.0}
	s.bands.append(p)
	return p


func _hills() -> void:
	var s := fresh()
	var p := _band_of(s, [])
	night(s)
	check(s.resist.asks.is_empty(), "bandits who robbed nobody are nobody's complaint")
	p.robbed = ["vau"]
	night(s)
	var a := ask(s, "bandits", "vau")
	check(a.get("with", "") == "bandit_9", "those who did are, by name")
	Resistance.act(s, ctx, "vau", "res_promise")
	Resistance.avenged(s, ctx, "ribeira", "bandit_9")
	Resistance.avenged(s, ctx, "vau", "bandit_7")
	check(a.state == "promised", "another village, or another band, does not count")
	Outlaws.fought(s, ctx, {"loot": []}, p, true, false, [])
	check(s.resist.log[-1].state == "done" and Resistance.owed(s, "vau") == 2, "beating them keeps the promise")
	var g := fresh()
	_band_of(g, [])
	g.intel.known["bandit_9"] = {"pos": [9.5, 9.5], "h": g.hours}
	g.company.target = {"party": "bandit_9"}
	g.bands = []
	WorldSim.step(g, ctx, 1)
	check(g.company.target == null, "whoever we follow may be gone for good: we stop")
	var t := fresh()
	var q := _band_of(t, ["vau"])
	night(t)
	Resistance.act(t, ctx, "vau", "res_promise")
	Outlaws.scatter(t, q)
	night(t)
	check(t.resist.log[-1].state == "moot", "a band that scatters by itself is not our doing")


func _captives() -> void:
	var s := fresh()
	s.rome["captives"] = {"ribeira": 2}
	night(s)
	check(not ask(s, "captives", "ribeira").is_empty(), "a village whose men are held asks for them")
	Resistance.freed(s, ctx, "ribeira")
	check(not Resistance.ask_of(s, "ribeira").is_empty(), "and is not told they are free while they are not")
	s.rome.captives.erase("ribeira")
	Resistance.freed(s, ctx, "ribeira")
	check(s.resist.log[-1].state == "done" and s.resist.log[-1].from == "ribeira", "it is over when the last comes home")


func _timber() -> void:
	var s := fresh()
	v(s, "vau").situation = "punished"
	v(s, "vau").until = Clock.day_of(s.hours) + 20
	night(s)
	var a := ask(s, "timber", "vau")
	check(not a.is_empty(), "a punished village asks for timber")
	at(s, "vau")
	check(Resistance.act(s, ctx, "vau", "res_give_timber").why == "short_timber", "we cannot give what we do not have")
	Company.stow(s, "timber", 7)
	var until: int = v(s, "vau").until
	check(Resistance.act(s, ctx, "vau", "res_give_timber").ok and int(s.company.materials.timber) == 1 and int(v(s, "vau").until) == until - int(ctx.rules.resistance.timber_days), "six loads leave us and the punishment is shorter")


func _distance() -> void:
	var s := fresh()
	at(s, "ribeira")
	feel(s, "ribeira", 40, 60)
	var p := ctx.region.site_pos("ribeira")
	s.war.suspect["ribeira"] = 2
	var setup := func(x: Dictionary) -> void:
		x.hours = float(x.hours) + 24.0
		x.rome.last_sighting = {"pos": [p.x, p.y], "h": x.hours}
		Resistance.day(x, ctx)
	setup.call(s)
	check(not ask(s, "distance", "ribeira").is_empty(), "frightened people, seen with us, ask to be left alone")
	Resistance.act(s, ctx, "ribeira", "res_promise")
	at(s, "ribeira")
	Resistance.tick(s, ctx)
	check(Resistance.ask_of(s, "ribeira").state == "promised", "there is a day to be gone")
	s.company.pos = [0.5, 10.5]
	var fear: float = v(s, "ribeira").fear
	for i in 5:
		night(s)
		Resistance.tick(s, ctx)
	check(s.resist.log[-1].state == "done" and v(s, "ribeira").fear < fear and int(s.war.suspect.ribeira) == 1, "four quiet days: they breathe, and Rome looks elsewhere")
	var t := fresh()
	at(t, "ribeira")
	feel(t, "ribeira", 40, 60)
	setup.call(t)
	Resistance.act(t, ctx, "ribeira", "res_promise")
	t.hours = float(t.hours) + 30.0
	at(t, "ribeira")
	Resistance.tick(t, ctx)
	check(t.resist.log[-1].state == "failed", "coming back breaks the word")


func _favours() -> void:
	var s := fresh()
	check(Resistance.favours(s, ctx, "ribeira").all(func(o): return o.why == "need_allied"), "strangers do us no favours")
	feel(s, "vau", 60, 10)
	at(s, "vau")
	s.resist.owed["vau"] = 2
	var food: float = v(s, "vau").food
	var ours: float = s.company.food
	var trust: float = v(s, "vau").trust
	check(Resistance.act(s, ctx, "vau", "res_food").ok and is_equal_approx(v(s, "vau").food + float(s.company.food), food + ours) and float(s.company.food) > ours, "food comes out of their bins")
	check(Resistance.owed(s, "vau") == 1 and v(s, "vau").trust == trust, "and is paid with what they owed")
	check(Resistance.act(s, ctx, "vau", "res_news").why == "favour_recent", "one thing at a time")
	s.hours = float(s.hours) + 48.0
	var ribeira := Rome.party(s, "patrol_1")
	ribeira.pos = [ctx.region.site_pos("vau").x + 2.0, ctx.region.site_pos("vau").y]
	s.intel.known.erase("patrol_1")
	check(Resistance.act(s, ctx, "vau", "res_news").ok and s.intel.known.has("patrol_1") and s.intel.known.patrol_1.men == ribeira.men, "news is of parties that are there")
	s.hours = float(s.hours) + 48.0
	feel(s, "vau", 60, 10)
	v(s, "vau").volunteers = 0
	var youth := Settlements.youth(ctx, v(s, "vau"))
	check(Resistance.act(s, ctx, "vau", "res_men").ok and int(v(s, "vau").volunteers) == 2 and v(s, "vau").trust < 60.0, "asking with nothing owed costs trust")
	var men: int = s.company.warriors.size()
	Commands.recruit(s, ctx, "vau", 2)
	check(s.company.warriors.size() == men + 2 and Settlements.youth(ctx, v(s, "vau")) == youth - 2, "and the young men are its own")


func _favour_abuse() -> void:
	var s := fresh()
	feel(s, "vau", 60, 10)
	at(s, "vau")
	var n := 0
	for i in 20:
		if Resistance.act(s, ctx, "vau", "res_food").ok:
			n += 1
		s.hours = float(s.hours) + 48.0
		if i < 12: v(s, "vau").food = 60.0
	check(n < 10 and not v(s, "vau").posture in ["amiga", "comprometida"], "a friend who is only asked stops being one (%d times, then %s)" % [n, v(s, "vau").posture])
	check(float(v(s, "vau").food) >= float(v(s, "vau").families) - 0.01, "and never goes below its winter reserve")


func _warband() -> void:
	var s := fresh()
	feel(s, "vau", 70, 10)
	at(s, "vau")
	s.resist.owed["vau"] = 2
	var before := sons(s, "vau")
	var free := Settlements.youth(ctx, v(s, "vau"))
	check(Resistance.act(s, ctx, "vau", "res_band").ok, "committed people can be asked to take up arms")
	var b := Warbands.of(s, "vau")
	check(int(b.men) == mini(12, free) and Settlements.youth(ctx, v(s, "vau")) == free - int(b.men) and sons(s, "vau") == before, "every man of it left the village (%d of %d)" % [b.men, free])
	check(b.id == "band_vau" and b.leader != "" and b.home == "vau", "it has a name, a leader and a home")
	check(int(s.war.suspect.get("vau", 0)) == 1 and v(s, "vau").fear > 10.0, "and Rome has one more reason to go there")
	check(not Resistance.favours(s, ctx, "vau").any(func(o): return o.id == "res_band"), "one to a village")
	check(Warbands.raise(s, ctx, "vau").is_empty() and s.warbands.size() == 1, "whoever asks")
	var ids: Array = War.options(s, ctx, "vau").filter(func(o): return o.id.begins_with("war_band_")).map(func(o): return o.id)
	check("war_band_with" in ids and "war_band_road" in ids and "war_band_ribeira" in ids and "war_band_penedo" in ids, "it takes the orders Penedo's men always took (%s)" % str(ids))
	var food: float = v(s, "vau").food
	check(Warbands.order(s, ctx, "vau", "war_band_ribeira").ok and b.task == "guard" and b.target == "ribeira", "it marches to guard another village")
	check(float(b.food) > 0.0 and is_equal_approx(float(b.food) + v(s, "vau").food, food), "with bread from home")
	for i in 60:
		Warbands.tick(s, ctx, 0.25)
	check(not Warbands.guarding(s, ctx, "ribeira").is_empty(), "and gets there")
	check(War.resolve_of(s, ctx, "ribeira").parts.any(func(x): return x[0] == "band"), "which stiffens its answer to the praetor")
	var stole: float = v(s, "ribeira").food
	Outlaws._steal(s, ctx, _band_of(s, []), "ribeira")
	check(v(s, "ribeira").food == stole, "and keeps thieves out of its bins")
	var p := Rome.party(s, "patrol_1")
	p.pos = [b.pos[0], b.pos[1] + 2.0]
	s.company.pos = [0.5, 10.5]
	s.intel.known.erase("patrol_1")
	Vision.update_intel(s, ctx)
	check(s.intel.known.has("patrol_1") and str(s.intel.known.patrol_1.how).begins_with("news:"), "what it sees it tells us")
	b.food = 0.0
	Warbands.day(s, ctx)
	check(b.task == "", "without bread it goes home")
	var few := fresh()
	feel(few, "vau", 70, 10)
	at(few, "vau")
	v(few, "vau").away = Settlements.youth_cap(ctx, v(few, "vau")) - 3
	check(Resistance.act(few, ctx, "vau", "res_band").why == "youth", "three men are no warband")


func _fallen() -> void:
	var s := fresh()
	feel(s, "penedo", 90, 5)
	var b := Warbands.raise(s, ctx, "penedo")
	var all := sons(s, "penedo")
	var free := Settlements.youth(ctx, v(s, "penedo"))
	Warbands.fell(s, ctx, b, 3)
	check(int(b.men) == 9 and int(b.fallen) == 3 and Settlements.youth(ctx, v(s, "penedo")) == free, "the dead do not go back to being young men to recruit")
	Warbands.bleed(s, ctx, b, 3)
	check(int(b.men) == 7 and int(b.hurt) == 1 and Warbands.fit(b) == 6, "of three struck down two die and one mends")
	for i in 9:
		s.hours = float(s.hours) + 24.0
		Warbands.day(s, ctx)
	check(int(b.hurt) == 0 and int(b.men) > 7 and int(b.men) + Settlements.youth(ctx, v(s, "penedo")) == 7 + free and sons(s, "penedo") == all, "it mends at home, and grows only with its own sons (%d)" % b.men)
	var text := SaveGame.serialize(s)
	var r := SaveGame.deserialize(text, ctx)
	check(r.ok and SaveGame.normalize(Warbands.of(r.state, "penedo")) == SaveGame.normalize(b), "the dead stay dead in a save")
	var trust: float = v(s, "penedo").trust
	Warbands.fell(s, ctx, b, 99)
	check(s.warbands.is_empty() and v(s, "penedo").trust < trust and s.chronicle.any(func(e): return e.code == "war_band_lost"), "a warband that dies to the last is mourned, not replaced")
	# in a battle beside us: the request names the band, and its dead come off it
	var t := fresh()
	var q := Warbands.raise(t, ctx, "penedo")
	q.merge({"pos": t.company.pos.duplicate(), "task": "with", "until": 1e9}, true)
	var z := Warbands.raise(t, ctx, "ribeira")
	z.pos = [float(t.company.pos[0]) + 1.0, t.company.pos[1]]
	var foe := Rome.party(t, "patrol_1")
	foe.men = 30
	var allies := Encounters.allies(t, ctx, foe, Vision.company_pos(t))
	check(allies.size() == 1 and allies[0].band == "band_penedo", "the nearest warband stands with us")
	Encounters._apply_allies(t, ctx, {"sides": [{"allies": allies}]}, {"telemetry": {"allies": [{"id": "warband", "men": 12, "dead": 4}]}}, [])
	check(int(q.men) == 8 and int(z.men) == 12, "and it is the one that counts its dead")


func _unwilling() -> void:
	var s := fresh()
	var free := Settlements.youth(ctx, v(s, "penedo"))
	feel(s, "penedo", 70, 10)
	var b := Warbands.raise(s, ctx, "penedo")
	Warbands.fell(s, ctx, b, 2)
	feel(s, "penedo", 5, 60)
	Warbands.day(s, ctx)
	check(s.warbands.is_empty() and Settlements.youth(ctx, v(s, "penedo")) == free - 2, "a village that turns from us calls its men back, all but the dead")


func _rome() -> void:
	var s := fresh()
	var fear: float = v(s, "vau").fear
	var home: float = v(s, "ribeira").fear
	Settlements.raid_done(s, ctx, v(s, "ribeira"), "punish")
	check(v(s, "ribeira").fear > home and v(s, "vau").fear > fear, "a punishment frightens the neighbours too")
	var trust: float = v(s, "vau").trust
	Settlements.saved(s, ctx, v(s, "ribeira"), 1.0)
	check(v(s, "vau").trust > trust, "and a village saved gives them heart")
	var t := fresh()
	var was: Array = t.settlements.map(func(x): return x.fear)
	night(t, 5)
	check(t.settlements.map(func(x): return x.fear) == was, "Rome does nothing to people it has no reason to look at")


func _repeat_help() -> void:
	var s := fresh()
	at(s, "vau")
	var gains := []
	for i in 6:
		var t: float = v(s, "vau").trust
		s.company.busy_until = 0.0
		check(Commands.help(s, ctx, "vau").ok, "day %d of work" % (i + 1))
		gains.append(v(s, "vau").trust - t)
		s.hours = float(s.hours) + 24.0
	check(gains[1] < gains[0] and gains[5] < gains[0] * 0.35, "the same work every day is worth less and less (%s)" % str(gains.map(func(g): return snappedf(g, 0.1))))
	s.hours = float(s.hours) + 24.0 * 40.0
	check(is_equal_approx(Commands.help_trust(s, ctx, v(s, "vau")), float(ctx.rules.services.help_trust)), "left alone for long enough it is worth what it was")
	Commands.help(s, ctx, "vau")
	v(s, "vau").hungry = true
	check(is_equal_approx(Commands.help_trust(s, ctx, v(s, "vau")), float(ctx.rules.services.help_trust)), "and people in trouble never tire of it")


func _saves() -> void:
	var s := fresh()
	v(s, "vau").food = 5.0
	v(s, "vau").hungry = true
	night(s)
	Resistance.act(s, ctx, "vau", "res_promise")
	s.resist.owed["ribeira"] = 3
	Warbands.raise(s, ctx, "penedo")
	Warbands.order(s, ctx, "penedo", "war_band_vau")
	var r := SaveGame.deserialize(SaveGame.serialize(s), ctx)
	check(r.ok and r.state.resist == SaveGame.normalize(s.resist) and r.state.warbands == SaveGame.normalize(s.warbands), "requests, promises, debts and warbands come back as they were")
	WorldSim.step(s, ctx, 400)
	WorldSim.step(r.state, ctx, 400)
	check(SaveGame.normalize(r.state.resist) == SaveGame.normalize(s.resist) and is_equal_approx(r.state.settlements[0].trust, s.settlements[0].trust), "and the world goes on the same from there")
	var bad := fresh()
	Warbands.raise(bad, ctx, "penedo").hurt = 40
	check(not SaveGame.deserialize(SaveGame.serialize(bad), ctx).ok, "a warband with more wounded than men is refused")


func _old_save() -> void:
	var s := fresh()
	s.erase("resist")
	s.erase("warbands")
	s.war.pacts["penedo"] = 1
	s.war["band"] = {"men": 12, "pos": [4.5, 4.5], "path": [], "task": "guard", "target": "vau", "until": 9999.0}
	Chronicle.add(s, ctx, "war_band_vau", {"id": "penedo"})
	var free := Settlements.youth(ctx, v(s, "penedo"))
	var r := SaveGame.deserialize(SaveGame.serialize(s), ctx)
	check(r.ok and r.state.has("resist") and not r.state.war.has("band"), "a campaign saved before R9-A loads")
	var b := Warbands.of(r.state, "penedo")
	check(int(b.men) == 12 and b.task == "guard" and b.target == "vau" and Settlements.youth(ctx, Settlements.by_id(r.state, "penedo")) == free - 12, "its twelve men are the same, and now sons of Penedo")
	var e: Dictionary = r.state.chronicle[-1]
	var said := Strings.new().chronicle(ctx, e)
	check(e.code == "war_band_guard" and "Penedo" in said and "Vau" in said and not "{" in said, "what was written then still reads: " + said)
	WorldSim.step(r.state, ctx, 200)
	check(SaveGame.deserialize(SaveGame.serialize(r.state), ctx).ok, "and goes on")


func _invalid() -> void:
	var s := fresh()
	var before := SaveGame.serialize(s)
	for x in [["vau", "res_promise"], ["vau", "res_refuse"], ["vau", "res_give_bread"], ["vau", "res_nonsense"], ["vau", "res_band"], ["fort_alta", "res_news"], ["nowhere", "res_promise"]]:
		if v(s, x[0]).is_empty() and x[1] == "res_news":
			check(not Interactions.run(s, ctx, x[0], "res_promise").ok, "%s has no chief to answer" % x[0])
			continue
		check(not Interactions.run(s, ctx, x[0], x[1]).ok if not v(s, x[0]).is_empty() else Resistance.answers(s, ctx, x[0]).is_empty(), "%s at %s is refused" % [x[1], x[0]])
	check(Warbands.order(s, ctx, "vau", "war_band_with").why == "unknown", "there is no warband to order")
	check(SaveGame.serialize(s) == before, "and nothing changed")
	s.over = "defeat"
	v(s, "vau").food = 1.0
	night(s)
	check(s.resist.asks.is_empty(), "nobody asks once it is over")


## A whole campaign played by a script that promises everything and arms everybody: people are only ever moved.
func _population() -> void:
	for seed in [3, 11]:
		var s := WorldGen.new_campaign(seed, ctx)
		var born := {}
		for x in s.settlements:
			born[x.id] = Settlements.youth_cap(ctx, x)
			feel(s, x.id, 75, 10)
		var ok := true
		var why := ""
		var fighter := TestTacticalAdapter.new(ctx.rules)
		var i := 0
		while s.over == null and i < 34 * 96:
			i += 1
			if s.encounter.pending != null:
				if not Commands.fight(s, ctx, fighter).ok:
					Encounters.withdraw(s, ctx)
			WorldSim.step(s, ctx, 1)
			if i % 24 == 0 and s.encounter.pending == null and s.over == null:
				var id: String = War.IDS[(i / 24) % 3]
				at(s, id)
				for o in Resistance.answers(s, ctx, id) + Resistance.favours(s, ctx, id):
					Resistance.act(s, ctx, id, o.id)
				Commands.recruit(s, ctx, id, 2)
				if not Warbands.of(s, id).is_empty():
					Warbands.order(s, ctx, id, ["war_band_road", "war_band_with"][i % 2])
			for x in s.settlements:
				var ours: int = (s.company.warriors + Company.mending(s)).filter(func(w): return w.origin == x.id).size()
				var band: Dictionary = Warbands.of(s, x.id)
				var out: int = ours + int(band.get("men", 0)) + int(band.get("fallen", 0))
				born[x.id] = maxi(int(born[x.id]), Settlements.youth_cap(ctx, x))     # refugees bring sons too
				if int(x.away) < 0 or int(x.away) > int(born[x.id]) or out > int(x.away):
					ok = false
					why = "%s day %d: %d away, %d with us, band %s" % [x.id, Clock.day_of(s.hours), x.away, ours, str(band)]
		check(ok, "seed %d: nobody of ours, dead or alive, was not somebody's son %s" % [seed, why])
		check(s.resist.n > 0, "and there was something to answer (%d requests, %d warbands)" % [s.resist.n, s.warbands.size()])


## Bread changes hands and is eaten; asking, giving and calling in never makes any.
func _food_books() -> void:
	var s := fresh()
	for x in s.settlements:
		feel(s, x.id, 70, 10)
	var total := func() -> float:
		return s.settlements.reduce(func(n, x): return n + float(x.food), 0.0) + float(s.company.food) + Warbands.all(s).reduce(func(n, b): return n + float(b.food), 0.0)
	var t0: float = total.call()
	at(s, "penedo")
	s.resist.owed["penedo"] = 4
	Resistance.act(s, ctx, "penedo", "res_band")
	Warbands.order(s, ctx, "penedo", "war_band_vau")
	s.resist.asked = {}
	Resistance.act(s, ctx, "penedo", "res_food")
	Commands.give_food(s, ctx, "penedo", 7)
	check(is_equal_approx(total.call(), t0), "arming, sending, asking and giving: the same bread as before")
	Warbands.disband(s, ctx, "penedo")
	check(is_equal_approx(total.call(), t0), "and what a warband did not eat goes back to the bins")


## Sixty communities with ids nobody wrote rules for: no village, road or chief is assumed.
func _many() -> void:
	var big := SimContext.load_from()
	big.rules["resistance"] = ctx.rules.resistance
	var s := WorldGen.new_campaign(5, big)
	Resistance.init(s, big)
	check(not War.on(s) and s.settlements.size() > 3, "the large region has %d communities and no campaign of three" % s.settlements.size())
	for x in s.settlements:
		s.intel.sites[x.id] = "known" if s.intel.has("sites") else null
		x.food = 2.0
		x.hungry = true
		x.trust = 80.0
		x.fear = 5.0
		Settlements.refresh_posture(s, big, x)
	for i in 6:
		s.hours = float(s.hours) + 24.0
		Resistance.day(s, big)
	check(s.resist.asks.size() == int(big.rules.resistance.most), "however many are hungry, %d speak at once" % s.resist.asks.size())
	var home: String = s.settlements[0].id
	var b := Warbands.raise(s, big, home)
	var orders := Warbands.orders(s, big, home)
	check(not b.is_empty() and orders.size() <= 6 and not orders.any(func(o): return o.id == "war_band_road"), "a warband of %s has a short list of orders, and none to a road nobody named (%d)" % [home, orders.size()])
	WorldSim.step(s, big, 200)
	check(SaveGame.deserialize(SaveGame.serialize(s), big).ok, "it plays on and saves")


func _words() -> void:
	var w := Strings.new()
	for loc in Strings.LOCALES:
		w.locale = loc
		var missing := []
		for k in Resistance.KINDS:
			for key in ["ask.name.", "ask.word.", "ask.how."]:
				if not w._all[loc].has(key + k): missing.append(key + k)
		for k in ["heard", "promised", "kept", "done", "failed", "refused", "ignored", "moot"]:
			if not w._all[loc].has("chr.ask_" + k): missing.append(k)
		for id in ["res_promise", "res_refuse", "res_give_bread", "res_give_timber", "res_news", "res_food", "res_men", "res_band", "war_band_with", "war_band_road", "war_band_guard"]:
			for key in ["act.", "act.tip."]:
				if not w._all[loc].has(key + id): missing.append(key + id)
		for why in ["favour_recent", "men_wait", "need_sworn", "need_allied", "raided", "youth", "too_far", "no_spare", "no_food", "short_timber", "band_weak", "road_searched", "encounter_pending", "unknown"]:
			for key in ["why.", "err."]:
				if not w.has(key + why): missing.append(key + why)
		check(missing.is_empty(), "%s: every word is there %s" % [loc, str(missing)])
		var said := w.option(ctx, {"id": "war_band_vau", "key": "war_band_guard", "args": {"from": "ribeira", "id": "vau"}})
		check("Ribeira" in said and "Vau" in said and not "{" in said, said)


func _determinism() -> void:
	var a := WorldGen.new_campaign(77, ctx)
	var b := WorldGen.new_campaign(77, ctx)
	for i in 12:
		WorldSim.step(a, ctx, 96)
		WorldSim.step(b, ctx, 48)
		WorldSim.step(b, ctx, 48)
	check(SaveGame.serialize(a) == SaveGame.serialize(b), "the same seed asks the same things")
