extends SceneTree
## P3 — Combat Pacing Measurement Harness for SENTINEL Hybrid Combat.
## Measures real battle duration, casualties at 10s / 19s / 30s, morale/panic cascades,
## isolation pressure, defensive shield blocks, and simulation cost across 5 seeds on
## BOTH Mountain Pass (24 vs 24, comparable to Freebuff's 19s test) and O Vau (13 vs 20).
## Pure measurement & diagnostics — performs NO rebalancing.

const SEEDS := [147, 203, 311, 419, 527]

func _initialize() -> void:
	print("=== SENTINEL Hybrid Combat — P3 Pacing Measurement Report ===")
	print("Seeds: %s | Fixed step: 60 Hz | Zero balance edits\n" % str(SEEDS))

	_run_suite("Mountain Pass (24 vs 24)", "mountain-pass", "frontal")
	_run_suite("Mountain Pass (24 vs 24)", "mountain-pass", "defensive_line")
	_run_suite("Mountain Pass (24 vs 24)", "mountain-pass", "ambush_trap_withdraw")
	_run_suite("O Vau (13 vs 20)", "o-vau", "frontal")
	_run_suite("O Vau (13 vs 20)", "o-vau", "defensive_line")
	quit(0)

func _run_suite(label: String, sc_id: String, tactic: String) -> void:
	print("--- %s | Tactic: %s ---" % [label, tactic])
	var sum_dur := 0.0
	var sum_first_k := 0.0
	var sum_l10 := 0.0; var sum_l19 := 0.0; var sum_l30 := 0.0
	var sum_r10 := 0.0; var sum_r19 := 0.0; var sum_r30 := 0.0
	var sum_ldead := 0.0; var sum_rdead := 0.0; var sum_rpan := 0.0; var sum_lext := 0.0
	var sum_blocks := 0.0; var sum_flanks := 0.0; var sum_hits := 0.0
	var sum_iso_deaths := 0.0; var sum_total_deaths := 0.0
	var sum_step_ms := 0.0
	var wins := 0

	for sd in SEEDS:
		var r := _simulate_one(sc_id, tactic, sd)
		sum_dur += float(r["dur"])
		sum_first_k += float(r["first_kill_s"])
		sum_l10 += float(r["lus_dead_10"])
		sum_l19 += float(r["lus_dead_19"])
		sum_l30 += float(r["lus_dead_30"])
		sum_r10 += float(r["rom_dead_10"])
		sum_r19 += float(r["rom_dead_19"])
		sum_r30 += float(r["rom_dead_30"])
		sum_ldead += float(r["lus_dead"])
		sum_rdead += float(r["rom_dead"])
		sum_rpan += float(r["rom_panicked"])
		sum_lext += float(r["lus_extracted"])
		sum_blocks += float(r["blocks"])
		sum_flanks += float(r["flanks"])
		sum_hits += float(r["hits"])
		sum_iso_deaths += float(r["iso_deaths"])
		sum_total_deaths += float(r["total_deaths"])
		sum_step_ms += float(r["avg_step_ms"])
		if str(r["verdict"]) == "VICTORY": wins += 1
		print("  seed=%d  %-7s  dur=%5.1fs  1stKill=%4.1fs  @19s(L-%2d R-%2d)  end(L-%2d/ext%2d R-%2d/pan%2d)  blk=%.0f%%  flnk=%.0f%%  isoDeath=%.0f%%  step=%.3fms" % [
			sd, str(r["verdict"]), float(r["dur"]), float(r["first_kill_s"]),
			int(r["lus_dead_19"]), int(r["rom_dead_19"]),
			int(r["lus_dead"]), int(r["lus_extracted"]), int(r["rom_dead"]), int(r["rom_panicked"]),
			100.0 * float(r["blocks"]) / maxf(float(r["hits"]), 1.0),
			100.0 * float(r["flanks"]) / maxf(float(r["hits"]), 1.0),
			100.0 * float(r["iso_deaths"]) / maxf(float(r["total_deaths"]), 1.0),
			float(r["avg_step_ms"]),
		])

	var n := float(SEEDS.size())
	print("  AVG (%d/5 wins): dur=%.1fs | 1stKill=%.1fs | Lus dead @10s=%.1f @19s=%.1f @30s=%.1f | Rom dead @10s=%.1f @19s=%.1f @30s=%.1f | end L-%.1f(ext %.1f) R-%.1f(pan %.1f) | block=%.1f%% flank=%.1f%% isoDeath=%.1f%% | %.3f ms/step\n" % [
		wins, sum_dur / n, sum_first_k / n,
		sum_l10 / n, sum_l19 / n, sum_l30 / n,
		sum_r10 / n, sum_r19 / n, sum_r30 / n,
		sum_ldead / n, sum_lext / n, sum_rdead / n, sum_rpan / n,
		100.0 * sum_blocks / maxf(sum_hits, 1.0),
		100.0 * sum_flanks / maxf(sum_hits, 1.0),
		100.0 * sum_iso_deaths / maxf(sum_total_deaths, 1.0),
		sum_step_ms / n,
	])

