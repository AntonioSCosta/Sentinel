extends SceneTree
## Group identity, bounded training, specialist conditions and save compatibility.
## Actual joint combat earning is exercised by test_campaign_missions.gd.
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print(("[PASS] " if ok else "[FAIL] ") + label)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = Vector2i(1600, 900)
	var ctx := SimContext.load_from()
	var state := WorldGen.new_campaign(147, ctx)
	# Current-format saves from before V0.7 lack the optional field.
	for w in state.company.warriors: w.erase("group_service")
	var old := SaveGame.deserialize(SaveGame.serialize(state), ctx)
	check(old.ok and old.state.company.warriors.all(func(w): return Company.group_service(w) == 0), "Old saves load with zero group service and no schema migration")
	state = old.state
	var previous_xp: int = state.company.warriors[1].xp
	var reassigned: Dictionary = state.company.warriors[1]
	reassigned["group_service"] = 4
	var same_group: int = reassigned.group
	var revision: int = state.revision
	check(Commands.set_group(state, ctx, reassigned.id, same_group).ok and Company.group_service(reassigned) == 4 and state.revision == revision, "Selecting the current group preserves service and revision")
	check(Commands.set_group(state, ctx, reassigned.id, same_group % 3 + 1).ok and Company.group_service(reassigned) == 0 and reassigned.xp == previous_xp, "Reassignment resets teamwork but preserves personal XP")

	# Prepare a roster whose composition clearly distinguishes all three specialties.
	for w in state.company.warriors:
		match w.archetype:
			"chefe": w.group = 1
			"espadeiro": w.group = 1; w.group_service = 2
			"lanceiro", "batedor": w.group = 2; w.group_service = 4
			"fundeiro": w.group = 3; w.group_service = 4
	var fit: Array = state.company.warriors.filter(func(w): return Company.is_fit(ctx, w))
	var leader := Company.field_leader(fit)
	var swords := fit.filter(func(w): return w.group == 1 and w.id != leader.id)
	var spears := fit.filter(func(w): return w.group == 2)
	var slings := fit.filter(func(w): return w.group == 3)
	check(Company.group_profile(swords, ctx.rules).specialty == "raiders" and Company.group_profile(swords, ctx.rules).tier == 1, "Sword-majority trained roster derives Drilled Raiders")
	check(Company.group_profile(spears, ctx.rules).specialty == "spears" and Company.group_profile(spears, ctx.rules).tier == 2, "Spear-majority veteran service derives Seasoned Spear Wall")
	check(Company.group_profile(slings, ctx.rules).specialty == "slingers" and Company.group_profile(slings, ctx.rules).tier == 2, "Sling-majority roster derives Seasoned Slingers")
	check(Company.group_profile([spears[0], slings[0]], ctx.rules).specialty == "mixed" and Company.group_profile([spears[0]], ctx.rules).tier == 0, "Mixed and lone bands do not receive a free specialization")
	var recruit: Dictionary = swords[0].duplicate(true)
	recruit.group_service = 0
	var changed := swords.duplicate()
	changed.append(recruit)
	check(Company.group_profile(changed, ctx.rules).tier < Company.group_profile(swords, ctx.rules).tier, "Adding a green recruit can lower collective training")
	# Show the actual roster UI, not just a data summary.
	var panel := CompanyPanel.new()
	panel.state = state
	panel.ctx = ctx
	panel.strings = Strings.new()
	root.add_child(panel)
	panel.rebuild()
	await process_frame
	var labels := panel.find_children("*", "Label", true, false)
	check(labels.any(func(l): return "Wolves" in l.text) and labels.any(func(l): return "Spear wall" in l.text and "Seasoned" in l.text), "Company panel visibly displays persistent identity and training")
	check(panel.size.x <= 1600, "Company panel fits the campaign viewport")
	panel.queue_free()
	await process_frame

	# Morale and frozen-training snapshot.
	spears[0].morale = 0.0
	spears[0].group_service = 3
	spears[1].morale = 100.0
	var req := Encounters.freeze(state, ctx, Rome.party(state, "patrol_1"), "player")
	check(req.sides[0].warriors.any(func(w): return w.group_service == 4), "Encounter freezes per-warrior group service")
	check(not Commands.set_group(state, ctx, spears[0].id, 1).ok, "Groups cannot be altered while the encounter snapshot is pending")
	var map := EaglesRoadMap.new()
	var adapted := HybridCampaignAdapter.to_encounter(req, ctx.rules, HybridEncounterAdapter.o_vau_encounter(map))
	check(adapted.ok and adapted.encounter.squads[0].name == "Wolves" and adapted.encounter.squads[1].name == "Bears" and adapted.encounter.squads[2].name == "Lynx", "Adapter preserves named groups without changing individual fighters")
	var sim := HybridSim.new(map, Nav2D.new(map))
	check(sim.start_encounter(adapted.encounter, HybridSim.ControlMode.MODE_A_TACTICAL, int(req.seed)).ok, "Specialized campaign groups spawn on valid terrain")
	var wolf: HybridSim.Squad = sim.lus_squads[0]
	var bear: HybridSim.Squad = sim.lus_squads[1]
	var lynx: HybridSim.Squad = sim.lus_squads[2]
	var low: HybridSim.Fighter = bear.members[0]
	var high: HybridSim.Fighter = bear.members[1]
	check(low.morale == 75.0 and high.morale == 100.0 and bear.morale < 100.0, "Campaign morale enters battle in the bounded 75–100 range")
	sim._recover_passive_morale(low, 100.0, false)
	check(is_equal_approx(low.morale, 81.0), "Quiet recovery does not erase poor campaign morale")
	sim._recover_passive_morale(low, 100.0, true)
	check(is_equal_approx(low.morale, 89.0), "Nearby commander raises the passive morale ceiling")
	low.morale = 96.0
	sim._recover_passive_morale(low, 100.0, false)
	check(low.morale == 96.0, "Passive recovery never removes a previously earned morale boost")

	# Conditions: never award passive bonuses when unsupported, routed or mispositioned.
	bear.formation = Formation2D.FormationType.LINE
	bear.order = "defend"
	low.running = false
	low.wavering = false
	low.panicking = false
	high.pos = low.pos + Vector2(18, 0)
	check(is_equal_approx(sim._spear_wall_bonus(low, "front"), 0.05), "Seasoned Spears get at most +5 percentage points frontal block chance")
	check(sim._spear_wall_bonus(low, "flank") == 0.0 and sim._spear_wall_bonus(low, "rear") == 0.0, "Spear-wall bonus does not protect flanks or rear")
	bear.formation = Formation2D.FormationType.WEDGE
	check(sim._spear_wall_bonus(low, "front") == 0.0, "Spear-wall bonus requires LINE")
	bear.formation = Formation2D.FormationType.LINE
	bear.order = "retreat"
	check(sim._spear_wall_bonus(low, "front") == 0.0, "Retreating spears receive no extra defense")
	bear.order = "defend"
	for f in bear.members:
		if f != low: f.pos = low.pos + Vector2(200, 0)
	check(sim._spear_wall_bonus(low, "front") == 0.0, "An isolated veteran receives no group bonus")
	high.pos = low.pos + Vector2(18, 0)
	high.panicking = true
	check(sim._spear_wall_bonus(low, "front") == 0.0, "Panicking neighbor cannot provide trained support")
	high.panicking = false
	# Deliberate horn action restores more morale to a supported trained member, not health.
	sim.hero.pos = low.pos + Vector2(0, 20)
	sim.tick_count = 1
	low.morale = 50.0
	var hp_before := low.hp
	check(sim.try_war_horn() and is_equal_approx(low.morale, 76.0) and low.hp == hp_before, "Seasoned supported member receives +26 horn morale without healing")
	var sword: HybridSim.Fighter = wolf.members[0]
	wolf.members[1].pos = sword.pos + Vector2(18, 0)
	wolf.formation = Formation2D.FormationType.WEDGE
	wolf.order = "attack"
	check(is_equal_approx(sim._specialist_stamina_factor(sword, "melee"), 0.95), "Drilled Raiders spend 5% less stamina on wedge melee windup")
	var foe: HybridSim.Fighter = sim.rom_squads[0].members[0]
	foe.pos = sword.pos + Vector2(20, 0)
	foe.cohesion = 0.0
	sword.target = foe
	sword.stamina = 100.0
	sim._try_start_ai_attack(sword)
	check(sword.windup_t > 0.0 and is_equal_approx(sword.stamina, 100.0 - 9.0 * sim._exp_stamina_mult(sword.experience) * 0.86 * 0.95), "Actual sword windup spends the trained stamina amount")
	wolf.order = "defend"
	check(sim._specialist_stamina_factor(sword, "melee") == 1.0, "Raiders cannot gain attack bonus from defensive orders")
	var sling: HybridSim.Fighter = lynx.members[0]
	lynx.members[1].pos = sling.pos + Vector2(18, 0)
	lynx.order = "defend"
	sling.running = false
	sling.on_high_ground = true
	check(is_equal_approx(sim._specialist_stamina_factor(sling, "throw"), 0.88), "Seasoned Slingers spend 12% less stamina when throwing from high ground")
	foe.pos = sling.pos + Vector2(80, 0)
	sling.target = foe
	sling.stamina = 100.0
	sim._try_start_ai_attack(sling)
	check(sling.throw_windup_t > 0.0 and is_equal_approx(sling.stamina, 100.0 - 7.5 * sim._exp_stamina_mult(sling.experience) * 0.86 * 0.88), "Actual sling windup spends the trained stamina amount")
	sling.on_high_ground = false
	check(sim._specialist_stamina_factor(sling, "throw") == 1.0, "No low-ground ranged benefit")

	# Actual cohesion update with isolated two-man formation and no nearby foes.
	for f in sim.fighters:
		if f != low and f != high: f.pos = Vector2(950, 570)
	low.pos = Vector2(330, 282)
	high.pos = Vector2(352, 282)
	bear.formation = Formation2D.FormationType.WEDGE
	bear.order = "defend"
	for f in [low, high]:
		f.running = false
		f.wavering = false
		f.panicking = false
	bear.training_cap = 0
	sim._ai_tick()
	var baseline := low.cohesion
	bear.training_cap = 2
	sim._ai_tick()
	check(low.cohesion > baseline and low.cohesion <= baseline + 0.081, "Actual AI cohesion reflects bounded +0.08 trained support")
	for f in bear.members:
		if f != low: f.extracted = true
	sim._refresh_group_training(bear)
	check(bear.training_tier == 0, "Losing the rest of the band extinguishes collective tier")
	# No group progress was earned just standing away from enemies.
	check(low.shared_combat_s < HybridSim.GROUP_COMBAT_SECONDS, "Idle formation practice in battle does not earn service")

	# Controlled result edge cases: one qualified survivor vs a pair, and cap.
	sim.start_encounter(adapted.encounter, HybridSim.ControlMode.MODE_A_TACTICAL, int(req.seed))
	wolf = sim.lus_squads[0]
	bear = sim.lus_squads[1]
	lynx = sim.lus_squads[2]
	var qualified_ids: Array = [wolf.members[0].warrior_id, wolf.members[1].warrior_id]
	for f in [wolf.members[0], wolf.members[1], bear.members[0], lynx.members[0], lynx.members[1]]:
		f.shared_combat_s = HybridSim.GROUP_COMBAT_SECONDS
	sim._finish("VICTORY")
	var result := HybridCampaignAdapter.to_result(sim, req, ctx.rules)
	check(Encounters.apply(state, ctx, result).ok, "Controlled canonical result applies through campaign transaction")
	check(qualified_ids.all(func(id): return Company.group_service(Company.warrior(state, id)) == 3), "Two qualified surviving Wolves progress one service mark each")
	check(Company.group_service(Company.warrior(state, wolf.members[2].warrior_id)) == 2, "Unqualified member does not earn service")
	check(Company.group_service(Company.warrior(state, bear.members[0].warrior_id)) == 3 and Company.group_service(Company.warrior(state, lynx.members[0].warrior_id)) == 4, "Lone qualifier earns nothing; group service stays capped at four")
	var receipt: Dictionary = state.encounter.receipts[req.encounter_id]
	check(receipt.consequences.filter(func(c): return c.code == "group_service").size() == 1, "Only advancing group produces training consequence")
	check(not Encounters.apply(state, ctx, result).ok and Company.group_service(Company.warrior(state, qualified_ids[0])) == 3, "Duplicate result cannot farm group service")
	var serialized := SaveGame.deserialize(SaveGame.serialize(state), ctx)
	check(serialized.ok and Company.group_service(Company.warrior(serialized.state, qualified_ids[0])) == 3, "Group service persists through save/reload")
	sim.dispose()

	# A fresh two-warrior band crosses the Drilled threshold and brings the
	# unlocked profile into the NEXT actual frozen request.
	var unlock_state := WorldGen.new_campaign(147, ctx)
	var kept := 0
	for w in unlock_state.company.warriors:
		if w.archetype == "chefe": continue
		if w.archetype == "espadeiro" and kept < 2:
			w.group = 1
			w.group_service = 1
			kept += 1
		else: w.health = 10.0
	var before_req := Encounters.freeze(unlock_state, ctx, Rome.party(unlock_state, "patrol_1"), "player")
	var before_enc := HybridCampaignAdapter.to_encounter(before_req, ctx.rules, HybridEncounterAdapter.o_vau_encounter(map))
	check(before_enc.ok and before_enc.encounter.squads[0].profile.tier == 0, "One shared service mark has not unlocked Drilled")
	sim = HybridSim.new(map, Nav2D.new(map))
	sim.start_encounter(before_enc.encounter, HybridSim.ControlMode.MODE_A_TACTICAL, int(before_req.seed))
	for f in sim.lus_squads[0].members: f.shared_combat_s = HybridSim.GROUP_COMBAT_SECONDS
	sim._finish("VICTORY")
	var unlocked := Encounters.apply(unlock_state, ctx, HybridCampaignAdapter.to_result(sim, before_req, ctx.rules))
	sim.dispose()
	var next_req := Encounters.freeze(unlock_state, ctx, Rome.party(unlock_state, "patrol_2"), "player")
	var next_enc := HybridCampaignAdapter.to_encounter(next_req, ctx.rules, HybridEncounterAdapter.o_vau_encounter(map))
	check(unlocked.ok and next_enc.ok and next_enc.encounter.squads[0].profile.tier == 1, "Second qualifying result unlocks Drilled in the next campaign encounter")

	# Empty Wolves: Bears must still be key 2, Lynx key 3. No phantom band 1.
	var sparse := WorldGen.new_campaign(147, ctx)
	for w in sparse.company.warriors:
		if w.archetype != "chefe":
			w.group = 2 if w.archetype in ["espadeiro", "lanceiro"] else 3
	var sparse_req := Encounters.freeze(sparse, ctx, Rome.party(sparse, "patrol_1"), "player")
	var main := HybridMain.new()
	main.campaign_request = sparse_req
	main.campaign_rules = ctx.rules
	root.add_child(main)
	main.set_process(false)
	await process_frame
	check(main.sim.lus_squads.size() == 2 and main.sim.lus_squads[0].key == 2 and main.sim.lus_squads[0].name == "Bears" and main.sim.lus_squads[1].key == 3, "Missing first band does not renumber the remaining identities")
	main.sim.select_squad_key(3, false)
	main.hud.sync(main.sim)
	check(main.sim.selected_squads()[0].key == 3 and main.hud._squad_btns.has(2) and main.hud._squad_btns.has(3) and not main.hud._squad_btns.has(1), "Actual squad selection and HUD agree with sparse persistent keys")
	check("Bears" in main.hud._squad_btns[2].text and "training" in main.hud._squad_btns[2].tooltip_text, "Battle HUD exposes identity and training conditions")
	main.queue_free()
	await process_frame

	# Standalone battles still ignore campaign training and retain baseline morale.
	sim = HybridSim.new(map, Nav2D.new(map))
	sim.start_encounter(HybridEncounterAdapter.o_vau_encounter(map), HybridSim.ControlMode.MODE_A_TACTICAL, 147)
	check(not sim.campaign and sim.lus_squads.all(func(q): return q.training_tier == 0 and q.morale == 100.0), "Free-play balance and morale remain unchanged")
	sim.dispose()
	print("=== Squad progression: %d checks, %d failed ===" % [checks, failures])
	quit(1 if failures else 0)
