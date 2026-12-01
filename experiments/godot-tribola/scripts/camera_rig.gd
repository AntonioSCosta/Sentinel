class_name CameraRig
extends RefCounted
## Tactical camera, adapted from experiments/godot-vau/scripts/camera_rig.gd (godot-vau-live @ da87861), itself a port
## of src/tactical/proto/camera-rig.js: zoom towards the cursor, ground-grab drag, speed proportional to distance and
## a pitch that follows zoom. Changes for Tribola: the camera can come down almost to eye level (low pitch at short
## distance) for a cinematic view of the gorge, and the field is 240 x 160 m. Pure maths: height comes from a Callable.

const MIN_DIST := 5.0
const MAX_DIST := 210.0
const MIN_PITCH := 0.06
const MAX_PITCH := 1.42
const FOV := 40.0
const MARGIN := 25.0
const CLEARANCE := 1.2
const LOOK := 1.2
const ZOOM_STEP := 0.0016
const ZOOM_TAU := 0.11
const ROT_TAU := 0.09     # rotation and tilt follow their goals with this time constant (s)
const PAN_TAU := 0.14     # keyboard pan accelerates and glides with this time constant (s)
const PAN_BASE := 6.0
const PAN_PER_DIST := 0.42

var ground: Callable
var w := 240.0
var h := 160.0
var tx := 120.0
var ty := 80.0
var dist := 120.0
var yaw := 0.4
var pitch := 0.85
var goal_dist := 120.0
var goal_yaw := 0.4
var goal_pitch := 0.85
var _vel := Vector2.ZERO
var anchor = null
var _grab = null

func _init(p_ground: Callable, p_w := 240.0, p_h := 160.0) -> void:
	ground = p_ground; w = p_w; h = p_h

## Pitch that follows zoom: near eye level when close, steeper when far.
static func auto_pitch(d: float) -> float:
	return lerpf(0.10, 1.05, clampf((d - 6.0) / (180.0 - 6.0), 0.0, 1.0))

func _clamp_state() -> void:
	tx = clampf(tx, -MARGIN, w + MARGIN); ty = clampf(ty, -MARGIN, h + MARGIN)
	dist = clampf(dist, MIN_DIST, MAX_DIST); pitch = clampf(pitch, MIN_PITCH, MAX_PITCH)
	goal_pitch = clampf(goal_pitch, MIN_PITCH, MAX_PITCH)

func target() -> Vector3:
	return Vector3(tx, float(ground.call(tx, ty)) + LOOK, ty)

## Orbit position, raised so that no point of the ray to the target is inside the relief.
func position() -> Vector3:
	var t := target(); var cp := cos(pitch)
	var c := Vector3(t.x + sin(yaw) * cp * dist, t.y + sin(pitch) * dist, t.z + cos(yaw) * cp * dist)
	var need: float = float(ground.call(c.x, c.z)) + 1.6
	for k in range(1, 17):
		var u := k / 16.0
		var x := t.x + (c.x - t.x) * u; var z := t.z + (c.z - t.z) * u
		need = maxf(need, t.y + (float(ground.call(x, z)) + CLEARANCE - t.y) / u)
	c.y = maxf(c.y, need)
	return c

func ray(px: float, py: float, W: float, H: float) -> Array:
	var c := position(); var t := target(); var tn := tan(deg_to_rad(FOV) * 0.5)
	var f := (t - c).normalized()
	var r := Vector3(-f.z, 0, f.x).normalized()
	var u := r.cross(f)
	var nx_ := 2.0 * px / W - 1.0; var ny_ := 1.0 - 2.0 * py / H
	var d := (f + r * (nx_ * tn * (W / H)) + u * (ny_ * tn)).normalized()
	return [c, d]

## Ground point under a screen point (ray-march + bisection over the height field); null if it points at the sky.
func pick(px: float, py: float, W: float, H: float):
	var rd := ray(px, py, W, H); var o: Vector3 = rd[0]; var dr: Vector3 = rd[1]
	var prev := 0.0; var t := 0.0
	while t < 1100.0:
		if o.y + dr.y * t <= float(ground.call(o.x + dr.x * t, o.z + dr.z * t)):
			var a := prev; var b := t
			for k in 16:
				var m := (a + b) * 0.5
				if o.y + dr.y * m <= float(ground.call(o.x + dr.x * m, o.z + dr.z * m)): b = m
				else: a = m
			return Vector2(o.x + dr.x * b, o.z + dr.z * b)
		prev = t; t += 1.5
	return null

