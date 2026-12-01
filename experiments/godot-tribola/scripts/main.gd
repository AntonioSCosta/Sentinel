extends Node3D
## Tribola T0 — the gorge, its light and its sound. Builds the scene in code (terrain, stream, vegetation, granite,
## atmosphere, ambience), drives the tactical camera and offers a screenshot/benchmark mode:
##   Godot --path experiments/godot-tribola -- --shots=<absolute dir>
## Keys: WASD/arrows pan · Q/E rotate · Z/X tilt · wheel zoom · left drag pan · right drag rotate/tilt
##       1–6 framed views · F2 quality preset · F3 performance · F12 screenshot · H help.

const VIEWS := [
	{"name": "01-overview", "x": 128.0, "z": 80.0, "dist": 150.0, "yaw": 0.55, "pitch": 0.42},
	{"name": "02-gorge", "x": 128.0, "z": 72.0, "dist": 62.0, "yaw": 0.12, "pitch": 0.30},
	{"name": "03-ground", "x": 96.0, "z": 0.0, "dist": 12.0, "yaw": -1.62, "pitch": 0.07},
	{"name": "04-mist", "x": 150.0, "z": 0.0, "dist": 95.0, "yaw": -1.15, "pitch": 0.20},
	{"name": "05-ford", "x": 205.0, "z": 0.0, "dist": 48.0, "yaw": 1.05, "pitch": 0.34},
	{"name": "06-wall-top", "x": 128.0, "z": 0.0, "dist": 34.0, "yaw": 3.1, "pitch": 0.62},
]

var valley := Valley.new()
var terrain: Terrain
var vegetation: Vegetation
var atmosphere: Atmosphere
var cam := Camera3D.new()
var rig: CameraRig
var hud_help: Label
var hud_perf: Label
var _frames := PackedFloat32Array()
var _drag := ""
var _shots_dir := ""
var build_ms := 0

func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	terrain = Terrain.new(valley); add_child(terrain); terrain.build()
	var water := Water.new(valley); add_child(water); water.build()
	vegetation = Vegetation.new(valley, terrain); add_child(vegetation); vegetation.build()
	atmosphere = Atmosphere.new(); add_child(atmosphere); atmosphere.build(valley)
	_place_props()
	_build_ambience()
	build_ms = Time.get_ticks_msec() - t0
	rig = CameraRig.new(Callable(terrain, "height_at"), Valley.W, Valley.H)
	_frame_view(0)
	cam.fov = CameraRig.FOV; cam.near = 0.1; cam.far = 2400.0; cam.name = "Camera"
	add_child(cam); cam.current = true
	_build_hud()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="): _shots_dir = arg.substr(8)
		elif arg == "--bench-only": _bench_only = true
		elif arg == "--lod-hard": _lod_hard = true; vegetation.set_preset("medium", true)
		elif arg == "--lodseq": _lodseq = true
		elif arg.begins_with("--hide="): _hide(arg.substr(7).split(","))
	if _shots_dir != "": (_run_lodseq if _lodseq else _run_shots).call_deferred()

var _bench_only := false
var _lod_hard := false
var _lodseq := false

## Profiling aid: hide layers by name prefix (trees, understory, grass, granite, terrain, water, fog).
func _hide(what: PackedStringArray) -> void:
	for w in what:
		match w:
			"terrain": terrain.get_node("Ground").visible = false
			"water": get_node("Stream").visible = false
			"fog":
				atmosphere.env.volumetric_fog_enabled = false
				for fv in atmosphere.mist: fv.queue_free()
				atmosphere.mist.clear()
			"shadows": atmosphere.sun.shadow_enabled = false
			_:
				var prefixes := {"trees": ["cork_oak", "iberian_oak"], "understory": ["heather", "fern"], "grass": ["tufts_"],
					"granite": ["granite_"]}
				for c in vegetation.get_children():
					for p in prefixes.get(w, []):
						if String(c.name).begins_with(p): c.queue_free()

# ─────────── scene dressing ───────────

