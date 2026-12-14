extends SceneTree
## Real-combat frame-time matrix for Sentinel 2D V0.2 (needs a real display; run on the target GPU):
##   godot --path . -s res://tools/perf_2d.gd -- [--seconds=30] [--out=perf.txt]
## Each row is the real simulation (spring_ambush: every group engages) rendered by the real game scene, vsync off.
## 25 / 75 / 150 = BattleSim2D.roster. The whole map is in view (the worst case for sprite count).
var main: Node
var seconds := 30.0
var out_path := ""
var lines: Array[String] = []

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seconds="): seconds = float(a.get_slice("=", 1))
		elif a.begins_with("--out="): out_path = a.get_slice("=", 1)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	_run.call_deferred()

func _config(roster: int, px: int, sky: int) -> void:
	main.sim.roster = roster
	main.start_with_seed(147, false)
	main.hud.show_menu(false)
	main.battle_renderer.set_sprite_size(px)
	main.map_renderer.set_sky(sky)
	main.planner.apply_ids(["obstruction_defile", "sling_perch_north"])
	main.map_renderer.sync_preparations(main.planner.selected)
	main._begin_ambush()
	main.hud.show_menu(false)
	main.cam.frame(Vector2(512, 320), 1.45)

func _measure(label: String) -> void:
	var frames: Array[float] = []
	var proc := 0.0
	var calls := 0.0
	var objs := 0.0
	var t0 := Time.get_ticks_usec()
	var last := t0
	var sprung := false
	while float(Time.get_ticks_usec() - t0) < seconds * 1e6:
		await process_frame
		var now := Time.get_ticks_usec()
		if frames.size() > 0 or now - t0 > 1.5e6:
			frames.append(float(now - last) / 1000.0)
			proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
			calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			objs += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
		last = now
		if not sprung and main.sim.mode == "battle" and float(now - t0) > 2.0e6:
			sprung = true
			main._spring_ambush()
	var n := frames.size()
	frames.sort()
	var avg := 0.0
	for v in frames: avg += v
	avg /= n
	var alive := 0
	var dead := 0
	for u in main.sim.units:
		if u.alive and not u.extracted: alive += 1
		elif not u.alive: dead += 1
	var line := "%s | %d people | %.1f s sim | avg %.2f ms (%.0f fps) | p95 %.2f | worst %.2f | script+process %.2f ms | draw calls %.0f | objects %.0f | alive %d dead %d" % [
		label, main.sim.units.size(), main.sim.sim_time, avg, 1000.0 / avg, frames[int(n * 0.95)], frames[-1], proc / n, calls / n, objs / n, alive, dead]
	print(line)
	lines.append(line)

func _run() -> void:
	await process_frame
	print("GPU: ", RenderingServer.get_video_adapter_name(), " · ", RenderingServer.get_current_rendering_method())
	lines.append("GPU: %s · %s" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_current_rendering_method()])
	for roster in [25, 75, 150]:
		for px in [24, 32]:
			_config(roster, px, 0)
			await _measure("roster %3d · %d px · day  " % [roster, px])
	for sky in [1, 2]:
		_config(150, 32, sky)
		await _measure("roster 150 · 32 px · %s" % ["rain ", "night"][sky - 1])
	if out_path != "":
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		f.store_string("\n".join(lines) + "\n")
	quit()
