extends SceneTree
## P5 — Hybrid Combat V3 Tactical Depth & Combat Pacing Benchmark Harness.
## Runs 10 deterministic seeds across:
##   - Individual survival benchmarks (1v1 balanced duel, Veteran vs Levy duel, 1v3 isolated/surrounded, 5v5 LINE vs OPEN)
##   - O Vau (13 vs 20) across 4 distinct tactical strategies
##   - Mountain Pass (24 vs 24) across 4 distinct tactical strategies
## Reports duration distributions (min/med/mean/p95/max), first casualty timing, individual survival times,
## formation effectiveness (block%, flank%, cohesion), stamina & morale distributions, casualties & retreats,
## win rates, and CPU step times.

const SEEDS := [147, 203, 311, 419, 527, 613, 709, 821, 907, 1019]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var quick := "--quick" in args
	if quick:
		_run_duel_benchmarks()
		_debug_single("o-vau", "frontal", 147)
		_debug_single("o-vau", "defensive_line", 147)
		_debug_single("o-vau", "flank_ambush", 147)
		_debug_single("o-vau", "ambush_trap_withdraw", 147)
		_debug_single("mountain-pass", "frontal", 147)
		_debug_single("mountain-pass", "defensive_line", 147)
		_debug_single("mountain-pass", "flank_ambush", 147)
		_debug_single("mountain-pass", "ambush_trap_withdraw", 147)
		quit(0)
		return
	var suite_filter := "all"
	for a in args:
		if a.begins_with("--suite="):
			suite_filter = a.substr(8)
	print("=== SENTINEL Hybrid Combat V3 — 10-Seed Tactical Depth & Pacing Benchmark (%s) ===" % suite_filter)
	print("Seeds (%d): %s | Fixed step: 60 Hz\n" % [SEEDS.size(), str(SEEDS)])

	if suite_filter in ["all", "micro"]:
		_run_duel_benchmarks()
	if suite_filter in ["all", "ovau", "ovau1"]:
		_run_suite("O Vau (13 vs 20)", "o-vau", "frontal", 240.0)
		_run_suite("O Vau (13 vs 20)", "o-vau", "defensive_line", 240.0)
	if suite_filter in ["all", "ovau", "ovau2"]:
		_run_suite("O Vau (13 vs 20)", "o-vau", "flank_ambush", 240.0)
		_run_suite("O Vau (13 vs 20)", "o-vau", "ambush_trap_withdraw", 240.0)
	if suite_filter in ["all", "pass", "pass1"]:
		_run_suite("Mountain Pass (24 vs 24)", "mountain-pass", "frontal", 240.0)
		_run_suite("Mountain Pass (24 vs 24)", "mountain-pass", "defensive_line", 240.0)
	if suite_filter in ["all", "pass", "pass2"]:
		_run_suite("Mountain Pass (24 vs 24)", "mountain-pass", "flank_ambush", 240.0)
		_run_suite("Mountain Pass (24 vs 24)", "mountain-pass", "ambush_trap_withdraw", 240.0)
	quit(0)

# ─────────────────────────── Individual & Formation Micro-Benchmarks ───────────────────────────

