extends SceneTree
# R1 audit: start-up, frame time and hitches in the real window, vsync off.
var game: GameRoot
var o := {}
func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1); o[kv[0]] = kv[1] if kv.size() > 1 else ""
	DisplayServer.window_set_size(Vector2i(1600, 900)); DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var t0 := Time.get_ticks_usec()
	game = load("res://scenes/%s.tscn" % ("micro" if o.has("valley") else "main")).instantiate()
	game.save_path = "user://a.save"; game.autosave_path = "user://b.save"
	root.add_child(game); _run.call_deferred(t0)
func meas(label: String, secs: float) -> void:
	var ts := []; var last := Time.get_ticks_usec(); var end := last + int(secs * 1e6); var pr := 0.0
	while last < end:
		await process_frame
		var n := Time.get_ticks_usec(); ts.append((n - last) / 1000.0); last = n; pr += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		if game.state.encounter.pending != null: Encounters.withdraw(game.state, game.ctx)
	var hit := ts.filter(func(v): return v > 33.4).size(); var worst: float = ts.max(); var n := ts.size(); ts.sort()
	print("FR %s %s | fps %.0f | ms p50 %.1f p95 %.1f p99 %.1f max %.0f | >33ms: %d of %d | script %.1f ms | draws %d objs %d vram %d MB" % [o.tag, label, n / secs, ts[n / 2], ts[int(n * .95)], ts[int(n * .99)], worst, hit, n, pr / n, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576])
func _run(t0: int) -> void:
	await process_frame
	await process_frame
	print("FR %s start %.0f ms | %s | screen %s refresh %.0f" % [o.tag, (Time.get_ticks_usec() - t0) / 1000.0, RenderingServer.get_video_adapter_name(), DisplayServer.screen_get_size(), DisplayServer.screen_get_refresh_rate()])
	game._start(WorldGen.new_campaign(147, game.ctx))
	await meas("paused", 4)
	Commands.move_to(game.state, game.ctx, game.ctx.region.site_pos("penedo"))
	game.hud.paused = false; game.hud.speed = 2
	await meas("march speed2", 7)
	Commands.move_to(game.state, game.ctx, game.ctx.region.site_pos("ribeira")); game.hud.speed = 4
	await meas("march speed4", 7)
	game._follow = false; game.map.scale = Vector2.ONE * game._zoom_min(); game._zoom_target = game._zoom_min(); game._clamp_map()
	await meas("zoomed out speed4", 6)
	if o.has("valley"):
		game.hud.paused = true; game.state.company.pos = [game.ctx.region.site_pos("vau").x, game.ctx.region.site_pos("vau").y]; game.state.company.path = []
		var t := Time.get_ticks_usec(); game._open_village("vau"); await process_frame; await process_frame
		print("FR %s open village %.0f ms" % [o.tag, (Time.get_ticks_usec() - t) / 1000.0])
		await meas("village", 5)
	quit()
