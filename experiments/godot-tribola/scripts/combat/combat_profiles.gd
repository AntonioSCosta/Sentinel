class_name CombatProfiles
extends RefCounted
## Central factory for provisional CP5.0 weapon and unit combat profiles.
## All numbers are configurable starting anchors (3-4 clean hits on regular infantry).

const BASH_WEAPON_ID: StringName = &"shield_bash"
## EXPERIMENTAL Lusitanian Heavy V1.5 (feature/lusitanian-heavy-v15-integration). Only the lusitanian_heavy profile
## uses these; every other unit and the global spear are unchanged. spear_lh: 2.20 m, where the V1.5 spear point meets
## the defender (centre to centre, LUSITANIAN-HEAVY-REACH-DECISION.md). main.gd --lh-reach=2.75 selects the global
## spear instead, for same-seed comparisons. Reversible: delete this block and the profile below.
const LH_OUTFIT := "guerreiro_pesado"
const LH_REACH_M := 2.20
static var lh_weapon_id: StringName = &"spear_lh"


static func default_weapons() -> Dictionary:
	var weapons := _base_weapons()
	var lh := (weapons[&"spear"] as WeaponProfile).duplicate(true) as WeaponProfile
	lh.id = &"spear_lh"
	lh.max_reach = LH_REACH_M
	weapons[&"spear_lh"] = lh
	return weapons


static func _base_weapons() -> Dictionary:
	return {
		&"falcata": WeaponProfile.new({
			"id": &"falcata",
			"min_reach": 0.0,
			"max_reach": 2.05,
			"half_arc_deg": 70.0,
			"cleave_max": 2,
			"base_damage": 32.0,
			"charge_min_mult": 0.85,
			"charge_max_mult": 1.6,
			"hold_max_s": 1.0,
			"attack_stamina_cost": 7.0,
			"min_attack_stamina": 8.0,
			"guard_stamina_mult": 1.25,
			"stagger_hit_s": 0.30,
			"stagger_idle_hit_s": 0.24,
			"knockback_speed": 2.4,
			"lunge_speed": 1.5,
			"timing_key": &"falcata",
		}),
		&"spear": WeaponProfile.new({
			"id": &"spear",
			"is_polearm": true,
			"min_reach": 1.10,
			"max_reach": 2.75,
			"half_arc_deg": 28.0,
			"cleave_max": 1,
			"base_damage": 28.0,
			"charge_min_mult": 0.85,
			"charge_max_mult": 1.45,
			"hold_max_s": 0.9,
			"attack_stamina_cost": 7.0,
			"min_attack_stamina": 8.0,
			"guard_stamina_mult": 1.0,
			"close_range_damage_mult": 0.60,
			"stagger_hit_s": 0.32,
			"stagger_idle_hit_s": 0.24,
			"knockback_speed": 2.8,
			"lunge_speed": 1.3,
			"timing_key": &"spear",
		}),
		&"gladius": WeaponProfile.new({
			"id": &"gladius",
			"min_reach": 0.0,
			"max_reach": 1.85,
			"half_arc_deg": 55.0,
			"cleave_max": 1,
			"base_damage": 28.0,
			"charge_min_mult": 0.85,
			"charge_max_mult": 1.5,
			"hold_max_s": 1.0,
			"attack_stamina_cost": 6.5,
			"min_attack_stamina": 8.0,
			"guard_stamina_mult": 1.0,
			"stagger_hit_s": 0.28,
			"stagger_idle_hit_s": 0.22,
			"knockback_speed": 2.0,
			"lunge_speed": 1.4,
			"timing_key": &"gladius",
		}),
		&"hasta_velitaris": WeaponProfile.new({
			"id": &"hasta_velitaris",
			"is_ranged": true,
			"min_reach": 0.0,
			"max_reach": 1.4,
			"half_arc_deg": 35.0,
			"cleave_max": 1,
			"base_damage": 28.0,
			"charge_min_mult": 0.9,
			"charge_max_mult": 1.3,
			"hold_max_s": 0.8,
			"attack_stamina_cost": 8.0,
			"min_attack_stamina": 8.0,
			"guard_stamina_mult": 1.3,
			"ranged_max_range": 24.0,
			"projectile_speed": 21.0,
			"ammo_default": 3,
			"timing_key": &"hasta_velitaris",
		}),
		&"sling": WeaponProfile.new({
			"id": &"sling",
			"is_ranged": true,
			"min_reach": 0.0,
			"max_reach": 1.2,
			"half_arc_deg": 35.0,
			"cleave_max": 1,
			"base_damage": 22.0,
			"charge_min_mult": 0.9,
			"charge_max_mult": 1.25,
			"hold_max_s": 0.8,
			"attack_stamina_cost": 6.0,
			"min_attack_stamina": 6.0,
			"guard_stamina_mult": 0.85,
			"ranged_max_range": 35.0,
			"projectile_speed": 26.0,
			"ammo_default": 24,
			"timing_key": &"sling",
		}),
		BASH_WEAPON_ID: WeaponProfile.new({
			"id": BASH_WEAPON_ID,
			"is_bash": true,
			"min_reach": 0.0,
			"max_reach": 1.65,
			"half_arc_deg": 65.0,
			"cleave_max": 2,
			"base_damage": 6.0,
			"charge_min_mult": 1.0,
			"charge_max_mult": 1.0,
			"hold_max_s": 0.0,
			"attack_stamina_cost": 12.0,
			"min_attack_stamina": 12.0,
			"guard_stamina_mult": 2.2,
			"stagger_hit_s": 0.55,
			"stagger_idle_hit_s": 0.45,
			"knockback_speed": 4.2,
			"lunge_speed": 1.6,
			"timing_key": &"bash",
		}),
	}