func _simulate_one(sc_id: String, tactic: String, sd: int) -> Dictionary:
	var map := EaglesRoadMap.new()
	var enc := {}
	if sc_id == "mountain-pass":
		enc = HybridEncounterAdapter.load_imported_scenario(HybridEncounterAdapter.MOUNTAIN_PASS_PATH, map)["encounter"]
	else:
		enc = HybridEncounterAdapter.o_vau_encounter(map)

	var nav := Nav2D.new(map)
	var sim := HybridSim.new(map, nav)
	sim.start_encounter(enc, HybridSim.ControlMode.MODE_A_TACTICAL, sd)

	var metrics := {"blocks": 0, "flanks": 0, "hits": 0, "first_kill_s": -1.0, "iso_deaths": 0, "total_deaths": 0}
	sim.fx_requested.connect(func(ev: Dictionary):
		var k := str(ev.get("kind", ""))
		if k == "shield_block":
			metrics["blocks"] += 1; metrics["hits"] += 1
		elif k == "flank_crit":
			metrics["flanks"] += 1; metrics["hits"] += 1
		elif k in ["slash", "thrust", "hero_slash", "hero_heavy", "hero_spear"]:
			metrics["hits"] += 1
		elif k == "kill":
			if float(metrics["first_kill_s"]) < 0.0:
				metrics["first_kill_s"] = sim.sim_time
			metrics["total_deaths"] += 1
			var kp: Vector2 = ev.get("pos", Vector2.ZERO)
			var near_lus := sim._count_side_near(kp, 64.0, "lus")
			var near_rom := sim._count_side_near(kp, 64.0, "rom")
			if mini(near_lus, near_rom) <= 1 and maxi(near_lus, near_rom) >= 2:
				metrics["iso_deaths"] += 1
	)

	# Initial tactical setup
	sim.select_all()
	if tactic == "frontal":
		var tgt := sim.rom_squads[sim.rom_squads.size() - 1]
		sim.cmd_attack_area(sim.selected_squads(), tgt.centroid())
	elif tactic == "defensive_line":
		for sq in sim.lus_squads:
			sq.formation = Formation2D.FormationType.LINE
		var mid := enc["camera_focus"] as Vector2
		sim.cmd_move_or_defend(sim.selected_squads(), mid + Vector2(-45, 0), 0.0, true)
		# Pull Roman column forward along road to engage the defensive line
		for rsq in sim.rom_squads:
			rsq.alerted = true; rsq.order = "attack"; rsq.anchor = mid
			rsq.path = nav.find_path(rsq.centroid(), mid); rsq.path_i = 0
	elif tactic == "ambush_trap_withdraw":
		# Keep squads in cover, pull vanguard into road neck, spring trap at t=4s, strike, withdraw at t=14s
		var neck := enc["camera_focus"] as Vector2
		for rsq in sim.rom_squads:
			rsq.alerted = true; rsq.order = "attack"; rsq.anchor = neck
			rsq.path = nav.find_path(rsq.centroid(), neck); rsq.path_i = 0

	var l10 := -1; var l19 := -1; var l30 := -1
	var r10 := -1; var r19 := -1; var r30 := -1
	var withdrew := false
	var trap_done := false
	var t0_us := Time.get_ticks_usec()
	var ticks := 0
	var max_ticks := 60 * 90

	while not sim.ended and ticks < max_ticks:
		if tactic == "frontal" and (ticks % 120) == 0:
			sim.select_all()
			for rsq in sim.rom_squads:
				if not rsq.routed and rsq.alive_count() > 0:
					sim.cmd_attack_area(sim.selected_squads(), rsq.centroid()); break
		elif tactic == "ambush_trap_withdraw":
			if not trap_done and ticks == 240:
				trap_done = true
				for o in sim.objects:
					if o.kind in ["log_trap", "rock_trap"] and not o.used:
						sim._activate_world_object(o, sim.hero)
						break
				sim.select_all()
				sim.cmd_attack_area(sim.selected_squads(), sim.rom_squads[sim.rom_squads.size() - 1].centroid())
			elif not withdrew and ticks == 840:
				withdrew = true
				sim.select_all()
				sim.cmd_retreat(sim.selected_squads())

		sim.step()
		ticks += 1

		if ticks == 600:
			l10 = int(sim.stats["lus_dead"]); r10 = int(sim.stats["rom_dead"])
		elif ticks == 1140:
			l19 = int(sim.stats["lus_dead"]); r19 = int(sim.stats["rom_dead"])
		elif ticks == 1800:
			l30 = int(sim.stats["lus_dead"]); r30 = int(sim.stats["rom_dead"])

	var elapsed_ms := float(Time.get_ticks_usec() - t0_us) / 1000.0
	if l10 < 0: l10 = int(sim.stats["lus_dead"]); r10 = int(sim.stats["rom_dead"])
	if l19 < 0: l19 = int(sim.stats["lus_dead"]); r19 = int(sim.stats["rom_dead"])
	if l30 < 0: l30 = int(sim.stats["lus_dead"]); r30 = int(sim.stats["rom_dead"])

	var out := {
		"verdict": str(sim.stats.get("verdict", "TIMEOUT")) if sim.ended else "TIMEOUT",
		"dur": sim.sim_time,
		"first_kill_s": maxf(float(metrics["first_kill_s"]), 0.0),
		"lus_dead_10": l10, "lus_dead_19": l19, "lus_dead_30": l30,
		"rom_dead_10": r10, "rom_dead_19": r19, "rom_dead_30": r30,
		"lus_dead": int(sim.stats["lus_dead"]),
		"lus_extracted": int(sim.stats["lus_extracted"]),
		"rom_dead": int(sim.stats["rom_dead"]),
		"rom_panicked": int(sim.stats["rom_panicked"]),
		"blocks": int(metrics["blocks"]),
		"flanks": int(metrics["flanks"]),
		"hits": int(metrics["hits"]),
		"iso_deaths": int(metrics["iso_deaths"]),
		"total_deaths": int(metrics["total_deaths"]),
		"avg_step_ms": elapsed_ms / maxf(float(ticks), 1.0),
	}
	sim.dispose()
	return out
