class_name Moves
extends RefCounted
## Hand-authored Warband-style moves: a port of src/moves.js (same numbers, in degrees).
## BODY: pelvis/spine/neck rotations [pitch, yaw, roll]. ARM: hand position and blade direction in the
## fighter frame (x = his right, y = up, z = forward); `pole` is the way the elbow points.

const BONES := [&"pelvis", &"spine", &"neck"]
const BLOCK_IN := 0.12
const HOLD_OVERDRAW := 0.12
const JOIN := 0.4
const DOWN_OUT := Vector3(0.6, -1.0, -0.1)

const MOVES := {
	&"right": {
		&"windup": {&"pelvis": [0, -16, 0], &"spine": [-6, -38, -4], &"neck": [0, 22, 0]},
		&"mid": {&"pelvis": [4, 6, 0], &"spine": [8, 4, 0], &"neck": [0, -4, 0]},
		&"follow": {&"pelvis": [6, 18, 0], &"spine": [12, 40, 4], &"neck": [0, -24, 0]},
	},
	&"left": {
		&"windup": {&"pelvis": [0, 14, 0], &"spine": [-4, 34, 4], &"neck": [0, -24, 0]},
		&"mid": {&"pelvis": [4, -6, 0], &"spine": [8, -4, 0], &"neck": [0, 2, 0]},
		&"follow": {&"pelvis": [6, -12, 0], &"spine": [10, -24, -4], &"neck": [0, 16, 0]},
	},
	&"up": {
		&"windup": {&"pelvis": [0, -10, 0], &"spine": [-7, -8, 0], &"neck": [5, 6, 0]},
		&"mid": {&"pelvis": [5, 0, 0], &"spine": [8, 8, 0], &"neck": [-4, -4, 0]},
		&"follow": {&"pelvis": [8, 8, 0], &"spine": [14, 20, 0], &"neck": [-10, -12, 0]},
	},
	&"thrust": {
		&"windup": {&"pelvis": [0, -14, 0], &"spine": [0, -22, 0], &"neck": [0, 18, 0]},
		&"mid": {&"pelvis": [3, 0, 0], &"spine": [6, 2, 0], &"neck": [0, -2, 0]},
		&"follow": {&"pelvis": [7, 12, 0], &"spine": [11, 22, 0], &"neck": [-4, -18, 0]},
	},
}
const READY := {
	&"up": {&"hand": Vector3(0.34, 1.8, -0.04), &"blade": Vector3(-0.1, 0.6, -0.8), &"pole": Vector3(1, -0.1, 0.3)},
	&"right": {&"hand": Vector3(0.5, 1.5, -0.1), &"blade": Vector3(0.45, 0.45, -0.77), &"pole": Vector3(0.6, -0.8, -0.4)},
	&"left": {&"hand": Vector3(-0.1, 1.48, 0.24), &"blade": Vector3(-0.75, 0.35, -0.55), &"pole": Vector3(0.2, -1, 0.2)},
	&"thrust": {&"hand": Vector3(0.3, 1.18, -0.05), &"blade": Vector3(-0.1, -0.03, 1), &"pole": Vector3(0.5, -0.3, -1)},
}
## Sword blocks keyed by the INCOMING attack direction.
const BLOCKS := {
	&"right": {&"body": {&"pelvis": [0, 6, 0], &"spine": [2, 16, 2], &"neck": [0, -10, 0]}, &"hand": Vector3(-0.04, 1.34, 0.38), &"blade": Vector3(-0.22, 0.94, 0.26), &"pole": Vector3(0.5, -1, 0)},
	&"left": {&"body": {&"pelvis": [0, -6, 0], &"spine": [2, -14, -2], &"neck": [0, 10, 0]}, &"hand": Vector3(0.38, 1.32, 0.32), &"blade": Vector3(-0.14, 0.95, 0.28), &"pole": Vector3(0.6, -1, -0.2)},
	&"up": {&"body": {&"pelvis": [0, 0, 0], &"spine": [-4, 6, 0], &"neck": [6, 0, 0]}, &"hand": Vector3(0.34, 1.8, 0.2), &"blade": Vector3(-0.97, 0.16, 0.18), &"pole": Vector3(1, -0.3, 0)},
	&"thrust": {&"body": {&"pelvis": [0, -4, 0], &"spine": [2, -8, 0], &"neck": [0, 6, 0]}, &"hand": Vector3(0.26, 1.2, 0.36), &"blade": Vector3(-0.55, 0.62, 0.56), &"pole": Vector3(0.6, -1, -0.2)},
}
## Shield guard targets (hand_l, in the same frame) per incoming direction; the shield is carried on the left forearm.
## Authored for this lab (the Three.js game poses the shield by blending animation clips instead).
const SHIELD_REST := {&"hand": Vector3(0.38, 1.0, 0.12), &"face": Vector3(0.9, 0.0, 0.45)}
const SHIELD_GUARD := {
	&"right": {&"hand": Vector3(-0.1, 1.28, 0.42), &"face": Vector3(-0.35, 0.0, 0.94)},
	&"left": {&"hand": Vector3(0.28, 1.28, 0.42), &"face": Vector3(0.35, 0.0, 0.94)},
	&"up": {&"hand": Vector3(0.12, 1.62, 0.36), &"face": Vector3(0.0, 0.55, 0.83)},
	&"thrust": {&"hand": Vector3(0.1, 1.05, 0.44), &"face": Vector3(0.0, -0.35, 0.94)},
}

