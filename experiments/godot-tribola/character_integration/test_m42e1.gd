extends SceneTree
## Read the mounted objects from the delivered pose, after arm blending.

const Demo := preload("res://character_integration/character_demo_m42.tscn")
const STEP := 1.0 / 60.0
const BODY := [
	["Hips", "Spine2", 0.120], ["Spine2", "Neck", 0.115], ["Head", "Head", 0.095],
	["LeftUpLeg", "LeftLeg", 0.082], ["RightUpLeg", "RightLeg", 0.082],
	["LeftLeg", "LeftFoot", 0.058], ["RightLeg", "RightFoot", 0.058],
]

var demo: Node
var failed := false
var reference := "--reference" in OS.get_cmdline_user_args()
var shield_triangles: TriangleMesh
var spear_radius := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	demo = Demo.instantiate()
	root.add_child(demo)
	demo.set_physics_process(false)
	await process_frame
	var report := {}
	for index in [1, 2]:
		demo.select_character(index)
		var visual = demo.visual
		if visual == null or visual.get("stance") == null:
			printerr("Lusitanian profile missing: ", index)
			quit(1)
			return
		visual.stance.combat_mode = false
		for slot: String in demo.soldier.mounted:
			demo.soldier.show_slot(slot, true)
		var idle := _idle(visual)
		report["spearman-idle" if index == 2 else "swordsman-idle"] = idle
		_check(idle.left_elbow_deg.min > 15.0 and idle.left_elbow_deg.max < 38.0,
			"rest: the shield elbow hangs with a small bend")
		_check(idle.left_upper_arm_out_deg.max < 25.0 and idle.shield_out_deg.max < 40.0,
			"rest: the shield stays outside and the upper arm hangs")
		_check(idle.torso_pitch_deg.span > 0.5 and idle.shield_forward_m.span > 0.004,
			"rest: the torso and hanging shield move with the breathing")
		if index == 2:
			shield_triangles = _shield_mesh(visual.stance.shield)
			spear_radius = _radius(visual.stance.sword)
			for state in [&"walk", &"run"]:
				for turns in [false, true]:
					var tag := String(state) + ("-turns" if turns else "-straight")
					var motion := _gait(visual, state, turns)
					report[tag] = motion
					_check_gait(tag, motion)
			report["spear-transitions"] = _transitions(visual)
			_check(report["spear-transitions"]["max_step_deg"] < 15.0, "spear turns continuously at gait changes")
	demo.free()
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--report="):
			var file := FileAccess.open(argument.trim_prefix("--report="), FileAccess.WRITE)
			if file == null:
				quit(1)
				return
			file.store_string(JSON.stringify(report, "\t") + "\n")
	print("M4.2E.1 spear and rest | ", "REFERENCE" if reference else ("FAIL" if failed else "PASS"))
	quit(1 if failed else 0)


func _idle(visual) -> Dictionary:
	var pose = visual.stance
	var actor: Node3D = visual.actor
	actor.position = demo._origin
	actor.rotation.y = 0.0
	visual.reset_guard()
	visual.set_state(&"guard")
	for step in 90:
		visual.step(STEP)
	var samples := {}
	for frame in 360:
		visual.step(STEP)
		var hip: Vector3 = pose.world("Hips").origin
		var feet: Vector3 = (pose.world("RightFoot").origin + pose.world("LeftFoot").origin) * 0.5
		var torso: Vector3 = pose.world("Neck").origin - hip
		var shield := _item(pose, pose.shield)
		var weapon := _item(pose, pose.sword)
		var left_arm: Vector3 = pose.world("LeftArm").origin.direction_to(pose.world("LeftForeArm").origin)
		var right_arm: Vector3 = pose.world("RightArm").origin.direction_to(pose.world("RightForeArm").origin)
		_record(samples, {
			"hip_right_m": feet.x - hip.x,
			"torso_pitch_deg": rad_to_deg(atan2(torso.z, torso.y)),
			"shoulder_height_delta_m": pose.world("LeftArm").origin.y - pose.world("RightArm").origin.y,
			"left_upper_arm_out_deg": rad_to_deg(asin(left_arm.x)),
			"right_upper_arm_out_deg": rad_to_deg(asin(-right_arm.x)),
			"left_elbow_deg": _flex(pose, "LeftArm", "LeftForeArm", "LeftHand"),
			"right_elbow_deg": _flex(pose, "RightArm", "RightForeArm", "RightHand"),
			"left_knee_deg": _flex(pose, "LeftUpLeg", "LeftLeg", "LeftFoot"),
			"right_knee_deg": _flex(pose, "RightUpLeg", "RightLeg", "RightFoot"),
			"shield_out_deg": rad_to_deg(shield.basis.z.angle_to(Vector3.RIGHT)),
			"shield_forward_m": shield.origin.z - hip.z,
			"shield_height_relative_m": shield.origin.y - hip.y,
			"weapon_side_m": hip.x - weapon.origin.x,
			"weapon_pitch_deg": rad_to_deg(asin(weapon.basis.y.normalized().y)),
		})
	return _summarize(samples)


