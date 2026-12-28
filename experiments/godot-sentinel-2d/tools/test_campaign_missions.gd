extends SceneTree
## V0.6: real campaign data, frozen requests, HybridMain signal, commit and save/reload.
## Only the explicit failure-edge tests manipulate fighter positions or health.
var checks := 0
var failures := 0
var results: Array[Dictionary] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print(("[PASS] " if ok else "[FAIL] ") + label)

func _initialize() -> void:
	call_deferred("_run")

## The men stand by the cart, with no Roman near, for as long as unloading takes.
func _unload(sim: HybridSim, men: Array) -> void:
	for i in ceili(HybridSim.CART_UNLOAD_S * 3.0 / 0.15) + 1:
		if sim.cart.captured: return
		for f in men: f.pos = sim.cart.pos
		sim._ai_tick()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var ctx := SimContext.load_from()
	var state := WorldGen.new_campaign(151, ctx)   # a seed whose raid costs men and leaves others hurt (R5C: the orders are obeyed better and 149 lost nobody)
	var convoy := Rome.party(state, "convoy_1")
	var req := Encounters.freeze(state, ctx, convoy, "prepared")
	var frozen := SaveGame.serialize(state)
	var snapshot := ResultStrip.snapshot(state)
	check(HybridCampaignAdapter.mission_for(req) == "raid_extract", "Real convoy request selects Supply Raid")
	var resumed := SaveGame.deserialize(frozen, ctx)
	check(resumed.ok and SaveGame._near(resumed.state.encounter.pending, req), "Frozen campaign save restores the same request and mission")
	var map_hud := Hud.new()
	map_hud.state = state
	map_hud.ctx = ctx
	map_hud.strings = Strings.new()
	map_hud.real_battle = true
	root.add_child(map_hud)
	map_hud.refresh(0.0)
	await process_frame
	var card_labels := map_hud._card.find_children("*", "Label", true, false)
	check(card_labels.any(func(l): return "Hybrid: seize the cart" in l.text), "Campaign contact card explains the Hybrid raid before opening it")
	var main := HybridMain.new()
	main.campaign_request = req.duplicate(true)
	main.campaign_rules = ctx.rules
	main.encounter_finished.connect(func(r): results.append(r))
	root.add_child(main)
	main.set_process(false)
	await process_frame
	var sim := main.sim
	check(sim.last_validation.ok and sim.campaign and sim.mission_kind == "raid_extract" and sim.stats.lus_total == req.sides[0].at_start and sim.stats.rom_total == req.sides[1].at_start, "Campaign opens actual company and escort on authored ground")
	check(not main.hud._scenarios_container.visible and "withdraw" in main.hud._start_sub.text, "Campaign chooser shows briefing, not free-play scenarios")
	main.start_skirmish_mode(HybridSim.ControlMode.MODE_A_TACTICAL)
	var withdrawing := false
	for i in ceili(sim.time_limit_s / HybridSim.FIXED_DT) + 1:
		if i % 240 == 0 and not withdrawing:
			sim.select_all()
			sim.cmd_move_or_defend(sim.selected_squads(), sim.cart.pos, 0.0, true)
		if sim.cart.captured and not withdrawing:
			sim.select_all()
			sim.cmd_retreat(sim.selected_squads())
			withdrawing = true
		sim.step()
		if sim.ended: break
	check(sim.ended and sim.stats.verdict == "VICTORY" and sim.raid_supplies_recovered(), "Full campaign raid won by player orders at %.1fs" % sim.sim_time)
	check(results.size() == 1, "HybridMain emits one canonical result")
	if results.is_empty():
		main.queue_free()
		quit(1)
		return
	var result := results[0]
	check(Encounters.validate(state, result).is_empty() and result.cargo.disposition == "captured" and result.cargo.share == 1.0, "Canonical result has conserved headcount and recovered cargo")
	var duplicate := result.duplicate(true)
	if duplicate.roman_groups.size() > 1:
		duplicate.roman_groups[1] = duplicate.roman_groups[0].duplicate(true)
		check(not Encounters.validate(state, duplicate).is_empty(), "Duplicate Roman result group rejected before application")
	var food := float(state.company.food)
	var silver := int(state.company.silver)
	var items: int = state.company.items.size()
	var cargo: Dictionary = req.sides[1].cargo
	var applied := Encounters.apply(state, ctx, result)
	check(applied.ok and state.encounter.pending == null and state.encounter.receipts.has(req.encounter_id), "Result committed once and pending encounter closed")
	check(is_equal_approx(float(state.company.food), food + float(cargo.food)) and state.company.silver == silver + int(cargo.silver) and state.company.items.size() == items + state.company.report["items"].size() - state.company.report.lost.size()
		and state.company.report["items"].slice(0, cargo["items"].size()) == Array(cargo["items"]), "All earned food, silver and kit reach the real campaign inventory")   # R4: and what was picked up on the field
	check(not Vision._loaded(convoy), "Recovered cargo is removed from the Roman party")
	var health_xp_ok := true
	var dead := 0
	var wounded := 0
	for r in result.warriors:
		var old: Dictionary = req.sides[0].warriors.filter(func(w): return w.id == r.id)[0]
		var w := Company.warrior(state, r.id)
		if r.status == "dead":
			dead += 1
			health_xp_ok = health_xp_ok and w.is_empty() and state.company.fallen.any(func(f): return f.id == r.id)
		else:
			if r.status == "wounded": wounded += 1
			health_xp_ok = health_xp_ok and is_equal_approx(float(w.health), float(r.health_after)) and int(w.xp) == int(old.xp) + int(r.xp_gained)
	check(health_xp_ok and dead > 0, "Actual casualties, health and warrior XP persist by identity (%d fallen, %d wounded)" % [dead, wounded])
	var qualifications := {}
	for r in result.warriors:
		if bool(r.get("group_service_earned", false)) and r.status != "dead":
			var old: Dictionary = req.sides[0].warriors.filter(func(w): return w.id == r.id)[0]
			qualifications[old.group] = int(qualifications.get(old.group, 0)) + 1
	var trained_count := 0
	var training_ok := true
	for r in result.warriors:
		if r.status == "dead": continue
		var old: Dictionary = req.sides[0].warriors.filter(func(w): return w.id == r.id)[0]
		var expected := 1 if bool(r.get("group_service_earned", false)) and int(qualifications.get(old.group, 0)) >= 2 else 0
		var actual := Company.group_service(Company.warrior(state, r.id))
		training_ok = training_ok and actual == expected
		trained_count += actual
	check(training_ok and trained_count > 0, "Real player-order raid earns group training for %d qualifying survivors only" % trained_count)
	var roman_survivors := 0
	for row in result.roman_groups: roman_survivors += int(row.fled) + int(row.alive_on_field)
	check(convoy.men == roman_survivors, "Campaign escort headcount reflects the battle")
	var record: Dictionary = state.encounter.receipts[req.encounter_id]
	check(record.mission.completed and record.mission.progress >= 5 and record.mission.xp_gained > 0, "Receipt records objective and experience")
	var chips := ResultStrip.summarize(snapshot, state, ctx)
	check(chips.any(func(ch): return ch.key == "ui.res.raid") and chips.any(func(ch): return ch.key == "ui.res.xp") and chips.any(func(ch): return ch.key == "ui.res.food"), "Campaign result ribbon exposes objective, XP and spoils")
	check(chips.any(func(ch): return ch.key == "ui.res.group_service"), "Group training earned is visible in the campaign result ribbon")
	var strings := Strings.new()
	check(strings.has("ui.res.raid") and strings.has("ui.enc.hold_objective"), "English mission strings resolve")
	map_hud.refresh(0.0)
	check(map_hud._strip.visible and map_hud._strip._chips.any(func(ch): return ch.key == "ui.res.raid"), "Actual campaign HUD displays the committed raid ribbon")
	map_hud.queue_free()
	var once := SaveGame.serialize(state)
	check(not Encounters.apply(state, ctx, result).ok and SaveGame.serialize(state) == once, "Replayed result cannot duplicate loot or XP")
	var reloaded := SaveGame.deserialize(once, ctx)
	check(reloaded.ok and SaveGame._near(reloaded.state.encounter.receipts[req.encounter_id].mission, record.mission) and SaveGame._near(reloaded.state.company, state.company), "Save/reload preserves roster, supplies and objective receipt")
	check(not Encounters.apply(reloaded.state, ctx, result).ok, "Duplicate result remains refused after reload")
	var path := "user://v06-campaign-test-%d.save" % OS.get_process_id()
	var disk_ok := SaveGame.write(path, state, ctx)
	var disk := SaveGame.read(path, ctx)
	check(disk_ok and disk.ok and SaveGame._near(disk.state.company, state.company) and disk.state.encounter.receipts.has(req.encounter_id), "Actual disk save restores committed receipt and inventory")
	DirAccess.remove_absolute(path)
	var next_state: Dictionary = reloaded.state
	var next_req := Encounters.freeze(next_state, ctx, Rome.party(next_state, "patrol_1"), "player")
	var participants: Array = next_req.sides[0].warriors.map(func(w): return w.id)
	var omitted: Array = result.warriors.filter(func(w): return w.status in ["dead", "wounded"])
	check(wounded > 0 and not omitted.any(func(w): return participants.has(w.id)), "Next encounter excludes actual fallen and wounded warriors")
	main.queue_free()
	await process_frame

	# Edge cases with a fresh copy of the exact pending request.
	var map := EaglesRoadMap.new()
	var adapted := HybridCampaignAdapter.to_encounter(req, ctx.rules, HybridEncounterAdapter.o_vau_encounter(map))
	sim = HybridSim.new(map, Nav2D.new(map))
	sim.start_encounter(adapted.encounter, HybridSim.ControlMode.MODE_B_HYBRID, int(req.seed))
	sim.hero.pos = sim.withdrawal_pos
	sim._try_hero_interact()
	check(sim.hero.extracted and sim.raid_extracted == 0 and sim.control_mode == HybridSim.ControlMode.MODE_A_TACTICAL, "Early campaign withdrawal saves leader but gives no mission credit")
	var early: HybridSim.Fighter = sim.lus_squads[0].members[0]
	sim._extract_orderly(early)
	check(sim.raid_extracted == 0, "Pre-seizure companions carry no supplies")
	# Seize the cart via actual squad capture; force enemy positions far away for this rule test.
	for f in sim.fighters:
		if f.side == "rom": f.pos = Vector2(90, 90)
	var party: HybridSim.Squad = sim.lus_squads[1]
	for f in party.members: f.pos = sim.cart.pos
	sim._ai_tick()
	check(not sim.cart.captured and sim.cart.unload_t > 0.0, "Touching the cart is not taking it: the sacks have to come off (R4)")
	_unload(sim, party.members)
	check(sim.cart.captured, "Cart may be seized even after an early withdrawal")
	var fleeing: HybridSim.Fighter = sim.lus_squads[2].members[0]
	fleeing.panicking = true
	sim._extract_orderly(fleeing)
	check(sim.raid_extracted == 0 and not fleeing.extracted, "Routed warrior cannot count toward orderly extraction")
	for f in sim.fighters:
		if f.side == "lus" and f.alive and not f.extracted and not f.panicking: sim._extract_orderly(f)
	sim._check_end()
	check(sim.ended and sim.stats.verdict == "DEFEAT" and not sim.raid_supplies_recovered(), "Leader must withdraw after seizure, not before")
	var failed := HybridCampaignAdapter.to_result(sim, req, ctx.rules)
	check(failed.cargo.disposition == "escaped" and failed.cargo.share == 0.0 and failed.outcome == "escapou", "Failed raid reports no recovered cargo despite tactical seizure")
	var failed_state: Dictionary = SaveGame.deserialize(frozen, ctx).state
	var failed_food := float(failed_state.company.food)
	var failed_silver := int(failed_state.company.silver)
	var failed_items: int = failed_state.company.items.size()
	check(Encounters.apply(failed_state, ctx, failed).ok and failed_state.company.food <= failed_food and failed_state.company.silver == failed_silver and failed_state.company.items.size() == failed_items, "Failed seizure cannot create campaign stock")
	sim.dispose()

	# One fit warrior, with Viriato wounded: a different leader retains their own identity, and Mode A can seize.
	var small := WorldGen.new_campaign(147, ctx)
	for w in small.company.warriors: w.health = 10.0
	var replacement: Dictionary = small.company.warriors[1]
	replacement.health = 100.0
	var small_req := Encounters.freeze(small, ctx, Rome.party(small, "convoy_1"), "player")
	var small_enc := HybridCampaignAdapter.to_encounter(small_req, ctx.rules, HybridEncounterAdapter.o_vau_encounter(map))
	sim = HybridSim.new(map, Nav2D.new(map))
	sim.start_encounter(small_enc.encounter, HybridSim.ControlMode.MODE_A_TACTICAL, int(small_req.seed))
	check(sim.hero.warrior_id == replacement.id and sim.hero_squad.name == replacement.name and sim.mission_required == 1, "Small company receives achievable quota and named replacement leader")
	for f in sim.fighters:
		if f.side == "rom": f.pos = Vector2(90, 90)
	sim.hero.pos = sim.cart.pos
	_unload(sim, [sim.hero])
	check(sim.cart.captured, "A lone Mode A leader can take the cart")
	sim.hero.pos = sim.withdrawal_pos
	sim.cmd_retreat([sim.hero_squad])
	sim._ai_tick()
	sim._check_end()
	check(sim.ended and sim.raid_supplies_recovered(), "Lone campaign survivor can finish extraction")
	sim.dispose()

	# A Roman-initiated mountain contact: real smaller patrol must actually contest.
	var hold_state := WorldGen.new_campaign(147, ctx)
	var found := false
	for y in ctx.region.height:
		for x in ctx.region.width:
			if ctx.region.kind_at(Vector2i(x, y)) in ["hills", "mountain"]:
				hold_state.company.pos = [x + 0.5, y + 0.5]
				found = true
				break
		if found: break
	var hold_req := Encounters.freeze(hold_state, ctx, Rome.party(hold_state, "patrol_1"), "roman")
	check(HybridCampaignAdapter.ground_of(hold_req) == "mountain-pass" and HybridCampaignAdapter.mission_for(hold_req) == "hold_zone", "Roman mountain contact selects Hold the Neck")
	var prepared_req := hold_req.duplicate(true)
	prepared_req.initiative = "prepared"
	prepared_req.encounter_type = "emboscada"
	check(HybridCampaignAdapter.mission_for(prepared_req).is_empty(), "Player-initiated mountain ambush retains legacy win rules")
	var loaded := HybridEncounterAdapter.load_imported_scenario(HybridEncounterAdapter.MOUNTAIN_PASS_PATH, map)
	var hold_enc := HybridCampaignAdapter.to_encounter(hold_req, ctx.rules, loaded.encounter)
	sim = HybridSim.new(map, Nav2D.new(map))
	sim.start_encounter(hold_enc.encounter, HybridSim.ControlMode.MODE_A_TACTICAL, int(hold_req.seed))
	sim.select_all()
	sim.cmd_move_or_defend(sim.selected_squads(), sim.mission_zone, 0.0, true)
	var contested := false
	for i in ceili(sim.time_limit_s / HybridSim.FIXED_DT) + 1:
		sim.step()
		contested = contested or sim.mission_rom_in_zone > 0
		if i % 900 == 0 and sim.sim_time > 20.0 and sim.stats.rom_alive <= 3:
			var groups := sim.lus_squads.filter(func(q): return q.alive_count() > 0)
			var n := mini(3, groups.size())
			for j in n:
				var sq: HybridSim.Squad = groups[j]
				if not sq.ambush_hold: sim.cmd_toggle_ambush([sq])
				var target := sim.mission_zone + Vector2(0, (float(j) - float(n - 1) * 0.5) * 32.0)
				sim.cmd_move_or_defend([sq], target, 0.0, true)
		if sim.ended: break
	check(contested and sim.ended and sim.stats.verdict == "VICTORY" and sim.mission_hold_progress == sim.mission_hold_s, "Full real-patrol defense contested then won by orders at %.1fs" % sim.sim_time)
	var held := HybridCampaignAdapter.to_result(sim, hold_req, ctx.rules)
	check(Encounters.apply(hold_state, ctx, held).ok and hold_state.encounter.receipts[hold_req.encounter_id].mission.completed and held.cargo.disposition == "none", "Hold outcome committed without inventing supplies")
	sim.dispose()

	# The smaller Two Crossings campaign uses its existing retreat penalties.
	var micro := SimContext.micro_valley()
	var micro_state := WorldGen.new_campaign(147, micro)
	var micro_req := Encounters.freeze(micro_state, micro, Rome.party(micro_state, "convoy_1"), "player")
	var micro_map := EaglesRoadMap.new()
	var micro_enc := HybridCampaignAdapter.to_encounter(micro_req, micro.rules, HybridEncounterAdapter.o_vau_encounter(micro_map))
	sim = HybridSim.new(micro_map, Nav2D.new(micro_map))
	sim.start_encounter(micro_enc.encounter, HybridSim.ControlMode.MODE_A_TACTICAL, int(micro_req.seed))
	var micro_food := float(micro_state.company.food)
	sim.sim_time = sim.time_limit_s
	sim._check_end()
	var timeout := HybridCampaignAdapter.to_result(sim, micro_req, micro.rules)
	check(Encounters.apply(micro_state, micro, timeout).ok and micro_state.company.food < micro_food and micro_state.encounter.receipts[micro_req.encounter_id].mission.completed == false, "Two Crossings failed raid retains campaign retreat cost and receipt")
	sim.dispose()
	print("=== Campaign missions: %d checks, %d failed ===" % [checks, failures])
	quit(1 if failures else 0)
