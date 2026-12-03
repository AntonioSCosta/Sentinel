extends Node3D

## Paisagem natural isolada de Tribola (147 a.C.): ~100 × 100 m com caminho de terra, carvalhos, mato, erva,
## formações graníticas nas cristas, clareiras e três zonas de ocultação. Não faz parte do jogo.
##
## Lê os dois GLB e as texturas do repositório em tempo de execução (não duplica assets) e usa a luz de Tribola:
## sol 0xffdcae, nevoeiro 0xb7c2bf, olho a 1,70 m. Duas câmaras: à altura de um soldado e uma vista tática
## elevada (Tab alterna). O LOD escolhe-se pela distância com 4 m de histerese, para não piscar ao andar:
## rochas LOD0/LOD1/LOD2, carvalhos e arbustos LOD0/LOD1, e a erva por células de 25 m em MultiMeshInstance3D.
##
## Teclas: W/A/S/D andam (ou orbitam na vista tática) · rato olha · Shift corre · Tab vista tática ·
## L liga/desliga LOD · F12 guarda uma captura · Esc sai.

const ROCKS := "assets/environment/models/granito.glb"
const PLANTS := "assets/environment/models/vegetacao.glb"
const GRASS := "assets/textures/terrain_grass/color_1k.jpg"
const ROAD := ["assets/textures/road/color_1k.jpg", "assets/textures/road/color.jpg"]
const SUN_DIR := Vector3(-0.55, 0.62, 0.56)
const FOG := Color("#b7c2bf")
const SUN := Color("#ffdcae")
const GRASS_TINT := Color("#b4cc80")
const EYE := 1.70
const MAP := 50.0            # meia largura: a paisagem vai de -50 a +50 m
const CELL := 25.0           # m: a erva instancia-se por células deste tamanho
const HIDE := 3              # zonas de ocultação para futuras emboscadas
const CLEARINGS := [Vector2(16.0, 22.0), Vector2(-4.0, -26.0), Vector2(38.0, -8.0)]

var repo := ""
var packed := false
var sources := {}             # nome do nó do GLB -> Mesh
var items: Array[Dictionary] = []      # peças com LOD por distância
var grass: Array[Dictionary] = []      # células de erva em MultiMeshInstance3D
var camera: Camera3D
var hud: Label
var noise := FastNoiseLite.new()
var rng := RandomNumberGenerator.new()
var use_lod := true
var tactical := false
var walk := Vector3(-34.0, 0.0, -2.0)
var yaw := -PI * 0.5
var pitch := -0.04
var orbit_yaw := 0.75
var orbit_pitch := -0.95
var orbit_dist := 96.0
var boot_ms := 0
var hud_ms := 0


func _ready() -> void:
	repo = ProjectSettings.globalize_path("res://").path_join("../../..").simplify_path()
	packed = not DirAccess.dir_exists_absolute(repo.path_join("assets"))   # Build Windows: lê res://assets
	boot_ms = Time.get_ticks_msec()
	noise.seed = 147
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.016
	noise.fractal_octaves = 3
	rng.seed = 147
	_sky()
	_terrain()
	_path()
	_load(PLANTS)
	_load(ROCKS)
	_scatter()
	_hud()
	_camera()
	_update_camera(0.0)
	_update_hud(true)
	print("paisagem: %.0f × %.0f m, %d peças com LOD, %d células de erva, %d zonas de ocultação" % [
		MAP * 2.0, MAP * 2.0, items.size(), grass.size(), HIDE])
	print("paisagem: LOD0 %d, LOD1 %d, LOD2 %d peças; %d ms a montar" % [
		_count(0), _count(1), _count(2), Time.get_ticks_msec() - boot_ms])
	if OS.has_environment("PAISAGEM_TEST"):
		await get_tree().process_frame
		get_tree().quit()


func _repo_path(relative: String) -> String:
	return "res://" + relative if packed else repo.path_join(relative)


func _texture(names: Variant) -> Texture2D:
	var list: Array = names if names is Array else [names]
	for name in list:
		if packed:   # Build Windows: as texturas vão importadas no .pck (CompressedTexture2D)
			var tex: Texture2D = load("res://" + name)
			if tex != null:
				return tex
			continue
		var img := Image.load_from_file(_repo_path(name))
		if img != null:
			return ImageTexture.create_from_image(img)
	push_warning("paisagem: sem textura %s" % str(list))
	return null


