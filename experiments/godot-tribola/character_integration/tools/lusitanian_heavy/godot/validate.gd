extends SceneTree
## Lusitanian Heavy V1 validation in Godot 4.7: rig, clips, feet, loops, transitions, grips and equipment clearance.
## Optional capture mode renders review frames (needs a display: run under xvfb-run with --rendering-driver opengl3).
##
## usage: godot --path <this folder> -s validate.gd -- --glb <character.glb> --kit <kit models dir>
##        [--grip-left x,y,z] [--grip-right x,y,z] [--report out.json] [--capture <frames dir>]

const CLIPS := ["LH_idle", "LH_walk", "LH_run", "LH_guard", "LH_block", "LH_attack", "LH_attack2"]
const LOOPS := ["LH_idle", "LH_walk", "LH_run", "LH_guard"]
const P := "mixamorig_"
const FPS := 60.0

var args := {}
var results := []
var fails := 0
var warns := 0
var skel: Skeleton3D
var player: AnimationPlayer
var mesh: MeshInstance3D
var model: Node3D
var items := {}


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
	var report := {"fails": fails, "warnings": warns, "checks": results}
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


## Observation that needs runtime work outside the character file (e.g. the V1.1 shield-carry IK); not a failure.
func _warn(name: String, detail: String) -> void:
	results.append({"check": name, "ok": null, "detail": detail})
	warns += 1
	print("WARN " + name + " — " + detail)


func _v(s: String) -> Vector3:
	var p := s.split(",")
	return Vector3(float(p[0]), float(p[1]), float(p[2]))


func _load() -> void:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_file(args["glb"], st)
	assert(err == OK, "cannot read " + args["glb"])
	model = doc.generate_scene(st)
	root.add_child(model)
	skel = model.find_children("*", "Skeleton3D", true, false)[0]
	player = model.find_children("*", "AnimationPlayer", true, false)[0]
	for m in model.find_children("*", "MeshInstance3D", true, false):
		if m.mesh and m.mesh.get_blend_shape_count() > 0:
			mesh = m


func _g(bone: String) -> Transform3D:
	return skel.get_bone_global_pose(skel.find_bone(P + bone))


func _gr(bone: String) -> Transform3D:
	return skel.get_bone_global_rest(skel.find_bone(P + bone))


func _pose(clip: String, t: float) -> void:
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
	_check("clips: all 7 present", CLIPS.all(func(c): return have.has(c)), str(have))
	for clip in CLIPS:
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
		if clip in LOOPS:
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


## Crossfades between the states the battle uses; reports the fastest bone rotation during each 0.2 s blend,
## against the fastest inside the two clips themselves (a pop shows as a blend much faster than either clip).
func _check_transitions() -> void:
	# [from, to, blend s]: relaxed <-> combat stance needs a longer blend; a block must start fast
	var pairs := [["LH_idle", "LH_walk", 0.25], ["LH_walk", "LH_run", 0.2], ["LH_run", "LH_walk", 0.2],
		["LH_idle", "LH_guard", 0.4], ["LH_guard", "LH_idle", 0.4], ["LH_guard", "LH_attack", 0.15],
		["LH_attack", "LH_guard", 0.3], ["LH_guard", "LH_block", 0.12], ["LH_block", "LH_guard", 0.25],
		["LH_guard", "LH_attack2", 0.15], ["LH_attack2", "LH_guard", 0.3], ["LH_walk", "LH_guard", 0.3]]
	for pr in pairs:
		var own: float = max(_peak(pr[0], 0.0, player.get_animation(pr[0]).length), _peak(pr[1], 0.0, player.get_animation(pr[1]).length))
		player.play(pr[0], 0.0)
		player.seek(player.get_animation(pr[0]).length * 0.6, true)
		player.advance(0)
		player.play(pr[1], pr[2])
		var prev := _rots()
		var worst := 0.0
		for f in int((pr[2] + 0.1) * FPS):
			player.advance(1.0 / FPS)
			var cur := _rots()
			for i in cur.size():
				worst = max(worst, rad_to_deg(prev[i].angle_to(cur[i])) * FPS)
			prev = cur
		# a pop = a bone turning faster than both clips do and than 25° per frame at 60 fps
		_check("transition %s → %s (%.2f s blend)" % pr, worst <= max(own * 1.25, 1500.0),
			"peak bone speed %.0f °/s in the blend, %.0f °/s inside the clips" % [worst, own])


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
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	doc.append_from_file(args["kit"].path_join(file), st)
	return doc.generate_scene(st)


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
	var gl := _v(args.get("grip-left", "0.8069,1.3667,-0.0352"))
	var grr := _v(args.get("grip-right", "-0.8121,1.3607,-0.0641"))
	# falcata: grip at origin, blade +Z forward; pommel hook (+Y) over the fingers, which wrap under the handle
	# --blade-flip: blade on the little-finger side (reverse grip) instead of the thumb side
	var fb := Basis(Vector3.FORWARD, PI) if args.get("blade-flip", "0") == "0" else Basis(Vector3.UP, PI)
	items["falcata"] = _attach("RightHand", _item("falcata.glb"), Transform3D(fb, grr))
	items["spear"] = _attach("RightHand", _item("spear.glb"), Transform3D(Basis(), grr))
	# caetra: handle along its X at z = -0.06, face +Z; handle -> fist axis (Z), face -> along the forearm (+X)
	var b := Basis(Vector3(0, 0, 1), Vector3(0, -1, 0), Vector3(1, 0, 0))
	items["caetra"] = _attach("LeftHand", _item("caetra.glb"), Transform3D(b, gl - b * Vector3(0, 0, -0.06)))
	for i in mesh.mesh.get_blend_shape_count():
		if mesh.mesh.get_blend_shape_name(i).begins_with("Grip_"):
			mesh.set_blend_shape_value(i, 1.0)
	items["spear"].visible = false


