extends SceneTree
## Multi-Scenario Functional Verification & GTX 1060 Visual Capture for SENTINEL Hybrid Combat.
## Tests BOTH O Vau (native regression) and Mountain Pass (imported via ScenarioMapLoader),
## strict authoring validation (no silent relocation), high-ground threshold (elev >= 2),
## direct control, tactical orders, traps, morale/panic, withdrawal, victory & defeat.

var _fails := 0
var _passes := 0

func _check(cond: bool, label: String, detail := "") -> void:
	if cond:
		_passes += 1
		print("  [PASS] %s%s" % [label, (" — " + detail) if detail != "" else ""])
	else:
		_fails += 1
		print("  [FAIL] %s%s" % [label, (" — " + detail) if detail != "" else ""])

func _initialize() -> void:
	var capture_mode := "--capture" in OS.get_cmdline_user_args()
	if capture_mode:
		await _run_visual_captures()
	else:
		_run_headless_tests()
	quit(0 if _fails == 0 else 1)

func _run_headless_tests() -> void:
	print("=== SENTINEL Hybrid Combat V3 — Full Verification Suite ===")
	_test_o_vau_regression()
	_test_strict_validation_and_high_ground()
	_test_mountain_pass_full()
	_test_v3_depth_morale_and_contract()
	_test_v31_defect_fixes()
	print("=== Total: %d passed, %d failed ===" % [_passes, _fails])

