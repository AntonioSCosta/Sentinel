extends "res://character_integration/equipped_pose.gd"
## Lusitanian light stance over the Posture V6 library. Both mounted items use
## rigid hand sockets: the pose layer never rebuilds a bone basis it does not own.
##
## M4.2B: the fighting stance, the spear thrust and the caetra block are driven by
## body layers. The falcata strike leaves the recovered slash clip in charge of the
## whole right arm, so the weapon cannot acquire an artificial wrist rotation.
##
## M4.2C: locomotion and rest belong to the authored clip. The Venus walk and run
## already swing the arms from the shoulders with bent elbows, so the layer only
## turns the wrist enough for the carried items to read, and adds a light weight
## shift at rest. A defensive run lifts the shield and the weapon through a partial
## arm weight, which keeps the clip's swing while changing the silhouette.

const Kinematics := preload("res://character_integration/legionary_posture.gd")
const SIDES := ["Left", "Right"]
const WRIST_LIMIT := PI * 30.0 / 180.0
const THRUST_WRIST_LIMIT := PI * 58.0 / 180.0
## Fighting stance: knees flex, but the warrior still stands rather than crouches.
const STANCE_THIGH := [5.0, 3.4]
const STANCE_SINK := 0.010
const STANCE_HIP_SHIFT := 0.016
const STANCE_TORSO_PITCH := 8.0
const STANCE_TORSO_YAW := -8.0
const STANCE_KNEE_EXTRA := [2.0, 1.2]
## Relaxed standing: soft knees, the weight on one hip and slow breathing.
const REST_THIGH := [2.4, 1.7]
const REST_SINK := 0.006
const REST_HIP_SHIFT := 0.009
const REST_KNEE_EXTRA := [0.9, 0.6]
## With the clip owning the arm, the carried item may only turn the wrist this much.
const FREE_WRIST := 0.42
const FREE_WRIST_LIMIT := PI * 26.0 / 180.0

var spearman := false
var combat_mode := false
var ground_height: Callable
var strike_progress := 0.0
var recovery_progress := 0.0

var _guard := 0.0
var _attack_blend := 0.0
var _block_amount := 0.0
var _stance := 0.0
var _rest := 0.0
var _time := 0.0
var _arm_ramp := 1.0
var _held := Vector2.ZERO
var _stride := Vector2.ZERO
var _roll := Vector2.ZERO
var _free_mix := [0.0, 0.0]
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
	# A block has its own entry: slower than a pose weight so the body commits.
	_block_amount = lerpf(_block_amount, float(blocking), 1.0 - exp(-7.5 * delta))
	_held = _held.lerp(Vector2(float(shield.visible), float(sword.visible)), response)
	var posture := maxf(_guard, _block_amount)
	# The attack clip owns the legs; the stance would double the knee bend.
	var stance_target := 0.0 if moving or is_attack else posture
	_stance = lerpf(_stance, stance_target, 1.0 - exp(-9.0 * delta))
	# Relaxed standing only exists when nothing else claims the body.
	var rest_target := 1.0 if not moving and not is_attack and not recovering and posture < 0.04 else 0.0
	_rest = lerpf(_rest, rest_target, 1.0 - exp(-5.0 * delta))
	# Every state-dependent weight crosses this ramp so no pose changes in one frame.
	_attack_blend = move_toward(_attack_blend, 1.0 if is_attack else 0.0, delta / 0.12)
	if is_attack:
		_arm_ramp = maxf(0.0, _arm_ramp - delta / 0.10)
	elif recovering:
		_arm_ramp = minf(1.0, _arm_ramp + delta / 0.24)
	else:
		_arm_ramp = 1.0
	# Arm ownership: 1 drives the arm to a target, 0 leaves the clip in charge.
	var sword_ik := 1.0
	var shield_ik := 1.0
	# The strike keeps full weight; the swordsman's handover is the smooth
	# _arm_ramp inside _weapon, not an instant drop of the IK target.
	if is_attack or recovering:
		sword_ik = 1.0
	elif moving:
		# Relaxed locomotion swings freely; a defensive run lifts the gear.
		# The spear is carried, so the arm keeps a little more of the clip's swing.
		sword_ik = lerpf(0.62, 0.86, _guard) if spearman else lerpf(0.0, 0.5, _guard)
		shield_ik = lerpf(0.0, 0.78, _guard)
	elif posture < 0.04:
		sword_ik = 0.0
		shield_ik = 0.0
	var free_target := 1.0 - maxf(sword_ik, shield_ik)
	for index in 2:
		var weight := 1.0 - (sword_ik if index == 1 else shield_ik)
		_free_mix[index] = lerpf(_free_mix[index], weight, 1.0 - exp(-FREE_WRIST * 1.6 * delta))
	_upright(facing, state)
	_rest_body(facing)
	_stance_body(facing)
	if spearman and is_attack:
		_thrust_body(facing)
	var brace := _block_amount * (1.0 - _block_amount) * 4.0
	if _block_amount > 0.004:
		_block_body(facing, brace)
	var drive := 0.0 if spearman == false else thrust_curve(strike_progress) * _attack_blend
	# With the clip owning the arms the clavicles must not police the swing; that
	# clamp is what froze the elbows in M4.2B.
	_clavicles(facing, lerpf(lerpf(1.0, 0.06, free_target), 0.1, _attack_blend), drive)
	var chest := _chest(facing)
	var source := Vector2(_swing(left, chest.basis.z), _swing(right, chest.basis.z))
	_stride = _stride.lerp(source if moving else Vector2.ZERO, 1.0 - exp(-24.0 * delta))
	if _held.x > 0.002:
		_caetra(chest, delta, brace, shield_ik, moving)
	if _held.y > 0.002:
		_weapon(chest, delta, is_attack, recovering, state == &"run", sword_ik)
	skeleton.force_update_all_bone_transforms()


