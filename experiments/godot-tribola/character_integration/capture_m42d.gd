extends SceneTree
## M4.2D capture. Full-body sets from four sides plus close-ups framed on the
## hands, the wrist and the caetra face, for the falcata and for the spear.
##
## Sets per equipment state:
##   repouso             3 frames of the relaxed stand
##   guarda              6 frames settling, then frente/perfil/tras/tres-quartos
##   bloqueio            4 frames in the block, then the same four views
##   marcha/corrida      4 phases of each clip
##   corrida-defensiva   4 phases with the gear lifted
##   ataque              5 phases of the strike
##   recuperacao         3 frames of the recovery
##   transicao          5 frames entering the block, 5 leaving it
##   perto               close-up of the grip, the wrist and the shield face

const Demo := preload("res://character_integration/character_demo_m42.tscn")
const STEP := 1.0 / 60.0
const VIEWS := {"perfil": PI * 0.5, "frente": PI, "tras": 0.0, "tres-quartos": PI * 0.77}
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
		await _guard(equip)
		await _block(equip)
		await _gait(equip, "marcha", &"walk", false)
		await _gait(equip, "corrida", &"run", false)
		await _gait(equip, "corrida-defensiva", &"run", true)
		await _strike(equip)
		await _transition(equip)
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


func _rest(equip: String) -> void:
	_combat(false)
	_reset()
	visual.set_state(&"guard")
	for index in 70:
		visual.step(STEP)
	for phase in 3:
		for index in 20:
			visual.step(STEP)
		await _shot("%s-repouso-%02d-perfil" % [equip, phase])
	await _shot("%s-repouso-extra-frente" % equip)


func _guard(equip: String) -> void:
	_combat(true)
	_reset()
	visual.set_state(&"guard")
	for index in 70:
		visual.step(STEP)
	for phase in 6:
		for index in 18:
			visual.step(STEP)
		await _shot("%s-guarda-%02d-perfil" % [equip, phase])
	for view: String in ["frente", "tras", "tres-quartos"]:
		await _shot("%s-guarda-extra-%s" % [equip, view])


func _block(equip: String) -> void:
	_combat(true)
	_reset()
	visual.set_state(&"guard")
	for index in 80:
		visual.step(STEP)
	visual.set_state(&"block")
	var marks := [3, 7, 14, 30]
	var done := 0
	for phase in marks.size():
		for index in marks[phase] - done:
			visual.step(STEP)
		done = marks[phase]
		await _shot("%s-bloqueio-%02d-perfil" % [equip, phase])
	for view: String in ["frente", "tras", "tres-quartos"]:
		await _shot("%s-bloqueio-extra-%s" % [equip, view])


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
		await _shot("%s-%s-%02d-perfil" % [equip, label, phase])
		if phase == 1:
			await _shot("%s-%s-%02d-frente" % [equip, label, phase])


func _strike(equip: String) -> void:
	_combat(true)
	_reset()
	visual.set_state(&"guard")
	for index in 70:
		visual.step(STEP)
	visual.request_strike()
	var total := 1.25
	var value = visual.get("strike_time")
	if value is float:
		total = value
	var clock := 0.0
	for phase in 5:
		var target := total * (float(phase) / 5.0)
		while clock < target:
			visual.step(STEP)
			clock += STEP
		await _shot("%s-ataque-%02d-perfil" % [equip, phase])
		await _shot("%s-ataque-%02d-tres-quartos" % [equip, phase])
	# The recovery is the last third of the move: it has to look decided, not faded.
	for phase in 3:
		for index in 14:
			visual.step(STEP)
		await _shot("%s-recuperacao-%02d-perfil" % [equip, phase])


func _transition(equip: String) -> void:
	_combat(true)
	_reset()
	visual.set_state(&"guard")
	for index in 80:
		visual.step(STEP)
	visual.set_state(&"block")
	for phase in 5:
		for index in 5:
			visual.step(STEP)
		await _shot("%s-entrada-bloqueio-%02d-perfil" % [equip, phase])
	for index in 60:
		visual.step(STEP)
	visual.set_state(&"guard")
	for phase in 5:
		for index in 5:
			visual.step(STEP)
		await _shot("%s-saida-bloqueio-%02d-perfil" % [equip, phase])


## Close enough to judge the grip, the wrist and which way the caetra faces.
func _close(equip: String) -> void:
	_combat(true)
	_reset()
	visual.set_state(&"guard")
	for index in 90:
		visual.step(STEP)
	for view: String in ["frente", "perfil", "tras", "tres-quartos"]:
		await _shot("%s-perto-guarda-%s" % [equip, view], 1.15, 1.16)
	visual.set_state(&"block")
	for index in 70:
		visual.step(STEP)
	for view: String in ["frente", "perfil", "tras", "tres-quartos"]:
		await _shot("%s-perto-bloqueio-%s" % [equip, view], 1.15, 1.16)
	visual.set_state(&"guard")
	for index in 70:
		visual.step(STEP)
	# The weapon hand on its own, so the old hip carry can be compared honestly.
	await _shot("%s-perto-mao-direita-tres-quartos" % equip, 0.85, 1.05, Vector3.RIGHT * 0.22)


## The view is part of the file name, so a label identifies both.
func _shot(label: String, size := 2.55, height := 1.03, shift := Vector3.ZERO) -> void:
	var view := "perfil"
	for candidate: String in VIEWS:
		if label.ends_with(candidate):
			view = candidate
	var target: Vector3 = demo.soldier.position + Vector3.UP * height + shift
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
