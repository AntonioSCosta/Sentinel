extends "res://character_integration/equipped_pose.gd"
## Light stance over the Posture V6 library. Both mounted items use rigid hand sockets.

const Kinematics := preload("res://character_integration/legionary_posture.gd")
const SIDES := ["Left", "Right"]
const WRIST_LIMIT := PI * 30.0 / 180.0
const STRIKE_LIMIT := PI * 38.0 / 180.0

var spearman := false
var combat_mode := false
var ground_height: Callable
var strike_progress := 0.0
var recovery_progress := 0.0

var _guard := 0.0
var _block_amount := 0.0
var _held := Vector2.ZERO
var _stride := Vector2.ZERO
var _roll := Vector2.ZERO
var _upper_hinge: Array[Basis] = []
var _fore_hinge: Array[Basis] = []
var _rest_hand: Array[Basis] = []
var _head_forward := Vector3.ZERO
var _shaft_extent := Vector2.ZERO


func setup(rig: Skeleton3D, shield_pivot: Node3D, sword_pivot: Node3D) -> bool:
	if not super.setup(rig, shield_pivot, sword_pivot):
		return false
	for side: String in SIDES:
		var joint := rig.find_bone("mixamorig_" + side + "Shoulder")
		if joint < 0:
			return false
		bones[side + "Shoulder"] = joint
	for chain: PackedInt32Array in [left, right]:
		var upper := rig.get_bone_global_rest(chain[0])
		var fore := rig.get_bone_global_rest(chain[1])
		var hand := rig.get_bone_global_rest(chain[2])
		var hinge := (fore.origin - upper.origin).cross(hand.origin - fore.origin).normalized()
		_upper_hinge.append(Kinematics._hinge_basis(Vector3.UP, upper.basis.inverse() * hinge).inverse())
		_fore_hinge.append(Kinematics._hinge_basis(Vector3.UP, fore.basis.inverse() * hinge).inverse())
		_rest_hand.append(rig.get_bone_rest(chain[2]).basis.orthonormalized())
	_head_forward = rig.get_bone_global_rest(bones.Head).basis.inverse() * Vector3.BACK
	for mesh: MeshInstance3D in sword.find_children("*", "MeshInstance3D", true, false):
		var to_pivot := sword.global_transform.affine_inverse() * mesh.global_transform
		for vertex in mesh.mesh.get_faces():
			var y := (to_pivot * vertex).y
			_shaft_extent.x = minf(_shaft_extent.x, y)
			_shaft_extent.y = maxf(_shaft_extent.y, y)
	return true


func apply(delta: float, state: StringName, facing: Vector3, _attack_phase: float) -> void:
	var is_attack := state == &"attack"
	var recovering := state == &"recovery"
	var moving := state in [&"walk", &"run"]
	var response := 1.0 - exp(-13.0 * delta)
	_guard = lerpf(_guard, float(combat_mode or is_attack or recovering or state == &"block"), response)
	_block_amount = lerpf(_block_amount, float(state == &"block"), response)
	_held = _held.lerp(Vector2(float(shield.visible), float(sword.visible)), response)
	_upright(facing, state)
	var thrust := Vector2.ZERO
	if spearman and is_attack:
		thrust.x = smoothstep(0.0, 0.24, strike_progress) * (1.0 - smoothstep(0.25, 0.48, strike_progress))
		thrust.y = smoothstep(0.23, 0.53, strike_progress) * (1.0 - smoothstep(0.63, 1.0, strike_progress))
		var twist := deg_to_rad(11.0 * thrust.y - 7.0 * thrust.x)
		_set_world_rotation(bones.Spine1, Basis(Vector3.UP, twist * 0.4) * world("Spine1").basis)
		_set_world_rotation(bones.Spine2, Basis(Vector3.UP, twist * 0.6) * world("Spine2").basis)
	_release_clavicles(facing, 0.6 if is_attack else 1.0)
	var chest := _chest(facing)
	var source := Vector2(_swing(left, chest.basis.z), _swing(right, chest.basis.z))
	_stride = _stride.lerp(source if moving else Vector2.ZERO, 1.0 - exp(-24.0 * delta))
	if _held.x > 0.002:
		_caetra(chest, delta)
	if _held.y > 0.002:
		_weapon(chest, delta, is_attack, recovering, state == &"run", thrust)
	skeleton.force_update_all_bone_transforms()


