extends SceneTree
## Lusitanian Heavy validation in Godot 4.7: rig, clips, feet, loops, transitions, grips and equipment clearance, and
## for V1.1 also the caetra (face, body and arm clearance, angular speed, wrist), the attack posture, pose leaks
## between clips and the clips that must stay identical to V1. Runs on the V1 GLB (V1 clip set) or the V1.1 GLB.
## Optional capture mode renders review frames (needs a display: run under xvfb-run with --rendering-driver opengl3).
##
## usage: godot --path <this folder> -s validate.gd -- --glb <character.glb> --kit <kit models dir>
##        [--ref <V1 glb>] [--report out.json] [--capture <frames dir>] [--plan [before>]clip[~bare]:view[:dist[:height[:time]]],...]
##        [--grip-left x,y,z] [--grip-right x,y,z] [--blade-flip 1] [--kit-sockets v1 (V1 falcata socket, punch-grip caetra only)]

const S := preload("sockets.gd")
const P := "mixamorig_"
const FPS := 60.0
const V1_CLIPS := ["LH_idle", "LH_walk", "LH_run", "LH_guard", "LH_block", "LH_attack", "LH_attack2"]
const V1_LOOPS := ["LH_idle", "LH_walk", "LH_run", "LH_guard"]
const V11_CLIPS := ["LH_idle", "LH_idle_falcata", "LH_idle_spear", "LH_walk", "LH_walk_armed", "LH_run", "LH_run_armed",
	"LH_defrun", "LH_guard", "LH_block", "LH_attack"]
const V11_LOOPS := ["LH_idle", "LH_idle_falcata", "LH_idle_spear", "LH_walk", "LH_walk_armed", "LH_run", "LH_run_armed",
	"LH_defrun", "LH_guard"]
const COMBAT := ["LH_guard", "LH_block", "LH_attack", "LH_attack2"]
## V1.1 caetra face per clip: "out" = to the left flank (relaxed carry), "threat" = to +Z (defensive)
const FACE := {"LH_idle_falcata": "out", "LH_idle_spear": "out", "LH_walk_armed": "out", "LH_run_armed": "out",
	"LH_defrun": "threat", "LH_guard": "threat", "LH_block": "threat", "LH_attack": "threat"}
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
var clips: Array = V1_CLIPS
var loops: Array = V1_LOOPS
var metrics := {}


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	for i in range(0, a.size() - 1, 2):
		args[a[i].trim_prefix("--")] = a[i + 1]
	await process_frame
	_load()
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
	var report := {"version": "V1.1" if v11 else "V1", "fails": fails, "warnings": warns, "checks": results, "metrics": metrics}
	if args.has("report"):
		var f := FileAccess.open(args["report"], FileAccess.WRITE)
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
	assert(doc.append_from_file(path, st) == OK, "cannot read " + path)
	return doc.generate_scene(st)


func _load() -> void:
	model = _scene(args["glb"])
	root.add_child(model)
	skel = model.find_children("*", "Skeleton3D", true, false)[0]
	player = model.find_children("*", "AnimationPlayer", true, false)[0]
	for m in model.find_children("*", "MeshInstance3D", true, false):
		if m.mesh and m.mesh.get_blend_shape_count() > 0:
			mesh = m
	v11 = player.has_animation("LH_idle_falcata")
	clips = V11_CLIPS if v11 else V1_CLIPS
	loops = V11_LOOPS if v11 else V1_LOOPS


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
	var gl := _v(args.get("grip-left", "%f,%f,%f" % [S.GRIP_LEFT.x, S.GRIP_LEFT.y, S.GRIP_LEFT.z]))
	var grr := _v(args.get("grip-right", "%f,%f,%f" % [S.GRIP_RIGHT.x, S.GRIP_RIGHT.y, S.GRIP_RIGHT.z]))
	var old: bool = args.get("kit-sockets", "v11") == "v1"  # V1 and the first V1.1 review: V1's falcata, punch grip only
	sockets = {"falcata": ["RightHand", S.falcata_v1(grr) if old else S.falcata(grr, args.get("blade-flip", "0") != "0")], "spear": ["RightHand", S.spear(grr)],
		"caetra": ["LeftHand", S.caetra(gl), gl, old]}
	for n: String in sockets:
		items[n] = _attach(sockets[n][0], _item(n + ".glb"), sockets[n][1])
	_kit("LH_guard")


