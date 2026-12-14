extends Node3D
## Viriato V1 review scene (experimental, NOT wired into the battle): Viriato alone on a patch of the game's ground
## under the game's morning light, with both loadouts, every cooked clip and the kit carried as the cook carried it.
## Optional comparison: the Lusitanian Heavy V1.5 and the Lusitanian Light beside him, when their local files exist.
##
## Files (private, gitignored; restore_assets.py / the sentinel-assets checkout):
##   character_integration/local/sentinel-assets/viriato_v1/runtime/  viriato_v1.glb, viriato_v1_meta.json,
##   viriato_scabbard.glb, LUS-EQ-005_javelin.glb, viriato_kit_sockets.json
## The caetra and the falcata are the public kit's (assets/kit/models).
##
## Keys: 1-9, 0, -, =, Backspace the clips in CLIPS order; Space pause; Left/Right orbit; Up/Down zoom; C compare;
## F the clip's first frame. Command line (godot --path . res://character_integration/viriato_review/viriato_review.tscn
## -- [--clip=VIR_throw] [--compare] [--cap=<abs dir> --cap-clips=a,b --cap-view=34|front|side|back|wide]):
## with --cap it plays each listed clip once (loops twice), saves every frame as PNG and quits.

const RUNTIME := "res://character_integration/local/sentinel-assets/viriato_v1/runtime/"
const KIT := "res://assets/kit/models/"
const CLIPS := ["VIR_idle", "VIR_walk", "VIR_run", "VIR_throw", "VIR_reload", "VIR_draw", "VIR_idle_melee",
	"VIR_walk_melee", "VIR_run_melee", "VIR_guard", "VIR_block", "VIR_cut", "VIR_thrust"]
## Loop speeds on the ground (m/s): the review plays gaits in place, the speeds are for the contract and the GIFs.
const VIEWS := {"34": [0.65, 0.12, 3.4], "front": [0.0, 0.10, 3.2], "side": [1.5708, 0.10, 3.2], "back": [3.1416, 0.12, 3.2],
	"wide": [0.55, 0.16, 6.5], "close": [0.45, 0.08, 1.9]}

var meta: Dictionary
var sockets: Dictionary
var viriato: Node3D
var skel: Skeleton3D
var player: AnimationPlayer
var mesh: MeshInstance3D
var items := {}  # name -> Node3D under the skeleton (skeleton space)
var clip := "VIR_idle"
var cam: Camera3D
var yaw := 0.65
var pitch := 0.12
var dist := 3.4
var paused := false
var label: Label
var flight: Node3D  # the thrown javelin
var flight_v := Vector3.ZERO
var cap_dir := ""
var cap_clips: Array = []
var compare := false
var others: Array[Node3D] = []


func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_build_world()
	meta = JSON.parse_string(FileAccess.get_file_as_string(RUNTIME + "viriato_v1_meta.json"))
	sockets = JSON.parse_string(FileAccess.get_file_as_string(RUNTIME + "viriato_kit_sockets.json"))["sockets"]
	viriato = _glb(RUNTIME + "viriato_v1.glb")
	add_child(viriato)
	skel = viriato.find_children("*", "Skeleton3D", true, false)[0]
	player = viriato.find_children("*", "AnimationPlayer", true, false)[0]
	mesh = viriato.find_children("*", "MeshInstance3D", true, false)[0]
	for n in ["caetra", "falcata"]:
		items[n] = _item(KIT + n + ".glb")
	items["scabbard"] = _item(RUNTIME + "viriato_scabbard.glb")
	items["javelin"] = _item(RUNTIME + "LUS-EQ-005_javelin.glb")
	items["javelin_spare"] = _item(RUNTIME + "LUS-EQ-005_javelin.glb")
	flight = _glb(RUNTIME + "LUS-EQ-005_javelin.glb")
	flight.visible = false
	add_child(flight)
	label = Label.new()
	label.position = Vector2(16, 12)
	label.add_theme_font_size_override("font_size", 18)
	var ui := CanvasLayer.new()
	ui.add_child(label)
	add_child(ui)
	if args.has("compare"):
		_set_compare(true)
	if args.has("cap"):
		cap_dir = args["cap"]
		cap_clips = String(args.get("cap-clips", ",".join(CLIPS))).split(",")
		label.visible = bool(int(args.get("cap-label", "1")))
		var v: Array = VIEWS[args.get("cap-view", "34")]
		yaw = v[0]; pitch = v[1]; dist = v[2]
		_capture.call_deferred()
	else:
		_play(args.get("clip", clip))


