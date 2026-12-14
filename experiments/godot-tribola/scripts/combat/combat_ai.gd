class_name CombatAI
extends RefCounted
## Unified, deterministic combat AI shared symmetrically by both Lusitanian allies (and autonomous Viriato)
## and Roman units under core_cp5. Emits FighterIntent strictly from observable CombatState/profile data:
## - No omniscient reads of player raw inputs or hidden squads.
## - Natural per-threat windup reaction delay before rolling guard.
## - Frozen per-decision-tick RNG rolls (never re-rolled per frame).
## - Role awareness: spearman keeps distance, guards and bashes before considering a cornered secondary swap;
##   velite/slinger kites with hysteresis, checks friendly line of fire, and swaps explicitly when ammo hits 0.
## - Flanked-ally rescue priority adapted from legacy src/tactical/proto/roman-stub.js.

const BLOCK_CHANCE: PackedFloat32Array = [0.35, 0.62, 0.85]
const DODGE_CHANCE: PackedFloat32Array = [0.0, 0.30, 0.45]
const FEINT_CHANCE: PackedFloat32Array = [0.0, 0.0, 0.15]
const REACT_DELAY_S: PackedFloat32Array = [0.26, 0.20, 0.15]
const DECISION_INTERVAL_S := 0.24

const VISION_RANGE_M := 36.0
const VELITE_KITE_IN_M := 8.5
const VELITE_KITE_OUT_M := 13.0
const RANGED_MIN_M := 4.5
const FRIENDLY_LOF_RADIUS_M := 0.78
const TURTLE_GUARD_BASH_S := 0.45
const SPEAR_BASH_PRESSURE_S := 0.70
const SPEAR_CORNERED_SWAP_S := 3.20

var _mem: Dictionary = {} # entity_id -> Dictionary state
## attacker entity_id -> defender entity_id, kept in step with _mem[..]["target_id"] by set_target (its only writer), so
## pick_target no longer rebuilds it from every unit's memory on every call.
var _targets: Dictionary = {}


func reset() -> void:
	_mem.clear()
	_targets.clear()


func clear_unit(entity_id: int) -> void:
	_mem.erase(entity_id)
	_targets.erase(entity_id)


func current_targets() -> Dictionary:
	return _targets.duplicate()


func set_target(entity_id: int, target_id: int, rng: RandomNumberGenerator = null) -> void:
	var m := _ensure_mem(entity_id, rng)
	if int(m["target_id"]) != target_id:
		m["target_id"] = target_id
		m["target_guard_t"] = 0.0
		if target_id >= 0:
			_targets[entity_id] = target_id
		else:
			_targets.erase(entity_id)


func _ensure_mem(entity_id: int, rng: RandomNumberGenerator = null) -> Dictionary:
	if not _mem.has(entity_id):
		var stagger := rng.randf_range(0.0, DECISION_INTERVAL_S) if rng != null else float(entity_id % 5) * 0.04
		_mem[entity_id] = {
			"decide_t": stagger,
			"strafe_sign": 1.0 if (entity_id % 2 == 0) else -1.0,
			"dodge_back": false,
			"guard_roll_ok": false,
			"want_attack": false,
			"want_bash": false,
			"want_feint": false,
			"target_id": -1,
			"target_guard_t": 0.0,
			"recovering_stamina": false,
			"kiting": false,
			"close_pressure_t": 0.0,
			"spear_tried_defense": false,
			"threat_seen_t": {},
			"threat_rolled": {},
			"ranged_cd_t": 0.35 + stagger,
		}
	return _mem[entity_id] as Dictionary


