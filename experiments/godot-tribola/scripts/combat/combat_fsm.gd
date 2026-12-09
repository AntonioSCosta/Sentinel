class_name CombatFSM
extends RefCounted
## Stateless fixed-step combat state machine shared identically by player and AI combatants.
## Consumes FighterIntent + WeaponProfile + CombatTimingTable and emits typed CombatEvent records.
## Weapon swaps are strictly intent-driven (never automatic on distance alone).


static func forward_of(yaw: float) -> Vector2:
	return Vector2(sin(yaw), cos(yaw))


static func tick(state: CombatState, profile: UnitCombatProfile, intent: FighterIntent,
		weapons: Dictionary, timings: CombatTimingTable, dt: float, tick_idx: int,
		sim_time: float, out_events: Array[CombatEvent], include_prep_raise: bool = false) -> void:
	if not state.alive or state.phase == CombatState.Phase.DEAD:
		state.alive = false
		state.phase = CombatState.Phase.DEAD
		state.blocking = false
		state.block_kind = &""
		return

	state.disorder_t = maxf(0.0, state.disorder_t - dt)
	state.charge_t = maxf(0.0, state.charge_t - dt)
	state.regen_wait_t = maxf(0.0, state.regen_wait_t - dt)
	state.attack_gap_t = maxf(0.0, state.attack_gap_t - dt)

	if state.blocking:
		state.block_t += dt
	else:
		state.since_block_t += dt

	if intent.has_aim and state.phase in [CombatState.Phase.READY, CombatState.Phase.GUARD, CombatState.Phase.WINDUP, CombatState.Phase.THROW]:
		state.yaw = intent.aim_yaw

	if state.phase == CombatState.Phase.READY and not state.blocking and state.regen_wait_t <= 0.0 and state.stamina < profile.stamina_max:
		var resting := state.speed_now < 0.3 and intent.move_dir.length_squared() < 0.01
		var mult := profile.stamina_rest_mult if resting else 1.0
		state.stamina = minf(profile.stamina_max, state.stamina + profile.stamina_regen * mult * dt)

	if state.exhausted and state.stamina >= profile.stamina_exhaust_recover:
		state.exhausted = false

	match state.phase:
		CombatState.Phase.READY, CombatState.Phase.GUARD:
			_tick_ready_or_guard(state, profile, intent, weapons, timings, tick_idx, sim_time, out_events, include_prep_raise)
		CombatState.Phase.WINDUP:
			_tick_windup(state, profile, intent, weapons, dt, tick_idx, sim_time, out_events)
		CombatState.Phase.STRIKE:
			_tick_strike(state, dt, tick_idx, sim_time, out_events)
		CombatState.Phase.RECOVER:
			_tick_recover(state, profile, intent, dt)
		CombatState.Phase.STAGGER:
			_tick_stagger(state, dt)
		CombatState.Phase.THROW:
			_tick_throw(state, profile, dt, tick_idx, sim_time, out_events)
		CombatState.Phase.SWAP:
			_tick_swap(state, profile, weapons, dt, tick_idx, sim_time, out_events)


static func begin_guard(state: CombatState, profile: UnitCombatProfile) -> bool:
	if not state.alive or state.disorder_t > 0.0:
		return false
	if state.stamina < profile.min_guard_stamina:
		return false
	if state.phase == CombatState.Phase.WINDUP or state.phase == CombatState.Phase.RECOVER:
		_clear_action(state)
	if state.phase != CombatState.Phase.READY and state.phase != CombatState.Phase.GUARD:
		return false
	if not state.blocking:
		state.block_t = 0.0
		state.parry_ready = state.since_block_t >= profile.parry_cooldown_s
	state.blocking = true
	state.block_kind = profile.guard_kind()
	state.phase = CombatState.Phase.GUARD
	state.phase_t = 0.0
	return true


static func end_guard(state: CombatState) -> void:
	if state.blocking:
		state.since_block_t = 0.0
	state.blocking = false
	state.block_kind = &""
	state.block_t = 0.0
	if state.phase == CombatState.Phase.GUARD:
		state.phase = CombatState.Phase.READY
		state.phase_t = 0.0


