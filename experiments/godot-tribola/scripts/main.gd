extends Node3D
## Tribola — the gorge (T0/T0.1) and the first playable ambush (T1). Builds the world once in code (terrain, stream,
## vegetation, granite, atmosphere, ambience), then runs a Match (bands, Roman column, boulders, cart) on top of it.
## Modes: --shots=<dir> (environment views and benchmark), --lodseq, --autoplay=<dir> (a scripted raid that saves
## screenshots and frame times with every soldier, animation and physics body active).
## Keys: 1–3 bands · right click orders · Space signal · R withdraw · T speed · P pause · Enter start/replay ·
##       N new seed · WASD/Q/E/Z/X and mouse camera · F2 quality · F3 performance · F12 screenshot · H help.
##       F6 approved / Tribola figures (restarts the ambush); --bodies=legacy starts on the Tribola figures.

# Only presentation observes these signals. Match remains the sole owner of simulation and results.
signal battlefield_ready
signal presentation_events(events: Array[Dictionary])
signal battle_finished(stats: Dictionary, match_seed: int, mode: StringName)

const BattlefieldCheck := preload("res://scripts/battlefield_check.gd")
var battlefield_report := {}
var _slice_strict := false
var _slice_public := false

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
var water: Water
var cam := Camera3D.new()
var rig: CameraRig
var hud_help: Label
var hud_perf: Label
var _frames := PackedFloat32Array()
var _drag := ""
var _shots_dir := ""
var _a1_dir := ""
var _b1_dir := ""
var _refine := false          # A1 settings on the current environment
var _b := false               # B1 vegetation on (implies A1)
var hud_mode: Label
var shell: GameShell
var build_ms := 0

func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	terrain = Terrain.new(valley); add_child(terrain); terrain.build()
	water = Water.new(valley); add_child(water); water.build()
	vegetation = Vegetation.new(valley, terrain); add_child(vegetation); vegetation.build()
	atmosphere = Atmosphere.new(); add_child(atmosphere); atmosphere.build(valley)
	_build_ambience()
	build_ms = Time.get_ticks_msec() - t0
	rig = CameraRig.new(Callable(terrain, "height_at"), Valley.W, Valley.H)
	_frame_view(0)
	cam.fov = CameraRig.FOV; cam.near = 0.1; cam.far = 2400.0; cam.name = "Camera"
	add_child(cam); cam.current = true
	_build_hud()
	var seed_arg := 1
	_slice_strict = "--slice-strict" in OS.get_cmdline_user_args()
	_slice_public = "--slice-public" in OS.get_cmdline_user_args()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--autoplay="): _auto_dir = arg.substr(11)
		elif arg.begins_with("--kitview="): _kit_dir = arg.substr(10)
		elif arg.begins_with("--film="): _film = arg.substr(7)
		elif arg.begins_with("--headview="): _head_dir = arg.substr(11)
		elif arg.begins_with("--t2v="): _t2v_dir = arg.substr(6)
		elif arg.begins_with("--camtest="): _cam_dir = arg.substr(10)
		elif arg.begins_with("--telecheck="): _tele_dir = arg.substr(12)
		elif arg.begins_with("--t22check="): _t22_dir = arg.substr(11)
		elif arg.begins_with("--t2v-mode="): _t2v_mode = arg.substr(11)
		elif arg.begins_with("--seed="): seed_arg = int(arg.substr(7))
		elif arg.begins_with("--scenario="): _scenario_arg = arg.substr(11)
		elif arg.begins_with("--until="): _auto_until = float(arg.substr(8))
		if arg.begins_with("--shots="): _shots_dir = arg.substr(8)
		elif arg.begins_with("--a1="): _a1_dir = arg.substr(5)
		elif arg.begins_with("--b1="): _b1_dir = arg.substr(5)
		elif arg == "--bench-only": _bench_only = true
		elif arg == "--lod-hard": _lod_hard = true; vegetation.set_preset("medium", true)
		elif arg == "--lodseq": _lodseq = true
		elif arg.begins_with("--hide="): _hide(arg.substr(7).split(","))
	# Use the refined materials and undergrowth in play. Leave the legacy A/B harness in control.
	if _a1_dir == "" and _b1_dir == "":
		_set_b(true)
		hud_mode.visible = false
	if _shots_dir != "" or _a1_dir != "" or _b1_dir != "":
		if _b1_dir != "": _run_b1.call_deferred()
		elif _a1_dir != "": _run_a1.call_deferred()
		else: (_run_lodseq if _lodseq else _run_shots).call_deferred()
		return
	var shell_ui := GameShell.new()
	shell = shell_ui
	shell.game = self
	add_child(shell_ui)
	shell.set_automated(_auto_dir != "" or _kit_dir != "" or _film != "" or _head_dir != "" or _t2v_dir != "" or _cam_dir != "" or _tele_dir != "" or _t22_dir != "" or _scenario_arg != "" or _bench_only or _lodseq or _lod_hard)
	if _slice_strict or _slice_public: shell.playtest_seed = seed_arg
	shell.open_initial()
	_setup_t1(seed_arg)
	_place_camera()
	if not shell.is_automated():
		# The menu pauses processing before the first frame. Initialise foliage LOD and fog here.
		_update_environment_view(0.0)
		set_paused(true)
	if _auto_dir != "": _run_autoplay.call_deferred()
	elif _kit_dir != "": _run_kitview.call_deferred()
	elif _film != "": _run_film.call_deferred()
	elif _head_dir != "": _run_headview.call_deferred()
	elif _t2v_dir != "": _run_t2v.call_deferred()
	elif _cam_dir != "": _run_camtest.call_deferred()
	elif _t22_dir != "":
		_t22 = T22Check.new()
		_t22.run.call_deferred(self, _t22_dir)
	elif _tele_dir != "": _run_telecheck.call_deferred()

var _kit_dir := ""
var _head_dir := ""
var _t2v_dir := ""
var _cam_dir := ""
var _tele_dir := ""
var _scenario_arg := ""
var _active_scenario_cfg: ScenarioConfig = null
var _default_combat_mode: StringName = Match.COMBAT_MODE_LEGACY_CP4
var _test_mv := Vector2.ZERO   # camtest: the keys a player would hold
var _test_rot := 0.0
var _test_fast := false
var _t22_dir := ""
var _t22: T22Check
var _t2v_mode := "third"   # third | mixed
var _film := ""      # march | melee: short clips for Movie Maker (--write-movie), no HUD or indicators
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
			"dust": atmosphere.dust.visible = false
			_:
				var prefixes := {"trees": ["cork_oak", "iberian_oak"], "understory": ["heather", "fern", "scrub", "rush", "straw"], "grass": ["tufts_"],
					"granite": ["granite_", "cliff_", "pebbles_", "stream_rocks_"]}
				for c in vegetation.get_children():
					for p in prefixes.get(w, []):
						if String(c.name).begins_with(p): c.queue_free()

# ─────────── scene dressing ───────────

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
	if _paused:
		if shell != null and shell.screen == "pause" and ev is InputEventKey and (ev as InputEventKey).pressed and not (ev as InputEventKey).echo and (ev as InputEventKey).keycode in [KEY_ESCAPE, KEY_P]:
			shell.close_pause()
		return
	if shell != null and shell.screen != "game":
		return                        # the shell owns the input on the menu / pause screens
	if match_node != null and _t1_input(ev): return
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
		if key == KEY_F2:
			var i := Atmosphere.PRESETS.find(atmosphere.preset)
			_apply_quality(Atmosphere.PRESETS[(i + 1) % Atmosphere.PRESETS.size()])
		elif key == KEY_O:
			hud_mode.visible = true
			_set_refine(not _refine)
		elif key == KEY_B:
			hud_mode.visible = true
			_set_b(not _b)
		elif key == KEY_F4:
			vegetation.set_grass_variant((vegetation.grass_variant % 3) + 1)
			if not _refine: _set_refine(true)
		elif key == KEY_F3: hud_perf.visible = not hud_perf.visible
		elif key == KEY_F12: _save_screenshot(OS.get_user_data_dir().path_join("tribola-%d.png" % Time.get_unix_time_from_system()))
		elif key == KEY_H:
			if hud != null: hud.toggle_help()
			else: hud_help.visible = not hud_help.visible
		elif key == KEY_ESCAPE:
			if shell != null and not shell.is_automated(): shell.toggle_pause()
			else: get_tree().quit()

func _apply_quality(p: String) -> void:
	atmosphere.apply_preset(p)
	vegetation.set_preset(p, _lod_hard)

## The A/B switch the demo uses: nothing moves, nothing is rebuilt, only the look changes (atmosphere, ground,
## water, grass). Same terrain, camera, resolution and preset on both sides.
func _set_refine(on: bool) -> void:
	_refine = on
	atmosphere.set_refine(on)
	terrain.set_refine(on)
	water.set_refine(on)
	vegetation.set_refine(on)
	if not on: _set_b(false)
	if hud_mode != null: hud_mode.text = _mode_text()

func _set_b(on: bool) -> void:
	_b = on
	if on: _set_refine(true)
	vegetation.set_b(on)
	if hud_mode != null: hud_mode.text = _mode_text()

func _mode_text() -> String:
	if _b: return "B1 vegetation  ·  B: A1  ·  O: base"
	return ("A1 refinement  ·  B: B1  ·  O: base   ·  F4: grass %d" % vegetation.grass_variant) if _refine \
		else "Base materials  ·  O: A1 refinement"

func _process(dt: float) -> void:
	if _paused: return
	var mv := Vector2.ZERO
	if _key(KEY_W) or _key(KEY_UP): mv.y += 1
	if _key(KEY_S) or _key(KEY_DOWN): mv.y -= 1
	if _key(KEY_A) or _key(KEY_LEFT): mv.x -= 1
	if _key(KEY_D) or _key(KEY_RIGHT): mv.x += 1
	var rot := (1.0 if _key(KEY_Q) else 0.0) - (1.0 if _key(KEY_E) else 0.0)
	var tilt := (1.0 if _key(KEY_Z) else 0.0) - (1.0 if _key(KEY_C) else 0.0)
	mv += _test_mv; rot += _test_rot
	if _third and tp.active:
		tp.update(dt, cam, _key(KEY_W), _key(KEY_S), _key(KEY_A), _key(KEY_D), _key(KEY_SHIFT) or _bot_run)
	else:
		rig.update(dt, mv, rot, tilt, _key(KEY_SHIFT) or _test_fast)
		_place_camera()
	if _shake > 0.0:
		cam.global_position += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _shake * 0.35
		_shake = maxf(0.0, _shake - dt * 1.6)
	_update_environment_view(dt)
	if match_node != null: _t1_frame(dt)
	_frames.append(dt * 1000.0)
	if _frames.size() > 600: _frames = _frames.slice(_frames.size() - 600)
	if hud_perf.visible and Engine.get_process_frames() % 15 == 0: hud_perf.text = _perf_text()

func _key(k: Key) -> bool:
	return Input.is_physical_key_pressed(k) if _shots_dir == "" else false

var _cam_lock := false   # evidence modes that place the camera themselves (head close-ups)

func _update_environment_view(dt: float) -> void:
	atmosphere.update_height(cam.global_position.y, terrain.height_at(cam.global_position.x, cam.global_position.z), dt)
	if not _lodseq: RenderingServer.global_shader_parameter_set("lod_cam", cam.global_position)
	if terrain.ground_mat != null: terrain.ground_mat.set_shader_parameter("camera_position", cam.global_position)

