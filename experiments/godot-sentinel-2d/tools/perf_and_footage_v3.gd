extends SceneTree
## SENTINEL Hybrid Combat V3 — Real GTX 1060 Windowed Performance Benchmark & Gameplay Footage Capture.
## Usage:
##   godot --path . --resolution 1280x720 --script res://tools/perf_and_footage_v3.gd -- --perf
##   godot --path . --resolution 1280x720 --script res://tools/perf_and_footage_v3.gd -- --footage

const OUT_DIR := "C:/Users/joseb/OneDrive/Desktop/SENTINEL-Hybrid-Combat-V3/captures"

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if "--perf" in args:
		await _run_gpu_perf()
	elif "--footage" in args:
		await _run_footage_and_stills()
	else:
		await _run_gpu_perf()
	quit(0)

func _run_gpu_perf() -> void:
	DisplayServer.window_set_size(Vector2i(1280, 720))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _wait_frames(4)
	print("=== SENTINEL Hybrid Combat V3 — Real GPU Windowed Performance Benchmark ===")
	print("GPU Adapter: %s | Viewport: %s | VSync: OFF" % [RenderingServer.get_video_adapter_name(), str(root.size)])
	var scene: PackedScene = load("res://scenes/hybrid_combat.tscn")
	var main: HybridMain = scene.instantiate()
	root.add_child(main)
	await _wait_frames(8)

	await _bench_scenario(main, "o-vau", "O Vau (13 vs 20 · 33 units)", 360)
	await _bench_scenario(main, "mountain-pass", "Mountain Pass (24 vs 24 · 48 units)", 360)
	main.queue_free()

func _bench_scenario(main: HybridMain, sc_id: String, label: String, frames: int) -> void:
	main.set_process(false)
	main.start_skirmish_mode(HybridSim.ControlMode.MODE_A_TACTICAL, 147, sc_id)
	var sim := main.sim
	sim.select_all()
	sim.cmd_attack_area(sim.selected_squads(), sim.rom_squads[sim.rom_squads.size() - 1].centroid())
	# Warmup 120 ticks into active front-line melee clash
	for _w in 120:
		sim.step()
	main.cam.frame(sim.rom_squads[sim.rom_squads.size() - 1].centroid(), 1.95)
	main.battle_renderer.step_visuals(HybridSim.FIXED_DT)
	main.hud.sync(sim)
	await _wait_frames(10)

	var frame_ms: Array[float] = []
	var sim_ms: Array[float] = []
	var prev_us := Time.get_ticks_usec()
	for _f in frames:
		var s0 := Time.get_ticks_usec()
		sim.step()
		sim_ms.append(float(Time.get_ticks_usec() - s0) / 1000.0)
		main.battle_renderer.step_visuals(HybridSim.FIXED_DT)
		main.hud.sync(sim)
		await process_frame
		var now_us := Time.get_ticks_usec()
		frame_ms.append(float(now_us - prev_us) / 1000.0)
		prev_us = now_us

	var p50 := _pct(frame_ms, 0.50)
	var p95 := _pct(frame_ms, 0.95)
	var p99 := _pct(frame_ms, 0.99)
	var avg := _mean(frame_ms)
	var sp50 := _pct(sim_ms, 0.50)
	var sp95 := _pct(sim_ms, 0.95)
	print("  %-36s | FPS avg=%5.1f p50=%5.1f p95=%5.1f | frame p50=%5.2fms p95=%5.2fms p99=%5.2fms | sim p50=%4.2fms p95=%4.2fms" % [
		label, 1000.0 / maxf(avg, 0.01), 1000.0 / maxf(p50, 0.01), 1000.0 / maxf(p95, 0.01),
		p50, p95, p99, sp50, sp95])

