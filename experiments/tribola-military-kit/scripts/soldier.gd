extends Node3D
class_name TribolaSoldier

const LEFT_ARM := ["clavicle_l", "upperarm_l", "lowerarm_l", "hand_l"]
const WEAPONS := ["falcata", "gladius", "spear", "pilum"]

@export var kind := "lusitano"

var body: Node3D
var body_mesh: MeshInstance3D
var skel: Skeleton3D
var player: AnimationPlayer
var shield_player: AnimationPlayer
var vis: Dictionary = {}
var shield: Node3D
var shield_att: BoneAttachment3D
var helmet: Node3D
var tunic_shell: MeshInstance3D
var weapon_mode := "sword"
var anim_mode := "idle"
var _ready := false


func setup() -> void:
	body = (load("res://assets/body.glb") as PackedScene).instantiate()
	add_child(body)
	await get_tree().process_frame
	skel = body.find_child("Skeleton3D", true, false)
	for mi in body.find_children("*", "MeshInstance3D", true, false):
		if mi.name == "SuperHero_Male":
			body_mesh = mi
			break
	if body_mesh == null:
		for mi in body.find_children("*", "MeshInstance3D", true, false):
			if mi.skin != null:
				body_mesh = mi
				break
	_apply_body_material()
	_add_hair()
	await _add_animations()
	_add_tunic()
	player.play("shield/Idle_Shield")
	player.seek(0.033, true)
	shield_player.play("Idle_Shield")
	shield_player.seek(0.033, true)
	await get_tree().process_frame
	await get_tree().process_frame
	_add_attachments()
	await get_tree().process_frame
	_ready = true


func _apply_body_material() -> void:
	var tex := "res://assets/body_lusitano_b.jpg" if kind == "lusitano" else "res://assets/body_roman_red.jpg"
	for mi in body.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = mi.mesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var mat = mesh.surface_get_material(s)
			if mat and mat.resource_name == "MI_Superhero_Male":
				var m: StandardMaterial3D = mat.duplicate()
				m.albedo_texture = load(tex)
				m.albedo_color = Color(0.86, 0.79, 0.72)
				m.normal_enabled = true
				m.normal_texture = load("res://assets/body_normal.jpg")
				m.roughness_texture = load("res://assets/body_roughness.jpg")
				m.roughness = 0.82
				mi.set_surface_override_material(s, m)


func _add_hair() -> void:
	var head_i := skel.find_bone("Head")
	var rest := skel.get_bone_global_pose(head_i)
	var files := ["hair_buzzed"]
	if kind == "lusitano":
		files += ["hair_long", "hair_beard"]
	for file in files:
		var h = (load("res://assets/%s.glb" % file) as PackedScene).instantiate()
		var att := BoneAttachment3D.new()
		att.name = "Hair_" + file
		att.bone_name = "Head"
		skel.add_child(att)
		att.add_child(h)
		h.transform = Transform3D(rest.basis.inverse(), rest.basis.inverse() * (-rest.origin))
		for mi in h.find_children("*", "MeshInstance3D", true, false):
			for si in mi.mesh.get_surface_count():
				var hm: StandardMaterial3D = mi.mesh.surface_get_material(si).duplicate()
				hm.albedo_texture = null
				hm.albedo_color = Color(0.090, 0.060, 0.038)
				hm.roughness = 1.0
				hm.metallic_specular = 0.0
				mi.set_surface_override_material(si, hm)


func _remap_anim(src: Animation, keep_left: bool) -> Animation:
	var dst := Animation.new()
	dst.length = src.length
	dst.loop_mode = src.loop_mode
	if String(src.resource_name) in ["Idle", "Walk", "Idle_Shield"]:
		dst.loop_mode = Animation.LOOP_LINEAR
	for t in src.get_track_count():
		var p: NodePath = src.track_get_path(t)
		var bone := String(p.get_name(p.get_name_count() - 1))
		var is_left := bone in LEFT_ARM or bone.begins_with("finger_l") or bone.begins_with("thumb_l")
		if is_left != keep_left:
			continue
		var ti := dst.add_track(src.track_get_type(t))
		dst.track_set_path(ti, NodePath("Armature/Skeleton3D:" + bone))
		dst.track_set_interpolation_type(ti, src.track_get_interpolation_type(t))
		for k in src.track_get_key_count(t):
			var time := src.track_get_key_time(t, k)
			var val = src.track_get_key_value(t, k)
			match src.track_get_type(t):
				Animation.TYPE_POSITION_3D:
					dst.position_track_insert_key(ti, time, val)
				Animation.TYPE_ROTATION_3D:
					dst.rotation_track_insert_key(ti, time, val)
				Animation.TYPE_SCALE_3D:
					dst.scale_track_insert_key(ti, time, val)
	return dst


