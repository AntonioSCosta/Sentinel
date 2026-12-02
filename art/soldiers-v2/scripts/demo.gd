extends Node3D
## Comparação visual do kit militar (v1) com o kit autoral (v2) nos soldados de Tribola.
##
## Usa os mesmos recursos do experimento `experiment/godot-tribola` (corpo, animações e tropas
## exportadas) e a mesma montagem, `scripts/troops.gd`. Só muda o kit: `Troops.new(false)` veste o
## kit modular (assets/kit), `Troops.new(true)` veste o kit v2 (assets/kit_v2).
##
## Cada vista é fotografada duas vezes com a mesma câmara, a mesma luz, a mesma pose e a mesma
## distância; a única diferença entre os pares é o kit.

const OUT := "res://docs/captures/"
const OUTFITS := ["guerreiro", "legionario"]

## view, camera position, look-at, fov, clip, clip time
const SHOTS := [
	{"id": "front", "cam": Vector3(0.0, 1.0, 4.4), "at": Vector3(0.0, 0.98, 0.0), "fov": 26.0, "clip": "Idle", "t": 0.4},
	{"id": "profile", "cam": Vector3(4.4, 1.0, 0.0), "at": Vector3(0.0, 0.98, 0.0), "fov": 26.0, "clip": "Idle", "t": 0.4},
	{"id": "back", "cam": Vector3(0.0, 1.0, -4.4), "at": Vector3(0.0, 0.98, 0.0), "fov": 26.0, "clip": "Idle", "t": 0.4},
	{"id": "march", "cam": Vector3(3.0, 1.45, 3.2), "at": Vector3(0.0, 0.95, 0.0), "fov": 28.0, "clip": "Walk", "t": 0.35},
	{"id": "run", "cam": Vector3(3.0, 1.45, 3.2), "at": Vector3(0.0, 0.95, 0.0), "fov": 28.0, "clip": "Sprint", "t": 0.55},
	{"id": "attack", "cam": Vector3(2.6, 1.6, 3.0), "at": Vector3(0.0, 1.0, 0.0), "fov": 28.0, "clip": "Sword_Attack", "t": 0.35},
	{"id": "defence", "cam": Vector3(2.4, 1.5, 3.2), "at": Vector3(0.0, 1.0, 0.0), "fov": 28.0, "clip": "Idle_Shield", "t": 0.5},
	{"id": "tactical", "cam": Vector3(0.0, 7.5, 16.0), "at": Vector3(0.0, 0.9, 0.0), "fov": 26.0, "clip": "Idle", "t": 0.4},
	{"id": "thirdperson", "cam": Vector3(0.55, 1.78, 1.45), "at": Vector3(0.0, 1.42, 0.0), "fov": 40.0, "clip": "Idle", "t": 0.4},
]

var cam: Camera3D


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_world()
	var kits := {"v1": Troops.new(false), "v2": Troops.new(true)}
	for version: String in kits:
		var troops: Troops = kits[version]
		for outfit: String in OUTFITS:
			var man := troops.make_man(outfit, 0)
			add_child(man)
			man.position = Vector3.ZERO
			for shot: Dictionary in SHOTS:
				_place(shot)
				_pose(man, shot)
				await _save("%s-%s-%s.png" % [outfit, version, shot["id"]])
			man.queue_free()
	print("captures written to ", OUT)
	get_tree().quit()


func _world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.44, 0.55, 0.66)
	mat.sky_horizon_color = Color(0.80, 0.78, 0.70)
	mat.ground_bottom_color = Color(0.29, 0.27, 0.22)
	mat.ground_horizon_color = Color(0.80, 0.78, 0.70)
	mat.sun_angle_max = 30.0
	sky.sky_material = mat
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 1.0
	e.ssao_enabled = true
	e.ssao_radius = 0.6
	e.ssao_intensity = 1.6
	e.glow_enabled = false
	env.environment = e
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-44.0, 38.0, 0.0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.5
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 22.0
	add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-18.0, -140.0, 0.0)
	fill.light_color = Color(0.80, 0.86, 0.95)
	fill.light_energy = 0.25
	add_child(fill)

	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(24.0, 24.0)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.39, 0.31)
	gm.roughness = 0.95
	ground.material_override = gm
	add_child(ground)

	cam = Camera3D.new()
	cam.far = 120.0
	add_child(cam)
	cam.current = true


func _place(shot: Dictionary) -> void:
	cam.fov = shot["fov"]
	cam.global_position = shot["cam"]
	cam.look_at(shot["at"], Vector3.UP)


func _pose(man: Node3D, shot: Dictionary) -> void:
	var ap: AnimationPlayer = man.get_node_or_null("Anim")
	if ap == null:
		return
	var clip: String = shot["clip"]
	if not ap.has_animation(clip):
		return
	ap.play(clip)
	ap.seek(shot["t"], true)
	ap.pause()


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + name)
	print("wrote ", name)
