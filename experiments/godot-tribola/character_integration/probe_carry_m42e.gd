extends SceneTree
## M4.2E diagnosis: what the caetra does across a COMPLETE locomotion cycle, who is
## doing it, and what the authored clip would have done on its own.
##
## The playtest reports the shield "turns inward or rotates with the arm" during the
## relaxed march and run. The pose layer only constrains the carried caetra's face in
## guard and block; in relaxed locomotion it releases the arm to the clip and lets
## the wrist correct at most 26 deg. This probe measures whether that is true, in the
## body frame, over a whole cycle instead of one favourable frame.
##
## Everything is measured in the BODY frame (+X outboard on the shield side, +Z the
## way the warrior faces, +Y up), and relative to the pelvis, because the clips carry
## in-place root travel.

const Demo := preload("res://character_integration/character_demo_m42.tscn")
const Audit := preload("res://character_integration/pose_audit.gd")
const STEP := 1.0 / 60.0
## Pivot +Z is the outer face of the mesh (umbo side); pivot +Y is the rim top.
const FACE := Vector3.BACK
const LABELS := ["sword", "spear"]
const RUNS := [
	["idle-relaxed", &"guard", false],
	["walk-relaxed", &"walk", false],
	["run-relaxed", &"run", false],
	["walk-combat", &"walk", true],
	["run-defensive", &"run", true],
	["guard", &"guard", true],
]

var demo: Node
var report := {}
var _points := PackedVector3Array()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	demo = Demo.instantiate()
	root.add_child(demo)
	demo.set_physics_process(false)
	for index in 5:
		await process_frame
	for index in [1, 2]:
		demo.select_character(index)
		await process_frame
		var visual = demo.visual
		if visual == null or visual.stance == null:
			printerr("no Lusitanian stance for selection ", index)
			quit(1)
			return
		var pose = visual.stance
		_points = _sample(pose.shield)
		print("GEOMETRY ", LABELS[index - 1], " ", _geometry(pose.shield), " points=", _points.size())
		report[LABELS[index - 1]] = _states(visual, pose, index == 2)
	demo.free()
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--report="):
			var file := FileAccess.open(argument.trim_prefix("--report="), FileAccess.WRITE)
			if file != null:
				file.store_string(JSON.stringify(report, "\t") + "\n")
	print("M4.2E carry probe done")
	quit()


func _geometry(pivot: Node3D) -> String:
	var low := Vector3.ONE * INF
	var high := -low
	for mesh: MeshInstance3D in pivot.find_children("*", "MeshInstance3D", true, false):
		var local := pivot.global_transform.affine_inverse() * mesh.global_transform
		for point in mesh.mesh.get_faces():
			var world := local * point
			low = low.min(world)
			high = high.max(world)
	return "aabb=%s extents=%s" % [str(low.snapped(Vector3.ONE * 0.001)), str((high - low).snapped(Vector3.ONE * 0.001))]


func _states(visual, pose, spear: bool) -> Dictionary:
	var label: String = LABELS[1] if spear else LABELS[0]
	var result := {}
	for row: Array in RUNS:
		var tag: String = row[0]
		visual.stance.combat_mode = row[2]
		if visual.has_method("reset_guard"):
			visual.reset_guard()
		visual.set_state(row[1])
		for step in 100:
			visual.step(STEP)
		result[tag] = _cycle(visual, pose)
		visual.stance.combat_mode = row[2]
		if visual.has_method("reset_guard"):
			visual.reset_guard()
		visual.set_state(row[1])
		for step in 30:
			visual.step(STEP)
	result["transitions"] = _transitions(visual, pose)
	print("STATE ", label, " ", JSON.stringify(result))
	return result


## One complete clip cycle, at the clip's own tempo.
func _cycle(visual, pose) -> Dictionary:
	var player: AnimationPlayer = visual.actor.player
	var span := maxi(20, int(round(player.current_animation_length / STEP)))
	var keys := {}
	var previous := Basis.IDENTITY
	var first := true
	var clip_angles := PackedFloat32Array()
	var clip_inward := 0
	for frame in span:
		visual.step(STEP)
		var data := _read(visual, pose, false)
		data.erase("normal")
		data.erase("basis")
		for key: String in data:
			if not keys.has(key):
				keys[key] = []
			(keys[key] as Array).append(data[key])
		var basis: Basis = _item(visual.actor.skeleton, pose.shield).basis.orthonormalized()
		if not first:
			var jump := rad_to_deg(previous.get_rotation_quaternion().angle_to(basis.get_rotation_quaternion()))
			keys["step_deg"] = keys.get("step_deg", [])
			(keys["step_deg"] as Array).append(jump)
		previous = basis
		first = false
		# Compare the same phase with the procedural transforms removed.
		pose.restore_animation()
		visual.actor.skeleton.force_update_all_bone_transforms()
		var authored := _read(visual, pose, true)
		clip_angles.append(authored["off_out"])
		clip_inward += int(authored["inward"])
	var out := {"frames": span, "clip_seconds": snappedf(span * STEP, 0.01)}
	var total_authored := 0.0
	for angle in clip_angles:
		total_authored += angle
	out["clip_only"] = {"off_out_mean_deg": total_authored / span, "inward_frames": clip_inward}
	for key: String in keys:
		var values: Array = keys[key]
		if key == "inward":
			out["inward_frames"] = values.count(true)
			continue
		var low: float = values.min()
		var high: float = values.max()
		var total := 0.0
		for value in values:
			total += absf(value)
		out[key] = {"min": snappedf(low, 0.001), "max": snappedf(high, 0.001),
			"mean": snappedf(total / values.size(), 0.001),
			"span": snappedf(high - low, 0.001)}
	return out


