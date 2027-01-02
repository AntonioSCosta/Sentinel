extends SceneTree
## R10-A: what a large battle costs in a real window, played in real time from forming up to the aftermath.
##   godot --path . --disable-vsync --audio-driver Dummy -s res://tools/bench.gd -- [--men=100,200] [--scenario=open_field] [--out=file.json] [--shot=DIR]
## Every frame belongs to the phase the battle is in:
##   apart    both armies stand out of reach          march   they walk at each other, nobody has struck
##   melee    blows are being struck                  retreat all our bands are ordered off the field at 40 s, at once
##   after    one side is beaten, the last of us has left, or it is called off at 53 s; the roll is on the screen
## fps is frames over time. p95 and p99 are of single frames. behind: how much slower than real time the battle ran.

var lab: LabMain
var rows := []


func _initialize() -> void:
	var men := [25, 50, 100, 150, 200, 300, 500]
	var id := "open_field"
	var out := ""
	var shot := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--men="): men = Array(a.get_slice("=", 1).split(",")).map(func(v): return int(v))
		if a.begins_with("--scenario="): id = a.get_slice("=", 1)
		if a.begins_with("--out="): out = a.get_slice("=", 1)
		if a.begins_with("--shot="): shot = a.get_slice("=", 1)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	root.size = Vector2i(1600, 900)
	lab = load("res://scenes/lab.tscn").instantiate()
	root.add_child(lab)
	for i in 4: await process_frame
	print("GPU %s | %s | vsync %d" % [RenderingServer.get_video_adapter_name(), str(root.size), DisplayServer.window_get_vsync_mode()])
	for n in men:
		await _battle(id, n, shot)
	if out != "":
		FileAccess.open(out, FileAccess.WRITE).store_string(JSON.stringify(rows, "\t"))
	quit()


func _battle(id: String, n: int, shot: String) -> void:
	var t0 := Time.get_ticks_usec()
	if not lab.load_battle(id, n):
		print("cannot load %s with %d" % [id, n])
		return
	lab.paused = true
	await process_frame
	await process_frame
	var load_ms := (Time.get_ticks_usec() - t0) / 1000.0
	var sim := lab.sim
	var phases := {}
	var count := sim.fighters.size()
	sim.hunt = false
	lab.paused = false
	var withdrawn := false
	var struck := false
	var began := Time.get_ticks_usec()
	var prev := began
	var next_order := 4.0
	var shots := {}
	while sim.sim_time < 56.0 and Time.get_ticks_usec() - began < 70_000_000:
		var phase := "apart"
		if sim.sim_time >= 4.0:
			sim.hunt = true
			if sim.sim_time >= next_order and not withdrawn:
				next_order += 4.0
				sim.cmd_attack_nearest(sim.lus_squads.filter(func(q): return q.alive_count() > 0 and not sim.in_melee(q)))
			phase = "march"
		if not struck: struck = sim.fighters.any(func(f): return f.hp < f.max_hp)
		if sim.sim_time >= 40.0 and not withdrawn:
			withdrawn = true
			lab.order_us = Time.get_ticks_usec()
			sim.cmd_retreat(sim.lus_squads)
			lab.order_us = Time.get_ticks_usec() - lab.order_us
		if sim.sim_time >= 53.0 and not sim.ended: lab.act("leave")      # the field as it is then, and the roll of everybody
		if struck: phase = "melee"
		if withdrawn: phase = "retreat"
		if sim.ended or not sim.aftermath.is_empty(): phase = "after"
		if int(sim.sim_time * 2.0) != int((sim.sim_time - 0.05) * 2.0): _look()
		var p: Dictionary = phases.get_or_add(phase, {"frames": [] as Array[float], "steps": 0, "step_us": 0, "worst_us": 0, "draw_us": 0, "t": sim.sim_time, "wall": 0.0, "game": 0.0, "calls": 0})
		var was := sim.sim_time
		lab.step_us.clear()
		lab.draw_us.clear()
		await process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - prev) / 1000.0
		prev = now
		p.frames.append(ms)
		p.wall += ms / 1000.0
		p.game += sim.sim_time - was
		p.steps += lab.step_us.size()
		for us in lab.step_us:
			p.step_us += us
			p.worst_us = maxi(p.worst_us, us)
		for us in lab.draw_us: p.draw_us += us
		p.calls = maxi(p.calls, int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
		if shot != "" and p.frames.size() == 45 and not shots.has(phase):
			shots[phase] = true
			root.get_texture().get_image().save_png(shot.path_join("%s_%d_%s.png" % [id, n, phase]))
			prev = Time.get_ticks_usec()
		if phase == "after" and p.frames.size() > 200: break
	var memory := OS.get_static_memory_usage() / 1048576.0
	print("%s, %d people on %dx%d tiles | load %.0f ms | %.0f MB | %s after %.0f s, %d Romans and %d of ours down" % [id, count, lab.map.width_tiles, lab.map.height_tiles, load_ms, memory, sim.stats.verdict if sim.stats.verdict != "" else "still fighting", sim.sim_time, sim.stats.rom_dead, sim.stats.lus_dead])
	print("  the order to retreat alone took %.1f ms" % (lab.order_us / 1000.0))
	for phase in ["apart", "march", "melee", "retreat", "after"]:
		if not phases.has(phase): continue
		var p: Dictionary = phases[phase]
		var f: Array = p.frames
		f.sort()
		var row := {"scenario": id, "men": count, "phase": phase, "fps": f.size() / maxf(p.wall, 0.001), "p50": _pct(f, 0.5), "p95": _pct(f, 0.95), "p99": _pct(f, 0.99), "max": f[-1], "step_ms": p.step_us / 1000.0 / maxi(1, p.steps),
			"step_worst_ms": p.worst_us / 1000.0, "draw_script_ms": p.draw_us / 1000.0 / f.size(), "draw_calls": p.calls, "speed": p.game / maxf(p.wall, 0.001), "frames": f.size(), "order_ms": lab.order_us / 1000.0, "load_ms": load_ms, "memory_mb": memory}
		rows.append(row)
		print("  %-6s %5.0f fps | p50 %5.1f p95 %5.1f p99 %5.1f max %6.1f ms | step %5.2f worst %6.1f ms | figures %5.2f ms | %4d calls | runs at %3.0f %% of real time" % [phase, row.fps, row.p50, row.p95, row.p99, row.max, row.step_ms, row.step_worst_ms, row.draw_script_ms, row.draw_calls, row.speed * 100.0])


## The whole fight in view, as a player who commands it would have it.
func _look() -> void:
	var box := Rect2(lab.sim.hero.pos, Vector2.ZERO)
	for f in lab.sim.fighters:
		if f.alive and not f.extracted and not f.panicking: box = box.expand(f.pos)
	lab.cam.goal_zoom = clampf(minf(1500.0 / maxf(box.size.x, 1.0), 760.0 / maxf(box.size.y, 1.0)), 0.5, 1.9)
	lab.cam.goal_pos = box.get_center()


static func _pct(sorted: Array, q: float) -> float:
	return sorted[mini(sorted.size() - 1, int(sorted.size() * q))]
