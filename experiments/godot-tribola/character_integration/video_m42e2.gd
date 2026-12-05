extends SceneTree
## M4.2E.2 review video at game speed: run with `--write-movie <file.avi> --fixed-fps 30`.
## The spearman runs relaxed, walks, runs defensively and thrusts twice, from the spear
## side and three quarters, with the camera parked so the arm reads frame to frame.

const Demo := preload("res://character_integration/character_demo_m42.tscn")
const SIZE := Vector2i(1280, 720)
const VIEWS := {"lado-lanca": PI * 0.5, "tres-quartos-lanca": PI * 0.75, "tras": 0.0}

var demo: Node
var visual


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_size(SIZE)
	demo = Demo.instantiate()
	root.add_child(demo)
	demo.set_physics_process(false)
	demo._capturing = true
	demo._status.get_parent().get_parent().hide()
	demo.camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	await process_frame
	demo.select_character(2)
	visual = demo.visual
	for slot: String in demo.soldier.mounted:
		demo.soldier.show_slot(slot, true)
	demo._equipment_visible = true
	for view: String in ["lado-lanca", "tras"]:
		await _hold(&"run", false, view, 3.0, 1.4)
	await _hold(&"walk", false, "tres-quartos-lanca", 2.5, 1.4)
	await _hold(&"run", true, "lado-lanca", 2.5, 1.4)
	for view: String in ["tres-quartos-lanca", "lado-lanca"]:
		await _thrust(view)
	quit()


func _combat(on: bool) -> void:
	visual.stance.combat_mode = on
	demo.set("combat_mode", on)


func _camera(view: String, size: float) -> void:
	var target: Vector3 = demo.soldier.position + Vector3.UP * 1.05
	var orbit: Vector3 = demo.soldier.global_basis.orthonormalized() * Vector3(sin(VIEWS[view]), 0.0, cos(VIEWS[view]))
	demo.camera.size = size
	demo.camera.position = target - orbit * 4.8 + Vector3.UP * 0.3
	demo.camera.look_at(target)
	RenderingServer.global_shader_parameter_set("lod_cam", demo.camera.position)


## The gait is played in place (the clip's own cycle), as in the M4.2E review AVI.
func _hold(state: StringName, defensive: bool, view: String, seconds: float, size: float) -> void:
	_combat(defensive)
	visual.reset_guard()
	visual.set_state(state)
	_camera(view, size)
	for frame in int(seconds * 30.0):
		visual.step(1.0 / 30.0)
		await process_frame


func _thrust(view: String) -> void:
	_combat(true)
	visual.reset_guard()
	visual.set_state(&"guard")
	_camera(view, 1.9)
	for frame in 20:
		visual.step(1.0 / 30.0)
		await process_frame
	for strike in 2:
		visual.request_strike()
		for frame in 50:
			visual.step(1.0 / 30.0)
			await process_frame
