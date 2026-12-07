class_name Vegetation
extends Node3D
## Places the environment pack (cork oak, Iberian oak, heather, bracken, granite) and procedural grass tufts over the
## gorge from Valley masks. Each kind becomes tiled MultiMesh instances with a near (LOD0) and far (LOD1) mesh.
## Trees and understory cross-fade their LODs with an opaque dither (shaders/lod_dither.gdshaderinc) inside a band
## per quality preset, so branches never pop in; granite switches hard with hysteresis (the LODs share a silhouette).
## Granite comes as tors (clusters of partly buried blocks), talus at the foot of the wall and pebbles. Deterministic.

const TILE := 60.0

## LOD cross-fade bands (metres from the camera) per kind and preset; "far" is the last visible distance.
const BANDS := {
	"low": {"tree": Vector2(60.0, 80.0), "under": Vector2(30.0, 40.0), "rock": 60.0, "far": 300.0, "grass": 0.0},
	"medium": {"tree": Vector2(110.0, 140.0), "under": Vector2(50.0, 65.0), "rock": 110.0, "far": 420.0, "grass": 85.0},
	"high": {"tree": Vector2(160.0, 200.0), "under": Vector2(75.0, 95.0), "rock": 160.0, "far": 560.0, "grass": 110.0},
}

var valley: Valley
var terrain: Terrain
var stats := {}
## Granite that blocks walking: Vector3(x, z, radius) for every tor block and boulder (not pebbles).
var blockers: Array[Vector3] = []
var preset := "medium"
## A1: refined grass and the geometry variant used for it (0 = the T0.1 tuft, 1..3 = the candidates).
const A1_GRASS := 1
var refine := false
var grass_variant := A1_GRASS
var b_refine := false
var _tufts: Array[MultiMeshInstance3D] = []
var _grass_mat: ShaderMaterial
var _mats := {}            # cache key -> ShaderMaterial
var _mat_bands := {}       # ShaderMaterial -> band name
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
	_place("cork_oak", "tree", _scatter(lo, hi, 5.2, func(x, z): return valley.forest(x, z) * 0.85, Vector2(0.75, 1.25), 0.06, 0.0), 7.0)
	_place("iberian_oak", "tree", _scatter(lo, hi, 4.2, func(x, z): return valley.forest(x, z) * 0.55 + valley.heath(x, z) * 0.05, Vector2(0.8, 1.35), 0.06, 0.0), 4.0)
	# understory: heather on open slopes and among the rocks, bracken under and around trees
	_place("heather", "under", _scatter(play_lo, play_hi, 1.6, func(x, z): return valley.heath(x, z) * 0.9 + valley.rock(x, z) * 0.18, Vector2(0.7, 1.4), 0.1, 0.0), 1.0, 140.0)
	_place("fern", "under", _scatter(play_lo, play_hi, 1.9, func(x, z): return valley.forest(x, z) * 0.7 + valley.wet_mask(x, z) * 0.12 * (1.0 - valley.water_mask(x, z)), Vector2(0.8, 1.5), 0.1, 0.0), 0.8, 110.0)
	# B1: denser scrub and extra fern in covered zones (instanced, toggled with b_refine)
	_place("heather", "under", _scatter(play_lo, play_hi, 2.5, func(x, z): return valley.forest(x, z) * 0.55 + valley.heath(x, z) * 0.25, Vector2(0.3, 0.75), 0.12, 0.0), 0.6, 0.0, "scrub", true)
	_place("fern", "under", _scatter(play_lo, play_hi, 2.5, func(x, z): return valley.forest(x, z) * 0.65, Vector2(0.4, 0.85), 0.12, 0.0), 0.6, 0.0, "scrub_fern", true)
	# granite: tors on the wall and on the domes, talus at the foot, scattered blocks and pebbles
	var tors := _tors(lo, hi)
	_place("granite_outcrop", "rock", tors[0], 0.0)
	var blocks: Array = tors[1]
	blocks.append_array(_scatter(lo, hi, 3.0, func(x, z): return _talus(x, z), Vector2(0.6, 1.6), 0.5, -0.38))
	blocks.append_array(_scatter(lo, hi, 5.0, func(x, z): return valley.heath(x, z) * 0.05 + valley.forest(x, z) * 0.04 + valley.wet_mask(x, z) * 0.12 * (1.0 - valley.road_mask(x, z)), Vector2(0.5, 1.4), 0.5, -0.35))
	_place("granite_boulder", "rock", blocks, 0.0)
	_place("granite_boulder", "rock", _scatter(play_lo, play_hi, 1.5, func(x, z): return _pebbles(x, z), Vector2(0.07, 0.22), 1.0, -0.2), 0.0, 45.0, "pebbles")
	_build_grass(play_lo, play_hi)
	# last, so the _rng draws of everything above stay as they were; tagged, so they are not walking blockers
	_place("granite_boulder", "rock", _stream_rocks(), 0.0, 0.0, "stream_rocks")
	set_preset(preset)