func _run_duel_benchmarks() -> void:
	print("--- [A] Individual Combat Survival & Formation Micro-Benchmarks (10 seeds each) ---")
	var duel_durs: Array[float] = []
	var duel_blocks := 0; var duel_hits := 0; var duel_lus_wins := 0
	var vet_durs: Array[float] = []; var vet_wins := 0
	var iso_durs: Array[float] = []
	var line_wins := 0; var line_lus_rem := 0.0; var line_rom_rem := 0.0; var line_durs: Array[float] = []

	for sd in SEEDS:
		# 1. Balanced 1v1 duel (exp 1 espadeiro vs exp 1 legionario, open valley)
		var r1 := _sim_micro_arena("duel_1v1", sd)
		duel_durs.append(float(r1["dur"]))
		duel_blocks += int(r1["blocks"]); duel_hits += int(r1["hits"])
		if str(r1["winner"]) == "lus": duel_lus_wins += 1

		# 2. Experience contrast (Veteran exp=3 espadeiro vs Raw Levy exp=0 espadeiro)
		var r2 := _sim_micro_arena("vet_vs_levy", sd)
		vet_durs.append(float(r2["dur"]))
		if str(r2["winner"]) == "lus": vet_wins += 1

		# 3. Isolated & surrounded (1 legionario surrounded by 3 espadeiros)
		var r3 := _sim_micro_arena("isolated_1v3", sd)
		iso_durs.append(float(r3["dur"]))

		# 4. Disciplined 5v5 LINE defend vs unorganized 5v5 OPEN/COLUMN charge (same roles & exp=1)
		var r4 := _sim_micro_arena("line_vs_open_5v5", sd)
		line_durs.append(float(r4["dur"]))
		line_lus_rem += float(r4["lus_alive"]); line_rom_rem += float(r4["rom_alive"])
		if str(r4["winner"]) == "lus": line_wins += 1

	print("  1v1 Balanced Duel (target 15-40s):   med=%4.1fs  mean=%4.1fs  min=%4.1fs  max=%4.1fs | blk=%.1f%% | LusWins=%d/10" % [
		_pct(duel_durs, 0.50), _mean(duel_durs), _pct(duel_durs, 0.0), _pct(duel_durs, 1.0),
		100.0 * float(duel_blocks) / maxf(float(duel_hits), 1.0), duel_lus_wins])
	print("  1v1 Veteran(3) vs Levy(0):           med=%4.1fs  mean=%4.1fs  min=%4.1fs  max=%4.1fs | VetWins=%d/10" % [
		_pct(vet_durs, 0.50), _mean(vet_durs), _pct(vet_durs, 0.0), _pct(vet_durs, 1.0), vet_wins])
	print("  1v3 Isolated & Surrounded (fast!):   med=%4.1fs  mean=%4.1fs  min=%4.1fs  max=%4.1fs" % [
		_pct(iso_durs, 0.50), _mean(iso_durs), _pct(iso_durs, 0.0), _pct(iso_durs, 1.0)])
	print("  5v5 LINE Defend vs OPEN Charge:      med=%4.1fs  mean=%4.1fs | LINE Wins=%d/10 (avg rem LINE=%.1f vs OPEN=%.1f)\n" % [
		_pct(line_durs, 0.50), _mean(line_durs), line_wins, line_lus_rem / float(SEEDS.size()), line_rom_rem / float(SEEDS.size())])

