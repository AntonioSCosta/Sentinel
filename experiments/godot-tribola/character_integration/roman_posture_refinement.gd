extends "res://character_integration/legionary_posture.gd"
## Upper-body adjustment applied before the existing weapon solves.

const SHIELD_SCALES := [1.0, 0.95, 0.90]
const PREFERRED_SCALE := 0.95
const SCALE_UNITS_PER_SECOND := 0.35
const RUN_SMALL_SHIELD_OFFSET := Vector3(-0.053, 0.040, 0.040)

var shield_scale := PREFERRED_SCALE
var visual_scale := 1.0
var sword_run_swing := false
var _shield_model: Node3D
var _unscaled_model: Transform3D
var _unscaled_points := PackedVector3Array()
var _half_width := 0.0
var _top_rim := 0.0
var _standing_fit := Vector3.ZERO
var _resize_time := 0.0
var _last_guard_target := Transform3D.IDENTITY
var _has_guard_target := false
var _head_forward := Vector3.BACK
var _shoulder_weight := 0.5
var _running_weight := 0.0
var _sternum_open := 0.0


func setup(rig: Skeleton3D, shield_pivot: Node3D, sword_pivot: Node3D) -> bool:
	if not super.setup(rig, shield_pivot, sword_pivot):
		return false
	_shield_model = shield_pivot.get_child(0) as Node3D
	if _shield_model == null:
		return false
	_unscaled_model = _shield_model.transform
	_unscaled_points = _shield_points.duplicate()
	for point in _unscaled_points:
		_half_width = maxf(_half_width, absf(point.x))
		_top_rim = maxf(_top_rim, point.y)
	var face := rig.find_bone("headfront")
	var head := rig.get_bone_global_rest(bones.Head)
	_head_forward = head.basis.inverse() * Vector3.BACK
	if face >= 0:
		_head_forward = (head.affine_inverse() * rig.get_bone_global_rest(face).origin).normalized()
	_walk_swing_gain = 0.98
	_apply_shield_scale(shield_scale)
	return true


func set_shield_scale(requested: float, immediate := false) -> void:
	if not SHIELD_SCALES.has(requested):
		return
	shield_scale = requested
	if immediate:
		_apply_shield_scale(shield_scale)
	else:
		_resize_time = absf(shield_scale - visual_scale) / SCALE_UNITS_PER_SECOND + 0.23


func _apply_shield_scale(value: float) -> void:
	visual_scale = value
	# ROM-EQ-001 is authored with its grip centre at the origin. Scale the
	# geometry around that point and keep the calibrated bone socket rigid.
	_shield_model.transform = Transform3D(_unscaled_model.basis.scaled(Vector3.ONE * value),
		_unscaled_model.origin * value)
	for index in _unscaled_points.size():
		_shield_points[index] = _unscaled_points[index] * value
	# Use some of the freed rim clearance to bring the shield inboard.
	var freed := 1.0 - value
	_carry_fit_offset = Vector3(-_half_width * 0.53, -_top_rim * 0.11, 0.0) * freed
	_standing_fit = Vector3(-_half_width * 0.46, _top_rim * 0.24, -0.080) * freed


func _pose_torso(delta: float, state: StringName, slot: StringName, facing: Vector3) -> void:
	_resize_time = maxf(0.0, _resize_time - delta)
	if not is_equal_approx(visual_scale, shield_scale):
		_apply_shield_scale(move_toward(visual_scale, shield_scale, SCALE_UNITS_PER_SECOND * delta))
	super._pose_torso(delta, state, slot, facing)
	var moving := state in [&"walk", &"run"]
	var running := state == &"run"
	var easing := 1.0 - exp(-13.0 * delta)
	var weight := 1.0 if moving else (0.50 if state == &"guard" else 0.0)
	var open := 2.65 if state == &"walk" else (0.80 if moving or state == &"guard" else 0.0)
	_shoulder_weight = lerpf(_shoulder_weight, weight, easing)
	_sternum_open = lerpf(_sternum_open, open, easing)
	_running_weight = lerpf(_running_weight, float(running), easing)
	var action_weight := sqrt(_running_weight) if state in [&"attack", &"block"] else _running_weight
	_fit_running_shield(action_weight)
	if guard_blend < 0.001 or not shield.visible:
		_has_guard_target = false
	var forward := facing.slide(Vector3.UP).normalized()
	var side := Vector3.UP.cross(forward)
	if _sternum_open > 0.01:
		_turn_in_world(bones.Spine1, Basis(side, deg_to_rad(-_sternum_open * 0.36)))
		_turn_in_world(bones.Spine2, Basis(side, deg_to_rad(-_sternum_open * 0.64)))
	if _shoulder_weight > 0.002:
		_release_clavicles()
	if _running_weight > 0.002:
		_run_gaze(forward, side)
	if sword_run_swing:
		_drive_running_arm(delta, running, forward)


