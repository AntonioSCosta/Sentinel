extends SceneTree
## P3 — Real GTX 1060 Scalability Benchmark for SENTINEL Hybrid Combat V3.1.
## Benchmarks 48, 80, 120, and 200 soldiers in active melee at both 720p (1280x720) and 1080p (1920x1080),
## reporting real GPU FPS (avg/p50/p95), frame times (p50/p95/p99), simulation cost (p50/p95),
## renderer step cost, HUD sync cost, and bottleneck breakdown.

const COUNTS := [48, 80, 120, 200]
const RESOLUTIONS := [Vector2i(1280, 720), Vector2i(1920, 1080)]
const FRAMES_PER_POINT := 180

func _initialize() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var args := OS.get_cmdline_user_args()
	var res_list := RESOLUTIONS
	if "--720p" in args: res_list = [Vector2i(1280, 720)]
	elif "--1080p" in args: res_list = [Vector2i(1920, 1080)]

	print("=== SENTINEL Hybrid Combat V3.1 — GTX 1060 Scalability Benchmark ===")
	print("GPU Adapter: %s | VSync: OFF | Frames/point: %d\n" % [RenderingServer.get_video_adapter_name(), FRAMES_PER_POINT])

	var scene: PackedScene = load("res://scenes/hybrid_combat.tscn")
	var main: HybridMain = scene.instantiate()
	root.add_child(main)
	main.set_process(false)
	await _wait_frames(6)

	for res in res_list:
		DisplayServer.window_set_size(res)
		await _wait_frames(6)
		print("--- Resolution: %dx%d (actual viewport: %s) ---" % [res.x, res.y, str(root.size)])
		for n in COUNTS:
			await _bench_count(main, n)
		print("")

	main.queue_free()
	quit(0)

func _build_stress_encounter(map: EaglesRoadMap, total_n: int) -> Dictionary:
	var loaded := HybridEncounterAdapter.load_imported_scenario(HybridEncounterAdapter.MOUNTAIN_PASS_PATH, map)
	var enc: Dictionary = (loaded["encounter"] as Dictionary).duplicate(true)
	var half := total_n / 2
	var lus_rest := half - 1  # minus Viriato
	var rom_total := total_n - half

	# Distribute Lusitanians across the 5 Mountain Pass spawns
	var l_spawns: Array = enc["squads"]
	var per_lsq := lus_rest / l_spawns.size()
	var rem_l := lus_rest % l_spawns.size()
	for i in l_spawns.size():
		var cnt := per_lsq + (1 if i < rem_l else 0)
		var base_role := "fundeiro" if i == 4 else ("lanceiro" if i % 2 == 1 else "espadeiro")
		var roles: Array[String] = []
		for _k in cnt: roles.append(base_role)
		l_spawns[i]["roles"] = roles

	# Distribute Romans across the 4 Mountain Pass spawns
	var r_spawns: Array = enc["romans"]
	var per_rsq := rom_total / r_spawns.size()
	var rem_r := rom_total % r_spawns.size()
	for i in r_spawns.size():
		var cnt := per_rsq + (1 if i < rem_r else 0)
		var base_role := "velite" if (i % 2 == 0) else "legionario"
		var roles: Array[String] = []
		for _k in cnt: roles.append(base_role)
		r_spawns[i]["roles"] = roles
	return enc