static func feint(state: CombatState, tick_idx: int, sim_time: float, out_events: Array[CombatEvent]) -> bool:
	if state.phase != CombatState.Phase.WINDUP:
		return false
	var prev_attack := state.attack_id
	var prev_weapon := state.attack_weapon_id
	_clear_action(state)
	state.phase = CombatState.Phase.READY
	state.phase_t = 0.0
	out_events.append(CombatEvent.make(CombatEvent.Type.ATTACK_FEINTED, tick_idx, sim_time, state.entity_id, {
		"attack_id": prev_attack,
		"weapon_id": prev_weapon,
		"position": state.position,
	}))
	return true


static func stop_strike(state: CombatState, extra_recovery_s: float = 0.0, tick_idx: int = 0,
		sim_time: float = 0.0, out_events: Array[CombatEvent] = []) -> bool:
	if state.phase != CombatState.Phase.STRIKE:
		return false
	var hit_end: float = float(state.active_timing.get("hit_end_s", state.action_t))
	state.action_t = hit_end
	state.active_timing["total_s"] = float(state.active_timing.get("total_s", hit_end + 0.25)) + maxf(0.0, extra_recovery_s)
	state.phase = CombatState.Phase.RECOVER
	state.phase_t = 0.0
	out_events.append(CombatEvent.make(CombatEvent.Type.ATTACK_RECOVER, tick_idx, sim_time, state.entity_id, {
		"attack_id": state.attack_id,
		"weapon_id": state.attack_weapon_id,
		"position": state.position,
	}))
	return true


static func interrupt(state: CombatState, duration_s: float, attacker_id: int, tick_idx: int,
		sim_time: float, out_events: Array[CombatEvent]) -> void:
	if not state.alive or state.phase == CombatState.Phase.DEAD:
		return
	var was_acting := state.phase in [CombatState.Phase.WINDUP, CombatState.Phase.STRIKE, CombatState.Phase.THROW, CombatState.Phase.SWAP]
	var prev_attack := state.attack_id
	var prev_weapon := state.attack_weapon_id
	end_guard(state)
	_clear_action(state)
	state.phase = CombatState.Phase.STAGGER
	state.phase_t = 0.0
	state.stagger_dur_s = maxf(state.stagger_dur_s, maxf(0.01, duration_s))
	if was_acting:
		out_events.append(CombatEvent.make(CombatEvent.Type.INTERRUPTED, tick_idx, sim_time, attacker_id, {
			"defender_id": state.entity_id,
			"attack_id": prev_attack,
			"weapon_id": prev_weapon,
			"stagger_s": state.stagger_dur_s,
			"position": state.position,
		}))
	out_events.append(CombatEvent.make(CombatEvent.Type.STAGGERED, tick_idx, sim_time, attacker_id, {
		"defender_id": state.entity_id,
		"stagger_s": state.stagger_dur_s,
		"position": state.position,
	}))


static func apply_death(state: CombatState, killer_id: int, weapon_id: StringName,
		tick_idx: int, sim_time: float, out_events: Array[CombatEvent]) -> bool:
	if not state.alive:
		return false
	end_guard(state)
	_clear_action(state)
	state.hp = 0.0
	state.alive = false
	state.phase = CombatState.Phase.DEAD
	state.phase_t = 0.0
	state.stagger_dur_s = 0.0
	out_events.append(CombatEvent.make(CombatEvent.Type.DIED, tick_idx, sim_time, killer_id, {
		"defender_id": state.entity_id,
		"weapon_id": weapon_id,
		"position": state.position,
	}))
	return true


