extends "res://character_integration/legionary_visual.gd"
## The Lusitanian uses the same manual mixer and in-place root travel as the Roman.
## M4.2B plays the recovered slash for both profiles: the swordsman keeps the whole
## arm, the spearman keeps the body and lets the stance layer drive the thrust.
## M4.2C keeps that strike and hands locomotion back to the authored clips, so the
## strike rate no longer speeds up the march.

const LusitanianPose := preload("res://character_integration/lusitanian_pose.gd")
const RECOVERY_TIME := 0.24
const HANDOFF := 0.14
## Clip playback rate during a strike. The recovered slash is authored at 1.5 s.
const ATTACK_RATE := 1.2

## Presentation phases. Damage, reach and hit resolution stay with the combat system.
enum Phase { WINDUP, STRIKE, FOLLOW_THROUGH, RECOVER }
const PHASE_NAMES := [&"windup", &"strike", &"follow", &"recover"]

var stance: LusitanianPose
var spearman := false
var strike_time := ATTACK_DURATION


func setup_lusitanian(presenter: Presenter, uses_spear: bool, ground_height: Callable) -> bool:
	actor = presenter
	spearman = uses_spear
	var weapon := "pole" if spearman else "sword"
	if actor.player == null or not actor.mounted.has(weapon) or not actor.mounted.has("shield"):
		return false
	actor.player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_hips = "mixamorig_Hips"
	if not _posture_clips():
		return false
	stance = LusitanianPose.new()
	stance.motion_root = actor
	stance.spearman = spearman
	stance.ground_height = ground_height
	if not stance.setup(actor.skeleton, actor.mounted["shield"]["node"], actor.mounted[weapon]["node"]):
		return false
	pose = stance
	strike_rate = ATTACK_RATE
	set_state(&"guard")
	return true


func _posture_clips() -> bool:
	var authored := {
		&"guard": &"Idle", &"walk": &"Walking", &"run": &"Running",
		&"attack": &"Right_Hand_Sword_Slash",
	}
	var clips := AnimationLibrary.new()
	for action: StringName in authored:
		var path := StringName("preview_idle/" + String(authored[action]))
		if not actor.player.has_animation(path):
			push_error("Lusitanian Posture V6 clip is missing: " + path)
			return false
		var clip := actor.player.get_animation(path).duplicate() as Animation
		clip.loop_mode = Animation.LOOP_NONE if action == &"attack" else Animation.LOOP_LINEAR
		if action == &"attack":
			strike_time = clip.length / ATTACK_RATE
		clips.add_animation(action, clip)
		_targets[action] = StringName("review/" + action)
	_targets[&"block"] = _targets[&"guard"]
	_targets[&"recovery"] = _targets[&"guard"]
	actor.player.add_animation_library(&"review", clips)
	return true


func request_strike() -> void:
	if not striking() and stance.sword.visible:
		set_state(&"attack")


func striking() -> bool:
	return state in [&"attack", &"recovery"]


## Normalised progress through the strike, for a future combat-phase reader.
func strike_progress() -> float:
	return clampf(elapsed / strike_time, 0.0, 1.0)


func strike_phase() -> Phase:
	var progress := strike_progress()
	if progress < 0.19:
		return Phase.WINDUP
	if progress < 0.42:
		return Phase.STRIKE
	if progress < 0.62:
		return Phase.FOLLOW_THROUGH
	return Phase.RECOVER


func strike_phase_name() -> StringName:
	return PHASE_NAMES[strike_phase()]


func step(delta: float, locomotion_rate := 1.0) -> void:
	stance.strike_progress = (elapsed + delta) / strike_time
	stance.recovery_progress = (elapsed + delta) / RECOVERY_TIME
	super.step(delta, locomotion_rate)
	# Hand over before the one-shot clip ends: a finished animation has nothing
	# left to blend from, which snapped the weapon arm by 30 degrees in one frame.
	if state == &"attack" and elapsed >= strike_time - HANDOFF:
		set_state(&"recovery")
	elif state == &"recovery" and elapsed >= RECOVERY_TIME:
		set_state(&"guard")
