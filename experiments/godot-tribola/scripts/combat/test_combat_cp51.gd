extends SceneTree
## Headless CP5.1 integrated combat & 3v3 skirmish verification suite.
## Run: godot --headless --path experiments/godot-tribola --script res://scripts/combat/test_combat_cp51.gd [-- --report=<path.json>]
## Keeps all 58 CP5.0 checks in test_combat_core.gd untouched and verifies CP5.1a-CP5.1e contracts,
## Three.js legacy oracles (locomotion, AI slots, flanking, missiles, manpower conservation),
## PresentationBridge one-way channel handling, ScenarioConfig validation and full 3v3 skirmish runs.

const STEP := 1.0 / 60.0
const SKIRMISH_PATH := "res://scenarios/skirmish_3v3.json"

var _passes := 0
var _fails := 0
var _results: Array[Dictionary] = []
var _report_path := ""

var _valley: Valley
var _terrain: Terrain
var _nav: NavGrid
var _troops: Troops
var _sfx: Sfx
var _weapons: Dictionary = CombatProfiles.default_weapons()
var _units_db: Dictionary = CombatProfiles.default_units()


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			_report_path = arg.substr(9)
	_run.call_deferred()


func _run() -> void:
	_valley = Valley.new()
	_terrain = Terrain.new(_valley)
	_terrain.build()
	_nav = NavGrid.new(_valley, _terrain, [])
	_troops = Troops.new()
	_sfx = Sfx.new()
	root.add_child(_terrain)
	root.add_child(_sfx)

	_run_locomotion_checks()
	_run_director_and_ai_checks()
	_run_scenario_config_checks()
	_run_match_core_and_parity_checks()
	_run_presentation_bridge_checks()
	_run_skirmish_3v3_checks()

	_sfx.free()
	_terrain.free()
	print("combat_cp51 done: %d checks, %d failed" % [_passes + _fails, _fails])
	if not _report_path.is_empty():
		var dir := _report_path.get_base_dir()
		if not dir.is_empty():
			DirAccess.make_dir_recursive_absolute(dir)
		var f := FileAccess.open(_report_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify({
				"suite": "combat_cp51",
				"passed": _passes,
				"failed": _fails,
				"total": _passes + _fails,
				"visual_sync_approved": PresentationBridge.VISUAL_SYNC_APPROVED,
				"checks": _results,
			}, "  "))
			f.close()
	quit(0 if _fails == 0 else 1)


func _check(ok: bool, label: String, detail: String = "") -> void:
	if ok:
		_passes += 1
	else:
		_fails += 1
	var line := "%s | %s%s" % ["PASS" if ok else "FAIL", label, (" | " + detail) if not detail.is_empty() else ""]
	print(line)
	_results.append({"ok": ok, "label": label, "detail": detail})


func _make_match() -> Match:
	var m := Match.new(_valley, _terrain, _nav, _troops, _sfx)
	root.add_child(m)
	m.set_process(false)
	return m


func _make_unit(id: int, side: StringName, arch: StringName, pos: Vector2, yaw: float) -> CombatUnit:
	var prof: UnitCombatProfile = (_units_db[arch] as UnitCombatProfile).duplicate(true) as UnitCombatProfile
	var u := CombatUnit.new(id, side, prof, _weapons)
	u.state.position = pos
	u.state.yaw = yaw
	return u


func _two_fighter_cfg(lus_arch: String, rom_arch: String, dist_m: float, order_s: String = "hold") -> ScenarioConfig:
	return ScenarioConfig.from_dict({
		"schema_version": 1,
		"id": "test_duel",
		"mode": "skirmish",
		"combat_mode": "core_cp5",
		"start_phase": "battle",
		"anchor": [180.0, 65.0],
		"relative_positions": true,
		"arena_radius_m": 24.0,
		"groups": [
			{
				"id": "g_lus",
				"name": "Lus",
				"side": "lus",
				"order": order_s,
				"alerted": true,
				"position": [0.0, -dist_m * 0.5],
				"heading_deg": 0.0,
				"units": [{"archetype": lus_arch, "offset": [0.0, 0.0]}],
			},
			{
				"id": "g_rom",
				"name": "Rom",
				"side": "rom",
				"order": order_s,
				"alerted": true,
				"position": [0.0, dist_m * 0.5],
				"heading_deg": 180.0,
				"units": [{"archetype": rom_arch, "offset": [0.0, 0.0]}],
			},
		],
		"victory_conditions": [{"kind": "eliminate_side", "target_side": "rom"}],
		"defeat_conditions": [{"kind": "eliminate_side", "target_side": "lus"}],
	})


func _snapshot_match(m: Match, include_visual: bool = true) -> Dictionary:
	var rows: Array[Dictionary] = []
	for a: Agent in m.agents:
		var row := {
			"id": a.sim_id,
			"role": a.role,
			"outfit": a.outfit,
			"x": snappedf(a.position.x, 0.0001),
			"z": snappedf(a.position.z, 0.0001),
			"yaw": snappedf(a.yaw, 0.0001),
			"hp": snappedf(a.hp, 0.0001),
			"alive": a.alive,
			"ammo": a.ammo,
			"core": a.combat.state.snapshot() if a.combat != null else {},
		}
		if include_visual:
			row["wield"] = a.wield
		rows.append(row)
	return {
		"phase": m.phase,
		"time": snappedf(m.time, 0.0001),
		"outcome": String(m.stats.get("outcome", "")),
		"lus_dead": int(m.stats.get("lus_dead", 0)),
		"rom_dead": int(m.stats.get("rom_dead", 0)),
		"rng_state": m.rng.state,
		"projectiles": m._core_projectiles.size(),
		"agents": rows,
		"events": m.combat_event_log.size(),
		"events_hash": JSON.stringify(m.combat_event_log).sha256_text(),
	}


# ─────────── 1. CombatLocomotion (ported src/locomotion.js & src/ally.js oracles) ───────────

