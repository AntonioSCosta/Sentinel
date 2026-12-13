extends Node
## DIAGNOSTIC STAGE (not gameplay): the four approved soldiers side by side on the road of the real game, built by the
## real UnitFactory (main.body_factory), driven through the same facade clips Agent plays. Nothing here ships in a match.
##   godot --path . res://character_integration/lineup.tscn -- --scenario=lh_duel_1v1
## The scenario only gives main.tscn a quiet 1v1 to boot with; its two soldiers are hidden.
## Keys: 8 estocada do Lusitanian Heavy, original e refinada lado a lado  9 morte de todos  Z X C V B N morte de um só (pela ordem da fila)
## Keys: 1 repouso  2 guarda  3 marcha  4 corrida  5 ataques  6 bloqueio  7 sequência automática (por defeito)
##       A/D roda  W/S aproxima, afasta  L nomes  F fill-light on/off  Esc fecha.

const SPECS := [  # side, role, outfit, label
	["lus", "warrior", "espadeiro", "Lusitanian Light M4.2E.3"],
	["lus", "warrior", "guerreiro_pesado", "Lusitanian Heavy V1.5"],
	["rom", "legionary", "legionario", "Roman Heavy V2"],
	["rom", "velite", "velite", "Roman Light V1.1"],
	["lus", "warrior", "guerreiro_pesado", "LH V1.5 · estocada original"],
	["lus", "warrior", "guerreiro_pesado", "LH V1.5 · estocada refinada"]]
## A strike's facade clip is time-scaled to the archetype's total_s, as PresentationBridge._play_scaled does in a
## match (data/combat-timings.json: lusitanian_heavy spear 0.95 s). Played unscaled,
## the LH clip ran at 0.62x or 2.2x of its combat speed.
const STRIKE_TOTAL := {1: 0.95, 4: 0.95, 5: 0.95}
const ORIGINAL_THRUST := 4  # index in SPECS of the Lusitanian Heavy that keeps the cooked clips' own clock
const SPACING := 1.5
## [label, facade clip list (played in turn), ground speed m/s]
const MODES := {
	"repouso": [["Idle"], 0.0], "guarda": [["Idle_Shield"], 0.0], "marcha": [["Walk"], 1.47], "corrida": [["Jog_Fwd"], 4.6],
	"ataques": [["Sword_Idle", "Sword_Regular_A", "Sword_Regular_B", "Sword_Attack"], 0.0], "bloqueio": [["Idle_Shield", "Shield_OneShot", "Sword_Block"], 0.0],
	"estocada": [["Sword_Idle", "Sword_Regular_A"], 0.0], "morte": [["Idle_Shield", "Death01"], 0.0]}
const AUTO := ["repouso", "guarda", "marcha", "corrida", "guarda", "ataques", "bloqueio", "estocada"]
const AUTO_S := 4.5

var main: Node
var movers: Array[Node3D] = []
var bodies: Array[Node3D] = []
var labels: Array[Label3D] = []
var fill: DirectionalLight3D
var mode := "repouso"
var auto := true
var auto_i := 0
var t_mode := 0.0
var t_clip := 0.0
var clip_i := 0
var x := 160.0
var yaw_off := 0.55
var dist := 7.2
var cam_focus := Vector3.ZERO
var focus_i := -1  # the soldier a single death test frames (-1: the row)


class Mover extends Node3D:
	var speed_now := 0.0


func _ready() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	_setup.call_deferred()


func _setup() -> void:
	for f in 6:
		await get_tree().process_frame
	main.shell.set_automated(true)
	main.set_paused(false)
	main.hud.visible = false
	main.hud_perf.visible = false
	if main.hud_mode != null: main.hud_mode.visible = false
	main.indicators = false
	main.troops.set_xray(false)
	main._cam_lock = true
	var m: Match = main.match_node
	m.set_process(false)
	for a in m.agents: a.visible = false
	for i in SPECS.size():
		var s: Array = SPECS[i]
		var mv := Mover.new()
		main.add_child(mv)
		var lb := Label3D.new()
		lb.text = s[3]; lb.font_size = 32; lb.pixel_size = 0.003; lb.position = Vector3(0, 2.15, 0)
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED; lb.no_depth_test = true; lb.modulate = Color(1, 0.95, 0.8)
		mv.add_child(lb)
		movers.append(mv); bodies.append(null); labels.append(lb)
		_spawn(i)
		var fb = bodies[i].get_meta("fallback") if bodies[i].has_meta("fallback") else null
		print("LINEUP | %s | fallback=%s" % [s[3], fb])
	# A fill light for the close look only: the battle's own lighting is left untouched.
	fill = DirectionalLight3D.new()
	fill.light_energy = 0.9; fill.shadow_enabled = false; fill.light_color = Color(1, 0.96, 0.9)
	main.add_child(fill)
	_place(0.0)
	set_process(true)


## (Re)builds soldier i through the real factory: a dead body stays dead, so every death test starts from a new one.
func _spawn(i: int) -> void:
	if bodies[i] != null:
		bodies[i].queue_free()
	var s: Array = SPECS[i]
	var body: Node3D = main.body_factory.make(s[0], s[1], s[2], 0)
	movers[i].add_child(body)
	bodies[i] = body
	if i == ORIGINAL_THRUST:
		body.refined_attack = false


## Only `who` dies (-1: everyone); the others stand in guard. A fresh body each time.
func _die(who: int) -> void:
	for i in bodies.size():
		_spawn(i)
	await get_tree().process_frame
	var kill: Array = range(bodies.size()) if who < 0 else [who]
	focus_i = who
	for i in movers.size():
		movers[i].visible = who < 0 or i == who  # a single death is shown alone, nobody in front of it
	for i in bodies.size():
		var an := bodies[i].get_node("Anim") as AnimationPlayer
		an.play("Death01" if i in kill else "Idle_Shield")
	mode = "morte"; t_mode = 0.0; clip_i = 99; t_clip = 0.0


