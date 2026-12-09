extends SceneTree
## Headless unit and oracle tests for the CP5.0 deterministic combat core.
##
## Usage from experiments/godot-tribola:
##   godot --headless --path . --script res://scripts/combat/test_combat_core.gd -- [--report=<file.json>]

const STEP: float = 1.0 / 60.0

var _fails: int = 0
var _checks: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String, detail: String = "") -> void:
	_checks.append({"check": label, "ok": ok, "detail": detail})
	if ok:
		print("PASS | %s%s" % [label, " | " + detail if detail != "" else ""])
	else:
		_fails += 1
		printerr("FAIL | %s%s" % [label, " | " + detail if detail != "" else ""])


func _run() -> void:
	_run_contract_checks()
	_run_fsm_and_resolver_checks()
	_run_spatial_and_determinism_checks()
	_run_match_integration_checks()
	_write_report()
	print("combat_core done: %d checks, %d failed" % [_checks.size(), _fails])
	quit(1 if _fails > 0 else 0)


func _write_report() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var path := arg.trim_prefix("--report=")
			var fh := FileAccess.open(path, FileAccess.WRITE)
			if fh != null:
				fh.store_string(JSON.stringify({"checks": _checks, "failed": _fails}, "  "))
				fh.close()


func _run_contract_checks() -> void:
	# FighterIntent round-trip and reset.
	var intent := FighterIntent.new()
	intent.move_dir = Vector2(0.5, -0.5)
	intent.gait = FighterIntent.Gait.RUN
	intent.aim_yaw = 1.25
	intent.has_aim = true
	intent.action = FighterIntent.Action.PRIMARY
	intent.attack_hold = true
	intent.guard = false
	intent.target_id = 7
	var roundtrip := FighterIntent.from_dict(intent.to_dict())
	_check(roundtrip.gait == FighterIntent.Gait.RUN and roundtrip.action == FighterIntent.Action.PRIMARY and roundtrip.attack_hold and roundtrip.target_id == 7 and is_equal_approx(roundtrip.aim_yaw, 1.25),
		"contracts/fighter_intent roundtrip")
	intent.reset()
	_check(intent.move_dir == Vector2.ZERO and intent.action == FighterIntent.Action.NONE and intent.target_id == -1 and not intent.has_aim,
		"contracts/fighter_intent reset")

	# Weapons & Three.js chargePower oracle scaled to weapon config.
	var weapons := CombatProfiles.default_weapons()
	var all_weapons_ok := true
	for w_key: Variant in weapons:
		var w: WeaponProfile = weapons[w_key] as WeaponProfile
		all_weapons_ok = all_weapons_ok and w.is_valid()
	_check(all_weapons_ok and weapons.size() >= 6, "contracts/weapons valid", "count=%d" % weapons.size())
	var falcata: WeaponProfile = weapons[&"falcata"] as WeaponProfile
	var spear: WeaponProfile = weapons[&"spear"] as WeaponProfile
	var gladius: WeaponProfile = weapons[&"gladius"] as WeaponProfile
	_check(spear.max_reach > falcata.max_reach and falcata.max_reach > gladius.max_reach,
		"contracts/weapon reach ordering (spear > falcata > gladius)",
		"spear=%.2f falcata=%.2f gladius=%.2f" % [spear.max_reach, falcata.max_reach, gladius.max_reach])

	# Oracle from tests/combat.test.mjs: charge power ramps linearly and clamps at max.
	var oracle_weapon := WeaponProfile.new({
		"id": &"oracle",
		"charge_min_mult": 0.6,
		"charge_max_mult": 1.6,
		"hold_max_s": 1.2,
	})
	var charge_ok := absf(oracle_weapon.charge_power(0.0) - 0.6) < 1e-6 \
		and absf(oracle_weapon.charge_power(0.6) - 1.1) < 1e-6 \
		and absf(oracle_weapon.charge_power(1.2) - 1.6) < 1e-6 \
		and absf(oracle_weapon.charge_power(3.0) - 1.6) < 1e-6
	_check(charge_ok, "oracle/charge_power clamps between 0.6 and 1.6 over 1.2s")

	# Unit profiles: all 7 historical units valid, regular infantry lethality 3-4 clean hits, no spear distance auto-swap.
	var units := CombatProfiles.default_units()
	var expected_units: Array[StringName] = [&"espadeiro", &"lanceiro", &"fundeiro", &"legionario", &"velite", &"centuriao", &"viriato"]
	var all_units_ok := true
	for u_id: StringName in expected_units:
		all_units_ok = all_units_ok and units.has(u_id) and (units[u_id] as UnitCombatProfile).is_valid()
	_check(all_units_ok, "contracts/all 7 unit profiles valid")
	var esp: UnitCombatProfile = units[&"espadeiro"] as UnitCombatProfile
	var lan: UnitCombatProfile = units[&"lanceiro"] as UnitCombatProfile
	var leg: UnitCombatProfile = units[&"legionario"] as UnitCombatProfile
	var hits_falcata_on_leg := ceili(leg.max_hp / falcata.base_damage)
	var hits_gladius_on_esp := ceili(esp.max_hp / gladius.base_damage)
	var hits_spear_on_leg := ceili(leg.max_hp / spear.base_damage)
	_check(hits_falcata_on_leg in [3, 4] and hits_gladius_on_esp in [3, 4] and hits_spear_on_leg in [3, 4],
		"contracts/regular infantry lethality is 3-4 clean hits",
		"falcata->leg=%d gladius->esp=%d spear->leg=%d" % [hits_falcata_on_leg, hits_gladius_on_esp, hits_spear_on_leg])
	_check(lan.prefers_keep_distance and not lan.allow_auto_swap_on_distance and lan.secondary_weapon_id == &"falcata",
		"contracts/spearman keeps distance without distance-only auto-swap")
	_check(CombatProfiles.for_tribola("warrior", "espadeiro").id == &"espadeiro" and CombatProfiles.for_tribola("warrior", "lanceiro").id == &"lanceiro" and CombatProfiles.for_tribola("legionary", "legionario").id == &"legionario",
		"contracts/for_tribola binding map")

	# CombatTimingTable loaded from JSON, validated, and scaled properly by telegraph_scale.
	var timings := CombatTimingTable.load_default(true)
	var timing_errors := timings.validate_all()
	_check(timing_errors.is_empty() and timings.has_entry(&"lusitanian_spearman", &"spear") and timings.has_entry(&"roman_heavy", &"gladius"),
		"contracts/combat_timing_table valid", str(timing_errors))
	var lus_t := timings.resolve(&"lusitanian_swordsman", &"falcata")
	_check(is_equal_approx(float(lus_t["windup_s"]), 0.2375) and is_equal_approx(float(lus_t["hit_end_s"]), 0.525) and String(lus_t["status"]) == "manifest_derived",
		"contracts/lusitanian timing matches M4.2E.3 manifest")
	var slow_t := timings.resolve(&"roman_heavy", &"gladius", &"melee", 1.6, false)
	var base_t := timings.resolve(&"roman_heavy", &"gladius", &"melee", 1.0, false)
	_check(float(slow_t["windup_s"]) >= float(base_t["windup_s"]) * 1.6 - 1e-4,
		"oracle/telegraph_scale lengthens windup window")

	# CombatState & CombatEvent contract checks.
	var state := CombatState.new()
	state.configure(42, &"rom", units[&"velite"] as UnitCombatProfile, weapons)
	_check(state.entity_id == 42 and state.alive and state.ammo == 3 and state.phase == CombatState.Phase.READY and state.active_weapon_id == &"hasta_velitaris",
		"contracts/combat_state configure")
	var ev := CombatEvent.make(CombatEvent.Type.HIT_LANDED, 12, 0.2, 1, {
		"defender_id": 42,
		"weapon_id": &"falcata",
		"damage": 32.0,
	})
	var ev_d := ev.to_dict()
	_check(ev_d["type"] == "HIT_LANDED" and int(ev_d["attacker_id"]) == 1 and int(ev_d["defender_id"]) == 42 and is_equal_approx(float(ev_d["damage"]), 32.0),
		"contracts/combat_event typed record")