func _run_locomotion_checks() -> void:
	var v0 := Vector2.ZERO
	var v1 := CombatLocomotion.steer(v0, Vector2(0.0, 10.0), 12.0, 0.1)
	_check(is_equal_approx(v1.length(), 1.2), "locomotion/steer clamps acceleration to accel*dt", "len=%.3f" % v1.length())
	var v2 := CombatLocomotion.steer(Vector2(0.0, 1.0), Vector2(0.0, 1.5), 12.0, 0.1)
	_check(v2.is_equal_approx(Vector2(0.0, 1.5)), "locomotion/steer snaps cleanly when within max step")

	var u := _make_unit(1, &"lus", &"espadeiro", Vector2.ZERO, 0.0)
	var sp_fwd := CombatLocomotion.move_speed(u.profile, u.state, Vector2(0, 1), FighterIntent.Gait.WALK)
	var sp_lat := CombatLocomotion.move_speed(u.profile, u.state, Vector2(1, 0), FighterIntent.Gait.WALK)
	var sp_back := CombatLocomotion.move_speed(u.profile, u.state, Vector2(0, -1), FighterIntent.Gait.WALK)
	var sp_run := CombatLocomotion.move_speed(u.profile, u.state, Vector2(0, 1), FighterIntent.Gait.RUN)
	var sp_run_back := CombatLocomotion.move_speed(u.profile, u.state, Vector2(0, -1), FighterIntent.Gait.RUN)
	var sp_crouch := CombatLocomotion.move_speed(u.profile, u.state, Vector2(0, 1), FighterIntent.Gait.CROUCH)
	var sp_slope := CombatLocomotion.move_speed(u.profile, u.state, Vector2(0, 1), FighterIntent.Gait.RUN, 0.35, false)
	var sp_water := CombatLocomotion.move_speed(u.profile, u.state, Vector2(0, 1), FighterIntent.Gait.WALK, 0.0, true)
	_check(sp_run > sp_fwd and sp_fwd > sp_lat and sp_lat > sp_back and sp_crouch < sp_fwd and is_equal_approx(sp_run_back, sp_back),
		"locomotion/directional, sprint and crouch speed ordering",
		"run=%.2f fwd=%.2f lat=%.2f back=%.2f crouch=%.2f" % [sp_run, sp_fwd, sp_lat, sp_back, sp_crouch])
	_check(sp_slope < sp_run and sp_water < sp_fwd,
		"locomotion/uphill slope and water reduce speed symmetrically",
		"slope=%.2f water=%.2f" % [sp_slope, sp_water])

	u.state.phase = CombatState.Phase.WINDUP
	var sp_wind := CombatLocomotion.move_speed(u.profile, u.state, Vector2(0, 1), FighterIntent.Gait.WALK)
	u.state.phase = CombatState.Phase.RECOVER
	var sp_rec := CombatLocomotion.move_speed(u.profile, u.state, Vector2(0, 1), FighterIntent.Gait.WALK)
	u.state.phase = CombatState.Phase.STRIKE
	var sp_str := CombatLocomotion.move_speed(u.profile, u.state, Vector2(0, 1), FighterIntent.Gait.WALK)
	u.state.phase = CombatState.Phase.STAGGER
	var sp_stg := CombatLocomotion.move_speed(u.profile, u.state, Vector2(0, 1), FighterIntent.Gait.WALK)
	_check(sp_fwd > sp_wind and sp_wind > sp_rec and sp_rec > sp_str and sp_str > sp_stg,
		"locomotion/combat phase speed ordering (READY>WINDUP>RECOVER>STRIKE>STAGGER)")

	u.state.phase = CombatState.Phase.READY
	var cost_run := CombatLocomotion.sprint_stamina_cost(u.profile, u.state, FighterIntent.Gait.RUN, sp_run)
	var cost_walk := CombatLocomotion.sprint_stamina_cost(u.profile, u.state, FighterIntent.Gait.WALK, sp_fwd)
	_check(cost_run > 0.0 and cost_walk == 0.0, "locomotion/sprint drains stamina while walking does not")

	var yaw_strike := CombatLocomotion.turn_yaw(0.0, PI * 0.75, CombatState.Phase.STRIKE, 0.1)
	var yaw_wind := CombatLocomotion.turn_yaw(0.0, PI * 0.75, CombatState.Phase.WINDUP, 0.1)
	var yaw_ready := CombatLocomotion.turn_yaw(0.0, PI * 0.75, CombatState.Phase.READY, 0.1)
	_check(is_equal_approx(yaw_strike, 0.0) and yaw_wind > 0.0 and yaw_ready > yaw_wind,
		"locomotion/yaw locked during STRIKE and slower during WINDUP than READY")

	var spear: WeaponProfile = _weapons[&"spear"] as WeaponProfile
	var spear_prof: UnitCombatProfile = _units_db[&"lanceiro"] as UnitCombatProfile
	var gladius: WeaponProfile = _weapons[&"gladius"] as WeaponProfile
	var fw_wind := CombatLocomotion.footwork(2.0, CombatState.Phase.WINDUP, spear, spear_prof, true, false, 1.0)
	var fw_rec := CombatLocomotion.footwork(1.6, CombatState.Phase.RECOVER, spear, spear_prof, true, false, 1.0)
	var fw_close_spear := CombatLocomotion.footwork(0.95, CombatState.Phase.READY, spear, spear_prof, true, false, 1.0)
	var fw_outer := CombatLocomotion.footwork(3.2, CombatState.Phase.READY, gladius, u.profile, false, false, 1.0)
	_check(fw_wind.y > 0.0 and fw_rec.y < 0.0 and fw_close_spear.y < -1.5 and absf(fw_outer.x) > 1.0,
		"locomotion/footwork lunges on windup, backs on recovery/crowding and orbits outer ring")

	var grid := SpatialGrid.new(4.0)
	var ua := _make_unit(10, &"lus", &"espadeiro", Vector2(5.0, 5.0), 0.0)
	var ub := _make_unit(20, &"lus", &"espadeiro", Vector2(5.0, 5.0), 0.0)
	grid.insert(10, ua.state.position, ua)
	grid.insert(20, ub.state.position, ub)
	var sep_a := CombatLocomotion.symmetric_separation(10, &"lus", ua.state.position, grid)
	var sep_b := CombatLocomotion.symmetric_separation(20, &"lus", ub.state.position, grid)
	_check(sep_a.length() > 0.5 and sep_a.is_equal_approx(-sep_b),
		"locomotion/symmetric separation resolves exact overlap with opposite deterministic vectors")

	var r0_c := CombatLocomotion.centered_slot_offset(0, 3, 1.9, 1.8)
	var r0_l := CombatLocomotion.centered_slot_offset(1, 3, 1.9, 1.8)
	var r0_r := CombatLocomotion.centered_slot_offset(2, 3, 1.9, 1.8)
	var r1_c := CombatLocomotion.centered_slot_offset(3, 3, 1.9, 1.8)
	_check(is_equal_approx(r0_c.x, 0.0) and is_equal_approx(r1_c.x, 0.0) and is_equal_approx(r0_l.x, -r0_r.x) and r0_l.distance_to(r0_r) > 3.0 and r1_c.y < r0_c.y,
		"locomotion/centered_slot_offset keeps extra rows centered without diagonal skew")


