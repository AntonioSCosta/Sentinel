extends SceneTree
## PR #76 follow-up: sentinel.raid.result/1 is checked for whole-number quantities, exact types, and for outcome, losses and
## objective rows that agree with each other. Every refused case must also leave the campaign untouched. Also the praetor's
## armoury refit: it happens only at the column's own fort.
##   godot --headless --path . --script res://tools/test_raid_validation.gd

var checks := 0
var failed := 0

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
	print("[%s] %s" % ["PASS" if ok else "FAIL", what])

func digest(state: Dictionary) -> String:
	return JSON.stringify(SaveGame.normalize(JSON.parse_string(SaveGame.serialize(state))), "", true, true).sha256_text()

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

func punish(state: Dictionary, ctx: SimContext, s: Dictionary) -> void:
	for p in state.romans:
		if p.kind == "patrol" and p.active:
			Rome._send_raid(state, ctx, p, s, "punish")
			p.pos = [ctx.region.site_pos(s.id).x, ctx.region.site_pos(s.id).y]
			p.path = []
			p.goal.ends = float(state.hours)
			Rome._soldiers(state, ctx, p, 0.25)
			return

## A coherent result with full objective rows, as RaidWatch.result() writes them: 5 of 8 rations burnt, 1 of 2 captives out
## (the pen is not met), one arm out, the priority (stores) not met -> partial.
func full_result(req: Dictionary) -> Dictionary:
	var ws := []
	for w in req.sides[0].warriors:
		ws.append({"id": w.id, "status": "fit", "health_after": float(w.health), "xp_gained": 0})
	var groups := []
	for g in req.sides[1].groups:
		groups.append({"id": g.id, "dead": 0, "fled": 0, "alive_on_field": int(g.men)})
	var held := int(req.sides[1].captives.count)
	var raid := {"format": "sentinel.raid.result/1", "withdrawal": "organised", "alert_max": "calm", "alarm_at_s": -1.0,
		"alarm_reason": "", "first_suspicion_s": -1.0, "silenced": 0, "night": true,
		"objectives": [
			{"id": "praetor_tent", "kind": "scout", "state": "missed", "progress": 0.0},
			{"id": "grain_stores", "kind": "stores", "state": "partial", "amount": 8, "destroyed": 5, "progress": 0.62},
			{"id": "captives_pen", "kind": "prisoners", "state": "partial", "held": held, "freed": 1, "evacuated": 1, "progress": 0.5},
			{"id": "smithy_arms", "kind": "arms", "state": "partial", "recovered": ["gladius"], "left": 5, "goal": 2, "progress": 0.5}],
		"camp": {"id": "marching_camp", "army_id": str(req.sides[1].source.id)}, "priority": "grain_stores",
		"priority_initial": "grain_stores", "outcome": "partial", "provisions_destroyed": 5,
		"prisoners": {"held": held, "freed": 1, "evacuated": 1, "not_recovered": held - 1},
		"equipment_recovered": ["gladius"], "equipment_lost": [], "losses": {"lusitanian_dead": 0, "roman_dead": 0}}
	return {"contract": "sentinel.encounter.result", "contract_version": 1, "campaign_id": req.campaign_id,
		"encounter_id": req.encounter_id, "snapshot_revision": req.snapshot_revision,
		"provider": {"id": "test-raid", "version": 1, "is_test_adapter": true}, "outcome": "retirada",
		"elapsed": {"tactical_seconds": 300, "world_hours": 1.0}, "warriors": ws, "roman_groups": groups,
		"cargo": {"disposition": "none"}, "loot": [{"kind": "gladius"}], "objective_evidence": [],
		"telemetry": {"raid": raid, "mission": {"kind": "camp_raid", "completed": false, "progress": "partial", "required": "grain_stores"}}}

## The same campaign every time: a punished village, then the praetor's night camp with its request pending.
func fresh_camp(ctx: SimContext) -> Dictionary:
	var st := WorldGen.new_campaign(150, ctx)
	punish(st, ctx, st.settlements.filter(func(s): return s.kind != "castro")[0])
	night_contact(st, ctx, 1)
	return st

