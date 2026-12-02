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
const TARGET_TAU := 0.05  # the look-at height follows the (already averaged) ground this fast: a longer lag made a
                          # wheel zoom bob, the distance changing at once and the height catching up after
const LIFT_UP := 0.12     # the extra height to see over a rise grows this fast (s)...
const LIFT_DOWN := 0.5    # ...and falls back this slowly, so it does not bounce on every crest
const FLOOR := 1.0        # the camera rides this far over the ground around it and a little ahead of where it goes
const HARD := 0.4         # and never comes closer than this to the ground right under it, in any frame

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
var _th := NAN            # smoothed ground height under the target
var _lift := 0.0          # smoothed extra height so the line of sight clears the relief
var _floor_s := NAN       # smoothed floor (ground around and ahead of the camera + FLOOR)
var _prev_orb := Vector3.INF
var _cvel := Vector2.ZERO # camera ground speed, for looking ahead

func _init(p_ground: Callable, p_w := 240.0, p_h := 160.0) -> void:
	ground = p_ground; w = p_w; h = p_h

## Pitch that follows zoom: near eye level when close, steeper when far.
static func auto_pitch(d: float) -> float:
	return lerpf(0.10, 1.05, clampf((d - 6.0) / (180.0 - 6.0), 0.0, 1.0))

func _clamp_state() -> void:
	tx = clampf(tx, -MARGIN, w + MARGIN); ty = clampf(ty, -MARGIN, h + MARGIN)
	dist = clampf(dist, MIN_DIST, MAX_DIST); pitch = clampf(pitch, MIN_PITCH, MAX_PITCH)
	goal_pitch = clampf(goal_pitch, MIN_PITCH, MAX_PITCH)

## The ground height under the target: the mean of the point and four around it, so one rock is not a step.
func _ground_avg(x: float, z: float) -> float:
	var sum := float(ground.call(x, z)) * 2.0
	for o in [Vector2(3.5, 0), Vector2(-3.5, 0), Vector2(0, 3.5), Vector2(0, -3.5), Vector2(3.5, 3.5), Vector2(-3.5, 3.5), Vector2(3.5, -3.5), Vector2(-3.5, -3.5)]:
		sum += float(ground.call(x + o.x, z + o.y))
	return sum / 10.0

func target() -> Vector3:
	var h := _th if not is_nan(_th) else _ground_avg(tx, ty)
	return Vector3(tx, h + LOOK, ty)

func _orbit() -> Vector3:
	var t := target(); var cp := cos(pitch)
	return Vector3(t.x + sin(yaw) * cp * dist, t.y + sin(pitch) * dist, t.z + cos(yaw) * cp * dist)

## Height the camera needs for its line of sight to clear the relief. Only the outer 70 % of the line counts: a rise
## close to the target may hide a little ground for a moment, instead of throwing the camera up tens of metres (T2V.1:
## the old 1/16 sample multiplied a 4 m bump by 16).
func _sight_need(t: Vector3, c: Vector3) -> float:
	var need := -INF
	for k in range(5, 17):
		var u := k / 16.0
		var x := t.x + (c.x - t.x) * u; var z := t.z + (c.z - t.z) * u
		need = maxf(need, t.y + (float(ground.call(x, z)) + CLEARANCE - t.y) / u)
	return need

## Highest ground on a ring around a point (wider when far).
func _ring_max(x: float, z: float, r: float) -> float:
	var f := float(ground.call(x, z))
	for k in 8:
		var a := k * TAU / 8.0
		f = maxf(f, float(ground.call(x + cos(a) * r, z + sin(a) * r)))
	return f

## The floor the camera rides: the ground around it and where it will be in a quarter and half a second (T2V.1 took
## the ring under the camera only and applied it raw, so panning low over the hill climbed in steps of 2-3 m).
func _floor_target(c: Vector3) -> float:
	var r := 1.2 + dist * 0.04
	var f := _ring_max(c.x, c.z, r)
	for ahead in [0.25, 0.5]:
		var q: Vector2 = Vector2(c.x, c.z) + _cvel * float(ahead)
		f = maxf(f, _ring_max(q.x, q.y, r))
	return f + FLOOR

## The ground right under and around the camera: the line no frame crosses.
func _hard(c: Vector3) -> float:
	return _ring_max(c.x, c.z, 0.6) + HARD

## Orbit position: the smoothed lift over the relief and the smoothed floor, then the hard limit (never in the hill).
func position() -> Vector3:
	var c := _orbit()
	c.y += _lift
	var fs := _floor_s if not is_nan(_floor_s) else _floor_target(c)
	c.y = maxf(c.y, maxf(fs, _hard(c)))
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