func _glb(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_file(ProjectSettings.globalize_path(path), st)
	assert(err == OK, "cannot read " + path)
	return doc.generate_scene(st)


func _item(path: String) -> Node3D:
	var n := _glb(path)
	skel.add_child(n)  # skeleton space, as the cook's transforms
	return n


## Ground, sky and sun as scripts/atmosphere.gd sets them (morning light, AgX), without the valley and its mist.
func _build_world() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.26, 0.42, 0.68)
	sky_mat.sky_horizon_color = Color(0.80, 0.78, 0.74)
	sky_mat.sky_curve = 0.12
	sky_mat.ground_bottom_color = Color(0.20, 0.19, 0.16)
	sky_mat.ground_horizon_color = Color(0.70, 0.68, 0.62)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ssao_enabled = true
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.10
	env.adjustment_saturation = 1.06
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-32.0, 62.0, 0.0)  # the game's sun, higher so the face reads in the review
	sun.light_color = Color(1.0, 0.86, 0.68)
	sun.light_energy = 2.2
	sun.shadow_enabled = true
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20.0, -130.0, 0.0)
	fill.light_color = Color(0.70, 0.78, 0.92)
	fill.light_energy = 0.35
	add_child(fill)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.36, 0.34, 0.25)
	gm.roughness = 0.95
	ground.material_override = gm
	add_child(ground)
	cam = Camera3D.new()
	cam.fov = 34.0
	add_child(cam)


func _set_compare(on: bool) -> void:
	compare = on
	for o in others:
		o.queue_free()
	others.clear()
	if not on:
		return
	# the other two Lusitanians, as their own files carry them (no kit: bodies and clips only), 1.3 m either side
	for spec in [["res://character_integration/local/sentinel-assets/lusitanian_heavy_v1_5/runtime/lusitanian_heavy_v1_5.glb", -1.3],
			["res://character_integration/local/humanoids/lusitan_light_v1_smooth_grip.glb", 1.3]]:
		if not FileAccess.file_exists(spec[0]):
			push_warning("comparison body missing: " + spec[0])
			continue
		var o := _glb(spec[0])
		o.position.x = spec[1]
		add_child(o)
		others.append(o)


func _play(name: String) -> void:
	clip = name
	player.play(name, 0.0)
	player.seek(0.0, true)
	flight.visible = false
	for o in others:
		var p: AnimationPlayer = o.find_children("*", "AnimationPlayer", true, false)[0]
		var want := _peer_clip(p, name)
		if want != "":
			p.play(want)
			p.speed_scale = 1.0
		else:  # no such clip in that file (the Lusitanian Light has no idle or guard): its walk's first frame, held
			for n in p.get_animation_list():
				if String(n).to_lower().contains("walk"):
					p.play(n)
					p.seek(0.0, true)
					p.speed_scale = 0.0
					break


## The comparison bodies play their nearest clip: idle, walk, run, guard, block or an attack.
func _peer_clip(p: AnimationPlayer, name: String) -> String:
	var kind := "idle"
	for k in ["walk", "run", "guard", "block"]:
		if name.contains(k):
			kind = k
	if name in ["VIR_cut", "VIR_thrust", "VIR_throw"]:
		kind = "attack"
	for n in p.get_animation_list():
		var low := String(n).to_lower()
		if low.contains(kind) or (kind == "attack" and low.contains("slash")):
			return n
	return ""


func _unhandled_input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed):
		return
	var keys := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0, KEY_MINUS, KEY_EQUAL, KEY_BACKSPACE]
	var i := keys.find(e.keycode)
	if i >= 0:
		_play(CLIPS[i])
	match e.keycode:
		KEY_SPACE: paused = not paused; player.speed_scale = 0.0 if paused else 1.0
		KEY_LEFT: yaw -= 0.25
		KEY_RIGHT: yaw += 0.25
		KEY_UP: dist = maxf(1.2, dist - 0.4)
		KEY_DOWN: dist += 0.4
		KEY_C: _set_compare(not compare)
		KEY_F: player.seek(0.0, true)


func _process(_dt: float) -> void:
	_place_kit()
	_fly(_dt)
	var focus := Vector3(0.0, 1.05, 0.0)
	cam.position = focus + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	cam.look_at(focus)
	label.text = "%s  %.2f / %.2f s   [1-9 0 - = ⌫ clips, C compare, Space pause]" % [clip, player.current_animation_position, player.current_animation_length]


