extends "res://tools/test_resistance.gd"
## R9-B.1: villages called out for some days, several warbands in one battle and the men Vetilius left at the depot. Nobody and no
## bread comes from nowhere, and everybody is somewhere afterwards.
##   godot --headless --path . -s res://tools/test_muster.gd [-- --part=NAME]
const Places := preload("res://tools/play_places.gd")


func _initialize() -> void:
	ctx = SimContext.micro_valley()
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="): only = a.trim_prefix("--part=")
	for part in ["called", "refused", "own_doors", "home_again", "abroad", "grief", "three_bands", "battle", "host", "host_beaten", "host_old_save", "said"]:
		if only == "" or only == part:
			print("-- ", part)
			call("_" + part)
	print("test_muster: %d checks, %d failed" % [done, failed])
	print("PASS" if failed == 0 else "FAIL")
	quit(1 if failed > 0 else 0)


## `id` sworn to us, fed and quiet, and the company in it.
func sworn(s: Dictionary, id: String, food := 200.0) -> Dictionary:
	feel(s, id, 90, 5)
	s.war.pacts[id] = 1
	s.resist.owed[id] = 4
	s.resist.asked.erase(id)
	v(s, id).food = food
	at(s, id)
	return v(s, id)


func bread(s: Dictionary) -> float:
	return float(s.company.food) + s.settlements.reduce(func(n, x): return n + float(x.food), 0.0) + s.warbands.reduce(func(n, b): return n + float(b.food), 0.0)


func rome(s: Dictionary) -> int:
	return int(Rome.party(s, "praetor").men) + int(s.war.host.men) if s.war.host.state != "with" else int(Rome.party(s, "praetor").men)


func day(s: Dictionary, n := 1) -> void:
	for i in n:
		s.hours = float(s.hours) + 24.0
		Warbands.day(s, ctx)


func _called() -> void:
	var s := fresh()
	var x := sworn(s, "ribeira")
	var all := sons(s, "ribeira")
	var free := Settlements.youth(ctx, x)
	var militia := Garrison.militia(ctx, x)
	var full := bread(s)
	check(Resistance.act(s, ctx, "ribeira", "res_muster").ok, "a sworn village can be asked to call out its sons")
	var b := Warbands.of(s, "ribeira")
	check(int(b.men) > 12 and int(b.men) <= free and Settlements.youth(ctx, x) == free - int(b.men) and sons(s, "ribeira") == all, "every one of the %d left it, and nobody else did" % b.men)
	check(Settlements.youth(ctx, x) >= floori(Settlements.youth_cap(ctx, x) * float(ctx.rules.resistance.muster.stay)) - int(x.volunteers), "some stay (%d)" % Settlements.youth(ctx, x))
	check(Garrison.militia(ctx, x) <= militia, "and its walls have no more men than before (%d, %d)" % [Garrison.militia(ctx, x), militia])
	check(is_equal_approx(bread(s), full) and is_equal_approx(float(b.food), int(b.men) * 8 / float(ctx.campaign.men_per_food)), "they carry their bread, and it came out of the bins")
	check(Resistance.owed(s, "ribeira") == 1 and int(s.war.suspect.get("ribeira", 0)) == 1, "it is paid for in favours, and Rome hears of it")
	check(not Resistance.favours(s, ctx, "ribeira").any(func(o): return o.id == "res_muster"), "once at a time")
	check(SaveGame.deserialize(SaveGame.serialize(s), ctx).ok and SaveGame.normalize(SaveGame.deserialize(SaveGame.serialize(s), ctx).state.warbands) == SaveGame.normalize(s.warbands), "a save keeps them as they are")


func _refused() -> void:
	var s := fresh()
	var x := sworn(s, "ribeira")
	var all := sons(s, "ribeira")
	x.food = float(x.families) + 1.0
	s.company.food = 4.0
	check(Resistance.act(s, ctx, "ribeira", "res_muster").why == "no_spare", "not on the bread of the winter, with nothing in our own stores")
	s.company.food = 30.0
	var call := Warbands.could_call(s, ctx, x)
	check(call.why == "" and int(call.ours) > 0 and int(call.food) <= 1, "ours will do as well (%d men on %d and %d)" % [call.n, call.food, call.ours])
	x.food = 200.0
	x.away = Settlements.youth_cap(ctx, x) - 8
	check(Resistance.act(s, ctx, "ribeira", "res_muster").why == "youth", "nor when those who must stay are all who are left")
	x.away = 0
	all = sons(s, "ribeira")
	s.war.pacts.erase("ribeira")
	feel(s, "ribeira", 50, 20)
	check(Resistance.act(s, ctx, "ribeira", "res_muster").why in ["need_sworn", "need_allied"], "nor for somebody they have not sworn to")
	check(s.warbands.is_empty() and sons(s, "ribeira") == all, "a no costs nobody anything")


