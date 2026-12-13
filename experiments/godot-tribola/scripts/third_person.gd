class_name ThirdPerson
extends RefCounted
## T2V: Viriato seen over the shoulder. Owns the camera (mouse look, a boom that never goes under the ground) and
## turns keys and mouse buttons into the PlayerController's input fields. The simulation is not paused or touched by
## this: the same Match runs under both cameras.
##
## Controls: WASD walk, Shift run, mouse look, left button strike (hold to charge, release to land it), right button
## shield, Space the ambush signal, V back to the tactical camera.

const DIST := 3.3                 # boom length, m
const PIVOT_H := 1.55             # the camera orbits a point this high over his feet
const SHOULDER := 0.45            # and sits this far to his right
const FOV := 62.0
const SENS := Vector2(0.0030, 0.0022)
const PITCH_MIN := -0.45          # looking up
const PITCH_MAX := 0.85           # looking down

var active := false
var scripted := false             # evidence bot: it writes the controller's input itself
var yaw := 0.0
var pitch := 0.28
var hero: Agent
var pc: PlayerController
var terrain: Terrain
var _fov_saved := 0.0
var _dist := DIST
var kick := 0.0                   # a blow given or taken: the view punches in a few degrees and settles

func _init(p_terrain: Terrain) -> void:
	terrain = p_terrain

## Take the controls: the camera starts behind him, looking the way he faces.
func enter(a: Agent, cam: Camera3D, p_pc: PlayerController) -> void:
	hero = a; pc = p_pc
	pc.attach(a)
	active = true
	yaw = a.yaw
	_fov_saved = cam.fov
	cam.fov = FOV
	_dist = DIST
	Input.mouse_mode = Input.mouse_mode if scripted else Input.MOUSE_MODE_CAPTURED

## Generic unit entry used by TacticalCommandLab (duck-typed hero with `.yaw` and controller with `.move`, `.run`, `.aim_yaw`).
var _lab_hero: Node3D
var _lab_pc: Object

func enter_unit(unit: Node3D, cam: Camera3D, controller: Object) -> void:
	_lab_hero = unit
	_lab_pc = controller
	if _lab_pc != null and _lab_pc.has_method("attach"):
		_lab_pc.call("attach", unit)
	active = true
	yaw = float(unit.get("yaw"))
	pitch = 0.25
	_fov_saved = cam.fov
	cam.fov = FOV
	_dist = DIST
	if not scripted:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func exit(cam: Camera3D) -> void:
	if not active: return
	active = false
	if pc != null:
		pc.detach()
		pc = null
	if _lab_pc != null and _lab_pc.has_method("detach"):
		_lab_pc.call("detach")
	_lab_pc = null
	_lab_hero = null
	hero = null
	cam.fov = _fov_saved
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

## Mouse look; returns true if the event was used.
func input(ev: InputEvent) -> bool:
	if not active: return false
	if ev is InputEventMouseMotion:
		var mm := ev as InputEventMouseMotion
		yaw -= mm.relative.x * SENS.x
		pitch = clampf(pitch + mm.relative.y * SENS.y, PITCH_MIN, PITCH_MAX)
		return true
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if pc != null:
			if mb.button_index == MOUSE_BUTTON_LEFT: pc.attack_down = mb.pressed; return true
			if mb.button_index == MOUSE_BUTTON_RIGHT: pc.block_down = mb.pressed; return true
		return false
	return false

## Called every frame while active: keys to input, then the camera.
func update(dt: float, cam: Camera3D, w: bool, s: bool, a: bool, d: bool, shift: bool) -> void:
	var h: Node3D = hero if hero != null else _lab_hero
	var ctrl: Object = pc if pc != null else _lab_pc
	if not active or h == null or ctrl == null: return
	if not scripted:
		var fwd := Vector2(sin(yaw), cos(yaw))
		var left := Vector2(cos(yaw), -sin(yaw))
		var mv := fwd * ((1.0 if w else 0.0) - (1.0 if s else 0.0)) + left * ((1.0 if a else 0.0) - (1.0 if d else 0.0))
		ctrl.set("move", mv.normalized() if mv.length() > 0.1 else Vector2.ZERO)
		ctrl.set("run", shift)
	ctrl.set("aim_yaw", yaw)
	_place_for(h, dt, cam)
	if pc != null and (pc.aiming or pc.state == PlayerController.S.THROW):
		pc.aim_point = Javelin.aim_point(cam, hero.match_ref, hero)

## The boom: from the pivot back along the look direction, shortened where the ground would be in the way.
func place(dt: float, cam: Camera3D) -> void:
	var h: Node3D = hero if hero != null else _lab_hero
	if h != null: _place_for(h, dt, cam)

func _place_for(h: Node3D, dt: float, cam: Camera3D) -> void:
	var base := h.position + Vector3(0, PIVOT_H, 0)
	var look := Vector3(sin(yaw) * cos(pitch), -sin(pitch), cos(yaw) * cos(pitch))
	var right := Vector3(-cos(yaw), 0.0, sin(yaw))
	var pivot := base + right * SHOULDER
	var want := DIST
	for k in range(1, 9):
		var u := float(k) / 8.0
		var p := pivot - look * (DIST * u)
		if terrain.height_at(p.x, p.z) + 0.35 > p.y:
			want = maxf(DIST * (u - 1.0 / 8.0), 0.9)
			break
	_dist = lerpf(_dist, want, 1.0 - exp(-dt * (14.0 if want < _dist else 4.0)))
	var pos := pivot - look * _dist
	pos.y = maxf(pos.y, terrain.height_at(pos.x, pos.z) + 0.4)
	cam.global_position = pos
	cam.look_at(pivot + look * 12.0, Vector3.UP)
	cam.fov = FOV - kick * 4.0
	kick = move_toward(kick, 0.0, dt * 3.5)