func _make_unit(id: int, side: StringName, unit_key: StringName, pos: Vector2, yaw: float,
		weapons: Dictionary, units: Dictionary) -> CombatUnit:
	var profile := (units[unit_key] as UnitCombatProfile).duplicate(true) as UnitCombatProfile
	var u := CombatUnit.new(id, side, profile, weapons)
	u.state.position = pos
	u.state.yaw = yaw
	return u


func _step_pair(pair: Array[CombatUnit], weapons: Dictionary, timings: CombatTimingTable,
		ticks: int, start_tick: int = 0) -> Array[CombatEvent]:
	var events: Array[CombatEvent] = []
	for i in ticks:
		var t_idx := start_tick + i
		CombatResolver.resolve_step(pair, weapons, timings, STEP, t_idx, float(t_idx) * STEP, events)
	return events


func _run_scripted_duel(swap_order: bool, seed_val: int) -> Dictionary:
	var weapons := CombatProfiles.default_weapons()
	var units := CombatProfiles.default_units()
	var timings := CombatTimingTable.load_default(true)
	var a := _make_unit(1, &"lus", &"espadeiro", Vector2(0.0, 0.0), 0.0, weapons, units)
	var b := _make_unit(2, &"rom", &"legionario", Vector2(0.0, 1.75), PI, weapons, units)
	var list: Array[CombatUnit] = [b, a]
	if not swap_order:
		list = [a, b]
	var trace: Array[Dictionary] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	for t in 180:
		a.intent.reset()
		b.intent.reset()
		if t % 45 == 0:
			a.intent.action = FighterIntent.Action.PRIMARY
			a.intent.attack_hold = (t % 90 == 0)
		elif t % 90 > 0 and t % 90 < 20:
			a.intent.attack_hold = true
		if t >= 35 and t <= 55:
			b.intent.guard = true
		elif t % 52 == 10:
			b.intent.action = FighterIntent.Action.PRIMARY
		var step_events: Array[CombatEvent] = []
		CombatResolver.resolve_step(list, weapons, timings, STEP, t, float(t) * STEP, step_events)
		for ev: CombatEvent in step_events:
			trace.append(ev.to_dict())
	return {
		"events": trace,
		"a": a.state.snapshot(),
		"b": b.state.snapshot(),
	}


