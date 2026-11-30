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
var variant := "faithful"
var feed: RichTextLabel
var banner: Label
var vignette: ColorRect

static func parse_args() -> Dictionary:
	var out := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.split("=", true, 1)
		out[kv[0]] = kv[1] if kv.size() > 1 else "1"
	return out

func _ready() -> void:
	args = parse_args()
	variant = args.get("variant", "faithful")
	var t0 := Time.get_ticks_msec()
	data = VauData.new()
	var t1 := Time.get_ticks_msec()
	_build_environment()
	land = Landscape.new(data); land.variant = variant
	land.lod_near = {"baixa": 35.0, "media": 60.0, "alta": 95.0}.get(args.get("q", "media"), 60.0)   # the Three.js QUALITY.lodNear values
	add_child(land); land.build()
	_build_roundhouse()
	var t2 := Time.get_ticks_msec()
	troops = TroopsLayer.new(data, land); troops.variant = variant; troops.selected = args.get("sel", "lobos" if variant == "presentation" else ""); add_child(troops); troops.build()
	var t3 := Time.get_ticks_msec()
	rig = CameraRig.new(Callable(land, "height_at"), float(data.m["terrain"]["w"]), float(data.m["terrain"]["h"]))
	cam = Camera3D.new(); cam.fov = CameraRig.FOV; cam.near = 0.3; cam.far = 1600.0; cam.current = true; add_child(cam)
	hud = Label.new(); var layer := CanvasLayer.new(); add_child(layer); layer.add_child(hud); hud.position = Vector2(12, 8)
	if variant == "faithful":
		banner = Label.new(); banner.add_theme_font_size_override("font_size", 56); banner.add_theme_color_override("font_color", Color("#f4e7c0")); banner.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8)); banner.add_theme_constant_override("shadow_offset_x", 3); banner.add_theme_constant_override("shadow_offset_y", 3)
		banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; banner.anchor_left = 0.0; banner.anchor_right = 1.0; banner.offset_top = 300; layer.add_child(banner)
	else:
		feed = RichTextLabel.new(); feed.bbcode_enabled = true; feed.fit_content = true; feed.scroll_active = false; feed.custom_minimum_size = Vector2(300, 0)
		feed.anchor_left = 1.0; feed.anchor_right = 1.0; feed.offset_left = -320; feed.offset_right = -14; feed.offset_top = 14; feed.add_theme_font_size_override("normal_font_size", 14); feed.add_theme_color_override("default_color", Color("#efe6cf")); feed.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7)); feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(feed)
		vignette = ColorRect.new(); vignette.set_anchors_preset(Control.PRESET_FULL_RECT); vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sh := Shader.new(); sh.code = "shader_type canvas_item; void fragment(){ vec2 p = UV - 0.5; float v = smoothstep(0.35, 0.95, length(p * vec2(1.0, 1.15))); COLOR = vec4(0.05, 0.04, 0.02, v * 0.38); }"
		var sm := ShaderMaterial.new(); sm.shader = sh; vignette.material = sm; layer.add_child(vignette)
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
	_update_events(t_play)
	if args.has("shots") or args.has("bench"):
		if not args.has("shots"): args["shots"] = "user://benchmark"
		_run_shots()
	elif args.has("out"):
		_shot_and_quit()
	else:
		playing = true

func _build_environment() -> void:
	env = Environment.new()
	if variant == "presentation":
		_build_environment_presentation(); return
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