## Rome on the way to them: they take up arms, and stay in front of their own houses.
func _own_doors() -> void:
	var s := fresh()
	sworn(s, "ribeira", 60.0)
	s.war.target = "ribeira"
	var full := bread(s)
	check(Resistance.act(s, ctx, "ribeira", "res_muster").ok and is_equal_approx(bread(s), full), "a threatened village rises, on its bread and ours")
	check(Warbands.order(s, ctx, "ribeira", "war_band_with").why == "own_doors", "but does not leave its doors")
	var p := Rome.party(s, "praetor")
	p.men = 48
	var cp := ctx.region.site_pos("ribeira") + Vector2(0.8, 0.0)
	var there := Encounters.allies(s, ctx, p, cp)
	check(there.any(func(a): return a.get("home", "") == "ribeira" and int(a.men) == int(Warbands.of(s, "ribeira").men)), "it stands in any battle fought there %s" % str(there))
	s.war.target = ""
	check(Warbands.order(s, ctx, "ribeira", "war_band_with").ok, "and marches once the danger is gone")


func _home_again() -> void:
	var s := fresh()
	var x := sworn(s, "penedo")
	var gone := int(x.away)
	var band := Warbands.raise(s, ctx, "penedo")
	s.resist.asked.erase("penedo")
	var all := sons(s, "penedo")
	check(Resistance.act(s, ctx, "penedo", "res_muster").ok and int(band.men) > 12 and int(band.base) == 12, "they join the warband their village already has (%d)" % band.men)
	day(s, 7)
	check(int(band.men) > 12 and band.has("term"), "on the seventh day they are still there")
	day(s)
	check(int(band.men) == 12 and not band.has("term") and sons(s, "penedo") == all and int(x.away) == gone + 12, "on the eighth they go home and the warband is what it was")
	s.resist.asked.erase("penedo")
	s.resist.owed["penedo"] = 4
	check(Resistance.act(s, ctx, "penedo", "res_muster").why == "muster_rest", "and nobody can call them again the next morning")
	day(s, 10)
	check(Warbands.could_call(s, ctx, x).why == "", "ten days later somebody can")
	var t := fresh()
	sworn(t, "vau")
	all = sons(t, "vau")
	gone = int(v(t, "vau").away)
	Resistance.act(t, ctx, "vau", "res_muster")
	day(t, 8)
	check(t.warbands.is_empty() and int(v(t, "vau").away) == gone and sons(t, "vau") == all, "a village without a warband has none afterwards either")


func _abroad() -> void:
	var s := fresh()
	var gone := int(sworn(s, "ribeira").away)
	Resistance.act(s, ctx, "ribeira", "res_muster")
	var b := Warbands.of(s, "ribeira")
	check(Warbands.order(s, ctx, "ribeira", "war_band_with").ok and float(b.until) >= float(s.hours) + 7 * 24.0, "they march with us for as long as they were called")
	var ours := Company.food_per_day(s, ctx, "road")
	check(Warbands.marching_with(s, ctx) == 0, "on their own bread")
	s.company.pos = [5.5, 6.5]
	b.pos = [5.5, 6.5]
	var full := bread(s)
	day(s, 3)
	check(is_equal_approx(full - bread(s), int(b.men) * 3 / float(ctx.campaign.men_per_food)), "three days eat three days of it")
	b.food = 0.0
	check(Warbands.marching_with(s, ctx) == int(b.men) and Company.food_per_day(s, ctx, "road") > ours, "and then on ours")
	b.food = 20.0
	day(s, 5)
	check(b.task == "" and b.has("term") and int(b.men) > 12, "when the days are over they set out for home, wherever they are")
	for i in 400:
		Warbands.tick(s, ctx, 0.25)
	day(s)
	check(s.warbands.is_empty() and int(v(s, "ribeira").away) == gone, "and lay down their arms there")


func _grief() -> void:
	var s := fresh()
	var x := sworn(s, "ribeira")
	Resistance.act(s, ctx, "ribeira", "res_muster")
	var b := Warbands.of(s, "ribeira")
	var trust := float(x.trust)
	var gone := int(x.away) - int(b.men)
	var men := int(b.men)
	Warbands.fell(s, ctx, b, 7)
	check(is_equal_approx(float(x.trust), trust - 7.0), "every son who does not come home is held against us")
	day(s, 8)
	check(s.warbands.is_empty() and int(x.away) == gone + 7 and s.chronicle[-1].code == "muster_home" and int(s.chronicle[-1].args.dead) == 7 and int(s.chronicle[-1].args.n) == men - 7, "the living go back to the fields, the dead do not")
	var t := fresh()
	gone = int(sworn(t, "ribeira").away)
	Resistance.act(t, ctx, "ribeira", "res_muster")
	feel(t, "ribeira", 5, 60)
	t.war.pacts.clear()
	day(t)
	check(t.warbands.is_empty() and int(v(t, "ribeira").away) == gone, "a village that turns from us calls them all back")