# ─────────── 2. EngagementDirector & CombatAI (ported ai.test.mjs & missiles.test.mjs oracles) ───────────

func _run_director_and_ai_checks() -> void:
	var dir := EngagementDirector.new()
	var target := _make_unit(1, &"rom", &"legionario", Vector2(0.0, 0.0), PI) # facing -Z
	target.state.phase = CombatState.Phase.STAGGER # cap must hold even while staggered!
	var a1 := _make_unit(2, &"lus", &"espadeiro", Vector2(0.0, -1.6), 0.0)
	var a2 := _make_unit(3, &"lus", &"espadeiro", Vector2(0.4, -1.8), 0.0)
	var a3 := _make_unit(4, &"lus", &"espadeiro", Vector2(-0.5, -2.5), 0.0)
	var all_u: Array[CombatUnit] = [target, a1, a2, a3]
	var tmap := {2: 1, 3: 1, 4: 1}
	dir.refresh(all_u, tmap, _weapons, 1)
	var as1 := dir.get_assignment(2)
	var as2 := dir.get_assignment(3)
	var as3 := dir.get_assignment(4)
	var c1 := dir.try_claim_attack(2, 1, 1)
	var c2 := dir.try_claim_attack(3, 1, 1)
	_check(bool(as1["engaged"]) and bool(as2["engaged"]) and not bool(as3["engaged"]),
		"ai/director limits inner ring to 2 engaged slots and holds 3rd in outer ring")
	_check(bool(as2["is_flank_slot"]) and absf(float(as2["slot_deg"])) >= 75.0,
		"ai/director assigns 2nd attacker to flank/rear angle instead of frontal pile-on",
		"slot1=%.0f slot2=%.0f" % [float(as1["slot_deg"]), float(as2["slot_deg"])])
	_check(c1 and not c2,
		"ai/director caps concurrent attackers to 1 on Normal even when target is staggered")
	dir.refresh(all_u, tmap, _weapons, 2)
	var h1 := dir.try_claim_attack(2, 1, 2)
	var h2 := dir.try_claim_attack(3, 1, 2)
	var h3 := dir.try_claim_attack(4, 1, 2)
	_check(h1 and h2 and not h3, "ai/director allows 2 concurrent attackers on Hard")

	# Natural reaction delay: AI must NOT snap-block immediately at 0.03s of windup; reacts after >=0.20s.
	var ai := CombatAI.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var attacker := _make_unit(10, &"lus", &"espadeiro", Vector2(0.0, -1.5), 0.0)
	attacker.state.phase = CombatState.Phase.WINDUP
	attacker.state.attack_weapon_id = &"falcata"
	var defender := _make_unit(11, &"rom", &"legionario", Vector2(0.0, 0.0), PI)
	var pair: Array[CombatUnit] = [attacker, defender]
	var early_guard := false
	for _i in 3:
		var intent_e := ai.decide_unit(defender, pair, _weapons, null, rng, STEP, 2, {"target": attacker})
		if intent_e.guard:
			early_guard = true
	var reacted_guard := false
	for _i in 20:
		var intent_l := ai.decide_unit(defender, pair, _weapons, null, rng, STEP, 2, {"target": attacker})
		if intent_l.guard:
			reacted_guard = true
	_check(not early_guard and reacted_guard,
		"ai/natural reaction delay prevents instant 0-frame snap-block",
		"early=%s reacted=%s" % [str(early_guard), str(reacted_guard)])

	# Zero omniscient guard when attacker is far out of reach (> weapon reach + 1.15m).
	var ai_far := CombatAI.new()
	attacker.state.position = Vector2(0.0, -9.0)
	var far_guard := false
	for _i in 30:
		if ai_far.decide_unit(defender, pair, _weapons, null, rng, STEP, 2, {"target": attacker}).guard:
			far_guard = true
	_check(not far_guard, "ai/does not turtle against distant windup outside threat range")

	# Outer-ring waiting unit still guards when directly threatened by nearby windup.
	var ai_wait := CombatAI.new()
	var dir_wait := EngagementDirector.new()
	var wait_foe := _make_unit(12, &"rom", &"legionario", Vector2(0.0, 0.0), PI)
	wait_foe.state.phase = CombatState.Phase.WINDUP
	wait_foe.state.attack_weapon_id = &"falcata"
	a1.state.position = Vector2(1.4, -0.4)
	a2.state.position = Vector2(-1.4, -0.4)
	a3.state.position = Vector2(0.0, -2.5)
	a3.state.yaw = 0.0
	var wait_u: Array[CombatUnit] = [wait_foe, a1, a2, a3]
	dir_wait.refresh(wait_u, {2: 12, 3: 12, 4: 12}, _weapons, 1)
	var waiter_guarded := false
	for _i in 22:
		var wi := ai_wait.decide_unit(a3, wait_u, _weapons, dir_wait, rng, STEP, 2, {"target": wait_foe})
		if wi.guard:
			waiter_guarded = true
	var wa3 := dir_wait.get_assignment(4)
	_check(not wa3.is_empty() and not bool(wa3.get("engaged", true)) and waiter_guarded,
		"ai/outer-ring waiter still defends against nearby windup aimed at it",
		"assign=%s guarded=%s" % [str(wa3.get("engaged", "none")), str(waiter_guarded)])

	# No feints on Easy/Normal (tier < 2).
	var ai_nf := CombatAI.new()
	var swinger := _make_unit(30, &"lus", &"espadeiro", Vector2(0.0, -1.5), 0.0)
	swinger.state.phase = CombatState.Phase.WINDUP
	swinger.state.attack_weapon_id = &"falcata"
	var dummy := _make_unit(31, &"rom", &"legionario", Vector2(0.0, 0.0), PI)
	var nf_pair: Array[CombatUnit] = [swinger, dummy]
	var feinted_normal := false
	for _i in 120:
		if ai_nf.decide_unit(swinger, nf_pair, _weapons, null, rng, STEP, 1, {"target": dummy}).guard:
			feinted_normal = true
	_check(not feinted_normal, "ai/zero feints below Hard difficulty tier")

	# Exhausted fighter backs off and drops guard when out of active windup to recover stamina.
	var ai_st := CombatAI.new()
	var tired := _make_unit(40, &"lus", &"espadeiro", Vector2(0.0, -1.7), 0.0)
	tired.state.stamina = 10.0
	tired.state.exhausted = true
	var calm_foe := _make_unit(41, &"rom", &"legionario", Vector2(0.0, 0.0), PI)
	var ti := ai_st.decide_unit(tired, [tired, calm_foe] as Array[CombatUnit], _weapons, null, rng, STEP, 1, {"target": calm_foe})
	_check(ti.move_dir.y < -0.3 and not ti.guard and ti.action == FighterIntent.Action.NONE,
		"ai/exhausted fighter steps back unguarded instead of attacking to recover stamina")

	# Flanked-ally rescue priority (attackerOf).
	var ai_res := CombatAI.new()
	var rescuer := _make_unit(50, &"lus", &"espadeiro", Vector2(0.0, 0.0), 0.0)
	var ally := _make_unit(51, &"lus", &"lanceiro", Vector2(0.0, 4.0), 0.0) # facing +Z
	var flanker := _make_unit(52, &"rom", &"legionario", Vector2(0.0, 2.5), 0.0) # directly behind ally (REAR)
	var front_foe := _make_unit(53, &"rom", &"legionario", Vector2(2.4, 0.0), -PI * 0.5) # slightly closer horizontally
	ai_res.set_target(52, 51, rng)
	var picked := ai_res.pick_target(rescuer, [rescuer, ally, flanker, front_foe] as Array[CombatUnit], null, 20.0, rng)
	_check(picked != null and picked.state.entity_id == 52,
		"ai/prioritizes enemy flanking or rear-attacking an ally",
		"picked=%d" % (picked.state.entity_id if picked != null else -1))

	# Spearman doctrine: retreats on open ground inside min_reach; bashes when pressured; does NOT auto-swap on proximity alone.
	var ai_sp := CombatAI.new()
	var spear_u := _make_unit(60, &"lus", &"lanceiro", Vector2(0.0, -0.95), 0.0)
	var presser := _make_unit(61, &"rom", &"legionario", Vector2(0.0, 0.0), PI)
	var sp_pair: Array[CombatUnit] = [spear_u, presser]
	var swapped_open := false
	var backed_open := false
	for _i in 30:
		var si := ai_sp.decide_unit(spear_u, sp_pair, _weapons, null, rng, STEP, 1, {"target": presser, "velocity": Vector2(0.0, -1.0)})
		if si.move_dir.y < -0.5:
			backed_open = true
		if si.action == FighterIntent.Action.SWAP_WEAPON:
			swapped_open = true
	var bashed_pinned := false
	var swapped_before_bash := false
	for _i in 60:
		var si2 := ai_sp.decide_unit(spear_u, sp_pair, _weapons, null, rng, STEP, 1, {"target": presser, "velocity": Vector2.ZERO, "near_boundary": true})
		if si2.action == FighterIntent.Action.BASH:
			bashed_pinned = true
			break
		if si2.action == FighterIntent.Action.SWAP_WEAPON:
			swapped_before_bash = true
	_check(backed_open and not swapped_open and bashed_pinned and not swapped_before_bash,
		"ai/spearman backs off in open ground and shield-bashes when pinned without distance-only auto-swap",
		"back=%s swap_open=%s bash=%s swap_early=%s" % [str(backed_open), str(swapped_open), str(bashed_pinned), str(swapped_before_bash)])

	# Velite doctrine: friendly line-of-fire sidestep, throw on clear lane, kite on proximity, swap on ammo == 0.
	var ai_vel := CombatAI.new()
	var vel := _make_unit(70, &"rom", &"velite", Vector2(0.0, 0.0), 0.0)
	var blocker_ally := _make_unit(71, &"rom", &"legionario", Vector2(0.0, 6.0), 0.0)
	var enemy_far := _make_unit(72, &"lus", &"espadeiro", Vector2(0.0, 14.0), PI)
	var vi_blocked := FighterIntent.new()
	for _i in 45:
		vi_blocked = ai_vel.decide_unit(vel, [vel, blocker_ally, enemy_far] as Array[CombatUnit], _weapons, null, rng, STEP, 1, {"target": enemy_far})
	var lof_sidestepped := vi_blocked.action != FighterIntent.Action.THROW and absf(vi_blocked.move_dir.x) > 0.5
	blocker_ally.state.position = Vector2(5.0, 6.0)
	var threw_clear := false
	for _i in 15:
		if ai_vel.decide_unit(vel, [vel, blocker_ally, enemy_far] as Array[CombatUnit], _weapons, null, rng, STEP, 1, {"target": enemy_far}).action == FighterIntent.Action.THROW:
			threw_clear = true
			break
	enemy_far.state.position = Vector2(0.0, 6.5)
	var vi_kite := ai_vel.decide_unit(vel, [vel, blocker_ally, enemy_far] as Array[CombatUnit], _weapons, null, rng, STEP, 1, {"target": enemy_far}).copy()
	vel.state.ammo = 0
	var vi_swap := ai_vel.decide_unit(vel, [vel, blocker_ally, enemy_far] as Array[CombatUnit], _weapons, null, rng, STEP, 1, {"target": enemy_far}).copy()
	_check(lof_sidestepped and threw_clear and vi_kite.move_dir.y < -0.4 and vi_swap.action == FighterIntent.Action.SWAP_WEAPON,
		"ai/velite sidesteps friendly LOF, throws when clear, kites when closed and swaps to gladius at ammo=0",
		"lof=%s throw=%s kite=%.2f swap=%d" % [str(lof_sidestepped), str(threw_clear), vi_kite.move_dir.y, vi_swap.action])