func _drive_running_arm(delta: float, running: bool, facing: Vector3) -> void:
	# Read the animated upper arm before the equipped solve. Its phase is
	# already synced to the gait, including speed changes and clip blends.
	var upper := world("RightArm").origin.direction_to(world("RightForeArm").origin)
	var stride := clampf((upper.dot(facing) + 0.35) / 0.57, -1.0, 1.0)
	_sword_stride = lerpf(_sword_stride, stride, 1.0 - exp(-27.0 * delta))
	var equipped_run := running and sword.visible
	_sword_stride_blend = lerpf(_sword_stride_blend, float(equipped_run), 1.0 - exp(-16.0 * delta))


func _fit_running_shield(weight: float) -> void:
	# In the running pose, swing the lower rim clear of the leading knee.
	# The smaller crowns leave room to bring the shield higher and inboard.
	var to_preferred := clampf((1.0 - visual_scale) * 20.0, 0.0, 1.0)
	var to_small := clampf((PREFERRED_SCALE - visual_scale) * 20.0, 0.0, 1.0)
	var run_offset := RUN_SMALL_SHIELD_OFFSET * to_preferred
	var tilt := lerpf(-18.0 * to_preferred, -13.0, to_small)
	var eye_room := lerpf(0.039 * to_preferred, 0.050, to_small)
	_guard_fit_offset = _standing_fit.lerp(run_offset, weight)
	_guard_fit_angles = Vector3(tilt, -4.0 * to_preferred, 0.0) * weight
	_guard_fit_eye_gap = eye_room * weight


func _combat_shield_hand(chest: Transform3D, pole: Vector3, delta: float) -> Transform3D:
	var hand := super._combat_shield_hand(chest, pole, delta)
	var local := chest.affine_inverse() * hand
	if _resize_time > 0.0 and _has_guard_target:
		# A different rim can select a different clearance candidate. Ease
		# between the solved targets without adding lag to world locomotion.
		local.origin = _last_guard_target.origin.move_toward(local.origin, 1.50 * delta)
		var before := _last_guard_target.basis.get_rotation_quaternion()
		var after := local.basis.get_rotation_quaternion()
		var turn := deg_to_rad(230.0) * delta / maxf(0.001, before.angle_to(after))
		local.basis = Basis(before.slerp(after, minf(turn, 1.0)))
		hand = _shield_reach(chest * local)
		local = chest.affine_inverse() * hand
	_last_guard_target = local
	_has_guard_target = true
	return hand


func _release_clavicles() -> void:
	var chest_rest := skeleton.get_bone_global_rest(bones.Spine2).basis
	var frame := world("Spine2").basis.orthonormalized() * chest_rest.inverse()
	var eased := float(sword_run_swing)
	var neutral_front := deg_to_rad(lerpf(5.5, 9.0, guard_blend) - 1.2 * eased)
	var elevation_cap := deg_to_rad(lerpf(1.0, 4.5, guard_blend) - 1.6 * eased)
	for side in ["Left", "Right"]:
		var id: int = bones[side + "Shoulder"]
		var joint := _world(id)
		var upper := world(side + "Arm")
		var axis := joint.origin.direction_to(upper.origin)
		var local := frame.inverse() * axis
		var forward := atan2(local.z, absf(local.x))
		var rise := asin(clampf(local.y, -1.0, 1.0))
		var release := minf(0.76 * maxf(0.0, forward - neutral_front), deg_to_rad(16.0 + 1.4 * eased))
		var lower := minf(0.62 * maxf(0.0, rise - elevation_cap), deg_to_rad(10.0))
		forward -= release * _shoulder_weight
		rise -= lower * _shoulder_weight
		var lateral := 1.0 if side == "Left" else -1.0
		var aim := frame * Vector3(lateral * cos(forward) * cos(rise), sin(rise), sin(forward) * cos(rise))
		_set_world_rotation(id, Basis(Quaternion(axis, aim.normalized())) * joint.basis)


func _run_gaze(forward: Vector3, side: Vector3) -> void:
	var look := (world("Head").basis * _head_forward).normalized()
	var flat := look.slide(Vector3.UP)
	var pitch := atan2(look.y, flat.length())
	# Retain a smaller part of the source nod around a slightly lowered gaze.
	var neutral := clampf(lerpf(pitch, deg_to_rad(-3.0), 0.78), deg_to_rad(-7.0), deg_to_rad(2.0))
	var nod := clampf(pitch - neutral, deg_to_rad(-13.0), deg_to_rad(17.0)) * _running_weight
	var yaw := flat.signed_angle_to(forward, Vector3.UP) * 0.18 * _running_weight
	_turn_in_world(bones.Neck, Basis(Vector3.UP, yaw * 0.42) * Basis(side, nod * 0.40))
	_turn_in_world(bones.Head, Basis(Vector3.UP, yaw * 0.58) * Basis(side, nod * 0.60))


func _turn_in_world(index: int, rotation: Basis) -> void:
	_set_world_rotation(index, rotation * _world(index).basis)
