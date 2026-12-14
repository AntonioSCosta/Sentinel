extends SceneTree
## Viriato V1 validation in Godot 4.7, to the Character Integration Standard (§9 continuity, §10 transitions, §11
## intersections, §18 acceptance): rig, clips, feet, loop seams, per-clip bone speed, transitions, shoulders and arms,
## wrists while the hand holds something, equipment clear of the body (falcata, both javelins, the caetra in the hand and
## on the back, the scabbard against the thigh), javelin butt above the ground, the hand on the item in the draw's
## hand-overs. The limits are the Lusitanian Heavy's (lusitanian_heavy/godot/validate.gd), copied, never relaxed; its
## measuring functions are copied unchanged where marked.
##
## usage: godot --headless --fixed-fps 60 --path <this folder> -s validate_viriato.gd -- --glb <viriato_v1.glb>
##        --meta <viriato_v1_meta.json> --sockets <viriato_kit_sockets.json> [--report <abs out.json>]

const P := "mixamorig_"
const FPS := 60.0
const CLIPS := ["VIR_idle", "VIR_walk", "VIR_run", "VIR_idle_melee", "VIR_walk_melee", "VIR_run_melee", "VIR_guard",
	"VIR_block", "VIR_cut", "VIR_thrust", "VIR_throw", "VIR_reload", "VIR_draw"]
const LOOPS := ["VIR_idle", "VIR_walk", "VIR_run", "VIR_idle_melee", "VIR_walk_melee", "VIR_run_melee", "VIR_guard"]
## [from, to, blend s]: the Lusitanian Heavy's blend times for the same state changes (contract blends_s)
const PAIRS := [["VIR_idle", "VIR_walk", 0.25], ["VIR_walk", "VIR_idle", 0.25], ["VIR_walk", "VIR_run", 0.2], ["VIR_run", "VIR_walk", 0.2],
	["VIR_idle_melee", "VIR_walk_melee", 0.25], ["VIR_walk_melee", "VIR_run_melee", 0.2], ["VIR_run_melee", "VIR_walk_melee", 0.2],
	["VIR_idle_melee", "VIR_guard", 0.4], ["VIR_guard", "VIR_idle_melee", 0.4], ["VIR_walk_melee", "VIR_guard", 0.3],
	["VIR_run_melee", "VIR_guard", 0.3], ["VIR_guard", "VIR_cut", 0.15], ["VIR_cut", "VIR_guard", 0.3],
	["VIR_guard", "VIR_thrust", 0.15], ["VIR_thrust", "VIR_guard", 0.3], ["VIR_guard", "VIR_block", 0.12],
	["VIR_block", "VIR_guard", 0.25], ["VIR_idle", "VIR_throw", 0.2], ["VIR_throw", "VIR_reload", 0.2],
	["VIR_reload", "VIR_idle", 0.25], ["VIR_walk", "VIR_throw", 0.25], ["VIR_idle", "VIR_draw", 0.25], ["VIR_draw", "VIR_guard", 0.2]]
## arm elevation limit (degrees): 95 in every clip, as the LH; the throw holds the hand above the head as the LH's
## overhand clips (130)
const OVERHAND := ["VIR_throw"]
const WRIST := {"flex": 50.0, "ext": 45.0, "ulnar": 32.0, "radial": 15.0, "pron": 75.0, "sup": 80.0, "step": 12.0}
const JAV := Vector2(-0.90, 0.65)  # LUS-EQ-005: butt and point along +Z from the balance-point grip (build_kit.py)