func _test_o_vau_regression() -> void:
	print("\n--- [1/3] O Vau Regression Suite ---")
	var map := EaglesRoadMap.new()
	var nav := Nav2D.new(map)
	var sim := HybridSim.new(map, nav)
	var seen_orders := {}
	sim.order_issued.connect(func(ev: Dictionary): seen_orders[str(ev.get("kind", ""))] = ev)

	var vres := sim.start_skirmish(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	_check(bool(vres["ok"]), "O Vau encounter passes strict validation")
	var lus_n := 0; var rom_n := 0; var off_n := 0
	for f in sim.fighters:
		if f.side == "lus": lus_n += 1
		else:
			rom_n += 1
			if f.is_officer: off_n += 1
	_check(lus_n == 13 and sim.lus_squads.size() == 3, "O Vau Lusitanian roster", "Viriato + 12 in 3 squads")
	_check(rom_n == 20 and sim.rom_squads.size() == 4 and off_n == 1, "O Vau Roman roster", "20 Romans + Centurion")
	_check(sim.cart != null and sim.objects.size() == 5 and sim.ambush_zones.size() == 3, "O Vau cart, 5 objects & 3 ambush zones")

	# Direct WASD + Sprint + Dodge
	var p0 := sim.hero.pos
	sim.input_move = Vector2(-1.0, 0.0)
	sim.input_sprint = true
	sim.input_aim_world = p0 + Vector2(-100, 0)
	for _i in 30: sim.step()
	_check(p0.distance_to(sim.hero.pos) > 40.0 and sim.hero.stamina < 99.0, "Direct WASD + Sprint")
	sim.input_sprint = false
	sim.queue_hero_dodge()
	sim.step()
	_check(sim.hero.dodge_t > 0.0, "Direct Dodge step triggered")

	# Falcata 3-hit combo & Spear swap
	sim.start_skirmish(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	var dummy_rom: HybridSim.Fighter = sim.rom_squads[3].members[0]
	for other in sim.fighters:
		if other.side == "rom" and other != dummy_rom and other.group != sim.rom_squads[2]: other.alive = false
	sim.hero.pos = nav.project_passable(dummy_rom.pos + Vector2(-26, 0), dummy_rom.pos)
	sim.input_move = Vector2.ZERO
	var hp_before := dummy_rom.hp
	var steps_seen: Array[int] = []
	for _hit in 3:
		sim.input_aim_world = dummy_rom.pos
		sim.queue_hero_attack()
		for _t in 32:
			sim.input_aim_world = dummy_rom.pos
			sim.step()
		steps_seen.append(sim.hero.combo_step)
	_check(dummy_rom.hp < hp_before and steps_seen == [1, 2, 0], "Falcata 3-hit combo cycles & hits")

	sim.start_skirmish(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	_check(sim.toggle_hero_weapon() == HybridSim.WeaponKind.SPEAR, "Weapon swap Falcata -> Spear")
	var dummy2: HybridSim.Fighter = sim.rom_squads[2].members[0]
	for other in sim.fighters:
		if other.side == "rom" and other != dummy2 and other.group != sim.rom_squads[1]: other.alive = false
	sim.hero.pos = nav.project_passable(dummy2.pos + Vector2(-48, 0), dummy2.pos)
	var hp2 := dummy2.hp
	sim.input_aim_world = dummy2.pos
	sim.queue_hero_attack()
	for _t in 22:
		sim.input_aim_world = dummy2.pos
		sim.step()
	_check(dummy2.hp < hp2, "Spear 58px thrust hits at long reach")

	# Caetra Perfect Parry
	sim.start_skirmish(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	var att: HybridSim.Fighter = sim.rom_squads[0].members[0]
	sim.hero.pos = nav.project_passable(att.pos + Vector2(-22, 0), att.pos)
	sim.input_aim_world = att.pos
	att.windup_t = 0.05; att.windup_target = sim.hero; att.windup_dir = (sim.hero.pos - att.pos).normalized()
	sim.input_block = true
	for _t in 10: sim.step()
	_check(int(sim.stats["hero_parries"]) >= 1 and att.stagger_t > 1.0, "Caetra Perfect Parry staggers attacker")
	sim.input_block = false

	# Javelin throw
	sim.start_skirmish(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	var jtgt: HybridSim.Fighter = sim.rom_squads[0].members[0]
	sim.hero.pos = nav.project_passable(jtgt.pos + Vector2(-72, 0), jtgt.pos)
	sim.input_aim_world = jtgt.pos
	sim.queue_hero_throw()
	for _t in 30:
		sim.input_aim_world = jtgt.pos
		sim.step()
	_check(int(sim.stats["hero_throws_hit"]) >= 1, "Aimed Javelin throw hits")

	# Traps & Brazier
	_check(not sim.objects.any(func(o): return o.kind == "log_trap"), "O Vau has no obsolete timber trap")
	for o in sim.objects:
		if o.kind == "rock_trap":
			sim.hero.pos = o.pos
			sim.rom_squads[1].members[0].pos = o.impact_pos
			sim.queue_hero_interact(); sim.step()
			_check(bool(sim.stats["rock_trap_sprung"]), "O Vau Boulder Trap springs")
		elif o.kind == "brazier":
			sim.hero.pos = o.pos; sim.queue_hero_interact(); sim.step()
			_check(bool(sim.stats["brazier_lit"]), "O Vau War Brazier lights")

	# All 7 order events
	seen_orders.clear()
	sim.start_skirmish(HybridSim.ControlMode.MODE_A_TACTICAL, 147)
	sim.select_squad_key(4, false)
	var sel := sim.selected_squads()
	sim.cmd_move_or_defend(sel, map.tile_to_world(22, 18), NAN, false)
	sim.cmd_move_or_defend(sel, map.tile_to_world(23, 18), 0.1, true)
	sim.cmd_attack_area(sel, sim.rom_squads[0].centroid())
	sim.cmd_follow_hero(sel)
	sim.cycle_formation(sel)
	sim.cmd_retreat([sim.lus_squads[2]])
	for m in sim.lus_squads[0].members: m.pos = sim.objects[0].pos
	sim.try_squad_interact([sim.lus_squads[0]])
	_check(seen_orders.size() == 7, "All 7 diegetic order events emitted", str(seen_orders.keys()))

	# O Vau Anti-blob + Victory
	sim.start_skirmish(HybridSim.ControlMode.MODE_A_TACTICAL, 147)
	sim.select_all()
	if sim.cart != null: sim.cart.stalled_t = 120.0  # Keep cart stalled while testing pure combat victory
	for f in sim.fighters:
		if f.side == "lus": f.max_hp = 240.0; f.hp = 240.0; f.experience = 3
		else: f.max_hp = 45.0; f.hp = 45.0
	var min_d := 999.0; var viol := 0
	for t in 10800:
		if sim.ended: break
		if (t % 120) == 0:
			sim.select_all()
			for rsq in sim.rom_squads:
				if rsq.routed: continue
				var act := 0
				for m in rsq.alive_members():
					if not m.panicking: act += 1
				if act > 0:
					sim.cmd_attack_area(sim.selected_squads(), rsq.centroid()); break
		sim.step()
		if t >= 120 and t <= 600 and (t % 20) == 0:
			var al: Array[HybridSim.Fighter] = []
			for f in sim.fighters:
				if f.alive and not f.extracted: al.append(f)
			for i in al.size():
				for j in range(i + 1, al.size()):
					var d := al[i].pos.distance_to(al[j].pos)
					if d < min_d: min_d = d
					if d < 13.5: viol += 1
	_check(viol == 0 and sim.ended and str(sim.stats["verdict"]) == "VICTORY", "O Vau anti-blob & Victory", "min_d=%.1fpx dur=%.1fs verdict=%s lus=%d rom=%d" % [min_d, float(sim.stats["duration_s"]), str(sim.stats["verdict"]), int(sim.stats["lus_alive"]), int(sim.stats["rom_alive"])])
	sim.dispose()

func _test_strict_validation_and_high_ground() -> void:
	print("\n--- [2/3] Strict Validation & High-Ground Elevation Threshold ---")
	var map := EaglesRoadMap.new()
	var nav := Nav2D.new(map)
	var sim := HybridSim.new(map, nav)

	# High-ground check on O Vau: valley (elev=1) MUST be false; ridge (elev=2) MUST be true!
	sim.start_skirmish(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	var valley_hero := sim.hero
	var ridge_slinger := sim.lus_squads[2].members[0]
	_check(map.elevation_at(valley_hero.pos) == 1 and not valley_hero.on_high_ground, "High-ground FALSE on valley floor (elev == 1)")
	_check(map.elevation_at(ridge_slinger.pos) == 2 and ridge_slinger.on_high_ground, "High-ground TRUE on mountain ridge (elev == 2)")

	# Strict validation negative test: impassable hero spawn & trap point MUST fail loudly (zero silent relocation!)
	var bad_enc := HybridEncounterAdapter.o_vau_encounter(map)
	# Find an actual impassable water/cliff tile
	var bad_pt := Vector2.ZERO
	for ty in EaglesRoadMap.H_TILES:
		for tx in EaglesRoadMap.W_TILES:
			if not map.passable_tile(tx, ty):
				bad_pt = map.tile_to_world(tx, ty); break
		if bad_pt != Vector2.ZERO: break
	bad_enc["hero"]["pos"] = bad_pt
	bad_enc["objects"][0]["pos"] = bad_pt
	var bad_res := sim.start_encounter(bad_enc, HybridSim.ControlMode.MODE_B_HYBRID, 147)
	_check(not bool(bad_res["ok"]) and (bad_res["errors"] as Array).size() >= 2 and sim.fighters.is_empty(),
		"Strict validation rejects impassable spawn & trap without silent relocation",
		"errors=%d" % (bad_res["errors"] as Array).size())
	sim.dispose()

func _test_mountain_pass_full() -> void:
	print("\n--- [3/3] Mountain Pass Multi-Scenario Suite ---")
	var map := EaglesRoadMap.new()
	var loaded := HybridEncounterAdapter.load_imported_scenario(HybridEncounterAdapter.MOUNTAIN_PASS_PATH, map)
	_check(bool(loaded["ok"]), "Mountain Pass loads via ScenarioMapLoader", str(loaded.get("errors", [])))
	if not bool(loaded["ok"]): return

	var enc: Dictionary = loaded["encounter"]
	var nav := Nav2D.new(map)
	var sim := HybridSim.new(map, nav)
	var vres := sim.start_encounter(enc, HybridSim.ControlMode.MODE_B_HYBRID, 147)
	_check(bool(vres["ok"]), "Mountain Pass passes strict encounter validation (0 silent relocations)", str(vres.get("errors", [])))
	_check(sim.lus_squads.size() == 5 and int(sim.stats["lus_total"]) == 24, "Mountain Pass Lusitanian roster", "Viriato + 5 squads = %d" % int(sim.stats["lus_total"]))
	_check(sim.rom_squads.size() == 4 and int(sim.stats["rom_total"]) == 24, "Mountain Pass Roman roster", "4 groups = %d" % int(sim.stats["rom_total"]))
	_check(sim.cart == null and sim.exits.size() == 2 and sim.ambush_zones.size() == 2, "Mountain Pass exits, groves & no invented cart")

	# Verify high-ground threshold on Mountain Pass (valley elev=1 vs ridge elev=2)
	var valley_pt := Vector2.ZERO
	var ridge_pt := Vector2.ZERO
	for ty in EaglesRoadMap.H_TILES:
		for tx in EaglesRoadMap.W_TILES:
			if not map.passable_tile(tx, ty): continue
			var p := map.tile_to_world(tx, ty)
			if map.elevation_at(p) == 1 and valley_pt == Vector2.ZERO: valley_pt = p
			elif map.elevation_at(p) == 2 and ridge_pt == Vector2.ZERO: ridge_pt = p
	sim.hero.pos = valley_pt
	sim._update_terrain_flags()
	var mp_valley_ok := not sim.hero.on_high_ground
	sim.hero.pos = ridge_pt
	sim._update_terrain_flags()
	var mp_ridge_ok := sim.hero.on_high_ground
	_check(mp_valley_ok and mp_ridge_ok, "Mountain Pass high-ground threshold (elev 1=false, elev 2=true)")

	# Verify direct movement, 5-squad selection, orders, trap trigger, 600 steps & anti-blob spacing
	sim.start_encounter(enc, HybridSim.ControlMode.MODE_B_HYBRID, 147)
	var hp0 := sim.hero.pos
	sim.input_move = Vector2(1.0, 0.2)
	sim.input_aim_world = hp0 + Vector2(80, 0)
	for _i in 24: sim.step()
	_check(hp0.distance_to(sim.hero.pos) > 25.0, "Mountain Pass direct WASD movement")
	sim.input_move = Vector2.ZERO

	sim.select_squad_key(5, false)
	_check(sim.selected_squads().size() == 1 and sim.selected_squads()[0].key == 5, "Select 5th squad (Slingers) works")
	sim.select_all()
	_check(sim.selected_squads().size() == 5, "Select All selects all 5 Mountain Pass squads")

	# Trigger an imported obstruction trap on Mountain Pass
	var trap_obj: HybridSim.WorldObject = null
	for o in sim.objects:
		if o.kind == "rock_trap":
			trap_obj = o; break
	_check(trap_obj != null, "Imported obstruction trap created on Mountain Pass")
	if trap_obj != null:
		sim.hero.pos = trap_obj.pos
		sim.rom_squads[3].members[0].pos = trap_obj.impact_pos
		var rhp := sim.rom_squads[3].members[0].hp
		sim.queue_hero_interact(); sim.step()
		_check(trap_obj.used and sim.rom_squads[3].members[0].hp == rhp, "Imported Mountain Pass rockfall releases without instant damage")
		for _t in ceili(HybridSim.ROCKFALL_TRAVEL_S / HybridSim.FIXED_DT) + 2:
			sim.rom_squads[3].members[0].pos = trap_obj.impact_pos
			sim.step()
		_check(sim.rom_squads[3].members[0].hp < rhp, "Imported Mountain Pass rockfall damages Romans on arrival")

	# Run 600 fixed steps of real combat on Mountain Pass & assert anti-blob + morale/panic
	sim.start_encounter(enc, HybridSim.ControlMode.MODE_A_TACTICAL, 147)
	sim.select_all()
	sim.cmd_attack_area(sim.selected_squads(), sim.rom_squads[3].centroid())
	var mp_viol := 0; var mp_min := 999.0
	for t in 600:
		if sim.ended: break
		sim.step()
		if t >= 120 and (t % 20) == 0:
			var al: Array[HybridSim.Fighter] = []
			for f in sim.fighters:
				if f.alive and not f.extracted: al.append(f)
			for i in al.size():
				for j in range(i + 1, al.size()):
					var d := al[i].pos.distance_to(al[j].pos)
					if d < mp_min: mp_min = d
					if d < 13.5: mp_viol += 1
	_check(mp_viol == 0, "Mountain Pass 600-step clash maintains anti-blob spacing", "min_d=%.1fpx viol=%d" % [mp_min, mp_viol])

	# Verify authored exit withdrawal & victory on Mountain Pass
	sim.start_encounter(enc, HybridSim.ControlMode.MODE_A_TACTICAL, 147)
	# Kill 5 Romans so guerrilla withdrawal victory condition is satisfied
	for i in 5:
		sim._damage_fighter(sim.rom_squads[3].members[i], 300.0, sim.hero, Vector2.RIGHT)
	sim.select_all()
	sim.cmd_retreat(sim.selected_squads())
	for _t in 3600:
		if sim.ended: break
		sim.step()
	_check(sim.ended and str(sim.stats["verdict"]) == "VICTORY" and int(sim.stats["lus_extracted"]) >= 12,
		"Mountain Pass withdrawal extracts at authored exits & ends cleanly",
		"verdict=%s extracted=%d dur=%.1fs" % [str(sim.stats["verdict"]), int(sim.stats["lus_extracted"]), float(sim.stats["duration_s"])])

	# Verify DEFEAT reachability on Mountain Pass
	sim.start_encounter(enc, HybridSim.ControlMode.MODE_B_HYBRID, 147)
	var rc := sim.rom_squads[1].centroid()
	for f in sim.fighters:
		if f.side == "lus":
			f.hp = 8.0
			f.pos = nav.project_passable(rc + Vector2(-24, float((f.id % 5) - 2) * 14.0), rc)
	sim.select_all()
	sim.cmd_attack_area(sim.selected_squads(), rc)
	for _t in 2400:
		if sim.ended: break
		sim.step()
	_check(sim.ended and str(sim.stats["verdict"]) == "DEFEAT", "Mountain Pass DEFEAT reachable cleanly", "verdict=%s dur=%.1fs" % [str(sim.stats["verdict"]), float(sim.stats["duration_s"])])
	sim.dispose()

func _test_v3_depth_morale_and_contract() -> void:
	print("\n--- [4/4] Hybrid Combat V3 Depth, Morale, Astra V0.5 Contract & Determinism ---")
	var map := EaglesRoadMap.new()
	var nav := Nav2D.new(map)
	var sim := HybridSim.new(map, nav)

	# 1. Mountain Pass safe initial spawn separation (>= 150px from every Roman squad!)
	var mp_map := EaglesRoadMap.new()
	var mp_loaded := HybridEncounterAdapter.load_imported_scenario(HybridEncounterAdapter.MOUNTAIN_PASS_PATH, mp_map)
	var mp_enc: Dictionary = mp_loaded["encounter"]
	var min_sep := 9999.0
	for sq in mp_enc["squads"]:
		for r in mp_enc["romans"]:
			var d := (sq["pos"] as Vector2).distance_to(r["pos"] as Vector2)
			if d < min_sep: min_sep = d
	_check(min_sep >= 150.0, "Mountain Pass safe initial spawn separation (>= 150px)", "min_sep=%.1fpx" % min_sep)

	# 2. Directional Front / Flank / Rear arcs (no false flanks from ordinary frontal strafing!)
	sim.start_skirmish(HybridSim.ControlMode.MODE_A_TACTICAL, 147)
	var def := sim.rom_squads[0].members[0]
	def.heading = 0.0  # Facing East (+X)
	var arc_front_straight := sim._classify_arc(def, Vector2(-1.0, 0.0))       # Incoming from East (0 deg)
	var arc_front_strafe := sim._classify_arc(def, Vector2(-0.15, -0.988).normalized()) # ~81 deg strafe
	var arc_flank := sim._classify_arc(def, Vector2(0.30, -0.954).normalized()) # ~107 deg true flank
	var arc_rear := sim._classify_arc(def, Vector2(0.95, 0.31).normalized())    # ~162 deg true rear
	_check(arc_front_straight == "front" and arc_front_strafe == "front" and arc_flank == "flank" and arc_rear == "rear",
		"Directional arcs classify front/strafe/flank/rear cleanly",
		"%s / %s / %s / %s" % [arc_front_straight, arc_front_strafe, arc_flank, arc_rear])

	# 3. AI Stamina consumption, fatigue_changed anim_event, guard-pause & recovery
	var events: Array[Dictionary] = []
	sim.anim_event.connect(func(ev: Dictionary): events.append(ev))
	sim.select_all()
	sim.cmd_attack_area(sim.selected_squads(), sim.rom_squads[0].centroid())
	var saw_fatigue := false; var saw_ai_block := false; var saw_guard_pause := false
	for _t in 1500:
		if sim.ended: break
		sim.step()
		for f in sim.fighters:
			if not f.is_hero and f.alive:
				if f.fatigue_tier >= 1: saw_fatigue = true
				if f.blocking: saw_ai_block = true
				if f.guard_pause_t > 0.0: saw_guard_pause = true
	var saw_fat_ev := false; var saw_blk_ev := false
	for ev in events:
		var ty := str(ev.get("type", ""))
		if ty == "fatigue_changed": saw_fat_ev = true
		elif ty == "block_impact": saw_blk_ev = true
	_check(saw_fatigue and saw_fat_ev and saw_ai_block and saw_guard_pause and saw_blk_ev,
		"AI stamina/fatigue tiers, guard-pause, AI shield blocking & anim_events active")

	# 4. Experience differentiation (Veteran exp=3 vs Levy exp=0)
	var vet_enc := HybridEncounterAdapter.o_vau_encounter(map)
	var cc := map.tile_to_world(26, 20)
	vet_enc["cart"] = {}; vet_enc["objects"] = []; vet_enc["ambush_zones"] = []
	vet_enc["squads"] = [{"id": 1, "key": 1, "name": "Vet", "pos": cc + Vector2(-24, 0), "heading": 0.0, "formation": Formation2D.FormationType.LINE, "roles": ["espadeiro"], "experience": 3, "order": "defend"}]
	vet_enc["romans"] = [{"id": 101, "name": "Levy", "pos": cc + Vector2(24, 0), "heading": PI, "formation": Formation2D.FormationType.LINE, "roles": ["espadeiro"], "experience": 0, "officer": false, "order": "patrol"}]
	sim.start_encounter(vet_enc, HybridSim.ControlMode.MODE_A_TACTICAL, 147)
	sim.hero.extracted = true
	var vet_f := sim.lus_squads[0].members[0]
	var lev_f := sim.rom_squads[0].members[0]
	var blk_v := sim._compute_block_chance(vet_f, lev_f, "front", false)
	var blk_l := sim._compute_block_chance(lev_f, vet_f, "front", false)
	sim.select_all(); sim.cmd_attack_area(sim.selected_squads(), lev_f.pos)
	for _t in 3600:
		sim.step()
		if not vet_f.alive or not lev_f.alive or lev_f.panicking: break
	_check(blk_v > blk_l + 0.15 and vet_f.alive and (not lev_f.alive or lev_f.panicking),
		"Experience meaningfully differentiates Veteran(3) vs Levy(0)",
		"blk %.2f vs %.2f, dur=%.1fs" % [blk_v, blk_l, sim.sim_time])

	# 5. Formation cohesion: disciplined LINE defend > isolated open fighter
	sim.start_skirmish(HybridSim.ControlMode.MODE_A_TACTICAL, 147)
	sim.lus_squads[1].formation = Formation2D.FormationType.LINE
	sim.lus_squads[1].order = "defend"
	var lone := sim.rom_squads[0].members[0]
	lone.pos = map.tile_to_world(16, 18)  # Isolated far from comrades
	for _t in 15: sim.step()
	var line_coh := sim.lus_squads[1].cohesion
	_check(line_coh >= 0.65 and lone.cohesion == 0.0,
		"Cohesive LINE formation has high cohesion vs isolated warrior (0.0)",
		"line_coh=%.2f lone_coh=%.2f" % [line_coh, lone.cohesion])

	# 6. Localized Officer Death Shock (affects <= 132px, ZERO effect > 200px!)
	sim.start_skirmish(HybridSim.ControlMode.MODE_A_TACTICAL, 147)
	var off := sim.rom_squads[3].members[0]
	var near_rom := sim.rom_squads[3].members[1]
	var far_rom := sim.rom_squads[2].members[0]  # Bridge Watch, far south-east (> 220px away!)
	var far_dist := off.pos.distance_to(far_rom.pos)
	var far_m0 := far_rom.morale
	var near_m0 := near_rom.morale
	sim._damage_fighter(off, 400.0, sim.hero, Vector2.RIGHT)
	_check(far_dist > 160.0 and near_rom.morale < near_m0 - 5.0 and absf(far_rom.morale - far_m0) < 0.01,
		"Officer death morale shock is strictly localized (zero map-wide shock)",
		"near_drop=%.1f far_dist=%.0fpx far_drop=%.1f" % [near_m0 - near_rom.morale, far_dist, far_m0 - far_rom.morale])

	# 7. Contagion cooldown & Panic Rally Recovery
	sim.start_skirmish(HybridSim.ControlMode.MODE_A_TACTICAL, 147)
	var p1 := sim.rom_squads[3].members[1]
	var p2 := sim.rom_squads[3].members[2]
	p2.pos = p1.pos + Vector2(30, 0)
	sim._trigger_fighter_panic(p1)
	var cd_set := p2.morale_cd_t > 0.0
	var m_after_first := p2.morale
	sim._shock_morale(p2, 10.0, true)  # Must be ignored during contagion cooldown!
	var cd_blocked := absf(p2.morale - m_after_first) < 0.01
	# Move p1 safely away from enemies (passable eastern road) so it recovers & rallies cleanly
	p1.pos = map.tile_to_world(42, 20)
	p1.flee_path = nav.find_path(p1.pos, sim.roman_exit)
	p1.flee_i = 0
	p1.morale = 40.0
	var rally_box := {"seen": false}
	sim.anim_event.connect(func(ev: Dictionary):
		if int(ev.get("id", -1)) == p1.id and str(ev.get("type", "")) == "morale_changed" and str(ev.get("state", "")) == "rallied":
			rally_box["seen"] = true
	)
	for _t in 120:
		sim.step()
		if not p1.panicking: break
	_check(cd_set and cd_blocked and not p1.panicking and p1.has_rallied and bool(rally_box["seen"]),
		"Contagion cooldown prevents cascade & safe panicking soldier rallies cleanly",
		"cd=%s blk=%s pan=%s ral=%s ev=%s mor=%.1f ext=%s" % [str(cd_set), str(cd_blocked), str(p1.panicking), str(p1.has_rallied), str(rally_box["seen"]), p1.morale, str(p1.extracted)])

	# 8. Astra Visual V0.5 Earlier Throw Anticipation Contract (throw_windup BEFORE ammo decrement!)
	sim.start_skirmish(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	var throw_ev_log: Array[Dictionary] = []
	sim.anim_event.connect(func(ev: Dictionary):
		if int(ev.get("id", -1)) != sim.hero.id: return
		var ty := str(ev.get("type", ""))
		if ty in ["throw_windup", "throw_release"]:
			throw_ev_log.append(ev)
	)
	var ammo0 := sim.hero.ammo
	sim.input_aim_world = sim.hero.pos + Vector2(120, 0)
	sim.queue_hero_throw()
	sim.step()  # Tick 1: must be in throw_windup with UNCHANGED ammo!
	var windup_before_dec := (sim.hero.throw_windup_t > 0.0 and sim.hero.throwing and sim.hero.ammo == ammo0 and throw_ev_log.size() == 1 and str(throw_ev_log[0]["type"]) == "throw_windup")
	for _t in 15: sim.step()  # Finish 0.16s anticipation -> release & ammo decrement!
	var released_cleanly := (not sim.hero.throwing and sim.hero.ammo == ammo0 - 1 and throw_ev_log.size() == 2 and str(throw_ev_log[1]["type"]) == "throw_release" and sim.hero.strike_anim_t > 0.0)
	_check(windup_before_dec and released_cleanly,
		"Astra V0.5 contract: throw_windup fires BEFORE ammo decrement, then throw_release + follow-through",
		"before=%s rel=%s evs=%d ammo=%d->%d" % [str(windup_before_dec), str(released_cleanly), throw_ev_log.size(), ammo0, sim.hero.ammo])

	# 9. Bit-exact Determinism Check (2 independent runs on O Vau + Mountain Pass)
	var h_ovau_a := _sim_determinism_hash("o-vau", 147, 1200)
	var h_ovau_b := _sim_determinism_hash("o-vau", 147, 1200)
	var h_pass_a := _sim_determinism_hash("mountain-pass", 311, 1200)
	var h_pass_b := _sim_determinism_hash("mountain-pass", 311, 1200)
	_check(h_ovau_a == h_ovau_b and h_pass_a == h_pass_b,
		"Deterministic 1200-tick replay bit-exact on both O Vau and Mountain Pass",
		"ovau=%s pass=%s" % [h_ovau_a.substr(0, 12), h_pass_a.substr(0, 12)])

	sim.dispose()

## V3.1 (Antigravity, e305f9d): the three 240 s timeouts its P2 forensics traced to defects, replayed with the same
## orders (tools/qa_p2_investigate.gd), and the routed-squad rally deadlock. Combat values are not touched.
func _test_v31_defect_fixes() -> void:
	print("\n--- V3.1 defect fixes: obstacle pursuit, routed squads ---")
	for c in [["o-vau", "frontal", 527], ["mountain-pass", "defensive_line", 419], ["mountain-pass", "defensive_line", 1019]]:
		var dur := _run_tactic(c[0], c[1], c[2])
		_check(dur < 240.0, "%s / %s seed %d ends before the 240 s limit" % c, "%.1f s" % dur)
	var m := EaglesRoadMap.new()
	var s := HybridSim.new(m, Nav2D.new(m))
	s.start_skirmish(HybridSim.ControlMode.MODE_A_TACTICAL, 147)
	var rsq := s.rom_squads[0]
	rsq.morale = 5.0
	for _t in 15:
		s.step()
	var f := rsq.members[0]
	f.morale = 50.0
	f.foes_near = 0
	s._try_rally_fighter(f)
	_check(rsq.routed and rsq.goal_anchor.distance_to(s.roman_exit) < 1.0 and f.panicking,
		"A routed Roman squad heads for the Roman exit and its men do not rally in place")
	s.dispose()


## One battle with qa_p2_investigate's orders; returns its length in seconds (240 or more: it timed out).
func _run_tactic(sc_id: String, tactic: String, sd: int) -> float:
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
		sim.cmd_attack_area(sim.selected_squads(), sim.rom_squads[sim.rom_squads.size() - 1].centroid())
	else:
		var melee: Array[HybridSim.Squad] = []
		var ranged: Array[HybridSim.Squad] = []
		if sim.hero_squad != null:
			sim.hero_squad.formation = Formation2D.FormationType.LINE
			melee.append(sim.hero_squad)
		for sq in sim.lus_squads:
			sq.formation = Formation2D.FormationType.COLUMN if sq.role == "fundeiro" else Formation2D.FormationType.LINE
			(ranged if sq.role == "fundeiro" else melee).append(sq)
		sim.cmd_move_or_defend(melee, focus + Vector2(-36, 0), 0.0, true)
		if not ranged.is_empty():
			sim.cmd_move_or_defend(ranged, nav.project_passable(focus + Vector2(-104, 24), focus), 0.0, true)
		for rsq in sim.rom_squads:
			rsq.alerted = true; rsq.order = "attack"; rsq.anchor = focus
			rsq.path = nav.find_path(rsq.centroid(), focus); rsq.path_i = 0
	for t in 240 * 60:
		if sim.ended:
			break
		if tactic == "frontal" and t % 180 == 0:
			sim.select_all()
			for rsq in sim.rom_squads:
				if not rsq.routed and rsq.alive_count() > 0:
					sim.cmd_attack_area(sim.selected_squads(), rsq.centroid())
					break
		sim.step()
	var dur := sim.sim_time if sim.ended else 240.0
	sim.dispose()
	return dur


func _sim_determinism_hash(sc_id: String, sd: int, ticks: int) -> String:
	var m := EaglesRoadMap.new()
	var enc: Dictionary = HybridEncounterAdapter.load_imported_scenario(HybridEncounterAdapter.MOUNTAIN_PASS_PATH, m)["encounter"] if sc_id == "mountain-pass" else HybridEncounterAdapter.o_vau_encounter(m)
	var nv := Nav2D.new(m)
	var s := HybridSim.new(m, nv)
	s.start_encounter(enc, HybridSim.ControlMode.MODE_A_TACTICAL, sd)
	s.select_all()
	s.cmd_attack_area(s.selected_squads(), s.rom_squads[s.rom_squads.size() - 1].centroid())
	for _t in ticks:
		if s.ended: break
		s.step()
	var acc := "%d|%d|%d|" % [s.tick_count, int(s.stats["lus_dead"]), int(s.stats["rom_dead"])]
	for f in s.fighters:
		acc += "%d:%.2f,%.2f,%.1f,%.1f,%.1f,%d,%d;" % [f.id, f.pos.x, f.pos.y, f.hp, f.stamina, f.morale, int(f.alive), f.fatigue_tier]
	s.dispose()
	return acc.md5_text()

func _run_visual_captures() -> void:
	var out_dir := "C:/Users/joseb/OneDrive/Desktop/SENTINEL-Hybrid-MultiScenario/captures"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var scene: PackedScene = load("res://scenes/hybrid_combat.tscn")
	var main: HybridMain = scene.instantiate()
	root.add_child(main)
	await _wait_frames(8)

	# 1. Scenario Picker showing Mountain Pass background
	main.load_scenario("mountain-pass")
	main.hud.show_start_picker()
	await _wait_frames(6)
	await _snap(out_dir + "/01_scenario_picker_mountain_pass.png")

	# 2. Mountain Pass Mode A Overview (clean terrain, cliffs, 5 Lusitanian squads & Roman column, ZERO circular discs!)
	main.start_skirmish_mode(HybridSim.ControlMode.MODE_A_TACTICAL, 147, "mountain-pass")
	main.cam.frame(Vector2(620, 320), 1.85)
	main.battle_renderer.step_visuals(0.03)
	main.hud.sync(main.sim)
	await _wait_frames(4)
	await _snap(out_dir + "/02_mountain_pass_overview_mode_a.png")

	# 3. Mountain Pass Mode B Direct Clash (Viriato + 5 dynamic squad cards, natural spacing, zero shadow blobs!)
	main.start_skirmish_mode(HybridSim.ControlMode.MODE_B_HYBRID, 147, "mountain-pass")
	var sim := main.sim
	sim.select_all()
	sim.cmd_attack_area(sim.selected_squads(), sim.rom_squads[3].centroid())
	var target_rom := sim.rom_squads[3].members[0]
	sim.hero.pos = sim.nav.project_passable(target_rom.pos + Vector2(-26, 2), target_rom.pos)
	sim.input_aim_world = target_rom.pos
	sim.hero.combo_step = 2
	for _i in 45: sim.step()
	sim.input_aim_world = target_rom.pos
	sim.queue_hero_attack()
	for _i in 10: sim.step()
	main.cam.frame(sim.hero.pos + Vector2(18, -4), 2.55)
	main.battle_renderer.step_visuals(0.03)
	main.hud.sync(sim)
	await _wait_frames(4)
	await _snap(out_dir + "/03_mountain_pass_direct_clash.png")

	# 4. Mountain Pass Trap Trigger + Discreet Temporary Order Marks
	main.start_skirmish_mode(HybridSim.ControlMode.MODE_B_HYBRID, 147, "mountain-pass")
	sim = main.sim
	for o in sim.objects:
		if o.kind == "rock_trap":
			sim.hero.pos = o.pos + Vector2(-8, 4)
			for j in 4:
				sim.rom_squads[3].members[j].pos = o.impact_pos + Vector2(float(j - 1) * 18.0, float((j % 2) * 10 - 5))
			sim.queue_hero_interact()
			for _t in ceili(0.85 / HybridSim.FIXED_DT): sim.step()
			sim.select_squad_key(1, false)
			sim.cmd_move_or_defend(sim.selected_squads(), o.impact_pos + Vector2(-42, -16), 0.1, true)
			sim.select_squad_key(2, false)
			sim.cmd_attack_area(sim.selected_squads(), o.impact_pos)
			main.cam.frame(o.pos.lerp(o.impact_pos, 0.55), 2.0)
			break
	main.battle_renderer.step_visuals(0.05)
	main.hud.sync(sim)
	await _wait_frames(4)
	await _snap(out_dir + "/04_mountain_pass_trap_and_orders.png")

	# 5. Mountain Pass Storm Rain + Tactical Withdrawal toward Authored Exit
	main._cycle_sky() # Rain
	sim.select_all()
	sim.cmd_retreat(sim.selected_squads())
	for _i in 35: sim.step()
	main.cam.frame(sim.exits[0]["center"] + Vector2(-90, 95), 1.95)
	main.battle_renderer.step_visuals(0.05)
	main.hud.sync(sim)
	await _wait_frames(4)
	await _snap(out_dir + "/05_mountain_pass_rain_withdrawal.png")

	# 6. O Vau Regression Check (Mist mood, zero circular discs/halos, clean natural terrain!)
	main._cycle_sky() # Night
	main._cycle_sky() # Back to Mist
	main.start_skirmish_mode(HybridSim.ControlMode.MODE_A_TACTICAL, 147, "o-vau")
	sim = main.sim
	sim.select_all()
	sim.cmd_attack_area(sim.selected_squads(), sim.rom_squads[0].centroid())
	for _i in 180: sim.step()
	main.cam.frame(sim.rom_squads[0].centroid() + Vector2(12, 0), 2.15)
	main.battle_renderer.step_visuals(0.03)
	main.hud.sync(sim)
	await _wait_frames(4)
	await _snap(out_dir + "/06_ovau_regression_clean.png")

	print("Captured 6 multi-scenario GTX 1060 frames to: " + out_dir)
	main.queue_free()
	await _wait_frames(2)

func _wait_frames(n: int) -> void:
	for _i in n:
		await process_frame

func _snap(path: String) -> void:
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(path)

