extends SceneTree
## V0.9 consolidation (review of PRs #73/#74 at daaec19, checked against V0.9d). Each block is a regression test for one
## finding: captives, arms and provisions are conserved across several raids on the same camp (with save/load between),
## raid results are validated in full and rejected without partial changes, priority cannot be switched onto a goal
## already met, and what the player never found stays off the screen.
##   godot --headless --path . --script res://tools/test_consolidation.gd

var checks := 0
var failed := 0

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
	print("[%s] %s" % ["PASS" if ok else "FAIL", what])

func digest(state: Dictionary) -> String:
	return JSON.stringify(SaveGame.normalize(JSON.parse_string(SaveGame.serialize(state))), "", true, true).sha256_text()

## The praetor's column out in the field, camped next to the company on `day` at 22:00: returns the frozen request.
func night_contact(state: Dictionary, ctx: SimContext, day: int) -> Dictionary:
	var general := Rome.party(state, ctx.rules.praetor.id)
	general.active = true
	general.pos = state.company.pos.duplicate()
	general.erase("camp_night")
	state.hours = float(day * 24 + 22)
	state.company.busy_until = 0.0
	state.encounter.cooldowns.erase(general.id)
	Rome.set_goal(general, {"kind": "hunt", "until_day": 99})
	state.rome.praetor_until = 99
	Rome._soldiers(state, ctx, general, 1.0)
	state.company.target = {"party": general.id}
	Vision.update_intel(state, ctx)
	Encounters.detect(state, ctx)
	return state.encounter.pending if state.encounter.pending != null else {}

## A valid raid result for `req` (what HybridCampaignAdapter.to_result produces), with the gains given.
func raid_result(req: Dictionary, burnt: int, evac: int, arms: Array, outcome := "partial", priority := "grain_stores") -> Dictionary:
	var ws := []
	for w in req.sides[0].warriors:
		ws.append({"id": w.id, "status": "fit", "health_after": float(w.health), "xp_gained": 0})
	var groups := []
	for g in req.sides[1].groups:
		groups.append({"id": g.id, "dead": 0, "fled": 0, "alive_on_field": int(g.men)})
	var held := int(req.sides[1].get("captives", {}).get("count", 0))
	var raid := {"format": "sentinel.raid.result/1", "withdrawal": "organised", "alert_max": "calm", "alarm_at_s": -1.0,
		"alarm_reason": "", "first_suspicion_s": -1.0, "silenced": 0, "night": true,
		"objectives": [{"id": "praetor_tent", "kind": "scout"}, {"id": "grain_stores", "kind": "stores"},
			{"id": "captives_pen", "kind": "prisoners"}, {"id": "smithy_arms", "kind": "arms"}],
		"camp": {"id": "marching_camp", "army_id": str(req.sides[1].source.id)}, "priority": priority,
		"priority_initial": priority, "outcome": outcome, "provisions_destroyed": burnt,
		"prisoners": {"held": held, "freed": evac, "evacuated": evac, "not_recovered": held - evac},
		"equipment_recovered": arms.duplicate(), "equipment_lost": [], "losses": {"lusitanian_dead": 0, "roman_dead": 0}}
	return {"contract": "sentinel.encounter.result", "contract_version": 1, "campaign_id": req.campaign_id,
		"encounter_id": req.encounter_id, "snapshot_revision": req.snapshot_revision,
		"provider": {"id": "test-raid", "version": 1, "is_test_adapter": true}, "outcome": "retirada",
		"elapsed": {"tactical_seconds": 300, "world_hours": 1.0}, "warriors": ws, "roman_groups": groups,
		"cargo": {"disposition": "none"}, "loot": arms.map(func(k): return {"kind": k}), "objective_evidence": [],
		"telemetry": {"raid": raid, "mission": {"kind": "camp_raid", "completed": outcome == "complete", "progress": outcome, "required": priority}}}

