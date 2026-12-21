extends SceneTree
## V0.9b raid objectives: stores, captives, arms on real camp entities; priority, graded outcome, risk of staying;
## campaign raid from a real praetor's camp contact, applied once, saved and reloaded; determinism.
##   godot --headless --path . --script res://tools/test_raid_objectives.gd
var failed := 0
var checks := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	print(("[PASS] " if ok else "[FAIL] ") + label)
	if not ok: failed += 1

func new_raid(opts := {}, p_seed := 147) -> HybridSim:
	var map := EaglesRoadMap.new()
	var loaded := HybridEncounterAdapter.load_imported_scenario(HybridEncounterAdapter.ROMAN_CAMP_PATH, map)
	var enc := HybridEncounterAdapter.apply_raid(loaded.encounter, HybridEncounterAdapter.load_raid_data(), opts)
	var sim := HybridSim.new(map, Nav2D.new(map))
	sim.start_encounter(enc, HybridSim.ControlMode.MODE_A_TACTICAL, p_seed)
	return sim

## Mechanics tests isolate the objectives from detection: the watch sees and hears nothing.
func blind(sim: HybridSim) -> void:
	for k in ["sight_day", "sight_night", "hear_r", "sleeper_hear", "witness_r"]:
		sim.raid.t[k] = 0.0

func squad(sim: HybridSim, name: String) -> HybridSim.Squad:
	for sq in sim.rom_squads + sim.lus_squads + [sim.hero_squad]:
		if sq.name == name: return sq
	return null

func run(sim: HybridSim, seconds: float) -> void:
	for i in int(seconds / HybridSim.FIXED_DT):
		sim.step()
		if sim.ended: return

func place(sq: HybridSim.Squad, p: Vector2) -> void:
	for m in sq.members:
		m.pos = p
		m.goal = p
		m.has_goal = false
	sq.anchor = p
	sq.goal_anchor = p
	sq.order = "defend"
	sq.path.clear()

const EXIT := Vector2(616, 600)

## Everyone still on the field walks out by the south exit.
func withdraw_all(sim: HybridSim, seconds := 25.0) -> void:
	for sq in sim.lus_squads + [sim.hero_squad]:
		if sq.alive_count() > 0 and sq.centroid().distance_to(EXIT) > 80.0:
			place(sq, EXIT)
	sim.cmd_retreat(sim.lus_squads + [sim.hero_squad])
	run(sim, seconds)

func arms_conserved(g: Dictionary) -> bool:
	return g.items.size() + int(g.carried) + g.recovered.size() + g.lost.size() == 6

