extends Node3D

## Demonstração visual isolada da biblioteca de granito de Tribola (147 a.C.).
##
## Não faz parte do jogo: lê o GLB e as texturas do repositório em tempo de execução e monta uma cena pequena
## com a luz e o nevoeiro de Tribola (src/game.js): sol baixo e quente, céu de nevoeiro azul-cinza, olho a
## 1,70 m e 72° de campo de visão. As pedras estão no tamanho real; a barra de escala é uma pessoa.
##
## Teclas: A/D ou ←/→ orbitam · W/S aproximam · L alterna LOD0/LOD1 · 1/2/3 enquadram as famílias.

const PACK := "assets/environment/models/granito.glb"
const BUDGETS := "assets/environment/budgets.json"
const GRASS := "assets/textures/terrain_grass/color_1k.jpg"
const SUN_DIR := Vector3(-0.55, 0.62, 0.56)                # a luz vem daqui, como em src/game.js
const FOG := Color("#b7c2bf")                              # o nevoeiro da Beira
const SUN := Color("#ffdcae")
const GRASS_TINT := Color("#b4cc80")                       # o tom do terreno em src/materials.js
const EYE := 1.70

var repo := ""                 ## raiz do repositório, a partir de res:// (o demo vive em art/environment/demo)
var packed := false           ## exportação autónoma: os assets seguem no .pck, em res://assets
var sources := {}              ## nome do nó do GLB -> MeshInstance3D de origem (malha partilhada)
var lod0: Array[Node3D] = []
var lod1: Array[Node3D] = []
var lod2: Array[Node3D] = []
var camera: Camera3D
var hud: Label
var yaw := 0.35
var distance := 12.0
var focus := Vector3(0, 0.8, -2.0)
var lod_state := 0   ## 0, 1 ou 2: a biblioteca mostra um LOD de cada vez (L)


func _ready() -> void:
    repo = ProjectSettings.globalize_path("res://").path_join("../../..").simplify_path()
    packed = not DirAccess.dir_exists_absolute(repo.path_join("assets"))   # Build Windows: lê res://assets
    _build_world()
    _build_ground()
    _build_pieces()
    _build_hud()
    _apply_camera()
    print("demo: %d peças em LOD0, %d em LOD1, %d em LOD2, de %s" % [lod0.size(), lod1.size(), lod2.size(), PACK])
    print("demo: LOD0 %d triângulos, LOD1 %d, LOD2 %d" % [_triangles(lod0), _triangles(lod1), _triangles(lod2)])
    if OS.has_environment("DEMO_SHOT"):
        _auto_capture(OS.get_environment("DEMO_SHOT"))


## Guarda o que está no ecrã; com DEMO_SHOT=<ficheiro> faz-se sozinho (útil para ver a demo sem GPU).
func _auto_capture(path: String) -> void:
    for i in 40:
        await get_tree().process_frame
    await RenderingServer.frame_post_draw
    get_viewport().get_texture().get_image().save_png(path)
    print("demo: captura em %s" % path)
    get_tree().quit()


func _repo_path(relative: String) -> String:
    return "res://" + relative if packed else repo.path_join(relative)


func _build_world() -> void:
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = FOG
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color("#c9dcff")
    env.ambient_light_energy = 0.55
    env.fog_enabled = true
    env.fog_light_color = FOG
    env.fog_density = 0.017          # o FogExp2 do jogo: nada se vê para lá de ~120 m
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
    sun.directional_shadow_max_distance = 90.0
    sun.transform = Transform3D(Basis.looking_at(-SUN_DIR.normalized(), Vector3.UP), Vector3(0, 14, 0))
    add_child(sun)


func _build_ground() -> void:
    var plane := PlaneMesh.new()
    plane.size = Vector2(160, 160)
    var mat := StandardMaterial3D.new()
    mat.albedo_color = GRASS_TINT
    mat.roughness = 1.0
    if packed:   # Build Windows: a textura vai importada no .pck
        mat.albedo_texture = load("res://" + GRASS)
    else:
        var img := Image.load_from_file(_repo_path(GRASS))
        if img != null:
            mat.albedo_texture = ImageTexture.create_from_image(img)
    if mat.albedo_texture != null:
        mat.uv1_scale = Vector3(80, 80, 1)   # a relva repete a cada 2 m, como no terreno do jogo
    else:
        push_warning("demo: sem textura de relva em %s" % GRASS)
    plane.material = mat
    var ground := MeshInstance3D.new()
    ground.name = "Chao"
    ground.mesh = plane
    add_child(ground)


func _budgets() -> Dictionary:
    var file := FileAccess.open(_repo_path(BUDGETS), FileAccess.READ)
    if file == null:
        push_error("demo: falta %s" % BUDGETS)
        return {}
    var data = JSON.parse_string(file.get_as_text())
    return data.get("pieces", {}) if data is Dictionary else {}


