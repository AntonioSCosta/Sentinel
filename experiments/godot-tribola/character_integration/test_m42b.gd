extends SceneTree
## M4.2B: stance, falcata rigidity, spear thrust, caetra block and the Roman guard.

const Demo := preload("res://character_integration/character_demo_m42.tscn")
const BaseDemo := preload("res://character_integration/demo.gd")
const Lusitanian := preload("res://character_integration/lusitanian_visual.gd")
const Catalog := preload("res://character_integration/catalog.gd")
const Legionary := preload("res://character_integration/legionary_visual.gd")
const Refinement := preload("res://character_integration/roman_posture_refinement.gd")
const Audit := preload("res://character_integration/pose_audit.gd")
const STEP := 1.0 / 60.0
const CASES := [
	["idle", &"guard", false], ["walk", &"walk", false], ["run", &"run", false],
	["combat_idle", &"guard", true], ["combat_walk", &"walk", true], ["combat_run", &"run", true],
	["block", &"block", true], ["attack", &"attack", true],
]

var failed := false
var report := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	if not condition:
		failed = true
		printerr("FAIL | ", label)


func _press(demo: BaseDemo, key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	demo._unhandled_input(event)


func _run() -> void:
	var demo := Demo.instantiate()
	root.add_child(demo)
	demo.set_physics_process(false)
	_roman(demo)
	_press(demo, KEY_V)
	_check(demo.close_up, "V retains inspection camera")
	_press(demo, KEY_C)
	_check(demo.tactical and not demo.close_up, "C retains tactical camera")
	_press(demo, KEY_C)
	_check(not demo.tactical, "C returns to third person")
	for index in [1, 2]:
		_press(demo, KEY_1 + index)
		_check(demo.selection == index and demo.visual is Lusitanian, "character selection %d" % index)
		if demo.visual is Lusitanian:
			_lusitanian(demo, index)
	_press(demo, KEY_1)
	_check(demo.selection == 0 and demo.visual.drawn_run.inward_gladius, "return to approved Roman")
	demo.free()
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--report="):
			var file := FileAccess.open(argument.trim_prefix("--report="), FileAccess.WRITE)
			if file != null:
				file.store_string(JSON.stringify(report, "\t") + "\n")
	print("M4.2B character integration | ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)


func _roman(demo: BaseDemo) -> void:
	var included := demo.visual
	var actor := demo._make_actor(Catalog.new(), "rom", "legionary", "legionario")
	actor.position = demo.soldier.position
	var approved := Legionary.new()
	approved.setup(actor, true, true, true, true)
	approved.posture.set_ground(demo.terrain.height_at)
	approved.refinement.sword_run_swing = true
	approved.refinement.set_shield_scale(Refinement.PREFERRED_SCALE, true)
	approved.drawn_run.inward_gladius = true
	var identical := true
	for row: Array in CASES:
		for visual: Legionary in [included, approved]:
			visual.posture.combat_mode = row[2]
			visual.set_state(row[1])
		for step in 90:
			included.step(STEP)
			approved.step(STEP)
			for joint in actor.skeleton.get_bone_count():
				identical = identical and included.actor.skeleton.get_bone_pose(joint).is_equal_approx(actor.skeleton.get_bone_pose(joint))
			for slot: String in actor.mounted:
				var current: Node3D = included.actor.mounted[slot]["node"]
				var reference: Node3D = actor.mounted[slot]["node"]
				identical = identical and _item_transform(included.actor.skeleton, current).is_equal_approx(_item_transform(actor.skeleton, reference))
	_check(identical, "M4.2B Roman poses match approved M4.1F through every state")
	report["roman_m41f_pose_match"] = identical
	actor.free()


func _lusitanian(demo: BaseDemo, index: int) -> void:
	var visual := demo.visual as Lusitanian
	var actor := visual.actor
	var weapon := "pole" if index == 2 else "sword"
	var label := "spear" if index == 2 else "sword"
	_check(actor.mounted.size() == 2 and actor.mounted.has(weapon) and actor.mounted.has("shield"), "correct modular kit")
	_check(actor.attachment_profile == "mixamo28_lusitanian_grip" and not actor.used_fallback, "Lusitanian native grip rig")
	_check(_hands(actor, 1.0), "both hands close on mounted items")
	_press(demo, KEY_E)
	_check(_hands(actor, 0.0), "both hands open after removing equipment")
	visual.request_strike()
	_check(not visual.striking(), "unequipped state rejects a weapon strike")
	_press(demo, KEY_E)
	var pose := visual.stance
	var summary := {}
	summary["stance"] = _stance(visual, pose, demo, summary)
	summary["strike"] = _strike(visual, pose, demo, label, index == 2)
	summary["block"] = _block(visual, pose, demo, label)
	summary["gait"] = _gait(visual, pose, demo, label)
	report[label] = summary


## Knees softly flexed, weight settled, feet planted, torso expressive but upright.
func _stance(visual: Lusitanian, pose: RefCounted, demo: BaseDemo, summary: Dictionary) -> Dictionary:
	visual.stance.combat_mode = true
	visual.reset_guard()
	visual.set_state(&"guard")
	for step in 100:
		visual.step(STEP)
	var feet_start: Array[Vector3] = [pose.world("LeftFoot").origin, pose.world("RightFoot").origin]
	var knees: Array[float] = []
	var pitch := 0.0
	var lean := 0.0
	for step in 90:
		visual.step(STEP)
		var left := _knee(pose.world("LeftUpLeg").origin, pose.world("LeftLeg").origin, pose.world("LeftFoot").origin)
		var right := _knee(pose.world("RightUpLeg").origin, pose.world("RightLeg").origin, pose.world("RightFoot").origin)
		knees.append(minf(left, right))
		var facing: Vector3 = visual.actor.global_basis.z
		var torso: Vector3 = pose.world("Hips").origin.direction_to(pose.world("Neck").origin)
		pitch = maxf(pitch, rad_to_deg(atan2(torso.dot(facing), torso.y)))
		lean = maxf(lean, absf(rad_to_deg(torso.signed_angle_to(Vector3.UP, facing.cross(Vector3.UP).normalized()))))
	var drift := maxf(feet_start[0].distance_to(pose.world("LeftFoot").origin), feet_start[1].distance_to(pose.world("RightFoot").origin))
	var flex: float = 180.0 - knees.min()
	_check(flex > 16.0 and flex < 46.0, "fighting stance flexes the knees: %.1f deg" % flex)
	_check(drift < 0.012, "fighting stance keeps the feet planted: %.1f mm" % (drift * 1000.0))
	_check(pitch > 1.0 and pitch < 13.0, "torso is expressive but not hunched: %.1f deg" % pitch)
	_check(lean < 6.0, "stance has no permanent side bend: %.1f deg" % lean)
	return {"knee_flex_deg": flex, "foot_drift_mm": drift * 1000.0, "torso_pitch_deg": pitch, "side_bend_deg": lean}


func _strike(visual: Lusitanian, pose: RefCounted, demo: BaseDemo, label: String, spear: bool) -> Dictionary:
	var actor := visual.actor
	actor.rotation.y = 0.0
	visual.stance.combat_mode = true
	visual.reset_guard()
	visual.set_state(&"guard")
	for step in 90:
		visual.step(STEP)
	var reach := _item_transform(actor.skeleton, pose.sword)
	var grip := _hand_transform(actor.skeleton, pose.right[2]).affine_inverse() * reach
	var chest_origin: Vector3 = pose.world("Spine2").origin
	var facing: Vector3 = actor.global_basis.z
	var start_hand: Vector3 = pose.world("RightHand").origin
	var start_tip: Vector3 = _tip(pose, reach)
	var hand_arc: Array[Vector3] = []
	var tip_arc: Array[Vector3] = []
	var twist_peak := 0.0
	var knee_low := INF
	var knee_high := -INF
	var hip_drop := 0.0
	var step_max := 0.0
	var step_start := 0.0
	var step_end := 0.0
	var rigid := 0.0
	var min_ground := INF
	var max_overlap := 0.0
	var phases := {}
	var previous: Quaternion = pose.world("RightHand").basis.get_rotation_quaternion()
	var shield_points := _points(pose.shield)
	var weapon_points := _points(pose.sword)
	var shield_triangles := _triangles(pose.shield)
	var crossings := 0
	visual.request_strike()
	var frames := ceili(visual.strike_time * 60.0) + 30
	for frame in frames:
		visual.step(STEP)
		var progress: float = clampf(visual.stance.strike_progress, 0.0, 1.0)
		var hand: Vector3 = pose.world("RightHand").origin
		var item := _item_transform(actor.skeleton, pose.sword)
		var hand_basis: Basis = pose.world("RightHand").basis
		var step := rad_to_deg(previous.angle_to(hand_basis.get_rotation_quaternion()))
		previous = hand_basis.get_rotation_quaternion()
		step_max = maxf(step_max, step)
		if visual.state == &"attack" and (progress < 0.12 or progress > 0.86):
			step_start = maxf(step_start, step)
		if visual.state in [&"recovery", &"guard"]:
			step_end = maxf(step_end, step)
		var socket_now: Transform3D = _hand_transform(actor.skeleton, pose.right[2]).affine_inverse() * item
		rigid = maxf(rigid, rad_to_deg(socket_now.basis.get_rotation_quaternion().angle_to(grip.basis.get_rotation_quaternion())))
		hand_arc.append(hand)
		tip_arc.append(_tip(pose, item))
		# Trunk twist over the pelvis: the honest measure of torso participation.
		var chest_forward: Vector3 = -(pose.world("Spine2").basis.z)
		var hips_forward: Vector3 = -(pose.world("Hips").basis.z)
		chest_forward.y = 0.0
		hips_forward.y = 0.0
		twist_peak = maxf(twist_peak, rad_to_deg(chest_forward.angle_to(hips_forward)))
		var knee := _knee(pose.world("LeftUpLeg").origin, pose.world("LeftLeg").origin, pose.world("LeftFoot").origin)
		knee_low = minf(knee_low, knee)
		knee_high = maxf(knee_high, knee)
		var feet := minf(pose.world("LeftFoot").origin.y, pose.world("RightFoot").origin.y)
		hip_drop = maxf(hip_drop, pose.world("Hips").origin.y - feet)
		phases[visual.strike_phase_name()] = true
		var inner := item.affine_inverse() * _item_transform(actor.skeleton, pose.shield)
		var a := inner * Vector3(0, pose._shaft_extent.x, 0)
		var b := inner * Vector3(0, pose._shaft_extent.y, 0)
		var ray := shield_triangles.intersect_ray(a, a.direction_to(b))
		if not ray.is_empty() and a.distance_to(ray["position"]) < a.distance_to(b):
			crossings += 1
		var legs := _body_capsules(pose)
		for point in weapon_points:
			var world: Vector3 = item * point
			min_ground = minf(min_ground, world.y - demo.terrain.height_at(world.x, world.z))
			max_overlap = maxf(max_overlap, Audit._overlap(world, legs))
		for point in shield_points:
			var world: Vector3 = _item_transform(actor.skeleton, pose.shield) * point
			min_ground = minf(min_ground, world.y - demo.terrain.height_at(world.x, world.z))
			max_overlap = maxf(max_overlap, Audit._overlap(world, legs))
	_check(visual.state == &"guard", "strike returns to guard")
	_check(phases.size() == 4, "strike reports all four presentation phases")
	_check(step_start < 20.0, "no pose snap entering the strike: %.1f deg/frame" % step_start)
	_check(step_end < 20.0, "no pose snap on recovery: %.1f deg/frame" % step_end)
	_check(step_max < 62.0, "hand rotation stays within the authored motion: %.1f deg/frame" % step_max)
	_check(rigid < 0.4, "weapon stays rigid in the hand: %.2f deg drift" % rigid)
	_check(min_ground > 0.01, "weapons clear the ground: %.1f mm" % (min_ground * 1000.0))
	_check(max_overlap < 0.012, "weapons clear the body: %.1f mm" % (max_overlap * 1000.0))
	_check(crossings == 0, "weapon never passes through the caetra")
	var tip_travel := 0.0
	for point: Vector3 in tip_arc:
		tip_travel = maxf(tip_travel, point.distance_to(start_tip))
	var forward := 0.0
	for point: Vector3 in hand_arc:
		forward = maxf(forward, (point - start_hand).dot(facing))
	var yaw_arc := twist_peak
	var knee_arc := knee_high - knee_low
	if spear:
		_check(yaw_arc > 16.0, "thrust turns the trunk: %.1f deg" % yaw_arc)
		_check(forward > 0.30, "thrust drives the hand forward: %.2f m" % forward)
		_check(tip_travel > 0.55, "spear tip travels: %.2f m" % tip_travel)
		_check(knee_arc > 5.0, "thrust transfers weight through the legs: %.1f deg" % knee_arc)
		_check(hip_drop > 0.68, "thrust stays over the planted feet")
	else:
		_check(yaw_arc > 20.0, "slash turns the trunk: %.1f deg" % yaw_arc)
		_check(knee_arc > 18.0, "slash bends the legs: %.1f deg" % knee_arc)
		_check(tip_travel > 1.0, "falcata tip travels: %.2f m" % tip_travel)
	return {"hand_step_max_deg": step_max, "entry_step_deg": step_start, "recovery_step_deg": step_end,
		"grip_drift_deg": rigid, "trunk_yaw_deg": yaw_arc, "knee_arc_deg": knee_arc,
		"hand_forward_m": forward, "tip_travel_m": tip_travel, "ground_mm": min_ground * 1000.0,
		"overlap_mm": max_overlap * 1000.0, "shield_crossings": crossings}


func _block(visual: Lusitanian, pose: RefCounted, demo: BaseDemo, label: String) -> Dictionary:
	var actor := visual.actor
	visual.reset_guard()
	visual.set_state(&"guard")
	for step in 90:
		visual.step(STEP)
	var facing: Vector3 = actor.global_basis.z
	var chest: Vector3 = pose.world("Spine2").origin
	var guard_shield := _item_transform(actor.skeleton, pose.shield).origin - chest
	var guard_yaw := rad_to_deg((-(pose.world("Spine2").basis.z)).signed_angle_to(facing, Vector3.UP))
	var guard_shoulder: Vector3 = pose.world("LeftArm").origin.direction_to(pose.world("LeftForeArm").origin)
	visual.set_state(&"block")
	var forward := -INF
	var yaw := 0.0
	var shoulder := 0.0
	var min_ground := INF
	var max_overlap := 0.0
	var shield_points := _points(pose.shield)
	for step in 90:
		visual.step(STEP)
		var offset: Vector3 = _item_transform(actor.skeleton, pose.shield).origin - pose.world("Spine2").origin
		forward = maxf(forward, offset.dot(facing))
		var chest_yaw := rad_to_deg((-(pose.world("Spine2").basis.z)).signed_angle_to(facing, Vector3.UP))
		yaw = maxf(yaw, absf(wrapf(chest_yaw - guard_yaw, -180.0, 180.0)))
		var arm: Vector3 = pose.world("LeftArm").origin.direction_to(pose.world("LeftForeArm").origin)
		shoulder = maxf(shoulder, rad_to_deg(arm.angle_to(guard_shoulder)))
		var legs := _body_capsules(pose)
		for point in shield_points:
			var world: Vector3 = _item_transform(actor.skeleton, pose.shield) * point
			min_ground = minf(min_ground, world.y - demo.terrain.height_at(world.x, world.z))
			max_overlap = maxf(max_overlap, Audit._overlap(world, legs))
	_check(forward - guard_shield.dot(facing) > 0.14, "block drives the caetra forward: %.2f m" % (forward - guard_shield.dot(facing)))
	_check(yaw > 6.0, "block turns the trunk behind the shield: %.1f deg" % yaw)
	_check(shoulder > 8.0, "block uses the shield arm: %.1f deg" % shoulder)
	_check(min_ground > 0.01, "blocked caetra clears the ground")
	_check(max_overlap < 0.012, "blocked caetra clears the body")
	return {"shield_forward_m": forward - guard_shield.dot(facing), "trunk_turn_deg": yaw, "shield_arm_deg": shoulder, "ground_mm": min_ground * 1000.0, "overlap_mm": max_overlap * 1000.0}


## The approved march must not be touched: feet stay exactly where the clip puts them.
func _gait(visual: Lusitanian, pose: RefCounted, demo: BaseDemo, label: String) -> Dictionary:
	var drift := 0.0
	for row: Array in [["walk", &"walk", false], ["run", &"run", true]]:
		visual.stance.combat_mode = row[2]
		visual.reset_guard()
		visual.set_state(row[1])
		for step in 70:
			visual.step(STEP)
		for step in 40:
			visual.step(STEP)
			var feet: Array[Vector3] = [pose.world("LeftFoot").origin, pose.world("RightFoot").origin]
			pose.restore_animation()
			drift = maxf(drift, feet[0].distance_to(pose.world("LeftFoot").origin))
			drift = maxf(drift, feet[1].distance_to(pose.world("RightFoot").origin))
	_check(drift < 0.0005, "gait keeps the clip footfall: %.3f mm" % (drift * 1000.0))
	return {"foot_override_mm": drift * 1000.0}


func _hands(actor: Node3D, expected: float) -> bool:
	for mesh: MeshInstance3D in actor.body.find_children("*", "MeshInstance3D", true, false):
		var left_index := mesh.find_blend_shape_by_name(&"Grip_Left")
		var right_index := mesh.find_blend_shape_by_name(&"Grip_Right")
		if left_index >= 0 and right_index >= 0:
			return is_equal_approx(mesh.get_blend_shape_value(left_index), expected) and is_equal_approx(mesh.get_blend_shape_value(right_index), expected)
	return false


func _body_capsules(pose: RefCounted) -> Array:
	return [[pose.world("Hips").origin, pose.world("Spine2").origin, 0.12],
		[pose.world("Spine2").origin, pose.world("Neck").origin, 0.12],
		[pose.world("LeftUpLeg").origin, pose.world("LeftLeg").origin, 0.075],
		[pose.world("RightUpLeg").origin, pose.world("RightLeg").origin, 0.075],
		[pose.world("LeftLeg").origin, pose.world("LeftFoot").origin, 0.055],
		[pose.world("RightLeg").origin, pose.world("RightFoot").origin, 0.055]]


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


func _tip(pose: RefCounted, item: Transform3D) -> Vector3:
	return item * Vector3(0.0, pose._shaft_extent.y, 0.0)


func _knee(a: Vector3, b: Vector3, c: Vector3) -> float:
	return rad_to_deg(a.direction_to(b).angle_to(c.direction_to(b)))