## The three loose boulders above the road, and a Roman cart with its ox waiting at the valley entrance for scale.
func _place_props() -> void:
	var boulder: PackedScene = load("res://assets/env/models/granite_boulder.glb")
	for i in Valley.LOOSE.size():
		var b := boulder.instantiate() as Node3D
		_keep_lod0(b)
		b.name = "LooseBoulder%d" % i
		b.position = valley.loose_position(i) + Vector3(0, -0.15, 0)
		b.rotation.y = 0.9 * i + 0.4
		b.scale = Vector3.ONE * (1.7 + 0.15 * i)
		add_child(b)
	var cart_scene: PackedScene = load("res://assets/logistics/cart.glb")
	var ox_scene: PackedScene = load("res://assets/logistics/ox.glb")
	var x := 22.0
	var z := valley.road_z(x)
	var heading := atan2(valley.road_z(x + 2.0) - z, 2.0)
	var cart := cart_scene.instantiate() as Node3D
	_keep_lod0(cart)
	cart.position = Vector3(x, terrain.height_at(x, z), z)
	cart.rotation.y = PI * 0.5 - heading
	add_child(cart)
	for side in [-0.55, 0.55]:
		var ox := ox_scene.instantiate() as Node3D
		_keep_lod0(ox)
		var fwd := Vector3(cos(heading), 0, sin(heading))
		var right := Vector3(-fwd.z, 0, fwd.x)
		var p: Vector3 = cart.position + fwd * 4.6 + right * float(side)
		ox.position = Vector3(p.x, terrain.height_at(p.x, p.z), p.z)
		ox.rotation.y = PI * 0.5 - heading
		add_child(ox)
		var ap := ox.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap and ap.has_animation("Idle"):
			ap.get_animation("Idle").loop_mode = Animation.LOOP_LINEAR
			ap.play("Idle"); ap.seek(randf() * 2.0)

## Pack models carry LOD0 and LOD1 meshes side by side: show only LOD0 for hero props.
func _keep_lod0(root: Node) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var nm := String(n.name)
		if nm.ends_with("LOD1") or nm.ends_with("_L1"): (n as Node3D).visible = false

func _looped(path: String) -> AudioStreamWAV:
	var s: AudioStreamWAV = (load(path) as AudioStreamWAV).duplicate()
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = int(s.get_length() * s.mix_rate) - 1
	return s

## Spatial ambience: the stream is heard along its banks, birds from a few groves, the wind everywhere.
func _build_ambience() -> void:
	var wind := AudioStreamPlayer.new(); wind.name = "Wind"; wind.stream = _looped("res://assets/audio/wind.wav")
	wind.volume_db = -13.0; wind.autoplay = true; add_child(wind)
	var stream := _looped("res://assets/audio/stream.wav")
	var x := -20.0
	var k := 0
	while x <= Valley.W + 20.0:
		var p := AudioStreamPlayer3D.new(); p.name = "Stream%d" % k; p.stream = stream
		var z := valley.stream_z(x)
		p.position = Vector3(x, terrain.height_at(x, z) + 0.5, z)
		p.unit_size = 7.0; p.max_distance = 75.0; p.volume_db = -6.0 if absf(x - Valley.GORGE_X) < 30.0 else -9.0
		p.autoplay = true; add_child(p)
		x += 32.0; k += 1
	var birds := _looped("res://assets/audio/birds.wav")
	for spot in [Vector2(40.0, 128.0), Vector2(150.0, 140.0), Vector2(110.0, 30.0), Vector2(220.0, 120.0)]:
		var b := AudioStreamPlayer3D.new(); b.stream = birds
		b.position = Vector3(spot.x, terrain.height_at(spot.x, spot.y) + 8.0, spot.y)
		b.unit_size = 12.0; b.max_distance = 140.0; b.volume_db = -10.0; b.pitch_scale = 0.92 + 0.05 * spot.x / 100.0
		b.autoplay = true; add_child(b)

# ─────────── camera and input ───────────

func _frame_view(i: int) -> void:
	var v: Dictionary = VIEWS[i]
	var x: float = v["x"]
	var z: float = v["z"]
	match v["name"]:
		"03-ground", "06-wall-top": z = valley.road_z(x)
		"04-mist", "05-ford": z = valley.stream_z(x)
	rig.frame(x, z, v["dist"], v["yaw"], v["pitch"])

