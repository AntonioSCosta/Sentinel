extends Node3D
## TRIBOLA PLAYGROUND V2 (CP4): an approved character behind the body contract Agent expects from Troops.make_man()
## (an AnimationPlayer "Anim" with the Tribola clip names, a MeshInstance3D "Skel/Body", meta "kit").
## Agent keeps every gameplay decision (timing, reach, damage, ammunition) and plays its clips on the facade player,
## whose clips are empty copies of the Tribola library (same names, lengths and loops). This node reads which clip
## Agent plays and drives the approved presentation with it. The approved presentation code (poses, IK, manifests)
## is used as it is and never edited from here.

const Presenter := preload("res://character_integration/presenter.gd")
const DeathReaction := preload("res://character_integration/death_reaction.gd")
const Legionary := preload("res://character_integration/legionary_visual.gd")
const Lusitanian := preload("res://character_integration/lusitanian_visual.gd")
const Refinement := preload("res://character_integration/roman_posture_refinement.gd")
const RomanLight := preload("res://character_integration/roman_light_demo.gd")

## Natural ground speed of the approved locomotion clips (Character Lab measurements, as in demo.gd).
const WALK_SPEED := 0.97
const RUN_SPEED := 4.62
const STRIKES := ["Sword_Attack", "Sword_Regular_A", "Sword_Regular_B"]
const COMBAT := ["Idle_Shield", "Sword_Idle"]
const WALKS := ["Walk", "Crouch_Fwd"]
const RUNS := ["Jog_Fwd", "Sprint"]
## Roman Light V1.1 states for the Tribola clips.
const VELITE_LOOP := {"Idle": "idle", "Crouch_Idle": "idle", "Idle_Shield": "guard", "Sword_Idle": "guard",
	"Walk": "walk", "Crouch_Fwd": "walk", "Jog_Fwd": "run", "Sprint": "sprint"}
const VELITE_ONESHOT := {"OverhandThrow": "throw", "Sword_Attack": "attack", "Sword_Regular_A": "attack",
	"Sword_Regular_B": "attack", "Hit_Chest": "hit", "Hit_Head": "hit", "Hit_Knockback": "hit", "Shield_OneShot": "block"}
## Placeholder death for the characters without an approved death clip: a fall backwards, in seconds.
const FALL_TIME := 0.55
## Pose LOD. The approved pose layers (equipped_pose.gd, lusitanian_pose.gd: frozen) cost about 1 ms of CPU per figure
## and frame. Farther figures step their pose every n frames with the accumulated time, staggered across figures:
## the same approved pose, at a lower rate. [distance in metres, every n frames]; off screen or farther: MAX_INTERVAL.
const POSE_LOD := [[18.0, 1], [40.0, 2], [80.0, 4]]
const MAX_INTERVAL := 8
## The ground the approved poses see is capped this far above the figure's feet (m). On the gorge's steep flanks the
## real ground under a spear tip lies above it; the frozen shaft clearance (lusitanian_pose.gd) then forces the shaft
## near vertical and its arm solve degenerates (zero vectors, NaN, error spam). Capped, a tip may graze the hillside.
const GROUND_CAP := 0.3

static var _facade: AnimationLibrary

var kind := ""                  # "legionary", "lusitanian" or "velite"
var anim: AnimationPlayer       # the facade Agent drives
var presenter: Presenter
var visual                      # legionary_visual.gd or lusitanian_visual.gd
var unit                        # roman_light_demo.gd Unit (velite)
var dead := false
var death_clip := false         # the retargeted clip is playing (false: the rigid placeholder)
var _clip := StringName()
var _position := 0.0
var _wanted := "idle"           # the velite loop to return to once a one-shot ends
var _fall := 0.0
var _pending := 0.0             # time not yet stepped into the pose (pose LOD)
var _slot := randi() % MAX_INTERVAL
var _ground: Callable


## Empty clips with the names, lengths and loop modes of the Tribola library, shared by every facade.
static func facade_library(source: AnimationLibrary) -> AnimationLibrary:
	if _facade == null:
		_facade = AnimationLibrary.new()
		for name_: StringName in source.get_animation_list():
			var clip := Animation.new()
			clip.length = source.get_animation(name_).length
			clip.loop_mode = source.get_animation(name_).loop_mode
			_facade.add_animation(name_, clip)
	return _facade


func build_legionary(catalog, profile: Dictionary, ground: Callable) -> bool:
	presenter = Presenter.new()
	add_child(presenter)
	var slots: Array[String] = ["sword", "shield"]
	presenter.setup(catalog, profile, slots, Callable())
	if presenter.body == null or presenter.used_fallback:
		return false
	var v := Legionary.new()
	v.setup(presenter, true, true, true, true)  # Roman Heavy V2 as approved in M4.1F (demo.gd)
	if v.drawn_run == null:
		return false
	_ground = ground
	v.posture.set_ground(_capped_ground)
	v.refinement.sword_run_swing = true
	v.refinement.set_shield_scale(Refinement.PREFERRED_SCALE, true)
	v.drawn_run.inward_gladius = true
	visual = v
	kind = "legionary"
	return true


func build_lusitanian(catalog, profile: Dictionary, spear: bool, ground: Callable) -> bool:
	presenter = Presenter.new()
	add_child(presenter)
	var slots: Array[String] = ["pole" if spear else "sword", "shield"]
	presenter.setup(catalog, profile, slots, Callable())
	if presenter.body == null or presenter.used_fallback:
		return false
	var v := Lusitanian.new()
	_ground = ground
	if not v.setup_lusitanian(presenter, spear, _capped_ground):
		return false
	if spear:
		v.stance.set_rest_variant(2, true)  # Alt. 3, the M4.2E.3 default (demo_m42.gd)
	visual = v
	kind = "lusitanian"
	return true


