extends SceneTree
## M4.2B diagnosis: trace the combined clip + procedural result frame by frame.

const Demo := preload("res://character_integration/character_demo_m42.tscn")
const Lusitanian := preload("res://character_integration/lusitanian_visual.gd")
const STEP := 1.0 / 60.0

var rows: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _press(demo: Node, key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	demo._unhandled_input(event)


func _run() -> void:
	var demo := Demo.instantiate()
	root.add_child(demo)
	demo.set_physics_process(false)
	var output := ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			output = argument.trim_prefix("--out=")
	for index in [1, 2]:
		_press(demo, KEY_1 + index)
		_trace(demo, index)
	for line: String in rows:
		print(line)
	if not output.is_empty():
		var file := FileAccess.open(output, FileAccess.WRITE)
		if file != null:
			file.store_string("\n".join(rows) + "\n")
	demo.free()
	quit()


func _trace(demo: Node, index: int) -> void:
	var visual := demo.visual as Lusitanian
	if visual == null:
		printerr("profile ", index, " did not build")
		return
	var pose := visual.stance
	var rig := visual.actor.skeleton
	pose.combat_mode = true
	visual.reset_guard()
	visual.set_state(&"guard")
	for step in 70:
		visual.step(STEP)
	rows.append("# profile %d  strike_time %.3f  clip %s" % [index, visual.strike_time, String(visual._active)])
	rows.append("t,hips_yaw,chest_yaw,chest_pitch,knee_l,knee_r,foot_gap,hip_drop,sh_up,sh_side,elbow,fore_roll,hand_delta,blade_delta,blade_vs_hand,shield_fwd,shield_up,state")
	var hand := pose.right[2]
	var previous_hand := pose.world("RightHand").basis
	var previous_blade := _blade(pose)
	visual.request_strike()
	var hand_bone := rig.find_bone("mixamorig_RightHand")
	var fore_bone := rig.find_bone("mixamorig_RightForeArm")
	for frame in 96:
		visual.step(STEP)
		var facing := visual.actor.global_basis.z
		var hips := pose.world("Hips")
		var chest := pose.world("Spine2")
		var hips_yaw := _yaw(hips.basis, facing)
		var chest_yaw := _yaw(chest.basis, facing)
		var chest_pitch := rad_to_deg(atan2((pose.world("Neck").origin - hips.origin).dot(facing), (pose.world("Neck").origin - hips.origin).y))
		var knee_l := _knee(pose.world("LeftUpLeg").origin, pose.world("LeftLeg").origin, pose.world("LeftFoot").origin)
		var knee_r := _knee(pose.world("RightUpLeg").origin, pose.world("RightLeg").origin, pose.world("RightFoot").origin)
		var feet: float = pose.world("LeftFoot").origin.distance_to(pose.world("RightFoot").origin)
		var hip_drop := hips.origin.y - minf(pose.world("LeftFoot").origin.y, pose.world("RightFoot").origin.y)
		var shoulder := pose.world("RightArm").origin
		var elbow_point := pose.world("RightForeArm").origin
		var wrist_point := pose.world("RightHand").origin
		var arm := shoulder.direction_to(elbow_point)
		var sh_up := rad_to_deg(asin(clampf(arm.y, -1.0, 1.0)))
		var sh_side := rad_to_deg(atan2(arm.dot(facing), absf(arm.dot(Vector3.UP.cross(facing).normalized()))))
		var elbow := _knee(shoulder, elbow_point, wrist_point)
		var forearm := elbow_point.direction_to(wrist_point)
		var fore_roll := _twist(pose.world("RightForeArm").basis, forearm, rig, fore_bone)
		var hand_now: Basis = pose.world("RightHand").basis
		var hand_delta := rad_to_deg(previous_hand.get_rotation_quaternion().angle_to(hand_now.get_rotation_quaternion()))
		previous_hand = hand_now
		var blade := _blade(pose)
		var blade_delta := rad_to_deg(previous_blade.angle_to(blade))
		previous_blade = blade
		var blade_vs_hand := rad_to_deg((hand_now * Vector3.UP).angle_to(blade))
		var shield := pose.shield.global_transform
		var chest_basis := chest.basis
		var shield_offset: Vector3 = chest_basis.inverse() * (shield.origin - chest.origin)
		rows.append("%.3f,%.1f,%.1f,%.1f,%.1f,%.1f,%.3f,%.3f,%.1f,%.1f,%.1f,%.1f,%.1f,%.1f,%.1f,%.3f,%.3f,%s" % [
			frame * STEP, hips_yaw, chest_yaw, chest_pitch, knee_l, knee_r, feet, hip_drop,
			sh_up, sh_side, elbow, fore_roll, hand_delta, blade_delta, blade_vs_hand,
			shield_offset.z, shield_offset.y, visual.state])


func _yaw(basis: Basis, facing: Vector3) -> float:
	var forward := -basis.z
	forward.y = 0.0
	return rad_to_deg(forward.signed_angle_to(facing, Vector3.UP))


func _knee(a: Vector3, b: Vector3, c: Vector3) -> float:
	return rad_to_deg(a.direction_to(b).angle_to(c.direction_to(b)))


func _twist(basis: Basis, axis: Vector3, rig: Skeleton3D, bone: int) -> float:
	var hand := (basis * Vector3.UP).slide(axis)
	var reference := (rig.get_bone_rest(rig.find_bone("mixamorig_RightHand")).basis * Vector3.UP).slide(axis)
	if hand.length_squared() < 0.01 or reference.length_squared() < 0.01:
		return 0.0
	return rad_to_deg(reference.signed_angle_to(hand.normalized(), axis))


func _blade(pose: RefCounted) -> Vector3:
	return (pose.sword.global_transform.basis * Vector3.UP).normalized()