func _place_camera() -> void:
	if _cam_lock: return
	cam.global_position = rig.position()
	var t := rig.target()
	if cam.global_position.distance_to(t) > 0.01: cam.look_at(t, Vector3.UP)

# ─────────── HUD and performance ───────────

func _build_hud() -> void:
	var layer := CanvasLayer.new(); add_child(layer)
	var font := load("res://assets/fonts/eb-garamond-latin-400-normal.woff2") as FontFile
	var title_font := load("res://assets/fonts/cinzel-latin-700-normal.woff2") as FontFile
	var title := Label.new(); title.text = "SENTINEL"
	if _shots_dir == "": title.visible = false
	title.add_theme_font_override("font", title_font); title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(0.93, 0.86, 0.72)); title.add_theme_constant_override("outline_size", 6)
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	title.position = Vector2(28, 20); layer.add_child(title)
	hud_help = Label.new(); hud_help.visible = false
	hud_help.text = "T0.1 · the gorge\nMouse: drag = move · right button = turn · wheel = zoom\nWASD move · Q/E turn · Z/X tilt · 1–6 views\nO: A1 refinement / base · F4: grass variant\nF2 quality · F3 performance · F12 screenshot · H hide"
	hud_help.add_theme_font_override("font", font); hud_help.add_theme_font_size_override("font_size", 17)
	hud_help.add_theme_color_override("font_color", Color(0.92, 0.88, 0.80)); hud_help.add_theme_constant_override("outline_size", 5)
	hud_help.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	hud_help.position = Vector2(30, 62); layer.add_child(hud_help)
	hud_perf = Label.new(); hud_perf.visible = false
	hud_perf.add_theme_font_size_override("font_size", 14); hud_perf.add_theme_constant_override("outline_size", 4)
	hud_perf.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	hud_perf.anchor_left = 1.0; hud_perf.anchor_right = 1.0; hud_perf.offset_left = -330; hud_perf.offset_top = 20
	layer.add_child(hud_perf)
	hud_mode = Label.new()
	hud_mode.add_theme_font_size_override("font_size", 12)
	hud_mode.add_theme_constant_override("outline_size", 4)
	hud_mode.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	hud_mode.anchor_top = 1.0; hud_mode.anchor_bottom = 1.0
	hud_mode.offset_left = 30; hud_mode.offset_top = -30
	layer.add_child(hud_mode)
	hud_mode.visible = _a1_dir == "" and _b1_dir == ""
	hud_mode.text = _mode_text()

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
	if DisplayServer.get_name() == "headless": return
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


# ─────────── T1: the ambush ───────────

var match_node: Match
var hud: Hud
var sfx: Sfx
var troops: Troops
var body_factory: UnitFactory   # TRIBOLA PLAYGROUND V2: approved characters in the match
var nav: NavGrid
var selected: Squad
var _place_drag: Squad
var _shake := 0.0
var _speed := 1.0
var _paused := false
var _hint_t := 0.0
var _say_text := ""
var _say_t := 0.0
var _pend_b: Boulder   # a proposed lever band awaiting the player's second click
var _pend_sq: Squad
var _pend_t := 0.0
var _press_pos := Vector2.ZERO
var _fake_mouse := Vector2(-1, -1)   # autoplay: where a player's cursor would be (hover tips in the recordings)
var _auto_dir := ""
var _auto_until := 420.0   # --until=<s>: stop a recorded raid early (films)
var _fast := 1.0
var indicators := true   # rings, tags and silhouettes; off for the films
var _seed := 1

func _setup_t1(p_seed: int) -> void:
	sfx = Sfx.new(); add_child(sfx)
	troops = Troops.new()
	body_factory = UnitFactory.new(troops, Callable(terrain, "height_at"))
	body_factory.approved = not "--bodies=legacy" in OS.get_cmdline_user_args()
	# EXPERIMENTAL Lusitanian Heavy V1.5, off by default: --lh puts it in the ambush (the "guerreiro" warriors), the
	# scenarios/lh_*.json bring their own; --lh-reach=2.75 gives it the global spear; --lh-strict: a fallback is an error.
	body_factory.strict = "--lh-strict" in OS.get_cmdline_user_args()
	for arg in OS.get_cmdline_user_args():
		if arg == "--lh-reach=2.75":
			CombatProfiles.lh_weapon_id = &"spear"
		elif arg.begins_with("--lh-reach=") and arg != "--lh-reach=2.20":
			push_warning("--lh-reach takes 2.20 (spear_lh, the default) or 2.75 (the global spear); ignored: " + arg)
	add_child(body_factory)
	match_node = Match.new(valley, terrain, null, troops, sfx)
	match_node.lusitanian_heavy = "--lh" in OS.get_cmdline_user_args()
	match_node.make_body = body_factory.make
	match_node.diag_on = "--aidiag" in OS.get_cmdline_user_args()
	for arg in OS.get_cmdline_user_args():
		if arg == "--combat-mode=core_cp5": _default_combat_mode = Match.COMBAT_MODE_CORE_CP5
		elif arg == "--combat-mode=legacy_cp4": _default_combat_mode = Match.COMBAT_MODE_LEGACY_CP4
	match_node.combat_mode = _default_combat_mode
	if _scenario_arg != "":
		var sc_path := _scenario_arg if _scenario_arg.begins_with("res://") or _scenario_arg.begins_with("/") else "res://scenarios/%s.json" % _scenario_arg
		_active_scenario_cfg = ScenarioConfig.load_json(sc_path)
	add_child(match_node)
	match_node.ended.connect(_on_end)
	match_node.combat_events_emitted.connect(_present_events)
	match_node.shook.connect(_on_shake)
	match_node.hitstop.connect(_on_hitstop)
	Fx.prewarm(self)
	tp = ThirdPerson.new(terrain)
	tp.obstacle_limit = vegetation.camera_obstacles.limit
	hud = Hud.new(); add_child(hud)
	hud_help.visible = false
	_new_match(p_seed)

func _on_shake(k: float, at: Vector3) -> void:
	_shake = maxf(_shake, k * clampf(1.0 - cam.global_position.distance_to(at) / 140.0, 0.0, 1.0))

func _new_match(p_seed: int) -> void:
	if _third: _leave_third()
	body_factory.provisional.clear()
	body_factory.fallbacks.clear()
	pc = PlayerController.new()
	_secs_third = 0.0; _secs_tac = 0.0; _logged = false
	_seed = p_seed
	nav = NavGrid.new(valley, terrain, vegetation.blockers)
	match_node.nav = nav
	if _active_scenario_cfg != null and match_node.start_scenario(_active_scenario_cfg, p_seed):
		var c: Dictionary = _active_scenario_cfg.camera
		var cx := float(c.get("x", _active_scenario_cfg.anchor.x))
		var cz := float(c.get("z", _active_scenario_cfg.anchor.y))
		rig.frame(cx, cz, float(c.get("dist", 24.0)), float(c.get("yaw", 0.48)), float(c.get("pitch", 0.56)))
	else:
		match_node.combat_mode = _default_combat_mode
		match_node.start_new(p_seed)
		rig.frame(Valley.GORGE_X - 4.0, valley.centre(Valley.GORGE_X) + 6.0, 78.0, 0.2, 0.62)
	selected = match_node.lus[0] if not match_node.lus.is_empty() else null
	_paused = false
	_set_speed(1.0)
	match_node.set_process(true)
	hud.end_panel.visible = false
	# Only require the entire roster for the fixed, repeatable launch. Other seeds and
	# the lab can deliberately spawn fewer classes. A failed replacement always counts.
	var full := _slice_strict and match_node.active_scenario == null and p_seed == shell.playtest_seed
	battlefield_report = BattlefieldCheck.inspect(match_node, body_factory, full)
	var missing: Array = battlefield_report.issues
	if _slice_strict or _slice_public:
		print("TRIBOLA_ROSTER ", JSON.stringify(battlefield_report))
	if _slice_strict and (not missing.is_empty() or match_node.combat_mode != Match.COMBAT_MODE_CORE_CP5):
		push_error("Tribola playtest stopped. Check the roster and combat mode above.")
		get_tree().quit(4)
		return
	if _slice_public:
		_say("Diagnostic run · original Tribola figures and oxen", 10.0)
	elif not missing.is_empty() and body_factory.approved:
		_say("Provisional models or missing animation: %s." % ", ".join(missing), 10.0)
	battlefield_ready.emit()

## The CP5 array is cleared at the next tick. Do not retain it or expose mutable simulation objects.
func _present_events(batch: Array[CombatEvent]) -> void:
	if not presentation_events.has_connections(): return
	var snapshot: Array[Dictionary] = []
	for event in batch: snapshot.append(event.to_dict())
	presentation_events.emit(snapshot)

func _set_speed(k: float) -> void:
	_speed = k
	Engine.time_scale = 0.0 if _paused else k * _fast

## Public API for the game shell (feature/tribola-game-shell): start a new ambush. The shell resets through here,
## so a restart from the menus never builds a second world (no duplicated agents, audio or simulation).
func start_ambush(p_seed: int) -> void:
	_active_scenario_cfg = null
	_new_match(p_seed)
	hud.visible = true

## Public API for the experimental CP5.1e 3v3 skirmish reusing the same Match and core_cp5 engine.
func start_skirmish_3v3(p_seed: int) -> bool:
	_active_scenario_cfg = ScenarioConfig.load_json("res://scenarios/skirmish_3v3.json")
	if _active_scenario_cfg == null:
		return false
	_new_match(p_seed)
	hud.visible = true
	return true

func set_paused(p: bool) -> void:
	_paused = p
	_set_speed(_speed)
	if match_node != null: match_node.set_process(not p)
	if hud != null: hud.visible = shell == null or shell.screen != "menu"
	if _third and tp.active:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if p else Input.MOUSE_MODE_CAPTURED

func is_paused() -> bool:
	return _paused

func _on_end(st: Dictionary) -> void:
	if _third: _leave_third()
	hud.show_end(st, _seed)
	_log_match(st)
	battle_finished.emit(st.duplicate(true), _seed, match_node.combat_mode)

# ─────────── T2V: Viriato in the player's hands ───────────

var tp: ThirdPerson
var pc: PlayerController
var _third := false
var _secs_third := 0.0
var _secs_tac := 0.0
var _logged := false
var _hs_on := false
var _bot_run := false       # the evidence bot's Shift

func _hero() -> Agent:
	if match_node == null or match_node.lus.is_empty(): return null
	for sq in match_node.lus:
		for a in sq.members:
			if a.role == "viriato": return a
	return null

func _toggle_third() -> void:
	if _third: _leave_third(); return
	var m := match_node
	var hero := _hero()
	if m.phase != "battle" or hero == null or not hero.alive or hero.gone: return
	_third = true
	tp.enter(hero, cam, pc)
	var sq := hero.squad
	if sq.order in ["move", "pry", "take", "hold"]:
		m._cancel_task(sq)
		sq.order = "follow"
	sq.follow_hero = hero; sq.follow_yaw = hero.yaw
	troops.set_xray(false)   # the through-cover silhouettes are for the map view: close up they only ghost the men
	_say("Viriato: left click strikes (hold for more force), right click raises the shield, Q the javelin, V back to the tactical camera.", 6.0)