## Picks the best visible hostile unit using distance, stickiness hysteresis, slot congestion and flanked-ally rescue.
func pick_target(unit: CombatUnit, all_units: Array[CombatUnit], director: EngagementDirector,
		max_range: float = VISION_RANGE_M, rng: RandomNumberGenerator = null,
		visible_check: Callable = Callable(), prefer_ids: Dictionary = {}) -> CombatUnit:
	var st := unit.state
	var mem := _ensure_mem(st.entity_id, rng)
	var prev_id: int = int(mem["target_id"])
	var tmap := _targets
	var by_id: Dictionary = {}   # built on first use: most candidates never reach the flank rescue below

	var best: CombatUnit = null
	var best_score := INF
	for cand: CombatUnit in all_units:
		if cand == null or not cand.state.alive or cand.state.side == st.side or cand.state.entity_id == st.entity_id:
			continue
		var dist := st.position.distance_to(cand.state.position)
		if dist > max_range:
			continue
		var score := dist
		if cand.state.entity_id == prev_id:
			score *= 0.68 # target stickiness prevents crowd dithering
		if not prefer_ids.is_empty() and prefer_ids.has(cand.state.entity_id):
			score *= 0.78
		# Perf (exact): the busy count only adds and the flank rescue takes at most 2.4 off, so a candidate whose best
		# possible score still loses to `best` cannot win or tie. The line-of-sight test (the costly part) is skipped.
		if score - 2.4 > best_score + 0.001:
			continue
		if visible_check.is_valid() and not bool(visible_check.call(st.entity_id, cand.state.entity_id)):
			continue
		if director != null:
			var busy := director.attacker_count(cand.state.entity_id, st.entity_id, tmap)
			score += float(busy) * 2.8
		# Flanked-ally rescue bonus (adapted from legacy src/tactical/proto/roman-stub.js attackerOf).
		var foe_tid: int = int(tmap.get(cand.state.entity_id, -1))
		if foe_tid >= 0 and foe_tid != st.entity_id and by_id.is_empty():
			for u: CombatUnit in all_units:
				if u != null and u.state.alive:
					by_id[u.state.entity_id] = u
		if foe_tid >= 0 and foe_tid != st.entity_id and by_id.has(foe_tid):
			var ally_u: CombatUnit = by_id[foe_tid] as CombatUnit
			if ally_u.state.side == st.side:
				var ang := CombatResolver.angle_from_facing_deg(ally_u.state.yaw, ally_u.state.position, cand.state.position)
				var zone := CombatResolver.facing_zone(ang, ally_u.profile)
				if zone != CombatState.FacingZone.FRONT:
					score -= 2.4 if zone == CombatState.FacingZone.REAR else 1.5
		if score < best_score or (is_equal_approx(score, best_score) and (best == null or cand.state.entity_id < best.state.entity_id)):
			best_score = score
			best = cand
	set_target(st.entity_id, best.state.entity_id if best != null else -1, rng)
	return best


