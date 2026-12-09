class_name CombatUnit
extends RefCounted
## Lightweight composition wrapper owned by Agent (or instantiated standalone in headless combat tests).
## Holds profile, mutable CombatState and per-step FighterIntent for a single combatant.

var profile: UnitCombatProfile
var state: CombatState
var intent: FighterIntent
var include_prep_raise: bool = false


func _init(p_entity_id: int = -1, p_side: StringName = &"lus", p_profile: UnitCombatProfile = null,
		weapons: Dictionary = {}) -> void:
	state = CombatState.new()
	intent = FighterIntent.new()
	if p_profile != null:
		setup(p_entity_id, p_side, p_profile, weapons)


func setup(p_entity_id: int, p_side: StringName, p_profile: UnitCombatProfile, weapons: Dictionary) -> void:
	profile = p_profile
	var table := weapons if not weapons.is_empty() else CombatProfiles.default_weapons()
	state.configure(p_entity_id, p_side, profile, table)
	intent.reset()


func sync_from_body(pos: Vector2, yaw: float, speed_now: float, hp: float, alive: bool, disorder_t: float) -> void:
	state.position = pos
	state.yaw = yaw
	state.speed_now = speed_now
	state.hp = hp
	state.alive = alive
	state.disorder_t = disorder_t
	if not alive:
		state.phase = CombatState.Phase.DEAD
		state.blocking = false
		state.block_kind = &""
