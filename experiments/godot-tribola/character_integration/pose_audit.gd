extends RefCounted
## Sampling for the M4.1 validation scene only. Capsule overlap is a geometric proxy.

var actor: Node3D
var shield: Node3D
var sword: Node3D
var rig: Skeleton3D
var triangles := TriangleMesh.new()
var points := PackedVector3Array()
var sword_points := PackedVector3Array()
var _ground: Callable
var _bones: Dictionary = {}
var _shield_model: Node3D
var _sampled_shape_inverse: Transform3D


func _init(presenter: Node3D, ground_height := Callable()) -> void:
	actor = presenter
	_ground = ground_height
	rig = presenter.skeleton
	shield = presenter.mounted["shield"]["node"]
	sword = presenter.mounted["sword"]["node"]
	_shield_model = shield.get_child(0) as Node3D
	_sampled_shape_inverse = _shield_model.transform.affine_inverse()
	for name_: String in ["Hips", "Neck", "Head", "Spine", "Spine2", "LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand",
			"RightShoulder", "RightArm", "RightForeArm", "RightHand", "LeftUpLeg", "LeftLeg", "LeftFoot",
			"RightUpLeg", "RightLeg", "RightFoot"]:
		_bones[name_] = rig.find_bone("mixamorig_" + name_)
	_bones["face"] = rig.find_bone("headfront")
	var faces := PackedVector3Array()
	for item: MeshInstance3D in shield.find_children("*", "MeshInstance3D", true, false):
		var local := shield.global_transform.affine_inverse() * item.global_transform
		for vertex in item.mesh.get_faces():
			faces.append(local * vertex)
		for surface in item.mesh.get_surface_count():
			var data := item.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
			for index in range(0, vertices.size(), 11):
				points.append(local * vertices[index])
	triangles.create_from_faces(faces)
	for item: MeshInstance3D in sword.find_children("*", "MeshInstance3D", true, false):
		var local := sword.global_transform.affine_inverse() * item.global_transform
		for surface in item.mesh.get_surface_count():
			var vertices: PackedVector3Array = item.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for index in range(0, vertices.size(), 3):
				sword_points.append(local * vertices[index])
		var bounds := item.get_aabb()
		sword_points.append(local * (bounds.get_center() + Vector3.UP * bounds.size.y * 0.5))


func _bone(name_: String) -> Transform3D:
	return rig.global_transform * rig.get_bone_global_pose(_bones[name_])


func _ray(local_from: Vector3, local_to: Vector3) -> bool:
	var hit := triangles.intersect_ray(local_from, (local_to - local_from).normalized())
	return not hit.is_empty() and local_from.distance_to(hit["position"]) < local_from.distance_to(local_to) - 0.007


func _limbs(names: Array) -> Array:
	var result := []
	for line: Array in names:
		result.append([_bone(line[0]).origin, _bone(line[1]).origin, line[2]])
	return result


static func _overlap(point: Vector3, limbs: Array) -> float:
	var overlap := 0.0
	for limb: Array in limbs:
		var nearest := Geometry3D.get_closest_point_to_segment(point, limb[0], limb[1])
		overlap = maxf(overlap, limb[2] - point.distance_to(nearest))
	return overlap


