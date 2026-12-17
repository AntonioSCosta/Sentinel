extends SceneTree
## Deterministic V0.4 boundary tests. Only the outcome fixtures use the labelled test adapter.
## tools/test_micro.gd and tools/capture_micro.gd drive the actual tactical engines.
var ctx := SimContext.micro_valley()
var failures := 0
var checks := 0


func check(ok: bool, label: String):
	checks += 1
	if not ok:
		print("FAIL ", label)
		failures += 1


func _initialize():
	var s := WorldGen.new_campaign(147, ctx)
	var convoy := Rome.party(s, "convoy_1")
	s.company.pos = [4.5, 6.5]
	var road := Vector2(4.5, 7.5)
	var base := Rome.sight(s, ctx, convoy)
	var ordinary := Vision.detection_reach(s, ctx, road, base)
	check(Commands.ambush(s, ctx).ok, "can hide in road woods")
	var hidden := Vision.detection_reach(s, ctx, road, base)
	check(hidden < ordinary and hidden < ctx.rules.company.ambush_road_km, "stealth shrinks reach")
	check(not Vision.sees_company(s, ctx, road, base), "trees outside sight")
	convoy.goal = {"kind": "travel"}
	convoy.pos = [4.5, 6.7]
	Encounters.detect(s, ctx)
	check(s.encounter.pending.initiative != "prepared", "discovered before spring")
	for initiative in ["meeting", "prepared"]:
		var req: Dictionary = s.encounter.pending.duplicate(true)
		req.initiative = initiative
		var map := EaglesRoadMap.new()
		var data := HybridCampaignAdapter.to_encounter(req, ctx.rules, HybridEncounterAdapter.o_vau_encounter(map))
		var sim := HybridSim.new(map, Nav2D.new(map))
		sim.start_encounter(data.encounter, HybridSim.ControlMode.MODE_A_TACTICAL, int(req.seed))
		var morale := 80.0 if initiative == "prepared" else 100.0
		check(sim.rom_squads[0].morale == morale, "squad shock " + initiative)
		check(sim.fighters.all(func(f): return f.side != "rom" or f.morale == morale), "fighter shock " + initiative)
		sim.dispose()
	_care()
	for outcome in ["vitoria", "derrota", "retirada"]:
		_outcome(outcome, "convoy_1")
	_outcome("vitoria", "patrol_2")
	print("Valley checks ", checks, " failures ", failures)
	quit(1 if failures else 0)


func _care():
	var s := WorldGen.new_campaign(147, ctx)
	var w: Dictionary = s.company.warriors[1]
	var healthy := Company.speed_kmh(s, ctx, "road")
	w.health = 48.0
	check(is_equal_approx(Company.speed_kmh(s, ctx, "road") / healthy, 0.72), "march penalty")
	s.company.pos = [4.5, 6.5]
	WorldSim.step(s, ctx, 4)
	check(w.health == 48, "field rest")
	s.company.pos = [3.5, 5.5]
	s.company.food = 0
	check(not Commands.treat(s, ctx, "vau").ok, "cannot buy care without meals")
	WorldSim.step(s, ctx, 4)
	check(w.health == 48, "no free recovery")
	s.company.food = 2
	WorldSim.step(s, ctx, 2)
	var resumed := SaveGame.deserialize(SaveGame.serialize(s), ctx)
	check(resumed.ok, "save during care")
	WorldSim.step(resumed.state, ctx, 2)
	check(resumed.state.company.warriors[1].health == 78 and resumed.state.company.food == 1, "one hour, one meal")
	s.company.pos = [10.5, 3.5]
	check(Commands.treat(s, ctx, "ribeira").ok and s.company.food == 1 and w.health == 73, "Ribeira healers")


func _outcome(outcome: String, id: String):
	var s := WorldGen.new_campaign(147, ctx)
	var p := Rome.party(s, id)
	var req := Encounters.freeze(s, ctx, p, "prepared")
	var fixture := TestTacticalAdapter.new(ctx.rules).resolve(req)
	fixture.outcome = outcome
	if id == "convoy_1":
		fixture.cargo.disposition = "captured" if outcome == "vitoria" else "escaped"
	var initial: float = s.company.food
	var silver: int = s.company.silver
	check(Encounters.apply(s, ctx, fixture).ok, "apply " + outcome)
	var rc: Dictionary = s.encounter.receipts[req.encounter_id]
	if outcome == "vitoria":
		check(rc.expires == s.hours + 30 and rc.has("guard"), "wreck and guard " + id)
		check(Rome.party(s, rc.guard).goal.guard and s.romans.size() == 4, "existing patrol diverted")
		if id == "convoy_1":
			check(s.company.silver > silver and s.rome.attention >= 34, "cart gain and alert")
		else:
			check(s.company.silver == silver and rc.wreck == "patrol", "no convoy reward for patrol")
	else:
		check(s.company.food == initial - (12 if outcome == "derrota" else 6), "supplies " + outcome)
		check(not rc.has("wreck"), "no phantom victory")
	var food: float = s.company.food
	check(not Encounters.apply(s, ctx, fixture).ok and food == s.company.food, "receipt applied once")
