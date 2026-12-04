extends RefCounted
## Adapted from the M3.4B Character Lab equipped_pose.gd. The world-space
## two-bone solve and inverse hand socket are retained for both arms.

const SHIELD_TARGET := {
	&"guard": Vector3(0.16, -0.25, 0.34),
	&"walk": Vector3(0.17, -0.25, 0.36),
	&"run": Vector3(0.17, -0.23, 0.39),
	&"block": Vector3(0.09, -0.16, 0.43),
	&"open": Vector3(0.34, -0.26, 0.32),
}
const SHIELD_ANGLES := {
	&"guard": Vector3(-10, 7, -5),
	&"walk": Vector3(-13, 9, -5),
	&"run": Vector3(-16, 9, -4),
	&"block": Vector3(-14, 3, 0),
	&"open": Vector3(-11, 25, -12),
}
const SWORD_TARGET := {
	&"guard": Vector3(-0.31, -0.17, 0.19),
	&"walk": Vector3(-0.33, -0.24, 0.14),
	&"run": Vector3(-0.35, -0.25, 0.16),
	&"block": Vector3(-0.31, -0.23, 0.14),
}
const SPINE_SHARE := [0.40, 0.35, 0.25]
const NECK_SHARE := 0.28
const SHIELD_ELBOW := Vector3(0.61, -1.0, -0.37)
## Clearance candidates (left shift m, forward shift m, extra forward-rim tilt °).
const CLEARANCE_ADJUST := [
	Vector3(0.0, 0.04, 12.0), Vector3(0.03, 0.08, 21.0),
	Vector3(0.08, 0.09, 28.0), Vector3(0.12, 0.06, 34.0),
	Vector3(0.05, 0.12, 35.0), Vector3(0.10, 0.11, 42.0),
	Vector3(0.16, 0.10, 27.0), Vector3(0.18, 0.06, 39.0),
]

var skeleton: Skeleton3D
var shield: Node3D
var sword: Node3D
var bones: Dictionary = {}
var left := PackedInt32Array()
var right := PackedInt32Array()
var _base_rotations: Dictionary = {}
var _shield_socket: Transform3D
var _sword_socket: Transform3D
var _shield_points := PackedVector3Array()
var _shield_position: Vector3 = SHIELD_TARGET.guard
var _shield_angles: Vector3 = SHIELD_ANGLES.guard
var _guard_fit_offset := Vector3.ZERO
var _guard_fit_angles := Vector3.ZERO
var _guard_fit_eye_gap := 0.0
var _sword_position: Vector3 = SWORD_TARGET.guard
var _guard_weight := 0.0
var _sword_weight := 0.0
var _opening := 0.0
var _block := 0.0
var _extension := 0.0
var _clearance := Vector3.ZERO
var _eye_clearance := 0.128


func setup(rig: Skeleton3D, shield_pivot: Node3D, sword_pivot: Node3D) -> bool:
	skeleton = rig
	shield = shield_pivot
	sword = sword_pivot
	for name_: String in ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head",
			"LeftArm", "LeftForeArm", "LeftHand", "RightArm", "RightForeArm", "RightHand",
			"LeftUpLeg", "LeftLeg", "LeftFoot", "RightUpLeg", "RightLeg", "RightFoot"]:
		var index := skeleton.find_bone("mixamorig_" + name_)
		if index < 0:
			return false
		bones[name_] = index
	left = PackedInt32Array([bones.LeftArm, bones.LeftForeArm, bones.LeftHand])
	right = PackedInt32Array([bones.RightArm, bones.RightForeArm, bones.RightHand])
	_shield_socket = shield.transform.affine_inverse()
	_sword_socket = sword.transform.affine_inverse()
	_read_shield()
	return not _shield_points.is_empty()