func sample() -> Dictionary:
	var world_shield := shield.global_transform * _shield_model.transform * _sampled_shape_inverse
	var inverse := world_shield.affine_inverse()
	var forward: Vector3 = actor.global_basis.z.normalized()
	var lateral := Vector3.UP.cross(forward).normalized()
	var head := _bone("Head").origin + Vector3.UP * 0.078 + forward * 0.082
	var hips := _bone("Hips").origin
	var neck := _bone("Neck").origin
	var eye_observer := head + forward * 4.0
	var local_eye := inverse * head
	var face_hits := 0
	var vision_hits := 0
	var torso_hits := 0
	for row in 5:
		for column in 5:
			var face_point := head + Vector3.UP * lerpf(-0.09, 0.039, float(row) / 4.0) + lateral * lerpf(-0.055, 0.055, float(column) / 4.0)
			face_hits += int(_ray(inverse * eye_observer, inverse * face_point))
			var line := forward + Vector3.UP * lerpf(-0.34, 0.175, float(row) / 4.0) + lateral * lerpf(-0.47, 0.47, float(column) / 4.0)
			vision_hits += int(_ray(local_eye, inverse * (head + line * 10.0)))
			var torso_point := hips.lerp(neck, (row + 0.5) / 5.0) + lateral * lerpf(-0.13, 0.13, float(column) / 4.0) + forward * 0.10
			torso_hits += int(_ray(inverse * eye_observer, inverse * torso_point))
	var legs := _limbs([
		["LeftUpLeg", "LeftLeg", 0.087], ["LeftLeg", "LeftFoot", 0.06],
		["RightUpLeg", "RightLeg", 0.087], ["RightLeg", "RightFoot", 0.06],
	])
	var arms := _limbs([
		["LeftArm", "LeftForeArm", 0.047], ["LeftForeArm", "LeftHand", 0.039],
		["RightArm", "RightForeArm", 0.05], ["RightForeArm", "RightHand", 0.039],
	])
	var leg_overlap := 0.0
	var arm_overlap := 0.0
	var shield_ground := INF
	for local in points:
		var point := world_shield * local
		leg_overlap = maxf(leg_overlap, _overlap(point, legs))
		shield_ground = minf(shield_ground, _height(point))
		if local.length() > 0.20:
			arm_overlap = maxf(arm_overlap, _overlap(point, arms))
	var sword_overlap := 0.0
	var sword_ground := INF
	for local in sword_points:
		var point := sword.global_transform * local
		sword_ground = minf(sword_ground, _height(point))
		sword_overlap = maxf(sword_overlap, _overlap(point, legs))
		if absf(local.y) > 0.11:
			sword_overlap = maxf(sword_overlap, _overlap(point, arms))
	var sword_direction := sword.global_basis.y.normalized()
	var left_hand := _bone("LeftHand")
	var right_hand := _bone("RightHand")
	var forearm := _bone("RightForeArm")
	var shield_expected := left_hand * shield.transform
	var sword_expected := right_hand * sword.transform
	var neutral_wrist := forearm.basis.orthonormalized() * rig.get_bone_rest(_bones.RightHand).basis
	return {
		"face_visible_pct": float(25 - face_hits) * 4.0,
		"vision_open_pct": float(25 - vision_hits) * 4.0,
		"torso_cover_pct": float(torso_hits) * 4.0,
		"leg_overlap_mm": leg_overlap * 1000.0,
		"arm_overlap_mm": arm_overlap * 1000.0,
		"grip_error_mm": maxf(shield_expected.origin.distance_to(shield.global_position), sword_expected.origin.distance_to(sword.global_position)) * 1000.0,
		"grip_error_deg": rad_to_deg(maxf(
			shield_expected.basis.get_rotation_quaternion().angle_to(shield.global_basis.get_rotation_quaternion()),
			sword_expected.basis.get_rotation_quaternion().angle_to(sword.global_basis.get_rotation_quaternion()))),
		"blade_pitch_deg": rad_to_deg(asin(clampf(sword_direction.y, -1.0, 1.0))),
		"blade_direction": sword_direction,
		"shield_position": world_shield.origin,
		"sword_position": sword.global_position,
		"shield_ground_mm": shield_ground * 1000.0,
		"sword_ground_mm": sword_ground * 1000.0,
		"sword_overlap_mm": sword_overlap * 1000.0,
		"wrist_deviation_deg": rad_to_deg(neutral_wrist.get_rotation_quaternion().angle_to(right_hand.basis.get_rotation_quaternion())),
		"shoulder_elevation_deg": maxf(_clavicle_elevation("Left"), _clavicle_elevation("Right")),
	}


func _height(point: Vector3) -> float:
	var ground: float = actor.global_position.y
	if _ground.is_valid():
		ground = _ground.call(point.x, point.z)
	return point.y - ground


func _clavicle_elevation(side: String) -> float:
	var axis := _bone(side + "Shoulder").origin.direction_to(_bone(side + "Arm").origin)
	return rad_to_deg(asin(axis.y))


func sample_posture() -> Dictionary:
	var rest := rig.get_bone_global_rest(_bones.Spine2).basis
	var to_chest := (_bone("Spine2").basis.orthonormalized() * rest.inverse()).inverse()
	var forward: Vector3 = actor.global_basis.z.slide(Vector3.UP).normalized()
	var lean := (_bone("Neck").origin - _bone("Spine").origin).normalized()
	var look := _bone("Head").origin.direction_to(_bone("face").origin)
	var left := _clavicle_forward("Left", to_chest)
	var right := _clavicle_forward("Right", to_chest)
	return {
		"shoulder_forward_deg": maxf(left, right),
		"head_pitch_deg": rad_to_deg(asin(clampf(look.y, -1.0, 1.0))),
		"trunk_lean_deg": rad_to_deg(atan2(lean.dot(forward), lean.y)),
	}


func _clavicle_forward(side: String, to_chest: Basis) -> float:
	var direction := to_chest * _bone(side + "Shoulder").origin.direction_to(_bone(side + "Arm").origin)
	return rad_to_deg(atan2(direction.z, absf(direction.x)))
