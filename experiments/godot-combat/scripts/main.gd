class_name Main
extends Node3D
## Combat lab: arena + one controllable Lusitanian warrior vs one Roman with basic AI, third-person camera, HUD.
## Controls: WASD move, Shift run, mouse look; LMB attack (flick the mouse as you press: up = thrust, down = overhead,
## left/right = slashes; hold to charge), RMB block (flick to choose the guard), or J/K with the arrow keys.
## R restart, Esc free the mouse, T toggle block assist, F1 help.

const FLICK_WINDOW := 0.22
const FLICK_MIN := 5.0

var player: Fighter
var enemy: Fighter
var brain: AiBrain
var cam_yaw := 0.0
var cam_pitch := -0.18
var cam: Camera3D
var arm: SpringArm3D
var hud: Label
var bars := {}
var message: Label
var flicks: Array = []          # [time, Vector2]
var last_dir: StringName = &"right"
var assist := false
var _atk_prev := false
var _blk_prev := false
var _clock := 0.0
var _dir_hold: StringName = &"right"
var _blk_dir: StringName = &"up"
var seed_value := 1
var over := false

func _ready() -> void:
	Arena.build(self)
	_spawn()
	_build_camera()
	_build_hud()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if DisplayServer.get_name() != "headless" and not _arg("free") else Input.MOUSE_MODE_VISIBLE
	var a := _arg("seed")
	if a != "": seed_value = int(a)

static func arg_of(name: String) -> String:
	return _arg(name)

static func _arg(name: String) -> String:
	for s in OS.get_cmdline_user_args():
		if s.begins_with(name + "="): return s.substr(name.length() + 1)
		if s == name: return "1"
	return ""

func _spawn() -> void:
	if player: player.queue_free()
	if enemy: enemy.queue_free()
	over = false
	player = Fighter.new(); player.name = "Lusitanian"; add_child(player); player.global_position = Vector3(0, 0, -3.0); player.yaw = 0.0
	enemy = Fighter.new(); enemy.name = "Roman"; add_child(enemy); enemy.global_position = Vector3(0, 0, 3.0); enemy.yaw = PI
	player.setup(&"lus", enemy); enemy.setup(&"rom", player)
	brain = AiBrain.new(seed_value)
	enemy.intent_source = brain.think
	player.intent_source = _player_intent
	player.died.connect(_on_died); enemy.died.connect(_on_died)
	cam_yaw = player.yaw

func _on_died(f: Fighter) -> void:
	over = true
	message.text = "YOU DIED — press R" if f == player else "VICTORY — press R"
	message.visible = true

func _build_camera() -> void:
	arm = SpringArm3D.new(); arm.spring_length = 3.0; arm.collision_mask = 1; arm.margin = 0.2
	arm.add_excluded_object(player.get_rid()); arm.add_excluded_object(enemy.get_rid())
	add_child(arm)
	cam = Camera3D.new(); cam.fov = 62; cam.near = 0.05; cam.far = 200; cam.current = true
	arm.add_child(cam)

func _build_hud() -> void:
	var layer := CanvasLayer.new(); add_child(layer)
	for k in ["player", "enemy"]:
		var pb := ProgressBar.new(); pb.max_value = 100; pb.value = 100; pb.show_percentage = false
		pb.custom_minimum_size = Vector2(300, 18); pb.position = Vector2(20, 20) if k == "player" else Vector2(960, 20)
		layer.add_child(pb); bars[k] = pb
		var l := Label.new(); l.text = "Lusitanian" if k == "player" else "Roman"; l.position = pb.position + Vector2(0, 20); layer.add_child(l)
	hud = Label.new(); hud.position = Vector2(20, 640); hud.add_theme_font_size_override("font_size", 14); layer.add_child(hud)
	message = Label.new(); message.position = Vector2(440, 300); message.add_theme_font_size_override("font_size", 40); message.visible = false; layer.add_child(message)
	var help := Label.new(); help.position = Vector2(20, 70); help.add_theme_font_size_override("font_size", 13)
	help.text = "WASD move · Shift run · LMB attack (flick: up=thrust, down=overhead, left/right=slash; hold = charge) · RMB block (flick = guard) · J/K + arrows · R restart · T assist · Esc mouse"
	layer.add_child(help)

