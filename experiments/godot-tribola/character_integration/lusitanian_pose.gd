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
##
## M4.2E: the carried caetra is a solved state, not a released one. M4.2C left the
## arm to the clip in the relaxed march and run and let the wrist correct at most
## 26 deg; measured over a whole cycle, the clip carries the face 117 deg off outboard
## in the walk and 152 deg in the run (turned into the body), sweeps the rim 59 cm
## fore-aft and 70 mm inside the left thigh. So the clip now only decides WHERE the
## shield hangs: the hand is pushed clear of the thigh, the swing is damped to what
## a 47 cm hide shield allows, and the outer face is held outboard in every state.
## A defensive run is its own carry -- caetra in at the chest, face forward -- and is
## no longer a guard pose carried by a man who happens to be running.

const Kinematics := preload("res://character_integration/legionary_posture.gd")
const SIDES := ["Left", "Right"]
const WRIST_LIMIT := PI * 30.0 / 180.0
const THRUST_WRIST_LIMIT := PI * 58.0 / 180.0
## Smallest angle between the forearm and the spear shaft in the coil and in the
## extension; closer, the shaft runs inside the arm (M4.2E.2).
const COIL_SHAFT_SPREAD := PI * 14.0 / 180.0
const THRUST_SHAFT_SPREAD := PI * 12.0 / 180.0
## Relaxed standing carry presets for the spearman (M4.2E.3, cycled with P in the demo).
## 0 = Alt. 1 upright sentinel, 1 = Alt. 2 low relaxed carry, 2 = Alt. 3 waist balanced (default).
## Coordinates are wrist offsets from Hips in actor space (+X left, +Y up, +Z forward).
## Negative `roll_deg` gently pronates the forearm around the shaft (+axis), tilting the palm
## inward-and-down instead of locking it rigidly in the vertical sagittal plane.
const REST_VARIANTS := [
	{
		"id": &"sentinel",
		"label_en": "Alt. 1 · Upright sentinel",
		"label_pt": "Alt. 1 · Sentinela erguida",
		"short_en": "Alt.1 Sentinel",
		"short_pt": "Alt.1 Erguida",
		"hand": Vector3(-0.278, 0.125, 0.190),
		"pitch": 0.86,
		"yaw": 0.08,
		"roll_deg": -14.0,
		"pole": Vector3(-0.22, -0.82, -0.52),
	},
	{
		"id": &"low_carry",
		"label_en": "Alt. 2 · Low relaxed carry",
		"label_pt": "Alt. 2 · Transporte baixo",
		"short_en": "Alt.2 Low",
		"short_pt": "Alt.2 Baixa",
		"hand": Vector3(-0.285, -0.015, 0.165),
		"pitch": 0.38,
		"yaw": 0.11,
		"roll_deg": -20.0,
		"pole": Vector3(-0.22, -0.78, -0.58),
	},
	{
		"id": &"waist_balanced",
		"label_en": "Alt. 3 · Waist balanced",
		"label_pt": "Alt. 3 · Equilíbrio à cintura",
		"short_en": "Alt.3 Waist",
		"short_pt": "Alt.3 Cintura",
		"hand": Vector3(-0.278, 0.055, 0.180),
		"pitch": 0.56,
		"yaw": 0.10,
		"roll_deg": -18.0,
		"pole": Vector3(-0.22, -0.80, -0.56),
	},
]
const DEFAULT_REST_VARIANT := 2
## Resting clavicle slope when standing armed: Posture V6 Idle leaves both clavicles flat
## (0 deg, as in T-pose), while Walking naturally lowers them to -12..-21 deg.
const REST_CLAVICLE_DROP := PI * 8.0 / 180.0
## Rate at which the spearman blends when the player cycles rest posture alternatives (P).
const REST_VARIANT_RATE := 7.0
## The caetra is solved from its face outwards, so the hand only has to close the
## last few degrees the elbow plane cannot cover.
# With the elbow down at the ribs the forearm points down and forward, so a rim
# held square to the threat is a flexed wrist: 52 deg, measured, against a limit
# that has to allow it. The clamp only exists so the hand never breaks.
const SHIELD_WRIST_LIMIT := PI * 47.0 / 180.0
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
## M4.2E carry. The caetra is 0.47 m across and 0.105 m thick (measured from the mesh),
## the thigh is 0.082 m in radius, and the grip sits at the shield's centre, 0.079 m
## behind it. That is what fixes these numbers: the centre has to hang at least 0.205 m
## outboard of the hip joint for the inner plate and the fist to clear the leg, and no
## more than 0.30 m or the arm reads as held out.
const CARRY_OUT := Vector2(0.218, 0.300)   # shield centre, outboard of the left hip joint (m)
const CARRY_UP := Vector2(-0.195, -0.125)  # shield centre, below the hip joint in walk (m)
const CARRY_SWING := 0.22                  # share of the clip's fore-aft travel kept
const CARRY_WALK := 0.050                  # ...capped at this half-amplitude (m)
const CARRY_RUN := 0.075
## Face outboard, a little down and forward (~29 deg off +X): a carried shield hangs
## open and natural beside the hip without pushing forearm supination onto the 180 deg seam.
const CARRY_FACE := Vector3(0.87, -0.10, 0.48)
const CARRY_TOP := Vector3(-0.02, 0.99, -0.12)
## Defensive run: in at the chest, slightly left of the sternum. Far enough to be held,
## close enough to be a guard, and lower than the block's eye line so the two states
## cannot be confused.
const DEFENSIVE_GRIP := Vector3(0.19, -0.055, 0.226)
const DEFENSIVE_FACE := Vector3(0.20, -0.05, 0.98)
const DEFENSIVE_TOP := Vector3(-0.04, 1.0, -0.07)
## A state change may turn the carried caetra quickly, but not by 18 deg in one 60 Hz
## frame: at 13/s the guard weight alone moved the face 11 deg in a frame, and the
## hand followed it exactly. 3.5 rad/s is 200 deg/s -- half a turn in a second, which
## is still a decisive move for a shield being brought on guard.
const CARRY_TURN_RATE := 3.5     # rad/s
const CARRY_SLIDE_RATE := 1.5    # m/s
## The fist itself cannot flick either: 10 rad/s is 573 deg/s, well above what a wrist
## does voluntarily, and it is what keeps a state change from teleporting the hand.
const HAND_TURN_RATE := 10.0     # rad/s

