extends SceneTree
## R10-B: a campaign battle of any size in a real window, fought in real time with nobody at the keys but a script that sends every band
## forward: what a frame costs (median, 95th and 99th in a hundred), and pictures. Automated, no human player.
##   godot --path . --disable-vsync -s res://tools/capture_large_battle.gd -- [--size=300] [--land=open|woodland|rocky] [--sky=day|night|rain] [--seconds=60] [--out=DIR]
const Perf := preload("res://tools/perf_battle.gd")
const Places := preload("res://tools/play_places.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var o := {"size": "300", "land": "open", "sky": "day", "seconds": "60", "out": ""}
	for a in OS.get_cmdline_user_args(): o[a.trim_prefix("--").get_slice("=", 0)] = a.get_slice("=", 1)
	var ctx := SimContext.micro_valley()
	var total := int(o.size)
	var s := Places.campaign(ctx, 147)
	s.weather.id = "rain" if o.sky == "rain" else "clear"
	if o.sky == "night": s.hours = floorf(float(s.hours) / 24.0) * 24.0 + 23.0
	var at := ctx.region.site_pos("vau")
	s.company.pos = [at.x, at.y + 0.5]
	var p := Rome.party(s, "patrol_1")
	p.merge({"active": true, "men": total / 2, "pos": [at.x, at.y + 1.1]}, true)
	s.encounter.pending = null
	var req := Encounters.freeze(s, ctx, p, "meeting")
	var beside := maxi(0, total - total / 2 - int(req.sides[0].at_start))
	if beside >= 3: req.sides[0]["allies"] = [{"id": "warband", "men": beside, "band": "band_penedo", "home": "penedo"}]
	else: req.sides[0].erase("allies")
	Perf.place(req, o.land, "road")
	req["deployment"] = {"mode": "full", "why": "warned"}
	root.size = Vector2i(1600, 900)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var t0 := Time.get_ticks_usec()
	var main := HybridMain.new()
	main.campaign_request = req
	main.campaign_rules = ctx.rules
	main.dev = false
	root.add_child(main)
	await process_frame
	var load_ms := (Time.get_ticks_usec() - t0) / 1000.0
	for i in 10: await process_frame
	for b in main.hud.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.text in ["To battle", "Form up"]:
			b.pressed.emit()
			break
	for i in 20: await process_frame
	var name_ := "%s_%s_%s" % [o.size, o.land, o.sky]
	await _shot(o.out, name_ + "_1formed")
	var e := InputEventKey.new()
	e.keycode = KEY_SPACE
	e.physical_keycode = KEY_SPACE
	e.pressed = true
	Input.parse_input_event(e)
	for i in 10: await process_frame
	var sim := main.sim
	print("%s: %d people, loaded in %.0f ms, formed up %s" % [name_, sim.fighters.size(), load_ms, sim.deployment == null])
	var frames: Array[float] = []
	var pending := [12.0, 30.0]
	var next := 0.0
	var spent := 0.0
	while spent < float(o.seconds) and not sim.ended:
		var b := Time.get_ticks_usec()
		await process_frame
		var ms := (Time.get_ticks_usec() - b) / 1000.0
		frames.append(ms)
		spent += ms / 1000.0
		if spent >= next:
			next += 2.0
			sim.cmd_attack_nearest(([sim.hero_squad] + sim.lus_squads).filter(func(q): return q.alive_count() > 0 and not q.routed and not sim.in_melee(q)))
			main.cam.goal_pos = main.cam._clamp_pos(sim.hero.pos, main.cam.goal_zoom)
		if not pending.is_empty() and spent >= pending[0]:
			await _shot(o.out, name_ + "_2at%d" % pending.pop_front())
	frames.sort()
	var q := func(x: float) -> float: return frames[mini(frames.size() - 1, int(frames.size() * x))]
	print("%s: %d frames in %.0f s, %.0f fps; median %.1f ms, 95%% %.1f, 99%% %.1f, worst %.1f; %s, game time %.0f s" % [name_, frames.size(), spent, frames.size() / spent, q.call(0.5), q.call(0.95), q.call(0.99), frames[-1], sim.stats.get("verdict", "still fighting"), sim.sim_time])
	quit()


func _shot(out: String, name_: String) -> void:
	if out == "": return
	await process_frame
	root.get_texture().get_image().save_png(out.path_join(name_ + ".png"))
