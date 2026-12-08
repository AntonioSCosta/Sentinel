extends SceneTree
## M4.2E capture. The locomotion carry is the thing under review, so every gait is
## captured through its own cycle from four sides, close enough to judge which way the
## caetra's outer face points: front, left profile, rear and three quarters. Guard and
## block are captured again so the approved M4.2D postures can be compared frame to
## frame against the ones in capturas/M4.2D.

const Demo := preload("res://character_integration/character_demo_m42.tscn")
const STEP := 1.0 / 60.0
const VIEWS := {"frente": PI, "perfil": PI * 1.5, "tras": 0.0, "tres-quartos": PI * 1.23}
const EQUIP := ["falcata", "lanca"]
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
	demo.camera.size = 2.55
	for index in 4:
		await process_frame
	for equip: String in EQUIP:
		_select(equip)
		await _rest(equip)
		await _gait(equip, "marcha", &"walk", false)
		await _gait(equip, "corrida", &"run", false)
		await _gait(equip, "corrida-defensiva", &"run", true)
		await _gait(equip, "marcha-combate", &"walk", true)
		await _combat_poses(equip)
		await _close(equip)
	print("captures written: ", shots, " -> ", output)
	quit()


func _combat(on: bool) -> void:
	if visual != null and visual.stance != null:
		visual.stance.combat_mode = on
	demo.set("combat_mode", on)


func _reset() -> void:
	if visual.has_method("reset_guard"):
		visual.reset_guard()


func _select(equip: String) -> void:
	var index := 2 if equip == "lanca" else 1
	demo.select_character(index)
	visual = demo.visual
	if visual == null or visual.stance == null:
		printerr("capture needs the Lusitanian session; selection %d failed" % index)
		quit(1)
		return
	for slot: String in demo.soldier.mounted:
		demo.soldier.show_slot(slot, true)
	demo._equipment_visible = true
	_combat(true)


## Relaxed stand: the caetra at the hip with nothing else claiming the body.
func _rest(equip: String) -> void:
	_combat(false)
	_reset()
	visual.set_state(&"guard")
	for index in 80:
		visual.step(STEP)
	for phase in 2:
		for index in 22:
			visual.step(STEP)
		for view: String in ["perfil", "frente"]:
			await _shot("%s-repouso-%02d-%s" % [equip, phase, view])


## The same four stride phases and shield-side cameras are used for both builds.
func _gait(equip: String, label: String, state: StringName, defensive: bool) -> void:
	_combat(defensive)
	_reset()
	visual.set_state(state)
	for index in 40:
		visual.step(STEP)
	var player: AnimationPlayer = visual.actor.player
	var span := maxi(1, int(round(player.current_animation_length / 4.0 / STEP)))
	for phase in 4:
		for index in span:
			visual.step(STEP)
		for view: String in VIEWS:
			await _shot("%s-%s-%02d-%s" % [equip, label, phase, view])


## The M4.2D postures, captured the same way so the two milestones can be compared.
func _combat_poses(equip: String) -> void:
	_combat(true)
	_reset()
	visual.set_state(&"guard")
	for index in 80:
		visual.step(STEP)
	for view: String in ["frente", "perfil"]:
		await _shot("%s-guarda-extra-%s" % [equip, view])
	visual.set_state(&"block")
	for index in 60:
		visual.step(STEP)
	for view: String in ["frente", "perfil"]:
		await _shot("%s-bloqueio-extra-%s" % [equip, view])
	visual.set_state(&"guard")
	for index in 40:
		visual.step(STEP)
	visual.request_strike()
	for phase in 3:
		for index in 12:
			visual.step(STEP)
		await _shot("%s-ataque-%02d-perfil" % [equip, phase])


## Close enough to judge the carried grip, the wrist and the outer face at the hip.
func _close(equip: String) -> void:
	_combat(false)
	_reset()
	visual.set_state(&"guard")
	for index in 70:
		visual.step(STEP)
	for view: String in ["perfil", "frente", "tras", "tres-quartos"]:
		await _shot("%s-perto-repouso-%s" % [equip, view], 1.10, 0.98)
	visual.set_state(&"walk")
	for index in 50:
		visual.step(STEP)
	var player: AnimationPlayer = visual.actor.player
	for index in int(round(player.current_animation_length * 0.5 / STEP)):
		visual.step(STEP)
	for view: String in ["perfil", "frente", "tras", "tres-quartos"]:
		await _shot("%s-perto-marcha-%s" % [equip, view], 1.10, 0.98)
	_combat(true)
	visual.set_state(&"run")
	for index in 60:
		visual.step(STEP)
	for view: String in ["frente", "perfil", "tras", "tres-quartos"]:
		await _shot("%s-perto-defensiva-%s" % [equip, view], 1.30, 1.16)


## The view is part of the file name, so a label identifies both.
func _shot(label: String, size := 2.55, height := 1.03) -> void:
	var view := "perfil"
	for candidate: String in VIEWS:
		if label.ends_with(candidate):
			view = candidate
	var target: Vector3 = demo.soldier.position + Vector3.UP * height
	var orbit := Vector3(sin(VIEWS[view]), 0.0, cos(VIEWS[view]))
	demo.camera.size = size
	demo.camera.position = target - orbit * 4.8 + Vector3.UP * 0.44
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
