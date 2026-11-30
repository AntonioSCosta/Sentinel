extends SceneTree
# Feasibility probe: can Godot 4.7.2 import the meshopt-compressed Sentinel GLBs unmodified?
func _init() -> void:
	for f in ["res://assets/map/guerreiros.glb", "res://assets/map/casa_redonda.glb"]:
		var ps = load(f)
		print("\n## ", f, " loaded=", ps != null)
		if ps == null: continue
		var root: Node = ps.instantiate()
		for mi in root.find_children("*", "MeshInstance3D", true, false):
			var m: Mesh = (mi as MeshInstance3D).mesh
			var tris := 0
			for s in m.get_surface_count():
				var arr := m.surface_get_arrays(s)
				tris += (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3 if arr[Mesh.ARRAY_INDEX] != null else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
			print("  ", mi.name, " surfaces=", m.get_surface_count(), " tris=", tris, " skeleton=", (mi as MeshInstance3D).skeleton, " aabb=", m.get_aabb().size)
		for ap in root.find_children("*", "AnimationPlayer", true, false):
			print("  anims: ", (ap as AnimationPlayer).get_animation_list())
		root.free()
	quit()
