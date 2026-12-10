class_name EngagementDirector
extends RefCounted
## Symmetric per-defender engagement, flanking slot and attack-token director for core_cp5.
## Applies identically to player-controlled heroes, allied fighters and enemy soldiers with ascending entity_id
## tie-breaks, distance hysteresis and real phase-backed concurrent attack counting (no ghost regex tokens).

const INNER_ANGLES_DEG: PackedFloat32Array = [0.0, 105.0, -105.0, 180.0, 55.0, -55.0]
const DEFAULT_ENGAGE_RADIUS_M := 6.5
const DEFAULT_HYSTERESIS_M := 0.65

var engage_radius_m: float = DEFAULT_ENGAGE_RADIUS_M
var hysteresis_m: float = DEFAULT_HYSTERESIS_M

var _assignments: Dictionary = {}        # attacker_id -> Dictionary assignment
var _prev_engaged: Dictionary = {}       # defender_id -> Array[int] attacker_ids engaged last refresh
var _prev_slot_deg: Dictionary = {}      # attacker_id -> float last chosen relative angle (deg)
var _attacker_counts: Dictionary = {}    # defender_id -> int melee attackers targeting defender
var _active_swings: Dictionary = {}      # defender_id -> int active WINDUP/STRIKE + same-tick claims
var _active_swing_ids: Dictionary = {}   # defender_id -> Dictionary[attacker_id -> true]


func reset() -> void:
	_assignments.clear()
	_prev_engaged.clear()
	_prev_slot_deg.clear()
	_attacker_counts.clear()
	_active_swings.clear()
	_active_swing_ids.clear()


static func max_inner_slots_for(difficulty: int) -> int:
	return 3 if difficulty >= 2 else 2


static func max_concurrent_attackers_for(difficulty: int) -> int:
	return 2 if difficulty >= 2 else 1


## Rebuilds deterministic slot assignments and active swing counts from current CombatUnit snapshots.
## `target_map`: attacker entity_id (int) -> defender entity_id (int).
func refresh(units: Array[CombatUnit], target_map: Dictionary, weapons: Dictionary, difficulty: int = 1) -> void:
	_assignments.clear()
	_attacker_counts.clear()
	_active_swings.clear()
	_active_swing_ids.clear()

	var by_id: Dictionary = {}
	var ordered_ids: Array[int] = []
	for u: CombatUnit in units:
		if u == null or not u.state.alive or u.state.phase == CombatState.Phase.DEAD:
			continue
		by_id[u.state.entity_id] = u
		ordered_ids.append(u.state.entity_id)
	ordered_ids.sort()

	var groups: Dictionary = {} # defender_id -> Array[Dictionary]
	for att_id: int in ordered_ids:
		var def_id: int = int(target_map.get(att_id, -1))
		if def_id < 0 or def_id == att_id or not by_id.has(def_id):
			_prev_slot_deg.erase(att_id)
			continue
		var att_u: CombatUnit = by_id[att_id] as CombatUnit
		var def_u: CombatUnit = by_id[def_id] as CombatUnit
		if att_u.state.side == def_u.state.side:
			continue
		var weapon: WeaponProfile = weapons.get(att_u.state.active_weapon_id) as WeaponProfile
		if weapon != null and weapon.is_ranged:
			continue
		if not groups.has(def_id):
			groups[def_id] = []
		var dist := att_u.state.position.distance_to(def_u.state.position)
		var was_eng := false
		if _prev_engaged.has(def_id):
			was_eng = (_prev_engaged[def_id] as Array).has(att_id)
		var eff_dist := dist - (hysteresis_m if was_eng else 0.0)
		var is_swinging := att_u.state.phase in [CombatState.Phase.WINDUP, CombatState.Phase.STRIKE]
		if is_swinging:
			eff_dist -= 1.5
		(groups[def_id] as Array).append({
			"id": att_id,
			"unit": att_u,
			"weapon": weapon,
			"dist": dist,
			"eff_dist": eff_dist,
			"is_swinging": is_swinging,
		})
		_attacker_counts[def_id] = int(_attacker_counts.get(def_id, 0)) + 1
		if is_swinging:
			if not _active_swing_ids.has(def_id):
				_active_swing_ids[def_id] = {}
			(_active_swing_ids[def_id] as Dictionary)[att_id] = true
			_active_swings[def_id] = (_active_swing_ids[def_id] as Dictionary).size()

	var next_engaged: Dictionary = {}
	var inner_cap := max_inner_slots_for(difficulty)
	var def_ids: Array = groups.keys()
	def_ids.sort()
	for raw_def_id: Variant in def_ids:
		var def_id: int = int(raw_def_id)
		var def_u: CombatUnit = by_id[def_id] as CombatUnit
		var entries: Array = groups[def_id] as Array
		entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ea: float = float(a["eff_dist"])
			var eb: float = float(b["eff_dist"])
			if not is_equal_approx(ea, eb):
				return ea < eb
			return int(a["id"]) < int(b["id"])
		)

		var eng_ids: Array[int] = []
		var used_angles_deg: Array[float] = []
		var front_taken := false
		var waiter_idx := 0
		var waiter_total := maxi(1, entries.size() - inner_cap)

		for rank in entries.size():
			var e: Dictionary = entries[rank] as Dictionary
			var att_id: int = int(e["id"])
			var att_u: CombatUnit = e["unit"] as CombatUnit
			var weapon: WeaponProfile = e["weapon"] as WeaponProfile
			var dist: float = float(e["dist"])
			var is_swinging: bool = bool(e["is_swinging"])
			var in_inner := (rank < inner_cap and (dist <= engage_radius_m + hysteresis_m or rank == 0)) or is_swinging

			var rel_deg := _relative_bearing_deg(def_u.state, att_u.state.position)
			var chosen_deg := rel_deg
			var slot_r := _inner_radius(weapon, att_u.profile)
			if in_inner:
				eng_ids.append(att_id)
				chosen_deg = _pick_inner_angle(att_id, rel_deg, used_angles_deg, front_taken)
				used_angles_deg.append(chosen_deg)
				if absf(chosen_deg) <= 55.0:
					front_taken = true
			else:
				var max_r := weapon.max_reach if weapon != null else 1.9
				slot_r = maxf(3.1, max_r * 1.68)
				var base_deg := 135.0 if front_taken else 60.0
				chosen_deg = _wrap_deg(base_deg + float(waiter_idx) * (360.0 / float(waiter_total)))
				waiter_idx += 1

			_prev_slot_deg[att_id] = chosen_deg
			var world_yaw := def_u.state.yaw + deg_to_rad(chosen_deg)
			var slot_pos := def_u.state.position + CombatFSM.forward_of(world_yaw) * slot_r
			_assignments[att_id] = {
				"defender_id": def_id,
				"engaged": in_inner,
				"rank": rank,
				"slot_deg": chosen_deg,
				"slot_radius": slot_r,
				"slot_pos": slot_pos,
				"is_flank_slot": absf(chosen_deg) >= 75.0,
			}
		next_engaged[def_id] = eng_ids
	_prev_engaged = next_engaged


