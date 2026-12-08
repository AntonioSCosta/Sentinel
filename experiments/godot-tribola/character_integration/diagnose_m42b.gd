extends SceneTree
## M4.2B diagnosis: measure what the source clips actually animate.

const LIB := "res://character_integration/local/humanoids/lusitan_light_v1_posture_v6.res"
const BONES := ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head",
	"LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand",
	"RightShoulder", "RightArm", "RightForeArm", "RightHand",
	"LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase",
	"RightUpLeg", "RightLeg", "RightFoot", "RightToeBase"]


func _initialize() -> void:
	var library := load(LIB) as AnimationLibrary
	if library == null:
		printerr("missing library: ", LIB)
		quit(1)
		return
	var names := library.get_animation_list()
	print("=== LIBRARY ", LIB, " (", names.size(), " clips) ===")
	for name_: StringName in names:
		var clip := library.get_animation(name_)
		print("%-22s length %.3f  tracks %d  loop %d" % [name_, clip.length, clip.get_track_count(), clip.loop_mode])
	print("")
	print("=== MOTION AMPLITUDE (max rotation arc in degrees, max position travel in mm) ===")
	for name_: StringName in names:
		_report(name_, library.get_animation(name_))
	quit()


func _report(label: StringName, clip: Animation) -> void:
	var rotation: Dictionary = {}
	var position: Dictionary = {}
	for index in clip.get_track_count():
		var bone := String(clip.track_get_path(index).get_concatenated_subnames()).trim_prefix("mixamorig_")
		var count := clip.track_get_key_count(index)
		if count < 2:
			continue
		match clip.track_get_type(index):
			Animation.TYPE_ROTATION_3D:
				var widest := 0.0
				for a in count:
					var first: Quaternion = clip.track_get_key_value(index, a)
					for b in range(a + 1, count):
						widest = maxf(widest, rad_to_deg(first.angle_to(clip.track_get_key_value(index, b))))
				rotation[bone] = widest
			Animation.TYPE_POSITION_3D:
				var travel := 0.0
				var start: Vector3 = clip.track_get_key_value(index, 0)
				for key in count:
					travel = maxf(travel, start.distance_to(clip.track_get_key_value(index, key)))
				position[bone] = travel * 1000.0
	print("-- ", label)
	for bone: String in BONES:
		var arc: float = rotation.get(bone, 0.0)
		var shift: float = position.get(bone, 0.0)
		if arc < 0.6 and shift < 0.6:
			continue
		print("   %-14s rot %6.1f deg  pos %5.1f mm" % [bone, arc, shift])
