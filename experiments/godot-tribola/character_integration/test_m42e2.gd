extends SceneTree
## M4.2E.2: the spear shaft against the skinned body through the whole thrust, and
## the spear elbow through the runs. Measured on the deformed mesh, not on capsules:
## the capsules of test_m42e/e1 have no shoulder or armpit, which is where it cut.

const Demo := preload("res://character_integration/character_demo_m42.tscn")
const STEP := 1.0 / 60.0
## The fist and forearm hold the shaft; every other skinned vertex must stay clear.
const HOLDING := ["RightHand", "RightForeArm"]
## Lines along the shaft surface, as well as its axis, so a thin rod cannot slip
## between two vertices of a coarse triangle.
const RING := 8
## Skin vertices this close to the shaft surface are kept for the signed depth.
const NEAR := 0.12
const SAMPLES := 90
const ELBOW_STEP_MAX := 12.0
const TWIST_STEP_MAX := 12.0
const TWIST_MAX := 110.0
const HINGE_OFF_MAX := 60.0
## The wrist was 64 deg at rest before the hotfix; a neutral grip stays under 40.
const REST_WRIST_MAX := 40.0

var demo: Node
var failed := false
var reference := "--reference" in OS.get_cmdline_user_args()
var spear_radius := 0.0
var _skins: Array = []
var _anatomical := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	demo = Demo.instantiate()
	root.add_child(demo)
	demo.set_physics_process(false)
	await process_frame
	var report := {}
	demo.select_character(2)
	var visual = demo.visual
	if visual == null or visual.get("stance") == null or not visual.stance.spearman:
		printerr("Lusitanian spearman missing")
		quit(1)
		return
	for slot: String in demo.soldier.mounted:
		demo.soldier.show_slot(slot, true)
	_collect_skins(visual)
	spear_radius = _radius(visual.stance.sword)
	# --margin=<m> thickens the shaft, to read how much room a clear pass has.
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--margin="):
			spear_radius += float(argument.trim_prefix("--margin="))
	report["spear_radius_mm"] = spear_radius * 1000.0
	report["shaft_extent_m"] = [visual.stance._shaft_extent.x, visual.stance._shaft_extent.y]
	report["skinned_vertices"] = _skins.reduce(func(total, skin): return total + skin.points.size(), 0)
	for facing in ([] if "--only-gaits" in OS.get_cmdline_user_args() or "--only-rest" in OS.get_cmdline_user_args() else [0.0, PI / 2.0]):
		var tag := "attack-%d" % int(rad_to_deg(facing))
		var attack := _attack(visual, facing)
		report[tag] = attack
		_check(attack.frames > 10, "%s: the strike was sampled (%d frames)" % [tag, attack.frames])
		_check(attack.crossing_frames == 0, "%s: the shaft never enters the body (%d frames, worst %s)" % [tag, attack.crossing_frames, attack.worst_bone])
	if "--only-rest" in OS.get_cmdline_user_args() or not ("--only-attack" in OS.get_cmdline_user_args() or "--only-gaits" in OS.get_cmdline_user_args()):
		var rest := _rest_case(visual)
		report["rest"] = rest
		_check(rest.wrist_flex_deg.max < REST_WRIST_MAX, "rest: the fist holds the spear without a twisted wrist: %.0f deg" % rest.wrist_flex_deg.max)
		_check(rest.crossing_frames == 0, "rest: the spear never enters the body (%d frames, %s; sampled every 3rd)" % [rest.crossing_frames, rest.crossed_bones])
	for combat in ([] if "--only-attack" in OS.get_cmdline_user_args() or "--only-rest" in OS.get_cmdline_user_args() else [false, true]):
		for state in [&"run", &"walk"]:
			var tag := String(state) + ("-defensive" if combat else "-relaxed")
			var motion := _gait(visual, state, combat)
			report[tag] = motion
			if not motion.has("right_hinge_off_deg") or not motion.has("right_elbow_step_deg"):
				_check(false, "%s: the gait was sampled with a reference elbow" % tag)
				continue
			_check(motion.right_elbow_step_deg.max < ELBOW_STEP_MAX, "%s: spear elbow flexes without a snap: %.1f deg/frame" % [tag, motion.right_elbow_step_deg.max])
			_check(motion.right_twist_step_deg.max < TWIST_STEP_MAX, "%s: spear forearm twist is continuous: %.1f deg/frame" % [tag, motion.right_twist_step_deg.max])
			_check(absf(motion.right_twist_deg.min) < TWIST_MAX and absf(motion.right_twist_deg.max) < TWIST_MAX, "%s: spear forearm twist stays anatomical: %.0f..%.0f deg" % [tag, motion.right_twist_deg.min, motion.right_twist_deg.max])
			_check(motion.right_hinge_off_deg.max < HINGE_OFF_MAX, "%s: spear elbow bends in its own plane: %.0f deg off" % [tag, motion.right_hinge_off_deg.max])
			_check(motion.crossing_frames == 0, "%s: the shaft never enters the body (%d frames, sampled every 3rd)" % [tag, motion.crossing_frames])
	demo.free()
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--report="):
			var file := FileAccess.open(argument.trim_prefix("--report="), FileAccess.WRITE)
			if file == null:
				quit(1)
				return
			file.store_string(JSON.stringify(report, "\t") + "\n")
	print("M4.2E.2 spear thrust and elbow | ", "REFERENCE" if reference else ("FAIL" if failed else "PASS"))
	quit(1 if failed else 0)


