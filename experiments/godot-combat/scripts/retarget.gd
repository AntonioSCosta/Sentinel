class_name Retarget
extends RefCounted
## Name-based retargeting of the Quaternius UAL1/UAL2 clips onto the Universal Base Character skeleton.
## Both files use the same bone names. Godot imports the clip files as Node3D transform tracks
## (no Skeleton3D inside them), so each track is re-keyed onto "<skeleton>:<bone>" at runtime.
## Same approach as the Three.js game (src/rig.js). The GLB files are used unmodified.

const SKIP_BONES := ["root"]  # root motion is driven by the character controller, not by the clip

static func build_library(anim_scenes: Array, skeleton: Skeleton3D, root: Node) -> AnimationLibrary:
	var lib := AnimationLibrary.new()
	var skel_path: NodePath = root.get_path_to(skeleton)
	for scene in anim_scenes:
		var inst: Node = scene.instantiate()
		var ap: AnimationPlayer = inst.find_children("*", "AnimationPlayer", true, false)[0]
		for an in ap.get_animation_list():
			var src: Animation = ap.get_animation(an)
			var dst := Animation.new()
			dst.length = src.length
			dst.loop_mode = src.loop_mode
			for t in src.get_track_count():
				var ty := src.track_get_type(t)
				if ty != Animation.TYPE_POSITION_3D and ty != Animation.TYPE_ROTATION_3D and ty != Animation.TYPE_SCALE_3D:
					continue
				var p := src.track_get_path(t)
				var bone := String(p.get_name(p.get_name_count() - 1))
				if bone in SKIP_BONES or skeleton.find_bone(bone) < 0:
					continue
				var n := dst.add_track(ty)
				dst.track_set_path(n, NodePath("%s:%s" % [skel_path, bone]))
				dst.track_set_interpolation_type(n, src.track_get_interpolation_type(t))
				for k in src.track_get_key_count(t):
					dst.track_insert_key(n, src.track_get_key_time(t, k), src.track_get_key_value(t, k))
			lib.add_animation(an, dst)
		inst.free()
	return lib
