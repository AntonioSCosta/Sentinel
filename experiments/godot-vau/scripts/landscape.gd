class_name Landscape
extends Node3D
## The Vau terrain and vegetation rebuilt from the Three.js export. Ground, water, road and trail meshes are the very
## vertices flora.js produces. Vegetation is split into spatial tiles of MultiMesh instances with visibility ranges
## (near/far LOD), so frustum culling and LOD are done by the engine instead of the per-frame JS loop in Scatter.update().

const TILE := 64.0
var d: VauData
var nx: int; var ny: int; var cell: float; var x0: float; var y0: float
var heights: PackedFloat32Array
var stats := {"tiles": 0, "multimesh_nodes": 0, "instances": 0, "ground_tris": 0}
var lod_near := 70.0       # m (the Three.js 'media' quality uses lodNear from QUALITY)
var cull_scale := 1.0
var variant := "faithful"
var pres_stats := {"grass_tufts": 0, "rock_cluster_rocks": 0}

func _init(data: VauData) -> void:
	d = data

func build() -> void:
	var t: Dictionary = d.m["terrain"]
	nx = int(t["nx"]); ny = int(t["ny"]); cell = float(t["cell"]); x0 = float(t["x0"]); y0 = float(t["y0"])
	heights = d.f32(t["height"])
	var vc := StandardMaterial3D.new()
	vc.vertex_color_use_as_albedo = true; vc.roughness = 0.95
	for me in d.m["meshes"]:
		var pres: bool = variant == "presentation"
		var mesh := d.geo_mesh(d.m["geos"][int(me["geo"])], pres and me["name"] == "chao")
		var mi := MeshInstance3D.new(); mi.name = me["name"]; mi.mesh = mesh
		var mat: Material = vc
		if me["transparent"]:
			mat = StandardMaterial3D.new(); mat.vertex_color_use_as_albedo = true; mat.roughness = 0.1
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; mat.albedo_color = Color(1, 1, 1, float(me["opacity"]))
			mat.emission_enabled = true; mat.emission = Color.from_rgba8((int(me["emissive"]) >> 16) & 255, (int(me["emissive"]) >> 8) & 255, int(me["emissive"]) & 255); mat.emission_energy_multiplier = float(me["emissiveIntensity"])
		elif me["name"] in ["estrada", "trilho"]:
			mat = vc.duplicate(); mat.roughness = 1.0
		if pres and me["name"] == "chao": mat = _ground_material()
		elif pres and me["name"] == "agua": mat = _water_material()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		if me["name"] == "chao": stats["ground_tris"] = (mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	_build_scatters(vc)
	if variant == "presentation":
		_build_grass()
		_build_rock_clusters()

func _build_scatters(base_mat: StandardMaterial3D) -> void:
	var mesh_cache := {}
	for sc in d.m["scatters"]:
		var n := int(sc["n"])
		if n == 0: continue
		var mats := d.f32(sc["mats"]); var cols := d.f32(sc["cols"])
		var tiles := {}   # key -> Array of instance indices
		for i in n:
			var k := Vector2i(floori(mats[i * 16 + 12] / TILE), floori(mats[i * 16 + 14] / TILE))
			if not tiles.has(k): tiles[k] = []
			tiles[k].append(i)
		for lod in 2:
			var gk = sc["near"] if lod == 0 else sc["far"]
			if gk == null: continue
			if not mesh_cache.has(int(gk)): mesh_cache[int(gk)] = d.geo_mesh(d.m["geos"][int(gk)])
			var mesh: ArrayMesh = mesh_cache[int(gk)]
			for key in tiles:
				var ids: Array = tiles[key]
				var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.mesh = mesh; mm.instance_count = ids.size()
				for j in ids.size():
					var i: int = ids[j]; var o := i * 16
					var bs := Basis(Vector3(mats[o], mats[o + 1], mats[o + 2]), Vector3(mats[o + 4], mats[o + 5], mats[o + 6]), Vector3(mats[o + 8], mats[o + 9], mats[o + 10]))
					if variant == "presentation":   # break repetition: random yaw, scale and a little tilt per instance (stable hash)
						var hs := sin(float(i) * 12.9898 + float(sc["name"].length()) * 78.233) * 43758.5453; hs -= floor(hs)
						var hs2 := sin(float(i) * 4.1414 + 9.7) * 24634.6345; hs2 -= floor(hs2)
						var is_rock := String(sc["name"]).begins_with("pen") or String(sc["name"]).begins_with("ped")
						bs = bs * Basis(Vector3.UP, hs * TAU) * Basis(Vector3.RIGHT, (hs2 - 0.5) * (0.5 if is_rock else 0.08)) * Basis.from_scale(Vector3.ONE * (0.85 + 0.38 * hs2))
					mm.set_instance_transform(j, Transform3D(bs, Vector3(mats[o + 12], mats[o + 13], mats[o + 14])))
					mm.set_instance_color(j, Color(cols[i * 3], cols[i * 3 + 1], cols[i * 3 + 2]))
				var mmi := MultiMeshInstance3D.new(); mmi.multimesh = mm; mmi.name = "%s_%d_%d_%d" % [sc["name"], lod, key.x, key.y]
				mmi.material_override = _foliage_material(String(sc["name"])) if variant == "presentation" else base_mat
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (sc["shadow"] and lod == 0) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				# LOD by visibility range: near mesh up to lod_near, far mesh beyond; whole tiles are culled by distance
				var cull := float(sc["cull"]) * cull_scale
				if sc["far"] != null:
					if lod == 0: mmi.visibility_range_end = lod_near; mmi.visibility_range_end_margin = 4.0; mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
					else: mmi.visibility_range_begin = lod_near; mmi.visibility_range_begin_margin = 4.0; mmi.visibility_range_end = minf(cull, 700.0)
				else:
					mmi.visibility_range_end = minf(cull, 700.0)
				mmi.set_meta("lod", lod); mmi.set_meta("cull", float(sc["cull"])); mmi.set_meta("has_far", sc["far"] != null)
				# tile AABB (instances are CPU-culled per tile by the engine)
				add_child(mmi); stats["multimesh_nodes"] += 1; stats["instances"] += ids.size() if lod == 0 else 0
		stats["tiles"] += tiles.size()

var _ground_lite: Shader
## Quality preset: the ground shader variant. lite = GROUND_LITE (one tiling, no normal maps), compiled from the same source.
func set_ground_lite(lite: bool) -> void:
	var g := get_node_or_null("chao") as MeshInstance3D
	if g == null or not (g.material_override is ShaderMaterial): return
	var full: Shader = load("res://shaders/ground.gdshader")
	if lite and _ground_lite == null:
		_ground_lite = Shader.new(); _ground_lite.code = full.code.replace("shader_type spatial;", "shader_type spatial;\n#define GROUND_LITE")
	(g.material_override as ShaderMaterial).shader = _ground_lite if lite else full

## Quality preset: near/far vegetation switch distance, cull distance scale and grass distance (0 = no grass).
func set_detail(p_lod_near: float, p_cull_scale: float, grass_m: float) -> void:
	lod_near = p_lod_near; cull_scale = p_cull_scale
	for c in get_children():
		if not (c is MultiMeshInstance3D): continue
		var mmi := c as MultiMeshInstance3D
		if String(mmi.name).begins_with("tufts_"):
			mmi.visible = grass_m > 0.0; mmi.visibility_range_end = grass_m; continue
		if not mmi.has_meta("lod"): continue
		var cull := minf(float(mmi.get_meta("cull")) * cull_scale, 700.0)
		if mmi.get_meta("has_far"):
			if int(mmi.get_meta("lod")) == 0: mmi.visibility_range_end = lod_near
			else: mmi.visibility_range_begin = lod_near; mmi.visibility_range_end = cull
		else: mmi.visibility_range_end = cull

## Bilinear height, the same formula as terrain.js heightAt (clamped to the grid).
func height_at(x: float, y: float) -> float:
	var fx := clampf((x - x0) / cell, 0.0, nx - 1.001); var fy := clampf((y - y0) / cell, 0.0, ny - 1.001)
	var i := int(floor(fx)); var j := int(floor(fy)); var u := fx - i; var v := fy - j; var k := j * nx + i
	return heights[k] * (1 - u) * (1 - v) + heights[k + 1] * u * (1 - v) + heights[k + nx] * (1 - u) * v + heights[k + nx + 1] * u * v


# ───────────── presentation variant ─────────────
var _foliage_cache := {}
func _foliage_material(nm: String) -> ShaderMaterial:
	var rock := nm.begins_with("pen") or nm.begins_with("ped") or nm == "muros" or nm == "poldras"
	var key := "rock" if rock else ("grass" if nm in ["erva", "mato"] else "tree")
	if not _foliage_cache.has(key):
		var m := ShaderMaterial.new(); m.shader = load("res://shaders/foliage.gdshader")
		m.set_shader_parameter("rock", 1.0 if rock else 0.0)
		m.set_shader_parameter("wind", 1.4 if key == "grass" else 1.0)
		m.set_shader_parameter("sway_height", 0.8 if key == "grass" else 4.5)
		m.set_shader_parameter("variation", 0.12 if rock else 0.2)
		_foliage_cache[key] = m
	return _foliage_cache[key]

func _noise_tex(freq: float, seed_v: int, normal := false) -> NoiseTexture2D:
	var n := FastNoiseLite.new(); n.frequency = freq; n.seed = seed_v; n.fractal_octaves = 4
	var t := NoiseTexture2D.new(); t.noise = n; t.width = 512; t.height = 512; t.seamless = true; t.as_normal_map = normal
	return t

func _ground_material() -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = load("res://shaders/ground.gdshader")
	for k in ["grass", "dry", "rock", "road"]:
		m.set_shader_parameter("t_" + k, load("res://assets/tex/%s_color.jpg" % ("road" if k == "road" else "terrain_" + k)))
		m.set_shader_parameter("n_" + k, load("res://assets/tex/%s_normal.jpg" % ("road" if k == "road" else "terrain_" + k)))
	var imgs := _splat_images()
	m.set_shader_parameter("splat", ImageTexture.create_from_image(imgs[0])); m.set_shader_parameter("splat2", ImageTexture.create_from_image(imgs[1]))
	m.set_shader_parameter("noise_tex", _noise_tex(0.02, 5))
	m.set_shader_parameter("origin", Vector2(x0, y0)); m.set_shader_parameter("extent", Vector2((nx - 1) * cell, (ny - 1) * cell))
	return m

func _water_material() -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = load("res://shaders/water.gdshader")
	m.set_shader_parameter("ripple", _noise_tex(0.03, 11, true))
	return m

## Splat maps from the tactical terrain kinds (nearest, then softened) plus stream wetness and woodland litter.
func _splat_images() -> Array:
	var kinds := d.u8(d.m["terrain"]["kind"])
	var K: Dictionary = d.m["kinds"]
	var w := PackedFloat32Array(); w.resize(nx * ny * 6)   # g d r p wet litter
	var table := {int(K["prado"]): [1.0, 0, 0, 0, 0, 0], int(K["seco"]): [0, 1.0, 0, 0, 0, 0], int(K["urze"]): [0.3, 0.7, 0, 0, 0, 0.1], int(K["souto"]): [0.4, 0.6, 0, 0, 0, 1.0],
		int(K["sobreiral"]): [0.4, 0.6, 0, 0, 0, 0.5], int(K["granito"]): [0, 0, 1.0, 0, 0, 0], int(K["agua"]): [0, 0, 0.7, 0, 1.0, 0], int(K["vau"]): [0, 0.3, 0.6, 0, 0.8, 0],
		int(K["estrada"]): [0, 0, 0, 1.0, 0, 0], int(K["trilho"]): [0, 0.4, 0, 0.6, 0, 0], int(K["socalco"]): [0.3, 0.7, 0, 0, 0, 0], int(K["clareira"]): [1.0, 0, 0, 0, 0, 0]}
	for i in nx * ny:
		var row: Array = table.get(int(kinds[i]), [1.0, 0, 0, 0, 0, 0])
		for c in 6: w[i * 6 + c] = row[c]
	# stream wetness: splat a falloff around the polyline
	var sp: Array = d.m["def"]["stream"]
	for si in range(sp.size() - 1):
		var a := Vector2(sp[si][0], sp[si][1]); var b := Vector2(sp[si + 1][0], sp[si + 1][1])
		var len_ := a.distance_to(b); var steps := int(len_ / 0.5) + 1
		for st in steps + 1:
			var p := a.lerp(b, float(st) / steps)
			for oy in range(-10, 11):
				for ox in range(-10, 11):
					var gx := int(round((p.x - x0) / cell)) + ox; var gy := int(round((p.y - y0) / cell)) + oy
					if gx < 0 or gy < 0 or gx >= nx or gy >= ny: continue
					var dd := Vector2(gx * cell + x0 - p.x, gy * cell + y0 - p.y).length()
					var wet := clampf(1.0 - dd / 9.0, 0.0, 1.0)
					var idx := (gy * nx + gx) * 6 + 4
					if wet > w[idx]: w[idx] = wet
	for pass_ in 3:   # soften: the kind grid is 1 m, hard edges read as stair steps
		var o := w.duplicate()
		for y in range(1, ny - 1):
			for x in range(1, nx - 1):
				for c in 6:
					var acc := 0.0
					for oy in range(-1, 2):
						for ox in range(-1, 2): acc += o[((y + oy) * nx + x + ox) * 6 + c]
					w[(y * nx + x) * 6 + c] = acc / 9.0
	var a1 := Image.create(nx, ny, false, Image.FORMAT_RGBA8); var a2 := Image.create(nx, ny, false, Image.FORMAT_RGBA8)
	for y in ny:
		for x in nx:
			var k := (y * nx + x) * 6
			a1.set_pixel(x, y, Color(w[k], w[k + 1], w[k + 2], w[k + 3])); a2.set_pixel(x, y, Color(w[k + 4], w[k + 5], 0, 1))
	return [a1, a2]

func _build_grass() -> void:
	var kinds := d.u8(d.m["terrain"]["kind"])
	var K: Dictionary = d.m["kinds"]
	var ok := [int(K["prado"]), int(K["seco"]), int(K["clareira"]), int(K["sobreiral"]), int(K["urze"])]
	var fn := FastNoiseLite.new(); fn.frequency = 0.045; fn.seed = 17
	var rng := RandomNumberGenerator.new(); rng.seed = 4242
	var tiles := {}
	var step := 1.15
	for gy in int(floor(float(ny) * cell / step)):
		for gx in int(floor(float(nx) * cell / step)):
			var x := x0 + gx * step + rng.randf() * step; var y := y0 + gy * step + rng.randf() * step
			if x < -20.0 or y < -20.0 or x > 260.0 or y > 200.0: continue
			var ci := clampi(int(round((y - y0) / cell)), 0, ny - 1) * nx + clampi(int(round((x - x0) / cell)), 0, nx - 1)
			if not (int(kinds[ci]) in ok): continue
			var dens := fn.get_noise_2d(x, y) * 0.5 + 0.5          # clumped, not uniform
			if rng.randf() > pow(dens, 2.2) * 1.15: continue
			var key := Vector2i(floori(x / 48.0), floori(y / 48.0))
			if not tiles.has(key): tiles[key] = []
			tiles[key].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3.ONE * rng.randf_range(0.7, 1.5)), Vector3(x, height_at(x, y), y)))
	var mesh := _tuft_mesh()
	var mat := _foliage_material("erva")
	for key in tiles:
		var arr: Array = tiles[key]
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.mesh = mesh; mm.instance_count = arr.size()
		for j in arr.size():
			mm.set_instance_transform(j, arr[j]); mm.set_instance_color(j, Color.WHITE.lerp(Color(0.9, 0.95, 0.7), rng.randf()))
		var mmi := MultiMeshInstance3D.new(); mmi.multimesh = mm; mmi.material_override = mat; mmi.name = "tufts_%d_%d" % [key.x, key.y]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mmi.visibility_range_end = 95.0; mmi.visibility_range_end_margin = 10.0; mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		add_child(mmi); pres_stats["grass_tufts"] += arr.size()