## Where the braced caetra is gripped, in chest space. Kept as a member so the
## capture and diagnostic harnesses can sweep it without editing the layer.
var block_grip := Vector3(0.13, 0.042, 0.345)
## Where the caetra goes during a strike: offset from the guard grip and the face
## direction, both swept by the diagnostic harness.
var attack_grip := Vector3(0.037, -0.12, 0.02)
var attack_face := Vector3(0.55, 0.77, 0.32)
var spearman := false
var combat_mode := false
var ground_height: Callable
var motion_root: Node3D
var strike_progress := 0.0
var recovery_progress := 0.0
var rest_variant := DEFAULT_REST_VARIANT

var _guard := 0.0
var _attack_blend := 0.0
var _block_amount := 0.0
## Defensive-run carry weight, and how much of the clip's fore-aft swing the shield
## keeps at the current gait.
var _defensive := 0.0
var _running := 0.0
var _spear_rotation := Quaternion.IDENTITY
var _spear_ready := false
var _spear_twist := 0.0
var _rest_hand_pos: Vector3 = REST_VARIANTS[DEFAULT_REST_VARIANT]["hand"]
var _rest_pitch: float = REST_VARIANTS[DEFAULT_REST_VARIANT]["pitch"]
var _rest_yaw: float = REST_VARIANTS[DEFAULT_REST_VARIANT]["yaw"]
var _rest_roll_deg: float = REST_VARIANTS[DEFAULT_REST_VARIANT]["roll_deg"]
var _rest_pole: Vector3 = REST_VARIANTS[DEFAULT_REST_VARIANT]["pole"]
## The carried item's own state, kept across frames so its motion is continuous even
## when the weights that produced its target change in one frame.
var _carry_pos := Vector3.ZERO
var _carry_face := Vector3.ZERO
var _carry_top := Vector3.UP
var _carry_ready := false
var _preserve_thrust := false
## The rotation each hand was actually given last frame, so the fist can be slewed
## instead of snapping to whatever the solver produced this frame.
var _hand_rot: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]
var _hand_ready: Array[bool] = [false, false]
var _stance := 0.0
var _rest := 0.0
var _time := 0.0
var _arm_ramp := 1.0
var _held := Vector2.ZERO
var _stride := Vector2.ZERO
# Seed left arm roll on the anatomical supination branch (+1.8 rad, matching guard +1.87 rad)
# so relaxed caetra carry stays in a continuous +90..+136 deg band instead of flipping to -136 deg.
var _roll := Vector2(1.8, 0.0)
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


func set_rest_variant(index: int, instant := false) -> void:
	rest_variant = posmod(index, REST_VARIANTS.size())
	if instant:
		var spec: Dictionary = REST_VARIANTS[rest_variant]
		_rest_hand_pos = spec["hand"]
		_rest_pitch = spec["pitch"]
		_rest_yaw = spec["yaw"]
		_rest_roll_deg = spec["roll_deg"]
		_rest_pole = spec["pole"]


func cycle_rest_variant() -> int:
	# Cycle order starting from default Alt. 3 (index 2): Alt. 3 -> Alt. 1 -> Alt. 2 -> Alt. 3.
	set_rest_variant(rest_variant + 1, false)
	return rest_variant


func rest_variant_label(english := false, short := false) -> String:
	var spec: Dictionary = REST_VARIANTS[rest_variant]
	var key := ("short_" if short else "label_") + ("en" if english else "pt")
	return String(spec[key])


