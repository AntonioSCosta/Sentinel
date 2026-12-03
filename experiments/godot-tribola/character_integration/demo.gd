extends Node3D

const Catalog := preload("res://character_integration/catalog.gd")
const Presenter := preload("res://character_integration/presenter.gd")
const ORIGIN_X := Valley.GORGE_X - 12.0
const TEST_UNITS := [
	["rom", "legionary", "legionario", "Roman Heavy"],
	["lus", "warrior", "espadeiro", "Lusitanian Light"],
]

var valley := Valley.new()
var terrain: Terrain
var actors: Array[Presenter] = []
var camera := Camera3D.new()
var moving := false
var legacy := false
var distance := 0.0
var _catalog := Catalog.new()
var _troops: Troops
var _equipment_visible := true
var _view_index := 0
var _status: Label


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
	add_child(camera)
	camera.fov = 43.0
	camera.far = 2400.0
	camera.current = true
	_make_ui()
	_spawn()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture="):
			_capture.call_deferred(argument.trim_prefix("--capture="))


func _spawn() -> void:
	for actor in actors:
		actor.free()
	actors.clear()
	distance = 0.0
	for unit in TEST_UNITS:
		var actor := Presenter.new()
		actor.name = unit[3].replace(" ", "")
		add_child(actor)
		actor.setup(_catalog, _catalog.profile_for(unit[0], unit[1], unit[2]), ["sword", "shield"],
			_legacy_visual.bind(unit[2]), legacy)
		actors.append(actor)
		actor.play_visual("walk" if moving else "idle")
		_show_equipment(actor)
	_place()
	_update_status()


func _legacy_visual(outfit: String) -> Node3D:
	if _troops == null:
		_troops = Troops.new()
	var instance := _troops.make_man(outfit, 0)
	var kit: Dictionary = instance.get_meta("kit", {})
	for slot in ["pole", "javelin"]:
		if kit.has(slot):
			(kit[slot] as Node3D).hide()
	return instance


func _place() -> void:
	var center_x := ORIGIN_X + distance
	var center_z := valley.road_z(center_x)
	for index in actors.size():
		var x := center_x + (float(index) - 0.5) * 1.65
		var z := valley.road_z(x) - (float(index) - 0.5) * 0.46
		actors[index].position = Vector3(x, terrain.height_at(x, z), z)
		var travel := Vector3(1.0, 0.0, valley.road_z(x + 1.0) - valley.road_z(x))
		actors[index].rotation.y = atan2(travel.x, travel.z) if moving else 0.0
	var aim := Vector3(center_x, terrain.height_at(center_x, center_z) + 1.0, center_z)
	var views := [Vector3(0.9, 0.68, 5.5), Vector3(4.0, 1.0, 3.75), Vector3(-3.1, 3.5, 6.5)]
	camera.position = aim + views[_view_index]
	camera.look_at(aim)
	RenderingServer.global_shader_parameter_set("lod_cam", camera.position)


func _process(delta: float) -> void:
	if moving and not actors.is_empty():
		distance += delta * 1.2
		if distance > 14.0:
			distance = 0.0
		_place()


func set_moving(enabled: bool) -> void:
	moving = enabled
	for actor in actors:
		actor.play_visual("walk" if moving else "idle")
	_place()
	_update_status()


func _make_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var stack := VBoxContainer.new()
	stack.position = Vector2(26, 22)
	stack.add_theme_constant_override("separation", 9)
	layer.add_child(stack)
	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 19)
	_status.add_theme_color_override("font_shadow_color", Color(0.02, 0.025, 0.03, 0.98))
	_status.add_theme_constant_override("shadow_offset_x", 2)
	_status.add_theme_constant_override("shadow_offset_y", 2)
	stack.add_child(_status)
	var buttons := HBoxContainer.new()
	stack.add_child(buttons)
	_button(buttons, "Rest / Walk", func(): set_moving(not moving))
	_button(buttons, "Camera", func(): _view_index = (_view_index + 1) % 3; _place())
	_button(buttons, "Equipment", func(): _toggle_equipment())
	_button(buttons, "Tribola fallback", func(): legacy = not legacy; _spawn())


func _button(container: HBoxContainer, title: String, action: Callable) -> void:
	var control := Button.new()
	control.text = title
	control.pressed.connect(action)
	container.add_child(control)


func _toggle_equipment() -> void:
	_equipment_visible = not _equipment_visible
	for actor in actors:
		_show_equipment(actor)


func _show_equipment(actor: Presenter) -> void:
	if actor.used_fallback:
		var kit: Dictionary = actor.body.get_meta("kit", {})
		for slot in ["sword", "shield"]:
			if kit.has(slot):
				(kit[slot] as Node3D).visible = _equipment_visible
	else:
		actor.show_slot("shield", _equipment_visible)
		actor.show_slot("sword", _equipment_visible)


func _update_status() -> void:
	var lines := PackedStringArray(["Tribola · Character integration / " + ("Walk" if moving else "Rest")])
	for index in actors.size():
		lines.append(TEST_UNITS[index][3] + " · " + actors[index].status)
	_status.text = "\n".join(lines)


func _capture(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	await get_tree().create_timer(1.25).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(folder.path_join("01-rest.png"))
	set_moving(true)
	await get_tree().create_timer(0.85).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(folder.path_join("02-walk.png"))
	get_tree().quit()