func _sim_micro_arena(kind: String, sd: int) -> Dictionary:
	var map := EaglesRoadMap.new()
	var nav := Nav2D.new(map)
	var sim := HybridSim.new(map, nav)
	var enc := HybridEncounterAdapter.o_vau_encounter(map)
	var c := map.tile_to_world(26, 20)
	enc["cart"] = {}
	enc["objects"] = []
	enc["ambush_zones"] = []
	enc["hero"] = {"pos": map.tile_to_world(14, 16), "heading": 0.0, "role": "viriato", "weapon": HybridSim.WeaponKind.FALCATA, "ammo": 0, "max_hp": 165.0}
	if kind == "duel_1v1":
		enc["squads"] = [{"id": 1, "key": 1, "name": "Duelist", "pos": c + Vector2(-24, 0), "heading": 0.0, "formation": Formation2D.FormationType.LINE, "roles": ["espadeiro"], "experience": 1, "order": "defend"}]
		enc["romans"] = [{"id": 101, "name": "Legionary", "pos": c + Vector2(24, 0), "heading": PI, "formation": Formation2D.FormationType.LINE, "roles": ["legionario"], "experience": 1, "officer": false, "order": "patrol"}]
	elif kind == "vet_vs_levy":
		enc["squads"] = [{"id": 1, "key": 1, "name": "Veteran", "pos": c + Vector2(-24, 0), "heading": 0.0, "formation": Formation2D.FormationType.LINE, "roles": ["espadeiro"], "experience": 3, "order": "defend"}]
		enc["romans"] = [{"id": 101, "name": "Levy", "pos": c + Vector2(24, 0), "heading": PI, "formation": Formation2D.FormationType.LINE, "roles": ["espadeiro"], "experience": 0, "officer": false, "order": "patrol"}]
	elif kind == "isolated_1v3":
		enc["squads"] = [
			{"id": 1, "key": 1, "name": "Front", "pos": c + Vector2(-26, 0), "heading": 0.0, "formation": Formation2D.FormationType.WEDGE, "roles": ["espadeiro"], "experience": 1, "order": "defend"},
			{"id": 2, "key": 2, "name": "FlankN", "pos": c + Vector2(18, -24), "heading": PI * 0.65, "formation": Formation2D.FormationType.WEDGE, "roles": ["espadeiro"], "experience": 1, "order": "defend"},
			{"id": 3, "key": 3, "name": "Rear", "pos": c + Vector2(28, 12), "heading": PI, "formation": Formation2D.FormationType.WEDGE, "roles": ["espadeiro"], "experience": 1, "order": "defend"},
		]
		enc["romans"] = [{"id": 101, "name": "Straggler", "pos": c, "heading": PI, "formation": Formation2D.FormationType.COLUMN, "roles": ["legionario"], "experience": 1, "officer": false, "order": "patrol"}]
	else: # line_vs_open_5v5
		enc["squads"] = [{"id": 1, "key": 1, "name": "ShieldLine", "pos": c + Vector2(-38, 0), "heading": 0.0, "formation": Formation2D.FormationType.LINE, "roles": ["espadeiro", "espadeiro", "espadeiro", "espadeiro", "espadeiro"], "experience": 1, "order": "defend"}]
		enc["romans"] = [{"id": 101, "name": "OpenMob", "pos": c + Vector2(46, 0), "heading": PI, "formation": Formation2D.FormationType.COLUMN, "roles": ["espadeiro", "espadeiro", "espadeiro", "espadeiro", "espadeiro"], "experience": 1, "officer": false, "order": "patrol"}]

	sim.start_encounter(enc, HybridSim.ControlMode.MODE_A_TACTICAL, sd)
	sim.hero.extracted = true  # Remove spectator hero so pure duel/formation resolves cleanly
	var m := {"blocks": 0, "hits": 0}
	sim.fx_requested.connect(func(ev: Dictionary):
		var k := str(ev.get("kind", ""))
		if k == "shield_block": m["blocks"] += 1; m["hits"] += 1
		elif k in ["slash", "thrust", "flank_crit"]: m["hits"] += 1
	)
	if kind != "line_vs_open_5v5":
		sim.select_all()
		sim.cmd_attack_area(sim.selected_squads(), sim.rom_squads[0].centroid())
	else:
		sim.rom_squads[0].alerted = true
		sim.rom_squads[0].order = "attack"
		sim.rom_squads[0].anchor = sim.lus_squads[0].centroid()
		sim.rom_squads[0].path = nav.find_path(sim.rom_squads[0].centroid(), sim.lus_squads[0].centroid())
		sim.rom_squads[0].path_i = 0

	var max_t := 60 * 120
	for _t in max_t:
		sim.step()
		var la := 0; var ra := 0
		for f in sim.fighters:
			if not f.alive or f.extracted or f.panicking: continue
			if f.side == "lus": la += 1
			else: ra += 1
		if la == 0 or ra == 0:
			break
	var la_end := 0; var ra_end := 0
	for f in sim.fighters:
		if not f.alive or f.extracted or f.panicking: continue
		if f.side == "lus": la_end += 1
		else: ra_end += 1
	var winner := "lus" if ra_end == 0 else ("rom" if la_end == 0 else "draw")
	var out := {"dur": sim.sim_time, "winner": winner, "blocks": m["blocks"], "hits": m["hits"], "lus_alive": la_end, "rom_alive": ra_end}
	sim.dispose()
	return out

# ─────────────────────────── Full Battle Multi-Strategy Benchmark ───────────────────────────

