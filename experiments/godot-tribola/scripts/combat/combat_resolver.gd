class_name CombatResolver
extends RefCounted
## Pure deterministic geometry, guard, damage and simultaneous-step resolution shared by player and AI.
## Preserves signed facing dot products (0 deg = front, 90 deg = flank, 180 deg = rear) and always reads base
## weapon damage from the attacker's WeaponProfile.


static func wrap_angle(rad: float) -> float:
	var a := fmod(rad, TAU)
	if a <= -PI:
		a += TAU
	elif a > PI:
		a -= TAU
	return a


## Angle in degrees [0, 180] between defender's +Z-based facing and the direction toward attacker_pos.
static func angle_from_facing_deg(defender_yaw: float, defender_pos: Vector2, attacker_pos: Vector2) -> float:
	var to_att := attacker_pos - defender_pos
	var len_sq := to_att.length_squared()
	if len_sq < 1e-12:
		return 0.0
	var facing := CombatFSM.forward_of(defender_yaw)
	var dot := clampf(facing.dot(to_att / sqrt(len_sq)), -1.0, 1.0)
	return rad_to_deg(acos(dot))


static func facing_zone(from_angle_deg: float, profile: UnitCombatProfile) -> int:
	var ang := absf(from_angle_deg)
	if ang <= profile.flank_arc_deg:
		return CombatState.FacingZone.FRONT
	if ang < profile.rear_arc_deg:
		return CombatState.FacingZone.FLANK
	return CombatState.FacingZone.REAR


static func in_weapon_reach(attacker: CombatState, defender: CombatState, weapon: WeaponProfile) -> bool:
	var delta := defender.position - attacker.position
	var dist := delta.length()
	if dist > weapon.max_reach + 1e-6:
		return false
	if dist < 1e-6:
		return true
	var ang := angle_from_facing_deg(attacker.yaw, attacker.position, defender.position)
	return ang <= weapon.half_arc_deg + 1e-4


static func dealt_multiplier(attacker: CombatState, profile: UnitCombatProfile) -> float:
	var mult := 1.0
	if attacker.charge_t > 0.0:
		mult *= profile.charge_dealt_mult
	if attacker.disorder_t > 0.0:
		mult *= profile.disorder_dealt_mult
	return mult


static func taken_multiplier(defender: CombatState, profile: UnitCombatProfile, zone: int) -> float:
	var mult := 1.0
	if zone == CombatState.FacingZone.FLANK:
		mult = profile.flank_damage_mult
	elif zone == CombatState.FacingZone.REAR:
		mult = profile.rear_damage_mult
	if defender.disorder_t > 0.0 or not defender.aware:
		mult *= profile.disorder_taken_mult
	return mult


static func missile_blocked(defender: CombatState, profile: UnitCombatProfile, from_angle_deg: float, head_hit: bool = false) -> bool:
	if not profile.has_shield:
		return false
	var ang := absf(from_angle_deg)
	if defender.blocking and defender.block_kind == &"shield":
		return ang <= profile.shield_arc_deg
	if not defender.aware or defender.phase == CombatState.Phase.STRIKE or defender.phase == CombatState.Phase.STAGGER or defender.phase == CombatState.Phase.DEAD:
		return false
	return not head_hit and ang <= profile.passive_arc_deg + 10.0


