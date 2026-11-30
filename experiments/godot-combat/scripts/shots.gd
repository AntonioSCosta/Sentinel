extends Node3D
## Dev tool: scripted poses for screenshots (xvfb + OpenGL). godot --fixed-fps 60 --rendering-driver opengl3 --path . res://scenes/shots.tscn -- out=DIR what=attacks|blocks|hits|duel yaw=0.9
var player: Fighter
var enemy: Fighter
var cam: Camera3D
var out_dir := ""
var cam_yaw := 0.9
var cam_dist := 3.4

func _ready() -> void:
	Arena.build(self)
	var what := Main_arg("what"); out_dir = Main_arg("out")
	if Main_arg("yaw") != "": cam_yaw = float(Main_arg("yaw"))
	if Main_arg("dist") != "": cam_dist = float(Main_arg("dist"))
	player = Fighter.new(); add_child(player); player.global_position = Vector3(0, 0, -0.9); player.yaw = 0.0
	enemy = Fighter.new(); add_child(enemy); enemy.global_position = Vector3(0, 0, 0.9); enemy.yaw = PI
	player.setup(&"lus", enemy); enemy.setup(&"rom", player)
	cam = Camera3D.new(); cam.fov = 45; add_child(cam); cam.current = true
	DirAccess.make_dir_recursive_absolute(out_dir)
	await get_tree().physics_frame
	match what:
		"attacks": await _attacks()
		"blocks": await _blocks()
		"hits": await _hits()
		"idle": await _idle()
	get_tree().quit()

static func Main_arg(name: String) -> String:
	for s in OS.get_cmdline_user_args():
		if s.begins_with(name + "="): return s.substr(name.length() + 1)
	return ""

func _frame(who: Fighter, k := 0.5) -> void:
	var c := who.global_position + Vector3(0, 1.25, 0)
	cam.global_position = c + Vector3(sin(cam_yaw), 0.15, cos(cam_yaw)) * cam_dist
	cam.look_at(c + Vector3(0, -0.1, 0.3) * k)

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])

func _wait(n: int) -> void:
	for i in n: await get_tree().physics_frame

func _idle() -> void:
	enemy.intent = {}; player.intent = {}
	_frame(player); await _wait(30); await _shot("idle")

func _attacks() -> void:
	enemy.foe = null
	for dir in [&"up", &"left", &"right", &"thrust"]:
		player.intent = {"attack": true, "attack_dir": dir}
		_frame(player)
		await _wait(20); await _shot("%s_windup" % dir)         # drawn back, button held
		player.intent = {"attack": false, "attack_dir": dir}
		await _wait(7); await _shot("%s_strike_a" % dir)
		await _wait(3); await _shot("%s_strike_b" % dir)
		await _wait(3); await _shot("%s_strike_c" % dir)
		await _wait(30)

func _blocks() -> void:
	for dir in [&"up", &"left", &"right", &"thrust"]:
		player.intent = {"block": true, "block_dir": dir}
		_frame(player); await _wait(25); await _shot("%s_block" % dir)
		player.intent = {}; await _wait(20)

func _hits() -> void:
	player.intent = {}
	_frame(player)
	for zone in [&"torso", &"head"]:
		player.take_hit(15.0 if zone == &"torso" else 22.0, enemy, zone)
		await _wait(4); await _shot("hit_%s_a" % zone)
		await _wait(6); await _shot("hit_%s_b" % zone)
		await _wait(30)
	player.take_hit(50.0, enemy, &"torso")
	await _wait(10); await _shot("knockback_a"); await _wait(12); await _shot("knockback_b")
	player.hp = 1.0; player.take_hit(30.0, enemy, &"torso")
	await _wait(20); await _shot("death_a"); await _wait(40); await _shot("death_b")