static func spend_stamina(state: CombatState, profile: UnitCombatProfile, amount: float,
		tick_idx: int, sim_time: float, out_events: Array[CombatEvent]) -> void:
	if amount <= 0.0:
		return
	state.stamina = maxf(0.0, state.stamina - amount)
	state.regen_wait_t = maxf(state.regen_wait_t, profile.stamina_regen_delay_s)
	if state.stamina <= 0.0 and not state.exhausted:
		state.exhausted = true
		state.regen_wait_t = maxf(state.regen_wait_t, profile.stamina_exhaust_wait_s)
		out_events.append(CombatEvent.make(CombatEvent.Type.EXHAUSTED, tick_idx, sim_time, state.entity_id, {
			"position": state.position,
		}))


static func _tick_ready_or_guard(state: CombatState, profile: UnitCombatProfile, intent: FighterIntent,
		weapons: Dictionary, timings: CombatTimingTable, tick_idx: int, sim_time: float,
		out_events: Array[CombatEvent], include_prep_raise: bool) -> void:
	if state.disorder_t > 0.0:
		end_guard(state)
		return

	if intent.action == FighterIntent.Action.SWAP_WEAPON and not state.secondary_weapon_id.is_empty():
		end_guard(state)
		state.action_kind = FighterIntent.Action.SWAP_WEAPON
		state.attack_weapon_id = state.secondary_weapon_id
		state.active_timing = timings.resolve(profile.timing_archetype, &"swap", &"swap", 1.0, false)
		state.action_t = 0.0
		state.phase_t = 0.0
		state.swap_applied = false
		state.phase = CombatState.Phase.SWAP
		return

	if intent.action == FighterIntent.Action.BASH and profile.has_shield and weapons.has(CombatProfiles.BASH_WEAPON_ID):
		var bash_weapon: WeaponProfile = weapons[CombatProfiles.BASH_WEAPON_ID] as WeaponProfile
		if state.attack_gap_t <= 0.0 and not state.exhausted and state.stamina >= bash_weapon.min_attack_stamina:
			_start_melee(state, profile, bash_weapon, FighterIntent.Action.BASH, false, timings, tick_idx, sim_time, out_events, false)
			return

	var want_guard := intent.guard and state.stamina >= profile.min_guard_stamina
	var active_weapon: WeaponProfile = weapons.get(state.active_weapon_id) as WeaponProfile

	var wants_throw := intent.action == FighterIntent.Action.THROW \
		or (intent.action == FighterIntent.Action.PRIMARY and active_weapon != null and active_weapon.is_ranged)
	if wants_throw and not want_guard and state.attack_gap_t <= 0.0 and active_weapon != null and active_weapon.is_ranged and state.ammo > 0:
		if not state.exhausted and state.stamina >= active_weapon.min_attack_stamina:
			end_guard(state)
			spend_stamina(state, profile, active_weapon.attack_stamina_cost, tick_idx, sim_time, out_events)
			state.attack_id += 1
			state.action_kind = FighterIntent.Action.THROW
			state.attack_weapon_id = active_weapon.id
			state.active_timing = timings.resolve(profile.timing_archetype, active_weapon.timing_key, &"throw", profile.telegraph_scale, false)
			state.action_t = 0.0
			state.phase_t = 0.0
			state.projectile_emitted = false
			state.phase = CombatState.Phase.THROW
			out_events.append(CombatEvent.make(CombatEvent.Type.ATTACK_PREP, tick_idx, sim_time, state.entity_id, {
				"attack_id": state.attack_id,
				"weapon_id": active_weapon.id,
				"position": state.position,
				"direction": forward_of(state.yaw),
			}))
			return

	if intent.action == FighterIntent.Action.PRIMARY and not want_guard and state.attack_gap_t <= 0.0 and active_weapon != null and not active_weapon.is_ranged:
		var can_swing := active_weapon.allow_exhausted_primary or (not state.exhausted and state.stamina >= active_weapon.min_attack_stamina)
		if can_swing:
			_start_melee(state, profile, active_weapon, FighterIntent.Action.PRIMARY, intent.attack_hold, timings, tick_idx, sim_time, out_events, include_prep_raise)
			return

	if want_guard:
		begin_guard(state, profile)
	else:
		end_guard(state)


