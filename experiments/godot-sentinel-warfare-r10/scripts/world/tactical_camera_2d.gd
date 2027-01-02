class_name TacticalCamera2D
extends Camera2D
## Smooth pixel-crisp 2D tactical camera for Eagles' Road.
## Supports WASD/Arrow panning, Middle-drag / Space-drag panning, cursor-anchored zoom (1.4x..4.0x),
## and optional trauma shake on ambush signals / clashes.

const MIN_ZOOM := 1.45
const MAX_ZOOM := 3.8
const PAN_SPEED := 340.0

var goal_pos := Vector2(EaglesRoadMap.W_PX * 0.45, EaglesRoadMap.H_PX * 0.50)
var goal_zoom := 2.35
var world_size := Vector2(EaglesRoadMap.W_PX, EaglesRoadMap.H_PX)
var min_zoom := MIN_ZOOM
var max_zoom := MAX_ZOOM
var view_margin := 24.0  # how far past the map's edge the view may go
var panel_px := 0.0      # width of a panel over the left of the screen: the view may go that much farther left
var terrain_apron := 0  # exploration only: a continuous ground border is available
var _dragging := false
var _drag_last := Vector2.ZERO
var _shake := 0.0
var _shake_left := 0.0
var _shake_duration := 0.0
var _shake_clock := 0.0

func _ready() -> void:
	position = goal_pos
	zoom = Vector2.ONE * goal_zoom
	position_smoothing_enabled = false
	make_current()

func frame(p: Vector2, z := 2.35) -> void:
	goal_zoom = _clamp_zoom(z)
	goal_pos = _clamp_pos(p, goal_zoom)
	position = goal_pos
	zoom = Vector2.ONE * goal_zoom

## A local scene follows one figure: set the goal and let `step` smooth the motion.
func follow(p: Vector2) -> void:
	goal_pos = _clamp_pos(p, goal_zoom)

## Wheel zoom around the screen centre. A follow camera keeps the figure centred, so it does not pan to the cursor.
func zoom_by(factor: float) -> void:
	goal_zoom = _clamp_zoom(goal_zoom * factor)

func set_zoom_limits(lo: float, hi: float) -> void:
	min_zoom = maxf(0.5, minf(lo, hi))
	max_zoom = maxf(min_zoom, hi)
	goal_zoom = _clamp_zoom(goal_zoom)

## With an authored apron, very large windows must not zoom far enough to
## expose the region outside the terrain. Normal battle cameras retain their limits.
func visible_min_zoom(view_size: Vector2) -> float:
	if terrain_apron <= 0:
		return min_zoom
	var visible_margin := minf(view_margin, float(terrain_apron))
	var extent := world_size + Vector2.ONE * visible_margin * 2.0
	return maxf(min_zoom, maxf(view_size.x / extent.x, view_size.y / extent.y))

func _clamp_zoom(value: float) -> float:
	if terrain_apron <= 0:
		return clampf(value, min_zoom, max_zoom)
	var lo := visible_min_zoom(get_viewport_rect().size)
	return clampf(value, lo, maxf(max_zoom, lo))

func is_dragging() -> bool:
	return _dragging

func add_shake(amount: float) -> void:
	shake(amount, 0.20)

func shake(intensity: float, duration: float) -> void:
	_shake = clampf(maxf(_shake * 0.7, intensity), 0.0, 0.85)
	_shake_duration = maxf(0.03, duration)
	_shake_left = _shake_duration

func handle_input(ev: InputEvent) -> bool:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_at(1.16, mb.position)
			return true
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at(1.0 / 1.16, mb.position)
			return true
		if mb.button_index == MOUSE_BUTTON_MIDDLE or (mb.button_index == MOUSE_BUTTON_LEFT and Input.is_key_pressed(KEY_ALT)):
			_dragging = mb.pressed
			_drag_last = mb.position
			return true
	elif ev is InputEventMouseMotion and _dragging:
		var mm := ev as InputEventMouseMotion
		var delta := (mm.position - _drag_last) / zoom.x
		_drag_last = mm.position
		goal_pos = _clamp_pos(goal_pos - delta, goal_zoom)
		return true
	return false

func _zoom_at(factor: float, screen_pos: Vector2) -> void:
	var old_z := goal_zoom
	var new_z := _clamp_zoom(old_z * factor)
	if is_equal_approx(old_z, new_z): return
	var vp := get_viewport_rect().size
	var offset := (screen_pos - vp * 0.5)
	var world_before := goal_pos + offset / old_z
	goal_zoom = new_z
	goal_pos = _clamp_pos(world_before - offset / new_z, new_z)

func step(dt: float, move_dir: Vector2, fast: bool) -> void:
	if terrain_apron > 0:
		goal_zoom = _clamp_zoom(goal_zoom)
		goal_pos = _clamp_pos(goal_pos, goal_zoom)
	if move_dir.length_squared() > 0.01:
		var sp := (PAN_SPEED / zoom.x) * (1.85 if fast else 1.0)
		goal_pos = _clamp_pos(goal_pos + move_dir.normalized() * sp * dt, goal_zoom)
	var k := 1.0 - exp(-dt * 14.0)
	position = position.lerp(goal_pos, k)
	var z := lerpf(zoom.x, goal_zoom, 1.0 - exp(-dt * 12.0))
	if terrain_apron > 0:
		z = _clamp_zoom(z)
		# Zoom and position interpolate at different speeds; clamp the actual
		# visible rectangle too, not only its destination.
		position = _clamp_pos(position, z)
	zoom = Vector2(z, z)
	_shake_clock += dt
	_shake_left = maxf(0.0, _shake_left - dt)
	if _shake_left > 0.0:
		var envelope := _shake_left / maxf(_shake_duration, 0.03)
		offset = Vector2(sin(_shake_clock * 67.0), cos(_shake_clock * 53.0)) * _shake * envelope * 4.5
	else:
		_shake = 0.0
		offset = Vector2.ZERO

func screen_to_world(screen_pos: Vector2) -> Vector2:
	var vp := get_viewport_rect().size
	return position + offset + (screen_pos - vp * 0.5) / zoom.x

func world_to_screen(world_pos: Vector2) -> Vector2:
	var vp := get_viewport_rect().size
	return (world_pos - position - offset) * zoom.x + vp * 0.5

func _clamp_pos(p: Vector2, z: float) -> Vector2:
	var vp := get_viewport_rect().size
	var half := (vp * 0.5) / maxf(z, 0.5)
	var min_x := minf(half.x - view_margin, world_size.x * 0.5) - panel_px / z
	var max_x := maxf(world_size.x - half.x + view_margin, world_size.x * 0.5)
	var min_y := minf(half.y - view_margin, world_size.y * 0.5)
	var max_y := maxf(world_size.y - half.y + view_margin, world_size.y * 0.5)
	return Vector2(clampf(p.x, min_x, max_x), clampf(p.y, min_y, max_y))

