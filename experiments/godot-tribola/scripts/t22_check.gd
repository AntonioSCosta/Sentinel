class_name T22Check
extends RefCounted
## T2.2 evidence (run with `-- --t22check=<dir>`, in a window for the screenshots, or --headless for the checks only).
## Drives the real input path (the key handler, the controller's input fields) through three scenes and writes
## `t22.json`: Viriato's wind (running, blows, the three tiers), the javelins (aim along a direction, cancel, two
## throws, no third), and the bands' walk and run (X, Shift, a prepared run kept for later, wind running out).
## Each check is {name, pass, detail}; the screenshots are the ones a person would look at.

var main: Node
var m: Match
var dir := ""
var checks: Array = []

func _check(name: String, ok: bool, detail := "") -> void:
	checks.append({"name": name, "pass": ok, "detail": detail})
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, detail])

func _frames(n: int) -> void:
	for i in n: await main.get_tree().process_frame

func _shot(name: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await _frames(3)
	main._save_screenshot(dir.path_join(name + ".jpg"))

func _key(code: int, shift := false) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code; ev.pressed = true; ev.shift_pressed = shift
	main._t1_input(ev)

func _wait_time(sec: float) -> void:
	var t0 := m.time
	while m.time - t0 < sec: await main.get_tree().process_frame

func run(p_main: Node, p_dir: String) -> void:
	main = p_main; dir = p_dir
	DirAccess.make_dir_recursive_absolute(dir)
	m = main.match_node
	m.place_squad(m.lus[0], Vector2(30.0, main.valley.road_z(30.0) + 11.0))
	await _frames(10)
	m.begin_battle()
	main._set_speed(1.0)
	await _frames(5)
	await _stamina()
	await _javelins()
	await _gaits()
	var f := FileAccess.open(dir.path_join("t22.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"checks": checks, "stats": main.pc.stats}, "  ")); f.close()
	var bad := 0
	for c in checks:
		if not c["pass"]: bad += 1
	print("t22check done: %d checks, %d failed" % [checks.size(), bad])
	main.get_tree().quit()

# ───────────────────────── Viriato's wind ─────────────────────────

func _stamina() -> void:
	var hero: Agent = main._hero()
	main._toggle_third()
	main.tp.scripted = true
	var pc: PlayerController = main.pc
	main.tp.yaw = PI / 2.0
	await _frames(5)
	_check("third person entered", main._third and main.tp.active and pc.agent == hero)
	# run until the wind is gone
	pc.move = Vector2(1, 0); pc.run = true; main._bot_run = true
	var t0 := m.time
	var low_t := -1.0
	var shot_low := false
	var speed_run := 0.0
	while not pc.exhausted and m.time - t0 < 25.0:
		await main.get_tree().process_frame
		speed_run = maxf(speed_run, hero.speed_now)
		if pc.tier() == 1 and not shot_low:
			shot_low = true; low_t = m.time - t0
			await _shot("stamina-low")
	var t_exh := m.time - t0
	_check("running drains the wind and ends exhausted", pc.exhausted and t_exh > 6.0 and t_exh < 16.0, "exhausted after %.1f s, top speed %.1f m/s, low tier at %.1f s" % [t_exh, speed_run, low_t])
	await _wait_time(0.6)
	_check("exhausted: running is refused (walks on)", not hero.running and hero.speed_now < 3.6, "speed %.1f m/s while holding Shift" % hero.speed_now)
	_check("exhausted: HUD tier says so", pc.tier() == 2)
	await _shot("stamina-exhausted")
	# stop and recover
	pc.move = Vector2.ZERO; pc.run = false; main._bot_run = false
	var r0 := m.time
	while pc.exhausted and m.time - r0 < 10.0: await main.get_tree().process_frame
	var t_back := m.time - r0
	_check("exhaustion ends in a couple of seconds at rest", not pc.exhausted and t_back > 0.8 and t_back < 3.5, "%.1f s to run again" % t_back)
	while pc.stamina < 99.0 and m.time - r0 < 12.0: await main.get_tree().process_frame
	_check("wind comes back in a few seconds", pc.stamina >= 99.0 and m.time - r0 < 8.0, "full after %.1f s" % (m.time - r0))
	# blows: plain blows stay available when exhausted; charging does not
	pc.stamina = 0.0; pc.exhausted = true
	var sw0: int = pc.stats["swings"]
	pc.attack_down = true
	var max_charge := 0.0
	var t1 := m.time
	while m.time - t1 < 1.3:
		await main.get_tree().process_frame
		max_charge = maxf(max_charge, pc.charge)
		pc.stamina = minf(pc.stamina, 5.0)   # hold him exhausted for the whole test
		pc.exhausted = true
	pc.attack_down = false
	await _wait_time(0.8)
	_check("exhausted: a plain blow still comes out", int(pc.stats["swings"]) > sw0, "%d blow(s) in 1.3 s held" % (int(pc.stats["swings"]) - sw0))
	_check("exhausted: a blow cannot be charged", max_charge < 0.05, "charge reached %.2f" % max_charge)
	# low wind: the gap before the next blow grows, nothing else changes
	pc.stamina = 8.0; pc.exhausted = false
	pc.attack_down = true
	await _frames(3)
	pc.attack_down = false
	while pc.state != PlayerController.S.FREE: await main.get_tree().process_frame
	_check("low wind: next blow waits a little", pc._gap_t > 0.05 and pc._gap_t <= PlayerController.LOW_GAP, "gap %.2f s" % pc._gap_t)
	pc.stamina = 90.0; pc._gap_t = 0.0
	pc.attack_down = true
	await _frames(3)
	pc.attack_down = false
	while pc.state != PlayerController.S.FREE: await main.get_tree().process_frame
	_check("high wind: no extra wait", pc._gap_t <= 0.0, "gap %.2f" % pc._gap_t)
	# the guard still breaks as before
	pc.stamina = 5.0; pc.exhausted = false; pc.block_down = true
	await _frames(5)
	var gb0: int = pc.stats["guard_breaks"]
	var foe := _nearest_rom(hero.position)
	hero.position = foe.position + Vector3(2.0, 0, 0)
	hero.yaw = -PI / 2.0
	hero.blocking = true
	pc.block_t = 1.0
	pc.receive(foe, 20.0)
	pc.block_down = false
	_check("guard break kept: a block on empty wind breaks the guard", int(pc.stats["guard_breaks"]) == gb0 + 1, "guard breaks %d" % int(pc.stats["guard_breaks"]))
	pc.stamina = 100.0; pc.exhausted = false
	await _wait_time(1.2)

# ───────────────────────── javelins ─────────────────────────

func _nearest_rom(from: Vector3, skip: Agent = null) -> Agent:
	var best: Agent = null
	var bd := 1e9
	for a in m.agents:
		if a.side != "rom" or not a.alive or a.gone or a == skip: continue
		var d := a.position.distance_to(from)
		if d < bd: bd = d; best = a
	return best

func _rom_near(p: Vector3) -> Agent:
	var best: Agent = null
	var bd := 1e9
	for a in m.agents:
		if a.side != "rom" or not a.alive or a.gone: continue
		var d := a.position.distance_to(p + Vector3(0, -1.2, 0))
		if d < bd: bd = d; best = a
	return best

## Sweeps the camera pitch like a player moving the mouse, and keeps the one whose aim ray lands nearest a man's
## chest (the first man in the way takes it, as it would a javelin).
func _aim_at(t: Agent) -> float:
	var tp: ThirdPerson = main.tp
	var best := 1e9
	var best_p: float = tp.pitch
	var h: Agent = main._hero()
	tp.yaw = atan2(t.position.x - h.position.x, t.position.z - h.position.z)   # facing him, as a player would
	var p := -0.45
	while p <= 0.85:
		tp.pitch = p
		await main.get_tree().process_frame
		var ap := Javelin.aim_point(main.cam, m, main._hero())
		var d := ap.distance_to(_rom_near(ap).position + Vector3(0, 1.2, 0))
		if d < best: best = d; best_p = p
		p += 0.02
	tp.pitch = best_p
	await _frames(3)
	return best

func _javelins() -> void:
	var hero: Agent = main._hero()
	var pc: PlayerController = main.pc
	var tp: ThirdPerson = main.tp
	var t := _nearest_rom(hero.position)
	for a in m.agents:
		if a.side == "rom": a.walk_speed = 0.0; a.run_speed = 0.0   # standing targets, so a miss is the aim's and not the walk's
	var gx := t.position.x + 24.0
	var gz: float = main.valley.road_z(gx)
	hero.position = Vector3(gx, main.terrain.height_at(gx, gz), gz)
	tp.yaw = -PI / 2.0
	pc.move = Vector2.ZERO; pc.run = false
	await _frames(15)
	_check("starts with two javelins", pc.jav == 2 and hero.kit.has("javelin"), "jav=%d" % pc.jav)
	_check("sword in hand, javelin not shown", hero.wield == "sword")
	_key(KEY_Q)
	await _frames(3)
	_check("Q: javelin in hand, aiming", pc.aiming and hero.wield == "javelin" and not (hero.kit["sword"] as Node3D).visible)
	var miss := await _aim_at(t)
	_check("the aim ray follows the camera (lands on the target)", miss < 1.0, "%.2f m off the chest" % miss)
	await _shot("javelin-aim")
	pc.block_down = true
	await _frames(3)
	pc.block_down = false
	_check("right button: back to sword and shield", not pc.aiming and hero.wield == "sword" and pc.jav == 2)
	_key(KEY_Q)
	await _frames(3)
	await _aim_at(t)
	var aimed := _rom_near(pc.aim_point)
	var aim_pt := pc.aim_point
	var last_j := Vector3.INF
	var aim_err := (aim_pt - (aimed.position + Vector3(0, 1.2, 0))).length()
	var hp_before := {}
	for a in m.agents:
		if a.side == "rom": hp_before[a] = a.hp
	var hp0 := aimed.hp
	var hits0: int = int(m.stats.get("jav_hits", 0))
	pc.attack_down = true
	await _frames(2)
	pc.attack_down = false
	var seen_flight := false
	var t0 := m.time
	var released_t := -1.0
	var wield_at_release := "?"
	while m.time - t0 < 2.5:
		await main.get_tree().process_frame
		if released_t < 0.0 and pc.jav == 1:
			released_t = m.time - t0
			wield_at_release = hero.wield
		if m.javelins.size() > 0: last_j = (m.javelins[0] as Node3D).position
		if not seen_flight and m.javelins.size() > 0:
			seen_flight = true
			await _frames(6)
			await _shot("javelin-flight")
		if int(m.stats.get("jav_hits", 0)) > hits0 and m.javelins.is_empty(): break
	await _shot("javelin-impact")
	_check("left button throws: one javelin gone, released mid-clip", pc.jav == 1 and released_t > 0.3 and released_t < 0.8, "released %.2f s into the throw" % released_t)
	_check("javelin leaves the hand at release", wield_at_release == "", "wield at release: '%s'" % wield_at_release)
		# the hand is lower than the camera, so in a packed column the javelin can take the man just in front: still the aim's neighbourhood
	var hurt_near := false
	for a in hp_before:
		if (a.hp < hp_before[a] or not a.alive) and a.position.distance_to(aim_pt) < 3.0: hurt_near = true
	_check("the javelin hit a Roman at the aim point (within 3 m)", int(m.stats.get("jav_hits", 0)) > hits0 and hurt_near, "hp %.0f -> %.0f; aim point %.2f m from chest, last flight pos %.2f m from aim point, hits %d" % [hp0, aimed.hp, aim_err, last_j.distance_to(aim_pt) if last_j != Vector3.INF else -1.0, int(m.stats.get("jav_hits", 0)) - hits0])
	await _wait_time(1.2)
	_check("back to the sword after the throw", hero.wield == "sword" and not pc.aiming and pc.state == PlayerController.S.FREE, "wield '%s'" % hero.wield)
	# second throw at another man, aimed along the direction only
	var t2 := _nearest_rom(hero.position, t)
	t2.walk_speed = 0.0; t2.run_speed = 0.0
	var gx2 := t2.position.x + 20.0
	var gz2: float = main.valley.road_z(gx2)
	hero.position = Vector3(gx2, main.terrain.height_at(gx2, gz2), gz2)
	await _frames(10)
	_key(KEY_Q)
	await _frames(3)
	await _aim_at(t2)
	pc.attack_down = true
	await _frames(2)
	pc.attack_down = false
	await _wait_time(1.6)
	_check("second throw leaves none", pc.jav == 0, "jav=%d, thrown %d" % [pc.jav, int(pc.stats["javelins"])])
	_key(KEY_Q)
	await _frames(3)
	_check("no third javelin: Q does nothing", not pc.aiming and hero.wield == "sword")
	await _shot("javelin-after")
	main._leave_third()
	await _frames(5)

# ───────────────────────── walk and run of the bands ─────────────────────────

func _gaits() -> void:
	var hud: Hud = main.hud
	var ursos: Squad = m.lus[1]
	var funds: Squad = m.lus[2]
	main.selected = ursos
	_check("bands start on Walk", not ursos.gait_run and not funds.gait_run)
	_key(KEY_X)
	await _wait_time(0.5)
	_check("X toggles the selected band to Run", ursos.gait_run and not funds.gait_run)
	_check("the card says RUN", (hud.cards[ursos]["gait"] as Label).text == "RUN", (hud.cards[ursos]["gait"] as Label).text)
	main.rig.frame(ursos.centroid().x, ursos.centroid().y, 60.0, 0.9, 0.85)
	await _shot("gait-card-run")
	_key(KEY_X)
	_check("X again: back to Walk", not ursos.gait_run)
	_key(KEY_X)
	# a run order at the band's gait: the wind drains, runs out, and the band walks on (the Lobos: open ground)
	var runner: Squad = m.lus[0]
	runner.gait_run = true
	var from := runner.centroid()
	var tx := from.x + 150.0 if from.x < 100.0 else from.x - 150.0
	var to := Vector2(tx, main.valley.road_z(tx))
	m.order_move(runner, to, runner.wants_run(false))
	await _frames(5)
	_check("run order: the band runs", runner.running and runner.order == "move")
	var any_noisy := false
	for a in runner.alive_members():
		if a.running: any_noisy = true
	_check("running keeps its noise (men flagged as running)", any_noisy)
	var t0 := m.time
	while not runner.winded and m.time - t0 < 40.0:
		await main.get_tree().process_frame
	var t_wind := m.time - t0
	_check("a running band loses its wind and drops to a walk", runner.winded and not runner.running, "winded after %.1f s, wind %.0f" % [t_wind, runner.breath])
	main.selected = runner
	await _wait_time(0.5)
	await _shot("gait-winded")
	_check("the card says out of breath", ((hud.cards[runner]["state"] as Label).text as String).contains("out of breath"), (hud.cards[runner]["state"] as Label).text)
	m.order_move(runner, to, runner.wants_run(true))
	await _frames(3)
	_check("winded: a run order is refused (walks)", not runner.running)
	m.order_move(runner, runner.centroid(), false)
	var r0 := m.time
	while runner.winded and m.time - r0 < 25.0: await main.get_tree().process_frame
	_check("wind returns while resting", not runner.winded and m.time - r0 > 1.0, "%.1f s" % (m.time - r0))
	# prepared on the map, carried out later as Viriato: the intention is kept
	var p := Vector2(funds.centroid().x + 30.0, main.valley.road_z(funds.centroid().x + 30.0))
	funds.winded = false; funds.breath = 100.0
	m.prepare(funds, "move", p, funds.wants_run(true))   # Ctrl + Shift + right click on the map
	_check("prepared run is described as a run", m.prepared_text(funds) == "run there", m.prepared_text(funds))
	main._toggle_third()
	await _frames(3)
	main._band_now(funds, false)   # key 3 as Viriato, no Shift
	await _frames(3)
	_check("prepared run kept: the plain key runs it", funds.running and funds.order == "move")
	ursos.winded = false; ursos.breath = 100.0
	m.prepare(ursos, "move", p, false)   # prepared as a walk
	main._band_now(ursos, false)
	await _frames(3)
	_check("prepared walk kept: the plain key walks it", not ursos.running and ursos.order == "move")
	m.prepare(ursos, "move", p, false)
	main._band_now(ursos, true)   # Shift + key
	await _frames(3)
	_check("Shift + key turns a prepared walk into a run", ursos.running)
	main._leave_third()
	await _frames(3)