func _initialize() -> void:
	var data := HybridEncounterAdapter.load_raid_data()

	# 1. Generic objectives on real entities, per camp profile.
	var sim := new_raid()
	var r := sim.raid
	check(r.goals.size() == 3 and r.goals.all(func(g): return g.has("entity") and g.has("reward") and g.has("consequence") and g.has("until_alert")), "Default camp has three entity-bound objectives with reward, consequence and availability")
	check(r.goal("grain_stores").entity.prop == "supply_awning" and r.goal("smithy_arms").entity.prop == "smith", "Stores and arms sit on the camp's supply awning and smithy")
	check(HybridEncounterAdapter.raid_objectives(data, {"profile": "patrol_camp"}).size() == 1, "A patrol camp offers only its stores (camps differ)")
	check(HybridEncounterAdapter.raid_objectives(data, {"profile": "praetor", "captives": 0}).all(func(o): return o.kind != "prisoners"), "No captives held: the camp has no pen")
	check(HybridEncounterAdapter.raid_objectives(data, {"profile": "praetor", "captives": 2}).filter(func(o): return o.kind == "prisoners")[0].count == 2, "Captive count comes from the campaign")

	# 2. Information: hidden objectives are not offered, priority only among known ones.
	check(not r.known_objectives().any(func(o): return o.id == "captives_pen"), "The captives' pen is unknown at the start")
	check(not r.set_priority("captives_pen") and r.set_priority("grain_stores") and r.priority == "grain_stores", "Priority cannot target an undiscovered objective; a known one can be chosen")

	# 3. Stores alone: abstract sabotage, counted, burning, and a smoke clock that raises the alarm.
	sim = new_raid()
	blind(sim)
	sim.raid.set_priority("grain_stores")
	var g := sim.raid.goal("grain_stores")
	place(squad(sim, "Bears"), g.pos)
	run(sim, 2.0)
	check(g.progress > 0.0 and g.destroyed < 40 and g.smoke_at > 0.0, "Sabotage starts: stores partly ruined, smoke clock running (%d/40)" % g.destroyed)
	run(sim, 5.0)
	check(g.destroyed == 40 and g.state == "done" and sim.raid.lights.any(func(l): return l.pos == g.pos), "All 40 rations destroyed; the stores burn and light the spot")
	check(sim.raid.alert < RaidWatch.Alert.ALARM, "No alarm yet")
	run(sim, 31.0)
	check(sim.raid.alert >= RaidWatch.Alert.ALARM and sim.raid.alarm_reason.begins_with("Smoke"), "Staying has a price: the smoke raises the alarm (%s)" % sim.raid.alarm_reason)
	withdraw_all(sim)
	check(sim.ended and sim.stats.raid.outcome == "complete" and sim.stats.raid.provisions_destroyed == 40, "Withdraw after one objective: complete success without beating the garrison (%d Romans left)" % int(sim.stats.rom_alive))

	# 4. Captives: discovered by sight, freed, escorted (slower), evacuated.
	sim = new_raid()
	blind(sim)
	var pen := sim.raid.goal("captives_pen")
	var bears := squad(sim, "Bears")
	place(bears, pen.pos + Vector2(0, 10))
	run(sim, 1.0)
	check(pen.known and sim.raid.set_priority("captives_pen"), "The pen is found by a warrior who sees it, then can be the priority")
	var v0 := sim._fighter_speed(bears.members[0])
	run(sim, 6.0)
	check(pen.freed and bears.raid_escort == 4, "Four captives freed and following the Bears")
	check(sim._fighter_speed(bears.members[0]) < v0, "An escort walks slower")
	var res := sim.raid.result()
	check(res.prisoners.freed == 4 and res.prisoners.evacuated == 0 and res.prisoners.not_recovered == 4, "Freed is not recovered: held 4 / freed 4 / evacuated 0")
	withdraw_all(sim)
	check(sim.ended and sim.stats.raid.prisoners.evacuated == 4 and sim.stats.raid.outcome == "complete", "Evacuated through the exit: 4 recovered, complete")

	# 5. Freeing without evacuating: the escort falls, the captives are not recovered.
	sim = new_raid()
	blind(sim)
	pen = sim.raid.goal("captives_pen")
	bears = squad(sim, "Bears")
	place(bears, pen.pos + Vector2(0, 10))
	sim.raid.set_priority("captives_pen")
	run(sim, 7.0)
	for m in bears.members:
		sim._damage_fighter(m, 999.0, null, Vector2.DOWN)
	withdraw_all(sim)
	check(sim.ended and sim.stats.raid.prisoners.freed == 4 and sim.stats.raid.prisoners.evacuated == 0, "Escort lost: freed 4, evacuated 0")
	check(sim.stats.raid.outcome != "complete", "...so the priority is not met (%s)" % sim.stats.raid.outcome)

	# 6. Arms: limited stock, one item per warrior, no duplication, carried items lost with their carrier.
	sim = new_raid()
	blind(sim)
	var arms := sim.raid.goal("smithy_arms")
	var wolves := squad(sim, "Wolves")
	place(wolves, arms.pos)
	var n := wolves.alive_count()
	run(sim, 3.0 * n + 3.0)
	check(int(arms.carried) == mini(n, 6) and arms.items.size() == 6 - mini(n, 6), "Each warrior carries one item: %d taken, %d left" % [int(arms.carried), arms.items.size()])
	run(sim, 10.0)
	check(int(arms.carried) == mini(n, 6) and arms_conserved(arms), "No warrior takes a second item; stock is conserved (left+carried+out+lost = 6)")
	var carrier: HybridSim.Fighter = wolves.members.filter(func(m): return not m.raid_carry.is_empty())[0]
	var dropped := carrier.raid_carry[0]
	sim._damage_fighter(carrier, 999.0, null, Vector2.DOWN)
	check(arms.lost == [dropped] and arms_conserved(arms), "A fallen carrier's item is lost, not duplicated")
	withdraw_all(sim)
	res = sim.stats.raid
	check(res.equipment_recovered.size() == mini(n, 6) - 1 and res.equipment_recovered.size() + res.equipment_lost.size() == mini(n, 6), "Only items carried out are recovered (%s)" % str(res.equipment_recovered))

	# 7. Several objectives, partial success and none.
	sim = new_raid()
	blind(sim)
	sim.raid.set_priority("smithy_arms")
	place(squad(sim, "Bears"), sim.raid.goal("grain_stores").pos)
	place(squad(sim, "Wolves"), sim.raid.goal("smithy_arms").pos)
	run(sim, 14.0)
	withdraw_all(sim)
	res = sim.stats.raid
	check(res.provisions_destroyed == 40 and res.equipment_recovered.size() >= 3 and res.outcome == "complete", "Two objectives in one raid, priority met: complete")
	sim = new_raid()
	blind(sim)
	sim.raid.set_priority("smithy_arms")
	place(squad(sim, "Bears"), sim.raid.goal("grain_stores").pos)
	run(sim, 6.0)
	withdraw_all(sim)
	check(sim.stats.raid.outcome == "partial" and sim.stats.verdict == "WITHDRAWAL", "Stores burnt but priority (arms) missed: partial success")
	sim = new_raid()
	withdraw_all(sim)
	check(sim.stats.raid.outcome == "none" and sim.stats.verdict == "WITHDRAWAL", "Withdrawal with nothing done: no objective")
	sim = new_raid()
	for q in sim.lus_squads:
		for m in q.members: m.alive = false
	sim.hero_squad.members[0].pos = EXIT
	sim.cmd_retreat([sim.hero_squad])
	run(sim, 10.0)
	check(sim.stats.raid.outcome == "defeat", "Losing the band is a military defeat")

	# 8. Risk inside the simulation: the arms are guarded once the alarm sounds.
	sim = new_raid()
	blind(sim)
	arms = sim.raid.goal("smithy_arms")
	sim.raid.raise_alarm(Vector2.INF, "test")
	place(squad(sim, "Wolves"), arms.pos)
	run(sim, 6.0)
	check(arms.state == "locked" and int(arms.carried) == 0, "After the alarm the smithy is guarded: nothing can be taken")
	sim = new_raid()
	sim.raid.goal("captives_pen").known = true
	var seen_before := sim.raid.sight_gain(squad(sim, "South Gate Watch"), squad(sim, "South Gate Watch").centroid(), sim.lus_squads[0].members[0])
	sim.lus_squads[0].raid_escort = 4
	sim.lus_squads[0].members[0].pos = squad(sim, "South Gate Watch").centroid() + Vector2(0, 60)
	squad(sim, "South Gate Watch").heading = PI * 0.5
	var with_escort := sim.raid.sight_gain(squad(sim, "South Gate Watch"), squad(sim, "South Gate Watch").centroid(), sim.lus_squads[0].members[0])
	sim.lus_squads[0].raid_escort = 0
	var without := sim.raid.sight_gain(squad(sim, "South Gate Watch"), squad(sim, "South Gate Watch").centroid(), sim.lus_squads[0].members[0])
	check(with_escort > 0.0 and without == 0.0, "A sneaking band with captives is seen where it alone would not be")

	# 9. Determinism.
	var a := _scripted()
	var b := _scripted()
	check(a == b, "Same seed and orders, same raid result (%s)" % a.left(12))

	# 10. Campaign: a real praetor's camp at night, the company's own warriors, applied once, persisted.
	_campaign()

	print("=== Raid objectives: %d checks, %d failed ===" % [checks, failed])
	quit(failed)

