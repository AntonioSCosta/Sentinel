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
var lib_shield: AnimationLibrary   # same clips with the shield arm held in Idle_Shield (the kit's calibration pose)
var material: StandardMaterial3D
var side_material := {}            # "lus"/"rom" -> body material with the see-through silhouette pass
var xray := {}
var kit := {}                      # piece name -> Array of [Mesh, Transform3D] (the GLB's meshes in piece space)
var shield_xform := {}             # "caetra"/"scutum" -> transform under the hand_l attachment

## Military kit (Freebuff, art/tribola-military-kit @ 6adc7db, copied to assets/kit): what each outfit carries.
## pole: carried on the march, left on the ground when the man closes to sword's length (there is no spear or pilum
## attack clip; only swords use the sword clips). javelin: the velite's throwing weapon (the pilum model stands in).
const KIT_LOADOUT := {
	"lanceiro": {"pole": "spear", "sword": "falcata", "shield": "caetra"},
	"espadeiro": {"sword": "falcata", "shield": "caetra"},
	"guerreiro": {"pole": "spear", "sword": "falcata", "shield": "caetra"},
	"fundeiro": {"sword": "falcata"},
	"chefe": {"sword": "falcata", "shield": "caetra"},
	"legionario": {"pole": "pilum", "sword": "gladius", "shield": "scutum", "helmet": "montefortino"},
	"velite": {"javelin": "pilum", "sword": "gladius"},
	"centuriao": {"sword": "gladius", "shield": "scutum", "helmet": "montefortino"},
}
const SHIELD_OFFSET := {"caetra": Vector3(-0.08, -0.16, 0.08), "scutum": Vector3(-0.30, -0.16, 0.13)}
## Helmet on Head. The kit's (0, 0.02, 0) is calibrated on the demo's SuperHero_Male head; the tactical figures'
## head has its scalp 0.21 m above the Head bone and is 0.23 m deep (measured on troops.bin). Checked on close-ups
## (t2.0/head*): the bowl is 5 % wider than the kit, 15 % lower (a shallow dome instead of a pot), lifted so the brim
## sits on the brow and tipped 6 degrees back so the rear of the brim drops over the nape, as a montefortino is worn.
## Basis = rotation_x(-0.1) * scale(1.05, 0.85, 1.05).
const HELMET_XFORM := Transform3D(Vector3(1.05, 0, 0), Vector3(0, 0.8458, -0.0849), Vector3(0, 0.1048, 1.0448), Vector3(0, 0.064, -0.006))
const SWORD_TURN := 28.0   # degrees about the grip's Y, as the kit demo holds falcata and gladius
const LOD_SWITCH := 26.0   # metres: shields and helmet go to LOD1 beyond this (with a 3 m hysteresis margin)
const WEAPON_FAR := 95.0   # metres: weapons are a pixel or two beyond this and are not drawn

## Authored v2 kit (assets/kit_v2, art/tribola-soldiers-v2): every piece is baked into the space of the
## bone it hangs from, so it mounts with an identity transform. No SHIELD_OFFSET, no HELMET_XFORM.
var v2 := false
## Which extra pieces each outfit wears in v2 (the v1 kit has these sewn into the body mesh instead).
const V2_BODY := {
	"lanceiro": {"Head": ["cap"], "spine_01": ["belt"], "calf_l": ["puttee_l"], "calf_r": ["puttee_r"]},
	"espadeiro": {"Head": ["cap"], "spine_01": ["belt"], "calf_l": ["puttee_l"], "calf_r": ["puttee_r"]},
	"guerreiro": {"Head": ["cap"], "spine_01": ["belt"], "calf_l": ["puttee_l"], "calf_r": ["puttee_r"]},
	"chefe": {"Head": ["cap"], "spine_01": ["belt"], "calf_l": ["puttee_l"], "calf_r": ["puttee_r"]},
	"legionario": {"spine_01": ["cingulum"], "calf_l": ["ocrea"]},
	"centuriao": {"spine_01": ["cingulum"], "calf_l": ["ocrea"]},
}