func _attack(visual, facing: float) -> Dictionary:
	var pose = visual.stance
	var actor: Node3D = visual.actor
	actor.position = demo._origin
	actor.rotation.y = facing
	pose.combat_mode = true
	visual.reset_guard()
	visual.set_state(&"guard")
	for step in 90:
		visual.step(STEP)
	visual.request_strike()
	var samples := {}
	var crossings := 0
	var worst := INF
	var worst_bone := ""
	var worst_frame := -1
	var frame := 0
	while visual.striking() and frame < 240:
		visual.step(STEP)
		var hit := _shaft_against_body(pose)
		if hit.crossing:
			crossings += 1
		if hit.clearance < worst:
			worst = hit.clearance
			worst_bone = hit.bone
			worst_frame = frame
		var body := actor.global_transform.affine_inverse()
		var grip: Vector3 = body * _item(pose, pose.sword).origin
		var contact: Vector3 = body * hit.where
		_record(samples, {"clearance_mm": hit.clearance * 1000.0, "progress": visual.strike_progress(),
			"inside": float(hit.crossing),
			"contact_along_m": hit.along, "contact_x": contact.x, "contact_y": contact.y, "contact_z": contact.z,
			"grip_x": grip.x, "grip_y": grip.y, "grip_z": grip.z,
			"shaft_forearm_deg": rad_to_deg(_item(pose, pose.sword).basis.y.normalized().angle_to(pose.world("RightForeArm").origin.direction_to(pose.world("RightHand").origin))),
			"shaft_arm_deg": rad_to_deg((-_item(pose, pose.sword).basis.y.normalized()).angle_to(pose.world("RightHand").origin.direction_to(pose.world("RightArm").origin))),
			"elbow_deg": _flex(pose, "RightArm", "RightForeArm", "RightHand"),
			"shaft_x": (body.basis * _item(pose, pose.sword).basis.y).normalized().x,
			"shaft_y": (body.basis * _item(pose, pose.sword).basis.y).normalized().y,
			"shaft_z": (body.basis * _item(pose, pose.sword).basis.y).normalized().z,
			"roll_deg": rad_to_deg(pose._roll.y), "fore_twist_deg": _local_twist(pose, "RightForeArm"),
			"upper_twist_deg": _local_twist(pose, "RightArm")})
		frame += 1
	pose.combat_mode = false
	var result := _summarize(samples)
	result["frames"] = frame
	result["crossing_frames"] = crossings
	result["worst_bone"] = worst_bone
	result["worst_frame"] = worst_frame
	for key in ["clearance_mm", "inside", "progress", "contact_along_m", "contact_x", "contact_y", "contact_z", "grip_x", "grip_y", "grip_z", "shaft_forearm_deg", "shaft_arm_deg", "elbow_deg", "shaft_x", "shaft_y", "shaft_z", "roll_deg", "fore_twist_deg", "upper_twist_deg"]:
		result[key + "_frames"] = samples.get(key, [])
	return result


