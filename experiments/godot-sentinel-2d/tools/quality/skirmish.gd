extends SceneTree
# Fixed-input capture, no repositioning or state overrides.
func _initialize():
	call_deferred("run")

func run():
	var main: HybridMain = load("res://scenes/hybrid_combat.tscn").instantiate()
	root.add_child(main)
	main.start_skirmish_mode(HybridSim.ControlMode.MODE_B_HYBRID,147)
	main.set_process(false)
	var sim := main.sim
	var out := OS.get_cmdline_user_args()[0]
	var focus := Vector2(394,310)
	main.cam.frame(focus, 2.85)
	for sq in sim.lus_squads:
		sim.select_squad_key(sq.key, false)
		sim.cmd_attack_area(sim.selected_squads(), sim.rom_squads[0].centroid())
	for i in 168:
		var h := sim.hero
		if h.alive:
			var target: Vector2 = h.pos
			var distance := INF
			for f in sim.fighters:
				if f.side == "rom" and f.alive and not f.extracted:
					if h.pos.distance_to(f.pos) < distance:
						distance = h.pos.distance_to(f.pos)
						target = f.pos
			sim.input_aim_world = target
			sim.input_move = h.pos.direction_to(target) if distance > 25 else Vector2.ZERO
			if i == 6:
				sim.queue_hero_throw()
			if distance < 39 and i % 6 == 0:
				sim.queue_hero_attack()
		for j in 3:
			sim.step()
		if h.alive:
			focus = focus.lerp(h.pos + Vector2(44,0),.09)
		main.cam.frame(focus,2.85)
		var points := []
		for unit in sim.fighters:
			if unit.alive and not unit.extracted:
				points.append(unit.pos)
		main.map_renderer.update_visuals(.05, points)
		main.battle_renderer.step_visuals(.05)
		main.hud.sync(sim)
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		if img.save_jpg(out + "/%04d.jpg" % i,.95) != OK:
			quit(1)
			return
	print(sim.sim_time, " ", sim.stats)
	quit()