var args := {}
var results := []
var fails := 0
var skel: Skeleton3D
var player: AnimationPlayer
var mesh: MeshInstance3D
var model: Node3D
var meta: Dictionary
var sockets: Dictionary
var clip := ""
var metrics := {}


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	for i in range(0, a.size() - 1, 2):
		args[a[i].trim_prefix("--")] = a[i + 1]
	await process_frame  # in _init the model is not in the tree yet: the player would not pose it (the LH validator's)
	meta = JSON.parse_string(FileAccess.get_file_as_string(args["meta"]))
	sockets = JSON.parse_string(FileAccess.get_file_as_string(args["sockets"]))["sockets"]
	model = _scene(args["glb"])
	root.add_child(model)
	skel = model.find_children("*", "Skeleton3D", true, false)[0]
	player = model.find_children("*", "AnimationPlayer", true, false)[0]
	for m in model.find_children("*", "MeshInstance3D", true, false):
		if m.mesh and m.mesh.get_blend_shape_count() > 0:
			mesh = m
	if OS.get_environment("TRACE") != "":  # TRACE=<clip>: arm shape and wrist of both sides every 0.05 s, then stop
		var tc := OS.get_environment("TRACE")
		for f in int(player.get_animation(tc).length * 20.0) + 1:
			_pose(tc, f / 20.0)
			var line := "TR %.2f" % (f / 20.0)
			for side in ["Left", "Right"]:
				line += " | %s arm %s wrist %s" % [side.left(1), _arm_shape(side).map(func(x): return snappedf(x, 1.0)), _wrist_parts(side).map(func(x): return snappedf(x, 1.0))]
			print(line)
		quit()
		return
	_check_rig()
	_check_clips()
	_check_speed()
	_check_transitions()
	_check_arms()
	_check_wrists()
	_check_equipment()
	_check_contact()
	print("VALIDATION: %d checks, %d failed" % [results.size(), fails])
	if args.has("report"):
		var f := FileAccess.open(args["report"], FileAccess.WRITE)
		f.store_string(JSON.stringify({"checks": results, "failed": fails, "metrics": metrics}, "  "))
	quit(1 if fails > 0 else 0)


func _check(name: String, ok: bool, detail: String) -> void:
	results.append({"check": name, "ok": ok, "detail": detail})
	if not ok:
		fails += 1
	print(("PASS " if ok else "FAIL ") + name + " — " + detail)