func _leave_third() -> void:
	_third = false
	var hero := _hero()
	tp.exit(cam)
	if hero != null and hero.squad.order == "follow":
		hero.squad.order = "hold"; hero.squad.leader = hero.squad.centroid()   # the band stays where it is
	if hero != null and hero.alive and not hero.gone:
		rig.frame(hero.position.x, hero.position.z, 45.0, 0.35, 0.55)
	hud.set_hero(false, 0.0, 0.0, 0.0, false)
	troops.set_xray(indicators)

## A blow freezes the game for a few hundredths of a second (real time), then it carries on.
func _on_hitstop(sec: float) -> void:
	if match_node != null and match_node.combat_mode == Match.COMBAT_MODE_CORE_CP5: return
	if _hs_on or not _third or _paused: return
	_hs_on = true
	Engine.time_scale = 0.06
	await get_tree().create_timer(sec, true, false, true).timeout
	_hs_on = false
	Engine.time_scale = 0.0 if _paused else _speed * _fast

## One line per finished match in the user data folder (and in the evidence runs): whether it was more fun lived as
## Viriato than commanded is for the player to say; this is what the game saw.
func _log_match(st: Dictionary) -> void:
	if _logged: return
	_logged = true
	var hero := _hero()
	var rec := {"seed": _seed, "secured": st.get("secured", 0), "men_out": st.get("men_out", 0), "lus_dead": st.get("lus_dead", 0),
		"rom_dead": st.get("rom_dead", 0), "time": st.get("time", 0.0), "secs_third_person": snappedf(_secs_third, 0.1),
		"secs_tactical": snappedf(_secs_tac, 0.1), "viriato_alive": hero != null and hero.alive, "hero": pc.stats if pc != null else {}}
	var path := (_auto_dir if _auto_dir != "" else OS.get_user_data_dir()).path_join("t2v-log.jsonl")
	var f := FileAccess.open(path, FileAccess.READ_WRITE) if FileAccess.file_exists(path) else FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.seek_end(); f.store_line(JSON.stringify(rec)); f.close()
	print("t2v ", JSON.stringify(rec))

## Screen-space pick of the nearest living agent (optionally of one side) under the cursor.
func _pick_agent(mp: Vector2, side := "") -> Agent:
	var best: Agent = null
	var bd := 34.0
	for a in match_node.agents:
		if not a.alive or a.gone or (side != "" and a.side != side): continue
		var wp := a.position + Vector3(0, 1.0, 0)
		if cam.is_position_behind(wp): continue
		var d := cam.unproject_position(wp).distance_to(mp)
		if d < bd: bd = d; best = a
	return best

func _pick_point(mp: Vector2, at: Vector3, radius_px: float) -> bool:
	return not cam.is_position_behind(at) and cam.unproject_position(at).distance_to(mp) < radius_px

func _t1_input(ev: InputEvent) -> bool:
	if _paused: return false          # the pause menu owns the input while paused
	var m := match_node
	if _third and tp.active and (ev is InputEventMouseMotion or ev is InputEventMouseButton):
		return tp.input(ev)   # in third person the mouse looks, strikes and guards: no orders, no picking
	if ev is InputEventKey and ev.pressed and not ev.echo:
		var key := (ev as InputEventKey).keycode
		if key == KEY_V: _toggle_third(); return true
		if key == KEY_F6:
			if _slice_strict or _slice_public:
				_say("Playtest model selection is locked.", 2.0)
				return true
			body_factory.approved = not body_factory.approved
			_new_match(_seed)
			if body_factory.approved and not battlefield_report.issues.is_empty(): return true
			_say("Figures: %s (the ambush restarts)." % ("approved characters" if body_factory.approved else "Tribola"), 3.0)
			return true
		if key == KEY_F5 and m.active_scenario != null:
			_new_match(_seed)
			_say("Skirmish restarted (seed %d)." % _seed, 2.0)
			return true
		if key == KEY_Q and _third and tp.active and m.phase == "battle": pc.toggle_aim(tp.hero); return true
		if key == KEY_F and _third and tp.active and m.phase == "battle" and m.combat_mode == Match.COMBAT_MODE_CORE_CP5:
			pc.bash_pressed = true; return true
		if key >= KEY_1 and key <= KEY_3 and _third and m.phase == "battle":
			var idx_3p := key - KEY_1
			if idx_3p < m.lus.size():
				_band_now(m.lus[idx_3p], (ev as InputEventKey).shift_pressed)
			return true
		if key == KEY_X and not _third and selected != null and selected.count() > 0:
			selected.gait_run = not selected.gait_run
			_say("%s: %s." % [selected.name, "run" if selected.gait_run else "walk"], 1.8)
			sfx.play("lever", _ground_at(selected.centroid()), -16.0)
			return true
		if key == KEY_G and not _third and selected != null and m.phase == "battle":
			if selected.prepared.is_empty(): _say("%s have no prepared order (Ctrl + right click to prepare one)." % selected.name, 3.0)
			else:
				var what := m.prepared_text(selected)
				m.execute_prepared(selected)
				_say("%s: %s, now." % [selected.name, what], 2.5)
			return true
		if key == KEY_R and _third and selected == tp.hero.squad:
			_say("To withdraw, the band returns to the tactical camera (V).", 3.0); return true
		if key >= KEY_1 and key <= KEY_3:
			var idx_tac := key - KEY_1
			if idx_tac < m.lus.size():
				var sq: Squad = m.lus[idx_tac]
				if sq.count() > 0: selected = sq
			return true
		match key:
			KEY_SPACE:
				m.give_signal(); return true
			KEY_R:
				if selected != null and m.phase == "battle": m.order_retreat(selected)
				return true
			KEY_T:
				_set_speed(2.0 if _speed == 1.0 else (3.0 if _speed == 2.0 else 1.0)); return true
			KEY_P:
				if shell != null and not shell.is_automated(): shell.toggle_pause()
				else: _paused = not _paused; _set_speed(_speed)
				return true
			KEY_ENTER, KEY_KP_ENTER:
				if m.phase == "place": m.begin_battle()
				elif m.phase == "end": _new_match(_seed)
				return true
			KEY_N:
				if m.phase == "end" or m.phase == "place": _new_match(_seed + 1)
				return true
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		var vp := get_viewport().get_visible_rect().size
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_press_pos = mb.position
			var a := _pick_agent(mb.position, "lus")
			if a != null:
				selected = a.squad
				if m.phase == "place": _place_drag = a.squad
				return true
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and m.phase == "battle" and _place_drag == null 				and mb.position.distance_to(_press_pos) < 5.0:
			var bl := _boulder_at(mb.position)
			if bl != null and _pick_agent(mb.position, "lus") == null:
				_pry(bl); return true
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and _place_drag != null:
			_place_drag = null
			return true
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and selected != null and selected.count() > 0:
			if m.phase == "end": return false
			if m.phase == "place" or Input.is_key_pressed(KEY_CTRL):
				if _prepare_at(mb.position, vp): return true
				if m.phase == "place":
					var g = rig.pick(mb.position.x, mb.position.y, vp.x, vp.y)
					if g != null: m.place_squad(selected, g)
				return true
			var foe := _pick_agent(mb.position, "rom")
			if foe != null:
				m.order_attack(selected, foe.squad, selected.wants_run(Input.is_key_pressed(KEY_SHIFT))); return true
			var bh := _boulder_at(mb.position)
			if bh != null:
				_pry(bh); return true
			if m.cart != null and not m.cart.gone and _pick_point(mb.position, m.cart.position + Vector3(0, 1.0, 1.5), 60.0):
				m.order_take(selected, m.cart); return true
			var p = rig.pick(mb.position.x, mb.position.y, vp.x, vp.y)
			if p != null:
				m.order_move(selected, p, selected.wants_run(Input.is_key_pressed(KEY_SHIFT)))
				_ping(p)
			return true
	if ev is InputEventMouseMotion and _place_drag != null:
		var mm := ev as InputEventMouseMotion
		var vp2 := get_viewport().get_visible_rect().size
		var g2 = rig.pick(mm.position.x, mm.position.y, vp2.x, vp2.y)
		if g2 != null: m.place_squad(_place_drag, g2)
		return true
	return false

## Ctrl + right click (or a right click on a target while placing): the selected band keeps an order for the signal.
## Returns false when nothing under the cursor makes an order to prepare (a bare ground click while placing).
func _prepare_at(mp: Vector2, vp: Vector2) -> bool:
	var m := match_node
	var sq := selected
	var foe := _pick_agent(mp, "rom")
	var own := _pick_agent(mp, "lus")
	var bh := _boulder_at(mp)
	if foe != null: m.prepare(sq, "attack", foe.squad, sq.wants_run(Input.is_key_pressed(KEY_SHIFT)))
	elif bh != null:
		if sq.worker() == null or sq.worker().ranged:
			_say("Only warriors can move a rock: pick the Wolves or the Bears.", 3.5); return true
		m.prepare(sq, "pry", bh)
	elif m.cart != null and not m.cart.gone and _pick_point(mp, m.cart.position + Vector3(0, 1.0, 1.5), 60.0): m.prepare(sq, "take", m.cart)
	elif own != null and own.squad == sq and Input.is_key_pressed(KEY_CTRL): m.prepare(sq, "stay")
	elif Input.is_key_pressed(KEY_CTRL):
		var p = rig.pick(mp.x, mp.y, vp.x, vp.y)
		if p == null: return true
		m.prepare(sq, "move", p, sq.wants_run(Input.is_key_pressed(KEY_SHIFT)))
	else:
		return false
	sfx.play("lever", _ground_at(sq.centroid()), -14.0)
	_say("%s, on signal: %s.  (G: now · as Viriato: key %d)" % [sq.name, m.prepared_text(sq), sq.key], 4.0)
	return true

func _ground_at(p: Vector2) -> Vector3:
	return Vector3(p.x, terrain.height_at(p.x, p.y), p.y)

## As Viriato, key 1-3: that band carries out its prepared order now; with none, it goes for what he is looking at (the
## Roman unit nearest the point under the middle of the screen, the cart, or that ground). The Lobos at his side go
## for a Roman there; without one they stay with him.
## `shift`: Shift held with the key, the band runs whatever its gait.
func _band_now(sq: Squad, shift := false) -> void:
	var m := match_node
	if sq.count() == 0: _say("%s are no longer in the field." % sq.name, 2.5); return
	if sq.order == "retreat": _say("%s are retreating." % sq.name, 2.5); return
	selected = sq
	sfx.play("shout", _ground_at(sq.centroid()), -6.0)
	if not sq.prepared.is_empty():
		if shift: sq.prepared["run"] = true   # a prepared walk can still be turned into a run at the moment of the order
		var what := m.prepared_text(sq)
		var at := m.prepared_point(sq)
		m.execute_prepared(sq)
		_say("%d · %s: %s." % [sq.key, sq.name, what], 3.0)
		if at != Vector3.INF: _ping(Vector2(at.x, at.z))
		hud.flash_card(sq)
		return
	var aim := _aim_point()
	var foe: Agent = null
	var bd := 9.0
	for a in m.agents:
		if a.side == "rom" and a.alive and not a.gone and a.p2().distance_to(aim) < bd: bd = a.p2().distance_to(aim); foe = a
	if foe != null:
		m.order_attack(sq, foe.squad, sq.wants_run(shift))
		_say("%d · %s attack %s." % [sq.key, sq.name, foe.squad.name], 3.0)
		_ping(foe.p2())
	elif sq == tp.hero.squad:
		sq.order = "follow"; sq.follow_hero = tp.hero
		_say("1 · The Wolves stay with you.", 2.5)
	elif m.cart != null and not m.cart.gone and m.cart.bundles > 0 and m.cart.p2().distance_to(aim) < 7.0:
		m.order_take(sq, m.cart)
		_say("%d · %s go to the cart." % [sq.key, sq.name], 3.0)
		_ping(m.cart.p2())
	else:
		var run := sq.wants_run(shift)
		m.order_move(sq, aim, run)
		_say("%d · %s %s to where you look." % [sq.key, sq.name, "run" if run else "walk"], 3.0)
		_ping(aim)
	hud.flash_card(sq)

