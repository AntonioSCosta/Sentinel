extends SceneTree
## P2 Forensic Investigation Harness — Runs on UNMODIFIED Hybrid Combat V3 (87ed448).
## 1. Diagnoses the exact 240s timeout cases (O Vau frontal, Mountain Pass defensive_line) — stalemate vs defect.
## 2. Measures trap contribution & dominance: 0 traps vs 1 realistic proximity trap vs 2 remote traps vs all traps.
## 3. Measures player intervention window (first contact, first kill, first panic, first rout, shortest battles).

const SEEDS := [147, 203, 311, 419, 527, 613, 709, 821, 907, 1019]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var mode := "all"
	for a in args:
		if a.begins_with("--part="):
			mode = a.substr(7)
	print("=== SENTINEL Hybrid V3.1 — P2 Forensic Investigation (%s) ===" % mode)
	if mode in ["all", "timeouts"]:
		_investigate_timeouts()
	if mode in ["all", "traps_ovau"]:
		_investigate_traps("o-vau")
	if mode in ["all", "traps_pass"]:
		_investigate_traps("mountain-pass")
	quit(0)

# ─────────────────────────── Part 1: 240s Timeout Forensics ───────────────────────────

func _investigate_timeouts() -> void:
	print("\n--- [1] 240s Timeout Forensic Trace ---")
	_scan_for_timeouts("o-vau", "frontal")
	_scan_for_timeouts("mountain-pass", "defensive_line")

func _scan_for_timeouts(sc_id: String, tactic: String) -> void:
	print("  Scanning %s / %s across 10 seeds..." % [sc_id, tactic])
	for sd in SEEDS:
		var map := EaglesRoadMap.new()
		var enc: Dictionary = HybridEncounterAdapter.load_imported_scenario(HybridEncounterAdapter.MOUNTAIN_PASS_PATH, map)["encounter"] if sc_id == "mountain-pass" else HybridEncounterAdapter.o_vau_encounter(map)
		var nav := Nav2D.new(map)
		var sim := HybridSim.new(map, nav)
		sim.start_encounter(enc, HybridSim.ControlMode.MODE_A_TACTICAL, sd)
		var focus: Vector2 = enc["camera_focus"]
		sim.select_all()
		if tactic == "frontal":
			for sq in sim.lus_squads:
				sq.formation = Formation2D.FormationType.COLUMN
			var tgt := sim.rom_squads[sim.rom_squads.size() - 1]
			sim.cmd_attack_area(sim.selected_squads(), tgt.centroid())
		elif tactic == "defensive_line":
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

		var last_dmg_s := 0.0
		sim.fx_requested.connect(func(ev: Dictionary):
			if str(ev.get("kind", "")) in ["slash", "thrust", "flank_crit", "shield_block", "kill"]:
				last_dmg_s = sim.sim_time
		)
		var max_ticks := 240 * 60
		for t in max_ticks:
			if sim.ended: break
			if tactic == "frontal" and (t % 180) == 0:
				sim.select_all()
				for rsq in sim.rom_squads:
					if not rsq.routed and rsq.alive_count() > 0:
						sim.cmd_attack_area(sim.selected_squads(), rsq.centroid()); break
			sim.step()
		if not sim.ended:
			print("  [TIMEOUT] %s/%s seed=%d dur=%.1fs last_combat_s=%.1fs (idle_gap=%.1fs) cart=%s" % [
				sc_id, tactic, sd, sim.sim_time, last_dmg_s, sim.sim_time - last_dmg_s,
				("esc=%s cap=%s dist=%.0f" % [str(sim.cart.escaped), str(sim.cart.captured), sim.cart.road_dist]) if sim.cart != null else "none"])
			for f in sim.fighters:
				if f.alive and not f.extracted:
					var sq_ord := f.group.order if f.group != null else "none"
					var sq_rt := str(f.group.routed) if f.group != null else "?"
					var sq_al := str(f.group.alerted) if f.group != null else "?"
					var tgt_s := ("id=%d(d=%.0f)" % [f.target.id, f.pos.distance_to(f.target.pos)]) if (f.target != null and f.target.alive) else "none"
					print("    ALIVE id=%3d %s %-10s pos=(%5.0f,%5.0f) hp=%5.1f mor=%4.1f pan=%s ord=%-7s rt=%-5s al=%-5s tgt=%s ammo=%d" % [
						f.id, f.side, f.role, f.pos.x, f.pos.y, f.hp, f.morale, str(f.panicking), sq_ord, sq_rt, sq_al, tgt_s, f.ammo])
		else:
			print("    [OK] %s/%s seed=%d verdict=%s dur=%.1fs" % [sc_id, tactic, sd, str(sim.build_encounter_summary().get("verdict", "")), sim.sim_time])
		sim.dispose()

