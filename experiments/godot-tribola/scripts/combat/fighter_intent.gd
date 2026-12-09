class_name FighterIntent
extends RefCounted
## Per-step input contract emitted by any combatant controller (player, AI, isometric or test bot).
## The combat simulation consumes FighterIntent strictly in fixed steps and stays agnostic to camera and genre.

enum Gait {
	WALK,
	RUN,
	CROUCH,
}

enum Action {
	NONE,
	PRIMARY,
	BASH,
	THROW,
	SWAP_WEAPON,
}

var move_dir: Vector2 = Vector2.ZERO
var gait: int = Gait.WALK
var aim_yaw: float = 0.0
var has_aim: bool = false
var action: int = Action.NONE
var attack_hold: bool = false
var guard: bool = false
var target_id: int = -1


func reset() -> void:
	move_dir = Vector2.ZERO
	gait = Gait.WALK
	aim_yaw = 0.0
	has_aim = false
	action = Action.NONE
	attack_hold = false
	guard = false
	target_id = -1


func copy() -> FighterIntent:
	var out := FighterIntent.new()
	out.move_dir = move_dir
	out.gait = gait
	out.aim_yaw = aim_yaw
	out.has_aim = has_aim
	out.action = action
	out.attack_hold = attack_hold
	out.guard = guard
	out.target_id = target_id
	return out


func to_dict() -> Dictionary:
	return {
		"move_x": snappedf(move_dir.x, 0.0001),
		"move_z": snappedf(move_dir.y, 0.0001),
		"gait": gait,
		"aim_yaw": snappedf(aim_yaw, 0.0001),
		"has_aim": has_aim,
		"action": action,
		"attack_hold": attack_hold,
		"guard": guard,
		"target_id": target_id,
	}


static func from_dict(data: Dictionary) -> FighterIntent:
	var out := FighterIntent.new()
	out.move_dir = Vector2(float(data.get("move_x", 0.0)), float(data.get("move_z", 0.0)))
	out.gait = int(data.get("gait", Gait.WALK))
	out.aim_yaw = float(data.get("aim_yaw", 0.0))
	out.has_aim = bool(data.get("has_aim", false))
	out.action = int(data.get("action", Action.NONE))
	out.attack_hold = bool(data.get("attack_hold", false))
	out.guard = bool(data.get("guard", false))
	out.target_id = int(data.get("target_id", -1))
	return out
