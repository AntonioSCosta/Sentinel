class_name Swing
extends RefCounted
## Blade-arc geometry: a direct port of src/swing.js of the Three.js game (same numbers).
## Local frame of the attacker: x = his right, y = up, z = forward, origin at the feet.
## to_world() converts to Godot (the node's +X is the fighter's LEFT when it faces +Z).

const SHOULDER := Vector3(0.2, 1.45, 0.0)
const ARM := 0.55
const BLADE := 0.7

static func ease_(p: float) -> float:
	return p * p * (3.0 - 2.0 * p)

## Unit direction of the blade (from the shoulder) at swing progress p in [0,1].
static func blade_dir(dir: StringName, p: float) -> Vector3:
	var q := ease_(clampf(p, 0.0, 1.0))
	match dir:
		&"up":
			var a := 1.9 + (-0.55 - 1.9) * q
			return Vector3(-0.15, sin(a), cos(a)).normalized()
		&"left":
			var b := -1.75 + (1.2 + 1.75) * q
			return Vector3(sin(b), -0.15, cos(b)).normalized()
		&"right":
			var b2 := 1.75 + (-1.2 - 1.75) * q
			return Vector3(sin(b2), -0.15, cos(b2)).normalized()
	return Vector3(-0.12, -0.08, 1.0).normalized()  # thrust

## Hand and blade tip (local) at progress p.
static func blade_segment(dir: StringName, p: float) -> Array[Vector3]:
	var v := blade_dir(dir, p)
	var hand: Vector3
	if dir == &"thrust":
		hand = SHOULDER + v * (0.15 + 0.4 * ease_(clampf(p, 0.0, 1.0)))
	else:
		hand = SHOULDER + v * ARM
	return [hand, hand + v * BLADE]

## Damage factor by where on the arc the blade connects: glancing at the ends, full mid-swing.
static func glance(p: float) -> float:
	return 0.4 + 0.6 * sin(PI * clampf(p, 0.0, 1.0))

## Local (his right, up, forward) -> Godot node-local coordinates of a node whose +Z is forward.
static func to_node(l: Vector3) -> Vector3:
	return Vector3(-l.x, l.y, l.z)
