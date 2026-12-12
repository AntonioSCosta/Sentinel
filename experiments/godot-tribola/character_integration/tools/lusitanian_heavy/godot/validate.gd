extends SceneTree
## Lusitanian Heavy validation in Godot 4.7: rig, clips, feet, loops, transitions, grips and equipment clearance, and
## for V1.1 also the caetra (face, body and arm clearance, angular speed, wrist), the attack posture, pose leaks
## between clips and the clips that must stay identical to V1. Runs on the V1 GLB (V1 clip set) or the V1.1 GLB.
## Optional capture mode renders review frames (needs a display: run under xvfb-run with --rendering-driver opengl3).
##
## usage: godot --path <this folder> -s validate.gd -- --glb <character.glb> --kit <kit models dir>
##        [--ref <V1 glb>] [--report out.json] [--capture <frames dir>] [--plan [before>]clip[~bare]:view[:dist[:height[:time]]],...]
##        [--grip-left x,y,z] [--grip-right x,y,z] [--blade-flip 1] [--kit-sockets v1 (V1 falcata socket, punch-grip caetra only)]
##        [--helmet <V1.2 helmet.glb>] [--armor <V1.4 disc cuirass.glb, its .json proxy beside it>]

const S := preload("sockets.gd")
const ArmorProxy := preload("armor_proxy.gd")
const P := "mixamorig_"
const FPS := 60.0
const V1_CLIPS := ["LH_idle", "LH_walk", "LH_run", "LH_guard", "LH_block", "LH_attack", "LH_attack2"]
const V1_LOOPS := ["LH_idle", "LH_walk", "LH_run", "LH_guard"]
const V11_CLIPS := ["LH_idle", "LH_idle_falcata", "LH_idle_spear", "LH_walk", "LH_walk_armed", "LH_run", "LH_run_armed",
	"LH_defrun", "LH_guard", "LH_block", "LH_attack"]
const V11_LOOPS := ["LH_idle", "LH_idle_falcata", "LH_idle_spear", "LH_walk", "LH_walk_armed", "LH_run", "LH_run_armed",
	"LH_defrun", "LH_guard"]
## V1.2 (spearman): the V1.1 set without the falcata idle, plus the high thrust; spear and caetra in every armed clip
const V12_CLIPS := ["LH_idle", "LH_idle_spear", "LH_walk", "LH_walk_armed", "LH_run", "LH_run_armed", "LH_defrun",
	"LH_guard", "LH_block", "LH_attack", "LH_attack_high"]
const V12_LOOPS := ["LH_idle", "LH_idle_spear", "LH_walk", "LH_walk_armed", "LH_run", "LH_run_armed", "LH_defrun", "LH_guard"]
const ATTACKS := ["LH_attack", "LH_attack_high", "LH_attack_over"]
## V1.4: the high guard and the overhead thrust, spear in the overhand grip (sockets.gd spear_over); the thrust leaves
## and returns to the high guard
const V14_CLIPS := ["LH_guard_high", "LH_attack_over"]
const OVERHAND := ["LH_guard_high", "LH_attack_over"]
const BASE := {"LH_attack_over": "LH_guard_high"}
const COMBAT := ["LH_guard", "LH_block", "LH_attack", "LH_attack2"]
## V1.1 caetra face per clip: "out" = to the left flank (relaxed carry), "threat" = to +Z (defensive)
const FACE := {"LH_idle_falcata": "out", "LH_idle_spear": "out", "LH_walk_armed": "out", "LH_run_armed": "out",
	"LH_defrun": "threat", "LH_guard": "threat", "LH_block": "threat", "LH_attack": "threat", "LH_attack_high": "threat",
	"LH_guard_high": "threat", "LH_attack_over": "threat"}
## V1.1 clips whose legs, spine and head must be V1's: clip -> V1 source
const SAME_BODY := {"LH_walk": "LH_walk", "LH_run": "LH_run", "LH_walk_armed": "LH_walk", "LH_run_armed": "LH_run",
	"LH_defrun": "LH_run"}
const ARM_BONES := ["Shoulder", "Arm", "ForeArm", "Hand", "HandMiddle4"]

var args := {}
var results := []
var fails := 0
var warns := 0
var skel: Skeleton3D
var player: AnimationPlayer
var mesh: MeshInstance3D
var model: Node3D
var items := {}
var sockets := {}  # item -> [hand bone, model-space transform at rest]
var v11 := false
var v12 := false  # V1.2 also runs every V1.1 check (v11 stays true)
var v14 := false  # V1.4 adds the high guard and the overhead thrust
var clips: Array = V1_CLIPS
var loops: Array = V1_LOOPS
var metrics := {}


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	for i in range(0, a.size() - 1, 2):
		args[a[i].trim_prefix("--")] = a[i + 1]
	await process_frame
	_load()
	if OS.has_environment("ARM_PROBE"):  # print every clip's arm shapes and stop
		_equip()
		var tr := OS.get_environment("ARM_TRACE")  # one clip, frame by frame: right arm shape and wrist
		if tr != "":
			_kit(tr)
			for f in int(player.get_animation(tr).length * FPS) + 1:
				_pose(tr, f / FPS)
				var sd := OS.get_environment("ARM_SIDE") if OS.has_environment("ARM_SIDE") else "Right"
				print("TR %.3f %s strain %s wrist %s hand %s spear %.1f°" % [f / FPS, _arm_shape(sd).map(func(x): return snappedf(x, 0.1)), _arm_strain(sd), _wrist_parts(sd).map(func(x): return snappedf(x, 0.1)), _g(sd + "Hand").origin - _g(sd + "Arm").origin, rad_to_deg(asin(clampf(_xf("spear").basis.z.normalized().y, -1.0, 1.0)))])
			quit()
			return
		for clip: String in clips:
			var r := _arm_range(clip)
			for side: String in r:
				print("ARM %s %s elev %.1f flex %.1f-%.1f abd(bent) %.1f shrug %.1f prot %.1f" % ([clip, side] + r[side]))
			if v12:
				print("SPEAR %s elevation %.1f..%.1f°, butt min %.3f m" % ([clip] + _spear_range(clip)))
				_kit(clip)
				_pose(clip, 0.0)
				var x := _xf("spear")
				var inv := _xf("caetra").affine_inverse()
				var hits := []
				for k in 93:
					var q: Vector3 = inv * (x * Vector3(0, 0, -0.85 + k * 0.025))
					if absf(q.z) < 0.03 and Vector2(q.x, q.y).length() < 0.27:
						hits.append("%.2f" % (-0.85 + k * 0.025))
				var body := []
				for z in [-0.8, -0.6, -0.4, -0.2]:
					body.append("%.1f:%.3f" % [z, _body_clearance([x * Vector3(0, 0, z)])])
				print("  t0 hand %s dir %s butt %s | board crossings at z %s | body %s" % [_g("RightHand").origin, x.basis.z.normalized(), x * Vector3(0, 0, -0.85), hits, body])
				print("  caetra centre %s face %s" % [_xf("caetra").origin, _xf("caetra").basis.z.normalized()])
		quit()
		return
	_check_rig()
	_check_clips()
	_check_transitions()
	_equip()
	_check_equipment()
	if v11:
		_check_caetra()
		_check_weapon_arm()
		_check_attack()
		_check_spin()
		_check_leaks()
		if args.has("ref"):
			_check_unchanged()
	if v12:
		_check_arms()
		_check_wrists()
		_check_shoulders()
		_check_shield_arm()
		if items.has("armor"):
			_check_armor()
		if items.has("helmet"):
			_check_helmet()
		else:
			_check("helmet: file given (--helmet)", false, "V1.2 is validated with its helmet")
	var v15 := v14 and skel.get_bone_rest(skel.find_bone(P + "LeftForeArm")).origin.length() < 0.99 * float(S.FOREARM_V1["Left"])  # reshape_v15.py arms
	var report := {"version": "V1.5" if v15 else "V1.4" if v14 else "V1.2" if v12 else "V1.1" if v11 else "V1", "fails": fails, "warnings": warns, "checks": results, "metrics": metrics}
	if args.has("report"):
		var f := FileAccess.open(args["report"], FileAccess.WRITE)
		if f == null:  # a relative path resolves against --path, not the shell's folder
			printerr("cannot write report %s: %s" % [args["report"], error_string(FileAccess.get_open_error())])
			quit(2)
			return
		f.store_string(JSON.stringify(report, "  "))
	print("RESULT %d/%d checks passed, %d warnings" % [results.size() - fails - warns, results.size() - warns, warns])
	if args.has("capture"):
		await _capture(args["capture"])
	quit(1 if fails else 0)


func _check(name: String, ok: bool, detail: String) -> void:
	results.append({"check": name, "ok": ok, "detail": detail})
	if not ok:
		fails += 1
	print(("PASS " if ok else "FAIL ") + name + " — " + detail)


## Observation that needs runtime work outside the character file; not a failure.
func _warn(name: String, detail: String) -> void:
	results.append({"check": name, "ok": null, "detail": detail})
	warns += 1
	print("WARN " + name + " — " + detail)


func _v(s: String) -> Vector3:
	var p := s.split(",")
	return Vector3(float(p[0]), float(p[1]), float(p[2]))