func _m(a: Array) -> Transform3D:
	return Transform3D(Basis(Vector3(a[0], a[1], a[2]), Vector3(a[3], a[4], a[5]), Vector3(a[6], a[7], a[8])), Vector3(a[9], a[10], a[11]))


func _rest_socket(name: String) -> Transform3D:
	var s: Dictionary = sockets[name]
	var r: Array = s["model_rest_gltf"]
	var rest := Transform3D(Basis(Vector3(r[0][0], r[1][0], r[2][0]), Vector3(r[0][1], r[1][1], r[2][1]), Vector3(r[0][2], r[1][2], r[2][2])), Vector3(r[0][3], r[1][3], r[2][3]))
	var b := skel.find_bone(s["bone"])
	return skel.get_bone_global_pose(b) * skel.get_bone_global_rest(b).affine_inverse() * rest


func _in_hand(hold: String) -> Transform3D:
	var h: Dictionary = meta["holds"][hold]
	return skel.get_bone_global_pose(skel.find_bone(h["bone"])) * _m(h["item_in_hand"])


## Who carries what now: the clip's kit, changed by its carrier events up to now.
func _carriers(t: float) -> Dictionary:
	var kit: Dictionary = meta["kit"][clip].duplicate()
	var c := {"javelin": "", "javelin_spare": "", "caetra": "", "falcata": ""}
	if kit.get("R", "none") != "none": c[kit["R"]] = "R"
	if kit.get("L", "none") != "none" and c.has(kit["L"]): c[kit["L"]] = "L"
	if kit.get("back", "") == "caetra": c["caetra"] = "back"
	if kit.get("hip", "") == "falcata": c["falcata"] = "hip"
	for e: Array in meta["events"].get(clip, {}).get("carriers", []):
		if t >= float(e[0]):
			c[e[1]] = e[2]
	return c


func _place_kit() -> void:
	var t := player.current_animation_position
	var c := _carriers(t)
	var holds: Dictionary = meta["clip_holds"][clip]
	var paths: Dictionary = meta["item_paths"].get(clip, {}).get("paths", {})
	var times: Array = meta["item_paths"].get(clip, {}).get("times", [])
	var fi := 0
	if not times.is_empty():
		fi = clampi(roundi(t / float(times[-1]) * (times.size() - 1)), 0, times.size() - 1)
	items["scabbard"].transform = _rest_socket("scabbard")
	var grip := {"Left": 0.25, "Right": 0.25}
	for n: String in c:
		var node: Node3D = items[n]
		var who: String = c[n]
		node.visible = who != "" and who != "released"
		if not node.visible:
			continue
		if paths.has(n):  # keyed path (the draw's hand-overs)
			node.transform = _m(paths[n][fi])
		elif who == "back":
			node.transform = _rest_socket("caetra_back")
		elif who == "hip":
			node.transform = _rest_socket("scabbard")
		else:
			var side := "Right" if who == "R" else "Left"
			node.transform = _in_hand(holds[side])
		if who in ["R", "L"]:
			grip["Right" if who == "R" else "Left"] = 1.0
	for side: String in grip:
		var i := mesh.find_blend_shape_by_name("Grip_" + side)
		if i >= 0:
			mesh.set_blend_shape_value(i, grip[side])
	var rel: float = meta["events"].get(clip, {}).get("events", {}).get("release", -1.0)
	if rel >= 0.0 and t >= rel and not flight.visible and t < rel + 0.1:
		flight.visible = true
		flight.global_transform = skel.global_transform * _in_hand(holds["Right"])
		flight_v = flight.global_transform.basis.z.normalized() * 19.0


func _fly(dt: float) -> void:
	if not flight.visible:
		return
	flight_v += Vector3(0.0, -9.8, 0.0) * dt
	var p := flight.global_position + flight_v * dt
	if p.y < 0.05:
		return
	flight.look_at_from_position(p, p + flight_v)
	flight.rotate_object_local(Vector3.UP, PI)  # look_at points -Z; the javelin's point is +Z


func _capture() -> void:
	var n := 0
	player.speed_scale = 0.0  # every frame is seeked
	for name: String in cap_clips:
		_play(name)
		var length := player.get_animation(name).length
		var loops := 2 if player.get_animation(name).loop_mode != Animation.LOOP_NONE else 1
		var frames := ceili(length * loops * 30.0)
		for f in frames:
			player.seek(minf(f / 30.0, length * loops) if loops == 1 else fmod(f / 30.0, length), true)
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s_%04d.png" % [cap_dir, name, f])
			n += 1
	print("CAPTURED ", n, " frames to ", cap_dir)
	get_tree().quit()