func _read_shield() -> void:
	# Read an evenly spaced subset of the actual mesh for crown and knee clearance.
	for item: MeshInstance3D in shield.find_children("*", "MeshInstance3D", true, false):
		var local := shield.global_transform.affine_inverse() * item.global_transform
		for surface in item.mesh.get_surface_count():
			var vertices: PackedVector3Array = item.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			var spacing := maxi(1, floori(vertices.size() / 210.0))
			for index in range(0, vertices.size(), spacing):
				var point := local * vertices[index]
				_shield_points.append(point)
		# Include the actual crown at full height even if regular sampling skips it.
		var bounds := item.get_aabb()
		_shield_points.append(local * (bounds.get_center() + Vector3.UP * bounds.size.y * 0.5))


## Restore before the mixer advances. A held key can otherwise accumulate offsets.
func restore_animation() -> void:
	for index: int in _base_rotations:
		skeleton.set_bone_pose_rotation(index, _base_rotations[index])
	_base_rotations.clear()


func apply(delta: float, state: StringName, facing: Vector3, attack_phase: float) -> void:
	var slot := _update_targets(delta, state, attack_phase)
	if _guard_weight > 0.002:
		_level_spine(facing, _extension * _guard_weight)
	var chest := _chest(facing)
	if _sword_weight > 0.002:
		_sword_arm(chest, slot)
	if _guard_weight > 0.002:
		var pole := chest.basis * SHIELD_ELBOW
		_solve_arm(left, _combat_shield_hand(chest, pole, delta), pole, _guard_weight)
	skeleton.force_update_all_bone_transforms()


func _update_targets(delta: float, state: StringName, attack_phase: float) -> StringName:
	var attack := state == &"attack"
	var slot := &"guard" if attack else state
	var response := 1.0 - exp(-13.0 * delta)
	var phase_open := _strike_opening(attack_phase) if attack else 0.0
	_opening = lerpf(_opening, phase_open, 1.0 - exp(-22.0 * delta))
	_block = lerpf(_block, 1.0 if state == &"block" else 0.0, response)
	_guard_weight = lerpf(_guard_weight, float(shield.visible), response)
	_sword_weight = lerpf(_sword_weight, float(sword.visible), response)
	_shield_position = _shield_position.lerp(SHIELD_TARGET[slot], response)
	_shield_angles = _shield_angles.lerp(SHIELD_ANGLES[slot], response)
	_sword_position = _sword_position.lerp(SWORD_TARGET[slot], response)
	var extension := 4.0 if state == &"guard" or state == &"block" else 0.0
	_extension = lerpf(_extension, extension, response)
	_eye_clearance = lerpf(_eye_clearance, 0.088 if attack else lerpf(0.128, 0.105, _block), response)
	return slot


static func _strike_opening(phase: float) -> float:
	return smoothstep(0.08, 0.34, phase) * (1.0 - smoothstep(0.61, 0.96, phase))


func world(name_: String) -> Transform3D:
	return _world(bones[name_])


func _world(index: int) -> Transform3D:
	return skeleton.global_transform * skeleton.get_bone_global_pose(index)


func _chest(facing: Vector3) -> Transform3D:
	var side := (world("LeftArm").origin - world("RightArm").origin).normalized()
	var up := (world("Neck").origin - world("Hips").origin).normalized()
	var front := side.cross(up)
	front.y = 0.0
	facing.y = 0.0
	var forward := facing.normalized().lerp(front.normalized(), 0.20).normalized()
	return Transform3D(Basis(Vector3.UP.cross(forward), Vector3.UP, forward), world("Spine2").origin)


func _level_spine(facing: Vector3, degrees_: float) -> void:
	var axis := _chest(facing).basis.x
	var names := ["Spine", "Spine1", "Spine2"]
	for index in names.size():
		var bone: int = bones[names[index]]
		_set_world_rotation(bone, Basis(axis, deg_to_rad(-degrees_ * SPINE_SHARE[index])) * _world(bone).basis)
	for name_: String in ["Neck", "Head"]:
		var bone: int = bones[name_]
		_set_world_rotation(bone, Basis(axis, deg_to_rad(degrees_ * NECK_SHARE)) * _world(bone).basis)