## The v2 atlas is stored once, beside the pieces (assets/kit_v2/textures): the material is built here
## from it, because Godot 4.7 does not bind the textures of a glTF material that points at a .jpg.
const V2_TEX := "res://assets/kit_v2/textures/"
var v2_material: StandardMaterial3D

static func _tex(file: String) -> ImageTexture:
	var img := Image.load_from_file(V2_TEX + file)
	return ImageTexture.create_from_image(img) if img != null else null

func _init(v2_kit := false) -> void:
	v2 = v2_kit
	if v2:
		v2_material = StandardMaterial3D.new()
		# the images are read directly: Godot 4.7's texture importer rejects these JPEGs
		v2_material.albedo_texture = _tex("soldado_atlas_color.png")
		v2_material.normal_enabled = true
		v2_material.normal_texture = _tex("soldado_atlas_normal.png")
		v2_material.orm_texture = _tex("soldado_atlas_orm.png")
		v2_material.roughness = 1.0
		v2_material.metallic = 1.0
		v2_material.metallic_specular = 0.35
		v2_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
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
	for side in ["lus", "rom"]:
		var x := ShaderMaterial.new(); x.shader = load("res://shaders/xray.gdshader")
		x.set_shader_parameter("tint", Color(1.0, 0.86, 0.5, 0.55) if side == "lus" else Color(0.95, 0.35, 0.28, 0.45))
		xray[side] = x
		var mat := material.duplicate() as StandardMaterial3D
		mat.next_pass = x
		side_material[side] = mat
	var template := make_man("legionario", 0)
	lib = _retarget([load("res://assets/chars/anim_ual1.glb"), load("res://assets/chars/anim_ual2.glb")], template.get_node("Skel"), template)
	template.free()
	for clip in lib.get_animation_list():
		if String(clip) in LOOPS: lib.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	lib_shield = _shield_library(lib)
	_load_kit()

## Silhouettes through cover on or off (off for the films and screenshots of the action itself).
func set_xray(on: bool) -> void:
	for side in side_material: (side_material[side] as StandardMaterial3D).next_pass = xray[side] if on else null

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
		var shielded: bool = (KIT_LOADOUT.get(outfit, {}) as Dictionary).has("shield") or outfit == "velite"   # the velite's parma is in its mesh
		ap.add_animation_library("", lib_shield if shielded and lib_shield != null else lib)
	if not kit.is_empty(): _dress(root, sk, outfit)
	return root

## Attaches the outfit's kit pieces to the bones (kit INTEGRATION.md: weapons on hand_r at the grip, shields on hand_l
## with the Idle_Shield calibration, helmet on Head at +0.02 m). The weapon nodes are kept in root meta "kit".
func _dress(root: Node3D, sk: Skeleton3D, outfit: String) -> void:
	var lo: Dictionary = KIT_LOADOUT.get(outfit, {})
	var nodes := {}
	var hand_r: BoneAttachment3D = null
	for slot in ["pole", "sword", "javelin"]:
		if not lo.has(slot): continue
		if not kit.has(lo[slot]): continue   # a piece this kit does not carry
		if hand_r == null:
			hand_r = BoneAttachment3D.new(); hand_r.bone_name = "hand_r"; sk.add_child(hand_r)
		var turn := Basis(Vector3.UP, deg_to_rad(SWORD_TURN)) if slot == "sword" else Basis()
		nodes[slot] = _piece(hand_r, lo[slot], Transform3D(turn, Vector3.ZERO), 0.0, WEAPON_FAR)
	if lo.has("shield") and kit.has(lo["shield"]):
		var att := BoneAttachment3D.new(); att.bone_name = "hand_l"; sk.add_child(att)
		nodes["shield"] = _piece_lod(att, lo["shield"], Transform3D.IDENTITY if v2 else shield_xform[lo["shield"]])
	if lo.has("helmet") and kit.has(lo["helmet"]):
		var att := BoneAttachment3D.new(); att.bone_name = "Head"; sk.add_child(att)
		nodes["helmet"] = _piece_lod(att, lo["helmet"], Transform3D.IDENTITY if v2 else HELMET_XFORM)
		if outfit == "centuriao":
			# the centurion's transverse crest (the 'penacho' of src/tactical/proto/troops.js, same colour): an arc
			# that follows the bowl from ear to ear instead of a straight box, whose ends floated over the dome
			var crest := MeshInstance3D.new()
			crest.mesh = _crest_mesh()
			var cm := StandardMaterial3D.new(); cm.albedo_color = Color("#c9c2b0"); cm.roughness = 0.95
			cm.cull_mode = BaseMaterial3D.CULL_DISABLED
			crest.material_override = cm
			crest.transform = HELMET_XFORM
			att.add_child(crest)
	if v2:
		# the belt, the puttees, the greave and the head cap, each on its own bone
		for bone: String in (V2_BODY.get(outfit, {}) as Dictionary):
			var batt := BoneAttachment3D.new(); batt.bone_name = bone; sk.add_child(batt)
			for part: String in V2_BODY[outfit][bone]:
				nodes[part] = _piece(batt, part, Transform3D.IDENTITY, 0.0, WEAPON_FAR)
	root.set_meta("kit", nodes)