func _upright(facing: Vector3, state: StringName) -> void:
	var moving := state in [&"walk", &"run"]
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
	if moving:
		# The gaze follows the direction of travel instead of the clip's head turn.
		var yaw := atan2(look.dot(side), look.dot(facing))
		var turn := clampf(-yaw, deg_to_rad(-13.0), deg_to_rad(13.0))
		_set_world_rotation(bones.Neck, Basis(Vector3.UP, turn * 0.45) * _world(bones.Neck).basis)
		_set_world_rotation(bones.Head, Basis(Vector3.UP, turn * 0.55) * _world(bones.Head).basis)


## Legs bent from the hips, with the ankles put back level and the feet planted.
## Returns how far the feet moved, so the caller can release it through the pelvis.
func _bend_legs(thigh: Array, extra: Array, lateral: Vector3) -> Vector3:
	var feet := (world("LeftFoot").origin + world("RightFoot").origin) * 0.5
	for index in SIDES.size():
		var label: String = SIDES[index]
		var tilt := deg_to_rad(thigh[index])
		var more := deg_to_rad(extra[index])
		var upper: int = bones[label + "UpLeg"]
		var shin: int = bones[label + "Leg"]
		var ankle: int = bones[label + "Foot"]
		_set_world_rotation(upper, Basis(lateral, -tilt) * _world(upper).basis)
		_set_world_rotation(shin, Basis(lateral, (tilt + more) * 2.0) * _world(shin).basis)
		_set_world_rotation(ankle, Basis(lateral, -(tilt + more) * 2.0 + tilt) * _world(ankle).basis)
	return feet - (world("LeftFoot").origin + world("RightFoot").origin) * 0.5


## Knees stay softly flexed and the pelvis sinks over the shield foot. The ankles
## are put back where the clip left them, so the feet do not slide.
func _stance_body(facing: Vector3) -> void:
	var weight := _stance
	if weight < 0.004:
		return
	var lateral := Vector3.UP.cross(facing).normalized()
	var drop := _bend_legs(
		[STANCE_THIGH[0] * weight, STANCE_THIGH[1] * weight],
		[STANCE_KNEE_EXTRA[0] * weight, STANCE_KNEE_EXTRA[1] * weight], lateral)
	_shift_hips(drop + Vector3.DOWN * STANCE_SINK * weight + lateral * -STANCE_HIP_SHIFT * weight)
	# Expressive but upright torso, with a slow breathing sway.
	var pitch := deg_to_rad(STANCE_TORSO_PITCH * weight + sin(_time * 1.15) * 1.1 * weight)
	var yaw := deg_to_rad(STANCE_TORSO_YAW * weight + sin(_time * 0.71) * 1.3 * weight)
	for index in SPINE_SHARE.size():
		var joint: int = bones[["Spine", "Spine1", "Spine2"][index]]
		_set_world_rotation(joint, Basis(Vector3.UP, yaw * SPINE_SHARE[index]) * Basis(lateral, pitch * SPINE_SHARE[index]) * _world(joint).basis)