# ─────────── 3. ScenarioConfig contract & atomic rejection ───────────

func _run_scenario_config_checks() -> void:
	var cfg := ScenarioConfig.load_json(SKIRMISH_PATH)
	_check(cfg != null and cfg.validate().is_empty(),
		"scenario/skirmish_3v3.json loads and passes schema validation",
		str(cfg.validate()) if cfg != null else "null")
	var counts := cfg.unit_counts_by_side() if cfg != null else {}
	_check(int(counts.get("lus", 0)) == 3 and int(counts.get("rom", 0)) == 3,
		"scenario/skirmish_3v3 declares 3 Lusitanians vs 3 Romans", str(counts))
	var rt := ScenarioConfig.from_dict(cfg.to_dict())
	_check(rt.validate().is_empty() and rt.id == cfg.id and rt.groups.size() == cfg.groups.size(),
		"scenario/to_dict -> from_dict roundtrip preserves validity")

	var bad := ScenarioConfig.from_dict({
		"schema_version": 99,
		"id": "",
		"mode": "bogus",
		"combat_mode": "unknown",
		"groups": [
			{"id": "dup", "side": "mars", "units": [{"archetype": "dragon", "count": 0}]},
			{"id": "dup", "side": "lus", "target_group": "missing", "units": [{"archetype": "espadeiro"}]},
		],
		"victory_conditions": [{"kind": "win_now"}],
	})
	var errs := bad.validate()
	_check(errs.size() >= 6, "scenario/invalid ScenarioConfig reports explicit validation errors", "count=%d" % errs.size())

	var m := _make_match()
	_check(m.start_scenario(cfg, 7), "scenario/Match.start_scenario returns true for valid config")
	var before := _snapshot_match(m)
	var rejected := m.start_scenario(bad, 99)
	var after := _snapshot_match(m)
	_check(not rejected and JSON.stringify(before) == JSON.stringify(after),
		"scenario/Match.start_scenario rejects invalid config with zero state mutation")
	m.free()