## Computes FighterIntent for a single living combatant against observable unit states.
func decide_unit(unit: CombatUnit, all_units: Array[CombatUnit], weapons: Dictionary,
		director: EngagementDirector, rng: RandomNumberGenerator, dt: float,
		difficulty: int = 1, options: Dictionary = {}) -> FighterIntent:
	var st := unit.state
	var prof := unit.profile
	var intent := unit.intent
	intent.reset()
	if not st.alive or st.phase == CombatState.Phase.DEAD:
		return intent

	var tier := clampi(difficulty, 0, 2)
	var mem := _ensure_mem(st.entity_id, rng)
	var visible_check: Callable = options.get("visible_check", Callable()) as Callable
	if visible_check.is_valid():
		# Perf (exact): positions do not move inside this call, so each foe is traced once for both passes below.
		var raw_check := visible_check
		var seen_memo: Dictionary = {}
		visible_check = func(observer_id: int, foe_id: int) -> bool:
			if not seen_memo.has(foe_id):
				seen_memo[foe_id] = bool(raw_check.call(observer_id, foe_id))
			return seen_memo[foe_id]
	var arena_edge_near: bool = bool(options.get("near_boundary", false))
	var velocity: Vector2 = options.get("velocity", Vector2.ZERO) as Vector2
	var forced_target: CombatUnit = options.get("target", null) as CombatUnit
	var max_range: float = float(options.get("max_range", VISION_RANGE_M))

	var weapon: WeaponProfile = weapons.get(st.active_weapon_id) as WeaponProfile
	var secondary: WeaponProfile = weapons.get(st.secondary_weapon_id) as WeaponProfile if not st.secondary_weapon_id.is_empty() else null
	var is_ranged := weapon != null and weapon.is_ranged
	var is_polearm := weapon != null and weapon.is_polearm

	mem["ranged_cd_t"] = maxf(0.0, float(mem["ranged_cd_t"]) - dt)
	mem["decide_t"] = float(mem["decide_t"]) - dt
	var rolled_now := false
	if float(mem["decide_t"]) <= 0.0:
		rolled_now = true
		mem["decide_t"] = DECISION_INTERVAL_S + (rng.randf_range(-0.03, 0.04) if rng != null else 0.0)
		if rng != null and rng.randf() < 0.25:
			mem["strafe_sign"] = -float(mem["strafe_sign"])
		mem["dodge_back"] = false
		mem["want_feint"] = false

	# Stamina recovery hysteresis so exhausted/winded fighters breathe before swinging again.
	var recovering: bool = bool(mem["recovering_stamina"])
	if st.exhausted or st.stamina < prof.stamina_low_threshold * 0.72:
		recovering = true
	elif recovering and not st.exhausted and st.stamina >= minf(prof.stamina_max * 0.85, prof.stamina_low_threshold + 18.0):
		recovering = false
	mem["recovering_stamina"] = recovering

	# Track visible melee threats winding up within reaction range (no zero-latency snap blocking).
	var react_delay := REACT_DELAY_S[tier]
	var threat_seen: Dictionary = mem["threat_seen_t"] as Dictionary
	var threat_rolled: Dictionary = mem["threat_rolled"] as Dictionary
	var active_threats: Dictionary = {}
	var imminent_threat: CombatUnit = null
	var imminent_dist := INF
	var nearest_foe: CombatUnit = null
	var nearest_foe_dist := INF
	var allied_melee_count := 0

	for other: CombatUnit in all_units:
		if other == null or not other.state.alive or other.state.entity_id == st.entity_id:
			continue
		if other.state.side == st.side:
			var ow: WeaponProfile = weapons.get(other.state.active_weapon_id) as WeaponProfile
			if ow == null or not ow.is_ranged:
				allied_melee_count += 1
			continue
		var d := st.position.distance_to(other.state.position)
		if d > max_range:
			continue
		var nearer := d < nearest_foe_dist or (is_equal_approx(d, nearest_foe_dist) and (nearest_foe == null or other.state.entity_id < nearest_foe.state.entity_id))
		var foe_w: WeaponProfile = weapons.get(other.state.attack_weapon_id) as WeaponProfile
		if foe_w == null:
			foe_w = weapons.get(other.state.active_weapon_id) as WeaponProfile
		var threat_reach := (foe_w.max_reach if foe_w != null else 2.0) + 1.15
		var foe_winding := other.state.phase in [CombatState.Phase.WINDUP, CombatState.Phase.STRIKE] and (foe_w == null or not foe_w.is_ranged)
		# Perf (exact): a foe that is neither the nearest so far nor a winding threat changes nothing below, seen or not.
		if not nearer and not (foe_winding and d <= threat_reach):
			continue
		if visible_check.is_valid() and not bool(visible_check.call(st.entity_id, other.state.entity_id)):
			continue
		if nearer:
			nearest_foe_dist = d
			nearest_foe = other
		if foe_winding and d <= threat_reach:
			var facing_us := CombatResolver.angle_from_facing_deg(other.state.yaw, other.state.position, st.position) <= (foe_w.half_arc_deg + 25.0 if foe_w != null else 85.0)
			if facing_us:
				var oid := other.state.entity_id
				active_threats[oid] = true
				var seen := float(threat_seen.get(oid, 0.0)) + dt
				threat_seen[oid] = seen
				if seen >= react_delay and not threat_rolled.has(oid):
					var b_chance := BLOCK_CHANCE[tier] * (0.75 if recovering else 1.0)
					var roll_b := rng.randf() < b_chance if rng != null else (tier >= 1)
					var roll_d := rng.randf() < DODGE_CHANCE[tier] if rng != null else false
					threat_rolled[oid] = {"block": roll_b, "dodge": roll_d}
				if seen >= react_delay and d < imminent_dist:
					imminent_dist = d
					imminent_threat = other

	for old_id: Variant in threat_seen.keys():
		if not active_threats.has(old_id):
			threat_seen.erase(old_id)
			threat_rolled.erase(old_id)

	var target: CombatUnit = forced_target
	if target == null or not target.state.alive:
		target = pick_target(unit, all_units, director, max_range, rng, visible_check, options.get("prefer_ids", {}) as Dictionary)
	else:
		set_target(st.entity_id, target.state.entity_id, rng)
	if target == null:
		mem["close_pressure_t"] = 0.0
		return intent

	intent.target_id = target.state.entity_id
	var to_target := target.state.position - st.position
	var dist := to_target.length()
	var aim_to := imminent_threat.state.position - st.position if imminent_threat != null else to_target
	var desired_yaw := atan2(aim_to.x, aim_to.y) if aim_to.length_squared() > 1e-8 else st.yaw
	intent.has_aim = true
	intent.aim_yaw = CombatLocomotion.turn_yaw(st.yaw, desired_yaw, st.phase, dt)

	# Track visible frontal guarding by current target (for shield bash opening).
	var target_front_guard := target.state.blocking \
		and CombatResolver.angle_from_facing_deg(target.state.yaw, target.state.position, st.position) <= target.profile.shield_arc_deg + 10.0
	if target_front_guard and dist <= 3.0:
		mem["target_guard_t"] = float(mem["target_guard_t"]) + dt
	else:
		mem["target_guard_t"] = 0.0

	# Reactive defense against a threat we have had time to perceive (even while orbiting in outer ring).
	var guard_now := false
	var dodge_now := false
	if imminent_threat != null and st.disorder_t <= 0.0 and st.stamina >= prof.min_guard_stamina:
		var reaction: Dictionary = threat_rolled.get(imminent_threat.state.entity_id, {}) as Dictionary
		guard_now = bool(reaction.get("block", false))
		dodge_now = bool(reaction.get("dodge", false))
		if guard_now:
			mem["spear_tried_defense"] = true

	# Ranged doctrine (velite / slinger).
	if is_ranged:
		return _decide_ranged(unit, target, nearest_foe, nearest_foe_dist, allied_melee_count,
			all_units, weapon, secondary, intent, mem, rng, desired_yaw, guard_now, arena_edge_near)

	# Feint cancel (Hard tier only, strictly within CombatFSM's early cutoff; cleared outside WINDUP).
	if st.phase == CombatState.Phase.WINDUP:
		if rolled_now and tier >= 2 and not bool(mem["want_feint"]) and rng != null and rng.randf() < FEINT_CHANCE[tier]:
			mem["want_feint"] = true
		if bool(mem["want_feint"]):
			intent.guard = true
			return intent
	else:
		mem["want_feint"] = false

	var max_reach := weapon.max_reach if weapon != null else 1.9
	var min_reach := weapon.min_reach if weapon != null else 0.0

	# Spearman close-pressure tracking (CP5 decision #3: backstep -> guard -> bash; never distance-only auto-swap).
	if is_polearm and prof.prefers_keep_distance and nearest_foe != null and nearest_foe_dist < min_reach + 0.18:
		var away_dir := (st.position - nearest_foe.state.position).normalized() if nearest_foe_dist > 1e-4 else -CombatFSM.forward_of(st.yaw)
		var retreating_speed := velocity.dot(away_dir)
		var pinned := retreating_speed < 0.30 or arena_edge_near or st.speed_now < 0.30
		if pinned:
			mem["close_pressure_t"] = float(mem["close_pressure_t"]) + dt
		else:
			mem["close_pressure_t"] = maxf(0.0, float(mem["close_pressure_t"]) - dt * 0.5)
	else:
		mem["close_pressure_t"] = maxf(0.0, float(mem["close_pressure_t"]) - dt * 1.5)
		if is_polearm and nearest_foe_dist >= min_reach + 0.45:
			mem["spear_tried_defense"] = false

	var assign := director.get_assignment(st.entity_id) if director != null else {}
	var engaged: bool = bool(assign.get("engaged", true))
	var slot_pos: Vector2 = assign.get("slot_pos", target.state.position) as Vector2
	var has_slot := not assign.is_empty()
	var strafe_sign: float = float(mem["strafe_sign"])

	var world_move := Vector2.ZERO
	if recovering and dist < max_reach + 1.05:
		var away := -to_target.normalized() if dist > 1e-4 else -CombatFSM.forward_of(st.yaw)
		var tangent := Vector2(away.y, -away.x) * strafe_sign
		world_move = away * 1.2 + tangent * 0.55
	elif has_slot and st.phase == CombatState.Phase.READY and not dodge_now:
		world_move = _steer_to_slot(st.position, target.state.position, slot_pos, dist, max_reach, min_reach, is_polearm, engaged, strafe_sign)
		if world_move.length_squared() < 0.04:
			var fw := CombatLocomotion.footwork(dist, st.phase, weapon, prof, engaged, dodge_now, strafe_sign)
			world_move = CombatLocomotion.local_to_world(to_target, fw)
	else:
		var fw := CombatLocomotion.footwork(dist, st.phase, weapon, prof, engaged, dodge_now, strafe_sign)
		world_move = CombatLocomotion.local_to_world(to_target, fw)

	if world_move.length_squared() > 0.01:
		intent.move_dir = world_move.normalized()
	var far_chase := dist > max_reach + 2.8 and not recovering and not guard_now and st.phase == CombatState.Phase.READY and st.stamina > prof.stamina_low_threshold
	var angle_to_move := absf(CombatResolver.wrap_angle(atan2(intent.move_dir.x, intent.move_dir.y) - desired_yaw)) if intent.move_dir.length_squared() > 0.01 else 0.0
	if far_chase and angle_to_move < deg_to_rad(55.0):
		intent.gait = FighterIntent.Gait.RUN
		intent.aim_yaw = CombatLocomotion.turn_yaw(st.yaw, atan2(intent.move_dir.x, intent.move_dir.y), st.phase, dt)
	else:
		intent.gait = FighterIntent.Gait.WALK

	if guard_now and st.phase in [CombatState.Phase.READY, CombatState.Phase.GUARD, CombatState.Phase.RECOVER]:
		intent.guard = true
		return intent

	# Spearman pushed inside minimum reach: shield bash to reopen space; swap only if persistently cornered after defense.
	var bash_w: WeaponProfile = weapons.get(CombatProfiles.BASH_WEAPON_ID) as WeaponProfile
	if is_polearm and prof.prefers_keep_distance and st.phase == CombatState.Phase.READY and nearest_foe != null and nearest_foe_dist < min_reach + 0.18:
		var away_spear := (st.position - nearest_foe.state.position).normalized() if nearest_foe_dist > 1e-4 else -CombatFSM.forward_of(st.yaw)
		intent.move_dir = away_spear
		intent.gait = FighterIntent.Gait.WALK
		if prof.has_shield and bash_w != null and nearest_foe_dist <= bash_w.max_reach + 0.05 \
				and float(mem["close_pressure_t"]) >= SPEAR_BASH_PRESSURE_S \
				and not st.exhausted and st.stamina >= bash_w.min_attack_stamina + 10.0 and st.attack_gap_t <= 0.0:
			var can_bash := director == null or director.try_claim_attack(st.entity_id, nearest_foe.state.entity_id, tier)
			if can_bash:
				mem["spear_tried_defense"] = true
				intent.action = FighterIntent.Action.BASH
				return intent
		if secondary != null and not secondary.is_ranged and not secondary.is_polearm \
				and (prof.allow_auto_swap_on_distance or (float(mem["close_pressure_t"]) >= SPEAR_CORNERED_SWAP_S and bool(mem["spear_tried_defense"]))):
			intent.action = FighterIntent.Action.SWAP_WEAPON
			mem["close_pressure_t"] = 0.0
			return intent
		if imminent_threat != null and st.stamina >= prof.min_guard_stamina:
			mem["spear_tried_defense"] = true
			intent.guard = true
		return intent

	# Offensive actions while engaged and facing the target.
	if engaged and not recovering and st.phase in [CombatState.Phase.READY, CombatState.Phase.GUARD] and st.attack_gap_t <= 0.0:
		var aim_err := CombatResolver.angle_from_facing_deg(st.yaw, st.position, target.state.position)
		if aim_err <= (weapon.half_arc_deg if weapon != null else 55.0):
			# Shield bash to crack a stubborn frontal guard.
			if prof.has_shield and bash_w != null and float(mem["target_guard_t"]) >= TURTLE_GUARD_BASH_S \
					and dist <= bash_w.max_reach + 0.05 and not st.exhausted and st.stamina >= 42.0:
				if director == null or director.try_claim_attack(st.entity_id, target.state.entity_id, tier):
					intent.action = FighterIntent.Action.BASH
					mem["target_guard_t"] = 0.0
					return intent
			var strike_max := max_reach * 0.96
			var strike_min := min_reach * 0.92 if (is_polearm and prof.prefers_keep_distance) else 0.0
			if dist <= strike_max and dist >= strike_min:
				var min_stam := weapon.min_attack_stamina if weapon != null else 8.0
				if not st.exhausted and st.stamina >= min_stam:
					if director == null or director.try_claim_attack(st.entity_id, target.state.entity_id, tier):
						intent.action = FighterIntent.Action.PRIMARY
						return intent
	elif recovering and not guard_now:
		# Lower guard when safely out of immediate threat so stamina regenerates.
		intent.guard = false

	return intent