static func _start_melee(state: CombatState, profile: UnitCombatProfile, weapon: WeaponProfile,
		kind: int, hold: bool, timings: CombatTimingTable, tick_idx: int, sim_time: float,
		out_events: Array[CombatEvent], include_prep_raise: bool) -> void:
	end_guard(state)
	if not state.exhausted:
		spend_stamina(state, profile, weapon.attack_stamina_cost, tick_idx, sim_time, out_events)
	state.attack_id += 1
	state.action_kind = kind
	state.attack_weapon_id = weapon.id
	state.hit_ids.clear()
	state.hold_t = 0.0
	state.attack_released = not hold
	state.power = weapon.charge_power(0.0)
	var fallback := &"bash" if weapon.is_bash else &"melee"
	state.active_timing = timings.resolve(profile.timing_archetype, weapon.timing_key, fallback, profile.telegraph_scale, include_prep_raise)
	state.action_t = 0.0
	state.phase_t = 0.0
	state.phase = CombatState.Phase.WINDUP
	out_events.append(CombatEvent.make(CombatEvent.Type.ATTACK_PREP, tick_idx, sim_time, state.entity_id, {
		"attack_id": state.attack_id,
		"weapon_id": weapon.id,
		"position": state.position,
		"direction": forward_of(state.yaw),
	}))


static func _tick_windup(state: CombatState, profile: UnitCombatProfile, intent: FighterIntent,
		weapons: Dictionary, dt: float, tick_idx: int, sim_time: float,
		out_events: Array[CombatEvent]) -> void:
	var cutoff_s: float = float(state.active_timing.get("feint_cutoff_s", 0.0))
	if intent.guard and (not state.attack_released or state.action_t <= cutoff_s):
		feint(state, tick_idx, sim_time, out_events)
		if state.stamina >= profile.min_guard_stamina:
			begin_guard(state, profile)
		return

	var weapon: WeaponProfile = weapons.get(state.attack_weapon_id) as WeaponProfile
	var hit_start_s: float = float(state.active_timing.get("hit_start_s", 0.30))
	state.phase_t += dt
	state.action_t += dt

	if not state.attack_released:
		var can_hold := intent.attack_hold and not state.exhausted and weapon != null and weapon.hold_max_s > 0.0
		if can_hold:
			state.hold_t += dt
			if state.hold_t > weapon.overhold_s:
				spend_stamina(state, profile, weapon.overhold_stamina_per_s * dt, tick_idx, sim_time, out_events)
			state.action_t = minf(state.action_t, hit_start_s)
			if state.exhausted:
				state.attack_released = true
				state.power = weapon.charge_power(state.hold_t)
			else:
				return
		else:
			state.attack_released = true
			state.power = weapon.charge_power(state.hold_t) if weapon != null else 1.0

	if state.attack_released and state.action_t >= hit_start_s:
		state.action_t = hit_start_s
		state.phase = CombatState.Phase.STRIKE
		state.phase_t = 0.0
		if weapon != null:
			state.power = weapon.charge_power(state.hold_t)
			state.pending_impulse += forward_of(state.yaw) * weapon.lunge_speed
		out_events.append(CombatEvent.make(CombatEvent.Type.ATTACK_ACTIVE, tick_idx, sim_time, state.entity_id, {
			"attack_id": state.attack_id,
			"weapon_id": state.attack_weapon_id,
			"power": state.power,
			"position": state.position,
			"direction": forward_of(state.yaw),
		}))


static func _tick_strike(state: CombatState, dt: float, tick_idx: int,
		sim_time: float, out_events: Array[CombatEvent]) -> void:
	var hit_end_s: float = float(state.active_timing.get("hit_end_s", 0.50))
	state.phase_t += dt
	state.action_t += dt
	if state.action_t >= hit_end_s:
		state.phase = CombatState.Phase.RECOVER
		state.phase_t = 0.0
		out_events.append(CombatEvent.make(CombatEvent.Type.ATTACK_RECOVER, tick_idx, sim_time, state.entity_id, {
			"attack_id": state.attack_id,
			"weapon_id": state.attack_weapon_id,
			"position": state.position,
		}))


