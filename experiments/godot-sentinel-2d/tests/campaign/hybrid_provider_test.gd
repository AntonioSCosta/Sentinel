extends RefCounted
## Hybrid Combat V3 provider: the campaign's own company fights in HybridSim on the ground the request names (O Vau or
## Mountain Pass) and the canonical result goes back through Encounters.apply. Never the experiment's fixed rosters.

var ctx: SimContext


func _pending(seed: int, party_id: String) -> Dictionary:
	var s := WorldGen.new_campaign(seed, ctx)
	TestUtil.place_near(s, Rome.party(s, party_id))
	WorldSim.step(s, ctx, 1)
	return s


func _sim(req: Dictionary) -> HybridSim:
	var map := EaglesRoadMap.new()
	var ground := HybridCampaignAdapter.ground_of(req)
	var base: Dictionary
	if ground == "mountain-pass":
		base = HybridEncounterAdapter.load_imported_scenario(HybridEncounterAdapter.MOUNTAIN_PASS_PATH, map).encounter
	else:
		base = HybridEncounterAdapter.o_vau_encounter(map)
	var sim := HybridSim.new(map, Nav2D.new(map))
	var adapted := HybridCampaignAdapter.to_encounter(req, ctx.rules, base)
	assert(adapted.ok, str(adapted.get("errors")))
	var v := sim.start_encounter(adapted.encounter, HybridSim.ControlMode.MODE_A_TACTICAL, int(req.seed))
	assert(v.ok, str(v.errors))
	return sim


## The same request on another ground (as if the campaign had chosen it).
func _on(req: Dictionary, ground: String) -> Dictionary:
	var r := req.duplicate(true)
	r.battlefield = {"id": ground, "scenario": "", "wanted": ""}
	if r.sides[1].cargo != null and ground == "mountain_pass":
		r.sides[1].cargo = null
	return r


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


func test_hybrid_roster_is_the_company_on_both_grounds() -> String:
	var s := _pending(11, "patrol_1")
	for ground in ["o_vau", "mountain_pass"]:
		var why := _roster_is_company(_on(s.encounter.pending, ground))
		if why != "":
			return ground + ": " + why
	return ""


func _roster_is_company(req: Dictionary) -> String:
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


func test_rank_becomes_experience_and_the_chief_leads() -> String:
	var s := _pending(11, "patrol_1")
	var req: Dictionary = s.encounter.pending.duplicate(true)
	req.sides[0].warriors[1].rank = "veterano"
	req.sides[0].warriors[2].rank = "recruta"
	var sim := _sim(req)
	for f in sim.fighters:
		if f.warrior_id == str(req.sides[0].warriors[1].id) and f.experience != 2:
			return "veteran fights at experience %d" % f.experience
		if f.warrior_id == str(req.sides[0].warriors[2].id) and f.experience != 0:
			return "recruit fights at experience %d" % f.experience
	if sim.hero.role != "viriato" or sim.hero.experience != 3:
		return "hero %s at %d" % [sim.hero.role, sim.hero.experience]
	return ""


func test_both_grounds_resolve_once_and_differ() -> String:
	var s := _pending(12, "patrol_1")
	var results := {}
	for ground in ["o_vau", "mountain_pass"]:
		var t := WorldGen.new_campaign(12, ctx)
		TestUtil.place_near(t, Rome.party(t, "patrol_1"))
		WorldSim.step(t, ctx, 1)
		t.encounter.pending = _on(t.encounter.pending, ground)
		var req: Dictionary = t.encounter.pending
		var sim := _sim(req)
		_fight(sim)
		var r := HybridCampaignAdapter.to_result(sim, req, ctx.rules)
		if r.telemetry.scenario != HybridCampaignAdapter.GROUNDS[ground]:
			return "%s fought on %s" % [ground, r.telemetry.scenario]
		if not Encounters.apply(t, ctx, r).ok:
			return ground + ": apply refused"
		if Encounters.apply(t, ctx, r).ok:
			return ground + ": applied twice"
		results[ground] = sim.encounter_title
	return "" if results.o_vau != results.mountain_pass else "the two grounds are the same battle"