## Granite boulders in the streambed and banks (E1.2 layout: same noise, positions and relative sizes), sat on the
## bed and partly buried. E1.2 centred its rocks on the water surface; sat on the ~0.9 m deep bed, the 1.6 factor lets the larger ones break it.
func _stream_rocks() -> Array:
	var out := []
	var noise := FastNoiseLite.new()
	noise.seed = 73; noise.frequency = 0.09; noise.fractal_octaves = 3
	var x := -Valley.MARGIN + 3.0
	while x <= Valley.W + Valley.MARGIN - 3.0:
		var z := valley.stream_z(x)
		var reg := clampf(valley.region(x), 0.0, 5.0) / 5.0
		# sparser in meadow/open banks, denser and larger in rocky zones
		if noise.get_noise_2d(x * 0.8, z * 0.8) > 0.12 + 0.18 * reg:
			var cluster := noise.get_noise_2d(x * 0.3, z * 0.3)
			var zoff := (noise.get_noise_2d(x * 1.3 + 100.0, z * 1.3 + 100.0) * 2.0 - 1.0) * 1.8
			var s := (0.45 + noise.get_noise_2d(x * 2.1, z * 2.1) * 0.55) * (0.7 + 0.6 * absf(cluster)) * (0.7 + 0.8 * reg)
			if absf(cluster) > 0.85: s *= 1.6   # occasional large outcrop clusters
			out.append(_transform(x, z + zoff, s * 1.6, 0.35, -0.4))
		x += 1.0
	return out

## Blocks gather at the foot of the granite wall (scree), clear of the road.
func _talus(x: float, z: float) -> float:
	var s := valley.wall_distance(x, z)
	return (1.0 - smoothstep(0.0, 7.0, absf(s - 2.0))) * 0.45 * smoothstep(3.2, 5.0, absf(z - valley.road_z(x)))

## Small granite stones along the road edges, on the wall and in the heath.
func _pebbles(x: float, z: float) -> float:
	var edge := (1.0 - smoothstep(2.6, 5.0, absf(z - valley.road_z(x)))) * smoothstep(1.9, 2.6, absf(z - valley.road_z(x)))
	return edge * 0.5 + valley.rock(x, z) * 0.35 + valley.heath(x, z) * 0.12

## Tors: clusters of 2–6 outcrops and blocks of mixed size, half buried and tilted, on rocky ground and dome tops.
func _tors(lo: Vector2, hi: Vector2) -> Array:
	var outcrops := []; var blocks := []
	var spacing := 7.5
	for j in int((hi.y - lo.y) / spacing):
		for i in int((hi.x - lo.x) / spacing):
			var cx := lo.x + (i + _rng.randf()) * spacing
			var cz := lo.y + (j + _rng.randf()) * spacing
			var steep := 1.0 - smoothstep(0.5, 0.75, terrain.normal_at(cx, cz).y)   # bare faces break up into blocks
			var chance := clampf(valley.rock(cx, cz) * 1.3 + steep * 0.55, 0.0, 0.95) * (1.0 - valley.gully(cx))
			var outside := cx < -10.0 or cx > Valley.W + 10.0 or cz < -10.0 or cz > Valley.H + 10.0
			if _rng.randf() >= chance * (0.6 if outside else 1.0): continue
			var n := _rng.randi_range(2, 6)
			var base_s := _rng.randf_range(1.3, 3.4)
			for k in n:
				var a := _rng.randf() * TAU; var r := _rng.randf_range(0.0, 2.2 + base_s)
				var x := cx + cos(a) * r; var z := cz + sin(a) * r
				if valley.road_mask(x, z) > 0.02 or valley.water_mask(x, z) > 0.02: continue
				var s := base_s * _rng.randf_range(0.45, 1.25)
				var xf := _transform(x, z, s, 0.45, -0.42 if k == 0 else -0.3)
				if k == 0 or _rng.randf() < 0.45: outcrops.append(xf)
				else: blocks.append(xf)
	return [outcrops, blocks]