## Three villages, each with its people under arms beside the company.
func host_of(s: Dictionary) -> int:
	var n := 0
	for id in War.IDS:
		sworn(s, id)
		Resistance.act(s, ctx, id, "res_muster")
		var b := Warbands.of(s, id)
		b.merge({"task": "with", "until": 1e9}, true)
		n += int(b.men)
	at(s, "vau")
	s.company.pos[1] = float(s.company.pos[1]) + 1.4
	for b in s.warbands: b.pos = s.company.pos.duplicate()
	return n


func _three_bands() -> void:
	var s := fresh()
	var n := host_of(s)
	var p := Rome.party(s, "praetor")
	p.men = 90
	var friends := Encounters.allies(s, ctx, p, Vision.company_pos(s)).filter(func(a): return str(a.id).begins_with("warband"))
	check(friends.size() == 3 and friends.reduce(func(m, a): return m + int(a.men), 0) == n, "three warbands stand with us, %d men" % n)
	var ids := friends.map(func(a): return a.id)
	check(ids[0] == "warband" and ids[1] != ids[2] and friends.all(func(a): return a.has("band") and a.get("green", false)), "each under its own name, and green (%s)" % str(ids))
	s.warbands[1].task = ""
	check(Encounters.allies(s, ctx, p, Vision.company_pos(s)).filter(func(a): return str(a.id).begins_with("warband")).size() == 2, "one that is only passing by is not in it")


## The whole road: the request, the real battle, the result, and the world after it.
func _battle() -> void:
	var s := fresh()
	host_of(s)
	var p := Rome.party(s, "praetor")
	s.war.came = true
	s.war.men0 = 48
	p.merge({"active": true, "men": 90, "pos": [float(s.company.pos[0]), float(s.company.pos[1]) + 0.5]}, true)
	var people: Array = War.IDS.map(func(id): return sons(s, id))
	var req := Encounters.freeze(s, ctx, p, "meeting")
	s.encounter.pending = req
	var made: Dictionary = BattlefieldGenerator.generate(BattlefieldGenerator.spec_of(req))
	var adapted := HybridCampaignAdapter.to_encounter(req, ctx.rules, made.encounter)
	check(adapted.ok, "the battle takes them all")
	var sim := HybridSim.new(made.map, Nav2D.new(made.map))
	sim.start_encounter(adapted.encounter, HybridSim.ControlMode.MODE_A_TACTICAL, int(req.seed))
	var named := {}
	for f in sim.fighters: named[f.id] = true
	check(named.size() == sim.fighters.size() and sim.fighters.size() > 150, "%d people on the field, each of them once" % sim.fighters.size())
	for i in 60 * 45:
		if i % 120 == 0:
			var left := sim.rom_squads.filter(func(r): return r.alive_count() > 0)
			if not left.is_empty(): sim.cmd_move_or_defend(sim.lus_squads.filter(func(q): return q.alive_count() > 0), left[0].centroid(), 0.0, true)
		sim.step()
		if sim.ended: break
	var result := HybridCampaignAdapter.to_result(sim, req, ctx.rules)
	check(Encounters.validate(s, result) == "", "what it says agrees with what was asked %s" % Encounters.validate(s, result))
	var was := {}
	for b in s.warbands: was[b.id] = int(b.men)
	var ok: Dictionary = Encounters.apply(s, ctx, result)
	check(ok.ok, "and the world takes it")
	var told: Array = result.telemetry.allies
	var right := true
	var dead := 0
	for i in req.sides[0].allies.size():
		var a: Dictionary = req.sides[0].allies[i]
		if not a.has("band"): continue
		dead += int(told[i].dead)
		right = right and int(Warbands.by_id(s, a.band).get("men", 0)) == was[a.band] - int(told[i].dead)
	check(right and dead > 0, "each warband is short of its own dead and of nobody else's (%d)" % dead)
	check(War.IDS.map(func(id): return sons(s, id)) == people, "no village has more sons or fewer than it had, the dead among them")
	var once := SaveGame.serialize(s)
	Encounters.apply(s, ctx, result)
	check(SaveGame.serialize(s) == once, "told a second time it changes nothing")
	sim.dispose()