func _tuft_mesh() -> ArrayMesh:
	var v := PackedVector3Array(); var c := PackedColorArray(); var n := PackedVector3Array(); var idx := PackedInt32Array()
	var blades := 7
	for b in blades:
		var a := TAU * b / blades + b * 0.37; var h := 0.32 + 0.16 * ((b * 7) % 5) / 4.0; var lean := 0.12 + 0.04 * (b % 3)
		var dir := Vector3(cos(a), 0, sin(a)); var side := Vector3(-dir.z, 0, dir.x) * 0.025
		var base := v.size()
		v.append_array([dir * 0.03 - side, dir * 0.03 + side, dir * (0.03 + lean) + Vector3(0, h, 0)])
		for k in 3: n.append(Vector3.UP)
		c.append_array([Color(0.10, 0.16, 0.05), Color(0.10, 0.16, 0.05), Color(0.45, 0.5, 0.2)])
		idx.append_array([base, base + 2, base + 1])
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX); arrays[Mesh.ARRAY_VERTEX] = v; arrays[Mesh.ARRAY_COLOR] = c; arrays[Mesh.ARRAY_NORMAL] = n; arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays); return m

## Rock outcrops are clustered: every large boulder gets a scatter of small stones around it.
func _build_rock_clusters() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 99
	var small_geo := -1
	for sc in d.m["scatters"]:
		if String(sc["name"]).begins_with("pedras") and sc["near"] != null: small_geo = int(sc["near"]); break
	if small_geo < 0: return
	var mesh := d.geo_mesh(d.m["geos"][small_geo])
	var xf := []
	for sc in d.m["scatters"]:
		if not String(sc["name"]).begins_with("penedos") or int(sc["n"]) == 0: continue
		var mats := d.f32(sc["mats"])
		for i in int(sc["n"]):
			var px := mats[i * 16 + 12]; var py := mats[i * 16 + 14]
			for k in rng.randi_range(5, 9):
				var a := rng.randf() * TAU; var r := rng.randf_range(1.8, 5.5)
				var x := px + cos(a) * r; var y := py + sin(a) * r
				xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3.ONE * rng.randf_range(0.3, 0.75)), Vector3(x, height_at(x, y) + 0.05, y)))
	if xf.is_empty(): return
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.mesh = mesh; mm.instance_count = xf.size()
	for j in xf.size():
		mm.set_instance_transform(j, xf[j]); mm.set_instance_color(j, Color.WHITE.darkened(rng.randf() * 0.15))
	var mmi := MultiMeshInstance3D.new(); mmi.multimesh = mm; mmi.material_override = _foliage_material("pedras"); mmi.name = "rock_clusters"
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mmi.visibility_range_end = 140.0
	add_child(mmi); pres_stats["rock_cluster_rocks"] = xf.size()
