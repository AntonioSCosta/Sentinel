extends SceneTree
## R5A: the ground made for a campaign battle (scripts/world/battlefield_generator.gd), checked from outside: real requests, the
## real adapter and the real simulation, not the generator's own opinion of its work.
##   godot --headless --path . -s res://tools/test_battlefields.gd [-- --seeds=100] [--part=ground|rules|campaign] [--family=rocky]

const PerfBattle := preload("res://tools/perf_battle.gd")
const G := preload("res://scripts/world/battlefield_generator.gd")
const K := EaglesRoadMap.TileKind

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
	var seeds := 100
	var part := ""
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seeds="): seeds = int(a.get_slice("=", 1))
		if a.begins_with("--part="): part = a.get_slice("=", 1)
		if a.begins_with("--family="): only = a.get_slice("=", 1)
	ctx = SimContext.micro_valley()
	if part in ["", "rules"]:
		_same_and_different()
		_place()
		_ground_counts()
		_gives_up_honestly()
	if part in ["", "campaign"]:
		await _campaign()
	if part in ["", "ground"]:
		for family in ["woodland", "open", "rocky"]:
			if only in ["", family]:
				_many(family, seeds)
	print("\nBATTLEFIELDS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


## A request on some land: `n` people in all.
func request(family: String, n: int, seed: int, initiative := "meeting", road := "road", cargo := false, heading := Vector2.RIGHT) -> Dictionary:
	var req := PerfBattle.request(ctx, n, 147)
	req.seed = seed
	req.initiative = initiative
	PerfBattle.place(req, family, road)
	req.battlefield.heading = [heading.x, heading.y]
	if road != "" and absf(heading.y) > absf(heading.x):     # the road runs north and south instead
		var rows: Array = req.site.patch.rows
		for y in 7:
			rows[y] = "%s%s%s" % [rows[0].substr(0, 3), rows[3][3], rows[0].substr(0, 3)]
	req.sides[1].cargo = {"food": 20, "silver": 0} if cargo else null
	if cargo: req.encounter_type = "assalto-coluna"
	return req


func make(req: Dictionary) -> Dictionary:
	return G.generate(G.spec_of(req))


static func digest(made: Dictionary) -> String:
	var m: EaglesRoadMap = made.map
	return var_to_str([m.kind, m.elev, m.cost, m.cover, m.props, m.road_waypoints, m.trail_waypoints, m.exits, made.encounter]).md5_text()


## The share of tiles where one can stand on one ground and not on the other, or where one hides and the other does not.
static func difference(a: EaglesRoadMap, b: EaglesRoadMap) -> float:
	var n := 0
	for i in mini(a.kind.size(), b.kind.size()):
		if (a.cost[i] > 0.0) != (b.cost[i] > 0.0) or (a.cover[i] >= 0.45) != (b.cover[i] >= 0.45) or (a.elev[i] == 2) != (b.elev[i] == 2):
			n += 1
	return float(n) / a.kind.size()


func _same_and_different() -> void:
	print("\n== The same place and seed, the same ground; another seed, another ground ==")
	for family in ["woodland", "open", "rocky"]:
		var req := request(family, 40, 77, "prepared")
		check(digest(make(req)) == digest(make(req.duplicate(true))), family + ": the same request gives the same ground, tile by tile")
		var maps := range(8).map(func(i): return make(request(family, 40, 900 + i * 31, "prepared")))
		var least := 1.0
		var posts := {}
		for i in maps.size():
			posts[maps[i].encounter.squads[0].pos] = true
			for j in i:
				least = minf(least, difference(maps[i].map, maps[j].map))
		var enough: float = {"woodland": 0.2, "open": 0.03, "rocky": 0.12}[family]
		check(least >= enough, "%s: between any two of eight seeds at least %d%% of the ground hides, stops or lifts differently (%.0f%%)" % [family, roundi(enough * 100), least * 100])
		check(posts.size() >= 7, "%s: and the company starts somewhere else (%d places of 8)" % [family, posts.size()])


func _place() -> void:
	print("\n== The ground is that of the place on the map ==")
	var share := func(m: EaglesRoadMap, test: Callable) -> float:
		var n := 0
		for i in m.kind.size():
			if test.call(m, i): n += 1
		return float(n) / m.kind.size()
	var mean := func(family: String, test: Callable) -> float:
		return range(6).reduce(func(sum, i): return sum + share.call(make(request(family, 40, 300 + i)).map, test), 0.0) / 6.0
	var wood := func(m, i): return m.cover[i] >= 0.45
	var rock := func(m, i): return m.cost[i] <= 0.0
	var w := [mean.call("woodland", wood), mean.call("open", wood), mean.call("rocky", wood)]
	var r := [mean.call("woodland", rock), mean.call("open", rock), mean.call("rocky", rock)]
	check(w[0] > 0.35 and w[1] < 0.1 and w[2] < 0.25, "a forest hides men on %d%% of its ground, a plain on %d%%, the hills on %d%%" % [w[0] * 100, w[1] * 100, w[2] * 100])
	check(r[2] > r[1] * 2.0 and r[2] > r[0] * 2.0 and r[2] > 0.05, "rock stops men on %.1f%% of the hills, %.1f%% of a forest, %.1f%% of a plain" % [r[2] * 100, r[0] * 100, r[1] * 100])
	var req := request("open", 40, 5)
	req.site.patch.rows = ["fffffff", "fffffff", "fffffff", "...=...", ".......", ".......", "......."]
	req.battlefield.heading = [0.0, 1.0]
	var north := 0
	var south := 0
	for i in 6:
		req.seed = 40 + i
		var m: EaglesRoadMap = make(req).map
		for n in m.kind.size():
			if m.cover[n] >= 0.45:
				if n / m.width_tiles < m.height_tiles / 2: north += 1
				else: south += 1
	check(north > south * 1.5, "with the forest to the north on the map, the trees are to the north on the field (%d tiles against %d)" % [north, south])
	for way in [["east", Vector2.RIGHT], ["west", Vector2.LEFT], ["south", Vector2.DOWN], ["north", Vector2.UP]]:
		var m: EaglesRoadMap = make(request("open", 40, 11, "prepared", "road", true, way[1])).map
		var run := (m.road_waypoints[-1] - m.road_waypoints[0]).normalized()
		check(run.dot(way[1]) > 0.85, "a column going %s on the map goes %s on the field" % [way[0], way[0]])
	var none: EaglesRoadMap = make(request("woodland", 40, 11, "meeting", "")).map
	check(none.road_style == "" and not K.ROAD in Array(none.kind), "no road on the map, no road on the field")
	check(make(request("woodland", 40, 11, "prepared", "", true)).map.road_style == "track", "a convoy that left the road still has a track under its wheels")
	var wet := false
	for family in ["woodland", "open", "rocky"]:
		for i in 6:
			for k in make(request(family, 60, 70 + i)).map.kind:
				if k in [K.WATER, K.FORD, K.BRIDGE]: wet = true
	check(not wet, "and never a river that is not on the map")
	var sizes := [20, 50, 90, 150].map(func(n): return make(request("open", n, 9)).map.width_tiles)
	check(sizes[0] == 64 and sizes[0] < sizes[1] and sizes[1] < sizes[2] and sizes[2] < sizes[3] and sizes[3] <= 110, "20, 50, 90 and 150 people fight on fields %s tiles wide" % str(sizes))


## What the land does to a fight, with no bonus written for any of them.
func _ground_counts() -> void:
	print("\n== The ground does something ==")
	var hidden := {}
	for family in ["woodland", "open"]:
		var n := 0
		var all := 0
		for i in 6:
			var sim := start(request(family, 40, 210 + i, "prepared"))
			sim.step()
			for f in sim.fighters:
				if f.side == "lus":
					all += 1
					n += 1 if f.concealed else 0
		hidden[family] = float(n) / all
	check(hidden.woodland > 0.6 and hidden.open < 0.3, "waiting beside the road, %d%% of the company is hidden in a forest and %d%% on a plain" % [hidden.woodland * 100, hidden.open * 100])
	var narrow := func(family: String) -> float:
		var sum := 0.0
		for i in 8:
			var m: EaglesRoadMap = make(request(family, 40, 610 + i, "prepared", "road", true)).map
			var least := 1000.0
			for k in range(int(m.road_waypoints.size() * 0.55), m.road_waypoints.size() - 3):
				var across := (m.road_waypoints[k + 1] - m.road_waypoints[k - 1]).normalized().orthogonal()
				var wide := 0.0
				for side in [-1.0, 1.0]:
					var d := 0.0
					while d < 200.0 and m.passable(m.road_waypoints[k] + across * side * d): d += 8.0
					wide += d
				least = minf(least, wide)
			sum += least
		return sum / 8.0
	var gorge: float = narrow.call("rocky")
	var plain: float = narrow.call("open")
	check(gorge < 170.0 and plain > gorge * 1.6, "ahead of the convoy the hills leave the road %d px at the narrowest, the plain %d" % [gorge, plain])
	# hunters come; the company does not have to go looking for them
	var came := 0
	for i in 4:
		var sim := start(request("open", 40, 710 + i, "roman"))
		var first := _gap(sim)
		for t in 60 * 25: sim.step()
		if _gap(sim) < first - 120.0: came += 1
	check(came == 4, "Romans who came for the company walk at it (%d of 4 fields)" % came)
	var stood := 0
	for i in 4:
		var sim := start(request("open", 40, 710 + i, "player"))
		var first := _gap(sim)
		for t in 60 * 10: sim.step()
		if absf(_gap(sim) - first) < 60.0: stood += 1
		else: print("    ", 710 + i, ": from ", first, " to ", _gap(sim))
	check(stood == 4, "and those the company surprised on the march do not")


func _gap(sim: HybridSim) -> float:
	var best := INF
	for a in sim.fighters:
		for b in sim.fighters:
			if a.side == "lus" and b.side == "rom" and a.alive and b.alive: best = minf(best, a.pos.distance_to(b.pos))
	return best


func start(req: Dictionary) -> HybridSim:
	var made := make(req)
	var adapted := HybridCampaignAdapter.to_encounter(req, ctx.rules, made.encounter)
	if not adapted.ok:
		print("    adapter: ", adapted.errors)
		return null
	var sim := HybridSim.new(made.map, Nav2D.new(made.map))
	var res := sim.start_encounter(adapted.encounter, HybridSim.ControlMode.MODE_A_TACTICAL, int(req.seed))
	if not res.ok:
		print("    simulation: ", res.errors)
		return null
	return sim


## A family whose numbers cannot work: every try fails, the report says so and the last field can still be fought on.
func _gives_up_honestly() -> void:
	print("\n== When no ground will do ==")
	var land: Dictionary = G.rules().families.rocky
	var as_it_was: Dictionary = land.duplicate()
	land.crags = 900
	land.defile = false
	var req := request("rocky", 60, 3)
	var made := make(req)
	check(made.report.fallback and made.report.attempts == int(G.rules().tries) + 1 and made.report.rejected.size() == int(G.rules().tries), "solid rock is refused %d times and then said to be so" % made.report.rejected.size())
	check(made.report.problems.is_empty() and start(req) != null, "and the bare field that takes its place can be fought on")
	check(digest(made) == digest(make(req)), "the same one every time")
	for k in as_it_was: land[k] = as_it_was[k]


# --- a hundred seeds a family ---------------------------------------------------------------------------------------

func _many(family: String, seeds: int) -> void:
	print("\n== %s: %d seeds, from 14 to 150 people, every way of meeting ==" % [family.capitalize(), seeds])
	var first := 0
	var again := 0
	var fallback := 0
	var why := {}
	var bad := {}
	var ms := []
	var note := func(what: String, seed: int) -> void: bad[what] = bad.get(what, []) + [seed]
	for i in seeds:
		var seed := 5000 + i * 197
		var men: int = [14, 24, 36, 50, 72, 100, 150][i % 7]
		var cargo := i % 4 == 1
		var road: String = ["road", "track", "road", ""][i % 4]
		var req := request(family, men, seed, ["prepared", "meeting", "roman", "player"][(i / 4) % 4], road, cargo, [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP][(i / 3) % 4])
		var t := Time.get_ticks_usec()
		var made := make(req)
		ms.append((Time.get_ticks_usec() - t) / 1000.0)
		if made.report.fallback: fallback += 1
		elif made.report.attempts > 1: again += 1
		else: first += 1
		for r in made.report.rejected: why[r] = int(why.get(r, 0)) + 1
		var m: EaglesRoadMap = made.map
		var enc: Dictionary = made.encounter
		var sim := start(req)
		if sim == null:
			note.call("the battle does not start", seed)
			continue
		var tight := 0
		for f in sim.fighters:
			if not m.passable(f.pos) or not m.reachable(f.pos): note.call("somebody starts inside an obstacle", seed)
			for o in sim.fighters:
				if o.id > f.id and o.pos.distance_to(f.pos) < 12.0: tight += 1
		if tight > sim.fighters.size() / 6: note.call("they start on top of each other", seed)
		if sim.stats.lus_total + sim.stats.rom_total != men and sim.fighters.size() != men: note.call("somebody is missing", seed)
		var nav := Nav2D.new(m)
		for f in sim.fighters.filter(func(x): return x.id % 5 == 1):
			var out: Vector2 = enc.roman_exit if f.side == "rom" else enc.exits[0].center
			if nav.find_path(f.pos, out).is_empty(): note.call("somebody cannot leave", seed)
		if cargo:
			if sim.cart == null: note.call("no wagon", seed)
			else:
				var d := sim.cart.road_dist
				while d < sim._road_len - 16.0:
					if not m.passable(sim.sample_road(d).pos): note.call("the wagon would be stopped", seed)
					d += 12.0
				if sim._road_len - sim.cart.road_dist < 220.0: note.call("the wagon is out in no time", seed)
				if nav.find_path(sim.hero.pos, sim.cart.pos).is_empty(): note.call("the wagon cannot be reached", seed)
				if m.road_style == "": note.call("a wagon off the road", seed)
		var gap := _gap(sim)
		if gap < 34.0: note.call("they start in contact (%d)" % gap, seed)
		if gap > 520.0: note.call("they start out of sight", seed)
		for ex in enc.exits:
			if ex.center.distance_to(sim.hero.pos) > maxf(m.width_px, m.height_px): note.call("the way out is too far", seed)
	ms.sort()
	print("  %d at the first try, %d after another try, %d fell back to the bare field %s; %d ms each, %d at worst" % [first, again, fallback, str(why) if not why.is_empty() else "", ms[ms.size() / 2], ms[-1]])
	check(bad.is_empty(), "%s: nobody in a rock, nobody shut in, every way out open, every wagon with a road %s" % [family, str(bad) if not bad.is_empty() else ""])
	check(fallback == 0, "%s: the bare field is not needed" % family)
	check(first >= int(seeds * 0.8), "%s: at least four in five come out right at once" % family)


# --- the campaign ---------------------------------------------------------------------------------------------------

func _campaign() -> void:
	print("\n== In the campaign ==")
	var s := WorldGen.new_campaign(147, ctx)
	var where := {}
	var wrong := []
	for y in ctx.region.height:
		for x in ctx.region.width:
			var cell := Vector2i(x, y)
			var kind := ctx.region.kind_at(cell)
			if kind in ["river", "mountain"]: continue
			s.company.pos = [x + 0.5, y + 0.5]
			s.encounter.pending = null
			var p := Rome.party(s, "patrol_1")
			var req := Encounters.freeze(s, ctx, p, "meeting")
			if kind in ["ford", "bridge"]:
				if req.battlefield.id != "o_vau": wrong.append([cell, "crossing"])
				continue
			if req.battlefield.id != "field": wrong.append([cell, req.battlefield.id])
			var spec := G.spec_of(req)
			where[spec.family] = int(where.get(spec.family, 0)) + 1
			if kind == "forest" and spec.family != "woodland" or kind == "hills" and spec.family != "rocky": wrong.append([cell, kind, spec.family])
			if kind == "road" and spec.road.get("kind", "") != "road": wrong.append([cell, "road lost"])
	check(wrong.is_empty(), "every cell of the valley gives its own land, and the crossings stay O Vau %s" % str(wrong))
	check(where.size() == 3, "the valley has all three: %s cells" % str(where))
	s = WorldGen.new_campaign(147, ctx)
	var camp := Rome.party(s, "patrol_1").duplicate(true)
	camp.kind = "praetor"
	camp.goal = {"kind": "camp"}
	check(Encounters.battlefield(ctx, Encounters._type(s, camp, "player"), "plain", "").id == "roman_camp", "a praetor's camp keeps its own ground")
	check(SimContext.load_from().rules.battlefields.default == "o_vau", "the older world keeps its fixed fields")

	# find them, fight where they are, live with it, find others somewhere else
	var seen := []
	for spot in [[3.5, 5.5], [9.5, 2.5], [5.5, 8.5]]:
		s = WorldGen.new_campaign(147, ctx)
		s.company.pos = spot
		var party := Rome.party(s, "patrol_1")
		party.men = 8
		party.pos = [spot[0] + 0.05, spot[1]]
		Encounters.detect(s, ctx)
		var req: Variant = s.encounter.pending
		if req == null:
			check(false, "a patrol beside the company at %s is met" % str(spot))
			continue

		check(digest(make(req)) == digest(make(SaveGame.deserialize(SaveGame.serialize(s), ctx).state.encounter.pending)), "at %s: saved with the battle waiting and opened again, the ground is the same" % str(spot))
		var main: HybridMain = load("res://scenes/hybrid_combat.tscn").instantiate()
		main.campaign_request = req
		main.campaign_rules = ctx.rules
		root.add_child(main)
		await process_frame
		check(main.current_scenario_id == "field" and main.map.kind.size() == main.map.width_tiles * main.map.height_tiles and main.cam.world_size == Vector2(main.map.width_px, main.map.height_px), "the battle opens on it (%s, %d x %d) and the camera knows its size" % [main.field_report.family, main.map.width_tiles, main.map.height_tiles])
		for corner in [Vector2(-900, -900), Vector2(9000, 9000)]:
			main.cam.frame(corner, 1.45)
			if not Rect2(Vector2(-30, -30), main.cam.world_size + Vector2(60, 60)).has_point(main.cam.position): check(false, "the camera leaves the field")
		seen.append(main.map)
		main._start_battle(HybridSim.ControlMode.MODE_A_TACTICAL)
		main.set_process(false)
		var t := 0
		while not main.sim.ended and t < 60 * 150:
			if t % 90 == 0:
				main.sim.cmd_attack_nearest((main.sim.lus_squads + [main.sim.hero_squad]).filter(func(q): return q.alive_count() > 0 and not main.sim.in_melee(q)))
			main.sim.step()
			t += 1
		check(main.sim.ended, "it is fought to an end in %d s (%s)" % [t / 60, str(main.sim.stats.get("verdict", ""))])
		var result := HybridCampaignAdapter.to_result(main.sim, req, ctx.rules)
		check(result.telemetry.scenario == "field" and Encounters.apply(s, ctx, result).ok and s.encounter.pending == null, "and the campaign takes the result")
		main.queue_free()
		await process_frame
	check(seen.size() == 3 and [[0, 1], [0, 2], [1, 2]].all(func(q): return seen[q[0]].kind != seen[q[1]].kind), "three meetings, three different grounds")