var _jav_line: MeshInstance3D
var _jav_mark: MeshInstance3D

## The dotted flight path of the javelin in hand and a small mark where it will land (only while aiming).
func _update_jav_preview(on: bool) -> void:
	if _jav_line == null:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.albedo_color = Color(1.0, 0.88, 0.5, 0.85)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; mat.no_depth_test = true
		_jav_line = MeshInstance3D.new(); _jav_line.mesh = ImmediateMesh.new(); _jav_line.material_override = mat
		_jav_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_jav_line)
		_jav_mark = MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.14; sm.height = 0.28; _jav_mark.mesh = sm
		_jav_mark.material_override = mat; _jav_mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_jav_mark)
	_jav_line.visible = on; _jav_mark.visible = on
	if not on: return
	var h := tp.hero
	var from := h.position + Vector3(0, 1.65, 0) + Vector3(sin(tp.yaw), 0.0, cos(tp.yaw)) * 0.4
	var pts := Javelin.path(from, Javelin.launch_velocity(from, pc.aim_point), match_node)
	var im := _jav_line.mesh as ImmediateMesh
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in range(0, pts.size() - 1, 2):
		im.surface_add_vertex(pts[i]); im.surface_add_vertex(pts[i + 1])
	im.surface_end()
	_jav_mark.global_position = pts[pts.size() - 1]

## The ground under the middle of the screen (where Viriato looks), up to 120 m.
func _aim_point() -> Vector2:
	var o := cam.global_position
	var d := -cam.global_transform.basis.z
	for i in 240:
		var q := o + d * (0.5 * i)
		if q.y <= terrain.height_at(q.x, q.z): return Vector2(q.x, q.z)
	var far := o + d * 40.0
	return Vector2(far.x, far.z)

## The prepared orders on the map: a dashed line from each band to what it will go for.
var _prep_lines := {}

func _draw_prepared() -> void:
	var m := match_node
	for sq in m.lus:
		if not _prep_lines.has(sq):
			var mi := MeshInstance3D.new()
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.no_depth_test = true; mat.albedo_color = Color(1.0, 0.86, 0.42, 0.6); mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat.render_priority = 2
			mi.material_override = mat; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi); _prep_lines[sq] = mi
		var line: MeshInstance3D = _prep_lines[sq]
		var to := m.prepared_point(sq)
		line.visible = indicators and not _third and sq.count() > 0 and to != Vector3.INF
		if not line.visible: continue
		var a := sq.centroid(); var b := Vector2(to.x, to.z)
		var n := int(clampf(a.distance_to(b) / 1.2, 2.0, 160.0))
		var im := ImmediateMesh.new()
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(0, n, 2):
			var p0 := a.lerp(b, float(i) / n); var p1 := a.lerp(b, float(i + 1) / n)
			var side := (b - a).normalized().orthogonal() * 0.18
			var y0 := terrain.height_at(p0.x, p0.y) + 0.3; var y1 := terrain.height_at(p1.x, p1.y) + 0.3
			var v0 := Vector3(p0.x - side.x, y0, p0.y - side.y); var v1 := Vector3(p0.x + side.x, y0, p0.y + side.y)
			var v2 := Vector3(p1.x + side.x, y1, p1.y + side.y); var v3 := Vector3(p1.x - side.x, y1, p1.y - side.y)
			for v in [v0, v1, v2, v0, v2, v3]: im.surface_add_vertex(v)
		im.surface_end()
		line.mesh = im

## A short-lived marker where a move order lands.
func _ping(p: Vector2) -> void:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new(); tm.inner_radius = 0.8; tm.outer_radius = 1.0; mi.mesh = tm
	var mat := StandardMaterial3D.new(); mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.86, 0.4)
	mi.material_override = mat; mi.scale = Vector3(1, 0.1, 1)
	add_child(mi)
	mi.global_position = Vector3(p.x, terrain.height_at(p.x, p.y) + 0.1, p.y)
	var tw := create_tween(); tw.tween_property(mi, "scale", Vector3(0.2, 0.1, 0.2), 0.6); tw.tween_callback(mi.queue_free)

func _t1_frame(dt: float) -> void:
	var m := match_node
	if selected == null or selected.count() == 0:
		for sq in m.lus:   # the chosen band is gone (fallen or out of the field): the next one that still stands
			if sq.count() > 0: selected = sq; break
	for a in m.agents:
		a.ring.visible = indicators and not _third and a.alive and not a.gone and a.squad == selected
	if m.phase == "battle":
		if _third: _secs_third += dt
		else: _secs_tac += dt
	if _third and tp.active:
		var hero := tp.hero
		if not hero.alive or hero.gone:
			var sq := hero.squad
			_leave_third()
			for a in sq.alive_members(): a.disorder = maxf(a.disorder, 3.0)
			_say("Viriato fell. The band is disordered; the ambush continues.", 6.0)
		else:
			var sq2 := hero.squad
			# his band takes its bearings from where he goes, smoothed, not from the camera (looking round with the mouse
			# no longer sends the men running round him)
			sq2.follow_yaw = lerp_angle(sq2.follow_yaw, hero.yaw, 1.0 - exp(-dt / 0.6))
			# after a clash the band comes back to him (an attack whose target is gone, or an idle hold)
			if sq2.order == "hold" or (sq2.order == "attack" and (sq2.target_squad == null or sq2.target_squad.count() == 0 or sq2.target_squad.routed)):
				sq2.order = "follow"; sq2.follow_hero = hero
	var mp := _fake_mouse if _fake_mouse.x >= 0.0 else get_viewport().get_mouse_position()
	var hover = null if _third else _hover(mp)
	for b in m.boulders:
		b.hint_level = 2 if "--hint-all" in OS.get_cmdline_user_args() else 0 if (not indicators or m.phase == "end" or _third) else (2 if ((hover is Boulder and hover == b) or b.state == "prying") else 1)
	hud.place_tags(m, cam, selected, indicators and not _third, hover)
	if _third and tp.active:
		hud.set_hero(indicators, pc.hp_frac(), pc.stamina / maxf(pc.stamina_max, 1.0),
			pc.charge if pc.state == PlayerController.S.WINDUP else 0.0, tp.hero.blocking, pc.tier(), pc.jav, pc.aiming)
		_update_jav_preview(pc.aiming and indicators)
		tp.kick = maxf(tp.kick, pc.kick); pc.kick = 0.0
		pc.flash = maxf(0.0, pc.flash - dt * 2.5)
		var low := clampf((0.35 - pc.hp_frac()) / 0.35, 0.0, 1.0) * (0.45 + 0.2 * sin(m.time * 6.0))
		hud.set_danger(maxf(low, pc.flash * 0.75) if indicators else 0.0)
	else:
		hud.set_danger(0.0)
		if _jav_line != null: _update_jav_preview(false)
	_hint_t -= dt
	_say_t -= dt
	_pend_t -= dt
	if _hint_t <= 0.0:
		_hint_t = 0.25
		hud.refresh(m, selected, _speed, _paused)
		hud.set_objective(_objective() if indicators else "")
		_draw_prepared()
		hud.set_orders(_orders() if indicators else "")
		hud.set_hint(_say_text if _say_t > 0.0 and indicators else "")
	if not _third: _tip(mp, hover)
	else: hud.show_tip(mp, "", "", "")

## What the cursor is over: a perched boulder, the cart, or a Roman (null when none, and never over the panels).
func _hover(mp: Vector2):
	var m := match_node
	if not indicators or m.phase == "end": return null
	if m.phase == "battle":
		var foe := _pick_agent(mp, "rom")
		if foe != null: return foe
	var b := _boulder_at(mp)
	if b != null: return b
	if m.phase == "battle" and m.cart != null and not m.cart.gone and _pick_point(mp, m.cart.position + Vector3(0, 1.0, 1.5), 60.0): return "cart"
	return null

func _boulder_at(mp: Vector2) -> Boulder:
	for b in match_node.boulders:
		if b.state == "perched" and _pick_point(mp, b.global_position + Vector3(0, b.radius, 0), 46.0): return b
	return null

## The tip beside the cursor: what the thing is and whether (and why) an order on it works now.
func _tip(mp: Vector2, hover) -> void:
	var m := match_node
	if hover == null: hud.show_tip(mp, "", "", ""); return
	if hover is Boulder:
		var st := m.boulder_status(hover, selected)
		hud.show_tip(mp, st[0], st[1], st[2]); return
	if hover is Agent:
		var ok := m.phase == "battle" and selected != null and selected.count() > 0 and selected.order != "retreat"
		hud.show_tip(mp, "Romans · %s" % hover.squad.name, ("right click: %s attack" % selected.name) if ok else "", "ok"); return
	var cs := m.cart_status()
	if hover is String and not cs.is_empty(): hud.show_tip(mp, "Cart", "", "")

## Right click or click on a boulder: the selected band works it if it can. If it cannot (slingers), the nearest
## warrior band is only PROPOSED, with the time it needs, and nothing moves until the player clicks the boulder again
## (the proposal lapses after six seconds). A band never goes off on its own because of someone else's click.
func _pry(b: Boulder) -> void:
	var m := match_node
	if m.phase != "battle":
		_say("The rock is released during the ambush, when the column arrives."); return
	var sq := m.lever_squad(b, selected)
	if sq == null:
		_say("Only warriors can move a rock, and no squad is free."); return
	if sq != selected:
		if _pend_b == b and _pend_sq == sq and _pend_t > 0.0:
			_pend_b = null; _pend_sq = null
			selected = sq
			m.order_pry(sq, b)
			_say("%s will release the rock." % sq.name, 2.5)
			return
		_pend_b = b; _pend_sq = sq; _pend_t = 6.0
		_say("%s cannot move rocks. %s can release it (~%d s): click the rock again to confirm." % [
			selected.name, sq.name, int(round(m.walk_time(sq, b.stand_point()) + Boulder.PRY_TIME))], 6.0)
		return
	m.order_pry(sq, b)

func _say(t: String, secs := 3.5) -> void:
	_say_text = t; _say_t = secs
	hud.set_hint(t)

