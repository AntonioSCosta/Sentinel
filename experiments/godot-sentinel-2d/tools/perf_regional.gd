extends SceneTree
## Frame cost of the regional map (Astra relief on the campaign world) through the real game scene: the first frame
## (relief cache painted), then 300 frames zoomed out and 300 zoomed in while the camera pans and the world runs.
##   godot --path . -s res://tools/perf_regional.gd
## Software rendering (CI / xvfb) measures the CPU side only; read GPU numbers on the target PC.

var game: GameRoot

func _initialize() -> void:
	DisplayServer.window_set_size(Vector2i(1600, 900))
	var t0 := Time.get_ticks_usec()
	game = load("res://scenes/main.tscn").instantiate()
	game.save_path = "user://perf_regional_manual.save"
	game.autosave_path = "user://perf_regional_auto.save"
	root.add_child(game)
	_run.call_deferred(t0)

func _run(t0: int) -> void:
	await process_frame
	await process_frame
	print("first two frames (scene + relief cache): %.0f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	game.hud.paused = false
	game.hud.speed = 3
	for zoom in [0.45, 1.0]:
		game.map.scale = Vector2(zoom, zoom)
		await process_frame
		var times: Array[float] = []
		var last := Time.get_ticks_usec()
		for i in 300:
			game.map.position.x -= 2.0
			game._clamp_map()
			await process_frame
			var now := Time.get_ticks_usec()
			times.append((now - last) / 1000.0)
			last = now
		times.sort()
		var sum := 0.0
		for t in times:
			sum += t
		print("zoom %.2f: mean %.2f ms · p95 %.2f ms · max %.2f ms (300 frames, world at speed 3)" %
			[zoom, sum / times.size(), times[int(times.size() * 0.95)], times[-1]])
	# A discovery: the frame on which a new place becomes known (V0.4 repainted the whole relief here).
	var worst := 0.0
	for id in ["lameiro", "igaedis", "montado"]:
		game.state.intel.sites[id] = "known"
		var t := Time.get_ticks_usec()
		await process_frame
		await process_frame
		worst = maxf(worst, (Time.get_ticks_usec() - t) / 1000.0)
	print("discovery: worst two frames after a place becomes known %.1f ms" % worst)
	print("static process memory: %.0f MB" % (OS.get_static_memory_usage() / 1048576.0))
	quit(0)