func setup(rig: Skeleton3D, shield_pivot: Node3D, sword_pivot: Node3D) -> bool:
	if not super.setup(rig, shield_pivot, sword_pivot):
		return false
	for side: String in SIDES:
		var joint := rig.find_bone("mixamorig_" + side + "Shoulder")
		if joint < 0:
			return false
		bones[side + "Shoulder"] = joint
	for side_index in 2:
		var chain: PackedInt32Array = left if side_index == 0 else right
		var upper := rig.get_bone_global_rest(chain[0])
		var fore := rig.get_bone_global_rest(chain[1])
		var hand := rig.get_bone_global_rest(chain[2])
		# The T-pose arm only bends ~13 deg vertically along the shoulder slope, so
		# cross(upper, fore) points nearly along +/-Z (~72 deg off the true elbow hinge),
		# which twisted the humerus +87..+171 deg in _limit_wrist (candy-wrapper collapse).
		# Project the true T-pose forward-flexion hinge (-Y left, +Y right) perpendicular
		# to each bone axis; verified within 2.6 deg of Running/Walking clips.
		var plane_hinge := Vector3.DOWN if side_index == 0 else Vector3.UP
		var upper_axis := (fore.origin - upper.origin).normalized()
		var fore_axis := (hand.origin - fore.origin).normalized()
		var upper_hinge := plane_hinge.slide(upper_axis).normalized()
		var fore_hinge := plane_hinge.slide(fore_axis).normalized()
		_upper_hinge.append(Kinematics._hinge_basis(Vector3.UP, upper.basis.orthonormalized().inverse() * upper_hinge).inverse())
		_fore_hinge.append(Kinematics._hinge_basis(Vector3.UP, fore.basis.orthonormalized().inverse() * fore_hinge).inverse())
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
	_preserve_thrust = spearman and (is_attack or recovering)
	var moving := state in [&"walk", &"run"]
	var blocking := state == &"block"
	var response := 1.0 - exp(-13.0 * delta)
	_guard = lerpf(_guard, float((combat_mode and state != &"walk") or is_attack or recovering or blocking), response)
	# A block has its own entry: slower than a pose weight so the body commits.
	_block_amount = lerpf(_block_amount, float(blocking), 1.0 - exp(-7.5 * delta))
	# A defensive run is its own carry state: running, armed, and not striking.
	var defense_target := float(state == &"run" and combat_mode and shield.visible)
	_defensive = lerpf(_defensive, defense_target, 1.0 - exp(-6.5 * delta))
	_running = lerpf(_running, float(state == &"run"), response)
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
	# The caetra is solved in every state. In the relaxed states the target comes
	# from the clip's own hand, so the arm still swings -- it is the ORIENTATION the
	# clip may no longer decide, which is what the played builds got wrong.
	var shield_ik := 1.0
	# The clavicle clamp keeps the old policy, measured on how much of the arm the
	# clip still owns rather than on who solves the shield's face.
	var shield_release := 1.0
	# The strike keeps full weight; the swordsman's handover is the smooth
	# _arm_ramp inside _weapon, not an instant drop of the IK target.
	if is_attack or recovering:
		sword_ik = 1.0
	elif moving:
		# Relaxed locomotion swings freely; a defensive run lifts the gear.
		# The spear is carried, so the arm keeps a little more of the clip's swing.
		sword_ik = lerpf(0.62, 0.86, _guard) if spearman else lerpf(0.0, 0.5, _guard)
		shield_release = lerpf(0.0, 0.9, _guard)
	elif posture < 0.04:
		sword_ik = 0.0
		shield_release = 0.0
	var free_target := 1.0 - maxf(sword_ik, shield_release)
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
		_caetra(chest, delta, brace, shield_ik, facing)
	if _held.y > 0.002:
		_weapon(chest, delta, state, sword_ik)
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
	# A braced man crouches into the shield: the trunk folds forward over the rim and
	# that is what brings the head down behind it instead of beside it.
	var pitch := deg_to_rad(14.0 * weight + 4.0 * brace)
	_set_world_rotation(bones.Spine, Basis(lateral, pitch) * _world(bones.Spine).basis)
	_set_world_rotation(bones.Spine1, Basis(lateral, pitch * 0.45) * _world(bones.Spine1).basis)
	# The left shoulder rolls forward and down under the rim.
	var shoulder: int = bones.LeftShoulder
	_set_world_rotation(shoulder, Basis(Vector3.UP, turn * 0.55) * Basis(lateral, -deg_to_rad(9.0 * weight)) * _world(shoulder).basis)
	# The head ducks in behind the rim: the chin comes down so the rim reaches the
	# eye line, and the eyes stay on the threat over the edge.
	var tilt := Basis(Vector3.UP, deg_to_rad(6.0 * weight)) * Basis(lateral, deg_to_rad(20.0 * weight))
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
		var held_side := _held.x if index == 0 else _held.y
		var rest_drop := _rest * held_side
		if rest_drop > 0.001:
			# Relax the flat 0-deg T-pose clavicle slope in Idle without ever lifting a clip
			# that already drops lower (e.g. walk -> rest transition).
			rise = lerpf(rise, minf(rise, -REST_CLAVICLE_DROP), rest_drop)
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


