extends "res://character_integration/equipped_pose.gd"
## Lusitanian light stance over the Posture V6 library. Both mounted items use
## rigid hand sockets: the pose layer never rebuilds a bone basis it does not own.
##
## M4.2B: the fighting stance, the spear thrust and the caetra block are driven by
## body layers. The falcata strike leaves the recovered slash clip in charge of the
## whole right arm, so the weapon cannot acquire an artificial wrist rotation.

const Kinematics := preload("res://character_integration/legionary_posture.gd")
const SIDES := ["Left", "Right"]
const WRIST_LIMIT := PI * 30.0 / 180.0
const THRUST_WRIST_LIMIT := PI * 58.0 / 180.0
## Thigh tilt of the fighting stance, left (shield) side first, in degrees.
const STANCE_THIGH := [9.0, 6.0]
const STANCE_SINK := 0.015
const STANCE_HIP_SHIFT := 0.022
const STANCE_TORSO_PITCH := 12.0
const STANCE_TORSO_YAW := -11.0
const STANCE_KNEE_EXTRA := [4.0, 3.0]

var spearman := false
var combat_mode := false
var ground_height: Callable
var strike_progress := 0.0
var recovery_progress := 0.0

var _guard := 0.0
var _attack_blend := 0.0
var _block_amount := 0.0
var _stance := 0.0
var _time := 0.0
var _arm_ramp := 1.0
var _held := Vector2.ZERO
var _stride := Vector2.ZERO
var _roll := Vector2.ZERO
var _upper_hinge: Array[Basis] = []
var _fore_hinge: Array[Basis] = []
var _rest_hand: Array[Basis] = []
var _head_forward := Vector3.ZERO
var _shaft_extent := Vector2.ZERO
var _base_positions: Dictionary = {}


## Attack timeline shared with the presentation layer. Values are normalised
## clip progress; the combat system only reads these windows.
static func windup_curve(progress: float) -> float:
	return smoothstep(0.02, 0.17, progress) * (1.0 - smoothstep(0.18, 0.30, progress))


static func thrust_curve(progress: float) -> float:
	return smoothstep(0.19, 0.33, progress) * (1.0 - smoothstep(0.54, 0.86, progress))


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


## Hip offsets are additive per frame, so they must be released with the rotations.
func restore_animation() -> void:
	super.restore_animation()
	for index: int in _base_positions:
		skeleton.set_bone_pose_position(index, _base_positions[index])
	_base_positions.clear()


func apply(delta: float, state: StringName, facing: Vector3, _attack_phase: float) -> void:
	_time += delta
	var is_attack := state == &"attack"
	var recovering := state == &"recovery"
	var moving := state in [&"walk", &"run"]
	var blocking := state == &"block"
	var response := 1.0 - exp(-13.0 * delta)
	_guard = lerpf(_guard, float(combat_mode or is_attack or recovering or blocking), response)
	_block_amount = lerpf(_block_amount, float(blocking), response)
	_held = _held.lerp(Vector2(float(shield.visible), float(sword.visible)), response)
	# The attack clip owns the legs; the stance would double the knee bend.
	var stance_target := 0.0 if moving or is_attack else maxf(_guard, _block_amount)
	_stance = lerpf(_stance, stance_target, 1.0 - exp(-9.0 * delta))
	# Every state-dependent weight crosses this ramp so no pose changes in one frame.
	_attack_blend = move_toward(_attack_blend, 1.0 if is_attack else 0.0, delta / 0.12)
	if is_attack:
		_arm_ramp = maxf(0.0, _arm_ramp - delta / 0.10)
	elif recovering:
		_arm_ramp = minf(1.0, _arm_ramp + delta / 0.24)
	else:
		_arm_ramp = 1.0
	_upright(facing, state)
	_stance_body(facing)
	if spearman and is_attack:
		_thrust_body(facing)
	var brace := _block_amount * (1.0 - _block_amount) * 4.0
	if _block_amount > 0.004:
		_block_body(facing, brace)
	var drive := 0.0 if spearman == false else thrust_curve(strike_progress) * _attack_blend
	_clavicles(facing, lerpf(1.0, 0.1, _attack_blend), drive)
	var chest := _chest(facing)
	var source := Vector2(_swing(left, chest.basis.z), _swing(right, chest.basis.z))
	_stride = _stride.lerp(source if moving else Vector2.ZERO, 1.0 - exp(-24.0 * delta))
	if _held.x > 0.002:
		_caetra(chest, delta, brace)
	if _held.y > 0.002:
		_weapon(chest, delta, is_attack, recovering, state == &"run")
	skeleton.force_update_all_bone_transforms()


