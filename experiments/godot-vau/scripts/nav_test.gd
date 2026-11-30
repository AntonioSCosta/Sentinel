extends Node3D
## Navigation experiment (run: godot --headless --path . res://scenes/nav_test.tscn)
## Navigation experiment: does the engine's native navigation reproduce the game's deterministic A*?
## Bakes a navigation mesh from the exported ground mesh, queries 8 start/goal pairs, repeats the whole bake+query,
## and compares with the paths of nav.js. godot --headless --path . --script scripts/nav_test.gd

func _ready() -> void:
	var d := VauData.new()
	var ground := {}
	for me in d.m["meshes"]:
		if me["name"] == "chao": ground = d.m["geos"][int(me["geo"])]
	var mesh := d.geo_mesh(ground)
	var results := []
	for run in 2:
		var t0 := Time.get_ticks_msec()
		var nm := NavigationMesh.new()
		nm.cell_size = 1.0; nm.cell_height = 0.5; nm.agent_radius = 1.0; nm.agent_height = 1.8; nm.agent_max_climb = 0.6; nm.agent_max_slope = 50.0
		var src := NavigationMeshSourceGeometryData3D.new()
		var faces := mesh.get_faces()
		src.add_faces(faces, Transform3D.IDENTITY)
		NavigationServer3D.bake_from_source_geometry_data(nm, src)
		var bake_ms := Time.get_ticks_msec() - t0
		var map := get_world_3d().navigation_map
		NavigationServer3D.map_set_cell_size(map, 1.0); NavigationServer3D.map_set_cell_height(map, 0.5)
		var region := NavigationServer3D.region_create(); NavigationServer3D.region_set_map(region, map); NavigationServer3D.region_set_navigation_mesh(region, nm)
		var guard := 0
		while NavigationServer3D.map_get_iteration_id(map) == 0 and guard < 600:
			await get_tree().physics_frame; guard += 1
		var paths := []
		for pr in d.m["navpairs"]:
			var a := Vector3(pr["a"][0], 0, pr["a"][1]); var b := Vector3(pr["b"][0], 0, pr["b"][1])
			a.y = NavigationServer3D.map_get_closest_point(map, a).y; b.y = NavigationServer3D.map_get_closest_point(map, b).y
			var p := NavigationServer3D.map_get_path(map, a, b, true)
			paths.append(p)
		results.append({"bake_ms": bake_ms, "polys": nm.get_polygon_count(), "paths": paths})
		NavigationServer3D.free_rid(region)
	var identical := true
	for i in results[0]["paths"].size():
		var p0: PackedVector3Array = results[0]["paths"][i]; var p1: PackedVector3Array = results[1]["paths"][i]
		if p0 != p1: identical = false
	print("polygons=", results[0]["polys"], " bake_ms run1=", results[0]["bake_ms"], " run2=", results[1]["bake_ms"], " identical_between_runs=", identical)
	var i := 0
	for pr in d.m["navpairs"]:
		var gp: PackedVector3Array = results[0]["paths"][i]; var gl := 0.0
		for k in range(1, gp.size()): gl += gp[k].distance_to(gp[k - 1])
		var js: Array = pr["js"]; var jl := 0.0
		for k in range(1, js.size()): jl += Vector2(js[k][0], js[k][1]).distance_to(Vector2(js[k - 1][0], js[k - 1][1]))
		print("pair %d: godot pts=%d len=%.1f | nav.js pts=%d len=%.1f | ratio %.3f" % [i, gp.size(), gl, js.size(), jl, gl / maxf(jl, 0.001)])
		i += 1
	get_tree().quit()
