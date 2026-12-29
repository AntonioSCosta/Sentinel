extends SceneTree
## R5E: the company forms up before the battle, and the battle starts from there.
##   godot --headless --path . -s res://tools/test_deployment.gd [-- --part=ground|sides|room|bands|works|screen|campaign]
const Perf := preload("res://tools/perf_battle.gd")
const Play := preload("res://tools/play_places.gd")
const LINE := Formation2D.FormationType.LINE
const COMPACT := Formation2D.FormationType.WEDGE
const LOOSE := Formation2D.FormationType.COLUMN

var ctx: SimContext
var checks := 0
var failures := 0
var _maps := []      ## a Nav2D and a map live as long as the simulation on them


func check(ok: bool, what: String) -> void:
	checks += 1
	print(("[PASS] " if ok else "[FAIL] ") + what)
	if not ok: failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var part := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="): part = a.get_slice("=", 1)
	ctx = SimContext.micro_valley()
	if part in ["", "ground"]: _ground()
	if part in ["", "sides"]: _sides()
	if part in ["", "room"]: _room()
	if part in ["", "bands"]: _bands()
	if part in ["", "works"]: _works()
	if part in ["", "campaign"]: _campaign()
	if part in ["", "screen"]: await _screen()
	print("\nDEPLOYMENT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


## A battle of the campaign, forming up. `terms` {mode, why}.
func formed(req: Dictionary, terms: Dictionary) -> HybridSim:
	var made: Dictionary
	match HybridCampaignAdapter.ground_of(req):
		"field": made = BattlefieldGenerator.generate(BattlefieldGenerator.spec_of(req))
		"village": made = VillageWatch.build(req.site.village, VillageWatch.bands(req.sides[1].groups), 13)
		"roman-fort": made = FortWatch.build(req.site.fort, req.sides[1].groups, 13)
	var adapted := HybridCampaignAdapter.to_encounter(req, ctx.rules, made.encounter)
	assert(adapted.ok, str(adapted))
	var sim := HybridSim.new(made.map, Nav2D.new(made.map))
	_maps.append(made.map)
	assert(sim.start_encounter(adapted.encounter, HybridSim.ControlMode.MODE_B_HYBRID, int(req.seed)).ok)
	sim.deployment = Deployment.new(sim, terms)
	return sim


func field(family: String, men: int, seed: int, initiative: String) -> HybridSim:
	var req := Perf.request(ctx, men, seed)
	Perf.place(req, family, "road")
	req.initiative = initiative
	return formed(req, {"prepared": {"mode": "full", "why": "ambush"}, "player": {"mode": "full", "why": "planned"}}.get(initiative, {"mode": "limited", "why": "warned"}))


func positions(sim: HybridSim) -> Array:
	return sim.fighters.map(func(f): return f.pos)


## What is wrong with the ground offered; "" when nothing is.
func bad_ground(sim: HybridSim) -> String:
	var dep := sim.deployment
	var map := sim.map
	var men := 0
	var home := map.world_to_tile(sim.hero.pos)
	for n in dep.ground.size():
		if dep.ground[n] == 0: continue
		var p := Vector2((n % map.width_tiles + 0.5) * 16.0, (n / map.width_tiles + 0.5) * 16.0)
		if map.cost[n] <= 0.0 or map.reach[n] == 0: return "nobody can stand at %s" % p
		if dep.ground[n] != Deployment.MEN: continue
		men += 1
		for f in sim.fighters:
			if f.side == "rom" and f.lus_seen and f.pos.distance_to(p) < 40.0: return "a Roman is %d px from %s" % [int(f.pos.distance_to(p)), p]
	if dep.ground[map.idx(home.x, home.y)] != Deployment.MEN: return "Viriato stands outside it"
	for sq in sim.lus_squads:
		if sq.ally != "": continue
		for f in sq.members:
			if dep.at(f.pos) != Deployment.MEN: return "%s stand outside it" % sq.name
	# all in one piece, on foot, without crossing what is not in it but could be the enemy
	var room: float = sim.fighters.filter(func(f): return f.side == "lus").size() * 3.0
	return "only %d tiles for %d men" % [men, sim.fighters.size()] if men < room else ""


func _ground() -> void:
	print("\nThe ground the company may form up on")
	var bad := []
	var size := {}
	var took := []
	for family in ["woodland", "open", "rocky"]:
		for initiative in ["prepared", "player", "meeting"]:
			for seed in [3, 147, 990]:
				for men in [40, 100]:
					var sim := field(family, men, seed, initiative)
					var t0 := Time.get_ticks_usec()
					sim.deployment = Deployment.new(sim, {"mode": sim.deployment.mode, "why": sim.deployment.why})
					took.append((Time.get_ticks_usec() - t0) / 1000.0)
					var why := bad_ground(sim)
					if why != "": bad.append("%s %s seed %d, %d people: %s" % [family, initiative, seed, men, why])
					var k := "%s/%s" % [family, initiative]
					size[k] = size.get(k, []) + [Array(sim.deployment.ground).count(Deployment.MEN)]
					sim.dispose()
	print("  tiles offered: ", size)
	took.sort()
	print("  worked out in %.0f ms, %.0f at most" % [took[took.size() / 2], took[-1]])
	check(bad.is_empty(), "on 54 fields it is ground men can stand on, clear of the enemy, with room for all of them %s" % str(bad.slice(0, 4)))
	check(took[took.size() / 2] < 60.0, "it is worked out in a moment")
	for family in ["woodland", "open", "rocky"]:
		check(range(6).all(func(i): return size[family + "/meeting"][i] < size[family + "/prepared"][i] and size[family + "/meeting"][i] < size[family + "/player"][i]), "%s: with little time there is less of it" % family)
	var sim := field("open", 60, 11, "player")
	var middle: Vector2 = sim.lus_squads.reduce(func(sum, q): return sum + q.centroid(), Vector2.ZERO) / sim.lus_squads.size()
	var enemy: Vector2 = sim.rom_squads.reduce(func(sum, q): return sum + q.centroid(), Vector2.ZERO) / sim.rom_squads.size()
	var past := 0
	for n in sim.deployment.ground.size():
		var p := Vector2((n % sim.map.width_tiles + 0.5) * 16.0, (n / sim.map.width_tiles + 0.5) * 16.0)
		if sim.deployment.ground[n] == Deployment.MEN and p.distance_to(enemy) < p.distance_to(middle): past += 1
	check(past == 0, "a planned battle is drawn up on our side of the field")
	sim.dispose()
	bad.clear()
	for side in ["south", "west", "east", "north"]:
		var s := Play.campaign(ctx, 147)
		var req := Play.fort(s, ctx, 20)
		req.site.fort.side = side
		sim = formed(req, {"mode": "full", "why": "assault"})
		var why := bad_ground(sim)
		if why != "": bad.append(side + ": " + why)
		for n in sim.deployment.ground.size():
			var p := Vector2((n % sim.map.width_tiles + 0.5) * 16.0, (n / sim.map.width_tiles + 0.5) * 16.0)
			if sim.deployment.ground[n] != 0 and sim.deployment._walls.has_point(p): bad.append(side + ": inside the walls at %s" % p)
		if sim.place._watch() != null or sim.place.alarm_at >= 0.0: bad.append(side + ": the gates see them at once")
		sim.dispose()
	check(bad.is_empty(), "before a camp, at any gate, it stays outside the walls %s" % str(bad.slice(0, 3)))
	bad.clear()
	for seed in [147, 5]:
		var s := Play.campaign(ctx, seed)
		sim = formed(Play.village(s, ctx, "punish", 18), {"mode": "full", "why": "village"})
		var why := bad_ground(sim)
		if why != "": bad.append(why)
		sim.dispose()
	check(bad.is_empty(), "in a village it is the village %s" % str(bad))


## R6A.1: an ambush lies on both sides of the road, and the road stays open.
func _sides() -> void:
	print("\nBoth sides of the road")
	var thin := []
	var on_road := 0
	var refused := []
	var one := []
	for family in ["woodland", "open", "rocky"]:
		for seed in [3, 21, 147, 990]:
			for men in [40, 100]:
				var sim := field(family, men, seed, "prepared")
				var dep := sim.deployment
				var name := "%s seed %d, %d people" % [family, seed, men]
				if dep.across != "" or dep.far_side() < Array(dep.ground).count(Deployment.MEN) * 0.2: thin.append("%s: %d tiles, %s" % [name, dep.far_side(), dep.across])
				var stood := {}
				for f in sim.fighters: stood[sim.map.world_to_tile(f.pos)] = true
				for n in dep.ground.size():
					if dep.ground[n] == Deployment.MEN and sim.map.kind[n] in Deployment.ROADS:
						var t := Vector2i(n % sim.map.width_tiles, n / sim.map.width_tiles)
						if not range(-1, 2).any(func(dx): return range(-1, 2).any(func(dy): return stood.has(t + Vector2i(dx, dy)))): on_road += 1
				var moves := dep.arranged()
				if not dep.place(moves): refused.append(name)
				elif sim.lus_squads.map(func(q): return dep.side_of(q.anchor)).max() == sim.lus_squads.map(func(q): return dep.side_of(q.anchor)).min(): one.append(name)
				sim.dispose()
	check(thin.is_empty(), "on 24 roads, near and far side alike %s" % str(thin.slice(0, 3)))
	check(on_road == 0, "nobody is placed on the road the column comes down (%d tiles)" % on_road)
	check(refused.is_empty() and one.is_empty(), "drawn up by itself, the company waits on both sides of it %s %s" % [refused, one])
	var sim := field("woodland", 60, 147, "prepared")
	var dep := sim.deployment
	var first: HybridSim.Squad = sim.lus_squads[0]
	var second: HybridSim.Squad = sim.lus_squads[1]
	var seats := {}
	for n in range(0, dep.ground.size(), 5):
		var p := Vector2((n % sim.map.width_tiles + 0.5) * 16.0, (n / sim.map.width_tiles + 0.5) * 16.0)
		if dep.ground[n] != Deployment.MEN: continue
		var q := first if dep.side_of(p) > 0.0 else second
		if not seats.has(q) and dep.place([dep.move(q, {"at": p, "heading": (dep._enemy - p).angle()})]): seats[q] = p
	check(seats.size() == 2 and dep.side_of(first.anchor) == 1.0 and dep.side_of(second.anchor) == -1.0, "one band goes to one side by hand and another to the other")
	var stood := positions(sim)
	dep.begin()
	check(positions(sim) == stood, "and the battle begins with a band on either side")
	sim.dispose()
	sim = field("woodland", 60, 147, "prepared")
	dep = sim.deployment
	var home := dep._home_side()
	for n in sim.map.reach.size():
		if dep.side_of(Vector2((n % sim.map.width_tiles + 0.5) * 16.0, (n / sim.map.width_tiles + 0.5) * 16.0)) == -home and sim.map.kind[n] not in Deployment.ROADS: sim.map.cost[n] = 0.0
	for q in sim.lus_squads:     # whoever was over there is brought back first
		if dep.side_of(q.anchor) == -home:
			for m in q.members: m.pos = sim.hero.pos
			q.anchor = sim.hero.pos
	sim.deployment = Deployment.new(sim, {"mode": "full", "why": "ambush"})
	dep = sim.deployment
	check(dep.across != "" and dep.far_side() == 0, "where rock closes the far side it says so: \"%s\"" % dep.across)
	check(dep.arranged().all(func(m): return dep.side_of(m.at) == home), "and nobody is sent there")
	sim.dispose()


## R6A.1: a company of any size has room, and no two men start on one spot.
func _room() -> void:
	print("\nRoom for everybody")
	var tight := []
	var stuck := []
	var small := []
	var took := 0
	for family in ["woodland", "open", "rocky"]:
		for initiative in ["prepared", "player", "meeting"]:
			for men in [25, 60, 100, 150]:
				var sim := field(family, men, 21 if men != 100 else 5, initiative)
				var dep := sim.deployment
				var name := "%s %s, %d people" % [family, initiative, men]
				if closest(sim) < 14.0: tight.append("%s: %.0f px" % [name, closest(sim)])
				if not dep.place(dep.bands().map(func(q): return dep.move(q))): stuck.append(name + " as they stand")
				var t := Time.get_ticks_msec()
				var moves := dep.arranged()
				took = maxi(took, Time.get_ticks_msec() - t)
				if not dep.place(moves) or closest(sim) < 14.0: stuck.append(name + " drawn up")
				var share := Array(dep.ground).count(Deployment.MEN) / float(range(sim.map.cost.size()).filter(func(n): return sim.map.cost[n] > 0.0 and sim.map.reach[n] == 1).size())
				if share < {"prepared": 0.35, "player": 0.14, "meeting": 0.05}[initiative]: small.append("%s: %d%%" % [name, roundi(share * 100)])
				sim.dispose()
	for place in ["village", "fort"]:
		var s := Play.campaign(ctx, 147)
		var sim := formed(Play.village(s, ctx, "punish", 18) if place == "village" else Play.fort(s, ctx, 20), {"mode": "full", "why": "village" if place == "village" else "assault"})
		if closest(sim) < 14.0 or not sim.deployment.place(sim.deployment.arranged()) or closest(sim) < 14.0: stuck.append(place)
		sim.dispose()
	check(tight.is_empty(), "from 25 to 150 people, nobody starts on another man's feet %s" % str(tight.slice(0, 4)))
	check(stuck.is_empty(), "they can be placed where they stand, and drawn up by themselves, in the field, a village and before a camp %s" % str(stuck.slice(0, 4)))
	check(small.is_empty(), "and there is ground enough to choose from %s" % str(small.slice(0, 4)))
	check(took < 400, "drawn up in %d ms at most" % took)
	var sim := field("open", 60, 11, "player")
	var dep := sim.deployment
	var sq: HybridSim.Squad = sim.lus_squads[0]
	var wall := sq.anchor
	for i in 40:     # a rock where the second man would stand: he steps aside, and the rest keep their places
		wall = sq.anchor + Vector2.from_angle(i) * (20.0 + i * 3.0)
		if dep.problem([dep.move(sq, {"at": wall})]) == "": break
	var m := dep.move(sq, {"at": wall})
	var t := sim.map.world_to_tile(m.slots[1])
	sim.map.cost[sim.map.idx(t.x, t.y)] = 0.0
	m = dep.move(sq, {"at": wall})
	check(dep.place([m]) and sq.members.all(func(f): return sim.map.passable(f.pos)) and closest(sim) >= 14.0, "a man whose place is a rock steps beside it")
	sim.dispose()


## The two of our men who stand nearest to each other.
func closest(sim: HybridSim) -> float:
	var best := INF
	var ours: Array = sim.fighters.filter(func(f): return f.side == "lus")
	for i in ours.size():
		for j in i: best = minf(best, ours[i].pos.distance_to(ours[j].pos))
	return best


func _bands() -> void:
	print("\nMoving the bands")
	var sim := field("open", 60, 11, "player")
	var dep := sim.deployment
	var was := positions(sim)
	for i in 400: sim.step()
	check(positions(sim) == was and sim.tick_count == 0 and sim.sim_time == 0.0 and sim.fighters.all(func(f): return f.stamina == sim.hero.stamina or not f.is_hero),
		"four hundred steps later nobody has moved and no time has passed")
	var sq: HybridSim.Squad = sim.lus_squads[0]
	var from := sq.anchor
	var back: Vector2 = (from - sim.rom_squads[0].centroid()).normalized()
	var to := Vector2.INF
	for reach in range(30, 160, 10):      # somewhere behind them that will do
		for turn in 12:
			var p := from + back.rotated(turn * 0.4 - 2.2) * reach
			if dep.problem([dep.move(sq, {"at": p, "heading": 1.0, "form": COMPACT})]) == "": to = p
	check(to != Vector2.INF, "there is somewhere else to put them")
	var there := dep.move(sq, {"at": to, "heading": 1.0, "form": COMPACT})
	check(dep.place([there]), "the band goes there")
	var slots: PackedVector2Array = there.slots
	check(sq.alive_members().all(func(f): return slots.has(f.pos) and is_equal_approx(f.heading, 1.0)) and sq.formation == COMPACT, "every man in his own place in the formation, facing that way")
	check(not dep.place([dep.move(sq, {"at": sim.rom_squads[0].centroid()})]) and dep.problem([dep.move(sq, {"at": sim.rom_squads[0].centroid()})]) == "Too close to the Romans.", "not among the Romans")
	check(not dep.place([dep.move(sq, {"at": Vector2(24, 24)})]) and sq.anchor == to, "not at the edge of the field, and they stay where they were")
	check(dep.problem([dep.move(sq, {"at": sim.lus_squads[1].anchor})]) == "Your men already stand there.", "not on top of another band")
	var turned := dep.turned([sq], PI / 12.0)
	var h := sq.heading
	check(dep.problem(turned) != "" or dep.place(turned) and is_equal_approx(sq.heading, wrapf(h + PI / 12.0, -PI, PI)), "they turn by fifteen degrees")
	var hero_to := sim.hero.pos + back * 40.0
	for turn in 12:
		if dep.problem([dep.move(sim.hero_squad, {"at": hero_to})]) == "": break
		hero_to = sim.hero.pos + back.rotated(turn * 0.5) * 48.0
	check(dep.place([dep.move(sim.hero_squad, {"at": hero_to})]) and sim.hero.pos.distance_to(hero_to) < 1.0, "Viriato stands where he is put")
	var wide := dep.widened([sq], 2)
	check(int(wide[0].files) == sim.files_of(sq.alive_count(), COMPACT) + 2, "a band can be drawn up wider")
	var row := dep.abreast(sim.lus_squads, from, sq.heading)
	var apart := []
	for i in range(1, row.size()):
		for a in row[i - 1].slots:
			for b in row[i].slots: apart.append(a.distance_to(b))
	check(row.size() == sim.lus_squads.size() and apart.min() >= 14.0, "three bands put down together stand side by side, %d px apart at least" % int(apart.min()))
	dep.reset()
	check(positions(sim) == was and sq.formation == LINE, "Reset puts everybody back where he stood")
	dep.place([dep.move(sq, {"at": to, "heading": 1.0, "form": COMPACT})])
	var chosen := positions(sim)
	check(dep.begin() and sim.deployment == null and positions(sim) == chosen, "the battle starts from there")
	check(not dep.begin(), "and it starts once")
	check(not dep.place([dep.move(sq, {"at": from})]) and positions(sim) == chosen, "nobody is moved by hand after that")
	dep.reset()
	check(positions(sim) == chosen, "nor put back")
	for i in 20: sim.step()
	check(sim.tick_count == 20 and sq.alive_members().all(func(f): return f.pos.distance_to(chosen[f.id - 1]) < 30.0) and sq.formation == COMPACT, "they hold the place they were given")
	sim.dispose()
	# a real battle, drawn up and fought to the end, is counted once and whole
	var req := Perf.request(ctx, 50, 21)
	Perf.place(req, "open", "road")
	req.initiative = "player"
	sim = formed(req, {"mode": "full", "why": "planned"})
	dep = sim.deployment
	dep.place(dep.reformed(sim.lus_squads, LOOSE))
	dep.begin()
	for t in 60 * 260:
		if sim.ended: break
		if t % 60 == 0: sim.cmd_attack_nearest(sim.lus_squads)
		sim.step()
	var out := HybridCampaignAdapter.to_result(sim, req, ctx.rules)
	check(sim.ended and out.warriors.size() == req.sides[0].warriors.size(), "a battle fought from there comes back to the campaign with every man accounted for")
	sim.dispose()
	# allies
	req = Perf.request(ctx, 60, 33)
	Perf.place(req, "open", "road")
	req.initiative = "player"
	req.sides[0]["allies"] = [{"id": "warband", "men": 9}]
	sim = formed(req, {"mode": "full", "why": "planned"})
	dep = sim.deployment
	var ally: HybridSim.Squad = sim.lus_squads.filter(func(q): return q.ally != "")[0]
	check(ally.ally == "warband" and ally.members.size() == 9 and ally.members.all(func(f): return f.warrior_id == ""), "Penedo's men are there, and are marked as his")
	var seat := ally.anchor
	var far := Vector2.INF
	for ring in range(9, 18):
		for turn in 24:
			var p := seat + Vector2.from_angle(turn * TAU / 24.0) * ring * 16.0
			if sim.map.passable(p) and dep.problem([dep.move(ally, {"at": p})]) == "They will shift a little if you ask, no more.": far = p
	check(far != Vector2.INF and not dep.place([dep.move(ally, {"at": far})]), "they do not go across the field for us")
	var near := false
	for turn in 24:
		near = near or dep.problem([dep.move(ally, {"at": seat + Vector2.from_angle(turn * TAU / 24.0) * 32.0})]) == ""
	check(near, "but they will shift a few steps")
	sim.dispose()


func _works() -> void:
	print("\nWhat the company brought")
	var req := Perf.request(ctx, 50, 21)
	Perf.place(req, "woodland", "road")
	req.initiative = "prepared"
	req.sides[0]["works"] = {"stakes": 2, "fire_roll": 1}
	var sim := formed(req, {"mode": "full", "why": "ambush"})
	var spots := []
	for n in sim.deployment.ground.size():
		var p := Vector2((n % sim.map.width_tiles + 0.5) * 16.0, (n / sim.map.width_tiles + 0.5) * 16.0)
		if sim.preparation_trigger("stakes", p) != Vector2.INF and spots.all(func(q): return q.distance_to(p) > 110.0): spots.append(p)
	check(spots.size() >= 3, "there are places for a palisade (%d)" % spots.size())
	if spots.size() >= 3:
		check(sim.prepare_guerrilla("stakes", spots[0]) and sim.prepare_guerrilla("stakes", spots[1]) and sim.prepared_works("stakes").size() == 2, "two were brought and two are set down")
		check(sim.prepare_guerrilla("stakes", spots[2]) and sim.prepared_works("stakes").size() == 2 and sim.map.passable(spots[1]) and not sim.map.passable(spots[2]), "a third only moves the second")
		check(not sim.map.passable(spots[0]), "and the first still stands")
		check(sim.remove_preparation(sim.prepared_works("stakes")[0]) and sim.map.passable(spots[0]) and sim.prepared_works().size() == 1, "one can be taken back by itself")
		sim.deployment.reset()
		check(sim.prepared_works().is_empty() and sim.map.passable(spots[2]) and sim._fence.is_empty(), "Reset takes them all back")
	sim.works = {"stakes": 0}
	check(spots.is_empty() or sim.preparation_trigger("stakes", spots[0]) == Vector2.INF and sim.prep_problem == "You carry none of those.", "with none there is nothing to set down")
	sim.dispose()
	sim = field("open", 60, 11, "meeting")
	sim.works = {"stakes": 2, "fire_roll": 1}
	var any := false
	for n in range(0, sim.deployment.ground.size(), 7):
		any = any or sim.preparation_trigger("stakes", Vector2((n % sim.map.width_tiles + 0.5) * 16.0, (n / sim.map.width_tiles + 0.5) * 16.0)) != Vector2.INF
	check(not any, "with little time nothing is built")
	sim.dispose()


## The request a party makes when it meets the company, `h` hours after it came into sight.
func met(s: Dictionary, h: float, initiative := "meeting") -> Dictionary:
	var p := Rome.party(s, "patrol_1")
	s.encounter.pending = null
	s.intel.known[p.id] = {"pos": p.pos, "h": s.hours, "kind": p.kind, "men": p.men, "how": "seen", "since": float(s.hours) - h}
	if h < 0.0: s.intel.known.erase(p.id)
	return Encounters.freeze(s, ctx, p, initiative)


func _campaign() -> void:
	print("\nHow much time there is, and why")
	var s := Play.campaign(ctx, 147)
	var says := func(h: float, initiative := "meeting") -> Array:
		var t: Dictionary = met(s, h, initiative).deployment
		return [t.mode, t.why]
	check(says.call(-1.0) == ["none", "surprised"] and says.call(0.5, "roman") == ["none", "surprised"], "Romans nobody saw, or only at the last moment: none")
	check(says.call(2.0) == ["limited", "warned"] and says.call(2.0, "roman") == ["limited", "warned"], "seen two hours before: a little")
	check(says.call(6.0) == ["full", "stood"], "watched for six hours: all of it")
	check(says.call(-1.0, "prepared") == ["full", "ambush"] and says.call(-1.0, "player") == ["full", "planned"], "our ambush, or our own attack: all of it")
	check(Play.village(Play.campaign(ctx, 147), ctx).deployment.why == "village" and Play.village(Play.campaign(ctx, 147), ctx, "punish", 20, false).deployment == {"mode": "none", "why": "late", "warning_h": 0.0}, "a village: only when we were there first")
	var f := Play.campaign(ctx, 147)
	check(Play.fort(f, ctx).deployment.why == "assault" and not f.encounter.pending.site.fort.scouted, "a camp: always, and it says that nobody looked inside")
	f = Play.campaign(ctx, 147)
	f.intel["forts"] = {"%s" % f.forts[0].id: {"h": float(f.hours) - 24.0, "garrison": 24, "food_days": 5}}
	check(Play.fort(f, ctx).site.fort.scouted, "or that somebody did, a day ago")
	var old := met(s, 2.0).duplicate(true)
	old.erase("deployment")
	check(HybridCampaignAdapter.deployment_of(old) == {"mode": "none", "why": "surprised"} and HybridCampaignAdapter.deployment_of(old, "raid").why == "raid", "a battle saved before R5E goes by who had the initiative")
	s = Play.campaign(ctx, 147)
	var since := []
	var p := Rome.party(s, "patrol_1")
	p.pos = [s.company.pos[0] + 1.0, s.company.pos[1]]
	for i in 6:
		s.hours += 0.25
		Vision.update_intel(s, ctx)
		since.append(s.intel.known.patrol_1.since)
	check(since.all(func(x): return x == since[0]), "the time is counted from the moment they came into sight")
	p.pos = [s.company.pos[0] + 60.0, s.company.pos[1]]
	s.hours += 0.25
	Vision.update_intel(s, ctx)
	p.pos = [s.company.pos[0] + 1.0, s.company.pos[1]]
	s.hours += 0.25
	Vision.update_intel(s, ctx)
	check(s.intel.known.patrol_1.since == s.hours, "and again when they were lost from sight")

	print("\nWhat a palisade costs")
	s = Play.campaign(ctx, 147)
	var rules: Dictionary = ctx.rules.works
	s.company.pos = [ctx.region.site_pos(s.settlements[0].id).x, ctx.region.site_pos(s.settlements[0].id).y]
	s.romans.map(func(x): x.active = false)
	check(not s.company.has("works") and Commands.make_why(s, ctx, "stakes") == "", "a campaign starts with none, and a village has the timber")
	var food := float(s.company.food)
	var silver := int(s.company.silver)
	check(Commands.make(s, ctx, "stakes").ok and s.company.food == food - rules.stakes.food and not s.company.has("works"), "it is paid when it is begun")
	check(Commands.make(s, ctx, "fire_roll").why == "busy" and Commands.train_why(s, ctx) != "", "and meanwhile the men do nothing else")
	s = JSON.parse_string(JSON.stringify(s))
	while s.company.has("making"): WorldSim.step(s, ctx, 1)
	check(float(s.hours) - float(s.company.busy_until) < 0.5 and s.company.works == {"stakes": 1}, "it is ready when the hours are up, once, also across a save")
	var load := Company.load_factor(s, ctx)
	check(Commands.make(s, ctx, "fire_roll").ok and int(s.company.silver) == silver - rules.fire_roll.silver, "the ball of straw costs silver")
	while s.company.has("making"): WorldSim.step(s, ctx, 1)
	s.company.works.stakes = int(rules.most)
	check(Commands.make_why(s, ctx, "stakes") == "works_full" and Company.load_factor(s, ctx) <= load, "there is a limit, and they weigh")
	s.company.works.stakes = 0
	s.company.food = 1.0
	check(Commands.make_why(s, ctx, "stakes") == "no_food", "no food, no palisade")
	s.company.food = 40.0
	s.company.silver = 0
	check(Commands.make_why(s, ctx, "fire_roll") == "no_silver", "no silver, no straw")
	for at in ctx.region.sites:      # somewhere that is no village and no wood
		s.company.pos = [ctx.region.site_pos(at).x + 3.0, ctx.region.site_pos(at).y + 3.0]
		if ctx.region.kind_for(Region.cell_of(Vision.company_pos(s)), s.intel.paths) in ["plain", "road"] and Company.settlement_here(s, ctx, Vision.company_pos(s)).is_empty(): break
	s.company.silver = 50
	check(Commands.make_why(s, ctx, "stakes") == "no_timber" and Commands.make_why(s, ctx, "fire_roll") == "no_straw", "nor in the open, far from both")

	print("\nWhat a battle leaves of it")
	for won in [true, false]:
		s = Play.campaign(ctx, 147)
		s.company["works"] = {"stakes": 3, "fire_roll": 1}
		met(s, 6.0)
		s = JSON.parse_string(JSON.stringify(s))     # saved with the battle still waiting, and loaded
		var req: Dictionary = s.encounter.pending
		Perf.place(req, "woodland", "road")
		check(req.sides[0].works == {"stakes": 3.0, "fire_roll": 1.0} and req.deployment.why == "stood", "saved and loaded, the battle still knows what was brought and how much time there is")
		var sim := formed(req, req.deployment)
		var set_down := 0
		for n in sim.deployment.ground.size():
			if set_down < 2 and sim.prepare_guerrilla("stakes", Vector2((n % sim.map.width_tiles + 0.5) * 16.0, (n / sim.map.width_tiles + 0.5) * 16.0)) and sim.prepared_works().size() > set_down: set_down += 1
		sim.deployment.begin()
		sim.prepared_works()[0].used = true     # one was pulled down
		for m in sim.fighters:
			if (m.side == "rom") == won:
				m.hp = 0.0
				m.alive = false
		for i in 600:
			if sim.ended: break
			sim.step()
		var out := HybridCampaignAdapter.to_result(sim, req, ctx.rules)
		sim.dispose()
		check(out.telemetry.works == {"stakes": {"placed": 2, "spent": 1}} and bool(out.field_held) == won, "%s: two were set down and one was pulled down" % ("won" if won else "lost"))
		var forged: Dictionary = out.duplicate(true)
		forged.telemetry.works.stakes.placed = 9
		check(Encounters.validate(s, forged) == "works", "a result that used more than was brought is refused")
		var done := Encounters.apply(s, ctx, out)
		check(done.ok and int(s.company.works.stakes) == (2 if won else 1) and int(s.company.works.fire_roll) == 1, "the field is ours: the whole one comes back" if won else "the field is lost: both stay there, and what was never unloaded comes home")
		check(Encounters.apply(s, ctx, out).why == "already_applied" and int(s.company.works.stakes) == (2 if won else 1), "and never twice")
	s = Play.campaign(ctx, 147)
	s.company["works"] = {"stakes": 2}
	met(s, 6.0)
	Encounters.withdraw(s, ctx)
	check(s.company.works == {"stakes": 2}, "leaving without a fight costs none")


## The panel and the keys, on the real screen without a window.
func _screen() -> void:
	print("\nThe screen")
	root.size = Vector2i(1600, 900)
	for terms in [{"mode": "full", "why": "planned"}, {"mode": "limited", "why": "warned"}, {"mode": "none", "why": "surprised"}]:
		var req := Perf.request(ctx, 40, 11)
		Perf.place(req, "open", "road")
		req.initiative = "player"
		req.deployment = terms
		req.sides[0]["works"] = {"stakes": 1}
		var main := HybridMain.new()
		main.campaign_request = req
		main.campaign_rules = ctx.rules
		root.add_child(main)
		main.set_process(false)
		await process_frame
		main.hud.mode_chosen.emit(HybridSim.ControlMode.MODE_B_HYBRID)
		await process_frame
		var hud := main.hud
		var sim := main.sim
		check((sim.deployment != null) == (terms.mode != "none") and hud._prep_panel.visible == (terms.mode != "none"), "%s: the panel is %s" % [terms.mode, "open" if terms.mode != "none" else "not there"])
		if terms.mode == "none":
			check(not main._paused, "and the battle is on")
			main.queue_free()
			continue
		hud.sync(sim)
		check(hud._prep_title.text == sim.encounter_title and HybridHud.TERMS[terms.why] in hud._prep_terms.text, "it says where, and why there is time: %s" % hud._prep_terms.text)
		check(not hud._prep_fire.visible and not hud._order_row.visible, "nothing on it that cannot be used now")
		check(hud._prep_stakes.is_visible_in_tree() == (terms.mode == "full"), "what was brought is offered only when there is time to set it")
		main._unhandled_input(_key(KEY_X))
		main._unhandled_input(_key(KEY_R))
		check(sim.lus_squads.all(func(q): return q.order == "defend"), "nobody marches or retreats before the battle")
		main._unhandled_input(_key(KEY_1))
		main._unhandled_input(_key(KEY_C))
		var stood := positions(sim)
		for i in 30: main.sim.step()
		check(sim.tick_count == 0 and positions(sim) == stood, "an order to attack waits for the battle to begin")
		hud.sync(sim)
		check(sim.selected_squads() == [sim.lus_squads[0]] and sim.lus_squads[0].name in hud._prep_band.text, "1 chooses the first band and the panel names it: %s" % hud._prep_band.text)
		var form := sim.lus_squads[0].formation
		main._unhandled_input(_key(KEY_TAB))
		check(sim.lus_squads[0].formation != form, "Tab changes its formation")
		hud._deploy_btns.reset.pressed.emit()
		check(sim.lus_squads[0].formation == form and sim.lus_squads[0].order == "defend", "Reset gives it back")
		if terms.mode == "full":
			main._unhandled_input(_key(KEY_T))
			check(positions(sim) != stood and sim.deployment != null and hud._prep_status.text == "", "T draws the company up by itself, and the battle still waits")
		hud._prep_begin.pressed.emit()
		hud.sync(sim)
		check(sim.deployment == null and not main._paused and not hud._prep_panel.visible, "Begin Battle closes the panel and starts it")
		main._toggle_pause()
		check(sim.deployment == null and main._paused, "a pause later is only a pause")
		main.queue_free()
		await process_frame


func _key(code: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = true
	return ev
