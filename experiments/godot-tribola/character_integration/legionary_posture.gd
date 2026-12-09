extends "res://character_integration/equipped_pose.gd"
## Roman Grip posture. The hands always carry the same calibrated socket.
## Locomotion is evaluated by the caller before any upper-body changes.

const RAISE_TIME := 0.56
const CARRY_SHIELD := Vector3(0.39, -0.342, 0.039)
const CARRY_SHIELD_ANGLES := Vector3(-9, 62, 12)
const CARRY_SHIELD_ELBOW := Vector3(0.26, -0.78, -0.62)
const CARRY_SWORD_ELBOW := Vector3(-0.37, -0.85, -0.61)
const GUARD_SWORD_ELBOW := Vector3(-0.48, -1.0, -0.33)
const READY_WRIST := {
	&"guard": Vector3(-0.26, -0.11, 0.25),
	&"walk": Vector3(-0.27, -0.14, 0.23),
	&"run": Vector3(-0.28, -0.14, 0.24),
	&"block": Vector3(-0.29, -0.16, 0.20),
}
const CARRY_CLEARANCE := [Vector2(0.04, 0.0), Vector2(0.076, 0.0), Vector2(0.084, 0.05)]
const WRIST_LIMIT := PI * 24.0 / 180.0
const STRIKE_WRIST_LIMIT := PI * 36.0 / 180.0
## Fixed fit of the narrower M3.5 hilt to the closed Grip_Right mesh.
## Translation and fitted axis in the imported item's +Y tip frame.
const HILT_SEAT := Vector3(0.0087, 0.0075, -0.0074)
const HILT_AXIS := Vector3(-0.319, 0.940, -0.129)

var combat_mode := false
var preparing_strike := false
var guard_blend := 0.0
var _lift := 0.0
var _carry_shift := Vector2.ZERO
var _carry_fit_offset := Vector3.ZERO
var _walk_swing_gain := 0.87
var _carry_wrist := Vector3(-0.275, -0.32, 0.035)
var _ready_wrist: Vector3 = READY_WRIST.guard
var _arm_rest_hinge: Basis
var _fore_rest_hinge: Basis
var _hand_rest: Basis
var _rest_front: Vector3
var _sword_tip := Vector3.ZERO
var _ground_height: Callable
var _roll := 0.0
var _sword_stride := 0.0
var _sword_stride_blend := 0.0


func setup(rig: Skeleton3D, shield_pivot: Node3D, sword_pivot: Node3D) -> bool:
	if not super.setup(rig, shield_pivot, sword_pivot):
		return false
	for side in ["Left", "Right"]:
		var id := rig.find_bone("mixamorig_" + side + "Shoulder")
		if id < 0:
			return false
		bones[side + "Shoulder"] = id
	sword.transform *= Transform3D(Basis(Quaternion(Vector3.UP, HILT_AXIS.normalized())), HILT_SEAT)
	var upper := rig.get_bone_global_rest(right[0])
	var forearm := rig.get_bone_global_rest(right[1])
	var wrist := rig.get_bone_global_rest(right[2])
	var hinge := (forearm.origin - upper.origin).cross(wrist.origin - forearm.origin).normalized()
	_arm_rest_hinge = _hinge_basis(Vector3.UP, upper.basis.inverse() * hinge).inverse()
	_fore_rest_hinge = _hinge_basis(Vector3.UP, forearm.basis.inverse() * hinge).inverse()
	_hand_rest = rig.get_bone_rest(right[2]).basis.orthonormalized()
	_rest_front = rig.get_bone_global_rest(bones.Spine2).basis.inverse() * Vector3.BACK
	for mesh: MeshInstance3D in sword.find_children("*", "MeshInstance3D", true, false):
		var local := sword.global_transform.affine_inverse() * mesh.global_transform
		for point in mesh.mesh.get_faces():
			var candidate := local * point
			if candidate.y > _sword_tip.y:
				_sword_tip = candidate
	return true


func set_ground(height_at: Callable) -> void:
	_ground_height = height_at


