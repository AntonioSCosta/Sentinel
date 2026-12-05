extends SceneTree
## M4.2E.2 capture: the spearman's thrust frame by frame from the spear side, and the
## spear elbow through the relaxed and defensive runs. Same camera rig as M4.2E, so a
## build before and after the fix can be compared file by file.

const Demo := preload("res://character_integration/character_demo_m42.tscn")
const STEP := 1.0 / 60.0
const VIEWS := {"frente": PI, "lado-lanca": PI * 0.5, "tres-quartos-lanca": PI * 0.75, "tras": 0.0, "cima": PI * 0.62}
const SIZE := Vector2i(1152, 648)

var demo: Node
var output := ""
var shots := 0
var visual


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			output = argument.trim_prefix("--out=")
	if output.is_empty():
		printerr("--out=<directory> is required")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output)
	DisplayServer.window_set_size(SIZE)
	demo = Demo.instantiate()
	root.add_child(demo)
	demo.set_physics_process(false)
	demo._capturing = true
	demo._status.get_parent().get_parent().hide()
	demo.camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	for index in 4:
		await process_frame
	demo.select_character(2)
	visual = demo.visual
	if visual == null or visual.stance == null or not visual.stance.spearman:
		printerr("capture needs the Lusitanian spearman")
		quit(1)
		return
	for slot: String in demo.soldier.mounted:
		demo.soldier.show_slot(slot, true)
	demo._equipment_visible = true
	await _attack()
	await _gait("corrida", &"run", false)
	await _gait("corrida-defensiva", &"run", true)
	await _gait("marcha", &"walk", false)
	print("captures written: ", shots, " -> ", output)
	quit()


func _combat(on: bool) -> void:
	visual.stance.combat_mode = on
	demo.set("combat_mode", on)


func _attack() -> void:
	_combat(true)
	visual.reset_guard()
	visual.set_state(&"guard")
	for index in 90:
		visual.step(STEP)
	visual.request_strike()
	var frame := 0
	while visual.striking():
		if frame % 6 == 0:
			for view: String in ["lado-lanca", "tres-quartos-lanca", "cima", "frente"]:
				await _shot("ataque-f%02d-%s" % [frame, view], 1.7, 1.15)
		visual.step(STEP)
		frame += 1


func _gait(label: String, state: StringName, defensive: bool) -> void:
	_combat(defensive)
	visual.reset_guard()
	visual.set_state(state)
	for index in 60:
		visual.step(STEP)
	var player: AnimationPlayer = visual.actor.player
	var span := maxi(1, int(round(player.current_animation_length / 6.0 / STEP)))
	for phase in 6:
		for index in span:
			visual.step(STEP)
		for view: String in ["lado-lanca", "tres-quartos-lanca", "tras"]:
			await _shot("%s-%02d-%s" % [label, phase, view], 1.25, 1.05)


func _shot(label: String, size: float, height: float) -> void:
	var view := "lado-lanca"
	for candidate: String in VIEWS:
		if label.ends_with(candidate):
			view = candidate
	var target: Vector3 = demo.soldier.position + Vector3.UP * height
	var orbit := Vector3(sin(VIEWS[view]), 0.0, cos(VIEWS[view]))
	orbit = demo.soldier.global_basis.orthonormalized() * orbit
	demo.camera.size = size
	var lift := 2.6 if view == "cima" else 0.30
	demo.camera.position = target - orbit * 4.8 + Vector3.UP * lift
	demo.camera.look_at(target)
	RenderingServer.global_shader_parameter_set("lod_cam", demo.camera.position)
	for settle in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var path := output.path_join(label + ".png")
	if root.get_viewport().get_texture().get_image().save_png(path) == OK:
		shots += 1
	else:
		printerr("capture failed: ", path)
