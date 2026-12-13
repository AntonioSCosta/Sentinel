extends RefCounted
## Camera only. Four shared, static LOD0 triangle meshes, indexed by the camera pivot's XZ cell.
## MultiMesh objects have no physics. Keep the world, tactical blockers and RNG untouched.

const CELL := 8.0
const CLEARANCE := 0.20
var cells := {}
var _models := {}

func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))

func add(id: String, mesh: Mesh, transforms: Array, reach: float) -> void:
	if not _models.has(id):
		var solid := ArrayMesh.new()
		for s in mesh.get_surface_count():
			var material := mesh.surface_get_material(s) as ShaderMaterial
			if material and material.shader.resource_path.ends_with("foliage_card.gdshader"): continue
			solid.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(s))
		_models[id] = [solid.generate_triangle_mesh(), solid.get_aabb()]
	var bounds: AABB = _models[id][1]
	for xf: Transform3D in transforms:
		var box := xf * bounds
		var search := box.grow(reach)
		var lo := _cell(search.position)
		var hi := _cell(search.end)
		var entry := {"id": id, "box": box, "inv": xf.affine_inverse(), "mesh": _models[id][0]}
		for x in range(lo.x, hi.x + 1):
			for z in range(lo.y, hi.y + 1):
				cells.get_or_add(Vector2i(x, z), []).append(entry)

func limit(pivot: Vector3, eye: Vector3) -> float:
	var length := pivot.distance_to(eye)
	var nearest := length
	for entry: Dictionary in cells.get(_cell(pivot), []):
		if entry.box.intersects_segment(pivot, eye) == null: continue
		var a: Vector3 = entry.inv * pivot
		var b: Vector3 = entry.inv * eye
		var hit: Dictionary = entry.mesh.intersect_segment(a, b)
		if hit.is_empty(): continue
		# Normalised distance survives non-uniform scale on the granite face.
		var d := length * a.distance_to(hit.position) / a.distance_to(b)
		nearest = minf(nearest, maxf(0.01, d - CLEARANCE))
	return nearest