## A punitive raid by a patrol on `s`, run to its end through Rome's own code.
func punish(state: Dictionary, ctx: SimContext, s: Dictionary) -> void:
	for p in state.romans:
		if p.kind == "patrol" and p.active:
			Rome._send_raid(state, ctx, p, s, "punish")
			p.pos = [ctx.region.site_pos(s.id).x, ctx.region.site_pos(s.id).y]
			p.path = []
			p.goal.ends = float(state.hours)
			Rome._soldiers(state, ctx, p, 0.25)
			return

func _initialize() -> void:
	var ctx := SimContext.load_from()

	# --- P1 captives: identifiable origin, freed once, only after a capture event, persisted ---------------------------
	var state := WorldGen.new_campaign(147, ctx)
	var req := night_contact(state, ctx, 1)
	check(not req.is_empty() and int(req.sides[1].captives.count) == 0, "No punishment yet: the camp holds no captives (%s)" % str(req.get("sides", [{}, {}])[1].get("captives")))
	state.encounter.pending = null
	var village: Dictionary = state.settlements.filter(func(s): return s.kind != "castro")[0]
	punish(state, ctx, village)
	check(village.situation == "punished", "%s is punished by a patrol" % village.id)
	req = night_contact(state, ctx, 2)
	check(int(req.sides[1].captives.count) == 2 and req.sides[1].captives.from == [village.id], "The punishment takes 2 captives from %s (%s)" % [village.id, str(req.sides[1].captives)])
	var vol0 := int(village.volunteers)
	var r1 := Encounters.apply(state, ctx, raid_result(req, 0, 2, [], "partial", "captives_pen"))
	check(r1.ok and int(village.volunteers) == mini(vol0 + 2, Settlements.youth(ctx, village)), "Raid 1 frees both; they go home as volunteers (%s)" % str(r1.get("why", "")))
	state = SaveGame.deserialize(SaveGame.serialize(state), ctx).state   # save and load between raids
	village = Settlements.by_id(state, village.id)
	req = night_contact(state, ctx, 3)
	check(int(req.sides[1].captives.count) == 0, "Raid 2 on the same camp: the freed captives are gone from it (held %d)" % int(req.sides[1].captives.count))
	var vol1 := int(village.volunteers)
	var r2 := Encounters.apply(state, ctx, raid_result(req, 0, 0, []))
	check(r2.ok and int(village.volunteers) == vol1, "No captives to free twice: volunteers unchanged (%d)" % int(village.volunteers))

	# --- P1 arms: the column's armoury is a persistent stock; loot must match it item by item --------------------------
	state = WorldGen.new_campaign(148, ctx)
	req = night_contact(state, ctx, 1)
	var stock: Array = req.sides[1].get("arms", [])
	check(stock.size() == 6, "The camp's smithy holds the column's real armoury (%s)" % str(stock))
	var bad := raid_result(req, 0, 0, ["gladius"])
	bad.loot = [{"kind": "pilum"}]
	check(Encounters.validate(state, bad) == "raid_loot", "Loot of a different kind than the arms carried out is refused (%s)" % Encounters.validate(state, bad))
	bad = raid_result(req, 0, 0, ["gladius", "gladius", "gladius"])
	check(Encounters.validate(state, bad) == "raid_loot", "More gladii than the stock holds are refused (%s)" % Encounters.validate(state, bad))
	var items0: int = state.company.items.size()
	check(Encounters.apply(state, ctx, raid_result(req, 0, 0, ["gladius", "scutum", "pilum"])).ok and state.company.items.size() == items0 + 3, "Raid 1 carries out 3 arms")
	state = SaveGame.deserialize(SaveGame.serialize(state), ctx).state
	req = night_contact(state, ctx, 2)
	var left: Array = req.sides[1].get("arms", [])
	left.sort()
	check(left == ["cota", "gladius", "scutum"], "Raid 2 finds only what is left (%s)" % str(left))
	check(Encounters.validate(state, raid_result(req, 0, 0, ["pilum"])) == "raid_loot", "A pilum no longer in the stock cannot be taken again")
	Encounters.apply(state, ctx, raid_result(req, 0, 0, ["cota", "gladius", "scutum"]))
	req = night_contact(state, ctx, 3)
	check(req.sides[1].get("arms", ["x"]).is_empty(), "Raid 3: the smithy is empty")
	var base := HybridEncounterAdapter.apply_raid(HybridEncounterAdapter.load_imported_scenario(HybridEncounterAdapter.ROMAN_CAMP_PATH, EaglesRoadMap.new()).encounter,
		HybridEncounterAdapter.load_raid_data(), HybridCampaignAdapter.raid_options(req))
	check(not base.raid.objectives.any(func(o): return o.kind == "arms"), "...and the raid offers no arms objective")
	var general := Rome.party(state, ctx.rules.praetor.id)
	general.pos = [ctx.region.site_pos(general.home).x, ctx.region.site_pos(general.home).y]
	Rome.set_goal(general, {"kind": "return"})
	Rome._soldiers(state, ctx, general, 0.25)
	check((general.get("arms", []) as Array).size() == 6, "Home at its fort, the column refits its armoury (the stated rule)")

	# --- P1 provisions: real stores, burnt once, never beyond what exists (V0.9d) ------------------------------------
	state = WorldGen.new_campaign(149, ctx)
	general = Rome.party(state, ctx.rules.praetor.id)
	general.active = true
	Rome.supply(ctx, general).food = 30.0
	var burnt_total := 0.0
	for night in [1, 2, 3]:
		req = night_contact(state, ctx, night)
		var stores := int(req.sides[1].supply.stores)
		var over := raid_result(req, stores + 1, 0, [])
		check(Encounters.validate(state, over) == "raid_counts", "Night %d: burning more than the %d rations in store is refused" % [night, stores])
		var before_food := float(general.supply.food)
		check(Encounters.apply(state, ctx, raid_result(req, stores, 0, [])).ok and is_equal_approx(float(general.supply.food), before_food - stores), "Night %d: %d rations burnt from the column's real stores" % [night, stores])
		burnt_total += stores
		state = SaveGame.deserialize(SaveGame.serialize(state), ctx).state
		general = Rome.party(state, ctx.rules.praetor.id)
	check(burnt_total <= 30.0 and float(general.supply.food) >= 0.0, "Three raids never burn more than the column had (%.0f of 30)" % burnt_total)

	# --- P1 validation and atomicity: malformed results are refused before anything changes ---------------------------
	state = WorldGen.new_campaign(150, ctx)
	village = state.settlements.filter(func(s): return s.kind != "castro")[0]
	punish(state, ctx, village)
	req = night_contact(state, ctx, 1)
	var good := raid_result(req, 5, 1, ["gladius"])
	var cases := {
		"army id": func(r): r.telemetry.raid.camp.army_id = "convoy_1",
		"freed more than held": func(r): r.telemetry.raid.prisoners.freed = 9,
		"evacuated more than freed": func(r): r.telemetry.raid.prisoners.freed = 0,
		"not_recovered inconsistent": func(r): r.telemetry.raid.prisoners.not_recovered = 0,
		"held differs from the camp": func(r): r.telemetry.raid.prisoners.held = 1,
		"prisoners missing": func(r): r.telemetry.raid.erase("prisoners"),
		"unknown outcome": func(r): r.telemetry.raid.outcome = "glorious",
		"unknown withdrawal": func(r): r.telemetry.raid.withdrawal = "teleported",
		"priority is no objective": func(r): r.telemetry.raid.priority = "treasury",
		"negative losses": func(r): r.telemetry.raid.losses.roman_dead = -1,
		"losses disagree with the warriors": func(r): r.telemetry.raid.losses.lusitanian_dead = 3,
		"provisions not a number": func(r): r.telemetry.raid.provisions_destroyed = "lots",
		"equipment not a list": func(r): r.telemetry.raid.equipment_recovered = "gladius",
		"objectives missing": func(r): r.telemetry.raid.erase("objectives"),
	}
	var d0 := digest(state)
	for name in cases:
		var r := good.duplicate(true)
		cases[name].call(r)
		var a := Encounters.apply(state, ctx, r)
		check(not a.ok and digest(state) == d0, "Refused without any change: %s (%s)" % [name, str(a.get("why", ""))])
	check(Encounters.apply(state, ctx, good).ok, "The well-formed result is then accepted")
	var d1 := digest(state)
	check(Encounters.apply(state, ctx, good).why == "already_applied" and digest(state) == d1, "The same result twice: refused, state unchanged")

	# --- P2 priority: adapting is allowed, claiming a goal already met is not ----------------------------------------
	var map := EaglesRoadMap.new()
	var enc := HybridEncounterAdapter.apply_raid(HybridEncounterAdapter.load_imported_scenario(HybridEncounterAdapter.ROMAN_CAMP_PATH, map).encounter, HybridEncounterAdapter.load_raid_data())
	var sim := HybridSim.new(map, Nav2D.new(map))
	sim.start_encounter(enc, HybridSim.ControlMode.MODE_A_TACTICAL, 147)
	sim.raid.set_priority("smithy_arms")
	for i in 30: sim.step()
	var g: Dictionary = sim.raid.goal("grain_stores")
	g.destroyed = int(g.amount)
	g.progress = 1.0
	check(not sim.raid.set_priority("grain_stores") and sim.raid.priority == "smithy_arms", "Switching the priority onto stores already burnt is refused")
	check(sim.raid.raid_outcome() == "partial", "The burnt stores still count as a gain: partial, not complete")
	check(sim.raid.set_priority(sim.raid.objective_id) and sim.raid.priority_initial == "smithy_arms", "Adapting to an unfinished objective is still allowed; the initial one is kept")

	# --- P2 hidden information: the end screen shows only what was found ---------------------------------------------
	var hud := HybridHud.new()
	hud._build_end_overlay()
	var res := {"verdict": "WITHDRAWAL", "encounter_id": "t", "time": 60.0, "lus_alive": 5, "lus_total": 5, "lus_extracted": 5,
		"rom_dead": 0, "rom_panicked": 0, "hero_kills": 0, "hero_parries": 0, "javelins": 0, "ambush_strikes": 0, "verdict_reason": "",
		"raid": sim.raid.result()}
	check(not sim.raid.goal("captives_pen").known, "The captives' pen was never found in this raid")
	hud.show_end_screen(res, HybridSim.ControlMode.MODE_A_TACTICAL)
	check(not hud._end_body.text.to_lower().contains("captive"), "The end screen does not reveal the unfound captives (%s)" % hud._end_body.text.get_slice("\n", 4))
	hud.free()

	# --- Campaign result strip reads a raid as a raid ------------------------------------------------------------------
	state = WorldGen.new_campaign(151, ctx)
	req = night_contact(state, ctx, 1)
	var before := ResultStrip.snapshot(state)
	Encounters.apply(state, ctx, raid_result(req, 5, 0, ["gladius"], "partial"))
	var chips := ResultStrip.summarize(before, state, ctx)
	check(chips.any(func(c): return c.key == "ui.res.camp_raid.partial") and not chips.any(func(c): return c.key == "ui.res.hold"), "The result strip reports the raid's outcome, not a 'hold' mission of 0/0 (%s)" % str(chips.map(func(c): return c.key)))

	# --- Determinism of the whole sequence ---------------------------------------------------------------------------
	var hashes := []
	for k in 2:
		var s := WorldGen.new_campaign(152, ctx)
		punish(s, ctx, s.settlements.filter(func(v): return v.kind != "castro")[0])
		for night in [1, 2]:
			var rq := night_contact(s, ctx, night)
			Encounters.apply(s, ctx, raid_result(rq, int(rq.sides[1].supply.stores), int(rq.sides[1].captives.count), (rq.sides[1].get("arms", []) as Array).slice(0, 2)))
		hashes.append(digest(s))
	check(hashes[0] == hashes[1], "Same seed, same raids, same campaign")

	print("=== Consolidation: %d checks, %d failed ===" % [checks, failed])
	quit(failed)
