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

func _init(data: VauData) -> void:
	d = data

func build() -> void:
	var t: Dictionary = d.m["terrain"]
	nx = int(t["nx"]); ny = int(t["ny"]); cell = float(t["cell"]); x0 = float(t["x0"]); y0 = float(t["y0"])
	heights = d.f32(t["height"])
	var vc := StandardMaterial3D.new()
	vc.vertex_color_use_as_albedo = true; vc.roughness = 0.95
	for me in d.m["meshes"]:
		var mesh := d.geo_mesh(d.m["geos"][int(me["geo"])])
		var mi := MeshInstance3D.new(); mi.name = me["name"]; mi.mesh = mesh
		var mat := vc
		if me["transparent"]:
			mat = StandardMaterial3D.new(); mat.vertex_color_use_as_albedo = true; mat.roughness = 0.1
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; mat.albedo_color = Color(1, 1, 1, float(me["opacity"]))
			mat.emission_enabled = true; mat.emission = Color.from_rgba8((int(me["emissive"]) >> 16) & 255, (int(me["emissive"]) >> 8) & 255, int(me["emissive"]) & 255); mat.emission_energy_multiplier = float(me["emissiveIntensity"])
		elif me["name"] in ["estrada", "trilho"]:
			mat = vc.duplicate(); mat.roughness = 1.0
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		if me["name"] == "chao": stats["ground_tris"] = (mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	_build_scatters(vc)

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
					mm.set_instance_transform(j, Transform3D(Basis(Vector3(mats[o], mats[o + 1], mats[o + 2]), Vector3(mats[o + 4], mats[o + 5], mats[o + 6]), Vector3(mats[o + 8], mats[o + 9], mats[o + 10])), Vector3(mats[o + 12], mats[o + 13], mats[o + 14])))
					mm.set_instance_color(j, Color(cols[i * 3], cols[i * 3 + 1], cols[i * 3 + 2]))
				var mmi := MultiMeshInstance3D.new(); mmi.multimesh = mm; mmi.name = "%s_%d_%d_%d" % [sc["name"], lod, key.x, key.y]
				mmi.material_override = base_mat
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (sc["shadow"] and lod == 0) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				# LOD by visibility range: near mesh up to lod_near, far mesh beyond; whole tiles are culled by distance
				var cull := float(sc["cull"]) * cull_scale
				if sc["far"] != null:
					if lod == 0: mmi.visibility_range_end = lod_near; mmi.visibility_range_end_margin = 4.0; mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
					else: mmi.visibility_range_begin = lod_near; mmi.visibility_range_begin_margin = 4.0; mmi.visibility_range_end = minf(cull, 700.0)
				else:
					mmi.visibility_range_end = minf(cull, 700.0)
				# tile AABB (instances are CPU-culled per tile by the engine)
				add_child(mmi); stats["multimesh_nodes"] += 1; stats["instances"] += ids.size() if lod == 0 else 0
		stats["tiles"] += tiles.size()

## Bilinear height, the same formula as terrain.js heightAt (clamped to the grid).
func height_at(x: float, y: float) -> float:
	var fx := clampf((x - x0) / cell, 0.0, nx - 1.001); var fy := clampf((y - y0) / cell, 0.0, ny - 1.001)
	var i := int(floor(fx)); var j := int(floor(fy)); var u := fx - i; var v := fy - j; var k := j * nx + i
	return heights[k] * (1 - u) * (1 - v) + heights[k + 1] * u * (1 - v) + heights[k + nx] * (1 - u) * v + heights[k + nx + 1] * u * v
