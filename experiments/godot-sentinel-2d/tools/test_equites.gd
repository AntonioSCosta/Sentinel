extends SceneTree
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print(("[PASS] " if ok else "[FAIL] ") + label)

func flat(m: EaglesRoadMap) -> void:
	m.kind.fill(EaglesRoadMap.TileKind.GRASS)
	m.cost.fill(1.0)
	m.elev.fill(0)
	m.cover.fill(0.0)
	m.reach.fill(1)

func _initialize():
	call_deferred("_run")

func _run():
	root.size = Vector2i(1600, 900)
	var main := HybridMain.new()
	root.add_child(main)
	main.set_process(false)
	await process_frame
	check(int(main.sim.stats.rom_total) == 20 and not main.sim.fighters.any(func(f): return f.role == "equites"), "Original O Vau unchanged")
	main.hud._btn_sc_equites.pressed.emit()
	check(main.current_scenario_id == "o-vau-equites" and main.sim.last_validation.ok, "New scenario selectable and valid")
	var sim := main.sim
	var m := main.map
	var riders := sim.fighters.filter(func(f): return f.role == "equites")
	check(riders.size() == 4 and sim.rom_squads.size() == 6 and sim.stats.rom_total == 24, "Four Equites in two added flank groups")
	var first: HybridSim.Fighter = riders[0]
	var second_squad: HybridSim.Squad = riders[2].group
	var node: Dictionary = main.battle_renderer._nodes[first.id]
	var sp: Sprite2D = node.sp
	check(sp.texture != null and sp.texture.get_width() == 72 * 12 and sp.hframes == 12 and sp.vframes == 1, "Mounted 12-frame original atlas loads")
	first.vel = Vector2(-85, 0)
	first.anim_t = 3.0
	main.battle_renderer.step_visuals(0.016)
	check(sp.frame == 3 and sp.flip_h, "Mounted walk frame derives from distance and faces actual travel")
	var starts := riders.map(func(f): return f.pos)
	for _tick in 700:
		sim.step()
	check(riders.any(func(f): return f.pos.distance_to(starts[riders.find(f)]) > 60.0), "Mounted flank groups actually move in the authored arena")
	check(riders.all(func(f): return m.passable(f.pos)), "Mounted movement respects terrain collision")
	# R5C: over four seeds and not one: with our men meeting them on the way, a single battle may pass without a charge.
	var started := 0
	var resolved := 0
	for seed in [148, 149, 150, 151]:
		sim.start_encounter(HybridEncounterAdapter.o_vau_equites_encounter(m), HybridSim.ControlMode.MODE_B_HYBRID, seed)
		for _tick in 900: sim.step()
		started += mini(1, sim.stats.cavalry_charge_started)
		resolved += mini(1, sim.stats.cavalry_charge_disrupted + sim.stats.cavalry_charges + sim.stats.cavalry_repulsed)
	check(started == 4, "Authored arena cavalry telegraphs charges (%d battles of 4)" % started)
	check(resolved == 4, "A live charge is resolved or disrupted (%d battles of 4)" % resolved)
	sim.start_encounter(HybridEncounterAdapter.o_vau_equites_encounter(m), HybridSim.ControlMode.MODE_A_TACTICAL, 147)
	flat(m)
	riders = sim.fighters.filter(func(f): return f.role == "equites")
	first = riders[0]
	second_squad = riders[2].group
	var spear := sim.lus_squads[1].members[0]
	var blade := sim.lus_squads[0].members[0]
	for f in sim.fighters: f.pos = Vector2(890, 530)
	sim.hero.pos = Vector2(450, 320)
	sim.hero.concealed = false
	for i in 2:
		first.group.members[i].pos = Vector2(650, 310 + 20 * i)
		second_squad.members[i].pos = Vector2(650, 310 + 20 * i)
	sim._roman_cavalry_orders(first.group)
	sim._roman_cavalry_orders(second_squad)
	check(first.group.cavalry_flanking and second_squad.cavalry_flanking and not first.group.path.is_empty() and not second_squad.path.is_empty(), "Equites plan navigable flank approaches")
	check(first.group.goal_anchor.y != second_squad.goal_anchor.y, "North and south flanks take different approaches")
	check(sim._fighter_speed(first) > sim._fighter_speed(sim.rom_squads[1].members[0]), "Mounts are faster than infantry")
	# Open-ground integration: build momentum through actual movement, start a
	# readable windup, and hit a non-braced enemy instead of teleporting.
	first.pos = Vector2(300, 320)
	blade.pos = Vector2(440, 320)
	blade.heading = 0.0
	blade.shield_dropped = true
	first.target = blade
	first.goal = blade.pos - Vector2(32, 0)
	first.has_goal = true
	first.running = true
	first.charge_run = 0.0
	var hp := blade.hp
	for _tick in 160:
		sim._step_fighters(HybridSim.FIXED_DT)
		if sim.stats.cavalry_charges > 0: break
	check(sim.stats.cavalry_charge_started > 0 and sim.stats.cavalry_charges > 0 and blade.hp < hp, "Actual charge on open ground deals a single mounted impact")
	# A stationary spear pointing at the horse counters a frontal charge.
	first.pos = Vector2(350, 320)
	first.charge_cd = 0.0
	first.charge_run = HybridSim.CAVALRY_CHARGE_RUN
	first.cooldown_t = 0.0
	first.stagger_t = 0.0
	first.windup_t = 0.0
	first.guard_pause_t = 0.0
	first.stamina = 100.0
	first.fatigue_tier = 0
	spear.pos = Vector2(386, 320)
	spear.heading = PI
	spear.vel = Vector2.ZERO
	spear.group.formation = Formation2D.FormationType.LINE
	spear.group.order = "defend"
	first.target = spear
	var before_mount := first.hp
	var before_spear := spear.hp
	sim._try_start_ai_attack(first)
	check(first.charge_windup and first.charge_cd > 0, "Charge has explicit windup and cooldown")
	sim._resolve_ai_strike(first)
	check(sim.stats.cavalry_repulsed == 1 and first.hp < before_mount and spear.hp == before_spear and first.stagger_t >= 0.65, "Braced frontal spear line repels charge")
	var spot := Vector2(700, 320)
	first.pos = spot
	first.charge_cd = 0.0
	first.charge_run = HybridSim.CAVALRY_CHARGE_RUN
	check(sim.cavalry_can_charge(first), "Fresh momentum on clear ground allows charge")
	var tile := m.world_to_tile(spot)
	m.elev[m.idx(tile.x, tile.y)] = 2
	check(sim.cavalry_terrain_factor(spot) < 0.6 and not sim.cavalry_can_charge(first), "High ground slows horses and denies charge")
	m.elev[m.idx(tile.x, tile.y)] = 0
	check(not sim.prepare_guerrilla("stakes", spot), "A palisade is not driven through a horse (R5C)")
	check(sim.prepare_guerrilla("stakes", spot + Vector2(18, 0)) and not sim.cavalry_can_charge(first), "Stakes cancel mounted charge eligibility")
	check(sim.stake_speed_factor(spot) < 1.0, "Stake row retains its ordinary infantry slowdown")
	first.charge_windup = true
	first.windup_t = 0.0
	var disrupted := int(sim.stats.cavalry_charge_disrupted)
	sim._step_fighters(HybridSim.FIXED_DT)
	check(not first.charge_windup and sim.stats.cavalry_charge_disrupted == disrupted + 1, "Interrupted mounted windup clears the charge telegraph")
	main.queue_free()
	await process_frame
	print("=== Equites: %d checks, %d failed ===" % [checks, failures])
	quit(1 if failures else 0)