func _material(names: Variant, tint: Color, repeat: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 1.0
	mat.albedo_texture = _texture(names)
	mat.uv1_scale = Vector3(repeat, repeat, 1.0)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED   # o chão nunca fica invisível se a ordem dos triângulos mudar
	return mat


func _sky() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = FOG
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#c9dcff")
	env.ambient_light_energy = 0.55
	env.fog_enabled = true
	env.fog_light_color = FOG
	env.fog_density = 0.017
	env.fog_sky_affect = 0.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.15
	var world := WorldEnvironment.new()
	world.name = "Ambiente"
	world.environment = env
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.name = "Sol"
	sun.light_color = SUN
	sun.light_energy = 1.7
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 150.0
	sun.transform = Transform3D(Basis.looking_at(-SUN_DIR.normalized(), Vector3.UP), Vector3(0, 18, 0))
	add_child(sun)


func _path_z(x: float) -> float:
	return sin(x * 0.048) * 10.0 + sin(x * 0.112) * 3.2 - 2.0


func _height(x: float, z: float) -> float:
	var h := noise.get_noise_2d(x, z) * 1.55 + noise.get_noise_2d(x * 3.1 + 40.0, z * 3.1) * 0.22
	h += smoothstep(8.0, 44.0, x) * 1.3                      # a crista sobe a leste
	var dz := absf(z - _path_z(x))
	if dz < 6.5:                                             # o caminho assenta e o vale abre-se
		var flat := noise.get_noise_2d(x, _path_z(x)) * 1.55 + 0.04
		h = lerp(flat, h, smoothstep(1.4, 6.5, dz))
	for c in CLEARINGS:
		var d := Vector2(x - c.x, z - c.y).length()
		if d < 15.0:                                         # as clareiras são rasas e abertas
			h = lerp(h * 0.55, h, smoothstep(5.0, 15.0, d))
	return h


func _slope(x: float, z: float) -> float:
	var e := 1.2
	var gx := _height(x + e, z) - _height(x - e, z)
	var gz := _height(x, z + e) - _height(x, z - e)
	return Vector2(gx, gz).length() / (2.0 * e)


func _terrain() -> void:
	var step := 2.0
	var n := int(MAP * 2.0 / step)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in n + 1:
		for ix in n + 1:
			var x := -MAP + ix * step
			var z := -MAP + iz * step
			var h := _height(x, z)
			var dx := _height(x + step, z) - _height(x - step, z)
			var dz := _height(x, z + step) - _height(x, z - step)
			st.set_normal(Vector3(-dx, 2.0 * step, -dz).normalized())
			st.set_uv(Vector2(x / 2.0, z / 2.0))
			st.add_vertex(Vector3(x, h, z))
	for iz in n:
		for ix in n:
			var a := iz * (n + 1) + ix
			var b := a + 1
			var c := a + n + 1
			var d := c + 1
			st.add_index(a)   # a ordem (a, c, b) deixa a normal para cima: x para leste, z para sul
			st.add_index(c)
			st.add_index(b)
			st.add_index(b)
			st.add_index(c)
			st.add_index(d)
	var mesh := st.commit()
	mesh.surface_set_material(0, _material(GRASS, GRASS_TINT, 1.0))
	var ground := MeshInstance3D.new()
	ground.name = "Chao"
	ground.mesh = mesh
	add_child(ground)


func _path() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 120
	var half := 1.7
	var base := 0
	for i in steps:
		var x0 := -MAP + MAP * 2.0 * i / steps
		var x1 := -MAP + MAP * 2.0 * (i + 1) / steps
		var z0 := _path_z(x0)
		var z1 := _path_z(x1)
		var y0 := _height(x0, z0) + 0.02
		var y1 := _height(x1, z1) + 0.02
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.0, x0 / 2.4))
		st.add_vertex(Vector3(x0, y0, z0 - half))
		st.set_uv(Vector2(1.0, x0 / 2.4))
		st.add_vertex(Vector3(x0, y0, z0 + half))
		st.set_uv(Vector2(0.0, x1 / 2.4))
		st.add_vertex(Vector3(x1, y1, z1 - half))
		st.set_uv(Vector2(1.0, x1 / 2.4))
		st.add_vertex(Vector3(x1, y1, z1 + half))
		st.add_index(base)
		st.add_index(base + 1)
		st.add_index(base + 2)
		st.add_index(base + 2)
		st.add_index(base + 1)
		st.add_index(base + 3)
		base += 4
	var mesh := st.commit()
	mesh.surface_set_material(0, _material(ROAD, Color.WHITE, 1.0))
	var road := MeshInstance3D.new()
	road.name = "Caminho"
	road.mesh = mesh
	add_child(road)


