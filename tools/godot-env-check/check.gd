extends SceneTree

# Godot 4.7 headless import verification for assets/lusitanian-environment/models/*.glb.
#
#   Godot_v4.7.2-stable_linux.x86_64 --headless --path tools/godot-env-check --import
#   Godot_v4.7.2-stable_linux.x86_64 --headless --path tools/godot-env-check --script check.gd
#
# It loads each GLB as Godot imported it, instantiates the scene, walks the LOD nodes and records meshes,
# triangles, materials, alpha/cull configuration, texture sizes and bounds. Writes godot-report.json.

const ASSETS := ["cork_oak", "iberian_oak", "heather", "fern", "granite_boulder", "granite_outcrop"]
const TRANSPARENCY := ["disabled", "alpha", "alpha_scissor", "alpha_hash", "alpha_depth_pre_pass"]
const CULL := ["back", "front", "disabled"]


func _triangles(mesh: Mesh) -> int:
	var tris := 0
	for s in mesh.get_surface_count():
		tris += mesh.surface_get_array_index_len(s) / 3
	return tris


func _material_info(mat: Material) -> Dictionary:
	var info := {"resource": mat.resource_name, "class": mat.get_class()}
	if mat is BaseMaterial3D:
		var bm := mat as BaseMaterial3D
		info["albedo"] = "#" + bm.albedo_color.to_html(false)
		info["roughness"] = bm.roughness
		info["metallic"] = bm.metallic
		info["transparency"] = TRANSPARENCY[bm.transparency]
		info["cull_mode"] = CULL[bm.cull_mode]
		info["normal_map"] = bm.normal_enabled
		info["albedo_texture"] = "" if bm.albedo_texture == null else "%dx%d" % [bm.albedo_texture.get_width(), bm.albedo_texture.get_height()]
		info["normal_texture"] = "" if bm.normal_texture == null else "%dx%d" % [bm.normal_texture.get_width(), bm.normal_texture.get_height()]
	return info


func _walk(node: Node, meshes: Array, materials: Dictionary) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var mats := []
			for s in mi.mesh.get_surface_count():
				var mat := mi.mesh.surface_get_material(s)
				if mat != null:
					mats.append(mat.resource_name)
					materials[mat.resource_name] = _material_info(mat)
			var aabb := mi.mesh.get_aabb()
			meshes.append({
				"name": String(mi.name),
				"triangles": _triangles(mi.mesh),
				"surfaces": mi.mesh.get_surface_count(),
				"materials": mats,
				"cast_shadow": mi.cast_shadow,
				"aabb": {"size": [aabb.size.x, aabb.size.y, aabb.size.z], "position": [aabb.position.x, aabb.position.y, aabb.position.z]},
				"transform_origin": [mi.transform.origin.x, mi.transform.origin.y, mi.transform.origin.z],
			})
	for c in node.get_children():
		_walk(c, meshes, materials)


func _initialize() -> void:
	var report := {
		"engine": Engine.get_version_info(),
		"assets": [],
		"materials": {},
		"totals": {"assets": 0, "triangles": 0, "high": 0, "low": 0, "materials": 0},
	}
	var all_materials := {}
	for id in ASSETS:
		var path := "res://assets/%s.glb" % id
		var packed := ResourceLoader.load(path) as PackedScene
		var entry := {"asset": id, "path": path, "imported": packed != null}
		if packed == null:
			report["assets"].append(entry)
			continue
		var root := packed.instantiate()
		get_root().add_child(root)
		var lods := []
		for c in root.get_children():
			var node_name := String(c.name)
			if node_name.contains("_LOD"):
				var meshes := []
				var materials := {}
				_walk(c, meshes, materials)
				var tris := 0
				for m in meshes:
					tris += m["triangles"]
				lods.append({"node": node_name, "meshes": meshes, "triangles": tris, "materials": materials})
				for key in materials:
					all_materials[key] = materials[key]
		entry["lods"] = lods
		entry["root_children"] = root.get_children().map(func(n): return String(n.name))
		entry["triangles"] = 0
		for l in lods:
			entry["triangles"] += l["triangles"]
		report["assets"].append(entry)
		report["totals"]["assets"] += 1
		report["totals"]["triangles"] += entry["triangles"]
		root.queue_free()
	report["materials"] = all_materials
	report["totals"]["materials"] = all_materials.size()
	var f := FileAccess.open("res://godot-report.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "  "))
	f.close()
	print("godot-report.json written with %d assets, %d materials" % [report["totals"]["assets"], report["totals"]["materials"]])
	quit()
