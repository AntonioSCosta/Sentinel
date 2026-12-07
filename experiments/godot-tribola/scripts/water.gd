class_name Water
extends MeshInstance3D
## The stream: a ribbon along Valley.stream_z, at a level just under the banks, widening and shallowing at the ford.
## Shader: shaders/stream.gdshader (refraction, depth colour, foam).
## Granite boulders in the bed and banks are placed by Vegetation._stream_rocks().

var valley: Valley

func _init(p_valley: Valley) -> void:
	valley = p_valley
	name = "Stream"

## A1 water (softer sheen, no glow, wider shore blend); off is the original shader path.
func set_refine(on: bool) -> void:
	var mat := material_override as ShaderMaterial
	if mat != null: mat.set_shader_parameter("refine", 1.0 if on else 0.0)

func build() -> void:
	var v := PackedVector3Array(); var c := PackedColorArray(); var n := PackedVector3Array(); var idx := PackedInt32Array()
	var x := -Valley.MARGIN
	var row := 0
	var bank_noise := FastNoiseLite.new(); bank_noise.seed = 29; bank_noise.frequency = 0.05; bank_noise.fractal_octaves = 3
	var width_noise := FastNoiseLite.new(); width_noise.seed = 41; width_noise.frequency = 0.015; width_noise.fractal_octaves = 3
	while x <= Valley.W + Valley.MARGIN:
		var z := valley.stream_z(x)
		var ford := 1.0 - smoothstep(4.0, 11.0, absf(x - Valley.FORD_X))
		var half := lerpf(6.0, 7.0, ford)   # ~12 m normal, ~14 m ford
		# secondary width modulation: narrower chokes, wider lagoons
		half += width_noise.get_noise_2d(x * 0.6, 777.0) * 1.4
		var y := valley.floor_height(x) - lerpf(0.55, 0.12, ford)
		# irregular banks: per-row noise offsets so edges are not parallel/uniform
		var lb_off := bank_noise.get_noise_2d(x * 0.9, 1000.0) * 1.6
		var rb_off := bank_noise.get_noise_2d(x * 0.9 + 500.0, 2000.0) * 1.6
		v.append(Vector3(x, y, z - half + lb_off)); v.append(Vector3(x, y, z + half + rb_off))
		var depth := Color(lerpf(0.9, 0.3, ford), 0, 0)
		c.append(depth); c.append(depth)
		n.append(Vector3.UP); n.append(Vector3.UP)
		if row > 0:
			var a := (row - 1) * 2
			idx.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
		row += 1
		x += 1.0
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v; arrays[Mesh.ARRAY_COLOR] = c; arrays[Mesh.ARRAY_NORMAL] = n; arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = m
	var mat := ShaderMaterial.new(); mat.shader = load("res://shaders/stream.gdshader")
	var noise := FastNoiseLite.new(); noise.frequency = 0.03; noise.seed = 11; noise.fractal_octaves = 4
	var tex := NoiseTexture2D.new(); tex.noise = noise; tex.width = 512; tex.height = 512; tex.seamless = true; tex.as_normal_map = true
	mat.set_shader_parameter("ripple", tex)
	mat.set_shader_parameter("refine", 0.0)
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