func _road_dir() -> Vector2:
	return Vector2(1.0, main.valley.road_z(x + 0.5) - main.valley.road_z(x - 0.5)).normalized()


func _place(dt: float) -> void:
	var v: Valley = main.valley
	var dir := _road_dir()
	var spd: float = MODES[mode][1]
	x += dir.x * spd * dt
	if x > 235.0: x = 120.0
	var c := Vector3(x, 0, v.road_z(x))
	var right := Vector3(dir.y, 0, -dir.x)  # perpendicular to the road, in the ground plane
	var mid := (SPECS.size() - 1) * 0.5
	for i in movers.size():
		var p := c + right * ((i - mid) * SPACING)
		p.y = main.terrain.height_at(p.x, p.z)
		movers[i].position = p
		movers[i].rotation.y = atan2(dir.x, dir.y)
		movers[i].speed_now = spd
	cam_focus = Vector3(c.x, main.terrain.height_at(c.x, c.z) + 1.0, c.z)
	var view := yaw_off
	if mode == "estocada":  # the two LH, from their spear side, three-quarters: the thrust is not behind the caetra
		cam_focus = (movers[ORIGINAL_THRUST].position + movers[ORIGINAL_THRUST + 1].position) * 0.5 + Vector3(0, 1.1, 0)
		view = yaw_off + 0.3
	elif mode == "morte" and focus_i >= 0:
		cam_focus = movers[focus_i].position + Vector3(0, 0.7, 0)
		view = yaw_off + 0.75
	var yaw := atan2(dir.x, dir.y) + view  # in front of the row, a little off-axis
	var eye := cam_focus + Vector3(sin(yaw), 0.0, cos(yaw)) * dist
	eye.y = cam_focus.y + (0.9 if mode == "estocada" else 0.5)
	var cam: Camera3D = main.cam
	cam.global_position = eye
	cam.look_at(cam_focus + Vector3(0, 0.1, 0), Vector3.UP)
	fill.global_rotation = Vector3(deg_to_rad(-30), yaw + PI, 0)  # shines from the camera towards the row


func _set_mode(n: String) -> void:
	mode = n; t_mode = 0.0; clip_i = 0; t_clip = 99.0


func _process(dt: float) -> void:
	if movers.is_empty(): return
	t_mode += dt; t_clip += dt
	if mode == "morte" and t_mode > 5.5 and not auto:
		for i in bodies.size():
			_spawn(i)
			movers[i].visible = true
		_set_mode("guarda")
	if auto and t_mode > AUTO_S:
		auto_i = (auto_i + 1) % AUTO.size()
		_set_mode(AUTO[auto_i])
	var clips: Array = MODES[mode][0]
	var hold := 1.5 if clips.size() > 1 else 99.0
	if mode == "estocada": hold = 1.9
	if mode == "morte": hold = 99.0
	if t_clip >= hold:
		t_clip = 0.0
		var clip: String = clips[clip_i % clips.size()]
		clip_i += 1
		for bi in bodies.size():
			var an := bodies[bi].get_node("Anim") as AnimationPlayer
			if an.has_animation(clip):
				var shown := clip
				if mode == "estocada" and bi < ORIGINAL_THRUST and clip != "Sword_Idle":
					shown = "Idle_Shield"  # only the two LH being compared strike
				an.play(shown)
				an.speed_scale = 1.0
				if shown in ["Sword_Attack", "Sword_Regular_A", "Sword_Regular_B"] and STRIKE_TOTAL.has(bi):
					an.speed_scale = an.get_animation(shown).length / float(STRIKE_TOTAL[bi])
				if shown != "Death01" and an.get_animation(shown).loop_mode == Animation.LOOP_NONE:
					an.queue("Idle_Shield")  # as Agent: a fighter returns to the guard clip after a one-shot
	_place(dt)


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		var k := (ev as InputEventKey).keycode
		var names := ["repouso", "guarda", "marcha", "corrida", "ataques", "bloqueio"]
		if k >= KEY_1 and k <= KEY_6:
			auto = false; _set_mode(names[k - KEY_1])
		elif k == KEY_7: auto = true
		elif k == KEY_8: auto = false; _set_mode("estocada")
		elif k == KEY_9: auto = false; _die(-1)
		elif k in [KEY_Z, KEY_X, KEY_C, KEY_V, KEY_B, KEY_N]:
			auto = false; _die([KEY_Z, KEY_X, KEY_C, KEY_V, KEY_B, KEY_N].find(k))
		elif k == KEY_L:
			for l in labels: l.visible = not l.visible
		elif k == KEY_F: fill.visible = not fill.visible
		elif k == KEY_ESCAPE: get_tree().quit()
	if ev is InputEventMouseButton and ev.pressed:
		var b := (ev as InputEventMouseButton).button_index
		if b == MOUSE_BUTTON_WHEEL_UP: dist = maxf(3.0, dist - 0.3)
		elif b == MOUSE_BUTTON_WHEEL_DOWN: dist = minf(12.0, dist + 0.3)


func _physics_process(dt: float) -> void:
	if Input.is_key_pressed(KEY_A): yaw_off -= dt * 1.2
	if Input.is_key_pressed(KEY_D): yaw_off += dt * 1.2
	if Input.is_key_pressed(KEY_W): dist = maxf(2.0, dist - dt * 3.0)
	if Input.is_key_pressed(KEY_S): dist = minf(12.0, dist + dt * 3.0)
