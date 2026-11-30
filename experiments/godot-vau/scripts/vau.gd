extends Node3D
## "O Vau" in Godot: the Three.js battlefield (terrain, vegetation, roundhouse, troops) rebuilt from an export of the
## existing game, with the replay of a deterministic battle from the real simulator. Standalone study; no game logic here.
## CLI (after `--`): preset=distante|intermedia|proxima  t=58  out=shot.png  bench=1  q=baixa|media|alta  res=1440x900

var data: VauData
var land: Landscape
var rig: CameraRig
var cam: Camera3D
var sun: DirectionalLight3D
var env: Environment
var troops: TroopsLayer
var hud: Label
var args := {}
var t_play := 0.0
var playing := false
var _keys_move := Vector2.ZERO
var load_ms := {}

static func parse_args() -> Dictionary:
	var out := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.split("=", true, 1)
		out[kv[0]] = kv[1] if kv.size() > 1 else "1"
	return out

func _ready() -> void:
	args = parse_args()
	var t0 := Time.get_ticks_msec()
	data = VauData.new()
	var t1 := Time.get_ticks_msec()
	_build_environment()
	land = Landscape.new(data)
	if args.get("q", "media") == "baixa": land.lod_near = 45.0
	elif args.get("q", "media") == "alta": land.lod_near = 110.0
	add_child(land); land.build()
	_build_roundhouse()
	var t2 := Time.get_ticks_msec()
	troops = TroopsLayer.new(data, land); add_child(troops); troops.build()
	var t3 := Time.get_ticks_msec()
	rig = CameraRig.new(Callable(land, "height_at"), float(data.m["terrain"]["w"]), float(data.m["terrain"]["h"]))
	cam = Camera3D.new(); cam.fov = CameraRig.FOV; cam.near = 0.3; cam.far = 1600.0; cam.current = true; add_child(cam)
	hud = Label.new(); var layer := CanvasLayer.new(); add_child(layer); layer.add_child(hud); hud.position = Vector2(12, 8)
	hud.visible = args.get("hud", "1") == "1" and not args.has("out") and not args.has("shots")
	load_ms = {"data": t1 - t0, "landscape": t2 - t1, "troops": t3 - t2}
	print("load_ms ", load_ms)
	var p: String = args.get("preset", "")
	if p != "":
		var pr: Dictionary = data.m["camera"]["presets"][p]
		rig.tx = pr["tx"]; rig.ty = pr["ty"]; rig.dist = pr["dist"]; rig.yaw = pr["yaw"]; rig.pitch = pr["pitch"]; rig.goal_dist = rig.dist
	else:
		rig.focus(float(data.m["def"]["ford"][0]) - 26.0, float(data.m["def"]["ford"][1]) - 10.0, 118.0)
		rig.yaw = 0.4; rig.pitch = 0.82
	t_play = float(args.get("t", "0"))
	troops.apply(t_play, 0.0, true)
	if args.has("shots"):
		_run_shots()
	elif args.has("out"):
		_shot_and_quit()
	else:
		playing = true

func _build_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR; env.background_color = Color("#cfd3c0")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(args.get("ambc", "#b4bcb8")); env.ambient_light_energy = float(args.get("amb", "1.2"))
	env.tonemap_mode = int(args.get("tm", "1")) as Environment.ToneMapper; env.tonemap_exposure = float(args.get("exp", "1.2"))
	env.adjustment_enabled = true; env.adjustment_saturation = float(args.get("sat", "0.65")); env.adjustment_contrast = float(args.get("con", "1.0"))
	env.fog_enabled = true; env.fog_mode = Environment.FOG_MODE_DEPTH; env.fog_light_color = Color("#cfd3c0")
	env.fog_depth_begin = 200.0; env.fog_depth_end = 760.0; env.fog_depth_curve = 1.0; env.fog_sun_scatter = 0.0
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	sun = DirectionalLight3D.new(); sun.light_color = Color("#ffe3b8"); sun.light_energy = float(args.get("sun", "0.9")); sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS; sun.directional_shadow_max_distance = 260.0
	sun.shadow_bias = 0.04; sun.shadow_normal_bias = 1.0
	add_child(sun)