static func _tick_recover(state: CombatState, profile: UnitCombatProfile, intent: FighterIntent, dt: float) -> void:
	state.phase_t += dt
	state.action_t += dt
	var guard_delay: float = float(state.active_timing.get("recover_guard_delay_s", 0.08))
	if intent.guard and state.phase_t >= guard_delay and state.stamina >= profile.min_guard_stamina and state.disorder_t <= 0.0:
		_finish_action(state, profile)
		begin_guard(state, profile)
		return
	var total_s: float = float(state.active_timing.get("total_s", 0.85))
	if state.action_t >= total_s:
		_finish_action(state, profile)


static func _tick_stagger(state: CombatState, dt: float) -> void:
	state.phase_t += dt
	if state.phase_t >= state.stagger_dur_s:
		state.phase = CombatState.Phase.READY
		state.phase_t = 0.0
		state.stagger_dur_s = 0.0


static func _tick_throw(state: CombatState, profile: UnitCombatProfile, dt: float,
		tick_idx: int, sim_time: float, out_events: Array[CombatEvent]) -> void:
	state.phase_t += dt
	state.action_t += dt
	var release_s: float = float(state.active_timing.get("release_s", state.active_timing.get("hit_start_s", 0.50)))
	if not state.projectile_emitted and state.action_t >= release_s:
		state.projectile_emitted = true
		state.ammo = maxi(0, state.ammo - 1)
		out_events.append(CombatEvent.make(CombatEvent.Type.PROJECTILE_RELEASED, tick_idx, sim_time, state.entity_id, {
			"attack_id": state.attack_id,
			"weapon_id": state.attack_weapon_id,
			"position": state.position,
			"direction": forward_of(state.yaw),
			"meta": {"ammo_left": state.ammo},
		}))
	var total_s: float = float(state.active_timing.get("total_s", 0.90))
	if state.action_t >= total_s:
		_finish_action(state, profile)


static func _tick_swap(state: CombatState, profile: UnitCombatProfile, weapons: Dictionary, dt: float,
		tick_idx: int, sim_time: float, out_events: Array[CombatEvent]) -> void:
	state.phase_t += dt
	state.action_t += dt
	var swap_s: float = float(state.active_timing.get("release_s", 0.20))
	if not state.swap_applied and state.action_t >= swap_s and not state.secondary_weapon_id.is_empty():
		state.swap_applied = true
		var previous := state.active_weapon_id
		state.active_weapon_id = state.secondary_weapon_id
		state.secondary_weapon_id = previous
		var next_weapon: WeaponProfile = weapons.get(state.active_weapon_id) as WeaponProfile
		if next_weapon != null and next_weapon.is_ranged and state.ammo <= 0:
			state.ammo = 0
		out_events.append(CombatEvent.make(CombatEvent.Type.WEAPON_SWAPPED, tick_idx, sim_time, state.entity_id, {
			"weapon_id": state.active_weapon_id,
			"position": state.position,
			"meta": {"from": String(previous), "to": String(state.active_weapon_id)},
		}))
	var total_s: float = float(state.active_timing.get("total_s", 0.35))
	if state.action_t >= total_s:
		_finish_action(state, profile)


static func _finish_action(state: CombatState, profile: UnitCombatProfile) -> void:
	_clear_action(state)
	state.phase = CombatState.Phase.READY
	state.phase_t = 0.0
	if profile.stamina_low_threshold > 0.0 and state.stamina < profile.stamina_low_threshold:
		var shortage := clampf(1.0 - state.stamina / profile.stamina_low_threshold, 0.0, 1.0)
		state.attack_gap_t = maxf(state.attack_gap_t, profile.low_stamina_gap_s * shortage)


static func _clear_action(state: CombatState) -> void:
	state.action_t = 0.0
	state.action_kind = FighterIntent.Action.NONE
	state.attack_weapon_id = &""
	state.attack_released = false
	state.projectile_emitted = false
	state.swap_applied = false
	state.hold_t = 0.0
	state.active_timing = {}
	state.hit_ids.clear()