func _run_fsm_and_resolver_checks() -> void:
	var weapons := CombatProfiles.default_weapons()
	var units := CombatProfiles.default_units()
	var timings := CombatTimingTable.load_default(true)

	# 1. Windup -> Strike -> Recover -> Ready progression and typed events.
	var solo := _make_unit(1, &"lus", &"espadeiro", Vector2.ZERO, 0.0, weapons, units)
	solo.intent.action = FighterIntent.Action.PRIMARY
	var events: Array[CombatEvent] = []
	CombatFSM.tick(solo.state, solo.profile, solo.intent, weapons, timings, STEP, 0, 0.0, events)
	_check(solo.state.phase == CombatState.Phase.WINDUP, "fsm/primary enters WINDUP")
	solo.intent.reset()
	var saw_strike := false
	var saw_recover := false
	var blocked_spam := false
	for i in range(1, 140):
		if solo.state.phase == CombatState.Phase.RECOVER and not blocked_spam:
			var spam := FighterIntent.new()
			spam.action = FighterIntent.Action.PRIMARY
			var prev_id := solo.state.attack_id
			CombatFSM.tick(solo.state, solo.profile, spam, weapons, timings, STEP, i, float(i) * STEP, events)
			blocked_spam = solo.state.attack_id == prev_id
		else:
			CombatFSM.tick(solo.state, solo.profile, solo.intent, weapons, timings, STEP, i, float(i) * STEP, events)
		saw_strike = saw_strike or solo.state.phase == CombatState.Phase.STRIKE
		saw_recover = saw_recover or solo.state.phase == CombatState.Phase.RECOVER
	var types := events.map(func(e: CombatEvent) -> String: return CombatEvent.type_name(e.type))
	_check(saw_strike and saw_recover and solo.state.phase == CombatState.Phase.READY,
		"fsm/completes WINDUP -> STRIKE -> RECOVER -> READY", str(types))
	_check(types == ["ATTACK_PREP", "ATTACK_ACTIVE", "ATTACK_RECOVER"],
		"fsm/emits canonical attack lifecycle events", str(types))
	_check(blocked_spam, "oracle/no new attack starts during recovery")

	# 2. Held charge increases power; overhold drains stamina.
	var charger := _make_unit(1, &"lus", &"espadeiro", Vector2.ZERO, 0.0, weapons, units)
	charger.intent.action = FighterIntent.Action.PRIMARY
	charger.intent.attack_hold = true
	var ch_events: Array[CombatEvent] = []
	CombatFSM.tick(charger.state, charger.profile, charger.intent, weapons, timings, STEP, 0, 0.0, ch_events)
	var stam_after_start := charger.state.stamina
	charger.intent.action = FighterIntent.Action.NONE
	for i in range(1, 120): # 2.0s > hold_max_s (1.0s) and > overhold_s (1.5s)
		CombatFSM.tick(charger.state, charger.profile, charger.intent, weapons, timings, STEP, i, float(i) * STEP, ch_events)
	var held_in_windup := charger.state.phase == CombatState.Phase.WINDUP and charger.state.stamina < stam_after_start
	charger.intent.attack_hold = false
	CombatFSM.tick(charger.state, charger.profile, charger.intent, weapons, timings, STEP, 120, 2.0, ch_events)
	var falcata: WeaponProfile = weapons[&"falcata"] as WeaponProfile
	_check(held_in_windup and charger.state.phase == CombatState.Phase.STRIKE and is_equal_approx(charger.state.power, falcata.charge_max_mult),
		"oracle/hold charges to max power and overhold drains stamina", "power=%.2f stam=%.2f->%.2f" % [charger.state.power, stam_after_start, charger.state.stamina])

	# 3. Early feint cancels windup into guard.
	var feinter := _make_unit(1, &"lus", &"espadeiro", Vector2.ZERO, 0.0, weapons, units)
	feinter.intent.action = FighterIntent.Action.PRIMARY
	var f_events: Array[CombatEvent] = []
	CombatFSM.tick(feinter.state, feinter.profile, feinter.intent, weapons, timings, STEP, 0, 0.0, f_events)
	feinter.intent.reset()
	feinter.intent.guard = true
	CombatFSM.tick(feinter.state, feinter.profile, feinter.intent, weapons, timings, STEP, 1, STEP, f_events)
	_check(feinter.state.phase == CombatState.Phase.GUARD and feinter.state.blocking and f_events.any(func(e: CombatEvent) -> bool: return e.type == CombatEvent.Type.ATTACK_FEINTED),
		"oracle/guard cancels early windup (feint)")

	# 4. Guard cuts recovery short after recover_guard_delay_s.
	var rec := _make_unit(1, &"lus", &"espadeiro", Vector2.ZERO, 0.0, weapons, units)
	rec.intent.action = FighterIntent.Action.PRIMARY
	var r_events: Array[CombatEvent] = []
	for i in 60:
		CombatFSM.tick(rec.state, rec.profile, rec.intent, weapons, timings, STEP, i, float(i) * STEP, r_events)
		rec.intent.reset()
		if rec.state.phase == CombatState.Phase.RECOVER:
			break
	for i in 8: # ~0.133s > 0.08s recover_guard_delay_s
		rec.intent.guard = true
		CombatFSM.tick(rec.state, rec.profile, rec.intent, weapons, timings, STEP, 60 + i, float(60 + i) * STEP, r_events)
	_check(rec.state.phase == CombatState.Phase.GUARD and rec.state.blocking,
		"oracle/guard cancels attack recovery after brief delay")

	# 5. Weapon reach & narrow spear cone + close-range damage penalty without auto-swap.
	var spear_w: WeaponProfile = weapons[&"spear"] as WeaponProfile
	var gladius_w: WeaponProfile = weapons[&"gladius"] as WeaponProfile
	var spearman := _make_unit(1, &"lus", &"lanceiro", Vector2.ZERO, 0.0, weapons, units)
	var foe_24 := _make_unit(2, &"rom", &"legionario", Vector2(0.0, 2.4), PI, weapons, units)
	var foe_195 := _make_unit(3, &"rom", &"legionario", Vector2(0.0, 1.95), PI, weapons, units)
	var foe_angle := _make_unit(4, &"rom", &"legionario", Vector2(1.2, 1.2), PI, weapons, units) # 45 deg off +Z
	_check(CombatResolver.in_weapon_reach(spearman.state, foe_24.state, spear_w)
		and not CombatResolver.in_weapon_reach(spearman.state, foe_24.state, falcata)
		and CombatResolver.in_weapon_reach(spearman.state, foe_195.state, falcata)
		and not CombatResolver.in_weapon_reach(spearman.state, foe_195.state, gladius_w),
		"resolver/weapon reach distinguishes spear, falcata and gladius")
	_check(not CombatResolver.in_weapon_reach(spearman.state, foe_angle.state, spear_w)
		and CombatResolver.in_weapon_reach(spearman.state, foe_angle.state, falcata),
		"resolver/spear narrow thrust cone vs wide falcata arc")
	var foe_close := _make_unit(5, &"rom", &"legionario", Vector2(0.0, 0.7), PI, weapons, units)
	var close_events: Array[CombatEvent] = []
	var res_close := CombatResolver.resolve_hit(spearman.state, spearman.profile, foe_close.state, foe_close.profile, spear_w, 0, 0.0, close_events, false, false, 1.0, false)
	var res_ideal := CombatResolver.resolve_hit(spearman.state, spearman.profile, foe_24.state, foe_24.profile, spear_w, 0, 0.0, close_events, false, false, 1.0, false)
	_check(float(res_close["damage"]) < float(res_ideal["damage"]) and spearman.state.active_weapon_id == &"spear",
		"resolver/spear inside min_reach lowers damage without auto-swapping",
		"close=%.1f ideal=%.1f weapon=%s" % [float(res_close["damage"]), float(res_ideal["damage"]), String(spearman.state.active_weapon_id)])

	# 6. Explicit SWAP_WEAPON swaps spear -> falcata only when commanded.
	spearman.intent.action = FighterIntent.Action.SWAP_WEAPON
	var sw_events: Array[CombatEvent] = []
	for i in 30:
		CombatFSM.tick(spearman.state, spearman.profile, spearman.intent, weapons, timings, STEP, i, float(i) * STEP, sw_events)
		spearman.intent.reset()
	_check(spearman.state.active_weapon_id == &"falcata" and spearman.state.secondary_weapon_id == &"spear"
		and sw_events.any(func(e: CombatEvent) -> bool: return e.type == CombatEvent.Type.WEAPON_SWAPPED),
		"fsm/explicit SWAP_WEAPON switches primary and secondary")

	# 7. Facing angle signed oracle (catches PR #66 abs(dot) bug) & wrap_angle.
	var wrap_ok := is_equal_approx(CombatResolver.wrap_angle(3.0 * PI), PI) \
		and absf(CombatResolver.wrap_angle(-1.5 * PI) - 0.5 * PI) < 1e-5 \
		and is_equal_approx(CombatResolver.wrap_angle(0.5), 0.5)
	_check(wrap_ok, "oracle/wrap_angle reduces to (-PI, PI]")
	var def_leg := _make_unit(10, &"rom", &"legionario", Vector2.ZERO, 0.0, weapons, units) # faces +Z
	var ang_front := CombatResolver.angle_from_facing_deg(0.0, Vector2.ZERO, Vector2(0.0, 2.0))
	var ang_flank := CombatResolver.angle_from_facing_deg(0.0, Vector2.ZERO, Vector2(2.0, 0.0))
	var ang_rear := CombatResolver.angle_from_facing_deg(0.0, Vector2.ZERO, Vector2(0.0, -2.0))
	_check(is_equal_approx(ang_front, 0.0) and is_equal_approx(ang_flank, 90.0) and is_equal_approx(ang_rear, 180.0),
		"oracle/facing angle distinguishes front (0), flank (90), rear (180)",
		"front=%.1f flank=%.1f rear=%.1f" % [ang_front, ang_flank, ang_rear])
	_check(CombatResolver.facing_zone(ang_front, def_leg.profile) == CombatState.FacingZone.FRONT
		and CombatResolver.facing_zone(ang_flank, def_leg.profile) == CombatState.FacingZone.FLANK
		and CombatResolver.facing_zone(ang_rear, def_leg.profile) == CombatState.FacingZone.REAR,
		"oracle/facing_zone matches tactical arc bands")

	# 8. Active shield block frontal vs flank/rear vulnerability + damage scaling clamp (3.0x).
	var att_esp := _make_unit(11, &"lus", &"espadeiro", Vector2(0.0, 1.5), PI, weapons, units)
	CombatFSM.begin_guard(def_leg.state, def_leg.profile)
	def_leg.state.block_t = 0.5 # past experimental parry window
	var b_events: Array[CombatEvent] = []
	var r_front := CombatResolver.resolve_hit(att_esp.state, att_esp.profile, def_leg.state, def_leg.profile, falcata, 1, 0.5, b_events, false, false, 1.0, false)
	_check(r_front["result"] == "blocked" and is_equal_approx(float(r_front["damage"]), 0.0) and float(r_front["stamina_cost"]) > 0.0,
		"resolver/frontal shield guard blocks damage and spends stamina")
	var def_flank := _make_unit(12, &"rom", &"legionario", Vector2.ZERO, 0.0, weapons, units)
	CombatFSM.begin_guard(def_flank.state, def_flank.profile)
	def_flank.state.block_t = 0.5
	att_esp.state.position = Vector2(1.5, 0.0)
	var r_flank := CombatResolver.resolve_hit(att_esp.state, att_esp.profile, def_flank.state, def_flank.profile, falcata, 1, 0.5, b_events, false, false, 1.0, false)
	var def_rear := _make_unit(13, &"rom", &"legionario", Vector2.ZERO, 0.0, weapons, units)
	CombatFSM.begin_guard(def_rear.state, def_rear.profile)
	def_rear.state.block_t = 0.5
	att_esp.state.position = Vector2(0.0, -1.5)
	var r_rear := CombatResolver.resolve_hit(att_esp.state, att_esp.profile, def_rear.state, def_rear.profile, falcata, 1, 0.5, b_events, false, false, 1.0, false)
	_check(r_flank["result"] == "hit" and is_equal_approx(float(r_flank["damage"]), falcata.base_damage * 1.5)
		and r_rear["result"] == "hit" and is_equal_approx(float(r_rear["damage"]), falcata.base_damage * 2.0),
		"resolver/flank (1.5x) and rear (2.0x) bypass frontal guard",
		"flank=%.1f rear=%.1f" % [float(r_flank["damage"]), float(r_rear["damage"])])
	var def_dis := _make_unit(14, &"rom", &"legionario", Vector2.ZERO, 0.0, weapons, units)
	def_dis.state.disorder_t = 2.0
	att_esp.state.charge_t = 1.0
	var r_cap := CombatResolver.resolve_hit(att_esp.state, att_esp.profile, def_dis.state, def_dis.profile, falcata, 1, 0.5, b_events, false, false, 1.0, false)
	_check(is_equal_approx(float(r_cap["damage"]), falcata.base_damage * def_dis.profile.max_damage_mult),
		"oracle/combined damage multiplier clamped at max_damage_mult (3.0x)", "dmg=%.1f" % float(r_cap["damage"]))

	# 9. Guard break applies bleed-through damage (catches PR #66 bug) & uses attacker base_damage.
	var low_stam := _make_unit(15, &"rom", &"fundeiro", Vector2.ZERO, 0.0, weapons, units)
	low_stam.profile.has_shield = true
	low_stam.state.stamina = 4.0
	CombatFSM.begin_guard(low_stam.state, low_stam.profile)
	low_stam.state.block_t = 0.5
	att_esp.state.position = Vector2(0.0, 1.5)
	att_esp.state.charge_t = 0.0
	var hp_before := low_stam.state.hp
	var r_break := CombatResolver.resolve_hit(att_esp.state, att_esp.profile, low_stam.state, low_stam.profile, falcata, 2, 0.6, b_events, false, false, 1.0, false)
	_check(r_break["result"] == "guard_broken" and is_equal_approx(hp_before - low_stam.state.hp, falcata.base_damage * 0.5)
		and not low_stam.state.blocking and low_stam.state.phase == CombatState.Phase.STAGGER,
		"oracle/guard break bleeds 50% attacker damage and staggers defender")

	# 10. Experimental parry, anti-mashing cooldown, disable toggle, and unparryable bash.
	var p_def := _make_unit(16, &"rom", &"legionario", Vector2.ZERO, 0.0, weapons, units)
	var p_att := _make_unit(17, &"lus", &"espadeiro", Vector2(0.0, 1.5), PI, weapons, units)
	CombatFSM.begin_guard(p_def.state, p_def.profile)
	p_def.state.block_t = 0.10
	var p_events: Array[CombatEvent] = []
	var r_parry := CombatResolver.resolve_hit(p_att.state, p_att.profile, p_def.state, p_def.profile, falcata, 3, 0.1, p_events, false, false, 1.0, false)
	_check(r_parry["result"] == "parried" and p_att.state.phase == CombatState.Phase.STAGGER and is_equal_approx(float(r_parry["damage"]), 0.0),
		"oracle/experimental parry deflects blow and staggers attacker")
	CombatFSM.end_guard(p_def.state)
	p_def.state.since_block_t = 0.10 # < 0.45s parry_cooldown_s
	CombatFSM.begin_guard(p_def.state, p_def.profile)
	p_def.state.block_t = 0.05
	var r_mash := CombatResolver.resolve_hit(p_att.state, p_att.profile, p_def.state, p_def.profile, falcata, 4, 0.25, p_events, false, false, 1.0, false)
	_check(r_mash["result"] == "blocked", "oracle/guard re-raised within parry_cooldown_s cannot parry")
	p_def.state.parry_enabled_override = 0
	CombatFSM.end_guard(p_def.state)
	p_def.state.since_block_t = 1.0
	CombatFSM.begin_guard(p_def.state, p_def.profile)
	p_def.state.block_t = 0.05
	var r_no_parry := CombatResolver.resolve_hit(p_att.state, p_att.profile, p_def.state, p_def.profile, falcata, 5, 1.3, p_events, false, false, 1.0, false)
	_check(r_no_parry["result"] == "blocked", "resolver/experimental parry can be disabled via flag")
	p_def.state.parry_enabled_override = 1
	var bash_w: WeaponProfile = weapons[CombatProfiles.BASH_WEAPON_ID] as WeaponProfile
	var r_bash := CombatResolver.resolve_hit(p_att.state, p_att.profile, p_def.state, p_def.profile, bash_w, 6, 1.35, p_events, false, false, 1.0, false)
	_check(r_bash["result"] != "parried", "resolver/shield bash cannot be parried")

	# 11. Passive shield & missile_blocked oracles from tests/combat.test.mjs.
	var passive := _make_unit(18, &"rom", &"legionario", Vector2.ZERO, 0.0, weapons, units)
	passive.profile.passive_shield = true
	p_att.state.position = Vector2(sin(deg_to_rad(20.0)) * 1.5, cos(deg_to_rad(20.0)) * 1.5)
	var r_pass_in := CombatResolver.resolve_hit(p_att.state, p_att.profile, passive.state, passive.profile, falcata, 7, 0.0, p_events, false, false, 1.0, false)
	var r_pass_cost := float(r_pass_in["stamina_cost"])
	p_att.state.position = Vector2(sin(deg_to_rad(70.0)) * 1.5, cos(deg_to_rad(70.0)) * 1.5)
	var r_pass_out := CombatResolver.resolve_hit(p_att.state, p_att.profile, passive.state, passive.profile, falcata, 8, 0.0, p_events, false, false, 1.0, false)
	_check(r_pass_in["result"] == "blocked" and r_pass_cost > passive.profile.shield_block_cost and r_pass_out["result"] == "hit",
		"oracle/passive shield covers narrow front arc at higher cost")
	var missile_def := _make_unit(19, &"rom", &"legionario", Vector2.ZERO, 0.0, weapons, units)
	_check(CombatResolver.missile_blocked(missile_def.state, missile_def.profile, 30.0, false)
		and not CombatResolver.missile_blocked(missile_def.state, missile_def.profile, 30.0, true)
		and not CombatResolver.missile_blocked(missile_def.state, missile_def.profile, 80.0, false),
		"oracle/missile_blocked covers unraised body front, not head or flank")

	# 12. Single hit per target across full strike window & cleave_max cap (2 of 3 foes).
	var cleaver := _make_unit(20, &"lus", &"espadeiro", Vector2.ZERO, 0.0, weapons, units)
	var t1 := _make_unit(21, &"rom", &"legionario", Vector2(0.0, 1.4), PI, weapons, units)
	var t2 := _make_unit(22, &"rom", &"legionario", Vector2(0.3, 1.55), PI, weapons, units)
	var t3 := _make_unit(23, &"rom", &"legionario", Vector2(-0.3, 1.75), PI, weapons, units)
	cleaver.intent.action = FighterIntent.Action.PRIMARY
	var c_events: Array[CombatEvent] = []
	var group: Array[CombatUnit] = [cleaver, t1, t2, t3]
	for i in 90:
		CombatResolver.resolve_step(group, weapons, timings, STEP, i, float(i) * STEP, c_events)
		cleaver.intent.reset()
	var hits_landed := c_events.filter(func(e: CombatEvent) -> bool: return e.type == CombatEvent.Type.HIT_LANDED)
	_check(hits_landed.size() == 2 and t1.state.hp < t1.state.max_hp and t2.state.hp < t2.state.max_hp and is_equal_approx(t3.state.hp, t3.state.max_hp),
		"resolver/one hit per target across strike window respecting cleave_max=2", "hits=%d" % hits_landed.size())

	# 13. Interruption during WINDUP emits INTERRUPTED + STAGGERED.
	var victim := _make_unit(24, &"rom", &"legionario", Vector2.ZERO, 0.0, weapons, units)
	victim.intent.action = FighterIntent.Action.PRIMARY
	var i_events: Array[CombatEvent] = []
	CombatFSM.tick(victim.state, victim.profile, victim.intent, weapons, timings, STEP, 0, 0.0, i_events)
	var interrupter := _make_unit(25, &"lus", &"espadeiro", Vector2(0.0, 1.5), PI, weapons, units)
	CombatResolver.resolve_hit(interrupter.state, interrupter.profile, victim.state, victim.profile, falcata, 1, STEP, i_events, false, false, 1.0, false)
	_check(victim.state.phase == CombatState.Phase.STAGGER
		and i_events.any(func(e: CombatEvent) -> bool: return e.type == CombatEvent.Type.INTERRUPTED),
		"resolver/hit during windup interrupts attack into STAGGER")

	# 14. Stamina flurry drains stamina so attacks cannot spam indefinitely, then regenerates at rest.
	var flurry := _make_unit(26, &"lus", &"espadeiro", Vector2.ZERO, 0.0, weapons, units)
	flurry.profile.stamina_regen = 2.0
	var fl_events: Array[CombatEvent] = []
	var swings := 0
	for i in 2000:
		flurry.intent.action = FighterIntent.Action.PRIMARY
		var before_id := flurry.state.attack_id
		CombatFSM.tick(flurry.state, flurry.profile, flurry.intent, weapons, timings, STEP, i, float(i) * STEP, fl_events)
		if flurry.state.attack_id > before_id:
			swings += 1
		if flurry.state.stamina < falcata.min_attack_stamina:
			break
	var exhausted_stam := flurry.state.stamina
	flurry.intent.reset()
	flurry.profile.stamina_regen = 28.0
	for i in 240:
		CombatFSM.tick(flurry.state, flurry.profile, flurry.intent, weapons, timings, STEP, 2000 + i, float(2000 + i) * STEP, fl_events)
	_check(swings > 0 and swings < 20 and exhausted_stam < falcata.min_attack_stamina and flurry.state.stamina > 80.0,
		"fsm/stamina gates attack flurry and recovers at rest", "swings=%d low=%.1f recovered=%.1f" % [swings, exhausted_stam, flurry.state.stamina])

	# 15. Ranged THROW emits PROJECTILE_RELEASED exactly once and decrements ammo.
	var vel := _make_unit(27, &"rom", &"velite", Vector2.ZERO, 0.0, weapons, units)
	vel.intent.action = FighterIntent.Action.THROW
	var th_events: Array[CombatEvent] = []
	for i in 90:
		CombatFSM.tick(vel.state, vel.profile, vel.intent, weapons, timings, STEP, i, float(i) * STEP, th_events)
		vel.intent.reset()
	var releases := th_events.filter(func(e: CombatEvent) -> bool: return e.type == CombatEvent.Type.PROJECTILE_RELEASED)
	_check(releases.size() == 1 and vel.state.ammo == 2 and vel.state.phase == CombatState.Phase.READY,
		"fsm/throw releases single projectile and decrements ammo", "releases=%d ammo=%d" % [releases.size(), vel.state.ammo])

	# 16. Identical FighterIntent sequence produces byte-identical traces for player-driven and AI-driven runs,
	#     and is independent of caller array ordering.
	var run_player := _run_scripted_duel(false, 77)
	var run_ai_reordered := _run_scripted_duel(true, 77)
	_check(JSON.stringify(run_player) == JSON.stringify(run_ai_reordered) and (run_player["events"] as Array).size() >= 6,
		"parity/identical intent sequence yields identical trace independent of array order",
		"events=%d" % (run_player["events"] as Array).size())

	# 17. Mutual simultaneous lethal strikes on the exact same tick resolve symmetrically.
	var m1 := _make_unit(1, &"lus", &"espadeiro", Vector2(0.0, 0.0), 0.0, weapons, units)
	var m2 := _make_unit(2, &"rom", &"espadeiro", Vector2(0.0, 1.5), PI, weapons, units)
	m1.state.hp = 10.0
	m2.state.hp = 10.0
	m1.intent.action = FighterIntent.Action.PRIMARY
	m2.intent.action = FighterIntent.Action.PRIMARY
	var sim_ev := _step_pair([m1, m2], weapons, timings, 30)
	var deaths := sim_ev.filter(func(e: CombatEvent) -> bool: return e.type == CombatEvent.Type.DIED)
	_check(not m1.state.alive and not m2.state.alive and deaths.size() == 2,
		"resolver/simultaneous lethal strikes on same tick kill both symmetrically", "deaths=%d" % deaths.size())