func _load(relative: String) -> void:
	var scene: Node
	if packed:   # Build Windows: o glTF foi importado para uma cena (PackedScene) no .pck
		var resource: PackedScene = load("res://" + relative)
		if resource != null:
			scene = resource.instantiate()
	if scene == null:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var err := doc.append_from_file(_repo_path(relative), state)
		if err != OK:
			push_error("paisagem: não consegui ler %s (%s)" % [relative, err])
			return
		scene = doc.generate_scene(state)
	for node in scene.get_children():
		if node is MeshInstance3D:
			sources[node.name] = node.mesh
	scene.free()


func _mesh(id: String, lod: int) -> Mesh:
	return sources.get("mapa_%s_a_LOD%d" % [id, lod])


func _lods(id: String) -> Array[Mesh]:
	var out: Array[Mesh] = []
	for lod in 3:
		var mesh: Mesh = _mesh(id, lod)
		if mesh != null:
			out.append(mesh)
	return out


func _inside_clearing(x: float, z: float, margin: float) -> bool:
	for c in CLEARINGS:
		if Vector2(x - c.x, z - c.y).length() < margin:
			return true
	return false


func _on_path(x: float, z: float, margin: float) -> bool:
	return absf(z - _path_z(x)) < margin


func _thicket(i: int) -> Vector2:
	match i:
		0: return Vector2(-20.0, 10.0)
		1: return Vector2(20.0, -14.0)
		_: return Vector2(34.0, 16.0)


func _place(id: String, position: Vector3, angle: float, scale: float, cuts: Array[float], hide: float) -> void:
	var lods := _lods(id)
	if lods.is_empty():
		push_warning("paisagem: falta a peça %s no GLB" % id)
		return
	var node := MeshInstance3D.new()
	node.name = "%s_%d" % [id, items.size()]
	node.mesh = lods[0]
	node.position = position
	node.rotation.y = angle
	node.scale = Vector3.ONE * scale
	add_child(node)
	items.append({node = node, lods = lods, cuts = cuts, lod = 0, pos = position, hide = hide})


