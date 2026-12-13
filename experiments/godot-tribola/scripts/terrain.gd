class_name Terrain
extends Node3D
## Ground mesh of the gorge built from Valley: a regular grid (CELL metres) covering the playable area plus a margin.
## Material weights are baked per vertex (COLOR = grass, dry, rock, road; UV2 = wet, litter) and blended in
## ground.gdshader with the Poly Haven textures. Heights are cached for fast bilinear queries (camera, placement).

const CELL := 1.25

var valley: Valley
var nx: int
var nz: int
var x0: float
var z0: float
var heights := PackedFloat32Array()
var stats := {"vertices": 0, "triangles": 0}
var ground_mat: ShaderMaterial

func _init(p_valley: Valley) -> void:
	valley = p_valley
	name = "Terrain"

func build() -> void:
	x0 = -Valley.MARGIN; z0 = -Valley.MARGIN
	nx = int((Valley.W + 2.0 * Valley.MARGIN) / CELL) + 1
	nz = int((Valley.H + 2.0 * Valley.MARGIN) / CELL) + 1
	heights.resize(nx * nz)
	for j in nz:
		var z := z0 + j * CELL
		for i in nx:
			heights[j * nx + i] = valley.height(x0 + i * CELL, z)
	var verts := PackedVector3Array(); verts.resize(nx * nz)
	var normals := PackedVector3Array(); normals.resize(nx * nz)
	var colors := PackedColorArray(); colors.resize(nx * nz)
	var road_uv := PackedVector2Array(); road_uv.resize(nx * nz)
	var uv2 := PackedVector2Array(); uv2.resize(nx * nz)
	for j in nz:
		var z := z0 + j * CELL
		for i in nx:
			var x := x0 + i * CELL
			var k := j * nx + i
			verts[k] = Vector3(x, heights[k], z)
			var hl := heights[k - 1] if i > 0 else heights[k]
			var hr := heights[k + 1] if i < nx - 1 else heights[k]
			var hd := heights[k - nx] if j > 0 else heights[k]
			var hu := heights[k + nx] if j < nz - 1 else heights[k]
			normals[k] = Vector3(hl - hr, 2.0 * CELL, hd - hu).normalized()
			# Signed distance to the existing road, interpolated without moving the shelf.
			road_uv[k] = Vector2(z - valley.road_z(x), 0.0)
			var road := valley.road_mask(x, z)
			var rock := valley.rock(x, z) * (1.0 - road)
			var dry := valley.dry(x, z) * (1.0 - road) * (1.0 - rock)
			var grass := (1.0 - dry) * (1.0 - road) * (1.0 - rock)
			colors[k] = Color(grass, dry, rock, road)
			uv2[k] = Vector2(valley.wet_mask(x, z) * (1.0 - road * 0.5), valley.forest(x, z))
	var idx := PackedInt32Array(); idx.resize((nx - 1) * (nz - 1) * 6)
	var n := 0
	for j in nz - 1:
		for i in nx - 1:
			var a := j * nx + i
			var b := a + 1
			var c := a + nx
			var d := c + 1
			idx[n] = a; idx[n + 1] = b; idx[n + 2] = c
			idx[n + 3] = b; idx[n + 4] = d; idx[n + 5] = c
			n += 6
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts; arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = road_uv
	arrays[Mesh.ARRAY_COLOR] = colors; arrays[Mesh.ARRAY_TEX_UV2] = uv2; arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new(); mi.name = "Ground"; mi.mesh = mesh
	mi.material_override = _material()
	ground_mat = mi.material_override
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mi)
	_build_collision()
	_build_backdrop(mi.material_override)
	stats["vertices"] = nx * nz; stats["triangles"] = idx.size() / 3