const EVENT_TEXT := {"sinal-jogador": "Signal given", "corneta": "Roman horn", "carga": "Charge", "salva": "Missile volley", "baixas": "Casualties", "quebrou": "A band broke", "revelado": "Band revealed", "descoberto": "Band discovered", "avistado": "Band sighted"}
## Events of the replay near time t: the Three.js game shows a big centred banner; the presentation variant keeps a quiet side feed.
func _update_events(t: float) -> void:
	var recent := []
	for e in data.replay["events"]:
		if e[0] <= t and e[0] > t - (2.4 if variant == "faithful" else 9.0) and EVENT_TEXT.has(e[1]): recent.append(e)
	if variant == "faithful":
		var key := ""
		for e in recent:
			if e[1] in ["corneta", "sinal-jogador", "carga"]: key = String(EVENT_TEXT[e[1]])
		banner.text = key.to_upper() + ("!" if key != "" else "")
	else:
		var lines := ""
		for e in recent.slice(maxi(0, recent.size() - 5)):
			var age := t - float(e[0]); var a := clampf(1.0 - maxf(0.0, age - 5.0) / 4.0, 0.0, 1.0)
			lines += "[color=#d8c9a0][font_size=12]%d:%02d[/font_size][/color]  %s%s\n" % [int(e[0]) / 60, int(e[0]) % 60, EVENT_TEXT[e[1]], (" · " + String(e[2])) if e[2] != "" else ""]
			lines = lines.replace("%s" % lines, lines)
		feed.text = lines

func _place_camera() -> void:
	var c := rig.position(); var t := rig.target()
	cam.global_position = c; cam.look_at(t, Vector3.UP)
	var span := clampf(rig.dist * 0.95, 40.0, 170.0)
	sun.global_position = Vector3(t.x - 95, t.y + (105 if variant == "faithful" else 62), t.z - 70); sun.look_at(t, Vector3.UP)
	if variant == "faithful": env.fog_depth_begin = 130.0 + rig.dist * 1.2; env.fog_depth_end = 640.0 + rig.dist * 2.0
	sun.directional_shadow_max_distance = rig.dist * 1.6 + 60.0

func _process(dt: float) -> void:
	rig.update(dt, _keys_move)
	if playing:
		t_play += dt
		if t_play > float(data.replay["duration"]): t_play = 0.0
	troops.cam_dist = rig.dist; troops.cam_pos = rig.position(); troops.cam = cam
	troops.apply(t_play, dt, false)
	_place_camera()
	_update_events(t_play)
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
	var f := FileAccess.open("/proc/self/status", FileAccess.READ)
	if f == null: return 0.0
	while not f.eof_reached():
		var line := f.get_line()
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