func _caetra(chest: Transform3D, delta: float, brace: float, ik: float, facing: Vector3) -> void:
	# Keep the brace centered over the ribs. The strike retains its tested clearance.
	var strike := maxf(_attack_blend, float(_preserve_thrust))
	var ready := Vector3(0.23, -0.095, 0.25).lerp(Vector3(0.27, -0.07, 0.28), strike)
	var drive := _stride.x * _running
	# The chest-relative carries still blend in chest space, but the carried shield
	# hangs from the hip the clip swings, so it is solved in world space.
	var center := _carry_center(facing)
	center = center.lerp(chest * ready, _guard)
	# Defensive run: in at the chest, left of the sternum, riding the stride.
	var defense: Vector3 = DEFENSIVE_GRIP + Vector3(-0.020, 0.018, 0.045) * drive
	center = center.lerp(chest * defense, _defensive)
	# The braced shield rises to the eye line, which is what puts the rim between the
	# head and the threat instead of leaving the face beside it.
	center = center.lerp(chest * block_grip, _block_amount)
	# The cut sweeps a volume the width of the caetra. During the stroke the shield
	# settles back onto the M4.2C strike line, which the blade clears: the guard is
	# what had to change, so the approved swing keeps the space it was tuned in.
	# A spear thrust leaves the rim where it is: the caetra keeps covering the
	# thrust instead of opening for it, and the shaft is the blade's equal, not the
	# sword's. Only the falcata's across-the-body cut needs the rim to move.
	var stroke := 0.0 if spearman else _attack_blend
	center += chest.basis * attack_grip * stroke
	center += chest.basis * Vector3(0.0, -0.01, 0.03) * brace
	center += Vector3(0.0, 0.0, 0.004 * _block_amount * sin(_time * 3.1))
	# The face is the constraint, in the body's own axes: outboard when carried, at
	# the opponent over the fist in guard, straight down the run in the defensive
	# carry, and square on the attack line in the block.
	var yaw := deg_to_rad(4.0 * _stride.x + 12.0 * drive)
	var face := Basis(Vector3.UP, yaw) * (CARRY_FACE + Vector3.UP * 0.20 * drive)
	face = face.lerp(Vector3(0.96, 0.03 + 0.025 * sin(_time * 0.52), 0.28), _rest)
	face = face.lerp(Vector3(0.20, -0.06, 0.98), _guard)
	var defensive_face := Basis(Vector3.UP, deg_to_rad(9.0) * drive) * (DEFENSIVE_FACE + Vector3.UP * 0.13 * drive)
	face = face.lerp(defensive_face, _defensive)
	face = face.lerp(Vector3(0.06, -0.02, 1.0), _block_amount)
	face += Vector3(-0.04, -0.02, 0.0) * brace
	# During the stroke the caetra sits on the M4.2C strike line, which is the line
	# the approved swing was tuned against: opening the rim to the cut. Reproducing
	# it is what keeps the blade out of the shield.
	face = face.lerp(attack_face, stroke)
	var top := CARRY_TOP.lerp(Vector3(-0.07, 0.99, -0.11), _guard)
	top = top.lerp(DEFENSIVE_TOP, _defensive)
	top = top.lerp(Vector3(-0.05, 1.0, -0.15), _block_amount)
	# Measured against the ground, not against a leaning torso: a fighter who folds
	# forward over the rim still holds the caetra square to the threat.
	var upright := Basis(Vector3.UP.cross(facing).normalized(), Vector3.UP, facing).orthonormalized()
	# The elbow is a posture, not an output: hanging down and back under the carried
	# shield (kept tucked rather than flared sideways), at the ribs in guard, in at the
	# ribs for the defensive run, and lifted for a rim that sits at the eye line in block.
	var pole := chest.basis * (Vector3(0.24, -0.78, -0.58) + Vector3(-0.04, 0.05, 0.57) * drive)
	var guard_pole := Vector3(0.30, -0.58, -0.22).lerp(Vector3(0.38, -0.52, -0.20), strike)
	pole = pole.lerp(chest.basis * guard_pole, _guard)
	pole = pole.lerp(chest.basis * (Vector3(0.30, -0.62, -0.46) + Vector3(-0.08, 0.02, 0.34) * drive), _defensive)
	pole = pole.lerp(chest.basis * Vector3(0.30, -0.55, -0.35), _block_amount)
	# One bounded step per frame: the item is slewed to its target instead of jumping.
	# Store the position in actor space so running speed and turns do not pull the
	# shield behind the left shoulder or delay it as the whole character moves.
	var anchor := motion_root.global_position
	var local_center := upright.transposed() * (center - anchor)
	if not _carry_ready or _preserve_thrust:
		_carry_pos = local_center
		_carry_face = face.normalized()
		_carry_top = top
		_carry_ready = true
	else:
		_carry_pos = _carry_pos.move_toward(local_center, CARRY_SLIDE_RATE * delta)
		_carry_face = _slew_direction(_carry_face, face.normalized(), CARRY_TURN_RATE, delta)
		_carry_top = _slew_direction(_carry_top, top, CARRY_TURN_RATE * 2.0, delta)
	center = anchor + upright * _carry_pos
	face = _carry_face
	top = _carry_top
	var item := _shield_frame(center, upright * face, upright * top)
	var target := _shield_reach(item * _shield_socket)
	if _held.x > 0.002:
		target = _shield_roll(center, upright * face, upright * top, pole, target)
	_solve_held(0, target, pole, _held.x * ik, delta, SHIELD_WRIST_LIMIT, true)


## Where a carried caetra hangs: beside the outside of the left hip and thigh. The
## clip still decides the swing, but only its shape -- the hand is pushed out clear of
## the leg, the fore-aft travel is damped to what a shield of this weight allows, and
## the height is held inside a band so the rim never climbs into the waist.
func _carry_center(facing: Vector3) -> Vector3:
	var hip := world("LeftUpLeg").origin
	var swing := world("LeftHand").origin - hip
	var lateral := Vector3.UP.cross(facing).normalized()
	var out := clampf(swing.dot(lateral), CARRY_OUT.x + 0.019 * _running, CARRY_OUT.y)
	var clip_forward := swing.dot(facing)
	var walk_forward := clampf(clip_forward * CARRY_SWING, -CARRY_WALK, CARRY_WALK)
	var run_forward := CARRY_RUN * tanh(clip_forward / 0.18)
	var fwd := lerpf(walk_forward, run_forward, _running)
	var run_up := -0.145 + 0.095 * tanh((swing.y + 0.015) / 0.12)
	var up := lerpf(clampf(swing.y, CARRY_UP.x, CARRY_UP.y), run_up, _running)
	# The resting hand hangs below the walking band. Keep its sway and give the
	# elbow room to extend while the shield still clears the thigh.
	out = lerpf(out, clampf(swing.dot(lateral), 0.219, 0.259), _rest)
	fwd = lerpf(fwd, clampf(clip_forward * 0.62, -0.045, 0.065), _rest)
	var rest_up := clampf(swing.y + 0.005, -0.325, -0.250) + 0.006 * sin(_time * 0.52)
	up = lerpf(up, rest_up, _rest)
	return hip + lateral * out + facing * fwd + Vector3.UP * up


