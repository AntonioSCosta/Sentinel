extends SceneTree

const IDS = ["cart", "yoke", "ox", "wheel", "sack_grain", "amphora_dressel1", "crate", "rope_coil"]

func mat_info(mi: MeshInstance3D) -> Array:
	var out := []
	var mesh := mi.mesh
	if mesh == null:
		return out
	for s in range(mesh.get_surface_count()):
		var m = mi.get_active_material(s)
		var d := {"surface": s}
		if m is StandardMaterial3D:
			d["material"] = m.resource_name
			d["albedo"] = m.albedo_color.to_html()
			if m.albedo_texture != null:
				d["texture"] = "%dx%d" % [m.albedo_texture.get_width(), m.albedo_texture.get_height()]
			if m.normal_texture != null:
				d["normal"] = "%dx%d" % [m.normal_texture.get_width(), m.normal_texture.get_height()]
		elif m != null:
			d["material"] = str(m)
		out.append(d)
	return out

func _init():
	var report := {}
	for id in IDS:
		var path := "res://models/%s.glb" % id
		var entry := {"exists": FileAccess.file_exists(path)}
		var packed = load(path)
		if packed is PackedScene:
			var node = packed.instantiate()
			var meshes := []
			for mi in node.find_children("*", "MeshInstance3D", true, false):
				var tris := 0
				if mi.mesh != null:
					for s in range(mi.mesh.get_surface_count()):
						var arr = mi.mesh.surface_get_arrays(s)
						var idx = arr[Mesh.ARRAY_INDEX]
						tris += (idx.size() if idx != null else arr[Mesh.ARRAY_VERTEX].size()) / 3
				meshes.append({"name": mi.name, "tris": tris, "skinned": mi.skeleton != null, "materials": mat_info(mi)})
			var skels := []
			for sk in node.find_children("*", "Skeleton3D", true, false):
				skels.append({"name": sk.name, "bones": sk.get_bone_count()})
			var anims := []
			for ap in node.find_children("*", "AnimationPlayer", true, false):
				anims.append_array(ap.get_animation_list())
			var nodes := []
			for c in node.find_children("*", "", true, false):
				if String(c.name).begins_with("log_") or String(c.name).begins_with("cargo_") or String(c.name).begins_with("wheel_"):
					nodes.append(c.name)
			entry["meshes"] = meshes
			entry["skeletons"] = skels
			entry["animations"] = anims
			entry["nodes"] = nodes
			entry["tris_total"] = meshes.reduce(func(a, m): return a + m.tris, 0)
			node.free()
		else:
			entry["error"] = "not a PackedScene: " + str(packed)
		report[id] = entry
	var f := FileAccess.open("res://report.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "  "))
	f.close()
	print("report written")
	quit()