func apply(delta: float, state: StringName, facing: Vector3, attack_phase: float) -> void:
	var slot := _update_targets(delta, state, attack_phase)
	var raised := combat_mode or preparing_strike or state in [&"attack", &"block"]
	var has_equipment := shield.visible or sword.visible
	_lift = move_toward(_lift, float(raised and has_equipment), delta / RAISE_TIME)
	guard_blend = smoothstep(0.0, 1.0, _lift)
	_pose_torso(delta, state, slot, facing)
	var chest := _chest(facing)
	_relax_free_arm(left, chest, slot, 1.0 - _guard_weight)
	_relax_free_arm(right, chest, slot, 1.0 - _sword_weight)
	if _sword_weight > 0.002:
		_pose_sword(chest, slot, delta)
	if _guard_weight > 0.002:
		_pose_shield(chest, slot, delta)
	skeleton.force_update_all_bone_transforms()


func _pose_torso(_delta: float, _state: StringName, slot: StringName, facing: Vector3) -> void:
	var relaxed := 1.0 - guard_blend
	if relaxed > 0.001:
		_relax_torso(facing, relaxed, slot)
	if _guard_weight * guard_blend > 0.002:
		_level_spine(facing, _extension * _guard_weight * guard_blend)


func _relax_torso(facing: Vector3, weight: float, slot: StringName) -> void:
	var forward := world("Spine2").basis * _rest_front
	forward.y = 0.0
	facing.y = 0.0
	# Keep some counter-rotation against the pelvis and all of the gait pitch.
	var yaw := forward.signed_angle_to(facing, Vector3.UP) * weight * 0.38
	for index in SPINE_SHARE.size():
		var id: int = bones[["Spine", "Spine1", "Spine2"][index]]
		_set_world_rotation(id, Basis(Vector3.UP, yaw * SPINE_SHARE[index]) * _world(id).basis)
	var lowering := weight * (0.50 if slot == &"run" else 0.78)
	for side in ["Left", "Right"]:
		var clavicle: int = bones[side + "Shoulder"]
		var start := _world(clavicle)
		var axis := (world(side + "Arm").origin - start.origin).normalized()
		var level := Vector3(axis.x, 0.0, axis.z).normalized()
		var lowered := (level + Vector3.DOWN * 0.13).normalized()
		_set_world_rotation(clavicle, Basis(Quaternion(axis, axis.slerp(lowered, lowering))) * start.basis)


func _relax_free_arm(chain: PackedInt32Array, chest: Transform3D, slot: StringName, weight: float) -> void:
	if weight < 0.002:
		return
	var arm := _world(chain[0])
	var forearm := _world(chain[1])
	var upper_dir := (forearm.origin - arm.origin).normalized()
	var side := 1.0 if chain[0] == left[0] else -1.0
	var aim := _relaxed_upper_direction(upper_dir, side, chest.basis, slot, weight)
	_set_world_rotation(chain[0], Basis(Quaternion(upper_dir, aim)) * arm.basis)
	if slot == &"guard":
		# The recovered idle still holds its right elbow partly bent. Release it
		# above the waist while retaining the source stance and breathing.
		forearm = _world(chain[1])
		var direction := (_world(chain[2]).origin - forearm.origin).normalized()
		var rest := (chest.basis * Vector3(side * 0.11, -1.0, 0.15)).normalized()
		_set_world_rotation(chain[1], Basis(Quaternion(direction, direction.slerp(rest, weight * 0.79))) * forearm.basis)
	var hand := _world(chain[2]).basis.get_rotation_quaternion()
	var neutral := (_world(chain[1]).basis * skeleton.get_bone_rest(chain[2]).basis).get_rotation_quaternion()
	var soften := 0.54 * weight
	_set_world_rotation(chain[2], Basis(hand.slerp(neutral, soften)))


func _relaxed_upper_direction(upper_dir: Vector3, side: float, chest: Basis, slot: StringName, weight: float) -> Vector3:
	var swing := upper_dir.dot(chest.z)
	var wide := 0.17 if slot == &"run" else 0.13
	var gain := _walk_swing_gain if slot == &"walk" else 0.87
	var forward := clampf(swing * gain, -0.59, 0.61) if slot != &"guard" else -0.04
	var ease := weight * (0.53 if slot == &"run" else 0.79)
	return upper_dir.slerp((chest * Vector3(side * wide, -0.96, forward)).normalized(), ease)