func _run_suite(label: String, sc_id: String, tactic: String, max_s: float) -> void:
	print("--- %s | Tactic: %s ---" % [label, tactic])
	var durs: Array[float] = []
	var first_ks: Array[float] = []
	var surv_times: Array[float] = []
	var step_ms_all: Array[float] = []
	var sum_ldead := 0.0; var sum_lext := 0.0; var sum_rdead := 0.0; var sum_rpan := 0.0; var sum_rallied := 0.0
	var sum_blocks := 0.0; var sum_flanks := 0.0; var sum_hits := 0.0
	var sum_coh := 0.0; var sum_sta := 0.0; var sum_wind := 0.0; var sum_exh := 0.0; var sum_mor := 0.0
	var wins := 0; var losses := 0; var timeouts := 0

	for sd in SEEDS:
		var r := _simulate_one(sc_id, tactic, sd, max_s)
		durs.append(float(r["dur"]))
		if float(r["first_kill_s"]) > 0.0: first_ks.append(float(r["first_kill_s"]))
		for st: float in r["death_times"]: surv_times.append(st)
		step_ms_all.append(float(r["avg_step_ms"]))
		sum_ldead += float(r["lus_dead"]); sum_lext += float(r["lus_extracted"])
		sum_rdead += float(r["rom_dead"]); sum_rpan += float(r["rom_panicked"]); sum_rallied += float(r["rallied"])
		sum_blocks += float(r["blocks"]); sum_flanks += float(r["flanks"]); sum_hits += float(r["hits"])
		sum_coh += float(r["avg_cohesion"]); sum_sta += float(r["avg_stamina"])
		sum_wind += float(r["pct_winded"]); sum_exh += float(r["pct_exhausted"]); sum_mor += float(r["avg_morale"])
		var v := str(r["verdict"])
		if v == "VICTORY": wins += 1
		elif v == "DEFEAT": losses += 1
		else: timeouts += 1

	var n := float(SEEDS.size())
	print("  Outcomes: %dW / %dL / %dT (WinRate %.0f%%) | Dur: min=%.1fs med=%.1fs mean=%.1fs p95=%.1fs max=%.1fs" % [
		wins, losses, timeouts, 100.0 * float(wins) / n,
		_pct(durs, 0.0), _pct(durs, 0.50), _mean(durs), _pct(durs, 0.95), _pct(durs, 1.0)])
	print("  Casualties & Pacing: 1stKill med=%.1fs (min=%.1fs) | Fallen survival med=%.1fs mean=%.1fs | End L-%.1f(ext %.1f) R-%.1f(pan %.1f rally %.1f)" % [
		_pct(first_ks, 0.50), _pct(first_ks, 0.0), _pct(surv_times, 0.50), _mean(surv_times),
		sum_ldead / n, sum_lext / n, sum_rdead / n, sum_rpan / n, sum_rallied / n])
	print("  Formations & Resources: blk=%.1f%% flnk/rear=%.1f%% coh=%.2f | sta=%.1f (wind=%.0f%% exh=%.0f%%) | mor=%.1f | CPU=%.3fms/step (p95=%.3fms)\n" % [
		100.0 * sum_blocks / maxf(sum_hits, 1.0),
		100.0 * sum_flanks / maxf(sum_hits, 1.0),
		sum_coh / n, sum_sta / n, sum_wind / n, sum_exh / n, sum_mor / n,
		_mean(step_ms_all), _pct(step_ms_all, 0.95)])

