extends SceneTree
## M4.2B diagnosis: the raw Lusitanian clips with the procedural layer disabled.

const Demo := preload("res://character_integration/character_demo_m42.tscn")
const Lusitanian := preload("res://character_integration/lusitanian_visual.gd")
const STEP := 1.0 / 60.0

var rows: Array[String] = []
var output := ""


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
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			output = argument.trim_prefix("--out=")
	for index in [1, 2]:
		_press(demo, KEY_1 + index)
		_raw(demo, index)
	for line: String in rows:
		print(line)
	if not output.is_empty():
		var file := FileAccess.open(output, FileAccess.WRITE)
		if file != null:
			file.store_string("\n".join(rows) + "\n")
	demo.free()
	quit()


func _raw(demo: Node, index: int) -> void:
	var visual := demo.visual as Lusitanian
	var pose := visual.stance
	var rig := visual.actor.skeleton
	pose.combat_mode = true
	visual.reset_guard()
	visual.set_state(&"guard")
	for step in 60:
		visual.step(STEP)
	# Disable the procedural layer entirely: the clips drive every bone.
	visual.pose = null
	visual.set_state(&"attack")
	var previous := pose.world("RightHand").origin
	rows.append("# raw clip profile %d  attack clip %s  strike_time %.3f" % [index, String(visual._active), visual.strike_time])
	rows.append("t,hand_speed,hips_yaw,chest_yaw,chest_pitch,hips_pos_y,hips_pos_z,foot_l,foot_r,left_hand_speed")
	for frame in 100:
		visual.step(STEP)
		var facing := visual.actor.global_basis.z
		var hand := pose.world("RightHand").origin
		var speed := hand.distance_to(previous) * 1000.0
		previous = hand
		var hips := pose.world("Hips")
		var forward := -hips.basis.z
		forward.y = 0.0
		var hips_yaw := rad_to_deg(forward.signed_angle_to(facing, Vector3.UP))
		var chest := pose.world("Spine2").basis
		var chest_forward := -chest.z
		chest_forward.y = 0.0
		var chest_yaw := rad_to_deg(chest_forward.signed_angle_to(facing, Vector3.UP))
		var neck := pose.world("Neck").origin - hips.origin
		var pitch := rad_to_deg(atan2(neck.dot(facing), neck.y))
		var hips_pose := rig.get_bone_pose_position(rig.find_bone("mixamorig_Hips"))
		rows.append("%.3f,%.2f,%.1f,%.1f,%.1f,%.4f,%.4f,%.4f,%.4f,%.2f" % [frame * STEP, speed,
			hips_yaw, chest_yaw, pitch, hips_pose.y, hips_pose.z,
			pose.world("LeftFoot").origin.y, pose.world("RightFoot").origin.y, 0.0])
	rows.append("# clip hips pose first/last: %s -> %s" % [
		str(rig.get_bone_pose_position(rig.find_bone("mixamorig_Hips"))),
		str(rig.get_bone_pose_position(rig.find_bone("mixamorig_Hips")))])
