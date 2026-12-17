extends SceneTree
## Render a real, command-driven playthrough. Run with --fixed-fps 15 -- --seed=23 --frames=/absolute/directory
## For wall-clock measurements omit --fixed-fps and use --measure instead of --frames.
var game: GameRoot
var directory := ""
var movie: FileAccess
var measuring := false


func _initialize():
	_run.call_deferred()


func _frames(count: int, label: String):
	var samples := []
	var start := Time.get_ticks_usec()
	for i in count:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		samples.append((now-start)/1000.0)
		start = now
		if movie:
			var picture := root.get_texture().get_image()
			movie.store_buffer(picture.save_jpg_to_buffer(0.91))
			if i == count - 1:
				picture.save_png(directory.path_join(label + ".png"))
	if measuring:
		var fps: float = 1000.0 * count / samples.reduce(func(a,b): return a+b)
		samples.sort()
		print("%s %d frames %.2f fps median %.2f ms p95 %.2f ms" % [label, count, fps, samples[count/2], samples[ceili(count*0.95)-1]])


func _run():
	game = load("res://scenes/micro.tscn").instantiate()
	root.add_child(game)
	game.save_path = "user://replay.save"
	game.autosave_path = "user://replay_auto.save"
	var args := game._args()
	measuring = args.has("measure")
	root.size = Vector2i(1280, 720) if measuring else Vector2i(1600, 900)
	directory = args.get("frames", "")
	if not measuring and directory.is_empty():
		quit(2)
		return
	await _frames(12, "warmup")
	if not measuring:
		movie = FileAccess.open(directory.path_join("play.mjpeg"), FileAccess.WRITE)
		if not movie:
			quit(2)
			return
	print("viewport ", root.get_texture().get_size(), " seed ", game.state.seed)
	await _frames(60 if measuring else 15, "opening")
	for action in ["recruit", "trade"]:
		game._on_command("act", ["vau", action])
		await _frames(9, action)
	game._on_command("act", ["vau", "leave"])
	game._zoom_at(GameRoot.VIEW.get_center(), 0.5)
	await _frames(23, "valley")
	game._zoom_at(GameRoot.VIEW.get_center(), 1.95)
	await _frames(15, "zoom")
	game.hud.speed = 3
	game._on_map_clicked(Vector2(4.5, 6.5), MOUSE_BUTTON_LEFT)
	if measuring:
		game.hud.speed = 1
		await _frames(90, "travel")
		game.hud.speed = 3
	else:
		await _frames(24, "travel")
	while not game.state.company.path.is_empty() and game.state.encounter.pending == null and game.state.ticks < 24:
		await process_frame
	game._on_command("ambush", [])
	while game.state.encounter.pending == null and game.state.ticks < 24:
		await _frames(4, "ambush")
	if game.state.encounter.pending == null:
		quit(3)
		return
	await _frames(28, "encounter")
	game._on_command("fight_hybrid", [])
	var b := game.battle as HybridMain
	await _frames(20, "picker")
	b._start_battle(HybridSim.ControlMode.MODE_A_TACTICAL)
	b.set_process(false)
	var sim := b.sim
	sim.select_all()
	var tick := 0
	var frame := 0
	if measuring:
		b.set_process(true)
		sim.cmd_attack_area(sim.selected_squads(), sim.rom_squads[0].centroid())
		await _frames(12, "battle_warmup")
		await _frames(90, "battle")
		print("battle simulation time ", sim.sim_time)
		quit()
		return
	while not sim.ended and frame < 360:
		for i in 6:
			if sim.ended:
				break
			if tick % 240 == 0:
				for squad in sim.rom_squads:
					if not squad.routed and squad.alive_count() > 0:
						sim.cmd_attack_area(sim.selected_squads(), squad.centroid())
						break
			sim.step()
			tick += 1
		if frame == 0:
			b.cam.frame(Vector2(485, 300), 2.45)
		# The sim has already advanced six fixed ticks. Refresh the actual visual nodes once.
		b.cam.step(0.05, Vector2.ZERO, false)
		var positions := []
		for unit in sim.fighters:
			if unit.alive and not unit.extracted:
				positions.append(unit.pos)
		b.map_renderer.update_visuals(0.05, positions)
		b.battle_renderer.step_visuals(0.05)
		b.hud.sync(sim)
		await RenderingServer.frame_post_draw
		if movie:
			var picture := root.get_texture().get_image()
			movie.store_buffer(picture.save_jpg_to_buffer(0.91))
			if frame in [0, 40, 80, 110, 135]:
				picture.save_png(directory.path_join("battle%d.png" % frame))
		frame += 1
	print("battle frames ", frame, " ", sim.stats)
	if not sim.ended:
		quit(4)
		return
	await _frames(25, "outcome")
	b.hud.quit_requested.emit()
	await _frames(28, "return")
	game._on_map_clicked(game.ctx.region.site_pos("vau"), MOUSE_BUTTON_LEFT)
	await _frames(65, "recovery")
	for i in 12:
		if game.state.company.path.is_empty() or game.state.encounter.pending != null:
			break
		await _frames(6, "homeward")
	await _frames(18, "home")
	if movie:
		movie.close()
	quit()
