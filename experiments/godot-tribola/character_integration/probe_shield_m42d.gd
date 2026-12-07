extends SceneTree
## M4.2D diagnostic: what the caetra really does in world space, what carries it, and
## what the authored clip alone would have produced. Runs unchanged against the M4.2,
## M4.2B and M4.2C pose layers, so the three can be compared on the same numbers.

const Demo := preload("res://character_integration/character_demo_m42.tscn")
const STEP := 1.0 / 60.0
const STATES := [
	["guard", &"guard", true], ["block", &"block", true],
	["walk", &"walk", true], ["run", &"run", true], ["rest", &"guard", false],
]

var demo: Node
var _thin := Vector3.ZERO
var _extents := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	demo = Demo.instantiate()
	root.add_child(demo)
	demo.set_physics_process(false)
	for index in 5:
		await process_frame
	for equip in [1, 2]:
		demo.select_character(equip)
		await process_frame
		var visual = demo.visual
		if visual == null or visual.stance == null:
			printerr("no lusitanian stance for selection ", equip)
			quit(1)
			return
		var pose = visual.stance
		_geometry(pose)
		_sweep(visual, pose)
		_cross(visual, pose)
		_attack(visual, pose)
		for row: Array in STATES:
			visual.stance.combat_mode = row[2]
			if visual.has_method("reset_guard"):
				visual.reset_guard()
			visual.set_state(row[1])
			for step in 120:
				visual.step(STEP)
			_measure("%s|%s" % [equip, row[0]], visual, pose)
		_transition(visual, pose, equip)
	quit()


## The shield's own axes: the pivot the pose layer drives is not necessarily the
## mesh's face, so the thin axis of the geometry is what has to be measured.
func _geometry(pose) -> void:
	var pivot: Node3D = pose.shield
	var low := Vector3.ONE * INF
	var high := -low
	for mesh: MeshInstance3D in pivot.find_children("*", "MeshInstance3D", true, false):
		var local: Transform3D = Transform3D.IDENTITY
		var box: AABB = mesh.get_aabb()
		print("MESH ", mesh.name, " local=", local, " aabb=", box)
		for corner in 8:
			var world: Vector3 = local * box.get_endpoint(corner)
			low = low.min(world)
			high = high.max(world)
	_extents = high - low
	var axis := 0
	for index in [1, 2]:
		if _extents[index] < _extents[axis]:
			axis = index
	_thin = Vector3.ZERO
	_thin[axis] = 1.0
	# The thin axis is the thickness, so +Z or -Z. Which one is the OUTER face is
	# decided by the mesh, not by the wrist (the hand sits inside the caetra): the
	# shield volume runs z -0.012 .. +0.093, so the umbo and the painted face are on
	# +Z and the flat back plate with the grip is on -Z.
	if _thin.dot(Vector3(0.0, 0.0, 1.0)) < 0.0:
		_thin = -_thin
	var wrist: Vector3 = (pivot.transform.affine_inverse() * pose.world("LeftHand")).origin
	print("SHIELD extents=", _extents, " thin_axis=", _thin, " wrist_in_pivot=", wrist,
		" grip_offset_mm=", wrist.length() * 1000.0)
	print("SOCKET ", pivot.transform)
	var faces := 0
	for mesh: MeshInstance3D in pivot.find_children("*", "MeshInstance3D", true, false):
		faces += mesh.mesh.get_faces().size() / 3
	print("FACES ", faces)


## The strike's shield position against the blade: how many frames put the shaft
## through the rim, for a grid of grip height and rim tilt.
func _attack(visual, pose) -> void:
	var actor = visual.actor
	var shield := TriangleMesh.new()
	var faces := PackedVector3Array()
	for mesh: MeshInstance3D in pose.shield.find_children("*", "MeshInstance3D", true, false):
		var local: Transform3D = pose.shield.global_transform.affine_inverse() * mesh.global_transform
		for point in mesh.mesh.get_faces():
			faces.append(local * point)
	shield.create_from_faces(faces)
	# Settle a whole strike first: the wrist twist state matters, and the M4.2C
	# suite measures the cut after a long, armed session, not from a cold pose.
	visual.set_state(&"guard")
	for step in 90:
		visual.step(STEP)
	visual.request_strike()
	for step in 120:
		visual.step(STEP)
	var grips: Array[Vector3] = [Vector3(0.037, -0.03, 0.02), Vector3(0.037, -0.07, 0.02), Vector3(0.037, -0.11, 0.02), Vector3(0.037, -0.15, 0.02)]
	for grip: Vector3 in grips:
		for pitch: float in [0.0, 20.0, 40.0, 60.0]:
			var yaw := 60.0
			pose.attack_grip = grip
			pose.attack_face = Vector3(sin(deg_to_rad(yaw)) * cos(deg_to_rad(pitch)), sin(deg_to_rad(pitch)), cos(deg_to_rad(yaw)) * cos(deg_to_rad(pitch)))
			visual.stance.combat_mode = true
			if visual.has_method("reset_guard"):
				visual.reset_guard()
			visual.set_state(&"guard")
			for step in 80:
				visual.step(STEP)
			if not visual.has_method("request_strike"):
				continue
			visual.request_strike()
			var crossings := 0
			for frame in 80:
				visual.step(STEP)
				var item: Transform3D = pose.world("LeftHand") * pose.shield.transform
				var blade: Transform3D = pose.world("RightHand") * pose.sword.transform
				var inner := item.affine_inverse() * blade
				var a: Vector3 = inner * Vector3(0.0, pose._shaft_extent.x, 0.0)
				var b: Vector3 = inner * Vector3(0.0, pose._shaft_extent.y, 0.0)
				var hit := shield.intersect_ray(a, a.direction_to(b))
				if not hit.is_empty() and a.distance_to(hit["position"]) < a.distance_to(b):
					crossings += 1
			print("ATTACK grip_y=", grip.y, " pitch=", pitch, " crossings=", crossings)
	pose.attack_grip = Vector3(0.037, 0.078, 0.02)
	pose.attack_face = Vector3(0.70, 0.67, 0.24)


