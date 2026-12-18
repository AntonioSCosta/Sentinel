extends SceneTree
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print(("[PASS] " if ok else "[FAIL] ") + label)

func _initialize():
	call_deferred("_run")

func gate_case(seed: int, west: bool) -> void:
	var map := EaglesRoadMap.new()
	var loaded := HybridEncounterAdapter.load_imported_scenario(HybridEncounterAdapter.ROMAN_CAMP_PATH, map)
	var sim := HybridSim.new(map, Nav2D.new(map))
	sim.start_encounter(loaded.encounter, HybridSim.ControlMode.MODE_A_TACTICAL, seed)
	var n := 0
	for f in sim.fighters:
		if f.side == "rom": f.alive = false
		else:
			f.pos = Vector2(560 + (n % 6)*20, 554 + (n / 6)*21) if not west else Vector2(231 - (n / 6)*21, 233 + (n % 6)*20)
			# West setup is in open ground; project any randomly placed boulders.
			if not map.passable(f.pos): f.pos = sim.nav.project_passable(f.pos, Vector2(264, 288) if west else Vector2(616, 570))
			f.vel = Vector2.ZERO
			n += 1
	for sq in sim.lus_squads + [sim.hero_squad]:
		sq.anchor = sq.centroid()
		sq.goal_anchor = sq.anchor
	sim.select_all()
	var goal := Vector2(472,288) if west else Vector2(616,368)
	var heading := 0.0 if west else -PI/2
	check(sim.cmd_move_or_defend(sim.selected_squads(), goal, heading, true),"Gate order accepted (%s, seed %d)" % ["west" if west else "south",seed])
	var slots: Array[Vector2] = []
	var distinct := true
	for f in sim.fighters:
		if f.side != "lus": continue
		if f.camp_goal == Vector2.INF or slots.any(func(p): return p.distance_to(f.camp_goal) < 20.9):
			distinct = false
		slots.append(f.camp_goal)
	check(distinct, "Individual destinations do not overlap")
	var valid := true
	var crossed := 0
	var first_complete := -1.0
	for tick in 720:
		sim.step()
		crossed = 0
		for f in sim.fighters:
			if f.side != "lus": continue
			valid = valid and map.passable(f.pos)
			if (f.pos.x > 367 if west else f.pos.y < 455): crossed += 1
		if crossed == n and first_complete < 0: first_complete = sim.sim_time
	check(valid, "No fighter penetrates a blocked tile")
	check(crossed == n and first_complete > 0, "All %d pass gate; first complete %.2fs" % [n, first_complete])
	var before := sim.lus_squads[0].members[0].camp_goal
	sim.cycle_formation(sim.selected_squads())
	check(sim.lus_squads[0].members[0].camp_goal != before and sim.lus_squads[0].camp_march, "Formation order recomputes reserved movement slots")
	sim.dispose()

