extends SceneTree
## EXPERIMENTAL Lusitanian Heavy V1.5 presentation cost against the Tribola body it replaces (the legacy "guerreiro"),
## windowed (rendering is the point; not headless), as unit_bench.gd: N figures on the gorge road walk, run, stand
## guard, thrust and take hits through the facade clips Agent plays. AI, navigation and combat are not running.
## Per count and body: triangles, draw calls and objects in the frame (minus the empty scene), video and static memory
## (minus the empty scene), the animation step of all the bodies timed by hand (legacy: its AnimationPlayer; LH: its
## facade and tick(), the cooked clips, aim and hit layer: no IK solver runs in either), and frame time.
## The numbers are this machine's. A software rasteriser (llvmpipe) says nothing about a GTX 1060's frame time:
## compare LH with legacy on the same run, not with a target.
##   godot --path . --resolution 1280x720 -s res://character_integration/perf_lh.gd -- [--counts=10,30,60] [--report=<json>]

const LH_OUTFIT := "guerreiro_pesado"
const WARMUP := 12      # frames
const MEASURE := 40     # frames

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
	factory.strict = true
	root.add_child(factory)
	var x := Valley.GORGE_X - 10.0
	var centre := Vector3(x, terrain.height_at(x, valley.road_z(x)), valley.road_z(x))
	root.add_child(camera)
	camera.fov = 43.0
	camera.far = 2400.0
	camera.current = true
	camera.position = centre + Vector3(-22.0, 14.0, -22.0).normalized() * 30.0
	camera.look_at(centre + Vector3(0, 1.0, 0))
	var counts := [10, 30, 60]
	var out := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--counts="):
			counts = Array(arg.trim_prefix("--counts=").split(",")).map(func(s: String) -> int: return int(s))
		elif arg.begins_with("--report="):
			out = arg.trim_prefix("--report=")
	var base := await _measure(0, "", centre)
	var results := [base]
	for n: int in counts:
		for kind: String in ["legacy", "lh"]:
			var r := await _measure(n, kind, centre)
			for key: String in ["triangles", "draw_calls", "objects", "video_mem_mb", "static_mem_mb"]:
				r[key + "_bodies"] = snappedf(r[key] - base[key], 0.01)
			results.append(r)
			print("%-6s %3d | +%d tris +%d draws +%d objects | +%.1f MB video +%.1f MB static | animation step %.3f ms | frame %.1f ms" % [
				kind, n, r["triangles_bodies"], r["draw_calls_bodies"], r["objects_bodies"], r["video_mem_mb_bodies"],
				r["static_mem_mb_bodies"], r["body_step_ms"], r["frame_ms"]])
	var report := {"renderer": RenderingServer.get_video_adapter_name(), "driver": RenderingServer.get_current_rendering_driver_name(),
		"method": ProjectSettings.get_setting("rendering/renderer/rendering_method"), "window": DisplayServer.window_get_size(),
		"fallbacks": factory.fallbacks, "results": results}
	if out != "":
		FileAccess.open(out, FileAccess.WRITE).store_string(JSON.stringify(report, " "))
	quit()


func _measure(n: int, kind: String, centre: Vector3) -> Dictionary:
	var agents: Array[Node3D] = []
	var columns := maxi(ceili(sqrt(n)), 1)
	for i in n:
		var agent := Node3D.new()
		agent.set_script(_stub)
		root.add_child(agent)
		var p := centre + Vector3((i % columns - columns * 0.5) * 2.0, 0, (i / columns - columns * 0.5) * 2.0)
		agent.position = Vector3(p.x, terrain.height_at(p.x, p.z), p.z)
		var body := factory.make("lus", "warrior", LH_OUTFIT if kind == "lh" else "guerreiro", i)
		agent.add_child(body)
		# every animation step by hand below, to time it: the LH tick (its own player, aim, hit layer) and its facade;
		# the legacy body's player, which poses its skeleton itself
		(body.get_node("Anim") as AnimationPlayer).callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		if kind == "lh":
			body.set_process(false)
		agents.append(agent)
	var frames: Array[float] = []
	var step_ms := 0.0
	var last := Time.get_ticks_usec()
	var info := {}
	for f in WARMUP + MEASURE:
		var t := f / 30.0
		for i in agents.size():
			_act(agents[i], i, t)
		var s := Time.get_ticks_usec()
		for agent in agents:
			var body := agent.get_child(0)
			(body.get_node("Anim") as AnimationPlayer).advance(1.0 / 30.0)
			if kind == "lh":
				body.tick(1.0 / 30.0)
		var step := (Time.get_ticks_usec() - s) / 1000.0
		await process_frame
		var now := Time.get_ticks_usec()
		if f >= WARMUP:
			frames.append((now - last) / 1000.0)
			step_ms += step
		last = now
	info["triangles"] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	info["draw_calls"] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	info["objects"] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
	info["video_mem_mb"] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0
	info["static_mem_mb"] = Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	for agent in agents:
		agent.free()
	frames.sort()
	var avg: float = frames.reduce(func(a: float, b: float) -> float: return a + b, 0.0) / maxf(frames.size(), 1.0)
	info.merge({"figures": n, "body": kind if n > 0 else "none", "frames": frames.size(),
		"frame_ms": snappedf(avg, 0.01), "frame_p95_ms": snappedf(frames[int(frames.size() * 0.95)], 0.01),
		"body_step_ms": snappedf(step_ms / maxf(frames.size(), 1.0), 0.001)})
	return info


## A 6 s cycle per figure, phase-shifted: walk, run, guard, thrust, hit. Same facade clips Agent plays.
func _act(agent: Node3D, i: int, t: float) -> void:
	var phase := fposmod(t + i * 0.37, 6.0)
	var anim := agent.get_child(0).get_node("Anim") as AnimationPlayer
	var clip := "Walk"
	agent.set("speed_now", 1.39)
	if phase > 2.0 and phase < 3.5:
		clip = "Jog_Fwd"
		agent.set("speed_now", 4.6)
	elif phase >= 3.5 and phase < 4.4:
		clip = "Idle_Shield"
		agent.set("speed_now", 0.0)
	elif phase >= 4.4 and phase < 5.4:
		clip = "Sword_Regular_A"
		agent.set("speed_now", 0.0)
	elif phase >= 5.4:
		clip = "Hit_Chest"
		agent.set("speed_now", 0.0)
	if anim.current_animation != clip:
		anim.play(clip, 0.25)
	agent.rotation.y = t * 0.25 + i