func _upright(facing: Vector3, state: StringName) -> void:
	var torso := world("Hips").origin.direction_to(world("Neck").origin)
	var pitch := atan2(torso.dot(facing), torso.y)
	var limit := deg_to_rad(13.0 if state == &"run" else (8.0 if state == &"attack" else 6.0))
	var excess := clampf(pitch - limit, 0.0, deg_to_rad(19.0))
	var side := Vector3.UP.cross(facing).normalized()
	for index in SPINE_SHARE.size():
		var joint: int = bones[["Spine", "Spine1", "Spine2"][index]]
		_set_world_rotation(joint, Basis(side, -excess * SPINE_SHARE[index]) * _world(joint).basis)
	var look := (world("Head").basis * _head_forward).normalized()
	var nod := asin(clampf(look.y, -1.0, 1.0))
	var level := clampf(nod, deg_to_rad(-8.0), deg_to_rad(6.0))
	var correction := clampf(nod - level, deg_to_rad(-20.0), deg_to_rad(20.0))
	_set_world_rotation(bones.Neck, Basis(side, correction * 0.4) * world("Neck").basis)
	_set_world_rotation(bones.Head, Basis(side, correction * 0.6) * world("Head").basis)


func _release_clavicles(facing: Vector3, weight: float) -> void:
	var side := Vector3.UP.cross(facing).normalized()
	for index in SIDES.size():
		var label: String = SIDES[index]
		var joint: int = bones[label + "Shoulder"]
		var shoulder := _world(joint)
		var axis := shoulder.origin.direction_to(world(label + "Arm").origin)
		var sweep := atan2(axis.dot(facing), absf(axis.dot(side)))
		var rise := asin(clampf(axis.y, -1.0, 1.0))
		sweep -= minf(maxf(0.0, sweep - deg_to_rad(8.0)) * 0.7, deg_to_rad(15.0)) * weight
		rise -= minf(maxf(0.0, rise - deg_to_rad(2.0)) * 0.7, deg_to_rad(10.0)) * weight
		var lateral := 1.0 if index == 0 else -1.0
		var aim := side * lateral * cos(sweep) * cos(rise) + Vector3.UP * sin(rise) + facing * sin(sweep) * cos(rise)
		_set_world_rotation(joint, Basis(Quaternion(axis, aim.normalized())) * shoulder.basis)


func _swing(chain: PackedInt32Array, facing: Vector3) -> float:
	var arm := _world(chain[0]).origin.direction_to(_world(chain[1]).origin)
	return clampf(arm.dot(facing) + 0.22, -0.75, 0.75)


func _caetra(chest: Transform3D, delta: float) -> void:
	var carry := Vector3(0.33, -0.35, 0.065 + _stride.x * 0.22)
	var ready := Vector3(0.32, -0.23, 0.20 + _stride.x * 0.14)
	var center := carry.lerp(ready, _guard).lerp(Vector3(0.23, -0.105, 0.34), _block_amount)
	var angles := Vector3(-9.0, 63.0, -8.0).lerp(Vector3(-12.0, 34.0, 8.0), _guard)
	angles = angles.lerp(Vector3(-16.0, 14.0, 14.0), _block_amount)
	var item := chest * Transform3D(Basis.from_euler(angles * PI / 180.0), center)
	var pole := chest.basis * Vector3(0.46, -0.84, -0.50)
	_solve_held(0, _shield_reach(item * _shield_socket), pole, _held.x, delta, WRIST_LIMIT)


