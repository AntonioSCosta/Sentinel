extends RefCounted

const Presenter := preload("res://character_integration/presenter.gd")
const EquippedPose := preload("res://character_integration/equipped_pose.gd")
const Posture := preload("res://character_integration/legionary_posture.gd")
const Refinement := preload("res://character_integration/roman_posture_refinement.gd")
const DrawnRun := preload("res://character_integration/roman_drawn_run.gd")
const CLIP_LIBRARY := "res://character_integration/local/humanoids/heavy_v2s_m22_anims.res"
## The first complete strike segment of the Lab's combo. Presentation only.
const ATTACK_DURATION := 1.05

static var _shared_clips: Dictionary = {}
static var _recovered_library: AnimationLibrary

var actor: Presenter
var pose: EquippedPose
var posture: Posture
var refinement: Refinement
var drawn_run: DrawnRun
var state: StringName = &"guard"
var elapsed := 0.0
## Per-milestone strike playback rate. Locomotion always plays at the clip's own
## tempo, so the footfall matches the root travel. The approved Roman keeps 1.0.
var strike_rate := 1.0
var _targets: Dictionary = {}
var _active: StringName
var _drift := Vector3.ZERO
var _hips: String


func setup(presenter: Presenter, equip_pose: bool, relaxed_modes := false, refine := false, charge := false) -> void:
	actor = presenter
	var player := actor.player
	if player == null:
		return
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_hips = "Hips" if actor.used_fallback else "mixamorig_Hips"
	_prepare_clips(player, relaxed_modes)
	if equip_pose and actor.attachment_profile == "mixamo28_grip":
		var candidate: EquippedPose = Posture.new() if relaxed_modes else EquippedPose.new()
		if charge:
			candidate = DrawnRun.new()
		elif refine:
			candidate = Refinement.new()
		if candidate.setup(actor.skeleton, actor.mounted["shield"]["node"], actor.mounted["sword"]["node"]):
			pose = candidate
			posture = pose as Posture
			refinement = pose as Refinement
			drawn_run = pose as DrawnRun
	set_state(&"guard")


func _prepare_clips(player: AnimationPlayer, relaxed_modes: bool) -> void:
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
	if relaxed_modes:
		choices[&"relaxed_idle"] = ["Idle", "Alert"]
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
	if not _targets.has(next):
		return
	if next != state or _active.is_empty():
		elapsed = 0.0
	state = next
	_refresh_clip()


func request_strike() -> void:
	if state == &"attack" or striking():
		return
	if posture != null:
		if not posture.sword.visible:
			return
		if posture.guard_blend < 0.67:
			posture.preparing_strike = true
			set_state(&"guard")
			return
	set_state(&"attack")


func striking() -> bool:
	return (posture != null and posture.preparing_strike) or (state == &"attack" and elapsed < ATTACK_DURATION)


func reset_guard() -> void:
	if posture != null:
		posture.preparing_strike = false
	set_state(&"guard")


func _refresh_clip() -> void:
	var action := state
	if state == &"guard" and posture != null and not posture.preparing_strike and (not posture.combat_mode or not has_equipment()):
		action = &"relaxed_idle" if _targets.has(&"relaxed_idle") else state
	var clip: StringName = _targets[action]
	if clip.is_empty() or clip == _active:
		return
	var instant := _active.is_empty()
	var idle_transition := _active.ends_with("relaxed_idle") and action == &"guard"
	idle_transition = idle_transition or (_active.ends_with("guard") and action == &"relaxed_idle")
	_active = clip
	_drift = _animation_drift(actor.player.get_animation(clip))
	var blend_time := 0.32 if idle_transition else 0.17
	actor.player.play(clip, 0.0 if instant else blend_time)


func has_equipment() -> bool:
	for item: Dictionary in actor.mounted.values():
		if (item["node"] as Node3D).visible:
			return true
	return false


func step(delta: float, locomotion_rate := 1.0) -> void:
	if _active.is_empty():
		return
	if pose != null:
		pose.restore_animation()
	_refresh_clip()
	elapsed += delta
	var rate := clampf(locomotion_rate, 0.30, 1.25) if state in [&"walk", &"run"] else 1.0
	if drawn_run != null:
		drawn_run.run_rate = rate
	# M4.2C: the strike rate applies to the attack only. Scaling every clip played
	# the walk and run 20% fast while the root travelled at 1.0x, which is the
	# M4.2B march regression and the source of the run's skidding feet.
	actor.player.advance(delta * rate * (strike_rate if state == &"attack" else 1.0))
	var progress := actor.player.current_animation_position / maxf(actor.player.current_animation_length, 0.001)
	var local_drift := actor.global_basis.inverse() * actor.skeleton.global_basis * (_drift * progress)
	actor.body.position.x = -local_drift.x
	actor.body.position.z = -local_drift.z
	if pose != null:
		pose.apply(delta, state, actor.global_basis.z, elapsed / ATTACK_DURATION)
	if posture != null and posture.preparing_strike and posture.guard_blend >= 0.67:
		posture.preparing_strike = false
		set_state(&"attack")


func _animation_drift(clip: Animation) -> Vector3:
	for index in clip.get_track_count():
		if clip.track_get_type(index) != Animation.TYPE_POSITION_3D:
			continue
		if String(clip.track_get_path(index).get_concatenated_subnames()) != _hips:
			continue
		var value: Vector3 = clip.track_get_key_value(index, clip.track_get_key_count(index) - 1) - clip.track_get_key_value(index, 0)
		return Vector3(value.x, 0.0, value.z) * actor.skeleton.motion_scale
	return Vector3.ZERO
