extends SceneTree
## R10-B: campaign battles from the company's usual size up to five hundred, through the campaign's own request, ground and result:
## everybody is there once, everybody is accounted for once, and the world changes once.
##   godot --headless --path . -s res://tools/test_large_battle.gd [-- --sizes=50,100 --land=open|woodland|rocky --seed=147]
const Perf := preload("res://tools/perf_battle.gd")
const Places := preload("res://tools/play_places.gd")
const LAND := ["open", "woodland", "rocky"]
var ctx: SimContext
var failures := 0
var checks := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	print(("[PASS] " if ok else "[FAIL] ") + label)
	if not ok: failures += 1


func _initialize() -> void:
	ctx = SimContext.micro_valley()
	var sizes := [50, 300]     # 30 to 500 when asked: --sizes
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sizes="): sizes = Array(a.get_slice("=", 1).split(",")).map(func(s): return int(s))
	var land := ""
	var seed := 147
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--land="): land = a.get_slice("=", 1)
		if a.begins_with("--seed="): seed = int(a.get_slice("=", 1))
	for n in sizes: _fight(n, land if land != "" else LAND[n / 50 % 3], seed)
	print("\n%d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


## `total` people: half Romans, and on our side the company and, past it, the sons of a village that stands beside it.
func _fight(total: int, land: String, seed: int) -> void:
	print("\n== %d people, %s, seed %d" % [total, land, seed])
	var s := Places.campaign(ctx, seed)
	var at := ctx.region.site_pos("vau")
	s.company.pos = [at.x, at.y + 0.5]
	var p := Rome.party(s, "patrol_1")
	p.active = true
	p.men = total / 2
	p.pos = [at.x, at.y + 1.1]
	s.encounter.pending = null
	var req := Encounters.freeze(s, ctx, p, "meeting")
	var ours: int = req.sides[0].at_start
	var beside := maxi(0, total - total / 2 - ours)
	if beside >= 3: req.sides[0]["allies"] = [{"id": "warband", "men": beside, "band": "band_penedo", "home": "penedo"}]
	else: req.sides[0].erase("allies")
	Perf.place(req, land, "road")
	var made := BattlefieldGenerator.generate(BattlefieldGenerator.spec_of(req))
	check(not made.report.fallback, "the ground holds them: %s tiles in %d tries" % [str(made.report.size), made.report.attempts])
	var adapted := HybridCampaignAdapter.to_encounter(req, ctx.rules, made.encounter, "")
	check(adapted.ok, "the request becomes a battle %s" % str(adapted.errors))
	if not adapted.ok: return
	var sim := HybridSim.new(made.map, Nav2D.new(made.map))
	check(sim.start_encounter(adapted.encounter, HybridSim.ControlMode.MODE_A_TACTICAL, int(req.seed)).ok, "and starts")
	var romans: int = req.sides[1].groups.reduce(func(n, g): return n + int(g.men), 0)
	var ids := {}
	var names := {}
	for f in sim.fighters:
		ids[f.id] = true
		if f.warrior_id != "": names[f.warrior_id] = true
	check(ids.size() == sim.fighters.size() and sim.fighters.size() == ours + (beside if beside >= 3 else 0) + romans, "%d men, every one with a number of his own" % ids.size())
	check(names.size() == ours, "the %d of the company by name, once each" % names.size())
	check(sim.fighters.all(func(f): return sim.map.passable(f.pos)), "nobody stands in a rock")
	check(sim.fighters.filter(func(f): return f.side == "lus" and f.javelins).all(func(f): return f.warrior_id != "" and bool(_member_of(req, f.warrior_id).javelins)), "no javelins but those the company has given out")
	var gap := INF
	for f in sim.fighters:
		if f.side != "lus": continue
		for o in sim.fighters:
			if o.side == "rom": gap = minf(gap, f.pos.distance_squared_to(o.pos))
	check(sqrt(gap) >= 55.0, "the two sides start apart (%d px)" % sqrt(gap))
	var worst := 0
	var spent := 0
	var t := 0
	while not sim.ended and t < 60 * 120:
		if t % 120 == 0: sim.cmd_attack_nearest(([sim.hero_squad] + sim.lus_squads).filter(func(q): return q.alive_count() > 0 and not q.routed and not sim.in_melee(q)))
		var b := Time.get_ticks_usec()
		sim.step()
		b = Time.get_ticks_usec() - b
		worst = maxi(worst, b)
		spent += b
		t += 1
	print("   %s after %d s; a step %.2f ms, at worst %.1f" % [sim.stats.get("verdict", "no end"), t / 60, spent / 1000.0 / t, worst / 1000.0])
	var fell := sim.fighters.filter(func(f): return not f.alive).size()
	check(fell > 0, "they fight: %d fall" % fell)
	var up := func(side: String) -> int: return sim.fighters.filter(func(f): return f.side == side and f.alive and not f.extracted and not f.panicking and not f.group.routed).size()
	print("   dead: %d Romans, %d of ours; still standing in order %d and %d" % [sim.fighters.filter(func(f): return f.side == "rom" and not f.alive).size(), sim.fighters.filter(func(f): return f.side == "lus" and not f.alive).size(), up.call("rom"), up.call("lus")])
	var res := HybridCampaignAdapter.to_result(sim, req, ctx.rules)
	check(res.warriors.size() == ours and res.roman_groups.reduce(func(n, g): return n + int(g.dead) + int(g.fled) + int(g.alive_on_field), 0) == romans, "the result accounts for every man once")
	var allied: int = res.telemetry.allies.reduce(func(n, a): return n + int(a.dead), 0)
	check(allied == sim.fighters.filter(func(f): return f.side == "lus" and f.warrior_id == "" and not f.alive).size(), "and for the allies' dead (%d)" % allied)
	var back := SaveGame.deserialize(SaveGame.serialize(s), ctx)
	check(back.ok and back.state.encounter.pending != null, "a save with the battle pending opens again")
	s.encounter.pending = req
	if beside >= 3: s.warbands = [{"id": "band_penedo", "home": "penedo", "leader": "Tongio", "men": beside, "hurt": 0, "fallen": 0, "food": 0.0, "since": 1, "pos": s.company.pos.duplicate(), "path": [], "task": "with", "target": "", "until": 9999.0}]
	var before: int = s.company.warriors.size()
	var wrong: Variant = Encounters.validate(s, res)
	check(wrong == "", "the campaign takes the result (%s)" % str(wrong))
	var ok: bool = Encounters.apply(s, ctx, res).ok
	var dead: int = res.warriors.filter(func(w): return w.status == "dead").size()
	check(ok and s.company.warriors.size() == before - dead, "the company is %d men fewer, who are its dead" % dead)
	if beside >= 3:
		var left := Warbands.by_id(s, "band_penedo")
		check((0 if left.is_empty() else int(left.men)) == beside - allied, "the warband too (%d of %d left)" % [beside - allied, beside])
	var once := SaveGame.serialize(s)
	check(not Encounters.apply(s, ctx, res).ok and SaveGame.serialize(s) == once, "a second time changes nothing")


func _member_of(req: Dictionary, id: String) -> Dictionary:
	return HybridCampaignAdapter._member(req.sides[0].warriors.filter(func(w): return w.id == id)[0], ctx.rules)
