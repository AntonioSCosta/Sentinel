class_name CombatLocomotion
extends RefCounted
## Pure deterministic locomotion, footwork and symmetric separation helpers for core_cp5.
## Ported and adapted from legacy Three.js src/locomotion.js and src/ally.js (fixing hardcoded weapon reach,
## per-frame dodge RNG, mid-strike spin tracking, asymmetric separation and diagonal hold-slot skew).
## Applied symmetrically to both player and AI combatants from their UnitCombatProfile and WeaponProfile.

const BACKPEDAL_PENALTY := 0.40
const STRAFE_PENALTY := 0.15
const CROUCH_MULT := 0.65
const WATER_MULT := 0.72
const DISORDER_MULT := 0.55
const SLOPE_THRESHOLD := 0.03
const RUN_SLOPE_FACTOR := 1.6
const RUN_SLOPE_MIN := 0.40
const WALK_SLOPE_FACTOR := 0.6
const WALK_SLOPE_MIN := 0.70

const SPRINT_STAMINA_PER_S := 16.0
const SPRINT_SPEED_MARGIN := 0.35

const PHASE_SPEED_MULT := {
	CombatState.Phase.READY: 1.0,
	CombatState.Phase.GUARD: 0.55,
	CombatState.Phase.WINDUP: 0.75,
	CombatState.Phase.STRIKE: 0.55,
	CombatState.Phase.RECOVER: 0.70,
	CombatState.Phase.STAGGER: 0.35,
	CombatState.Phase.THROW: 0.45,
	CombatState.Phase.SWAP: 0.75,
	CombatState.Phase.DEAD: 0.0,
}

const ACCEL_PLAYER := 22.0
const ACCEL_AI := 12.0
const TURN_RATE_READY := 9.0
const TURN_RATE_WINDUP := 4.0
const TURN_RATE_STRIKE := 0.0 # Locked during active strike window (prevents mid-swing spin-tracking).

const DEFAULT_SAME_RADIUS := 0.95
const DEFAULT_FOE_RADIUS := 1.25


## Moves velocity `vel` linearly toward `target_vel`, clamped by `accel * dt`.
static func steer(vel: Vector2, target_vel: Vector2, accel: float, dt: float) -> Vector2:
	if dt <= 0.0 or accel <= 0.0:
		return vel
	var diff := target_vel - vel
	var max_step := accel * dt
	var len_sq := diff.length_squared()
	if len_sq <= max_step * max_step:
		return target_vel
	return vel + diff / sqrt(len_sq) * max_step


## Computes authoritative ground speed (m/s) symmetrically for any combatant.
## Sprinting (Gait.RUN) requires forward travel, READY phase, unguarded posture and non-exhausted stamina.
static func move_speed(profile: UnitCombatProfile, state: CombatState, move_dir: Vector2,
		gait: int, uphill_slope: float = 0.0, in_water: bool = false, carrying: bool = false) -> float:
	if not state.alive or state.phase == CombatState.Phase.DEAD:
		return 0.0
	var ml_sq := move_dir.length_squared()
	if ml_sq < 1e-8:
		return 0.0
	var dir := move_dir / sqrt(ml_sq)
	var fwd_vec := CombatFSM.forward_of(state.yaw)
	var right_vec := Vector2(fwd_vec.y, -fwd_vec.x)
	var fwd := dir.dot(fwd_vec)
	var back := maxf(0.0, -fwd)
	var lat := absf(dir.dot(right_vec))

	var can_run := gait == FighterIntent.Gait.RUN \
		and not state.exhausted \
		and not state.blocking \
		and state.phase == CombatState.Phase.READY \
		and state.disorder_t <= 0.0 \
		and fwd > 0.3

	var base := profile.run_speed if can_run else profile.walk_speed
	if gait == FighterIntent.Gait.CROUCH and not can_run:
		base *= CROUCH_MULT

	var dir_mult := (1.0 - BACKPEDAL_PENALTY * back) * (1.0 - STRAFE_PENALTY * lat)
	var phase_mult: float = float(PHASE_SPEED_MULT.get(state.phase, 1.0))
	if state.blocking:
		phase_mult = minf(phase_mult, float(PHASE_SPEED_MULT[CombatState.Phase.GUARD]))

	var slope_mult := 1.0
	if uphill_slope > SLOPE_THRESHOLD:
		var s := uphill_slope - SLOPE_THRESHOLD
		slope_mult = maxf(RUN_SLOPE_MIN, 1.0 - RUN_SLOPE_FACTOR * s) if can_run else maxf(WALK_SLOPE_MIN, 1.0 - WALK_SLOPE_FACTOR * s)

	var env_mult := WATER_MULT if in_water else 1.0
	if carrying:
		env_mult *= 0.70
	if state.disorder_t > 0.0:
		env_mult *= DISORDER_MULT

	return maxf(0.0, base * dir_mult * phase_mult * slope_mult * env_mult)


