extends SceneTree
## Posture metrics per clip (30 Hz) for the Lusitanian Heavy: trunk pitch and lean, trunk twist (chest vs pelvis),
## hips drop, head pitch and yaw (Head -> HeadFront), knee flex, clavicle elevation. Character faces +Z.
## Used to name the exaggerated attack and to compare V1 with V1.1 (numbers in the V1.1 report).
##
## usage: godot --headless --path <this folder> -s measure.gd -- --glb <character.glb> [--extra a.glb,b.glb]
##        [--clips A,B,...] [--out metrics.json]

const P := "mixamorig_"
const HZ := 30.0

var skel: Skeleton3D
var player: AnimationPlayer


func _init() -> void:
	var args := {}
	var a := OS.get_cmdline_user_args()
	for i in range(0, a.size() - 1, 2):
		args[a[i].trim_prefix("--")] = a[i + 1]
	await process_frame
	var model := _scene(args["glb"])
	root.add_child(model)
	skel = model.find_children("*", "Skeleton3D", true, false)[0]
	player = model.find_children("*", "AnimationPlayer", true, false)[0]
	# clips baked onto the same rig in another GLB (convert_rig.py): added as library "x"
	var lib := AnimationLibrary.new()
	for path: String in String(args.get("extra", "")).split(",", false):
		var other := _scene(path)
		var op: AnimationPlayer = other.find_children("*", "AnimationPlayer", true, false)[0]
		for n in op.get_animation_list():
			lib.add_animation(n, op.get_animation(n))
	player.add_animation_library(&"x", lib)
	var clips: Array = String(args.get("clips", "")).split(",", false) if args.has("clips") else Array(player.get_animation_list())
	var out := {"rest": _frame()}
	skel.reset_bone_poses()
	out["rest"] = _frame()
	for clip: String in clips:
		out[clip] = measure(clip)
		print(clip, " ", JSON.stringify(out[clip]))
	if args.has("out"):
		FileAccess.open(args["out"], FileAccess.WRITE).store_string(JSON.stringify(out, "  "))
	quit()


func _scene(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	assert(doc.append_from_file(path, st) == OK, "cannot read " + path)
	return doc.generate_scene(st)


func _o(bone: String) -> Vector3:
	return skel.get_bone_global_pose(skel.find_bone(P + bone)).origin


func _deg(x: float) -> float:
	return snappedf(rad_to_deg(x), 0.1)


## One pose: angles in degrees, heights in metres.
func _frame() -> Dictionary:
	var trunk := _o("Neck") - _o("Hips")
	var pelvis := _o("RightUpLeg") - _o("LeftUpLeg")
	var chest := _o("RightArm") - _o("LeftArm")
	var face := _o("HeadFront") - _o("Head")
	var knee := func(s: String) -> float:
		return 180.0 - rad_to_deg((_o(s + "UpLeg") - _o(s + "Leg")).angle_to(_o(s + "Foot") - _o(s + "Leg")))
	var clav := func(s: String) -> float:
		var d := _o(s + "Arm") - _o(s + "Shoulder")
		return rad_to_deg(atan2(d.y, Vector2(d.x, d.z).length()))
	return {
		"trunk_pitch": _deg(atan2(trunk.z, trunk.y)),  # + forward
		"trunk_lean": _deg(atan2(trunk.x, trunk.y)),
		"twist": _deg(wrapf(atan2(-chest.z, chest.x) - atan2(-pelvis.z, pelvis.x), -PI, PI)),  # chest vs pelvis yaw
		"chest_yaw": _deg(atan2(-chest.z, chest.x)),
		"head_pitch": _deg(atan2(-face.y, Vector2(face.x, face.z).length())),  # + looking down
		"head_yaw": _deg(atan2(face.x, face.z)),
		"hips_y": snappedf(_o("Hips").y, 0.001),
		"head_y": snappedf(_o("Head").y, 0.001),
		"knee_l": snappedf(knee.call("Left"), 0.1), "knee_r": snappedf(knee.call("Right"), 0.1),
		"clav_l": snappedf(clav.call("Left"), 0.1), "clav_r": snappedf(clav.call("Right"), 0.1),
	}


## Range of every metric over the clip, and the hips drop below the rest pose.
func measure(clip: String) -> Dictionary:
	var anim := player.get_animation(clip)
	var rows := []
	for f in int(anim.length * HZ) + 1:
		skel.reset_bone_poses()  # Godot drops tracks that only hold the rest pose: without this the previous clip leaks in
		player.play(clip, 0.0)
		player.seek(minf(f / HZ, anim.length), true)
		player.advance(0)
		rows.append(_frame())
	var res := {"length": snappedf(anim.length, 0.01), "tracks": anim.get_track_count()}
	for k: String in rows[0]:
		var vals: Array = rows.map(func(r): return r[k])
		var mean: float = vals.reduce(func(s, v): return s + v, 0.0) / vals.size()
		res[k] = [vals.min(), snappedf(mean, 0.1), vals.max()]
	res["hips_drop"] = snappedf(skel.get_bone_global_rest(skel.find_bone(P + "Hips")).origin.y - res["hips_y"][0], 0.001)
	return res
