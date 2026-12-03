extends "res://character_integration/roman_posture_refinement.gd"
## Drawn relaxed run. The grip follows the rotatable arm chain as a rigid mount.

const LEAN_DEG := 5.4
const TWIST_DEG := 6.0
const UPPER_ROLL_DEG := 12.0
const FOREARM_ROLL_DEG := 130.0
const GRIP_SET_DEG := 9.0
# Blade directions in the right forearm's frame at the ends of the M4.1E shoulder arc.
const INWARD_BLADE_REAR := Vector3(-0.61005, 0.47468, 0.63444)
const INWARD_BLADE_FORWARD := Vector3(-0.44611, 0.84353, 0.29909)
# Turn the guard around the blade axis to keep it clear of the right thigh.
const INWARD_GRIP_ROLL_DEG := -18.0

var run_rate := 1.0
var inward_gladius := false
var _drawn_weight := 0.0
var _shoulder_pitch := 0.0
var _elbow_flex := 0.0
var _phase := 0.0
var _shield_bob := 0.0
var _chest_twist := 0.0
var _facing := Vector3.BACK


func _pose_torso(delta: float, state: StringName, slot: StringName, facing: Vector3) -> void:
	super._pose_torso(delta, state, slot, facing)
	_drawn_weight = 0.0
	if state != &"run" or combat_mode or not sword.visible:
		return
	_drawn_weight = smoothstep(0.35, 0.92, _running_weight) * smoothstep(0.49, 0.85, run_rate)
	_drawn_weight *= smoothstep(0.0, 0.94, _sword_weight) * (1.0 - smoothstep(0.03, 0.42, guard_blend))
	if _drawn_weight <= 0.001:
		return

	_facing = facing
	var chest := _chest(facing)
	var source := _world(right[0]).origin.direction_to(_world(right[1]).origin)
	var approved := _relaxed_upper_direction(source, -1.0, chest.basis, slot, 1.0)
	var pitch := rad_to_deg(atan2(approved.dot(chest.basis.z), -approved.y))
	# Remap the approved unarmed shoulder arc at its original gait phase.
	_phase = clampf((pitch + 25.0) / 34.0, -1.0, 1.0)
	_shoulder_pitch = deg_to_rad(clampf(20.0 + pitch * 1.12, -48.0, 33.0))
	_elbow_flex = deg_to_rad(lerpf(52.0, 68.0, smoothstep(-0.9, 0.9, _phase)))
	var hip_height := world("Hips").origin.y - skeleton.global_position.y
	_shield_bob = clampf((hip_height - 0.865) * 0.34, -0.015, 0.015)


func _lean_into_run(side: Vector3) -> void:
	var neck := world("Neck").basis
	var head := world("Head").basis
	var lean := deg_to_rad(LEAN_DEG) * _drawn_weight
	_chest_twist = TWIST_DEG * _phase * _drawn_weight
	var twist := deg_to_rad(_chest_twist)
	_turn_in_world(bones.Spine, Basis(side, lean * 0.40))
	_turn_in_world(bones.Spine1, Basis(Vector3.UP, twist * 0.40) * Basis(side, lean * 0.36))
	_turn_in_world(bones.Spine2, Basis(Vector3.UP, twist * 0.60) * Basis(side, lean * 0.24))
	# Keep the already-approved gaze while the chest leans and turns underneath.
	_set_world_rotation(bones.Neck, neck)
	_set_world_rotation(bones.Head, head)


func _pose_sword(chest: Transform3D, slot: StringName, delta: float) -> void:
	# Keep the existing wrist solver's history for the other states.
	super._pose_sword(chest, slot, delta)
	if _drawn_weight <= 0.001:
		return

	var prior: Array[Quaternion] = []
	if _drawn_weight < 0.999:
		for joint in right:
			prior.append(skeleton.get_bone_pose_rotation(joint))
	_lean_into_run(chest.basis.x)
	var loaded := _chest(_facing).basis
	var upper := (loaded * Vector3(-0.205, -cos(_shoulder_pitch), sin(_shoulder_pitch))).normalized()
	var curl := (loaded.z + loaded.x * 0.16).slide(upper).normalized()
	var fore := (upper * cos(_elbow_flex) + curl * sin(_elbow_flex)).normalized()
	var hinge := upper.cross(fore).normalized()
	var upper_frame := Basis(upper, deg_to_rad(UPPER_ROLL_DEG)) * _hinge_basis(upper, hinge) * _arm_rest_hinge
	var fore_frame := Basis(fore, deg_to_rad(FOREARM_ROLL_DEG)) * _hinge_basis(fore, hinge) * _fore_rest_hinge
	_set_world_rotation(right[0], upper_frame)
	_set_world_rotation(right[1], fore_frame)
	var palm := _inward_palm() if inward_gladius else _hand_rest * Basis(Vector3.UP, deg_to_rad(GRIP_SET_DEG))
	_set_world_rotation(right[2], fore_frame * palm)
	for index in prior.size():
		var joint := right[index]
		var current := skeleton.get_bone_pose_rotation(joint)
		skeleton.set_bone_pose_rotation(joint, prior[index].slerp(current, _drawn_weight))
	if not prior.is_empty():
		skeleton.force_update_bone_child_transform(right[0])


func _inward_palm() -> Basis:
	var rear := INWARD_BLADE_REAR.normalized()
	var forward := INWARD_BLADE_FORWARD.normalized()
	var socket_shaft := sword.basis.y.normalized()
	var socket_frame := _shaft_frame(socket_shaft)
	var blade_frame := Basis(rear, deg_to_rad(INWARD_GRIP_ROLL_DEG)) * _shaft_frame(rear)
	var rear_palm := blade_frame * socket_frame.inverse()
	# Carry the same grip through the existing shoulder phase without a hand target.
	var shaft := rear.slerp(forward, (_phase + 1.0) * 0.5)
	return Basis(Quaternion(rear, shaft)) * rear_palm


func _shaft_frame(shaft: Vector3) -> Basis:
	var back := Vector3.UP.slide(shaft).normalized()
	return Basis(shaft.cross(back), shaft, back)


func _pose_shield(chest: Transform3D, slot: StringName, delta: float) -> void:
	super._pose_shield(_chest(_facing) if _drawn_weight > 0.001 else chest, slot, delta)


func _carry_shield_item(chest: Transform3D, offset: Vector3, angles: Vector3) -> Transform3D:
	# Transfer a little of the pelvis rise to the shield and counter the chest turn.
	offset.y += _shield_bob * _drawn_weight
	angles.y -= _chest_twist * 0.68 if _drawn_weight > 0.001 else 0.0
	return super._carry_shield_item(chest, offset, angles)
