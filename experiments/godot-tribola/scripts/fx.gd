class_name Fx
extends RefCounted
## One-shot bursts for blows (T2.1a): dust where a blade lands, sparks off a shield, a brighter burst for a turned blow.
## CPU particles, a dozen quads each, gone in a third of a second; materials are cached per colour so a fight does not
## compile shaders mid-swing (`prewarm` builds them at load).

const DUST := Color(0.62, 0.52, 0.4, 0.85)
const SPARK := Color(1.0, 0.82, 0.38, 1.0)
const PARRY := Color(1.0, 0.95, 0.75, 1.0)
const BLOOD_DARK := Color(0.42, 0.16, 0.1, 0.9)   # a dark dust tint for a blow that wounds (no gore)

static var _mats := {}

static func _material(col: Color) -> StandardMaterial3D:
	var key := col.to_html()
	if _mats.has(key): return _mats[key]
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(1, 1, 1, 1)
	_mats[key] = mat
	return mat

## `amount` quads thrown out at up to `speed` m/s from `at`, `size` m across, fading over `life` s.
static func burst(parent: Node, at: Vector3, col: Color, amount: int, speed: float, size: float, life := 0.35, up := 0.6) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = amount
	p.lifetime = life
	p.direction = Vector3(0, up, 0) if up > 0.0 else Vector3(0, 1, 0)
	p.spread = 80.0
	p.initial_velocity_min = speed * 0.45
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -7.0, 0)
	p.scale_amount_min = size * 0.6
	p.scale_amount_max = size
	var qm := QuadMesh.new(); qm.size = Vector2(1, 1)
	qm.material = _material(col)
	p.mesh = qm
	var ramp := Gradient.new()
	ramp.set_color(0, col)
	ramp.set_color(1, Color(col.r, col.g, col.b, 0.0))
	p.color_ramp = ramp
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.global_position = at
	p.emitting = true
	p.finished.connect(p.queue_free)

## Builds the materials (and the particle shader) once, out of sight, before the first fight.
static func prewarm(parent: Node) -> void:
	for c in [DUST, SPARK, PARRY, BLOOD_DARK]:
		burst(parent, Vector3(0, -500, 0), c, 1, 0.1, 0.01, 0.05)
