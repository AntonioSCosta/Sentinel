extends Node3D

const Catalog := preload("res://character_integration/catalog.gd")
const Presenter := preload("res://character_integration/presenter.gd")
const Legionary := preload("res://character_integration/legionary_visual.gd")
const ORIGIN_X := Valley.GORGE_X - 12.0
const WALK_SPEED := 0.97 # Character Lab measurement for walking_2_inplace.
const RUN_SPEED := 4.62 # Character Lab measurement for Running.

var valley := Valley.new()
var terrain: Terrain
var camera := Camera3D.new()
var soldier: Presenter
var lusitanian: Presenter
var visual: Legionary
var comparison := false
var tactical := false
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
	var catalog := _reference_catalog if comparison else _catalog
	soldier = _make_actor(catalog, "rom", "legionary", "legionario")
	soldier.position = where
	soldier.rotation.y = yaw
	visual = Legionary.new()
	visual.setup(soldier, not comparison)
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
	var attack := visual.state == &"attack" and visual.elapsed < Legionary.ATTACK_DURATION
	var blocking := Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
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
		if visual.state != &"attack" and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			visual.set_state(&"attack")
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_C:
				tactical = not tactical
			KEY_B:
				comparison = not comparison
				_spawn_soldier(soldier.position, soldier.rotation.y)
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
	visual.set_state(&"guard")


func _show_equipment() -> void:
	if soldier.used_fallback:
		var kit: Dictionary = soldier.body.get_meta("kit", {})
		for slot in ["sword", "shield"]:
			if kit.has(slot):
				(kit[slot] as Node3D).visible = _equipment_visible
	else:
		soldier.show_slot("shield", _equipment_visible)
		soldier.show_slot("sword", _equipment_visible)


func _place_camera() -> void:
	var facing := Vector3(sin(_heading), 0.0, cos(_heading))
	var target := soldier.position + Vector3.UP * 1.01
	var height := 9.5 if tactical else 1.15
	camera.position = target - facing * (9.0 if tactical else 4.8) + Vector3.UP * height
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
	controls.text = ("WASD move  ·  Shift run  ·  LMB attack  ·  hold RMB block\nC camera  ·  ← → orbit  ·  B compare  ·  E equipment  ·  R reset" if _english
		else "WASD mover  ·  Shift correr  ·  Esq. atacar  ·  manter Dir. bloquear\nC câmara  ·  ← → rodar  ·  B comparar  ·  E equipamento  ·  R repor")
	stack.add_child(controls)


func _update_status() -> void:
	var mode := "M4.0" if comparison else "M4.1"
	if soldier.used_fallback or (not comparison and visual.pose == null):
		mode += " · " + ("reference" if _english else "referência")
	var names := {&"guard": "Guarda", &"walk": "Marcha", &"run": "Corrida", &"attack": "Ataque", &"block": "Bloqueio"}
	var action: String = String(visual.state).capitalize() if _english else names[visual.state]
	var view := ("Tactical" if tactical else "Third person") if _english else ("Tática" if tactical else "Terceira pessoa")
	_status.text = "%s  /  %s  /  %s" % [mode, action, view]


func _capture(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var samples := [
		["guard", &"guard", 0.38, false],
		["walk", &"walk", 0.49, false],
		["run", &"run", 0.40, false],
		["attack", &"attack", 0.52, false],
		["block", &"block", 0.52, false],
		["recovery", &"guard", 0.48, false],
		["run-side", &"run", 0.40, true],
		["block-side", &"block", 0.52, true],
		["tactical", &"guard", 0.55, false],
	]
	for version in ["m40", "m41"]:
		comparison = version == "m40"
		for sample in samples:
			_spawn_soldier(_origin, 0.0)
			_review_steps(0.75)
			if sample[0] == "recovery":
				visual.set_state(&"attack")
				_review_steps(Legionary.ATTACK_DURATION)
			visual.set_state(sample[1])
			_review_steps(sample[2])
			tactical = sample[0] == "tactical"
			_heading = -2.02 if sample[3] else PI - 0.16
			_place_camera()
			_update_status()
			for settle in 3:
				await get_tree().process_frame
				await RenderingServer.frame_post_draw
			var path := folder.path_join("%s-%s.png" % [version, sample[0]])
			if get_viewport().get_texture().get_image().save_png(path) != OK:
				printerr("Capture failed: ", path)
				get_tree().quit(1)
				return
	get_tree().quit()


func _review_steps(seconds: float) -> void:
	for index in roundi(seconds * 60.0):
		visual.step(1.0 / 60.0)