func _upright(facing: Vector3, state: StringName) -> void:
	var torso := world("Hips").origin.direction_to(world("Neck").origin)
	var pitch := atan2(torso.dot(facing), torso.y)
	var limit := deg_to_rad(lerpf(13.0 if state == &"run" else 6.0, 24.0, _attack_blend))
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


## Knees stay softly flexed and the pelvis sinks over the shield foot. The ankles
## are put back where the clip left them, so the feet do not slide.
func _stance_body(facing: Vector3) -> void:
	var weight := _stance
	if weight < 0.004:
		return
	var lateral := Vector3.UP.cross(facing).normalized()
	var feet := (world("LeftFoot").origin + world("RightFoot").origin) * 0.5
	for index in SIDES.size():
		var label: String = SIDES[index]
		var thigh: int = bones[label + "UpLeg"]
		var shank: int = bones[label + "Leg"]
		var ankle: int = bones[label + "Foot"]
		var tilt := deg_to_rad(STANCE_THIGH[index] * weight)
		var extra := deg_to_rad(STANCE_KNEE_EXTRA[index] * weight)
		_set_world_rotation(thigh, Basis(lateral, -tilt) * _world(thigh).basis)
		_set_world_rotation(shank, Basis(lateral, (tilt + extra) * 2.0) * _world(shank).basis)
		# Keep the sole level with the ground under this stance.
		_set_world_rotation(ankle, Basis(lateral, -(tilt + extra) * 2.0 + tilt) * _world(ankle).basis)
	var moved := (world("LeftFoot").origin + world("RightFoot").origin) * 0.5
	_shift_hips(feet - moved + Vector3.DOWN * STANCE_SINK * weight + lateral * -STANCE_HIP_SHIFT * weight)
	# Expressive but upright torso, with a slow breathing sway.
	var pitch := deg_to_rad(STANCE_TORSO_PITCH * weight + sin(_time * 1.15) * 1.1 * weight)
	var yaw := deg_to_rad(STANCE_TORSO_YAW * weight + sin(_time * 0.71) * 1.3 * weight)
	for index in SPINE_SHARE.size():
		var joint: int = bones[["Spine", "Spine1", "Spine2"][index]]
		_set_world_rotation(joint, Basis(Vector3.UP, yaw * SPINE_SHARE[index]) * Basis(lateral, pitch * SPINE_SHARE[index]) * _world(joint).basis)


## The thrust starts in the hips and finishes in the planted front leg.
func _thrust_body(facing: Vector3) -> void:
	var progress := clampf(strike_progress, 0.0, 1.0)
	var draw := windup_curve(progress)
	var push := thrust_curve(progress)
	var lateral := Vector3.UP.cross(facing).normalized()
	_shift_hips(facing * (-0.035 * draw + 0.062 * push) + Vector3.DOWN * 0.014 * push)
	for index in SIDES.size():
		var label: String = SIDES[index]
		var bend := deg_to_rad((4.0 if index == 0 else 2.5) * draw - (3.0 if index == 0 else 1.5) * push)
		var thigh: int = bones[label + "UpLeg"]
		var shank: int = bones[label + "Leg"]
		_set_world_rotation(thigh, Basis(lateral, -bend) * _world(thigh).basis)
		_set_world_rotation(shank, Basis(lateral, bend * 2.0) * _world(shank).basis)
		var foot: int = bones[label + "Foot"]
		_set_world_rotation(foot, Basis(lateral, -bend) * _world(foot).basis)
	var hips_yaw := deg_to_rad(-13.0 * draw + 20.0 * push)
	var hips: int = bones.Hips
	_set_world_rotation(hips, Basis(Vector3.UP, hips_yaw) * _world(hips).basis)
	var twist := hips_yaw + deg_to_rad(-6.0 * draw + 9.0 * push)
	_set_world_rotation(bones.Spine1, Basis(Vector3.UP, twist * 0.45) * _world(bones.Spine1).basis)
	_set_world_rotation(bones.Spine2, Basis(Vector3.UP, twist * 0.55) * _world(bones.Spine2).basis)
	var lean := deg_to_rad(2.5 * draw + 4.0 * push)
	_set_world_rotation(bones.Spine, Basis(lateral, lean) * _world(bones.Spine).basis)


