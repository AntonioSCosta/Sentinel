class_name Troops
extends RefCounted
## Equipped soldiers from the tactical game (assets/troops, exported by tools/export-troops.mjs from
## src/tactical/proto/troops.js): one skinned mesh per outfit variant on the shared 65-bone skeleton, plus the UAL
## clips retargeted by bone name. Skinned mesh and skeleton building follow experiments/godot-vau/scripts/
## troops_layer.gd and vau_data.gd (godot-vau-live @ da87861); retargeting follows its retarget.gd.

const LOOPS := ["Idle", "Walk", "Jog_Fwd", "Sprint", "Crouch_Idle", "Crouch_Fwd", "Sword_Idle", "Idle_Shield"]

var m: Dictionary
var bin: PackedByteArray
var skin := Skin.new()
var meshes := {}            # "outfit/i" -> ArrayMesh
var lib: AnimationLibrary
var material: StandardMaterial3D

func _init() -> void:
	m = JSON.parse_string(FileAccess.get_file_as_string("res://assets/troops/troops.json"))
	bin = FileAccess.get_file_as_bytes("res://assets/troops/troops.bin")
	var skel: Array = m["skeleton"]
	for i in skel.size():
		var w: Array = skel[i]["world"]
		var t := Transform3D(Basis(Vector3(w[0], w[1], w[2]), Vector3(w[4], w[5], w[6]), Vector3(w[8], w[9], w[10])), Vector3(w[12], w[13], w[14]))
		skin.add_bind(i, t.affine_inverse())
	for outfit in m["variants"]:
		var arr: Array = m["variants"][outfit]
		for i in arr.size(): meshes["%s/%d" % [outfit, i]] = _skinned_mesh(arr[i])
	material = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.85
	var template := make_man("legionario", 0)
	lib = _retarget([load("res://assets/chars/anim_ual1.glb"), load("res://assets/chars/anim_ual2.glb")], template.get_node("Skel"), template)
	template.free()
	for clip in lib.get_animation_list():
		if String(clip) in LOOPS: lib.get_animation(clip).loop_mode = Animation.LOOP_LINEAR

func variants(outfit: String) -> int:
	return (m["variants"][outfit] as Array).size()

## A soldier: Node3D > Skel (Skeleton3D) > Body (skinned mesh), plus an AnimationPlayer named Anim.
func make_man(outfit: String, tunic: int) -> Node3D:
	var root := Node3D.new()
	var sk := Skeleton3D.new(); sk.name = "Skel"; root.add_child(sk)
	var skel: Array = m["skeleton"]
	for b in skel: sk.add_bone(b["name"])
	for i in skel.size():
		var b: Dictionary = skel[i]
		sk.set_bone_parent(i, int(b["parent"]))
		var q: Array = b["q"]; var t: Array = b["t"]; var s: Array = b["s"]
		sk.set_bone_rest(i, Transform3D(Basis(Quaternion(q[0], q[1], q[2], q[3])).scaled(Vector3(s[0], s[1], s[2])), Vector3(t[0], t[1], t[2])))
	sk.reset_bone_poses()
	var mi := MeshInstance3D.new(); mi.name = "Body"
	mi.mesh = meshes["%s/%d" % [outfit, tunic % variants(outfit)]]; mi.skin = skin
	mi.material_override = material
	sk.add_child(mi)
	mi.skeleton = NodePath("..")
	if lib != null:
		var ap := AnimationPlayer.new(); ap.name = "Anim"; root.add_child(ap)
		ap.add_animation_library("", lib)
	return root

func _f32(e: Dictionary) -> PackedFloat32Array:
	return bin.slice(int(e["off"]), int(e["off"]) + int(e["n"]) * 4).to_float32_array()

func _skinned_mesh(e: Dictionary) -> ArrayMesh:
	var n := int(e["verts"])
	var p := _f32(e["pos"]); var nr := _f32(e["nor"]); var c := _f32(e["col"])
	var verts := PackedVector3Array(); verts.resize(n)
	var norms := PackedVector3Array(); norms.resize(n)
	var cols := PackedColorArray(); cols.resize(n)
	for i in n:
		verts[i] = Vector3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2]); norms[i] = Vector3(nr[i * 3], nr[i * 3 + 1], nr[i * 3 + 2])
		cols[i] = Color(c[i * 3], c[i * 3 + 1], c[i * 3 + 2])
	var o := int(e["idx"]["off"])
	var idx := bin.slice(o, o + int(e["idx"]["n"]) * 4).to_int32_array()
	for t in range(0, idx.size(), 3):   # Three.js winds counter-clockwise, Godot clockwise
		var tmp := idx[t + 1]; idx[t + 1] = idx[t + 2]; idx[t + 2] = tmp
	var bo := int(e["bones"]["off"]); var bn := int(e["bones"]["n"])
	var bones := PackedInt32Array(); bones.resize(bn)
	for i in bn: bones[i] = bin.decode_u16(bo + i * 2)
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts; arrays[Mesh.ARRAY_NORMAL] = norms; arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx; arrays[Mesh.ARRAY_BONES] = bones; arrays[Mesh.ARRAY_WEIGHTS] = _f32(e["weights"])
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	out.custom_aabb = AABB(Vector3(-1.5, -0.2, -1.5), Vector3(3, 2.6, 3))
	return out

## Name-based retargeting: the clip files import as Node3D transform tracks; each track is re-keyed onto
## "<skeleton>:<bone>". Root motion is dropped (the agent moves itself). "_Loop" suffixes are removed from names.
static func _retarget(anim_scenes: Array, skeleton: Skeleton3D, root: Node) -> AnimationLibrary:
	var out := AnimationLibrary.new()
	var skel_path: NodePath = root.get_path_to(skeleton)
	for scene in anim_scenes:
		var inst: Node = scene.instantiate()
		var ap: AnimationPlayer = inst.find_children("*", "AnimationPlayer", true, false)[0]
		for an in ap.get_animation_list():
			var src: Animation = ap.get_animation(an)
			var dst := Animation.new()
			dst.length = src.length
			for t in src.get_track_count():
				var ty := src.track_get_type(t)
				if ty != Animation.TYPE_POSITION_3D and ty != Animation.TYPE_ROTATION_3D and ty != Animation.TYPE_SCALE_3D: continue
				var path := src.track_get_path(t)
				var bone := String(path.get_name(path.get_name_count() - 1))
				if bone == "root" or skeleton.find_bone(bone) < 0: continue
				var k := dst.add_track(ty)
				dst.track_set_path(k, NodePath("%s:%s" % [skel_path, bone]))
				dst.track_set_interpolation_type(k, src.track_get_interpolation_type(t))
				for key in src.track_get_key_count(t):
					dst.track_insert_key(k, src.track_get_key_time(t, key), src.track_get_key_value(t, key))
			out.add_animation(String(an).trim_suffix("_Loop"), dst)
		inst.free()
	return out