## Turns a direction towards another no faster than `rate` radians per second.
func _slew_direction(current: Vector3, wish: Vector3, rate: float, delta: float) -> Vector3:
	var angle := current.angle_to(wish)
	if angle < 0.0001:
		return wish
	return current.slerp(wish, minf(1.0, rate * delta / angle)).normalized()


## Places the caetra by its face and its rim instead of by three Euler angles in
## chest space. The mesh's own axes are fixed inside the arm: the outer face is
## pivot +Z (the boss side) and the rim top is pivot +Y, so the hand socket only
## decides where the grip sits. Nothing here can roll the shield onto its edge.
func _shield_frame(center: Vector3, face: Vector3, top: Vector3) -> Transform3D:
	var forward := face.normalized()
	var up := (top - forward * top.dot(forward)).normalized()
	if up.length_squared() < 0.25:
		up = Vector3.UP.slide(forward).normalized()
	var mesh := Basis(Vector3.BACK, Vector3.UP, Vector3.BACK.cross(Vector3.UP))
	var want := Basis(forward, up, forward.cross(up))
	return Transform3D(want * mesh.transposed(), center)


## The caetra is round, so spinning it in the hand about its own face changes
## nothing anyone can see: the boss stays central and the grip stays under it. That
## makes the roll, not the elbow, the thing to spend on the wrist. For each roll of
## the rim, take the one whose socket leaves the hand the least rotation to close.
func _shield_roll(center: Vector3, face: Vector3, top: Vector3, pole: Vector3, first: Transform3D) -> Transform3D:
	var shoulder := _world(left[0]).origin
	var axis := face.normalized()
	var best := first
	var least := INF
	for step in 72:
		var spun := Basis(axis, TAU * step / 72.0) * top
		var item := _shield_frame(center, face, spun)
		var target := _shield_reach(item * _shield_socket)
		var guide := _arm_positions(left, target.origin, pole)
		var upper := (guide[0] - shoulder).normalized()
		var fore := (guide[1] - guide[0]).normalized()
		var hinge := upper.cross(fore)
		if hinge.length_squared() < 0.001:
			continue
		var neutral_fore := Kinematics._hinge_basis(fore, hinge.normalized()) * _fore_hinge[0]
		var neutral := (neutral_fore * _rest_hand[0]).get_rotation_quaternion()
		var wish := target.basis.orthonormalized().get_rotation_quaternion()
		var turn := wish * neutral.inverse()
		var axial := Vector3(turn.x, turn.y, turn.z).dot(fore)
		var twist_rad := wrapf(2.0 * atan2(axial, turn.w), -PI, PI)
		var twist_err := absf(wrapf(twist_rad - 1.85, -PI, PI))
		var score := _swing_angle(turn, fore) + twist_err * 0.06
		if score < least:
			least = score
			best = target
	return best


## Of every elbow plane that still reaches the grip, take the one that leaves the
## wrist the least rotation: the forearm supplies the pronation, and the hand only
## closes the leftover. A fixed pole is what put the shield on its edge, because
## the clip's wrist and the socket roll left a rotation the wrist cannot do.
func _shield_pole(target: Transform3D, fallback: Vector3) -> Vector3:
	var shoulder := _world(left[0]).origin
	var axis := (target.origin - shoulder).normalized()
	if axis.length_squared() < 0.25:
		return fallback
	var base := axis.cross(Vector3.UP)
	if base.length_squared() < 0.01:
		base = axis.cross(Vector3.RIGHT)
	base = base.normalized()
	var side := axis.cross(base).normalized()
	var wish := target.basis.orthonormalized().get_rotation_quaternion()
	# Which way is outboard, so a flung elbow can be told from a tucked one.
	var out := shoulder - _world(bones.Spine2).origin
	out.y = 0.0
	out = out.normalized() if out.length_squared() > 0.0001 else Vector3.LEFT
	var best := fallback
	var least := INF
	for step in 36:
		var angle := TAU * step / 36.0
		var candidate := (base * cos(angle) + side * sin(angle)).normalized()
		var guide := _arm_positions(left, target.origin, candidate)
		var upper := (guide[0] - shoulder).normalized()
		var fore := (guide[1] - guide[0]).normalized()
		var hinge := upper.cross(fore)
		if hinge.length_squared() < 0.001:
			continue
		var neutral_fore := Kinematics._hinge_basis(fore, hinge.normalized()) * _fore_hinge[0]
		var neutral := (neutral_fore * _rest_hand[0]).get_rotation_quaternion()
		# The arm has to read as an arm: the elbow hangs at or under the shoulder and
		# the forearm runs from it to the grip, so its angle with vertical follows the
		# height of the grip. A raised elbow reads as a wing, and it is what used to
		# leave the caetra hanging plumb on its edge.
		var lift := clampf((target.origin.y - shoulder.y) / 0.32, 0.0, 1.0)
		# The weight matters: at 0.003 the solver would rather raise the elbow to the
		# ear than swing the wrist, which is exactly the wing a guard must not have. A
		# braced block is the exception — a rim at eye level is held by a lifted elbow,
		# and forcing it down there costs the square face — so the brace buys it back.
		var relaxed := 1.0 - 0.8 * _block_amount
		var plumb := absf(rad_to_deg(fore.angle_to(Vector3.DOWN)) - lerpf(56.0, 158.0, lift)) * 0.010 * relaxed
		var drop := maxf(0.0, (guide[0].y - shoulder.y) * 6.0) * relaxed
		# Height alone is not enough: an elbow held straight out at shoulder height
		# passes that test and still reads as a wing. The elbow belongs at the ribs.
		var flare := maxf(0.0, (guide[0] - shoulder).dot(out)) * 3.0 * relaxed
		var score := _swing_angle(wish * neutral.inverse(), fore) + plumb + drop + flare
		if score < least:
			least = score
			best = candidate
	return best


