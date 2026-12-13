## Pose dump for the three.js-vs-Godot check (tools/lusitanian_heavy/pose_parity.mjs): skeleton-space position and
## rotation of the bones the review judges, every 0.1 s of every clip, each pose from a reset skeleton as validate.gd
## samples it.
## usage: godot --headless --path <abs>/godot -s dump_pose.gd -- --glb <abs glb> --out <abs json>
extends SceneTree

const P := "mixamorig_"
const BONES := ["Hips", "Spine2", "Neck", "Head", "RightArm", "RightForeArm", "RightHand", "LeftArm", "LeftForeArm",
	"LeftHand", "RightFoot", "LeftFoot"]


func _init() -> void:
	var args := {}
	var a := OS.get_cmdline_user_args()
	for i in range(0, a.size() - 1, 2):
		args[a[i].trim_prefix("--")] = a[i + 1]
	await process_frame  # the AnimationPlayer only applies tracks once the tree is running (as validate.gd)
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_file(args["glb"], st)  # outside assert: release builds drop the expression
	assert(err == OK, "cannot read " + args["glb"])
	var model: Node3D = doc.generate_scene(st)
	root.add_child(model)
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var player: AnimationPlayer = model.find_children("*", "AnimationPlayer", true, false)[0]
	var out := {}
	for clip in player.get_animation_list():
		var length := player.get_animation(clip).length
		var frames := []
		for k in int(floor(length * 10.0 + 1e-4)) + 1:
			var t := minf(k * 0.1, length)
			skel.reset_bone_poses()
			player.play(clip, 0.0)
			player.seek(t, true)
			player.advance(0)
			var f := {"t": t}
			for b in BONES:
				var g := skel.get_bone_global_pose(skel.find_bone(P + b))
				var q := g.basis.orthonormalized().get_rotation_quaternion()
				f[b] = [g.origin.x, g.origin.y, g.origin.z, q.x, q.y, q.z, q.w]
			frames.append(f)
		out[clip] = frames
	var a1: Array = out["LH_walk"][5]["RightFoot"] if out.has("LH_walk") else []
	var b1: Array = out["LH_walk"][0]["RightFoot"] if out.has("LH_walk") else []
	assert(a1 != b1, "poses do not change over time: the animation was not applied")
	var file := FileAccess.open(args["out"], FileAccess.WRITE)
	file.store_string(JSON.stringify(out))
	file.close()
	print("POSES %d clips -> %s" % [out.size(), args["out"]])
	quit()
