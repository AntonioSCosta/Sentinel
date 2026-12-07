extends SceneTree
## TRIBOLA PLAYGROUND V2 (CP4) presentation cost, windowed (rendering is the point; not headless):
##   godot --path . --script res://character_integration/unit_bench.gd -- [--counts=20,40,80] [--report=<file.json>] [--shots=<dir>]
## Spawns N figures on the gorge road with the ambush mix (2 legionaries : 2 Lusitanians : 1 velite), walks, runs and
## strikes them through the same facade clips Agent plays, and measures frame time with vsync off, for the approved
## and the Tribola bodies. AI, navigation and combat are not running: this isolates what the bodies cost.

var MIX := [["rom", "legionary", "legionario"], ["lus", "warrior", "lanceiro"], ["rom", "legionary", "legionario"],
	["lus", "warrior", "espadeiro"], ["rom", "velite", "velite"]]
const WARMUP := 2.0
const MEASURE := 6.0

var valley := Valley.new()
var terrain: Terrain
var factory: UnitFactory
var camera := Camera3D.new()
var _stub: GDScript


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_stub = GDScript.new()
	_stub.source_code = "extends Node3D\nvar speed_now := 0.0\n"
	_stub.reload()
	terrain = Terrain.new(valley)
	root.add_child(terrain)
	terrain.build()
	var atmosphere := Atmosphere.new()
	root.add_child(atmosphere)
	atmosphere.build(valley)
	var troops := Troops.new()
	factory = UnitFactory.new(troops, terrain.height_at)
	root.add_child(factory)
	var x := Valley.GORGE_X - 10.0
	var centre := Vector3(x, terrain.height_at(x, valley.road_z(x)), valley.road_z(x))
	root.add_child(camera)
	camera.fov = 43.0
	camera.far = 2400.0
	camera.current = true
	var counts := [20, 40, 80]
	var out := ""
	var shots := ""
	var distance := 34.0
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--counts="):
			counts = Array(arg.trim_prefix("--counts=").split(",")).map(func(s: String) -> int: return int(s))
		elif arg.begins_with("--report="):
			out = arg.trim_prefix("--report=")
		elif arg.begins_with("--only="):  # one outfit, e.g. legionario, lanceiro, espadeiro, velite
			MIX = MIX.filter(func(m: Array) -> bool: return m[2] == arg.trim_prefix("--only="))
		elif arg.begins_with("--distance="):  # camera distance in metres (the tactical view frames the gorge from ~78 m)
			distance = float(arg.trim_prefix("--distance="))
		elif arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
	camera.position = centre + Vector3(-22.0, 14.0, -22.0).normalized() * distance
	camera.look_at(centre + Vector3(0, 1.0, 0))
	var results := []
	for n: int in counts:
		for approved: bool in [false, true]:
			results.append(await _measure(n, approved, centre, shots))
			var r: Dictionary = results[-1]
			print("%-8s %3d figures (%d approved) | %.2f ms avg | %.2f ms p95 | %.1f FPS" % [
				"approved" if approved else "legacy", n, r["approved_bodies"], r["avg_ms"], r["p95_ms"], r["fps"]], " | process %.2f ms" % r["process_ms"])
	var report := {"camera_distance": distance, "renderer": RenderingServer.get_video_adapter_name(), "driver": RenderingServer.get_current_rendering_driver_name(),
		"window": DisplayServer.window_get_size(), "results": results}
	if out != "":
		FileAccess.open(out, FileAccess.WRITE).store_string(JSON.stringify(report, " "))
	quit()


func _measure(n: int, approved: bool, centre: Vector3, shots: String) -> Dictionary:
	factory.approved = approved
	var before: int = factory.counts["approved"]
	var agents: Array[Node3D] = []
	var columns := ceili(sqrt(n))
	for i in n:
		var spec: Array = MIX[i % MIX.size()]
		var agent := Node3D.new()
		agent.set_script(_stub)
		root.add_child(agent)
		var p := centre + Vector3((i % columns - columns * 0.5) * 2.0, 0, (i / columns - columns * 0.5) * 2.0)
		agent.position = Vector3(p.x, terrain.height_at(p.x, p.z), p.z)
		agent.add_child(factory.make(spec[0], spec[1], spec[2], i))
		agents.append(agent)
	var spawned: int = factory.counts["approved"] - before
	var t := 0.0
	var frames: Array[float] = []
	var process_ms := 0.0
	var last := Time.get_ticks_usec()
	while t < WARMUP + MEASURE:
		await process_frame
		var now := Time.get_ticks_usec()
		var dt := (now - last) / 1000.0
		last = now
		t += dt / 1000.0
		if t > WARMUP:
			frames.append(dt)
			process_ms += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		for i in agents.size():
			_act(agents[i], i, t)
	if shots != "":
		root.get_texture().get_image().save_png(shots.path_join("%s-%d.png" % ["approved" if approved else "legacy", n]))
	for agent in agents:
		agent.free()
	frames.sort()
	var avg: float = frames.reduce(func(a: float, b: float) -> float: return a + b, 0.0) / maxf(frames.size(), 1.0)
	return {"figures": n, "approved_mode": approved, "approved_bodies": spawned, "frames": frames.size(),
		"avg_ms": avg, "process_ms": process_ms / maxf(frames.size(), 1.0), "p95_ms": frames[int(frames.size() * 0.95)] if not frames.is_empty() else 0.0, "fps": 1000.0 / maxf(avg, 0.001)}


## A 6 s cycle per figure, phase-shifted: walk, run, stand guard, strike. Same clips Agent plays.
func _act(agent: Node3D, i: int, t: float) -> void:
	var phase := fposmod(t + i * 0.37, 6.0)
	var anim := agent.get_child(0).get_node("Anim") as AnimationPlayer
	var clip := "Walk"
	agent.set("speed_now", 1.3)
	if phase > 2.0 and phase < 3.5:
		clip = "Jog_Fwd"
		agent.set("speed_now", 3.0)
	elif phase >= 3.5 and phase < 4.6:
		clip = "Idle_Shield"
		agent.set("speed_now", 0.0)
	elif phase >= 4.6:
		clip = "Sword_Attack"
		agent.set("speed_now", 0.0)
	if anim.current_animation != clip:
		anim.play(clip, 0.25)
	agent.rotation.y = t * 0.25 + i  # in place: the clips are in-place loops; turning keeps the IK and LOD honest