func _decide_ranged(unit: CombatUnit, target: CombatUnit, nearest_foe: CombatUnit, nearest_dist: float,
		allied_melee_count: int, all_units: Array[CombatUnit], weapon: WeaponProfile,
		secondary: WeaponProfile, intent: FighterIntent, mem: Dictionary,
		rng: RandomNumberGenerator, desired_yaw: float, guard_now: bool, near_boundary: bool) -> FighterIntent:
	var st := unit.state
	var prof := unit.profile
	var has_melee_backup := secondary != null and not secondary.is_ranged
	if st.ammo <= 0:
		if has_melee_backup and st.phase in [CombatState.Phase.READY, CombatState.Phase.GUARD]:
			intent.action = FighterIntent.Action.SWAP_WEAPON
		elif guard_now:
			intent.guard = true
		return intent

	# Transition to melee if isolated without melee screen and enemy presses close, or pinned against edge.
	if has_melee_backup and st.phase in [CombatState.Phase.READY, CombatState.Phase.GUARD]:
		if (allied_melee_count == 0 and nearest_dist < 6.5) or (near_boundary and nearest_dist < 4.0) or nearest_dist < 2.6:
			intent.action = FighterIntent.Action.SWAP_WEAPON
			return intent

	var kiting: bool = bool(mem["kiting"])
	if nearest_dist < VELITE_KITE_IN_M:
		kiting = true
	elif nearest_dist > VELITE_KITE_OUT_M:
		kiting = false
	mem["kiting"] = kiting

	if guard_now:
		intent.guard = true
		return intent

	var strafe_sign: float = float(mem["strafe_sign"])
	var to_target := target.state.position - st.position
	var dist := to_target.length()
	var max_ranged := weapon.ranged_max_range if weapon != null else 24.0

	if kiting and nearest_foe != null:
		var away := (st.position - nearest_foe.state.position).normalized() if nearest_dist > 1e-4 else -CombatFSM.forward_of(st.yaw)
		var tangent := Vector2(away.y, -away.x) * strafe_sign
		var mv := (away + tangent * (0.85 if near_boundary else 0.30)).normalized()
		intent.move_dir = mv
		intent.gait = FighterIntent.Gait.RUN if not st.exhausted else FighterIntent.Gait.WALK
		intent.aim_yaw = atan2(mv.x, mv.y)
		return intent

	if dist > max_ranged * 0.92:
		intent.move_dir = to_target.normalized()
		intent.gait = FighterIntent.Gait.WALK
		return intent

	if _friendly_in_line_of_fire(unit, target.state.position, all_units):
		var fwd := to_target.normalized() if dist > 1e-4 else CombatFSM.forward_of(desired_yaw)
		intent.move_dir = Vector2(fwd.y, -fwd.x) * strafe_sign
		intent.gait = FighterIntent.Gait.WALK
		return intent

	if dist >= RANGED_MIN_M and float(mem["ranged_cd_t"]) <= 0.0 and st.phase == CombatState.Phase.READY \
			and st.attack_gap_t <= 0.0 and not st.exhausted and st.stamina >= weapon.min_attack_stamina:
		var aim_err := CombatResolver.angle_from_facing_deg(st.yaw, st.position, target.state.position)
		if aim_err <= 18.0:
			intent.action = FighterIntent.Action.THROW
			mem["ranged_cd_t"] = rng.randf_range(1.6, 2.4) if rng != null else 2.0
			return intent

	var side_dir := Vector2(to_target.y, -to_target.x).normalized() * strafe_sign if dist > 1e-4 else Vector2.ZERO
	intent.move_dir = side_dir
	intent.gait = FighterIntent.Gait.WALK
	return intent