func _unhandled_input(ev: InputEvent) -> void:
	var vp := get_viewport().get_visible_rect().size
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed: rig.zoom(-120.0, mb.position.x, mb.position.y, vp.x, vp.y)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed: rig.zoom(120.0, mb.position.x, mb.position.y, vp.x, vp.y)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed: _drag = "pan"; rig.grab_start(mb.position.x, mb.position.y, vp.x, vp.y)
			else: _drag = ""; rig.grab_end()
		elif mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_drag = "rotate" if mb.pressed else ""
	elif ev is InputEventMouseMotion:
		var mm := ev as InputEventMouseMotion
		if _drag == "pan": rig.grab_move(mm.position.x, mm.position.y, vp.x, vp.y)
		elif _drag == "rotate":
			rig.turn(-mm.relative.x * 0.006, mm.relative.y * 0.004)
	elif ev is InputEventKey and ev.pressed and not ev.echo:
		var key := (ev as InputEventKey).keycode
		if key >= KEY_1 and key <= KEY_6: _frame_view(key - KEY_1)
		elif key == KEY_F2:
			var i := Atmosphere.PRESETS.find(atmosphere.preset)
			_apply_quality(Atmosphere.PRESETS[(i + 1) % Atmosphere.PRESETS.size()])
		elif key == KEY_F3: hud_perf.visible = not hud_perf.visible
		elif key == KEY_F12: _save_screenshot(OS.get_user_data_dir().path_join("tribola-%d.png" % Time.get_unix_time_from_system()))
		elif key == KEY_H: hud_help.visible = not hud_help.visible
		elif key == KEY_ESCAPE: get_tree().quit()

func _apply_quality(p: String) -> void:
	atmosphere.apply_preset(p)
	vegetation.set_preset(p, _lod_hard)

func _process(dt: float) -> void:
	var mv := Vector2.ZERO
	if _key(KEY_W) or _key(KEY_UP): mv.y += 1
	if _key(KEY_S) or _key(KEY_DOWN): mv.y -= 1
	if _key(KEY_A) or _key(KEY_LEFT): mv.x -= 1
	if _key(KEY_D) or _key(KEY_RIGHT): mv.x += 1
	var rot := (1.0 if _key(KEY_Q) else 0.0) - (1.0 if _key(KEY_E) else 0.0)
	var tilt := (1.0 if _key(KEY_Z) else 0.0) - (1.0 if _key(KEY_X) else 0.0)
	rig.update(dt, mv, rot, tilt, _key(KEY_SHIFT))
	_place_camera()
	if not _lodseq: RenderingServer.global_shader_parameter_set("lod_cam", cam.global_position)
	_frames.append(dt * 1000.0)
	if _frames.size() > 600: _frames = _frames.slice(_frames.size() - 600)
	if hud_perf.visible and Engine.get_process_frames() % 15 == 0: hud_perf.text = _perf_text()

func _key(k: Key) -> bool:
	return Input.is_physical_key_pressed(k) if _shots_dir == "" else false

func _place_camera() -> void:
	cam.global_position = rig.position()
	var t := rig.target()
	if cam.global_position.distance_to(t) > 0.01: cam.look_at(t, Vector3.UP)

# ─────────── HUD and performance ───────────

func _build_hud() -> void:
	var layer := CanvasLayer.new(); add_child(layer)
	var font := load("res://assets/fonts/eb-garamond-latin-400-normal.woff2") as FontFile
	var title_font := load("res://assets/fonts/cinzel-latin-700-normal.woff2") as FontFile
	var title := Label.new(); title.text = "TRIBOLA"
	title.add_theme_font_override("font", title_font); title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(0.93, 0.86, 0.72)); title.add_theme_constant_override("outline_size", 6)
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	title.position = Vector2(28, 20); layer.add_child(title)
	hud_help = Label.new()
	hud_help.text = "T0.1 · a garganta\nRato: arrastar = mover · botão direito = rodar · roda = zoom\nWASD mover · Q/E rodar · Z/X inclinar · 1–6 vistas\nF2 qualidade · F3 desempenho · F12 captura · H esconder"
	hud_help.add_theme_font_override("font", font); hud_help.add_theme_font_size_override("font_size", 17)
	hud_help.add_theme_color_override("font_color", Color(0.92, 0.88, 0.80)); hud_help.add_theme_constant_override("outline_size", 5)
	hud_help.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	hud_help.position = Vector2(30, 62); layer.add_child(hud_help)
	hud_perf = Label.new(); hud_perf.visible = false
	hud_perf.add_theme_font_size_override("font_size", 14); hud_perf.add_theme_constant_override("outline_size", 4)
	hud_perf.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	hud_perf.anchor_left = 1.0; hud_perf.anchor_right = 1.0; hud_perf.offset_left = -330; hud_perf.offset_top = 20
	layer.add_child(hud_perf)
	if _shots_dir != "": hud_help.visible = false