## Shield-led block: the whole left side turns into the caetra.
func _block_body(facing: Vector3, brace: float) -> void:
	var weight := _block_amount
	var lateral := Vector3.UP.cross(facing).normalized()
	var step := 0.045 * weight + 0.03 * brace
	_shift_hips(facing * step + lateral * -0.018 * weight + Vector3.DOWN * 0.026 * weight)
	var turn := deg_to_rad(-13.0 * weight - 3.0 * brace)
	for index in SPINE_SHARE.size():
		var joint: int = bones[["Spine", "Spine1", "Spine2"][index]]
		_set_world_rotation(joint, Basis(Vector3.UP, turn * SPINE_SHARE[index]) * _world(joint).basis)
	var pitch := deg_to_rad(4.0 * weight + 2.0 * brace)
	_set_world_rotation(bones.Spine, Basis(lateral, pitch) * _world(bones.Spine).basis)
	var shoulder: int = bones.LeftShoulder
	_set_world_rotation(shoulder, Basis(Vector3.UP, turn * 0.7) * Basis(lateral, -deg_to_rad(8.0 * weight)) * _world(shoulder).basis)
	# The head stays behind the rim and keeps the threat in view.
	_set_world_rotation(bones.Head, Basis(Vector3.UP, deg_to_rad(5.0 * weight)) * Basis(lateral, deg_to_rad(4.0 * weight)) * _world(bones.Head).basis)


func _clavicles(facing: Vector3, release: float, drive: float) -> void:
	var side := Vector3.UP.cross(facing).normalized()
	for index in SIDES.size():
		var label: String = SIDES[index]
		var joint: int = bones[label + "Shoulder"]
		var shoulder := _world(joint)
		var axis := shoulder.origin.direction_to(world(label + "Arm").origin)
		var sweep := atan2(axis.dot(facing), absf(axis.dot(side)))
		var rise := asin(clampf(axis.y, -1.0, 1.0))
		sweep -= minf(maxf(0.0, sweep - deg_to_rad(8.0)) * 0.7, deg_to_rad(15.0)) * release
		rise -= minf(maxf(0.0, rise - deg_to_rad(2.0)) * 0.7, deg_to_rad(10.0)) * release
		if index == 1 and drive > 0.001:
			# Protraction: the throwing shoulder travels with the hand.
			sweep += deg_to_rad(9.0) * drive
			rise += deg_to_rad(3.5) * drive
		var lateral := 1.0 if index == 0 else -1.0
		var aim := side * lateral * cos(sweep) * cos(rise) + Vector3.UP * sin(rise) + facing * sin(sweep) * cos(rise)
		_set_world_rotation(joint, Basis(Quaternion(axis, aim.normalized())) * shoulder.basis)


func _swing(chain: PackedInt32Array, facing: Vector3) -> float:
	var arm := _world(chain[0]).origin.direction_to(_world(chain[1]).origin)
	return clampf(arm.dot(facing) + 0.22, -0.75, 0.75)


func _caetra(chest: Transform3D, delta: float, brace: float) -> void:
	var carry := Vector3(0.33, -0.35, 0.065 + _stride.x * 0.22)
	var ready := Vector3(0.30, -0.18, 0.26 + _stride.x * 0.14)
	var center := carry.lerp(ready, _guard).lerp(Vector3(0.22, -0.06, 0.42), _block_amount)
	center += Vector3(0.0, -0.01, 0.045) * brace
	center += Vector3(0.0, 0.0, 0.004 * _block_amount * sin(_time * 3.1))
	# The caetra face stays on the threat line instead of turning edge-on.
	var angles := Vector3(-9.0, 63.0, -8.0).lerp(Vector3(-7.0, 15.0, 9.0), _guard)
	angles = angles.lerp(Vector3(-11.0, 5.0, 17.0), _block_amount)
	angles += Vector3(-3.0, -4.0, 0.0) * brace
	var item := chest * Transform3D(Basis.from_euler(angles * PI / 180.0), center)
	var pole := chest.basis * Vector3(0.46, -0.84, -0.50)
	_solve_held(0, _shield_reach(item * _shield_socket), pole, _held.x, delta, WRIST_LIMIT)