## The crest in kit-helmet space: a 3.6 cm thick band from ear to ear whose inner edge lies on the bowl (half-ellipse
## 0.126 m wide, 0.143 m high, from y = 0.046) and whose outer edge stands 7 cm off it.
static func _crest_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 14
	var half := 0.018
	var pts := []
	for i in n + 1:
		var t := lerpf(0.22, PI - 0.22, float(i) / n)
		var inner := Vector2(0.12 * cos(t), 0.046 + 0.135 * sin(t))
		var outer := Vector2(0.19 * cos(t), 0.046 + 0.215 * sin(t))
		pts.append([inner, outer])
	for i in n:
		var a: Vector2 = pts[i][0]; var b: Vector2 = pts[i][1]; var c: Vector2 = pts[i + 1][1]; var d: Vector2 = pts[i + 1][0]
		for z in [-half, half]:
			var nz := Vector3(0, 0, signf(z))
			for v in [a, b, c, a, c, d]:
				st.set_normal(nz); st.add_vertex(Vector3(v.x, v.y, z))
		# the top edge
		var up := Vector3(b.x + c.x, b.y + c.y - 0.092, 0).normalized()
		for v in [Vector3(b.x, b.y, -half), Vector3(b.x, b.y, half), Vector3(c.x, c.y, half), Vector3(b.x, b.y, -half), Vector3(c.x, c.y, half), Vector3(c.x, c.y, -half)]:
			st.set_normal(up); st.add_vertex(v)
	return st.commit()

## A loose kit piece (a dropped spear, a javelin in flight), LOD0 only.
func piece_node(piece: String) -> Node3D:
	var holder := Node3D.new()
	var n := _piece(holder, piece, Transform3D.IDENTITY, 0.0, WEAPON_FAR)
	holder.remove_child(n)
	holder.free()
	return n

func _piece(parent: Node3D, piece: String, xf: Transform3D, near: float, far: float) -> Node3D:
	var n := Node3D.new(); n.name = piece; n.transform = xf
	parent.add_child(n)
	for e: Array in kit[piece]:
		var mi := MeshInstance3D.new(); mi.mesh = e[0]; mi.transform = e[1]
		if piece in ["falcata", "gladius", "spear", "pilum"]: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_begin = near; mi.visibility_range_end = far
		if near > 0.0: mi.visibility_range_begin_margin = 3.0
		if far > 0.0: mi.visibility_range_end_margin = 3.0
		n.add_child(mi)
	return n

## LOD0 near, LOD1 beyond LOD_SWITCH; the 3 m margins give hysteresis (no flicker at the threshold).
func _piece_lod(parent: Node3D, piece: String, xf: Transform3D) -> Node3D:
	var n := _piece(parent, piece, xf, 0.0, LOD_SWITCH)
	if kit.has(piece + "_lod1"):
		var far := _piece(parent, piece + "_lod1", xf, LOD_SWITCH, 0.0)
		far.reparent(n, false); far.transform = Transform3D.IDENTITY
	return n