## The spearman standing relaxed: the fist, the wrist and the shaft over a few breaths.
func _rest_case(visual) -> Dictionary:
	var pose = visual.stance
	var actor: Node3D = visual.actor
	actor.position = demo._origin
	actor.rotation.y = PI / 2.0
	pose.combat_mode = false
	visual.reset_guard()
	visual.set_state(&"idle")
	for step in 240:
		visual.step(STEP)
	var samples := {}
	var crossings := 0
	var crossed_bones := {}
	for frame in 360:
		visual.step(STEP)
		var spear := _item(pose, pose.sword)
		var forearm: Vector3 = pose.world("RightForeArm").origin.direction_to(pose.world("RightHand").origin)
		var hand: Basis = pose.world("RightHand").basis.orthonormalized()
		var body := actor.global_transform.affine_inverse()
		var hips: Vector3 = body * pose.world("Hips").origin
		var grip: Vector3 = body * spear.origin - hips
		var shaft: Vector3 = (body.basis * spear.basis.y).normalized()
		_record(samples, {"wrist_flex_deg": rad_to_deg(forearm.angle_to(hand.y)),
			"fore_twist_deg": _local_twist(pose, "RightForeArm"), "hand_twist_deg": _local_twist(pose, "RightHand"),
			"elbow_deg": _flex(pose, "RightArm", "RightForeArm", "RightHand"),
			"shaft_pitch_deg": rad_to_deg(asin(shaft.y)), "shaft_yaw_deg": rad_to_deg(atan2(shaft.x, shaft.z)),
			"grip_side_m": grip.x, "grip_up_m": grip.y, "grip_forward_m": grip.z})
		if frame % 3 == 0:
			var hit := _shaft_against_body(pose)
			if hit.crossing:
				crossings += 1
				crossed_bones[hit.bone] = true
	var result := _summarize(samples)
	result["crossing_frames"] = crossings
	result["crossed_bones"] = crossed_bones.keys()
	return result


func _gait(visual, state: StringName, combat: bool) -> Dictionary:
	var pose = visual.stance
	var actor: Node3D = visual.actor
	actor.position = demo._origin
	actor.rotation.y = PI / 2.0
	pose.combat_mode = combat
	visual.reset_guard()
	visual.set_state(state)
	for step in 90:
		visual.step(STEP)
	var cycle := int(round(actor.player.current_animation_length / STEP))
	var speed := 4.3 if state == &"run" else 1.5
	var samples := {}
	var crossings := 0
	var crossed_bones := {}
	var previous := {}
	for frame in 3 * cycle:
		var next := actor.position + actor.global_basis.z * speed * STEP
		actor.position = demo._ground(next.x, next.z)
		visual.step(STEP)
		var now := {
			"right_elbow_deg": _flex(pose, "RightArm", "RightForeArm", "RightHand"),
			"right_twist_deg": _local_twist(pose, "RightForeArm"),
			"right_upper_twist_deg": _local_twist(pose, "RightArm"),
			"right_hand_twist_deg": _local_twist(pose, "RightHand"),
			"left_elbow_deg": _flex(pose, "LeftArm", "LeftForeArm", "LeftHand"),
			"left_twist_deg": _local_twist(pose, "LeftForeArm"),
		}
		var bend := _bend_local(pose, "Right")
		if _anatomical != Vector3.ZERO and bend != Vector3.ZERO and now.right_elbow_deg > 30.0:
			now["right_hinge_off_deg"] = rad_to_deg(bend.angle_to(_anatomical))
		if frame > 0:
			now["right_elbow_step_deg"] = absf(now.right_elbow_deg - previous.right_elbow_deg)
			now["right_twist_step_deg"] = absf(wrapf(now.right_twist_deg - previous.right_twist_deg, -180.0, 180.0))
		previous = now
		if frame % 3 == 0:
			var hit := _shaft_against_body(pose)
			if hit.crossing:
				crossings += 1
				crossed_bones[hit.bone] = true
		# The clip's own arm, for reference: what the layer adds is the difference.
		pose.restore_animation()
		now["clip_right_twist_deg"] = _local_twist(pose, "RightForeArm")
		now["clip_right_upper_twist_deg"] = _local_twist(pose, "RightArm")
		now["clip_right_elbow_deg"] = _flex(pose, "RightArm", "RightForeArm", "RightHand")
		now["clip_right_hand_twist_deg"] = _local_twist(pose, "RightHand")
		if _anatomical == Vector3.ZERO and now.clip_right_elbow_deg > 100.0:
			_anatomical = _bend_local(pose, "Right")
		_record(samples, now)
	pose.combat_mode = false
	var result := _summarize(samples)
	result["frames"] = 3 * cycle
	result["crossing_frames"] = crossings
	result["crossed_bones"] = crossed_bones.keys()
	return result