func _weapon(chest: Transform3D, delta: float, is_attack: bool, recovering: bool, running: bool) -> void:
	var carry := Vector3(-0.33, -0.36, 0.08 + _stride.y * 0.35)
	if running:
		carry += Vector3(-0.095, 0.052, 0.015)
	var ready := Vector3(-0.29, -0.26, 0.27 + _stride.y * 0.22)
	if spearman:
		# The spear hand stays below the chin so the shaft never crosses the face.
		ready = Vector3(-0.27, -0.21, 0.26 + _stride.y * 0.22)
	var center := carry.lerp(ready, _guard)
	if spearman and is_attack:
		_spear_attack(chest, delta, ready)
		return
	var low := Vector3(-0.38 if running else -0.22, -0.62 + 0.24 * _stride.y, 0.83)
	var high := Vector3(-0.24, 0.34 + 0.15 * _stride.y, 1.0)
	if spearman:
		low = Vector3(-0.05, 0.72 + 0.08 * _stride.y, 0.72)
		high = Vector3(-0.12, 0.20, 1.0)
	elif recovering:
		center += Vector3(-0.04, -0.02, 0.06) * (1.0 - smoothstep(0.0, 1.0, recovery_progress))
	center += Vector3(0.03, -0.05, -0.13) * _block_amount
	var direction := (chest.basis * low.lerp(high, _guard)).normalized()
	var point := chest * center
	direction = _clear_shaft(point, direction)
	var normal := (chest.basis * Vector3(-0.92, 0.32, 0.04)).slide(direction).normalized()
	var item := Transform3D(Basis(direction.cross(normal), direction, normal), point)
	var pole := chest.basis * Vector3(-0.51, -0.86, -0.55)
	# During a swordsman strike the ramp is zero: the recovered slash clip owns
	# the arm and the wrist, so the falcata can only follow the hand rigidly.
	# The spear is driven by this layer for the whole strike, so it keeps full weight.
	_solve_held(1, item * _sword_socket, pole, _held.y * (1.0 if spearman else _arm_ramp), delta, WRIST_LIMIT)


## Spear thrust in chest space: coil beside the ribs, then a committed extension
## that the hips and front leg carry.
func _spear_attack(chest: Transform3D, delta: float, ready: Vector3) -> void:
	var progress := clampf(strike_progress, 0.0, 1.0)
	var draw := windup_curve(progress)
	var push := thrust_curve(progress)
	var coil := Vector3(-0.31, 0.16, 0.02)
	var extend := Vector3(-0.11, 0.07, 0.66)
	var point := ready.lerp(coil, draw).lerp(extend, push)
	var tilt := 7.0 + 6.0 * draw - 6.0 * push
	var carried := (chest.basis * Vector3(-0.12, 0.20, 1.0)).normalized()
	var direction := (chest.basis * Vector3(0.02, sin(deg_to_rad(tilt)), cos(deg_to_rad(tilt)))).normalized()
	# The windup starts from the carried spear, so the thrust grows out of the stance.
	direction = carried.slerp(direction, clampf(maxf(draw, push), 0.0, 1.0))
	var target := chest * point
	direction = _clear_shaft(target, direction)
	var lateral := (chest.basis * Vector3(-0.94, 0.30, 0.06)).slide(direction).normalized()
	var item := Transform3D(Basis(direction.cross(lateral), direction, lateral), target)
	var pole := chest.basis * Vector3(-0.58, -0.80 - 0.15 * draw, -0.52 + 0.20 * push)
	# A committed overhand thrust needs most of the wrist range; clamping it to the
	# carry limit bent the shaft 35 degrees away from the intended line.
	var limit := lerpf(WRIST_LIMIT, THRUST_WRIST_LIMIT, clampf(maxf(draw, push), 0.0, 1.0))
	_solve_held(1, item * _sword_socket, pole, _held.y, delta, limit)


func _clear_shaft(center: Vector3, direction: Vector3) -> Vector3:
	if not ground_height.is_valid():
		return direction
	var tip := center + direction * _shaft_extent.y
	var butt := center + direction * _shaft_extent.x
	var lower: float = (ground_height.call(tip.x, tip.z) + 0.09 - center.y) / maxf(_shaft_extent.y, 0.01)
	var upper: float = (center.y - ground_height.call(butt.x, butt.z) - 0.09) / maxf(-_shaft_extent.x, 0.01)
	var height := clampf(direction.y, clampf(lower, -0.98, 0.98), clampf(upper, lower, 0.99))
	return direction.slide(Vector3.UP).normalized() * sqrt(1.0 - height * height) + Vector3.UP * height


func _shift_hips(offset: Vector3) -> void:
	var index: int = bones.Hips
	if not _base_positions.has(index):
		_base_positions[index] = skeleton.get_bone_pose_position(index)
	var local := skeleton.global_basis.inverse() * offset
	_base_positions[index] = _base_positions[index] + local
	skeleton.set_bone_pose_position(index, _base_positions[index])
	skeleton.force_update_bone_child_transform(index)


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
