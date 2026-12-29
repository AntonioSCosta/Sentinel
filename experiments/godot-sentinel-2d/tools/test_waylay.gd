extends SceneTree
## R6A.1: an ambush laid ahead of a convoy, from what the company knows and nothing else.
##   godot --headless --path . -s res://tools/test_waylay.gd

var failed := 0
var passed := 0
var ctx: SimContext


func check(ok: bool, what: String) -> void:
	if ok: passed += 1
	else: failed += 1
	print("  [%s] %s" % ["PASS" if ok else "FAIL", what])


func _initialize() -> void:
	ctx = SimContext.micro_valley()
	_knowledge()
	_laid()
	_missed()
	_saved()
	print("\ntest_waylay: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


## A campaign with only the convoy abroad, seen on the road and walking.
func _sighted(seed_ := 147) -> Dictionary:
	var s := WorldGen.new_campaign(seed_, ctx)
	for p in s.romans:
		if p.kind != "convoy": p.active = false
	for b in s.get("bands", []): b.active = false
	for v in s.settlements: v.talk_day = 1 << 20     # nobody tells anything
	for i in 200:
		WorldSim.step(s, ctx, 1)
		if s.intel.known.get("convoy_1", {}).has("dir"): break
	s.intel.rumours.clear()
	s.chronicle = s.chronicle.filter(func(e): return e.code != "convoy_left")     # the news of its leaving names where it goes
	return s


func _knowledge() -> void:
	print("\nwhat is known")
	var s := _sighted()
	var r := Waylay.read(s, ctx, "convoy_1")
	check(not r.is_empty() and r.seen and s.intel.known.convoy_1.loaded, "carts seen on the road")
	check(r.to == "" and not r.sure and r.road.size() > 3 and r.wait == "", "nobody told us where they go: only the road ahead of them (%d cells)" % r.road.size())
	check(not Exploration.knows(s, "fort_alta") and not str(r).contains("fort_alta") and not str(Waylay.spots(s, ctx, "convoy_1")).contains("fort_alta"), "a camp we never found is never named")
	# the truth changes, what we know does not: the answer may not change
	var before := str([Waylay.read(s, ctx, "convoy_1"), Waylay.spots(s, ctx, "convoy_1")])
	var p := Rome.party(s, "convoy_1")
	var truth := p.duplicate(true)
	p.pos = [12.5, 2.5]
	p.path = []
	p.goal = {"kind": "back"}
	p.men = 99
	p.cargo = {"food": 0, "silver": 0, "items": []}
	check(str([Waylay.read(s, ctx, "convoy_1"), Waylay.spots(s, ctx, "convoy_1")]) == before, "and nothing it says comes from where they really are, their orders or their load")
	for k in truth: p[k] = truth[k]
	# somebody says where it goes
	s.intel.rumours.append({"id": 900, "kind": "convoy", "args": {"about": "convoy_1", "to": "fort_alta", "from": "vau", "manifest": "grain"}, "h": s.hours, "until": float(s.hours) + 48.0})
	r = Waylay.read(s, ctx, "convoy_1")
	check(r.to == "fort_alta" and r.sure, "told by a village, it is named, and as something we were told")
	s.intel.rumours.clear()
	Chronicle.add(s, ctx, "convoy_left", {"id": "convoy_1", "to": "fort_alta"})
	check(Waylay.read(s, ctx, "convoy_1").sure, "and so does the news of its leaving, which the player reads too")
	s.chronicle.pop_back()
	Exploration._raise(s, ctx, "fort_alta", "known", "seen")
	r = Waylay.read(s, ctx, "convoy_1")
	check(r.to == "fort_alta" and not r.sure, "with the camp found and nobody telling, it is a guess and says so")
	s.intel.known.convoy_1.loaded = false
	check(Waylay.read(s, ctx, "convoy_1").wait == "unloaded" and Waylay.spots(s, ctx, "convoy_1").is_empty(), "empty carts are not worth an ambush")
	s.intel.known.convoy_1.loaded = true
	s.intel.known.convoy_1.erase("dir")
	check(Waylay.read(s, ctx, "convoy_1").wait == "watch", "seen once and standing: watch it first")
	check(Waylay.read(s, ctx, "nobody").is_empty(), "nothing about what we never heard of")


func _laid() -> void:
	print("\nlaid")
	for seed_ in [147, 5, 21]:
		var s := _sighted(seed_)
		var places := Waylay.spots(s, ctx, "convoy_1")
		var here := Vision.company_pos(s)
		check(places.size() >= 1 and places.all(func(x): return x.there + Waylay.SPARE <= x.eta and float(ctx.region.terrain_at(x.at).cover) >= 0.2 and ctx.region.near_road(x.at, float(ctx.rules.company.ambush_road_km))),
			"seed %d: %d places with cover, by the road, reached in time" % [seed_, places.size()])
		if places.is_empty(): continue
		check(Waylay.order(s, ctx, "convoy_1", places[0].at).ok and s.company.has("waylay") and Vision.company_pos(s) == here, "seed %d: the order moves nobody by itself" % seed_)
		var most := 0.0
		var h0 := float(s.hours)
		var hid := -1.0
		while s.encounter.pending == null and s.company.has("waylay") and float(s.hours) < h0 + 24.0:
			var was := Rome.pos_of(Rome.party(s, "convoy_1"))
			WorldSim.step(s, ctx, 1)
			most = maxf(most, was.distance_to(Rome.pos_of(Rome.party(s, "convoy_1"))))
			if hid < 0.0 and s.company.stance == "ambush": hid = float(s.hours) - h0
		check(hid >= 0.0 and absf(hid - places[0].there) <= 0.75, "seed %d: hidden after %.2f h, as said (%.2f h)" % [seed_, hid, places[0].there])
		check(s.encounter.pending != null and s.encounter.pending.initiative == "prepared" and s.encounter.pending.sides[1].source.id == "convoy_1", "seed %d: the carts walk into a prepared ambush" % seed_)
		check(most <= 1.0, "seed %d: they walked there on their feet (%.2f km a step at most)" % [seed_, most])


func _missed() -> void:
	print("\nmissed, and why")
	var s := _sighted()
	var at: Vector2 = Waylay.spots(s, ctx, "convoy_1")[0].at
	Waylay.order(s, ctx, "convoy_1", at)
	Rome.party(s, "convoy_1").active = false
	for i in 80:
		if s.company.has("waylay"): WorldSim.step(s, ctx, 1)
	check(s.chronicle.any(func(e): return e.code == "waylay_nobody") and not s.company.has("waylay"), "they never came")
	check(s.company.stance == "ambush", "the company stays hidden until told otherwise")

	s = _sighted()
	Waylay.order(s, ctx, "convoy_1", at)
	Commands.halt(s)
	WorldSim.step(s, ctx, 1)
	check(not s.company.has("waylay") and not s.chronicle.any(func(e): return str(e.code).begins_with("waylay_")), "another order ends it without a word")

	s = _sighted()
	Waylay.order(s, ctx, "convoy_1", at)
	while s.company.stance != "ambush": WorldSim.step(s, ctx, 1)
	s.company.stance = "march"     # what being seen by the escort does (Encounters.detect)
	Waylay.tick(s, ctx)
	check(s.chronicle.any(func(e): return e.code == "waylay_seen"), "seen in hiding")

	s = _sighted()
	Waylay.order(s, ctx, "convoy_1", at)
	while s.company.stance != "ambush": WorldSim.step(s, ctx, 1)
	var c := Rome.party(s, "convoy_1")
	for d in [1.8, 1.7, 2.4, 3.4]:     # it goes by on the far side
		c.pos = [at.x + d, at.y]
		s.intel.known.convoy_1 = {"pos": c.pos.duplicate(), "h": s.hours, "kind": "convoy", "men": 8, "how": "seen", "goal": "travel", "manifest": "grain", "loaded": true}
		Waylay.tick(s, ctx)
	check(s.chronicle.any(func(e): return e.code == "waylay_passed"), "gone by out of reach")

	s = _sighted()
	check(not Waylay.order(s, ctx, "convoy_1", Vector2(20.5, 2.5)).ok and not s.company.has("waylay"), "a place we would not reach in time is refused")


func _saved() -> void:
	print("\nsaved")
	var s := _sighted()
	Waylay.order(s, ctx, "convoy_1", Waylay.spots(s, ctx, "convoy_1")[0].at)
	WorldSim.step(s, ctx, 1)
	SaveGame.write("user://test_waylay.save", s, ctx)
	var r := SaveGame.read("user://test_waylay.save", ctx)
	check(r.ok and r.state.company.has("waylay"), "the order is in the save")
	for x in [s, r.state]:
		while x.encounter.pending == null and x.company.has("waylay"): WorldSim.step(x, ctx, 1)
	check(s.encounter.pending != null and r.state.encounter.pending != null and float(s.hours) == float(r.state.hours), "and ends the same way, at the same hour")