## The one thing to do now.
func _objective() -> String:
	var m := match_node
	if m.active_scenario != null:
		if m.phase == "end": return ""
		if not m.active_scenario.objectives.is_empty():
			return String(m.active_scenario.objectives[0].get("label", m.active_scenario.display_name))
		return m.active_scenario.display_name
	if _third and m.phase == "battle":
		if not m.signal_used: return "Close in on the column and give the signal (Space)"
		if m.rom_on_field() > 0: return "Cut the Romans down as Viriato"
	if m.phase == "place": return "Hide the squads in the scrub and the granite"
	if m.phase == "end": return ""
	if _carriers() > 0: return "Withdraw the squad with the load"
	if m.rom_on_field() == 0: return "Take the load that is left and withdraw"
	var fighting := m.signal_used
	for sq in m.lus:
		if sq.order in ["attack", "take", "retreat"]: fighting = true
	if fighting:
		var st := m.cart_status()
		if not st.is_empty() and st[2] != "done": return "Take the load from the cart"
		return "Withdraw the squads"
	for b in m.boulders:
		if b.state != "perched": return "The rock has fallen: give the signal (Space) and fall on the escort"
	return "Release a rock on the column and give the signal"

## Only the orders the chosen band can give right now.
func _orders() -> String:
	var m := match_node
	if m.active_scenario != null:
		if _third and m.phase == "battle":
			return "LMB: strike (hold: charge)   RMB: guard   F: shield bash   Q: swap weapon   Shift: run   1: allies   V: tactical AI   F5: restart seed %d" % _seed
		return "Right click: move / attack   1: select band   V: take control of Viriato   F5: restart seed %d   T: speed   P: pause" % _seed
	if _third and m.phase == "battle":
		return "Left click: strike (hold: stronger)     Right click: shield     Shift: run     Q: javelin     1–3: squad carries out its order (Shift: at a run)     Space: signal     V: tactical camera"
	if m.phase == "place": return "Drag a squad to hide it  ·  right click a Roman, a rock or the cart: order for the signal  ·  Enter: the column advances"
	if m.phase == "end" or selected == null or selected.count() == 0: return ""
	var o := PackedStringArray(["move", "attack"])
	for b in m.boulders:
		if b.state == "perched": o.append("release rock"); break
	if m.cart != null and not m.cart.gone and m.cart.bundles > 0: o.append("take load")
	var s := "Right click: " + " · ".join(o)
	s += "     X: " + ("walk" if selected.gait_run else "run")
	s += "     Ctrl + right click: prepare an order for the signal"
	if not selected.prepared.is_empty(): s += "     G: now"
	if not m.signal_used: s += "     Space: signal"
	s += "     R: withdraw     V: Viriato"
	return s

func _carriers() -> int:
	var n := 0
	for a in match_node.agents:
		if a.side == "lus" and a.alive and not a.gone and a.carrying: n += 1
	return n

# ─────────── autoplay: a full raid played with the player's own commands (evidence, performance, the objective) ─

## Best hiding place near `around`: reachable, dry, `dmin`..`dmax` m from the road, the most cover.
func _cover_spot(around: Vector2, dmin: float, dmax: float) -> Vector2:
	var m := match_node
	var best := around
	var bs := -INF
	for r in range(0, 30):
		for k in 16:
			var q := around + Vector2.from_angle(k * TAU / 16.0) * r * 1.5
			var off := absf(q.y - valley.road_z(q.x))
			if off < dmin or off > dmax or not nav.reachable(q.x, q.y) or valley.water_mask(q.x, q.y) > 0.05: continue
			var sc := minf(m._cover(q), 0.6) - r * 0.004   # enough cover to hide (0.3+), then the nearest
			if sc > bs: bs = sc; best = q
	return best

## Romans other than the escort within `r` m of the cart.
func _romans_near_cart(r: float) -> int:
	var m := match_node
	if m.cart == null: return 0
	var n := 0
	for a in m.agents:
		if a.side == "rom" and a.alive and not a.gone and not a.squad.escort and a.p2().distance_to(m.cart.p2()) < r: n += 1
	return n

func _escort() -> Squad:
	for r in match_node.rom:
		if r.escort: return r
	return null

