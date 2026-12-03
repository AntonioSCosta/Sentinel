extends SceneTree

const Catalog := preload("res://character_integration/catalog.gd")
const Presenter := preload("res://character_integration/presenter.gd")
const Demo := preload("res://character_integration/character_demo.tscn")

var failed := false


func _initialize() -> void:
	_run.call_deferred()


func check(condition: bool, label: String) -> void:
	if not condition:
		failed = true
		printerr("FAIL | ", label)


func _check_morphs() -> void:
	var mesh := ArrayMesh.new()
	mesh.add_blend_shape(&"Grip_Left")
	mesh.add_blend_shape(&"Grip_Right")
	var vertices := []
	vertices.resize(Mesh.ARRAY_MAX)
	vertices[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP])
	var shape := vertices.duplicate()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, vertices, [shape, shape])
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	var instances: Array[Node] = [instance]
	var map := {"left": "Grip_Left", "right": "Grip_Right"}
	Presenter.apply_hand_shapes(instances, map, {"right": true})
	check(instance.get_blend_shape_value(0) == 0.0 and instance.get_blend_shape_value(1) == 1.0, "independent right grip")
	Presenter.apply_hand_shapes(instances, map, {"left": true})
	check(instance.get_blend_shape_value(0) == 1.0 and instance.get_blend_shape_value(1) == 0.0, "independent left grip")
	Presenter.apply_hand_shapes(instances, map, {})
	check(instance.get_blend_shape_value(0) == 0.0 and instance.get_blend_shape_value(1) == 0.0, "empty hands release grip")
	instance.free()


func _check_resources(catalog: Catalog) -> void:
	var item := catalog.piece("ROM-EQ-001")
	var missing := item == null
	if "--require-local" in OS.get_cmdline_user_args():
		check(not missing, "local library staged")
	if missing:
		return
	check(item == catalog.piece("ROM-EQ-001"), "packed scene cache")
	check(catalog.piece("LUS-EQ-004", "projectile") != null, "separate sling projectile")
	var first := item.instantiate()
	var second := item.instantiate()
	var near: MeshInstance3D = first.find_children("*", "MeshInstance3D")[0]
	var far: MeshInstance3D = second.find_children("*", "MeshInstance3D")[0]
	check(near.mesh == far.mesh and near.get_active_material(0) == far.get_active_material(0), "shared mesh and material")
	first.free()
	second.free()


func _run() -> void:
	var catalog := Catalog.new()
	check(catalog.equipment.size() == 7 and catalog.profiles.size() == 5, "M3.5 catalog")
	check(catalog.profile_for("rom", "legionary", "legionario").get("id") == "roman_heavy_infantry", "legionary mapping")
	check(catalog.profile_for("lus", "warrior", "espadeiro").get("id") == "lusitanian_swordsman", "swordsman mapping")
	check(catalog.profile_for("lus", "viriato", "chefe").is_empty(), "Viriato outside this integration")
	check((Presenter.asset_basis({"tip_axis": "+Y"}, "+Z") * Vector3.UP).is_equal_approx(Vector3.BACK), "tip +Y to +Z")
	check(Presenter.asset_basis({"top_axis": "+Y"}, "+Z") == Basis.IDENTITY, "shield remains in asset basis")
	_check_morphs()
	_check_resources(catalog)
	var demo := Demo.instantiate()
	root.add_child(demo)
	check(demo.actors.size() == 2, "two characters")
	if "--require-local" in OS.get_cmdline_user_args():
		for actor: Presenter in demo.actors:
			check(not actor.used_fallback and actor.mounted.size() == 2, actor.name + " with two modular pieces")
			check(actor.player.is_playing(), actor.name + " idle playback")
	var position_before: Vector3 = demo.actors[0].position
	demo.set_moving(true)
	demo._process(0.5)
	check(demo.actors[0].position.distance_to(position_before) > 0.25, "movement on terrain")
	for actor: Presenter in demo.actors:
		check(is_equal_approx(demo.terrain.height_at(actor.position.x, actor.position.z), actor.position.y), "terrain contact")
	demo.legacy = true
	demo._spawn()
	for actor: Presenter in demo.actors:
		check(actor.used_fallback and actor.player.has_animation(&"Walk"), actor.name + " legacy fallback")
	print("M4 characters | ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)