func _build_pieces() -> void:
    var scene: Node
    if packed:   # Build Windows: o glTF foi importado para uma cena no .pck
        var resource: PackedScene = load("res://" + PACK)
        if resource != null:
            scene = resource.instantiate()
    if scene == null:
        var doc := GLTFDocument.new()
        var state := GLTFState.new()
        var err := doc.append_from_file(_repo_path(PACK), state)
        if err != OK:
            push_error("demo: não consegui ler %s (%s)" % [PACK, err])
            return
        scene = doc.generate_scene(state)
    for child in scene.get_children():
        if child is MeshInstance3D:
            sources[child.name] = child.mesh
    scene.free()

    var ids: Array[String] = []
    for id in _budgets().keys():
        ids.append(String(id))
    var rocks := ids.filter(func(id): return id.begins_with("rocha_"))
    var formations := ids.filter(func(id): return id.begins_with("formacao_"))
    var details := ids.filter(func(id): return id.begins_with("detalhe_"))

    for i in rocks.size():   # as seis rochas, lado a lado no tamanho real
        _place(rocks[i], Vector3((i - (rocks.size() - 1) / 2.0) * 2.7, 0, 0), i * 0.7)
    for i in formations.size():   # as três formações, atrás
        _place(formations[i], Vector3((i - (formations.size() - 1) / 2.0) * 7.0, 0, -10), i * 1.1)

    # o detalhe miúdo espalhado pelo chão, como o jogo o plantaria para quebrar a repetição
    var rng := RandomNumberGenerator.new()
    rng.seed = 147
    for i in 34:
        var id: String = details[rng.randi_range(0, details.size() - 1)]
        _place(id, Vector3(rng.randf_range(-13, 13), 0, rng.randf_range(-5, 7)),
               rng.randf_range(0, TAU), rng.randf_range(0.85, 1.6))


func _place(id: String, position: Vector3, rotation_y: float, scale := 1.0) -> void:
    for lod in [0, 1, 2]:
        var source: Mesh = sources.get("mapa_%s_a_LOD%d" % [id, lod])
        if source == null:
            push_warning("demo: falta a peça mapa_%s_a_LOD%d no GLB" % [id, lod])
            continue
        var instance := MeshInstance3D.new()
        instance.name = "%s_LOD%d" % [id, lod]
        instance.mesh = source          # a malha é partilhada: as peças repetidas não a copiam
        instance.position = position
        instance.rotation.y = rotation_y
        instance.scale = Vector3.ONE * scale
        instance.visible = lod == lod_state
        add_child(instance)
        if lod == 0:
            lod0.append(instance)
        elif lod == 1:
            lod1.append(instance)
        else:
            lod2.append(instance)


func _triangles(nodes: Array[Node3D]) -> int:
    var seen := {}
    var total := 0
    for node in nodes:
        var mesh := (node as MeshInstance3D).mesh
        if mesh == null or seen.has(mesh):
            continue
        seen[mesh] = true
        for surface in mesh.get_surface_count():
            var arrays := mesh.surface_get_arrays(surface)
            var indices = arrays[Mesh.ARRAY_INDEX]
            total += (indices.size() if indices != null else arrays[Mesh.ARRAY_VERTEX].size()) / 3
    return total


func _build_hud() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    hud = Label.new()
    hud.position = Vector2(26, 20)
    hud.add_theme_font_size_override("font_size", 18)
    hud.add_theme_color_override("font_color", Color("#eef2ee"))
    hud.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
    hud.add_theme_constant_override("shadow_offset_x", 1)
    hud.add_theme_constant_override("shadow_offset_y", 1)
    layer.add_child(hud)
    _update_hud()


func _update_hud() -> void:
    var nodes: Array[Node3D] = lod0 if lod_state == 0 else (lod1 if lod_state == 1 else lod2)
    hud.text = "Granito de Tribola — biblioteca de ambiente V1\nLOD%d · %d instâncias · %d triângulos\nA/D orbitar · W/S aproximar · L LOD0/LOD1/LOD2 · 1/2/3 enquadrar" % [
        lod_state, nodes.size(), _triangles(nodes)]


func _toggle_lod() -> void:
    lod_state = (lod_state + 1) % 3
    var sets = [lod0, lod1, lod2]
    for i in sets.size():
        for node in sets[i]:
            node.visible = i == lod_state
    _update_hud()


func _apply_camera() -> void:
    if camera == null:
        camera = Camera3D.new()
        camera.name = "Camara"
        camera.fov = 72.0        # o campo de visão do jogo
        camera.near = 0.05
        camera.far = 300.0
        add_child(camera)
    camera.position = focus + Vector3(sin(yaw) * distance, 0.0, cos(yaw) * distance) + Vector3(0, EYE, 0)
    camera.look_at(focus + Vector3(0, EYE * 0.45, 0), Vector3.UP)


func _process(delta: float) -> void:
    if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
        yaw += delta * 0.9
    if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
        yaw -= delta * 0.9
    if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
        distance = max(3.0, distance - delta * 6.0)
    if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
        distance = min(45.0, distance + delta * 6.0)
    _apply_camera()


func _unhandled_input(event: InputEvent) -> void:
    if not (event is InputEventKey and event.pressed and not event.echo):
        return
    match event.keycode:
        KEY_L:
            _toggle_lod()
        KEY_1:
            focus = Vector3(0, 0.8, 0)
            distance = 11.0
        KEY_2:
            focus = Vector3(0, 1.6, -10)
            distance = 20.0
        KEY_3:
            focus = Vector3(0, 0.3, 3)
            distance = 6.0
        KEY_F12:
            var img := get_viewport().get_texture().get_image()
            var path := "user://granito_%d.png" % Time.get_ticks_msec()
            img.save_png(path)
            print("demo: captura em %s" % ProjectSettings.globalize_path(path))
        KEY_ESCAPE:
            get_tree().quit()