## How far the hand must swing once the forearm has taken all the twist it can.
func _swing_angle(turn: Quaternion, axis: Vector3) -> float:
	var axial := Vector3(turn.x, turn.y, turn.z).dot(axis)
	var twist := Quaternion(axis.x * axial, axis.y * axial, axis.z * axial, turn.w).normalized()
	var angle := (turn * twist.inverse()).normalized().get_angle()
	return minf(angle, TAU - angle)


func _weapon(chest: Transform3D, delta: float, state: StringName, ik: float) -> void:
	var is_attack := state == &"attack"
	var recovering := state == &"recovery"
	if spearman:
		var ready := Vector3(-0.27, -0.21, 0.26 + _stride.y * 0.22)
		if is_attack:
			_spear_ready = false
			_spear_attack(chest, delta, ready)
			return
		_spear_weapon(chest, delta, ready, ik, recovering)
		return
	# Swordsman: carried low and close to the seam of the thigh, not pushed sideways.
	var carry := Vector3(-0.30, -0.36, 0.06)
	var ready := Vector3(-0.29, -0.26, 0.27 + _stride.y * 0.22)
	var center := carry.lerp(ready, _guard)
	# Relaxed: the blade hangs down and back along the leg.
	var low := Vector3(-0.24, -0.76, -0.58)
	if state == &"run":
		low = Vector3(-0.26, -0.70, -0.66)
	var high := Vector3(-0.24, 0.34 + 0.15 * _stride.y, 1.0)
	if recovering:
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
	var weight := _held.y * ik * _arm_ramp
	_solve_held(1, item * _sword_socket, pole, weight, delta, WRIST_LIMIT, not (is_attack or recovering))


## Single-pass spear arm solver (M4.2E.3): relaxed carry/rest and combat guard never run
## back-to-back on the same bone chain. In pure relaxed states only _spear_carry evaluates
## from the untouched clip hand; in pure combat only _solve_held runs; during transitions
## their bone rotations slerp smoothly by `combat_weight`.
func _spear_weapon(chest: Transform3D, delta: float, ready: Vector3, ik: float, recovering: bool) -> void:
	var clip_hand := _world(right[2]).origin
	var combat_weight := 1.0 if recovering else _guard
	var frame := motion_root.global_basis.orthonormalized()
	var combat_pose: Array[Quaternion] = []
	if combat_weight > 0.002:
		var center := ready + Vector3(0.02, -0.04, -0.13) * _block_amount
		var point := chest * center
		var direction := _clear_shaft(point, (chest.basis * Vector3(-0.12, 0.20, 1.0)).normalized())
		var normal := (chest.basis * Vector3(-0.92, 0.32, 0.04)).slide(direction).normalized()
		var item := Transform3D(Basis(direction.cross(normal), direction, normal), point)
		var pole := chest.basis * Vector3(-0.36, -0.82, -0.48 + 0.12 * _stride.y * _running)
		var c_ik := 1.0 if recovering else lerpf(1.0, ik, _running)
		_solve_held(1, item * _sword_socket, pole, _held.y * c_ik, delta, WRIST_LIMIT, false)
		if combat_weight >= 0.998:
			# Seed relaxed carry state from the active combat grip so dropping guard never snaps.
			var hand_q := _world(right[2]).basis.orthonormalized().get_rotation_quaternion()
			_spear_rotation = frame.transposed().get_rotation_quaternion() * hand_q
			_spear_ready = true
			_spear_twist = clampf(_roll.y, -1.35, 1.35)
			return
		for bone_idx in right:
			combat_pose.append(skeleton.get_bone_pose_rotation(bone_idx))
			if _base_rotations.has(bone_idx):
				skeleton.set_bone_pose_rotation(bone_idx, _base_rotations[bone_idx])
		skeleton.force_update_bone_child_transform(right[0])
	_spear_carry(delta, _held.y, clip_hand)
	if combat_weight > 0.002:
		for i in right.size():
			var relaxed_q := skeleton.get_bone_pose_rotation(right[i])
			skeleton.set_bone_pose_rotation(right[i], relaxed_q.slerp(combat_pose[i], combat_weight))
		skeleton.force_update_bone_child_transform(right[0])
	else:
		# Keep _roll.y aligned with the anatomical relaxed twist so raising guard stays smooth.
		_roll.y = _spear_twist


