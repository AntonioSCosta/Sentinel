extends SceneTree
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print(("[PASS] " if ok else "[FAIL] ") + label)

func _initialize():
	call_deferred("_run")

func _run():
	root.size = Vector2i(1280, 720)
	var main := HybridMain.new()
	root.add_child(main)
	main.set_process(false)
	await process_frame
	check(main.sim.mission_kind.is_empty() and not main.hud._lbl_mission.visible, "Legacy encounter has no new mission rule or UI")
	main.hud._btn_sc_raid.pressed.emit()
	var sim := main.sim
	check(main.current_scenario_id == "o-vau-raid" and sim.last_validation.ok and sim.cart != null and sim.mission_kind == "raid_extract", "Supply Raid selected from scenario picker")
	check(main.hud._lbl_mission.visible and "Seize supplies" in main.hud._lbl_mission.text, "Raid HUD gives the actual first objective")
	main.hud.mode_chosen.emit(HybridSim.ControlMode.MODE_B_HYBRID)
	sim = main.sim
	sim.hero.pos = sim.withdrawal_pos
	sim._try_hero_interact()
	check(not sim.hero.extracted, "Viriato cannot extract early before supplies are secured")
	for f in sim.fighters:
		if f.side == "rom": f.alive = false
	sim._check_end()
	check(not sim.ended, "Eliminating all Romans is not sufficient to win the raid")
	sim.hero.pos = sim.cart.pos
	sim._try_hero_interact()
	check(sim.cart.captured and sim.stats.cart_captured, "Viriato can capture unguarded supplies using the regular interaction")
	sim._check_end()
	check(not sim.ended, "Seizing supplies alone is not victory")
	main.hud.sync(sim)
	check("Supplies secured" in main.hud._lbl_mission.text, "HUD advances to withdrawal objective")
	sim.hero.pos = sim.withdrawal_pos
	sim._try_hero_interact()
	check(sim.hero.extracted and sim.stats.lus_extracted == 1 and sim.control_mode == HybridSim.ControlMode.MODE_A_TACTICAL, "Extracting Viriato switches to tactical control for remaining companions")
	sim._check_end()
	check(not sim.ended, "Hero alone cannot complete the raid")
	var party := sim.lus_squads[0]
	sim.cmd_retreat([party])
	for member in party.members:
		member.pos = sim.withdrawal_pos
	sim._ai_tick()
	sim._check_end()
	check(sim.ended and sim.stats.verdict == "VICTORY" and sim.stats.lus_extracted >= 5 and sim.stats.mission_kind == "raid_extract", "Raid wins with secured supplies and Viriato plus four companions")
	main._end_battle()     # R6A.1: the word over the field first; the report when asked for, or by itself
	check("Supplies secured" in main.hud._end_body.text, "Mission outcome appears on the end screen")
	# Explicit failure states and reset.
	sim.start_encounter(main.current_encounter, HybridSim.ControlMode.MODE_A_TACTICAL, 147)
	sim.cart.escaped = true
	sim._check_end()
	check(sim.ended and sim.stats.verdict == "DEFEAT" and "escaped" in sim.mission_outcome, "Cart escape is an explicit raid failure")
	sim.start_encounter(main.current_encounter, HybridSim.ControlMode.MODE_B_HYBRID, 147)
	sim.hero.alive = false
	sim._check_end()
	check(sim.ended and sim.stats.verdict == "DEFEAT" and "Viriato" in sim.mission_outcome, "Losing Viriato fails the raid")
	sim.start_encounter(main.current_encounter, HybridSim.ControlMode.MODE_B_HYBRID, 147)
	sim.sim_time = sim.time_limit_s
	sim._check_end()
	check(sim.ended and sim.stats.verdict == "DEFEAT" and "Time expired" in sim.mission_outcome, "Raid deadline enforced")
	main.hud._btn_sc_hold.pressed.emit()
	sim = main.sim
	check(sim.last_validation.ok and sim.mission_kind == "hold_zone" and sim.cart == null, "Hold the Neck uses imported Mountain Pass terrain")
	check(main.hud._lbl_mission.visible and "Hold 0/40s" in main.hud._lbl_mission.text, "Hold HUD shows the actual timer")
	await process_frame
	check(main.hud._top_bar.get_global_rect().size.x <= root.size.x, "Mission HUD fits the 1280px test viewport")
	var roman_start := sim.rom_squads[3].centroid()
	sim.set_control_mode(HybridSim.ControlMode.MODE_A_TACTICAL)
	sim.select_all()
	sim.cmd_move_or_defend(sim.selected_squads(), sim.mission_zone, 0.0, true)
	var contested := false
	for _tick in 800:
		sim.step()
		if sim.mission_rom_in_zone > 0:
			contested = true
			break
	check(sim.rom_squads[3].centroid().distance_to(roman_start) > 60.0 and contested, "Roman assault advances and actually contests the hold zone")
	# Isolated objective rules: five living steady allies; contested time freezes.
	sim.start_encounter(main.current_encounter, HybridSim.ControlMode.MODE_A_TACTICAL, 147)
	for f in sim.fighters: f.pos = Vector2(90, 90)
	var five := sim.lus_squads[1].members
	for i in 5: five[i].pos = sim.mission_zone + Vector2(i * 5, 0)
	sim._update_mission(10.0)
	check(is_equal_approx(sim.mission_hold_progress, 10.0) and sim.mission_lus_in_zone == 5, "Five uncontested warriors earn hold time")
	var foe := sim.rom_squads[0].members[0]
	foe.pos = sim.mission_zone
	sim._update_mission(10.0)
	check(is_equal_approx(sim.mission_hold_progress, 10.0) and sim.mission_rom_in_zone == 1, "Roman inside zone pauses progress")
	foe.panicking = true
	five[4].panicking = true
	sim._update_mission(5.0)
	check(is_equal_approx(sim.mission_hold_progress, 10.0) and sim.mission_lus_in_zone == 4 and sim.mission_rom_in_zone == 0, "Routed warriors cannot count toward control")
	five[4].panicking = false
	for f in sim.fighters:
		if f.side == "rom": f.alive = false
	sim._check_end()
	check(not sim.ended, "Roman defeat alone cannot bypass the hold duration")
	sim._update_mission(30.0)
	sim._check_end()
	check(sim.ended and sim.stats.verdict == "VICTORY" and is_equal_approx(sim.stats.hold_seconds, 40.0), "Forty cumulative clear seconds completes hold")
	sim.start_encounter(main.current_encounter, HybridSim.ControlMode.MODE_B_HYBRID, 147)
	check(sim.mission_hold_progress == 0.0 and sim.mission_outcome.is_empty(), "Replay resets hold progress")
	sim.sim_time = sim.time_limit_s
	sim._check_end()
	check(sim.ended and sim.stats.verdict == "DEFEAT", "Uncompleted hold loses on deadline")
	main.load_scenario("mountain-pass")
	check(main.sim.mission_kind.is_empty() and not main.hud._lbl_mission.visible, "Legacy Mountain Pass remains independent")
	main.hud.set_campaign(13, 20, "O Vau")
	check(not main.hud._scenarios_container.visible, "Campaign does not expose experimental free-play variants")
	main.queue_free()
	await process_frame
	print("=== Missions: %d checks, %d failed ===" % [checks, failures])
	quit(1 if failures else 0)
