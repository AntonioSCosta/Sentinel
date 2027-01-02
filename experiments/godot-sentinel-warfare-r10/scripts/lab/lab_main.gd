class_name LabMain
extends Node2D
## R10-A warfare lab: one large battle at a time, on the copied engine. Choose one, form up, fight it with orders or with
## Viriato's own hands, and read what became of everybody.
##   godot --path . -- [--lang=pt_PT]

const STEPS_A_FRAME := 4

var map: EaglesRoadMap
var nav: Nav2D
var sim: HybridSim
var map_renderer: MapRenderer2D
var battle_renderer: HybridRenderer
var cam: TacticalCamera2D
var scenario := {}
var paused := false
var step_us: Array[int] = []      ## what every step of the simulation cost, for the benchmark
var draw_us: Array[int] = []      ## what every frame of drawing them cost the script
var order_us := 0                 ## what the last order given by the benchmark cost
var hud: LabHud
var men_asked := 0
var _acc := 0.0
var _sync_t := 0.0
var _seen_end := false
var _box_from := Vector2.INF      ## where the left button went down, on the screen
var _line_from := Vector2.INF     ## where the right button went down, on the ground
var _moves: Array = []            ## what the line being drawn would do
var _pointer := Vector2.ZERO
var _drawn := [Vector2.INF, Vector2.INF]
var _voices: Array[AudioStreamPlayer] = []
var _last_heard := {}

const CLICK := 7.0                ## px on the screen: a shorter drag is a click


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang=") and LabText.LANGUAGES.has(a.get_slice("=", 1)): LabText.use(a.get_slice("=", 1))
	cam = TacticalCamera2D.new()
	add_child(cam)
	cam.min_zoom = 0.4
	for i in 8:
		_voices.append(AudioStreamPlayer.new())
		_voices[i].volume_db = -8.0
		add_child(_voices[i])
	hud = LabHud.new()
	add_child(hud)
	hud.setup(WarField.data().scenarios)
	hud.chosen.connect(func(id: String, men: int) -> void: open(id, men))
	hud.pressed.connect(act)
	hud.band_pressed.connect(func(k: int) -> void:
		if sim != null: sim.select_squad_key(k, Input.is_key_pressed(KEY_SHIFT)))


## Somebody chose it: the battle waits for him to form up.
func open(id: String, men: int) -> void:
	if not load_battle(id, men): return
	sim.deployment = Deployment.new(sim, {"mode": "full", "why": "planned"})
	battle_renderer.set_zone(sim.deployment)
	var line := Rect2(sim.hero.pos, Vector2.ZERO)
	for f in sim.fighters:
		if f.side == "lus": line = line.expand(f.pos)
	cam.frame(line.get_center() + Vector2(160, 0), clampf(620.0 / line.size.y, 0.55, 1.6))
	hud.play("forming", sim)


func load_battle(id: String, men: int, seed := 147) -> bool:
	_close()
	scenario = WarField.scenario(id)
	var made := WarField.build(scenario, men, seed)
	map = made.map
	nav = Nav2D.new(map)
	sim = HybridSim.new(map, nav)
	map_renderer = MapRenderer2D.new()
	map_renderer.battle_lighting = true
	add_child(map_renderer)
	move_child(map_renderer, 0)
	map_renderer.setup(map)
	battle_renderer = HybridRenderer.new()
	add_child(battle_renderer)
	move_child(battle_renderer, 1)
	sim.fx_requested.connect(battle_renderer.add_fx)
	sim.sfx_requested.connect(_hear)
	sim.order_refused.connect(func(why: String, who: String) -> void: hud.say(tr(why) if who == "" else "%s: %s" % [hud.band_name(who), tr(why)]))
	men_asked = men
	paused = false
	_seen_end = false
	_box_from = Vector2.INF
	_line_from = Vector2.INF
	_moves = []
	if not sim.start_encounter(made.encounter, HybridSim.ControlMode.MODE_A_TACTICAL, seed).ok: return false
	battle_renderer.setup(sim, map_renderer)
	cam.world_size = Vector2(map.width_px, map.height_px)
	cam.frame(made.encounter.camera_focus, made.encounter.camera_zoom)
	_acc = 0.0
	hud.fresh()
	hud.play("battle", sim)
	return true


func _close() -> void:
	if sim != null: sim.dispose()
	sim = null
	for n in [battle_renderer, map_renderer]:
		if is_instance_valid(n): n.queue_free()
	battle_renderer = null
	map_renderer = null


