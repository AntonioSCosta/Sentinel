class_name Arena
extends RefCounted
## Builds the test arena (floor, low stone ring, light, sky) under `parent`. Shared by the game and the self-test.

const RADIUS := 10.0

static func build(parent: Node3D, with_visuals := true) -> void:
	var floor_body := StaticBody3D.new(); floor_body.name = "Floor"; floor_body.collision_layer = 1
	var fs := CollisionShape3D.new(); var fb := BoxShape3D.new(); fb.size = Vector3(60, 1, 60); fs.shape = fb; fs.position = Vector3(0, -0.5, 0)
	floor_body.add_child(fs); parent.add_child(floor_body)
	# ring wall: 32 box segments
	var n := 32
	for i in n:
		var a := TAU * i / n
		var w := StaticBody3D.new(); w.collision_layer = 1; w.name = "Wall%d" % i
		var cs := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = Vector3(2.1, 2.0, 0.6); cs.shape = bs
		w.add_child(cs)
		w.position = Vector3(sin(a) * (RADIUS + 0.3), 1.0, cos(a) * (RADIUS + 0.3)); w.rotation.y = a
		parent.add_child(w)
		if with_visuals:
			var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(2.1, 1.1 + 0.25 * sin(i * 2.7), 0.6); mi.mesh = bm
			var m := StandardMaterial3D.new(); m.albedo_color = Color("#9a9382").lerp(Color("#7d7664"), 0.5 + 0.5 * sin(i * 1.9)); m.roughness = 1.0
			mi.material_override = m; mi.position = Vector3(0, -0.45 + bm.size.y * 0.5, 0); w.add_child(mi)
	if not with_visuals:
		return
	var ground := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(120, 120); ground.mesh = pm
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color("#8c7d55"); gm.roughness = 1.0
	var nt := NoiseTexture2D.new(); var fn := FastNoiseLite.new(); fn.frequency = 0.012; nt.noise = fn; nt.width = 256; nt.height = 256; nt.seamless = true
	gm.albedo_texture = nt; gm.uv1_scale = Vector3(14, 14, 1); gm.albedo_color = Color("#8f8160")
	ground.material_override = gm; parent.add_child(ground)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-52, -35, 0); sun.light_energy = 0.9; sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0; parent.add_child(sun)
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color("#cfd3c0")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color = Color("#d9dccb"); env.environment.ambient_light_energy = 0.55
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	parent.add_child(env)
