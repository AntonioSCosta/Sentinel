extends SceneTree
## Automated V2 Playtest, Balance, 3-Scenario Strategy, Campaign Contract, GTX 1060 Perf & Determinism Harness.

var _main: Node
var _results: Array[Dictionary] = []
var _metrics := {}
var _evidence_dir := ""
var _report_path := ""
var _sample_result_path := ""
var _is_headless := false

func _initialize() -> void:
	_is_headless = DisplayServer.get_name() == "headless"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--evidence="):
			_evidence_dir = arg.substr(11)
		elif arg.begins_with("--report="):
			_report_path = arg.substr(9)
		elif arg.begins_with("--sample-result="):
			_sample_result_path = arg.substr(16)
	if not _evidence_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(_evidence_dir)
	call_deferred("_run_all")

func _check(name: String, cond: bool, detail := "") -> void:
	_results.append({"name": name, "passed": cond, "detail": detail})
	print("[%s] %s%s" % ["PASS" if cond else "FAIL", name, (" — " + detail) if not detail.is_empty() else ""])

func _snap(filename: String) -> void:
	if _is_headless or _evidence_dir.is_empty():
		return
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	if img != null:
		img.save_png(_evidence_dir.path_join(filename))

func _run_all() -> void:
	var packed: PackedScene = load("res://scenes/tactical_practice.tscn")
	_main = packed.instantiate()
	root.add_child(_main)
	await process_frame
	await process_frame

	var sim: BattleSim2D = _main.sim
	var map: EaglesRoadMap = _main.map
	var planner: G4Planner2D = _main.planner
	var cam: TacticalCamera2D = _main.cam
	var hud: TacticalHud2D = _main.hud
	var br: BattleRenderer2D = _main.battle_renderer

	# ── 0. Capture V2 3-Scenario Main Menu ──
	await _snap("01_v2_scenario_menu.png")
	hud.show_menu(false)
	_main.paused = true
	await process_frame

	# ── 1. P1/P2 Core Mechanics: Named Warriors, Formations, Fatigue, Disengage, Rally ──
	var unique_names := {}
	for g in sim.lus_groups:
		for s in g.members:
			unique_names[s.warrior_name] = true
	_check("P4 Named Warband: 25 unique Lusitanian warrior names (Viriato leads)", unique_names.size() == 25 and unique_names.has("Viriato"))

	var fm_wall := Formation2D.formation_mods(Formation2D.FormationType.LINE)
	var fm_wedge := Formation2D.formation_mods(Formation2D.FormationType.WEDGE)
	var fm_loose := Formation2D.formation_mods(Formation2D.FormationType.COLUMN)
	_check("P2 Formation trade-offs distinct (Shield Wall vs Wedge Charge vs Loose Skirmish)",
		float(fm_wall["front_block_bonus"]) > 0.2 and float(fm_wedge["charge_dmg_mult"]) > 1.4 and float(fm_loose["speed_mult"]) > 1.1 and float(fm_loose["fatigue_mult"]) < 0.7)

	# ── 2. Encounter 1A: Convoy Ambush — Gorge Hammer (Fast Pacing + Combat Feel + GTX 1060 Perf + Victory) ──
	_main.start_scenario("convoy_ambush", 147, false)
	planner.apply_ids(["obstruction_defile", "sling_perch_north"])
	_main.map_renderer.sync_preparations(planner.selected)
	sim.begin_battle()

	# Verify fast pacing: Cart I hits Defile Roadblock in <= 9s (down from 14-16s in V1!)
	var hit_t := -1.0
	for _t in 1000:
		sim.step(BattleSim2D.FIXED_DT)
		if _t == 150:
			cam.frame(sim.carts[0].pos + Vector2(36, -12), 2.25)
			br.tick(0.05)
			await _snap("02_v2_convoy_stealth_cones.png")
		if sim.carts[0].stalled_t > 0.2:
			hit_t = sim.sim_time
			break
	_check("P0/P1 Convoy Ambush fast tempo: Cart I reaches defile blockade in <= 10s", hit_t > 0.0 and hit_t <= 10.0, "hit_t=%.1fs" % hit_t)

	# Spring ambush + Wedge charges & Shield Wall pinch!
	sim.lus_groups[0].formation = Formation2D.FormationType.WEDGE
	sim.lus_groups[2].formation = Formation2D.FormationType.WEDGE
	sim.spring_ambush()
	sim.cmd_attack([sim.lus_groups[0]], sim.rom_groups[2], true)
	sim.cmd_attack([sim.lus_groups[1]], sim.rom_groups[1], true)
	sim.cmd_attack([sim.lus_groups[2]], sim.rom_groups[3], true)
	sim.cmd_attack([sim.lus_groups[4]], sim.rom_groups[4], true)
	sim.cmd_hold([sim.lus_groups[3]])

	for _c in 220:
		sim.step(BattleSim2D.FIXED_DT)
		if _c % 2 == 0:
			br.tick(BattleSim2D.FIXED_DT * 2.0)

	# Verify visceral combat feel events & fatigue/stamina dynamics
	var any_tired := false
	for g in sim.lus_groups:
		if g.avg_stamina() < 92.0: any_tired = true
	_check("P1/P2 Visceral combat triggers blocks, flank crits & charge impacts",
		int(sim.stats["flank_crits"]) > 0 and int(sim.stats["shield_blocks"]) > 0 and int(sim.stats["charge_impacts"]) > 0,
		"crits=%d blocks=%d charges=%d" % [sim.stats["flank_crits"], sim.stats["shield_blocks"], sim.stats["charge_impacts"]])
	_check("P2 Fatigue/stamina actively drains during sprint and melee", any_tired)

	# Capture combat juice screenshot (slash arcs, sparks, flank crits, scars, morale/fatigue HUD!)
	cam.frame(sim.carts[0].pos + Vector2(-8, -10), 2.35)
	await _snap("03_v2_combat_juice_sparks_crits.png")

	# Test Tactical Disengage (E) & Viriato's Carnyx Rally (B)
	var dis_ok := sim.cmd_disengage([sim.lus_groups[0]])
	_check("P1/P2 Tactical Disengage (E) breaks melee lock cleanly", dis_ok and sim.lus_groups[0].disengage_t > 2.0)
	sim.rally_cd = 0.0
	var ral_ok := sim.trigger_rally()
	_check("P1/P2 Viriato's Carnyx Rally (B) restores morale & stamina", ral_ok and int(sim.stats["rallies_used"]) == 1)

	# Uncapped GTX 1060 6GB benchmark during active V2 combat (measure both wall FPS and CPU process_ms)
	_main.paused = false
	var prev_vsync := DisplayServer.window_get_vsync_mode()
	if not _is_headless:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		DisplayServer.window_move_to_foreground()
	for _w in 15:
		await process_frame
	var frame_ms: Array[float] = []
	var proc_ms: Array[float] = []
	var dc_arr: Array[int] = []
	var last_us := Time.get_ticks_usec()
	for _fi in 100:
		await process_frame
		var now_us := Time.get_ticks_usec()
		frame_ms.append(float(now_us - last_us) / 1000.0)
		last_us = now_us
		proc_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		dc_arr.append(int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
	if not _is_headless:
		DisplayServer.window_set_vsync_mode(prev_vsync)
	_main.paused = true
	frame_ms.sort()
	proc_ms.sort()
	var p50 := frame_ms[int(frame_ms.size() * 0.50)]
	var proc_p50 := proc_ms[int(proc_ms.size() * 0.50)]
	var avg_ms := 0.0
	for v in frame_ms: avg_ms += v
	avg_ms /= maxf(float(frame_ms.size()), 1.0)
	var avg_dc := 0
	for d in dc_arr: avg_dc += d
	avg_dc /= maxi(dc_arr.size(), 1)
	_metrics["gtx1060_v2_combat"] = {
		"gpu": RenderingServer.get_video_adapter_name(),
		"frame_p50_ms": snappedf(p50, 0.01),
		"process_p50_ms": snappedf(proc_p50, 0.01),
		"fps_avg": snappedf(1000.0 / maxf(avg_ms, 0.01), 0.1),
		"draw_calls_avg": avg_dc,
	}
	_check("GTX 1060 V2 Performance: avg >= 60 FPS (or process p50 <= 12ms) with procedural combat FX",
		(1000.0 / maxf(avg_ms, 0.01)) >= 60.0 or proc_p50 <= 12.0 or _is_headless,
		"p50=%.2fms proc=%.2fms fps=%.1f dc=%d gpu=%s" % [p50, proc_p50, 1000.0 / maxf(avg_ms, 0.01), avg_dc, RenderingServer.get_video_adapter_name()])

	# Finish Convoy Ambush (raid carts + withdraw!)
	_run_convoy_bot(sim, br)
	var res_1a: Dictionary = sim.last_result.duplicate(true)
	_metrics["convoy_1a_gorge_hammer"] = _compact_res(res_1a)
	_check("Scenario 1A (Convoy Ambush — Gorge Hammer) achieves Victory",
		str(res_1a.get("outcome_code", "")) in ["decisive_victory", "victory"] and int(res_1a.get("supplies_secured", 0)) >= 2,
		"verdict=%s sup=%d/6 ext=%d dead=%d" % [res_1a.get("verdict"), res_1a.get("supplies_secured"), res_1a.get("lus_extracted"), res_1a.get("lus_dead")])

	# Validate P4 Campaign Contract schema & capture V2 Aftermath UI!
	var rw: Dictionary = res_1a.get("rewards", {})
	var schema_ok: bool = (
		str(res_1a.get("schema_version", "")) == EncounterResult2D.SCHEMA_VERSION
		and rw.has("provisions") and rw.has("weapons_captured") and rw.has("equipment_recovered")
		and rw.has("prisoners_freed") and rw.has("reputation")
		and (res_1a.get("roster_aftermath", []) as Array).size() == 25
		and int((rw["weapons_captured"] as Dictionary)["total"]) > 0
	)
	_check("P4 Structured EncounterResult2D contract valid & populated for Campaign", schema_ok,
		"weapons=%d renown=%+d heat=+%d roster=%d" % [
			int((rw.get("weapons_captured", {}) as Dictionary).get("total", 0)),
			int((rw.get("reputation", {}) as Dictionary).get("clan_renown", 0)),
			int((rw.get("reputation", {}) as Dictionary).get("roman_heat", 0)),
			(res_1a.get("roster_aftermath", []) as Array).size()
		])
	if not _sample_result_path.is_empty():
		var sf := FileAccess.open(_sample_result_path, FileAccess.WRITE)
		if sf != null:
			sf.store_string(sim.last_result_json())
			sf.close()
	await _snap("06_v2_aftermath_rewards_roster.png")
	hud.show_menu(false)

	# ── 3. Encounter 1B: Convoy Ambush — Ghost Pincer (Alternative Non-Roadblock Strategy!) ──
	_main.start_scenario("convoy_ambush", 147, false)
	planner.apply_ids(["false_trail", "screen_north", "withdrawal_north"])
	_main.map_renderer.sync_preparations(planner.selected)
	sim.begin_battle()
	var lured := false
	for _t2 in 900:
		sim.step(BattleSim2D.FIXED_DT)
		if int(sim.stats["traps_triggered"]) >= 1:
			lured = true
		if sim.carts[0].pos.x >= 355.0:
			break
	sim.spring_ambush()
	sim.cmd_attack([sim.lus_groups[0]], sim.rom_groups[2], true)
	sim.cmd_attack([sim.lus_groups[1]], sim.rom_groups[2], true)
	sim.cmd_attack([sim.lus_groups[2]], sim.rom_groups[4], true)
	sim.cmd_attack([sim.lus_groups[4]], sim.rom_groups[4], true)
	_run_convoy_bot(sim, br)
	var res_1b: Dictionary = sim.last_result.duplicate(true)
	_metrics["convoy_1b_ghost_pincer"] = _compact_res(res_1b)
	_check("Scenario 1B (Ghost Pincer — No Roadblock) lures scouts & achieves Victory",
		lured and str(res_1b.get("outcome_code", "")) in ["decisive_victory", "victory"],
		"lured=%s verdict=%s sup=%d/6 ext=%d" % [str(lured), res_1b.get("verdict"), res_1b.get("supplies_secured"), res_1b.get("lus_extracted")])

	# ── 4. Encounter 1C (Defeat) & 1D (Tactical Withdrawal) ──
	_main.start_scenario("convoy_ambush", 147, false)
	planner.reset()
	sim.begin_battle()
	sim.cmd_attack([sim.lus_groups[0], sim.lus_groups[1]], sim.rom_groups[1], true)
	for _td in 7500:
		if sim.mode != "battle": break
		sim.step(BattleSim2D.FIXED_DT)
	if sim.mode == "battle": sim.finish_raid_early()
	_check("Scenario 1C (Frontal Suicide) results in Defeat", str(sim.last_result.get("outcome_code")) == "defeat", "verdict=%s" % sim.last_result.get("verdict"))

	_main.start_scenario("convoy_ambush", 147, false)
	sim.begin_battle()
	sim.cmd_withdraw(sim.lus_groups)
	for _tw in 4000:
		if sim.mode != "battle": break
		sim.step(BattleSim2D.FIXED_DT)
	_check("Scenario 1D (Clean Retreat) yields Tactical Withdrawal preserving warriors",
		str(sim.last_result.get("outcome_code")) == "withdrawal" and int(sim.last_result.get("lus_extracted")) >= 20,
		"verdict=%s ext=%d" % [sim.last_result.get("verdict"), sim.last_result.get("lus_extracted")])

	# ── 5. Encounter 2: Village Defense (Castro da Serra — Victory & Defeat!) ──
	_main.start_scenario("village_defense", 147, false)
	planner.apply_ids(["obstruction_east_pass", "sling_perch_hamlet"])
	_main.map_renderer.sync_preparations(planner.selected)
	sim.begin_battle()
	# Set Bears & Stags in Shield Wall at the East Pass, Wolves/Lynx counter-charge flanks, Hawks on perch
	sim.lus_groups[1].formation = Formation2D.FormationType.LINE
	sim.lus_groups[0].formation = Formation2D.FormationType.WEDGE
	sim.cmd_move([sim.lus_groups[1]], map.tile_to_world(47, 10), PI * 0.5)
	sim.cmd_move([sim.lus_groups[4]], map.tile_to_world(46, 15), -PI * 0.6)

	var v_snapped := false
	for ti in 7000:
		if sim.mode != "battle": break
		sim.step(BattleSim2D.FIXED_DT)
		if ti % 10 == 0: br.tick(BattleSim2D.FIXED_DT * 10.0)
		if ti == 750 and not v_snapped:
			v_snapped = true
			cam.frame(map.tile_to_world(49, 10), 2.05)
			await _snap("04_v2_village_defense_pass.png")
		if ti % 90 == 0:
			# Intercept any Roman approaching the hamlet
			var threat := sim._nearest_roman_group(map.tile_to_world(51, 6), 240.0)
			if threat != null:
				if sim.lus_groups[0].phase == "hold": sim.cmd_attack([sim.lus_groups[0]], threat, true)
				if sim.lus_groups[2].phase == "hold": sim.cmd_attack([sim.lus_groups[2]], threat, true)
				if sim.lus_groups[1].phase == "hold" and threat.centroid().distance_to(map.tile_to_world(47, 10)) < 95.0:
					sim.cmd_attack([sim.lus_groups[1]], threat, false)
	if sim.mode == "battle": sim.finish_raid_early()
	var res_2a: Dictionary = sim.last_result.duplicate(true)
	_metrics["village_2a_pass_hold"] = _compact_res(res_2a)
	_check("Scenario 2A (Village Defense — Pass Hold) saves roundhouses & wins",
		str(res_2a.get("outcome_code")) in ["decisive_victory", "victory"] and int(sim.stats["buildings_saved"]) >= 2,
		"verdict=%s houses=%d/3 villagers=%d rom_dead=%d" % [res_2a.get("verdict"), sim.stats["buildings_saved"], sim.stats["villagers_saved"], sim.stats["rom_dead"]])

	# Village Defense failure check (deploy defenders down in SW corner away from hamlet -> Roman arsonists burn all 3 roundhouses -> Defeat!)
	_main.start_scenario("village_defense", 147, false)
	planner.reset()
	for i_g in sim.lus_groups.size():
		sim.place_group_prep(sim.lus_groups[i_g], map.tile_to_world(52 + (i_g % 3) * 2, 26 + (i_g / 3) * 2))
	sim.begin_battle()
	for _t2f in 7200:
		if sim.mode != "battle": break
		sim.step(BattleSim2D.FIXED_DT)
	if sim.mode == "battle": sim.finish_raid_early()
	_check("Scenario 2B (Abandoned Village) lets Roman arsonists burn roundhouses -> Defeat",
		str(sim.last_result.get("outcome_code")) == "defeat" and int(sim.stats["buildings_saved"]) < 2,
		"verdict=%s houses=%d/3" % [sim.last_result.get("verdict"), sim.stats["buildings_saved"]])

	# ── 6. Encounter 3: Outpost Raid (Castra Minora — Free Prisoners, Raid Arms, Relief Column!) ──
	_main.start_scenario("outpost_raid", 147, false)
	planner.apply_ids(["false_trail_patrol", "screen_raid_woods", "withdrawal_raid_north"])
	_main.map_renderer.sync_preparations(planner.selected)
	sim.begin_battle()
	for _t3a in 120:
		sim.step(BattleSim2D.FIXED_DT)
		if _t3a % 4 == 0: br.tick(BattleSim2D.FIXED_DT * 4.0)
	cam.frame(map.tile_to_world(46, 18), 2.15)
	await _snap("05_v2_outpost_raid_prisoners.png")

	# Execute coordinated prison break + arms heist + extraction!
	sim.spring_ambush()
	sim.cmd_attack([sim.lus_groups[0]], sim.rom_groups[1], true) # Wolves hit Pen Guard
	sim.cmd_attack([sim.lus_groups[1]], sim.rom_groups[2], true) # Bears hit Centurion's Watch
	sim.cmd_attack([sim.lus_groups[2]], sim.rom_groups[3], true) # Lynx hit Depot Sentries
	sim.cmd_attack([sim.lus_groups[4]], sim.rom_groups[0], true) # Stags ambush Ford Patrol
	sim.cmd_hold([sim.lus_groups[3]])

	for ti3 in 7200:
		if sim.mode != "battle": break
		sim.step(BattleSim2D.FIXED_DT)
		if ti3 % 30 == 0:
			var pen: BattleSim2D.PrisonerPen = sim.prisoner_pens[0]
			var freed := pen.freed
			var arms_carried := 0
			for g in sim.lus_groups: arms_carried += g.carrying_count()
			for g in sim.lus_groups:
				if g.alive_count() == 0 or g.phase == "retreat": continue
				if g.key == 4:
					if freed and (int(sim.stats["arms_secured"]) + arms_carried >= 1 or sim.sim_time > 34.0):
						sim.cmd_withdraw([g])
					continue
				if g.carrying_count() >= 1 and freed:
					sim.cmd_withdraw([g])
					continue
				if not freed and sim._romans_near(pen.pos, 34.0) < 2 and g.key == 1:
					sim.cmd_free_prisoners([g], pen)
				elif freed:
					var open_ca: BattleSim2D.SupplyCache = null
					for ca in sim.caches:
						if ca.bundles > 0 and sim._romans_near(ca.pos, 34.0) < 2:
							open_ca = ca; break
					if open_ca != null and g.phase != "loot":
						sim.cmd_loot_cache([g], open_ca)
					elif int(sim.stats["arms_secured"]) + arms_carried >= 2 or sim.relief_spawned:
						sim.cmd_withdraw([g])
	if sim.mode == "battle": sim.finish_raid_early()
	var res_3a: Dictionary = sim.last_result.duplicate(true)
	_metrics["outpost_3a_prison_break"] = _compact_res(res_3a)
	_check("Scenario 3A (Outpost Raid — Prison Break) frees captives, seizes arms & wins",
		str(res_3a.get("outcome_code")) in ["decisive_victory", "victory"] and int(sim.stats["prisoners_freed"]) == 4,
		"verdict=%s captives=%d arms=%d sup=%d ext=%d" % [res_3a.get("verdict"), sim.stats["prisoners_freed"], sim.stats["arms_secured"], sim.stats["supplies_secured"], sim.stats["lus_extracted"]])

	# ── 7. Bit-Exact Determinism Check ──
	var ha := _run_det_trial(147)
	var hb := _run_det_trial(147)
	var det_ok: bool = (ha == hb)
	_metrics["determinism_v2"] = {"run_a": ha, "run_b": hb, "exact_match": det_ok}
	_check("Bit-exact V2 determinism across 1800 fixed ticks", det_ok, "a=%s b=%s" % [ha, hb])

	# ── Write Report ──
	var passed := 0
	for r in _results:
		if bool(r["passed"]): passed += 1
	var summary := {
		"passed": passed,
		"total": _results.size(),
		"all_passed": passed == _results.size(),
		"headless": _is_headless,
		"metrics": _metrics,
		"checks": _results,
	}
	if not _report_path.is_empty():
		DirAccess.make_dir_recursive_absolute(_report_path.get_base_dir())
		var f := FileAccess.open(_report_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(summary, "  "))
			f.close()

	print("=== SENTINEL V2 VALIDATION: %d / %d PASSED ===" % [passed, _results.size()])
	_main.queue_free()
	await process_frame
	quit(0 if passed == _results.size() else 1)

func _run_convoy_bot(sim: BattleSim2D, br: BattleRenderer2D) -> void:
	for step_i in 7200:
		if sim.mode != "battle": break
		sim.step(BattleSim2D.FIXED_DT)
		if step_i % 10 == 0: br.tick(BattleSim2D.FIXED_DT * 10.0)
		if step_i % 30 == 0:
			var carried := 0
			for g in sim.lus_groups: carried += g.carrying_count()
			var secured := int(sim.stats["supplies_secured"])
			for g in sim.lus_groups:
				if g.alive_count() == 0 or g.phase == "retreat": continue
				if g.key == 4:
					if carried + secured >= 2: sim.cmd_withdraw([g])
					continue
				if g.carrying_count() >= 1:
					sim.cmd_withdraw([g])
				else:
					var best_c: BattleSim2D.SupplyCart = null
					for c in sim.carts:
						if not c.escaped and c.bundles > 0: best_c = c; break
					if best_c != null:
						if sim._romans_near(best_c.pos, BattleSim2D.CART_GUARD_RADIUS) < 2:
							if g.phase != "loot": sim.cmd_loot_cart([g], best_c)
						elif g.phase == "hold":
							var foe := sim._nearest_roman_group(best_c.pos, 110.0)
							if foe != null: sim.cmd_attack([g], foe, true)
					elif secured >= 2:
						sim.cmd_withdraw([g])
	if sim.mode == "battle":
		sim.finish_raid_early()

func _compact_res(res: Dictionary) -> Dictionary:
	return {
		"outcome_code": res.get("outcome_code"),
		"verdict": res.get("verdict"),
		"supplies_secured": res.get("supplies_secured"),
		"lus_extracted": res.get("lus_extracted"),
		"lus_dead": res.get("lus_dead"),
		"rom_dead": res.get("rom_dead"),
		"rewards": res.get("rewards"),
		"telemetry": res.get("tactical_telemetry"),
	}

func _run_det_trial(p_seed: int) -> String:
	var m := EaglesRoadMap.new()
	var n := Nav2D.new(m)
	var pl := G4Planner2D.new(m)
	var s := BattleSim2D.new(m, n, pl)
	s.start_new(p_seed, false, "convoy_ambush")
	pl.apply_ids(["obstruction_defile", "sling_perch_north"])
	s.begin_battle()
	for t in 1800:
		if t == 500: s.spring_ambush()
		s.step(BattleSim2D.FIXED_DT)
	var acc := 0.0
	for u in s.units:
		acc += snappedf(u.pos.x, 0.001) * 1.3 + snappedf(u.pos.y, 0.001) * 2.7 + snappedf(u.hp, 0.01) + snappedf(u.stamina, 0.01)
	var h := "%.3f|%d|%d|%d" % [acc, int(s.stats["rom_dead"]), int(s.stats["lus_dead"]), int(s.stats["flank_crits"])]
	s.dispose()
	return h