# ─────────────────────────── Part 2: Trap Dominance & Proximity vs Remote ───────────────────────────

func _investigate_traps(sc_id: String) -> void:
	print("\n--- [2] Trap Dominance & Intervention Window Audit (%s · 10 seeds) ---" % sc_id)
	for variant in ["no_traps_combat", "prox_1_trap", "remote_1_trap", "remote_2_traps", "remote_all_traps"]:
		var wins := 0; var durs: Array[float] = []; var first_c: Array[float] = []; var first_k: Array[float] = []
		var first_p: Array[float] = []; var first_r: Array[float] = []
		var sum_trap_hits := 0.0; var sum_trap_kills := 0.0; var sum_traps_used := 0.0
		var sum_ld := 0.0; var sum_rd := 0.0; var sum_rpan := 0.0; var sum_lext := 0.0
		for sd in SEEDS:
			var r := _sim_trap_variant(sc_id, variant, sd)
			if str(r["verdict"]) == "VICTORY": wins += 1
			durs.append(float(r["dur"]))
			if float(r["first_contact_s"]) >= 0.0: first_c.append(float(r["first_contact_s"]))
			if float(r["first_kill_s"]) >= 0.0: first_k.append(float(r["first_kill_s"]))
			if float(r["first_panic_s"]) >= 0.0: first_p.append(float(r["first_panic_s"]))
			if float(r["first_rout_s"]) >= 0.0: first_r.append(float(r["first_rout_s"]))
			sum_trap_hits += float(r["trap_hits"]); sum_trap_kills += float(r["trap_kills"]); sum_traps_used += float(r["traps_used"])
			sum_ld += float(r["lus_dead"]); sum_rd += float(r["rom_dead"]); sum_rpan += float(r["rom_panicked"]); sum_lext += float(r["lus_extracted"])
		var n := float(SEEDS.size())
		print("  %-18s | Win=%2d/10 | dur med=%5.1fs (min=%4.1f max=%5.1f) | 1stC=%4.1fs 1stK=%4.1fs 1stPan=%4.1fs 1stRout=%4.1fs | traps=%.1f hits=%.1f kills=%.1f | L-%.1f(ext%.1f) R-%.1f(pan%.1f)" % [
			variant, wins, _pct(durs, 0.50), _pct(durs, 0.0), _pct(durs, 1.0),
			_pct(first_c, 0.50), _pct(first_k, 0.50), _pct(first_p, 0.50), _pct(first_r, 0.50),
			sum_traps_used / n, sum_trap_hits / n, sum_trap_kills / n,
			sum_ld / n, sum_lext / n, sum_rd / n, sum_rpan / n])