## Where the screen ray meets the horizontal plane at height `h` (drag and zoom anchor: a plane never gives the far,
## grazing hits that the hillside gave). Null at or above the horizon: that event moves nothing, the next one will.
func _plane_hit(px: float, py: float, W: float, H: float, h: float):
	var rd := ray(px, py, W, H); var o: Vector3 = rd[0]; var d: Vector3 = rd[1]
	if d.y > -0.03: return null
	var t := (h - o.y) / d.y
	if t <= 0.0: return null
	return Vector2(o.x + d.x * t, o.z + d.z * t)

func _step(dx: float, dz: float, cap: float) -> void:
	var v := Vector2(dx, dz)
	if v.length() > cap: v = v.normalized() * cap
	tx += v.x; ty += v.y; _clamp_state()

func _apply_dist(nd: float) -> void:
	var old := dist; nd = clampf(nd, MIN_DIST, MAX_DIST)
	var dp := auto_pitch(nd) - auto_pitch(old)
	pitch += dp; goal_pitch += dp
	if anchor != null:
		var k := nd / old
		tx = anchor["x"] + (tx - anchor["x"]) * k; ty = anchor["y"] + (ty - anchor["y"]) * k
	dist = nd; _clamp_state()
	if anchor != null:
		# one damped correction a frame: three full ones a frame overshot against the lift and the view bobbed
		var p = _plane_hit(anchor["px"], anchor["py"], anchor["W"], anchor["H"], anchor["h"])
		if p != null: _step((anchor["x"] - p.x) * 0.5, (anchor["y"] - p.y) * 0.5, 2.0 + dist * 0.1)

## Mouse wheel: `delta_y` > 0 zooms out. The ground point under the cursor stays under the cursor (unless it is a far,
## grazing point on a hillside: then the zoom goes to the centre of the view).
func zoom(delta_y: float, px: float, py: float, W: float, H: float) -> void:
	var f := exp(clampf(delta_y, -400.0, 400.0) * ZOOM_STEP)
	goal_dist = clampf((dist if absf(goal_dist - dist) < 1e-6 else goal_dist) * f, MIN_DIST, MAX_DIST)
	var p = pick(px, py, W, H)
	anchor = null
	if p != null and Vector2(p.x - tx, p.y - ty).length() < dist * 2.5 + 20.0:
		anchor = {"x": p.x, "y": p.y, "h": float(ground.call(p.x, p.y)), "px": px, "py": py, "W": W, "H": H}

func grab_start(px: float, py: float, W: float, H: float) -> void:
	var p = pick(px, py, W, H); anchor = null; goal_dist = dist
	_grab = null if p == null else Vector3(p.x, float(ground.call(p.x, p.y)), p.y)

## Drag: the grabbed point follows the cursor on its own horizontal plane; a step is capped so one odd event cannot
## throw the view across the map.
func grab_move(px: float, py: float, W: float, H: float) -> void:
	if _grab == null: return
	for i in 3:
		var p = _plane_hit(px, py, W, H, _grab.y)
		if p == null: return
		_step(_grab.x - p.x, _grab.z - p.y, maxf(4.0, dist * 0.3))

func grab_end() -> void:
	_grab = null

## Jump to a framed view (used by the screenshot mode and the view keys).
func frame(x: float, y: float, d: float, p_yaw: float, p_pitch: float) -> void:
	tx = x; ty = y; dist = clampf(d, MIN_DIST, MAX_DIST); goal_dist = dist; yaw = p_yaw; pitch = p_pitch
	goal_yaw = yaw; goal_pitch = pitch; _vel = Vector2.ZERO
	anchor = null; _clamp_state()
	_th = _ground_avg(tx, ty)
	var o := _orbit()
	_lift = maxf(0.0, _sight_need(target(), o) - o.y)
	_cvel = Vector2.ZERO; _prev_orb = Vector3.INF
	_floor_s = _floor_target(o)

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
	# the look-at height and the lift over the relief glide; the floor in position() does not
	var raw := _ground_avg(tx, ty)
	_th = raw if is_nan(_th) else _th + (raw - _th) * (1.0 - exp(-dt / TARGET_TAU))
	var orb := _orbit()
	var want := maxf(0.0, _sight_need(target(), orb) - orb.y)
	_lift += (want - _lift) * (1.0 - exp(-dt / (LIFT_UP if want > _lift else LIFT_DOWN)))
	if _prev_orb != Vector3.INF and dt > 0.0:
		var v := Vector2(orb.x - _prev_orb.x, orb.z - _prev_orb.z) / dt
		_cvel = _cvel.lerp(v, 1.0 - exp(-dt / 0.1))
	_prev_orb = orb
	var ft := _floor_target(orb)
	_floor_s = ft if is_nan(_floor_s) else _floor_s + (ft - _floor_s) * (1.0 - exp(-dt / (0.07 if ft > _floor_s else 0.35)))