func build_velite() -> bool:
	var u = RomanLight.Unit.new()
	add_child(u)
	if not u.build("light", RomanLight.UNITS["light"]):
		return false
	unit = u
	kind = "velite"
	return true


## The contract Agent reads. The kit holds stand-ins named after the Tribola pieces, so Match's javelin throw and
## dropped weapons work unchanged. No "pole": the approved spearman fights with his spear and the legionary carries
## no pilum, so Agent never lets a pole fall (it is a presentation item only; reach and damage do not depend on it).
func equip(library: AnimationLibrary, loadout: Dictionary) -> void:
	var skel := Node3D.new()
	skel.name = "Skel"
	add_child(skel)
	var mesh := MeshInstance3D.new()
	mesh.name = "Body"
	skel.add_child(mesh)
	anim = AnimationPlayer.new()
	anim.name = "Anim"
	add_child(anim)
	anim.add_animation_library("", facade_library(library))
	var kit := {}
	for slot: String in loadout:
		if slot == "pole":
			continue
		var stand_in := Node3D.new()
		stand_in.name = loadout[slot]
		skel.add_child(stand_in)
		kit[slot] = stand_in
	set_meta("kit", kit)


func _process(delta: float) -> void:
	if anim == null:
		return
	var clip := anim.current_animation
	var at := anim.current_animation_position if clip != &"" else 0.0  # a finished one-shot leaves no current clip
	# Agent replays the same one-shot clip for the next blow: a jump back in time is a new start.
	var started := clip != _clip or at + 0.02 < _position
	_clip = clip
	_position = at
	var parent := get_parent()
	var speed := float(parent.get("speed_now")) if parent != null and parent.get("speed_now") != null else 0.0
	if kind == "velite":
		_drive_unit(String(clip), started, speed, delta)
	elif kind != "":
		_drive_visual(String(clip), started, speed, delta)


func _drive_visual(clip: String, started: bool, speed: float, delta: float) -> void:
	if clip == "Death01" or dead:
		_die(delta)
		return
	var combat := clip in COMBAT or clip in STRIKES
	if kind == "legionary":
		visual.posture.combat_mode = combat
	else:
		visual.stance.combat_mode = combat
	if started and clip in STRIKES:
		visual.request_strike()
	if not visual.striking():
		var state := &"guard"
		if clip in WALKS:
			state = &"walk"
		elif clip in RUNS:
			state = &"run"
		visual.set_state(state)
	_pending += delta
	var every := pose_interval()
	if every > 1 and (Engine.get_process_frames() + _slot) % every != 0:
		return
	visual.step(_pending, speed / (RUN_SPEED if visual.state == &"run" else WALK_SPEED))
	_pending = 0.0


## Death plays once and nothing else drives the body afterwards. The retargeted UAL Death01 plays on the character's own
## player (the pose layers are released first); without it, the old rigid fall stands in.
func _die(delta: float) -> void:
	if not dead:
		dead = true
		if visual.pose != null:
			visual.pose.restore_animation()
		if DeathReaction.has_clip(presenter):
			presenter.player.speed_scale = 1.0
			presenter.player.play(DeathReaction.CLIP, 0.12)
			presenter.body.position.x = 0.0
			presenter.body.position.z = 0.0
			death_clip = true
	if death_clip:
		presenter.skeleton.reset_bone_poses()
		# Weight: the clip buckles the knees for 0.7 s and then drops in 0.2 s; the collapse is slowed so the armoured
		# body lands instead of dropping (the legionary the most).
		var at := presenter.player.current_animation_position
		var drag := smoothstep(0.62, 0.74, at) * (1.0 - smoothstep(0.98, 1.14, at))
		presenter.player.speed_scale = 0.92 - (0.42 if kind == "legionary" else 0.25) * drag
		presenter.player.advance(delta)
		return
	_fall = minf(_fall + delta / FALL_TIME, 1.0)
	presenter.rotation.x = -PI * 0.47 * ease(_fall, 2.0)


func _capped_ground(x: float, z: float) -> float:
	return minf(float(_ground.call(x, z)), global_position.y + GROUND_CAP)


## How many frames apart this figure's pose is stepped, from its distance to the camera and whether it is on screen.
func pose_interval() -> int:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return 1
	var at := global_position + Vector3(0, 1.0, 0)
	if not camera.is_position_in_frustum(at):
		return MAX_INTERVAL
	var distance := camera.global_position.distance_to(at)
	for band: Array in POSE_LOD:
		if distance < band[0]:
			return band[1]
	return MAX_INTERVAL


func _drive_unit(clip: String, started: bool, speed: float, delta: float) -> void:
	if clip == "Death01":
		if unit.state != "death":
			unit.play("death")
	elif started and VELITE_ONESHOT.has(clip):
		if unit.can(VELITE_ONESHOT[clip]):
			unit.play(VELITE_ONESHOT[clip])
	elif VELITE_LOOP.has(clip):
		_wanted = VELITE_LOOP[clip]
	if unit.state in RomanLight.LOOPS and unit.state != _wanted:
		unit.play(_wanted)
	if unit.state in RomanLight.LOCOMOTION:
		unit.player.speed_scale = clampf(speed / maxf(unit.ground_speed(unit.state), 0.1), 0.5, 1.6)
	else:
		unit.player.speed_scale = 1.0
	# One-shot bookkeeping (return to the loop, javelin leaving the hand, items dropped at death). Root motion and the
	# javelin's flight belong to Agent and Match, so the returned values are not used.
	unit.tick()
	unit.body.rotation.y = lerp_angle(unit.body.rotation.y, -unit.travel_yaw(), minf(1.0, delta * 8.0))
