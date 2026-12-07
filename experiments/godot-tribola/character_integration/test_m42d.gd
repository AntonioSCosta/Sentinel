extends SceneTree
## M4.2D: the caetra has to face the enemy. These are the checks M4.2C never made,
## which is how a shield held on its edge passed three builds:
##
##   * the OUTER face of the mesh, in world space, against the direction of the
##     body, in guard and in the block;
##   * the block covering the head's threat line;
##   * the grip staying rigid in the fist and the hand staying inside a wrist range;
##   * the whole orientation turning without a snap between the two postures;
##   * the spear hand carried up and forward instead of retracted at the hip.
##
## The outer face is pivot +Z. That is a property of the asset, not of this test:
## the caetra volume runs z -0.012 .. +0.093 in the pivot, so the umbo and the
## painted face are on +Z and the flat back plate with the grip is on -Z.

const Demo := preload("res://character_integration/character_demo_m42.tscn")
const Audit := preload("res://character_integration/pose_audit.gd")
const STEP := 1.0 / 60.0
const FACE := Vector3.BACK
const LABELS := ["sword", "spear"]

var failed := false
var report := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	if not condition:
		failed = true
		printerr("FAIL | ", label)


func _run() -> void:
	var demo := Demo.instantiate()
	root.add_child(demo)
	demo.set_physics_process(false)
	for index in [1, 2]:
		demo.select_character(index)
		await process_frame
		if demo.visual == null or demo.visual.stance == null:
			printerr("no Lusitanian session for selection ", index)
			failed = true
			continue
		report[LABELS[index - 1]] = _postures(demo, index == 2)
	demo.free()
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--report="):
			var file := FileAccess.open(argument.trim_prefix("--report="), FileAccess.WRITE)
			if file != null:
				file.store_string(JSON.stringify(report, "\t") + "\n")
	print("M4.2D caetra and spear | ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)


func _postures(demo: Node, spear: bool) -> Dictionary:
	var label: String = LABELS[1] if spear else LABELS[0]
	var visual = demo.visual
	var pose = visual.stance
	var actor = visual.actor
	var facing: Vector3 = actor.global_basis.z
	facing.y = 0.0
	facing = facing.normalized()
	var outward: Vector3 = Vector3.UP.cross(facing).normalized()
	visual.stance.combat_mode = true
	visual.reset_guard()
	visual.set_state(&"guard")
	for step in 120:
		visual.step(STEP)
	var guard_grip := _grip(pose, actor)
	var guard := _read(pose, actor, facing, outward, spear)
	visual.set_state(&"block")
	for step in 120:
		visual.step(STEP)
	var block_grip := _grip(pose, actor)
	var block := _read(pose, actor, facing, outward, spear)
	# Rigid mount: the caetra may not slide or twist in the fist between postures.
	var slide := (block_grip.origin - guard_grip.origin).length() * 1000.0
	var twist := rad_to_deg(guard_grip.basis.get_rotation_quaternion()
		.angle_to(block_grip.basis.get_rotation_quaternion()))
	guard["grip_slide_mm"] = snappedf(slide, 0.01)
	guard["grip_twist_deg"] = snappedf(twist, 0.01)
	var continuity := _continuity(visual, pose, actor, facing)
	# Facing the threat, not lying on its back or levelled out like a tray.
	_check(guard["off_front_deg"] < 25.0, "%s guard: caetra faces the enemy: %.1f deg" % [label, guard["off_front_deg"]])
	_check(block["off_front_deg"] < 15.0, "%s block: caetra lies on the attack line: %.1f deg" % [label, block["off_front_deg"]])
	_check(absf(guard["pitch_deg"]) < 28.0, "%s guard: caetra stays upright: %.1f deg" % [label, guard["pitch_deg"]])
	_check(absf(block["pitch_deg"]) < 20.0, "%s block: caetra keeps only a functional tilt: %.1f deg" % [label, block["pitch_deg"]])
	# Guard: in front of the chest and slightly to the shield side.
	_check(guard["forward_m"] > 0.18, "%s guard: caetra is in front of the chest: %.2f m" % [label, guard["forward_m"]])
	_check(guard["outward_m"] > 0.06, "%s guard: caetra sits to the shield side: %.2f m" % [label, guard["outward_m"]])
	# The block has to put the rim between the head and the threat.
	_check(block["head_covered"], "%s block: the caetra covers the head's threat line" % label)
	# A held shield is rigid in the hand.
	_check(slide < 2.0, "%s: grip does not slide in the fist: %.2f mm" % [label, slide])
	_check(twist < 0.5, "%s: grip does not twist in the fist: %.2f deg" % [label, twist])
	_check(absf(guard["grip_span_m"] - block["grip_span_m"]) < 0.006, "%s block keeps the grip span: %.3f m vs %.3f m" % [label, block["grip_span_m"], guard["grip_span_m"]])
	_check(guard["hand_flex_deg"] < 60.0, "%s guard: wrist stays inside its range: %.1f deg" % [label, guard["hand_flex_deg"]])
	_check(block["hand_flex_deg"] < 60.0, "%s block: wrist stays inside its range: %.1f deg" % [label, block["hand_flex_deg"]])
	# A block entry is a deliberate fast move, so the limit is on a snap, not on speed:
	# one frame doing most of the turn is a snap, a smooth ramp is not. For scale, the
	# approved strike lets the hand reach 62 deg/frame and never comes close.
	_check(continuity["max_step_deg"] < 12.0, "%s caetra turns without a snap into the block: %.2f deg/frame" % [label, continuity["max_step_deg"]
	])
	# A dump is one frame carrying the whole entry. The solved entry spends 26 deg
	# over 9 frames with its fastest frame at 6.5 deg (25 %, 2.3x the mean), so the
	# bar is 40 %: two frames could not clear it, one certainly cannot.
	_check(continuity["peak_share"] <= 0.40, "%s caetra turn is spread over the entry, not dumped in one frame: %.0f%%" % [label, continuity["peak_share"] * 100.0])
	_check(continuity["worst_off_front_deg"] < 30.0, "%s caetra never swings off the threat while blocking: %.1f deg" % [label, continuity["worst_off_front_deg"]])
	if spear:
		_check(guard["spear_above_hip_m"] > 0.04, "spear guard: the hand is up off the hip: %.2f m" % guard["spear_above_hip_m"])
		_check(guard["spear_forward_m"] > 0.12, "spear guard: the hand is carried forward: %.2f m" % guard["spear_forward_m"])
		_check(guard["spear_tip_forward_m"] > 0.55, "spear guard: the point covers the ground ahead: %.2f m" % guard["spear_tip_forward_m"])
		_check(guard["spear_overlap_mm"] < 12.0, "spear guard: the shaft clears the body: %.1f mm" % guard["spear_overlap_mm"])
		_check(not guard["spear_crosses_caetra"], "spear guard: the shaft does not pass through the caetra")
	return {"guard": guard, "block": block, "continuity": continuity}


func _read(pose, actor: Node3D, facing: Vector3, outward: Vector3, spear: bool) -> Dictionary:
	var item := _item_transform(actor.skeleton, pose.shield)
	var normal: Vector3 = (item.basis.orthonormalized() * FACE).normalized()
	var wrist: Vector3 = pose.world("LeftHand").origin
	var fore: Vector3 = pose.world("LeftForeArm").origin.direction_to(wrist)
	var chest: Vector3 = pose.world("Spine2").origin
	var offset: Vector3 = item.origin - chest
	var local: Vector3 = actor.global_basis.inverse() * normal
	var data := {
		"off_front_deg": snappedf(rad_to_deg(normal.angle_to(facing)), 0.1),
		"pitch_deg": snappedf(rad_to_deg(asin(clampf(local.y, -1.0, 1.0))), 0.1),
		"yaw_deg": snappedf(rad_to_deg(atan2(local.x, local.z)), 0.1),
		"forward_m": snappedf(offset.dot(facing), 0.001),
		"outward_m": snappedf(offset.dot(outward), 0.001),
		"grip_span_m": snappedf(wrist.distance_to(item.origin), 0.001),
		"hand_flex_deg": snappedf(rad_to_deg(fore.angle_to(pose.world("LeftHand").basis.y)), 0.1),
		"head_covered": _head_covered(pose, actor, facing),
	}
	if spear:
		var shaft := _item_transform(actor.skeleton, pose.sword)
		var tip: Vector3 = shaft * Vector3(0.0, pose._shaft_extent.y, 0.0)
		var hips: Vector3 = pose.world("Hips").origin
		var hand: Vector3 = pose.world("RightHand").origin
		data["spear_tip_forward_m"] = snappedf((tip - chest).dot(facing), 0.001)
		data["spear_above_hip_m"] = snappedf(hand.y - hips.y, 0.001)
		data["spear_forward_m"] = snappedf((hand - hips).dot(facing), 0.001)
		data["spear_overlap_mm"] = snappedf(_overlap(shaft, pose) * 1000.0, 0.1)
		data["spear_crosses_caetra"] = _crosses(shaft, pose, actor)
	return data


## How far the hand bone turns away from the forearm that carries it.
func _grip(pose, actor: Node3D) -> Transform3D:
	return _hand_transform(actor.skeleton, pose.left[2]).affine_inverse() * _item_transform(actor.skeleton, pose.shield)


## A ray from the eye along the body's facing has to meet the caetra.
func _head_covered(pose, actor: Node3D, facing: Vector3) -> bool:
	# The triangles are in the pivot's space, so the eye ray is cast there too.
	var eye: Vector3 = pose.world("Head").origin + Vector3.UP * 0.075
	var item := _item_transform(actor.skeleton, pose.shield)
	var local: Vector3 = item.affine_inverse() * eye
	var hit := _triangles(pose.shield).intersect_ray(local, (item.basis.inverse() * facing).normalized())
	return not hit.is_empty()


func _crosses(shaft: Transform3D, pose, actor: Node3D) -> bool:
	var shield := _item_transform(actor.skeleton, pose.shield)
	var inner := shield.affine_inverse() * shaft
	var a: Vector3 = inner * Vector3(0.0, pose._shaft_extent.x, 0.0)
	var b: Vector3 = inner * Vector3(0.0, pose._shaft_extent.y, 0.0)
	var hit := _triangles(pose.shield).intersect_ray(a, a.direction_to(b))
	return not hit.is_empty() and a.distance_to(hit["position"]) < a.distance_to(b)


func _overlap(shaft: Transform3D, pose) -> float:
	var segments := [
		[pose.world("Hips").origin, pose.world("Spine2").origin, 0.12],
		[pose.world("Spine2").origin, pose.world("Neck").origin, 0.12],
		[pose.world("LeftUpLeg").origin, pose.world("LeftLeg").origin, 0.075],
		[pose.world("RightUpLeg").origin, pose.world("RightLeg").origin, 0.075],
		[pose.world("LeftLeg").origin, pose.world("LeftFoot").origin, 0.055],
		[pose.world("RightLeg").origin, pose.world("RightFoot").origin, 0.055],
	]
	var worst := 0.0
	for point in _points(pose.sword):
		worst = maxf(worst, Audit._overlap(shaft * point, segments))
	return worst


## Whole-orientation continuity through guard, block and back: no wrap, no snap.
func _continuity(visual, pose, actor: Node3D, facing: Vector3) -> Dictionary:
	var previous := _item_transform(actor.skeleton, pose.shield).basis.get_rotation_quaternion()
	var step_max := 0.0
	var total := 0.0
	var worst_off := 0.0
	for tag: String in ["enter", "hold", "leave"]:
		visual.set_state(&"block" if tag != "leave" else &"guard")
		var frames := 26 if tag == "enter" else (40 if tag == "hold" else 26)
		for frame in frames:
			visual.step(STEP)
			var item := _item_transform(actor.skeleton, pose.shield)
			var current := item.basis.orthonormalized().get_rotation_quaternion()
			var step := rad_to_deg(previous.angle_to(current))
			step_max = maxf(step_max, step)
			total += step
			previous = current
			var normal: Vector3 = (item.basis.orthonormalized() * FACE).normalized()
			worst_off = maxf(worst_off, rad_to_deg(normal.angle_to(facing)))
	return {"max_step_deg": snappedf(step_max, 0.01), "worst_off_front_deg": snappedf(worst_off, 0.1),
		"total_turn_deg": snappedf(total, 0.1), "peak_share": snappedf(step_max / maxf(total, 0.001), 0.01)}


func _points(pivot: Node3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	for mesh: MeshInstance3D in pivot.find_children("*", "MeshInstance3D", true, false):
		var local := pivot.global_transform.affine_inverse() * mesh.global_transform
		var faces := mesh.mesh.get_faces()
		for vertex in range(0, faces.size(), maxi(1, faces.size() / 160)):
			points.append(local * faces[vertex])
	return points


func _triangles(pivot: Node3D) -> TriangleMesh:
	var faces := PackedVector3Array()
	for mesh: MeshInstance3D in pivot.find_children("*", "MeshInstance3D", true, false):
		var local := pivot.global_transform.affine_inverse() * mesh.global_transform
		for point in mesh.mesh.get_faces():
			faces.append(local * point)
	var triangle_mesh := TriangleMesh.new()
	triangle_mesh.create_from_faces(faces)
	return triangle_mesh


func _item_transform(rig: Skeleton3D, pivot: Node3D) -> Transform3D:
	var socket := pivot.get_parent() as BoneAttachment3D
	return rig.global_transform * rig.get_bone_global_pose(socket.bone_idx) * pivot.transform


func _hand_transform(rig: Skeleton3D, bone: int) -> Transform3D:
	return rig.global_transform * rig.get_bone_global_pose(bone)
