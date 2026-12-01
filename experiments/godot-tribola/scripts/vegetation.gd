class_name Vegetation
extends Node3D
## Places the environment pack (cork oak, Iberian oak, heather, bracken, granite) and procedural grass tufts over the
## gorge from Valley masks. Each kind becomes tiled MultiMesh instances with a near (LOD0) and far (LOD1) mesh by
## visibility range. Leaf cards get the wind shader; bark and granite keep the pack's own materials. Deterministic.

const TILE := 60.0

var valley: Valley
var terrain: Terrain
var stats := {}
var lod_near := 70.0
var far_end := 420.0
var _leaf_mats := {}
var _rng := RandomNumberGenerator.new()

func _init(p_valley: Valley, p_terrain: Terrain) -> void:
	valley = p_valley; terrain = p_terrain
	name = "Vegetation"

func build() -> void:
	_rng.seed = 2024
	var lo := Vector2(-Valley.MARGIN + 4.0, -Valley.MARGIN + 4.0)
	var hi := Vector2(Valley.W + Valley.MARGIN - 4.0, Valley.H + Valley.MARGIN - 4.0)
	var play_lo := Vector2(-15.0, -15.0)
	var play_hi := Vector2(Valley.W + 15.0, Valley.H + 15.0)
	# trees: cork oaks dominate the slopes, smaller Iberian oaks fill the groves' edges
	_scatter("cork_oak", lo, hi, 5.2, func(x, z): return valley.forest(x, z) * 0.85, Vector2(0.75, 1.25), 0.06, 7.0)
	_scatter("iberian_oak", lo, hi, 4.2, func(x, z): return valley.forest(x, z) * 0.55 + valley.heath(x, z) * 0.05, Vector2(0.8, 1.35), 0.06, 4.0)
	# understory: heather on open slopes, bracken under and around trees
	_scatter("heather", play_lo, play_hi, 1.7, func(x, z): return valley.heath(x, z) * 0.9, Vector2(0.7, 1.4), 0.1, 1.0, 140.0)
	_scatter("fern", play_lo, play_hi, 1.9, func(x, z): return valley.forest(x, z) * 0.7 + valley.wet_mask(x, z) * 0.12 * (1.0 - valley.water_mask(x, z)), Vector2(0.8, 1.5), 0.1, 0.8, 110.0)
	# granite: outcrops on the wall, boulders scattered over the slopes
	_scatter("granite_outcrop", lo, hi, 4.6, func(x, z): return valley.rock(x, z) * 0.95, Vector2(1.1, 3.2), 0.35, 2.5, 0.0, -0.45)
	_scatter("granite_boulder", lo, hi, 3.4, func(x, z): return valley.rock(x, z) * 0.7 + valley.heath(x, z) * 0.05 + valley.forest(x, z) * 0.04 + valley.wet_mask(x, z) * 0.10 * (1.0 - valley.road_mask(x, z)), Vector2(0.5, 1.8), 0.4, 1.5, 0.0, -0.3)
	_build_grass(play_lo, play_hi)

## Jittered-grid placement of one environment model. `chance(x, z)` in 0..1 decides each candidate.
func _scatter(id: String, lo: Vector2, hi: Vector2, spacing: float, chance: Callable, scale_range: Vector2,
		tilt: float, sway: float, cull := 0.0, sink := 0.0) -> void:
	var meshes := _load_meshes(id, sway)
	if meshes.is_empty(): return
	var tiles := {}
	var count := 0
	var gx := int((hi.x - lo.x) / spacing); var gz := int((hi.y - lo.y) / spacing)
	for j in gz:
		for i in gx:
			var x := lo.x + (i + _rng.randf()) * spacing
			var z := lo.y + (j + _rng.randf()) * spacing
			var outside := x < -10.0 or x > Valley.W + 10.0 or z < -10.0 or z > Valley.H + 10.0
			if _rng.randf() >= float(chance.call(x, z)) * (0.5 if outside else 1.0): continue
			if valley.water_mask(x, z) > 0.05 or valley.road_mask(x, z) > 0.05: continue
			var s := _rng.randf_range(scale_range.x, scale_range.y)
			var y := terrain.height_at(x, z) + sink * s
			var basis := Basis(Vector3.UP, _rng.randf() * TAU)
			basis = basis * Basis(Vector3(1, 0, 0), _rng.randf_range(-tilt, tilt)) * Basis(Vector3(0, 0, 1), _rng.randf_range(-tilt, tilt))
			basis = basis.scaled(Vector3.ONE * s)
			var key := Vector2i(floori(x / TILE), floori(z / TILE))
			if not tiles.has(key): tiles[key] = []
			tiles[key].append(Transform3D(basis, Vector3(x, y, z)))
			count += 1
	stats[id] = count
	var end := cull if cull > 0.0 else far_end
	for key in tiles:
		var xf: Array = tiles[key]
		for lod in 2:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = meshes[lod]
			mm.instance_count = xf.size()
			for k in xf.size(): mm.set_instance_transform(k, xf[k])
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "%s_%d_%d_%d" % [id, lod, key.x, key.y]
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod == 0 and (sway >= 4.0 or id.begins_with("granite")) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if lod == 0:
				mmi.visibility_range_end = minf(lod_near, end); mmi.visibility_range_end_margin = 6.0
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			else:
				mmi.visibility_range_begin = minf(lod_near, end); mmi.visibility_range_begin_margin = 6.0
				mmi.visibility_range_end = end
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			mmi.set_meta("lod", lod); mmi.set_meta("end", end)
			add_child(mmi)

