class_name TacticalTypes
extends RefCounted
## Shared types, enums, and integration adapter contracts for Tactical Command Lab V1.
## No combat rules, damage, weapon logic, or combat animations live here.

enum OrderType {
	HOLD,
	MOVE,
	FOLLOW,
	RETREAT,
}

enum GroupPhase {
	IDLE_HOLD,
	MOVING,
	REORGANIZING,
	FOLLOWING,
	RETREATING,
}

enum FormationType {
	LINE,
	WEDGE,
	COLUMN,
	ESCORT,
}

static func order_name(t: int) -> String:
	match t:
		OrderType.HOLD: return "Hold Position"
		OrderType.MOVE: return "Move"
		OrderType.FOLLOW: return "Follow Viriato"
		OrderType.RETREAT: return "Withdraw"
	return "Idle"

static func phase_name(p: int) -> String:
	match p:
		GroupPhase.IDLE_HOLD: return "Holding"
		GroupPhase.MOVING: return "Moving"
		GroupPhase.REORGANIZING: return "Reorganizing"
		GroupPhase.FOLLOWING: return "Following Viriato"
		GroupPhase.RETREATING: return "Withdrawing"
	return "Ready"

## Future integration hook for OpenCode's combat prototype (prototype/combat-system-v1).
## Tactical Command Lab delegates combat-readiness and engagement state through this
## interface without embedding damage or weapon rules in tactical modules.
class CombatAdapter extends RefCounted:
	func can_accept_order(_group_id: int, _order_type: int) -> bool:
		return true

	func on_group_order_changed(_group_id: int, _order_type: int) -> void:
		pass

	func get_engagement_state(_unit_id: int) -> Dictionary:
		return {"engaged": false, "locked_in_melee": false, "can_maneuver": true}

## Future integration hook for Codex's definitive character rigs.
## Currently backed by provisional Troops meshes; swapping to final character prefabs
## only requires implementing this adapter.
class CharacterVisualAdapter extends RefCounted:
	func spawn_visual(_archetype_id: String, _variant: int) -> Node3D:
		return null

	func apply_locomotion(_visual_root: Node3D, _speed: float, _crouch: bool, _dt: float) -> void:
		pass
