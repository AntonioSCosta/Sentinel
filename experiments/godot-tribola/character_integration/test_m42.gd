extends SceneTree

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
	print("M4.2 character integration | ", "FAIL" if failed else "PASS")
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
	_check(identical, "M4.2 Roman poses match approved M4.1F through every state")
	print("Roman M4.1F matched poses | ", identical)
	report["roman_m41f_pose_match"] = identical
	actor.free()


func _lusitanian(demo: BaseDemo, index: int) -> void:
	var visual := demo.visual as Lusitanian
	var actor := visual.actor
	var weapon := "pole" if index == 2 else "sword"
	_check(actor.mounted.size() == 2 and actor.mounted.has(weapon) and actor.mounted.has("shield"), "correct modular kit")
	_check(actor.attachment_profile == "mixamo28_lusitanian_grip" and not actor.used_fallback, "Lusitanian native grip rig")
	_check(_hands(actor, 1.0), "both hands close on mounted items")
	_press(demo, KEY_E)
	_check(_hands(actor, 0.0), "both hands open after removing equipment")
	visual.request_strike()
	_check(not visual.striking(), "unequipped state rejects a weapon strike")
	_press(demo, KEY_E)
	var pose := visual.stance
	var near_weapon := _points(pose.sword)
	var near_shield := _points(pose.shield)
	var shield_triangles := _triangles(pose.shield)
	var origin := actor.position
	var states := {}
	for row: Array in CASES:
		actor.position = origin
		actor.rotation.y = 0.0
		demo.combat_mode = row[2]
		pose.combat_mode = row[2]
		visual.reset_guard()
		for step in 32:
			visual.step(STEP)
		if row[1] == &"attack":
			visual.request_strike()
		else:
			visual.set_state(row[1])
		var observed_recovery := false
		var max_lean := 0.0
		var max_wrist := 0.0
		var max_weapon_overlap := 0.0
		var max_shield_overlap := 0.0
		var shield_crossings := 0
		var min_weapon_ground := INF
		var min_shield_ground := INF
		var foot_delta := 0.0
		var shoulder_low := INF
		var shoulder_high := -INF
		var samples := ceili((visual.strike_time + 0.4) / STEP) if row[1] == &"attack" else 100
		for frame in samples:
			if row[1] in [&"walk", &"run"]:
				var speed := BaseDemo.RUN_SPEED if row[1] == &"run" else BaseDemo.WALK_SPEED
				var x := origin.x + speed * STEP * frame
				var z: float = demo.valley.road_z(x) + 0.22
				actor.position = demo._ground(x, z)
				actor.rotation.y = atan2(0.1, demo.valley.road_z(x + 0.1) - demo.valley.road_z(x))
			visual.step(STEP)
			observed_recovery = observed_recovery or visual.state == &"recovery"
			if frame < 24 and row[1] != &"attack":
				continue
			var facing := actor.global_basis.z
			var up := pose.world("Hips").origin.direction_to(pose.world("Neck").origin)
			max_lean = maxf(max_lean, rad_to_deg(atan2(up.dot(facing), up.y)))
			var upper := pose.world("RightArm").origin.direction_to(pose.world("RightForeArm").origin)
			var pitch := rad_to_deg(atan2(upper.dot(facing), -upper.y))
			shoulder_low = minf(shoulder_low, pitch)
			shoulder_high = maxf(shoulder_high, pitch)
			for chain: PackedInt32Array in [pose.left, pose.right]:
				var rest := actor.skeleton.get_bone_rest(chain[2]).basis.get_rotation_quaternion()
				var actual := actor.skeleton.get_bone_pose_rotation(chain[2])
				max_wrist = maxf(max_wrist, rad_to_deg(rest.angle_to(actual)))
			var legs := _body_capsules(pose)
			var weapon_transform := _item_transform(actor.skeleton, pose.sword)
			var shield_transform := _item_transform(actor.skeleton, pose.shield)
			var local := shield_transform.affine_inverse() * weapon_transform
			var start := local * Vector3(0, pose._shaft_extent.x, 0)
			var end := local * Vector3(0, pose._shaft_extent.y, 0)
			var ray := shield_triangles.intersect_ray(start, start.direction_to(end))
			if not ray.is_empty() and start.distance_to(ray["position"]) < start.distance_to(end):
				shield_crossings += 1
			for point in near_weapon:
				var world := weapon_transform * point
				min_weapon_ground = minf(min_weapon_ground, world.y - demo.terrain.height_at(world.x, world.z))
				max_weapon_overlap = maxf(max_weapon_overlap, Audit._overlap(world, legs))
			for point in near_shield:
				var world := shield_transform * point
				min_shield_ground = minf(min_shield_ground, world.y - demo.terrain.height_at(world.x, world.z))
				max_shield_overlap = maxf(max_shield_overlap, Audit._overlap(world, legs))
			var feet := [pose.world("LeftFoot").origin, pose.world("RightFoot").origin]
			pose.restore_animation()
			foot_delta = maxf(foot_delta, feet[0].distance_to(pose.world("LeftFoot").origin))
			foot_delta = maxf(foot_delta, feet[1].distance_to(pose.world("RightFoot").origin))
		_check(foot_delta < 0.0001, "upper-body pose preserves feet")
		_check(min_weapon_ground > 0.01 and min_shield_ground > 0.01, "ground clearance: " + row[0])
		_check(max_weapon_overlap < 0.008 and max_shield_overlap < 0.008, "body clearance: " + row[0])
		_check(max_lean < 18.0, "controlled torso pitch: " + row[0])
		_check(max_wrist < 39.0, "forearm-relative wrist limit: " + row[0])
		if row[1] == &"run":
			_check(shoulder_high - shoulder_low > 20.0, "running gets a visible right-arm swing")
		if row[1] == &"attack":
			_check(observed_recovery and visual.state == &"guard", "strike runs through recovery and returns to guard")
		states[row[0]] = {"lean_deg": max_lean, "wrist_deg": max_wrist, "shoulder_arc_deg": shoulder_high - shoulder_low,
			"weapon_ground_mm": min_weapon_ground * 1000.0, "shield_ground_mm": min_shield_ground * 1000.0,
			"weapon_overlap_mm": max_weapon_overlap * 1000.0, "shield_overlap_mm": max_shield_overlap * 1000.0,
			"shield_crossing_samples": shield_crossings, "foot_delta_mm": foot_delta * 1000.0}
		print("%s %s | lean %.1f wrist %.1f arm arc %.1f | ground weapon/shield %.1f/%.1f mm | overlap %.1f/%.1f mm" % [
			weapon, row[0], max_lean, max_wrist, shoulder_high - shoulder_low, min_weapon_ground * 1000.0,
			min_shield_ground * 1000.0, max_weapon_overlap * 1000.0, max_shield_overlap * 1000.0])
	report[weapon] = states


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