func _flex(pose, start: String, joint: String, end: String) -> float:
	var first: Vector3 = pose.world(start).origin.direction_to(pose.world(joint).origin)
	var second: Vector3 = pose.world(joint).origin.direction_to(pose.world(end).origin)
	return rad_to_deg(first.angle_to(second))


func _gait(visual, state: StringName, turns: bool) -> Dictionary:
	var actor: Node3D = visual.actor
	actor.position = demo._origin
	actor.rotation.y = PI / 2.0
	visual.reset_guard()
	visual.set_state(state)
	for step in 90:
		visual.step(STEP)
	var cycle := int(round(actor.player.current_animation_length / STEP))
	var speed := 4.3 if state == &"run" else 1.5
	var samples := {}
	var previous := Basis.IDENTITY
	for frame in 3 * cycle:
		if turns:
			actor.rotation.y = PI / 2.0 + 0.68 * sin(TAU * frame / (1.7 * cycle))
		var next := actor.position + actor.global_basis.z * speed * STEP
		actor.position = demo._ground(next.x, next.z)
		visual.step(STEP)
		var pose = visual.stance
		var spear := _item(pose, pose.sword)
		var local := actor.global_basis.orthonormalized().transposed() * spear.basis.orthonormalized()
		var direction := local.y
		var grip: Transform3D = pose.world("RightHand").affine_inverse() * spear
		var socket: Transform3D = pose.sword.transform
		var shaft := _shaft(pose, spear)
		var shoulder: Vector3 = actor.global_basis.inverse() * pose.world("RightArm").origin.direction_to(pose.world("RightForeArm").origin)
		var hand: Vector3 = actor.global_basis.inverse() * (pose.world("RightHand").origin - pose.world("Hips").origin)
		var forearm: Vector3 = pose.world("RightForeArm").origin.direction_to(pose.world("RightHand").origin)
		var ground_gap: float = minf(shaft[0].y - demo.terrain.height_at(shaft[0].x, shaft[0].z),
			shaft[1].y - demo.terrain.height_at(shaft[1].x, shaft[1].z))
		_record(samples, {
			"yaw_deg": rad_to_deg(atan2(direction.x, direction.z)),
			"pitch_deg": rad_to_deg(asin(direction.y)),
			"local_step_deg": rad_to_deg(previous.get_rotation_quaternion().angle_to(local.get_rotation_quaternion())) if frame > 0 else 0.0,
			"grip_mm": grip.origin.distance_to(socket.origin) * 1000.0,
			"grip_deg": rad_to_deg(grip.basis.orthonormalized().get_rotation_quaternion().angle_to(socket.basis.orthonormalized().get_rotation_quaternion())),
			"right_hand_forward_m": hand.z,
			"right_hand_side_m": -hand.x,
			"shoulder_swing_deg": rad_to_deg(atan2(shoulder.z, -shoulder.y)),
			"elbow_deg": _flex(pose, "RightArm", "RightForeArm", "RightHand"),
			"wrist_deg": rad_to_deg(forearm.angle_to(pose.world("RightHand").basis.y)),
			"body_clearance_mm": _body_clearance(pose, shaft) * 1000.0,
			"caetra_crossing": float(_crosses_shield(pose, spear, shaft)),
			"ground_clearance_mm": ground_gap * 1000.0,
		})
		previous = local
	var result := _summarize(samples)
	result["frames"] = cycle * 3
	result["mesh_radius_m"] = spear_radius
	return result