func _transform(x: float, z: float, s: float, tilt: float, sink: float) -> Transform3D:
	var basis := Basis(Vector3.UP, _rng.randf() * TAU)
	basis = basis * Basis(Vector3(1, 0, 0), _rng.randf_range(-tilt, tilt)) * Basis(Vector3(0, 0, 1), _rng.randf_range(-tilt, tilt))
	# sit the model on the local slope: the lowest of a few samples under its footprint, then sink part of it
	var y := terrain.height_at(x, z)
	for o in [Vector2(0.8, 0), Vector2(-0.8, 0), Vector2(0, 0.8), Vector2(0, -0.8)]:
		y = minf(y, terrain.height_at(x + o.x * s, z + o.y * s))
	return Transform3D(basis.scaled(Vector3.ONE * s), Vector3(x, y + sink * s, z))

## Jittered-grid candidates; `chance(x, z)` in 0..1 decides each one. Returns transforms.
func _scatter(lo: Vector2, hi: Vector2, spacing: float, chance: Callable, scale_range: Vector2, tilt: float, sink: float) -> Array:
	var out := []
	var gx := int((hi.x - lo.x) / spacing); var gz := int((hi.y - lo.y) / spacing)
	for j in gz:
		for i in gx:
			var x := lo.x + (i + _rng.randf()) * spacing
			var z := lo.y + (j + _rng.randf()) * spacing
			var outside := x < -10.0 or x > Valley.W + 10.0 or z < -10.0 or z > Valley.H + 10.0
			if _rng.randf() >= float(chance.call(x, z)) * (0.5 if outside else 1.0): continue
			if valley.water_mask(x, z) > 0.05 or valley.road_mask(x, z) > 0.05: continue
			out.append(_transform(x, z, _rng.randf_range(scale_range.x, scale_range.y), tilt, sink))
	return out

## Builds the tiled LOD0/LOD1 MultiMesh nodes for one model.
func _place(id: String, band: String, xforms: Array, sway: float, cull := 0.0, tag := "", b_extra := false) -> void:
	var meshes := _load_meshes(id, band, sway)
	if meshes.is_empty(): return
	var label := tag if tag != "" else id
	stats[label] = int(stats.get(label, 0)) + xforms.size()
	if band == "rock" and tag == "":
		for xf: Transform3D in xforms:
			blockers.append(Vector3(xf.origin.x, xf.origin.z, xf.basis.get_scale().x * (1.5 if id == "granite_outcrop" else 0.75)))
	var tiles := {}
	for xf: Transform3D in xforms:
		var key := Vector2i(floori(xf.origin.x / TILE), floori(xf.origin.z / TILE))
		if not tiles.has(key): tiles[key] = []
		tiles[key].append(xf)
	for key in tiles:
		var arr: Array = tiles[key]
		for lod in 2:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = meshes[lod]
			mm.instance_count = arr.size()
			for k in arr.size(): mm.set_instance_transform(k, arr[k])
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "%s_%d_%d_%d" % [label, lod, key.x, key.y]
			mmi.multimesh = mm
			var casts := lod == 0 and (band == "tree" or (band == "rock" and tag == ""))
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if casts else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			if b_extra:
				mmi.set_meta("b_extra", true)
				mmi.visible = false
			mmi.set_meta("lod", lod); mmi.set_meta("band", band); mmi.set_meta("cull", cull)
			add_child(mmi)

## LOD0 and LOD1 meshes of a pack model. Leaf/understory cards get the wind card shader and trees' bark the bark
## shader, both with the LOD dither (one material per LOD); granite keeps the pack's own material.
func _load_meshes(id: String, band: String, sway: float) -> Array:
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
			if not (mat is BaseMaterial3D): continue
			if band == "rock":   # match the granite blocks to the ground's granite tone
				if not _mats.has("granite"):
					var g := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					g.albedo_color = Color(0.80, 0.78, 0.74); g.roughness = 0.9
					_mats["granite"] = g
				mesh.surface_set_material(si, _mats["granite"])
				continue
			var src := mat as BaseMaterial3D
			if src.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				mesh.surface_set_material(si, _material("foliage", src, band, lod, sway))
			elif band == "tree":
				mesh.surface_set_material(si, _material("bark", src, band, lod, sway))
		out.append(mesh)
	root.free()
	return out

