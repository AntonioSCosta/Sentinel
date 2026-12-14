extends RefCounted
## EXPERIMENTAL Hybrid Combat V2 provider: the campaign's own company fights in HybridSim and the canonical result
## goes back through Encounters.apply. Never the experiment's fixed 13-vs-20 roster.

var ctx: SimContext


func _pending(seed: int, party_id: String) -> Dictionary:
	var s := WorldGen.new_campaign(seed, ctx)
	TestUtil.place_near(s, Rome.party(s, party_id))
	WorldSim.step(s, ctx, 1)
	return s


func _sim(req: Dictionary) -> HybridSim:
	var map := EaglesRoadMap.new()
	var sim := HybridSim.new(map, Nav2D.new(map))
	var adapted := HybridCampaignAdapter.to_setup(req, ctx.rules)
	assert(adapted.ok, str(adapted.errors))
	sim.campaign_setup = adapted.setup
	sim.start_skirmish(HybridSim.ControlMode.MODE_A_TACTICAL, int(req.seed))
	return sim


## Everyone charges the nearest Romans, then the sim runs to its end (or 240 s).
func _fight(sim: HybridSim) -> void:
	var target := sim.rom_squads[0].centroid()
	sim.cmd_attack_area(sim.lus_squads, target)
	var t := 0
	while not sim.ended and t < 240 * 60:
		sim.step()
		t += 1


func _counts(sim: HybridSim) -> Dictionary:
	var lus := 0
	for f in sim.fighters:
		lus += 1 if f.side == "lus" else 0
	return {"lus": lus, "rom": sim.fighters.size() - lus}


func test_hybrid_roster_is_the_company() -> String:
	var s := _pending(11, "patrol_1")
	var req: Dictionary = s.encounter.pending
	var sim := _sim(req)
	var men := 0
	for g in req.sides[1].groups:
		men += int(g.men)
	var c := _counts(sim)
	if c.lus != req.sides[0].warriors.size():
		return "lusitanians %d != warriors %d" % [c.lus, req.sides[0].warriors.size()]
	if c.rom != men:
		return "romans %d != request %d" % [c.rom, men]
	var ids := {}
	for f in sim.fighters:
		if f.side == "lus":
			ids[f.warrior_id] = true
	for w in req.sides[0].warriors:
		if not ids.has(w.id):
			return "warrior %s missing" % w.id
	if sim.hero.warrior_id != str(req.sides[0].warriors.filter(func(w: Dictionary) -> bool: return w.archetype == "chefe")[0].id):
		return "the hero is not Viriato"
	return ""


func test_hybrid_carries_health_and_kit() -> String:
	var s := _pending(11, "patrol_1")
	var req: Dictionary = s.encounter.pending.duplicate(true)
	var w: Dictionary = req.sides[0].warriors[1]
	w.health = 50.0
	w.equipment.armor = {"id": "x", "kind": "cota"}
	var bare: Dictionary = s.encounter.pending.duplicate(true)
	bare.sides[0].warriors[1].equipment.armor = null
	var hp_with := 0.0
	var hp_without := 0.0
	for f in _sim(req).fighters:
		if f.warrior_id == w.id:
			if absf(f.hp / f.max_hp - 0.5) > 0.01:
				return "health ratio %.2f" % (f.hp / f.max_hp)
			hp_with = f.max_hp
	for f in _sim(bare).fighters:
		if f.warrior_id == w.id:
			hp_without = f.max_hp
	if hp_without <= 0.0:
		return "warrior not in battle"
	var want := 1.0 + float(ctx.rules.items.cota.power)
	return "" if absf(hp_with / hp_without - want) < 0.001 else "mail ratio %.3f, want %.3f" % [hp_with / hp_without, want]
	return "warrior not in battle"


func test_hybrid_result_is_applied_and_deterministic() -> String:
	var s := _pending(12, "patrol_1")
	var req: Dictionary = s.encounter.pending
	var a := _sim(req)
	_fight(a)
	var b := _sim(req)
	_fight(b)
	var ra := HybridCampaignAdapter.to_result(a, req, ctx.rules)
	var rb := HybridCampaignAdapter.to_result(b, req, ctx.rules)
	if JSON.stringify(ra) != JSON.stringify(rb):
		return "same seed, different result"
	var out := Encounters.apply(s, ctx, ra)
	if not out.ok:
		return "apply refused: " + str(out.why)
	if s.encounter.pending != null:
		return "encounter still pending"
	if not s.encounter.receipts.has(req.encounter_id):
		return "no receipt"
	if Encounters.apply(s, ctx, ra).ok:
		return "applied twice"
	return ""


func test_hybrid_withdrawal_is_a_retreat() -> String:
	var s := _pending(13, "patrol_1")
	var req: Dictionary = s.encounter.pending
	var sim := _sim(req)
	var all: Array = sim.lus_squads.duplicate()
	all.append(sim.hero_squad)
	sim.cmd_retreat(all)
	var t := 0
	while not sim.ended and t < 300 * 60:
		sim.step()
		t += 1
	var r := HybridCampaignAdapter.to_result(sim, req, ctx.rules)
	if r.outcome != "retirada":
		return "outcome %s (verdict %s, extracted %d)" % [r.outcome, sim.stats.verdict, int(sim.stats.lus_extracted)]
	var out := Encounters.apply(s, ctx, r)
	return "" if out.ok else "apply refused: " + str(out.why)


func test_hybrid_defeat_kills_the_dead() -> String:
	var s := _pending(14, "patrol_1")
	var req: Dictionary = s.encounter.pending
	var sim := _sim(req)
	for f in sim.fighters:
		if f.side == "lus":
			f.alive = false
	sim._check_end()
	var r := HybridCampaignAdapter.to_result(sim, req, ctx.rules)
	if r.outcome != "derrota":
		return "outcome " + str(r.outcome)
	for w in r.warriors:
		if w.status != "dead":
			return "a warrior survived a total defeat"
	var out := Encounters.apply(s, ctx, r)
	return "" if out.ok else "apply refused: " + str(out.why)