## Where, during the cut, the weapon shaft runs through the caetra.
func _cross(visual, pose) -> void:
	var actor = visual.actor
	var shield := TriangleMesh.new()
	var faces := PackedVector3Array()
	for mesh: MeshInstance3D in pose.shield.find_children("*", "MeshInstance3D", true, false):
		var local: Transform3D = pose.shield.global_transform.affine_inverse() * mesh.global_transform
		for point in mesh.mesh.get_faces():
			faces.append(local * point)
	shield.create_from_faces(faces)
	visual.stance.combat_mode = true
	if visual.has_method("reset_guard"):
		visual.reset_guard()
	visual.set_state(&"guard")
	for step in 90:
		visual.step(STEP)
	if not visual.has_method("request_strike"):
		return
	visual.request_strike()
	for frame in 90:
		visual.step(STEP)
		var item: Transform3D = pose.world("LeftHand") * pose.shield.transform
		var blade: Transform3D = pose.world("RightHand") * pose.sword.transform
		var inner := item.affine_inverse() * blade
		var a: Vector3 = inner * Vector3(0.0, pose._shaft_extent.x, 0.0)
		var b: Vector3 = inner * Vector3(0.0, pose._shaft_extent.y, 0.0)
		var hit := shield.intersect_ray(a, a.direction_to(b))
		if not hit.is_empty() and a.distance_to(hit["position"]) < a.distance_to(b):
			print("CROSS frame=", frame, " progress=", snappedf(visual.stance.strike_progress, 0.01),
				" tip_y=", snappedf(blade.origin.y + (blade.basis.y * pose._shaft_extent.y).y, 0.01),
				" shield_y=", snappedf(item.origin.y, 0.01),
				" shield_x=", snappedf(item.origin.x, 0.01), " shield_z=", snappedf(item.origin.z, 0.01))


## What the arm can actually do with the braced caetra: the height of the grip
## against the face it can deliver and whether the rim covers the head.
func _sweep(visual, pose) -> void:
	var actor = visual.actor
	var facing: Vector3 = actor.global_basis.z
	facing.y = 0.0
	facing = facing.normalized()
	var triangles := TriangleMesh.new()
	var faces := PackedVector3Array()
	for mesh: MeshInstance3D in pose.shield.find_children("*", "MeshInstance3D", true, false):
		var local: Transform3D = pose.shield.global_transform.affine_inverse() * mesh.global_transform
		for point in mesh.mesh.get_faces():
			faces.append(local * point)
	triangles.create_from_faces(faces)
	var base: Vector3 = pose.block_grip
	for height: float in [-0.04, 0.0, 0.04, 0.08, 0.12, 0.16]:
		for near: float in [0.345, 0.29]:
			pose.block_grip = Vector3(base.x, height, near)
			visual.stance.combat_mode = true
			if visual.has_method("reset_guard"):
				visual.reset_guard()
			visual.set_state(&"block")
			for step in 140:
				visual.step(STEP)
			var item: Transform3D = pose.world("LeftHand") * pose.shield.transform
			var normal: Vector3 = (item.basis.orthonormalized() * _thin).normalized()
			var local: Vector3 = actor.global_basis.inverse() * normal
			# The triangles live in the pivot's space, so the ray has to as well.
			var eye: Vector3 = item.affine_inverse() * (pose.world("Head").origin + Vector3.UP * 0.075)
			var hit := triangles.intersect_ray(eye, (item.basis.inverse() * facing).normalized())
			print("SWEEP y=", height, " z=", near, " off=", snappedf(rad_to_deg(normal.angle_to(facing)), 0.1),
				" pitch=", snappedf(rad_to_deg(asin(clampf(local.y, -1.0, 1.0))), 0.1),
				" cover=", not hit.is_empty())
	pose.block_grip = base