func _seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var t: float = clamp((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## Body as capsules between joints (radius in m), as in test_roman_light.gd: torso, head, upper legs.
func _body_clearance(points: Array) -> float:
	var caps := [["Hips", "Spine2", 0.17], ["Spine2", "Neck", 0.16], ["Head", "HeadTop_End", 0.11],
		["LeftUpLeg", "LeftLeg", 0.085], ["RightUpLeg", "RightLeg", 0.085]]
	var best := 1e9
	for p in points:
		for c in caps:
			best = min(best, _seg_dist(p, _g(c[0]).origin, _g(c[1]).origin) - c[2])
	return best


func _blade_points() -> Array:
	var x: Transform3D = skel.global_transform.affine_inverse() * items["falcata"].global_transform
	return [0.2, 0.35, 0.5, 0.64].map(func(z): return x * Vector3(0, 0.09, z))


func _shield_points() -> Array:
	var x: Transform3D = skel.global_transform.affine_inverse() * items["caetra"].global_transform
	var pts := [x * Vector3(0, 0, 0.04)]
	for k in 8:
		var a := k * TAU / 8
		pts.append(x * Vector3(cos(a) * 0.27, sin(a) * 0.27, 0))
	return pts


func _check_equipment() -> void:
	var hand := _gr("RightHand")
	_pose("LH_guard", 0.0)
	var tip: Vector3 = (skel.global_transform.affine_inverse() * items["falcata"].global_transform) * Vector3(0, 0, 0.64)
	var fwd := tip - _g("RightHand").origin
	_check("falcata: blade forward in guard", fwd.z > 0.2, "tip %.2f m ahead of the hand" % fwd.z)
	for clip in ["LH_idle", "LH_walk", "LH_run", "LH_guard", "LH_block", "LH_attack", "LH_attack2"]:
		var anim := player.get_animation(clip)
		var blade := 1e9
		var shield := 1e9
		var bad_b := 0
		var bad_s := 0
		var n := int(anim.length * FPS)
		for f in n + 1:
			_pose(clip, min(f / FPS, anim.length))
			var cb := _body_clearance(_blade_points())
			var cs := _body_clearance(_shield_points())
			blade = min(blade, cb)
			shield = min(shield, cs)
			bad_b += int(cb < -0.015)
			bad_s += int(cs < -0.015)
		var frac := float(bad_b) / (n + 1)
		var det := "min clearance blade %.3f m, caetra %.3f m; frames below -1.5 cm: blade %d, caetra %d of %d" % [blade, shield, bad_b, bad_s, n + 1]
		if clip in ["LH_guard", "LH_block", "LH_attack", "LH_attack2"]:
			_check("%s: falcata clear of the body" % clip, frac <= 0.05, det)
		else:
			_warn("%s: falcata carry" % clip, det + " (relaxed carry: V1.1 _turn_fist / carry_right)")
		if bad_s > (n + 1) * 0.05:
			_warn("%s: caetra placement" % clip, "static hand socket; the V1.1 shield-carry IK (_carry_parma with caetra values) places it per state")
	# spear in the relaxed states, carried upright is a battle-side pose; here: clear of head and legs while walking
	items["falcata"].visible = false
	items["spear"].visible = true
	var worst := 1e9
	for clip in ["LH_idle", "LH_walk", "LH_guard"]:
		var anim := player.get_animation(clip)
		for f in int(anim.length * 20) + 1:
			_pose(clip, min(f / 20.0, anim.length))
			var x: Transform3D = skel.global_transform.affine_inverse() * items["spear"].global_transform
			worst = min(worst, _body_clearance([-0.8, -0.4, 0.4, 0.8, 1.2].map(func(z): return x * Vector3(0, 0, z))))
	_check("spear: shaft clear of the body (idle, walk, guard)", worst > -0.015, "min clearance %.3f m" % worst)
	items["spear"].visible = false
	items["falcata"].visible = true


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
	var views := {"front": 0.0, "three": 35.0, "side": 90.0, "back": 180.0}
	var plan: Array = [["LH_idle", "three"], ["LH_walk", "three"], ["LH_run", "side"], ["LH_guard", "three"],
		["LH_block", "three"], ["LH_attack", "three"], ["LH_attack2", "three"], ["rest", "front"], ["rest", "side"],
		["rest", "back"], ["LH_idle", "front"], ["spear", "three"]]
	for job in plan:
		var clip: String = job[0]
		var view: String = job[1]
		var fps := 20.0
		var length := 0.0
		items["spear"].visible = clip == "spear"
		items["falcata"].visible = clip != "spear" and clip != "rest"
		items["caetra"].visible = clip != "rest"
		for i in mesh.mesh.get_blend_shape_count():
			mesh.set_blend_shape_value(i, 0.0 if clip == "rest" else 1.0)
		var src := "LH_idle" if clip == "spear" else clip
		if clip == "rest":
			player.stop()
			skel.reset_bone_poses()
		else:
			length = player.get_animation(src).length
		var n := 1 if clip == "rest" else int(length * fps) + 1
		for f in n:
			if clip != "rest":
				_pose(src, min(f / fps, length))
			var hips := _g("Hips").origin
			var c := Vector3(hips.x, 0.95, hips.z)
			var yaw := deg_to_rad(views[view])
			cam.position = c + Vector3(sin(yaw), 0.05, cos(yaw)) * 5.2
			cam.look_at(c)
			await RenderingServer.frame_post_draw
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(dir.path_join("%s_%s_%03d.png" % [clip, view, f]))
	print("CAPTURED", dir)