## A person standing: soft knees, the weight settled on one hip, breathing.
func _rest_body(facing: Vector3) -> void:
	var weight := _rest
	if weight < 0.01:
		return
	var lateral := Vector3.UP.cross(facing).normalized()
	var drop := _bend_legs(
		[REST_THIGH[0] * weight, REST_THIGH[1] * weight],
		[REST_KNEE_EXTRA[0] * weight, REST_KNEE_EXTRA[1] * weight], lateral)
	# The pelvis rides over the right foot as the weight settles.
	var sway := sin(_time * 0.36) * 0.35 + 0.65
	_shift_hips(drop + Vector3.DOWN * REST_SINK * weight + lateral * -REST_HIP_SHIFT * weight * sway)
	var breathe := sin(_time * 0.52)
	for index in SPINE_SHARE.size():
		var joint: int = bones[["Spine", "Spine1", "Spine2"][index]]
		var pitch := deg_to_rad((1.7 + breathe * 0.8) * weight * SPINE_SHARE[index])
		var yaw := deg_to_rad((1.3 + sin(_time * 0.31) * 0.9) * weight * SPINE_SHARE[index] * sway)
		_set_world_rotation(joint, Basis(lateral, pitch) * Basis(Vector3.UP, yaw) * _world(joint).basis)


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


## Shield-led block: the whole left side turns in behind the caetra, the weight
## goes back over the rear leg and the knees take the load, so the shield reads as
## part of the body rather than an item floating in front of it.
func _block_body(facing: Vector3, brace: float) -> void:
	var weight := _block_amount
	var lateral := Vector3.UP.cross(facing).normalized()
	var drop := _bend_legs(
		[3.2 * weight, 2.0 * weight], [1.2 * weight, 0.7 * weight], lateral)
	_shift_hips(drop + facing * (0.048 * weight - 0.018 * brace) + lateral * -0.024 * weight + Vector3.DOWN * 0.024 * weight)
	var turn := deg_to_rad(-20.0 * weight - 4.0 * brace)
	for index in SPINE_SHARE.size():
		var joint: int = bones[["Spine", "Spine1", "Spine2"][index]]
		_set_world_rotation(joint, Basis(Vector3.UP, turn * SPINE_SHARE[index]) * _world(joint).basis)
	var pitch := deg_to_rad(7.0 * weight + 3.0 * brace)
	_set_world_rotation(bones.Spine, Basis(lateral, pitch) * _world(bones.Spine).basis)
	# The left shoulder rolls forward and down under the rim.
	var shoulder: int = bones.LeftShoulder
	_set_world_rotation(shoulder, Basis(Vector3.UP, turn * 0.55) * Basis(lateral, -deg_to_rad(9.0 * weight)) * _world(shoulder).basis)
	# The head tucks behind the boss but keeps the threat in view.
	var tilt := Basis(Vector3.UP, deg_to_rad(6.0 * weight)) * Basis(lateral, deg_to_rad(6.0 * weight))
	_set_world_rotation(bones.Head, tilt * _world(bones.Head).basis)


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


## Elbow plane of the current (clip or solved) arm, so a driven arm still bends the
## way the animation bends it instead of holding a fixed pose.
func _clip_pole(chain: PackedInt32Array, goal: Vector3) -> Vector3:
	var shoulder := _world(chain[0]).origin
	var elbow := _world(chain[1]).origin
	var direction := (goal - shoulder).normalized()
	if direction.length_squared() < 0.5:
		return Vector3.ZERO
	return (elbow - shoulder).slide(direction)


func _caetra(chest: Transform3D, delta: float, brace: float, ik: float, moving: bool) -> void:
	var carry := Vector3(0.33, -0.35, 0.065 + _stride.x * 0.16)
	var ready := Vector3(0.30, -0.18, 0.26 + _stride.x * 0.12)
	if moving:
		# A shield on the move rides higher and further forward, clear of the hip.
		ready += Vector3(-0.01, 0.075, 0.055)
	# The braced shield sits close to the chest, not extended in front of it.
	var center := carry.lerp(ready, _guard).lerp(Vector3(0.235, -0.055, 0.335), _block_amount)
	center += Vector3(0.0, -0.01, 0.03) * brace
	center += Vector3(0.0, 0.0, 0.004 * _block_amount * sin(_time * 3.1))
	# The caetra face stays on the threat line instead of turning edge-on.
	var angles := Vector3(-9.0, 63.0, -8.0).lerp(Vector3(-7.0, 15.0, 9.0), _guard)
	angles = angles.lerp(Vector3(-15.0, 4.0, 13.0), _block_amount)
	angles += Vector3(-3.0, -4.0, 0.0) * brace
	var item := chest * Transform3D(Basis.from_euler(angles * PI / 180.0), center)
	# Block: the elbow drops under the rim and the forearm stands vertical, which
	# braces the shield against the body. Elsewhere: the clip's own elbow plane.
	var pole := chest.basis * Vector3(0.16, -1.0, 0.10)
	if _block_amount < 0.5:
		var guide := _clip_pole(left, item.origin)
		pole = guide if guide.length_squared() > 0.0004 else chest.basis * Vector3(0.52, -0.86, -0.46)
	_solve_held(0, _shield_reach(item * _shield_socket), pole, _held.x * ik, delta, WRIST_LIMIT, true)


