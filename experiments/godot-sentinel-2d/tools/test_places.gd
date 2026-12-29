extends SceneTree
## R5B: the battles for a village and for a Roman camp, from the campaign to the real engine and back (VillageWatch, FortWatch,
## Encounters). Real requests, the real adapter, scripted orders: no human player.
##   godot --headless --path . -s res://tools/test_places.gd [-- --part=ground|village|fort|campaign|words]

const Play := preload("res://tools/play_places.gd")

var ctx: SimContext
var checks := 0
var failures := 0


func check(ok: bool, what: String) -> void:
	checks += 1
	if ok:
		print("  [PASS] ", what)
	else:
		failures += 1
		print("  [FAIL] ", what)


func _initialize() -> void:
	var part := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="): part = a.get_slice("=", 1)
	ctx = SimContext.micro_valley()
	if part in ["", "ground"]:
		_village_ground()
		_fort_ground()
	if part in ["", "village"]: _village_fights()
	if part in ["", "village", "fence"]: _village_fence()
	if part in ["", "fort"]: _fort_fights()
	if part in ["", "campaign"]:
		_village_after()
		_fort_after()
		_when()
		_kept()
	if part in ["", "words"]: _words()
	print("\nPLACES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


# ─────────────────────────── the ground ───────────────────────────

## Everybody stands on open ground and can walk to every place in `goals`. "" when so.
func _walkable(sim: HybridSim, goals: Array) -> String:
	for f in sim.fighters:
		if not sim.map.passable(f.pos): return "%s %d stands in something" % [f.side, f.id]
	for sq in sim.rom_squads + sim.lus_squads:
		for g in goals:
			var path := sim.nav.find_path(sq.members[0].pos, g)
			if path.is_empty() or path[-1].distance_to(g) > 24.0: return "%s cannot reach %s" % [sq.name, g]
	return ""


## R6A.1: a palisade beside what they came for has to come down first.
func _village_fence() -> void:
	print("\nA palisade beside the granary")
	var took := {}
	for n in [0, 1]:
		var sim := Play.battle(ctx, Play.village(Play.campaign(ctx, 147), ctx, "tribute"))
		var v: VillageWatch = sim.place
		sim.works = {"stakes": n}
		for f in sim.fighters:     # nobody in their way: only the work is timed
			if f.side == "lus": f.pos = v.refuge
		if n == 1:
			var put := false
			for r in [30.0, 40.0, 50.0]:
				for k in 8:
					var way := Vector2.from_angle(TAU * k / 8.0)
					if not put: put = sim.prepare_guerrilla("stakes", v.stores.pos + way * r, way.orthogonal().angle())
			check(put and v.covers(sim.prepared_trap()), "it can be set down there, and it says that it covers the granary")
		var began := -1.0
		var down := -1.0
		while began < 0.0 and sim.sim_time < 200.0 and not sim.ended:
			sim.step()
			if v.stores.share > 0.0: began = sim.sim_time
			if down < 0.0 and v.events.has("palisade_down"): down = sim.sim_time
		took[n] = began
		if n == 1: check(down > 0.0 and began >= down and sim.prepared_trap().used and sim._fence.is_empty(), "they tear it down, and only then load the first sack")
		sim.dispose()
	var most := float(VillageWatch.rules().village.fence_s)
	check(took[1] - took[0] >= most * 0.8, "it bought the village %.0f s" % (took[1] - took[0]))


func _village_ground() -> void:
	print("\nThe village as a battlefield")
	var seen := {}
	for id in ["penedo", "vau", "ribeira"]:
		var bad := ""
		var houses := {}
		for raid in ["punish", "tribute", "requisition"]:
			for warned in [true, false]:
				for men in [8, 20, 34]:
					var s := Play.campaign(ctx, 11)
					var sim := Play.battle(ctx, Play.village(s, ctx, raid, men, warned, id))
					var v: VillageWatch = sim.place
					var goals: Array = v.houses.map(func(h): return h.door) + [v.refuge, v.stores.pos] + sim.exits.map(func(e): return e.center)
					var why := _walkable(sim, goals)
					if why != "" and bad == "": bad = "%s %s %d: %s" % [raid, warned, men, why]
					var rom := sim.fighters.filter(func(f): return f.side == "rom").size()
					if rom != men and bad == "": bad = "%d Romans asked, %d there" % [men, rom]
					houses[str(v.houses.map(func(h): return h.pos))] = true
					sim.dispose()
		check(bad == "", "%s: 18 raids, everybody on open ground, every house, store, refuge and way out can be reached%s" % [id, "" if bad == "" else " — " + bad])
		check(houses.size() == 1, "%s keeps its own layout whatever comes at it" % id)
		seen[houses.keys()[0]] = true
	check(seen.size() == 3, "the three villages are laid out differently")
	var s2 := Play.campaign(ctx, 11)
	Settlements.by_id(s2, "vau").situation = "punished"
	var sim2 := Play.battle(ctx, Play.village(s2, ctx, "punish", 20, true, "vau"))
	check(sim2.exits.size() >= 2, "there is more than one way out of a village (%d)" % sim2.exits.size())
	check(sim2.objects.filter(func(o): return o.kind == "withdrawal").size() == sim2.exits.size(), "Viriato can leave by any of them himself")
	sim2.dispose()


func _fort_ground() -> void:
	print("\nThe camp as a battlefield")
	for side in ["south", "west", "east", "north"]:
		var bad := ""
		for men in [4, 12, 24, 40]:
			var s := Play.campaign(ctx, 12)
			var req := Play.fort(s, ctx, men, 30, side)
			if req.site.fort.side != side: bad = "the request says " + req.site.fort.side
			var sim := Play.battle(ctx, req)
			var w: FortWatch = sim.place
			var why := _walkable(sim, [w.stores, sim.mission_zone] + sim.exits.map(func(e): return e.center))
			if why != "" and bad == "": bad = "%d: %s" % [men, why]
			var rom := sim.fighters.filter(func(f): return f.side == "rom").size()
			if rom != men and bad == "": bad = "%d Romans asked, %d there" % [men, rom]
			if sim.objects.filter(func(o): return o.kind == "withdrawal").is_empty() and bad == "": bad = "Viriato has no way out"
			sim.dispose()
		check(bad == "", "from the %s: garrisons of 4 to 40 stand at their posts, the gates let bands through to the yard and the stores%s" % [side, "" if bad == "" else " — " + bad])
	var sim2 := Play.battle(ctx, Play.fort(Play.campaign(ctx, 12), ctx))
	var tried := 0
	var walls := 0
	for i in 120:     # straight at the yard from the open ground all round: only the gates let a man in
		var a := TAU * i / 120.0
		var from := Vector2(656, 344) + Vector2(cos(a) * 590.0, sin(a) * 330.0)
		if not sim2.map.passable(from): continue
		tried += 1
		if not sim2.nav.clear_line(from, sim2.mission_zone): walls += 1
	check(tried >= 60 and walls >= tried * 0.8 and walls < tried, "ditch and stockade close the camp and the gates open it: %d of %d straight lines to the yard are stopped" % [walls, tried])
	sim2.dispose()


# ─────────────────────────── the fights ───────────────────────────

func _village(raid: String, plan: String, company := "start", men := 0, warned := true, seed := 700) -> Dictionary:
	var s := Play.campaign(ctx, seed, company)
	return Play.play(ctx, s, Play.village(s, ctx, raid, men if men > 0 else int(ctx.rules.valley.raid_men[raid]), warned), plan)


func _village_fights() -> void:
	print("\nThe defence of a village (real engine, scripted orders)")
	var a := _village("punish", "fight", "good")
	check(a.verdict == "VICTORY" and a.lost < 0.5, "good men who go for the raiders save the village (%s, %d%% lost)" % [a.verdict, roundi(a.lost * 100)])
	var b := _village("punish", "fight", "good")
	check(JSON.stringify(a.result) == JSON.stringify(b.result), "the same request and orders end the same way")
	check(a.hero_kills < a.rom_dead * 0.5, "Viriato did not win it alone (%d of %d)" % [a.hero_kills, a.rom_dead])
	var c := _village("punish", "leave")
	check(c.verdict == "WITHDRAWAL" and c.lost == 1.0 and c.people == 1.0 and c.dead == 0, "leaving at once keeps every man and loses the village")
	var d := _village("punish", "evacuate")
	check(d.people < 0.3 and d.lost >= 0.5 and d.verdict in ["WITHDRAWAL", "DEFEAT"], "sending the people out saves them and not the houses (people %d%%, houses %d%%, %s)" % [roundi(d.people * 100), roundi(d.lost * 100), d.verdict])
	var e := _village("punish", "fight", "poor")
	check(e.dead > a.dead + 2, "bare hands pay for it: %d dead against %d of the well-kept company" % [e.dead, a.dead])
	var f := _village("tribute", "leave")
	check(f.verdict == "WITHDRAWAL" and f.lost == 1.0 and f.people == 0.0, "a tribute raid left alone takes the grain and nobody")
	var g := _village("tribute", "fight", "good")
	check(g.verdict == "VICTORY" and g.lost < 0.5, "and beaten, it takes nothing home (%s, %d%%)" % [g.verdict, roundi(g.lost * 100)])
	_unattended()


func _unattended() -> void:
	# left alone in the field, the raiders do their work and go: nobody stands about for ever
	for raid in ["punish", "tribute"]:
		var s := Play.campaign(ctx, 700)
		var sim := Play.battle(ctx, Play.village(s, ctx, raid, int(ctx.rules.valley.raid_men[raid])))
		var v: VillageWatch = sim.place
		var busy: Array = v.houses.map(func(h): return h.door) + sim.exits.map(func(way): return way.center) + [v.refuge, v.stores.pos]
		var corner := Vector2.ZERO
		var far := 0.0
		for y in range(24, sim.map.height_px - 24, 32):     # one man of ours, as far from everything as the ground allows
			for x in range(24, sim.map.width_px - 24, 32):
				var gap: float = busy.map(func(at): return at.distance_to(Vector2(x, y))).min()
				if gap > far and sim.map.passable(Vector2(x, y)) and sim.map.reachable(Vector2(x, y)):
					far = gap
					corner = Vector2(x, y)
		for one in sim.fighters:
			if one.side == "lus" and not one.is_hero:
				one.alive = false
				one.hp = 0.0
		var done := -1.0
		while not sim.ended and sim.sim_time < 330.0:
			sim.hero_squad.order = "defend"
			sim.hero.pos = corner
			sim.hero.hp = sim.hero.max_hp
			sim.step()
			if v.leaving and done < 0.0: done = sim.sim_time
		check(done > 0.0 and done < 299.0 and sim.ended and sim.sim_time < 330.0, "%s: with nobody in their way the raiders finish the work in %d s and are off the field by %d" % [raid, roundi(done), roundi(sim.sim_time)])
		sim.dispose()


func _fort(plan: String, company := "start", men := 24, side := "south", night := false, seed := 800) -> Dictionary:
	var s := Play.campaign(ctx, seed, company)
	return Play.play(ctx, s, Play.fort(s, ctx, men, 30, side, night), plan)


func _fort_fights() -> void:
	print("\nThe assault on a camp (real engine, scripted orders)")
	var a := _fort("storm", "good", 14)
	check(a.verdict == "VICTORY" and a.result.outcome == "vitoria", "good men storm a thin garrison (%d dead)" % a.dead)
	check(a.result.telemetry.fort.fell and a.taken > 0 and a.taken + a.burnt == 30, "the camp falls: %d rations carried off and %d burnt out of 30" % [a.taken, a.burnt])
	var b := _fort("storm", "good", 14)
	check(JSON.stringify(a.result) == JSON.stringify(b.result), "the same request and orders end the same way")
	var c := _fort("storm", "start", 36)
	check(c.verdict != "VICTORY" and c.dead >= 4, "thirteen men do not storm a full garrison (%s, %d dead)" % [c.verdict, c.dead])
	check(c.hero_kills <= 8, "and Viriato does not do it for them (%d killed)" % c.hero_kills)
	var d := _fort("leave")
	check(d.verdict == "WITHDRAWAL" and d.dead == 0 and d.taken + d.burnt == 0, "turning back at the gate costs nothing and brings nothing")
	var best := {}
	for seed in [800, 801, 802]:
		best = _fort("burn", "good", 24, "east", true, seed)
		if best.verdict == "WITHDRAWAL" and best.burnt + best.taken == 30: break
	check(best.verdict == "WITHDRAWAL" and best.burnt + best.taken == 30, "the stores can be fired and the men brought out with the camp still standing (%s, %d carried off, %d burnt, %d dead)" % [best.verdict, best.taken, best.burnt, best.dead])
	check(best.result.outcome == "retirada" and best.result.objective_evidence.any(func(o): return o.code == "burn-stores" and o.met) and not best.result.telemetry.fort.fell, "the campaign hears of a withdrawal with the stores burnt")
	var alone := _alone()
	check(alone[0] != "VICTORY", "alone against the garrison, a well-handled Viriato does not take the camp (%s, %d killed of 24)" % alone)
	var day := _alarm(false)
	var night := _alarm(true)
	check(night > day + 0.4, "at night the walls see later: alarm after %.1f s of walking against %.1f" % [night, day])


## Viriato by himself against the camp, with the hands of the R4 balance.
func _alone() -> Array:
	var hands: Object = load("res://tools/measure_viriato.gd").new()
	var s := Play.campaign(ctx, 800)
	var sim := Play.battle(ctx, Play.fort(s, ctx, 24))
	sim.set_control_mode(HybridSim.ControlMode.MODE_B_HYBRID)
	for f in sim.fighters:
		if f.side == "lus" and not f.is_hero:
			f.alive = false
			f.hp = 0.0
	var t := 0
	while not sim.ended and t < 60 * 150:
		if sim.hero.alive: hands._hands(sim, "fencer", t)
		sim.step()
		t += 1
	var out := [str(sim.stats.verdict) if sim.ended else "UNFINISHED", sim.hero.kills]
	sim.dispose()
	hands.free()
	return out


func _alarm(night: bool) -> float:
	var s := Play.campaign(ctx, 800)
	var sim := Play.battle(ctx, Play.fort(s, ctx, 24, 30, "south", night))
	var w: FortWatch = sim.place
	sim.cmd_move_or_defend([sim.hero_squad] + sim.lus_squads, Vector2(664, 560))
	while w.alarm_at < 0.0 and sim.sim_time < 40.0:
		sim.step()
	var at := w.alarm_at if w.alarm_at >= 0.0 else 40.0
	sim.dispose()
	return at


# ─────────────────────────── what the campaign keeps ───────────────────────────

## A result as the engine gives it, without fighting: outcome, dead warriors (ids), Romans killed, and the place's own block.
func _result(req: Dictionary, outcome: String, dead: Array, killed: int, place: Dictionary) -> Dictionary:
	var out: Dictionary = TestTacticalAdapter.new(ctx.rules).resolve(req)
	out.outcome = outcome
	for w in out.warriors:
		w.status = "dead" if w.id in dead else "fit"
		w.health = 0.0 if w.id in dead else 90.0
	for g in out.roman_groups:
		var n := mini(killed, _men(req, g.id))
		killed -= n
		g.dead = n
		g.fled = _men(req, g.id) - n if outcome == "vitoria" else 0
		g.alive_on_field = _men(req, g.id) - n - g.fled
	out.loot = []
	out.telemetry = {"village": place, "fort": {}} if req.site.has("village") else {"village": {}, "fort": place}
	return out


func _men(req: Dictionary, id: String) -> int:
	for g in req.sides[1].groups:
		if g.id == id: return int(g.men)
	return 0


func _harm(raid: String, stores: float, houses: float, people: float, militia := 0) -> Dictionary:
	return {"format": "sentinel.village.result/1", "raid": raid, "abandoned": false, "harm": {"stores": stores, "houses": houses, "people": people},
		"people": {"total": 8, "out": 0, "taken": 0}, "houses": {"total": 4, "burnt": 0}, "militia": {"total": 0, "dead": militia}}


## A valley with a raid in the village `vau` and the company in it, the request frozen as pending.
func _raided(raid: String, men := 20) -> Dictionary:
	var s := Play.campaign(ctx, 31)
	var home := Settlements.by_id(s, "vau")
	home.volunteers = 3
	var p := Rome.party(s, "patrol_1")
	home.raid = {"by": p.id, "kind": raid, "state": "burning", "since": s.hours}
	var at := ctx.region.site_pos("vau")
	s.company.pos = [at.x, at.y]
	p.active = true
	p.men = men
	p.pos = [at.x, at.y + 1.0]
	Rome.set_goal(p, {"kind": "raid", "village": "vau", "raid": raid, "ends": null})
	Encounters.freeze(s, ctx, p, "player")
	return s


func _village_after() -> void:
	print("\nWhat a fight in the village leaves behind")
	var rows := {}
	for c in [["held", "vitoria", 20, [0.0, 0.0, 0.0]], ["half", "vitoria", 20, [0.5, 0.5, 0.0]], ["lost", "derrota", 3, [1.0, 1.0, 1.0]], ["emptied", "retirada", 3, [1.0, 1.0, 0.0]]]:
		var s := _raided("punish")
		var home := Settlements.by_id(s, "vau")
		var native: Dictionary = s.company.warriors[3]
		native.origin = "vau"
		var was := {"food": float(home.food), "families": int(home.families), "trust": float(home.trust), "fear": float(home.fear), "volunteers": int(home.volunteers), "loyalty": float(native.loyalty)}
		var req: Dictionary = s.encounter.pending
		var res := _result(req, c[1], [], c[2], _harm("punish", c[3][0], c[3][1], c[3][2]))
		var out := Encounters.apply(s, ctx, res)
		check(out.ok, "%s: the campaign takes the result%s" % [c[0], "" if out.ok else " — " + str(out)])
		var now := Settlements.by_id(s, "vau")
		rows[c[0]] = {"food": was.food - float(now.food), "families": was.families - int(now.families), "trust": float(now.trust) - was.trust, "fear": float(now.fear) - was.fear,
			"volunteers": int(now.volunteers) - was.volunteers, "loyalty": float(s.company.warriors.filter(func(w): return w.id == native.id)[0].loyalty) - was.loyalty, "situation": now.situation}
		check(now.raid == null, "%s: the raid is over" % c[0])
		check(not Encounters.apply(s, ctx, res).ok, "%s: a second application is refused" % c[0])
	check(rows.held.food == 0.0 and rows.held.families == 0 and rows.held.situation == "free", "a village held whole loses nothing")
	check(rows.held.trust > rows.half.trust and rows.half.trust > rows.lost.trust, "trust follows what was saved (%.1f, %.1f, %.1f)" % [rows.held.trust, rows.half.trust, rows.lost.trust])
	check(rows.half.food > 0.0 and rows.half.food < rows.lost.food, "so does the grain (%.1f lost against %.1f)" % [rows.half.food, rows.lost.food])
	check(rows.lost.families > rows.emptied.families and rows.emptied.families == 0, "families taken only if the people were (%d against %d)" % [rows.lost.families, rows.emptied.families])
	check(rows.lost.fear > rows.emptied.fear and rows.lost.fear > rows.held.fear and rows.lost.situation == "punished", "fear and ruin follow the loss (%.1f, %.1f, %.1f)" % [rows.lost.fear, rows.emptied.fear, rows.held.fear])
	check(rows.held.volunteers > 0 and rows.lost.volunteers <= 0, "young men come forward only where the village was held (%d, %d)" % [rows.held.volunteers, rows.lost.volunteers])
	check(rows.held.loyalty > 0.0 and rows.lost.loyalty < 0.0, "the men from there remember it (%.1f, %.1f)" % [rows.held.loyalty, rows.lost.loyalty])
	# the village's own dead come out of its volunteers and are gone
	var v := _raided("punish")
	var r: Dictionary = v.encounter.pending
	check(int(r.site.village.militia) >= 3, "the village's volunteers stand with us (%d)" % int(r.site.village.militia))
	Encounters.apply(v, ctx, _result(r, "derrota", [], 2, _harm("punish", 1.0, 1.0, 1.0, 2)))
	check(int(Settlements.by_id(v, "vau").volunteers) == 1, "two of its men fell: one volunteer left of three")
	# grain: what the village loses to tribute is on the raiders' backs, and only once
	var t := _raided("tribute", 16)
	var before := float(Settlements.by_id(t, "vau").food)
	Encounters.apply(t, ctx, _result(t.encounter.pending, "retirada", [], 2, _harm("tribute", 1.0, 0.0, 0.0)))
	var party := Rome.party(t, "patrol_1")
	check(is_equal_approx(snappedf(before - float(Settlements.by_id(t, "vau").food), 1.0), float(party.cargo.food)) and party.cargo.food > 0 and party.goal.kind == "return", "the tribute lost by the village is what the raiders carry home (%d)" % int(party.cargo.food))
	# lies are refused
	for bad in [["harm", {"stores": 1.4, "houses": 0.0, "people": 0.0}], ["raid", "tribute"], ["militia", {"total": 3, "dead": 40}]]:
		var s := _raided("punish")
		var res := _result(s.encounter.pending, "vitoria", [], 20, _harm("punish", 0.0, 0.0, 0.0))
		res.telemetry.village[bad[0]] = bad[1]
		check(not Encounters.apply(s, ctx, res).ok and s.encounter.pending != null, "an impossible %s is refused and nothing changes" % bad[0])


func _stormed(men: int, food: int) -> Dictionary:
	var s := Play.campaign(ctx, 32)
	Play.fort(s, ctx, men, food)
	return s


func _fort_result(fell: bool, taken: int, burnt: int, food: int) -> Dictionary:
	return {"format": "sentinel.fort.result/1", "fell": fell, "court": fell, "stores": 1.0 if taken + burnt > 0 else 0.0, "food": food, "taken": taken, "burnt": burnt, "alarm_s": 3.0}


func _hearts(s: Dictionary) -> float:
	return s.settlements.reduce(func(a, v): return a + float(v.trust), 0.0)


func _fort_after() -> void:
	print("\nWhat an assault leaves behind")
	var rows := {}
	for c in [["fell", "vitoria", 24, 28, 2], ["burnt", "retirada", 6, 8, 22], ["beaten", "derrota", 5, 0, 0]]:
		var s := _stormed(24, 30)
		var f := Rome.fort(s, "fort_alta")
		var was := {"company": float(s.company.food), "trust": float(Settlements.by_id(s, "vau").trust), "attention": float(s.rome.attention), "fame": float(s.company.fame)}
		var res := _result(s.encounter.pending, c[1], ["w2"] if c[0] != "fell" else [], c[2], _fort_result(c[0] == "fell", c[3], c[4], 30))
		var out := Encounters.apply(s, ctx, res)
		check(out.ok, "%s: the campaign takes the result%s" % [c[0], "" if out.ok else " — " + str(out)])
		check(int(f.garrison) == 24 - c[2] and is_equal_approx(float(f.food), 30.0 - c[3] - c[4]), "%s: the fort keeps %d men and %d rations" % [c[0], f.garrison, roundi(f.food)])
		var lost_on_the_way := 0.0 if c[0] != "beaten" else float(ctx.rules.valley.defeat_food)
		check(is_equal_approx(float(s.company.food), maxf(0.0, was.company + c[3] - lost_on_the_way)), "%s: the company carries exactly what it took (%d to %d)" % [c[0], roundi(was.company), roundi(s.company.food)])
		check(not Encounters.apply(s, ctx, res).ok, "%s: a second application is refused" % c[0])
		check(int(s.intel.forts.fort_alta.garrison) == int(f.garrison), "%s: we know what we saw there" % c[0])
		rows[c[0]] = {"trust": float(Settlements.by_id(s, "vau").trust) - was.trust, "attention": float(s.rome.attention) - was.attention, "fame": float(s.company.fame) - was.fame, "s": s}
	check(rows.fell.trust > rows.burnt.trust and rows.burnt.trust > rows.beaten.trust, "the valley hears of it (%.1f, %.1f, %.1f)" % [rows.fell.trust, rows.burnt.trust, rows.beaten.trust])
	check(rows.fell.attention > rows.burnt.attention and rows.burnt.attention > 0.0, "and so does Rome (%.1f, %.1f)" % [rows.fell.attention, rows.burnt.attention])
	check(rows.fell.fame > rows.burnt.fame and rows.beaten.fame < 0.0, "fame follows (%.1f, %.1f, %.1f)" % [rows.fell.fame, rows.burnt.fame, rows.beaten.fame])
	var s1: Dictionary = rows.fell.s
	check(Encounters.assault_why(s1, ctx, "fort_alta") == "empty_fort", "an emptied camp cannot be stormed again")
	var husk := _stormed(1, 0)      # a camp with one man left in it and nothing in the stores
	var had := _hearts(husk) + float(husk.company.fame)
	check(Encounters.apply(husk, ctx, _result(husk.encounter.pending, "vitoria", [], 1, _fort_result(true, 0, 0, 0))).ok and _hearts(husk) + float(husk.company.fame) - had < 3.0, "taking a camp of one man impresses nobody (%.1f)" % (_hearts(husk) + float(husk.company.fame) - had))
	check(Encounters.assault_why(rows.burnt.s, ctx, "fort_alta") == "alerted", "a camp just struck is on its guard")
	# men come back only by the road, out of Rome's own finite reserve
	var men0 := _soldiers(s1)
	for i in 4 * 24 * 12:
		if s1.encounter.pending != null: Encounters.withdraw(s1, ctx)
		s1.company.pos = [0.2, 9.5]
		WorldSim.step(s1, ctx, 1)
	check(_soldiers(s1) <= men0, "twelve days later the fort holds %d men, none of them out of nowhere (%d Romans in the valley, %d before)" % [Rome.fort(s1, "fort_alta").garrison, _soldiers(s1), men0])
	for bad in [["taken", 99], ["burnt", -1], ["fell", true]]:
		var s := _stormed(24, 30)
		var res := _result(s.encounter.pending, "retirada", [], 6, _fort_result(false, 8, 22, 30))
		res.telemetry.fort[bad[0]] = bad[1]
		check(not Encounters.apply(s, ctx, res).ok and float(Rome.fort(s, "fort_alta").food) == 30.0, "an impossible \"%s\" is refused and nothing changes" % bad[0])


func _soldiers(s: Dictionary) -> int:
	var n := Rome.reserve(s, ctx)
	for f in s.forts: n += int(f.garrison)
	for p in s.romans:
		if p.active: n += int(p.men) + int(p.get("fresh", p.goal.get("men", 0)) if p.kind == "convoy" and p.goal.get("men") is int else 0)
	return n


## When the campaign offers them.
func _when() -> void:
	print("\nWhen they come up")
	var s := Play.campaign(ctx, 33)
	var at := ctx.region.site_pos("fort_alta")
	var offers := func() -> Dictionary:
		var a: Array = Interactions.available(s, ctx, "fort_alta").filter(func(x): return x.id == "assault")
		return a[0] if not a.is_empty() else {}
	check(offers.call().is_empty() or not offers.call().enabled, "a camp nobody has found, far away, cannot be attacked")
	s.company.pos = [at.x, at.y + 0.6]
	WorldSim.step(s, ctx, 1)
	s.encounter.pending = null
	check(offers.call().get("enabled", false), "standing before it, it can")
	for w in s.company.warriors: w.health = 20.0
	check(offers.call().get("why") == "nobody_fit", "not by men who cannot stand")
	for w in s.company.warriors: w.health = 95.0
	var pr := {"id": "praetor_x", "kind": "praetor", "active": true, "pos": [at.x, at.y], "men": 60}
	s.romans.append(pr)
	check(offers.call().get("why") == "column_inside", "nor with the praetor's column camped in it")
	s.romans.erase(pr)
	check(Interactions.run(s, ctx, "fort_alta", "assault").ok and s.encounter.pending != null and s.encounter.pending.encounter_type == "assalto-forte", "the order freezes an assault")
	var food := float(s.company.food)
	check(Encounters.withdraw(s, ctx).ok and Encounters.assault_why(s, ctx, "fort_alta") == "" and s.encounter.pending == null, "thinking better of it leaves the camp there to be attacked (food %d to %d)" % [roundi(food), roundi(s.company.food)])
	# a raid is made up at the fort, walks, and is met in the village
	var r := Play.campaign(ctx, 34)
	var men0 := _soldiers(r)
	var home := Settlements.by_id(r, "vau")
	var p := Rome.party(r, "patrol_1")
	var away := ctx.region.site_pos("penedo")
	r.company.pos = [away.x, away.y]
	Rome._send_raid(r, ctx, p, home, "punish")
	var h0 := float(r.hours)
	while p.goal.get("muster", false) and float(r.hours) < h0 + 60.0:
		r.encounter.pending = null
		WorldSim.step(r, ctx, 1)
	check(int(p.men) == int(ctx.rules.valley.raid_men.punish) and _soldiers(r) == men0, "the raid gathers %d men out of the fort's own garrison" % p.men)
	var gathered := float(r.hours)
	while p.goal.get("ends") == null and p.goal.kind == "raid" and float(r.hours) < gathered + 60.0:
		r.encounter.pending = null
		WorldSim.step(r, ctx, 1)
	check(float(r.hours) - h0 >= 3.0, "from the order to the first torch there are %.0f hours to march in" % (float(r.hours) - h0))
	while float(p.goal.ends) - float(r.hours) > float(ctx.rules.patrol.raid_hours) * 0.6:
		r.encounter.pending = null
		WorldSim.step(r, ctx, 1)
	var vau := ctx.region.site_pos("vau")
	r.encounter.cooldowns = {}
	r.encounter.pending = null
	r.company.pos = [vau.x, vau.y]
	WorldSim.step(r, ctx, 1)
	check(r.encounter.pending != null and r.encounter.pending.battlefield.id == "village" and not r.encounter.pending.site.village.warned and float(r.encounter.pending.site.village.elapsed) > 0.0, "coming in late, the company finds them at it (%s done)" % (r.encounter.pending.site.village.elapsed if r.encounter.pending != null else "?"))
	# the old world has none of this
	var old := SimContext.load_from()
	var o := WorldGen.new_campaign(147, old)
	check(Encounters.assault_why(o, old, str(o.forts[0].id)) == "unknown" and not old.rules.get("valley", {}).has("raid_men"), "the older world keeps its own rules")


## A save made with the card open is the same fight afterwards.
func _kept() -> void:
	print("\nSaved and read back")
	for s in [_raided("punish"), _stormed(24, 30)]:
		var req: Dictionary = s.encounter.pending
		var back: Dictionary = SaveGame.deserialize(SaveGame.serialize(s), ctx)
		check(back.ok, "%s: the save is read" % req.encounter_type)
		var again: Dictionary = back.state.encounter.pending
		check(JSON.stringify(SaveGame.normalize(again), "", true, true) == JSON.stringify(SaveGame.normalize(req), "", true, true), "%s: the request comes back whole" % req.encounter_type)
		var one := Play.battle(ctx, req)
		var two := Play.battle(ctx, again)
		for i in 60 * 6:
			one.step()
			two.step()
		check(str(one.fighters.map(func(f): return [f.id, f.pos, f.hp])) == str(two.fighters.map(func(f): return [f.id, f.pos, f.hp])), "%s: and is the same battle" % req.encounter_type)
		var place := _harm("punish", 0.25, 0.25, 0.0) if req.site.has("village") else _fort_result(true, 28, 2, 30)
		Encounters.apply(s, ctx, _result(req, "vitoria", ["w3"], 24, place))
		Encounters.apply(back.state, ctx, _result(again, "vitoria", ["w3"], 24, place))
		check(SaveGame.serialize(SaveGame.normalize(s)) == SaveGame.serialize(SaveGame.normalize(back.state)), "%s: with the same aftermath" % req.encounter_type)
		one.dispose()
		two.dispose()


# ─────────────────────────── the words ───────────────────────────

func _words() -> void:
	print("\nThe words, in both languages")
	var texts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/campaign/battle_pt.json"))
	var said := {}
	for q in [["village", "punish"], ["village", "tribute"], ["fort", ""]]:
		for company in ["start"]:
			var s := Play.campaign(ctx, 700, company)
			var sim := Play.battle(ctx, Play.village(s, ctx, q[1]) if q[0] == "village" else Play.fort(s, ctx, 40))
			said[sim.place.briefing()] = true
			for sq in sim.rom_squads: said[sq.name] = true
			for sq in sim.lus_squads:
				if sq.key == VillageWatch.MILITIA_KEY and q[0] == "village": said[sq.name] = true
			sim.dispose()
	var re := RegEx.create_from_string("(?:tr_?|tr_\\.call|_finish)\\((?:\"[A-Z]+\", |[^\"()]{0,90}, )?\"((?:[^\"\\\\]|\\\\.)+)\"")
	for path in ["res://scripts/hybrid/village_watch.gd", "res://scripts/hybrid/fort_watch.gd", "res://scripts/hybrid/place_view.gd"]:
		for m in re.search_all(FileAccess.get_file_as_string(path)):
			if m.get_string(1).length() > 3 and m.get_string(1) not in ["VICTORY", "DEFEAT", "WITHDRAWAL"]: said[m.get_string(1).c_unescape()] = true
	var missing := said.keys().filter(func(t): return not texts.has(t))
	check(said.size() >= 25 and missing.is_empty(), "%d battle texts have their Portuguese%s" % [said.size(), "" if missing.is_empty() else " — missing " + str(missing)])
	var both := {}
	for locale in ["en", "pt-PT"]:
		var strings := Strings.new()
		strings.set_locale(locale)
		for key in ["type.assalto-forte", "ground.village", "ground.roman_fort", "act.assault", "act.tip.assault", "why.empty_fort", "why.column_inside", "why.alerted", "why.nobody_fit",
			"ui.enc.fort.ours", "ui.enc.fort.known", "ui.enc.fort.unknown", "ui.enc.fort.storm", "ui.enc.fort.burn", "ui.enc.fort.side.south", "ui.enc.fort.side.west", "ui.enc.fort.side.east", "ui.enc.fort.side.north", "ui.enc.fort.night",
			"ui.enc.village.punish", "ui.enc.village.tribute", "ui.enc.village.requisition", "ui.enc.village.warned", "ui.enc.village.late", "ui.enc.village.militia", "ui.enc.village.leave",
			"ui.enc.odds.good", "ui.enc.odds.even", "ui.enc.odds.bad", "ui.res.lost", "ui.res.village_food", "ui.res.village_people", "ui.res.village_fallen", "ui.res.fort_fell", "ui.res.fort_stands", "ui.res.fort_taken", "ui.res.fort_burnt"]:
			var t := strings.t(key)
			if t == key or t == "": both[locale + " " + key] = "missing"
			elif both.get("en" + key) == t: both[locale + " " + key] = "the same in both"
			else: both[locale + key] = t
	var bad := both.keys().filter(func(k): return " " in k)
	check(bad.is_empty(), "every campaign text of the two battles exists in English and Portuguese%s" % ("" if bad.is_empty() else " — " + str(bad)))
