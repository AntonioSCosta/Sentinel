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