func _run_3v3_trace(use_grid: bool, reverse_input: bool) -> Dictionary:
	var weapons := CombatProfiles.default_weapons()
	var units_def := CombatProfiles.default_units()
	var timings := CombatTimingTable.load_default(true)
	var roster: Array[CombatUnit] = [
		_make_unit(1, &"lus", &"espadeiro", Vector2(-0.8, 0.0), 0.0, weapons, units_def),
		_make_unit(2, &"lus", &"lanceiro", Vector2(0.0, -0.4), 0.0, weapons, units_def),
		_make_unit(3, &"lus", &"espadeiro", Vector2(0.9, 0.2), -0.35, weapons, units_def),
		_make_unit(4, &"rom", &"legionario", Vector2(-0.6, 1.6), PI, weapons, units_def),
		_make_unit(5, &"rom", &"legionario", Vector2(0.2, 1.8), PI, weapons, units_def),
		_make_unit(6, &"rom", &"legionario", Vector2(1.0, 1.65), PI, weapons, units_def),
	]
	if reverse_input:
		roster.reverse()
	var grid: SpatialGrid = SpatialGrid.new(2.0) if use_grid else null
	if grid != null:
		for u: CombatUnit in roster:
			grid.insert(u.state.entity_id, u.state.position, u)
	var trace: Array[Dictionary] = []
	for t in 260:
		for u: CombatUnit in roster:
			u.intent.reset()
			if not u.state.alive:
				continue
			var phase_slot := (t + u.state.entity_id * 13) % 54
			if phase_slot == 0:
				u.intent.action = FighterIntent.Action.PRIMARY
			elif phase_slot >= 22 and phase_slot <= 36:
				u.intent.guard = true
			# Small deterministic drift across cell boundaries while alive.
			var step_x := sin(float(t) * 0.05 + float(u.state.entity_id)) * 0.004
			u.state.position.x += step_x
			if grid != null:
				grid.update(u.state.entity_id, u.state.position)
		var evs: Array[CombatEvent] = []
		CombatResolver.resolve_step(roster, weapons, timings, STEP, t, float(t) * STEP, evs, grid)
		for ev: CombatEvent in evs:
			trace.append(ev.to_dict())
	roster.sort_custom(func(a: CombatUnit, b: CombatUnit) -> bool: return a.state.entity_id < b.state.entity_id)
	var snaps: Array[Dictionary] = []
	for u: CombatUnit in roster:
		snaps.append(u.state.snapshot())
	return {
		"events": trace,
		"units": snaps,
		"grid_alive": grid.size() if grid != null else -1,
	}