static func _friendly_in_line_of_fire(shooter: CombatUnit, target_pos: Vector2, all_units: Array[CombatUnit]) -> bool:
	var a := shooter.state.position
	var ab := target_pos - a
	var ab_sq := ab.length_squared()
	if ab_sq < 0.25:
		return false
	for other: CombatUnit in all_units:
		if other == null or not other.state.alive or other.state.entity_id == shooter.state.entity_id:
			continue
		if other.state.side != shooter.state.side:
			continue
		var t := (other.state.position - a).dot(ab) / ab_sq
		if t <= 0.05 or t >= 0.95:
			continue
		var closest := a + ab * t
		if other.state.position.distance_squared_to(closest) < FRIENDLY_LOF_RADIUS_M * FRIENDLY_LOF_RADIUS_M:
			return true
	return false


static func _steer_to_slot(pos: Vector2, def_pos: Vector2, slot_pos: Vector2, dist: float,
		max_reach: float, min_reach: float, is_polearm: bool, engaged: bool, strafe_sign: float) -> Vector2:
	var crowd_dist := maxf(0.95, min_reach + (0.20 if is_polearm else 0.0))
	if dist < crowd_dist:
		var away := (pos - def_pos).normalized() if dist > 1e-4 else Vector2(1.0, 0.0)
		return away * 1.6 + Vector2(away.y, -away.x) * strafe_sign * 0.4
	var to_slot := slot_pos - pos
	var slot_dist := to_slot.length()
	if not engaged and slot_dist < 0.85:
		var radial := (pos - def_pos).normalized() if dist > 1e-4 else Vector2(1.0, 0.0)
		return Vector2(radial.y, -radial.x) * strafe_sign * 1.2
	if engaged and slot_dist < 0.32 and dist <= max_reach * 0.96:
		return Vector2.ZERO
	# Orbit around the defender when our flanking slot lies on the far side (avoid bumping through the front shield).
	var from_def_cur := pos - def_pos
	var from_def_dst := slot_pos - def_pos
	if from_def_cur.length_squared() > 0.01 and from_def_dst.length_squared() > 0.01:
		var cur_n := from_def_cur.normalized()
		var dst_n := from_def_dst.normalized()
		var ang_diff := CombatResolver.wrap_angle(atan2(dst_n.x, dst_n.y) - atan2(cur_n.x, cur_n.y))
		if absf(ang_diff) > deg_to_rad(58.0) and dist < max_reach + 2.4:
			var step_sign := 1.0 if ang_diff >= 0.0 else -1.0
			var orbit_r := maxf(from_def_dst.length(), max_reach + 0.55)
			var tangent := Vector2(cur_n.y, -cur_n.x) * step_sign
			var radial_err := (orbit_r - dist) * 0.9
			return (tangent * 1.6 + cur_n * radial_err).normalized()
	return to_slot / maxf(slot_dist, 0.001)
