extends SceneTree
## R5D: the men who are not marching with the company: the wounded left in villages and how they come back, the garrisons and
## what they eat, defend and cost, with and without Viriato there, and through a save.
##   godot --headless --path . -s res://tools/test_garrisons.gd [-- --part=recovery|posts|food|away|battle|network|words]

const Play := preload("res://tools/play_places.gd")

var ctx: SimContext
var checks := 0
var failures := 0


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("  [%s] %s" % ["PASS" if ok else "FAIL", what])


func _initialize() -> void:
	var part := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="): part = a.get_slice("=", 1)
	ctx = SimContext.micro_valley()
	for t in [["recovery", _recovery], ["posts", _posts], ["food", _food], ["away", _away], ["battle", _battle], ["network", _network], ["words", _words]]:
		if part in ["", t[0]]:
			print("\n" + str(t[0]))
			await t[1].call()
	print("\nGARRISONS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


# ─────────────────────────── the scene ───────────────────────────

## A company at Vau, which likes it and has food.
func scene(seed := 5, at := "vau") -> Dictionary:
	var s := Play.campaign(ctx, seed, "good")
	for v in s.settlements:
		v.trust = 70.0
		v.fear = 5.0
		v.food = float(v.families) * 4.0
		Settlements.refresh_posture(s, ctx, v)
	go(s, at)
	return s


func go(s: Dictionary, id: String) -> void:
	var p := ctx.region.site_pos(id)
	s.company.pos = [p.x, p.y]
	s.company.path = []


func village(s: Dictionary, id := "vau") -> Dictionary:
	return Settlements.by_id(s, id)


func ids(men: Array) -> Array:
	return men.map(func(w): return w.id)


## The first `n` men of the company who are not Viriato.
func some(s: Dictionary, n: int, from := 0) -> Array:
	return ids(s.company.warriors.filter(func(w): return w.archetype != "chefe").slice(from, from + n))


func hurt(s: Dictionary, men: Array, health: float) -> void:
	for w in s.company.warriors:
		if men.has(w.id):
			w.health = health


## Every man once, every item carried once, nothing below zero: what a save would refuse.
func sound(s: Dictionary) -> String:
	return SaveGame._check(s)


func everybody(s: Dictionary) -> int:
	return s.company.warriors.size() + Company.mending(s).size() + s.company.fallen.size() + s.company.get("deserted", []).size()


func reload(s: Dictionary) -> Dictionary:
	var r := SaveGame.deserialize(SaveGame.serialize(s), ctx)
	check(r.ok, "the save loads (%s)" % r.why)
	return r.state


func has(s: Dictionary, code: String) -> bool:
	return s.chronicle.any(func(e): return e.code == code)


## A raid of `men` that has just finished its hours in the village.
func raided(s: Dictionary, men: int, kind := "tribute", id := "vau") -> Dictionary:
	var p := Rome.party(s, "patrol_1")
	var at := ctx.region.site_pos(id)
	p.men = men
	p.active = true
	p.pos = [at.x, at.y]
	p.path = []
	village(s, id).raid = {"by": p.id, "kind": kind, "state": "underway", "since": s.hours}
	Rome.set_goal(p, {"kind": "raid", "village": id, "raid": kind, "ends": float(s.hours)})
	return p


# ─────────────────────────── the wounded ───────────────────────────

func _recovery() -> void:
	var s := scene()
	var men := some(s, 4)
	hurt(s, men, 30.0)
	var record := {}
	for w in s.company.warriors:
		if men.has(w.id):
			w.xp = 57
			w.loyalty = 61.0
			record[w.id] = [w.name, w.equipment.duplicate(), w.origin, w.archetype]
	var n: int = s.company.warriors.size()
	check(Commands.leave_wounded(s, ctx, "vau", [men[0]]).left == 1 and s.company.warriors.size() == n - 1, "one chosen man can be left")
	check(Commands.leave_wounded(s, ctx, "vau").left == 3, "or all the rest at once")
	check(Garrison.men_at(s, "vau").size() == 4 and Garrison.guards(s, "vau").is_empty(), "they are mending in Vau and guard nothing")
	var due := Garrison.fit_at(ctx, Garrison.man(s, men[0]))
	check(due > s.hours and due < s.hours + 24.0 * 8, "the company knows about when they will be on their feet (%d days)" % roundi((due - s.hours) / 24.0))
	go(s, "ribeira")
	var told: Dictionary = Garrison.man(s, men[0]).word.duplicate()
	Garrison.day(s, ctx)
	check(Garrison.man(s, men[0]).health > 30.0 and Garrison.man(s, men[0]).word == told, "far away they mend, and the company knows only what it last saw")
	var i := 0
	while not has(s, "men_ready") and i < 12:
		s.hours = float(s.hours) + 24.0
		Garrison.day(s, ctx)
		i += 1
	check(has(s, "men_ready") and absf(float(s.hours) - due) <= 24.0, "friends send word when they are ready, on the day foreseen")
	check(s.company.warriors.size() == n - 4, "nobody crosses the map on his own")
	check(not Commands.take_back(s, ctx, "vau", men).ok, "and nobody is taken back from afar")
	s = reload(s)
	go(s, "vau")
	var r := Commands.take_back(s, ctx, "vau", men)
	check(r.ok and r.back == 4 and s.company.warriors.size() == n and Company.mending(s).is_empty(), "back in Vau all four are taken back in one order")
	var home: Array = s.company.warriors.filter(func(w): return men.has(w.id))
	check(home.all(func(w): return [w.name, w.equipment, w.origin, w.archetype] == record[w.id] and int(w.xp) == 57), "the same men, with their arms and what they had learnt")
	check(home.all(func(w): return float(w.loyalty) > 61.0 and not w.has("at") and not w.has("word")), "glad of it, and with nothing left of having been away")
	check(sound(s) == "", "nobody and nothing is counted twice")
	hurt(s, men, 30.0)
	Commands.leave_wounded(s, ctx, "vau")
	var loyal := float(Garrison.man(s, men[1]).loyalty)
	r = Commands.take_back(s, ctx, "vau", [men[1]])
	var early := Company.warrior(s, men[1])
	check(r.ok and is_equal_approx(float(early.health), 30.0) and float(early.loyalty) == loyal, "one called back early comes as he is, wounds and all, and no fonder of us")
	check(not Commands.take_back(s, ctx, "vau", [men[1]]).ok and not Commands.take_back(s, ctx, "vau", [men[0], "nobody"]).ok, "an order for somebody who is not there does nothing")
	village(s).posture = "colabora"
	WorldSim.step(s, ctx, 1)
	check(Company.mending(s).is_empty(), "from a village that turned to Rome everybody comes away")


# ─────────────────────────── the garrison ───────────────────────────

func _posts() -> void:
	var s := scene()
	var v := village(s)
	var n: int = s.company.warriors.size()
	var limit := Garrison.limit(s, ctx, v)
	check(limit > 0, "a friendly village takes guards in (%s: %d)" % [v.posture, limit])
	var chief: Dictionary = s.company.warriors.filter(func(w): return w.archetype == "chefe")[0]
	check(Commands.station(s, ctx, "vau", [chief.id]).why == "chief_stays", "Viriato is nobody's garrison")
	var men := some(s, 4)
	hurt(s, [men[0]], 50.0)
	check(Commands.station(s, ctx, "vau", men).why == "unfit_guard" and s.company.warriors.size() == n, "a hurt man cannot be posted, and then nobody is")
	hurt(s, [men[0]], 90.0)
	check(Commands.station(s, ctx, "ribeira", men).why == "not_here", "nor anybody where the company is not")
	check(Commands.station(s, ctx, "vau", some(s, limit + 1)).why == "garrison_full", "nor more than the village has a roof for")
	var speed := Company.size_factor(ctx, n)
	var eats := Company.food_per_day(s, ctx, "road")
	var kit := Company.equipped_ids(s).size()
	var r := Commands.station(s, ctx, "vau", men)
	check(r.ok and s.company.warriors.size() == n - 4 and Garrison.guards(s, "vau").size() == 4, "four men posted together leave the company")
	check(Company.size_factor(ctx, s.company.warriors.size()) >= speed and Company.food_per_day(s, ctx, "road") <= eats, "which is smaller, no slower and eats no more")
	check(Company.equipped_ids(s).size() == kit and Commands.equip(s, ctx, some(s, 1)[0], Garrison.man(s, men[1]).equipment.weapon).why == "item_away", "their arms went with them")
	check(sound(s) == "" and Commands.station(s, ctx, "vau", men).why == "invalid", "nobody is posted twice")
	for i in 30:
		WorldSim.step(s, ctx, 4)
		s.encounter.pending = null
	check(Garrison.guards(s, "vau").size() == 4, "they stay when the company rests beside them")
	s = reload(s)
	check(Garrison.guards(s, "vau").size() == 4 and ids(Garrison.guards(s, "vau")) == men, "and after loading the game")
	r = Commands.take_back(s, ctx, "vau", [men[0], men[2]])
	check(r.ok and Garrison.guards(s, "vau").size() == 2 and s.company.warriors.size() == n - 2, "two are relieved, two stay")
	check(Commands.station(s, ctx, "vau", [men[0]]).ok, "and one goes back to his post")
	# a man mended in the village can stay as a guard without marching first
	hurt(s, [men[2]], 60.0)
	Commands.leave_wounded(s, ctx, "vau")
	check(Commands.station(s, ctx, "vau", [men[2]]).why == "unfit_guard", "a man in bed guards nothing")
	Garrison.man(s, men[2]).health = 80.0
	check(Commands.station(s, ctx, "vau", [men[2]]).ok and Garrison.guards(s, "vau").size() == 4 and Company.mending(s).size() == 4, "once mended he can, still one man")
	# who takes guards in
	for p in [["neutra", "no_welcome"], ["receosa", "no_welcome"], ["colabora", "no_welcome"], ["comprometida", ""]]:
		var t := scene()
		village(t).posture = p[0]
		check(Garrison.why_not(t, ctx, village(t)) == p[1], "%s: %s" % [p[0], "takes guards" if p[1] == "" else "does not want them"])
	var t := scene()
	raided(t, 20)
	check(Commands.station(t, ctx, "vau", some(t, 1)).why == "under_raid", "it is too late once the raiders are in the lanes")
	# the village turns
	village(s).posture = "neutra"
	Garrison.day(s, ctx)
	check(Garrison.guards(s, "vau").is_empty() and Garrison.men_at(s, "vau").size() == 4 and has(s, "guards_unwelcome"), "people who no longer want guards have none: the men lie low there")
	go(s, "vau")
	s.company.path = []
	WorldSim.step(s, ctx, 1)
	check(Company.mending(s).is_empty() and s.company.warriors.size() == n and sound(s) == "", "and the company finds them all when it comes")
	s.encounter.pending = {}
	check(Commands.station(s, ctx, "vau", men).why == "encounter_pending" and Commands.take_back(s, ctx, "vau", men).why == "encounter_pending", "no such orders in the middle of a battle")


# ─────────────────────────── what they eat ───────────────────────────

func _food() -> void:
	var s := scene()
	var v := village(s)
	Commands.station(s, ctx, "vau", some(s, 4))
	var before := float(v.food)
	var bread := float(s.company.food)
	Garrison.day(s, ctx)
	var eaten := before - float(v.food)
	check(is_equal_approx(eaten, 4.0 / float(ctx.campaign.men_per_food)) and float(s.company.food) == bread, "four guards eat what four men eat on the march (%.2f), once, from the village" % eaten)
	var full := Garrison.food_days(s, ctx, v)
	v.food = float(v.families) + 0.3
	check(Garrison.food_days(s, ctx, v) < 3 and full > 20, "the company is told how long that lasts (%d days, %d when the stores are low)" % [full, Garrison.food_days(s, ctx, v)])
	var man: Dictionary = Garrison.guards(s, "vau")[0]
	for i in 3:
		Garrison.day(s, ctx)
	check(float(v.food) >= 0.0 and Settlements.spare_food(v) < 0.3, "they never eat the winter reserve")
	var heart := float(man.morale)
	go(s, "ribeira")
	var left := everybody(s)
	v.food = float(v.families)
	for i in 12:
		s.hours = float(s.hours) + 24.0
		Garrison.day(s, ctx)
	check(has(s, "guards_starving") and heart > 0.0 and Garrison.guards(s, "vau").all(func(w): return w.trait == "valente") and s.company.deserted.size() >= 3, "unfed guards lose heart, say so and go home")
	check(everybody(s) == left and sound(s) == "", "and are remembered as men who left")
	# the company can feed them
	s = scene()
	v = village(s)
	Commands.station(s, ctx, "vau", some(s, 5))
	v.food = float(v.food) - Settlements.spare_food(v)
	check(Garrison.food_days(s, ctx, v) == 0, "nothing to spare feeds nobody")
	s.company.food = 20.0
	Commands.give_food(s, ctx, "vau", 5)
	check(Garrison.food_days(s, ctx, v) >= 10 and float(s.company.food) == 15.0, "five rations left by the company keep five men %d days" % Garrison.food_days(s, ctx, v))


# ─────────────────────────── defending without Viriato ───────────────────────────

func _away() -> void:
	var tally := {}
	for strong in [0, 2, 5, 10]:
		var held := 0
		var saved := 0.0
		var fell := 0
		var romans := 0
		for seed in 24:
			var s := scene(100 + seed)
			var v := village(s)
			v.posture = "comprometida"
			v.trust = 90.0
			if strong > 0:
				Commands.station(s, ctx, "vau", some(s, strong))
			go(s, "ribeira")
			var all := everybody(s)
			var p := raided(s, 24)
			var stores := float(v.food)
			var spare := Settlements.spare_food(v)
			var kept: int = s.company.items.size()
			Rome._soldiers(s, ctx, p, 0.25)
			held += 1 if has(s, "garrison_held") else 0
			saved += float(v.food) / stores
			fell += s.company.fallen.size()
			romans += 24 - int(p.men)
			if v.raid != null or everybody(s) != all or sound(s) != "" or (strong == 0 and s.company.items.size() != kept) or float(v.food) < 0.0 or spare < 0.0:
				check(false, "%d guards, seed %d: raid %s, men %d of %d, %s" % [strong, seed, v.raid, everybody(s), all, sound(s)])
		tally[strong] = {"held": held, "stores": saved / 24.0, "fell": fell, "romans": romans}
		print("    %2d guards against 24: held %2d of 24, stores kept %3d%%, %d of ours and %d Romans fell" % [strong, held, roundi(100 * tally[strong].stores), fell, romans])
	check(tally[0].held == 0 and tally[0].romans == 0, "a village without a garrison is raided as it always was")
	check(tally[10].stores > tally[5].stores and tally[5].stores > tally[0].stores, "the more men, the more is saved")
	check(tally[10].held > 0 and tally[10].held < 24, "ten good men hold sometimes, never surely")
	check(tally[5].fell > 0 and tally[10].fell > 0, "and it costs lives")
	# one man's record
	var s := scene(31)
	var v := village(s)
	v.posture = "comprometida"
	var men := some(s, 10)
	Commands.station(s, ctx, "vau", men)
	go(s, "ribeira")
	var xp := {}
	for w in Garrison.guards(s, "vau"): xp[w.id] = int(w.xp)
	var p := raided(s, 18)
	var trust := float(v.trust)
	var fame := float(s.company.fame)
	check(Garrison.defend(s, ctx, p, v, "tribute"), "the garrison fights the raid when the company does not come")
	var alive := Garrison.guards(s, "vau")
	check(alive.size() + s.company.fallen.size() == 10 and alive.all(func(w): return int(w.xp) > xp[w.id] and int(w.service.battles) == 1), "every survivor has one battle more and learnt from it")
	check(int(p.men) < 18 and int(p.men) > 0, "Romans fell too, and somebody went home to tell")
	if has(s, "garrison_held"):
		check(float(v.trust) > trust and v.raid == null and p.goal.kind == "return", "Vau thinks more of us, and the raiders go home")
	check(float(s.company.fame) == fame, "Viriato's own name does not grow by a fight he was not in")
	var again := Garrison.guards(s, "vau").size()
	Rome._soldiers(s, ctx, p, 0.25)
	check(Garrison.guards(s, "vau").size() == again, "it is fought once")
	# a handful against a column
	s = scene(8)
	Commands.station(s, ctx, "vau", some(s, 2))
	go(s, "ribeira")
	p = raided(s, 48, "punish")
	Rome._soldiers(s, ctx, p, 0.25)
	check(has(s, "garrison_hid") and Garrison.guards(s, "vau").size() == 2 and s.company.fallen.is_empty() and village(s).raid == null, "two men do not die for nothing against 48: they hide, and the raid has its way")
	# the wounded who were being nursed there
	s = scene(8)
	hurt(s, some(s, 1), 20.0)
	Commands.leave_wounded(s, ctx, "vau")
	Commands.station(s, ctx, "vau", some(s, 5))
	go(s, "ribeira")
	Rome._soldiers(s, ctx, raided(s, 30, "punish"), 0.25)
	check(everybody(s) == 19 and sound(s) == "", "a punished village: every man is alive, hurt or buried, once")


# ─────────────────────────── defending with Viriato ───────────────────────────

func _battle() -> void:
	for outcome in ["won", "lost"]:
		var s := scene(77 if outcome == "won" else 78)
		var v := village(s)
		v.posture = "comprometida"
		var men := some(s, 6)
		Commands.station(s, ctx, "vau", men)
		var kits := {}
		for w in Garrison.guards(s, "vau"): kits[w.id] = w.equipment.duplicate()
		var all := everybody(s)
		var marching: int = s.company.warriors.size()
		var req := Play.village(s, ctx, "tribute", 14 if outcome == "won" else 60, true, "vau")
		v.raid = {"by": "patrol_1", "kind": "tribute", "state": "coming", "since": s.hours}
		var there: Array = req.sides[0].warriors
		check(there.size() == marching + 6 and ids(there).size() == marching + 6, "%s: the garrison stands in Viriato's line (%d and 6)" % [outcome, marching])
		check(there.filter(func(w): return men.has(w.id)).all(func(w): return w.equipment.weapon.id == kits[w.id].weapon), "each with his own arms")
		s = reload(s)
		var sim := Play.battle(ctx, s.encounter.pending)
		check(sim.fighters.filter(func(f): return men.has(f.warrior_id)).size() == 6, "and all six are on the field")
		sim.dispose()
		var result: Dictionary = Play.play(ctx, s, s.encounter.pending, "fight").result
		var r := Encounters.apply(s, ctx, result)
		check(r.ok, "the result comes back (%s, %s)" % [result.outcome, r.why])
		var lived: Array = result.warriors.filter(func(w): return men.has(w.id) and w.status != "dead")
		check(Garrison.guards(s, "vau").size() == lived.size() and s.company.warriors.all(func(w): return not w.has("at")), "the %d who lived are back at their post, the others buried" % lived.size())
		check(lived.all(func(x): return is_equal_approx(float(Garrison.man(s, x.id).health), float(x.health_after))), "with the wounds they took")
		check(everybody(s) == all and sound(s) == "", "nobody is lost or doubled")
		var n := Garrison.guards(s, "vau").size()
		var fallen: int = s.company.fallen.size()
		for i in 60: WorldSim.step(s, ctx, 1)
		check(s.company.fallen.size() == fallen or not has(s, "garrison_held") and not has(s, "garrison_broken"), "and they do not fight it again behind his back")
		check(Garrison.guards(s, "vau").size() <= n, "no guard appears from nowhere")
		s = reload(s)
	var far := scene()
	Commands.station(far, ctx, "vau", some(far, 4))
	go(far, "ribeira")
	var req := Play.village(far, ctx, "tribute", 14, true, "ribeira")
	check(req.sides[0].warriors.size() == far.company.warriors.size(), "a garrison fights only where it is")


# ─────────────────────────── the villages together ───────────────────────────

func _network() -> void:
	var s := scene()
	s.war.came = true
	var without: Dictionary = War.resolve_of(s, ctx, "vau")
	Commands.station(s, ctx, "vau", some(s, 5))
	var with_men: Dictionary = War.resolve_of(s, ctx, "vau")
	check(int(with_men.score) == int(without.score) + 6 and int(with_men.need) == int(without.need), "guards give a village heart against the praetor (+%d)" % (int(with_men.score) - int(without.score)))
	go(s, "ribeira")
	Commands.station(s, ctx, "ribeira", some(s, 3))
	check(Garrison.guards(s, "vau").size() == 5 and Garrison.guards(s, "ribeira").size() == 3 and sound(s) == "", "two garrisons at once, every man in one place")
	for i in 24 * 20:
		if s.encounter.pending != null: s.encounter.pending = null
		WorldSim.step(s, ctx, 4)
		if sound(s) != "": break
	check(sound(s) == "", "twenty days on the world is still sound (%s)" % sound(s))
	var a := scene(9)
	var b := scene(9)
	for x in [a, b]:
		Commands.station(x, ctx, "vau", some(x, 5))
		go(x, "ribeira")
		raided(x, 24)
		for i in 200:
			if x.encounter.pending == null: WorldSim.step(x, ctx, 2)
	check(JSON.stringify(a) == JSON.stringify(b), "the same seed and orders give the same war")


func _words() -> void:
	var say := Strings.new()
	var bad := RegEx.create_from_string("(^| )[a-z]+\\.[a-z_.]+( |$)|\\{\\w+\\}")
	var s := scene(41)
	for loc in ["en", "pt-PT"]:
		say.locale = loc
		var said := PackedStringArray()
		for n in [1, 4]:
			for dead in [0, 2]:
				var a := {"id": "vau", "n": n, "names": "Boutio", "romans": 24, "hours": 8, "dead": dead, "hurt": 1, "young": 1, "saved": 80}
				for code in ["men_ready", "guards_unwelcome", "guards_starving", "garrison_attacked", "garrison_hid", "garrison_held", "garrison_broken", "posted", "called_back"]:
					said.append(say.chronicle(ctx, {"code": code, "args": a, "h": 0.0}))
		for key in ["not_here", "destroyed", "no_welcome", "under_raid", "garrison_full", "chief_stays", "unfit_guard", "invalid", "cannot_nurse", "no_road", "no_cover", "busy"]:
			said.append(say.t("err." + key))
		for key in ["log.posted", "log.relieved", "war.part.garrison", "cond.guarding", "cond.guarding.one"]:
			said.append(say.t(key, {"id": "Vau", "n": 3}))
		check(Array(said).all(func(x): return bad.search(x) == null and x != ""), "%s: every new sentence is whole %s" % [loc, Array(said).filter(func(x): return bad.search(x) != null)])
	check(say.chronicle(ctx, {"code": "posted", "args": {"id": "vau", "n": 1}, "h": 0.0}).begins_with("Um homem"), "one man is one man")
	await _alerts()
	await _windows()


## The alerts say what the company knows, and nothing else.
func _alerts() -> void:
	var s := scene(42)
	s.company.food = 200.0
	var keys := func() -> Array: return CampaignAlerts.now(s, ctx).map(func(a): return a.key)
	for id in s.intel.known: s.intel.known[id].h = -1.0
	check(keys.call().is_empty(), "a quiet day has no alerts %s" % str(keys.call()))
	s.company.food = 6.0
	check(keys.call().any(func(k): return k.begins_with("food")), "short of food")
	s.company.food = 200.0
	var p := Rome.party(s, "patrol_1")
	p.pos = [s.company.pos[0] + 1.0, s.company.pos[1]]
	check(keys.call().is_empty(), "a column nobody has seen is not announced")
	s.intel.known["patrol_1"] = {"h": float(s.hours), "men": 11, "pos": p.pos, "how": "seen", "goal": "patrol"}
	check(keys.call() == ["romans"] and CampaignAlerts.now(s, ctx)[0].args.men == 11, "one in sight is, with the men we counted")
	s.intel.known["patrol_1"].how = "rumour"
	check(keys.call().is_empty(), "one only heard of is not in sight")
	Commands.station(s, ctx, "vau", some(s, 3))
	go(s, "ribeira")
	raided(s, 24)
	var a: Array = CampaignAlerts.now(s, ctx)
	check(a.size() == 1 and a[0].key == "raid.garrison" and a[0].args.n == 3 and a[0].go == ["select", ["vau"]], "a village attacked with our men in it: how many, how long, and a way there %s" % str(a))
	s.intel.sites["vau"] = "unknown"
	check(not Exploration.knows(s, "vau") and CampaignAlerts.now(s, ctx).is_empty(), "nothing is said of a village we do not know")
	s = scene(43)
	s.company.food = 200.0
	for id in s.intel.known: s.intel.known[id].h = -1.0
	var w: Dictionary = s.company.warriors[4]
	w.health = 40.0
	Commands.leave_wounded(s, ctx, "vau", [w.id])
	go(s, "ribeira")
	w.health = 100.0
	check(CampaignAlerts.now(s, ctx).is_empty(), "a man who mends far away is not known to be up until word comes")
	Garrison.note(s, w)
	check(CampaignAlerts.now(s, ctx)[0].key == "ready.one" and CampaignAlerts.now(s, ctx)[0].go == ["villages", ["vau"]], "and then he is")


## The windows, through the real game root: what they show, what they order, what they never do.
func _windows() -> void:
	root.size = Vector2i(1600, 900)
	var g := GameRoot.new()
	g.micro = true
	g.save_path = "user://t_garrisons.save"
	g.autosave_path = "user://t_garrisons_auto.save"
	root.add_child(g)
	g.set_process(false)
	await process_frame
	g.strings.set_locale("en")
	g._start(scene(44))
	var s: Dictionary = g.state
	g.hud.refresh(0.0)
	g.hud.war.put_away()
	g.hud.refresh(0.0)
	var hud := g.hud
	var net: NetworkPanel = hud._villages
	for x in [["roster", hud._roster], ["stores", hud._roster], ["villages", net], ["journal", hud._journal]]:
		var b: Button = hud._nav.find_child("Nav_" + x[0], true, false)
		b.pressed.emit()
		hud.refresh(0.0)
		var lit: Array = hud._nav.get_children().filter(func(c): return c is Button and c.button_pressed)
		check(hud.window() == x[1] and lit.size() == 1 and lit[0].name == "Nav_" + x[0], "%s opens its window and its button stays lit" % x[0])
	hud._nav.find_child("Nav_journal", true, false).pressed.emit()
	hud.refresh(0.0)
	check(hud.window() == null, "the same button closes it")
	# what is dimmed says why
	s.company.pos = [ctx.region.site_pos("vau").x, ctx.region.site_pos("vau").y]
	hud.refresh(0.0)
	var why := Commands.ambush_why(s, ctx)
	var lie: Button = hud._field_row.find_child("Order_ambush", true, false)
	check(lie.disabled == (why != "") and (why == "" or g.strings.t("err." + why) in lie.tooltip_text), "an ambush that cannot be laid says why: %s" % lie.tooltip_text.replace("\n", " / "))
	# post, leave, recall by command, by choice and by hand
	s.company.warriors[5].health = 20.0
	var hurt: String = s.company.warriors[5].id
	var fit := some(s, 3)
	var digest := func() -> String: return str(SaveGame.normalize(g.state)).sha256_text()
	g._on_command("villages", ["vau"])
	hud.refresh(0.0)
	var was: String = digest.call()
	for id in fit + [hurt]: (net.find_child("Man_" + id, true, false) as Button).pressed.emit()
	check(net.pick.size() == 4 and digest.call() == was, "choosing men changes nothing")
	var post: Button = net.find_child("Post", true, false)
	var leave: Button = net.find_child("Leave", true, false)
	check("(3)" in post.text and "(1)" in leave.text and not post.disabled and not leave.disabled, "three can stand guard and one can stay to mend: %s, %s" % [post.text, leave.text])
	var size: int = s.company.warriors.size()
	post.pressed.emit()
	post.pressed.emit()
	check(Garrison.guards(s, "vau").size() == 3 and s.company.warriors.size() == size - 3 and sound(s) == "", "two quick clicks post them once")
	hud.refresh(0.0)
	(net.find_child("Man_" + hurt, true, false) as Button).pressed.emit() if not net.pick.has(hurt) else null
	(net.find_child("Man_" + fit[0], true, false) as Button).pressed.emit()
	check(net.pick.keys() == [fit[0]], "one list at a time")
	var d: Dictionary = {"wid": hurt, "side": "with"}
	check(net._takes(d, "there") and not net._takes(d, "with") and not net._takes({"wid": hurt}, "there"), "a man can be carried to the other list, not dropped on his own")
	net._carried(d, village(s))
	check(not Garrison.man(s, hurt).is_empty() and not Garrison.is_guard(Garrison.man(s, hurt)), "a hurt man carried across stays to mend")
	net._carried({"wid": fit[0], "side": "there"}, village(s))
	check(Garrison.man(s, fit[0]).is_empty() and Company.warrior(s, fit[0]).get("duty", "") == "" and sound(s) == "", "a guard carried back marches again")
	# from afar: the last word, not the truth, and no orders
	go(s, "ribeira")
	Garrison.man(s, hurt).health = 77.0
	hud.refresh(0.0)
	net.rebuild()
	await process_frame
	var line := net.find_child("Man_" + hurt, true, false).find_children("*", "Label", true, false).map(func(l): return l.text)
	check(line.has("20") and not line.has("77") and net.find_child("Post", true, false) == null and (net.find_child("Man_" + hurt, true, false) as Button).disabled, "far away he is as he was last heard of, and takes no orders %s" % str(line))
	g._on_command("roster", ["away"])
	hud.refresh(0.0)
	await process_frame
	check(hud._roster.find_child("Away_" + hurt, true, false) != null and hud._roster.find_child("Away_" + fit[1], true, false) != null and hud._roster.find_child("Away_" + fit[0], true, false) == null, "the company window lists who is away and only them")
	check(("Company %d" % s.company.warriors.size()) in hud._chips.men.text, "and the bar counts only who marches: " + hud._chips.men.text)
	g._on_command("villages", ["ribeira"])
	hud.refresh(0.0)
	check(not net.find_children("*", "Label", true, false).any(func(l): return l.text.begins_with("Marching with you: 0")), "at Ribeira it is Ribeira's list")
	g.queue_free()
	await process_frame