func _run_missile_sim(frame_dt: float, total_s: float, seed_val: int, disturb_visual_rng: bool) -> Dictionary:
	var valley := Valley.new()
	var terrain := Terrain.new(valley)
	terrain.build()
	var sfx := Sfx.new()
	var troops := Troops.new()
	var nav := NavGrid.new(valley, terrain, [])
	var m := Match.new(valley, terrain, nav, troops, sfx)
	root.add_child(terrain)
	root.add_child(sfx)
	root.add_child(m)
	m.set_process(false)
	m.start_new(seed_val)
	m.phase = "battle"
	if disturb_visual_rng:
		for i in 19:
			m.visual_rng.randi()
	var slinger: Agent = m.lus[2].members[0]
	var target: Agent = m.rom[0].members[0]
	slinger.position = Vector3(40.0, terrain.height_at(40.0, 40.0), 40.0)
	target.position = Vector3(52.0, terrain.height_at(52.0, 40.0), 40.0)
	m.sync_spatial_grid()
	# Launch directly via _throw_stone with AI halted by disorder? Keep target standing via zero speed.
	for a: Agent in m.agents:
		a.walk_speed = 0.0
		a.run_speed = 0.0
	m._throw_stone(slinger, target)
	var frames := int(round(total_s / frame_dt))
	for i in frames:
		m._process(frame_dt)
	# Also verify fixed-step death knockback advances strictly inside _step().
	var knocked: Agent = m.rom[0].members[1]
	var knock_start := knocked.p2()
	knocked.die(knock_start - Vector2(1.0, 0.0), 2.0)
	for i in 24:
		m._process(STEP)
	var knock_dist := knocked.p2().distance_to(knock_start)
	var out := {
		"target_hp": snappedf(target.hp, 0.0001),
		"target_alive": target.alive,
		"rng_state": m.rng.state,
		"missiles_left": m._missiles.size(),
		"knock_dist": snappedf(knock_dist, 0.0001),
		"dead_in_grid": m.spatial_grid.has_id(knocked.sim_id),
		"time": snappedf(m.time, 0.0001),
	}
	m.free()
	sfx.free()
	terrain.free()
	return out