## The kit a clip is played with: V1 carried falcata and caetra in every clip; V1.1 has unarmed idle, walk and run,
## the spear idle, and falcata + caetra everywhere else. Fists close only on what they hold.
func _kit(clip: String) -> Dictionary:
	var k := {"falcata": true, "spear": false, "caetra": true}
	if clip == "rest" or (v11 and clip in ["LH_idle", "LH_walk", "LH_run"]):
		k = {"falcata": false, "spear": false, "caetra": false}
	elif clip.ends_with("_spear") or clip == "spear":
		k = {"falcata": false, "spear": true, "caetra": v11}
	# V1.1 relaxed carries hold the caetra on the rest socket (face on the back of the hand), combat on the punch grip
	var gl: Vector3 = sockets["caetra"][2]
	sockets["caetra"][1] = S.caetra_carry(gl) if v11 and not sockets["caetra"][3] and FACE.get(clip, "") == "out" else S.caetra(gl)
	items["caetra"].get_parent().transform = _gr("LeftHand").affine_inverse() * (sockets["caetra"][1] as Transform3D)
	for n: String in k:
		items[n].visible = k[n]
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


# ---- V1.1 ----------------------------------------------------------------------------------------------------------
## Caetra per clip: face direction (out to the flank in the relaxed carry, to the threat in combat, never turned in
## toward the body), clearance from the shield arm's upper arm, board angular speed, wrist bend and forearm twist
## (limits from M4.2E.3, test_m42e3.gd: forearm twist < 25° relaxed, < 66° in combat), blade vs board crossings.
func _check_caetra() -> void:
	for clip: String in FACE:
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
			if kit["falcata"]:
				var inv := x.affine_inverse()
				for p in _blade_points():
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


## Weapon hand per armed clip: the same wrist and forearm measures as the shield hand (the V1.1 review found the
## falcata hand bent and twisted in the armed walk and run, which no check covered: wrist up to 114°, forearm 85°).
## Relaxed carries: forearm twist < 25° (M4.2E.3, as the shield hand) and wrist bend ≤ 60° (inside the wrist's own
## range: flexion about 80°, extension 70°, ulnar deviation 35°; the unarmed V1 run alone reaches 41°). Combat clips:
## forearm twist < 66° (M4.2E.3's combat limit for the shield hand) and the same wrist limit; the second V1.1 review
## found the guard's forearm twisted 100° and the cut's 125° with the wrist at 75°, which were only measured then.
func _check_weapon_arm() -> void:
	for clip: String in FACE:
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


## The compact cut: balanced, moderate trunk, head on the opponent, short, back to guard.
func _check_attack() -> void:
	var anim := player.get_animation("LH_attack")
	var rest_head := _gr("Head").origin.y
	var r := {"hips_drop": 0.0, "head_low": 9.0, "pitch": 0.0, "twist": 0.0, "head_yaw": 0.0, "head_down": 0.0}
	for f in int(anim.length * FPS) + 1:
		_pose("LH_attack", min(f / FPS, anim.length))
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
	_pose("LH_attack", anim.length)
	var end := _rots()
	_pose("LH_guard", 0.0)
	var start := _rots()
	var back := 0.0
	var back_bone := ""
	for i in end.size():
		var d := rad_to_deg(end[i].angle_to(start[i]))
		if d > back:
			back = d
			back_bone = skel.get_bone_name(i).trim_prefix(P)
	metrics["attack"] = r.merged({"length_s": anim.length, "end_vs_guard_deg": snappedf(back, 0.1)})
	_check("attack: compact (≤ 1.2 s) and ends on the guard", anim.length <= 1.2 and back <= 3.0, "%.2f s, last pose %.1f° from the guard's first (%s)" % [anim.length, back, back_bone])
	_check("attack: hips stay up (≤ 0.08 m below the guard)", r["hips_drop"] <= 0.08 + (_gr("Hips").origin.y - _guard_hips()), "drop %.3f m (guard itself %.3f m)" % [r["hips_drop"], _gr("Hips").origin.y - _guard_hips()])
	_check("attack: trunk not folded toward the ground", r["pitch"] <= 15.0 and r["head_low"] >= rest_head - 0.25,
		"trunk pitch up to %.1f°, head down to %.2f m (rest %.2f m)" % [r["pitch"], r["head_low"], rest_head])
	_check("attack: moderate trunk twist (≤ 35°)", r["twist"] <= 35.0, "chest vs pelvis up to %.1f°" % r["twist"])
	_check("attack: head on the opponent", r["head_yaw"] <= 25.0 and r["head_down"] <= 20.0,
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