func get_assignment(attacker_id: int) -> Dictionary:
	return _assignments.get(attacker_id, {}) as Dictionary


func attacker_count(defender_id: int, exclude_attacker_id: int = -1, target_map: Dictionary = {}) -> int:
	var c: int = int(_attacker_counts.get(defender_id, 0))
	if exclude_attacker_id >= 0 and int(target_map.get(exclude_attacker_id, -1)) == defender_id:
		c = maxi(0, c - 1)
	return c


func active_swing_count(defender_id: int) -> int:
	return int(_active_swings.get(defender_id, 0))


## Grants a concurrent melee swing lease strictly bounded by max_concurrent_attackers_for(difficulty),
## regardless of whether the defender is currently staggered.
func try_claim_attack(attacker_id: int, defender_id: int, difficulty: int = 1) -> bool:
	var assign := get_assignment(attacker_id)
	if not assign.is_empty():
		if int(assign["defender_id"]) == defender_id and not bool(assign["engaged"]):
			return false
	var swung: Dictionary = _active_swing_ids.get(defender_id, {}) as Dictionary
	if swung.has(attacker_id):
		return true
	var limit := max_concurrent_attackers_for(difficulty)
	if swung.size() >= limit:
		return false
	swung[attacker_id] = true
	_active_swing_ids[defender_id] = swung
	_active_swings[defender_id] = swung.size()
	return true


static func _inner_radius(weapon: WeaponProfile, profile: UnitCombatProfile) -> float:
	var max_r := weapon.max_reach if weapon != null else 1.9
	var min_r := weapon.min_reach if weapon != null else 0.0
	var keep := (weapon != null and weapon.is_polearm) or (profile != null and profile.prefers_keep_distance)
	return maxf(min_r + 0.40, max_r * (0.84 if keep else 0.78))


static func _wrap_deg(deg: float) -> float:
	return rad_to_deg(CombatResolver.wrap_angle(deg_to_rad(deg)))


static func _relative_bearing_deg(defender: CombatState, point: Vector2) -> float:
	var to_p := point - defender.position
	if to_p.length_squared() < 1e-10:
		return 0.0
	var world_ang := atan2(to_p.x, to_p.y)
	return _wrap_deg(rad_to_deg(world_ang - defender.yaw))


func _pick_inner_angle(att_id: int, rel_deg: float, used_deg: Array[float], front_taken: bool) -> float:
	if used_deg.is_empty():
		return _wrap_deg(clampf(rel_deg, -180.0, 180.0))
	var has_prev := _prev_slot_deg.has(att_id)
	var prev_deg := float(_prev_slot_deg.get(att_id, rel_deg))
	var best_deg := 105.0
	var best_score := INF
	for cand: float in INNER_ANGLES_DEG:
		var min_sep := 180.0
		for u: float in used_deg:
			min_sep = minf(min_sep, absf(_wrap_deg(cand - u)))
		var travel := absf(_wrap_deg(cand - rel_deg)) / 180.0
		var score := travel
		# Strongly prefer unoccupied flank/rear slots once a teammate pins the defender's front.
		if front_taken:
			if absf(cand) >= 95.0 and absf(cand) <= 130.0:
				score -= 0.95
			elif absf(cand) >= 165.0:
				score -= 0.80
			elif absf(cand) <= 55.0:
				score += 1.25
		if min_sep < 75.0:
			score += (75.0 - min_sep) * 0.06
		if has_prev and absf(_wrap_deg(cand - prev_deg)) < 25.0:
			score -= 0.25 # angular stickiness prevents flip-flopping left/right behind a foe
		if score < best_score:
			best_score = score
			best_deg = cand
	return best_deg