func _scatter() -> void:
	# carvalhos em bosques: grupos de 2 a 4, fora do caminho e das clareiras
	var oaks := ["carvalho_02", "carvalho_01", "carvalho_03", "carvalho_02", "carvalho_03", "carvalho_01"]
	var placed_oaks: Array[Vector2] = []
	for i in oaks.size():
		var centre := Vector2(rng.randf_range(-38.0, 38.0), rng.randf_range(-40.0, 40.0))
		if _on_path(centre.x, centre.y, 9.0) or _inside_clearing(centre.x, centre.y, 9.0):
			centre = Vector2(rng.randf_range(-38.0, 38.0), 28.0 * (1.0 if rng.randf() > 0.5 else -1.0))
		for k in rng.randi_range(2, 4):
			var p := centre + Vector2(rng.randf_range(-7.0, 7.0), rng.randf_range(-7.0, 7.0))
			if p.length() > MAP - 4.0 or _on_path(p.x, p.y, 6.5) or _inside_clearing(p.x, p.y, 7.0):
				continue
			var clash := false
			for q in placed_oaks:
				if p.distance_to(q) < 4.2:
					clash = true
					break
			if clash:
				continue
			placed_oaks.append(p)
			_place(oaks[i], Vector3(p.x, _height(p.x, p.y) - 0.08, p.y), rng.randf_range(0.0, TAU),
				rng.randf_range(0.82, 1.14), [46.0], 90.0)

	# as zonas de ocultação: carvalhos e mato fechados, com uma pedra baixa para cobertura
	for i in HIDE:
		var g := _thicket(i)
		_place("carvalho_03", Vector3(g.x + 2.0, _height(g.x + 2.0, g.y) - 0.08, g.y),
			rng.randf_range(0.0, TAU), 1.0, [46.0], 90.0)
		_place("carvalho_02", Vector3(g.x - 3.0, _height(g.x - 3.0, g.y + 2.0) - 0.08, g.y + 2.0),
			rng.randf_range(0.0, TAU), 0.9, [46.0], 90.0)
		for k in 7:
			var p := g + Vector2(rng.randf_range(-6.0, 6.0), rng.randf_range(-6.0, 6.0))
			_place("mato_folha_larga", Vector3(p.x, _height(p.x, p.y), p.y), rng.randf_range(0.0, TAU),
				rng.randf_range(0.9, 1.3), [18.0], 44.0)
		_place("rocha_02", Vector3(g.x + 4.5, _height(g.x + 4.5, g.y - 3.0) - 0.18, g.y - 3.0),
			rng.randf_range(0.0, TAU), 1.0, [26.0, 70.0], 110.0)

	# formações graníticas nas cristas e ombros; rochas e detalhe pelo vale
	var ids := ["formacao_tor", "formacao_blocos", "formacao_crista"]
	var tries := 0
	var formations := 0
	while formations < 12 and tries < 900:
		tries += 1
		var x := rng.randf_range(-46.0, 46.0)
		var z := rng.randf_range(-46.0, 46.0)
		if _on_path(x, z, 6.0) or _inside_clearing(x, z, 6.0) or _slope(x, z) < 0.16:
			continue
		_place(ids[formations % ids.size()], Vector3(x, _height(x, z) - 0.35, z),
			rng.randf_range(0.0, TAU), rng.randf_range(0.8, 1.1), [54.0, 120.0], 170.0)
		formations += 1

	var rocks := 0
	tries = 0
	while rocks < 46 and tries < 900:
		tries += 1
		var x := rng.randf_range(-47.0, 47.0)
		var z := rng.randf_range(-47.0, 47.0)
		if _on_path(x, z, 3.0) or _inside_clearing(x, z, 3.0):
			continue
		_place("rocha_0%d" % rng.randi_range(1, 6), Vector3(x, _height(x, z) - 0.15, z),
			rng.randf_range(0.0, TAU), rng.randf_range(0.7, 1.4), [26.0, 70.0], 110.0)
		rocks += 1

	var details := 0
	tries = 0
	while details < 70 and tries < 900:
		tries += 1
		var x := rng.randf_range(-48.0, 48.0)
		var z := rng.randf_range(-48.0, 48.0)
		if _on_path(x, z, 2.0):
			continue
		var id: String = ["detalhe_pedra_01", "detalhe_pedra_02", "detalhe_cascalho", "detalhe_laje"][rng.randi_range(0, 3)]
		_place(id, Vector3(x, _height(x, z) - 0.03, z), rng.randf_range(0.0, TAU),
			rng.randf_range(0.8, 1.5), [16.0], 28.0)
		details += 1

	# arbustos junto ao caminho e às florestas; fetos e sub-bosque debaixo dos carvalhos
	for i in 90:
		var x := rng.randf_range(-47.0, 47.0)
		var z := rng.randf_range(-47.0, 47.0)
		if _on_path(x, z, 2.6) or (_inside_clearing(x, z, 2.0) and rng.randf() < 0.6):
			continue
		var id: String = ["mato_giesta", "mato_carqueja", "mato_urze", "mato_folha_larga"][rng.randi_range(0, 3)]
		_place(id, Vector3(x, _height(x, z), z), rng.randf_range(0.0, TAU), rng.randf_range(0.85, 1.25), [18.0], 44.0)

	for i in 70:
		var x := rng.randf_range(-46.0, 46.0)
		var z := rng.randf_range(-46.0, 46.0)
		if _on_path(x, z, 2.2):
			continue
		_place("feto_01", Vector3(x, _height(x, z), z), rng.randf_range(0.0, TAU), rng.randf_range(0.8, 1.3), [24.0], 34.0)

	for i in 120:
		var x := rng.randf_range(-47.0, 47.0)
		var z := rng.randf_range(-47.0, 47.0)
		if _on_path(x, z, 2.0):
			continue
		_place("sub_bosque_01" if i % 2 == 0 else "sub_bosque_02", Vector3(x, _height(x, z), z),
			rng.randf_range(0.0, TAU), rng.randf_range(0.8, 1.4), [16.0], 28.0)

	# a erva por células: um MultiMeshInstance3D por célula, tipo e LOD (o LOD inteiro troca-se à distância)
	var cells := {}
	var types := ["erva_alta", "erva_baixa", "erva_agua"]
	for i in 900:
		var x := rng.randf_range(-47.5, 47.5)
		var z := rng.randf_range(-47.5, 47.5)
		if _on_path(x, z, 1.2):
			continue
		var type: String = types[rng.randi_range(0, 2)]
		var key := Vector2i(floori((x + MAP) / CELL), floori((z + MAP) / CELL))
		if not cells.has(key):
			cells[key] = {}
		if not cells[key].has(type):
			cells[key][type] = []
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * rng.randf_range(0.7, 1.3))
		cells[key][type].append(Transform3D(basis, Vector3(x, _height(x, z) - 0.02, z)))

	for key in cells:
		var centre := Vector3((key.x + 0.5) * CELL - MAP, 0.0, (key.y + 0.5) * CELL - MAP)
		for type in cells[key]:
			for lod in 2:
				var mesh := _mesh(type, lod)
				if mesh == null:
					continue
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = mesh
				mm.instance_count = cells[key][type].size()
				for i in mm.instance_count:
					mm.set_instance_transform(i, cells[key][type][i])
				var mmi := MultiMeshInstance3D.new()
				mmi.name = "%s_%d_%d_LOD%d" % [type, key.x, key.y, lod]
				mmi.multimesh = mm
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(mmi)
				grass.append({node = mmi, centre = centre, lod = lod})


