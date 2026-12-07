extends SceneTree
## M4.2 / M4.2B A/B capture. Runs unchanged against either source tree so both
## sets share camera, framing, phase fractions and file names.

const Demo := preload("res://character_integration/character_demo_m42.tscn")
const STEP := 1.0 / 60.0
const VIEWS := {"frente": PI, "perfil": PI * 0.5, "tres-quartos": PI * 0.77}
const LIGHT_VIEWS := ["frente", "tres-quartos"]
## Fractions of the attack timeline. 0 is the settled guard before the strike.
const PHASES := [0.10, 0.22, 0.34, 0.46, 0.60, 0.78, 1.00]

var demo: Node
var output := ""
var shots: Array[String] = []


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
	demo = Demo.instantiate()
	root.add_child(demo)
	demo.set_physics_process(false)
	demo._capturing = true
	demo._status.get_parent().get_parent().hide()
	demo.camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	demo.camera.size = 3.05
	demo.camera.fov = 39.0
	for index in [1, 2]:
		await _profile(index)
	print("captures written: ", shots.size(), " -> ", output)
	quit()


func _select(index: int) -> void:
	demo.select_character(index)
	demo.combat_mode = true
	var visual = demo.visual
	if visual != null and visual.stance != null:
		visual.stance.combat_mode = true
	demo._equipment_visible = true
	for slot: String in demo.soldier.mounted:
		demo.soldier.show_slot(slot, true)


func _profile(index: int) -> void:
	_select(index)
	var visual = demo.visual
	var name := "espadeiro" if index == 1 else "lanceiro"
	for settle in 100:
		visual.step(STEP)
	await _views(name + "-00-guarda", VIEWS.keys())
	visual.request_strike()
	var clock := 0.0
	for phase: float in PHASES:
		var target: float = phase * visual.strike_time
		while clock < target:
			visual.step(STEP)
			clock += STEP
		await _views("%s-%02d-ataque-%03d" % [name, PHASES.find(phase) + 1, roundi(phase * 100.0)], VIEWS.keys())
	visual.set_state(&"block")
	for settle in 45:
		visual.step(STEP)
	await _views(name + "-08-bloqueio", VIEWS.keys())
	visual.set_state(&"walk")
	for settle in 60:
		visual.step(STEP)
	await _views(name + "-09-marcha", LIGHT_VIEWS)
	visual.set_state(&"run")
	for settle in 60:
		visual.step(STEP)
	await _views(name + "-10-corrida", LIGHT_VIEWS)
	visual.set_state(&"guard")


func _views(label: String, views: Array) -> void:
	for view: String in views:
		await _shot(label + "-" + view, VIEWS[view])


func _shot(label: String, heading: float) -> void:
	var target: Vector3 = demo.soldier.position + Vector3.UP * 1.03
	var orbit := Vector3(sin(heading), 0.0, cos(heading))
	demo.camera.position = target - orbit * 4.8 + Vector3.UP * 0.44
	demo.camera.look_at(target)
	RenderingServer.global_shader_parameter_set("lod_cam", demo.camera.position)
	for settle in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var path := output.path_join(label + ".png")
	if root.get_viewport().get_texture().get_image().save_png(path) == OK:
		shots.append(path)
	else:
		printerr("capture failed: ", path)