func _run_footage_and_stills() -> void:
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await _wait_frames(4)
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(OUT_DIR + "/seq_pass")
	DirAccess.make_dir_recursive_absolute(OUT_DIR + "/seq_ovau")

	var scene: PackedScene = load("res://scenes/hybrid_combat.tscn")
	var main: HybridMain = scene.instantiate()
	root.add_child(main)
	main.set_process(false)
	await _wait_frames(8)

	# 1. Scenario picker showing Mountain Pass
	main.load_scenario("mountain-pass")
	main.hud.show_start_picker()
	await _wait_frames(5)
	await _snap(OUT_DIR + "/01_scenario_picker_v3.png")

	# 2. Mountain Pass 24v24 Sustained LINE Shield Wall Clash + 96-frame real gameplay sequence (8s @ 12fps)
	main.start_skirmish_mode(HybridSim.ControlMode.MODE_B_HYBRID, 147, "mountain-pass")
	var sim := main.sim
	for sq in sim.lus_squads:
		if sq.role != "fundeiro": sq.formation = Formation2D.FormationType.LINE
	sim.select_all()
	var focus := Vector2(540, 326)
	sim.cmd_move_or_defend([sim.lus_squads[0], sim.lus_squads[2], sim.lus_squads[3]], focus + Vector2(-18, 0), 0.0, true)
	sim.cmd_move_or_defend([sim.lus_squads[1]], focus + Vector2(36, 46), -0.6, true)
	for rsq in sim.rom_squads:
		rsq.alerted = true; rsq.order = "attack"; rsq.anchor = focus
		rsq.path = sim.nav.find_path(rsq.centroid(), focus); rsq.path_i = 0

	# Advance 7s into sustained clash
	for t in 420:
		sim.input_move = Vector2(0.45, 0.25) if t < 180 else Vector2.ZERO
		sim.input_aim_world = sim.rom_squads[3].centroid()
		sim.step()
	main.cam.frame(sim.rom_squads[3].centroid() + Vector2(-28, 0), 2.15)
	main.battle_renderer.step_visuals(0.03)
	main.hud.sync(sim)
	await _wait_frames(3)
	await _snap(OUT_DIR + "/02_mountain_pass_line_clash.png")

	# Capture 96 sequential gameplay frames (5 sim steps per captured frame = 8s real-time @ 12fps)
	for fi in 96:
		if fi == 24:
			# Flank charge in WEDGE!
			sim.lus_squads[1].formation = Formation2D.FormationType.WEDGE
			sim.cmd_attack_area([sim.lus_squads[1]], sim.rom_squads[3].centroid())
		elif fi == 48:
			# Hero javelin throw + trap trigger
			sim.input_aim_world = sim.rom_squads[3].centroid()
			sim.queue_hero_throw()
		for _s in 5:
			var r_t := sim.rom_squads[3].centroid()
			sim.input_aim_world = r_t
			if sim.hero != null and sim.hero.alive:
				var d := sim.hero.pos.distance_to(r_t)
				sim.input_move = (r_t - sim.hero.pos).normalized() if d > 34.0 else Vector2.ZERO
				if d <= 42.0 and (fi % 6) == 0:
					sim.queue_hero_attack()
				sim.input_block = (d <= 36.0 and (fi % 6) >= 3)
			sim.step()
		if sim.hero != null and sim.hero.alive:
			main.cam.frame(sim.hero.pos.lerp(sim.rom_squads[3].centroid(), 0.45), 2.15)
		main.battle_renderer.step_visuals(5.0 * HybridSim.FIXED_DT)
		main.hud.sync(sim)
		await process_frame
		await _snap(OUT_DIR + "/seq_pass/frame_%03d.png" % fi)
		if fi == 30:
			await _snap(OUT_DIR + "/03_mountain_pass_flank_ambush.png")

	# 4. Earlier Javelin Throw Anticipation close-up (throw_windup_t > 0 before ammo decrement!)
	main.start_skirmish_mode(HybridSim.ControlMode.MODE_B_HYBRID, 147, "mountain-pass")
	sim = main.sim
	var jtgt := sim.rom_squads[3].members[0]
	sim.hero.pos = sim.nav.project_passable(jtgt.pos + Vector2(-78, 8), jtgt.pos)
	sim.input_aim_world = jtgt.pos
	sim.input_move = Vector2.ZERO
	sim.queue_hero_throw()
	for _k in 4: sim.step()  # Right in the middle of throw_windup_t (frames 0..3 anticipation!)
	main.cam.frame(sim.hero.pos + Vector2(24, -4), 2.55)
	main.battle_renderer.step_visuals(0.02)
	main.hud.sync(sim)
	await _wait_frames(3)
	await _snap(OUT_DIR + "/04_mountain_pass_throw_anticipation.png")

	# 5. O Vau Mode B Direct Clash + 72-frame real gameplay sequence (6s @ 12fps)
	main.start_skirmish_mode(HybridSim.ControlMode.MODE_B_HYBRID, 147, "o-vau")
	sim = main.sim
	sim.select_all()
	sim.cmd_attack_area([sim.lus_squads[0], sim.lus_squads[1]], sim.rom_squads[0].centroid())
	for _t in 180:
		var r0 := sim.rom_squads[0].centroid()
		sim.input_aim_world = r0
		sim.input_move = (r0 - sim.hero.pos).normalized() if sim.hero.pos.distance_to(r0) > 32.0 else Vector2.ZERO
		sim.step()
	for fi in 72:
		var r0 := sim.rom_squads[0].centroid()
		for _s in 5:
			sim.input_aim_world = r0
			if sim.hero != null and sim.hero.alive:
				var d := sim.hero.pos.distance_to(r0)
				sim.input_move = (r0 - sim.hero.pos).normalized() if d > 30.0 else Vector2.ZERO
				if d <= 40.0 and (fi % 5) == 0: sim.queue_hero_attack()
				sim.input_block = (d <= 36.0 and (fi % 5) >= 3)
			sim.step()
		if sim.hero != null and sim.hero.alive:
			main.cam.frame(sim.hero.pos.lerp(r0, 0.35), 2.25)
		main.battle_renderer.step_visuals(5.0 * HybridSim.FIXED_DT)
		main.hud.sync(sim)
		await process_frame
		await _snap(OUT_DIR + "/seq_ovau/frame_%03d.png" % fi)
		if fi == 18:
			await _snap(OUT_DIR + "/05_ovau_direct_parry_clash.png")

	# 6. Mountain Pass Storm Rain & Organized Tactical Withdrawal
	main._cycle_sky() # Rain
	main.start_skirmish_mode(HybridSim.ControlMode.MODE_A_TACTICAL, 147, "mountain-pass")
	sim = main.sim
	sim.select_all()
	sim.cmd_retreat(sim.selected_squads())
	for _i in 45: sim.step()
	main.cam.frame(sim.exits[0]["center"] + Vector2(-110, 110), 1.90)
	main.battle_renderer.step_visuals(0.05)
	main.hud.sync(sim)
	await _wait_frames(3)
	await _snap(OUT_DIR + "/06_mountain_pass_rain_withdrawal.png")

	print("Captured 6 V3 keyframe stills + 168 real gameplay footage frames to: " + OUT_DIR)
	main.queue_free()

func _wait_frames(n: int) -> void:
	for _i in n:
		await process_frame

func _snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(path)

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