func _run_spatial_and_determinism_checks() -> void:
	# 1. Cell boundaries (including negative coords and exact boundary 4.0) & exclude_id.
	var grid := SpatialGrid.new(4.0)
	grid.insert(3, Vector2(4.0, 0.0), "at_edge")
	grid.insert(1, Vector2(3.9, 0.0), "left_of_edge")
	grid.insert(2, Vector2(-0.05, 0.0), "neg_side")
	grid.insert(4, Vector2(0.05, 0.0), "pos_side")
	grid.insert(5, Vector2(50.0, 50.0), "far")
	_check(Array(grid.query_radius_ids(Vector2(3.95, 0.0), 0.1)) == [1, 3],
		"spatial/queries seamlessly across positive cell boundary in ascending id order")
	_check(Array(grid.query_radius_ids(Vector2(0.0, 0.0), 0.1)) == [2, 4],
		"spatial/queries seamlessly across zero/negative cell boundary")
	_check(Array(grid.query_radius_ids(Vector2(3.95, 0.0), 0.1, 1)) == [3],
		"spatial/exclude_id filters out queried self")
	_check(not Array(grid.query_radius_ids(Vector2(0.0, 0.0), 10.0)).has(5)
		and Array(grid.query_radius_ids(Vector2(0.0, 0.0), 75.0)).has(5),
		"spatial/distant target excluded inside small radius and included on large radius")

	# 2. Updating positions moves entity between cells and clears empty buckets.
	var cells_before := grid.cell_count()
	grid.update(5, Vector2(0.1, 0.0))
	_check(Array(grid.query_radius_ids(Vector2(50.0, 50.0), 2.0)).is_empty()
		and Array(grid.query_radius_ids(Vector2(0.0, 0.0), 0.2)).has(5)
		and grid.cell_count() == cells_before - 1,
		"spatial/update migrates cell and prunes empty bucket")

	# 3. Removing an entity drops it from queries immediately.
	grid.remove(5)
	_check(not grid.has_id(5) and grid.size() == 4
		and not Array(grid.query_radius_ids(Vector2(0.0, 0.0), 1.0)).has(5),
		"spatial/remove excludes removed/dead entity")

	# 4. SpatialGrid-accelerated 3v3 matches brute-force 3v3 byte-for-byte, regardless of array order, and drops dead ids.
	var brute := _run_3v3_trace(false, false)
	var accel := _run_3v3_trace(true, false)
	var accel_rev := _run_3v3_trace(true, true)
	_check(JSON.stringify(brute["events"]) == JSON.stringify(accel["events"])
		and JSON.stringify(brute["units"]) == JSON.stringify(accel["units"]),
		"spatial/3v3 trace with SpatialGrid matches brute-force scan identically",
		"events=%d" % (accel["events"] as Array).size())
	_check(JSON.stringify(accel["events"]) == JSON.stringify(accel_rev["events"])
		and JSON.stringify(accel["units"]) == JSON.stringify(accel_rev["units"]),
		"determinism/3v3 trace invariant under reversed unit insertion order")
	var alive_count := (accel["units"] as Array).filter(func(u: Dictionary) -> bool: return bool(u["alive"])).size()
	_check(int(accel["grid_alive"]) == alive_count and alive_count < 6,
		"spatial/dead fighters removed from grid during 3v3", "alive=%d grid=%d" % [alive_count, int(accel["grid_alive"])])

	# 5. Match fixed-step missile resolution is invariant across frame delta chunking (60 Hz vs 30 Hz) and visual_rng draws.
	var sim_60 := _run_missile_sim(1.0 / 60.0, 1.0, 13, false)
	var sim_30 := _run_missile_sim(1.0 / 30.0, 1.0, 13, true)
	_check(JSON.stringify(sim_60) == JSON.stringify(sim_30) and int(sim_60["missiles_left"]) == 0,
		"determinism/Match fixed-step missile & rng match across 60Hz vs 30Hz and visual_rng perturbation",
		"60Hz=%s" % JSON.stringify(sim_60))
	_check(float(sim_60["knock_dist"]) > 1.9 and not bool(sim_60["dead_in_grid"]),
		"determinism/death knockback steps without Tween and removes agent from SpatialGrid",
		"knock_dist=%.2f" % float(sim_60["knock_dist"]))