## The forearm's roll about its own bone axis relative to the rest pose: the turn the
## elbow skin has to absorb, since the rig has no twist bones.
func _local_twist(pose, bone: String) -> float:
	var index: int = pose.skeleton.find_bone("mixamorig_" + bone)
	var turn: Quaternion = pose.skeleton.get_bone_rest(index).basis.get_rotation_quaternion().inverse() * pose.skeleton.get_bone_pose_rotation(index)
	return rad_to_deg(wrapf(2.0 * atan2(turn.y, turn.w), -PI, PI))


## The bend axis in the humerus' own frame. The rig's rest hinge lies in the shoulder
## slope, so the anatomical reference is taken from the clip's own flexed elbow.
func _bend_local(pose, side: String) -> Vector3:
	var rig: Skeleton3D = pose.skeleton
	var upper := rig.get_bone_global_pose(rig.find_bone("mixamorig_" + side + "Arm"))
	var b := rig.get_bone_global_pose(rig.find_bone("mixamorig_" + side + "ForeArm")).origin
	var c := rig.get_bone_global_pose(rig.find_bone("mixamorig_" + side + "Hand")).origin
	var bend := (b - upper.origin).cross(c - b)
	if bend.length() < 0.004:
		return Vector3.ZERO
	return (upper.basis.orthonormalized().inverse() * bend).normalized()


func _collect_skins(visual) -> void:
	_skins.clear()
	var rig: Skeleton3D = visual.stance.skeleton
	for mesh: MeshInstance3D in visual.actor.find_children("*", "MeshInstance3D", true, false):
		if mesh.skin == null or mesh.mesh == null:
			continue
		var bind_bones := PackedInt32Array()
		var held := PackedByteArray()
		for bind in mesh.skin.get_bind_count():
			var bone := rig.find_bone(mesh.skin.get_bind_name(bind)) if mesh.skin.get_bind_name(bind) != &"" else mesh.skin.get_bind_bone(bind)
			bind_bones.append(bone)
			var name := rig.get_bone_name(bone) if bone >= 0 else ""
			held.append(int(HOLDING.any(func(part): return name.contains(part))))
		for surface in mesh.mesh.get_surface_count():
			var arrays := mesh.mesh.surface_get_arrays(surface)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones = arrays[Mesh.ARRAY_BONES]
			var weights = arrays[Mesh.ARRAY_WEIGHTS]
			if bones == null or weights == null or points.is_empty():
				continue
			var per := int(bones.size() / points.size())
			var skip := PackedByteArray()
			skip.resize(points.size())
			for v in points.size():
				var best := 0
				for k in per:
					if weights[v * per + k] > weights[v * per + best]:
						best = k
				skip[v] = held[bones[v * per + best]]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(points.size()))
			_skins.append({"mesh": mesh, "binds": bind_bones, "points": points, "bones": bones,
				"weights": weights, "per": per, "skip": skip, "indices": indices, "normals": arrays[Mesh.ARRAY_NORMAL]})