func _spear_carry(delta: float, weight: float, clip_hand: Vector3) -> void:
	if weight < 0.002:
		_spear_ready = false
		return
	var spec: Dictionary = REST_VARIANTS[rest_variant]
	var blend := 1.0 - exp(-REST_VARIANT_RATE * delta)
	_rest_hand_pos = _rest_hand_pos.lerp(spec["hand"], blend)
	_rest_pitch = lerpf(_rest_pitch, spec["pitch"], blend)
	_rest_yaw = lerpf(_rest_yaw, spec["yaw"], blend)
	_rest_roll_deg = lerpf(_rest_roll_deg, spec["roll_deg"], blend)
	_rest_pole = _rest_pole.lerp(spec["pole"], blend).normalized()

	var frame := motion_root.global_basis.orthonormalized()
	var inv_frame := frame.transposed()
	var hip := world("Hips").origin
	var clip_local := inv_frame * (clip_hand - hip)
	# Smooth longitudinal stride arcs derived directly from the authored clip hand,
	# keeping lateral drift tight to the right flank (no double-frequency elbow flap).
	var walk_local := Vector3(
		-0.282 + clampf((clip_local.x + 0.305) * 0.28, -0.018, 0.018),
		-0.068 + clampf((clip_local.y + 0.075) * 0.42, -0.036, 0.038),
		0.025 + clampf(clip_local.z * 0.46, -0.115, 0.132)
	)
	var run_local := Vector3(
		-0.280 + clampf((clip_local.x + 0.250) * 0.12, -0.012, 0.010),
		-0.010 + clampf((clip_local.y - 0.070) * 0.42, -0.055, 0.055),
		0.042 + clampf(clip_local.z * 0.48, -0.135, 0.155)
	)
	var rest_local := _rest_hand_pos + Vector3(0.0, 0.005 * sin(_time * 0.52), 0.004 * sin(_time * 0.36))
	var local := walk_local.lerp(run_local, _running).lerp(rest_local, _rest)
	var goal := hip + frame * local

	var pitch_move := lerpf(0.26 + 0.20 * _stride.y, 0.12 + 0.30 * _stride.y, _running)
	var pitch := lerpf(pitch_move, _rest_pitch + 0.024 * sin(_time * 0.52), _rest)
	# Positive yaw turns the tip slightly inward so the butt stays clear outside the right thigh.
	var yaw := lerpf(0.10 + 0.040 * _stride.y, _rest_yaw + 0.008 * sin(_time * 0.36), _rest)
	var roll_rad := deg_to_rad(lerpf(lerpf(-14.0, -12.0, _running), _rest_roll_deg, _rest))
	var axis := frame * Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	var normal := (-frame.x).slide(axis).normalized().rotated(axis, roll_rad)
	var desired := (Basis(axis.cross(normal), axis, normal) * _sword_socket.basis).orthonormalized()
	var grip_world := goal + desired * sword.transform.origin
	var cleared := _clear_shaft(grip_world, axis)
	if cleared.angle_to(axis) > 0.0005:
		axis = cleared
		normal = (-frame.x).slide(axis).normalized().rotated(axis, roll_rad)
		desired = (Basis(axis.cross(normal), axis, normal) * _sword_socket.basis).orthonormalized()

	var target := inv_frame.get_rotation_quaternion() * desired.get_rotation_quaternion()
	if not _spear_ready:
		_spear_rotation = target
		_spear_ready = true
	else:
		var angle := _spear_rotation.angle_to(target)
		_spear_rotation = _spear_rotation.slerp(target, minf(1.0, 7.5 * delta / maxf(angle, 0.001)))
	var wrist := (frame * Basis(_spear_rotation)).orthonormalized()

	# Single continuous anatomical elbow pole (down and back beside the right ribs, tracking
	# the stride longitudinally instead of using _clip_pole + thresholded smoothstep).
	var walk_pole := Vector3(-0.22 - 0.05 * _stride.y, -0.80, -0.56 + 0.18 * _stride.y)
	var run_pole := Vector3(-0.26, -0.76, -0.58 + 0.22 * _stride.y)
	var pole := (frame * walk_pole.lerp(run_pole, _running).lerp(_rest_pole, _rest)).normalized()
	_aim_arm(right, goal, pole)

	var shoulder := _world(right[0]).origin
	var elbow := _world(right[1]).origin
	var wrist_pos := _world(right[2]).origin
	var upper := shoulder.direction_to(elbow)
	var fore := elbow.direction_to(wrist_pos)
	var hinge := upper.cross(fore).normalized()
	if hinge.length_squared() < 0.9:
		hinge = _world(right[1]).basis.x.slide(fore).normalized()
	var neutral_fore := Kinematics._hinge_basis(fore, hinge) * _fore_hinge[1]
	var neutral := (neutral_fore * _rest_hand[1]).get_rotation_quaternion()
	var turn := wrist.get_rotation_quaternion() * neutral.inverse()
	var axial := Vector3(turn.x, turn.y, turn.z).dot(fore)
	var raw_twist := 2.0 * atan2(axial, turn.w)
	var near_twist := _spear_twist + wrapf(raw_twist - _spear_twist, -PI, PI)
	if absf(near_twist) > 1.35 and absf(near_twist - signf(near_twist) * TAU) <= 1.35:
		near_twist -= signf(near_twist) * TAU
	var clamped := clampf(near_twist, -1.35, 1.35)
	_spear_twist = lerpf(_spear_twist, clamped, 1.0 - exp(-18.0 * delta))
	# Share 12% of pronation on the humerus on top of the true anatomical hinge; forearm
	# carries the rest so both shoulder and elbow bend cleanly in-plane without candy-wrapper.
	_set_world_rotation(right[0], Basis(upper, _spear_twist * 0.12) * Kinematics._hinge_basis(upper, hinge) * _upper_hinge[1])
	_set_world_rotation(right[1], Basis(fore, _spear_twist) * neutral_fore)
	_set_world_rotation(right[2], wrist)
	_blend_arm(right, weight)