func _measure(label: String, visual, pose) -> void:
	var actor = visual.actor
	var facing: Vector3 = actor.global_basis.z
	facing.y = 0.0
	facing = facing.normalized()
	var item: Transform3D = pose.world("LeftHand") * pose.shield.transform
	var normal := (item.basis.orthonormalized() * _thin).normalized()
	var out := _read(actor, pose, facing, normal)
	# What the clip alone holds: the layer is released before reading.
	pose.restore_animation()
	actor.skeleton.force_update_all_bone_transforms()
	var clip_item: Transform3D = pose.world("LeftHand") * pose.shield.transform
	var clip_normal := (clip_item.basis.orthonormalized() * _thin).normalized()
	var clip := _read(actor, pose, facing, clip_normal)
	out["clip_yaw_deg"] = clip["yaw_deg"]
	out["clip_pitch_deg"] = clip["pitch_deg"]
	out["clip_offset"] = clip["offset"]
	out["guard"] = visual.stance.get("_guard")
	out["block_amount"] = visual.stance.get("_block_amount")
	print("MEASURE ", label, " ", JSON.stringify(out))


func _read(actor, pose, facing: Vector3, normal: Vector3) -> Dictionary:
	var pivot: Node3D = pose.shield
	var wrist: Vector3 = pose.world("LeftHand").origin
	var elbow: Vector3 = pose.world("LeftForeArm").origin
	var shoulder: Vector3 = pose.world("LeftArm").origin
	var chest: Vector3 = pose.world("Spine2").origin
	var center: Vector3 = (pose.world("LeftHand") * pose.shield.transform).origin
	var local: Vector3 = actor.global_basis.inverse() * normal
	var offset: Vector3 = actor.global_basis.inverse() * (center - chest)
	var upper := shoulder.direction_to(elbow)
	var fore := elbow.direction_to(wrist)
	return {
		"yaw_deg": snappedf(rad_to_deg(atan2(local.x, local.z)), 0.1),
		"pitch_deg": snappedf(rad_to_deg(asin(clampf(local.y, -1.0, 1.0))), 0.1),
		"off_front_deg": snappedf(rad_to_deg(normal.angle_to(facing)), 0.1),
		"offset": [snappedf(offset.x, 0.001), snappedf(offset.y, 0.001), snappedf(offset.z, 0.001)],
		"face_from_grip_deg": snappedf(rad_to_deg(normal.angle_to(wrist.direction_to(center))), 0.1),
		"elbow_bend_deg": snappedf(180.0 - rad_to_deg(upper.angle_to(-fore)), 0.1),
		"upper_from_down_deg": snappedf(rad_to_deg(upper.angle_to(Vector3.DOWN)), 0.1),
		"fore_from_down_deg": snappedf(rad_to_deg(fore.angle_to(Vector3.DOWN)), 0.1),
		"hand_flex_deg": snappedf(rad_to_deg(fore.angle_to(pose.world("LeftHand").basis.y)), 0.1),
		"hand_roll_deg": snappedf(rad_to_deg(pose.world("LeftHand").basis.x.angle_to(Vector3.UP)), 0.1),
		"wrist_to_center": snappedf(wrist.distance_to(center), 0.001),
		"roll_deg": [snappedf(rad_to_deg(pose.get("_roll")[0]), 0.1),
				snappedf(rad_to_deg(pose.get("_roll")[1]), 0.1)],
	}


## Rotation continuity: the shield's yaw has to travel smoothly into and out of a block.
func _transition(visual, pose, equip: int) -> void:
	var actor = visual.actor
	visual.stance.combat_mode = true
	if visual.has_method("reset_guard"):
		visual.reset_guard()
	visual.set_state(&"guard")
	for step in 90:
		visual.step(STEP)
	var jump := 0.0
	var path := []
	var facing: Vector3 = actor.global_basis.z
	var previous := Basis.IDENTITY
	for tag: String in ["enter", "hold", "leave"]:
		visual.set_state(&"block" if tag != "leave" else &"guard")
		var frames := 30 if tag == "enter" else (60 if tag == "hold" else 26)
		for step in frames:
			visual.step(STEP)
			var item: Transform3D = pose.world("LeftHand") * pose.shield.transform
			var normal: Vector3 = (item.basis.orthonormalized() * _thin).normalized()
			var local: Vector3 = actor.global_basis.inverse() * normal
			var yaw := snappedf(rad_to_deg(atan2(local.x, local.z)), 0.1)
			var pitch := snappedf(rad_to_deg(asin(clampf(local.y, -1.0, 1.0))), 0.1)
			# Whole-orientation continuity, so a wrapped yaw cannot look like a jump.
			var orientation := item.basis.orthonormalized()
			if step > 0 or tag != "enter":
				jump = maxf(jump, rad_to_deg(previous.get_rotation_quaternion()
					.angle_to(orientation.get_rotation_quaternion())))
			previous = orientation
			path.append([yaw, pitch])
	print("TRANSITION ", equip, " max_step_deg=", snappedf(jump, 0.01),
		" start=", path[0], " end=", path[-1], " max_off=", snappedf(_max_off(actor, pose, facing), 0.1))


func _max_off(actor, pose, facing: Vector3) -> float:
	var item: Transform3D = pose.world("LeftHand") * pose.shield.transform
	var normal: Vector3 = (item.basis.orthonormalized() * _thin).normalized()
	return rad_to_deg(normal.angle_to(facing))