func _sim_trap_variant(sc_id: String, variant: String, sd: int) -> Dictionary:
	var map := EaglesRoadMap.new()
	var enc: Dictionary = HybridEncounterAdapter.load_imported_scenario(HybridEncounterAdapter.MOUNTAIN_PASS_PATH, map)["encounter"] if sc_id == "mountain-pass" else HybridEncounterAdapter.o_vau_encounter(map)
	var nav := Nav2D.new(map)
	var sim := HybridSim.new(map, nav)
	sim.start_encounter(enc, HybridSim.ControlMode.MODE_A_TACTICAL, sd)

	var m := {"first_contact_s": -1.0, "first_kill_s": -1.0, "first_panic_s": -1.0, "first_rout_s": -1.0, "trap_hits": 0, "trap_kills": 0, "traps_used": 0}
	sim.fx_requested.connect(func(ev: Dictionary):
		var k := str(ev.get("kind", ""))
		if k in ["slash", "thrust", "flank_crit", "shield_block"] and float(m["first_contact_s"]) < 0.0:
			m["first_contact_s"] = sim.sim_time
		elif k == "kill" and float(m["first_kill_s"]) < 0.0:
			m["first_kill_s"] = sim.sim_time
		elif k == "morale_break" and float(m["first_panic_s"]) < 0.0:
			m["first_panic_s"] = sim.sim_time
	)

	var focus: Vector2 = enc["camera_focus"]
	for sq in sim.lus_squads:
		if sq.role != "fundeiro": sq.formation = Formation2D.FormationType.LINE
	for rsq in sim.rom_squads:
		rsq.alerted = true; rsq.order = "attack"; rsq.anchor = focus
		rsq.path = nav.find_path(rsq.centroid(), focus); rsq.path_i = 0

	# For realistic proximity trap: physically send squad 1 to the nearest road trap first!
	var first_trap: HybridSim.WorldObject = null
	for o in sim.objects:
		if o.kind in ["log_trap", "rock_trap"]:
			first_trap = o; break
	if variant == "prox_1_trap" and first_trap != null:
		sim.cmd_move_or_defend([sim.lus_squads[0]], first_trap.pos, 0.0, true)

	var engaged := false
	var withdrew := false
	var prox_sprung := false
	var max_ticks := 240 * 60
	for t in max_ticks:
		if sim.ended: break
		if float(m["first_rout_s"]) < 0.0:
			for rsq in sim.rom_squads:
				if rsq.routed: m["first_rout_s"] = sim.sim_time; break

		if variant == "prox_1_trap" and not prox_sprung and first_trap != null:
			# Only springs if squad 1 is physically within trigger range AND >=2 Romans are inside impact zone!
			if sim.lus_squads[0].alive_count() > 0 and sim.lus_squads[0].centroid().distance_to(first_trap.pos) <= first_trap.radius + 16.0:
				var roms_in := sim._count_side_near(first_trap.impact_pos, 84.0, "rom")
				if roms_in >= 2:
					prox_sprung = true
					var rdead0 := int(sim.stats["rom_dead"])
					sim.try_squad_interact([sim.lus_squads[0]])
					m["traps_used"] += 1
					m["trap_hits"] += roms_in
					m["trap_kills"] += int(sim.stats["rom_dead"]) - rdead0
					sim.select_all()
					for rsq in sim.rom_squads:
						if not rsq.routed and rsq.alive_count() > 0:
							sim.cmd_attack_area(sim.selected_squads(), rsq.centroid()); break
					engaged = true
		elif variant == "no_traps_combat" and not engaged and t == 600:
			engaged = true
			sim.select_all()
			for rsq in sim.rom_squads:
				if not rsq.routed and rsq.alive_count() > 0:
					sim.cmd_attack_area(sim.selected_squads(), rsq.centroid()); break
		elif variant in ["remote_1_trap", "remote_2_traps", "remote_all_traps"]:
			if t == 600:
				engaged = true
				for o in sim.objects:
					if o.kind in ["log_trap", "rock_trap"] and not o.used:
						var roms_in := sim._count_side_near(o.impact_pos, 86.0, "rom")
						var rdead0 := int(sim.stats["rom_dead"])
						sim._activate_world_object(o, sim.hero)
						m["traps_used"] += 1
						m["trap_hits"] += roms_in
						m["trap_kills"] += int(sim.stats["rom_dead"]) - rdead0
						if variant != "remote_all_traps": break
				sim.select_all()
				for rsq in sim.rom_squads:
					if not rsq.routed and rsq.alive_count() > 0:
						sim.cmd_attack_area(sim.selected_squads(), rsq.centroid()); break
			elif t == 1680 and variant == "remote_2_traps":
				for o in sim.objects:
					if o.kind in ["log_trap", "rock_trap"] and not o.used:
						var roms_in := sim._count_side_near(o.impact_pos, 86.0, "rom")
						var rdead0 := int(sim.stats["rom_dead"])
						sim._activate_world_object(o, sim.hero)
						m["traps_used"] += 1
						m["trap_hits"] += roms_in
						m["trap_kills"] += int(sim.stats["rom_dead"]) - rdead0
						break

		if not withdrew and (t >= 4800 or (t >= 2700 and (int(sim.stats["rom_dead"]) + int(sim.stats["rom_routed"]) >= 8 or (sim.cart != null and sim.cart.captured)))):
			withdrew = true
			sim.select_all()
			sim.cmd_retreat(sim.selected_squads())

		sim.step()

	var out := {
		"verdict": str(sim.stats.get("verdict", "TIMEOUT")) if sim.ended else "TIMEOUT",
		"dur": sim.sim_time,
		"first_contact_s": m["first_contact_s"],
		"first_kill_s": m["first_kill_s"],
		"first_panic_s": m["first_panic_s"],
		"first_rout_s": m["first_rout_s"],
		"traps_used": m["traps_used"],
		"trap_hits": m["trap_hits"],
		"trap_kills": m["trap_kills"],
		"lus_dead": int(sim.stats["lus_dead"]),
		"lus_extracted": int(sim.stats["lus_extracted"]),
		"rom_dead": int(sim.stats["rom_dead"]),
		"rom_panicked": int(sim.stats["rom_panicked"]),
	}
	sim.dispose()
	return out

func _pct(arr: Array[float], p: float) -> float:
	if arr.is_empty(): return 0.0
	var c := arr.duplicate()
	c.sort()
	var idx := clampi(int(round(float(c.size() - 1) * p)), 0, c.size() - 1)
	return float(c[idx])