func _shaft_against_body(pose) -> Dictionary:
	var rig: Skeleton3D = pose.skeleton
	var spear := _item(pose, pose.sword)
	var axis_a: Vector3 = spear * (Vector3.UP * pose._shaft_extent.x)
	var axis_b: Vector3 = spear * (Vector3.UP * pose._shaft_extent.y)
	var faces := PackedVector3Array()
	var near_points := PackedVector3Array()
	var near_normals := PackedVector3Array()
	var clearance := INF
	var bone := ""
	var along := 0.0
	var where := Vector3.ZERO
	for skin in _skins:
		var mesh: MeshInstance3D = skin.mesh
		var palette: Array[Transform3D] = []
		for bind in skin.binds.size():
			palette.append(rig.global_transform * rig.get_bone_global_pose(skin.binds[bind]) * mesh.skin.get_bind_pose(bind))
		var points: PackedVector3Array = skin.points
		var deformed := PackedVector3Array()
		deformed.resize(points.size())
		var per: int = skin.per
		for v in points.size():
			var sum := Vector3.ZERO
			for k in per:
				var w: float = skin.weights[v * per + k]
				if w > 0.0:
					sum += (palette[skin.bones[v * per + k]] * points[v]) * w
			deformed[v] = sum
			if skin.skip[v]:
				continue
			var closest := Geometry3D.get_closest_point_to_segment(sum, axis_a, axis_b)
			var gap := closest.distance_to(sum) - spear_radius
			if gap < NEAR:
				var normal := Vector3.ZERO
				for k in per:
					normal += (palette[skin.bones[v * per + k]].basis * skin.normals[v]) * skin.weights[v * per + k]
				near_points.append(sum)
				near_normals.append(normal.normalized())
			if gap < clearance:
				clearance = gap
				along = (spear.affine_inverse() * closest).y
				where = sum
				var dominant := 0
				for k in per:
					if skin.weights[v * per + k] > skin.weights[v * per + dominant]:
						dominant = k
				var b: int = skin.binds[skin.bones[v * per + dominant]]
				bone = rig.get_bone_name(b).trim_prefix("mixamorig_")
		var indices: PackedInt32Array = skin.indices
		for t in range(0, indices.size(), 3):
			if skin.skip[indices[t]] or skin.skip[indices[t + 1]] or skin.skip[indices[t + 2]]:
				continue
			faces.append(deformed[indices[t]])
			faces.append(deformed[indices[t + 1]])
			faces.append(deformed[indices[t + 2]])
	var body := TriangleMesh.new()
	body.create_from_faces(faces)
	var side := spear.basis.x.normalized()
	var front := spear.basis.z.normalized()
	var crossing := false
	for index in RING + 1:
		var offset := Vector3.ZERO
		if index > 0:
			var angle := TAU * index / RING
			offset = (side * cos(angle) + front * sin(angle)) * spear_radius
		var hit := body.intersect_segment(axis_a + offset, axis_b + offset)
		if not hit.is_empty():
			crossing = true
			break
	# Depth: each sample on the axis against its nearest skin vertex, signed by that
	# vertex's normal. Vertex-to-axis distance alone reads ~-radius for any crossing.
	var depth := -INF
	for index in SAMPLES + 1:
		var point := axis_a.lerp(axis_b, float(index) / SAMPLES)
		var best := INF
		var signed := INF
		for n in near_points.size():
			var d := point.distance_to(near_points[n])
			if d < best:
				best = d
				signed = d if (point - near_points[n]).dot(near_normals[n]) >= 0.0 else -d
		if best < INF:
			depth = maxf(depth, spear_radius - signed)
	return {"crossing": crossing, "clearance": clearance, "bone": bone, "along": along, "where": where,
		"depth": depth if depth > -INF else -NEAR}


func _flex(pose, start: String, joint: String, end: String) -> float:
	var first: Vector3 = pose.world(start).origin.direction_to(pose.world(joint).origin)
	var second: Vector3 = pose.world(joint).origin.direction_to(pose.world(end).origin)
	return rad_to_deg(first.angle_to(second))


func _radius(node: Node3D) -> float:
	var width := 0.0
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var transform := node.global_transform.affine_inverse() * mesh.global_transform
		for vertex in mesh.mesh.get_faces():
			var point := transform * vertex
			width = maxf(width, Vector2(point.x, point.z).length())
	return width


func _item(pose, pivot: Node3D) -> Transform3D:
	var attachment := pivot.get_parent() as BoneAttachment3D
	return pose.skeleton.global_transform * pose.skeleton.get_bone_global_pose(attachment.bone_idx) * pivot.transform


func _record(samples: Dictionary, measures: Dictionary) -> void:
	for key in measures:
		if not samples.has(key):
			samples[key] = []
		samples[key].append(measures[key])


func _summarize(samples: Dictionary) -> Dictionary:
	var summary := {}
	for key in samples:
		var values: Array = samples[key]
		summary[key] = {"min": values.min(), "max": values.max(),
			"span": values.max() - values.min(), "mean": values.reduce(func(a, b): return a + b, 0.0) / values.size()}
	return summary


func _check(condition: bool, label: String) -> void:
	if not condition and not reference:
		failed = true
		printerr("FAIL | ", label)