func _bench_count(main: HybridMain, total_n: int) -> void:
	main._teardown_world()
	main.map = EaglesRoadMap.new()
	var enc := _build_stress_encounter(main.map, total_n)
	main.nav = Nav2D.new(main.map)
	main.sim = HybridSim.new(main.map, main.nav)
	main.map_renderer = MapRenderer2D.new()
	main.add_child(main.map_renderer)
	main.move_child(main.map_renderer, 0)
	main.map_renderer.setup(main.map)
	main.map_renderer.set_sky(0)
	main.battle_renderer = HybridRenderer.new()
	main.add_child(main.battle_renderer)
	main.move_child(main.battle_renderer, 1)

	main.sim.start_encounter(enc, HybridSim.ControlMode.MODE_A_TACTICAL, 147)
	main.battle_renderer.setup(main.sim, main.map_renderer)
	main.hud.hide_start_picker()
	main.hud.set_selected_scenario("mountain-pass")

	var sim := main.sim
	sim.select_all()
	sim.cmd_attack_area(sim.selected_squads(), sim.rom_squads[3].centroid())
	# Warm up 120 ticks into active multi-squad melee clash
	for _w in 120:
		sim.step()
	main.cam.frame(Vector2(620, 324), 1.85)
	main.battle_renderer.step_visuals(HybridSim.FIXED_DT)
	main.hud.sync(sim)
	await _wait_frames(8)

	var frame_ms: Array[float] = []
	var sim_ms: Array[float] = []
	var ren_ms: Array[float] = []
	var hud_ms: Array[float] = []
	var ai_tick_sim_ms: Array[float] = []
	var normal_sim_ms: Array[float] = []

	var prev_us := Time.get_ticks_usec()
	for _f in FRAMES_PER_POINT:
		var was_ai := (sim._ai_acc + HybridSim.FIXED_DT >= 0.15)
		var t0 := Time.get_ticks_usec()
		sim.step()
		var t1 := Time.get_ticks_usec()
		main.battle_renderer.step_visuals(HybridSim.FIXED_DT)
		var t2 := Time.get_ticks_usec()
		main.hud.sync(sim)
		var t3 := Time.get_ticks_usec()
		await process_frame
		var t4 := Time.get_ticks_usec()

		var sm := float(t1 - t0) / 1000.0
		sim_ms.append(sm)
		if was_ai: ai_tick_sim_ms.append(sm)
		else: normal_sim_ms.append(sm)
		ren_ms.append(float(t2 - t1) / 1000.0)
		hud_ms.append(float(t3 - t2) / 1000.0)
		frame_ms.append(float(t4 - prev_us) / 1000.0)
		prev_us = t4

	var f_avg := _mean(frame_ms); var f_p50 := _pct(frame_ms, 0.50); var f_p95 := _pct(frame_ms, 0.95); var f_p99 := _pct(frame_ms, 0.99)
	var s_p50 := _pct(sim_ms, 0.50); var s_p95 := _pct(sim_ms, 0.95)
	var r_p50 := _pct(ren_ms, 0.50); var h_p50 := _pct(hud_ms, 0.50)
	var gpu_wait_p50 := maxf(0.0, f_p50 - s_p50 - r_p50 - h_p50)
	var actual_n := sim.fighters.size()
	print("  N=%3d | FPS avg=%5.1f p50=%5.1f p95=%5.1f | frame p50=%5.2f p95=%5.2f p99=%5.2f ms | sim p50=%5.2f p95=%5.2f ms (norm=%4.2f ai=%4.2f) | ren=%4.2f hud=%4.2f draw/gpu=%4.2f ms" % [
		actual_n, 1000.0 / maxf(f_avg, 0.01), 1000.0 / maxf(f_p50, 0.01), 1000.0 / maxf(f_p95, 0.01),
		f_p50, f_p95, f_p99, s_p50, s_p95, _mean(normal_sim_ms), _mean(ai_tick_sim_ms), r_p50, h_p50, gpu_wait_p50])

func _wait_frames(n: int) -> void:
	for _i in n:
		await process_frame

func _mean(arr: Array[float]) -> float:
	if arr.is_empty(): return 0.0
	var s := 0.0
	for v in arr: s += v
	return s / float(arr.size())

func _pct(arr: Array[float], p: float) -> float:
	if arr.is_empty(): return 0.0
	var c := arr.duplicate()
	c.sort()
	var idx := clampi(int(round(float(c.size() - 1) * p)), 0, c.size() - 1)
	return float(c[idx])