func _arm_swing(chain: PackedInt32Array, chest: Transform3D, slot: StringName) -> float:
	var reach := _world(chain[2]).origin - _world(chain[0]).origin
	var scale := 0.27 if slot == &"walk" else (0.094 if slot == &"run" else 0.048)
	return clampf(reach.dot(chest.basis.z), -0.24, 0.24) * scale


func _pose_shield(chest: Transform3D, slot: StringName, delta: float) -> void:
	var swing := _arm_swing(left, chest, slot)
	var offset := CARRY_SHIELD + _carry_fit_offset + Vector3(0.0, 0.02 if slot == &"run" else 0.0, swing)
	var pole := chest.basis * CARRY_SHIELD_ELBOW.lerp(SHIELD_ELBOW, guard_blend)
	var hand: Transform3D
	if guard_blend >= 0.999:
		_carry_shift = _carry_shift.lerp(Vector2.ZERO, 1.0 - exp(-23.0 * delta))
		hand = _combat_shield_hand(chest, pole, delta)
	else:
		var carry_angles := CARRY_SHIELD_ANGLES + Vector3(0.0, (CARRY_SHIELD.z + swing) * 62.0, 0.0)
		var carry_item := _carry_shield_item(chest, offset, carry_angles)
		hand = carry_item * _shield_socket
		if guard_blend > 0.001:
			hand = hand.interpolate_with(_combat_shield_hand(chest, chest.basis * SHIELD_ELBOW, delta), guard_blend)
		else:
			_clearance = _clearance.lerp(Vector3.ZERO, 1.0 - exp(-27.0 * delta))
		hand = _carry_shield_clearance(hand, chest, pole, delta)
	_solve_arm(left, hand, pole, _guard_weight)


func _carry_shield_item(chest: Transform3D, offset: Vector3, angles: Vector3) -> Transform3D:
	return chest * Transform3D(Basis.from_euler(angles * (PI / 180.0)), offset)


func _carry_shield_clearance(hand: Transform3D, chest: Transform3D, pole: Vector3, delta: float) -> Transform3D:
	var limbs := _clearance_segments()
	var best := Vector2.ZERO
	var score := _clearance_overlap(_shield_reach(hand), pole, limbs)
	if score > 0.003:
		for shift: Vector2 in CARRY_CLEARANCE:
			var candidate := hand.translated(chest.basis * Vector3(shift.x, 0.0, shift.y))
			var overlap := _clearance_overlap(_shield_reach(candidate), pole, limbs) + shift.length() * 0.04
			if overlap < score:
				score = overlap
				best = shift
	_carry_shift = _carry_shift.lerp(best, 1.0 - exp(-23.0 * delta))
	return _shield_reach(hand.translated(chest.basis * Vector3(_carry_shift.x, 0.0, _carry_shift.y)))