func _simulate_one(sc_id: String, tactic: String, sd: int, max_s: float) -> Dictionary:
	var map := EaglesRoadMap.new()
	var enc := {}
	if sc_id == "mountain-pass":
		enc = HybridEncounterAdapter.load_imported_scenario(HybridEncounterAdapter.MOUNTAIN_PASS_PATH, map)["encounter"]
	else:
		enc = HybridEncounterAdapter.o_vau_encounter(map)

	var nav := Nav2D.new(map)
	var sim := HybridSim.new(map, nav)
	sim.start_encounter(enc, HybridSim.ControlMode.MODE_A_TACTICAL, sd)

	var metrics := {"blocks": 0, "flanks": 0, "hits": 0, "first_kill_s": -1.0, "rallied": 0}
	var death_times: Array[float] = []
	sim.fx_requested.connect(func(ev: Dictionary):
		var k := str(ev.get("kind", ""))
		if k == "shield_block": metrics["blocks"] += 1; metrics["hits"] += 1
		elif k == "flank_crit":
			if str(ev.get("arc", "flank")) in ["flank", "rear"]:
				metrics["flanks"] += 1
			metrics["hits"] += 1
		elif k in ["slash", "thrust", "hero_slash", "hero_heavy", "hero_spear"]: metrics["hits"] += 1
		elif k == "kill":
			if float(metrics["first_kill_s"]) < 0.0: metrics["first_kill_s"] = sim.sim_time
			death_times.append(sim.sim_time)
	)
	sim.anim_event.connect(func(ev: Dictionary):
		if str(ev.get("type", "")) == "morale_changed" and str(ev.get("state", "")) == "rallied":
			metrics["rallied"] += 1
	)

	var focus := enc["camera_focus"] as Vector2
	sim.select_all()
	if tactic == "frontal":
		# Reckless disorganized frontal charge (COLUMN/open charge into Roman shield wall)
		for sq in sim.lus_squads:
			sq.formation = Formation2D.FormationType.COLUMN
		var tgt := sim.rom_squads[sim.rom_squads.size() - 1]
		sim.cmd_attack_area(sim.selected_squads(), tgt.centroid())
	elif tactic == "defensive_line":
		# Disciplined cohesive LINE hold for melee; slingers stay safely behind the line
		var melee_sqs: Array[HybridSim.Squad] = []
		var ranged_sqs: Array[HybridSim.Squad] = []
		if sim.hero_squad != null:
			sim.hero_squad.formation = Formation2D.FormationType.LINE
			melee_sqs.append(sim.hero_squad)
		for sq in sim.lus_squads:
			if sq.role == "fundeiro":
				sq.formation = Formation2D.FormationType.COLUMN
				ranged_sqs.append(sq)
			else:
				sq.formation = Formation2D.FormationType.LINE
				melee_sqs.append(sq)
		sim.cmd_move_or_defend(melee_sqs, focus + Vector2(-36, 0), 0.0, true)
		if not ranged_sqs.is_empty():
			sim.cmd_move_or_defend(ranged_sqs, nav.project_passable(focus + Vector2(-104, 24), focus), 0.0, true)
		for rsq in sim.rom_squads:
			rsq.alerted = true; rsq.order = "attack"; rsq.anchor = focus
			rsq.path = nav.find_path(rsq.centroid(), focus); rsq.path_i = 0
	elif tactic == "flank_ambush":
		# Pin Roman front with disciplined LINE + Viriato, while flanking squads hit side/rear in WEDGE from ambush cover!
		var center_sqs: Array[HybridSim.Squad] = []
		var flank_sqs: Array[HybridSim.Squad] = []
		if sim.hero_squad != null:
			sim.hero_squad.formation = Formation2D.FormationType.LINE
			center_sqs.append(sim.hero_squad)
		for idx in sim.lus_squads.size():
			var sq := sim.lus_squads[idx]
			if sq.role == "fundeiro": continue
			if idx % 2 == 0:
				sq.formation = Formation2D.FormationType.LINE
				center_sqs.append(sq)
			else:
				sq.formation = Formation2D.FormationType.WEDGE
				flank_sqs.append(sq)
		if not center_sqs.is_empty():
			sim.cmd_move_or_defend(center_sqs, focus + Vector2(-28, 0), 0.0, true)
		if not flank_sqs.is_empty():
			var f_pt := nav.project_passable(focus + Vector2(68, -64), focus)
			sim.cmd_move_or_defend(flank_sqs, f_pt, PI * 0.65, true)
		for rsq in sim.rom_squads:
			rsq.alerted = true; rsq.order = "attack"; rsq.anchor = focus
			rsq.path = nav.find_path(rsq.centroid(), focus); rsq.path_i = 0
	elif tactic == "ambush_trap_withdraw":
		# Pull Roman column into road neck, spring traps at t=10s, engage in WEDGE/LINE, withdraw at t=60s (or once 6+ Romans down)
		for sq in sim.lus_squads:
			if sq.role != "fundeiro":
				sq.formation = Formation2D.FormationType.LINE
		for rsq in sim.rom_squads:
			rsq.alerted = true; rsq.order = "attack"; rsq.anchor = focus
			rsq.path = nav.find_path(rsq.centroid(), focus); rsq.path_i = 0

	var flank_sent := false
	var trap_done := false
	var withdrew := false
	var sample_n := 0
	var coh_sum := 0.0; var sta_sum := 0.0; var mor_sum := 0.0
	var wind_cnt := 0; var exh_cnt := 0; var f_samples := 0

	var t0_us := Time.get_ticks_usec()
	var ticks := 0
	var max_ticks := int(max_s * 60.0)

	while not sim.ended and ticks < max_ticks:
		if tactic == "frontal" and (ticks % 180) == 0:
			sim.select_all()
			for rsq in sim.rom_squads:
				if not rsq.routed and rsq.alive_count() > 0:
					sim.cmd_attack_area(sim.selected_squads(), rsq.centroid()); break
		elif tactic == "flank_ambush":
			if not flank_sent and ticks == 360: # t=6s: spring WEDGE flank into engaged Roman side/rear!
				flank_sent = true
				var fsqs: Array[HybridSim.Squad] = []
				for idx in sim.lus_squads.size():
					if idx % 2 == 1 and sim.lus_squads[idx].role != "fundeiro":
						fsqs.append(sim.lus_squads[idx])
				for rsq in sim.rom_squads:
					if not rsq.routed and rsq.alive_count() > 0:
						sim.cmd_attack_area(fsqs, rsq.centroid()); break
			elif flank_sent and (ticks % 300) == 0:
				for rsq in sim.rom_squads:
					if not rsq.routed and rsq.alive_count() > 0:
						sim.select_all()
						var atk_sqs: Array[HybridSim.Squad] = []
						for sq in sim.lus_squads:
							if sq.role != "fundeiro": atk_sqs.append(sq)
						sim.cmd_attack_area(atk_sqs, rsq.centroid()); break
		elif tactic == "ambush_trap_withdraw":
			if not trap_done and ticks == 600: # t=10s: spring nearest trap onto marching column (1 trap, not all 4!)
				trap_done = true
				for o in sim.objects:
					if o.kind in ["log_trap", "rock_trap"] and not o.used:
						sim._activate_world_object(o, sim.hero)
						break
				sim.select_all()
				for rsq in sim.rom_squads:
					if not rsq.routed and rsq.alive_count() > 0:
						sim.cmd_attack_area(sim.selected_squads(), rsq.centroid()); break
			elif ticks == 1680: # t=28s: spring second trap if another is ready
				for o in sim.objects:
					if o.kind in ["log_trap", "rock_trap"] and not o.used:
						sim._activate_world_object(o, sim.hero)
						break
			elif not withdrew and (ticks >= 4800 or (ticks >= 2700 and (int(sim.stats["rom_dead"]) + int(sim.stats["rom_routed"]) >= 8 or (sim.cart != null and sim.cart.captured)))):
				withdrew = true
				sim.select_all()
				sim.cmd_retreat(sim.selected_squads())

		sim.step()
		ticks += 1

		if (ticks % 120) == 0:
			sample_n += 1
			for f in sim.fighters:
				if f.alive and not f.extracted:
					f_samples += 1
					coh_sum += f.cohesion
					sta_sum += f.stamina
					mor_sum += f.morale
					if f.fatigue_tier == 1: wind_cnt += 1
					elif f.fatigue_tier == 2: exh_cnt += 1

	var elapsed_ms := float(Time.get_ticks_usec() - t0_us) / 1000.0
	var fs := maxf(float(f_samples), 1.0)
	var out := {
		"verdict": str(sim.stats.get("verdict", "TIMEOUT")) if sim.ended else "TIMEOUT",
		"dur": sim.sim_time,
		"first_kill_s": maxf(float(metrics["first_kill_s"]), 0.0),
		"death_times": death_times,
		"lus_dead": int(sim.stats["lus_dead"]),
		"lus_extracted": int(sim.stats["lus_extracted"]),
		"rom_dead": int(sim.stats["rom_dead"]),
		"rom_panicked": int(sim.stats["rom_panicked"]),
		"rallied": int(metrics["rallied"]),
		"blocks": int(metrics["blocks"]),
		"flanks": int(metrics["flanks"]),
		"hits": int(metrics["hits"]),
		"avg_cohesion": coh_sum / fs,
		"avg_stamina": sta_sum / fs,
		"pct_winded": 100.0 * float(wind_cnt) / fs,
		"pct_exhausted": 100.0 * float(exh_cnt) / fs,
		"avg_morale": mor_sum / fs,
		"avg_step_ms": elapsed_ms / maxf(float(ticks), 1.0),
	}
	sim.dispose()
	return out

func _debug_single(sc_id: String, tactic: String, sd: int) -> void:
	var r := _simulate_one(sc_id, tactic, sd, 240.0)
	print("DEBUG %s/%s sd=%d -> %s dur=%.1fs 1stKill=%.1fs L-%d(ext%d) R-%d(pan%d rally%d) blk=%.0f%% flnk=%.0f%% coh=%.2f sta=%.0f mor=%.0f step=%.3fms" % [
		sc_id, tactic, sd, str(r["verdict"]), float(r["dur"]), float(r["first_kill_s"]),
		int(r["lus_dead"]), int(r["lus_extracted"]), int(r["rom_dead"]), int(r["rom_panicked"]), int(r["rallied"]),
		100.0 * float(r["blocks"]) / maxf(float(r["hits"]), 1.0),
		100.0 * float(r["flanks"]) / maxf(float(r["hits"]), 1.0),
		float(r["avg_cohesion"]), float(r["avg_stamina"]), float(r["avg_morale"]), float(r["avg_step_ms"])])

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
