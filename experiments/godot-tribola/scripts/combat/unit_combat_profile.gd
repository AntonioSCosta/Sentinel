class_name UnitCombatProfile
extends Resource
## Provisional combat archetype contract shared across all units (3-4 clean hits baseline for regular soldiers).
## Spearmen default to keeping distance / blocking / bashing instead of auto-swapping strictly by distance.

@export var id: StringName = &""
@export var display_name: String = ""
@export var max_hp: float = 100.0
@export var walk_speed: float = 1.5
@export var run_speed: float = 3.4
@export var mass: float = 1.0
@export var primary_weapon_id: StringName = &"falcata"
@export var secondary_weapon_id: StringName = &""
@export var has_shield: bool = true
@export var shield_arc_deg: float = 60.0
@export var passive_shield: bool = false
@export var passive_arc_deg: float = 45.0
@export var passive_stamina_mult: float = 1.3
@export var weapon_block_arc_deg: float = 55.0
@export var shield_block_cost: float = 10.0
@export var weapon_block_cost: float = 14.0
@export var guard_break_damage_mult: float = 0.5
@export var guard_break_stagger_s: float = 0.70
@export var flank_arc_deg: float = 60.0
@export var rear_arc_deg: float = 135.0
@export var flank_damage_mult: float = 1.5
@export var rear_damage_mult: float = 2.0
@export var max_damage_mult: float = 3.0
@export var disorder_taken_mult: float = 1.75
@export var disorder_dealt_mult: float = 0.60
@export var charge_dealt_mult: float = 1.80
@export var stamina_max: float = 100.0
@export var stamina_regen: float = 28.0
@export var stamina_rest_mult: float = 1.4
@export var stamina_regen_delay_s: float = 0.65
@export var stamina_low_threshold: float = 35.0
@export var stamina_exhaust_recover: float = 30.0
@export var stamina_exhaust_wait_s: float = 1.0
@export var low_stamina_gap_s: float = 0.35
@export var min_guard_stamina: float = 4.0
@export var parry_enabled: bool = true # Experimental per CP5 design decision #1.
@export var parry_window_s: float = 0.18
@export var parry_cooldown_s: float = 0.45
@export var parry_stamina_mult: float = 0.35
@export var parry_attacker_stagger_s: float = 0.80
@export var telegraph_scale: float = 1.0
@export var base_cohesion: float = 100.0
@export var timing_archetype: StringName = &"legacy"
@export var prefers_keep_distance: bool = false
@export var allow_auto_swap_on_distance: bool = false


func _init(overrides: Dictionary = {}) -> void:
	for key: Variant in overrides:
		var prop := StringName(key)
		if prop in self:
			set(prop, overrides[key])


func guard_kind() -> StringName:
	return &"shield" if has_shield else &"weapon"


func is_valid() -> bool:
	return not id.is_empty() \
		and max_hp > 0.0 \
		and walk_speed > 0.0 \
		and run_speed >= walk_speed \
		and mass > 0.0 \
		and not primary_weapon_id.is_empty() \
		and flank_arc_deg > 0.0 \
		and rear_arc_deg > flank_arc_deg \
		and rear_arc_deg <= 180.0 \
		and max_damage_mult >= 1.0 \
		and stamina_max > 0.0
