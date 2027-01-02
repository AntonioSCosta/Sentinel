extends SceneTree
## R10-A.5: does Viriato, fought by hand, move evenly on the screen? Where he is, where he is drawn and where the camera looks are
## written down apart, frame by frame, while he stands, walks, runs, turns and fights in the press.
##   godot --headless --path . -s res://tools/test_motion.gd -- [--men=100,300,500] [--live] [--report]
## Without --live the frames are made here, as uneven as the ones measured at that size, and the result is always the same.
## With --live (in a window) they are the real ones.

const FPS := {100: 93.0, 300: 61.0, 500: 34.0}     ## melee, GTX 1060, docs/measured
const DIRS := {KEY_D: Vector2.RIGHT, KEY_A: Vector2.LEFT, KEY_S: Vector2.DOWN, KEY_W: Vector2.UP}
var lab: LabMain
var live := false
var report := false
var fails := 0
var ran := 0
var held := {}


func check(ok: bool, what: String) -> void:
	ran += 1
	if not ok:
		fails += 1
		print("FAIL: ", what)


func _initialize() -> void:
	var men := [100, 300, 500]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--men="): men = Array(a.get_slice("=", 1).split(",")).map(func(v): return int(v))
		live = live or a == "--live"
		report = report or a == "--report"
	root.size = Vector2i(1600, 900)
	lab = load("res://scenes/lab.tscn").instantiate()
	root.add_child(lab)
	await process_frame
	if not live: lab.set_process(false)
	for n: int in men: await _battle(n)
	print("MOTION: %d checks, %d failed" % [ran, fails])
	quit(1 if fails > 0 else 0)


func hold(keys: Array) -> void:
	for k: Key in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT]:
		if held.get(k, false) == (k in keys): continue
		held[k] = k in keys
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = held[k]
		Input.parse_input_event(e)
	Input.flush_buffered_events()


func _battle(n: int) -> void:
	lab.load_battle("medium_infantry" if n <= 150 else ("open_field" if n <= 300 else "stress"), n)
	var sim := lab.sim
	sim.hunt = false
	lab.act("viriato")
	lab._pointer = Vector2(1000, 450)
	var h := sim.hero
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var dt_mid := 1.0 / float(FPS.get(n, 60.0))
	for act in ["stand", "walk", "run", "turn", "crowd", "fight"]:
		if act == "crowd":      # into the middle of his own men, and then among theirs
			h.pos = sim.lus_squads[0].centroid() - Vector2(90, 0)
		if act == "fight":
			sim.hunt = true
			sim.cmd_attack_nearest(sim.lus_squads)
			var near: Variant = null
			for f in sim.fighters:
				if f.side == "rom" and (near == null or f.pos.distance_to(h.pos) < near.pos.distance_to(h.pos)): near = f
			h.pos = near.pos - Vector2(60, 0)
			h.hp = 1e6
			h.max_hp = 1e6
		lab.cam.frame(h.pos, lab.cam.goal_zoom)     # he was carried here: the camera does not chase him
		for i in 20: await _frame(dt_mid)
		var rows: Array[Dictionary] = []
		var t := 0.0
		var beat := 0
		while t < 3.0:
			h.stamina = 100.0
			match act:
				"stand", "fight": hold([])
				"walk", "crowd": hold([KEY_D])
				"run": hold([KEY_A, KEY_SHIFT])
				"turn": hold([[KEY_D], [KEY_S], [KEY_A], [KEY_W]][int(t / 0.35) % 4])
			if act == "fight" and int(t / 0.5) != beat:
				beat = int(t / 0.5)
				sim.queue_hero_attack()
			var dt := dt_mid * rng.randf_range(0.85, 1.15)
			dt = await _frame(dt)
			var d: Dictionary = lab.battle_renderer._nodes[h.id]
			rows.append({"dt": dt, "sim": h.pos, "drawn": d.root.position, "cam": lab.cam.position, "vel": h.vel, "zoom": lab.cam.zoom.x, "men": _walking()})
			t += dt
		_judge(n, act, rows)
		if act == "stand" and not live: await _answer(n, dt_mid)
	hold([])


