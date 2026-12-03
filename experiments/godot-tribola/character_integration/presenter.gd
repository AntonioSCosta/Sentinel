extends Node3D

const Catalog := preload("res://character_integration/catalog.gd")

var body: Node3D
var skeleton: Skeleton3D
var player: AnimationPlayer
var mounted: Dictionary = {}
var status := ""
var used_fallback := false
var model_id := ""
var attachment_profile := ""
var _morphs: Dictionary = {}
var _locomotion: Dictionary = {}
var _motion_bone := -1
var _hip_start := Vector3.ZERO
var _active_clip := StringName()


## The socket describes its own orientation. Only this function converts asset space.
static func asset_basis(mount: Dictionary, target_axis: String) -> Basis:
	if mount.get("tip_axis") == "+Y" and target_axis == "+Z":
		return Basis(Vector3.RIGHT, PI / 2.0)
	return Basis.IDENTITY


func setup(catalog: Catalog, profile: Dictionary, visible_slots: Array[String], fallback: Callable,
		force_legacy := false) -> void:
	model_id = profile.get("humanoid", "")
	var model: Dictionary = catalog.models.get(model_id, {})
	var variants: Array = [] if force_legacy else model.get("variants", [])
	for option: Dictionary in variants:
		var rig: Dictionary = catalog.attachment_profiles.get(option["attachment_profile"], {})
		var source := catalog.scene(Catalog.LOCAL + String(option["glb"]))
		if rig.is_empty() or source == null:
			continue
		var candidate := source.instantiate() as Node3D
		if candidate == null:
			continue
		add_child(candidate)
		_discover(candidate)
		if skeleton != null and player != null and _rig_matches(candidate, rig):
			body = candidate
			_locomotion = model.get("clips", {})
			_load_idle_library(model.get("idle_library", ""))
			_motion_bone = _find_bone(model.get("hips", []))
			_mount(catalog, profile, rig, visible_slots)
			if mounted.size() == visible_slots.size():
				attachment_profile = option["attachment_profile"]
				status = ("Reference sockets · grip review pending" if rig.get("preview_only", false)
					else "Attachment profile loaded · visual approval pending")
				return
		candidate.free()
		body = null
		skeleton = null
		player = null
		mounted.clear()
		_motion_bone = -1
	if fallback.is_valid():
		used_fallback = true
		body = fallback.call()
		add_child(body)
		_discover(body)
		_locomotion = {"idle": ["Idle_Shield", "Idle"], "walk": ["Walk"]}
		status = "Tribola fallback"


func _discover(node: Node3D) -> void:
	skeleton = node as Skeleton3D
	if skeleton == null:
		var rigs := node.find_children("*", "Skeleton3D", true, false)
		if not rigs.is_empty():
			skeleton = rigs[0] as Skeleton3D
	var players := node.find_children("*", "AnimationPlayer", true, false)
	player = players[0] as AnimationPlayer if not players.is_empty() else null


func _load_idle_library(relative: String) -> void:
	if relative.is_empty() or not ResourceLoader.exists(Catalog.LOCAL + relative, "AnimationLibrary"):
		return
	var library := load(Catalog.LOCAL + relative) as AnimationLibrary
	if library != null:
		player.add_animation_library(&"preview_idle", library)


func _find_bone(candidates: Array) -> int:
	for name_: String in candidates:
		var index := skeleton.find_bone(name_)
		if index >= 0:
			return index
	return -1


func _rig_matches(candidate: Node3D, rig: Dictionary) -> bool:
	if skeleton.get_bone_count() != int(rig.get("joint_count", 0)):
		return false
	for shape: String in rig.get("hand_morphs", {}).values():
		var found := false
		for mesh: MeshInstance3D in candidate.find_children("*", "MeshInstance3D", true, false):
			found = found or mesh.find_blend_shape_by_name(shape) >= 0
		if not found:
			return false
	return true


func _mount(catalog: Catalog, profile: Dictionary, rig: Dictionary, slots: Array[String]) -> void:
	_morphs = rig.get("hand_morphs", {})
	var attachments: Dictionary = rig.get("equipment", {})
	var hand_bones: Dictionary = rig.get("hand_bones", {})
	for slot in slots:
		var item: Dictionary = profile.get("equipment_slots", {}).get(slot, {})
		if item.is_empty():
			continue
		var id: String = item["asset_id"]
		var socket: Dictionary = attachments.get(id, {})
		var hand: String = socket.get("hand", "")
		if hand.is_empty():
			continue
		var index := _find_bone(socket.get("bones", hand_bones.get(hand, [])))
		var packed := catalog.piece(id, item.get("component", ""))
		if index < 0 or packed == null:
			continue
		var attachment := BoneAttachment3D.new()
		attachment.bone_idx = index
		skeleton.add_child(attachment)
		var pivot := Node3D.new()
		attachment.add_child(pivot)
		var translation: Array = socket.get("translation_m", [0, 0, 0])
		var rotation_degrees_xyz: Array = socket.get("rotation_deg_xyz", [0, 0, 0])
		var euler := Vector3(deg_to_rad(rotation_degrees_xyz[0]), deg_to_rad(rotation_degrees_xyz[1]), deg_to_rad(rotation_degrees_xyz[2]))
		var mount: Dictionary = catalog.equipment[id]["mount"]
		pivot.transform = Transform3D(Basis.from_euler(euler) * asset_basis(mount, socket.get("tip_axis", "+Z")),
			Vector3(translation[0], translation[1], translation[2]))
		pivot.add_child(packed.instantiate())
		mounted[slot] = {"node": pivot, "hand": hand}
	_sync_grip()


func show_slot(slot: String, visible_: bool) -> void:
	if mounted.has(slot):
		(mounted[slot]["node"] as Node3D).visible = visible_
		_sync_grip()


static func apply_hand_shapes(meshes: Array[Node], morphs: Dictionary, occupied: Dictionary) -> void:
	for mesh: MeshInstance3D in meshes:
		for hand: String in morphs:
			var index := mesh.find_blend_shape_by_name(morphs[hand])
			if index >= 0:
				mesh.set_blend_shape_value(index, 1.0 if occupied.get(hand, false) else 0.0)


func _sync_grip() -> void:
	var occupied := {}
	for item: Dictionary in mounted.values():
		if (item["node"] as Node3D).visible:
			occupied[item["hand"]] = true
	apply_hand_shapes(body.find_children("*", "MeshInstance3D", true, false), _morphs, occupied)


func play_visual(action: String) -> void:
	if player == null:
		return
	body.position.x = 0.0
	body.position.z = 0.0
	for candidate: String in _locomotion.get(action, []):
		if not player.has_animation(candidate):
			continue
		_active_clip = StringName(candidate)
		player.play(candidate)
		player.advance(0.0)
		if _motion_bone >= 0:
			_hip_start = skeleton.get_bone_pose_position(_motion_bone)
		return
	_active_clip = &""
	player.stop()
	if skeleton != null:
		skeleton.reset_bone_poses()


func _process(_delta: float) -> void:
	if _active_clip.is_empty() or body == null:
		return
	if not player.is_playing():
		player.play(_active_clip)
	if _motion_bone >= 0:
		var drift := skeleton.get_bone_pose_position(_motion_bone) - _hip_start
		var offset := global_basis.inverse() * skeleton.global_basis * drift
		body.position.x = -offset.x
		body.position.z = -offset.z
