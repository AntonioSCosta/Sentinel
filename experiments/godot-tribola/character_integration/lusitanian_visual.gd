extends "res://character_integration/legionary_visual.gd"
## The Lusitanian uses the same manual mixer and in-place root travel as the Roman.

const LusitanianPose := preload("res://character_integration/lusitanian_pose.gd")
const RECOVERY_TIME := 0.28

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
	stance.spearman = spearman
	stance.ground_height = ground_height
	if not stance.setup(actor.skeleton, actor.mounted["shield"]["node"], actor.mounted[weapon]["node"]):
		return false
	pose = stance
	set_state(&"guard")
	return true


func _posture_clips() -> bool:
	var authored := {
		&"guard": &"Idle", &"walk": &"Walking", &"run": &"Running",
		&"attack": &"Idle" if spearman else &"Right_Hand_Sword_Slash",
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
			strike_time = 0.76 if spearman else clip.length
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


func step(delta: float, locomotion_rate := 1.0) -> void:
	stance.strike_progress = (elapsed + delta) / strike_time
	stance.recovery_progress = (elapsed + delta) / RECOVERY_TIME
	super.step(delta, locomotion_rate)
	if state == &"attack" and elapsed >= strike_time:
		set_state(&"recovery")
	elif state == &"recovery" and elapsed >= RECOVERY_TIME:
		set_state(&"guard")