func _weapon(chest: Transform3D, delta: float, is_attack: bool, recovering: bool, moving: bool, ik: float) -> void:
	# Carried low and close to the seam of the thigh, not pushed sideways.
	var carry := Vector3(-0.30, -0.36, 0.06)
	var ready := Vector3(-0.29, -0.26, 0.27 + _stride.y * 0.22)
	if spearman:
		# A carried spear sits at the hip; the hand stays below the chin so the
		# shaft never crosses the face.
		carry = Vector3(-0.17, -0.37, 0.03)
		ready = Vector3(-0.27, -0.21, 0.26 + _stride.y * 0.22)
	var center := carry.lerp(ready, _guard)
	if spearman and is_attack:
		_spear_attack(chest, delta, ready)
		return
	# Relaxed: the blade hangs down and back along the leg.
	var low := Vector3(-0.24, -0.76, -0.58)
	if moving:
		low = Vector3(-0.26, -0.70, -0.66)
	var high := Vector3(-0.24, 0.34 + 0.15 * _stride.y, 1.0)
	if spearman:
		low = Vector3(-0.05, 0.72 + 0.08 * _stride.y, 0.72)
		high = Vector3(-0.12, 0.20, 1.0)
	elif recovering:
		center += Vector3(-0.04, -0.02, 0.06) * (1.0 - smoothstep(0.0, 1.0, recovery_progress))
	center += Vector3(0.02, -0.04, -0.13) * _block_amount
	var direction := (chest.basis * low.lerp(high, _guard)).normalized()
	var point := chest * center
	if ik <= 0.02:
		# Free carry: the blade hangs from the hand where the clip puts it.
		point = _world(right[2]).origin
	direction = _clear_shaft(point, direction)
	var normal := (chest.basis * Vector3(-0.92, 0.32, 0.04)).slide(direction).normalized()
	var item := Transform3D(Basis(direction.cross(normal), direction, normal), point)
	var pole := chest.basis * Vector3(-0.51, -0.86, -0.55)
	if not (is_attack or recovering):
		var guide := _clip_pole(right, point)
		pole = guide if guide.length_squared() > 0.0004 else pole
	# During a swordsman strike the ramp is zero: the recovered slash clip owns
	# the arm and the wrist, so the falcata can only follow the hand rigidly.
	# The spear is driven by this layer for the whole strike, so it keeps full weight.
	var weight := _held.y * ik * (1.0 if spearman else _arm_ramp)
	_solve_held(1, item * _sword_socket, pole, weight, delta, WRIST_LIMIT, not (is_attack or recovering))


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
	_solve_held(1, item * _sword_socket, pole, _held.y, delta, limit, false)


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


func _solve_held(index: int, target: Transform3D, pole: Vector3, weight: float, delta: float, limit: float, free: bool) -> void:
	var chain := left if index == 0 else right
	if weight <= 0.02:
		# The clip owns the shoulder and the elbow; only the wrist turns.
		if free:
			_free_wrist(index, target.basis)
		return
	_aim_arm(chain, target.origin, pole)
	_limit_wrist(index, target.basis, delta, limit)
	_blend_arm(chain, weight)


## Turns the wrist toward the carried item without leaving the clip's arm. The
## correction is a fraction of the way, capped, so the hand never breaks.
func _free_wrist(index: int, desired: Basis) -> void:
	var mix: float = _free_mix[index]
	if mix < 0.01:
		return
	var chain := left if index == 0 else right
	var current := _world(chain[2]).basis.orthonormalized().get_rotation_quaternion()
	var wish := desired.orthonormalized().get_rotation_quaternion()
	var angle := current.angle_to(wish)
	if angle < 0.0001:
		return
	var share := FREE_WRIST * mix * clampf(FREE_WRIST_LIMIT / angle, 0.0, 1.0)
	_set_world_rotation(chain[2], Basis(current.slerp(wish, share)))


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