static func ease_(k: float) -> float:
	return k * k * (3.0 - 2.0 * k)

static func ease_out(k: float) -> float:
	return 1.0 - (1.0 - k) * (1.0 - k)

static func _v(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])

static func zero_pose() -> Dictionary:
	return {&"pelvis": Vector3.ZERO, &"spine": Vector3.ZERO, &"neck": Vector3.ZERO}

static func mix(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var out := {}
	for n in BONES:
		var pa: Vector3 = a[n] if a.has(n) else Vector3.ZERO
		var pb: Vector3 = b[n] if b.has(n) else Vector3.ZERO
		out[n] = pa.lerp(pb, k)
	return out

static func _pose(raw: Dictionary) -> Dictionary:
	var out := {}
	for n in BONES:
		out[n] = _v(raw[n])
	return out

static func scaled(pose: Dictionary, s: float) -> Dictionary:
	return mix(zero_pose(), pose, s)

static func travel(dir: StringName, p: float) -> Vector3:
	if dir == &"thrust":
		return Vector3(0, -1, 0)
	var a := Swing.blade_dir(dir, maxf(0.0, p - 0.02))
	var b := Swing.blade_dir(dir, minf(1.0, p + 0.02))
	return (b - a).normalized()

## Hand and blade on the damage arc at progress p, blended in from READY over the first JOIN of the strike.
static func arm_at(dir: StringName, p: float) -> Dictionary:
	var r: Dictionary = READY[dir]
	var seg := Swing.blade_segment(dir, p)
	var k := ease_(clampf(p / JOIN, 0.0, 1.0))
	var bd := Swing.blade_dir(dir, p)
	if k >= 1.0:
		return {&"hand": seg[0], &"blade": bd, &"pole": DOWN_OUT, &"w": 1.0}
	return {&"hand": (r[&"hand"] as Vector3).lerp(seg[0], k), &"blade": ((r[&"blade"] as Vector3).normalized()).lerp(bd, k).normalized(),
		&"pole": (r[&"pole"] as Vector3).lerp(DOWN_OUT, k), &"w": 1.0}

## Pose for a fighter in an attack. phase: &"windup" | &"strike" | &"recovery". t = seconds into the phase.
## T = {windup, strike, recovery}. Returns {body: {pelvis,spine,neck}, arm: {hand, blade, pole, w}}.
static func attack_pose(dir: StringName, phase: StringName, t: float, T: Dictionary) -> Dictionary:
	var m: Dictionary = MOVES[dir]
	var w := _pose(m[&"windup"]); var md := _pose(m[&"mid"]); var f := _pose(m[&"follow"])
	var r: Dictionary = READY[dir]
	if phase == &"windup":
		var k := ease_(clampf(t / T[&"windup"], 0.0, 1.0))
		var over := 1.0 + HOLD_OVERDRAW * clampf((t - T[&"windup"]) / 1.0, 0.0, 1.0)
		return {&"body": scaled(w, k * over), &"arm": {&"hand": r[&"hand"], &"blade": (r[&"blade"] as Vector3).normalized(), &"pole": r[&"pole"], &"w": k}}
	if phase == &"strike":
		var p := clampf(t / T[&"strike"], 0.0, 1.0)
		var q := ease_(p)
		var body := mix(w, md, q / 0.5) if q < 0.5 else mix(md, f, (q - 0.5) / 0.5)
		return {&"body": body, &"arm": arm_at(dir, p)}
	var k2 := ease_(clampf(t / T[&"recovery"], 0.0, 1.0))
	var arm := arm_at(dir, 1.0)
	arm[&"w"] = 1.0 - k2
	return {&"body": mix(f, zero_pose(), k2), &"arm": arm}

## Sword block against the incoming direction, raised over BLOCK_IN.
static func block_pose(incoming: StringName, block_t: float) -> Dictionary:
	var b: Dictionary = BLOCKS[incoming]
	var k := ease_out(clampf(block_t / BLOCK_IN, 0.0, 1.0))
	return {&"body": scaled(_pose(b[&"body"]), k), &"arm": {&"hand": b[&"hand"], &"blade": (b[&"blade"] as Vector3).normalized(), &"pole": b[&"pole"], &"w": k}}
