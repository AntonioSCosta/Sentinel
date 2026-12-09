class_name CombatState
extends RefCounted
## Pure per-combatant fixed-step simulation state with no scene-tree or AnimationPlayer dependency.

enum Phase {
	READY,
	GUARD,
	WINDUP,
	STRIKE,
	RECOVER,
	STAGGER,
	THROW,
	SWAP,
	DEAD,
}

enum FacingZone {
	FRONT,
	FLANK,
	REAR,
}

const PHASE_NAMES: PackedStringArray = [
	"READY",
	"GUARD",
	"WINDUP",
	"STRIKE",
	"RECOVER",
	"STAGGER",
	"THROW",
	"SWAP",
	"DEAD",
]

var entity_id: int = -1
var side: StringName = &"lus"
var position: Vector2 = Vector2.ZERO
var yaw: float = 0.0 # Radians, +Z forward (matching Agent.yaw = atan2(dx, dz)).
var speed_now: float = 0.0
var hp: float = 100.0
var max_hp: float = 100.0
var alive: bool = true

var phase: int = Phase.READY
var phase_t: float = 0.0
var action_t: float = 0.0
var action_kind: int = FighterIntent.Action.NONE
var active_weapon_id: StringName = &"falcata"
var secondary_weapon_id: StringName = &""
var attack_weapon_id: StringName = &""
var attack_id: int = 0
var attack_released: bool = false
var projectile_emitted: bool = false
var swap_applied: bool = false
var hold_t: float = 0.0
var power: float = 1.0
var active_timing: Dictionary = {}
var hit_ids: Dictionary = {} # defender entity_id -> true (at most one hit per target per attack).
var ammo: int = 0

var blocking: bool = false
var block_kind: StringName = &""
var block_t: float = 0.0
var since_block_t: float = 99.0
var parry_ready: bool = true
var parry_enabled_override: int = -1 # -1 inherit profile, 0 disabled, 1 enabled.

var stamina: float = 100.0
var exhausted: bool = false
var regen_wait_t: float = 0.0
var attack_gap_t: float = 0.0
var stagger_dur_s: float = 0.0

var disorder_t: float = 0.0
var charge_t: float = 0.0
var aware: bool = true
var pending_impulse: Vector2 = Vector2.ZERO


func configure(p_entity_id: int, p_side: StringName, profile: UnitCombatProfile, weapons: Dictionary) -> void:
	entity_id = p_entity_id
	side = p_side
	max_hp = profile.max_hp
	hp = profile.max_hp
	alive = true
	stamina = profile.stamina_max
	exhausted = false
	regen_wait_t = 0.0
	attack_gap_t = 0.0
	stagger_dur_s = 0.0
	phase = Phase.READY
	phase_t = 0.0
	action_t = 0.0
	action_kind = FighterIntent.Action.NONE
	active_weapon_id = profile.primary_weapon_id
	secondary_weapon_id = profile.secondary_weapon_id
	attack_weapon_id = &""
	attack_id = 0
	attack_released = false
	projectile_emitted = false
	swap_applied = false
	hold_t = 0.0
	power = 1.0
	active_timing = {}
	hit_ids.clear()
	var primary: WeaponProfile = weapons.get(active_weapon_id)
	ammo = primary.ammo_default if primary != null else 0
	blocking = false
	block_kind = &""
	block_t = 0.0
	since_block_t = 99.0
	parry_ready = true
	disorder_t = 0.0
	charge_t = 0.0
	aware = true
	pending_impulse = Vector2.ZERO


func is_parry_enabled(profile: UnitCombatProfile) -> bool:
	if parry_enabled_override == 0:
		return false
	if parry_enabled_override == 1:
		return true
	return profile.parry_enabled


func stamina_tier(profile: UnitCombatProfile) -> int:
	if exhausted:
		return 2
	if stamina < profile.stamina_low_threshold:
		return 1
	return 0


func attack_progress() -> float:
	var total: float = float(active_timing.get("total_s", 0.0))
	if total <= 0.0:
		return 0.0
	return clampf(action_t / total, 0.0, 1.0)


func strike_progress() -> float:
	var start_s: float = float(active_timing.get("hit_start_s", 0.0))
	var end_s: float = float(active_timing.get("hit_end_s", 0.0))
	if end_s <= start_s:
		return 0.0
	return clampf((action_t - start_s) / (end_s - start_s), 0.0, 1.0)


func consume_impulse() -> Vector2:
	var out := pending_impulse
	pending_impulse = Vector2.ZERO
	return out


func snapshot() -> Dictionary:
	return {
		"id": entity_id,
		"side": String(side),
		"x": snappedf(position.x, 0.0001),
		"z": snappedf(position.y, 0.0001),
		"yaw": snappedf(yaw, 0.0001),
		"hp": snappedf(hp, 0.0001),
		"alive": alive,
		"phase": phase_name(phase),
		"action_t": snappedf(action_t, 0.0001),
		"weapon": String(active_weapon_id),
		"attack_id": attack_id,
		"ammo": ammo,
		"blocking": blocking,
		"stamina": snappedf(stamina, 0.0001),
		"exhausted": exhausted,
		"power": snappedf(power, 0.0001),
		"disorder_t": snappedf(disorder_t, 0.0001),
	}


static func phase_name(p: int) -> String:
	if p >= 0 and p < PHASE_NAMES.size():
		return PHASE_NAMES[p]
	return "UNKNOWN"