func _material(kind: String, src: BaseMaterial3D, band: String, lod: int, sway: float) -> ShaderMaterial:
	var key := "%s_%s_%s_%d_%s" % [kind, src.resource_name, band, lod, sway]
	if _mats.has(key): return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/foliage_card.gdshader" if kind == "foliage" else "res://shaders/bark.gdshader")
	m.set_shader_parameter("albedo_tex", src.albedo_texture)
	m.set_shader_parameter("albedo", src.albedo_color)
	if src.normal_enabled and src.normal_texture != null: m.set_shader_parameter("normal_tex", src.normal_texture)
	else: m.set_shader_parameter("use_normal", 0.0)
	if kind == "foliage":
		m.set_shader_parameter("cutoff", src.alpha_scissor_threshold if src.alpha_scissor_threshold > 0.0 else 0.4)
		m.set_shader_parameter("sway_height", maxf(sway, 0.6))
		m.set_shader_parameter("wind", 1.0 if sway >= 4.0 else 1.5)
	else:
		m.set_shader_parameter("roughness", src.roughness)
	m.set_shader_parameter("lod_index", float(lod))
	m.set_shader_parameter("b_refine", 0.0)
	_mats[key] = m; _mat_bands[m] = band
	return m

## Short grass tufts on the valley floor and gentle slopes (procedural mesh from the Vau presentation landscape).
func _build_grass(lo: Vector2, hi: Vector2) -> void:
	var fn := FastNoiseLite.new(); fn.frequency = 0.05; fn.seed = 17
	var tiles := {}
	var step := 0.85
	var count := 0
	for gz in int((hi.y - lo.y) / step):
		for gx in int((hi.x - lo.x) / step):
			var x := lo.x + (gx + _rng.randf()) * step
			var z := lo.y + (gz + _rng.randf()) * step
			if valley.road_mask(x, z) > 0.3 or valley.water_mask(x, z) > 0.1 or valley.rock(x, z) > 0.5: continue
			if terrain.normal_at(x, z).y < 0.7: continue
			var dens := fn.get_noise_2d(x, z) * 0.5 + 0.5
			if _rng.randf() > pow(dens, 1.8) * (1.25 - valley.forest(x, z) * 0.7): continue
			var key := Vector2i(floori(x / 48.0), floori(z / 48.0))
			if not tiles.has(key): tiles[key] = []
			var dry := valley.dry(x, z)
			tiles[key].append([Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.6, 1.5)),
				Vector3(x, terrain.height_at(x, z), z)), Color(0.9, 1.0, 0.75).lerp(Color(1.3, 1.1, 0.7), dry)])
			count += 1
	stats["grass_tufts"] = count
	var mesh := _tuft_mesh(grass_variant)
	var mat := ShaderMaterial.new(); mat.shader = load("res://shaders/grass_tuft.gdshader")
	mat.set_shader_parameter("refine", 1.0 if refine else 0.0)
	_grass_mat = mat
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
		add_child(mmi); _tufts.append(mmi)

## Grass geometry candidates. Variant 0 is the T0.1 tuft exactly (nine broad blades, 9 triangles): the A/B baseline.
## 1: twelve fine blades, shorter and more upright (12 tris). 2: nine blades bent over two segments (27 tris).
## 3: twenty very thin short blades in a wider clump, a mat rather than a plant (20 tris).
func _tuft_mesh(variant := 0) -> ArrayMesh:
	var v := PackedVector3Array(); var c := PackedColorArray(); var n := PackedVector3Array(); var idx := PackedInt32Array()
	if variant == 0:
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
	else:
		var blades := 12 if variant == 1 else (9 if variant == 2 else 20)
		var half: float = [0.0, 0.008, 0.010, 0.006][variant]
		var radius: float = [0.0, 0.022, 0.030, 0.065][variant]
		var h_lo: float = [0.0, 0.15, 0.18, 0.10][variant]
		var h_span: float = [0.0, 0.19, 0.22, 0.19][variant]
		var tip := Color(0.44, 0.45, 0.22)
		var root := Color(0.09, 0.12, 0.05)
		for b in blades:
			var a := TAU * b / blades + b * 0.61
			var h := h_lo + h_span * float((b * 7) % 5) / 4.0
			var lean := 0.06 + 0.05 * (b % 3)
			var dir := Vector3(cos(a), 0, sin(a)); var side := Vector3(-dir.z, 0, dir.x) * half
			var base := v.size()
			if variant == 2:
				# two segments: the blade rises, then bends away from the clump
				var mid := dir * (radius + lean * 0.45) + Vector3(0, h * 0.62, 0)
				var end := dir * (radius + lean * 1.5) + Vector3(0, h * 0.86, 0)
				v.append_array([dir * radius - side, dir * radius + side, mid - side * 0.7, mid + side * 0.7, end])
				for k in 5: n.append(Vector3.UP)
				c.append_array([root, root, root.lerp(tip, 0.55), root.lerp(tip, 0.55), tip])
				idx.append_array([base, base + 2, base + 1, base + 1, base + 2, base + 3, base + 2, base + 4, base + 3])
			else:
				v.append_array([dir * radius - side, dir * radius + side, dir * (radius + lean) + Vector3(0, h, 0)])
				for k in 3: n.append(Vector3.UP)
				c.append_array([root, root, tip])
				idx.append_array([base, base + 2, base + 1])
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v; arrays[Mesh.ARRAY_COLOR] = c; arrays[Mesh.ARRAY_NORMAL] = n; arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays); return m