func _add_animations() -> void:
	player = AnimationPlayer.new()
	player.name = "BodyPlayer"
	player.root_node = NodePath("..")
	body.add_child(player)
	shield_player = AnimationPlayer.new()
	shield_player.name = "ShieldPlayer"
	shield_player.root_node = NodePath("..")
	body.add_child(shield_player)

	var lib1 := AnimationLibrary.new()
	var lib2 := AnimationLibrary.new()
	var shield_lib := AnimationLibrary.new()
	for spec in [["", "res://assets/anim_ual1.glb"], ["shield", "res://assets/anim_ual2.glb"]]:
		var box = (load(spec[1]) as PackedScene).instantiate()
		add_child(box)
		await get_tree().process_frame
		var src: AnimationPlayer = box.find_child("AnimationPlayer", true, false)
		for n in src.get_animation_list():
			var filtered := _remap_anim(src.get_animation(n), false)
			if spec[0] == "":
				lib1.add_animation(n, filtered)
			else:
				lib2.add_animation(n, filtered)
			if n == "Idle_Shield":
				shield_lib.add_animation(n, _remap_anim(src.get_animation(n), true))
		box.queue_free()
	player.add_animation_library("", lib1)
	player.add_animation_library("shield", lib2)
	shield_player.add_animation_library("", shield_lib)
	player.animation_finished.connect(_on_animation_finished)


func _on_animation_finished(name: StringName) -> void:
	if anim_mode == "attack":
		set_anim("idle")


func _tunic_material() -> StandardMaterial3D:
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.30, 0.30, 0.18) if kind == "lusitano" else Color(0.62, 0.16, 0.10)
	cloth.roughness = 1.0
	cloth.metallic = 0.0
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	return cloth


func _add_tunic() -> void:
	if body_mesh == null:
		return
	var src: Array = body_mesh.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = src[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = src[Mesh.ARRAY_INDEX]
	var keep := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		var ok := true
		for k in 3:
			var v := verts[idx[t + k]]
			if v.y < 0.90 or v.y > 1.53 or absf(v.x) > 0.55:
				ok = false
		if ok:
			keep.append_array([idx[t], idx[t + 1], idx[t + 2]])
	var new_verts := verts.duplicate()
	for i in verts.size():
		var v := verts[i]
		if v.y >= 0.90 and v.y <= 1.53 and absf(v.x) <= 0.55:
			new_verts[i] = v + normals[i] * 0.045
	var arrays := src.duplicate()
	arrays[Mesh.ARRAY_VERTEX] = new_verts
	arrays[Mesh.ARRAY_INDEX] = keep
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var cloth := _tunic_material()
	mesh.surface_set_material(0, cloth)
	tunic_shell = MeshInstance3D.new()
	tunic_shell.name = "TunicShell"
	tunic_shell.mesh = mesh
	tunic_shell.skin = body_mesh.skin
	tunic_shell.skeleton = body_mesh.skeleton
	tunic_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	body_mesh.get_parent().add_child(tunic_shell)
	tunic_shell.material_override = cloth

	# folded knee-length skirt, rigid on the pelvis; the demo garment only
	var att := BoneAttachment3D.new()
	att.name = "SkirtAttach"
	att.bone_name = "pelvis"
	skel.add_child(att)
	var seg := 40
	var rings := 7
	var sv := PackedVector3Array()
	var sn := PackedVector3Array()
	var su := PackedVector2Array()
	var si := PackedInt32Array()
	for r in rings + 1:
		var t := float(r) / rings
		var y := lerpf(0.040, -0.340, t)
		var rad := lerpf(0.238, 0.500, t)
		for s in seg:
			var a := TAU * float(s) / seg
			var fold := 1.0 + 0.035 * sin(a * 4.0) * t
			var x := cos(a) * rad * fold
			var z := sin(a) * rad * fold
			sv.append(Vector3(x, y + 0.012 * sin(a * 3.0) * t * t, z))
			sn.append(-Vector3(cos(a), 0.06, sin(a)).normalized())
			su.append(Vector2(float(s) / seg, t))
	for r in rings:
		for s in seg:
			var s1 := (s + 1) % seg
			var a := r * seg + s
			var b := r * seg + s1
			var c := (r + 1) * seg + s
			var d := (r + 1) * seg + s1
			si.append_array([a, b, c, b, d, c])
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = sv
	arr[Mesh.ARRAY_NORMAL] = sn
	arr[Mesh.ARRAY_TEX_UV] = su
	arr[Mesh.ARRAY_INDEX] = si
	var skirt_mesh := ArrayMesh.new()
	skirt_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	skirt_mesh.surface_set_material(0, cloth)
	var skirt := MeshInstance3D.new()
	skirt.name = "TunicSkirt"
	skirt.mesh = skirt_mesh
	skirt.material_override = cloth
	skirt.position = Vector3(0, 0, 0.120)
	att.add_child(skirt)

	# belt
	var belt_att := BoneAttachment3D.new()
	belt_att.bone_name = "pelvis"
	skel.add_child(belt_att)
	var belt := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.215
	tor.outer_radius = 0.262
	tor.rings = 24
	tor.ring_segments = 8
	belt.mesh = tor
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.16, 0.095, 0.05)
	bm.roughness = 0.9
	belt.material_override = bm
	belt.transform = Transform3D(Basis(), Vector3(0, 0.02, 0))
	belt_att.add_child(belt)