func _run_match_core_mode_trace(seed_val: int) -> Dictionary:
	var valley := Valley.new()
	var terrain := Terrain.new(valley)
	terrain.build()
	var sfx := Sfx.new()
	var troops := Troops.new()
	var nav := NavGrid.new(valley, terrain, [])
	var m := Match.new(valley, terrain, nav, troops, sfx)
	m.combat_mode = Match.COMBAT_MODE_CORE_CP5
	m.record_combat_events = true
	root.add_child(terrain)
	root.add_child(sfx)
	root.add_child(m)
	m.set_process(false)
	m.start_new(seed_val)
	m.phase = "battle"
	for a: Agent in m.agents:
		a.controller = AgentController.new()
		a.has_goal = false
		a.position = Vector3(5.0, terrain.height_at(5.0, 5.0), 5.0)
	var lus_a: Agent = m.lus[0].members[0] # Viriato (falcata)
	var rom_a: Agent = m.rom[1].members[1] # Legionary
	lus_a.position = Vector3(60.0, terrain.height_at(60.0, 60.0), 60.0)
	lus_a.yaw = 0.0
	rom_a.position = Vector3(60.0, terrain.height_at(60.0, 61.6), 61.6)
	rom_a.yaw = PI
	rom_a.hp = 60.0
	rom_a.max_hp = 60.0
	m.sync_spatial_grid()
	var emitted := {"batches": 0}
	m.combat_events_emitted.connect(func(_evs: Array[CombatEvent]) -> void: emitted["batches"] = int(emitted["batches"]) + 1)
	for t in 180:
		lus_a.combat.intent.reset()
		rom_a.combat.intent.reset()
		lus_a.combat.intent.has_aim = true
		lus_a.combat.intent.aim_yaw = 0.0
		rom_a.combat.intent.has_aim = true
		rom_a.combat.intent.aim_yaw = PI
		if t == 2 or t == 90:
			lus_a.combat.intent.action = FighterIntent.Action.PRIMARY
		if t >= 1 and t <= 28:
			rom_a.combat.intent.guard = true
		m._process(STEP)
	var out := {
		"default_check_mode": String(m.combat_mode),
		"emitted_batches": int(emitted["batches"]),
		"rom_hp": snappedf(rom_a.hp, 0.0001),
		"rom_alive": rom_a.alive,
		"lus_hp": snappedf(lus_a.hp, 0.0001),
		"log": m.combat_event_log,
	}
	m.free()
	sfx.free()
	terrain.free()
	return out


