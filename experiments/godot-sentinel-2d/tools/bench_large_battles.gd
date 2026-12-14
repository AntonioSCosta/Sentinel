extends SceneTree
## Real-Battle Scalability Benchmark & Hotspot Profiler for SENTINEL 2D.
## Measures BEFORE and AFTER across 25, 75, 150, and 300 active fighting soldiers on GTX 1060:
##   - Pure sim step timings (p50, p95, p99, avg, max ms/step) + sub-function microsecond breakdown
##   - Real windowed GTX 1060 render+sim timings (p50, p95, p99 ms, FPS, draw calls, sim steps/frame)
## Usage:
##   Godot_v4.7.2-stable_win64_console.exe --path <proj> --script res://tools/bench_large_battles.gd -- --out=<json> --label=BEFORE

var _out_path := ""
var _label := "BENCH"
var _is_headless := false
var _counts := [25, 75, 150, 300]

func _initialize() -> void:
	_is_headless = DisplayServer.get_name() == "headless"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_path = arg.substr(6)
		elif arg.begins_with("--label="):
			_label = arg.substr(8)
	call_deferred("_run")

func _run() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn")
	var main: Node = packed.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main.hud.show_menu(false)

	var report := {
		"label": _label,
		"gpu": RenderingServer.get_video_adapter_name(),
		"headless": _is_headless,
		"tiers": {},
	}

	print("=== SENTINEL 2D LARGE BATTLE BENCHMARK [%s] (%s) ===" % [_label, report["gpu"]])
	for n: int in _counts:
		var tier := await _bench_tier(main, n)
		report["tiers"][str(n)] = tier
		print("[%3d soldiers] SIM step p50=%.2fms p95=%.2fms p99=%.2fms avg=%.2fms | FRAME p50=%.2fms p95=%.2fms p99=%.2fms FPS=%.1f | steps/f=%.2f (max %d) dc=%d | kills=%d crits=%d" % [
			n,
			float(tier["sim_p50_ms"]), float(tier["sim_p95_ms"]), float(tier["sim_p99_ms"]), float(tier["sim_avg_ms"]),
			float(tier["frame_p50_ms"]), float(tier["frame_p95_ms"]), float(tier["frame_p99_ms"]), float(tier["fps_avg"]),
			float(tier["steps_per_frame_avg"]), int(tier["steps_per_frame_max"]), int(tier["draw_calls_avg"]),
			int(tier["combat_kills"]), int(tier["combat_crits"]),
		])
		var bd: Dictionary = tier["sim_breakdown_ms"]
		print("      Hotspots (avg ms/step): ai=%.3f  groups=%.3f  soldiers=%.3f  sep=%.3f  target=%.3f  proj+obj=%.3f" % [
			float(bd.get("ai_tick", 0.0)), float(bd.get("step_groups", 0.0)), float(bd.get("step_soldiers", 0.0)),
			float(bd.get("separation", 0.0)), float(bd.get("targeting", 0.0)), float(bd.get("proj_obj", 0.0)),
		])

	if not _out_path.is_empty():
		DirAccess.make_dir_recursive_absolute(_out_path.get_base_dir())
		var f := FileAccess.open(_out_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(report, "  "))
			f.close()

	main.sim.dispose()
	main.queue_free()
	await process_frame
	await process_frame
	quit(0)