## Resolves a single attack impact from attacker onto defender.
## When allow_already_dead_simultaneous is false, ignores targets whose hp already reached 0.
static func resolve_hit(attacker: CombatState, attacker_profile: UnitCombatProfile,
		defender: CombatState, defender_profile: UnitCombatProfile, weapon: WeaponProfile,
		tick_idx: int, sim_time: float, out_events: Array[CombatEvent],
		is_ranged: bool = false, head_hit: bool = false, power_override: float = -1.0,
		deduplicate: bool = true) -> Dictionary:
	if not defender.alive:
		return {"result": "ignored", "damage": 0.0, "stamina_cost": 0.0, "attacker_stagger": 0.0}
	if deduplicate and attacker.hit_ids.has(defender.entity_id):
		return {"result": "duplicate", "damage": 0.0, "stamina_cost": 0.0, "attacker_stagger": 0.0}
	if deduplicate:
		attacker.hit_ids[defender.entity_id] = true

	var power := power_override if power_override > 0.0 else attacker.power
	var dist := attacker.position.distance_to(defender.position)
	var close_mult := weapon.close_range_damage_mult if (not is_ranged and weapon.min_reach > 0.0 and dist < weapon.min_reach) else 1.0
	var from_angle := angle_from_facing_deg(defender.yaw, defender.position, attacker.position)
	var zone := facing_zone(from_angle, defender_profile)
	var combined_mult := minf(defender_profile.max_damage_mult, dealt_multiplier(attacker, attacker_profile) * taken_multiplier(defender, defender_profile, zone))
	var raw_damage := weapon.base_damage * power * close_mult * combined_mult
	var away := defender.position - attacker.position
	var kb_dir := away.normalized() if away.length_squared() > 1e-10 else CombatFSM.forward_of(attacker.yaw)

	# Active directional guard (body facing + shield/weapon arc).
	if defender.blocking:
		var is_shield := defender.block_kind == &"shield" and defender_profile.has_shield
		var guard_arc := defender_profile.shield_arc_deg if is_shield else defender_profile.weapon_block_arc_deg
		var can_block_type := is_shield or not is_ranged
		if can_block_type and from_angle <= guard_arc:
			if not is_ranged and not weapon.is_bash and defender.is_parry_enabled(defender_profile) \
					and defender.block_t <= defender_profile.parry_window_s and defender.parry_ready:
				var parry_cost := (defender_profile.shield_block_cost if is_shield else defender_profile.weapon_block_cost) * defender_profile.parry_stamina_mult
				CombatFSM.spend_stamina(defender, defender_profile, parry_cost, tick_idx, sim_time, out_events)
				var parry_stagger := defender_profile.parry_attacker_stagger_s
				var parry_kb := -kb_dir * (weapon.knockback_speed / maxf(attacker_profile.mass, 0.25))
				attacker.pending_impulse += parry_kb
				out_events.append(CombatEvent.make(CombatEvent.Type.PARRIED, tick_idx, sim_time, attacker.entity_id, {
					"defender_id": defender.entity_id,
					"attack_id": attacker.attack_id,
					"weapon_id": weapon.id,
					"facing_zone": zone,
					"stamina_cost": parry_cost,
					"power": power,
					"stagger_s": parry_stagger,
					"position": defender.position,
					"direction": kb_dir,
					"knockback": parry_kb,
				}))
				CombatFSM.interrupt(attacker, parry_stagger, defender.entity_id, tick_idx, sim_time, out_events)
				return {"result": "parried", "damage": 0.0, "stamina_cost": parry_cost, "attacker_stagger": parry_stagger, "zone": zone}

			var base_cost := defender_profile.shield_block_cost if is_shield else defender_profile.weapon_block_cost
			var block_cost := base_cost * power * weapon.guard_stamina_mult
			if defender.stamina < block_cost:
				var bleed := raw_damage * defender_profile.guard_break_damage_mult
				defender.stamina = 0.0
				defender.exhausted = true
				defender.regen_wait_t = maxf(defender.regen_wait_t, defender_profile.stamina_exhaust_wait_s)
				CombatFSM.end_guard(defender)
				defender.hp = maxf(0.0, defender.hp - bleed)
				var break_kb := kb_dir * (weapon.knockback_speed * 1.15 / maxf(defender_profile.mass, 0.25))
				defender.pending_impulse += break_kb
				out_events.append(CombatEvent.make(CombatEvent.Type.GUARD_BROKEN, tick_idx, sim_time, attacker.entity_id, {
					"defender_id": defender.entity_id,
					"attack_id": attacker.attack_id,
					"weapon_id": weapon.id,
					"facing_zone": zone,
					"damage": bleed,
					"stamina_cost": block_cost,
					"power": power,
					"stagger_s": defender_profile.guard_break_stagger_s,
					"position": defender.position,
					"direction": kb_dir,
					"knockback": break_kb,
				}))
				if defender.hp <= 0.0:
					CombatFSM.apply_death(defender, attacker.entity_id, weapon.id, tick_idx, sim_time, out_events)
				else:
					CombatFSM.interrupt(defender, defender_profile.guard_break_stagger_s, attacker.entity_id, tick_idx, sim_time, out_events)
				return {"result": "guard_broken", "damage": bleed, "stamina_cost": block_cost, "attacker_stagger": 0.0, "zone": zone}

			CombatFSM.spend_stamina(defender, defender_profile, block_cost, tick_idx, sim_time, out_events)
			var block_kb := kb_dir * (weapon.knockback_speed * 0.45 / maxf(defender_profile.mass, 0.25))
			defender.pending_impulse += block_kb
			out_events.append(CombatEvent.make(CombatEvent.Type.BLOCKED, tick_idx, sim_time, attacker.entity_id, {
				"defender_id": defender.entity_id,
				"attack_id": attacker.attack_id,
				"weapon_id": weapon.id,
				"facing_zone": zone,
				"stamina_cost": block_cost,
				"power": power,
				"position": defender.position,
				"direction": kb_dir,
				"knockback": block_kb,
				"meta": {"passive": false},
			}))
			if not is_ranged and weapon.cleave_max == 1:
				CombatFSM.stop_strike(attacker, 0.08, tick_idx, sim_time, out_events)
			return {"result": "blocked", "damage": 0.0, "stamina_cost": block_cost, "attacker_stagger": 0.0, "zone": zone}

	# Passive frontal shield block (narrower arc, higher stamina cost) while ready and aware.
	if defender_profile.passive_shield and defender_profile.has_shield and not defender.blocking \
			and defender.phase == CombatState.Phase.READY and defender.aware and defender.disorder_t <= 0.0:
		if is_ranged and missile_blocked(defender, defender_profile, from_angle, head_hit):
			out_events.append(CombatEvent.make(CombatEvent.Type.BLOCKED, tick_idx, sim_time, attacker.entity_id, {
				"defender_id": defender.entity_id,
				"attack_id": attacker.attack_id,
				"weapon_id": weapon.id,
				"facing_zone": zone,
				"position": defender.position,
				"direction": kb_dir,
				"meta": {"passive": true, "ranged": true},
			}))
			return {"result": "blocked", "damage": 0.0, "stamina_cost": 0.0, "attacker_stagger": 0.0, "zone": zone}
		if not is_ranged and not weapon.is_bash and from_angle <= defender_profile.passive_arc_deg:
			var passive_cost := defender_profile.shield_block_cost * defender_profile.passive_stamina_mult * power * weapon.guard_stamina_mult
			if defender.stamina >= passive_cost:
				CombatFSM.spend_stamina(defender, defender_profile, passive_cost, tick_idx, sim_time, out_events)
				out_events.append(CombatEvent.make(CombatEvent.Type.BLOCKED, tick_idx, sim_time, attacker.entity_id, {
					"defender_id": defender.entity_id,
					"attack_id": attacker.attack_id,
					"weapon_id": weapon.id,
					"facing_zone": zone,
					"stamina_cost": passive_cost,
					"power": power,
					"position": defender.position,
					"direction": kb_dir,
					"meta": {"passive": true},
				}))
				return {"result": "blocked", "damage": 0.0, "stamina_cost": passive_cost, "attacker_stagger": 0.0, "zone": zone}

	# Unblocked hit.
	defender.hp = maxf(0.0, defender.hp - raw_damage)
	var hit_kb := kb_dir * (weapon.knockback_speed * power / maxf(defender_profile.mass, 0.25))
	defender.pending_impulse += hit_kb
	var flinch_s := weapon.stagger_hit_s if defender.phase in [CombatState.Phase.WINDUP, CombatState.Phase.STRIKE, CombatState.Phase.THROW, CombatState.Phase.SWAP] else weapon.stagger_idle_hit_s
	out_events.append(CombatEvent.make(CombatEvent.Type.HIT_LANDED, tick_idx, sim_time, attacker.entity_id, {
		"defender_id": defender.entity_id,
		"attack_id": attacker.attack_id,
		"weapon_id": weapon.id,
		"facing_zone": zone,
		"damage": raw_damage,
		"power": power,
		"stagger_s": flinch_s,
		"position": defender.position,
		"direction": kb_dir,
		"knockback": hit_kb,
		"meta": {"close_range": close_mult < 1.0},
	}))
	if defender.hp <= 0.0:
		CombatFSM.apply_death(defender, attacker.entity_id, weapon.id, tick_idx, sim_time, out_events)
	else:
		CombatFSM.interrupt(defender, flinch_s, attacker.entity_id, tick_idx, sim_time, out_events)
	return {"result": "hit", "damage": raw_damage, "stamina_cost": 0.0, "attacker_stagger": 0.0, "zone": zone}