## Spear thrust in chest space: coil beside the ribs, then a committed extension
## that the hips and front leg carry.
func _spear_attack(chest: Transform3D, delta: float, ready: Vector3) -> void:
	var progress := clampf(strike_progress, 0.0, 1.0)
	var draw := windup_curve(progress)
	var push := thrust_curve(progress)
	var coil := Vector3(-0.38, 0.16, 0.14)
	var extend := Vector3(-0.32, -0.20, 0.64)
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
	# The thrust used to drive the hand to the centre line at shoulder height, where the
	# arm lies along the shaft and its 1 m butt ran through the elbow and the armpit
	# (M4.2E.2): the coil now sits a little out and forward, and the extension low on the
	# right flank, so the butt passes under the arm with the spear still on its line. The
	# wrist alone still folds the shaft onto the forearm, so it is also kept off it, from
	# the coil to just before the hand-over to the recovery, which has none; the weight
	# is continuous, so the hand never jumps.
	var spread := smoothstep(0.02, 0.17, progress) * (1.0 - smoothstep(0.78, 0.87, progress))
	var angle := lerpf(COIL_SHAFT_SPREAD, THRUST_SHAFT_SPREAD, smoothstep(0.19, 0.33, progress))
	_spread_shaft(spread, angle)


## The grip sits 6 cm to the palm side of the forearm, so a shaft folded parallel to the
## arm runs inside it. The shaft is tipped up until its component off the forearm in the
## vertical is at least sin(`angle`), so the butt drops under the elbow and the armpit;
## only the missing part is added, so the thrust keeps its line where it already clears.
func _spread_shaft(weight: float, angle: float) -> void:
	if weight < 0.001:
		return
	var hand := _world(right[2])
	var fore := _world(right[1]).origin.direction_to(hand.origin)
	var shaft := (hand.basis * sword.transform.basis.y).normalized()
	var away := Vector3.UP.slide(fore)
	if away.length_squared() < 0.0001:
		return
	away = away.normalized()
	var missing := sin(angle) - shaft.dot(away)
	if missing <= 0.0:
		return
	var spread := (shaft + away * missing).normalized()
	_set_world_rotation(right[2], Basis(Quaternion.IDENTITY.slerp(Quaternion(shaft, spread), weight)) * hand.basis)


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
	# Unwrapped against last frame's roll before the clamp: wrapping first flipped a
	# clamped +110 deg to -110 deg as the wish crossed 180, and the arm spun through it.
	# The other branch is taken only when it is the one the forearm can reach.
	# Distribute axial supination/pronation across the chain. Because LUS-EQ-001's outer
	# face points out of the left palm (-Y in T-pose), carrying the caetra outboard while
	# hanging down needs ~135 deg of total supination; sharing 24% (~33 deg) as external
	# rotation on the humerus and 76% (~103 deg) on the forearm gives full headroom without
	# candy-wrapping the shoulder (unlike the old +117..+171 deg broken-hinge twist).
	# Keeping the left arm on the positive supination branch [-0.6, +2.38] keeps rest,
	# walk, run, guard and block in a single smooth ~46 deg corridor without a 243 deg flip.
	var roll_min := -0.60 if index == 0 else -1.92
	var roll_max := 2.38 if index == 0 else 1.92
	var humerus_share := 0.22 if index == 0 else 0.12
	var raw := 2.0 * atan2(axial, turn.w)
	var near := _roll[index] + wrapf(raw - _roll[index], -PI, PI)
	if (near < roll_min or near > roll_max):
		var alt := near - signf(near) * TAU
		if alt >= roll_min and alt <= roll_max:
			near = alt
	var twist := clampf(near, roll_min, roll_max)
	# The forearm twist is the largest single rotation the hand can be handed, so the
	# shield arm's is rate limited: carrying the caetra outboard asks for ~135 deg of
	# compound supination and the guard for ~70, and a state change may not dump that
	# difference into one frame. The weapon arm keeps the fast follow -- the thrust's
	# wrist ramp is timed against it, and slowing it moved the spear's shaft through the rim.
	if index == 0 and not _preserve_thrust:
		_roll[index] = move_toward(_roll[index], twist, 6.0 * delta)
	else:
		_roll[index] = lerpf(_roll[index], twist, 1.0 - exp(-17.0 * delta))
	_set_world_rotation(chain[0], Basis(upper, _roll[index] * humerus_share) * Kinematics._hinge_basis(upper, hinge) * _upper_hinge[index])
	_set_world_rotation(chain[1], Basis(fore, _roll[index]) * neutral_fore)
	neutral = (_world(chain[1]).basis.orthonormalized() * _rest_hand[index]).get_rotation_quaternion()
	_set_world_rotation(chain[2], Basis(neutral.slerp(wish, minf(1.0, limit / maxf(0.001, neutral.angle_to(wish))))))
	# The fist carrying the caetra may not flick: it is slewed from the rotation it was
	# given last frame, so no state change can put a whole wrist rotation into a single
	# frame. The weapon hand keeps its own tuning -- a thrust is driven, and slewing it
	# changed the shaft's path through the rim (3 frames of the spear thrust crossed it).
	if index != 0:
		return
	var frame := motion_root.global_basis.orthonormalized()
	var now := (frame.transposed() * _world(chain[2]).basis.orthonormalized()).get_rotation_quaternion()
	if not _hand_ready[index] or _preserve_thrust:
		_hand_rot[index] = now
		_hand_ready[index] = true
	else:
		var was: Quaternion = _hand_rot[index]
		var flick := was.angle_to(now)
		var step := HAND_TURN_RATE * delta
		if flick > step:
			now = was.slerp(now, step / flick)
			_set_world_rotation(chain[2], frame * Basis(now))
		_hand_rot[index] = now