# ─────────── 4. Match core_cp5 single authority, parity, reach, flanks, stamina, buffer, projectiles ───────────

func _run_parity_actor(use_player: bool) -> Dictionary:
	var m := _make_match()
	m.record_combat_events = true
	var cfg := _two_fighter_cfg("espadeiro", "legionario", 1.65, "hold")
	m.start_scenario(cfg, 11)
	var att: Agent = m.lus[0].members[0]
	var def: Agent = m.rom[0].members[0]
	def.controller = AgentController.new()
	var pc: PlayerController = null
	if use_player:
		pc = PlayerController.new()
		pc.attach(att)
		pc.aim_yaw = 0.0
	else:
		att.controller = AgentController.new()
	for t in 140:
		def.combat.intent.reset()
		def.combat.intent.has_aim = true
		def.combat.intent.aim_yaw = PI
		if t >= 0 and t <= 30:
			def.combat.intent.guard = true
		if use_player:
			pc.attack_down = (t == 2 or t == 95)
			pc.block_down = false
			pc.move = Vector2.ZERO
			pc.aim_yaw = 0.0
		else:
			att.combat.intent.reset()
			att.combat.intent.has_aim = true
			att.combat.intent.aim_yaw = 0.0
			att.combat.intent.attack_hold = (t == 2 or t == 95)
			if t == 2 or t == 95:
				att.combat.intent.action = FighterIntent.Action.PRIMARY
		m._step(STEP)
	var snap := _snapshot_match(m)
	var pc_hits := int(pc.stats["hits"]) if pc != null else -1
	m.free()
	return {"snap": snap, "pc_hits": pc_hits}