## The bot uses only what the player has: placement, move, pry, signal, attack, take and withdraw orders, at
## times chosen from what is on screen (where the cart is, whether the escort still stands). No rule is changed.
func _run_autoplay() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DirAccess.make_dir_recursive_absolute(_auto_dir)
	var m := match_node
	var lobos: Squad = m.lus[0]
	var ursos: Squad = m.lus[1]
	var funds: Squad = m.lus[2]
	var b: Boulder = m.boulders[1]
	var bx := b.global_position.x
	# placement: Ursos at the lever, Lobos hidden ahead of the boulder by the road, slingers higher up in cover
	m.place_squad(ursos, b.stand_point())
	m.place_squad(lobos, _cover_spot(Vector2(bx + 12.0, valley.road_z(bx + 12.0) + 14.0), 12.0, 20.0))
	m.place_squad(funds, _cover_spot(Vector2(bx + 4.0, valley.road_z(bx + 4.0) + 24.0), 18.0, 30.0))
	rig.frame(bx, valley.road_z(bx) + 8.0, 70.0, 0.25, 0.6)
	for f in 40: await get_tree().process_frame
	_save_screenshot(_auto_dir.path_join("t2-a01-placement.jpg"))
	if DisplayServer.get_name() == "headless" and "--trace" not in OS.get_cmdline_user_args(): _fast = 3.0   # logic only, no frames to show: run it faster
	elif "--write-movie" in OS.get_cmdline_args(): _fast = 0.5   # recorded: game time = video time (the bot plays at ×2)
	m.begin_battle()
	_set_speed(2.0)
	var times := PackedFloat32Array()
	var log := []
	var done := {}
	var t0 := Time.get_ticks_msec()
	var signalled := -1.0
	var lobos_x := lobos.centroid().x
	var trace_t := 0.0
	var headless := DisplayServer.get_name() == "headless" or "--trace" in OS.get_cmdline_user_args()   # (trace: print the state every 5 s also in a window)
	print("place lobos=%s ursos=%s funds=%s boulder=%s lobos_cover=%.2f" % [lobos.centroid(), ursos.centroid(), funds.centroid(), Vector2(bx, b.global_position.z), m._cover(lobos.centroid())])
	while m.phase == "battle" and m.time < _auto_until and Time.get_ticks_msec() - t0 < 900000:
		await get_tree().process_frame
		if headless and m.time - trace_t > 5.0:
			trace_t = m.time
			var e := _escort()
			var line := "t=%.0f cart=%.1f mv=%s b=%d esc=%s/%s/%s lobos=%d %s disc=%s hid=%s ursos=%d %s funds=%d %s boulder=%s rom=%d near=%d" % [m.time,
				m.cart.station if m.cart else -1.0, m.cart.moving if m.cart else false, m.cart.bundles if m.cart else 0,
				e.count() if e else -1, e.order if e else "-", e.routed if e else false, lobos.count(), lobos.order, lobos.discovered, lobos.hidden,
				ursos.count(), ursos.order, funds.count(), funds.order, b.state, m.rom_on_field(), _romans_near_cart(30.0)]
			print(line)
			if m.lus_on_field() <= 2:
				for l in m.agents:
					if l.side == "lus" and l.alive and not l.gone:
						print("   last man %s sq=%s p=%s goal=%s hg=%s carry=%s disorder=%.1f order=%s leader=%s path=%d/%d reach=%s pass=%s spd=%.2f" % [l.role, l.squad.name, l.p2().round(), l.goal.round(), l.has_goal, l.carrying, l.disorder, l.squad.order, l.squad.leader.round(), l.squad.path_i, l.squad.path.size(), nav.reachable(l.p2().x, l.p2().y), nav.passable(l.p2().x, l.p2().y), l.speed_now])
						print("      wind=%.2f cd=%.2f stuck=%.1f sf=%.2f west=%s east=%s north=%s south=%s run=%s crouch=%s tgt=%s oneshot=%s" % [l.windup, l.cooldown, l._stuck, nav.speed_factor(l.p2().x, l.p2().y), nav.passable(l.p2().x - 0.6, l.p2().y), nav.passable(l.p2().x + 0.6, l.p2().y), nav.passable(l.p2().x, l.p2().y - 0.6), nav.passable(l.p2().x, l.p2().y + 0.6), l.running, l.crouch, l.target, l._oneshot])
			if ursos.count() > 0 and "--trace-ursos" in OS.get_cmdline_user_args():
				var w := ursos.alive_members()[0]
				print("   ursos lead=%s path=%d/%d end=%s detour=%s c=%s m0=%s goal=%s hg=%s tgt=%s reach=%s pass=%s" % [ursos.leader.round(), ursos.path_i, ursos.path.size(),
					ursos.path[ursos.path.size() - 1].round() if ursos.path.size() > 0 else Vector2.ZERO, ursos.detour, ursos.centroid().round(), w.p2().round(), w.goal.round(), w.has_goal,
					ursos.target_squad.name if ursos.target_squad else "-", nav.reachable(w.p2().x, w.p2().y), nav.passable(w.p2().x, w.p2().y)])
		times.append(get_process_delta_time() * 1000.0 / maxf(Engine.time_scale, 0.001))
		var cart := m.cart
		var cx := cart.station if cart != null else 0.0
		if not done.has("column") and cx > bx - 70.0:
			done["column"] = true
			rig.frame(cx + 10.0, valley.road_z(cx + 10.0) + 6.0, 30.0, 1.1, 0.25)
			for f in 6: await get_tree().process_frame
			_save_screenshot(_auto_dir.path_join("t2-a02-column.jpg"))
		# lever: when the cart is 30 m short of the boulder, so the boulder lands ahead of it
		if b.state == "perched" and ursos.order != "pry" and cx > bx - 30.0 and signalled < 0.0 and "--no-pry" not in OS.get_cmdline_user_args():
			# as a player would: the slingers happen to be selected, the cursor rests on the block, then a click
			rig.frame(bx, b.global_position.z, 42.0, 0.35, 0.72)   # on the ledge itself, from above the road
			selected = funds
			_set_speed(1.0)
			await _wait_sim(0.1)
			_fake_mouse = cam.unproject_position(b.global_position + Vector3(0, b.radius, 0))
			await _wait_sim(0.7)
			_save_screenshot(_auto_dir.path_join("t2-01-hover.jpg"))
			_pry(b)                       # the slingers cannot: the game proposes the Ursos
			await _wait_sim(0.6)          # (game seconds: a frame count is a different time headless and in a window)
			_pry(b)                       # the player confirms
			log.append([m.time, "pry (%s)" % selected.name])
			await _wait_sim(0.3)
			_fake_mouse = Vector2(-1, -1)
			_set_speed(2.0)
		if b.state == "prying" and not done.has("pry_shot"):
			done["pry_shot"] = true; _set_speed(1.0)
			for f in 25: await get_tree().process_frame
			_save_screenshot(_auto_dir.path_join("t2-02-prying.jpg"))
		if b.state == "rolling" and not done.has("roll"):
			done["roll"] = m.time; _set_speed(1.0)
		if done.has("roll") and not done.has("roll_shot") and m.time - float(done["roll"]) > 0.8:
			done["roll_shot"] = true
			_save_screenshot(_auto_dir.path_join("t2-a03-boulder.jpg"))
		# The strike: with the cart stopped by the boulder, let the rest of the column march on (only the escort is
		# alerted by a blocked road), then fall on the escort. The signal is kept for when the band is found first.
		var others := _romans_near_cart(30.0)
		if signalled < 0.0 and b.state == "rest" and not done.has("rest_t"): done["rest_t"] = m.time
		var strike := done.has("rest_t") and (others <= 4 or m.time - float(done["rest_t"]) > 60.0)
		if signalled < 0.0 and (strike or lobos.discovered or (b.state == "perched" and cx > lobos_x - 4.0)):
			var why := "strike on the escort" if strike else ("lobos found" if lobos.discovered else "cart level")
			signalled = m.time
			var esc := _escort()
			if strike and esc != null and esc.count() > 0:
				m.order_attack(lobos, esc); m.order_attack(funds, esc); m.order_attack(ursos, esc)
			else:
				m.give_signal()
			log.append([m.time, why])
			rig.frame(cx, valley.road_z(cx) + 10.0, 40.0, 0.35, 0.5)
		if signalled < 0.0: continue
		var esc2 := _escort()
		var escort_down := esc2 == null or esc2.count() == 0 or esc2.routed
		if ursos.order == "hold" and b.state != "perched" and not escort_down and esc2 != null:
			m.order_attack(ursos, esc2); log.append([m.time, "ursos attack escort"])
		# the escort is gone: Lobos go for the load; Ursos and the slingers keep the Romans off the cart
		if escort_down and lobos.count() > 0 and cart != null and not cart.gone and cart.bundles > 0 and lobos.order != "take" and lobos.order != "retreat":
			m.order_take(lobos, cart); log.append([m.time, "take"])
		for guard_sq in [ursos, funds]:
			if escort_down and cart != null and guard_sq.order != "retreat" and guard_sq.count() > 0 and (guard_sq.order != "attack" or guard_sq.target_squad == null or guard_sq.target_squad.count() == 0):
				var foe := m._nearest_roman_squad(cart.p2())
				if foe != null and foe.centroid().distance_to(cart.p2()) < 30.0: m.order_attack(guard_sq, foe); log.append([m.time, "%s cover cart" % guard_sq.name])
		if not done.has("melee") and m.time - signalled > 8.0:
			var near := _melee_spot()
			if near != Vector2.INF and valley.water_mask(near.x, near.y) < 0.05:
				done["melee"] = true
				indicators = false; troops.set_xray(false); hud.visible = false
				rig.frame(near.x, near.y, 8.0, 0.6, 0.2)
				for f in 4: await get_tree().process_frame
				_save_screenshot(_auto_dir.path_join("t2-a04-melee.jpg"))
				indicators = true; troops.set_xray(true); hud.visible = true
				rig.frame(cx, valley.road_z(cx) + 10.0, 40.0, 0.35, 0.5)
		if not done.has("cart_tag") and lobos.order == "take":
			done["cart_tag"] = true
			rig.frame(cx, valley.road_z(cx) + 6.0, 26.0, 0.5, 0.45)
			for f in 6: await get_tree().process_frame
			_save_screenshot(_auto_dir.path_join("t2-a05-cart.jpg"))
		var carriers := _carriers()
		if carriers > 0 and not done.has("carry_shot"):
			done["carry_shot"] = true
			_save_screenshot(_auto_dir.path_join("t2-a06-carrying.jpg"))
		# withdraw: the Lobos when they hold two bundles or the cart is empty; everyone once the load has left
		if not done.has("lobos_out") and (carriers >= 2 or (cart != null and cart.bundles == 0 and carriers > 0)):
			done["lobos_out"] = true; m.order_retreat(lobos); log.append([m.time, "lobos retreat"])
		if not done.has("all_out") and (done.has("lobos_out") and lobos.count() == 0 or m.time - signalled > 120.0):
			done["all_out"] = true
			for sq in m.lus: m.order_retreat(sq)
			log.append([m.time, "all retreat"]); _set_speed(3.0)
	_set_speed(1.0)
	for f in 30: await get_tree().process_frame
	_save_screenshot(_auto_dir.path_join("t2-a07-end.jpg"))
	var sorted := times.duplicate(); sorted.sort()
	var n := sorted.size()
	var report := {"adapter": RenderingServer.get_video_adapter_name(), "preset": atmosphere.preset, "frames": n,
		"p50_ms": sorted[n / 2] if n > 0 else 0.0, "p95_ms": sorted[int(n * 0.95)] if n > 0 else 0.0,
		"max_ms": sorted[n - 1] if n > 0 else 0.0, "agents": m.agents.size(), "stats": m.stats, "phase": m.phase,
		"seed": _seed, "orders": log, "diag": m.diag, "draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)}
	var fa := FileAccess.open(_auto_dir.path_join("autoplay.json"), FileAccess.WRITE)
	fa.store_string(JSON.stringify(report, "  ")); fa.close()
	print(JSON.stringify(report))
	get_tree().quit()

## Waits `sec` seconds of the match's own clock (frames are not seconds: headless runs at ×3 and a window at its refresh).
func _wait_sim(sec: float) -> void:
	var t0 := match_node.time
	while match_node.time - t0 < sec and match_node.phase == "battle": await get_tree().process_frame

## Where two men of opposite sides are closest to each other (for the close-combat shot), or INF.
func _melee_spot() -> Vector2:
	var best := Vector2.INF
	var bd := 2.5
	for a in match_node.agents:
		if a.side != "lus" or not a.alive or a.gone or a.target == null or not a.target.alive: continue
		var d := a.p2().distance_to(a.target.p2())
		if d < bd: bd = d; best = (a.p2() + a.target.p2()) * 0.5
	return best

# ─────────── kit check: the eight outfits close up, then the column marching (evidence for T1.1) ───────────

func _run_kitview() -> void:
	DirAccess.make_dir_recursive_absolute(_kit_dir)
	hud.visible = false
	troops.set_xray(false)
	var x0 := 186.0
	var outfits := ["lanceiro", "espadeiro", "guerreiro", "fundeiro", "chefe", "legionario", "velite", "centuriao"]
	var men: Array[Node3D] = []
	for i in outfits.size():
		var man := troops.make_man(outfits[i], i)
		add_child(man)
		var x := x0 + i * 1.5
		var z := valley.road_z(x)
		man.position = Vector3(x, terrain.height_at(x, z), z)   # facing +Z, as exported
		men.append(man)
	var poses := [["idle", "Idle_Shield", 0.4, "pole"], ["walk", "Walk", 0.3, "pole"], ["attack", "Sword_Attack", 0.38, "sword"], ["run", "Jog_Fwd", 0.2, "pole"], ["block", "Shield_OneShot", 0.25, "sword"]]
	var mid := x0 + 3.5 * 1.5
	for pz in poses:
		for man in men:
			var kitn: Dictionary = man.get_meta("kit", {})
			var mode: String = pz[3]
			if mode == "pole" and not kitn.has("pole"): mode = "javelin" if kitn.has("javelin") else "sword"
			for k in ["pole", "sword", "javelin"]:
				if kitn.has(k): (kitn[k] as Node3D).visible = k == mode
			if kitn.has("shield"):   # the shield is lifted when running, as Agent does in play
				var sn := kitn["shield"] as Node3D
				var rest: Transform3D = troops.shield_xform[String(sn.name)]
				sn.transform = Transform3D(rest.basis, rest.origin + rest.basis * Vector3(0, Agent.SHIELD_RUN_LIFT if pz[0] == "run" else 0.0, 0))
			var ap := man.get_node("Anim") as AnimationPlayer
			ap.play(pz[1]); ap.seek(pz[2], true); ap.speed_scale = 0.0
		var lus_c := x0 + 1.5; var rom_c := x0 + 6.0 * 1.5
		for view in [["front", mid, 9.5, 0.0, 0.12], ["side", mid, 9.5, PI / 2, 0.1], ["back3q", mid, 9.5, PI * 0.8, 0.18],
				["lus-close", lus_c, 4.2, 0.35, 0.1], ["rom-close", rom_c, 4.2, -0.35, 0.1], ["cent-close", x0 + 7.0 * 1.5, 2.4, -0.5, 0.05]]:
			rig.frame(view[1], valley.road_z(view[1]), view[2], view[3], view[4])
			for f in 8: await get_tree().process_frame
			_save_screenshot(_kit_dir.path_join("kit-%s-%s.jpg" % [pz[0], view[0]]))
	for man in men: man.queue_free()
	# the column marching: side and three-quarter views of the legionaries walking forward
	match_node.begin_battle()
	var t0 := Time.get_ticks_msec()
	var shots := 0
	while Time.get_ticks_msec() - t0 < 60000 and shots < 3:
		await get_tree().process_frame
		var sq: Squad = null
		for r in match_node.rom:
			if r.name == "First Cohort": sq = r
		if sq == null: break
		var c := sq.centroid()
		if c.x > 40.0 + shots * 14.0:
			var yaw: float = [PI / 2, PI * 0.28, PI * 0.72][shots]
			rig.frame(c.x, c.y, 11.0, yaw, 0.14)
			for f in 4: await get_tree().process_frame
			_save_screenshot(_kit_dir.path_join("march-%d.jpg" % shots))
			shots += 1
	get_tree().quit()

# ─────────── films: run with --write-movie <file.avi> --fixed-fps 30 -- --film=march|melee ───────────

## march: the column coming up the road at eye level. melee: a staged clash with the game's own systems (the Lobos
## hidden by the road, ordered onto the head of the column, as a player would), filmed close. No HUD, rings, tags
## or silhouettes; the camera only follows.
func _run_film() -> void:
	var m := match_node
	hud.visible = false; hud_perf.visible = false
	indicators = false; troops.set_xray(false)
	var lobos: Squad = m.lus[0]
	if _film == "melee":
		var x := 30.0
		m.place_squad(lobos, Vector2(x, valley.road_z(x) + 11.0))
	m.begin_battle()
	var dur := 16.0 if _film == "march" else 24.0
	var cam_p := Vector2.ZERO
	var ordered := false
	while m.time < dur:
		await get_tree().process_frame
		var col: Squad = null
		for r in m.rom:
			if not r.scouts and r.count() > 0 and (col == null or r.centroid().x > col.centroid().x): col = r
		if col == null: break
		var focus: Vector2
		if _film == "march":
			focus = col.centroid() + Vector2(4.0, 0.0)
			if cam_p == Vector2.ZERO: cam_p = focus
			cam_p = cam_p.lerp(focus, 0.04)
			rig.frame(cam_p.x, cam_p.y, 8.5, 1.15, 0.07)
		else:
			if not ordered and m.time > 3.0 and col.centroid().x > 12.0:
				m.order_attack(lobos, col); ordered = true
			# the middle of the men actually crossing swords (else the Lobos, else the column head)
			var sum := Vector2.ZERO
			var k := 0
			for a in m.agents:
				if a.alive and not a.gone and a.target != null and a.target.alive and a.p2().distance_to(a.target.p2()) < 3.5:
					sum += a.p2(); k += 1
			focus = sum / k if k > 0 else (lobos.centroid() if lobos.count() > 0 else col.centroid())
			if cam_p == Vector2.ZERO: cam_p = focus
			cam_p = cam_p.lerp(focus, 0.035)
			rig.frame(cam_p.x, cam_p.y, 9.5, 0.95, 0.17)
	get_tree().quit()

# ─────────── helmet check: heads close up from the side, the front and three-quarters, at rest, walking and striking ───

func _run_headview() -> void:
	DirAccess.make_dir_recursive_absolute(_head_dir)
	hud.visible = false
	troops.set_xray(false)
	_cam_lock = true
	var outfits := ["legionario", "centuriao", "velite", "chefe"]
	var x0 := 186.0
	var men: Array[Node3D] = []
	for i in outfits.size():
		var man := troops.make_man(outfits[i], i)
		add_child(man)
		var x := x0 + i * 3.0
		var z := valley.road_z(x)
		man.position = Vector3(x, terrain.height_at(x, z), z)
		men.append(man)
	var poses := [["idle", "Idle_Shield", 0.4, "sword"], ["walk", "Walk", 0.3, "pole"], ["attack", "Sword_Attack", 0.38, "sword"]]
	for pz in poses:
		for man in men:
			var kitn: Dictionary = man.get_meta("kit", {})
			var mode: String = pz[3]
			if mode == "pole" and not kitn.has("pole"): mode = "javelin" if kitn.has("javelin") else "sword"
			for k in ["pole", "sword", "javelin"]:
				if kitn.has(k): (kitn[k] as Node3D).visible = k == mode
			var ap := man.get_node("Anim") as AnimationPlayer
			ap.play(pz[1]); ap.seek(pz[2], true); ap.speed_scale = 0.0
		for f in 6: await get_tree().process_frame
		for i in men.size():
			var man := men[i]
			var sk := man.get_node("Skel") as Skeleton3D
			var hb := sk.find_bone("Head")
			var head: Vector3 = sk.global_transform * sk.get_bone_global_pose(hb).origin
			for view in [["side", Vector3(1, 0, 0)], ["front", Vector3(0, 0, 1)], ["q3", Vector3(0.7, 0, 0.7)], ["top", Vector3(0.1, 1.6, 0.35)]]:
				var d: Vector3 = (view[1] as Vector3).normalized()
				cam.global_position = head + d * 0.95 + Vector3(0, 0.12, 0)
				cam.look_at(head + Vector3(0, 0.1, 0), Vector3.UP)
				for f in 3: await get_tree().process_frame
				_save_screenshot(_head_dir.path_join("head-%s-%s-%s.jpg" % [outfits[i], pz[0], view[0]]))
	get_tree().quit()

# ─────────── T2V evidence: the same raid lived through Viriato (run with --write-movie; --t2v=<dir> [--t2v-mode=third|mixed]) ───

## A bot that sends the same input a player would (move, run, aim, left and right button) into the PlayerController
## through ThirdPerson: it walks Viriato at the nearest Roman, guards when a blow winds up, strikes (sometimes holding
## the swing to charge it) when in reach. `mixed` plays the approach and the signal from the tactical camera, goes
## into third person for the clash and comes back to give orders. HUD and indicators stay on, as a player sees them.
func _run_t2v() -> void:
	DirAccess.make_dir_recursive_absolute(_t2v_dir)
	var m := match_node
	var lobos: Squad = m.lus[0]
	m.place_squad(lobos, Vector2(30.0, valley.road_z(30.0) + 11.0))
	if _t2v_mode == "mixed":
		# the plan, made on the map before the column comes: slingers on the escort at the signal, Ursos stay hidden
		var esc := _escort()
		if esc != null: m.prepare(m.lus[2], "attack", esc)
		m.prepare(m.lus[1], "stay")
		selected = m.lus[2]
		rig.frame(60.0, valley.road_z(60.0) + 12.0, 120.0, 0.9, 0.85)
		for f in 30: await get_tree().process_frame
		_save_screenshot(_t2v_dir.path_join("t2v-mixed-plano.jpg"))
	rig.frame(24.0, valley.road_z(24.0), 36.0, 0.9, 0.5)
	for f in 10: await get_tree().process_frame
	m.begin_battle()
	_set_speed(1.0)
	var hero := _hero()
	tp.scripted = true
	var until := _auto_until if _auto_until < 400.0 else 70.0
	var guard_until := -1.0
	var swing_until := -1.0
	var swing_no := 0
	var took := false
	var back := false
	var shots := {}
	var fol := {"n": 0, "sum": 0.0, "min": INF, "max": 0.0, "between": 0}
	while m.phase == "battle" and m.time < until and hero.alive:
		await get_tree().process_frame
		var head := 0.0
		for r in m.rom:
			if not r.scouts and r.count() > 0: head = maxf(head, r.centroid().x)
		if _t2v_mode == "mixed" and not took and head > 12.0 and not m.signal_used:
			m.give_signal(); _say("Signal sent from the tactical camera.", 3.0)
		if not took and ((_t2v_mode == "third" and (head > 4.0 or m.time > 6.0 or lobos.discovered)) or (_t2v_mode == "mixed" and m.signal_used and m.time > 20.0)):
			took = true
			_toggle_third()
			tp.yaw = hero.yaw
		if not _third or not tp.active:
			if took and not back and _t2v_mode == "mixed": pass
			continue
		if _t2v_mode == "mixed" and not back and pc.stats["kills"] >= 3 and m.time > 40.0:
			back = true
			_leave_third()                               # back to the map to order the other bands
			selected = m.lus[1]
			m.order_attack(m.lus[1], m._nearest_roman_squad(hero.p2()))
			continue
		# the band that follows him: how far, and whether a man stands between the camera and him
		if m.time - float(shots.get("fm", -9.0)) > 0.5 and hero.squad.order == "follow":
			shots["fm"] = m.time
			var cpos := cam.global_position
			var hc := hero.position + Vector3(0, 1.3, 0)
			var seg := hc - cpos
			for a in hero.squad.alive_members():
				if a == hero: continue
				var dd := a.p2().distance_to(hero.p2())
				fol["n"] += 1; fol["sum"] += dd; fol["min"] = minf(fol["min"], dd); fol["max"] = maxf(fol["max"], dd)
				var ac := a.position + Vector3(0, 1.2, 0)
				var tt := clampf((ac - cpos).dot(seg) / seg.length_squared(), 0.0, 1.0)
				if tt < 0.95 and (cpos + seg * tt).distance_to(ac) < 0.6: fol["between"] += 1
		var tgt: Agent = null
		var bd := 70.0
		for a in m.agents:
			if a.side != "rom" or not a.alive or a.gone: continue
			var d := a.p2().distance_to(hero.p2())
			if d < bd: bd = d; tgt = a
		if tgt == null: pc.move = Vector2.ZERO; _bot_run = false; pc.run = false; continue
		var to := (tgt.p2() - hero.p2()).normalized()
		tp.yaw = lerp_angle(tp.yaw, atan2(to.x, to.y), 1.0 - exp(-0.016 * 7.0 * 1.0))
		pc.move = to if bd > 1.9 else Vector2.ZERO
		pc.run = bd > 9.0; _bot_run = pc.run
		if not m.signal_used and bd < 16.0 and _t2v_mode == "third": m.give_signal()
		if _t2v_mode == "mixed" and pc.stats["kills"] >= 2 and not shots.has("ursos"):
			shots["ursos"] = true
			_band_now(m.lus[1])   # key 2 as Viriato: the Ursos come where he looks
		# guard against a blow that is winding up on him
		var threat := false
		for a in m.agents:
			if a.side == "rom" and a.alive and a.windup > 0.05 and a.p2().distance_to(hero.p2()) < 2.8 and a.target == hero: threat = true
		if threat and m.time > guard_until and pc.state == PlayerController.S.FREE and swing_until < 0.0:
			guard_until = m.time + 0.55
		pc.block_down = m.time < guard_until
		# swing: tap or hold, alternately
		if pc.block_down: pc.attack_down = false
		elif bd < 2.3 and pc.state == PlayerController.S.FREE and swing_until < 0.0 and m.time > guard_until:
			swing_no += 1
			swing_until = m.time + (0.0 if swing_no % 3 != 0 else 1.1)
			pc.attack_down = true
		elif pc.attack_down and m.time >= swing_until:
			pc.attack_down = false
			swing_until = -1.0
		elif pc.state != PlayerController.S.FREE and not pc.attack_down:
			swing_until = -1.0
		if m.time - float(shots.get("t", -9.0)) > 4.0 and bd < 4.0 and int(shots.get("n", 0)) < 8:
			shots["t"] = m.time; shots["n"] = int(shots.get("n", 0)) + 1
			_save_screenshot(_t2v_dir.path_join("t2v-%s-%02d.jpg" % [_t2v_mode, int(shots["n"])]))
	pc.attack_down = false; pc.block_down = false
	var rec := {"mode": _t2v_mode, "time": m.time, "hero_alive": hero.alive, "hero_hp": hero.hp, "secs_third": snappedf(_secs_third, 0.1),
		"secs_tactical": snappedf(_secs_tac, 0.1), "stats": pc.stats, "rom_dead": m.stats["rom_dead"], "lus_dead": m.stats["lus_dead"], "diag": m.diag,
		"followers": {"samples": fol["n"], "mean_m": snappedf(fol["sum"] / maxf(fol["n"], 1), 0.01), "min_m": snappedf(fol["min"], 0.01) if fol["n"] > 0 else -1.0,
			"max_m": snappedf(fol["max"], 0.01), "between_camera_and_him": snappedf(float(fol["between"]) / maxf(fol["n"], 1), 0.001)}}
	var f := FileAccess.open(_t2v_dir.path_join("t2v-%s.json" % _t2v_mode), FileAccess.WRITE)
	f.store_string(JSON.stringify(rec, "  ")); f.close()
	print("t2v-bot ", JSON.stringify(rec))
	get_tree().quit()

# ─────────── T2V.1: tactical camera over the slopes (--camtest=<dir>) ───────────

## Scripted play of the tactical camera where it misbehaved: keyboard pans up and down both hillsides and over the
## cliff at three distances, a mouse drag toward the horizon (grazing picks), a wheel zoom with the cursor near the top
## of the screen, and a rotation on the slope. Per frame: camera height, its clearance over the ground around it, the
## height jump since the last frame. Writes camtest.json (worst values per scenario) and one view per scenario.
func _run_camtest() -> void:
	DirAccess.make_dir_recursive_absolute(_cam_dir)
	hud.visible = false
	match_node.visible = false
	var vp := get_viewport().get_visible_rect().size
	var out := {"scenarios": []}
	var scen := []
	for d in [10.0, 30.0, 80.0]:
		for xy in [[70.0, PI], [128.0, PI], [128.0, 0.0], [190.0, 0.0], [100.0, PI * 0.5]]:
			scen.append({"kind": "pan", "x": xy[0], "yaw": xy[1], "dist": d, "pitch": CameraRig.auto_pitch(d)})
	scen.append({"kind": "pan", "x": 128.0, "yaw": PI, "dist": 30.0, "pitch": 0.9})
	for d in [12.0, 30.0, 70.0]:
		scen.append({"kind": "drag", "x": 128.0, "yaw": PI, "dist": d, "pitch": CameraRig.auto_pitch(d)})
		scen.append({"kind": "zoom", "x": 70.0, "yaw": PI, "dist": d, "pitch": CameraRig.auto_pitch(d)})
	scen.append({"kind": "rotate", "x": 128.0, "yaw": 0.0, "dist": 12.0, "pitch": CameraRig.auto_pitch(12.0), "dz": 22.0})
	scen.append({"kind": "rotate", "x": 70.0, "yaw": 0.0, "dist": 8.0, "pitch": 0.08, "dz": -18.0})
	var all_worst := {"jump_y": 0.0, "min_clear": INF, "frames_under": 0, "frames": 0}
	for i in scen.size():
		var sc: Dictionary = scen[i]
		var x: float = sc["x"]
		rig.frame(x, valley.road_z(x) + float(sc.get("dz", 0.0)), sc["dist"], sc["yaw"], sc["pitch"])
		for f in 3: await get_tree().process_frame
		var worst := {"jump_y": 0.0, "jump_pos": 0.0, "min_clear": INF, "frames_under": 0, "frames": 0, "wobbles": 0, "jerk_sum": 0.0, "pitch_wobbles": 0}
		var prev := cam.global_position
		var pdy := 0.0
		var plook := -cam.global_transform.basis.z
		var pdl := 0.0
		var n := 240
		for f in n:
			var u := float(f) / n
			_test_mv = Vector2.ZERO; _test_rot = 0.0; _test_fast = false
			match sc["kind"]:
				"pan":
					_test_mv = Vector2(0, 1 if u < 0.5 else -1); _test_fast = true
				"rotate":
					_test_rot = 1.0
				"drag":
					if f == 0: rig.grab_start(vp.x * 0.5, vp.y * 0.6, vp.x, vp.y)
					var yy := vp.y * (0.6 - 0.55 * (u * 2.0 if u < 0.5 else 2.0 - u * 2.0))
					rig.grab_move(vp.x * 0.5 + 120.0 * sin(u * TAU), yy, vp.x, vp.y)
				"zoom":
					if f % 6 == 0: rig.zoom(-120.0 if u < 0.5 else 120.0, vp.x * 0.5, vp.y * 0.12, vp.x, vp.y)
			await get_tree().process_frame
			var p := cam.global_position
			var clear := INF
			for o in [Vector2.ZERO, Vector2(0.8, 0), Vector2(-0.8, 0), Vector2(0, 0.8), Vector2(0, -0.8)]:
				clear = minf(clear, p.y - terrain.height_at(p.x + o.x, p.z + o.y))
			worst["jump_y"] = maxf(worst["jump_y"], absf(p.y - prev.y))
			# tremor: the height going up then down (or the reverse) by more than 3 cm a frame, and its second difference
			var dy := p.y - prev.y
			if absf(dy) > 0.03 and absf(pdy) > 0.03 and signf(dy) != signf(pdy): worst["wobbles"] += 1
			worst["jerk_sum"] += absf(dy - pdy)
			pdy = dy
			var look := -cam.global_transform.basis.z
			var dl := look.y - plook.y
			if absf(dl) > 0.002 and absf(pdl) > 0.002 and signf(dl) != signf(pdl): worst["pitch_wobbles"] += 1
			pdl = dl; plook = look
			worst["jump_pos"] = maxf(worst["jump_pos"], p.distance_to(prev))
			worst["min_clear"] = minf(worst["min_clear"], clear)
			if clear < 0.3: worst["frames_under"] += 1
			worst["frames"] += 1
			prev = p
			if f == n / 2: _save_screenshot(_cam_dir.path_join("cam-%02d-%s-d%d.jpg" % [i, sc["kind"], int(sc["dist"])]))
		rig.grab_end()
		_test_mv = Vector2.ZERO; _test_rot = 0.0; _test_fast = false
		sc["worst"] = worst
		out["scenarios"].append(sc)
		all_worst["jump_y"] = maxf(all_worst["jump_y"], worst["jump_y"])
		all_worst["min_clear"] = minf(all_worst["min_clear"], worst["min_clear"])
		all_worst["frames_under"] += worst["frames_under"]
		all_worst["frames"] += worst["frames"]
		all_worst["wobbles"] = int(all_worst.get("wobbles", 0)) + worst["wobbles"]
		all_worst["pitch_wobbles"] = int(all_worst.get("pitch_wobbles", 0)) + worst["pitch_wobbles"]
		all_worst["jerk_sum"] = float(all_worst.get("jerk_sum", 0.0)) + worst["jerk_sum"]
		print("cam %02d %-6s d=%3d jump_y=%.2f jump_pos=%.2f min_clear=%.2f under=%d wob=%d pwob=%d jerk=%.1f" % [i, sc["kind"], int(sc["dist"]), worst["jump_y"], worst["jump_pos"], worst["min_clear"], worst["frames_under"], worst["wobbles"], worst["pitch_wobbles"], worst["jerk_sum"]])
	out["worst"] = all_worst
	var fa := FileAccess.open(_cam_dir.path_join("camtest.json"), FileAccess.WRITE)
	fa.store_string(JSON.stringify(out, "  ")); fa.close()
	print("camtest ", JSON.stringify(all_worst))
	get_tree().quit()

## A staged check of the combat feedback (T2.1a): Viriato in third person, a legionary set in front of him winds up a
## blow (the red mark), then Viriato guards it (sparks) and strikes back (dust). One capture at each moment.
func _run_telecheck() -> void:
	DirAccess.make_dir_recursive_absolute(_tele_dir)
	var m := match_node
	m.begin_battle()
	await _wait_sim(0.5)
	var hero := _hero()
	_toggle_third()
	tp.scripted = true
	var r: Agent = null
	for a in m.agents:
		if a.side == "rom" and a.role == "legionary": r = a; break
	var fwd := Vector2(sin(hero.yaw), cos(hero.yaw))
	for a in hero.squad.alive_members():   # his band waits well behind, out of the duel
		if a != hero: a.position = m._ground(hero.p2() - fwd * 14.0)
	hero.squad.order = "hold"; hero.squad.leader = hero.p2() - fwd * 14.0
	r.position = m._ground(hero.p2() + fwd * 1.7)
	r.squad.alerted = true
	tp.yaw = hero.yaw
	await _wait_sim(0.3)
	r.cooldown = 0.0; r.windup = 0.0
	r.attack(hero)
	await _wait_sim(0.3)
	_save_screenshot(_tele_dir.path_join("tele-1-aviso.jpg"))
	pc.block_down = true
	await _wait_sim(0.35)
	_save_screenshot(_tele_dir.path_join("tele-2-bloqueio.jpg"))
	pc.block_down = false
	await _wait_sim(0.2)
	pc.attack_down = true
	await _wait_sim(0.12)
	pc.attack_down = false
	await _wait_sim(0.25)
	_save_screenshot(_tele_dir.path_join("tele-3-golpe.jpg"))
	print("telecheck blocks=%d hits=%d" % [pc.stats["blocks"], pc.stats["hits"]])
	get_tree().quit()

# ─────────── A1 refinement: comparison run (--a1=<dir>) ───────────

## Original vs A1 from identical cameras, then the benchmark of both looks and of the four grass geometries.
## Vsync off, medium preset, one resolution, and the same orbit for both sides, so the numbers are comparable.
func _run_a1() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DirAccess.make_dir_recursive_absolute(_a1_dir)
	_apply_quality("medium")
	_set_refine(false)
	for i in VIEWS.size():
		_frame_view(i); _place_camera()
		await _a1_hold(50)
		_save_screenshot(_a1_dir.path_join("orig-%s.jpg" % VIEWS[i]["name"]))
	_set_refine(true)
	for i in VIEWS.size():
		_frame_view(i); _place_camera()
		await _a1_hold(50)
		_save_screenshot(_a1_dir.path_join("a1-%s.jpg" % VIEWS[i]["name"]))
	var report := {"adapter": RenderingServer.get_video_adapter_name(), "resolution": "1600x900", "preset": "medium",
		"build_ms": build_ms, "terrain": terrain.stats, "vegetation": vegetation.stats, "modes": [], "grass": []}
	for mode in [false, true]:
		_set_refine(mode)
		_apply_quality("medium")
		_frame_view(0); rig.yaw = 0.4
		await _a1_hold(90)
		report["modes"].append(await _a1_measure("a1" if mode else "original", 8.0, true))
	# the grass candidates: same camera, same 19 722 instances, only the geometry changes
	_set_refine(true)
	_apply_quality("medium")
	rig.frame(96.0, valley.road_z(96.0), 12.0, -1.62, 0.07)
	for v in [0, 1, 2, 3]:
		vegetation.set_grass_variant(v)
		await _a1_hold(40)
		_save_screenshot(_a1_dir.path_join("grass-v%d-ground.jpg" % v))
		var g: Dictionary = await _a1_measure("grass-v%d" % v, 5.0, false)
		g["triangles_per_tuft"] = vegetation.tuft_triangles(v)
		report["grass"].append(g)
	vegetation.set_grass_variant(vegetation.grass_variant)
	var f := FileAccess.open(_a1_dir.path_join("a1.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "  ")); f.close()
	print(JSON.stringify(report))
	get_tree().quit()

func _a1_hold(frames: int) -> void:
	for f in frames: await get_tree().process_frame

## Frame times (vsync off), FPS, draw calls and rendered triangles over `secs`, optionally on the benchmark orbit.
func _a1_measure(label: String, secs: float, orbit: bool) -> Dictionary:
	_frames.clear()
	var prim := 0.0; var calls := 0.0; var objs := 0.0; var n := 0
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < int(secs * 1000.0):
		if orbit:
			rig.yaw += 0.004
			rig.frame(128.0 + 40.0 * sin(rig.yaw), valley.centre(128.0), 70.0 + 60.0 * (0.5 + 0.5 * cos(rig.yaw * 2.0)), rig.yaw, 0.45)
		await get_tree().process_frame
		prim += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		calls += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		objs += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
		n += 1
	var k := maxf(n, 1)
	return {"label": label, "frames": n, "fps": snappedf(n / maxf(secs, 0.001), 0.1),
		"p50_ms": snappedf(_percentile(0.5), 0.01), "p95_ms": snappedf(_percentile(0.95), 0.01), "max_ms": snappedf(_percentile(1.0), 0.01),
		"draw_calls": int(calls / k), "triangles": int(prim / k), "objects": int(objs / k)}

# ─────────── B1 vegetation: comparison run (--b1=<dir>) ───────────

## A1 vs B1 from identical cameras, then the benchmark of both looks.
func _run_b1() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DirAccess.make_dir_recursive_absolute(_b1_dir)
	_apply_quality("medium")
	_set_b(false)
	for i in VIEWS.size():
		_frame_view(i); _place_camera()
		await _a1_hold(50)
		_save_screenshot(_b1_dir.path_join("a1-%s.jpg" % VIEWS[i]["name"]))
	_set_b(true)
	for i in VIEWS.size():
		_frame_view(i); _place_camera()
		await _a1_hold(50)
		_save_screenshot(_b1_dir.path_join("b1-%s.jpg" % VIEWS[i]["name"]))
	var report := {"adapter": RenderingServer.get_video_adapter_name(), "resolution": "1600x900", "preset": "medium",
		"build_ms": build_ms, "terrain": terrain.stats, "vegetation": vegetation.stats, "modes": []}
	for mode in [false, true]:
		_set_b(mode)
		_apply_quality("medium")
		_frame_view(0); rig.yaw = 0.4
		await _a1_hold(90)
		report["modes"].append(await _a1_measure("b1" if mode else "a1", 8.0, true))
	var f := FileAccess.open(_b1_dir.path_join("b1.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "  ")); f.close()
	print(JSON.stringify(report))
	get_tree().quit()
