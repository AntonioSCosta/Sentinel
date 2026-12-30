class_name WorldCamera
extends Camera2D
## Navigable strategic map camera: WASD/Arrow/right-or-middle-drag panning,
## smooth damped mouse-wheel and +/- zoom between regional and local views,
## and strict clamping to world boundaries.

signal zoom_changed(new_zoom: float)

@export var min_zoom := 0.48
@export var max_zoom := 2.40
@export var pan_speed := 660.0
@export var zoom_step := 0.14
@export var zoom_smoothing := 14.0

var world_bounds := Rect2(0, 0, 2688, 1792)
var _dragging := false
var _drag_last := Vector2.ZERO
var _target_zoom := 1.0


func _ready() -> void:
	enabled = true
	_target_zoom = clampf(zoom.x, min_zoom, max_zoom)
	zoom = Vector2(_target_zoom, _target_zoom)


func set_world_bounds(bounds: Rect2) -> void:
	world_bounds = bounds
	_clamp_position()


func focus_world_point(world_px: Vector2, new_zoom: float = -1.0) -> void:
	if new_zoom > 0.0:
		_target_zoom = clampf(new_zoom, min_zoom, max_zoom)
		zoom = Vector2(_target_zoom, _target_zoom)
		zoom_changed.emit(zoom.x)
	global_position = world_px
	_clamp_position()


func adjust_zoom(delta_steps: float, immediate: bool = false) -> void:
	var factor := pow(1.0 + zoom_step, delta_steps)
	_target_zoom = clampf(_target_zoom * factor, min_zoom, max_zoom)
	if immediate:
		zoom = Vector2(_target_zoom, _target_zoom)
		zoom_changed.emit(zoom.x)
		_clamp_position()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			adjust_zoom(1.0)
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			adjust_zoom(-1.0)
			get_viewport().set_input_as_handled()
		elif mb.button_index in [MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
			_dragging = mb.pressed
			_drag_last = mb.position
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		var delta := (mm.position - _drag_last) / maxf(0.1, zoom.x)
		global_position -= delta
		_drag_last = mm.position
		_clamp_position()
	elif event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode in [KEY_EQUAL, KEY_KP_ADD]:
			adjust_zoom(1.0)
		elif ke.keycode in [KEY_MINUS, KEY_KP_SUBTRACT]:
			adjust_zoom(-1.0)


func _process(delta: float) -> void:
	var zoom_diff := absf(zoom.x - _target_zoom)
	if zoom_diff > 0.001:
		var t := 1.0 - exp(-zoom_smoothing * delta)
		var next_z := lerpf(zoom.x, _target_zoom, t)
		if absf(next_z - _target_zoom) < 0.002:
			next_z = _target_zoom
		zoom = Vector2(next_z, next_z)
		_clamp_position()
		zoom_changed.emit(zoom.x)

	var move := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		move.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		move.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		move.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		move.x += 1.0
	if move != Vector2.ZERO:
		global_position += move.normalized() * (pan_speed / maxf(0.25, zoom.x)) * delta
		_clamp_position()


func _clamp_position() -> void:
	var vp := get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	var half := (vp * 0.5) / maxf(0.1, zoom.x)
	var min_x := world_bounds.position.x + minf(half.x, world_bounds.size.x * 0.5)
	var max_x := world_bounds.end.x - minf(half.x, world_bounds.size.x * 0.5)
	var min_y := world_bounds.position.y + minf(half.y, world_bounds.size.y * 0.5)
	var max_y := world_bounds.end.y - minf(half.y, world_bounds.size.y * 0.5)
	global_position.x = clampf(global_position.x, minf(min_x, max_x), maxf(min_x, max_x))
	global_position.y = clampf(global_position.y, minf(min_y, max_y), maxf(min_y, max_y))