func _run_match_core_and_parity_checks() -> void:
	var m_def := _make_match()
	m_def.start_new(1)
	_check(m_def.combat_mode == Match.COMBAT_MODE_LEGACY_CP4,
		"core/Match.start_new preserves legacy_cp4 default reference mode")
	m_def.free()

	var p_res := _run_parity_actor(true)
	var a_res := _run_parity_actor(false)
	_check(JSON.stringify(p_res["snap"]) == JSON.stringify(a_res["snap"]) and int(p_res["pc_hits"]) >= 1,
		"core/PlayerController and raw AI FighterIntent resolve identically inside Match",
		"events=%d pc_hits=%d" % [int((p_res["snap"] as Dictionary)["events"]), int(p_res["pc_hits"])])

	# Zero double damage: calling all legacy combat paths under core_cp5 must be blocked cleanly.
	var m_guard := _make_match()
	m_guard.start_scenario(_two_fighter_cfg("viriato", "legionario", 1.5, "hold"), 3)
	var vir: Agent = m_guard.lus[0].members[0]
	var leg: Agent = m_guard.rom[0].members[0]
	var pc := PlayerController.new()
	pc.attach(vir)
	var vir_hp0 := vir.hp
	var leg_hp0 := leg.hp
	m_guard.strike(vir, leg)
	m_guard.player_hit(vir, leg, 50.0, 1.2)
	m_guard.javelin_hit(vir, leg, leg.position)
	m_guard.throw_javelin(vir, vir.position + Vector3(0, 1.5, 0), Vector3(0, 0, 20))
	vir.attack(leg)
	pc.receive(leg, 40.0)
	_check(vir.hp == vir_hp0 and leg.hp == leg_hp0 and int(m_guard.stats.get("legacy_path_guarded", 0)) == 6 and m_guard.javelins.is_empty(),
		"core/all legacy combat/damage hooks are blocked in core_cp5 (no duplicate damage)",
		"guarded=%d" % int(m_guard.stats.get("legacy_path_guarded", 0)))
	m_guard.free()

	# Differential weapon reach inside Match (at 2.40m, spear lands while gladius and falcata miss).
	var reach_hits := {}
	for entry: Array in [["lanceiro", "spear"], ["espadeiro", "falcata"], ["legionario", "gladius"]]:
		var m_r := _make_match()
		m_r.record_combat_events = true
		var is_rom := String(entry[0]) == "legionario"
		m_r.start_scenario(_two_fighter_cfg("espadeiro" if is_rom else String(entry[0]), String(entry[0]) if is_rom else "legionario", 2.40, "hold"), 2)
		var att: Agent = m_r.rom[0].members[0] if is_rom else m_r.lus[0].members[0]
		var def: Agent = m_r.lus[0].members[0] if is_rom else m_r.rom[0].members[0]
		att.controller = AgentController.new()
		def.controller = AgentController.new()
		var hp0 := def.hp
		for t in 55:
			att.combat.intent.reset()
			att.combat.intent.has_aim = true
			att.combat.intent.aim_yaw = PI if is_rom else 0.0
			if t == 1:
				att.combat.intent.action = FighterIntent.Action.PRIMARY
			def.combat.intent.reset()
			m_r._step(STEP)
		reach_hits[String(entry[1])] = def.hp < hp0
		m_r.free()
	_check(bool(reach_hits["spear"]) and not bool(reach_hits["falcata"]) and not bool(reach_hits["gladius"]),
		"core/differential weapon reach in Match at 2.40m (spear hits, falcata/gladius miss)", str(reach_hits))

	# Frontal block vs flank (1.5x) and rear (2.0x) damage inside Match (with defender guarding).
	var zone_dmg := {}
	for zcase: Array in [["front", PI], ["flank", PI * 0.5], ["rear", 0.0]]:
		var m_z := _make_match()
		m_z.start_scenario(_two_fighter_cfg("espadeiro", "legionario", 1.65, "hold"), 4)
		var att: Agent = m_z.lus[0].members[0]
		var def: Agent = m_z.rom[0].members[0]
		att.controller = AgentController.new()
		def.controller = AgentController.new()
		var dyaw := float(zcase[1])
		def.yaw = dyaw
		def.rotation.y = dyaw
		var hp0 := def.hp
		for t in 45:
			att.combat.intent.reset()
			att.combat.intent.has_aim = true
			att.combat.intent.aim_yaw = 0.0
			if t == 16: # past experimental 0.18s parry window so front is a clean block
				att.combat.intent.action = FighterIntent.Action.PRIMARY
			def.combat.intent.reset()
			def.combat.intent.has_aim = true
			def.combat.intent.aim_yaw = dyaw
			def.combat.intent.guard = true
			m_z._step(STEP)
		zone_dmg[String(zcase[0])] = hp0 - def.hp
		m_z.free()
	_check(is_equal_approx(float(zone_dmg["front"]), 0.0) and float(zone_dmg["rear"]) > float(zone_dmg["flank"]) and float(zone_dmg["flank"]) > 0.0,
		"core/frontal guard blocks while flank and rear deal escalating damage in Match", str(zone_dmg))

	# Simultaneous strikes inside Match land symmetrically on the same tick.
	var m_sim := _make_match()
	m_sim.record_combat_events = true
	m_sim.start_scenario(_two_fighter_cfg("espadeiro", "espadeiro", 1.65, "hold"), 6)
	var s1: Agent = m_sim.lus[0].members[0]
	var s2: Agent = m_sim.rom[0].members[0]
	s1.controller = AgentController.new()
	s2.controller = AgentController.new()
	s1.hp = 20.0; s1.max_hp = 20.0
	s2.hp = 20.0; s2.max_hp = 20.0
	for t in 45:
		s1.combat.intent.reset(); s1.combat.intent.has_aim = true; s1.combat.intent.aim_yaw = 0.0
		s2.combat.intent.reset(); s2.combat.intent.has_aim = true; s2.combat.intent.aim_yaw = PI
		if t == 1:
			s1.combat.intent.action = FighterIntent.Action.PRIMARY
			s2.combat.intent.action = FighterIntent.Action.PRIMARY
		m_sim._step(STEP)
	_check(not s1.alive and not s2.alive and m_sim.phase == "end" and String(m_sim.stats["outcome"]) == ScenarioConfig.OUTCOME_DRAW,
		"core/simultaneous lethal strikes kill both fighters and end Match as explicit draw",
		"outcome=%s" % String(m_sim.stats.get("outcome", "")))
	m_sim.free()

	# Stamina drains while sprinting and recovers at rest in Match core_cp5.
	var m_st := _make_match()
	m_st.start_scenario(_two_fighter_cfg("viriato", "legionario", 18.0, "hold"), 8)
	var runner: Agent = m_st.lus[0].members[0]
	var still_rom: Agent = m_st.rom[0].members[0]
	still_rom.controller = AgentController.new()
	var rpc := PlayerController.new()
	rpc.attach(runner)
	for _i in 60:
		rpc.move = Vector2(1.0, 0.0)
		rpc.run = true
		rpc.aim_yaw = PI * 0.5
		m_st._step(STEP)
	var after_sprint := runner.combat.state.stamina
	for _i in 90:
		rpc.move = Vector2.ZERO
		rpc.run = false
		m_st._step(STEP)
	var after_rest := runner.combat.state.stamina
	_check(after_sprint < 92.0 and after_rest > after_sprint + 8.0,
		"core/sprint drains stamina and standing still recovers it via CombatFSM",
		"sprint=%.1f rest=%.1f" % [after_sprint, after_rest])
	m_st.free()

	# Bounded PlayerController input buffer: tap 0.08s before READY fires; tap 0.35s before READY expires.
	var m_buf := _make_match()
	m_buf.start_scenario(_two_fighter_cfg("viriato", "legionario", 8.0, "hold"), 9)
	var hero: Agent = m_buf.lus[0].members[0]
	m_buf.rom[0].members[0].controller = AgentController.new()
	var bpc := PlayerController.new()
	bpc.attach(hero)
	bpc.aim_yaw = 0.0
	bpc.attack_down = true
	m_buf._step(STEP)
	bpc.attack_down = false
	var first_id := hero.combat.state.attack_id
	while hero.combat.state.phase != CombatState.Phase.RECOVER:
		m_buf._step(STEP)
	var total_s := float(hero.combat.state.active_timing["total_s"])
	while total_s - hero.combat.state.action_t > 0.08:
		m_buf._step(STEP)
	bpc.attack_down = true
	m_buf._step(STEP)
	bpc.attack_down = false
	for _i in 10:
		m_buf._step(STEP)
	var buffered_fired := hero.combat.state.attack_id == first_id + 1
	# Now tap immediately on early WINDUP (> 0.30s before READY) and ensure it expires instead of chaining a 3rd swing.
	var second_id := hero.combat.state.attack_id
	bpc.attack_down = true
	m_buf._step(STEP)
	bpc.attack_down = false
	for _i in 50:
		m_buf._step(STEP)
	var stale_expired := hero.combat.state.attack_id == second_id
	_check(buffered_fired and stale_expired,
		"core/PlayerController input buffer fires timely click (0.08s) and expires stale click",
		"fired=%s expired=%s ids=%d->%d" % [str(buffered_fired), str(stale_expired), first_id, hero.combat.state.attack_id])
	m_buf.free()

	# Core swept projectile from velite resolves via CombatResolver and hits enemy Lusitanian (not player-only).
	var m_prj := _make_match()
	m_prj.record_combat_events = true
	m_prj.start_scenario(_two_fighter_cfg("espadeiro", "velite", 10.0, "hold"), 10)
	var tgt_e: Agent = m_prj.lus[0].members[0]
	var vel_a: Agent = m_prj.rom[0].members[0]
	tgt_e.controller = AgentController.new()
	vel_a.controller = AgentController.new()
	var hp_e0 := tgt_e.hp
	var released := false
	for t in 100:
		tgt_e.combat.intent.reset()
		vel_a.combat.intent.reset()
		vel_a.combat.intent.has_aim = true
		vel_a.combat.intent.aim_yaw = PI
		vel_a.combat.intent.target_id = tgt_e.sim_id
		if t == 1:
			vel_a.combat.intent.action = FighterIntent.Action.THROW
		m_prj._step(STEP)
		if vel_a.ammo < 3:
			released = true
	var saw_proj_ev := m_prj.combat_event_log.any(func(e: Dictionary) -> bool: return String(e["type"]) == "PROJECTILE_RELEASED")
	_check(released and saw_proj_ev and tgt_e.hp < hp_e0,
		"core/velite swept projectile launches on PROJECTILE_RELEASED and hits ally via CombatResolver",
		"ammo=%d hp=%.1f->%.1f" % [vel_a.ammo, hp_e0, tgt_e.hp])
	m_prj.free()