func _hand_local(offset: Vector3) -> Transform3D:
	var hb := skel.find_bone("hand_l")
	var hg := skel.get_bone_global_pose(hb)
	return Transform3D(hg.basis.inverse(), hg.basis.inverse() * offset)


func _attach_piece(bone: String, name: String, xform: Transform3D, visible: bool) -> Node3D:
	var att := BoneAttachment3D.new()
	att.name = "Attach_" + name
	att.bone_name = bone
	skel.add_child(att)
	var n = (load("res://models/%s.glb" % name) as PackedScene).instantiate()
	att.add_child(n)
	n.transform = xform
	n.visible = visible
	vis[name] = n
	return n


func _add_attachments() -> void:
	var hand := Transform3D(Basis(), Vector3.ZERO)
	var sword_hand := Transform3D(Basis(Vector3(0, 1, 0), deg_to_rad(28)), Vector3.ZERO)
	var lus := kind == "lusitano"
	_attach_piece("hand_r", "falcata", sword_hand, lus)
	_attach_piece("hand_r", "spear", hand, false)
	_attach_piece("hand_r", "gladius", sword_hand, not lus)
	_attach_piece("hand_r", "pilum", hand, false)

	var shield_offset := Vector3(-0.08, -0.16, 0.08) if lus else Vector3(-0.30, -0.16, 0.13)
	var shield_name := "caetra" if lus else "scutum"
	shield = _attach_piece("hand_l", shield_name, _hand_local(shield_offset), true)
	shield_att = shield.get_parent() as BoneAttachment3D

	helmet = _attach_piece("Head", "montefortino", Transform3D(Basis(), Vector3(0, 0.02, 0)), not lus)
	set_weapon(weapon_mode)
	set_anim("idle")


func set_weapon(mode: String) -> void:
	weapon_mode = mode
	var sword := "falcata" if kind == "lusitano" else "gladius"
	var pole := "spear" if kind == "lusitano" else "pilum"
	for n in WEAPONS:
		if vis.has(n):
			vis[n].visible = false
	if vis.has(sword):
		vis[sword].visible = mode == "sword"
	if vis.has(pole):
		vis[pole].visible = mode == "polearm"


func set_anim(mode: String) -> void:
	anim_mode = mode
	match mode:
		"idle":
			player.play("shield/Idle_Shield")
			player.seek(0.033, true)
		"walk":
			player.play("Walk")
			player.seek(0.0, true)
		"attack":
			player.play("Sword_Attack")
			player.seek(0.0, true)


func hold_attack(t: float) -> void:
	anim_mode = "attack"
	player.play("Sword_Attack")
	player.seek(t, true)
	player.pause()


func hand_world(bone: String) -> Vector3:
	var i := skel.find_bone(bone)
	var p := skel.get_bone_global_pose(i)
	return skel.global_transform * p.origin


func weapon_node() -> Node3D:
	for n in WEAPONS:
		if vis.has(n) and vis[n].visible:
			return vis[n]
	return null


func shield_forward_dot() -> float:
	if shield == null:
		return 0.0
	return shield.global_transform.basis.z.normalized().dot(global_transform.basis.z.normalized())
