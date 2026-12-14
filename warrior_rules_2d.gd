# Warrior Rules Module — Sentinel 2D Campaign
#
# Provides bounded, data-driven modifiers for the existing 2D combat engine.
# Does NOT replace the combat simulation; all values flow into the existing
# soldier profile / battle simulation systems.
#
# Integration: attach to a Node2D or autoload. Query via WarriorRules.get_modifiers(role).
#
# Design principles (from battle_sim_2d.gd & combat_profiles_2d.gd):
# - Warrior identity is persistent (warrior_id, warrior_name)
# - Profiles are the source of truth for weapon stats (reach, hp, cooldown, etc.)
# - Attributes modulate profiles, they don't override them
# - Survival emerges from stamina/fatigue/morale dynamics, not artificial health inflation
# - Every attribute has a clear gameplay purpose tied to existing engine systems

tool

extends Node2D

## --- Public API ---

# Returns modifiers keyed by name, applied to a soldier profile dictionary.
# The caller merges these into the profile before each combat step.
func get_modifiers(role: String, attributes: Dictionary, equipment: Dictionary = {}): Dictionary {
	var base = _default_modifiers(role, attributes)
	var eq = _equipment_modifiers(equipment)
	
	# Merge: equipment overrides base only where explicitly defined
	var result = {}
	for k in base:
		if k in eq and eq[k] != null:
			result[k] = eq[k]
		else:
			result[k] = base[k]
	for k in eq:
		if not (k in result):
			result[k] = eq[k]
	
	return result
}

# --- Core Modifiers (bounded, documented, engine-consumable) ---

func _default_modifiers(role: String, attributes: Dictionary) -> Dictionary:
	var level = attributes.get("level", 1)
	var weapon_prof = attributes.get("weapon_proficiency", 0)
	var def_skill = attributes.get("defensive_skill", 0)
	var endurance = attributes.get("endurance", 0)
	var discipline = attributes.get("discipline", 0)
	var courage = attributes.get("courage", 0)
	var leadership = attributes.get("leadership", 0)
	
	# --- Weapon Proficiency ---
	# Increases accuracy (melee_min/melee_max shift toward center) and reduces cooldown.
	# Bounded: +0.5% per point, max +30% at prof 60.
	var wp_mod = _clamp(weapon_prof * 0.005, 0.0, 0.3)
	
	# --- Defensive Skill ---
	# Increases shield_front_mult (better block) and reduces flank_bonus applied by enemies.
	# Bounded: shield_front_mult improved by up to 0.08 at def_skill 100.
	var ds_mod = _clamp(def_skill * 0.0008, 0.0, 0.08)
	
	# --- Endurance ---
	# Affects stamina regeneration rate and stamina damage per combat action.
	# Bounded: regen multiplier 1.0..1.5, stamina drain reduced by up to 40%.
	var end_mod = _clamp(endurance * 0.004, 0.0, 0.4)
	
	# --- Discipline ---
	# Affects formation morale regen and reduces disorder accumulation.
	# Bounded: morale_regen improved by up to 0.05 per discipline point, max +0.25.
	var disc_mod = _clamp(discipline * 0.0025, 0.0, 0.25)
	
	# --- Courage ---
	# Affects panic threshold: modifies the morale level at which routing checks trigger.
	# Bounded: routing threshold lowered by up to 15 points at courage 100.
	var cou_mod = _clamp(courage * 0.15, 0.0, 15.0)
	
	# --- Leadership ---
	# Provides aura radius effect on ally morale regen. Only applies in formation.
	# Bounded: aura radius tiles, ally morale regen bonus up to +0.10.
	var led_mod = _clamp(leadership * 0.002, 0.0, 0.20)
	
	return {
		"weapon_proficiency_mod": wp_mod,
		"defensive_skill_mod": ds_mod,
		"endurance_mod": end_mod,
		"discipline_mod": disc_mod,
		"courage_mod": cou_mod,
		"leadership_mod": led_mod,
	}