func _scene(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_file(path, st)  # outside assert: release builds drop the expression
	assert(err == OK, "cannot read " + path)
	return doc.generate_scene(st)


func _load() -> void:
	model = _scene(args["glb"])
	root.add_child(model)
	skel = model.find_children("*", "Skeleton3D", true, false)[0]
	player = model.find_children("*", "AnimationPlayer", true, false)[0]
	for m in model.find_children("*", "MeshInstance3D", true, false):
		if m.mesh and m.mesh.get_blend_shape_count() > 0:
			mesh = m
	v12 = player.has_animation("LH_attack_high")
	v11 = v12 or player.has_animation("LH_idle_falcata")
	clips = V12_CLIPS if v12 else V11_CLIPS if v11 else V1_CLIPS
	loops = V12_LOOPS if v12 else V11_LOOPS if v11 else V1_LOOPS
	v14 = v12 and player.has_animation("LH_attack_over")
	if v14:
		clips = clips + V14_CLIPS
		loops = loops + ["LH_guard_high"]


func _g(bone: String) -> Transform3D:
	return skel.get_bone_global_pose(skel.find_bone(P + bone))


func _gr(bone: String) -> Transform3D:
	return skel.get_bone_global_rest(skel.find_bone(P + bone))


## Every bone back to rest first: Godot drops the tracks that only hold the rest pose, so without the reset the
## previous clip leaks into those bones (V1.1 finding: the V1 idle measured hunched after the guard).
func _pose(clip: String, t: float, reset := true) -> void:
	if reset:
		skel.reset_bone_poses()
	player.play(clip, 0.0)
	player.seek(t, true)
	player.advance(0)


func _check_rig() -> void:
	var names := []
	for i in skel.get_bone_count():
		names.append(skel.get_bone_name(i))
	var prefixed := names.all(func(n): return n.begins_with(P))
	_check("rig: 28 bones mixamorig_*", names.size() == 28 and prefixed, "%d bones" % names.size())
	for side in [["Left", Vector3.RIGHT], ["Right", Vector3.LEFT]]:
		var d: Vector3 = (_gr(side[0] + "Hand").origin - _gr(side[0] + "Arm").origin).normalized()
		var ang := rad_to_deg(d.angle_to(side[1]))
		_check("rest: %s arm horizontal (T-pose)" % side[0], ang < 3.0, "%.2f° from the horizontal" % ang)
	var top := _gr("HeadTop_End").origin.y
	_check("rest: height 1.70–1.80 m, metres", top > 1.70 and top < 1.80, "head top %.3f m, hips %.3f m" % [top, _gr("Hips").origin.y])
	var tris := 0
	for m in model.find_children("*", "MeshInstance3D", true, false):
		for s in m.mesh.get_surface_count():
			var arr = m.mesh.surface_get_arrays(s)
			tris += (arr[Mesh.ARRAY_INDEX].size() if arr[Mesh.ARRAY_INDEX] else arr[Mesh.ARRAY_VERTEX].size()) / 3
	_check("mesh: 10–20 k triangles", tris >= 10000 and tris <= 20000, "%d triangles" % tris)
	var shapes := []
	for i in mesh.mesh.get_blend_shape_count():
		shapes.append(mesh.mesh.get_blend_shape_name(i))
	_check("mesh: grip morphs", shapes.has("Grip_Left") and shapes.has("Grip_Right"), str(shapes))
	var mat: BaseMaterial3D = mesh.mesh.surface_get_material(0)
	var tex := [mat.albedo_texture, mat.normal_texture, mat.roughness_texture]
	var sizes := tex.map(func(t): return t.get_size() if t else Vector2.ZERO)
	_check("material: PBR 2K (albedo, normal, metal/rough)", sizes.all(func(s): return s == Vector2(2048, 2048)), str(sizes))


func _check_clips() -> void:
	var have := player.get_animation_list()
	_check("clips: all %d present" % clips.size(), clips.all(func(c): return have.has(c)), str(have))
	for clip in clips:
		var anim := player.get_animation(clip)
		var n := int(anim.length * FPS)
		var lo := 1e9
		var hi_min := -1e9
		var start := Vector3.ZERO
		var end := Vector3.ZERO
		var slide := []
		var prev := {}
		for f in n + 1:
			_pose(clip, min(f / FPS, anim.length))
			var low := 1e9
			for side in ["Left", "Right"]:
				for b in [side + "Foot", side + "ToeBase", side + "Toe_End"]:
					var y := _g(b).origin.y
					low = min(low, y)
			lo = min(lo, low)
			hi_min = max(hi_min, low)
			var hips := _g("Hips").origin
			if f == 0:
				start = hips
			end = hips
			# planted-foot slide relative to the hips' own travel (in-place feel)
			for side in ["Left", "Right"]:
				var p := _g(side + "ToeBase").origin
				if prev.has(side) and p.y - lo < 0.04:
					slide.append(Vector2(p.x - prev[side].x, p.z - prev[side].z).length() * FPS)
				prev[side] = p
		var travel := Vector2(end.x - start.x, end.z - start.z).length()
		var speed := travel / anim.length
		slide.sort()
		var med: float = slide[slide.size() / 2] if slide.size() else 0.0
		_check("%s: feet on the ground" % clip, lo > -0.06 and lo < 0.08,
			"lowest foot point %.3f m, highest 'lowest point' %.3f m (airborne if > 0.08)" % [lo, hi_min])
		var extra := "length %.2f s, hips travel %.2f m (%.2f m/s), planted toe slide median %.2f m/s" % [anim.length, travel, speed, med]
		if clip in loops:
			var worst := _loop_gap(clip)
			_check("%s: loops cleanly" % clip, worst < 12.0, "worst bone first/last gap %.1f°; %s" % [worst, extra])
		else:
			_check("%s: one-shot plays" % clip, anim.length > 0.2, extra)


func _rots() -> Array:
	var r := []
	for i in skel.get_bone_count():
		r.append(skel.get_bone_global_pose(i).basis.get_rotation_quaternion())
	return r


func _loop_gap(clip: String) -> float:
	var anim := player.get_animation(clip)
	_pose(clip, 0.0)
	var a := _rots()
	_pose(clip, anim.length)
	var b := _rots()
	var worst := 0.0
	for i in a.size():
		worst = max(worst, rad_to_deg(a[i].angle_to(b[i])))
	return worst


## Crossfades between the states the battle uses; reports the fastest bone rotation during each blend, against the
## fastest inside the two clips themselves (a pop shows as a blend much faster than either clip). V1.1 also reports
## the hips' horizontal jump between the two clips (a body sliding sideways through the blend).
func _check_transitions() -> void:
	# [from, to, blend s]: relaxed <-> combat stance needs a longer blend; a block must start fast
	var pairs := [["LH_idle", "LH_walk", 0.25], ["LH_walk", "LH_run", 0.2], ["LH_run", "LH_walk", 0.2],
		["LH_idle", "LH_guard", 0.4], ["LH_guard", "LH_idle", 0.4], ["LH_guard", "LH_attack", 0.15],
		["LH_attack", "LH_guard", 0.3], ["LH_guard", "LH_block", 0.12], ["LH_block", "LH_guard", 0.25],
		["LH_guard", "LH_attack2", 0.15], ["LH_attack2", "LH_guard", 0.3], ["LH_walk", "LH_guard", 0.3]]
	if v11:  # same blends, armed states in place of the unarmed ones where the kit is carried
		pairs = [["LH_idle", "LH_walk", 0.25], ["LH_walk", "LH_run", 0.2], ["LH_run", "LH_walk", 0.2],
			["LH_idle_falcata", "LH_walk_armed", 0.25], ["LH_walk_armed", "LH_run_armed", 0.2],
			["LH_run_armed", "LH_walk_armed", 0.2], ["LH_run_armed", "LH_defrun", 0.2], ["LH_defrun", "LH_guard", 0.3],
			["LH_idle_falcata", "LH_guard", 0.4], ["LH_guard", "LH_idle_falcata", 0.4], ["LH_guard", "LH_attack", 0.15],
			["LH_attack", "LH_guard", 0.3], ["LH_guard", "LH_block", 0.12], ["LH_block", "LH_guard", 0.25],
			["LH_walk_armed", "LH_guard", 0.3], ["LH_idle_spear", "LH_idle_falcata", 0.4]]
	if v12:  # the spearman: the spear idle is the armed rest, both thrusts leave and return to the guard
		pairs = [["LH_idle", "LH_walk", 0.25], ["LH_walk", "LH_run", 0.2], ["LH_run", "LH_walk", 0.2],
			["LH_idle_spear", "LH_walk_armed", 0.25], ["LH_walk_armed", "LH_idle_spear", 0.25],
			["LH_walk_armed", "LH_run_armed", 0.2], ["LH_run_armed", "LH_walk_armed", 0.2], ["LH_run_armed", "LH_defrun", 0.2],
			["LH_defrun", "LH_guard", 0.3], ["LH_idle_spear", "LH_guard", 0.4], ["LH_guard", "LH_idle_spear", 0.4],
			["LH_guard", "LH_attack", 0.15], ["LH_attack", "LH_guard", 0.3], ["LH_guard", "LH_attack_high", 0.15],
			["LH_attack_high", "LH_guard", 0.3], ["LH_guard", "LH_block", 0.12], ["LH_block", "LH_guard", 0.25],
			["LH_walk_armed", "LH_guard", 0.3]]
	if v14:  # the guard and the high guard switch with a regrip (the spear turns end for end in the hand at the switch)
		pairs += [["LH_guard", "LH_guard_high", 0.4], ["LH_guard_high", "LH_guard", 0.4],
			["LH_guard_high", "LH_attack_over", 0.15], ["LH_attack_over", "LH_guard_high", 0.3], ["LH_guard_high", "LH_block", 0.12]]
	for pr in pairs:
		var own: float = max(_peak(pr[0], 0.0, player.get_animation(pr[0]).length), _peak(pr[1], 0.0, player.get_animation(pr[1]).length))
		_pose(pr[0], player.get_animation(pr[0]).length * 0.6)
		var h0 := _g("Hips").origin
		player.play(pr[1], pr[2])
		var prev := _rots()
		var worst := 0.0
		var bone := ""
		for f in int((pr[2] + 0.1) * FPS):
			player.advance(1.0 / FPS)
			var cur := _rots()
			for i in cur.size():
				var sp := rad_to_deg(prev[i].angle_to(cur[i])) * FPS
				if sp > worst:
					worst = sp
					bone = skel.get_bone_name(i).trim_prefix(P)
			prev = cur
		# a pop = a bone turning faster than both clips do and than 25° per frame at 60 fps
		_check("transition %s → %s (%.2f s blend)" % pr, worst <= max(own * 1.25, 1500.0),
			"peak bone speed %.0f °/s in the blend (%s), %.0f °/s inside the clips" % [worst, bone, own])
		if v11:
			_pose(pr[1], 0.0)
			var jump := Vector2(_g("Hips").origin.x - h0.x, _g("Hips").origin.z - h0.z).length()
			_check("transition %s → %s: hips slide" % [pr[0], pr[1]], jump <= 0.12, "hips move %.3f m sideways/forward through the blend" % jump)


func _peak(clip: String, t0: float, t1: float) -> float:
	_pose(clip, t0)
	var prev := _rots()
	var worst := 0.0
	var t := t0
	while t < t1 - 1e-4:
		t = min(t + 1.0 / FPS, t1)
		_pose(clip, t)
		var cur := _rots()
		for i in cur.size():
			worst = max(worst, rad_to_deg(prev[i].angle_to(cur[i])) * FPS)
		prev = cur
	return worst


func _item(file: String) -> Node3D:
	return _scene(args["kit"].path_join(file))


## V1.1 attachment pattern: BoneAttachment3D on the hand -> pivot -> item, the pivot placed so that the item's grip
## sits on the procedural fist's handle line (printed by build_velite_grip_curl.py) in the T-pose rest.
func _attach(bone: String, node: Node3D, model_xf: Transform3D) -> Node3D:
	var att := BoneAttachment3D.new()
	att.bone_name = P + bone
	skel.add_child(att)
	var pivot := Node3D.new()
	pivot.transform = _gr(bone).affine_inverse() * model_xf
	att.add_child(pivot)
	pivot.add_child(node)
	return node


func _equip() -> void:
	var gl := _v(args["grip-left"]) if args.has("grip-left") else S.grip_for(skel, "Left")
	var grr := _v(args["grip-right"]) if args.has("grip-right") else S.grip_for(skel, "Right")
	print("GRIPS left %s right %s" % [gl, grr])
	var old: bool = args.get("kit-sockets", "v11") == "v1"  # V1 and the first V1.1 review: V1's falcata, punch grip only
	sockets = {"falcata": ["RightHand", S.falcata_v1(grr) if old else S.falcata(grr, args.get("blade-flip", "0") != "0")], "spear": ["RightHand", S.spear(grr)],
		"caetra": ["LeftHand", S.caetra(gl), gl, old]}
	if v12:
		sockets["spear"] = ["RightHand", S.spear_diag(grr), grr]
	for n: String in sockets:
		items[n] = _attach(sockets[n][0], _item(n + ".glb"), sockets[n][1])
	if v12 and args.has("helmet"):  # V1.2's own helmet (build_helmet.gd), not a Tribola kit piece
		items["helmet"] = _attach("Head", _scene(args["helmet"]), S.helmet())
	if v14 and args.has("armor"):  # V1.4 optional disc cuirass (build_armor_v14.gd), rigid on the upper chest
		items["armor"] = _attach("Spine2", _scene(args["armor"]), Transform3D())
		armor_proxy = JSON.parse_string(FileAccess.get_file_as_string(args["armor"] + ".json"))
		assert(armor_proxy is Dictionary, "armour proxy " + args["armor"] + ".json not found")
	_kit("LH_guard")


## The kit a clip is played with: V1 carried falcata and caetra in every clip; V1.1 has unarmed idle, walk and run,
## the spear idle, and falcata + caetra everywhere else. Fists close only on what they hold.
func _kit(clip: String) -> Dictionary:
	var k := {"falcata": true, "spear": false, "caetra": true}
	if clip == "rest" or (v11 and clip in ["LH_idle", "LH_walk", "LH_run"]):
		k = {"falcata": false, "spear": false, "caetra": false}
	elif clip.ends_with("_spear") or clip == "spear" or v12:
		k = {"falcata": false, "spear": true, "caetra": v11}
	# V1.1 relaxed carries hold the caetra on the rest socket (face on the back of the hand), combat on the punch grip
	var gl: Vector3 = sockets["caetra"][2]
	sockets["caetra"][1] = (S.caetra_carry_v14(gl) if v14 else S.caetra_carry(gl)) if v11 and not sockets["caetra"][3] and FACE.get(clip, "") == "out" else S.caetra(gl)
	items["caetra"].get_parent().transform = _gr("LeftHand").affine_inverse() * (sockets["caetra"][1] as Transform3D)
	if v12:  # V1.4: the overhand clips hold the spear end for end
		var grr: Vector3 = sockets["spear"][2]
		sockets["spear"][1] = S.spear_over(grr) if clip in OVERHAND else S.spear_diag(grr)
		items["spear"].get_parent().transform = _gr("RightHand").affine_inverse() * (sockets["spear"][1] as Transform3D)
	for n: String in k:
		items[n].visible = k[n]
	for worn: String in ["helmet", "armor"]:  # worn in every clip; hidden only on the bare rest
		if items.has(worn):
			items[worn].visible = clip != "rest"
	for i in mesh.mesh.get_blend_shape_count():
		var s: String = mesh.mesh.get_blend_shape_name(i)
		if s == "Grip_Left":
			mesh.set_blend_shape_value(i, 1.0 if k["caetra"] else 0.0)
		elif s == "Grip_Right":
			mesh.set_blend_shape_value(i, 1.0 if k["falcata"] or k["spear"] else 0.0)
	return k


func _seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var t: float = clamp((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)


var _closest := ""  # where the last _body_clearance found its minimum
## Body as capsules between joints (radius in m), as in test_roman_light.gd: torso, head, upper legs.
func _body_clearance(points: Array) -> float:
	var caps := [["Hips", "Spine2", 0.17], ["Spine2", "Neck", 0.16], ["Head", "HeadTop_End", 0.11],
		["LeftUpLeg", "LeftLeg", 0.085], ["RightUpLeg", "RightLeg", 0.085]]
	var best := 1e9
	for i in points.size():
		for c in caps:
			var d: float = _seg_dist(points[i], _g(c[0]).origin, _g(c[1]).origin) - c[2]
			if d < best:
				best = d
				_closest = "sample %d at %s" % [i, c[0]]
	return best


## Item transform in skeleton space from the hand's pose (a BoneAttachment3D only follows on the next frame, so its
## transform lags a seek: V1's checks read it one pose late).
func _xf(item: String) -> Transform3D:
	var bone: String = sockets[item][0]
	return _g(bone) * _gr(bone).affine_inverse() * (sockets[item][1] as Transform3D)


func _blade_points() -> Array:
	var x := _xf("falcata")
	return [0.2, 0.35, 0.5, 0.64].map(func(z): return x * Vector3(0, 0.09, z))


## The whole shaft, butt to point, every 2.5 cm (finer than the board's 6 cm thickness test band).
func _spear_points() -> Array:
	var x := _xf("spear")
	var pts := []
	for k in 93:
		pts.append(x * Vector3(0, 0, -0.85 + k * 0.025))
	return pts


func _shield_points() -> Array:
	var x := _xf("caetra")
	var pts := [x * Vector3(0, 0, 0.04)]
	for k in 8:
		var a := k * TAU / 8
		pts.append(x * Vector3(cos(a) * 0.27, sin(a) * 0.27, 0))
	return pts


func _check_equipment() -> void:
	_kit("LH_guard")
	_pose("LH_guard", 0.0)
	if v12:
		var point: Vector3 = _xf("spear") * Vector3(0, 0, 1.45)
		_check("spear: point forward in guard", point.z - _g("RightHand").origin.z > 0.5, "point %.2f m ahead of the hand" % (point.z - _g("RightHand").origin.z))
	else:
		var tip: Vector3 = _xf("falcata") * Vector3(0, 0, 0.64)
		var fwd := tip - _g("RightHand").origin
		_check("falcata: blade forward in guard", fwd.z > 0.2, "tip %.2f m ahead of the hand" % fwd.z)
	for clip: String in clips:
		var kit := _kit(clip)
		if not kit["falcata"] and not kit["caetra"]:
			continue
		var anim := player.get_animation(clip)
		var blade := 1e9
		var shield := 1e9
		var bad_b := 0
		var bad_s := 0
		var n := int(anim.length * FPS)
		for f in n + 1:
			_pose(clip, min(f / FPS, anim.length))
			var cb := _body_clearance(_blade_points()) if kit["falcata"] else 1e9
			var cs := _body_clearance(_shield_points()) if kit["caetra"] else 1e9
			blade = min(blade, cb)
			shield = min(shield, cs)
			bad_b += int(cb < -0.015)
			bad_s += int(cs < -0.015)
		var frac := float(bad_b) / (n + 1)
		var det := "min clearance blade %.3f m, caetra %.3f m; frames below -1.5 cm: blade %d, caetra %d of %d" % [blade, shield, bad_b, bad_s, n + 1]
		if kit["falcata"]:
			if clip in COMBAT or v11:  # V1.1 carries the falcata on purpose in the relaxed states too: a check, not a note
				_check("%s: falcata clear of the body" % clip, frac <= 0.05, det)
			else:
				_warn("%s: falcata carry" % clip, det + " (relaxed carry: V1.1 _turn_fist / carry_right)")
		if v11 and kit["caetra"]:
			_check("%s: caetra clear of the body" % clip, bad_s <= (n + 1) * 0.05, det)
		elif bad_s > (n + 1) * 0.05:
			_warn("%s: caetra placement" % clip, "static hand socket; the V1.1 shield-carry IK (_carry_parma with caetra values) places it per state")
	# spear: V1 checked it on the relaxed clips with the falcata grip; V1.1 carries it in its own idle
	if v12:
		_check_spear()
		_kit("LH_guard")
		return
	var worst := 1e9
	var where := ""
	for clip in (["LH_idle_spear"] if v11 else ["LH_idle", "LH_walk", "LH_guard"]):
		_kit("LH_idle_spear")
		var anim := player.get_animation(clip)
		for f in int(anim.length * 20) + 1:
			_pose(clip, min(f / 20.0, anim.length))
			var x := _xf("spear")
			var d := _body_clearance([-0.8, -0.4, 0.4, 0.8, 1.2].map(func(z): return x * Vector3(0, 0, z)))
			if d < worst:
				worst = d
				where = "%s, %s, t %.2f" % [clip, _closest, f / 20.0]
	_check("spear: shaft clear of the body (%s)" % ("idle with spear" if v11 else "idle, walk, guard"), worst > -0.015, "min clearance %.3f m (%s)" % [worst, where])
	_kit("LH_guard")


## V1.2 spear in every armed clip: shaft clear of the body, butt above the ground (the grip sits 0.85 m from the butt).
func _check_spear() -> void:
	for clip: String in clips:
		if not _kit(clip)["spear"]:
			continue
		var anim := player.get_animation(clip)
		var worst := 1e9
		var where := ""
		var butt := 9.0
		for f in int(anim.length * FPS) + 1:
			_pose(clip, min(f / FPS, anim.length))
			var x := _xf("spear")
			var d := _body_clearance([-0.8, -0.6, -0.4, -0.2, 0.2, 0.4, 0.8, 1.2].map(func(z): return x * Vector3(0, 0, z)))
			if d < worst:
				worst = d
				where = "%s, t %.2f" % [_closest, f / FPS]
			butt = minf(butt, (x * Vector3(0, 0, -0.85)).y)
		metrics["spear/" + clip] = {"clearance_m": snappedf(worst, 0.001), "butt_min_m": snappedf(butt, 0.001)}
		_check("%s: spear clear of the body, butt off the ground" % clip, worst > -0.015 and butt >= 0.03,
			"min clearance %.3f m (%s), butt down to %.3f m" % [worst, where, butt])


## Wrist bend (forearm line vs the hand's own rest line) and forearm twist (its local turn from rest about its long
## axis, swing-twist split), degrees, of one arm in the current pose.
func _arm_strain(side: String) -> Vector2:
	var fore := _g(side + "ForeArm")
	var hand := _g(side + "Hand")
	var fore_dir := (hand.origin - fore.origin).normalized()
	var straight := hand.basis.orthonormalized() * (_gr(side + "Hand").basis.orthonormalized().inverse() * (_gr(side + "Hand").origin - _gr(side + "ForeArm").origin).normalized())
	var fid := skel.find_bone(P + side + "ForeArm")
	var delta := skel.get_bone_rest(fid).basis.get_rotation_quaternion().inverse() * skel.get_bone_pose_rotation(fid)
	var axis := skel.get_bone_rest(skel.find_bone(P + side + "Hand")).origin.normalized()
	return Vector2(rad_to_deg(fore_dir.angle_to(straight)), absf(rad_to_deg(2.0 * atan2(Vector3(delta.x, delta.y, delta.z).dot(axis), delta.w))))


## Wrist and forearm as an anatomist reads them, degrees: [0] flexion (+, palm toward the forearm) / extension (-),
## [1] ulnar (+, toward the little finger) / radial (-) deviation, both of the hand against the forearm's line; [2]
## pronation (+) / supination (-) of the whole forearm from mid-prone, where the thumb points to the upper arm's side of
## the elbow's bending plane (with the elbow bent 90° and the forearm level: thumb up). Rest frames: fingers along the
## arm, palm down (-Y), thumb forward (+Z). [2] is NAN when the elbow is too straight for the plane (< 15°).
func _wrist_parts(side: String) -> Array:
	var s := _g(side + "Arm").origin
	var e := _g(side + "ForeArm").origin
	var hand := _g(side + "Hand")
	var fd := (hand.origin - e).normalized()
	var rb := _gr(side + "Hand").basis.orthonormalized().inverse()
	var f0 := rb * (_gr(side + "Hand").origin - _gr(side + "ForeArm").origin).normalized()
	var n0 := rb * Vector3.DOWN
	var t0 := rb * Vector3.BACK
	var fh := hand.basis.orthonormalized().inverse() * fd
	var flex := rad_to_deg(atan2(-fh.dot(n0), fh.dot(f0)))
	var ulnar := rad_to_deg(atan2(fh.dot(t0), fh.dot(f0)))
	var up := s - e
	var ref := up - fd * up.dot(fd)
	var thumb := hand.basis.orthonormalized() * t0
	var tp := thumb - fd * thumb.dot(fd)
	var pron := NAN
	if rad_to_deg(fd.angle_to(-up.normalized())) > 15.0 and ref.length() > 1e-4 and tp.length() > 1e-4:
		pron = rad_to_deg(ref.normalized().signed_angle_to(tp.normalized(), fd)) * (1.0 if side == "Left" else -1.0)
	return [flex, ulnar, pron]


## Shape of one arm in the current pose, degrees: [0] elevation (upper arm vs the trunk's own down line), [1] elbow
## flexion, [2] abduction (upper arm out of the chest's sagittal plane, to its own side: with the elbow bent this is
## the "chicken wing"), [3] shoulder shrug and [4] protraction (the clavicle's shoulder-joint end, up and forward of
## its rest direction in the chest's frame).
func _arm_shape(side: String) -> Array:
	var up := (_g("Neck").origin - _g("Hips").origin).normalized()
	var chest := _g("Spine2").basis.orthonormalized() * _gr("Spine2").basis.orthonormalized().inverse()
	var out := (chest * (Vector3.RIGHT if side == "Left" else Vector3.LEFT)).normalized()
	var s := _g(side + "Arm").origin
	var e := _g(side + "ForeArm").origin
	var h := _g(side + "Hand").origin
	var du := (e - s).normalized()
	var flex := rad_to_deg(du.angle_to((h - e).normalized()))
	var abd := rad_to_deg(asin(clampf(du.dot(out), -1.0, 1.0)))
	var c := chest.inverse() * (s - _g(side + "Shoulder").origin).normalized()
	var c0 := (_gr(side + "Arm").origin - _gr(side + "Shoulder").origin).normalized()
	var shrug := rad_to_deg(asin(clampf(c.y, -1.0, 1.0)) - asin(clampf(c0.y, -1.0, 1.0)))
	var prot := rad_to_deg(asin(clampf(c.z, -1.0, 1.0)) - asin(clampf(c0.z, -1.0, 1.0)))
	return [rad_to_deg(du.angle_to(-up)), flex, abd, shrug, prot]


## Arm shapes over a clip, per side: [max elevation, min flexion, max flexion, max abduction with the elbow bent
## past 45°, max shrug, max |protraction|].
func _arm_range(clip: String) -> Dictionary:
	var anim := player.get_animation(clip)
	var r := {}
	for side in ["Left", "Right"]:
		r[side] = [0.0, 999.0, 0.0, -90.0, -90.0, 0.0]
	for f in int(anim.length * FPS) + 1:
		_pose(clip, min(f / FPS, anim.length))
		for side: String in r:
			var a := _arm_shape(side)
			var w: Array = r[side]
			r[side] = [maxf(w[0], a[0]), minf(w[1], a[1]), maxf(w[2], a[1]), maxf(w[3], a[2] if a[1] > 45.0 else -90.0),
				maxf(w[4], a[3]), maxf(w[5], absf(a[4]))]
	return r


## Spear over a clip: [lowest and highest head elevation above the horizon (degrees), lowest butt height (m)].
func _spear_range(clip: String) -> Array:
	_kit(clip)
	var anim := player.get_animation(clip)
	var r := [90.0, -90.0, 9.0]
	for f in int(anim.length * FPS) + 1:
		_pose(clip, min(f / FPS, anim.length))
		var x := _xf("spear")
		var el := rad_to_deg(asin(clampf(x.basis.z.normalized().y, -1.0, 1.0)))
		r = [minf(r[0], el), maxf(r[1], el), minf(r[2], (x * Vector3(0, 0, -0.85)).y)]
	return r


# ---- V1.2 ----------------------------------------------------------------------------------------------------------
## Shoulders and arms, both sides, in every clip with the kit. Limits set before the V1.2 cook, from the V1 mocap
## clips (the natural envelope: abduction ≤ 36°, shrug -13..+4°, protraction ≤ 9.2°) and the V1.1 guard, whose right
## clavicle Meshy's own guard sets (shrug -22°, protraction 20.6°): elevation ≤ 95° (≤ 110° in the high thrust, below
## the elevation where Meshy's shoulder skin folds), elbow 5–150°, abduction ≤ 40° with the elbow bent past 45°
## (the "chicken wing"), shrug -25..+10°, protraction ≤ 30° (a thrust reaches with the shoulder blade).
func _check_arms() -> void:
	for clip: String in clips:
		if not _kit(clip)["spear"]:
			continue
		var r := _arm_range(clip)
		# V1.4: the overhand clips hold the hand above the head (elbow at shoulder height or above): 130°
		var top := 130.0 if clip in OVERHAND else 110.0 if clip == "LH_attack_high" else 95.0
		for side: String in r:
			var a: Array = r[side]
			metrics["arm/%s/%s" % [clip, side]] = {"elev_max": snappedf(a[0], 0.1), "flex_min": snappedf(a[1], 0.1), "flex_max": snappedf(a[2], 0.1),
				"abd_bent_max": snappedf(a[3], 0.1), "shrug_max": snappedf(a[4], 0.1), "prot_max": snappedf(a[5], 0.1)}
			var low := _arm_low(clip, side)
			_check("%s: %s shoulder and arm natural" % [clip, side.to_lower()],
				a[0] <= top and a[1] >= 5.0 and a[2] <= 150.0 and a[3] <= 40.0 and a[4] <= 10.0 and low >= -25.0 and a[5] <= 30.0,
				"elevation ≤ %.1f° (limit %d), elbow %.1f–%.1f° (5–150), abduction bent ≤ %.1f° (40), shrug %.1f..%.1f° (-25..+10), protraction ≤ %.1f° (30)"
				% [a[0], top, a[1], a[2], a[3], low, a[4], a[5]])


## Wrists and forearms, both hands, in every clip with the spear (V1.3, limits fixed from anatomy before the V1.3 cook):
## a hand that holds a load stays inside flexion 50°, extension 45°, ulnar deviation 32°, radial deviation 15°,
## pronation 75° and supination 80° (anatomical maxima about 80/70/35/20/80/85; functional range 40/40/30/10), and the
## forearm turns at most 12° between two frames at 30 fps (no flip). V1.2 fails it: its solver held the wrist in a 40°
## cone in any direction (radial 40° in the rest with the spear) and the forearm past 80° of pronation in the guard.
const WRIST := {"flex": 50.0, "ext": 45.0, "ulnar": 32.0, "radial": 15.0, "pron": 75.0, "sup": 80.0, "step": 12.0}
func _check_wrists() -> void:
	for clip: String in clips:
		if not _kit(clip)["spear"]:
			continue
		var anim := player.get_animation(clip)
		for side in ["Right", "Left"]:
			var m := {"flex": -INF, "ext": -INF, "ulnar": -INF, "radial": -INF, "pron": -INF, "sup": -INF, "step": 0.0}
			var prev := NAN
			var frames := int(anim.length * 30.0 + 1e-4) + 1  # the key at t = length too
			var measured := 0  # frames where the forearm roll is defined (elbow bent ≥ 15°)
			for f in frames:
				_pose(clip, min(f / 30.0, anim.length))
				var w := _wrist_parts(side)
				m["flex"] = maxf(m["flex"], w[0])
				m["ext"] = maxf(m["ext"], -w[0])
				m["ulnar"] = maxf(m["ulnar"], w[1])
				m["radial"] = maxf(m["radial"], -w[1])
				if not is_nan(w[2]):
					measured += 1
					m["pron"] = maxf(m["pron"], w[2])
					m["sup"] = maxf(m["sup"], -w[2])
					if not is_nan(prev):
						m["step"] = maxf(m["step"], absf(w[2] - prev))
				prev = w[2]
			# a roll never measured is not a pass: fail it as not assessed instead of reading -inf as inside the limit
			var ok := measured > 0
			if measured == 0:
				m["pron"] = 0.0
				m["sup"] = 0.0
			for k: String in WRIST:
				ok = ok and m[k] <= WRIST[k]
			metrics["wrist/%s/%s" % [clip, side]] = m.keys().reduce(func(d, k): d[k] = snappedf(m[k], 0.1); return d, {"roll_frames": measured, "frames": frames})
			_check("%s: %s wrist and forearm inside anatomy" % [clip, side.to_lower()], ok,
				("flexion %.1f° (50), extension %.1f° (45), ulnar %.1f° (32), radial %.1f° (15), pronation %.1f° (75), supination %.1f° (80), forearm step %.1f°/frame (12); roll measured in %d of %d frames"
				% [m["flex"], m["ext"], m["ulnar"], m["radial"], m["pron"], m["sup"], m["step"], measured, frames])
				if measured > 0 else "NOT ASSESSED: forearm roll undefined in all %d frames (elbow straight)" % frames)


## Lowest shrug of one arm over a clip (a dropped shoulder), degrees.
func _arm_low(clip: String, side: String) -> float:
	var anim := player.get_animation(clip)
	var low := 90.0
	for f in int(anim.length * 30.0) + 1:
		_pose(clip, min(f / 30.0, anim.length))
		low = minf(low, _arm_shape(side)[3])
	return low


## Helmet vs head: rays from the helmet's centre through each head vertex (skinned on the CPU, brought back to the
## Head bone's rest frame, where the helmet is built) must reach the vertex before the helmet's first (inner) surface.
## Vertices skinned to the Head alone move with the helmet, so they are checked once in the rest pose; vertices the
## Head shares with the neck are checked in every frame of every clip, at 30 fps. Crown gap: inner surface over the
## highest head vertex.
## Shoulders (V1.4, limits fixed before the V1.4 cook): the clavicle's forward angle in the chest frame (its line from
## the sternal end to the shoulder joint, degrees, + = toward the front; the T-pose rest is -10°). The V1.3 review saw
## the shoulders rounded forward and in: the guard's right clavicle sat at +11°, the gaits' left at -4°. Carries and
## gaits ≤ -6° (within 4° of the rest), combat ≤ +2°, the thrusting shoulder ≤ +14° (the strike reaches with it), and
## the shoulders at least as wide as 1 cm under the rest.
const SHOULDER := {"carry": -6.0, "combat": 2.0, "strike": 14.0, "narrow": 0.01}
func _clav_fwd(side: String) -> float:
	var ci := (_g("Spine2").basis.orthonormalized() * _gr("Spine2").basis.orthonormalized().inverse()).inverse()
	var cl: Vector3 = ci * (_g(side + "Arm").origin - _g(side + "Shoulder").origin)
	return rad_to_deg(atan2(cl.z, absf(cl.x)))


func _check_shoulders() -> void:
	skel.reset_bone_poses()
	var rest_w := _g("LeftArm").origin.distance_to(_g("RightArm").origin)
	for clip: String in FACE:
		if not clip in clips:
			continue
		var anim := player.get_animation(clip)
		var combat: bool = FACE[clip] == "threat"
		var worst := {"Left": -90.0, "Right": -90.0}
		var narrow := 0.0
		for f in int(anim.length * 30.0 + 1e-4) + 1:
			_pose(clip, minf(f / 30.0, anim.length))
			for side: String in worst:
				worst[side] = maxf(worst[side], _clav_fwd(side))
			narrow = maxf(narrow, rest_w - _g("LeftArm").origin.distance_to(_g("RightArm").origin))
		var lim := {"Left": SHOULDER["combat"] if combat else SHOULDER["carry"], "Right": SHOULDER["combat"] if combat else SHOULDER["carry"]}
		if clip.begins_with("LH_attack"):
			lim["Right"] = SHOULDER["strike"]
		metrics["shoulders/" + clip] = {"clav_fwd_left": snappedf(worst["Left"], 0.1), "clav_fwd_right": snappedf(worst["Right"], 0.1), "narrower_m": snappedf(narrow, 0.001)}
		_check("%s: shoulders open (clavicles back, not narrowed)" % clip,
			worst["Left"] <= lim["Left"] and worst["Right"] <= lim["Right"] and narrow <= SHOULDER["narrow"],
			"clavicle forward left %.1f° (≤ %.0f), right %.1f° (≤ %.0f); up to %.3f m narrower than the rest (≤ %.2f)"
			% [worst["Left"], lim["Left"], worst["Right"], lim["Right"], narrow, SHOULDER["narrow"]])


## Shield arm behind the board (V1.4): no skin vertex of the left upper arm or forearm (weight ≥ 0.6 on LeftArm and
## LeftForeArm; the hand wraps the handle) inside the board's disc (r < 0.275 m) in front of its back face (z > -0.017
## m in the caetra's own frame: face +Z, back of the rim -0.017, handle -0.073..-0.047), any frame at 30 fps. The
## V1.3 review saw the forearm come out through the board in the armed walk; the old check only measured the rim
## against the upper arm's line.
func _check_shield_arm() -> void:
	var arr := mesh.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var b: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var n := b.size() / v.size()
	var bind := []
	for j in mesh.skin.get_bind_count():
		bind.append(skel.find_bone(mesh.skin.get_bind_name(j)) if mesh.skin.get_bind_name(j) != "" else mesh.skin.get_bind_bone(j))
	var want := [skel.find_bone(P + "LeftArm"), skel.find_bone(P + "LeftForeArm")]
	var arm := []
	for i in v.size():
		var sw := 0.0
		var infl := []
		for k in n:
			var wk := w[i * n + k]
			if wk > 0.0:
				infl.append([bind[b[i * n + k]], b[i * n + k], wk])
				if bind[b[i * n + k]] in want:
					sw += wk
		if sw >= 0.6:
			arm.append([v[i], infl])
	assert(arm.size() > 100, "left arm vertices not found")
	for clip: String in FACE:
		if not clip in clips:
			continue
		_kit(clip)
		var anim := player.get_animation(clip)
		var bad := 0
		var frames := int(anim.length * 30.0 + 1e-4) + 1
		var deepest := -1.0
		var at := 0.0
		for f in frames:
			_pose(clip, minf(f / 30.0, anim.length))
			var inv := _xf("caetra").affine_inverse()
			var hit := false
			for s: Array in arm:
				var q: Vector3 = inv * _skin(s)
				if Vector2(q.x, q.y).length() < 0.275 and q.z > -0.017:
					hit = true
					if q.z + 0.017 > deepest:
						deepest = q.z + 0.017
						at = f / 30.0
			bad += int(hit)
		metrics["shield_arm/" + clip] = {"frames_crossing": bad, "frames": frames, "deepest_m": snappedf(maxf(deepest, 0.0), 0.001)}
		_check("%s: shield arm behind the caetra" % clip, bad == 0,
			"arm through or in front of the board in %d of %d frames (deepest %.3f m past its back face%s)" % [bad, frames, maxf(deepest, 0.0), ", t %.2f" % at if bad else ""])


## Disc cuirass vs body (V1.4): every trunk vertex (weight ≥ 0.5 on Hips, Spine*, Neck, the clavicles), skinned and
## brought back to the Spine2 rest frame where the armour is built and worn rigid, must stay under the discs' inner faces
## and the straps (armor_proxy.gd, the builder's own analytic shapes; > 0 = clear), every frame at 30 fps of every clip;
## and no upper arm or forearm vertex (weight ≥ 0.6) may come between a disc and the chest (inside its footprint, 1 cm in
## from the rim, behind its outer face). Arms against the straps are not checked: they lie over them like the tunic.
var armor_proxy: Variant = null
func _check_armor() -> void:
	var arr := mesh.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var b: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var n := b.size() / v.size()
	var bind := []
	for j in mesh.skin.get_bind_count():
		bind.append(skel.find_bone(mesh.skin.get_bind_name(j)) if mesh.skin.get_bind_name(j) != "" else mesh.skin.get_bind_bone(j))
	var trunk := []
	for bone in ArmorProxy.TORSO:
		trunk.append(skel.find_bone(P + bone))
	var limbs := []
	for bone in ["LeftArm", "LeftForeArm", "RightArm", "RightForeArm"]:
		limbs.append(skel.find_bone(P + bone))
	var torso := []
	var arms := []
	for i in v.size():
		var st := 0.0
		var sa := 0.0
		var infl := []
		for k in n:
			var wk := w[i * n + k]
			if wk > 0.0:
				infl.append([bind[b[i * n + k]], b[i * n + k], wk])
				st += wk if bind[b[i * n + k]] in trunk else 0.0
				sa += wk if bind[b[i * n + k]] in limbs else 0.0
		if st >= 0.5:
			torso.append([v[i], infl])
		elif sa >= 0.6:
			arms.append([v[i], infl])
	assert(torso.size() > 1000 and arms.size() > 200, "trunk or arm vertices not found")
	var worst := INF
	var where := ""
	var arm_hits := 0
	var arm_where := ""
	var frames := 0
	for clip: String in clips:
		var anim := player.get_animation(clip)
		for f in int(anim.length * 30.0 + 1e-4) + 1:
			_pose(clip, minf(f / 30.0, anim.length))
			frames += 1
			var back := _gr("Spine2") * _g("Spine2").affine_inverse()
			for s: Array in torso:
				var c := ArmorProxy.clearance(armor_proxy, back * _skin(s))
				if c < worst:
					worst = c
					where = "%s t %.2f" % [clip, f / 30.0]
			for s: Array in arms:
				if ArmorProxy.between_disc_and_chest(armor_proxy, back * _skin(s)):
					arm_hits += 1
					arm_where = "%s t %.2f" % [clip, f / 30.0]
	metrics["armor"] = {"trunk_vertices": torso.size(), "arm_vertices": arms.size(), "frames": frames,
		"worst_clearance_m": snappedf(worst, 0.0001), "arm_hits": arm_hits}
	_check("armor: no trunk vertex through the discs or straps, any frame of any clip", worst >= 0.0,
		"closest trunk vertex %.4f m %s (%s); %d vertices, %d frames" % [absf(worst), "under the inner face" if worst >= 0.0 else "PAST the inner face", where, torso.size(), frames])
	_check("armor: no arm between a disc and the chest", arm_hits == 0, "%d arm vertex-frames%s" % [arm_hits, " (last %s)" % arm_where if arm_hits else ""])


func _check_helmet() -> void:
	var tms := []  # [TriangleMesh, helmet-space -> node-space]
	for m in items["helmet"].find_children("*", "MeshInstance3D", true, false) + ([items["helmet"]] if items["helmet"] is MeshInstance3D else []):
		var xf: Transform3D = items["helmet"].global_transform.affine_inverse() * m.global_transform if m != items["helmet"] else Transform3D()
		tms.append([m.mesh.generate_triangle_mesh(), xf.affine_inverse()])
	var c: Vector3 = S.HELMET_CENTER
	_top_tris = PackedVector3Array()
	for t: Array in tms:
		var f: PackedVector3Array = (t[0] as TriangleMesh).get_faces()
		var back: Transform3D = (t[1] as Transform3D).affine_inverse()
		for i in range(0, f.size(), 3):
			if (((f[i] + f[i + 1] + f[i + 2]) / 3.0) - c).normalized().y > TOP_COS - 0.1:
				_top_tris.append_array([back * f[i], back * f[i + 1], back * f[i + 2]])
	var arr := mesh.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var b: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var n := b.size() / v.size()
	var head := skel.find_bone(P + "Head")
	var bind := []
	for j in mesh.skin.get_bind_count():
		bind.append(skel.find_bone(mesh.skin.get_bind_name(j)) if mesh.skin.get_bind_name(j) != "" else mesh.skin.get_bind_bone(j))
	var rigid := []
	var shared := []  # [vertex, [[bone, bind index, weight]...]]
	for i in v.size():
		var hw := 0.0
		var infl := []
		for k in n:
			var wk := w[i * n + k]
			if wk > 0.0:
				infl.append([bind[b[i * n + k]], b[i * n + k], wk])
				if bind[b[i * n + k]] == head:
					hw += wk
		if hw >= 0.999:
			rigid.append(mesh.transform * v[i])
		elif hw > 0.0:
			shared.append([v[i], infl])
	var worst := -1e9  # deepest vertex past the inner surface (m, > 0 = through it)
	var where := ""
	var hits := 0
	var crown := Vector3(0, -9, 0)
	for p: Vector3 in rigid:
		var d := _helmet_depth(tms, c, p)
		if d > -1e8:
			hits += 1
		if d > worst:
			worst = d
			where = "rest, vertex at %s" % p
		if p.y > crown.y:
			crown = p
	var gap := -_helmet_depth(tms, c, crown)
	# the rest-pose skinning must give the mesh's own positions, or the per-frame test measures nothing
	skel.reset_bone_poses()
	var drift := 0.0
	for s: Array in shared:
		drift = maxf(drift, _skin(s).distance_to(mesh.transform * (s[0] as Vector3)))
	var frames := 0
	for clip: String in clips:
		_kit(clip)
		var anim := player.get_animation(clip)
		for f in int(anim.length * 30.0) + 1:
			_pose(clip, min(f / 30.0, anim.length))
			frames += 1
			var back := _gr("Head") * _g("Head").affine_inverse()
			for s: Array in shared:
				var d := _helmet_depth(tms, c, back * _skin(s))
				if d > worst:
					worst = d
					where = "%s t %.2f, neck vertex" % [clip, f / 30.0]
	metrics["helmet"] = {"rigid_vertices": rigid.size(), "covered": hits, "shared_vertices": shared.size(), "frames": frames,
		"worst_depth_m": snappedf(worst, 0.0001), "crown_gap_m": snappedf(gap, 0.0001), "rest_skin_drift_m": snappedf(drift, 0.00001)}
	_check("helmet: rest skinning matches the mesh", drift < 0.001, "max %.5f m over %d neck-shared vertices" % [drift, shared.size()])
	_check("helmet: no head vertex through it, any frame of any clip", worst <= 0.0,
		"closest vertex %.4f m %s the inner surface (%s); %d head-only vertices (%d under the helmet), %d shared, %d frames"
		% [absf(worst), "past" if worst > 0.0 else "inside", where, rigid.size(), hits, shared.size(), frames])
	_check("helmet: crown gap ≤ 25 mm", gap >= 0.0 and gap <= 0.025, "inner surface %.1f mm over the top of the head" % (gap * 1000.0))


## Linear blend skinning of one vertex in skeleton space ([vertex, [[bone, bind index, weight]...]]).
func _skin(s: Array) -> Vector3:
	var p := Vector3.ZERO
	for e: Array in s[1]:
		p += (skel.get_bone_global_pose(e[0]) * mesh.skin.get_bind_pose(e[1]) * (s[0] as Vector3)) * float(e[2])
	return p


## Signed distance of a point past the helmet's first surface along the ray from the centre (m, > 0 = through it);
## -1e9 when the ray misses the helmet (below the rim).
func _helmet_depth(tms: Array, c: Vector3, p: Vector3) -> float:
	var dir := (p - c).normalized()
	var first := 1e9
	for t: Array in tms:
		var xf: Transform3D = t[1]
		var hit: Dictionary = (t[0] as TriangleMesh).intersect_ray(xf * c, (xf.basis * dir).normalized())
		if not hit.is_empty():
			first = minf(first, (xf.affine_inverse() * (hit["position"] as Vector3)).distance_to(c))
	if dir.y > TOP_COS:  # always: a hit on the knob or rope must not hide a dropped crown triangle nearer the head
		first = minf(first, _top_hit(c, dir))
	return -1e9 if first > 1e8 else c.distance_to(p) - first


## V1.3: TriangleMesh.intersect_ray drops triangles whose determinant is under Godot's CMP_EPSILON (1e-5): near a bowl's
## top, where the grid's columns meet, every triangle is that small and a cone about 13° round the vertical saw no
## helmet at all (V1.2 and V1.3 alike: 7 of the 147 head-only vertices went unchecked and the crown gap read 1e12 mm).
## Rays up there are tested exactly (two-sided Möller-Trumbore) against the triangles within 35° of the top.
const TOP_COS := 0.82  # cos 35°
var _top_tris := PackedVector3Array()  # helmet-space -> node space already applied: triangles round the top, 3 per entry
func _top_hit(c: Vector3, d: Vector3) -> float:
	var best := 1e9
	for i in range(0, _top_tris.size(), 3):
		var a := _top_tris[i]
		var e1 := _top_tris[i + 1] - a
		var e2 := _top_tris[i + 2] - a
		var pv := d.cross(e2)
		var det := e1.dot(pv)
		if absf(det) < 1e-14:
			continue
		var tv := c - a
		var u := tv.dot(pv) / det
		if u < 0.0 or u > 1.0:
			continue
		var q := tv.cross(e1)
		var v := d.dot(q) / det
		if v < 0.0 or u + v > 1.0:
			continue
		var t := e2.dot(q) / det
		if t > 0.0:
			best = minf(best, t)
	return best


# ---- V1.1 ----------------------------------------------------------------------------------------------------------
## Caetra per clip: face direction (out to the flank in the relaxed carry, to the threat in combat, never turned in
## toward the body), clearance from the shield arm's upper arm, board angular speed, wrist bend and forearm twist
## (limits from M4.2E.3, test_m42e3.gd: forearm twist < 25° relaxed, < 66° in combat), blade vs board crossings.
func _check_caetra() -> void:
	for clip: String in FACE:
		if not clip in clips:
			continue
		var kit := _kit(clip)
		var anim := player.get_animation(clip)
		var n := int(anim.length * FPS)
		var worst_face := 0.0
		var inward := 0
		var arm_gap := 1e9
		var spin := 0.0
		var wrist := 0.0
		var twist := 0.0
		var cross := 0
		var prev := Basis()
		for f in n + 1:
			_pose(clip, min(f / FPS, anim.length))
			var x := _xf("caetra")
			var face := x.basis.z.normalized()
			var chest := _g("Spine2").basis.orthonormalized() * _gr("Spine2").basis.orthonormalized().inverse()
			var want := Vector3.BACK if FACE[clip] == "threat" else (chest * Vector3.RIGHT).normalized()
			worst_face = maxf(worst_face, rad_to_deg(face.angle_to(want)))
			inward += int(face.dot((chest * Vector3.RIGHT).normalized()) < -0.2)  # face toward the body's own right
			# the board's rim against the upper arm (the forearm runs behind the board to the grip)
			for p in _shield_points():
				arm_gap = minf(arm_gap, _seg_dist(p, _g("LeftArm").origin, _g("LeftForeArm").origin) - 0.05)
			if f > 0:
				spin = maxf(spin, rad_to_deg(Quaternion(prev).angle_to(Quaternion(x.basis.orthonormalized()))) * FPS)
			prev = x.basis.orthonormalized()
			var st := _arm_strain("Left")
			wrist = maxf(wrist, st.x)
			twist = maxf(twist, st.y)
			if kit["falcata"] or (v12 and kit["spear"]):
				var inv := x.affine_inverse()
				for p in (_blade_points() if kit["falcata"] else _spear_points()):
					var q: Vector3 = inv * p
					cross += int(absf(q.z) < 0.03 and Vector2(q.x, q.y).length() < 0.27)
		var combat: bool = FACE[clip] == "threat"
		metrics["caetra/" + clip] = {"face_max_deg": snappedf(worst_face, 0.1), "inward_frames": inward, "arm_gap_m": snappedf(arm_gap, 0.001),
			"spin_deg_s": snappedf(spin, 1), "wrist_bend_deg": snappedf(wrist, 0.1), "forearm_twist_deg": snappedf(twist, 0.1), "blade_crossings": cross}
		_check("%s: caetra face %s" % [clip, "to the threat" if combat else "out at the flank, never turned in"],
			worst_face <= (40.0 if combat else 50.0) and inward == 0,
			"face up to %.1f° from %s; frames turned in %d" % [worst_face, "+Z" if combat else "the chest's left", inward])
		_check("%s: caetra clear of the shield arm" % clip, arm_gap > -0.015, "rim to upper arm %.3f m" % arm_gap)
		_check("%s: caetra turns smoothly" % clip, spin <= (900.0 if clip in ["LH_attack", "LH_block"] else 400.0),
			"peak board rotation %.0f °/s" % spin)
		_check("%s: shield wrist and forearm" % clip, twist < (66.0 if combat else 25.0),
			"forearm twist up to %.1f° (limit %d°), wrist bend up to %.1f°" % [twist, 66 if combat else 25, wrist])
		if kit["falcata"]:
			_check("%s: falcata does not cross the caetra" % clip, cross == 0, "%d blade samples inside the board" % cross)
		elif v12 and kit["spear"]:  # V1.2 only: V1.1 keeps its own check list
			_check("%s: spear does not cross the caetra" % clip, cross == 0, "%d shaft samples inside the board" % cross)


## Weapon hand per armed clip: the same wrist and forearm measures as the shield hand (the V1.1 review found the
## falcata hand bent and twisted in the armed walk and run, which no check covered: wrist up to 114°, forearm 85°).
## Relaxed carries: forearm twist < 25° (M4.2E.3, as the shield hand) and wrist bend ≤ 60° (inside the wrist's own
## range: flexion about 80°, extension 70°, ulnar deviation 35°; the unarmed V1 run alone reaches 41°). Combat clips:
## forearm twist < 66° (M4.2E.3's combat limit for the shield hand) and the same wrist limit; the second V1.1 review
## found the guard's forearm twisted 100° and the cut's 125° with the wrist at 75°, which were only measured then.
func _check_weapon_arm() -> void:
	for clip: String in FACE:
		if not clip in clips:
			continue
		var kit := _kit(clip)
		if not (kit["falcata"] or kit["spear"]):
			continue
		var anim := player.get_animation(clip)
		var wrist := 0.0
		var twist := 0.0
		for f in int(anim.length * FPS) + 1:
			_pose(clip, min(f / FPS, anim.length))
			var st := _arm_strain("Right")
			wrist = maxf(wrist, st.x)
			twist = maxf(twist, st.y)
		metrics["weapon_arm/" + clip] = {"wrist_bend_deg": snappedf(wrist, 0.1), "forearm_twist_deg": snappedf(twist, 0.1)}
		var limit := 25.0 if FACE[clip] == "out" else 66.0
		_check("%s: weapon wrist and forearm" % clip, twist < limit and wrist <= 60.0,
			"forearm twist up to %.1f° (limit %d°), wrist bend up to %.1f° (limit 60°)" % [twist, limit, wrist])


## The compact cut (V1.2: both thrusts): balanced, moderate trunk, head on the opponent, short, back to guard.
func _check_attack() -> void:
	for clip: String in (ATTACKS if v12 else ["LH_attack"]):
		if clip in clips:
			_check_attack_clip(clip)


func _check_attack_clip(clip: String) -> void:
	var anim := player.get_animation(clip)
	var tag := clip.trim_prefix("LH_")
	var rest_head := _gr("Head").origin.y
	var r := {"hips_drop": 0.0, "head_low": 9.0, "pitch": 0.0, "twist": 0.0, "head_yaw": 0.0, "head_down": 0.0}
	for f in int(anim.length * FPS) + 1:
		_pose(clip, min(f / FPS, anim.length))
		var trunk := _g("Neck").origin - _g("Hips").origin
		var pelvis := _g("RightUpLeg").origin - _g("LeftUpLeg").origin
		var chest := _g("RightArm").origin - _g("LeftArm").origin
		var face := (_g("HeadFront").origin - _g("Head").origin).normalized()
		r["hips_drop"] = maxf(r["hips_drop"], _gr("Hips").origin.y - _g("Hips").origin.y)
		r["head_low"] = minf(r["head_low"], _g("Head").origin.y)
		r["pitch"] = maxf(r["pitch"], rad_to_deg(atan2(trunk.z, trunk.y)))
		r["twist"] = maxf(r["twist"], absf(rad_to_deg(wrapf(atan2(-chest.z, chest.x) - atan2(-pelvis.z, pelvis.x), -PI, PI))))
		r["head_yaw"] = maxf(r["head_yaw"], absf(rad_to_deg(atan2(face.x, face.z))))
		r["head_down"] = maxf(r["head_down"], rad_to_deg(atan2(-face.y, Vector2(face.x, face.z).length())))
	_pose(clip, anim.length)
	var end := _rots()
	_pose(BASE.get(clip, "LH_guard"), 0.0)
	var start := _rots()
	var back := 0.0
	var back_bone := ""
	for i in end.size():
		var d := rad_to_deg(end[i].angle_to(start[i]))
		if d > back:
			back = d
			back_bone = skel.get_bone_name(i).trim_prefix(P)
	metrics[tag] = r.merged({"length_s": anim.length, "end_vs_guard_deg": snappedf(back, 0.1)})
	_check(tag + ": compact (≤ 1.2 s) and ends on its guard", anim.length <= 1.2 and back <= 3.0, "%.2f s, last pose %.1f° from %s's first (%s)" % [anim.length, back, BASE.get(clip, "LH_guard"), back_bone])
	_check(tag + ": hips stay up (≤ 0.08 m below the guard)", r["hips_drop"] <= 0.08 + (_gr("Hips").origin.y - _guard_hips()), "drop %.3f m (guard itself %.3f m)" % [r["hips_drop"], _gr("Hips").origin.y - _guard_hips()])
	_check(tag + ": trunk not folded toward the ground", r["pitch"] <= 15.0 and r["head_low"] >= rest_head - 0.25,
		"trunk pitch up to %.1f°, head down to %.2f m (rest %.2f m)" % [r["pitch"], r["head_low"], rest_head])
	_check(tag + ": moderate trunk twist (≤ 35°)", r["twist"] <= 35.0, "chest vs pelvis up to %.1f°" % r["twist"])
	_check(tag + ": head on the opponent", r["head_yaw"] <= 25.0 and r["head_down"] <= 20.0,
		"head yaw up to %.1f° off +Z, pitch up to %.1f° down" % [r["head_yaw"], r["head_down"]])


## No bone turns faster than a real body can inside a clip, sampled at 120 Hz in skeleton space. 2500 °/s sits above
## V1's Meshy cut (1283 °/s) and V1's run toes (1917 °/s), below the UAL cut that read exaggerated (3857 °/s) and the
## 180° hand flips an IK roll can make (an early V1.1 cut: 9146 °/s). The transition check alone missed that flip,
## because it compares the blend with the clip's own peak.
func _check_spin() -> void:
	for clip: String in clips:
		var anim := player.get_animation(clip)
		var n := int(anim.length * 120.0)
		var prev := []
		var top := 0.0
		var where := ""
		for f in n + 1:
			_pose(clip, anim.length * f / n)
			var cur := []
			for i in skel.get_bone_count():
				cur.append(skel.get_bone_global_pose(i).basis.get_rotation_quaternion())
			if f > 0:
				for i in cur.size():
					var sp := rad_to_deg((prev[i] as Quaternion).angle_to(cur[i])) * n / anim.length
					if sp > top:
						top = sp
						where = "%s at %.2f s" % [skel.get_bone_name(i).trim_prefix(P), anim.length * f / n]
			prev = cur
		metrics["spin/" + clip] = {"peak_deg_s": snappedf(top, 1), "where": where}
		_check("%s: no bone spins past 2500 °/s" % clip, top <= 2500.0, "peak %.0f °/s (%s)" % [top, where])


func _guard_hips() -> float:
	_pose("LH_guard", 0.0)
	return _g("Hips").origin.y


## A clip must look the same whatever played before it. Godot drops tracks that only hold the rest pose, so a bone
## left out keeps the previous clip's rotation unless the game resets the skeleton: measured here without a reset.
func _check_leaks() -> void:
	var worst := 0.0
	var where := ""
	for b_clip: String in clips:
		_pose(b_clip, 0.0)
		var clean := _rots()
		for a_clip: String in clips:
			if a_clip == b_clip:
				continue
			_pose(a_clip, player.get_animation(a_clip).length * 0.5)
			_pose(b_clip, 0.0, false)
			var dirty := _rots()
			for i in clean.size():
				if not _weighted(i):
					continue
				var d := rad_to_deg(clean[i].angle_to(dirty[i]))
				if d > worst:
					worst = d
					where = "%s after %s, %s" % [b_clip, a_clip, skel.get_bone_name(i)]
	metrics["leak"] = {"worst_deg": snappedf(worst, 0.1), "where": where}
	_check("clips do not depend on the previous clip (no skeleton reset)", worst <= 5.0, "worst %.1f° (%s)" % [worst, where])


var _weights := {}
## Bones that move vertices (the leaf bones HandMiddle4, Toe_End and HeadTop_End carry no skin weight).
func _weighted(bone: int) -> bool:
	if _weights.is_empty():
		var arr := mesh.mesh.surface_get_arrays(0)
		var b: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var skin := mesh.skin
		for k in b.size():
			if w[k] > 0.0:
				var bind_name := skin.get_bind_name(b[k])
				_weights[skel.find_bone(bind_name) if bind_name != "" else skin.get_bind_bone(b[k])] = true
	return _weights.has(bone)


## Angle between two rotations, precise near zero: Quaternion.angle_to goes through acos(dot), whose float32 floor
## is about 0.08° (the V1.1 GLB compared with itself read 0.079°); 2·asin(|xyz| of the difference) has none.
func _small_angle(a: Basis, b: Basis) -> float:
	var d := (a.get_rotation_quaternion().inverse() * b.get_rotation_quaternion()).normalized()
	return rad_to_deg(2.0 * asin(minf(Vector3(d.x, d.y, d.z).length(), 1.0)))


## LH_walk and LH_run are V1's; the armed gaits and the defensive run keep V1's legs, spine and head exactly.
func _check_unchanged() -> void:
	var ref := _scene(args["ref"])
	root.add_child(ref)
	var rs: Skeleton3D = ref.find_children("*", "Skeleton3D", true, false)[0]
	var rp: AnimationPlayer = ref.find_children("*", "AnimationPlayer", true, false)[0]
	for clip: String in SAME_BODY:
		var anim := player.get_animation(clip)
		var worst := 0.0
		var whole: bool = clip == SAME_BODY[clip]
		for f in int(anim.length * FPS) + 1:
			var t := minf(f / FPS, anim.length)
			_pose(clip, t)
			rs.reset_bone_poses()
			rp.play(SAME_BODY[clip], 0.0)
			rp.seek(t, true)
			rp.advance(0)
			for i in skel.get_bone_count():
				var n := skel.get_bone_name(i).trim_prefix(P)
				if not whole and ARM_BONES.any(func(b): return n == "Left" + b or n == "Right" + b):
					continue
				worst = maxf(worst, _small_angle(skel.get_bone_global_pose(i).basis, rs.get_bone_global_pose(i).basis))
		_check("%s: %s identical to V1 %s" % [clip, "every bone" if whole else "legs, spine and head", SAME_BODY[clip]], worst <= 0.05, "max %.3f°" % worst)
	ref.queue_free()


# ---- capture -------------------------------------------------------------------------------------------------------
func _capture(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	root.size = Vector2i(540, 540)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.93, 0.93, 0.92)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.75, 0.78)
	env.environment.ambient_light_energy = 0.7
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 35, 0)
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.36, 0.33, 0.28)
	ground.material_override = gm
	root.add_child(ground)
	var cam := Camera3D.new()
	cam.fov = 35
	root.add_child(cam)
	var views := {"front": 0.0, "three": 35.0, "side": 90.0, "back": 180.0, "left": -90.0, "threeleft": -35.0}
	var plan: Array = []
	if args.has("plan"):
		for job: String in String(args["plan"]).split(","):
			plan.append(job.split(":"))
	else:
		for clip in clips:
			plan.append([clip, "three"])
		plan += [["rest", "front"], ["rest", "side"], ["rest", "back"]]
	for job: Array in plan:
		# clip syntax [before>]clip[~bare]: "before" plays first and the clip follows without a skeleton reset (what a
		# player without the reset shows: the V1 review saw LH_idle that way); "~bare" hides the kit
		var clip: String = String(job[0]).trim_suffix("~bare")
		var before := ""
		if ">" in clip:
			before = clip.get_slice(">", 0)
			clip = clip.get_slice(">", 1)
		var file := String(job[0]).replace(">", "-").replace("~", "-")
		var view: String = job[1]
		var dist := float(job[2]) if job.size() > 2 else 5.2
		var height := float(job[3]) if job.size() > 3 else 0.95
		var fps := 20.0
		var length := 0.0
		_kit("rest" if String(job[0]).ends_with("~bare") else clip)
		var src := ("LH_idle" if not v11 else "LH_idle_spear") if clip == "spear" else clip
		if clip == "rest":
			player.stop()
			skel.reset_bone_poses()
		else:
			length = player.get_animation(src).length
		var at := float(job[4]) if job.size() > 4 else -1.0  # one frame at this time (s) instead of the whole clip
		var n := 1 if clip == "rest" or at >= 0.0 else int(length * fps) + 1
		for f in n:
			if clip != "rest":
				if before != "":
					_pose(before, 0.0)
				_pose(src, at if at >= 0.0 else min(f / fps, length), before == "")
				player.pause()  # the frames awaited below would otherwise play the clip on before the image is taken
			var hips := _g("Hips").origin
			if OS.has_environment("CAP_DEBUG"):
				print("CAPDBG %s %.2f falcata z %s o %s" % [clip, at, _xf("falcata").basis.z.normalized(), _xf("falcata").origin])
			var c := Vector3(hips.x, height, hips.z)
			var yaw := deg_to_rad(views.get(view, float(view)))  # a named view or degrees
			cam.position = c + Vector3(sin(yaw), 0.05, cos(yaw)) * dist
			cam.look_at(c)
			await RenderingServer.frame_post_draw
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(dir.path_join("%s_%s_%03d.png" % [file, view, roundi(at * 100.0) if at >= 0.0 else f]))
	print("CAPTURED", dir)