func _run_match_integration_checks() -> void:
	var valley := Valley.new()
	var terrain := Terrain.new(valley)
	terrain.build()
	var sfx := Sfx.new()
	var troops := Troops.new()
	var nav := NavGrid.new(valley, terrain, [])
	var m := Match.new(valley, terrain, nav, troops, sfx)
	root.add_child(terrain)
	root.add_child(sfx)
	root.add_child(m)
	m.set_process(false)
	m.start_new(1)
	_check(m.combat_mode == Match.COMBAT_MODE_LEGACY_CP4,
		"integration/Match defaults to legacy_cp4 reference combat mode")
	var all_composed := m.agents.size() == 46
	var seen_ids := {}
	for a: Agent in m.agents:
		all_composed = all_composed and a.combat != null and a.combat.profile != null and a.sim_id > 0
		if a.combat != null:
			seen_ids[a.combat.profile.id] = true
	_check(all_composed and seen_ids.has(&"viriato") and seen_ids.has(&"legionario") and seen_ids.has(&"velite") and seen_ids.has(&"fundeiro") and seen_ids.has(&"centuriao"),
		"integration/all 46 Match agents compose mapped CombatUnit instances",
		"count=%d profiles=%s" % [m.agents.size(), str(seen_ids.keys())])
	m.free()
	sfx.free()
	terrain.free()

	var trace_a := _run_match_core_mode_trace(5)
	var trace_b := _run_match_core_mode_trace(5)
	var log_a: Array = trace_a["log"] as Array
	var saw_block := log_a.any(func(e: Dictionary) -> bool: return String(e["type"]) in ["BLOCKED", "PARRIED"])
	var saw_hit := log_a.any(func(e: Dictionary) -> bool: return String(e["type"]) == "HIT_LANDED")
	_check(JSON.stringify(trace_a) == JSON.stringify(trace_b) and int(trace_a["emitted_batches"]) > 0 and saw_block and saw_hit and float(trace_a["rom_hp"]) < 60.0,
		"integration/Match core_cp5 mode executes intents deterministically and mirrors HP/blocking",
		"batches=%d events=%d rom_hp=%.1f" % [int(trace_a["emitted_batches"]), log_a.size(), float(trace_a["rom_hp"])])
