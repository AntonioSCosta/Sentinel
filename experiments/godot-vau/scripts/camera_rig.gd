class_name CameraRig
extends RefCounted
## Tactical diorama camera: a GDScript port of src/tactical/proto/camera-rig.js (same constants and maths):
## zoom towards the cursor, ground-grab drag, speed proportional to distance, pitch that follows zoom, field bounds,
## never inside the relief. Pure maths: height comes from a Callable, so it is testable headless.

const MIN_DIST := 9.0
const MAX_DIST := 240.0
const MIN_PITCH := 0.3
const MAX_PITCH := 1.42
const FOV := 36.0
const MARGIN := 20.0
const CLEARANCE := 1.3
const LOOK := 0.8
const ZOOM_STEP := 0.0016
const ZOOM_TAU := 0.07
const PAN_BASE := 6.0
const PAN_PER_DIST := 0.42

var ground: Callable            # (x, y) -> height
var w := 240.0
var h := 180.0
var tx := 120.0
var ty := 90.0
var dist := 110.0
var yaw := 0.4
var pitch := 0.85
var goal_dist := 110.0
var anchor = null               # {x, y, px, py, W, H} while a zoom is in flight
var _grab = null

func _init(p_ground: Callable, p_w := 240.0, p_h := 180.0) -> void:
	ground = p_ground; w = p_w; h = p_h

static func auto_pitch(d: float) -> float:
	return lerpf(0.5, 1.1, clampf((d - 18.0) / (190.0 - 18.0), 0.0, 1.0))

func _clamp_state() -> void:
	tx = clampf(tx, -MARGIN, w + MARGIN); ty = clampf(ty, -MARGIN, h + MARGIN)
	dist = clampf(dist, MIN_DIST, MAX_DIST); pitch = clampf(pitch, MIN_PITCH, MAX_PITCH)

func target() -> Vector3:
	return Vector3(tx, ground.call(tx, ty) + LOOK, ty)

## Camera position: orbit position, raised as much as needed so no point of the ray to the target is inside the relief.
func position() -> Vector3:
	var t := target(); var cp := cos(pitch)
	var c := Vector3(t.x + sin(yaw) * cp * dist, t.y + sin(pitch) * dist, t.z + cos(yaw) * cp * dist)
	var need: float = float(ground.call(c.x, c.z)) + 2.5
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
	pitch += auto_pitch(nd) - auto_pitch(old)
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

func focus(x: float, y: float, d := 0.0) -> void:
	tx = x; ty = y
	if d > 0.0: dist = clampf(d, MIN_DIST, MAX_DIST); goal_dist = dist
	anchor = null; _clamp_state()

func update(dt: float, move := Vector2.ZERO, rot := 0.0, fast := false) -> void:
	if absf(log(goal_dist / dist)) > 5e-4:
		_apply_dist(dist * pow(goal_dist / dist, 1.0 - exp(-dt / ZOOM_TAU)))
	else:
		if goal_dist != dist: _apply_dist(goal_dist)
		anchor = null
	if move != Vector2.ZERO:
		var v := (PAN_BASE + PAN_PER_DIST * dist) * (2.0 if fast else 1.0) * dt
		var c := cos(yaw); var s := sin(yaw)
		tx += (move.x * c - move.y * s) * v; ty += (-move.x * s - move.y * c) * v; _clamp_state()
	if rot != 0.0: yaw += rot * 1.6 * dt