func _scene(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_file(path, st)
	assert(err == OK, "cannot read " + path)
	return doc.generate_scene(st)


func _g(bone: String) -> Transform3D:
	return skel.get_bone_global_pose(skel.find_bone(P + bone))


func _gr(bone: String) -> Transform3D:
	return skel.get_bone_global_rest(skel.find_bone(P + bone))


## Every bone back to rest first (Standard §10: Godot drops tracks that only hold the rest pose).
func _pose(c: String, t: float, reset := true) -> void:
	if reset:
		skel.reset_bone_poses()
	clip = c
	player.play(c, 0.0)
	player.seek(t, true)
	player.advance(0)


func _rots() -> Array:
	var r := []
	for i in skel.get_bone_count():
		r.append(skel.get_bone_global_pose(i).basis.get_rotation_quaternion())
	return r


func _frames(c: String) -> int:
	return int(player.get_animation(c).length * FPS)


# ---- rig and clips ---------------------------------------------------------------------------------------------------
func _check_rig() -> void:
	var names := []
	for i in skel.get_bone_count():
		names.append(skel.get_bone_name(i))
	_check("rig: 28 bones mixamorig_*", names.size() == 28 and names.all(func(n): return n.begins_with(P)), "%d bones" % names.size())
	for side in [["Left", Vector3.RIGHT], ["Right", Vector3.LEFT]]:
		var d: Vector3 = (_gr(side[0] + "Hand").origin - _gr(side[0] + "Arm").origin).normalized()
		var ang := rad_to_deg(d.angle_to(side[1]))
		_check("rest: %s arm horizontal (T-pose)" % side[0], ang < 3.0, "%.2f° from the horizontal" % ang)
	var top := _gr("HeadTop_End").origin.y
	_check("rest: height 1.70–1.85 m, metres", top > 1.70 and top < 1.85, "head top %.3f m" % top)
	var shapes := []
	for i in mesh.mesh.get_blend_shape_count():
		shapes.append(mesh.mesh.get_blend_shape_name(i))
	_check("mesh: grip morphs", shapes.has("Grip_Left") and shapes.has("Grip_Right"), str(shapes))


## lusitanian_heavy/validate.gd _check_clips, same limits: feet on the ground, loop seams < 12°.
func _check_clips() -> void:
	var have := player.get_animation_list()
	_check("clips: all %d present" % CLIPS.size(), CLIPS.all(func(c): return have.has(c)), str(have))
	for c: String in CLIPS:
		var anim := player.get_animation(c)
		var lo := 1e9
		var start := Vector3.ZERO
		var end := Vector3.ZERO
		for f in _frames(c) + 1:
			_pose(c, min(f / FPS, anim.length))
			for side in ["Left", "Right"]:
				for b in [side + "Foot", side + "ToeBase", side + "Toe_End"]:
					lo = min(lo, _g(b).origin.y)
			if f == 0:
				start = _g("Hips").origin
			end = _g("Hips").origin
		var travel := Vector2(end.x - start.x, end.z - start.z).length()
		_check("%s: feet on the ground" % c, lo > -0.06 and lo < 0.08, "lowest foot point %.3f m; hips travel %.2f m in %.2f s" % [lo, travel, anim.length])
		if c in LOOPS:
			_pose(c, 0.0)
			var a := _rots()
			_pose(c, anim.length)
			var b := _rots()
			var worst := 0.0
			for i in a.size():
				worst = max(worst, rad_to_deg(a[i].angle_to(b[i])))
			_check("%s: loops cleanly" % c, worst < 12.0, "worst bone first/last gap %.1f° (12)" % worst)
	var phases: Dictionary = meta["attack_phases"]
	for c: String in ["VIR_cut", "VIR_thrust", "VIR_throw", "VIR_block"]:
		_check("%s: phases in the manifest" % c, phases.has(c) and phases[c].size() >= 3, str(phases.get(c, {})))


## Standard §9: an IK roll jump shows as a bone speed inside one clip (V1.1's cut reached 9146 °/s). The limit is the
## transitions' floor, 1500 °/s, for the relaxed clips and 2500 °/s for the strikes (the LH V1.5 cut peaks near it).
func _peak(c: String) -> Array:
	var anim := player.get_animation(c)
	_pose(c, 0.0)
	var prev := _rots()
	var worst := 0.0
	var bone := ""
	for f in range(1, _frames(c) + 1):
		_pose(c, min(f / FPS, anim.length))
		var cur := _rots()
		for i in cur.size():
			var sp := rad_to_deg(prev[i].angle_to(cur[i])) * FPS
			if sp > worst:
				worst = sp
				bone = skel.get_bone_name(i).trim_prefix(P)
		prev = cur
	return [worst, bone]


var peaks := {}
func _check_speed() -> void:
	for c: String in CLIPS:
		peaks[c] = _peak(c)
		var lim := 2500.0 if c in ["VIR_cut", "VIR_thrust", "VIR_throw", "VIR_block"] else 1500.0
		metrics["peak/" + c] = snappedf(peaks[c][0], 1.0)
		_check("%s: no bone jump" % c, peaks[c][0] <= lim, "peak bone speed %.0f °/s (%s), limit %.0f" % [peaks[c][0], peaks[c][1], lim])


## lusitanian_heavy/validate.gd _check_transitions, same criterion: max(1.25 × the clips' own peak, 1500 °/s); hips ≤ 0.12 m.
func _check_transitions() -> void:
	for pr: Array in PAIRS:
		var own: float = max(peaks[pr[0]][0], peaks[pr[1]][0])
		_pose(pr[0], player.get_animation(pr[0]).length * (1.0 if pr[0] in ["VIR_throw", "VIR_reload", "VIR_draw", "VIR_cut", "VIR_thrust", "VIR_block"] else 0.6))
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
		_check("transition %s → %s (%.2f s blend)" % pr, worst <= max(own * 1.25, 1500.0),
			"peak bone speed %.0f °/s in the blend (%s), %.0f °/s inside the clips" % [worst, bone, own])
		_pose(pr[1], 0.0)
		var jump := Vector2(_g("Hips").origin.x - h0.x, _g("Hips").origin.z - h0.z).length()
		_check("transition %s → %s: hips slide" % [pr[0], pr[1]], jump <= 0.12, "hips move %.3f m through the blend" % jump)


# ---- arms and wrists (lusitanian_heavy/validate.gd, unchanged) ---------------------------------------------------------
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


## LH _check_arms limits: elevation ≤ 95° (130 overhand), elbow 5–150°, abduction ≤ 40° with the elbow bent past 45°,
## shrug -25..+10°, protraction ≤ 30°.
func _check_arms() -> void:
	for c: String in CLIPS:
		var anim := player.get_animation(c)
		var r := {}
		for side in ["Left", "Right"]:
			r[side] = [0.0, 999.0, 0.0, -90.0, -90.0, 90.0, 0.0]
		for f in _frames(c) + 1:
			_pose(c, min(f / FPS, anim.length))
			for side: String in r:
				var a := _arm_shape(side)
				var w: Array = r[side]
				r[side] = [maxf(w[0], a[0]), minf(w[1], a[1]), maxf(w[2], a[1]), maxf(w[3], a[2] if a[1] > 45.0 else -90.0),
					maxf(w[4], a[3]), minf(w[5], a[3]), maxf(w[6], absf(a[4]))]
		var top := 130.0 if c in OVERHAND else 95.0
		for side: String in r:
			var a: Array = r[side]
			_check("%s: %s shoulder and arm natural" % [c, side.to_lower()],
				a[0] <= top and a[1] >= 5.0 and a[2] <= 150.0 and a[3] <= 40.0 and a[4] <= 10.0 and a[5] >= -25.0 and a[6] <= 30.0,
				"elevation ≤ %.1f° (%d), elbow %.1f–%.1f° (5–150), abduction bent ≤ %.1f° (40), shrug %.1f..%.1f° (-25..+10), protraction ≤ %.1f° (30)"
				% [a[0], top, a[1], a[2], a[3], a[5], a[4], a[6]])


## LH _check_wrists, same limits, on the frames where the hand holds something (Standard §12: a hand only closes on
## what it holds; an empty hand is the source clip's own).
func _check_wrists() -> void:
	for c: String in CLIPS:
		var anim := player.get_animation(c)
		for side in ["Right", "Left"]:
			var m := {"flex": -INF, "ext": -INF, "ulnar": -INF, "radial": -INF, "pron": -INF, "sup": -INF, "step": 0.0}
			var prev := NAN
			var held := 0
			var measured := 0
			for f in int(anim.length * 30.0 + 1e-4) + 1:
				var t := minf(f / 30.0, anim.length)
				_pose(c, t)
				if not _carriers(t).values().has(side.left(1)):
					prev = NAN
					continue
				held += 1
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
			if held == 0:
				continue
			var ok := measured > 0
			for k: String in WRIST:
				ok = ok and (m[k] <= WRIST[k] or (measured == 0 and k in ["pron", "sup"]))
			metrics["wrist/%s/%s" % [c, side]] = m.keys().reduce(func(d, k): d[k] = snappedf(m[k], 0.1); return d, {"held_frames": held, "roll_frames": measured})
			_check("%s: %s wrist and forearm inside anatomy" % [c, side.to_lower()], ok,
				"flexion %.1f° (50), extension %.1f° (45), ulnar %.1f° (32), radial %.1f° (15), pronation %.1f° (75), supination %.1f° (80), step %.1f°/frame (12); %d held frames, roll in %d"
				% [m["flex"], m["ext"], m["ulnar"], m["radial"], m["pron"], m["sup"], m["step"], held, measured])


# ---- equipment ---------------------------------------------------------------------------------------------------------
func _m(a: Array) -> Transform3D:
	return Transform3D(Basis(Vector3(a[0], a[1], a[2]), Vector3(a[3], a[4], a[5]), Vector3(a[6], a[7], a[8])), Vector3(a[9], a[10], a[11]))


func _socket(name: String) -> Transform3D:
	var s: Dictionary = sockets[name]
	var r: Array = s["model_rest_gltf"]
	var rest := Transform3D(Basis(Vector3(r[0][0], r[1][0], r[2][0]), Vector3(r[0][1], r[1][1], r[2][1]), Vector3(r[0][2], r[1][2], r[2][2])), Vector3(r[0][3], r[1][3], r[2][3]))
	var b := skel.find_bone(s["bone"])
	return skel.get_bone_global_pose(b) * skel.get_bone_global_rest(b).affine_inverse() * rest


func _carriers(t: float) -> Dictionary:
	var kit: Dictionary = meta["kit"][clip]
	var c := {"javelin": "", "javelin_spare": "", "caetra": "", "falcata": ""}
	if kit.get("R", "none") != "none": c[kit["R"]] = "R"
	if kit.get("L", "none") != "none" and c.has(kit["L"]): c[kit["L"]] = "L"
	if kit.get("back", "") == "caetra": c["caetra"] = "back"
	if kit.get("hip", "") == "falcata": c["falcata"] = "hip"
	for e: Array in meta["events"].get(clip, {}).get("carriers", []):
		if t >= float(e[0]):
			c[e[1]] = e[2]
	return c


func _path(name: String, t: float) -> Variant:
	var ip: Dictionary = meta["item_paths"].get(clip, {})
	if not ip.get("paths", {}).has(name):
		return null
	var times: Array = ip["times"]
	return _m(ip["paths"][name][clampi(roundi(t / float(times[-1]) * (times.size() - 1)), 0, times.size() - 1)])


## Each carried item's transform now (the review scene's placement: keyed path, socket or hold).
func _items(t: float) -> Dictionary:
	var out := {}
	var c := _carriers(t)
	var holds: Dictionary = meta["clip_holds"][clip]
	for n: String in c:
		var who: String = c[n]
		if who == "" or who == "released":
			continue
		var p: Variant = _path(n, t)
		if p != null:
			out[n] = p
		elif who == "back":
			out[n] = _socket("caetra_back")
		elif who == "hip":
			out[n] = _socket("scabbard")
		else:
			var h: Dictionary = meta["holds"][holds["Right" if who == "R" else "Left"]]
			out[n] = skel.get_bone_global_pose(skel.find_bone(h["bone"])) * _m(h["item_in_hand"])
	return out


func _seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var t: float = clamp((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## Capsules between joints (lusitanian_heavy/validate.gd _body_clearance): torso, head, upper legs; the arms for the
## board on the back. Returns [clearance m, capsule].
func _clear(points: Array, caps: Array) -> Array:
	var best := [1e9, ""]
	for p: Vector3 in points:
		for c: Array in caps:
			var d: float = _seg_dist(p, _g(c[0]).origin, _g(c[1]).origin) - c[2]
			if d < best[0]:
				best = [d, c[0]]
	return best


const BODY := [["Hips", "Spine2", 0.17], ["Spine2", "Neck", 0.16], ["Head", "HeadTop_End", 0.11],
	["LeftUpLeg", "LeftLeg", 0.085], ["RightUpLeg", "RightLeg", 0.085]]
## the board on the back hangs 1 cm off the skin (build_kit.py), inside the torso capsule: there only the head, the
## arms and the thighs can reach it
const BACK := [["Head", "HeadTop_End", 0.11], ["LeftArm", "LeftForeArm", 0.055], ["RightArm", "RightForeArm", 0.055],
	["LeftForeArm", "LeftHand", 0.045], ["RightForeArm", "RightHand", 0.045]]
## the scabbard hangs at the hip, inside the hips capsule: only the thighs can reach it
const THIGHS := [["LeftUpLeg", "LeftLeg", 0.085], ["RightUpLeg", "RightLeg", 0.085]]


func _points(n: String, x: Transform3D) -> Array:
	match n:
		"falcata":
			return [0.2, 0.35, 0.5, 0.64].map(func(z): return x * Vector3(0, 0.09, z))
		"caetra":
			var pts := [x * Vector3(0, 0, 0.04)]
			for k in 8:
				pts.append(x * Vector3(cos(k * TAU / 8) * 0.27, sin(k * TAU / 8) * 0.27, 0))
			return pts
	var pts := []  # javelins: the shaft every 2.5 cm, butt to point
	for k in int((JAV.y - JAV.x) / 0.025) + 1:
		pts.append(x * Vector3(0, 0, JAV.x + k * 0.025))
	return pts


## Standard §11: each item against the body capsules, -1.5 cm tolerance, at most 5 % of the frames below it; the
## javelin butts above the ground.
func _check_equipment() -> void:
	for c: String in CLIPS:
		var anim := player.get_animation(c)
		var worst := {}
		var bad := {}
		var ground := 9.0
		var n := _frames(c) + 1
		for f in n:
			var t := minf(f / FPS, anim.length)
			_pose(c, t)
			var car := _carriers(t)
			var its := _items(t)
			for k: String in its:
				var caps: Array = BACK if car[k] == "back" else BODY
				if k == "falcata" and car[k] == "hip":
					continue  # sheathed: the scabbard's check below
				# the item in the hand that holds it is allowed to touch that hand's own forearm: not in BODY
				var r := _clear(_points(k, its[k]), caps)
				if not worst.has(k) or r[0] < worst[k][0]:
					worst[k] = [r[0], r[1], t]
				bad[k] = bad.get(k, 0) + int(r[0] < -0.015)
				if k.begins_with("javelin"):
					ground = minf(ground, (its[k] * Vector3(0, 0, JAV.x)).y)
			if meta["kit"][c].get("hip", "") != "":  # the scabbard (with or without the falcata) against the thighs
				var sx := _socket("scabbard")
				var r := _clear([0.1, 0.25, 0.4, 0.55].map(func(z): return sx * Vector3(0, 0.07, z)), THIGHS)
				if not worst.has("scabbard") or r[0] < worst["scabbard"][0]:
					worst["scabbard"] = [r[0], r[1], t]
				bad["scabbard"] = bad.get("scabbard", 0) + int(r[0] < -0.015)
		for k: String in worst:
			metrics["clear/%s/%s" % [c, k]] = snappedf(worst[k][0], 0.001)
			_check("%s: %s clear of the body" % [c, k], bad[k] <= n * 0.05,
				"min clearance %.3f m (%s, t %.2f s); frames below -1.5 cm: %d of %d (5 %% allowed)" % [worst[k][0], worst[k][1], worst[k][2], bad[k], n])
		if ground < 9.0:
			_check("%s: javelin butts above the ground" % c, ground > 0.0, "lowest butt %.3f m" % ground)


## The draw's hand-overs: while a hand carries an item, the exported hand bone stays on the keyed hand the cook aimed
## at (its "<side>_target" path: the hold on the grip or on the rim): ≤ 1 cm and ≤ 5°.
func _check_contact() -> void:
	for c: String in CLIPS:
		var ip: Dictionary = meta["item_paths"].get(c, {})
		if not ip.get("paths", {}).has("Left_target") and not ip.get("paths", {}).has("Right_target"):
			continue
		var anim := player.get_animation(c)
		var worst := [0.0, 0.0, "", 0.0]
		var n := 0
		for f in _frames(c) + 1:
			var t := minf(f / FPS, anim.length)
			_pose(c, t)
			var car := _carriers(t)
			for side: String in ["Left", "Right"]:
				var want: Variant = _path(side + "_target", t)
				if want == null or not car.values().has(side.left(1)):
					continue
				var got := _g(side + "Hand")
				var d := got.origin.distance_to((want as Transform3D).origin)
				var ang := rad_to_deg(got.basis.get_rotation_quaternion().angle_to((want as Transform3D).basis.get_rotation_quaternion()))
				n += 1
				if d > worst[0] or ang > worst[1]:
					worst = [maxf(d, worst[0]), maxf(ang, worst[1]), side.to_lower() + " hand", t]
		_check("%s: hands on the items they carry" % c, n > 0 and worst[0] <= 0.01 and worst[1] <= 5.0,
			"worst %.1f mm, %.1f° (%s, t %.2f s) over %d samples" % [worst[0] * 1000.0, worst[1], worst[2], worst[3], n])