## Builds a comparable, fully active real battle with exact total soldier count `n` (1/3 Lus, 2/3 Rom).
func _setup_scaled_battle(main: Node, total_n: int) -> void:
	main.start_scenario("convoy_ambush", 147, false)
	var sim: BattleSim2D = main.sim
	var map: EaglesRoadMap = main.map
	var nav: Nav2D = main.nav
	var planner: G4Planner2D = main.planner
	sim.dispose()

	planner.apply_ids(["obstruction_defile", "sling_perch_north"])
	main.map_renderer.sync_preparations(planner.selected)
	sim.mode = "prep"
	sim.sim_time = 0.0
	sim.tick_count = 0
	sim.signal_used = false
	sim.rally_cd = 0.0
	sim.horn_blown = false
	sim._ai_acc = 0.0
	sim._next_uid = 1000
	sim._spawn_objectives()

	var lus_target := 10 if total_n == 25 else (25 if total_n == 75 else (50 if total_n == 150 else 100))
	var rom_target := total_n - lus_target
	var lus_groups_n := lus_target / 5
	var rom_groups_n := maxi(2, int(round(float(rom_target) / 8.0)))

	# Spawn Lusitanian squads cleanly across North & South ambush groves + High Ridge
	var uid := 1
	var role_cycle := ["espadeiro", "lanceiro", "espadeiro", "fundeiro", "lanceiro"]
	for gi in lus_groups_n:
		var g := BattleSim2D.Group2D.new()
		g.id = gi + 1; g.key = (gi % 5) + 1; g.name = "Band %d" % (gi + 1); g.side = "lus"
		var band := gi % 3
		var tx := 14 + ((gi / 3) * 3) % 16
		var ty := 15 + ((gi / 9) % 3) if band == 0 else (24 + ((gi / 9) % 4) if band == 1 else 6 + ((gi / 9) % 2))
		var base_pos := nav.project_passable(map.tile_to_world(tx, ty), map.tile_to_world(20, 16))
		g.leader_pos = base_pos
		g.heading = PI * 0.5 if ty < 20 else -PI * 0.5
		g.target_heading = g.heading
		g.start_count = 5
		var role_base: String = role_cycle[gi % role_cycle.size()]
		g.formation = Formation2D.FormationType.WEDGE if role_base == "espadeiro" else (Formation2D.FormationType.COLUMN if role_base == "fundeiro" else Formation2D.FormationType.LINE)
		var slots := Formation2D.compute_slots(5, g.leader_pos, g.heading, g.formation, 52.0, nav)
		for k in 5:
			var r := "viriato" if (gi == 0 and k == 0) else role_base
			var wname: String = ScenarioConfig2D.WARRIOR_NAMES[(uid - 1) % ScenarioConfig2D.WARRIOR_NAMES.size()]
			var s := sim._make_soldier(uid, wname, "lus", r, r == "viriato", g, k, slots[k], g.heading)
			g.members.append(s)
			sim.units.append(s)
			uid += 1
		sim.lus_groups.append(g)

	# Spawn Roman convoy sections stretched along Eagles' Road
	var rom_left := rom_target
	for rgi in rom_groups_n:
		var cnt := rom_left if rgi == rom_groups_n - 1 else mini(rom_left, int(ceil(float(rom_left) / float(rom_groups_n - rgi))))
		rom_left -= cnt
		var rg := BattleSim2D.Group2D.new()
		rg.id = 200 + rgi; rg.name = "Century %d" % (rgi + 1); rg.side = "rom"; rg.ai_role = "convoy"
		rg.is_scout = (rgi % 3 == 0)
		var dist := lerpf(320.0, 52.0, float(rgi) / maxf(float(rom_groups_n - 1), 1.0))
		var sr := sim.sample_road(dist)
		rg.leader_pos = nav.project_passable(sr["pos"], sr["pos"])
		rg.heading = float(sr["heading"]); rg.target_heading = rg.heading
		rg.formation = Formation2D.FormationType.COLUMN
		rg.phase = "march"
		rg.start_count = cnt
		var role_r := "velite" if rg.is_scout else "legionario"
		var slots_r := Formation2D.compute_slots(cnt, rg.leader_pos, rg.heading, rg.formation, 46.0, nav)
		for k in cnt:
			var is_off := (rgi % 4 == 1 and k == 0)
			var s := sim._make_soldier(sim._next_uid, "Centurion" if is_off else role_r, "rom", role_r, is_off, rg, k, slots_r[k], rg.heading)
			if is_off: s.max_hp *= 1.45; s.hp = s.max_hp
			rg.members.append(s)
			sim.units.append(s)
			sim._next_uid += 1
		rg.set_path(sim._road_path_from(dist))
		sim.rom_groups.append(rg)

	sim.stats["lus_total"] = lus_target
	sim.stats["rom_total"] = rom_target
	sim._update_concealment()
	sim.begin_battle()

	# Warm up 3s into contact, then spring ambush so ALL units are actively clashing!
	for _i in 180:
		sim.step(BattleSim2D.FIXED_DT)
	sim.spring_ambush()
	# Order every non-slinger Lusitanian group to attack a distributed Roman section
	for gi in sim.lus_groups.size():
		var lg := sim.lus_groups[gi]
		if lg.members[0].role == "fundeiro":
			sim.cmd_hold([lg])
		else:
			var target_rg := sim.rom_groups[gi % sim.rom_groups.size()]
			sim.cmd_attack([lg], target_rg, true)
	# Step 2s more so melee lines are actively colliding before measuring!
	for _j in 120:
		sim.step(BattleSim2D.FIXED_DT)

	main.battle_renderer.clear_battlefield_fx()
	main.cam.frame(map.tile_to_world(26, 19), 1.85)