func _process(dt: float) -> void:
	if sim == null: return
	dt = minf(dt, 0.1)
	var go := Vector2(_held(KEY_D, KEY_RIGHT) - _held(KEY_A, KEY_LEFT), _held(KEY_S, KEY_DOWN) - _held(KEY_W, KEY_UP))
	if Input.is_key_pressed(KEY_CTRL) and not direct(): go = Vector2.ZERO      # Ctrl+A is an order
	if direct():
		var aim := cam.screen_to_world(pointer())
		sim.input_move = go
		sim.input_sprint = Input.is_key_pressed(KEY_SHIFT)
		sim.input_block = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		sim.input_aim_world = aim
		go = Vector2.ZERO
	if step_us.size() > 2000: step_us.clear()
	if draw_us.size() > 2000: draw_us.clear()
	battle_renderer.is_paused_view = paused or sim.deployment != null
	if not paused and not sim.ended and sim.deployment == null:
		_acc = minf(_acc + dt, HybridSim.FIXED_DT * STEPS_A_FRAME)
		while _acc >= HybridSim.FIXED_DT:
			var t0 := Time.get_ticks_usec()
			sim.step(HybridSim.FIXED_DT)
			step_us.append(Time.get_ticks_usec() - t0)
			_acc -= HybridSim.FIXED_DT
	battle_renderer.between = _acc if not sim.ended else 0.0
	if direct():     # after the step: the camera looks at where he is drawn in this frame, not at where he was in the last
		var him := battle_renderer.drawn_at(sim.hero)
		cam.goal_pos = cam._clamp_pos(him + (sim.input_aim_world - him).limit_length(190.0) * 0.4, cam.goal_zoom)
	cam.step(dt, go, Input.is_key_pressed(KEY_SHIFT))
	_draw_order()
	var t1 := Time.get_ticks_usec()
	var at: Array = []
	for f in sim.fighters:
		if f.alive and not f.extracted: at.append(f.pos)
	map_renderer.update_visuals(dt, at)
	battle_renderer.step_visuals(dt)
	draw_us.append(Time.get_ticks_usec() - t1)
	_sync_t -= dt
	if _sync_t <= 0.0:
		_sync_t = 0.25
		hud.sync(sim, paused)
	if not direct() and not paused and not sim.ended and sim.deployment == null: hud.play("battle", sim)     # he fell, or left the field
	if sim.ended and not _seen_end:
		_seen_end = true
		hud.roll(sim)


# ─────────────────────────── What the player does ───────────────────────────

static func _held(a: Key, b: Key) -> float:
	return 1.0 if Input.is_key_pressed(a) or Input.is_key_pressed(b) else 0.0


func pointer() -> Vector2:
	return _pointer


func _input(ev: InputEvent) -> void:
	if ev is InputEventMouse: _pointer = ev.position


## Viriato is in the player's own hands.
func direct() -> bool:
	return sim != null and not sim.ended and sim.deployment == null and sim.control_mode == HybridSim.ControlMode.MODE_B_HYBRID and sim.hero.alive and not sim.hero.extracted


func _unhandled_input(ev: InputEvent) -> void:
	if sim == null or sim.ended: return
	if ev is InputEventKey:
		if ev.pressed and not ev.echo: _key(ev)
		return
	if cam.handle_input(ev) or ev is not InputEventMouse: return
	var at := cam.screen_to_world(ev.position)
	if ev is InputEventMouseMotion:
		if _box_from != Vector2.INF: battle_renderer.set_box(true, Rect2(cam.screen_to_world(_box_from), Vector2.ZERO).expand(at))
		return
	var b := ev as InputEventMouseButton
	if direct():
		if b.button_index == MOUSE_BUTTON_LEFT and b.pressed:
			sim.input_aim_world = at
			sim.queue_hero_attack()
	elif b.button_index == MOUSE_BUTTON_LEFT:
		if b.pressed and b.double_click: _choose_kind()
		elif b.pressed: _box_from = b.position
		elif _box_from != Vector2.INF:
			_choose(Rect2(cam.screen_to_world(_box_from), Vector2.ZERO).expand(at), _box_from.distance_to(b.position) < CLICK, b.shift_pressed)
			_box_from = Vector2.INF
			battle_renderer.set_box(false, Rect2())
	elif b.button_index == MOUSE_BUTTON_RIGHT:
		if b.pressed: _line_from = at
		elif _line_from != Vector2.INF:
			if _moves.is_empty(): _send(at)
			else: _line_up()
			_line_from = Vector2.INF
			_drop_line()