## All equivalent shots of data/vau.json: screenshots + measurements. bench=1 measures `frames` frames per shot (default 600)
## after a warm-up, with vsync off: average FPS, frame-time percentiles, CPU and GPU render time (Godot's viewport timers),
## memory (static, video, process RSS on Linux). Results: <shots>/<tag>-measure.json, and on screen.
func _run_shots() -> void:
	var out_dir: String = args["shots"]; var tag: String = args.get("tag", "godot-" + variant)
	if not out_dir.is_absolute_path() and not out_dir.begins_with("user://") and not out_dir.begins_with("res://"): out_dir = OS.get_executable_path().get_base_dir().path_join(out_dir)
	DirAccess.make_dir_recursive_absolute(out_dir)
	var res := {}
	var bench: bool = args.has("bench")
	var n_frames := int(args.get("frames", "600"))
	if bench:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	for s in data.m["shots"]:
		_set_cam(s["cam"]); t_play = float(s["t"]); troops.cam_dist = rig.dist; troops.cam_pos = rig.position(); _update_events(t_play)
		troops.apply(t_play, 0.0, true)
		for i in 8: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s-%s.png" % [out_dir, tag, s["name"]])
		var r := {"t": t_play, "draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), "primitives": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), "objects": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), "rss_mb": _rss_mb(), "static_mem_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, "vram_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0}
		if bench:
			for i in 120: await get_tree().process_frame   # warm-up
			var a := []; var gpu := []; var cpu := []
			var last := Time.get_ticks_usec(); var rid := get_viewport().get_viewport_rid()
			for i in n_frames:
				await get_tree().process_frame
				var now := Time.get_ticks_usec(); a.append((now - last) / 1000.0); last = now
				gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid)); cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
			r["frame_ms"] = _stats(a); r["gpu_render_ms"] = _stats(gpu); r["cpu_render_ms"] = _stats(cpu)
			r["avg_fps"] = 1000.0 / float(r["frame_ms"]["mean"])
			r["process_ms"] = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		res[s["name"]] = r
		print(s["name"], " ", JSON.stringify(r))
	var meta := {"results": res, "load_ms": load_ms, "godot": Engine.get_version_info()["string"], "renderer": RenderingServer.get_video_adapter_name(), "vendor": RenderingServer.get_video_adapter_vendor(), "api": RenderingServer.get_video_adapter_api_version(), "os": OS.get_name(), "cpu": OS.get_processor_name(), "cores": OS.get_processor_count(), "resolution": get_viewport().get_visible_rect().size, "msaa": get_viewport().msaa_3d, "shadow_size": ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size"), "variant": variant, "frames": n_frames}
	var path := "%s/%s-measure.json" % [out_dir, tag]
	var f := FileAccess.open(path, FileAccess.WRITE); f.store_string(JSON.stringify(meta, "  ")); f.close()
	print("results: ", ProjectSettings.globalize_path(path) if path.begins_with("user://") else path)
	if bench and DisplayServer.get_name() != "headless" and not args.has("quit"):
		hud.visible = true; hud.add_theme_font_size_override("font_size", 18)
		var txt := "Benchmark %s — %s\n" % [variant, RenderingServer.get_video_adapter_name()]
		for k in res: txt += "%-12s  avg %5.1f fps   p50 %5.1f   p95 %5.1f   p99 %5.1f ms   GPU %5.2f ms\n" % [k, res[k]["avg_fps"], res[k]["frame_ms"]["p50"], res[k]["frame_ms"]["p95"], res[k]["frame_ms"]["p99"], res[k]["gpu_render_ms"]["mean"]]
		hud.text = txt + "\nSaved to " + ProjectSettings.globalize_path(path) + "\nPress Esc to quit."
		set_process(false)
		return
	get_tree().quit()

static func _stats(a: Array) -> Dictionary:
	var b := a.duplicate(); b.sort()
	var sum := 0.0
	for x in b: sum += x
	var pick := func(q: float) -> float: return b[clampi(int(round(q * (b.size() - 1))), 0, b.size() - 1)]
	return {"mean": sum / b.size(), "p50": pick.call(0.5), "p95": pick.call(0.95), "p99": pick.call(0.99), "max": b[b.size() - 1], "n": b.size()}

## Native atmosphere: procedural sky, low warm sun with soft shadows, aerial perspective (exponential fog tinted like the
## horizon), glow, filmic grade. Forward+/Mobile-only effects (SSAO, SSIL, volumetric fog, SDFGI, SSR, DoF) are NOT used:
## this environment only runs the Compatibility renderer (software OpenGL), so they could not be evaluated.
func _build_environment_presentation() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#6f8fb0"); sky_mat.sky_horizon_color = Color("#eadbb9"); sky_mat.ground_horizon_color = Color("#cdbf9e"); sky_mat.ground_bottom_color = Color("#8a7a5c")
	sky_mat.sky_curve = 0.18; sky_mat.sun_angle_max = 28.0; sky_mat.sun_curve = 0.12
	var sky := Sky.new(); sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY; env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; env.ambient_light_energy = float(args.get("amb", "0.8")); env.ambient_light_color = Color("#d9c9a0"); env.ambient_light_sky_contribution = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC; env.tonemap_exposure = float(args.get("exp", "0.9"))
	env.adjustment_enabled = true; env.adjustment_saturation = float(args.get("sat", "1.12")); env.adjustment_contrast = float(args.get("con", "1.08"))
	env.glow_enabled = true; env.glow_intensity = 0.35; env.glow_bloom = 0.06; env.glow_hdr_threshold = 1.1
	env.fog_enabled = true; env.fog_mode = Environment.FOG_MODE_EXPONENTIAL; env.fog_density = float(args.get("fogd", "0.0007")); env.fog_light_color = Color("#d9cfae"); env.fog_aerial_perspective = 0.6; env.fog_sky_affect = 0.5; env.fog_sun_scatter = 0.35
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	sun = DirectionalLight3D.new(); sun.light_color = Color("#ffd9a0"); sun.light_energy = float(args.get("sun", "1.15")); sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS; sun.directional_shadow_max_distance = 260.0; sun.light_angular_distance = 0.6
	sun.shadow_bias = 0.04; sun.shadow_normal_bias = 1.0; sun.shadow_blur = 1.4
	add_child(sun)