## From the key to the first movement anybody can see.
func _answer(n: int, dt: float) -> void:
	var d: Dictionary = lab.battle_renderer._nodes[lab.sim.hero.id]
	var from: Vector2 = d.root.position
	var t := 0.0
	hold([KEY_D])
	while d.root.position.distance_to(from) * lab.cam.zoom.x < 1.0 and t < 1.0: t += await _frame(dt)
	if report: print("%d answers a key in %.0f ms, %.1f frames" % [n, t * 1000.0, t / dt])
	check(t < 0.07, "%d: he answers a key after %.0f ms" % [n, t * 1000.0])


func _frame(dt: float) -> float:
	if not live:
		lab._process(dt)
		return dt
	await process_frame
	return root.get_process_delta_time()


## The others who are on their way and on the screen: where each is drawn, and how fast he goes.
func _walking() -> Dictionary:
	var out := {}
	for f in lab.sim.fighters:
		if f.is_hero or not f.alive or f.extracted or f.vel.length() < 20.0: continue
		var root_of: Node2D = lab.battle_renderer._nodes[f.id].root
		if root_of.visible: out[f.id] = [root_of.position, f.vel]
	return out


## How far, on average, he is drawn from where an even walk would have taken him since the frame before (`drawn`, px of the
## map), the same for the simulation by itself and for his place on the screen (px of the screen), and the frames he goes back.
func _judge(n: int, act: String, rows: Array[Dictionary]) -> void:
	var sum := {"sim": 0.0, "drawn": 0.0, "screen": 0.0}
	var count := 0
	var back := 0
	var was_screen := Vector2.INF
	var others := 0.0
	var others_n := 0
	var others_back := 0
	for i in range(1, rows.size()):
		var a := rows[i - 1]
		var b := rows[i]
		for id: int in b.men:
			if not a.men.has(id) or (a.men[id][1] - b.men[id][1]).length() > 4.0: continue
			var went: Vector2 = b.men[id][0] - a.men[id][0]
			others += (went - b.men[id][1] * b.dt).length_squared()
			others_n += 1
			if went.dot(b.men[id][1].normalized()) < -0.5: others_back += 1     # half a pixel: what an eye can see
		if (a.vel - b.vel).length() > 2.0 or (b.vel as Vector2).length() < 20.0 and act not in ["stand", "fight"] or absf(a.zoom - b.zoom) > 0.001 or (act == "fight" and (a.sim != b.sim or i > 1 and rows[i - 2].sim != a.sim)):     # a blow is a step forward
			was_screen = Vector2.INF
			continue
		var even: Vector2 = b.vel * b.dt
		count += 1
		sum.sim += (b.sim - a.sim - even).length_squared()
		sum.drawn += (b.drawn - a.drawn - even).length_squared()
		if (b.drawn - a.drawn).dot(even) < -0.01: back += 1
		var screen: Vector2 = ((b.drawn - b.cam) - (a.drawn - a.cam)) * b.zoom
		if was_screen != Vector2.INF: sum.screen += (screen - was_screen).length_squared()
		was_screen = screen
	if others_n > 200:
		if report or live: print("%d %-6s the others: drawn %.2f px off an even walk, going back in %.1f %% of %d" % [n, act, sqrt(others / others_n), 100.0 * others_back / others_n, others_n])
		check(others_back < others_n * (0.03 if act == "fight" else 0.01), "%d, %s: others are drawn going back" % [n, act])     # in a fight they are shoved
	if count < 5: return
	var rms := func(k: String) -> float: return sqrt(sum[k] / count)
	if report or live: print("%d %-6s %3d even frames | simulation %.2f px, drawn %.2f px, on the screen %.2f px | goes back in %d frames" % [n, act, count, rms.call("sim"), rms.call("drawn"), rms.call("screen"), back])
	check(back == 0, "%d, %s: he is drawn going back in %d of %d frames" % [n, act, back, count])
	check(rms.call("drawn") < 0.25, "%d, %s: drawn %.2f px off an even walk" % [n, act, rms.call("drawn")])
	check(rms.call("screen") < 0.6, "%d, %s: shakes %.2f px on the screen" % [n, act, rms.call("screen")])
