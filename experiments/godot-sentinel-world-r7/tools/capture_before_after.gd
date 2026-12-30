extends SceneTree
## Captures all 12 mandatory before-and-after comparison screenshots using identical seed (147),
## identical world-km center, and identical visible world-km width regardless of CELL_PX.
## Also records live rendering frame-time percentiles and initial load/bake timing.
##
## Usage:
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --rendering-driver opengl3 --audio-driver Dummy \
##       --path experiments/godot-sentinel-world-r7 -s res://tools/capture_before_after.gd -- --mode=before

var _scene: Node2D
var _mode := "before"
var _out_dir := "res://docs/r7b1-evidence"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="):
			_mode = arg.trim_prefix("--mode=")
	var sub_dir := _out_dir + "/" + _mode
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(sub_dir))
	var t0 := Time.get_ticks_usec()
	var packed: PackedScene = load("res://scenes/main.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	_run_capture(sub_dir, t0)


func _focus_km(center_km: Vector2, visible_width_km: float) -> void:
	var cell_px: float = float(_scene.map_canvas.km_to_px(Vector2(1.0, 0.0)).x)
	var zoom := 1600.0 / maxf(1.0, visible_width_km * cell_px)
	zoom = clampf(zoom, 0.35, 3.0)
	_scene.camera.min_zoom = minf(_scene.camera.min_zoom, zoom)
	_scene.camera.max_zoom = maxf(_scene.camera.max_zoom, zoom)
	_scene.camera.focus_world_point(_scene.map_canvas.km_to_px(center_km), zoom)


func _snap(sub_dir: String, filename: String) -> void:
	for i in 4:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	var full := ProjectSettings.globalize_path(sub_dir + "/" + filename)
	img.save_png(full)
	print("  [%s] %s (%dx%d)" % [_mode.to_upper(), filename, img.get_width(), img.get_height()])


func _measure_frames(count: int) -> Dictionary:
	var times: Array[float] = []
	var prev := Time.get_ticks_usec()
	for i in count:
		await process_frame
		var now := Time.get_ticks_usec()
		times.append(float(now - prev) / 1000.0)
		prev = now
	times.sort()
	var sum := 0.0
	for t in times:
		sum += t
	return {
		"avg_ms": snappedf(sum / maxf(1.0, float(times.size())), 0.01),
		"p50_ms": snappedf(times[times.size() / 2], 0.01),
		"p95_ms": snappedf(times[mini(times.size() - 1, int(floor(times.size() * 0.95)))], 0.01),
	}


func _run_capture(sub_dir: String, t0_usec: int) -> void:
	for i in 6:
		await process_frame
	var init_ms := float(Time.get_ticks_usec() - t0_usec) / 1000.0

	# Advance deterministic seed 147 slightly so entities are active on the roads, then freeze midday light for consistent comparisons
	for i in 20:
		_scene.step_hours(0.25)
	_scene.set_speed(0)
	_scene.hours = 11.0

	# Place merchant, Roman patrol, and convoy clearly near the central road/crossing for shot 09 (deterministic)
	if _scene.ambient != null and _scene.ambient.entities.size() >= 10:
		for e in _scene.ambient.entities:
			if str(e.id) == "merchant_boutius":
				e.pos = Vector2(11.6, 13.5)
				e.moving = true
				e.facing_left = false
				e.path = [Vector2(14.5, 13.5), Vector2(18.5, 13.5)]
			elif str(e.id) == "patrol_2":
				e.pos = Vector2(15.6, 13.6)
				e.moving = true
				e.facing_left = true
				e.path = [Vector2(14.5, 13.5), Vector2(10.5, 13.5)]
			elif str(e.kind) == "convoy" and str(e.id).ends_with("0"):
				e.pos = Vector2(13.2, 14.3)
				e.moving = true
				e.facing_left = false
	_scene._sync_canvas()

	# --- 12. Fog-of-war comparison & 01. Starting valley (fog ACTIVE) ---
	_scene.map_canvas.show_fog = true
	_scene.company_pos = _scene.world.site_pos_km("vau")
	_scene._update_discovery()
	_scene.map_canvas.hover_preview = _scene.navigator.preview_route(_scene.company_pos, _scene.world.site_pos_km("ribeira"), "lus", _scene.open_paths)
	_scene._update_route_label(_scene.world.site_pos_km("ribeira"))
	_scene.select_site("ribeira")
	_scene._sync_canvas()
	_scene._refresh_hud()

	_focus_km(Vector2(12.0, 13.0), 28.0)
	await _snap(sub_dir, "01-starting-valley.png")

	_scene.selected_site = ""
	_scene._site_panel.visible = false
	_scene.map_canvas.hover_preview = {}
	_scene._lbl_route.text = _scene.tr_key("route_idle_hint")
	_scene._sync_canvas()
	_focus_km(Vector2(18.0, 14.0), 38.0)
	await _snap(sub_dir, "12-fog-of-war.png")
	var perf_fog := await _measure_frames(18)

	# Reveal all sites & open atlas view for clear geographic close-ups (shots 02..11)
	_scene.map_canvas.show_fog = false
	for s in _scene.world.all_sites:
		_scene.site_intel[str(s.id)] = "known"
	_scene.open_paths["shallows_north"] = true
	_scene.open_paths["pass_herminio"] = true
	_scene._sync_canvas()
	_scene._refresh_hud()

	# 02. Woodland (Dark Wood Refuge + Boar Thicket)
	_focus_km(Vector2(10.0, 13.5), 16.0)
	await _snap(sub_dir, "02-woodland.png")

	# 03. Mountain region (Herminius Highlands: Souto, Covao, Lancia, Goatherds' Pass)
	_focus_km(Vector2(21.5, 7.0), 26.0)
	await _snap(sub_dir, "03-mountain-region.png")

	# 04. River and ford (Rio Zezere + Vau Ford + Castra Alta Bridge)
	_focus_km(Vector2(15.0, 16.0), 15.0)
	await _snap(sub_dir, "04-river-and-ford.png")

	# 05. Rural settlement (Ribeira farming village)
	_focus_km(_scene.world.site_pos_km("ribeira"), 13.0)
	await _snap(sub_dir, "05-rural-settlement.png")

	# 06. Lusitanian castro (Castro do Penedo & Lancia)
	_focus_km(_scene.world.site_pos_km("penedo") + Vector2(1.0, 0.5), 13.0)
	await _snap(sub_dir, "06-lusitanian-castro.png")

	# 07. Roman camp (Castra Alta + Via Romana + Bridge)
	_focus_km(_scene.world.site_pos_km("fort_alta") + Vector2(-1.5, 0.0), 14.0)
	await _snap(sub_dir, "07-roman-camp.png")

	# 08. Agricultural region (Ribeira & Lameiro central valley farms)
	_focus_km(Vector2(23.0, 14.0), 18.0)
	await _snap(sub_dir, "08-agricultural-region.png")

	# 09. Travelling merchant and Roman patrol (Vau -> Ribeira road)
	_focus_km(Vector2(13.5, 13.8), 11.5)
	await _snap(sub_dir, "09-merchant-and-patrol.png")

	# 10. Full regional overview (all 48x32 km)
	_focus_km(Vector2(24.0, 16.0), 48.0)
	await _snap(sub_dir, "10-full-regional-overview.png")
	var perf_min_zoom := await _measure_frames(18)

	# 11. Maximum practical zoom (Vau, company, river edge, woods, Oxthraca)
	_focus_km(_scene.world.site_pos_km("vau") + Vector2(1.2, 0.2), 9.0)
	await _snap(sub_dir, "11-maximum-zoom.png")
	var perf_max_zoom := await _measure_frames(18)

	# Bonus atmosphere showcases (night moonlit hearths + rain overcast mist)
	if _mode == "after":
		_scene.set_weather_mood("night")
		_focus_km(Vector2(12.5, 13.5), 22.0)
		await _snap(sub_dir, "13-night-atmosphere.png")

		_scene.set_weather_mood("rain")
		_focus_km(Vector2(14.5, 14.0), 14.5)
		await _snap(sub_dir, "14-rain-atmosphere.png")
		_scene.set_weather_mood("auto")

	var metrics := {
		"mode": _mode,
		"init_total_ms": snappedf(init_ms, 0.1),
		"bake_ms": snappedf(_scene.map_canvas.last_bake_ms, 0.1),
		"mem_static_mb": snappedf(float(OS.get_static_memory_usage()) / (1024.0 * 1024.0), 0.01),
		"frame_fog": perf_fog,
		"frame_min_zoom": perf_min_zoom,
		"frame_max_zoom": perf_max_zoom,
	}
	var mf := FileAccess.open(ProjectSettings.globalize_path(sub_dir + "/metrics.json"), FileAccess.WRITE)
	mf.store_string(JSON.stringify(metrics, "  "))
	mf.close()
	print("METRICS (%s): %s" % [_mode, JSON.stringify(metrics)])
	quit(0)
