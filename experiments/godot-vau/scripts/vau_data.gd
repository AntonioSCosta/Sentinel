class_name VauData
extends RefCounted
## Reads the export made from the Three.js game (tools/export-vau.mjs): manifest + binary arrays + replay.

var m: Dictionary
var bin: PackedByteArray
var replay: Dictionary

func _init(dir := "res://data/") -> void:
	m = JSON.parse_string(FileAccess.get_file_as_string(dir + "vau.json"))
	bin = FileAccess.get_file_as_bytes(dir + "vau.bin")
	replay = JSON.parse_string(FileAccess.get_file_as_string(dir + "replay.json"))

func f32(e: Dictionary) -> PackedFloat32Array:
	return bin.slice(int(e["off"]), int(e["off"]) + int(e["n"]) * 4).to_float32_array()

func u32(e: Dictionary) -> PackedInt32Array:
	return bin.slice(int(e["off"]), int(e["off"]) + int(e["n"]) * 4).to_int32_array()

func u16(e: Dictionary) -> PackedInt32Array:
	var out := PackedInt32Array(); out.resize(int(e["n"]))
	var o := int(e["off"])
	for i in int(e["n"]):
		out[i] = bin.decode_u16(o + i * 2)
	return out

func u8(e: Dictionary) -> PackedByteArray:
	return bin.slice(int(e["off"]), int(e["off"]) + int(e["n"]))

## Builds an ArrayMesh from an exported geometry entry. Three.js uses counter-clockwise front faces, Godot clockwise:
## triangle winding is reversed (normals are kept).
func geo_mesh(g: Dictionary, with_tangents := false) -> ArrayMesh:
	var v := f32(g["pos"]); var nrm := f32(g["nor"])
	var n := int(g["verts"])
	var verts := PackedVector3Array(); verts.resize(n)
	var norms := PackedVector3Array(); norms.resize(n)
	for i in n:
		verts[i] = Vector3(v[i * 3], v[i * 3 + 1], v[i * 3 + 2]); norms[i] = Vector3(nrm[i * 3], nrm[i * 3 + 1], nrm[i * 3 + 2])
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts; arrays[Mesh.ARRAY_NORMAL] = norms
	if g["col"] != null:
		var c := f32(g["col"]); var cols := PackedColorArray(); cols.resize(n)
		for i in n: cols[i] = Color(c[i * 3], c[i * 3 + 1], c[i * 3 + 2])
		arrays[Mesh.ARRAY_COLOR] = cols
	var idx: PackedInt32Array
	if g["idx"] != null:
		idx = u32(g["idx"])
	else:
		idx = PackedInt32Array(); idx.resize(n)
		for i in n: idx[i] = i
	for t in range(0, idx.size(), 3):
		var tmp := idx[t + 1]; idx[t + 1] = idx[t + 2]; idx[t + 2] = tmp
	if with_tangents:   # planar XZ mapping: tangent along +X projected on the surface, bitangent along +Z
		var tg := PackedFloat32Array(); tg.resize(n * 4)
		for i in n:
			var nn := norms[i]; var t := (Vector3.RIGHT - nn * nn.dot(Vector3.RIGHT)).normalized()
			tg[i * 4] = t.x; tg[i * 4 + 1] = t.y; tg[i * 4 + 2] = t.z; tg[i * 4 + 3] = -1.0
		arrays[Mesh.ARRAY_TANGENT] = tg
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