func _initialize() -> void:
	var ctx := SimContext.load_from()
	var state := fresh_camp(ctx)
	var req: Dictionary = state.encounter.pending
	check(int(req.sides[1].captives.count) > 0 and int(req.sides[1].supply.stores) >= 8, "Set-up: captives held, enough stores (%s)" % str(req.sides[1].captives))
	var good := full_result(req)
	check(Encounters.validate(state, good) == "", "The coherent result is valid (%s)" % Encounters.validate(state, good))
	var whole := good.duplicate(true)
	whole.telemetry.raid.provisions_destroyed = 5.0
	whole.telemetry.raid.prisoners.evacuated = 1.0
	check(Encounters.validate(state, whole) == "", "Whole numbers that arrive as floats (JSON) stay valid")

	var cases := {
		# fractional quantities
		"fractional provisions": func(r): r.telemetry.raid.provisions_destroyed = 2.5,
		"fractional freed": func(r): r.telemetry.raid.prisoners.freed = 1.5,
		"fractional evacuated": func(r): r.telemetry.raid.prisoners.evacuated = 0.5,
		"fractional held": func(r): r.telemetry.raid.prisoners.held = 2.5,
		"fractional roman losses": func(r): r.telemetry.raid.losses.roman_dead = 0.5,
		"fractional lusitanian losses": func(r): r.telemetry.raid.losses.lusitanian_dead = 0.4,
		# wrong types
		"boolean provisions": func(r): r.telemetry.raid.provisions_destroyed = true,
		"string provisions": func(r): r.telemetry.raid.provisions_destroyed = "5",
		"string evacuated": func(r): r.telemetry.raid.prisoners.evacuated = "1",
		"null freed": func(r): r.telemetry.raid.prisoners.freed = null,
		"string roman losses": func(r): r.telemetry.raid.losses.roman_dead = "0",
		"nan provisions": func(r): r.telemetry.raid.provisions_destroyed = NAN,
		"equipment entry not text": func(r): r.telemetry.raid.equipment_recovered = [7],
		# negatives
		"negative evacuated": func(r): r.telemetry.raid.prisoners.evacuated = -1,
		"negative freed": func(r): r.telemetry.raid.prisoners.freed = -1,
		"negative lusitanian losses": func(r): r.telemetry.raid.losses.lusitanian_dead = -1,
		# outcome against the objectives
		"complete but priority unmet": func(r): r.telemetry.raid.outcome = "complete",
		"none although things were gained": func(r): r.telemetry.raid.outcome = "none",
		"partial although nothing was gained": func(r): r.telemetry.raid.objectives = [{"id": "praetor_tent", "kind": "scout", "state": "missed", "progress": 0.0},
			{"id": "grain_stores", "kind": "stores", "state": "missed", "amount": 8, "destroyed": 0, "progress": 0.0},
			{"id": "captives_pen", "kind": "prisoners", "state": "missed", "held": int(req.sides[1].captives.count), "freed": 0, "evacuated": 0, "progress": 0.0},
			{"id": "smithy_arms", "kind": "arms", "state": "missed", "recovered": [], "left": 6, "goal": 2, "progress": 0.0}],
		"defeat outcome, organised withdrawal": func(r): r.telemetry.raid.outcome = "defeat",
		"defeat withdrawal, partial outcome": func(r): r.telemetry.raid.withdrawal = "defeat",
		# loss and military results
		"roman dead without roman casualties": func(r): r.telemetry.raid.losses.roman_dead = 4,
		"defeat of the field with the band alive": func(r): r.outcome = "derrota",
		"victory of the field with a defeated raid": func(r): r.outcome = "vitoria"; r.telemetry.raid.outcome = "defeat"; r.telemetry.raid.withdrawal = "defeat",
		# rows against totals
		"provisions differ from the rows": func(r): r.telemetry.raid.provisions_destroyed = 6,
		"evacuated differ from the rows": func(r): r.telemetry.raid.objectives[2].evacuated = 0,
		"arms differ from the rows": func(r): r.telemetry.raid.objectives[3].recovered = ["pilum"],
		"row burns more than it held": func(r): r.telemetry.raid.objectives[1].destroyed = 9; r.telemetry.raid.provisions_destroyed = 9,
		"row says done at 5 of 8": func(r): r.telemetry.raid.objectives[1].state = "done",
	}
	for name in cases:
		state = fresh_camp(ctx)   # each case on its own copy of the same campaign
		var d0 := digest(state)
		var r := good.duplicate(true)
		cases[name].call(r)
		var a := Encounters.apply(state, ctx, r)
		check(not a.ok and digest(state) == d0, "Refused with no change: %s (%s)" % [name, str(a.get("why", ""))])

	state = fresh_camp(ctx)
	# Outcomes that agree with their rows are still accepted.
	var comp := good.duplicate(true)
	comp.telemetry.raid.objectives[1].state = "done"
	comp.telemetry.raid.objectives[1].destroyed = 8
	comp.telemetry.raid.provisions_destroyed = 8
	comp.telemetry.raid.outcome = "complete"
	check(Encounters.validate(state, comp) == "", "Complete with the priority row done is accepted (%s)" % Encounters.validate(state, comp))
	var lost := good.duplicate(true)
	lost.outcome = "derrota"
	for w in lost.warriors: w.status = "dead"
	lost.telemetry.raid.losses.lusitanian_dead = lost.warriors.size()
	lost.telemetry.raid.withdrawal = "defeat"
	lost.telemetry.raid.outcome = "defeat"
	lost.telemetry.raid.provisions_destroyed = 0
	lost.telemetry.raid.objectives[1].destroyed = 0
	lost.telemetry.raid.objectives[2].evacuated = 0
	lost.telemetry.raid.objectives[2].freed = 0
	var h := int(req.sides[1].captives.count)
	lost.telemetry.raid.prisoners = {"held": h, "freed": 0, "evacuated": 0, "not_recovered": h}
	lost.telemetry.raid.objectives[3].recovered = []
	lost.telemetry.raid.equipment_recovered = []
	lost.loot = []
	check(Encounters.validate(state, lost) == "", "A real wipe-out (defeat, all dead, nothing carried) is accepted (%s)" % Encounters.validate(state, lost))
	var killed := good.duplicate(true)
	killed.roman_groups[0].dead = 2
	killed.roman_groups[0].alive_on_field = int(req.sides[1].groups[0].men) - 2
	killed.telemetry.raid.losses.roman_dead = 2
	check(Encounters.validate(state, killed) == "", "Roman dead that match the groups are accepted (%s)" % Encounters.validate(state, killed))
	check(Encounters.apply(state, ctx, good).ok, "The coherent result applies once")

	# --- Armoury refit: a deliberate abstraction, only at the column's own fort -----------------------------------------
	state = WorldGen.new_campaign(161, ctx)
	req = night_contact(state, ctx, 1)
	var general := Rome.party(state, ctx.rules.praetor.id)
	var ar := Encounters.apply(state, ctx, _arms_result(req, ["gladius", "scutum", "pilum"]))
	check(ar.ok and Rome.arms(ctx, general).size() == 3, "A raid takes 3 of the 6 arms (%s)" % str(ar.get("why", "")))
	for day in range(2, 8):   # days of campaigning in the field: nothing refits
		state.hours = float(day * 24 + 12)
		Rome._soldiers(state, ctx, general, 1.0)
	check(Rome.arms(ctx, general).size() == 3, "Away from the fort, days pass and the stock stays at 3 (%d)" % Rome.arms(ctx, general).size())
	var far: Array = [9999.0, 9999.0]
	general.pos = far
	Rome._resupply_from_fort(state, ctx, general, Rome.fort(state, general.home))
	# the refit call itself is only made at the fort (arrival home, sortie start, resupply 'at_home'); the call is the refit
	check(Rome.arms(ctx, general).size() == 6, "The fort's own resupply restores the whole armoury (the stated abstraction)")
	var fresh := WorldGen.new_campaign(162, ctx)
	var untouched := Rome.party(fresh, ctx.rules.praetor.id)
	Rome._resupply_from_fort(fresh, ctx, untouched, Rome.fort(fresh, untouched.home))
	check(not untouched.has("arms"), "A column that never lost an arm gets no stock record from a refit")

	print("=== Raid validation: %d checks, %d failed ===" % [checks, failed])
	quit(failed)

func _arms_result(req: Dictionary, arms: Array) -> Dictionary:
	var r := full_result(req)
	var raid: Dictionary = r.telemetry.raid
	raid.equipment_recovered = arms.duplicate()
	raid.objectives[3].recovered = arms.duplicate()
	raid.objectives[3].state = "done"
	r.loot = arms.map(func(k): return {"kind": k})
	raid.provisions_destroyed = 0
	raid.objectives[1].destroyed = 0
	raid.objectives[1].state = "missed"
	raid.prisoners = {"held": int(req.sides[1].captives.count), "freed": 0, "evacuated": 0, "not_recovered": int(req.sides[1].captives.count)}
	raid.objectives[2].evacuated = 0
	raid.objectives[2].freed = 0
	raid.objectives[2].held = int(req.sides[1].captives.count)
	raid.objectives[2].state = "done" if int(req.sides[1].captives.count) == 0 else "missed"
	return r