func _weapon(chest: Transform3D, delta: float, is_attack: bool, recovering: bool, running: bool, thrust: Vector2) -> void:
	if is_attack and not spearman:
		# Preserve the recovered slash chain. Share hand twist with the forearm.
		var current := _world(right[2])
		_limit_wrist(1, current.basis, delta, STRIKE_LIMIT)
		_blend_arm(right, _held.y)
		return
	var carry := Vector3(-0.33, -0.36, 0.08 + _stride.y * 0.35)
	if running:
		carry += Vector3(-0.095, 0.052, 0.015)
	var ready := Vector3(-0.30, -0.24, 0.23 + _stride.y * 0.22)
	var center := carry.lerp(ready, _guard)
	var low := Vector3(-0.38 if running else -0.22, -0.62 + 0.24 * _stride.y, 0.83)
	var high := Vector3(-0.15, 0.23 + 0.15 * _stride.y, 1.0)
	if spearman:
		low = Vector3(-0.05, 0.72 + 0.08 * _stride.y, 0.72)
		high = Vector3(-0.13, 0.19, 1.0)
		if is_attack:
			center += Vector3(0.04 * thrust.y, 0.10 * thrust.y, 0.29 * thrust.y - 0.18 * thrust.x)
			high = high.lerp(Vector3(-0.05, 0.03, 1.0), thrust.y)
	elif recovering:
		center += Vector3(-0.04, -0.02, 0.06) * (1.0 - smoothstep(0.0, 1.0, recovery_progress))
	var direction := (chest.basis * low.lerp(high, _guard)).normalized()
	var point := chest * center
	direction = _clear_shaft(point, direction)
	var normal := (chest.basis * Vector3(-0.92, 0.32, 0.04)).slide(direction).normalized()
	var item := Transform3D(Basis(direction.cross(normal), direction, normal), point)
	var pole := chest.basis * Vector3(-0.51, -0.86, -0.55)
	_solve_held(1, item * _sword_socket, pole, _held.y, delta, WRIST_LIMIT)


func _clear_shaft(center: Vector3, direction: Vector3) -> Vector3:
	if not ground_height.is_valid():
		return direction
	var tip := center + direction * _shaft_extent.y
	var butt := center + direction * _shaft_extent.x
	var lower: float = (ground_height.call(tip.x, tip.z) + 0.09 - center.y) / maxf(_shaft_extent.y, 0.01)
	var upper: float = (center.y - ground_height.call(butt.x, butt.z) - 0.09) / maxf(-_shaft_extent.x, 0.01)
	var height := clampf(direction.y, clampf(lower, -0.98, 0.98), clampf(upper, lower, 0.99))
	return direction.slide(Vector3.UP).normalized() * sqrt(1.0 - height * height) + Vector3.UP * height


func _solve_held(index: int, target: Transform3D, pole: Vector3, weight: float, delta: float, limit: float) -> void:
	var chain := left if index == 0 else right
	_aim_arm(chain, target.origin, pole)
	_limit_wrist(index, target.basis, delta, limit)
	_blend_arm(chain, weight)


func _limit_wrist(index: int, desired: Basis, delta: float, limit: float) -> void:
	var chain := left if index == 0 else right
	var elbow := _world(chain[1]).origin
	var upper := _world(chain[0]).origin.direction_to(elbow)
	var fore := elbow.direction_to(_world(chain[2]).origin)
	var hinge := upper.cross(fore).normalized()
	if hinge.length_squared() < 0.9:
		hinge = _world(chain[1]).basis.z.slide(fore).normalized()
	var neutral_fore := Kinematics._hinge_basis(fore, hinge) * _fore_hinge[index]
	var neutral := (neutral_fore * _rest_hand[index]).get_rotation_quaternion()
	var wish := desired.orthonormalized().get_rotation_quaternion()
	var turn := wish * neutral.inverse()
	var axial := Vector3(turn.x, turn.y, turn.z).dot(fore)
	var twist := clampf(wrapf(2.0 * atan2(axial, turn.w), -PI, PI), -1.92, 1.92)
	_roll[index] = lerpf(_roll[index], twist, 1.0 - exp(-17.0 * delta))
	_set_world_rotation(chain[0], Basis(upper, _roll[index] * 0.12) * Kinematics._hinge_basis(upper, hinge) * _upper_hinge[index])
	_set_world_rotation(chain[1], Basis(fore, _roll[index]) * neutral_fore)
	neutral = (_world(chain[1]).basis.orthonormalized() * _rest_hand[index]).get_rotation_quaternion()
	_set_world_rotation(chain[2], Basis(neutral.slerp(wish, minf(1.0, limit / maxf(0.001, neutral.angle_to(wish))))))