func _bands() -> Array:
	return sim.deployment.bands() if sim.deployment != null else ([sim.hero_squad] as Array) + sim.lus_squads


## The bands with a man inside the box, or the one with a man under the pointer.
func _choose(box: Rect2, click: bool, more: bool) -> void:
	var hit := []
	if click:
		var best := 30.0
		for q in _bands():
			for m in q.alive_members():
				var d: float = (m.pos - Vector2(0, 12)).distance_to(box.position)
				if d < best:
					best = d
					hit = [q]
	else:
		hit = _bands().filter(func(q): return q.alive_members().any(func(m): return box.has_point(m.pos)))
	for q in _bands(): q.selected = (q.selected and more) != (q in hit) if click else q in hit or (more and q.selected)


## A second click on a band takes every band of its kind.
func _choose_kind() -> void:
	var kinds := _bands().filter(func(q): return q.selected).map(func(q): return q.role)
	for q in _bands(): q.selected = q.role in kinds and q.alive_count() > 0


## A right click: in the battle the bands go there or at the enemy under the pointer; forming up, they stand there side by side.
func _send(at: Vector2) -> void:
	var who := sim.selected_squads()
	if sim.deployment != null:
		who.assign(sim.deployment.chosen())
		if who.is_empty(): hud.say("No band selected.")
		else: _place(sim.deployment.abreast(who, at, who[0].heading) if who.size() > 1 else [sim.deployment.move(who[0], {"at": at})])
	elif sim.roman_squad_at(at) != null: sim.cmd_attack_area(who, at)
	else: sim.cmd_move(who, at)


func _place(moves: Array) -> void:
	var why := "There is no room for that here." if moves.is_empty() else sim.deployment.problem(moves)
	if why != "": hud.say(why)
	else: sim.deployment.place(moves)


## While the right button is held: where everybody would stand, from there to here.
func _draw_order() -> void:
	if _line_from == Vector2.INF: return
	var to := cam.screen_to_world(pointer())
	if _line_from.distance_to(to) * cam.zoom.x < CLICK * 3.0:
		if not _moves.is_empty(): _drop_line()
		return
	if _drawn == [_line_from, to]: return
	_drawn = [_line_from, to]
	var who: Array = sim.deployment.chosen() if sim.deployment != null else sim.selected_squads()
	if who.is_empty():
		hud.say("No band selected.")
		_line_from = Vector2.INF
		return
	_moves = sim.line_up(who, _line_from, to) if _faces_them(_line_from, to) != Input.is_key_pressed(KEY_CTRL) else sim.line_up(who, to, _line_from)
	var why := sim.deployment.problem(_moves) if sim.deployment != null else ""
	var shown: Array[Dictionary] = []
	# Together they do not fit: the bands that cannot stand there even alone are shown in red, or all of them when it is their sum.
	var bad := _moves.filter(func(m): return why != "" and sim.deployment.problem([m], who) != "")
	for m in _moves:
		var ok: bool = why == "" or not bad.is_empty() and m not in bad if sim.deployment != null else sim.nav.validate_destination(m.squad.centroid(), m.at).valid
		shown.append({"squad": m.squad, "origin": m.squad.centroid(), "path": PackedVector2Array(), "anchor": m.at, "heading": m.heading, "slots": m.slots, "files": sim.files_of(m.slots.size(), m.form, m.files), "valid": ok, "problem": tr(why) if m == (_moves[0] if bad.is_empty() else bad[0]) else ""})
	battle_renderer.set_preview(shown)


## Whether a line drawn from a to b looks at the enemy (its men stand with their left at a).
func _faces_them(a: Vector2, b: Vector2) -> bool:
	var sum := Vector2.ZERO
	var n := 0
	for f in sim.fighters:
		if f.side == "rom" and f.alive and not f.extracted:
			sum += f.pos
			n += 1
	return n == 0 or (b - a).orthogonal().dot(sum / n - (a + b) * 0.5) >= 0.0


func _line_up() -> void:
	if sim.deployment != null: _place(_moves)
	else: sim.cmd_line_up(_moves)


func _drop_line() -> void:
	_moves = []
	_drawn = [Vector2.INF, Vector2.INF]
	battle_renderer.set_preview([] as Array[Dictionary])