## Symmetric stamina drain incurred while running faster than walk pace.
static func sprint_stamina_cost(profile: UnitCombatProfile, state: CombatState, gait: int, speed_now: float) -> float:
	if not state.alive or state.blocking or state.exhausted:
		return 0.0
	if gait != FighterIntent.Gait.RUN or state.phase != CombatState.Phase.READY:
		return 0.0
	if speed_now > profile.walk_speed + SPRINT_SPEED_MARGIN:
		return SPRINT_STAMINA_PER_S
	return 0.0


## Advances yaw toward target_yaw respecting phase-dependent turn limits (0 rad/s during STRIKE).
static func turn_yaw(current_yaw: float, target_yaw: float, phase: int, dt: float) -> float:
	if dt <= 0.0 or phase == CombatState.Phase.DEAD:
		return current_yaw
	var rate := TURN_RATE_READY
	if phase == CombatState.Phase.STRIKE:
		rate = TURN_RATE_STRIKE
	elif phase == CombatState.Phase.WINDUP or phase == CombatState.Phase.THROW:
		rate = TURN_RATE_WINDUP
	if rate <= 0.0:
		return current_yaw
	var delta := CombatResolver.wrap_angle(target_yaw - current_yaw)
	var max_turn := rate * dt
	if absf(delta) <= max_turn:
		return target_yaw
	return CombatResolver.wrap_angle(current_yaw + signf(delta) * max_turn)


## Local-space combat footwork vector: x = strafe (m/s hint), y = forward toward foe (m/s hint).
## Caller freezes `dodge_back` and `strafe_sign` per AI decision tick (never rolled per frame).
static func footwork(dist: float, phase: int, weapon: WeaponProfile, profile: UnitCombatProfile,
		engaged: bool, dodge_back: bool, strafe_sign: float) -> Vector2:
	var max_reach := weapon.max_reach if weapon != null else 1.9
	var min_reach := weapon.min_reach if weapon != null else 0.0
	var is_polearm := (weapon != null and weapon.is_polearm) or profile.prefers_keep_distance
	var ideal_reach := maxf(min_reach + 0.35, max_reach * (0.86 if is_polearm else 0.82))
	var lunge_floor := maxf(min_reach + 0.15, max_reach * 0.56)
	var crowd_dist := maxf(0.95, min_reach + (0.20 if is_polearm else 0.0))
	var s := 1.0 if strafe_sign >= 0.0 else -1.0

	if phase == CombatState.Phase.STAGGER:
		return Vector2(0.0, -0.6)
	if phase == CombatState.Phase.WINDUP:
		return Vector2(0.0, 1.4 if dist > lunge_floor else (-0.4 if is_polearm and dist < crowd_dist else 0.0))
	if phase == CombatState.Phase.STRIKE:
		return Vector2(0.0, 0.8 if dist > lunge_floor else 0.0)
	if phase == CombatState.Phase.RECOVER:
		var back_limit := max_reach + (0.45 if is_polearm else 0.05)
		var back_speed := -1.55 if is_polearm else -1.1
		return Vector2(s * 0.45, back_speed if dist < back_limit else 0.0)
	if dodge_back and dist < max_reach + 0.85:
		return Vector2(s * 0.75, -2.1)
	if dist < crowd_dist:
		return Vector2(s * 0.55, -1.9 if is_polearm else -1.5)

	if not engaged:
		var ring_r := maxf(3.0, max_reach * 1.65)
		var radial := clampf((dist - ring_r) * 1.5, -2.0, profile.run_speed)
		var orbit := s * (1.45 if dist < ring_r + 2.5 else 0.35)
		return Vector2(orbit, radial)

	if dist > ideal_reach:
		var gap := dist - ideal_reach
		var ease := clampf(gap / 1.5, 0.0, 1.0)
		var fwd_speed := lerpf(0.65, profile.run_speed, ease)
		var strafe := s * 0.5 if dist < 6.0 else 0.0
		return Vector2(strafe, fwd_speed)

	return Vector2(s * 0.6, 0.0)