func _bench_tier(main: Node, total_n: int) -> Dictionary:
	_setup_scaled_battle(main, total_n)
	var sim: BattleSim2D = main.sim
	main.paused = true

	# ── Phase A: Pure Simulation Micro-Profiler (240 fixed 1/60s ticks) ──
	sim.reset_profile()
	sim.profile_enabled = true
	var sim_ms: Array[float] = []
	for _k in 240:
		if sim.mode != "battle": break
		var t0 := Time.get_ticks_usec()
		sim.step(BattleSim2D.FIXED_DT)
		sim_ms.append(float(Time.get_ticks_usec() - t0) / 1000.0)
	sim.profile_enabled = false
	var breakdown := sim.get_profile_avg_ms()

	sim_ms.sort()
	var s_p50 := _pct(sim_ms, 0.50)
	var s_p95 := _pct(sim_ms, 0.95)
	var s_p99 := _pct(sim_ms, 0.99)
	var s_max := sim_ms[sim_ms.size() - 1] if not sim_ms.is_empty() else 0.0
	var s_avg := _avg(sim_ms)

	# ── Phase B: Real Windowed GTX 1060 Full Render + Live Loop Benchmark (140 frames) ──
	_setup_scaled_battle(main, total_n)
	var alive_start := 0
	for u in sim.units:
		if u.alive and not u.extracted: alive_start += 1
	var prev_vsync := DisplayServer.window_get_vsync_mode()
	if not _is_headless:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		DisplayServer.window_move_to_foreground()
	main.paused = false
	for _w in 15:
		await process_frame

	var frame_ms: Array[float] = []
	var dc_arr: Array[int] = []
	var steps_arr: Array[int] = []
	var last_us := Time.get_ticks_usec()
	for _fi in 140:
		await process_frame
		var now_us := Time.get_ticks_usec()
		frame_ms.append(float(now_us - last_us) / 1000.0)
		last_us = now_us
		dc_arr.append(int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
		steps_arr.append(int(main.last_frame_sim_steps))
	main.paused = true
	if not _is_headless:
		DisplayServer.window_set_vsync_mode(prev_vsync)

	var alive_end := 0
	for u in sim.units:
		if u.alive and not u.extracted: alive_end += 1

	frame_ms.sort()
	var f_p50 := _pct(frame_ms, 0.50)
	var f_p95 := _pct(frame_ms, 0.95)
	var f_p99 := _pct(frame_ms, 0.99)
	var f_avg := _avg(frame_ms)
	var spf_sum := 0
	var spf_max := 0
	for st in steps_arr:
		spf_sum += st
		spf_max = maxi(spf_max, st)
	var dc_sum := 0
	for d in dc_arr: dc_sum += d

	return {
		"soldiers": total_n,
		"alive_start": alive_start,
		"alive_end": alive_end,
		"combat_kills": int(sim.stats["lus_dead"]) + int(sim.stats["rom_dead"]),
		"combat_crits": int(sim.stats["flank_crits"]),
		"combat_blocks": int(sim.stats["shield_blocks"]),
		"sim_p50_ms": snappedf(s_p50, 0.01),
		"sim_p95_ms": snappedf(s_p95, 0.01),
		"sim_p99_ms": snappedf(s_p99, 0.01),
		"sim_avg_ms": snappedf(s_avg, 0.01),
		"sim_max_ms": snappedf(s_max, 0.01),
		"sim_breakdown_ms": breakdown,
		"frame_p50_ms": snappedf(f_p50, 0.01),
		"frame_p95_ms": snappedf(f_p95, 0.01),
		"frame_p99_ms": snappedf(f_p99, 0.01),
		"frame_avg_ms": snappedf(f_avg, 0.01),
		"fps_avg": snappedf(1000.0 / maxf(f_avg, 0.01), 0.1),
		"steps_per_frame_avg": snappedf(float(spf_sum) / maxf(float(steps_arr.size()), 1.0), 0.02),
		"steps_per_frame_max": spf_max,
		"draw_calls_avg": dc_sum / maxi(dc_arr.size(), 1),
	}

static func _pct(sorted_arr: Array[float], p: float) -> float:
	if sorted_arr.is_empty(): return 0.0
	return sorted_arr[clampi(int(float(sorted_arr.size() - 1) * p), 0, sorted_arr.size() - 1)]

static func _avg(arr: Array[float]) -> float:
	if arr.is_empty(): return 0.0
	var s := 0.0
	for v in arr: s += v
	return s / float(arr.size())