## Deterministic fixed-step update across a set of CombatUnits.
## 1. Sorts units by ascending entity_id (independent of caller array order).
## 2. Advances CombatFSM for every living unit.
## 3. Snapshots all simultaneous active melee contacts before mutating phase/hp so two fighters striking on the
##    same tick resolve fairly instead of favoring the smaller entity_id.
## 4. Applies queued impacts in canonical (attacker_id, distance_sq, defender_id) order and numbers event seq.
static func resolve_step(units: Array[CombatUnit], weapons: Dictionary, timings: CombatTimingTable,
		dt: float, tick_idx: int, sim_time: float, out_events: Array[CombatEvent],
		grid: SpatialGrid = null) -> void:
	var ordered: Array[CombatUnit] = units.duplicate()
	ordered.sort_custom(func(a: CombatUnit, b: CombatUnit) -> bool:
		return a.state.entity_id < b.state.entity_id
	)
	var event_start := out_events.size()
	for unit: CombatUnit in ordered:
		CombatFSM.tick(unit.state, unit.profile, unit.intent, weapons, timings, dt, tick_idx, sim_time, out_events, unit.include_prep_raise)

	var pending: Array[Dictionary] = []
	for attacker_unit: CombatUnit in ordered:
		var att := attacker_unit.state
		if not att.alive or att.phase != CombatState.Phase.STRIKE:
			continue
		var weapon: WeaponProfile = weapons.get(att.attack_weapon_id) as WeaponProfile
		if weapon == null:
			continue
		var slots_left := weapon.cleave_max - att.hit_ids.size()
		if slots_left <= 0:
			continue
		var pool: Array = grid.query_radius(att.position, weapon.max_reach, att.entity_id) if grid != null else ordered
		var candidates: Array[Dictionary] = []
		for raw_defender: Variant in pool:
			if not (raw_defender is CombatUnit):
				continue
			var defender_unit: CombatUnit = raw_defender as CombatUnit
			var def := defender_unit.state
			if def.entity_id == att.entity_id or def.side == att.side or not def.alive:
				continue
			if att.hit_ids.has(def.entity_id):
				continue
			if in_weapon_reach(att, def, weapon):
				candidates.append({
					"unit": defender_unit,
					"dist_sq": att.position.distance_squared_to(def.position),
					"id": def.entity_id,
				})
		candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var da: float = float(a["dist_sq"])
			var db: float = float(b["dist_sq"])
			if not is_equal_approx(da, db):
				return da < db
			return int(a["id"]) < int(b["id"])
		)
		for i in mini(slots_left, candidates.size()):
			var target_unit: CombatUnit = candidates[i]["unit"] as CombatUnit
			pending.append({
				"attacker": attacker_unit,
				"defender": target_unit,
				"weapon": weapon,
				"power": att.power,
			})

	# Snapshot pre-impact alive states so simultaneous hits queued on the same tick resolve fairly.
	var start_alive: Dictionary = {}
	for unit: CombatUnit in ordered:
		start_alive[unit.state.entity_id] = unit.state.alive

	for hit: Dictionary in pending:
		var att_u: CombatUnit = hit["attacker"] as CombatUnit
		var def_u: CombatUnit = hit["defender"] as CombatUnit
		var weapon: WeaponProfile = hit["weapon"] as WeaponProfile
		if not bool(start_alive.get(att_u.state.entity_id, false)):
			continue
		resolve_hit(att_u.state, att_u.profile, def_u.state, def_u.profile, weapon,
			tick_idx, sim_time, out_events, false, false, float(hit["power"]), true)
		if grid != null and not def_u.state.alive:
			grid.remove(def_u.state.entity_id)

	for i in range(event_start, out_events.size()):
		out_events[i].seq = i - event_start