func test_unknown_or_missing_battle_data_is_refused_not_replaced() -> String:
	var s := _pending(11, "patrol_1")
	var req: Dictionary = s.encounter.pending.duplicate(true)
	req.battlefield = {"id": "oxthraca_ruins", "scenario": "", "wanted": ""}
	if HybridCampaignAdapter.ground_of(req) != "":
		return "a ground the provider cannot play was mapped"
	var map := EaglesRoadMap.new()
	var base := HybridEncounterAdapter.o_vau_encounter(map)
	if HybridCampaignAdapter.to_encounter(req, ctx.rules, base).ok:
		return "unknown ground accepted"
	var bad: Dictionary = s.encounter.pending.duplicate(true)
	bad.sides[0].warriors = []
	if HybridCampaignAdapter.to_encounter(bad, ctx.rules, base).ok:
		return "a request without warriors accepted"
	var cargo: Dictionary = s.encounter.pending.duplicate(true)
	cargo.battlefield = {"id": "mountain_pass", "scenario": "", "wanted": ""}
	cargo.sides[1].cargo = {"food": 10}
	var pass_map := EaglesRoadMap.new()
	var pass_base: Dictionary = HybridEncounterAdapter.load_imported_scenario(HybridEncounterAdapter.MOUNTAIN_PASS_PATH, pass_map).encounter
	if HybridCampaignAdapter.to_encounter(cargo, ctx.rules, pass_base).ok:
		return "cargo accepted on a ground without a cart"
	var old: Dictionary = s.encounter.pending.duplicate(true)
	old.erase("battlefield")
	return "" if HybridCampaignAdapter.ground_of(old) == "o-vau" else "a request without battlefield is not O Vau"


func test_panic_rout_is_not_a_withdrawal() -> String:
	# Half the band panics off the field (V3 marks them extracted and counts lus_routed), the rest fall. Nobody was
	# ordered out: a defeat, and the routed men come home alive.
	var s := _pending(13, "patrol_1")
	var req: Dictionary = s.encounter.pending
	var sim := _sim(req)
	var routed := []
	var i := 0
	for f in sim.fighters:
		if f.side != "lus":
			continue
		if i % 2 == 0:
			f.extracted = true
			sim.stats.lus_routed = int(sim.stats.lus_routed) + 1
			routed.append(f.warrior_id)
		else:
			f.alive = false
		i += 1
	sim._check_end()
	var r := HybridCampaignAdapter.to_result(sim, req, ctx.rules)
	if int(sim.stats.lus_extracted) != 0 or r.outcome != "derrota":
		return "panic counted as %s (extracted %d)" % [r.outcome, int(sim.stats.lus_extracted)]
	for w in r.warriors:
		if routed.has(w.id) and w.status == "dead":
			return "a routed warrior was killed by the result"
	return "" if r.telemetry.lus_routed == routed.size() else "routed not reported"


func test_roman_groups_of_one_role_keep_their_own_men() -> String:
	# Two request groups of legionaries share the ground's legionary posts. Each Roman must count for his own group:
	# when all fall, every group reports all its men dead (none comes back "alive on the field" to the campaign).
	var s := _pending(14, "patrol_1")
	var req: Dictionary = s.encounter.pending
	req.sides[1].groups = [{"id": "r1", "role": "legionario", "men": 4}, {"id": "r2", "role": "legionario", "men": 3}]
	var sim := _sim(req)
	for f in sim.fighters:
		if f.side == "rom":
			f.alive = false
	var r := HybridCampaignAdapter.to_result(sim, req, ctx.rules)
	for g in r.roman_groups:
		var men := 4 if g.id == "r1" else 3
		if int(g.dead) != men or int(g.fled) + int(g.alive_on_field) != 0:
			return "%s: %d dead, %d fled, %d on the field of %d" % [g.id, g.dead, g.fled, g.alive_on_field, men]
	# Only r2's men fall: r1 keeps all four on the field.
	sim = _sim(req)
	for f in sim.fighters:
		if f.side == "rom" and f.roman_group_id == "r2":
			f.alive = false
	r = HybridCampaignAdapter.to_result(sim, req, ctx.rules)
	var by := {}
	for g in r.roman_groups:
		by[g.id] = g
	if int(by.r1.dead) != 0 or int(by.r1.alive_on_field) != 4 or int(by.r2.dead) != 3:
		return "r1 %s, r2 %s" % [by.r1, by.r2]
	return ""


func test_a_company_of_one_fights_alone() -> String:
	# The chief alone (everyone else fallen or left behind): no squads, he still fights and comes back in the result.
	var s := _pending(15, "patrol_1")
	var req: Dictionary = s.encounter.pending
	var chief: Dictionary = req.sides[0].warriors.filter(func(w): return w.archetype == "chefe")[0]
	req.sides[0].warriors = [chief]
	req.sides[0].groups = [{"id": "g1", "warrior_ids": [chief.id]}]
	var map := EaglesRoadMap.new()
	var adapted := HybridCampaignAdapter.to_encounter(req, ctx.rules, HybridEncounterAdapter.o_vau_encounter(map))
	if not adapted.ok:
		return "refused: " + str(adapted.errors)
	var sim := HybridSim.new(map, Nav2D.new(map))
	var v := sim.start_encounter(adapted.encounter, HybridSim.ControlMode.MODE_B_HYBRID, int(req.seed))
	if not v.ok:
		return "sim refused: " + str(v.errors)
	if not sim.lus_squads.is_empty() or sim.hero.warrior_id != chief.id:
		return "not the chief alone"
	for _t in 600:
		sim.step()
	var r := HybridCampaignAdapter.to_result(sim, req, ctx.rules)
	return "" if r.warriors.size() == 1 and r.warriors[0].id == chief.id else "result %s" % [r.warriors]
