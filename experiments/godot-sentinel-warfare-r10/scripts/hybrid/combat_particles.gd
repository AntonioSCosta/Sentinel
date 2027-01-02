class_name HybridCombatParticles
extends Node2D
## Bounded one-shot GPU emitters, reused across events. No generated game sprites.
## The plain white pixel texture is tinted by shared process materials.
const LIMITS := {"dust": 24, "spark": 10, "impact": 12}
var pools := {}
var cursor := {}

func _ready() -> void:
	var pixel := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	pixel.fill(Color.WHITE)
	var tex := ImageTexture.create_from_image(pixel)
	for kind in LIMITS:
		var list: Array[GPUParticles2D] = []
		var mat := ParticleProcessMaterial.new()
		mat.particle_flag_disable_z = true
		mat.direction = Vector3(1.0, -0.24, 0.0)
		mat.spread = 32.0 if kind == "dust" else 58.0
		mat.gravity = Vector3(0, -9 if kind == "dust" else (110 if kind == "spark" else 75), 0)
		mat.initial_velocity_min = 6.0 if kind == "dust" else 24.0
		mat.initial_velocity_max = 18.0 if kind == "dust" else (68.0 if kind == "spark" else 50.0)
		mat.scale_min = 0.75
		mat.scale_max = 1.65 if kind == "dust" else 1.05
		var grad := Gradient.new()
		var color := Color(0.72, 0.62, 0.47, 0.50) if kind == "dust" else (Color(1.0, 0.81, 0.32, 0.95) if kind == "spark" else Color(0.67, 0.12, 0.09, 0.92))
		grad.set_color(0, color)
		grad.set_color(1, Color(color.r, color.g, color.b, 0.0))
		var ramp := GradientTexture1D.new()
		ramp.gradient = grad
		mat.color_ramp = ramp
		for i in LIMITS[kind]:
			var p := GPUParticles2D.new()
			p.name = "Burst_" + kind + "_" + str(i)
			p.emitting = false
			p.visible = false
			p.one_shot = true
			p.explosiveness = 1.0
			p.amount = 3 if kind == "dust" else (6 if kind == "spark" else 4)
			p.lifetime = 0.38 if kind == "dust" else 0.28
			p.local_coords = false
			p.process_material = mat
			p.texture = tex
			p.visibility_rect = Rect2(-96,-96,192,192)
			p.z_index = -1 if kind == "dust" else 2
			add_child(p)
			list.append(p)
		pools[kind] = list
		cursor[kind] = 0

func burst(kind: String, p: Vector2, dir: Vector2) -> void:
	if not pools.has(kind): return
	var list: Array = pools[kind]
	var i: int = cursor[kind]
	cursor[kind] = (i + 1) % list.size()
	var node: GPUParticles2D = list[i]
	# Bound effect count even during a 100-man charge. Never restart an
	# emitter in the middle of its previous lifetime.
	if node.emitting: return
	node.position = p
	node.rotation = dir.angle() if dir.length_squared() > 0.1 else 0.0
	node.show()
	node.restart()
	node.emitting = true

func clear() -> void:
	for kind in pools:
		for node in pools[kind]:
			node.emitting = false
			node.hide()
		cursor[kind] = 0