# ─────────── 5. PresentationBridge (all 7 channels + read-only simulation independence) ───────────

func _run_presentation_bridge_checks() -> void:
	var m := _make_match()
	var cfg := _two_fighter_cfg("lanceiro", "legionario", 1.80, "hold")
	m.start_scenario(cfg, 12)
	var sp: Agent = m.lus[0].members[0]
	var lg: Agent = m.rom[0].members[0]
	sp.controller = AgentController.new()
	lg.controller = AgentController.new()
	var pb := m.presentation_bridge
	_check(not PresentationBridge.VISUAL_SYNC_APPROVED,
		"presentation/VISUAL_SYNC_APPROVED remains false pending local private-clip measurement")

	# 1-2. Guard + block
	for t in 55:
		sp.combat.intent.reset(); sp.combat.intent.has_aim = true; sp.combat.intent.aim_yaw = 0.0
		lg.combat.intent.reset(); lg.combat.intent.has_aim = true; lg.combat.intent.aim_yaw = PI
		lg.combat.intent.guard = true
		if t == 18:
			sp.combat.intent.action = FighterIntent.Action.PRIMARY
		m._step(STEP)

	# 3. Weapon swap (wait until spear recovery finishes, then swap spear -> falcata via explicit intent)
	var guard_wait := 0
	while sp.combat.state.phase != CombatState.Phase.READY and guard_wait < 120:
		sp.combat.intent.reset(); lg.combat.intent.reset()
		m._step(STEP)
		guard_wait += 1
	for t in 30:
		sp.combat.intent.reset(); lg.combat.intent.reset()
		if t == 1:
			sp.combat.intent.action = FighterIntent.Action.SWAP_WEAPON
		m._step(STEP)
	var swapped_ok := sp.combat.state.active_weapon_id == &"falcata"

	# 4-5. Interrupt (hit during windup) + hit
	lg.position = sp.position + Vector3(0.0, 0.0, 1.55)
	m.sync_spatial_grid()
	for t in 40:
		sp.combat.intent.reset(); sp.combat.intent.has_aim = true; sp.combat.intent.aim_yaw = 0.0
		lg.combat.intent.reset(); lg.combat.intent.has_aim = true; lg.combat.intent.aim_yaw = PI
		if t == 1:
			sp.combat.intent.action = FighterIntent.Action.PRIMARY
		if t == 8:
			lg.combat.intent.action = FighterIntent.Action.PRIMARY
		m._step(STEP)

	# 6. Death with attacker-relative direction
	lg.hp = 10.0
	for t in 100:
		sp.combat.intent.reset(); sp.combat.intent.has_aim = true; sp.combat.intent.aim_yaw = 0.0
		lg.combat.intent.reset()
		if t == 20 or t == 65:
			sp.combat.intent.action = FighterIntent.Action.PRIMARY
		m._step(STEP)

	var all_seven := true
	for ch: String in ["attack", "guard", "block", "interrupt", "hit", "death", "weapon_swap"]:
		if int(pb.channel_counts.get(ch, 0)) <= 0:
			all_seven = false
	_check(all_seven and swapped_ok,
		"presentation/PresentationBridge records all 7 combat channels (attack, guard, block, interrupt, hit, death, swap)",
		str(pb.channel_counts))
	_check(not pb.provisional_events.is_empty(),
		"presentation/explicitly tags provisional cues while private clips are absent",
		"provisional=%d" % pb.provisional_events.size())
	var death_dir := (lg.p2() - lg.core_death_from).normalized()
	_check(not lg.alive and death_dir.y > 0.5,
		"presentation/death knockback origin comes from attacking combatant",
		"dir=(%.2f,%.2f)" % [death_dir.x, death_dir.y])
	m.free()

	# Read-only guarantee: disabling PresentationBridge produces byte-identical simulation snapshot/events.
	var sk := ScenarioConfig.load_json(SKIRMISH_PATH)
	var m_on := _make_match(); m_on.record_combat_events = true; m_on.presentation_bridge.enabled = true
	m_on.start_scenario(sk, 2)
	var m_off := _make_match(); m_off.record_combat_events = true; m_off.presentation_bridge.enabled = false
	m_off.start_scenario(sk, 2)
	for _i in 360:
		m_on._step(STEP)
		m_off._step(STEP)
	var s_on := JSON.stringify(_snapshot_match(m_on, false))
	var s_off := JSON.stringify(_snapshot_match(m_off, false))
	_check(s_on == s_off,
		"presentation/enabling or disabling PresentationBridge does not alter simulation trace",
		"" if s_on == s_off else "hash_on=%s hash_off=%s" % [s_on.sha256_text().left(12), s_off.sha256_text().left(12)])
	m_on.free()
	m_off.free()


# ─────────── 6. Full 3v3 Skirmish end-to-end (composition, control, determinism, FPS invariance, crowding, multi-seed, restart) ───────────

func _simulate_skirmish(cfg: ScenarioConfig, seed_v: int, frame_dts: Array[float], max_ticks: int = 7200) -> Dictionary:
	var m := _make_match()
	m.record_combat_events = true
	m.start_scenario(cfg, seed_v)
	var severe_crowd_samples := 0
	var total_pair_samples := 0
	var min_pair_dist := INF
	var had_nan := false
	var fi := 0
	var sim_ticks_done := 0
	while m.phase == "battle" and sim_ticks_done < max_ticks:
		var dt_f := frame_dts[fi % frame_dts.size()]
		fi += 1
		var before_idx := m._step_index
		m._process(dt_f)
		sim_ticks_done = m._step_index
		if sim_ticks_done != before_idx and sim_ticks_done % 6 == 0:
			for i in m.agents.size():
				var a := m.agents[i]
				if not a.alive or a.gone:
					continue
				if is_nan(a.position.x) or is_nan(a.position.z) or is_nan(a.hp):
					had_nan = true
				for j in range(i + 1, m.agents.size()):
					var b := m.agents[j]
					if not b.alive or b.gone:
						continue
					var d := a.p2().distance_to(b.p2())
					total_pair_samples += 1
					min_pair_dist = minf(min_pair_dist, d)
					if d < 0.45:
						severe_crowd_samples += 1
	var snap := _snapshot_match(m)
	var lus_cons := m.lus_on_field() + int(m.stats["lus_dead"]) + int(m.stats["men_out"]) == int(m.stats["lus_total"])
	var rom_cons := m.rom_on_field() + int(m.stats["rom_dead"]) + int(m.stats["rom_escaped"]) == int(m.stats["rom_total"])
	var guarded := int(m.stats.get("legacy_path_guarded", 0))
	m.free()
	return {
		"snap": snap,
		"severe_crowd": severe_crowd_samples,
		"pair_samples": total_pair_samples,
		"min_dist": min_pair_dist,
		"had_nan": had_nan,
		"conserved": lus_cons and rom_cons,
		"guarded": guarded,
	}