func _count(lod: int) -> int:
	var n := 0
	for item in items:
		if item.lods.size() > lod:
			n += 1
	return n


func _hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.08, 0.07, 0.55)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	panel.position = Vector2(22, 18)
	layer.add_child(panel)
	hud = Label.new()
	hud.add_theme_font_size_override("font_size", 15)
	hud.add_theme_color_override("font_color", Color("#eef2ee"))
	panel.add_child(hud)


func _update_hud(force := false) -> void:
	var now := Time.get_ticks_msec()
	if not force and now - hud_ms < 250:
		return
	hud_ms = now
	var mode := "tática (elevada)" if tactical else "explorar (1,70 m)"
	hud.text = "Tribola — paisagem V2 · LOD %s\n%s · x %.0f  z %.0f\n%d peças · %d células de erva\nTab câmara · WASD andar · rato olhar · Shift correr · Esc sair\n%d zonas de ocultação · %d clareiras" % [
		("ligado" if use_lod else "desligado"), mode, walk.x, walk.z, items.size(), grass.size(),
		HIDE, CLEARINGS.size()]


func _camera() -> void:
	camera = Camera3D.new()
	camera.name = "Camara"
	camera.fov = 72.0
	camera.near = 0.05
	camera.far = 400.0
	add_child(camera)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _update_camera(delta: float) -> void:
	if tactical:
		var target := Vector3(0.0, 1.0, 0.0)
		var cp := cos(orbit_pitch)
		camera.position = target + Vector3(cos(orbit_yaw) * cp, -sin(orbit_pitch), sin(orbit_yaw) * cp) * orbit_dist
		camera.look_at(target, Vector3.UP)
	else:
		var speed := (7.0 if Input.is_key_pressed(KEY_SHIFT) else 3.4) * delta
		var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var right := Vector3(cos(yaw), 0.0, -sin(yaw))
		if Input.is_key_pressed(KEY_W):
			walk += forward * speed
		if Input.is_key_pressed(KEY_S):
			walk -= forward * speed
		if Input.is_key_pressed(KEY_D):
			walk += right * speed
		if Input.is_key_pressed(KEY_A):
			walk -= right * speed
		walk.x = clampf(walk.x, -MAP + 2.0, MAP - 2.0)
		walk.z = clampf(walk.z, -MAP + 2.0, MAP - 2.0)
		camera.position = Vector3(walk.x, _height(walk.x, walk.z) + EYE, walk.z)
		camera.rotation = Vector3(pitch, yaw, 0.0)
	_update_lods()


func _update_lods() -> void:
	var eye := camera.global_position
	for item in items:
		var d := eye.distance_to(item.pos)
		var lod := 0
		if use_lod:
			# cuts[] tem uma entrada por degrau: uma peça de 2 LODs tem um corte, uma de 3 tem dois
			while lod + 1 < item.lods.size() and lod < item.cuts.size() and d > item.cuts[lod] + 4.0:
				lod += 1
			while lod > 0 and d < item.cuts[lod - 1] - 4.0:
				lod -= 1
		if lod != item.lod:
			item.lod = lod
			item.node.mesh = item.lods[lod]
		item.node.visible = d < item.hide
	for cell in grass:
		var d := eye.distance_to(cell.centre)
		var lod := 0 if (not use_lod or d < 34.0) else 1
		cell.node.visible = cell.lod == lod and d < 70.0
	_update_hud()


func _process(delta: float) -> void:
	_update_camera(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if tactical:
			orbit_yaw -= event.relative.x * 0.005
			orbit_pitch = clampf(orbit_pitch - event.relative.y * 0.004, -1.45, -0.20)
		else:
			yaw -= event.relative.x * 0.0032
			pitch = clampf(pitch - event.relative.y * 0.0028, -1.35, 1.35)
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_TAB:
			tactical = not tactical
			_update_hud(true)
		KEY_L:
			use_lod = not use_lod
			_update_hud(true)
		KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			get_tree().quit()
		KEY_F12:
			var img := get_viewport().get_texture().get_image()
			var path := "user://paisagem_%d.png" % Time.get_ticks_msec()
			img.save_png(path)
			print("paisagem: captura em %s" % ProjectSettings.globalize_path(path))
