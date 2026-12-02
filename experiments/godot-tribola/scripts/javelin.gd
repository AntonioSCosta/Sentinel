class_name Javelin
extends Node3D
## T2.2: a javelin thrown by Viriato along the direction he aims (no target picking). It flies as a ballistic body inside
## the fixed simulation step (Match calls `step`), hits the first Roman it meets, or sticks in the ground. The model is
## the kit's pilum, the same one the velites throw.

const SPEED := 25.0               # m/s at the hand
const GRAVITY := 9.8
const MAX_RANGE := 46.0           # the aim point is clamped here: past it the javelin falls short
const HIT_RADIUS := 0.62
const STICK_TIME := 14.0          # s a javelin stays in the ground before it is cleared
const MAX_AGE := 4.0

var match_ref: Match
var thrower: Agent
var vel := Vector3.ZERO
var stuck := false
var done := false
var _age := 0.0
var _life := 0.0

## Velocity that sends a javelin from `from` through `aim` (clamped to MAX_RANGE): the straight line plus the lift that
## cancels the drop over the flight time, so it lands where the cursor was.
static func launch_velocity(from: Vector3, aim: Vector3) -> Vector3:
	var to := aim - from
	var d := to.length()
	if d < 0.5: return Vector3(0, 0, 0)
	d = minf(d, MAX_RANGE)
	var dir := to.normalized()
	var t := d / SPEED
	return dir * SPEED + Vector3(0, 0.5 * GRAVITY * t, 0)

## The point under the aim: the camera's ray until it meets the ground or a Roman (never Viriato's own side), else
## a point 40 m along it.
static func aim_point(cam: Camera3D, m: Match, hero: Agent) -> Vector3:
	var o := cam.global_position
	var d := -cam.global_transform.basis.z
	for i in range(1, 140):
		var q := o + d * (0.5 * i)
		if q.y <= m.terrain.height_at(q.x, q.z): return q
		for t in m.agents:
			if t.side != "rom" or not t.alive or t.gone: continue
			if absf(q.y - (t.position.y + 1.0)) < 1.0 and Vector2(q.x - t.position.x, q.z - t.position.z).length() < HIT_RADIUS:
				return q
	return o + d * 40.0

## The flight path for the aiming line: points every 0.05 s until the ground (or 2.2 s).
static func path(from: Vector3, v: Vector3, m: Match) -> PackedVector3Array:
	var pts := PackedVector3Array([from])
	var p := from
	var vv := v
	for i in 44:
		vv.y -= GRAVITY * 0.05
		p += vv * 0.05
		pts.append(p)
		if p.y <= m.terrain.height_at(p.x, p.z): break
	return pts

func step(dt: float) -> void:
	if done: return
	if stuck:
		_life -= dt
		if _life <= 0.0: done = true; queue_free()
		return
	_age += dt
	vel.y -= GRAVITY * dt
	var from := position
	position += vel * dt
	if vel.length() > 0.1: look_at(position + vel, Vector3.UP, true)
	var m := match_ref
	for t in m.agents:
		if t.side != "rom" or not t.alive or t.gone: continue
		for p in [position, from.lerp(position, 0.5)]:
			if absf(p.y - (t.position.y + 1.0)) < 1.0 and Vector2(p.x - t.position.x, p.z - t.position.z).length() < HIT_RADIUS:
				m.javelin_hit(thrower, t, position)
				done = true; queue_free()
				return
	var ground := m.terrain.height_at(position.x, position.z)
	if position.y <= ground + 0.05:
		position.y = ground + 0.05
		stuck = true; _life = STICK_TIME
		m.sfx.play("stone_hit", position, -8.0)
		Fx.burst(m, position, Fx.DUST, 8, 2.0, 0.14)
	elif _age > MAX_AGE:
		done = true; queue_free()