func _combat_shield_hand(chest: Transform3D, pole: Vector3, delta: float) -> Transform3D:
	var angles := _shield_angles.lerp(SHIELD_ANGLES.open, _opening)
	var offset := _shield_position.lerp(SHIELD_TARGET.open, _opening) + _guard_fit_offset
	var limbs := _clearance_segments()
	var best := Vector3.ZERO
	var hand := _shield_hand(chest, offset, angles, best)
	var minimum := _clearance_overlap(hand, pole, limbs)
	if minimum > 0.005:
		for adjustment: Vector3 in CLEARANCE_ADJUST:
			var candidate := _shield_hand(chest, offset, angles, adjustment)
			var overlap := _clearance_overlap(candidate, pole, limbs)
			var score := overlap + adjustment.x * 0.035 + adjustment.z * 0.00016
			if score < minimum:
				best = adjustment
				minimum = score
	_clearance = _clearance.lerp(best, 1.0 - exp(-27.0 * delta))
	return _shield_hand(chest, offset, angles, _clearance)


func _shield_hand(chest: Transform3D, offset: Vector3, angles: Vector3, adjust: Vector3) -> Transform3D:
	var euler := angles + _guard_fit_angles - Vector3(adjust.z, 0.0, 0.0)
	var position := offset + Vector3(adjust.x, 0.0, adjust.y)
	var item := chest * Transform3D(Basis.from_euler(euler * (PI / 180.0)), position)
	var cap := -INF
	for point in _shield_points:
		cap = maxf(cap, (item.basis * point).y)
	var eyes := world("Head").origin + Vector3.UP * 0.075 + chest.basis.z * 0.08
	item.origin.y = minf(item.origin.y, eyes.y - (_eye_clearance - _guard_fit_eye_gap) - cap)
	return _shield_reach(item * _shield_socket)


func _shield_reach(target: Transform3D) -> Transform3D:
	# Keep the requested wrist height when shortening an unreachable target.
	# Clamping on the straight shoulder-to-hand ray lifts the shield into the face.
	var shoulder := _world(left[0]).origin
	var elbow := _world(left[1]).origin
	var wrist := _world(left[2]).origin
	var reach := shoulder.distance_to(elbow) + elbow.distance_to(wrist) - 0.015
	var delta := target.origin - shoulder
	var height := clampf(delta.y, -reach + 0.01, reach - 0.01)
	var flat := Vector3(delta.x, 0.0, delta.z)
	target.origin = shoulder + Vector3.UP * height + flat.limit_length(sqrt(maxf(0.0, reach * reach - height * height)))
	return target


func _clearance_segments() -> Array:
	return [
		[world("LeftUpLeg").origin, world("LeftLeg").origin, 0.089],
		[world("LeftLeg").origin, world("LeftFoot").origin, 0.066],
		[world("RightUpLeg").origin, world("RightLeg").origin, 0.089],
		[world("RightLeg").origin, world("RightFoot").origin, 0.066],
		[world("RightArm").origin, world("RightForeArm").origin, 0.049],
		[world("RightForeArm").origin, world("RightHand").origin, 0.040],
	]


func _clearance_overlap(target: Transform3D, pole: Vector3, limbs: Array) -> float:
	var guide := _arm_positions(left, target.origin, pole)
	var segments := limbs + [
		[_world(left[0]).origin, guide[0], 0.048], [guide[0], guide[1], 0.040],
	]
	var item := target * shield.transform
	var required := 0.0
	for point in _shield_points:
		var world_point := item * point
		var count := segments.size() if point.length_squared() > 0.04 else 4
		for index in count:
			var limb: Array = segments[index]
			var nearest := Geometry3D.get_closest_point_to_segment(world_point, limb[0], limb[1])
			required = maxf(required, limb[2] - world_point.distance_to(nearest))
	return required


