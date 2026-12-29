extends SceneTree
## Deterministic regressions for the V0.5B.2 balance and player abilities.
var failed := 0
var passed := 0

func check(ok: bool, label: String) -> void:
	print(("[PASS] " if ok else "[FAIL] ") + label)
	if ok:
		passed += 1
	else:
		failed += 1

func flat_map(map: EaglesRoadMap) -> void:
	map.cost.fill(1.0)
	map.kind.fill(EaglesRoadMap.TileKind.GRASS)
	map.cover.fill(0.0)
	map.elev.fill(0)
	map.reach.fill(1)

func _initialize() -> void:
	var map := EaglesRoadMap.new()
	var nav := Nav2D.new(map)
	var sim := HybridSim.new(map, nav)
	check(sim.start_skirmish(HybridSim.ControlMode.MODE_B_HYBRID, 147).get("ok", false), "O Vau encounter starts")
	flat_map(map)
	sim.hero.on_high_ground = false
	sim.hero.ambush_ready = false
	sim.hero.throw_dir = Vector2.RIGHT
	var ammo := sim.hero.ammo
	sim._release_hero_throw()
	check(sim.hero.ammo == ammo - 1 and is_equal_approx(sim.projectiles.back().dmg, 24.0), "Direct javelin base damage reduced to 24 (formerly 34)")
	var normal: HybridSim.Projectile = sim.projectiles.back()
	check(is_equal_approx(normal.vel.length(), 350.0) and normal.vel.length() * normal.max_t < 220.0, "Level-ground javelin travels slower and has a shorter flight range")
	check(sim.hero.cooldown_t >= 1.30, "Javelin recovery prevents rapid fire")
	sim.hero.on_high_ground = true
	sim._release_hero_throw()
	var high: HybridSim.Projectile = sim.projectiles.back()
	check(is_equal_approx(high.dmg, 29.0) and high.vel.length() * high.max_t > normal.vel.length() * normal.max_t and high.vel.length() * high.max_t < 280.0, "High ground remains advantageous without excessive reach")
	sim.hero.on_high_ground = false
	sim.hero.stamina = 20.0
	sim._update_fatigue_tier(sim.hero)
	sim._release_hero_throw()
	check(is_equal_approx(sim.projectiles.back().dmg, 19.2), "Exhaustion weakens a javelin like melee attacks")

	# Two overlapping target circles in reverse encounter order; only the first
	# physically intercepted soldier must take damage, with non-critical feedback.
	sim.start_skirmish(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	flat_map(map)
	for f in sim.fighters:
		f.pos = Vector2(850, 550)
	var farther := sim.rom_squads[0].members[0]
	var nearer := sim.rom_squads[0].members[1]
	farther.pos = Vector2(332, 320)
	nearer.pos = Vector2(320, 320)
	nearer.heading = PI
	nearer.shield_dropped = true
	var farther_hp := farther.hp
	var nearer_hp := nearer.hp
	sim.hero.pos = Vector2(292, 320)
	sim.hero.on_high_ground = false
	sim.hero.ambush_ready = false
	sim.hero.throw_dir = Vector2.RIGHT
	var effect_kinds: Array[String] = []
	var collect_fx := func(ev: Dictionary): effect_kinds.append(str(ev.get("kind", "")))
	sim.fx_requested.connect(collect_fx)
	sim._release_hero_throw()
	effect_kinds.clear()
	sim._step_projectiles(0.05)
	check(nearer.hp < nearer_hp and farther.hp == farther_hp and sim.projectiles.is_empty(), "Javelin strikes the first intercepted enemy, independent of array order")
	check("thrust" in effect_kinds and not "flank_crit" in effect_kinds, "Normal frontal javelin hit is not presented as a critical")
	check(is_equal_approx(nearer.stagger_t, 0.18) and is_equal_approx(nearer.knock_off.length(), 5.0), "Viriato missile causes restrained stagger and recoil")
	sim.fx_requested.disconnect(collect_fx)
	check(sim._projectile_blocked(Vector2(-1, 200)) and sim._projectile_blocked(Vector2(EaglesRoadMap.W_PX, 200)), "Projectiles stop at actual arena bounds")
	var cliff := map.world_to_tile(Vector2(400, 320))
	map.kind[map.idx(cliff.x, cliff.y)] = EaglesRoadMap.TileKind.CLIFF_FACE
	check(sim._projectile_blocked(Vector2(400, 320)), "Cliffs still intercept missiles")

	# Switching input modes clears buffered direct actions; a dodge cancels windup.
	sim.hero.cooldown_t = 0.0
	sim.queue_hero_throw()
	sim.set_control_mode(HybridSim.ControlMode.MODE_A_TACTICAL)
	sim.set_control_mode(HybridSim.ControlMode.MODE_B_HYBRID)
	sim._step_hero_direct(HybridSim.FIXED_DT)
	check(sim.hero.throw_windup_t <= 0.0 and sim.projectiles.is_empty(), "Mode switches do not execute stale buffered javelins")
	sim.hero.windup_t = 0.01
	sim.hero.windup_dir = Vector2.RIGHT
	var before_dodge_hp := nearer.hp
	sim.queue_hero_dodge()
	sim._step_hero_direct(HybridSim.FIXED_DT)
	check(sim.hero.dodge_t > 0.0 and sim.hero.windup_t <= 0.0 and nearer.hp == before_dodge_hp, "Dodge cancels an active melee windup")
	var invalid_sounds: Array[String] = []
	var collect_sfx := func(kind: String, _pos: Vector2): invalid_sounds.append(kind)
	sim.sfx_requested.connect(collect_sfx)
	sim.hero.ammo = 0
	sim.queue_hero_throw()
	check("invalid" in invalid_sounds and sim._buf_throw_t <= 0.0, "Empty quiver gives feedback instead of a queued attack")
	sim.sfx_requested.disconnect(collect_sfx)

	sim.start_skirmish(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	sim.hero.pos = Vector2(250, 300)
	sim.hero.stamina = 100.0
	sim.tick_count = 1
	var ally := sim.lus_squads[0].members[0]
	var safe_fleeing := sim.lus_squads[0].members[1]
	var pressured := sim.lus_squads[0].members[2]
	var distant := sim.lus_squads[1].members[0]
	for f in sim.fighters:
		if f.side == "rom":
			f.pos = Vector2(900, 550)
		elif not f.is_hero:
			f.pos = Vector2(550, 80)
			f.stamina = 35.0
			f.morale = 30.0
	ally.pos = sim.hero.pos + Vector2(35, 0)
	ally.hp = 60.0
	safe_fleeing.pos = sim.hero.pos + Vector2(-40, 0)
	safe_fleeing.panicking = true
	safe_fleeing.morale = 25.0
	pressured.pos = sim.hero.pos + Vector2(125, 0)
	pressured.panicking = true
	pressured.morale = 25.0
	var foe := sim.rom_squads[0].members[0]
	foe.pos = pressured.pos + Vector2(20, 0)
	var other_morale := distant.morale
	var hero_stamina := sim.hero.stamina
	var affected_before := ally.stamina
	check(sim.try_war_horn(), "War horn activates with nearby allies")
	check(ally.morale > 30.0 and ally.stamina > affected_before and is_equal_approx(ally.hp, 60.0), "Horn inspires morale and stamina, never heals")
	check(is_equal_approx(distant.morale, other_morale) and sim.hero.stamina < hero_stamina, "Distant ally unaffected; Viriato pays stamina")
	check(not safe_fleeing.panicking and safe_fleeing.has_rallied and pressured.panicking, "Safe ally rallies; ally under enemy pressure does not")
	check(sim.war_horn_cd == HybridSim.WAR_HORN_COOLDOWN and not sim.try_war_horn() and sim.stats.war_horns == 1, "Cooldown prevents repeated horn use")
	var prior := sim.war_horn_cd
	sim.step()
	check(sim.war_horn_cd < prior, "Horn cooldown advances with simulation time")
	sim.start_skirmish(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	check(sim.war_horn_cd == 0.0 and not sim.try_war_horn(), "Replay resets horn and preparation cannot consume it")

	# Flat fixture with a reachable raised ledge and an open fire path.
	flat_map(map)
	sim.hero.pos = Vector2(300, 320)
	for tx in range(20, 24):
		for ty in range(17, 24):
			map.elev[map.idx(tx, ty)] = 2
	var impact := Vector2(420, 320)
	check(not sim.prepare_rockfall(impact), "Retired rockfall cannot be prepared")
	check(sim.prepare_guerrilla("stakes", impact), "Stakes can be placed on reachable clear ground")
	var initial := sim.prepared_trap()
	check(initial != null and sim.stake_speed_factor(impact) == HybridSim.STAKE_SPEED_FACTOR and sim.stake_speed_factor(impact + Vector2(100, 100)) == 1.0, "Passive stakes slow only within the marked footprint")
	sim.hero.pos = impact
	check(sim.nearest_interactable_for_hero().is_empty(), "Stakes cannot be triggered with E")
	sim._activate_world_object(initial, sim.hero)
	check(not initial.used, "Stakes remain passive")
	sim.input_move = Vector2.RIGHT
	sim.hero.vel = Vector2.ZERO
	sim._step_hero_direct(HybridSim.FIXED_DT)
	var slowed_distance := sim.hero.pos.distance_to(impact)
	sim.hero.pos = impact + Vector2(0, 100)
	var clear_start := sim.hero.pos
	sim.hero.vel = Vector2.ZERO
	sim._step_hero_direct(HybridSim.FIXED_DT)
	check(slowed_distance < sim.hero.pos.distance_to(clear_start) * 0.75, "Viriato actually moves slower across stakes")
	sim.input_move = Vector2.ZERO
	sim.hero.vel = Vector2.ZERO
	sim.hero.pos = Vector2(300, 320)
	check(not sim.prepare_guerrilla("fire_roll", Vector2(-50, -50)) and sim.prepared_trap() == initial, "Invalid placement preserves the previous preparation")
	# R5E: the company may bring one of each, so the ball no longer replaces the palisade: it is taken back, and the way is free again.
	check(sim.remove_preparation() and sim.prepare_guerrilla("fire_roll", impact) and sim.prepared_trap().kind == "fire_roll", "Fire roll is a valid alternative")
	var prep_count := 0
	for o in sim.objects:
		if bool(o.effect.get("prepared", false)):
			prep_count += 1
	check(prep_count == 1 and sim.stake_speed_factor(impact) == 1.0, "Taking the stakes back removes them and the slowdown")
	var roll := sim.prepared_trap()
	var target_ally := sim.lus_squads[0].members[0]
	var target_enemy := sim.rom_squads[0].members[0]
	var untouched := sim.rom_squads[1].members[0]
	for f in sim.fighters:
		f.pos = Vector2(900, 500)
	target_ally.pos = roll.impact_pos
	target_enemy.pos = roll.impact_pos + Vector2(0, 10)
	untouched.pos = roll.impact_pos + Vector2(100, 100)
	var ally_hp := target_ally.hp
	var enemy_hp := target_enemy.hp
	var distant_hp := untouched.hp
	sim._activate_world_object(roll, sim.hero)
	check(roll.used and roll.active_t > HybridSim.FIRE_ROLL_TRAVEL_S and target_enemy.hp == enemy_hp, "Fire activation starts movement rather than teleporting damage")
	roll.active_t = HybridSim.FIRE_ROLL_BURN_S + HybridSim.FIRE_ROLL_TRAVEL_S * 0.5
	check(sim.fire_roll_pos(roll).is_equal_approx(roll.pos.lerp(roll.impact_pos, 0.5)), "Fire hazard has deterministic travel position")
	sim._step_fire_roll(roll, roll.active_t + 0.05)
	roll.active_t = HybridSim.FIRE_ROLL_BURN_S
	sim._step_fire_roll(roll, roll.active_t + 0.05)
	check(target_ally.hp < ally_hp and target_enemy.hp < enemy_hp and untouched.hp == distant_hp, "Rolling hazard affects allies and enemies locally")
	var hp_after := target_enemy.hp
	sim._step_fire_roll(roll, roll.active_t + 0.05)
	sim._activate_world_object(roll, sim.hero)
	check(target_enemy.hp == hp_after and roll.active_t == HybridSim.FIRE_ROLL_BURN_S, "Each fighter is hit once; trap cannot activate twice")
	sim.tick_count = 1
	check(not sim.prepare_guerrilla("stakes", impact), "No placements after battle begins")
	sim.dispose()

	# Check that both preparation choices actually fit the authored maps near a road,
	# not only the flat deterministic fixture.
	for scenario in ["o-vau", "mountain-pass"]:
		var terrain := EaglesRoadMap.new()
		var encounter: Dictionary = HybridEncounterAdapter.o_vau_encounter(terrain) if scenario == "o-vau" else HybridEncounterAdapter.load_imported_scenario(HybridEncounterAdapter.MOUNTAIN_PASS_PATH, terrain)["encounter"]
		var battle := HybridSim.new(terrain, Nav2D.new(terrain))
		battle.start_encounter(encounter, HybridSim.ControlMode.MODE_B_HYBRID, 147)
		var points: Array[Vector2] = []
		for road in terrain.road_waypoints:
			for x in [-32, 0, 32]:
				for y in [-32, 0, 32]:
					points.append(road + Vector2(x, y))
		points.sort_custom(func(a, b): return a.distance_squared_to(battle.hero.pos) < b.distance_squared_to(battle.hero.pos))
		for kind in ["stakes", "fire_roll"]:
			var legal := false
			for point in points:
				if battle.prepare_guerrilla(kind, point):
					legal = true
					break
			check(legal, "%s has accessible %s preparation near road" % [scenario, kind])
		battle.dispose()
	print("=== Guerrilla actions: %d passed, %d failed ===" % [passed, failed])
	quit(1 if failed else 0)