func _apply_dist(nd: float) -> void:
	var old := dist; nd = clampf(nd, MIN_DIST, MAX_DIST)
	var dp := auto_pitch(nd) - auto_pitch(old)
	pitch += dp; goal_pitch += dp
	if anchor != null:
		var k := nd / old
		tx = anchor["x"] + (tx - anchor["x"]) * k; ty = anchor["y"] + (ty - anchor["y"]) * k
	dist = nd; _clamp_state()
	if anchor != null:
		for i in 3:
			var p = pick(anchor["px"], anchor["py"], anchor["W"], anchor["H"])
			if p == null: break
			tx += anchor["x"] - p.x; ty += anchor["y"] - p.y; _clamp_state()

## Mouse wheel: `delta_y` > 0 zooms out. The ground point under the cursor stays under the cursor.
func zoom(delta_y: float, px: float, py: float, W: float, H: float) -> void:
	var f := exp(clampf(delta_y, -400.0, 400.0) * ZOOM_STEP)
	goal_dist = clampf((dist if absf(goal_dist - dist) < 1e-6 else goal_dist) * f, MIN_DIST, MAX_DIST)
	var p = pick(px, py, W, H)
	anchor = null if p == null else {"x": p.x, "y": p.y, "px": px, "py": py, "W": W, "H": H}

func grab_start(px: float, py: float, W: float, H: float) -> void:
	var p = pick(px, py, W, H); _grab = null if p == null else p; anchor = null; goal_dist = dist

func grab_move(px: float, py: float, W: float, H: float) -> void:
	if _grab == null: return
	for i in 4:
		var p = pick(px, py, W, H)
		if p == null: return
		tx += _grab.x - p.x; ty += _grab.y - p.y; _clamp_state()

func grab_end() -> void:
	_grab = null

## Jump to a framed view (used by the screenshot mode and the view keys).
func frame(x: float, y: float, d: float, p_yaw: float, p_pitch: float) -> void:
	tx = x; ty = y; dist = clampf(d, MIN_DIST, MAX_DIST); goal_dist = dist; yaw = p_yaw; pitch = p_pitch
	goal_yaw = yaw; goal_pitch = pitch; _vel = Vector2.ZERO
	anchor = null; _clamp_state()

## Mouse rotation and tilt: move the goals; update() glides towards them.
func turn(d_yaw: float, d_pitch: float) -> void:
	goal_yaw += d_yaw
	goal_pitch = clampf(goal_pitch + d_pitch, MIN_PITCH, MAX_PITCH)

func update(dt: float, move := Vector2.ZERO, rot := 0.0, tilt := 0.0, fast := false) -> void:
	if absf(log(goal_dist / dist)) > 5e-4:
		_apply_dist(dist * pow(goal_dist / dist, 1.0 - exp(-dt / ZOOM_TAU)))
	else:
		if goal_dist != dist: _apply_dist(goal_dist)
		anchor = null
	# keyboard pan with acceleration and glide (speed grows with distance)
	var target := move.normalized() * (PAN_BASE + PAN_PER_DIST * dist) * (2.2 if fast else 1.0)
	_vel = _vel.lerp(target, 1.0 - exp(-dt / PAN_TAU))
	if _vel.length() > 0.01:
		var c := cos(yaw); var s := sin(yaw)
		tx += (_vel.x * c - _vel.y * s) * dt; ty += (-_vel.x * s - _vel.y * c) * dt; _clamp_state()
	if rot != 0.0: goal_yaw += rot * 1.5 * dt
	if tilt != 0.0: goal_pitch = clampf(goal_pitch + tilt * 0.8 * dt, MIN_PITCH, MAX_PITCH)
	var k := 1.0 - exp(-dt / ROT_TAU)
	yaw += (goal_yaw - yaw) * k
	pitch = clampf(pitch + (goal_pitch - pitch) * k, MIN_PITCH, MAX_PITCH)
