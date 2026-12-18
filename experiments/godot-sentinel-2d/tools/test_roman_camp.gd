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
	root.size = Vector2i(1280,720)
	var main := HybridMain.new()
	root.add_child(main)
	main.set_process(false)
	await process_frame
	main.hud._btn_sc_camp.pressed.emit()
	var sim := main.sim
	check(main.current_scenario_id == "roman-camp" and sim.last_validation.ok, "Camp can be selected from the hybrid menu")
	check(sim.mission_kind == "camp_assault" and sim.stats.lus_total == 16 and sim.stats.rom_total == 24, "Original camp assault, correct army sizes")
	check(main.map.ground_texture_path.ends_with("roman-camp-ground.jpg") and main.map_renderer._authored_ground != null, "Dedicated terrain loaded")
	var map := main.map
	var nav := main.nav
	for gate in [Vector2(38,30), Vector2(20,18), Vector2(47,5)]:
		var pos: Vector2 = gate * 16 + Vector2(8,8)
		check(map.passable(pos) and not nav.find_path(pos,sim.mission_zone).is_empty(),"Gate connects to courtyard: " + str(gate))
	check(not map.passable(map.tile_to_world(20,10)) and not map.passable(map.tile_to_world(18,10)) and not map.passable(map.tile_to_world(25,12)), "Palisade, ditch and tent physically block movement")
	check(main.map_renderer.depth.get_children().filter(func(node): return node.has_meta("camp_prop")).size() == 128,"Camp sprites are actually instantiated")
	# Place the band via real tactical orders. Test fight stance and both approaches.
	main.start_skirmish_mode(HybridSim.ControlMode.MODE_A_TACTICAL,147,"roman-camp")
	sim = main.sim
	var start := sim.hero.pos
	sim.select_all()
	check(sim.cmd_move_or_defend(sim.selected_squads(), sim.mission_zone, 0.0, true), "Orders accepted for camp courtyard")
	for i in 1200:
		sim.step()
		if sim.ended: break
	check(sim.hero.pos.distance_to(start) > 40.0, "Orders advance hero rather than keeping him outside")
	# Controlled mission invariants independent of tactical balance.
	main.start_skirmish_mode(HybridSim.ControlMode.MODE_B_HYBRID,147,"roman-camp")
	sim = main.sim
	for f in sim.fighters:
		if f.side == "lus": f.pos = sim.mission_zone
		else: f.pos = sim.mission_zone
	sim._update_mission(20.0)
	check(sim.mission_hold_progress == 0.0, "Contested courtyard cannot be captured")
	for f in sim.fighters:
		if f.side == "rom": f.pos = Vector2(800,450)
	sim._update_mission(15.0)
	sim._check_end()
	check(sim.mission_hold_progress >= sim.mission_hold_s and not sim.ended, "Capture alone cannot end the battle with Romans still fighting")
	for f in sim.fighters:
		if f.side == "rom": f.alive = false
	sim._check_end()
	check(sim.ended and sim.stats.verdict == "VICTORY", "Command secured and garrison defeated: victory")
	main.queue_free()
	await process_frame
	# Campaign night and dawn lifecycle + the frozen real request.
	var ctx := SimContext.load_from()
	var state := WorldGen.new_campaign(147,ctx)
	var general: Dictionary = {}
	for p in state.romans:
		if p.kind == "praetor": general = p; break
	check(not general.is_empty(), "Campaign has a general")
	if general.is_empty():
		quit(1)
		return
	general.active = true
	general.pos = state.company.pos.duplicate()
	Rome.set_goal(general,{"kind":"hunt","until_day":5})
	state.hours = 22.0
	Rome._soldiers(state,ctx,general,1.0)
	check(general.goal.kind == "camp", "General camps at night")
	var at := Rome.pos_of(general)
	state.hours = 25.0
	Rome._soldiers(state,ctx,general,1.0)
	check(general.goal.kind == "camp" and Rome.pos_of(general) == at,"Camp is stationary through midnight")
	var saved := SaveGame.deserialize(SaveGame.serialize(state),ctx)
	check(saved.ok and Rome.party(saved.state,general.id).goal.kind == "camp","Camp survives saving and loading")
	state.hours = 29.0
	Rome._soldiers(state,ctx,general,1.0)
	check(general.goal.kind == "hunt","General resumes original order at dawn")
	state.hours = 46.0
	Rome._soldiers(state,ctx,general,1.0)
	check(general.goal.kind == "camp","General can camp again next night")
	state.company.target = null
	Encounters.detect(state,ctx)
	check(state.encounter.pending == null,"Walking past general's camp does not force assault")
	state.company.target = {"party":general.id}
	Encounters.detect(state,ctx)
	var req: Variant = state.encounter.pending
	check(req != null and req.encounter_type == "assalto-acampamento" and req.battlefield.id == "roman_camp", "Intentional contact opens real camp assault")
	if req == null:
		quit(1)
		return
	main = HybridMain.new()
	main.campaign_request = req.duplicate(true)
	main.campaign_rules = ctx.rules
	root.add_child(main)
	main.set_process(false)
	await process_frame
	sim = main.sim
	check(sim.last_validation.ok and sim.campaign and sim.mission_kind == "camp_assault" and sim.stats.rom_total == req.sides[1].at_start and sim.stats.lus_total == req.sides[0].at_start, "Campaign roster and general's army conserved")
	check(main.map_renderer.sky == 2 and main.map_renderer._ambient.color == MapRenderer2D.BATTLE_AMBIENT[2], "Campaign night starts with the actual night illumination")
	# Controlled victory results: no invented troops or cargo, returned exactly once.
	for f in sim.fighters:
		if f.side == "lus": f.pos = sim.mission_zone
		else: f.panicking = true
	sim._update_mission(15.0)
	sim._check_end()
	var result := HybridCampaignAdapter.to_result(sim,req,ctx.rules)
	check(sim.ended and Encounters.validate(state,result).is_empty(),"Canonical camp victory result valid")
	var applied := Encounters.apply(state,ctx,result)
	check(applied.ok and state.encounter.pending == null and general.goal.kind == "return","Broken camp general ordered back to fort")
	check(not Encounters.apply(state,ctx,result).ok,"Camp reward/result cannot be applied twice")
	main.queue_free()
	await process_frame
	print("Roman camp: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
