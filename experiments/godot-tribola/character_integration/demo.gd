extends Node3D

const Catalog := preload("res://character_integration/catalog.gd")
const Presenter := preload("res://character_integration/presenter.gd")
const Legionary := preload("res://character_integration/legionary_visual.gd")
const ORIGIN_X := Valley.GORGE_X - 12.0
const WALK_SPEED := 0.97 # Character Lab measurement for walking_2_inplace.
const RUN_SPEED := 4.62 # Character Lab measurement for Running.

enum Review { ADJUSTED, M41, M40 }

var valley := Valley.new()
var terrain: Terrain
var camera := Camera3D.new()
var soldier: Presenter
var lusitanian: Presenter
var visual: Legionary
var version := Review.ADJUSTED
var combat_mode := false
var tactical := false
var close_up := false
var _catalog := Catalog.new()
var _reference_catalog := Catalog.new()
var _troops: Troops
var _equipment_visible := true
var _heading := PI - 0.26
var _velocity := Vector3.ZERO
var _origin: Vector3
var _status: Label
var _capturing := false
var _english := true


func _ready() -> void:
	terrain = Terrain.new(valley)
	add_child(terrain)
	terrain.build()
	var water := Water.new(valley)
	add_child(water)
	water.build()
	var vegetation := Vegetation.new(valley, terrain)
	add_child(vegetation)
	vegetation.build()
	var atmosphere := Atmosphere.new()
	add_child(atmosphere)
	atmosphere.build(valley)
	_origin = _ground(ORIGIN_X - 0.75, valley.road_z(ORIGIN_X - 0.75) + 0.22)
	add_child(camera)
	camera.fov = 43.0
	camera.far = 2400.0
	camera.current = true
	_reference_catalog.attachment_profiles.erase("mixamo28_grip")
	_english = not OS.get_locale_language().begins_with("pt")
	_make_ui()
	_spawn_soldier(_origin, 0.0)
	lusitanian = _make_actor(_catalog, "lus", "warrior", "espadeiro")
	lusitanian.position = _ground(ORIGIN_X + 1.0, valley.road_z(ORIGIN_X + 1.0) - 0.26)
	lusitanian.play_visual("idle")
	_place_camera()
	_update_status()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture="):
			_capturing = true
			_capture.call_deferred(argument.trim_prefix("--capture="))


func _make_actor(catalog: Catalog, side: String, role: String, outfit: String) -> Presenter:
	var actor := Presenter.new()
	add_child(actor)
	actor.setup(catalog, catalog.profile_for(side, role, outfit), ["sword", "shield"], _legacy_visual.bind(outfit))
	return actor


func _spawn_soldier(where: Vector3, yaw: float) -> void:
	if is_instance_valid(soldier):
		soldier.free()
	var catalog := _reference_catalog if version == Review.M40 else _catalog
	soldier = _make_actor(catalog, "rom", "legionary", "legionario")
	soldier.position = where
	soldier.rotation.y = yaw
	visual = Legionary.new()
	visual.setup(soldier, version != Review.M40, version == Review.ADJUSTED)
	if visual.posture != null:
		visual.posture.combat_mode = combat_mode
		visual.posture.set_ground(terrain.height_at)
	_show_equipment()


func _legacy_visual(outfit: String) -> Node3D:
	if _troops == null:
		_troops = Troops.new()
	var instance := _troops.make_man(outfit, 0)
	var kit: Dictionary = instance.get_meta("kit", {})
	for slot in ["pole", "javelin"]:
		if kit.has(slot):
			(kit[slot] as Node3D).hide()
	return instance


func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, terrain.height_at(x, z), z)


func _physics_process(delta: float) -> void:
	if _capturing or visual == null:
		return
	var forward := Vector3(sin(_heading), 0.0, cos(_heading))
	var move := Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S)))
	var direction := (forward * move.y + forward.cross(Vector3.UP) * move.x).normalized()
	var attack := visual.striking()
	var blocking := Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and (_equipment_visible or version != Review.ADJUSTED)
	var running := Input.is_physical_key_pressed(KEY_SHIFT)
	var speed := RUN_SPEED if running else WALK_SPEED
	_velocity = _velocity.move_toward(Vector3.ZERO if attack or blocking else direction * speed, 14.0 * delta)
	if _velocity.length_squared() > 0.025:
		soldier.rotation.y = lerp_angle(soldier.rotation.y, atan2(_velocity.x, _velocity.z), 1.0 - exp(-13.0 * delta))
		var next := soldier.position + _velocity * delta
		next.x = clampf(next.x, _origin.x - 28.0, _origin.x + 32.0)
		var center := valley.road_z(next.x)
		next.z = clampf(next.z, center - 3.2, center + 3.2)
		soldier.position = _ground(next.x, next.z)
	if not attack:
		var action := &"guard"
		if blocking:
			action = &"block"
		elif _velocity.length_squared() > 0.1:
			action = &"run" if _velocity.length() > 2.1 else &"walk"
		visual.set_state(action)
	var natural_speed := RUN_SPEED if visual.state == &"run" else WALK_SPEED
	visual.step(delta, _velocity.length() / natural_speed)
	var orbit := float(Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_LEFT))
	_heading = wrapf(_heading + orbit * 1.5 * delta, -PI, PI)
	_place_camera()
	_update_status()


