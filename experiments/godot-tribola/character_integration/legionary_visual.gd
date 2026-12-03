extends RefCounted

const Presenter := preload("res://character_integration/presenter.gd")
const EquippedPose := preload("res://character_integration/equipped_pose.gd")
const CLIP_LIBRARY := "res://character_integration/local/humanoids/heavy_v2s_m22_anims.res"
## The first complete strike segment of the Lab's combo. Presentation only.
const ATTACK_DURATION := 1.05

static var _shared_clips: Dictionary = {}
static var _recovered_library: AnimationLibrary

var actor: Presenter
var pose: EquippedPose
var state: StringName = &"guard"
var elapsed := 0.0
var _targets: Dictionary = {}
var _active: StringName
var _drift := Vector3.ZERO
var _hips: String


func setup(presenter: Presenter, equip_pose: bool) -> void:
	actor = presenter
	var player := actor.player
	if player == null:
		return
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_hips = "Hips" if actor.used_fallback else "mixamorig_Hips"
	_prepare_clips(player)
	if equip_pose and actor.attachment_profile == "mixamo28_grip":
		var candidate := EquippedPose.new()
		if candidate.setup(actor.skeleton, actor.mounted["shield"]["node"], actor.mounted["sword"]["node"]):
			pose = candidate
	set_state(&"guard")


func _prepare_clips(player: AnimationPlayer) -> void:
	var clips := AnimationLibrary.new()
	if _recovered_library == null and ResourceLoader.exists(CLIP_LIBRARY):
		_recovered_library = load(CLIP_LIBRARY) as AnimationLibrary
	var library := _recovered_library
	var choices := {
		&"guard": ["Combat_Stance", "Alert", "Idle_Shield", "Idle"],
		&"walk": ["walking_2_inplace", "Walking", "Walk"],
		&"run": ["Running", "Sprint", "Jog_Fwd"],
		&"attack": ["Triple_Combo_Attack_inplace", "Double_Combo_Attack", "Sword_Attack"],
	}
	for action: StringName in choices:
		for name_: String in choices[action]:
			var source: Animation
			# Keep the M4.0 walk. For the other states, prefer the recovered M2.2 pose and clips.
			if action != &"walk" and not actor.used_fallback and library != null and library.has_animation(name_):
				source = library.get_animation(name_)
			elif player.has_animation(name_):
				source = player.get_animation(name_)
			if source == null:
				continue
			var key := "%s/%s" % [source.get_instance_id(), action]
			if not _shared_clips.has(key):
				var copy := source.duplicate() as Animation
				copy.loop_mode = Animation.LOOP_NONE if action == &"attack" else Animation.LOOP_LINEAR
				_shared_clips[key] = copy
			clips.add_animation(action, _shared_clips[key])
			_targets[action] = StringName("review/" + action)
			break
	_targets[&"block"] = _targets.get(&"guard", &"")
	player.add_animation_library(&"review", clips)


func set_state(next: StringName) -> void:
	if actor.player == null:
		return
	var clip: StringName = _targets.get(next, &"")
	if clip.is_empty():
		return
	if next != state or _active.is_empty():
		elapsed = 0.0
	state = next
	if clip == _active:
		return
	var instant := _active.is_empty()
	_active = clip
	_drift = _animation_drift(actor.player.get_animation(clip))
	actor.player.play(clip, 0.0 if instant else 0.17)


func step(delta: float, locomotion_rate := 1.0) -> void:
	if _active.is_empty():
		return
	if pose != null:
		pose.restore_animation()
	elapsed += delta
	var rate := clampf(locomotion_rate, 0.30, 1.25) if state in [&"walk", &"run"] else 1.0
	actor.player.advance(delta * rate)
	var progress := actor.player.current_animation_position / maxf(actor.player.current_animation_length, 0.001)
	var local_drift := actor.global_basis.inverse() * actor.skeleton.global_basis * (_drift * progress)
	actor.body.position.x = -local_drift.x
	actor.body.position.z = -local_drift.z
	if pose != null:
		pose.apply(delta, state, actor.global_basis.z, elapsed / ATTACK_DURATION)


func _animation_drift(clip: Animation) -> Vector3:
	for index in clip.get_track_count():
		if clip.track_get_type(index) != Animation.TYPE_POSITION_3D:
			continue
		if String(clip.track_get_path(index).get_concatenated_subnames()) != _hips:
			continue
		var value: Vector3 = clip.track_get_key_value(index, clip.track_get_key_count(index) - 1) - clip.track_get_key_value(index, 0)
		return Vector3(value.x, 0.0, value.z) * actor.skeleton.motion_scale
	return Vector3.ZERO