func _transitions(visual) -> Dictionary:
	var pose = visual.stance
	var actor: Node3D = visual.actor
	actor.position = demo._origin
	actor.rotation.y = PI / 2.0
	visual.reset_guard()
	visual.set_state(&"guard")
	for frame in 90:
		visual.step(STEP)
	var previous := _item(pose, pose.sword).basis.orthonormalized().get_rotation_quaternion()
	var max_step := 0.0
	var where := ""
	for state in [&"walk", &"run", &"guard", &"run", &"walk", &"guard"]:
		visual.set_state(state)
		for frame in 60:
			visual.step(STEP)
			var current := _item(pose, pose.sword).basis.orthonormalized().get_rotation_quaternion()
			var step := rad_to_deg(previous.angle_to(current))
			if step > max_step:
				max_step = step
				where = "%s:%d" % [state, frame]
			previous = current
	return {"max_step_deg": max_step, "state_frame": where}


func _shaft(pose, spear: Transform3D) -> Array[Vector3]:
	return [spear * (Vector3.UP * pose._shaft_extent.x), spear * (Vector3.UP * pose._shaft_extent.y)]


func _body_clearance(pose, shaft: Array[Vector3]) -> float:
	var gap := INF
	for part in BODY:
		var a: Vector3 = pose.world(part[0]).origin
		var b: Vector3 = pose.world(part[1]).origin
		if part[0] == "Head":
			a += Vector3.UP * 0.07
			b = a + Vector3.UP * 0.001
		var closest := Geometry3D.get_closest_points_between_segments(shaft[0], shaft[1], a, b)
		gap = minf(gap, closest[0].distance_to(closest[1]) - float(part[2]) - spear_radius)
	return gap


func _crosses_shield(pose, spear: Transform3D, shaft: Array[Vector3]) -> bool:
	var shield_space := _item(pose, pose.shield).affine_inverse()
	for offset in [Vector3.ZERO, spear.basis.x, -spear.basis.x, spear.basis.z, -spear.basis.z]:
		var a: Vector3 = shield_space * (shaft[0] + offset * spear_radius)
		var b: Vector3 = shield_space * (shaft[1] + offset * spear_radius)
		var ray := shield_triangles.intersect_ray(a, a.direction_to(b))
		if not ray.is_empty() and a.distance_to(ray["position"]) <= a.distance_to(b):
			return true
	return false


func _shield_mesh(node: Node3D) -> TriangleMesh:
	var faces := PackedVector3Array()
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var transform := node.global_transform.affine_inverse() * mesh.global_transform
		for point in mesh.mesh.get_faces():
			faces.append(transform * point)
	var result := TriangleMesh.new()
	result.create_from_faces(faces)
	return result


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


func _check_gait(tag: String, motion: Dictionary) -> void:
	_check(motion.yaw_deg.min > -12.0 and motion.yaw_deg.max < 12.0, tag + ": spear stays in the forward plane")
	_check(motion.pitch_deg.span > 8.0, tag + ": spear keeps vertical swing")
	_check(motion.local_step_deg.max < 8.0, tag + ": rotations are continuous")
	_check(motion.right_hand_side_m.min > 0.16, tag + ": hand stays on the right")
	_check(motion.shoulder_swing_deg.span > 8.0 and motion.elbow_deg.span > 4.0, tag + ": upper and lower arm still move")
	_check(motion.wrist_deg.max < 60.0, tag + ": the elbow plane keeps the wrist inside its range")
	_check(motion.grip_mm.max < 0.05 and motion.grip_deg.max < 0.15, tag + ": grip remains aligned")
	_check(motion.body_clearance_mm.min > 0.0, tag + ": entire shaft clears torso, head and legs")
	_check(motion.caetra_crossing.max == 0.0, tag + ": spear clears the caetra")
	_check(motion.ground_clearance_mm.min > 0.0, tag + ": neither endpoint drags on the ground")


func _check(condition: bool, label: String) -> void:
	if not condition and not reference:
		failed = true
		printerr("FAIL | ", label)