func landed(s: Dictionary) -> Dictionary:
	var p := Rome.party(s, "praetor")
	s.war.merge({"came": true, "men0": 48, "arrive": 0}, true)
	var d := ctx.region.site_pos("depot")
	p.merge({"active": true, "men": 48, "pos": [d.x, d.y]}, true)
	Rome.set_goal(p, {"kind": "rest", "until": 1e9})
	War._the_host(s, ctx)
	return p


func _host() -> void:
	var s := fresh()
	var p := landed(s)
	var d := Clock.day_of(s.hours)
	for i in 20: War._host(s, ctx, d + i)
	check(s.war.host.state == "camp" and int(p.men) == 48, "however long he is here, nobody comes to him unasked")
	s.company.warriors[0].xp = 999
	s.company.silver = 999
	War._host(s, ctx, d)
	check(s.war.host.state == "camp", "and how strong the company is has nothing to do with it")
	host_of(s)
	var all := rome(s)
	War._host(s, ctx, d)
	check(s.war.host.state == "road" and int(p.men) == 48, "villages under arms make him send for the men at the depot")
	War._host(s, ctx, d + 2)
	check(int(p.men) == 48, "who need three days to come")
	var stock := Rome.depot_food(s, ctx) + float(Rome.supply(ctx, p).food)
	War._host(s, ctx, d + 3)
	var more := int(ctx.rules.war.host.men)
	check(int(p.men) == 48 + more and rome(s) == all, "he leads %d, and no Roman came from nowhere" % p.men)
	check(is_equal_approx(Rome.depot_food(s, ctx) + float(Rome.supply(ctx, p).food), stock), "nor any bread")
	check(SaveGame.deserialize(SaveGame.serialize(s), ctx).ok, "a save keeps them")
	p.men = (48 + more) / 2
	War._host(s, ctx, d + 11)
	check(int(p.men) == 24 and int(s.war.host.men) == more / 2 and is_equal_approx(Rome.depot_food(s, ctx) + float(Rome.supply(ctx, p).food), stock), "eight days later they go back, short of their share of the dead (%d and %d)" % [p.men, s.war.host.men])


func _host_beaten() -> void:
	var s := fresh()
	var p := landed(s)
	p.men = int(ctx.rules.war.broken_men)
	s.war.host.hit = true
	War.tick(s, ctx, 0.25)
	check(s.over == null and p.goal.kind == "return", "beaten in the field with men still to come, he falls back")
	Rome.set_goal(p, {"kind": "rest", "until": 1e9})
	p.pos = [ctx.region.site_pos(p.home).x, ctx.region.site_pos(p.home).y]
	War.tick(s, ctx, 0.25)
	check(s.over == null and p.goal.kind == "rest", "and stays behind his walls once he is there")
	# the whole of it, day by day, until they have come and gone
	var all := rome(s)
	var seen := {}
	for i in 16:
		War._host(s, ctx, Clock.day_of(s.hours) + i)
		seen[s.war.host.state] = int(p.men)
		if rome(s) != all: seen["lost"] = i
	check(seen.get("with", 0) == int(ctx.rules.war.broken_men) + int(ctx.rules.war.host.men) and not seen.has("lost") and p.men > 0, "they reach him there, stay and go back, and the count never changes %s" % str(seen))
	s.war.host.men = 0
	War.tick(s, ctx, 0.25)
	check(s.over == "victory", "beaten with nobody left to send for, he is finished")


func _host_old_save() -> void:
	var s := fresh()
	landed(s)
	s.war.erase("host")
	var r := SaveGame.deserialize(SaveGame.serialize(s), ctx)
	check(r.ok, "a campaign saved before this opens")
	War._host(r.state, ctx, Clock.day_of(r.state.hours))
	check(int(r.state.war.host.men) == int(ctx.rules.war.host.men) and r.state.war.host.state == "camp", "and has the same men at the depot as any other")


func _said() -> void:
	var s := fresh()
	sworn(s, "ribeira")
	for locale in ["en", "pt-PT"]:
		var words := Strings.new()
		words.set_locale(locale)
		for why in ["own_doors", "band_away", "muster_rest"]:
			check(words.has("why." + why) and words.has("err." + why), "%s: says why not (%s)" % [locale, why])
		var o: Dictionary = Resistance.favours(s, ctx, "ribeira").filter(func(q): return q.id == "res_muster")[0]
		var tip := SiteActions.option_tip(words, ctx, "ribeira", o)
		check(not tip.contains("{") and tip.contains(str(o.args.n)) and not words.option(ctx, o).contains("{"), "%s: how many, how long and what it costs: %s" % [locale, tip.replace("\n", " / ")])
		for code in ["favour_muster", "muster_home", "war_host_called", "war_host_joined", "war_host_left"]:
			check(words.has("chr." + code), "%s: tells of it (%s)" % [locale, code])