static func default_units() -> Dictionary:
	return {
		&"espadeiro": UnitCombatProfile.new({
			"id": &"espadeiro",
			"display_name": "Lusitanian Swordsman",
			"max_hp": 100.0,
			"walk_speed": 1.6,
			"run_speed": 3.6,
			"mass": 1.0,
			"primary_weapon_id": &"falcata",
			"has_shield": true,
			"shield_arc_deg": 55.0,
			"shield_block_cost": 11.0,
			"flank_arc_deg": 60.0,
			"rear_arc_deg": 135.0,
			"timing_archetype": &"lusitanian_swordsman",
		}),
		&"lanceiro": UnitCombatProfile.new({
			"id": &"lanceiro",
			"display_name": "Lusitanian Spearman",
			"max_hp": 100.0,
			"walk_speed": 1.6,
			"run_speed": 3.5,
			"mass": 1.0,
			"primary_weapon_id": &"spear",
			"secondary_weapon_id": &"falcata",
			"has_shield": true,
			"shield_arc_deg": 55.0,
			"shield_block_cost": 11.0,
			"flank_arc_deg": 60.0,
			"rear_arc_deg": 135.0,
			"timing_archetype": &"lusitanian_spearman",
			"prefers_keep_distance": true,
			"allow_auto_swap_on_distance": false,
		}),
		# EXPERIMENTAL (see LH_OUTFIT): the spearman's numbers, no falcata (V1.5 has no clip to change weapon),
		# the V1.5 clip timings (combat-timings.json, archetype lusitanian_heavy).
		&"lusitanian_heavy": UnitCombatProfile.new({
			"id": &"lusitanian_heavy",
			"display_name": "Lusitanian Heavy (V1.5, experimental)",
			"max_hp": 100.0,
			"walk_speed": 1.6,
			"run_speed": 3.5,
			"mass": 1.0,
			"primary_weapon_id": &"spear_lh",
			"secondary_weapon_id": &"",
			"has_shield": true,
			"shield_arc_deg": 55.0,
			"shield_block_cost": 11.0,
			"flank_arc_deg": 60.0,
			"rear_arc_deg": 135.0,
			"timing_archetype": &"lusitanian_heavy",
			"prefers_keep_distance": true,
			"allow_auto_swap_on_distance": false,
		}),
		&"fundeiro": UnitCombatProfile.new({
			"id": &"fundeiro",
			"display_name": "Lusitanian Slinger",
			"max_hp": 70.0,
			"walk_speed": 1.7,
			"run_speed": 3.8,
			"mass": 0.85,
			"primary_weapon_id": &"sling",
			"secondary_weapon_id": &"falcata",
			"has_shield": false,
			"flank_arc_deg": 60.0,
			"rear_arc_deg": 135.0,
			"timing_archetype": &"legacy",
			"prefers_keep_distance": true,
		}),
		&"legionario": UnitCombatProfile.new({
			"id": &"legionario",
			"display_name": "Roman Legionary",
			"max_hp": 110.0,
			"walk_speed": 1.3,
			"run_speed": 3.0,
			"mass": 1.3,
			"primary_weapon_id": &"gladius",
			"has_shield": true,
			"shield_arc_deg": 70.0,
			"shield_block_cost": 8.0,
			"flank_arc_deg": 65.0,
			"rear_arc_deg": 135.0,
			"timing_archetype": &"roman_heavy",
		}),
		&"velite": UnitCombatProfile.new({
			"id": &"velite",
			"display_name": "Roman Velite",
			"max_hp": 80.0,
			"walk_speed": 1.4,
			"run_speed": 3.4,
			"mass": 0.9,
			"primary_weapon_id": &"hasta_velitaris",
			"secondary_weapon_id": &"gladius",
			"has_shield": true,
			"shield_arc_deg": 60.0,
			"shield_block_cost": 10.0,
			"flank_arc_deg": 60.0,
			"rear_arc_deg": 135.0,
			"timing_archetype": &"roman_light",
			"prefers_keep_distance": true,
		}),
		&"centuriao": UnitCombatProfile.new({
			"id": &"centuriao",
			"display_name": "Roman Centurion",
			"max_hp": 165.0,
			"walk_speed": 1.3,
			"run_speed": 3.0,
			"mass": 1.45,
			"primary_weapon_id": &"gladius",
			"has_shield": true,
			"shield_arc_deg": 72.0,
			"shield_block_cost": 7.5,
			"flank_arc_deg": 68.0,
			"rear_arc_deg": 135.0,
			"base_cohesion": 120.0,
			"timing_archetype": &"legacy",
		}),
		&"viriato": UnitCombatProfile.new({
			"id": &"viriato",
			"display_name": "Viriato",
			"max_hp": 180.0,
			"walk_speed": 1.6,
			"run_speed": 3.8,
			"mass": 1.15,
			"primary_weapon_id": &"falcata",
			"secondary_weapon_id": &"hasta_velitaris",
			"has_shield": true,
			"shield_arc_deg": 60.0,
			"shield_block_cost": 9.5,
			"flank_arc_deg": 60.0,
			"rear_arc_deg": 135.0,
			"base_cohesion": 120.0,
			"timing_archetype": &"legacy",
		}),
	}


static func for_tribola(role: String, outfit: String = "") -> UnitCombatProfile:
	var units := default_units()
	var key := &"espadeiro"
	match role:
		"viriato":
			key = &"viriato"
		"slinger":
			key = &"fundeiro"
		"legionary":
			key = &"legionario"
		"officer":
			key = &"centuriao"
		"velite":
			key = &"velite"
		"warrior":
			key = &"espadeiro" if outfit == "espadeiro" else &"lusitanian_heavy" if outfit == LH_OUTFIT else &"lanceiro"
	var profile := (units[key] as UnitCombatProfile).duplicate(true) as UnitCombatProfile
	if key == &"lusitanian_heavy":
		profile.primary_weapon_id = lh_weapon_id
	return profile