## Coarse ring of distant hills around the playable terrain. Inside the fine terrain the backdrop sinks below it.
func _build_backdrop(mat: Material) -> void:
	var cell := 12.0
	var lo := Vector2(-900.0, -900.0)
	var bx := int((Valley.W + 1800.0) / cell) + 1
	var bz := int((Valley.H + 1800.0) / cell) + 1
	var v := PackedVector3Array(); var n := PackedVector3Array(); var c := PackedColorArray(); var u2 := PackedVector2Array()
	var hgt := PackedFloat32Array(); hgt.resize(bx * bz)
	var in_lo := Vector2(x0, z0); var in_hi := Vector2(x0 + (nx - 1) * CELL, z0 + (nz - 1) * CELL)
	for j in bz:
		for i in bx:
			var x := lo.x + i * cell; var z := lo.y + j * cell
			var h := valley.backdrop_height(x, z)
			var inside := x > in_lo.x and x < in_hi.x and z > in_lo.y and z < in_hi.y
			if inside:
				var edge := minf(minf(x - in_lo.x, in_hi.x - x), minf(z - in_lo.y, in_hi.y - z))
				h -= 0.6 if edge < cell * 1.5 else 6.0
			hgt[j * bx + i] = h
	for j in bz:
		for i in bx:
			var k := j * bx + i
			var x := lo.x + i * cell; var z := lo.y + j * cell
			v.append(Vector3(x, hgt[k], z))
			var hl := hgt[k - 1] if i > 0 else hgt[k]; var hr := hgt[k + 1] if i < bx - 1 else hgt[k]
			var hd := hgt[k - bx] if j > 0 else hgt[k]; var hu := hgt[k + bx] if j < bz - 1 else hgt[k]
			var nrm := Vector3(hl - hr, 2.0 * cell, hd - hu).normalized()
			n.append(nrm)
			var dry := clampf(0.55 + valley.dry(x, z) * 0.4, 0.0, 1.0)
			c.append(Color(1.0 - dry, dry, smoothstep(0.85, 0.65, nrm.y), 0.0))
			u2.append(Vector2(0.0, 0.85))   # dark, as if under scrub and woods at distance
	var idx := PackedInt32Array()
	for j in bz - 1:
		for i in bx - 1:
			var a := j * bx + i
			idx.append_array([a, a + 1, a + bx, a + 1, a + bx + 1, a + bx])
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v; arrays[Mesh.ARRAY_NORMAL] = n; arrays[Mesh.ARRAY_COLOR] = c
	arrays[Mesh.ARRAY_TEX_UV2] = u2; arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new(); mi.name = "Backdrop"; mi.mesh = m; mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

## Height field collider for physics (boulders in T1) and ray picks.
func _build_collision() -> void:
	var shape := HeightMapShape3D.new()
	shape.map_width = nx; shape.map_depth = nz; shape.map_data = heights
	var cs := CollisionShape3D.new(); cs.shape = shape
	var body := StaticBody3D.new(); body.name = "GroundBody"
	body.position = Vector3(x0 + (nx - 1) * CELL * 0.5, 0.0, z0 + (nz - 1) * CELL * 0.5)
	body.scale = Vector3(CELL, 1.0, CELL)
	body.add_child(cs)
	add_child(body)

func granite_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/tor.gdshader")
	for key in ["t_rock", "n_rock", "grain", "noise_tex"]:
		mat.set_shader_parameter(key, ground_mat.get_shader_parameter(key))
	return mat

func _material() -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = load("res://shaders/ground.gdshader")
	for k in ["grass", "dry", "rock", "road"]:
		var base: String = "road" if k == "road" else "terrain_" + k
		m.set_shader_parameter("t_" + k, load("res://assets/tex/%s_color.jpg" % base))
		m.set_shader_parameter("n_" + k, load("res://assets/tex/%s_normal.jpg" % base))
	var noise := FastNoiseLite.new(); noise.frequency = 0.02; noise.seed = 5; noise.fractal_octaves = 4
	var tex := NoiseTexture2D.new(); tex.noise = noise; tex.width = 512; tex.height = 512; tex.seamless = true
	m.set_shader_parameter("noise_tex", tex)
	m.set_shader_parameter("grain", load("res://assets/env/models/granite_boulder_env_granite_color.jpg"))
	return m

## A1 material variation on the revised ground.
func set_refine(on: bool) -> void:
	if ground_mat != null: ground_mat.set_shader_parameter("refine", 1.0 if on else 0.0)

## Bilinear height from the cached grid (clamped to the grid).
func height_at(x: float, z: float) -> float:
	var fx := clampf((x - x0) / CELL, 0.0, nx - 1.001)
	var fz := clampf((z - z0) / CELL, 0.0, nz - 1.001)
	var i := int(fx); var j := int(fz); var u := fx - i; var v := fz - j; var k := j * nx + i
	return heights[k] * (1.0 - u) * (1.0 - v) + heights[k + 1] * u * (1.0 - v) \
		+ heights[k + nx] * (1.0 - u) * v + heights[k + nx + 1] * u * v

## Surface normal from the cached grid.
func normal_at(x: float, z: float) -> Vector3:
	var e := CELL
	return Vector3(height_at(x - e, z) - height_at(x + e, z), 2.0 * e, height_at(x, z - e) - height_at(x, z + e)).normalized()
