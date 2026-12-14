extends Node3D
## Sentinel tactical terrain demo.
## Loads an exported scenario (tools/sentinel-map-tool.mjs export) and draws the height grid, the scenario objects and
## the authored routes with flat placeholder colours. It reads data only: no combat, no campaign, no final art.
## Keys 1–4 switch layouts.

const SCENARIOS := [
	"mountain-pass-ambush",
	"lusitanian-settlement-defence",
	"roman-outpost",
	"abandoned-settlement",
]

var _camera: Camera3D
var _scenario_root: Node3D
var _hint: Label


func _ready() -> void:
	_build_world()
	_camera = Camera3D.new()
	_camera.fov = 55.0
	_camera.far = 900.0
	add_child(_camera)
	var ui := CanvasLayer.new()
	add_child(ui)
	_hint = Label.new()
	_hint.position = Vector2(18, 14)
	_hint.add_theme_font_size_override("font_size", 16)
	ui.add_child(_hint)
	load_scenario(SCENARIOS[0])


func load_scenario(scenario_id: String) -> void:
	var path := "res://data/%s.json" % scenario_id
	if not FileAccess.file_exists(path):
		push_error("Missing scenario export: %s (run node tools/sentinel-map-tool.mjs export)" % path)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Invalid scenario JSON: %s" % path)
		return
	var data: Dictionary = parsed as Dictionary
	if _scenario_root != null:
		_scenario_root.queue_free()
	_scenario_root = Node3D.new()
	_scenario_root.name = scenario_id
	add_child(_scenario_root)
	_scenario_root.add_child(_build_terrain(data))
	_scenario_root.add_child(_build_objects(data))
	_scenario_root.add_child(_build_routes(data))
	var w: float = data.size.w
	var h: float = data.size.h
	_camera.position = Vector3(w * 0.5, maxf(w, h) * 1.05, h * 1.35)
	_camera.look_at(Vector3(w * 0.5, 0.0, h * 0.45))
	_hint.text = "%s   [1-4] layouts" % data.title
	print("Loaded %s: %d objects, %d routes" % [scenario_id, data.objects.size(), data.routes.size()])


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var index: int = event.keycode - KEY_1
		if index >= 0 and index < SCENARIOS.size():
			load_scenario(SCENARIOS[index])


func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.07, 0.08, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.6, 0.62)
	env.ambient_light_energy = 0.45
	env.fog_enabled = true
	env.fog_light_color = Color(0.13, 0.15, 0.16)
	env.fog_density = 0.0025
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, 34.0, 0.0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	add_child(sun)


func _build_terrain(data: Dictionary) -> MeshInstance3D:
	var grid: Dictionary = data.grid
	var nx: int = grid.nx
	var ny: int = grid.ny
	var cell: float = grid.cell
	var x0: float = grid.x0
	var y0: float = grid.y0
	var heights: Array = grid.heights
	var kinds: Array = grid.kinds
	var palette: Dictionary = data.palette
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in ny - 1:
		for i in nx - 1:
			var k: int = j * nx + i
			st.set_color(_kind_colour(palette, String(kinds[k])))
			var p00 := Vector3(x0 + i * cell, heights[k], y0 + j * cell)
			var p10 := Vector3(x0 + (i + 1) * cell, heights[k + 1], y0 + j * cell)
			var p01 := Vector3(x0 + i * cell, heights[k + nx], y0 + (j + 1) * cell)
			var p11 := Vector3(x0 + (i + 1) * cell, heights[k + nx + 1], y0 + (j + 1) * cell)
			st.add_vertex(p00)
			st.add_vertex(p10)
			st.add_vertex(p11)
			st.add_vertex(p00)
			st.add_vertex(p11)
			st.add_vertex(p01)
	st.generate_normals()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.95
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var terrain := MeshInstance3D.new()
	terrain.name = "Terrain"
	terrain.mesh = st.commit()
	terrain.material_override = material
	return terrain


func _build_objects(data: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Objects"
	for object: Dictionary in data.objects:
		var visual: Dictionary = object.visual
		var colour := Color(visual.colour[0], visual.colour[1], visual.colour[2])
		var radius: float = object.radius
		var height: float = visual.height
		var instance := MeshInstance3D.new()
		instance.name = String(object.id).replace(".", "_")
		match String(visual.form):
			"hut":
				var hut := CylinderMesh.new()
				hut.top_radius = radius * 0.12
				hut.bottom_radius = radius * 0.85
				hut.height = height
				instance.mesh = hut
			"tower", "fence", "marker":
				var post := BoxMesh.new()
				post.size = Vector3(radius * 0.5, height, radius * 0.5)
				instance.mesh = post
			"rock":
				var stone := SphereMesh.new()
				stone.radius = radius * 0.7
				stone.height = height
				instance.mesh = stone
			"wall", "crates", "gate", "debris":
				var block := BoxMesh.new()
				block.size = Vector3(radius * 1.3, height, radius * 0.6)
				instance.mesh = block
			"ground-mark", "brush", "fire":
				var mark := CylinderMesh.new()
				mark.top_radius = radius * 0.55
				mark.bottom_radius = radius * 0.55
				mark.height = 0.15
				instance.mesh = mark
			_:
				var generic := BoxMesh.new()
				generic.size = Vector3(radius, height, radius)
				instance.mesh = generic
		var material := StandardMaterial3D.new()
		material.albedo_color = colour
		material.roughness = 1.0
		instance.material_override = material
		instance.position = Vector3(object.x, float(object.z) + height * 0.5, object.y)
		instance.rotation.y = float(object.rotation)
		root.add_child(instance)
	return root


func _build_routes(data: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Routes"
	for route: Dictionary in data.routes:
		var mesh := ImmediateMesh.new()
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.vertex_color_use_as_albedo = true
		mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, material)
		mesh.surface_set_color(Color(0.82, 0.45, 0.24) if route.side == "lusitanos" else Color(0.66, 0.28, 0.22))
		for point: Dictionary in route.pts:
			mesh.surface_add_vertex(Vector3(point.x, _height_at(data, point.x, point.y) + 1.2, point.y))
		mesh.surface_end()
		var line := MeshInstance3D.new()
		line.name = String(route.id)
		line.mesh = mesh
		root.add_child(line)
	return root


func _height_at(data: Dictionary, x: float, y: float) -> float:
	var grid: Dictionary = data.grid
	var nx: int = grid.nx
	var ny: int = grid.ny
	var fx: float = (x - float(grid.x0)) / float(grid.cell)
	var fy: float = (y - float(grid.y0)) / float(grid.cell)
	var i: int = clampi(int(floor(fx)), 0, nx - 2)
	var j: int = clampi(int(floor(fy)), 0, ny - 2)
	var u: float = clampf(fx - i, 0.0, 1.0)
	var v: float = clampf(fy - j, 0.0, 1.0)
	var k: int = j * nx + i
	var heights: Array = grid.heights
	return lerpf(lerpf(heights[k], heights[k + 1], u), lerpf(heights[k + nx], heights[k + nx + 1], u), v)


func _kind_colour(palette: Dictionary, kind: String) -> Color:
	if palette.has(kind):
		var c: Array = palette[kind]
		return Color(c[0], c[1], c[2])
	return Color(0.3, 0.3, 0.3)