## Swaps the grass geometry without touching a single instance transform (same count, same placement).
func set_grass_variant(v: int) -> void:
	grass_variant = clampi(v, 0, 3)
	var mesh := _tuft_mesh(grass_variant)
	for mmi in _tufts:
		if mmi.multimesh != null: mmi.multimesh.mesh = mesh

## Triangles a tuft of this variant costs (for the per-instance cost of 19 722 tufts).
func tuft_triangles(v: int) -> int:
	return _tuft_mesh(v).surface_get_array_index_len(0) / 3

## A1 grass: the refined shader and the chosen geometry; switching this off restores the original tuft and look.
func set_refine(on: bool) -> void:
	refine = on
	if _grass_mat != null: _grass_mat.set_shader_parameter("refine", 1.0 if on else 0.0)
	set_grass_variant(A1_GRASS if on else 0)

## B1 vegetation: denser scrub, richer crowns. Implies A1 (refine). Toggles the extra instanced scrub and the
## b_refine shader branch on every foliage/bark material.
func set_b(on: bool) -> void:
	b_refine = on
	if on: set_refine(true)
	for c in get_children():
		var mmi := c as MultiMeshInstance3D
		if mmi != null and mmi.has_meta("b_extra"):
			mmi.visible = on
	for m in _mats:
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter("b_refine", 1.0 if on else 0.0)

## Quality preset: dither bands, visibility ranges and grass distance. `hard` reproduces the T0 hard switch at 70 m
## (for A/B comparisons only).
func set_preset(p: String, hard := false) -> void:
	preset = p
	var cfg: Dictionary = BANDS[p]
	for m: ShaderMaterial in _mat_bands:
		var band: Vector2 = cfg[_mat_bands[m]]
		m.set_shader_parameter("lod_fade", Vector2(70.0, 70.0001) if hard and _mat_bands[m] == "tree" else band)
	for c in get_children():
		var mmi := c as MultiMeshInstance3D
		if mmi == null: continue
		if String(mmi.name).begins_with("tufts_"):
			var g: float = cfg["grass"]
			mmi.visible = g > 0.0; mmi.visibility_range_end = g
			continue
		if not mmi.has_meta("lod"): continue
		var band_name: String = mmi.get_meta("band")
		var cull: float = mmi.get_meta("cull")
		var far: float = cull if cull > 0.0 else float(cfg["far"])
		var lod := int(mmi.get_meta("lod"))
		if band_name == "rock":
			var sw: float = minf(float(cfg["rock"]), far)
			mmi.visibility_range_begin = 0.0 if lod == 0 else sw
			mmi.visibility_range_end = sw if lod == 0 else far
			mmi.visibility_range_begin_margin = 8.0; mmi.visibility_range_end_margin = 8.0
		else:
			var b: Vector2 = Vector2(70.0, 70.0) if hard and band_name == "tree" else cfg[band_name]
			mmi.visibility_range_begin = 0.0 if lod == 0 else b.x - 1.0
			mmi.visibility_range_end = minf(b.y + 1.0, far) if lod == 0 else far
			mmi.visibility_range_begin_margin = 0.0; mmi.visibility_range_end_margin = 0.0