func _input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var r: Vector2 = (ev as InputEventMouseMotion).relative
		cam_yaw -= r.x * 0.0028
		cam_pitch = clampf(cam_pitch - r.y * 0.0020, -0.9, 0.6)
		flicks.append([_clock, r])
	elif ev is InputEventKey and (ev as InputEventKey).pressed and not (ev as InputEventKey).echo:
		match (ev as InputEventKey).keycode:
			KEY_R: _spawn(); message.visible = false; brain = AiBrain.new(seed_value); enemy.intent_source = brain.think
			KEY_ESCAPE: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			KEY_T: assist = not assist
	elif ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _flick_dir(default: StringName) -> StringName:
	var sum := Vector2.ZERO
	for f in flicks:
		if _clock - f[0] <= FLICK_WINDOW: sum += f[1]
	if sum.length() < FLICK_MIN:
		return default
	if absf(sum.x) > absf(sum.y):
		return &"right" if sum.x > 0 else &"left"
	return &"up" if sum.y > 0 else &"thrust"   # mouse down = overhead, mouse up = thrust (Warband convention)

func _player_intent(f: Fighter, dt: float) -> Dictionary:
	_clock += dt
	while flicks.size() > 0 and _clock - flicks[0][0] > 0.6: flicks.pop_front()
	var out := {"move": Vector2.ZERO, "run": false, "attack": false, "block": false}
	var mv := Vector2(float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)), float(Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_S)))
	out["move"] = mv; out["run"] = Input.is_key_pressed(KEY_SHIFT)
	var atk := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_key_pressed(KEY_J)
	var blk := Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_key_pressed(KEY_K)
	var key_dir: StringName = &""
	if Input.is_key_pressed(KEY_LEFT): key_dir = &"left"
	elif Input.is_key_pressed(KEY_RIGHT): key_dir = &"right"
	elif Input.is_key_pressed(KEY_UP): key_dir = &"thrust"
	elif Input.is_key_pressed(KEY_DOWN): key_dir = &"up"
	if atk and not _atk_prev:
		_dir_hold = key_dir if key_dir != &"" else _flick_dir(last_dir)
		last_dir = _dir_hold
	if blk and (not _blk_prev or key_dir != &""):
		_blk_dir = key_dir if key_dir != &"" else _flick_dir(_blk_dir)
	if blk and assist and f.foe and f.foe.state in [Fighter.S.WINDUP, Fighter.S.STRIKE]:
		_blk_dir = f.foe.attack_dir
	_atk_prev = atk; _blk_prev = blk
	out["attack"] = atk; out["attack_dir"] = _dir_hold; out["block"] = blk and not atk; out["block_dir"] = _blk_dir
	f.yaw = cam_yaw
	return out

func _process(_dt: float) -> void:
	if player == null: return
	# camera: over the shoulder, spring arm shortens against walls
	var target := player.global_position + Vector3(0, 1.55, 0)
	arm.global_position = target
	arm.global_rotation = Vector3(cam_pitch, cam_yaw + PI, 0)
	cam.position = Vector3(0.45, 0.0, 0.0)
	bars["player"].value = player.hp; bars["enemy"].value = enemy.hp
	hud.text = "player: %s · atk %s · blk %s · hp %d   |   enemy: %s · hp %d   |   assist %s   |   %d fps" % [Fighter.S.keys()[player.state], player.attack_dir, player.block_dir, player.hp, Fighter.S.keys()[enemy.state], enemy.hp, "ON" if assist else "off", Engine.get_frames_per_second()]