func _load_kit() -> void:
	# (before the pieces load, so the calibration man is bare)
	# shield calibration: hand_l global basis in Idle_Shield at frame 1 (kit INTEGRATION.md §2)
	var man := make_man("legionario", 0)
	var sk := man.get_node("Skel") as Skeleton3D
	var anim := lib.get_animation("Idle_Shield")
	for t in anim.get_track_count():
		var path := anim.track_get_path(t)
		var bi := sk.find_bone(String(path.get_concatenated_subnames()))
		if bi < 0: continue
		match anim.track_get_type(t):
			Animation.TYPE_ROTATION_3D: sk.set_bone_pose_rotation(bi, anim.rotation_track_interpolate(t, 1.0 / 30.0))
			Animation.TYPE_POSITION_3D: sk.set_bone_pose_position(bi, anim.position_track_interpolate(t, 1.0 / 30.0))
	sk.force_update_all_bone_transforms()
	var hg := sk.get_bone_global_pose(sk.find_bone("hand_l"))
	for s in SHIELD_OFFSET:
		shield_xform[s] = Transform3D(hg.basis.inverse(), hg.basis.inverse() * SHIELD_OFFSET[s])
	man.free()
	var dir := "res://assets/kit_v2" if v2 else "res://assets/kit/models"
	var list: Array = ["falcata", "caetra", "gladius", "scutum", "montefortino", "belt", "cingulum",
		"cap", "puttee_l", "puttee_r", "ocrea"] if v2 else ["falcata", "gladius", "spear", "pilum",
		"caetra", "caetra_lod1", "scutum", "scutum_lod1", "montefortino", "montefortino_lod1"]
	for piece in list:
		var path := "%s/%s.glb" % [dir, piece]
		if not ResourceLoader.exists(path): continue
		var inst := (load(path) as PackedScene).instantiate() as Node3D
		# one mesh per piece, one surface per material: the GLBs keep every stud, rivet and wrap as its own node
		# (up to 14 per piece), which would cost a draw call each on 46 soldiers
		var groups := {}   # material -> [verts, normals, uvs, indices]
		var two_sided := {}   # kit material -> its double-sided copy (helmet)
		for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
			var xf := Transform3D.IDENTITY
			var n: Node = mi
			while n != inst:
				xf = (n as Node3D).transform * xf
				n = n.get_parent()
			if piece.begins_with("montefortino") and not v2:
				# the kit's "knob" sits 0.19 m in front of the head centre at eye height (an axis slip in the export:
				# it lands on the face, see t2.0/head0); the finial already crowns the bowl, so the knob is left out.
				# The finial floats 5 mm over the apex: seat it.
				if String(mi.name).begins_with("knob"): continue
				if String(mi.name).begins_with("finial"): xf = Transform3D(Basis(), Vector3(0, -0.012, 0)) * xf
				# the flat brim reads as a hat brim at 2 cm past the bowl: narrowed to a lip
				if String(mi.name).begins_with("brim"): xf = Transform3D(Basis().scaled(Vector3(0.9, 1.0, 0.9)), Vector3.ZERO) * xf
			for si in mi.mesh.get_surface_count():
				var mat: Material = mi.get_active_material(si)
				if piece.begins_with("montefortino") and mat is BaseMaterial3D and not v2:
					# the bowl is one-sided and its winding comes out inverted for this rig: draw both faces, so the
					# outside of the bowl is never culled away (the face showed through it)
					if not two_sided.has(mat):
						var d := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
						d.cull_mode = BaseMaterial3D.CULL_DISABLED
						two_sided[mat] = d
					mat = two_sided[mat]
				if not groups.has(mat): groups[mat] = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedInt32Array()]
				var g: Array = groups[mat]
				var arr := mi.mesh.surface_get_arrays(si)
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
				var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
				# The kit GLBs carry no normals (glTF then means flat shading): one vertex per corner with the face
				# normal. Godot winds front faces clockwise, so the outward normal is (c - a) x (b - a).
				# Packed arrays are values: work on locals and store them back.
				var gv: PackedVector3Array = g[0]; var gn: PackedVector3Array = g[1]; var gu: PackedVector2Array = g[2]; var gi: PackedInt32Array = g[3]
				var own = arr[Mesh.ARRAY_NORMAL] if v2 else null
				if own != null:
					# the authored v2 meshes carry smooth normals: keep them instead of the v1 flat pass
					var on: PackedVector3Array = own
					for src in ix:
						gi.append(gv.size()); gv.append(xf * v[src])
						gn.append((xf.basis * on[src]).normalized())
						gu.append(uv[src] if src < uv.size() else Vector2.ZERO)
					groups[mat] = [gv, gn, gu, gi]
					continue
				for t in range(0, ix.size(), 3):
					var a := xf * v[ix[t]]; var b := xf * v[ix[t + 1]]; var c := xf * v[ix[t + 2]]
					var fn := (c - a).cross(b - a).normalized()
					for k in 3:
						gi.append(gv.size())
						gv.append([a, b, c][k]); gn.append(fn)
						var src := ix[t + k]
						gu.append(uv[src] if src < uv.size() else Vector2.ZERO)
				groups[mat] = [gv, gn, gu, gi]
		var merged := ArrayMesh.new()
		for mat in groups:
			var g: Array = groups[mat]
			var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = g[0]; arrays[Mesh.ARRAY_NORMAL] = g[1]; arrays[Mesh.ARRAY_TEX_UV] = g[2]; arrays[Mesh.ARRAY_INDEX] = g[3]
			var st := SurfaceTool.new()
			st.create_from_arrays(arrays)
			st.generate_tangents()   # the kit materials carry normal maps
			st.commit(merged)
			merged.surface_set_material(merged.get_surface_count() - 1, v2_material if v2 else mat)
		kit[piece] = [[merged, Transform3D.IDENTITY]]
		inst.free()