func _key(ev: InputEventKey) -> void:
	var k := ev.keycode
	if k == KEY_A and ev.ctrl_pressed and not direct(): return sim_select_all()
	if k >= KEY_1 and k <= KEY_9: return sim.select_squad_key(k - KEY_0, ev.shift_pressed)
	var at := cam.screen_to_world(pointer())
	if direct():
		match k:
			KEY_F: return sim.queue_hero_throw()
			KEY_CTRL: return sim.queue_hero_dodge()
	match k:
		KEY_0: if not direct(): sim.select_squad_key(0, ev.shift_pressed)
		KEY_Q: act("turn_left")
		KEY_E: act("turn_right")
		KEY_ENTER, KEY_KP_ENTER: act("begin")
		KEY_SPACE: act("pause")
		KEY_B: act("viriato")
		KEY_C: act("attack")
		KEY_V: act("hold")
		KEY_Z: act("follow")
		KEY_R: act("retreat")
		KEY_X: if sim.deployment == null: sim.cmd_move(sim.selected_squads(), at)
		KEY_MINUS, KEY_KP_SUBTRACT: act("narrower")
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD: act("wider")
		KEY_TAB: act("form:next")


func sim_select_all() -> void:
	for q in _bands(): q.selected = q.alive_count() > 0


## Every button and key that is not a place on the ground.
func act(what: String) -> void:
	if what.begins_with("lang:"):
		LabText.use(what.get_slice(":", 1))
		return hud.setup(hud.scenarios)
	match what:
		"menu":
			_close()
			return hud.menu()
		"again": return open(scenario.id, men_asked)
	if sim == null or sim.ended: return
	if what == "leave":
		if sim.deployment != null: return act("menu")
		_drop_line()
		return sim._finish("BROKEN OFF", "You called it off.")
	var dep := sim.deployment
	var who: Array = dep.chosen() if dep != null else sim.selected_squads()
	if dep != null:
		if what.begins_with("order:"): return _place(dep.drawn_up(what.get_slice(":", 1)))
		match what:
			"reset": return dep.reset()
			"begin":
				_line_from = Vector2.INF
				_drop_line()
				battle_renderer.set_zone(null)
				dep.begin()
				return hud.play("battle", sim)
	else:
		match what:
			"pause":
				paused = not paused
				return
			"viriato":
				if not sim.hero.alive and not direct(): return
				_line_from = Vector2.INF
				_drop_line()
				paused = false
				sim.set_control_mode(HybridSim.ControlMode.MODE_A_TACTICAL if direct() else HybridSim.ControlMode.MODE_B_HYBRID)
				if direct(): cam.goal_zoom = maxf(cam.goal_zoom, 1.7)
				return hud.play("viriato" if direct() else "battle", sim)
			"attack": sim.cmd_attack_nearest(who)
			"hold": sim.cmd_hold(who)
			"follow": sim.cmd_follow_hero(who)
			"retreat":
				if who.is_empty(): hud.say("No band selected.")
				sim.cmd_retreat(who)
	if what not in ["narrower", "wider", "turn_left", "turn_right"] and not what.begins_with("form:"): return
	if who.is_empty(): return hud.say("No band selected.")
	var by: int = {"narrower": -1, "wider": 1}.get(what, 0) * maxi(1, who.map(func(q): return q.alive_count()).max() / 20)
	var form := -1
	if what == "form:next": form = (who[0].formation + 1) % 3
	elif what.begins_with("form:"): form = int(what.get_slice(":", 1))
	if dep != null:
		if form >= 0: _place(dep.reformed(who, form))
		elif by != 0: _place(dep.widened(who, by))
		else: _place(dep.turned(who, -PI / 12.0 if what == "turn_left" else PI / 12.0))
	elif form >= 0:
		for q in who:
			q.formation = form
			q.files = 0
	elif by != 0: sim.cmd_widen(who, by)
	else: for q in who: sim.cmd_face([q], q.centroid() + Vector2.from_angle(q.heading + (-PI / 12.0 if what == "turn_left" else PI / 12.0)) * 100.0)


func _hear(kind: String, _at: Vector2) -> void:
	var path := "res://assets/audio/%s.wav" % kind
	var now := Time.get_ticks_msec()
	if now - int(_last_heard.get(kind, -1000)) < 55 or not ResourceLoader.exists(path): return
	_last_heard[kind] = now
	var free := _voices.filter(func(v): return not v.playing)
	if free.is_empty(): return
	free[0].stream = load(path)
	free[0].play()
