extends RefCounted
## Sampling for the M4.1 validation scene only. Capsule overlap is a geometric proxy.

var actor: Node3D
var shield: Node3D
var sword: Node3D
var rig: Skeleton3D
var triangles := TriangleMesh.new()
var points := PackedVector3Array()
var _bones: Dictionary = {}


func _init(presenter: Node3D) -> void:
	actor = presenter
	rig = presenter.skeleton
	shield = presenter.mounted["shield"]["node"]
	sword = presenter.mounted["sword"]["node"]
	for name_: String in ["Hips", "Neck", "Head", "Spine2", "LeftArm", "LeftForeArm", "LeftHand",
			"RightArm", "RightForeArm", "RightHand", "LeftUpLeg", "LeftLeg", "LeftFoot",
			"RightUpLeg", "RightLeg", "RightFoot"]:
		_bones[name_] = rig.find_bone("mixamorig_" + name_)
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
	var world_shield := shield.global_transform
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
	for local in points:
		var point := world_shield * local
		leg_overlap = maxf(leg_overlap, _overlap(point, legs))
		if local.length() > 0.20:
			arm_overlap = maxf(arm_overlap, _overlap(point, arms))
	var sword_direction := sword.global_basis.y.normalized()
	var shield_expected := _bone("LeftHand") * shield.transform
	var sword_expected := _bone("RightHand") * sword.transform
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
	}