func _percentile(p: float) -> float:
	if _frames.is_empty(): return 0.0
	var s := _frames.duplicate(); s.sort()
	return s[clampi(int(p * (s.size() - 1)), 0, s.size() - 1)]

func _perf_text() -> String:
	return "%s · %d fps\nframe p50 %.1f ms · p95 %.1f ms\ndraw calls %d · objects %d\nquality %s · build %d ms" % [
		RenderingServer.get_video_adapter_name(), Engine.get_frames_per_second(), _percentile(0.5), _percentile(0.95),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME), atmosphere.preset, build_ms]

func _save_screenshot(path: String) -> void:
	var img := get_viewport().get_texture().get_image()
	if path.ends_with(".jpg"): img.save_jpg(path, 0.88)
	else: img.save_png(path)
	print("screenshot ", path)

## Screenshot and benchmark mode: frame each view, let temporal fog settle, save; then orbit the gorge for ten
## seconds with vsync off and write frame-time percentiles per preset.
func _run_shots() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DirAccess.make_dir_recursive_absolute(_shots_dir)
	for i in (0 if _bench_only else VIEWS.size()):
		_frame_view(i); _place_camera()
		for f in 50: await get_tree().process_frame
		_save_screenshot(_shots_dir.path_join("%s.jpg" % VIEWS[i]["name"]))
	var report := {"adapter": RenderingServer.get_video_adapter_name(), "build_ms": build_ms,
		"terrain": terrain.stats, "vegetation": vegetation.stats, "presets": {}}
	for p in (["medium"] if _bench_only else ["medium", "low", "high"]):
		_apply_quality(p)
		_frame_view(0)
		rig.yaw = 0.4
		for f in 90: await get_tree().process_frame
		_frames.clear()
		var start := Time.get_ticks_msec()
		while Time.get_ticks_msec() - start < 8000:
			rig.yaw += 0.004
			rig.frame(128.0 + 40.0 * sin(rig.yaw), valley.centre(128.0), 70.0 + 60.0 * (0.5 + 0.5 * cos(rig.yaw * 2.0)), rig.yaw, 0.45)
			await get_tree().process_frame
		report["presets"][p] = {"frames": _frames.size(), "p50_ms": _percentile(0.5), "p95_ms": _percentile(0.95),
			"max_ms": _percentile(1.0), "draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)}
	_apply_quality("medium")
	var f := FileAccess.open(_shots_dir.path_join("perf.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "  "))
	f.close()
	print(JSON.stringify(report))
	get_tree().quit()

## LOD transition check. The view stays fixed on a grove and the wind is frozen; only the distance the LOD system
## sees changes (a virtual camera walking in from 200 m in 1 m steps). Each frame is compared with the previous one
## (mean absolute difference over a 320 x 180 downscale), so any change is the LOD transition itself: a hard switch
## shows as one spike, the dither as many small steps.
func _run_lodseq() -> void:
	DirAccess.make_dir_recursive_absolute(_shots_dir)
	for m in vegetation._mat_bands: (m as ShaderMaterial).set_shader_parameter("wind", 0.0)
	rig.frame(70.0, 122.0, 45.0, 0.6, 0.18)
	for f in 20: await get_tree().process_frame
	var eye := cam.global_position
	var dir := (eye - Vector3(70.0, eye.y, 122.0)).normalized()
	var prev: Image = null
	var diffs := []
	for i in 180:
		var back := 200.0 - i
		RenderingServer.global_shader_parameter_set("lod_cam", eye + dir * back)
		for f in 2: await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		img.resize(320, 180, Image.INTERPOLATE_BILINEAR)
		if prev != null:
			var acc := 0.0
			for y in 180:
				for x in 320:
					var a := img.get_pixel(x, y); var b := prev.get_pixel(x, y)
					acc += absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)
			diffs.append({"virtual_back_m": back, "diff": acc / (320.0 * 180.0 * 3.0)})
		prev = img
	var worst := 0.0
	var total := 0.0
	for e in diffs:
		worst = maxf(worst, e["diff"]); total += e["diff"]
	var f := FileAccess.open(_shots_dir.path_join("lodseq.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"mode": "hard-70m (T0)" if _lod_hard else "dither (T0.1)", "total": total, "worst_step": worst, "worst_share": worst / maxf(total, 1e-9), "frames": diffs}, "  "))
	f.close()
	print("lodseq total %.5f worst %.5f share %.2f" % [total, worst, worst / maxf(total, 1e-9)])
	get_tree().quit()
