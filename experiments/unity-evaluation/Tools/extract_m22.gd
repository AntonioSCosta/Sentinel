extends SceneTree

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3:
		printerr("Expected source GLB, AnimationLibrary and destination JSON")
		quit(2)
		return

	var importer := GLTFDocument.new()
	var state := GLTFState.new()
	if importer.append_from_file(args[0], state) != OK:
		printerr("Cannot open the source GLB")
		quit(3)
		return
	var root := importer.generate_scene(state)
	var body := root.find_children("*", "Skeleton3D", true, false)
	var library := ResourceLoader.load(args[1]) as AnimationLibrary
	if body.size() != 1 or library == null:
		printerr("Expected a single skeleton and the recovered M2.2 library")
		root.free()
		quit(4)
		return

	var skeleton: Skeleton3D = body[0]
	var bones: Array = []
	for index in skeleton.get_bone_count():
		var rest := skeleton.get_bone_rest(index)
		bones.append({
			"name": _joint_name(skeleton.get_bone_name(index)),
			"position": _vector(rest.origin),
			"rotation": _rotation(rest.basis.get_rotation_quaternion()),
		})
	var clips: Array = []
	for clip_name in library.get_animation_list():
		clips.append(_capture(str(clip_name), library.get_animation(clip_name), skeleton))
	var stream := FileAccess.open(args[2], FileAccess.WRITE)
	if stream == null:
		printerr("Cannot create the extracted clip data")
		root.free()
		quit(5)
		return
	stream.store_string(JSON.stringify({"bones": bones, "clips": clips}))
	stream.close()
	root.free()
	print("Extracted %d clips and %d joints" % [clips.size(), bones.size()])
	quit()

func _capture(clip_name: String, clip: Animation, skeleton: Skeleton3D) -> Dictionary:
	var channels: Array = []
	var frame_count := ceili(clip.length * 60.0) + 1
	for track in clip.get_track_count():
		var path := clip.track_get_path(track)
		if path.get_subname_count() != 1 or not clip.track_is_enabled(track):
			continue
		var bone := str(path.get_subname(0))
		var bone_index := skeleton.find_bone(bone)
		if bone_index < 0:
			continue
		var kind := clip.track_get_type(track)
		var frames: Array = []
		for frame in frame_count:
			var t := minf(frame / 60.0, clip.length)
			match kind:
				Animation.TYPE_POSITION_3D:
					frames.append(_vector(clip.position_track_interpolate(track, t)))
				Animation.TYPE_ROTATION_3D:
					frames.append(_rotation(clip.rotation_track_interpolate(track, t)))
				Animation.TYPE_SCALE_3D:
					frames.append(_vector(clip.scale_track_interpolate(track, t)))
		if not frames.is_empty():
			channels.append({"bone": _joint_name(bone), "kind": int(kind), "frames": frames})
	return {"name": clip_name, "length": clip.length, "channels": channels}

func _joint_name(value: String) -> String:
	return value.replace(":", "_")

func _vector(v: Vector3) -> Dictionary:
	return {"x": v.x, "y": v.y, "z": v.z}

func _rotation(q: Quaternion) -> Dictionary:
	return {"x": q.x, "y": q.y, "z": q.z, "w": q.w}
