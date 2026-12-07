extends SceneTree
## M4.2E.2-HOTFIX capture: the spearman standing relaxed, from several sides, close on the grip.

const Demo := preload("res://character_integration/character_demo_m42.tscn")
const VIEWS := {"frente": PI, "lado-lanca": PI * 0.5, "tres-quartos-lanca": PI * 0.75, "tras": 0.0, "tres-quartos-frente": PI * 1.25}

var demo: Node
var output := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			output = argument.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(output)
	DisplayServer.window_set_size(Vector2i(1152, 648))
	demo = Demo.instantiate()
	root.add_child(demo)
	demo.set_physics_process(false)
	demo._capturing = true
	demo._status.get_parent().get_parent().hide()
	demo.camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	for index in 4:
		await process_frame
	demo.select_character(2)
	var visual = demo.visual
	for slot: String in demo.soldier.mounted:
		demo.soldier.show_slot(slot, true)
	demo._equipment_visible = true
	visual.stance.combat_mode = false
	demo.set("combat_mode", false)
	visual.reset_guard()
	visual.set_state(&"idle")
	for index in 240:
		visual.step(1.0 / 60.0)
	for view: String in VIEWS:
		await _shot(view, "cuerpo", 1.9, 0.95)
		await _shot(view, "mano", 0.75, 0.85)
	quit()


func _shot(view: String, label: String, size: float, height: float) -> void:
	var target: Vector3 = demo.soldier.position + Vector3.UP * height
	var orbit: Vector3 = demo.soldier.global_basis.orthonormalized() * Vector3(sin(VIEWS[view]), 0.0, cos(VIEWS[view]))
	demo.camera.size = size
	demo.camera.position = target - orbit * 4.8 + Vector3.UP * 0.3
	demo.camera.look_at(target)
	RenderingServer.global_shader_parameter_set("lod_cam", demo.camera.position)
	for settle in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(output.path_join("%s-%s.png" % [label, view]))