func _run():
	gate_case(147, false)
	gate_case(42, true)
	root.size = Vector2i(1280,720)
	var main := HybridMain.new()
	root.add_child(main)
	main.set_process(false)
	await process_frame
	main.load_scenario("roman-camp")
	main.start_skirmish_mode(HybridSim.ControlMode.MODE_A_TACTICAL, 147, "roman-camp")
	var sim := main.sim
	var renderer := main.battle_renderer
	var map_renderer := main.map_renderer
	renderer.step_visuals(0.016)
	check(map_renderer.depth.y_sort_enabled and renderer._nodes[sim.hero.id].root.get_parent() == map_renderer.depth, "Soldiers and scenery share one YSort")
	var hero := sim.hero
	var first := sim.lus_squads[0].members[0]
	var second := sim.lus_squads[0].members[1]
	var defender := sim.rom_squads[0].members[0]
	var old_positions := [first.pos,second.pos,defender.pos]
	defender.pos = sim.mission_zone
	first.pos = defender.pos + Vector2(-58, -8)
	second.pos = defender.pos + Vector2(-58, 8)
	first.target = defender
	second.target = defender
	var ap := sim._camp_combat_slot(first, defender, 23.0)
	var bp := sim._camp_combat_slot(second, defender, 23.0)
	check(ap.distance_to(bp) > 10.0 and sim._camp_combat_slot(first, defender, 23.0) == ap, "Melee approach slots are distinct and stable")
	first.pos = Vector2(319,168)
	defender.pos = Vector2(337,168)
	first.windup_t = 0.0
	sim._try_start_ai_attack(first)
	check(first.windup_t == 0.0, "Camp wall blocks melee through the palisade")
	first.target = null
	second.target = null
	first.pos = old_positions[0]
	second.pos = old_positions[1]
	defender.pos = old_positions[2]
	hero.lunge_off = Vector2(4,8)
	renderer.step_visuals(0.016)
	check(renderer._nodes[hero.id].root.position == hero.pos.round(), "Lunge does not alter depth sort anchor")
	check(map_renderer._ambient is CanvasModulate and map_renderer._battle_lights.size() == 8, "Shared ambient plus hearth and standard lights")
	var previous := map_renderer._ambient.color
	map_renderer.set_sky(2)
	check(map_renderer._ambient.color != previous and map_renderer._battle_lights[0].node.energy > 0.1, "Night light and ambient intensity respond to sky")
	var material: ShaderMaterial = renderer._nodes[hero.id].sp.material
	var another: ShaderMaterial = renderer._nodes[sim.fighters[1].id].sp.material
	check(material != another and material.shader == another.shader, "Shared shader and independent per-soldier uniform")
	sim._damage_fighter(hero, 3.0, null, Vector2.RIGHT)
	check(is_equal_approx(float(material.get_shader_parameter("flash_modifier")), 1.0) and is_zero_approx(float(another.get_shader_parameter("flash_modifier"))), "Damage immediately flashes only its recipient")
	await create_timer(0.16).timeout
	check(is_zero_approx(float(material.get_shader_parameter("flash_modifier"))), "Tween decays hit flash in 0.10s")
	var pool := renderer._particles
	check(pool.get_child_count() == 46 and pool.pools.size() == 3, "Three bounded GPU effect pools exist")
	pool.burst("dust",hero.pos,Vector2.LEFT)
	pool.burst("spark",hero.pos,Vector2.LEFT)
	check(pool.cursor.dust == 1 and pool.cursor.spark == 1 and pool.cursor.impact == 1, "Damage, dust and block bursts use reusable emitters")
	check(renderer._capture_border.visible and renderer._capture_border.points.size() == 65 and renderer._capture_border.texture_mode == Line2D.LINE_TEXTURE_TILE, "Capture perimeter is a textured Line2D")
	sim.select_all()
	var preview := sim.preview_formation(sim.selected_squads(), Vector2(616,368), -PI/2)
	renderer.set_preview(preview)
	check(renderer._preview_lines.size() == preview.size() and renderer._preview_lines.any(func(line): return line.visible and line.points.size() >= 2), "Order drag shows planned grid routes")
	renderer.set_preview([])
	check(renderer._preview_lines.all(func(line):return not line.visible), "Routes disappear after releasing order")
	check(main.hud._btn_sc_camp.get_theme_stylebox("normal") is StyleBoxTexture and main.hud._top_bar.get_theme_stylebox("panel") is StyleBoxTexture, "Shared texture theme applies to both controls and panels")
	main.hud._style_btn(main.hud._btn_sc_camp, true)
	check(main.hud._btn_sc_camp.theme_type_variation == &"SelectedButton", "Active controls use real theme variation")
	main.cam.shake(0.5, 0.15)
	main.cam.step(0.03,Vector2.ZERO,false)
	check(main.cam.offset.length() > 0.0 and main.cam.offset.length() < 5.0, "Short bounded impact camera shake")
	var p := Vector2(550,340)
	check(main.cam.screen_to_world(main.cam.world_to_screen(p)).distance_to(p) < 0.01, "Pointer mapping remains correct during shake")
	main.cam.step(0.2,Vector2.ZERO,false)
	check(main.cam.offset == Vector2.ZERO, "Camera shake fully resets")
	main.queue_free()
	await process_frame
	print("Combat polish: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
