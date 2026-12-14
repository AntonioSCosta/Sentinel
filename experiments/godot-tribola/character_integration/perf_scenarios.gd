extends SceneTree
## REAL-HARDWARE frame cost of a playable scenario, windowed, vsync off: main.tscn exactly as the game boots it (the
## scenario and flags are main.gd's own), the AI plays, the camera is the scenario's own (or, mode "cart", parked 9 m from
## the Roman cart). Writes frame-time percentiles, draw calls, objects, primitives and video memory.
##   godot --path . --resolution 1920x1080 --disable-vsync -s res://character_integration/perf_scenarios.gd -- \
##     --scenario=lh_group_30 [--perf-mode=ambush|cart] [--perf-seconds=20] [--perf-label=x] --perf-out=<abs json>
## Without --scenario: the Tribola ambush with --lh; "ambush" starts the battle, "cart" also frames the cart.

var main: Node
var label := ""
var out := ""
var mode := ""
var seconds := 20.0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--perf-out="): out = a.substr(11)
		elif a.begins_with("--perf-mode="): mode = a.substr(12)
		elif a.begins_with("--perf-seconds="): seconds = float(a.substr(15))
		elif a.begins_with("--perf-label="): label = a.substr(13)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	_run.call_deferred()


func _pct(a: Array, p: float) -> float:
	var s := a.duplicate(); s.sort()
	return s[clampi(int(p * (s.size() - 1)), 0, s.size() - 1)]


func _run() -> void:
	for f in 8: await process_frame
	main.shell.set_automated(true)
	main.set_paused(false)
	main.hud_perf.visible = false
	var m: Match = main.match_node
	if mode != "":
		var lobos: Squad = m.lus[0]
		m.place_squad(lobos, Vector2(30.0, main.valley.road_z(30.0) + 11.0))
		m.begin_battle()
	var ordered := false
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var frames: Array = []
	var rcpu: Array = []; var rgpu: Array = []; var tproc: Array = []; var tphys: Array = []
	var dc: Array = []; var obj: Array = []; var prim: Array = []
	var t := 0.0
	var wait := 3.0   # let shaders compile and the first frames settle
	var t_all := 0.0
	while t < seconds:
		var t0 := Time.get_ticks_usec()
		await process_frame
		var dt := (Time.get_ticks_usec() - t0) / 1000.0
		t_all += dt / 1000.0
		if mode != "" and not ordered and m.time > 3.0:
			for r in m.rom:
				if not r.scouts and r.count() > 0:
					m.order_attack(m.lus[0], r); ordered = true; break
		if mode == "cart" and m.cart != null and not m.cart.gone:
			main.rig.frame(m.cart.position.x, m.cart.position.z, 9.0, 0.9, 0.35)
		if t_all < wait: continue
		t += dt / 1000.0
		frames.append(dt)
		var vp := root.get_viewport_rid()
		rcpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp)); rgpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		tproc.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0); tphys.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		dc.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		obj.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME))
		prim.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	var avg := 0.0
	for f in frames: avg += f
	avg /= frames.size()
	var res := {"label": label, "scenario": main._scenario_arg, "args": OS.get_cmdline_user_args(), "mode": mode,
		"gpu": RenderingServer.get_video_adapter_name(), "resolution": str(root.size), "frames": frames.size(),
		"fps_avg": snappedf(1000.0 / avg, 0.1), "frame_ms_avg": snappedf(avg, 0.01), "frame_ms_p50": snappedf(_pct(frames, 0.5), 0.01),
		"frame_ms_p95": snappedf(_pct(frames, 0.95), 0.01), "frame_ms_p99": snappedf(_pct(frames, 0.99), 0.01), "frame_ms_max": snappedf(frames.max(), 0.01),
		"render_cpu_ms_p50": snappedf(_pct(rcpu, 0.5), 0.01), "render_gpu_ms_p50": snappedf(_pct(rgpu, 0.5), 0.01), "script_process_ms_p50": snappedf(_pct(tproc, 0.5), 0.01), "physics_process_ms_p50": snappedf(_pct(tphys, 0.5), 0.01),
		"draw_calls_p50": _pct(dc, 0.5), "objects_p50": _pct(obj, 0.5), "triangles_p50": _pct(prim, 0.5),
		"video_mem_mb": snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0, 1.0),
		"texture_mem_mb": snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0, 1.0),
		"static_mem_mb": snappedf(OS.get_static_memory_usage() / 1048576.0, 1.0),
		"agents": m.agents.size(), "alive": m.agents.filter(func(a): return a.alive).size()}
	print("PERF | ", JSON.stringify(res))
	if out != "":
		var old: Array = []
		if FileAccess.file_exists(out):
			old = JSON.parse_string(FileAccess.get_file_as_string(out))
		old.append(res)
		FileAccess.open(out, FileAccess.WRITE).store_string(JSON.stringify(old, "  "))
	quit()