func _pose_sword(chest: Transform3D, slot: StringName, delta: float) -> void:
	var run := slot == &"run"
	var swing := _arm_swing(right, chest, slot)
	var carry := Vector3(-0.28, -0.309, 0.067 + swing) if run else Vector3(-0.275, -0.32, 0.035 + swing)
	_carry_wrist = _carry_wrist.lerp(carry, 1.0 - exp(-20.0 * delta))
	_ready_wrist = _ready_wrist.lerp(READY_WRIST[slot], 1.0 - exp(-13.0 * delta))
	var wrist := _carry_wrist.lerp(_ready_wrist, guard_blend)
	var lowered := (Vector3(-0.24, -0.81, 0.59 + swing) if run else Vector3(-0.24, -0.86, 0.48 + swing)).normalized()
	var ready := Vector3(-0.23, 0.32 if slot == &"guard" else 0.24, 1.0).normalized()
	var blade := lowered.slerp(ready, guard_blend)
	var pole := CARRY_SWORD_ELBOW.lerp(GUARD_SWORD_ELBOW, guard_blend)
	if _sword_stride_blend > 0.001:
		var stride := _sword_stride
		var carrying := _carry_wrist + Vector3(-0.018, 0.014 + 0.031 * stride, 0.089 * stride)
		var running_guard := Vector3(-0.297, -0.178 + 0.026 * stride, 0.151 + 0.063 * stride)
		wrist = wrist.lerp(carrying.lerp(running_guard, guard_blend), _sword_stride_blend)
		var low_blade := Vector3(-0.34, -0.80 + 0.14 * stride, 0.66).normalized()
		var guard_blade := Vector3(-0.36, 0.19 + 0.12 * stride, 1.0).normalized()
		blade = blade.slerp(low_blade.slerp(guard_blade, guard_blend), _sword_stride_blend)
		pole.z += (lerpf(-0.12, -0.07, guard_blend) + lerpf(0.20, 0.11, guard_blend) * stride) * _sword_stride_blend
	blade = chest.basis * blade
	_aim_arm(right, chest * wrist, chest.basis * pole)
	var elbow := _world(right[1]).origin
	var upper := (_world(right[1]).origin - _world(right[0]).origin).normalized()
	var forearm := (_world(right[2]).origin - elbow).normalized()
	var hinge := upper.cross(forearm).normalized()
	var neutral_fore := _hinge_basis(forearm, hinge) * _fore_rest_hinge
	var neutral_hand := neutral_fore * _hand_rest
	# Reach the blade direction with pronation/supination about the forearm.
	# Let the humerus share a small part of the twist at the shoulder.
	var fore_roll := _roll_to(neutral_hand * sword.basis.y, blade, forearm)
	_roll = lerpf(_roll, clampf(fore_roll, -1.37, 1.37), 1.0 - exp(-20.0 * delta))
	var humerus := Basis(upper, _roll * 0.18) * _hinge_basis(upper, hinge) * _arm_rest_hinge
	_set_world_rotation(right[0], humerus)
	_set_world_rotation(right[1], Basis(forearm, _roll) * neutral_fore)
	neutral_hand = _world(right[1]).basis.orthonormalized() * _hand_rest
	blade = _blade_above_ground(_world(right[2]).origin, blade)
	var aim := Quaternion((neutral_hand * sword.basis.y).normalized(), blade)
	var bend := Quaternion.IDENTITY.slerp(aim, minf(1.0, WRIST_LIMIT / maxf(0.001, aim.get_angle())))
	_set_world_rotation(right[2], Basis(bend) * neutral_hand)
	_blend_arm(right, _sword_weight * (1.0 - _opening))
	if _opening > 0.001:
		_limit_strike_wrist()


func _blade_above_ground(wrist: Vector3, direction: Vector3) -> Vector3:
	if not _ground_height.is_valid():
		return direction
	var length := _sword_tip.y + sword.position.length()
	var tip := wrist + direction * length
	var floor_y: float = _ground_height.call(tip.x, tip.z)
	var min_y := (floor_y + 0.055 - wrist.y) / maxf(length, 0.01)
	return direction if direction.y >= min_y else Vector3(direction.x, min_y, direction.z).normalized()


func _limit_strike_wrist() -> void:
	var hand := _world(right[2]).basis.orthonormalized()
	var fore := _world(right[1]).basis.orthonormalized()
	var neutral := fore * _hand_rest
	var axis := fore.y
	var roll := clampf(_roll_to(neutral.z, hand.z, axis), -0.86, 0.86) * _opening
	_set_world_rotation(right[1], Basis(axis, roll) * fore)
	var rest := (_world(right[1]).basis.orthonormalized() * _hand_rest).get_rotation_quaternion()
	var used := hand.get_rotation_quaternion()
	var limit := lerpf(WRIST_LIMIT, STRIKE_WRIST_LIMIT, _opening)
	_set_world_rotation(right[2], Basis(rest.slerp(used, minf(1.0, limit / maxf(0.001, rest.angle_to(used))))))


static func _roll_to(current: Vector3, desired: Vector3, axis: Vector3) -> float:
	var from := current - axis * current.dot(axis)
	var to := desired - axis * desired.dot(axis)
	# Suppress roll when an aim lies along the bone and its azimuth is undefined.
	return from.signed_angle_to(to, axis) * smoothstep(0.03, 0.31, from.length() * to.length())


static func _hinge_basis(axis: Vector3, hinge: Vector3) -> Basis:
	return Basis(axis.cross(hinge).normalized(), axis, hinge).orthonormalized()
