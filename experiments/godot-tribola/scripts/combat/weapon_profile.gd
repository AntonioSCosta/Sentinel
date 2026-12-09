class_name WeaponProfile
extends Resource
## Provisional, data-configurable weapon contract shared by player and AI combatants.

@export var id: StringName = &""
@export var is_ranged: bool = false
@export var is_polearm: bool = false
@export var is_bash: bool = false
@export var min_reach: float = 0.0
@export var max_reach: float = 1.9
@export var half_arc_deg: float = 60.0
@export var cleave_max: int = 1
@export var base_damage: float = 30.0
@export var charge_min_mult: float = 0.8
@export var charge_max_mult: float = 1.6
@export var hold_max_s: float = 1.0
@export var overhold_s: float = 1.5
@export var overhold_stamina_per_s: float = 10.0
@export var attack_stamina_cost: float = 7.0
@export var min_attack_stamina: float = 8.0
@export var allow_exhausted_primary: bool = false
@export var guard_stamina_mult: float = 1.0
@export var close_range_damage_mult: float = 1.0
@export var stagger_hit_s: float = 0.30
@export var stagger_idle_hit_s: float = 0.24
@export var knockback_speed: float = 2.2
@export var lunge_speed: float = 1.4
@export var ranged_max_range: float = 30.0
@export var projectile_speed: float = 21.0
@export var ammo_default: int = 0
@export var timing_key: StringName = &"melee"


func _init(overrides: Dictionary = {}) -> void:
	for key: Variant in overrides:
		var prop := StringName(key)
		if prop in self:
			set(prop, overrides[key])


func half_arc_cos() -> float:
	return cos(deg_to_rad(clampf(half_arc_deg, 0.0, 180.0)))


func charge_power(hold_seconds: float) -> float:
	if hold_max_s <= 0.0:
		return charge_max_mult
	var ratio := clampf(hold_seconds / hold_max_s, 0.0, 1.0)
	return lerpf(charge_min_mult, charge_max_mult, ratio)


func is_valid() -> bool:
	return not id.is_empty() \
		and min_reach >= 0.0 \
		and max_reach > min_reach \
		and half_arc_deg > 0.0 \
		and half_arc_deg <= 180.0 \
		and cleave_max >= 1 \
		and base_damage >= 0.0 \
		and charge_min_mult > 0.0 \
		and charge_max_mult >= charge_min_mult
