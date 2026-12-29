extends SceneTree
## R5A: what a campaign battle costs, on any ground, with 25 to 150 people in the same fight.
##   headless (generation, loading, simulation):  godot --headless --path . -s res://tools/perf_battle.gd -- [--ground=o_vau|woodland|open|rocky|village|camp]
##   in a window (real frames, vsync off):        godot --path . -s res://tools/perf_battle.gd -- --window [--ground=...]
##   forming up, with the whole company dragged about the field (R5E):  … --window --deploy
## Frame times are only printed for the window: a headless run says nothing about them.

const ROSTERS := [25, 50, 75, 100, 120, 150]
const Places := preload("res://tools/play_places.gd")
const PLACE_ROMANS := [16, 24, 36, 50, 75, 105]     ## R5B, a raid or a garrison: the campaign sends 14 to 24 and holds up to 30


var deploying := false


func _initialize() -> void:
	var ground := "o_vau"
	var window := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ground="): ground = a.get_slice("=", 1)
		if a == "--window": window = true
		if a == "--deploy": deploying = true
	var ctx := SimContext.micro_valley()
	if window:
		DisplayServer.window_set_size(Vector2i(1600, 900))
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		for i in 4: await process_frame
		print("GPU %s | %s" % [RenderingServer.get_video_adapter_name(), str(root.size)])
	for n in PLACE_ROMANS if ground in ["village", "camp"] else ROSTERS:
		await _run(ctx, ground, n, window)
	quit()


## A real campaign request with `n` people in all: the company grown to two fifths of them, the rest Romans.
static func request(ctx: SimContext, n: int, seed: int) -> Dictionary:
	var s := WorldGen.new_campaign(seed, ctx)
	var w: Array = s.company.warriors
	var i := 0
	while w.size() < roundi(n * 0.4):
		var copy: Dictionary = w[1 + i % 11].duplicate(true)
		copy.id = "x%d" % i
		copy.equipment = {"weapon": "", "shield": "", "armor": ""}
		w.append(copy)
		i += 1
	while w.size() > roundi(n * 0.4):
		w.pop_back()
	var party := Rome.party(s, "patrol_1")
	party.men = n - w.size()
	return Encounters.freeze(s, ctx, party, "meeting")


## The same request met on another kind of land: seven by seven kilometres of one terrain with a road running east through
## the middle ("road", "track" or "" for none). The rest of the request is left as it was.
static func place(req: Dictionary, family: String, road: String) -> void:
	var kind: String = {"woodland": "forest", "open": "plain", "rocky": "hills"}[family]
	var legend: Dictionary = req.site.patch.legend
	var land: String = legend.find_key(kind)
	var rows := []
	for y in 7:
		rows.append((legend.find_key(road) if road != "" and y == 3 else land).repeat(7))
	req.site.patch.rows = rows
	req.battlefield = {"id": "field", "scenario": "", "wanted": "", "heading": [1.0, 0.0]}


func _run(ctx: SimContext, ground: String, n: int, window: bool) -> void:
	var at_place := ground in ["village", "camp"]
	var req: Dictionary
	if at_place:
		var s := Places.campaign(ctx, 147)
		req = Places.village(s, ctx, "punish", n) if ground == "village" else Places.fort(s, ctx, n)
	else:
		req = request(ctx, n, 147)
		req.battlefield = {"id": "o_vau", "scenario": "", "wanted": ""}
		if ground != "o_vau":
			place(req, ground, "road")
	var made := Time.get_ticks_usec()
	if ground != "o_vau" and not at_place:
		BattlefieldGenerator.generate(BattlefieldGenerator.spec_of(req))   # once by itself; loading makes it again
	var made_ms := float(Time.get_ticks_usec() - made) / 1000.0
	if deploying: req.deployment = {"mode": "full", "why": "planned"}
	var main: HybridMain = load("res://scenes/hybrid_combat.tscn").instantiate()
	main.campaign_request = req
	main.campaign_rules = ctx.rules
	var t0 := Time.get_ticks_usec()
	root.add_child(main)
	await process_frame
	var load_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	main._start_battle(HybridSim.ControlMode.MODE_A_TACTICAL)
	main.set_process(false)
	var sim := main.sim
	var men := sim.fighters.size()
	var ts: Array[float] = []
	var frames: Array[float] = []
	var prev := Time.get_ticks_usec()
	if deploying:
		t0 = Time.get_ticks_usec()
		var dep := Deployment.new(sim, req.deployment)
		var ground_ms := float(Time.get_ticks_usec() - t0) / 1000.0
		sim.deployment = dep
		main.battle_renderer.set_zone(dep)
		main._choose(sim.lus_squads)
		for t in 400:
			t0 = Time.get_ticks_usec()
			main._show_moves(dep.abreast(sim.lus_squads, sim.hero.pos + Vector2.from_angle(t * 0.05) * 60.0, t * 0.02))
			main._refresh_preparation("")
			ts.append(float(Time.get_ticks_usec() - t0) / 1000.0)
			main.battle_renderer.step_visuals(HybridSim.FIXED_DT)
			main.hud.sync(sim)
			await process_frame
			if t >= 60: frames.append(float(Time.get_ticks_usec() - prev) / 1000.0)
			prev = Time.get_ticks_usec()
		print("%-9s %3d people forming up | ground worked out in %4.1f ms | dragging everybody %5.2f ms a frame, worst %5.2f | frame avg %5.2f p95 %5.2f ms = %3.0f fps" % [ground, men, ground_ms, _avg(ts), _pct(ts, 1.0), _avg(frames), _pct(frames, 0.95), 1000.0 / _avg(frames)])
		main.queue_free()
		await process_frame
		return
	for t in (1500 if window else 1800):
		if t % 90 == 0:
			sim.cmd_attack_nearest(sim.lus_squads.filter(func(q): return q.alive_count() > 0 and not sim.in_melee(q)))
		t0 = Time.get_ticks_usec()
		sim.step()
		if t >= 300 and not sim.ended:
			ts.append(float(Time.get_ticks_usec() - t0) / 1000.0)
		if window:
			if t % 30 == 0 and not sim.rom_squads.is_empty():
				main.cam.frame(sim.rom_squads[0].centroid(), 1.95)
			main.battle_renderer.step_visuals(HybridSim.FIXED_DT)
			main.hud.sync(sim)
			await process_frame
			var now := Time.get_ticks_usec()
			if t >= 300 and not sim.ended:
				frames.append(float(now - prev) / 1000.0)
			prev = now
	var line := "%-9s %3d people | made in %4.0f ms, load %4.0f ms | step avg %5.2f p95 %5.2f worst %5.2f ms over %d steps" % [ground, men, made_ms, load_ms, _avg(ts), _pct(ts, 0.95), _pct(ts, 1.0), ts.size()]
	if window:
		line += " | frame avg %5.2f p95 %5.2f ms = %3.0f fps" % [_avg(frames), _pct(frames, 0.95), 1000.0 / _avg(frames)]
	print(line)
	main.queue_free()
	await process_frame


static func _avg(a: Array[float]) -> float:
	return a.reduce(func(s, v): return s + v, 0.0) / maxi(1, a.size())


static func _pct(a: Array[float], q: float) -> float:
	var b := a.duplicate()
	b.sort()
	return b[mini(b.size() - 1, int(b.size() * q))] if not b.is_empty() else 0.0