func _run_skirmish_3v3_checks() -> void:
	var cfg := ScenarioConfig.load_json(SKIRMISH_PATH)

	# Composition & weapon identity check.
	var m_c := _make_match()
	m_c.start_scenario(cfg, 1)
	var lus_ids: Array[String] = []
	var rom_ids: Array[String] = []
	var spear_kept := false
	for a: Agent in m_c.agents:
		var pid := String(a.combat.profile.id)
		if a.side == "lus":
			lus_ids.append(pid)
			if pid == "lanceiro" and a.combat.state.active_weapon_id == &"spear":
				spear_kept = true
		else:
			rom_ids.append(pid)
	lus_ids.sort()
	rom_ids.sort()
	_check(lus_ids == ["espadeiro", "lanceiro", "viriato"] and rom_ids == ["legionario", "legionario", "velite"] and spear_kept,
		"skirmish_3v3/spawns exact 3v3 roster (viriato, espadeiro, lanceiro vs 2 legionarios, velite)",
		"lus=%s rom=%s" % [str(lus_ids), str(rom_ids)])

	# Direct PlayerController takeover of Viriato + squad order to allies on the same Match.
	var hero: Agent = m_c.lus[0].members[0]
	var pc := PlayerController.new()
	pc.attach(hero)
	m_c.lus[0].order = "follow"
	m_c.lus[0].follow_hero = hero
	var h0 := hero.p2()
	pc.move = Vector2(0.0, 1.0)
	pc.run = true
	pc.aim_yaw = 0.0
	for _i in 30:
		m_c._step(STEP)
	var hero_moved := hero.p2().distance_to(h0) > 1.0
	pc.detach()
	_check(hero_moved and hero.controller is AIController and m_c.boulders.is_empty() and m_c.cart == null,
		"skirmish_3v3/supports direct Viriato control toggle, ally squad follow and zero ambush props")
	m_c.free()

	# Determinism across independent runs with equal seed.
	var d1 := _simulate_skirmish(cfg, 1, [STEP])
	var d2 := _simulate_skirmish(cfg, 1, [STEP])
	_check(JSON.stringify(d1["snap"]) == JSON.stringify(d2["snap"]),
		"skirmish_3v3/deterministic across separate runs with identical seed",
		"outcome=%s t=%.1fs events=%d" % [String(d1["snap"]["outcome"]), float(d1["snap"]["time"]), int(d1["snap"]["events"])])

	# Frame-rate independence (60 Hz vs 30 Hz vs mixed 1/60 + 2/60 + 3/60 steps).
	var f30 := _simulate_skirmish(cfg, 1, [STEP * 2.0])
	var fmix := _simulate_skirmish(cfg, 1, [STEP, STEP * 3.0, STEP * 2.0])
	_check(JSON.stringify(d1["snap"]) == JSON.stringify(f30["snap"]) and JSON.stringify(d1["snap"]) == JSON.stringify(fmix["snap"]),
		"skirmish_3v3/frame-rate independent across 60Hz, 30Hz and mixed variable deltas")

	# Multi-seed completion, manpower conservation, zero NaNs, zero legacy fallback, and anti-crowding.
	var outcomes: Array[String] = []
	var all_finished := true
	var all_conserved := true
	var any_nan := false
	var any_legacy := false
	var crowd_ratio_max := 0.0
	var min_d_all := INF
	for s in [1, 2, 3, 4, 5, 6]:
		var run_res := d1 if s == 1 else _simulate_skirmish(cfg, s, [STEP])
		var sn: Dictionary = run_res["snap"] as Dictionary
		var oc := String(sn["outcome"])
		outcomes.append("s%d:%s@%.0fs" % [s, oc, float(sn["time"])])
		if String(sn["phase"]) != "end" or not (oc in [ScenarioConfig.OUTCOME_VICTORY, ScenarioConfig.OUTCOME_DEFEAT, ScenarioConfig.OUTCOME_DRAW]):
			all_finished = false
		if not bool(run_res["conserved"]):
			all_conserved = false
		if bool(run_res["had_nan"]):
			any_nan = true
		if int(run_res["guarded"]) != 0:
			any_legacy = true
		var ps := maxi(1, int(run_res["pair_samples"]))
		crowd_ratio_max = maxf(crowd_ratio_max, float(run_res["severe_crowd"]) / float(ps))
		min_d_all = minf(min_d_all, float(run_res["min_dist"]))
	_check(all_finished and all_conserved and not any_nan and not any_legacy,
		"skirmish_3v3/concludes decisively across seeds 1-6 with manpower conservation and zero NaNs",
		" ".join(outcomes))
	_check(crowd_ratio_max <= 0.02 and min_d_all >= 0.30,
		"skirmish_3v3/avoids excessive soldier crowding across seeds 1-6",
		"max_severe_ratio=%.4f min_dist=%.2fm" % [crowd_ratio_max, min_d_all])

	# Same-Match restart with identical seed leaves zero residual state.
	var m_rst := _make_match()
	m_rst.record_combat_events = true
	m_rst.start_scenario(cfg, 3)
	var init_a := _snapshot_match(m_rst)
	for _i in 900:
		if m_rst.phase != "battle":
			break
		m_rst._step(STEP)
	var end_a := _snapshot_match(m_rst)
	m_rst.start_scenario(cfg, 3)
	var init_b := _snapshot_match(m_rst)
	for _i in 900:
		if m_rst.phase != "battle":
			break
		m_rst._step(STEP)
	var end_b := _snapshot_match(m_rst)
	_check(JSON.stringify(init_a) == JSON.stringify(init_b) and JSON.stringify(end_a) == JSON.stringify(end_b),
		"skirmish_3v3/same-Match restart with same seed produces byte-identical initial and battle states",
		"agents=%d events=%d" % [m_rst.agents.size(), int(end_b["events"])])
	m_rst.free()