## LOD0 and LOD1 meshes of a pack model, with leaf/understory surfaces switched to the wind card shader.
func _load_meshes(id: String, sway: float) -> Array:
	var scene: PackedScene = load("res://assets/env/models/%s.glb" % id)
	if scene == null:
		push_error("missing model " + id); return []
	var root := scene.instantiate()
	var out := []
	for lod in 2:
		var node := root.find_child("env_%s_LOD%d" % [id, lod], true, false) as MeshInstance3D
		if node == null:
			push_error("missing LOD%d in %s" % [lod, id]); root.free(); return []
		var mesh: Mesh = node.mesh.duplicate()
		for si in mesh.get_surface_count():
			var mat := mesh.surface_get_material(si)
			if node.get_surface_override_material(si) != null: mat = node.get_surface_override_material(si)
			if mat is BaseMaterial3D and (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				mesh.surface_set_material(si, _leaf_material(mat as BaseMaterial3D, sway))
		out.append(mesh)
	root.free()
	return out

func _leaf_material(src: BaseMaterial3D, sway: float) -> ShaderMaterial:
	var key := "%s_%s" % [src.resource_name, sway]
	if _leaf_mats.has(key): return _leaf_mats[key]
	var m := ShaderMaterial.new(); m.shader = load("res://shaders/foliage_card.gdshader")
	m.set_shader_parameter("albedo_tex", src.albedo_texture)
	m.set_shader_parameter("albedo", src.albedo_color)
	m.set_shader_parameter("cutoff", src.alpha_scissor_threshold if src.alpha_scissor_threshold > 0.0 else 0.4)
	if src.normal_enabled and src.normal_texture != null:
		m.set_shader_parameter("normal_tex", src.normal_texture)
	else:
		m.set_shader_parameter("use_normal", 0.0)
	m.set_shader_parameter("sway_height", maxf(sway, 0.6))
	m.set_shader_parameter("wind", 1.0 if sway >= 4.0 else 1.5)
	_leaf_mats[key] = m
	return m

## Short grass tufts on the valley floor and gentle slopes (procedural mesh from the Vau presentation landscape).
func _build_grass(lo: Vector2, hi: Vector2) -> void:
	var fn := FastNoiseLite.new(); fn.frequency = 0.05; fn.seed = 17
	var tiles := {}
	var step := 1.05
	var count := 0
	for gz in int((hi.y - lo.y) / step):
		for gx in int((hi.x - lo.x) / step):
			var x := lo.x + (gx + _rng.randf()) * step
			var z := lo.y + (gz + _rng.randf()) * step
			if valley.road_mask(x, z) > 0.3 or valley.water_mask(x, z) > 0.1 or valley.rock(x, z) > 0.35: continue
			if terrain.normal_at(x, z).y < 0.75: continue
			var dens := fn.get_noise_2d(x, z) * 0.5 + 0.5
			if _rng.randf() > pow(dens, 2.0) * (1.25 - valley.forest(x, z) * 0.7): continue
			var key := Vector2i(floori(x / 48.0), floori(z / 48.0))
			if not tiles.has(key): tiles[key] = []
			var dry := valley.dry(x, z)
			tiles[key].append([Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.7, 1.6)),
				Vector3(x, terrain.height_at(x, z), z)), Color(0.9, 1.0, 0.75).lerp(Color(1.3, 1.1, 0.7), dry)])
			count += 1
	stats["grass_tufts"] = count
	var mesh := _tuft_mesh()
	var mat := ShaderMaterial.new(); mat.shader = load("res://shaders/grass_tuft.gdshader")
	for key in tiles:
		var arr: Array = tiles[key]
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.mesh = mesh
		mm.instance_count = arr.size()
		for j in arr.size():
			mm.set_instance_transform(j, arr[j][0]); mm.set_instance_color(j, arr[j][1])
		var mmi := MultiMeshInstance3D.new(); mmi.multimesh = mm; mmi.material_override = mat
		mmi.name = "tufts_%d_%d" % [key.x, key.y]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = 85.0; mmi.visibility_range_end_margin = 10.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		add_child(mmi)

func _tuft_mesh() -> ArrayMesh:
	var v := PackedVector3Array(); var c := PackedColorArray(); var n := PackedVector3Array(); var idx := PackedInt32Array()
	var blades := 9
	for b in blades:
		var a := TAU * b / blades + b * 0.37
		var h := 0.30 + 0.20 * ((b * 7) % 5) / 4.0
		var lean := 0.10 + 0.05 * (b % 3)
		var dir := Vector3(cos(a), 0, sin(a)); var side := Vector3(-dir.z, 0, dir.x) * 0.028
		var base := v.size()
		v.append_array([dir * 0.03 - side, dir * 0.03 + side, dir * (0.03 + lean) + Vector3(0, h, 0)])
		for k in 3: n.append(Vector3.UP)
		c.append_array([Color(0.10, 0.13, 0.05), Color(0.10, 0.13, 0.05), Color(0.42, 0.44, 0.20)])
		idx.append_array([base, base + 2, base + 1])
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v; arrays[Mesh.ARRAY_COLOR] = c; arrays[Mesh.ARRAY_NORMAL] = n; arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays); return m

## Quality preset hook: near/far switch and far cull.
func set_detail(p_lod_near: float, p_far_end: float, grass_m: float) -> void:
	lod_near = p_lod_near; far_end = p_far_end
	for c in get_children():
		var mmi := c as MultiMeshInstance3D
		if mmi == null: continue
		if String(mmi.name).begins_with("tufts_"):
			mmi.visible = grass_m > 0.0; mmi.visibility_range_end = grass_m
			continue
		if not mmi.has_meta("lod"): continue
		var end: float = mmi.get_meta("end")
		var near := minf(lod_near, end)
		if int(mmi.get_meta("lod")) == 0: mmi.visibility_range_end = near
		else:
			mmi.visibility_range_begin = near
			mmi.visibility_range_end = minf(end, far_end)