func _sword_arm(chest: Transform3D, state: StringName) -> void:
	var lift := 0.50 if state == &"guard" else 0.27
	var blade := (chest.basis * Vector3(-0.30, lift, 1.0)).normalized()
	var face := (chest.basis * Vector3(0.84, 0.54, 0.11)).normalized()
	var normal := (face - blade * face.dot(blade)).normalized()
	var target := Transform3D(Basis(blade.cross(normal), blade, normal), chest * _sword_position)
	var pole := chest.basis * Vector3(-0.88, -1.0, -0.54)
	_solve_arm(right, target * _sword_socket, pole, _sword_weight * (1.0 - _opening))


func _set_world_rotation(index: int, rotation: Basis) -> void:
	if not _base_rotations.has(index):
		_base_rotations[index] = skeleton.get_bone_pose_rotation(index)
	var parent := skeleton.get_bone_parent(index)
	# The root bone has no parent bone: its space is the skeleton itself.
	var orientation := (skeleton.global_transform if parent < 0 else _world(parent)).basis.orthonormalized()
	skeleton.set_bone_pose_rotation(index, (orientation.inverse() * rotation.orthonormalized()).get_rotation_quaternion())
	skeleton.force_update_bone_child_transform(index)


func _arm_positions(chain: PackedInt32Array, target: Vector3, pole: Vector3) -> Array[Vector3]:
	var shoulder := _world(chain[0]).origin
	var elbow := _world(chain[1]).origin
	var wrist := _world(chain[2]).origin
	var upper_length := shoulder.distance_to(elbow)
	var fore_length := elbow.distance_to(wrist)
	var reach := target - shoulder
	var direction := reach.normalized()
	if reach.length_squared() < 0.00001:
		return [elbow, wrist]
	var distance := clampf(reach.length(), absf(upper_length - fore_length) + 0.012, upper_length + fore_length - 0.012)
	var along := (upper_length * upper_length - fore_length * fore_length + distance * distance) / (2.0 * distance)
	var bend := (pole - direction * pole.dot(direction)).normalized()
	if bend.length_squared() < 0.001:
		bend = direction.cross(Vector3.RIGHT).normalized()
	var elbow_goal := shoulder + direction * along + bend * sqrt(maxf(0.0, upper_length * upper_length - along * along))
	var wrist_goal := shoulder + direction * distance
	return [elbow_goal, wrist_goal]


func _solve_arm(chain: PackedInt32Array, target: Transform3D, pole: Vector3, weight: float) -> void:
	_aim_arm(chain, target.origin, pole)
	_set_world_rotation(chain[2], target.basis)
	_blend_arm(chain, weight)


func _aim_arm(chain: PackedInt32Array, goal: Vector3, pole: Vector3) -> void:
	var upper := chain[0]
	var fore := chain[1]
	var hand := chain[2]
	var shoulder := _world(upper).origin
	var elbow := _world(fore).origin
	var guide := _arm_positions(chain, goal, pole)
	var elbow_goal := guide[0]
	var wrist_goal := guide[1]
	_set_world_rotation(upper, Basis(Quaternion((elbow - shoulder).normalized(), (elbow_goal - shoulder).normalized())) * _world(upper).basis)
	elbow = _world(fore).origin
	var wrist := _world(hand).origin
	_set_world_rotation(fore, Basis(Quaternion((wrist - elbow).normalized(), (wrist_goal - elbow).normalized())) * _world(fore).basis)


func _blend_arm(chain: PackedInt32Array, weight: float) -> void:
	if weight < 0.999:
		for index in chain:
			var solved := skeleton.get_bone_pose_rotation(index)
			skeleton.set_bone_pose_rotation(index, (_base_rotations[index] as Quaternion).slerp(solved, weight))
		skeleton.force_update_bone_child_transform(chain[0])