## Converts local (strafe, forward) footwork vector into world XZ movement vector.
static func local_to_world(to_target: Vector2, local_v: Vector2) -> Vector2:
	var len_sq := to_target.length_squared()
	if len_sq < 1e-10:
		return Vector2.ZERO
	var fwd := to_target / sqrt(len_sq)
	var right := Vector2(fwd.y, -fwd.x)
	return right * local_v.x + fwd * local_v.y


## Symmetric SpatialGrid-backed pairwise separation with deterministic entity_id fallback on zero overlap.
static func symmetric_separation(entity_id: int, side: StringName, pos: Vector2, grid: SpatialGrid,
		same_radius: float = DEFAULT_SAME_RADIUS, foe_radius: float = DEFAULT_FOE_RADIUS) -> Vector2:
	if grid == null:
		return Vector2.ZERO
	var max_r := maxf(same_radius, foe_radius)
	var out := Vector2.ZERO
	for raw: Variant in grid.query_radius(pos, max_r, entity_id):
		var other_id := -1
		var other_side := side
		var other_pos := pos
		var other_alive := false
		if raw is CombatUnit:
			var u := raw as CombatUnit
			other_id = u.state.entity_id
			other_side = u.state.side
			other_pos = u.state.position
			other_alive = u.state.alive
		elif raw is Agent:
			var a := raw as Agent
			other_id = a.sim_id
			other_side = StringName(a.side)
			other_pos = a.p2()
			other_alive = a.alive and not a.gone
		else:
			continue
		if not other_alive or other_id == entity_id:
			continue
		var r := same_radius if other_side == side else foe_radius
		var delta := pos - other_pos
		var dist := delta.length()
		if dist >= r:
			continue
		var dir: Vector2
		if dist > 1e-3:
			dir = delta / dist
		else:
			# Deterministic pairwise opposite axis prevents stacking deadlock without RNG.
			var pair_angle := float((entity_id + other_id) * 17 % 360) * (PI / 180.0)
			dir = Vector2.from_angle(pair_angle) * (1.0 if entity_id < other_id else -1.0)
		var overlap := r - dist
		out += dir * (overlap + maxf(0.0, 0.55 - dist) * 3.2)
	return out


## Centered alternating row offset in local formation frame (+x = right, +y = forward).
## Fixes legacy src/ally.js:38-39 rightward diagonal skew on multi-row formations.
static func centered_slot_offset(index: int, row_size: int = 3, spacing: float = 1.9, row_depth: float = 1.8) -> Vector2:
	var cols := maxi(1, row_size)
	var row := index / cols
	var col := index % cols
	var col_order: float
	if col == 0:
		col_order = 0.0
	elif col % 2 == 1:
		col_order = -float((col + 1) / 2)
	else:
		col_order = float(col / 2)
	return Vector2(col_order * spacing, -float(row) * row_depth)