func _build_roundhouse() -> void:
	var r: Dictionary = data.m["roundhouse"]
	var inst: Node3D = (load("res://assets/map/casa_redonda.glb") as PackedScene).instantiate()
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		if "LOD1" in mi.name: mi.queue_free()
		else: (mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	inst.scale = Vector3.ONE * float(r["scale"]); inst.position = Vector3(r["x"], r["z"], r["y"]); inst.rotation.y = float(r["rotY"])
	add_child(inst)

func _place_camera() -> void:
	var c := rig.position(); var t := rig.target()
	cam.global_position = c; cam.look_at(t, Vector3.UP)
	var span := clampf(rig.dist * 0.95, 40.0, 170.0)
	sun.global_position = Vector3(t.x - 95, t.y + 105, t.z - 70); sun.look_at(t, Vector3.UP)
	env.fog_depth_begin = 130.0 + rig.dist * 1.2; env.fog_depth_end = 640.0 + rig.dist * 2.0
	sun.directional_shadow_max_distance = rig.dist * 1.6 + 60.0

func _process(dt: float) -> void:
	rig.update(dt, _keys_move)
	if playing:
		t_play += dt
		if t_play > float(data.replay["duration"]): t_play = 0.0
	troops.cam_dist = rig.dist; troops.cam_pos = rig.position()
	troops.apply(t_play, dt, false)
	_place_camera()
	if hud.visible:
		hud.text = "t=%.1fs  %d fps  draw calls %d  %.0fk tris  cam dist %.0f" % [t_play, Engine.get_frames_per_second(), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0, rig.dist]

func _input(ev: InputEvent) -> void:
	var vp := get_viewport().get_visible_rect().size
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP: rig.zoom(-120.0, mb.position.x, mb.position.y, vp.x, vp.y)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN: rig.zoom(120.0, mb.position.x, mb.position.y, vp.x, vp.y)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed: rig.grab_start(mb.position.x, mb.position.y, vp.x, vp.y)
			else: rig.grab_end()
	elif ev is InputEventMouseMotion:
		var mm := ev as InputEventMouseMotion
		if mm.button_mask & MOUSE_BUTTON_MASK_LEFT: rig.grab_move(mm.position.x, mm.position.y, vp.x, vp.y)
		elif mm.button_mask & MOUSE_BUTTON_MASK_MIDDLE: rig.yaw -= mm.relative.x * 0.006; rig.pitch = clampf(rig.pitch + mm.relative.y * 0.004, CameraRig.MIN_PITCH, CameraRig.MAX_PITCH)
	elif ev is InputEventKey and (ev as InputEventKey).pressed and not (ev as InputEventKey).echo:
		match (ev as InputEventKey).keycode:
			KEY_SPACE: playing = not playing
			KEY_HOME: rig.focus(float(data.m["def"]["ford"][0]) - 26.0, float(data.m["def"]["ford"][1]) - 10.0, 118.0)
			KEY_H: hud.visible = not hud.visible
			KEY_ESCAPE: get_tree().quit()
	var mv := Vector2(float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)), float(Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_S)))
	_keys_move = mv

func _rss_mb() -> float:
	for line in FileAccess.get_file_as_string("/proc/self/status").split("\n"):
		if line.begins_with("VmRSS:"): return float(line.replace("VmRSS:", "").replace("kB", "").strip_edges()) / 1024.0
	return 0.0

func _set_cam(c: Dictionary) -> void:
	rig.tx = c["tx"]; rig.ty = c["ty"]; rig.dist = c["dist"]; rig.yaw = c["yaw"]; rig.pitch = c["pitch"]; rig.goal_dist = rig.dist

func _shot_and_quit() -> void:
	for i in int(args.get("frames", "6")):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(args["out"])
	print("shot ", args["out"], " draw_calls=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " prims=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	get_tree().quit()

## All equivalent shots of data/vau.json: screenshots + frame-time / draw-call / memory measurements.
func _run_shots() -> void:
	var out_dir: String = args["shots"]; var tag: String = args.get("tag", "godot")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var res := {}
	var bench: bool = args.has("bench")
	for s in data.m["shots"]:
		_set_cam(s["cam"]); t_play = float(s["t"]); troops.cam_dist = rig.dist; troops.cam_pos = rig.position()
		troops.apply(t_play, 0.0, true)
		for i in 8: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s-%s.png" % [out_dir, tag, s["name"]])
		var r := {"t": t_play, "draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), "primitives": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), "objects": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), "rss_mb": _rss_mb(), "static_mem_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, "vram_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0}
		if bench:
			var a := []
			var last := Time.get_ticks_usec()
			for i in 24:
				await get_tree().process_frame
				var n := Time.get_ticks_usec(); a.append((n - last) / 1000.0); last = n
			a.sort()
			var sum := 0.0
			for x in a: sum += x
			r["frame_ms"] = {"mean": sum / a.size(), "p50": a[a.size() / 2], "p95": a[int(a.size() * 0.95)], "max": a[a.size() - 1]}
			r["process_ms"] = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		res[s["name"]] = r
		print(s["name"], " ", JSON.stringify(r))
	var f := FileAccess.open("%s/%s-measure.json" % [out_dir, tag], FileAccess.WRITE)
	f.store_string(JSON.stringify({"results": res, "load_ms": load_ms, "godot": Engine.get_version_info()["string"], "renderer": RenderingServer.get_video_adapter_name()}, "  ")); f.close()
	get_tree().quit()
