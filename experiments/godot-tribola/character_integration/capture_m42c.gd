extends SceneTree
## M4.2 / M4.2B / M4.2C capture. Runs unchanged against any of the three source
## trees, so every set shares camera, framing, phase fractions and file names.
##
## Sets, per equipment state (unequipped, falcata, spear):
##   repouso   6 frames of the relaxed stand
##   guarda    6 frames settling into the fighting stance
##   bloqueio  5 frames in and through the block, 1 frame after leaving it
##   marcha    6 phases of the walk cycle
##   corrida   6 phases of the run cycle
##   ataque    6 phases of the strike (equipped states only)

const Demo := preload("res://character_integration/character_demo_m42.tscn")
const STEP := 1.0 / 60.0
const VIEWS := {"perfil": PI * 0.5, "frente": PI, "tres-quartos": PI * 0.77}
const EQUIP := ["desequipado", "falcata", "lanca"]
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
	demo.camera.size = 3.05
	demo.camera.fov = 39.0
	for index in 4:
		await process_frame
	for equip: String in EQUIP:
		_select(equip)
		await _strip(equip, "repouso", false, 22)
		await _strip(equip, "guarda", true, 20)
		await _block(equip)
		await _gait(equip, "marcha", &"walk")
		await _gait(equip, "corrida", &"run")
		if equip != "desequipado":
			await _gait(equip, "corrida-defensiva", &"run", true)
			await _strike(equip)
		await _extra_views(equip)
	print("captures written: ", shots, " -> ", output)
	quit()


## Kept version-agnostic: the A/B run loads the M4.2 and M4.2B pose layers too.
func _combat(on: bool) -> void:
	if visual == null:
		return
	if visual.stance != null:
		visual.stance.set("combat_mode", on)
	demo.set("combat_mode", on)


func _guard() -> void:
	if visual.has_method("reset_guard"):
		visual.reset_guard()


func _select(equip: String) -> void:
	var index := 2 if equip == "lanca" else 1
	# _unhandled_input is inert while capturing, so select through the demo API.
	demo.select_character(index)
	visual = demo.visual
	if visual == null or visual.stance == null:
		printerr("capture needs the Lusitanian session; selection %d failed" % index)
		quit(1)
		return
	var equipped := equip != "desequipado"
	demo._equipment_visible = equipped
	for slot: String in demo.soldier.mounted:
		demo.soldier.show_slot(slot, equipped)
	_combat(equipped)


## Six frames of a held pose, spaced so the breathing and settling read.
func _strip(equip: String, label: String, combat: bool, every: int) -> void:
	_combat(combat)
	_guard()
	visual.set_state(&"guard")
	for index in 60:
		visual.step(STEP)
	for phase in 6:
		for index in every:
			visual.step(STEP)
		await _shot("%s-%s-%02d-perfil" % [equip, label, phase])


func _block(equip: String) -> void:
	_combat(true)
	_guard()
	visual.set_state(&"guard")
	for index in 80:
		visual.step(STEP)
	visual.set_state(&"block")
	var marks := [2, 5, 9, 20, 34]
	var done := 0
	var phase := 0
	for mark: int in marks:
		for index in mark - done:
			visual.step(STEP)
		done = mark
		await _shot("%s-bloqueio-%02d-perfil" % [equip, phase])
		phase += 1
	# Leaving the block: the recovery has to look like a decision, not a lerp.
	visual.set_state(&"guard")
	for index in 22:
		visual.step(STEP)
	await _shot("%s-bloqueio-05-perfil" % equip)


func _gait(equip: String, label: String, state: StringName, defensive := false) -> void:
	_combat(defensive)
	_guard()
	visual.set_state(state)
	for index in 40:
		visual.step(STEP)
	var player: AnimationPlayer = visual.actor.player
	var span := maxi(1, int(round(player.current_animation_length / 6.0 / STEP)))
	for phase in 6:
		for index in span:
			visual.step(STEP)
		await _shot("%s-%s-%02d-perfil" % [equip, label, phase])
		if phase == 1 or phase == 4:
			await _shot("%s-%s-%02d-frente" % [equip, label, phase])


func _strike(equip: String) -> void:
	_combat(true)
	_guard()
	visual.set_state(&"guard")
	for index in 70:
		visual.step(STEP)
	visual.request_strike()
	var total := 1.25
	var value = visual.get("strike_time")
	if value is float:
		total = value
	var clock := 0.0
	for phase in 6:
		var target := total * (float(phase) / 6.0)
		while clock < target:
			visual.step(STEP)
			clock += STEP
		await _shot("%s-ataque-%02d-perfil" % [equip, phase])
		await _shot("%s-ataque-%02d-tres-quartos" % [equip, phase])


func _extra_views(equip: String) -> void:
	_combat(false)
	_guard()
	visual.set_state(&"guard")
	for index in 80:
		visual.step(STEP)
	for view in ["frente", "tres-quartos"]:
		await _shot("%s-repouso-extra-%s" % [equip, view])
	_combat(true)
	_guard()
	for index in 70:
		visual.step(STEP)
	for view in ["frente", "tres-quartos"]:
		await _shot("%s-guarda-extra-%s" % [equip, view])
	visual.set_state(&"block")
	for index in 70:
		visual.step(STEP)
	for view in ["frente", "tres-quartos"]:
		await _shot("%s-bloqueio-extra-%s" % [equip, view])


## The view is part of the file name, so a label identifies both.
func _shot(label: String) -> void:
	var view := "perfil"
	for candidate: String in VIEWS:
		if label.ends_with(candidate):
			view = candidate
	var target: Vector3 = demo.soldier.position + Vector3.UP * 1.03
	var orbit := Vector3(sin(VIEWS[view]), 0.0, cos(VIEWS[view]))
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