## The same clips with the shield arm (clavicle to fingers, left) held still in Idle_Shield, like the kit demo's
## left-arm layer: the shield stays in front while the body walks, runs or strikes. Death, hits and the shield's own
## moves (block, bash, throw) keep the whole arm.
static func _shield_library(src: AnimationLibrary) -> AnimationLibrary:
	var arm := RegEx.create_from_string("^(clavicle|upperarm|lowerarm|hand|index|middle|ring|pinky|thumb)(_\\w+)?_l$")
	var hold: Animation = src.get_animation("Idle_Shield")
	var held := {}   # bone -> [type, value] at frame 1
	for t in hold.get_track_count():
		var bone := String(hold.track_get_path(t).get_concatenated_subnames())
		if not arm.search(bone): continue
		var ty := hold.track_get_type(t)
		var v: Variant = hold.rotation_track_interpolate(t, 1.0 / 30.0) if ty == Animation.TYPE_ROTATION_3D else (hold.position_track_interpolate(t, 1.0 / 30.0) if ty == Animation.TYPE_POSITION_3D else hold.scale_track_interpolate(t, 1.0 / 30.0))
		held["%s|%d" % [bone, ty]] = [hold.track_get_path(t), v, ty]
	var out := AnimationLibrary.new()
	for name in src.get_animation_list():
		var a: Animation = src.get_animation(name)
		if String(name) in ["Idle_Shield", "Death01", "Roll", "Hit_Knockback", "Sword_Block", "Shield_OneShot", "Idle_Shield_Break", "OverhandThrow"]:
			out.add_animation(name, a); continue
		var b := a.duplicate(true) as Animation
		for t in range(b.get_track_count() - 1, -1, -1):
			if arm.search(String(b.track_get_path(t).get_concatenated_subnames())): b.remove_track(t)
		for k in held:
			var e: Array = held[k]
			var ti := b.add_track(e[2])
			b.track_set_path(ti, e[0])
			b.track_insert_key(ti, 0.0, e[1])
		out.add_animation(name, b)
	return out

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