func _unhandled_input(event: InputEvent) -> void:
	if _capturing:
		return
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
		_heading -= event.relative.x * 0.009
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			visual.request_strike()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_C:
				close_up = false
				tactical = not tactical
			KEY_V:
				close_up = not close_up
			KEY_G:
				combat_mode = not combat_mode
				if visual.posture != null:
					visual.posture.combat_mode = combat_mode
			KEY_B:
				var action := visual.state
				version = (version + 1) % Review.size() as Review
				_spawn_soldier(soldier.position, soldier.rotation.y)
				visual.set_state(action)
			KEY_E:
				_equipment_visible = not _equipment_visible
				_show_equipment()
			KEY_R:
				_reset()
			KEY_ESCAPE:
				get_tree().quit()


func _reset() -> void:
	_velocity = Vector3.ZERO
	_heading = PI - 0.26
	soldier.position = _origin
	soldier.rotation.y = 0.0
	visual.reset_guard()


func _show_equipment() -> void:
	if soldier.used_fallback:
		var kit: Dictionary = soldier.body.get_meta("kit", {})
		for slot in ["sword", "shield"]:
			if kit.has(slot):
				(kit[slot] as Node3D).visible = _equipment_visible
	else:
		soldier.show_slot("shield", _equipment_visible)
		soldier.show_slot("sword", _equipment_visible)
		if not _equipment_visible and visual.posture != null and visual.striking():
			visual.reset_guard()


func _place_camera() -> void:
	var facing := Vector3(sin(_heading), 0.0, cos(_heading))
	var target := soldier.position + Vector3.UP * (1.11 if close_up else 1.01)
	var height := 0.32 if close_up else (9.5 if tactical else 1.15)
	var distance := 1.75 if close_up else (9.0 if tactical else 4.8)
	camera.fov = 39.0 if close_up else 43.0
	camera.position = target - facing * distance + Vector3.UP * height
	camera.position.y = maxf(camera.position.y, terrain.height_at(camera.position.x, camera.position.z) + 0.5)
	camera.look_at(target)
	RenderingServer.global_shader_parameter_set("lod_cam", camera.position)


func _make_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(26, 22)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.058, 0.048, 0.88)
	style.content_margin_top = 9
	style.content_margin_bottom = 9
	style.content_margin_left = 14
	style.content_margin_right = 14
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(stack)
	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 19)
	stack.add_child(_status)
	var controls := Label.new()
	controls.add_theme_font_size_override("font_size", 15)
	controls.text = ("WASD move  ·  Shift run  ·  LMB attack  ·  hold RMB block\nG posture  ·  E equipment  ·  B compare  ·  R reset\nC camera  ·  V close-up  ·  ← → orbit" if _english
		else "WASD mover  ·  Shift correr  ·  Esq. atacar  ·  manter Dir. bloquear\nG postura  ·  E equipamento  ·  B comparar  ·  R repor\nC câmara  ·  V vista próxima  ·  ← → rodar")
	stack.add_child(controls)


func _update_status() -> void:
	var review: String = ["M4.1B", "M4.1", "M4.0"][version]
	if soldier.used_fallback or (version != Review.M40 and visual.pose == null):
		review += " · " + ("reference" if _english else "referência")
	var armed_mode := combat_mode or visual.striking() or visual.state == &"block"
	var mode := "Combat" if armed_mode else "Relaxed"
	if not _english:
		mode = "Combate" if armed_mode else "Descontraído"
	if not _equipment_visible:
		mode = "Unarmed" if _english else "Desequipado"
	elif version != Review.ADJUSTED:
		mode = "Reference" if _english else "Referência"
	var names := {&"guard": "Guarda", &"walk": "Marcha", &"run": "Corrida", &"attack": "Ataque", &"block": "Bloqueio"}
	var action: String = String(visual.state).capitalize() if _english else names[visual.state]
	if visual.state == &"guard" and version == Review.ADJUSTED and (not armed_mode or not _equipment_visible):
		action = "Idle" if _english else "Repouso"
	var view := ("Tactical" if tactical else "Third person") if _english else ("Tática" if tactical else "Terceira pessoa")
	if close_up:
		view = "Close-up" if _english else "Vista próxima"
	_status.text = "%s  /  %s  /  %s  /  %s" % [review, mode, action, view]