## Walk -> run -> defensive run -> guard and back: a carried shield may not snap.
func _transitions(visual, pose) -> Dictionary:
	var path: Array = [
		[&"walk", false], [&"run", false], [&"run", true], [&"walk", true],
		[&"guard", true], [&"run", false], [&"guard", false],
	]
	visual.stance.combat_mode = false
	if visual.has_method("reset_guard"):
		visual.reset_guard()
	visual.set_state(&"walk")
	for step in 90:
		visual.step(STEP)
	var previous := _item(visual.actor.skeleton, pose.shield).basis.orthonormalized()
	var worst := 0.0
	var worst_at := ""
	for entry: Array in path:
		visual.stance.combat_mode = entry[1]
		visual.set_state(entry[0])
		for step in 24:
			visual.step(STEP)
			var basis := _item(visual.actor.skeleton, pose.shield).basis.orthonormalized()
			var jump := rad_to_deg(previous.get_rotation_quaternion().angle_to(basis.get_rotation_quaternion()))
			if jump > worst:
				worst = jump
				worst_at = "%s|%s" % [entry[0], entry[1]]
			previous = basis
	return {"max_step_deg": snappedf(worst, 0.01), "at": worst_at}


func _read(visual, pose, bare: bool) -> Dictionary:
	var actor = visual.actor
	var facing: Vector3 = actor.global_basis.z
	facing.y = 0.0
	facing = facing.normalized()
	var outward := Vector3.UP.cross(facing).normalized()
	var item := _item(actor.skeleton, pose.shield)
	var normal: Vector3 = (item.basis.orthonormalized() * FACE).normalized()
	var center: Vector3 = item.origin
	var hips: Vector3 = pose.world("Hips").origin
	var chest: Vector3 = pose.world("Spine2").origin
	var offset: Vector3 = center - hips
	var wrist: Vector3 = pose.world("LeftHand").origin
	var fore: Vector3 = pose.world("LeftForeArm").origin.direction_to(wrist)
	var data := {
		"off_front": rad_to_deg(normal.angle_to(facing)),
		"off_out": rad_to_deg(normal.angle_to(outward)),
		"inward": normal.dot(outward) < 0.0,
		"fwd": offset.dot(facing),
		"out": offset.dot(outward),
		"up": offset.y,
		"hip_gap": center.distance_to(pose.world("LeftUpLeg").origin),
		"chest_gap": center.distance_to(chest),
		"skin_gap": _skin_gap(pose, item),
		"hand_flex": rad_to_deg(fore.angle_to(pose.world("LeftHand").basis.y)),
		"elbow_bend": 180.0 - rad_to_deg(pose.world("LeftArm").origin.direction_to(pose.world("LeftForeArm").origin)
			.angle_to(-fore)),
		"roll": rad_to_deg(pose.get("_roll")[0]),
		"grip_span": wrist.distance_to(center),
	}
	if not bare:
		data["normal"] = normal
		data["basis"] = item.basis.orthonormalized()
	else:
		var local: Vector3 = actor.global_basis.inverse() * normal
		data["yaw_deg"] = rad_to_deg(atan2(local.x, local.z))
		data["pitch_deg"] = rad_to_deg(asin(clampf(local.y, -1.0, 1.0)))
		data["off_front"] = rad_to_deg(normal.angle_to(facing))
		data["off_out"] = rad_to_deg(normal.angle_to(outward))
		data["inward"] = normal.dot(outward) < 0.0
		data["fwd"] = offset.dot(facing)
		data["out"] = offset.dot(outward)
		data["up"] = offset.y
		data["hip_gap"] = center.distance_to(pose.world("LeftUpLeg").origin)
		data["chest_gap"] = center.distance_to(chest)
	return data


## How far the caetra's skin is from the left leg and the trunk: negative is an
## intersection, in millimetres. 0.0 means the shield is clear everywhere.
func _skin_gap(pose, item: Transform3D) -> float:
	var segments := [
		[pose.world("Hips").origin, pose.world("Spine2").origin, 0.115],
		[pose.world("Spine2").origin, pose.world("Neck").origin, 0.115],
		[pose.world("LeftUpLeg").origin, pose.world("LeftLeg").origin, 0.082],
		[pose.world("LeftLeg").origin, pose.world("LeftFoot").origin, 0.058],
		[pose.world("RightUpLeg").origin, pose.world("RightLeg").origin, 0.082],
	]
	var worst := 0.0
	for point in _points:
		worst = maxf(worst, Audit._overlap(item * point, segments))
	return snappedf(worst * 1000.0, 0.1)


## A subset of the actual caetra mesh, in the pivot's space.
func _sample(pivot: Node3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	for mesh: MeshInstance3D in pivot.find_children("*", "MeshInstance3D", true, false):
		var local := pivot.global_transform.affine_inverse() * mesh.global_transform
		var faces := mesh.mesh.get_faces()
		var stride := maxi(1, faces.size() / 900)
		for index in range(0, faces.size(), stride):
			points.append(local * faces[index])
	return points


func _item(rig: Skeleton3D, pivot: Node3D) -> Transform3D:
	var socket := pivot.get_parent() as BoneAttachment3D
	return rig.global_transform * rig.get_bone_global_pose(socket.bone_idx) * pivot.transform