func _equipment_modifiers(equipment: Dictionary) -> Dictionary:
	"""Equipment-specific modifiers that stack with attribute modifiers.
	
	Equipment keys expected: weapon_type (falcata, gladius, spear, javelin, sling),
	shield_type (caetra, scutum, helmet, body_protection),
	or general fields: protection, fatigue, mobility, reach, combat_effectiveness.
	"""
	var result = {}
	
	var weapon = equipment.get("weapon_type", "")
	var shield = equipment.get("shield_type", "")
	var protection = equipment.get("protection", 0)
	var fatigue = equipment.get("fatigue", 0)
	var mobility = equipment.get("mobility", 0)
	var reach_bonus = equipment.get("reach_bonus", 0.0)
	
	# Shield protection (modulates shield_front_mult in profiles)
	if shield == "scutum":
		# Roman scutum: high frontal protection, severe mobility penalty
		result["shield_front_mult"] = 0.45 + protection * 0.005  # base ~0.45, improved by protection
		result["shield_side_mult"] = 0.25  # reduced side protection
	elif shield == "caetra":
		# Lusitanian caetra: moderate frontal protection, good mobility
		result["shield_front_mult"] = 0.55 + protection * 0.003
		result["shield_side_mult"] = 0.35
	else:
		result["shield_front_mult"] = 1.0  # no shield / default
		result["shield_side_mult"] = 1.0
	
	# Weapon reach adjustment
	if weapon == "spear" or weapon == "lance":
		result["reach"] = 20.0 + reach_bonus  # base reach for spear
	elif weapon == "falcata":
		result["reach"] = 15.0 + reach_bonus  # base reach for falcata
	elif weapon == "gladius":
		result["reach"] = 12.0 + reach_bonus  # base reach for gladius
	elif weapon == "javelin" or weapon == "sling":
		result["range_px"] = 200.0 + reach_bonus  # ranged range bonus
	
	# Fatigue penalty (reduces stamina recovery rate)
	if fatigue > 0:
		result["stamina_recovery_multiplier"] = 1.0 - fatigue * 0.005  # e.g., 10 fatigue = 0.95x recovery
	else:
		result["stamina_recovery_multiplier"] = 1.0
	
	# Mobility penalty (reduces speed_mult in formation mods)
	if mobility < 0:
		result["speed_mult_penalty"] = 1.0 + mobility * 0.01  # e.g., -5 mobility = 0.95x speed
	else:
		result["speed_mult_penalty"] = 1.0
	
	return result

## --- Encirclement & Support ---

# Computes the encirclement modifier based on nearby enemies and ally support.
# Returns a dict with "encirclement_penalty" and "support_bonus".
# Caller applies these to the soldier's combat state.
func compute_encirclement(warrior_pos: Vector2, ally_positions: Array[Vector2], enemy_positions: Array[Vector2], radius: float = 30.0) -> Dictionary:
	var allies_in_range = 0
	var enemies_in_range = 0
	
	for pos in ally_positions:
		if warrior_pos.distance_to(pos) <= radius:
			allies_in_range += 1
	
	for pos in enemy_positions:
		if warrior_pos.distance_to(pos) <= radius:
			enemies_in_range += 1
	
	# Encirclement penalty: increases as enemy count grows
	# Threshold: 3+ enemies within radius = significant penalty
	var enc_penalty = 0.0
	if enemies_in_range >= 3:
		enc_penalty = _clamp((enemies_in_range - 2) * 0.05, 0.0, 0.25)
	
	# Support bonus from allies within radius
	var support_bonus = 0.0
	if allies_in_range > 0:
		# Discipline modulates support effectiveness
		# (handled by caller applying discipline_mod to this bonus)
		support_bonus = 0.05 * allies_in_range  # +0.05 per ally, capped elsewhere
	
	return {
		"encirclement_penalty": enc_penalty,
		"support_bonus": support_bonus,
		"allies_nearby": allies_in_range,
		"enemies_nearby": enemies_in_range,
	}

# --- Helpers ---

func _clamp(value: float, min_val: float, max_val: float) -> float:
	if value < min_val: return min_val
	if value > max_val: return max_val
	return value