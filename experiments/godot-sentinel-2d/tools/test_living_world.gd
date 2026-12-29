extends SceneTree
## R6A: the game of the country and the men who go after it, the bandits and the travellers: that they live by the rules, that
## nothing is made out of nothing, and that a save brings back the same world.
##   godot --headless --path . -s res://tools/test_living_world.gd [-- --part=game|hunt|bands|contact|battle|talk|save|words|screen]

const Play := preload("res://tools/play_places.gd")
const Perf := preload("res://tools/perf_battle.gd")
const WOODS := Vector2(4.5, 1.5)     # deer and boar
const FIELD := Vector2(3.5, 5.5)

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
	for t in [["game", _game], ["hunt", _hunt], ["bands", _bands], ["contact", _contact], ["battle", _battle], ["talk", _talk], ["save", _save], ["words", _words], ["screen", _screen]]:
		if part in ["", t[0]]:
			print("\n" + str(t[0]))
			await t[1].call()
	print("\nLIVING WORLD: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


# ─────────────────────────── the scene ───────────────────────────

## A morning with nobody else about, the company at `at`.
func scene(seed := 5, at := WOODS) -> Dictionary:
	var s := WorldGen.new_campaign(seed, ctx)
	for x in s.romans: x.active = false
	for b in s.bands: b.active = false
	s.bands_pool = 0
	s.company.pos = [at.x, at.y]
	s.company.path = []
	s.company.food = 40.0
	while Clock.hour_of(s.hours) != 9: WorldSim.step(s, ctx, 1)
	Hunting.read_signs(s, ctx)
	return s


func here(s: Dictionary) -> Vector2i:
	return Hunting.ground_of(ctx, Vision.company_pos(s))


func best(s: Dictionary, kind: String, n: int) -> Array:
	return Hunting.hunters(s, ctx, kind).slice(0, n).map(func(w): return w.id)


## Nobody comes, and the war does not end: what is being looked at is the land.
func alone(s: Dictionary) -> void:
	for x in s.romans + s.bands: x.active = false
	s.encounter.pending = null
	s.over = null


func until_back(s: Dictionary, quiet := false) -> Dictionary:
	var guard := 0
	while not Hunting.away(s).is_empty() and guard < 100:
		if quiet: alone(s)
		WorldSim.step(s, ctx, 1)
		guard += 1
	return s.company.get("hunted_last", {})


func digest(s: Dictionary) -> String:
	return str(SaveGame.normalize(s)).sha256_text()


## A band of `men` with real arms beside the company.
func band(s: Dictionary, men: int, at: Vector2, robbed := []) -> Dictionary:
	var b: Dictionary = s.bands[0]
	b.merge({"active": true, "men": men, "arms": range(men).map(func(i): return ["lanca", "falcata", "funda", "azagaia"][i % 4]), "robbed": robbed, "pos": [at.x, at.y], "path": [], "truce": 0.0,
		"food": 5.0, "goal": {"kind": "lair", "until": float(s.hours) + 90.0}}, true)
	return b


func men_of_the_hills(s: Dictionary) -> int:
	return int(s.bands_pool) + s.bands.filter(func(b): return b.kind == "bandit" and b.active).reduce(func(n, b): return n + int(b.men), 0)


## Walks into the band and opens the card.
func meet(s: Dictionary, b: Dictionary) -> bool:
	Vision.update_intel(s, ctx)
	Commands.follow(s, ctx, b.id)
	for i in 80:
		if s.encounter.pending != null: break
		if s.company.target == null: Commands.follow(s, ctx, b.id)
		WorldSim.step(s, ctx, 1)
	return s.encounter.pending != null


# ─────────────────────────── the game ───────────────────────────

func _game() -> void:
	var s := scene()
	var r: Dictionary = ctx.rules.hunting
	var side := int(r.ground_km)
	var most := {}
	var where := {}
	for y in ceili(ctx.region.height / float(side)):
		for x in ceili(ctx.region.width / float(side)):
			for k in r.species:
				var n := Hunting.full(ctx, Vector2i(x, y), k)
				most[k] = float(most.get(k, 0.0)) + n
				if n > float(where.get(k, [0.0])[0]): where[k] = [n, Vector2i(x, y)]
	check(most.values().all(func(n): return n > 2.0) and where.hare[1] != where.deer[1], "each kind lives somewhere, and not all in the same place: %s" % str(where))
	var woods := 0
	var open := 0
	for cy in range(where.deer[1].y * side, (where.deer[1].y + 1) * side):
		for cx in range(where.deer[1].x * side, (where.deer[1].x + 1) * side):
			var k := ctx.region.kind_at(Vector2i(cx, cy))
			woods += int(k in ["forest", "hills", "refuge"])
			open += int(k == "plain")
	check(woods > open, "deer are where the woods are: %d cells of cover, %d open" % [woods, open])
	check(digest(scene(9)) == digest(scene(9)), "the same seed gives the same country")
	var g := here(s)
	var full := Hunting.stock(s, ctx, g, "deer")
	var was := digest(s)
	for i in 50:
		Hunting.level(s, ctx, g, "deer")
		Hunting.outlook(s, ctx, "deer", best(s, "deer", 4))
		Hunting.why_not(s, ctx, "deer", best(s, "deer", 4))
	check(digest(s) == was, "looking changes nothing")
	var bad := 0
	for part in 40:     # what the signs call few can always be found
		var t := s.duplicate(true)
		Hunting._take(t, ctx, g, "deer", full * part / 40.0)
		if (Hunting.level(t, ctx, g, "deer") == "none") != (float(Hunting.chances(t, ctx, "deer", best(t, "deer", 4)).find) == 0.0): bad += 1
	check(bad == 0, "signs and chances agree at every number of deer")
	Hunting._take(s, ctx, g, "deer", full)
	var hares := Hunting.stock(s, ctx, g, "hare")
	check(Hunting.stock(s, ctx, g, "deer") == 0.0 and Hunting.level(s, ctx, g, "deer") == "none" and hares == Hunting.full(ctx, g, "hare"), "deer hunted out, hares untouched")
	check(Hunting.stock(s, ctx, g + Vector2i(1, 0), "deer") == Hunting.full(ctx, g + Vector2i(1, 0), "deer"), "and the next ground is as it was")
	s.hours = float(s.hours) + 24.0 * float(r.recover_days) / 2.0
	var half := Hunting.stock(s, ctx, g, "deer")
	check(absf(half - full / 2.0) < 0.01, "half of them back in half the time: %.1f of %.1f" % [half, full])
	Hunting._take(s, ctx, g, "hare", 1.0)
	check(absf(Hunting.stock(s, ctx, g, "deer") - half) < 0.01, "a hare taken does not bring back a deer")
	s.hours = float(s.hours) + 24.0 * float(r.recover_days)
	check(Hunting.stock(s, ctx, g, "deer") == full, "and never more than the land holds")
	# what the company knows is what it read there, that day
	s = scene()
	check(s.intel.game.has(Hunting.key(here(s))), "the ground under our feet is read")
	var far := Hunting.key(Vector2i(4, 3))
	check(not s.intel.game.has(far), "one never visited is not")
	Hunting._take(s, ctx, here(s), "deer", 99.0)
	var old: String = s.intel.game[Hunting.key(here(s))].deer
	s.company.pos = [ctx.region.site_pos("vau").x, ctx.region.site_pos("vau").y]
	var k0 := Hunting.key(Hunting.ground_of(ctx, WOODS))
	for w in s.company.warriors:     # nobody here reads tracks from afar
		w.archetype = "chefe" if w.archetype == "chefe" else "espadeiro"
		w.trait = ""
	Hunting.read_signs(s, ctx)
	check(s.intel.game[k0].deer == old, "from afar it is remembered as it was seen: %s" % old)


# ─────────────────────────── the hunt ───────────────────────────

func _hunt() -> void:
	var s := scene()
	var c: Dictionary = s.company
	var men := best(s, "deer", 4)
	check(Hunting.why_not(s, ctx, "deer", men) == "", "four men may go")
	check(Hunting.why_not(s, ctx, "deer", []) == "no_hunters" and Hunting.why_not(s, ctx, "deer", best(s, "deer", 7)) == "too_many_hunters" and Hunting.why_not(s, ctx, "wolf", men) == "unknown"
		and Hunting.why_not(s, ctx, "deer", [men[0], men[0]]) != "", "nobody, seven, wolves and the same man twice may not")
	var chief: Dictionary = c.warriors.filter(func(w): return w.archetype == "chefe")[0]
	check(Hunting.why_not(s, ctx, "deer", [chief.id]) == "man_hurt" and not best(s, "deer", 99).has(chief.id), "Viriato stays")
	var hurt: Dictionary = Company.warrior(s, men[0])
	hurt.health = 30.0
	check(Hunting.why_not(s, ctx, "deer", men) == "man_hurt", "a badly hurt man does not go")
	hurt.health = 100.0
	var night: Dictionary = s.duplicate(true)
	while not Clock.is_night(ctx, float(night.hours)): night.hours = float(night.hours) + 0.25
	check(Hunting.why_not(night, ctx, "deer", men) == "too_dark", "nor anybody in the dark")
	# who is better at it
	var with_javelin: Array = c.warriors.filter(func(w): return Company.weapon_class(w, ctx.rules, s) == "javelin")
	var with_sword: Array = c.warriors.filter(func(w): return w.archetype != "chefe" and Company.weapon_class(w, ctx.rules, s) == "sword")
	check(Hunting.skill(s, ctx, with_javelin[0], "deer") > Hunting.skill(s, ctx, with_sword[0], "deer") * 2.0, "a javelin is worth more than a sword against a deer")
	var one := Hunting.chances(s, ctx, "deer", men.slice(0, 1))
	var four := Hunting.chances(s, ctx, "deer", men)
	check(float(four.kill) > float(one.kill), "four bring down more than one: %.2f, %.2f" % [four.kill, one.kill])
	var poor := Hunting.chances(s, ctx, "deer", with_sword.slice(0, 4).map(func(w): return w.id))
	check(float(four.find) > float(poor.find), "scouts find what others walk past: %.2f, %.2f" % [four.find, poor.find])
	# out: time, food, and nothing else meanwhile
	var h := float(s.hours)
	var food := float(c.food)
	check(Commands.hunt(s, ctx, "deer", men).ok and Hunting.away(s) == men, "sent out")
	check(not Commands.hunt(s, ctx, "hare", best(s, "hare", 2)).ok, "one hunt at a time")
	var stood := Vision.company_pos(s)
	check(Commands.train(s, ctx).why == "busy" and Commands.make(s, ctx, "stakes").why == "busy" and not Commands.ambush(s, ctx).ok, "the company neither drills, builds nor lies in ambush meanwhile")
	Commands.move_to(s, ctx, FIELD)
	WorldSim.step(s, ctx, 4)
	check(Vision.company_pos(s) == stood and Hunting.away(s) == men, "nor marches off without them")
	Commands.halt(s)
	check(Commands.equip(s, ctx, men[0], s.company.items[0].id).why == "man_away" and Commands.unequip(s, men[0], s.company.warriors.filter(func(w): return w.id == men[0])[0].equipment.keys().filter(func(k): return str(Company.warrior(s, men[0]).equipment[k]) != "")[0]).why == "man_away", "nor are their arms touched")
	var strong := Outlaws.strength(s, ctx)
	check(strong == Company.fit_count(s, ctx) - 4, "bandits count only who is here: %d" % strong)
	var last := until_back(s)
	check(absf(float(s.hours) - h - 5.0) <= 0.25 and float(last.h) == float(s.hours), "back five hours later")
	check(float(last.food) == float(last.killed) * 3.0 and float(c.food) == food + float(last.food), "%d deer, %.1f rations in the stores" % [last.killed, last.food])
	# what a hunt ends in, over many, and that the land pays for all of it
	var ends := {}
	var brought := 0
	var gored := 0
	for seed in 160:
		var t := scene(seed) if seed < 8 else s.duplicate(true)
		if seed >= 8:
			t.rng = SimRng.holder(seed * 7919).rng
			t.company.food = 40.0
		var kind: String = ["deer", "boar"][seed % 2]
		var g := here(t)
		var before := Hunting.stock(t, ctx, g, kind)
		if not Commands.hunt(t, ctx, kind, best(t, kind, [2, 4, 6][seed % 3])).ok: continue
		var l := until_back(t)
		ends[l.outcome] = int(ends.get(l.outcome, 0)) + 1
		brought += int(l.killed)
		if absf(before - Hunting.stock(t, ctx, g, kind) - float(l.killed)) > 0.05: ends["wrong"] = [before, l.killed]
		gored += l.hurt.size()
		if kind == "deer" and not l.hurt.is_empty(): ends["wrong"] = "deer"
		for x in l.hurt:
			var w := Company.warrior(t, x.id)
			if w.is_empty() or float(w.health) < 19.9 or not w.service.log.any(func(e): return e.c == "gored"): ends["wrong"] = "man"
	check(["good", "partial", "escaped", "none"].all(func(k): return ends.has(k)) and not ends.has("wrong"), "hunts end in every way, and what is brought is gone from the land: %s, %d animals" % [str(ends), brought])
	check(gored > 0 and gored < 60, "boars hurt men and kill none: %d" % gored)
	# called back
	s = scene()
	Commands.hunt(s, ctx, "deer", best(s, "deer", 4))
	var stock := Hunting.stock(s, ctx, here(s), "deer")
	WorldSim.step(s, ctx, 4)
	check(Commands.end_hunt(s, ctx).ok and Hunting.away(s).is_empty() and Hunting.stock(s, ctx, here(s), "deer") >= stock, "called back with nothing, and nothing gone from the land")
	check(not s.company.has("hunted_last"), "and no result")
	WorldSim.step(s, ctx, 5)
	check(Commands.move_to(s, ctx, FIELD).ok, "an hour later the company can march")
	# a fight while they are out is fought without them
	s = scene(5, FIELD)
	var out: Array = best(s, "hare", 3)
	check(Commands.hunt(s, ctx, "hare", out).ok, "three after hares")
	var p := Rome.party(s, "patrol_1")
	p.active = true
	p.men = 14
	p.pos = [FIELD.x + 0.4, FIELD.y]
	Rome.set_goal(p, {"kind": "pursue"})
	var guard := 0
	while s.encounter.pending == null and guard < 8:
		p.path = [[FIELD.x, FIELD.y]]
		WorldSim.step(s, ctx, 1)
		guard += 1
	var req: Variant = s.encounter.pending
	check(req != null and out.all(func(id): return not req.sides[0].warriors.any(func(w): return w.id == id)), "a patrol comes, and the hunters are not in the line")
	if req != null:
		check(req.sides[0].warriors.size() == s.company.warriors.size() - 3 and Hunting.away(s).is_empty(), "the hunt ends there")
		var res: Dictionary = TestTacticalAdapter.new(ctx.rules).resolve(req)
		check(Encounters.apply(s, ctx, res).ok and out.all(func(id): return float(Company.warrior(s, id).health) == 100.0), "and nothing happens to them")
	# a company cannot live on one ground: the first week feeds it, the third does not
	s = scene(12)
	var got := [0.0, 0.0, 0.0]
	var ate := [0.0, 0.0, 0.0]
	for d in 24:
		var f := float(s.company.food)
		var gain := 0.0
		for k in ["deer", "boar", "hare"]:
			if Commands.hunt(s, ctx, k, best(s, k, 6)).ok: gain += float(until_back(s, true).food)
		for hour in [0, 8]:
			while Clock.hour_of(s.hours) != hour:
				alone(s)
				WorldSim.step(s, ctx, 1)
		got[d / 8] += gain
		ate[d / 8] += f + gain - float(s.company.food)
		s.company.food = 40.0
	check(got[0] >= ate[0] * 0.8 and got[2] < ate[2] * 0.6, "nothing but hunting one ground: %.0f, %.0f, %.0f rations in three spells of eight days, %.0f eaten in each" % [got[0], got[1], got[2], ate[2]])


# ─────────────────────────── the bands ───────────────────────────

func _bands() -> void:
	var s := WorldGen.new_campaign(5, ctx)
	check(s.bands.size() == 1 and s.bands[0].arms.size() == int(s.bands[0].men) and men_of_the_hills(s) == int(ctx.rules.outlaws.pool), "one band to begin with, out of the men there are")
	check(["romans"].all(func(k): return not s[k].any(func(x): return Outlaws.is_band(x))), "they are not Romans")
	for x in s.romans: x.active = false
	# they live while nobody looks: twenty days with the company far from everything
	var places := {}
	var kinds := {}
	var robbed := false
	var most := 0
	var jump := 0.0
	var on_bad := false
	var start := men_of_the_hills(s)
	for i in 96 * 20:
		var at := {}
		for b in s.bands: at[b.id] = Rome.pos_of(b)
		s.company.food = 40.0
		WorldSim.step(s, ctx, 1)
		if s.encounter.pending != null: Encounters.withdraw(s, ctx)
		for b in s.bands:
			if not b.active: continue
			kinds[b.kind + "/" + str(b.goal.kind)] = true
			if b.kind == "bandit": places[Region.cell_of(Rome.pos_of(b))] = true
			if at.has(b.id): jump = maxf(jump, at[b.id].distance_to(Rome.pos_of(b)))
			on_bad = on_bad or not ctx.region.passable(Region.cell_of(Rome.pos_of(b)))
			robbed = robbed or not b.robbed.is_empty()
			if b.kind == "bandit" and b.arms.size() != int(b.men): on_bad = true
		most = maxi(most, s.bands.filter(func(b): return b.active and b.kind == "bandit").size())
	check(places.size() >= 8 and jump < 1.6 and not on_bad, "they go about, on foot, over ground a man can cross: %d places, %.2f km a step at most" % [places.size(), jump])
	check(kinds.size() >= 5 and robbed, "with purposes of their own: %s" % str(kinds.keys()))
	check(most <= int(ctx.rules.outlaws.most), "never more than %d bands" % int(ctx.rules.outlaws.most))
	check(men_of_the_hills(s) <= start, "and no men out of nowhere: %d at first, %d now" % [start, men_of_the_hills(s)])
	var a := WorldGen.new_campaign(31, ctx)
	var b2 := WorldGen.new_campaign(31, ctx)
	WorldSim.step(a, ctx, 700)
	for i in 700: WorldSim.step(b2, ctx, 1)
	check(digest(a) == digest(b2), "the same seed lives the same week")
	# what a theft takes from a village is what the band has
	s = scene()
	var v := Settlements.by_id(s, "vau")
	var b := band(s, 12, ctx.region.site_pos("vau"))
	b.food = 0.0
	v.food = 100.0
	Outlaws._steal(s, ctx, b, "vau")
	check(100.0 - float(v.food) == float(b.food) and float(b.food) > 0.0 and b.robbed == ["vau"], "stolen once: %.0f rations" % b.food)
	check(s.intel.known.get(b.id, {}).get("how", "") == "rumour", "and Vau, which deals with us, tells which way they went")
	var left := float(v.food)
	b.food = 0.0
	b.goal = {"kind": "lair", "until": 0.0}
	Outlaws._next(s, ctx, b)
	check(b.goal.get("village", "") != "vau" and float(v.food) == left, "and not the same village the next day")
	s.company.pos = [ctx.region.site_pos("ribeira").x, ctx.region.site_pos("ribeira").y]
	v.trust = 80.0
	var g := scene()
	# fear and daring
	b = band(g, 8, WOODS + Vector2(1.0, 0.0))
	check(Outlaws._threat(g, ctx, b) != Vector2.INF and not Outlaws._dares(g, ctx, b), "eight run from nineteen")
	b = band(g, 24, WOODS + Vector2(1.0, 0.0))
	check(Outlaws._threat(g, ctx, b) == Vector2.INF and Outlaws._dares(g, ctx, b), "twenty-four do not")
	b.truce = float(g.hours) + 5.0
	check(not Outlaws._dares(g, ctx, b), "unless they took a promise")
	b.truce = 0.0
	var pt := Rome.party(g, "patrol_1")
	pt.merge({"active": true, "men": 30, "pos": [WOODS.x + 1.5, WOODS.y]}, true)
	check(Outlaws._threat(g, ctx, b) != Vector2.INF, "and everybody runs from thirty Romans")
	# the pool is all there is
	s = scene()
	s.bands_pool = 9
	for b3 in s.bands: b3.active = false
	s.bands = []
	s.bands_day = 0
	Outlaws.day(s, ctx)
	var made: int = s.bands.filter(func(x): return x.kind == "bandit").reduce(func(n, x): return n + int(x.men), 0)
	check(made + int(s.bands_pool) == 9, "nine homeless men make a band of nine: %d and %d" % [made, s.bands_pool])
	s.bands = []
	s.bands_pool = 3
	for i in 30:
		s.hours = float(s.hours) + 24.0
		Outlaws.day(s, ctx)
	check(s.bands.all(func(x): return x.kind == "travellers"), "three do not, however long one waits")


# ─────────────────────────── meeting them ───────────────────────────

func _contact() -> void:
	var s := scene(5, FIELD)
	var b := band(s, 14, Vector2(5.5, 6.5))
	check(meet(s, b), "chased, they are caught")
	var req: Dictionary = s.encounter.pending
	check(req.sides[1].source.kind == "bandit" and req.sides[1].arms.size() == 14 and req.initiative == "player", "the card is about bandits")
	check(req.sides[1].groups.all(func(g): return g.role in ["espadeiro", "lanceiro", "fundeiro"]) and req.sides[1].groups.reduce(func(n, g): return n + int(g.men), 0) == 14, "with the arms they carry: %s" % str(req.sides[1].groups))
	var att := float(s.rome.attention)
	check(Encounters.withdraw(s, ctx).ok and s.encounter.pending == null and float(s.rome.attention) == att, "one can walk away, and Rome hears nothing")
	# nobody is stopped by a band that wants nothing of him
	s = scene(6, FIELD)
	b = band(s, 14, FIELD + Vector2(0.3, 0.0))
	b.truce = float(s.hours) + 90.0
	WorldSim.step(s, ctx, 4)
	check(s.encounter.pending == null, "a band under truce beside us opens no fight")
	# the weak are attacked
	s = scene(7, Vector2(5.5, 6.5))
	s.company.warriors = s.company.warriors.slice(0, 7)
	b = band(s, 16, Vector2(5.5, 7.9))
	b.goal = {"kind": "lair", "until": 0.0}
	for i in 40:
		if s.encounter.pending == null: WorldSim.step(s, ctx, 1)
	check(s.encounter.pending != null and s.encounter.pending.sides[1].source.id == b.id and s.encounter.pending.initiative == "roman", "sixteen come for seven")
	# travellers are never a battle
	s = scene(8, FIELD)
	Outlaws._set_out(s, ctx, 700)
	var t: Dictionary = s.bands[-1]
	t.pos = [FIELD.x, FIELD.y]
	WorldSim.step(s, ctx, 2)
	check(s.encounter.pending == null, "nobody fights travellers")


# ─────────────────────────── the battle ───────────────────────────

func _battle() -> void:
	for seed in [1, 2, 3]:
		var s := scene(seed, FIELD)
		var men: int = [9, 15, 20][seed - 1]
		var b := band(s, men, Vector2(5.5, 6.5), ["vau"])
		if not meet(s, b):
			check(false, "met")
			continue
		var req: Dictionary = s.encounter.pending
		var arms: Array = b.arms.duplicate()
		var stores := float(b.food)
		var food := float(s.company.food)
		var pool := men_of_the_hills(s)
		var trust := float(Settlements.by_id(s, "vau").trust)
		var made := BattlefieldGenerator.generate(BattlefieldGenerator.spec_of(req))
		var sim := HybridSim.new(made.map, Nav2D.new(made.map))
		var to := HybridCampaignAdapter.to_encounter(req, ctx.rules, made.encounter)
		check(sim.start_encounter(to.encounter, HybridSim.ControlMode.MODE_A_TACTICAL, seed).ok and sim.wild and int(sim.stats.rom_alive) == men, "%d bandits on made ground" % men)
		check(sim.rom_squads.all(func(q): return q.members.size() <= 8 or q.role == "fundeiro") and not sim.fighters.any(func(f): return f.side == "rom" and (f.is_officer or not map_ok(sim, f))), "in knots, with no centurion, on ground they can stand on")
		var t := 0
		while not sim.ended and t < 60 * 200:
			if t % 90 == 0:
				var idle: Array = (sim.lus_squads + [sim.hero_squad]).filter(func(q): return q.order in ["defend", "follow"] and q.alive_count() > 0 and not sim.in_melee(q))
				if not idle.is_empty(): sim.cmd_attack_nearest(idle)
			sim.step()
			t += 1
		var res := HybridCampaignAdapter.to_result(sim, req, ctx.rules)
		check(sim.ended and Encounters.validate(s, res) == "", "it ends (%s, %d s, %d of them dead) and the result is sound: %s" % [sim.stats.verdict, int(sim.sim_time), sim.stats.rom_dead, Encounters.validate(s, res)])
		var bad: Dictionary = res.duplicate(true)
		bad.loot = [{"kind": "gladius"}]
		check(Encounters.validate(s, bad) != "", "a Roman sword is refused among the spoils of men who had none")
		var kit: int = s.company.items.size()
		check(Encounters.apply(s, ctx, res).ok, "applied")
		check(not Encounters.apply(s, ctx, res).ok or float(s.company.food) <= food + stores, "and not twice")
		var won: bool = res.outcome == "vitoria"
		check(s.company.items.size() - kit == res.loot.size() and res.loot.all(func(l): return arms.has(l.kind)), "arms picked up: %s" % str(res.loot.map(func(l): return l.kind)))
		check(float(s.company.food) <= food + stores, "food at most what they had")
		var dead: int = res.roman_groups.reduce(func(n, g): return n + int(g.dead), 0)
		check(men_of_the_hills(s) == pool - dead, "%d men of the hills fewer, no more and no less" % dead)
		var sons: int = res.warriors.filter(func(w): return w.status == "dead" and s.company.fallen.any(func(f): return f.id == w.id and f.get("origin", "") == "vau")).size()
		if won: check(float(Settlements.by_id(s, "vau").trust) > trust + sons * float(ctx.campaign.death_trust), "Vau, which they had robbed, thinks better of us (but for %d sons lost)" % sons)
		check(float(s.rome.attention) <= 100.0 and not s.chronicle.any(func(e): return str(e.code).begins_with("rome_lost")), "Rome lost nobody")
		var fights: int = s.encounter.receipts.size()
		for i in 60:
			s.company.food = 40.0
			WorldSim.step(s, ctx, 1)
		check(s.encounter.receipts.size() == fights and s.encounter.pending == null, "and they are not fought again")
		sim.dispose()


func map_ok(sim: HybridSim, f: HybridSim.Fighter) -> bool:
	return sim.map.passable(f.pos)


# ─────────────────────────── talk ───────────────────────────

func _talk() -> void:
	for how in ["pay", "silver", "warn", "join"]:
		var s := scene(5, FIELD)
		var b := band(s, 11, Vector2(5.5, 6.5), ["ribeira"])
		s.company.fame = 20.0
		s.company.silver = 30
		if not meet(s, b):
			check(false, "met")
			continue
		var food := float(s.company.food) + float(b.food)
		var men: int = s.company.warriors.size() + int(b.men)
		var kit: int = s.company.items.filter(func(it): return it.kind in ["lanca", "falcata", "funda", "azagaia"]).size() + b.arms.size()
		var trust := float(Settlements.by_id(s, "ribeira").trust)
		var r := Commands.settle(s, ctx, how)
		check(r.ok and s.encounter.pending == null and s.encounter.receipts.values()[-1].outcome == "settled", "%s: settled without a blow" % how)
		check(not Commands.settle(s, ctx, how).ok, "once")
		check(absf(float(s.company.food) + float(b.food) - food) < 0.01 and s.company.warriors.size() + int(b.men) == men, "food and men only change hands")
		check(s.company.items.filter(func(it): return it.kind in ["lanca", "falcata", "funda", "azagaia"]).size() + b.arms.size() == kit, "and so do arms")
		check(float(b.truce) > float(s.hours), "they keep away")
		match how:
			"silver": check(int(b.silver) + int(s.company.silver) == 30, "the silver is theirs now, and can be won back")
			"join":
				check(float(Settlements.by_id(s, "ribeira").trust) < trust, "Ribeira sees who marches with us")
				var new: Array = s.company.warriors.filter(func(w): return w.origin == "hills")
				check(new.size() == 4 and new.all(func(w): return Company.weapon_class(w, ctx.rules, s) != "" and float(w.loyalty) < 40.0), "four men with their own arms and little loyalty")
		for i in 40: WorldSim.step(s, ctx, 1)
		check(s.encounter.pending == null, "and nothing follows")
	var s := scene(5, FIELD)
	var b := band(s, 17, Vector2(5.5, 6.5))
	s.company.fame = 0.0
	s.company.food = 1.0
	s.company.silver = 0
	meet(s, b)
	var t := Outlaws.terms(s, ctx, b)
	check([t.pay.why, t.silver.why, t.warn.why, t.join.why] == ["no_food", "no_silver", "not_afraid", "little_fame"], "with nothing to give, nothing to say: %s" % str(t))
	var was := digest(s)
	check(["pay", "silver", "warn", "join", "x"].all(func(h): return not Commands.settle(s, ctx, h).ok) and digest(s) == was, "and refusals change nothing")
	# travellers
	s = scene(9, FIELD)
	Outlaws._set_out(s, ctx, 700)
	var p: Dictionary = s.bands[-1]
	var from := Settlements.by_id(s, p.from)
	check(p.kind == "travellers" and p.from != p.to and not from.is_empty(), "travellers leave a village for another")
	check(not Commands.greet(s, ctx, "ask").ok or Rome.pos_of(p).distance_to(FIELD) <= 1.2, "one speaks only with whom one meets")
	p.pos = [FIELD.x, FIELD.y]
	var pt := Rome.party(s, "patrol_1")
	pt.merge({"active": true, "men": 12, "pos": [FIELD.x + 4.5, FIELD.y]}, true)
	s.intel.known.erase("patrol_1")
	var ask: Dictionary = s.duplicate(true)
	var r := Commands.greet(ask, ctx, "ask")
	check(r.ok and r.told == "patrol_1" and ask.intel.known.patrol_1.how == "rumour" and float(ask.company.food) == float(s.company.food), "asked, they tell of the patrol they passed")
	check(not Commands.greet(ask, ctx, "give").ok, "one word with each")
	r = Commands.greet(s, ctx, "give")
	check(r.ok and float(p.food) == 5.0, "given two rations")
	var to := Settlements.by_id(s, p.to)
	var trust := float(to.trust)
	pt.active = false
	for i in 200:
		if p.active: WorldSim.step(s, ctx, 1)
	check(not p.active and float(to.trust) >= trust + 2.0 and s.chronicle.any(func(e): return e.code == "travellers_arrived"), "where they arrive people hear of it")


# ─────────────────────────── the save ───────────────────────────

func _save() -> void:
	var s := scene()
	Hunting._take(s, ctx, here(s), "boar", 1.0)
	Commands.hunt(s, ctx, "deer", best(s, "deer", 4))
	s.bands[0].active = true
	WorldSim.step(s, ctx, 3)
	var back := SaveGame.deserialize(SaveGame.serialize(s), ctx)
	var t: Dictionary = back.get("state", back)
	check(digest(t) == digest(s), "wildlife, hunters and bands read back as they were")
	WorldSim.step(s, ctx, 300)
	WorldSim.step(t, ctx, 300)
	check(digest(t) == digest(s) and s.company.hunted_last == t.company.hunted_last, "and go on to the same three days: loading does not throw the dice again")
	# a battle with bandits waiting
	s = scene(5, FIELD)
	meet(s, band(s, 14, Vector2(5.5, 6.5)))
	back = SaveGame.deserialize(SaveGame.serialize(s), ctx)
	t = back.get("state", back)
	check(digest(t) == digest(s) and Commands.settle(t, ctx, "pay").ok, "a band met is still there after loading")
	# a campaign from before this version
	s = WorldGen.new_campaign(5, ctx)
	for k in ["bands", "bands_pool", "bands_next", "bands_day", "bands_rng", "bands_stole", "bands_burnt", "game"]: s.erase(k)
	s.intel.erase("game")
	s.intel.erase("game_at")
	s.company.erase("hunt")
	back = SaveGame.deserialize(SaveGame.serialize(s), ctx)
	t = back.get("state", back)
	check(t.has("bands") and t.bands.size() == 1 and t.intel.has("game"), "an older campaign opens with hills that are not empty")
	WorldSim.step(t, ctx, 96)
	check(t.hours > s.hours, "and goes on")
	var plain := SimContext.load_from()
	var old := WorldGen.new_campaign(5, plain)
	WorldSim.step(old, plain, 200)
	check(not old.has("bands") and not old.has("game") and not Hunting.on(plain), "the older world has neither")


# ─────────────────────────── words and windows ───────────────────────────

func _words() -> void:
	var say := Strings.new()
	var bad := RegEx.create_from_string("(^| )[a-z]+\\.[a-z_.]+( |$)|\\{\\w+\\}")
	var s := scene()
	s.company.food = 200.0
	check(not CampaignAlerts.now(s, ctx).any(func(a): return a.key == "game"), "with food for weeks nobody speaks of hunting")
	s.company.food = 6.0
	var a0: Array = CampaignAlerts.now(s, ctx).filter(func(a): return a.key == "game")
	check(a0.size() == 1 and a0[0].go == ["hunt", []] and CampaignAlerts.say(a0[0], say, ctx) != "", "hungry in good woods, an alert opens the hunt: %s" % str(a0))
	for loc in ["en", "pt-PT"]:
		say.locale = loc
		var said := []
		for n in [1, 3]:
			var a := {"game": "deer", "n": n, "food": 3, "men": 4, "name": "Boutio", "id": "vau", "from": "vau", "by": "bandits_1"}
			for code in ["game_signs", "hunt_good", "hunt_partial", "hunt_escaped", "hunt_none", "hunt_called", "hunter_hurt", "bandits_stole", "travellers_robbed", "convoy_robbed_by", "travellers_arrived",
					"travellers_told", "travellers_nothing", "band_broken", "band_pay", "band_silver", "band_warn", "band_join"]:
				said.append(say.chronicle(ctx, {"code": code, "args": a, "h": 0.0}))
		for why in ["unknown", "busy", "too_dark", "hunted", "no_game", "no_hunters", "too_many_hunters", "man_hurt", "man_away", "not_afraid", "little_fame", "no_food", "no_silver", "nobody"]:
			said.append(say.t("err." + why))
		for id in ["bandits_1", "travellers_700"]: said.append(say.name_of(ctx, id))
		said.append(say.t("log.gored", {"game": "boar"}))
		said.append(say.t("outcome.settled"))
		check(said.all(func(x): return x != "" and bad.search(x) == null), "%s: every new sentence is whole %s" % [loc, said.filter(func(x): return x == "" or bad.search(x) != null)])
	say.locale = "en"
	check("1 red deer: +3 food" in say.chronicle(ctx, {"code": "hunt_good", "args": {"game": "deer", "n": 1, "food": 3, "men": 4}, "h": 0.0}), "one deer")
	check("1 hare:" in say.chronicle(ctx, {"code": "hunt_good", "args": {"game": "hare", "n": 1, "food": 0, "men": 4}, "h": 0.0}), "one hare")


func _screen() -> void:
	root.size = Vector2i(1600, 900)
	var g := GameRoot.new()
	g.micro = true
	g.save_path = "user://t_living.save"
	g.autosave_path = "user://t_living_auto.save"
	root.add_child(g)
	g.set_process(false)
	await process_frame
	g.strings.set_locale("en")
	g._start(scene())
	var s: Dictionary = g.state
	g.hud.refresh(0.0)
	g.hud.war.put_away()
	g._on_command("hunt", [])
	g.hud.refresh(0.0)
	var w: HuntPanel = g.hud._hunt
	check(g.hud.window() == w and w.kind != "" and w.picked.size() == 4, "the hunt opens with something to hunt and four men chosen: %s" % w.kind)
	var was := digest(s)
	w.find_child("Game_boar", true, false).pressed.emit()
	await process_frame
	var first: String = w.picked[0]
	w.find_child("Man_" + first, true, false).pressed.emit()
	await process_frame
	check(w.kind == "boar" and not w.picked.has(first) and digest(s) == was, "choosing changes nothing")
	w.find_child("GoHunt", true, false).pressed.emit()
	check(Hunting.away(s).size() == 3 and g.hud.window() == null, "three go")
	g._on_command("hunt", [])
	await process_frame
	check(w.find_child("CallBack", true, false) != null and w.find_child("GoHunt", true, false) == null, "while they are out they can only be called back")
	w.find_child("CallBack", true, false).pressed.emit()
	check(Hunting.away(s).is_empty(), "and are")
	g._start(scene(5, FIELD))
	s = g.state
	s.company.fame = 0.0
	meet(s, band(s, 11, Vector2(5.5, 6.5)))
	g.hud.refresh(0.0)
	await process_frame
	var buttons := ["Band_pay", "Band_silver", "Band_warn", "Band_join"].map(func(n): return g.hud.find_child(n, true, false))
	check(buttons.all(func(b): return b != null), "the card offers four ways out of a fight")
	if buttons.all(func(b): return b != null):
		check(buttons[3].disabled and "fame" in buttons[3].tooltip_text, "and says what is missing: " + buttons[3].tooltip_text.replace("\n", " / "))
		buttons[0].pressed.emit()
		check(s.encounter.pending == null, "paid")
	g.queue_free()
	await process_frame