func _capture(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var front := PI - 0.12
	var right := 1.75
	var left := -1.88
	var samples := [
		["m41-unarmed-idle", Review.M41, false, false, &"guard", 0.52, front, false],
		["m41-unarmed-walk", Review.M41, false, false, &"walk", 0.49, front, false],
		["m41-wrist-walk", Review.M41, true, true, &"walk", 0.49, 2.10, true],
		["unarmed-idle", Review.ADJUSTED, false, false, &"guard", 0.52, front, false],
		["unarmed-walk", Review.ADJUSTED, false, false, &"walk", 0.49, front, false],
		["unarmed-walk-side", Review.ADJUSTED, false, false, &"walk", 0.49, right, false],
		["carry-idle", Review.ADJUSTED, true, false, &"guard", 0.58, front, false],
		["carry-walk", Review.ADJUSTED, true, false, &"walk", 0.49, front, false],
		["carry-walk-side", Review.ADJUSTED, true, false, &"walk", 0.97, left, false],
		["carry-wrist", Review.ADJUSTED, true, false, &"walk", 0.49, 2.10, true],
		["carry-run", Review.ADJUSTED, true, false, &"run", 0.40, front, false],
		["carry-run-side", Review.ADJUSTED, true, false, &"run", 0.68, right, false],
		["combat-walk", Review.ADJUSTED, true, true, &"walk", 0.49, front, false],
		["combat-wrist", Review.ADJUSTED, true, true, &"walk", 0.49, 2.10, true],
		["combat-grip", Review.ADJUSTED, true, true, &"walk", 0.49, 1.31, true],
		["combat-run", Review.ADJUSTED, true, true, &"run", 0.40, front, false],
		["combat-run-side", Review.ADJUSTED, true, true, &"run", 0.72, right, false],
		["attack", Review.ADJUSTED, true, true, &"attack", 0.48, front, false],
		["attack-side", Review.ADJUSTED, true, true, &"attack", 0.64, right, false],
		["recovery", Review.ADJUSTED, true, true, &"guard", 0.58, front, false],
		["block", Review.ADJUSTED, true, true, &"block", 0.52, front, false],
		["block-side", Review.ADJUSTED, true, true, &"block", 0.52, left, false],
	]
	for sample in samples:
		version = sample[1]
		_equipment_visible = sample[2]
		combat_mode = sample[3]
		_spawn_soldier(_origin, 0.0)
		_review_steps(0.75)
		if sample[0] == "recovery":
			visual.set_state(&"attack")
			_review_steps(Legionary.ATTACK_DURATION)
		visual.set_state(sample[4])
		_review_steps(sample[5])
		_heading = sample[6]
		close_up = sample[7]
		if not await _save_capture(folder.path_join(sample[0] + ".png")):
			return

	version = Review.ADJUSTED
	_equipment_visible = true
	combat_mode = false
	close_up = false
	_heading = PI - 0.49
	_spawn_soldier(_origin, 0.0)
	visual.set_state(&"walk")
	_review_steps(0.95)
	for direction in ["raise", "lower"]:
		combat_mode = direction == "raise"
		if visual.posture != null:
			visual.posture.combat_mode = combat_mode
		for index in 5:
			if not await _save_capture(folder.path_join("%s-%d.png" % [direction, index])):
				return
			_review_steps(0.14)
	visual.set_state(&"guard")
	_review_steps(0.6)
	combat_mode = true
	if visual.posture != null:
		visual.posture.combat_mode = true
	_review_steps(0.29)
	if not await _save_capture(folder.path_join("raise-idle.png")):
		return
	combat_mode = false
	_spawn_soldier(_origin, 0.0)
	_review_steps(0.7)
	tactical = true
	await _save_capture(folder.path_join("tactical.png"))
	get_tree().quit()


func _save_capture(path: String) -> bool:
	_place_camera()
	_update_status()
	for settle in 3:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
	if get_viewport().get_texture().get_image().save_png(path) == OK:
		return true
	printerr("Capture failed: ", path)
	get_tree().quit(1)
	return false


func _review_steps(seconds: float) -> void:
	for index in roundi(seconds * 60.0):
		visual.step(1.0 / 60.0)