func _scripted() -> String:
	var sim := new_raid()
	sim.raid.set_priority("grain_stores")
	sim.cmd_move_or_defend([squad(sim, "Bears")], sim.raid.goal("grain_stores").pos, NAN, false)
	sim.cmd_move_or_defend([squad(sim, "Wolves")], sim.raid.goal("smithy_arms").pos, NAN, false)
	run(sim, 60.0)
	withdraw_all(sim, 30.0)
	var res: Dictionary = sim.stats.get("raid", sim.raid.result())
	return JSON.stringify([res, sim.stats.get("verdict", ""), snappedf(sim.sim_time, 0.01)]).sha256_text()

func _campaign() -> void:
	var ctx := SimContext.load_from()
	var state := WorldGen.new_campaign(147, ctx)
	var general: Dictionary = {}
	for p in state.romans:
		if p.kind == "praetor": general = p
	general.active = true
	general.pos = state.company.pos.duplicate()
	Rome.set_goal(general, {"kind": "hunt", "until_day": 5})
	state.rome.praetor_until = 5
	var punished: Dictionary = state.settlements[0]
	punished.situation = "punished"
	state.hours = 22.0
	Rome._soldiers(state, ctx, general, 1.0)
	state.company.target = {"party": general.id}
	Encounters.detect(state, ctx)
	var req: Dictionary = state.encounter.pending
	check(req.encounter_type == "assalto-acampamento" and req.world_time.night and HybridCampaignAdapter.raid_possible(req), "Night contact with the praetor's camp offers a raid")
	check(req.sides[1].captives.count == 2 and req.sides[1].captives.from == [punished.id], "The camp holds captives from the punished village (%s)" % punished.id)
	var day_req := req.duplicate(true)
	day_req.world_time.night = false
	check(not HybridCampaignAdapter.raid_possible(day_req), "By day the camp can only be assaulted")
	var stores := int(req.sides[1].supply.stores)
	var food_before := float(Rome.supply(ctx, general).food)
	check(stores == floori(food_before * float(ctx.rules.logistics.camp_stores_share)) and stores > 0, "V0.9d: the camp's stores hold a share of the column's real food (%d of %.1f)" % [stores, food_before])

	var map := EaglesRoadMap.new()
	var base: Dictionary = HybridEncounterAdapter.load_imported_scenario(HybridEncounterAdapter.ROMAN_CAMP_PATH, map).encounter
	base = HybridEncounterAdapter.apply_raid(base, HybridEncounterAdapter.load_raid_data(), HybridCampaignAdapter.raid_options(req))
	var adapted := HybridCampaignAdapter.to_encounter(req, ctx.rules, base, "raid")
	check(adapted.ok and adapted.encounter.mission_kind == "camp_raid", "The request becomes a raid encounter (%s)" % str(adapted.get("errors", [])))
	var sim := HybridSim.new(map, Nav2D.new(map))
	var v := sim.start_encounter(adapted.encounter, HybridSim.ControlMode.MODE_A_TACTICAL, int(req.seed))
	check(v.ok and sim.raid != null and sim.stats.lus_total == req.sides[0].at_start and sim.stats.rom_total == req.sides[1].at_start, "Company and praetor's army conserved: %d vs %d" % [int(sim.stats.lus_total), int(sim.stats.rom_total)])
	check(sim.fighters.filter(func(f): return f.side == "lus").all(func(f): return f.warrior_id != ""), "Every raider is a campaign warrior")
	check(sim.raid.army_id == general.id and sim.raid.goal("captives_pen").count == 2, "Raid knows the army id and the campaign's captives")
	check(int(sim.raid.goal("grain_stores").amount) == stores, "The stores to burn are the campaign's real rations (%d)" % stores)
	blind(sim)
	sim.raid.goal("captives_pen").known = true
	sim.raid.set_priority("grain_stores")
	var groups := sim.lus_squads.filter(func(q): return q.alive_count() > 0)
	place(groups[0], sim.raid.goal("grain_stores").pos)
	if groups.size() > 1: place(groups[1], sim.raid.goal("captives_pen").pos + Vector2(0, 10))
	place(sim.hero_squad, sim.raid.goal("smithy_arms").pos)
	run(sim, 16.0)
	withdraw_all(sim, 40.0)
	check(sim.ended, "Raid finished by withdrawal (%s)" % str(sim.stats.get("mission_outcome", "")))
	var result := HybridCampaignAdapter.to_result(sim, req, ctx.rules)
	var raid: Dictionary = result.telemetry.raid
	check(raid.camp.army_id == general.id and raid.camp.id != "" and raid.provisions_destroyed == stores, "Result names the army and camp, all %d rations burnt" % stores)
	check(result.loot.size() == raid.equipment_recovered.size() and result.outcome == "retirada", "Recovered arms travel once, as loot; the campaign reads a withdrawal")
	check(raid.losses.has("lusitanian_dead") and raid.losses.has("roman_dead") and raid.withdrawal != "", "Losses and withdrawal recorded")
	check(Encounters.validate(state, result) == "", "Result is valid (%s)" % Encounters.validate(state, result))
	var bad := result.duplicate(true)
	bad.telemetry.raid.prisoners.evacuated = 9
	check(Encounters.validate(state, bad) == "raid_counts", "More captives out than the camp held is refused")
	var items_before: int = state.company.items.size() if state.company.has("items") else 0
	var vol_before := int(punished.volunteers)
	var bad_burn := result.duplicate(true)
	bad_burn.telemetry.raid.provisions_destroyed = stores + 1
	check(Encounters.validate(state, bad_burn) == "raid_counts", "Burning more than the stores held is refused")
	var applied := Encounters.apply(state, ctx, result)
	check(applied.ok, "Campaign applies the raid")
	check(is_equal_approx(float(Rome.supply(ctx, general).food), food_before - stores), "The burnt rations leave the column's own stores (%.1f -> %.1f)" % [food_before, float(Rome.supply(ctx, general).food)])
	check(general.active and general.goal.kind != "return", "One raid hurts but does not send a full column home (%s)" % general.goal.kind)
	var out := int(raid.prisoners.evacuated)
	check(int(punished.volunteers) == mini(vol_before + out, Settlements.youth(ctx, punished)) and (out == 0 or applied.consequences.any(func(c): return c.code == "captives_returned")), "Evacuated captives (%d) go home as volunteers" % out)
	if state.company.has("items"):
		check(state.company.items.size() == items_before + result.loot.size(), "Company gains exactly the arms carried out (%d)" % result.loot.size())
	var receipt: Dictionary = state.encounter.receipts[req.encounter_id]
	check(receipt.raid.army_id == general.id and receipt.raid.provisions_destroyed == stores and receipt.mission.kind == "camp_raid", "Receipt records the raid")
	check(Encounters.apply(state, ctx, result).why == "already_applied", "The raid result cannot be applied twice")
	var reloaded := SaveGame.deserialize(SaveGame.serialize(state), ctx)
	check(reloaded.ok and reloaded.state.encounter.receipts[req.encounter_id].raid.provisions_destroyed == stores and is_equal_approx(float(reloaded.state.romans.filter(func(p): return p.id == general.id)[0].supply.food), float(general.supply.food)), "Receipt and the column's stores survive save and load")
	check(Encounters.apply(reloaded.state, ctx, result).why == "already_applied", "...and still refuses a second application after loading")
