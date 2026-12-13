extends Node3D
## ISOLATED INTEGRATION EXAMPLE (not wired into the battle): Lusitanian Heavy V1.5 behind the body contract Tribola's
## Agent expects from Troops.make_man(), the same contract as unit_presentation.gd (CP4/CP5.1):
##   an AnimationPlayer "Anim" whose clips are empty copies of the Tribola library (names, lengths, loop modes),
##   a MeshInstance3D "Skel/Body", and meta "kit" with stand-ins named after the Tribola pieces.
## Agent and PresentationBridge keep every gameplay decision (timing, reach, damage) and play Tribola clip names on the
## facade. This node reads which clip is playing and drives the character's own cooked clips with it.
##
## Everything measured comes from data/lusitanian-heavy-integration.json (export_contract.gd), injected by the caller:
## this node loads no files. Unlike the M4.2E.3 and Roman Heavy bodies there is no per-frame IK: the arms, grips and
## shield carry are cooked into the clips, so the runtime cost is one AnimationPlayer blend and three socket pivots.

## Placeholder death when the reaction clips could not be built (no UAL source): a rigid fall backwards, in seconds
## (as unit_presentation.gd). death_mode says which one a body used.
const FALL_TIME := 0.55
## Hit and death reuse the project's Quaternius UAL clips (CC0, already in Troops.lib), retargeted onto the LH rig at
## runtime with convert_rig.py's world-space formula. Death is full body; a hit is an additive torso layer, so the
## arms keep the guard and the cooked grips. UAL bone -> LH bone (mixamorig_ prefix), as convert_rig.py's UAL table.
const UAL_TO_LH := {"pelvis": "Hips", "spine_01": "Spine", "spine_02": "Spine1", "spine_03": "Spine2",
	"neck_01": "Neck", "Head": "Head",
	"clavicle_l": "LeftShoulder", "upperarm_l": "LeftArm", "lowerarm_l": "LeftForeArm", "hand_l": "LeftHand",
	"thigh_l": "LeftUpLeg", "calf_l": "LeftLeg", "foot_l": "LeftFoot", "ball_l": "LeftToeBase",
	"clavicle_r": "RightShoulder", "upperarm_r": "RightArm", "lowerarm_r": "RightForeArm", "hand_r": "RightHand",
	"thigh_r": "RightUpLeg", "calf_r": "RightLeg", "foot_r": "RightFoot", "ball_r": "RightToeBase"}
const REACTIONS := {"LH_death": "Death01", "LH_hit_chest": "Hit_Chest", "LH_hit_head": "Hit_Head",
	"LH_hit_knockback": "Hit_Knockback"}
const HIT_BONES := ["Spine", "Spine1", "Spine2", "Neck", "Head"]
const DEATH_BLEND := 0.12
## Death drops, by how far the hips have sunk (m), with a latest time (s) for a clip that never sinks that far: the
## spear goes once the body is clearly falling (earlier it read as a disarm), the caetra once the body is down (strapped
## to the forearm it otherwise stands on its rim in the ground).
const DROPS := {"spear": [0.15, 0.8], "caetra": [0.55, 1.6]}
const GRAVITY := 9.8
const BAKE_FPS := 30.0
const MAX_PITCH := 0.6         # rad: the steepest tilt of the spear in the fist towards a target up or down a slope
const CONTACT_M := 1.5         # m ahead of the hips where the aim puts the spear point on the facing axis
const COMBAT := ["Idle_Shield", "Sword_Idle"]
const STRIKES := ["Sword_Attack", "Sword_Regular_A", "Sword_Regular_B"]
## Refined thrust (playtest 2026-12): the cooked attack clips are replayed on a new clock, never edited. Measured at
## 1.0x in a 4v4, LH_attack reached full extension at 0.38 s, after the simulation's 0.22-0.36 s hit window, then took
## 0.5 s to pull back. The remap keeps every pose of the clip (so no new spear/caetra/body contact) and changes only when
## each is shown: a quicker windup, the strike phase plus the last of the extension in WARP_STAB_S so the point is fully
## out at hit_start (= the clip's windup end, the contract's proposed timing), a short hold, WARP_RETRACT_SHARE of the
## recovery in WARP_RETRACT_S, and the last settle into the guard ending with the blow (the facade), so the body is not
## shown in guard while the simulation still has it recovering. Reach, damage and hit timing stay the simulation's.
const WARP_STAB_S := 0.10       # s of real time for the stab (clip windup end -> full extension)
const WARP_EXTEND_PAST_S := 0.01   # the point is fully out this far past the clip's strike phase end (measured)
const WARP_HOLD_S := 0.08       # real s holding the point out
const WARP_HOLD_CLIP_S := 0.06  # clip s the hold covers
const WARP_RETRACT_S := 0.20    # real s for the fast part of the pull-back
const WARP_RETRACT_SHARE := 0.7  # share of the clip's recovery done in it
const WARP_ENTRY_BLEND := 0.06
## Trunk layer of the refined thrust, added on the clip (degrees at full drive). The cooked clip thrusts mostly with the
## arm; the trunk now winds back in the windup (THRUST_COIL of the drive) and turns the right shoulder into the stab, a
## little lean over the front foot, the neck giving back most of the turn so the eyes stay on the target. Hips and legs
## are left to the clip: without leg IK, turning or moving them slid the planted feet.
const THRUST_YAW := {"mixamorig_Spine": 4.0, "mixamorig_Spine1": 5.0, "mixamorig_Spine2": 5.0, "mixamorig_Neck": -9.0}
const THRUST_LEAN := {"mixamorig_Spine": 1.5, "mixamorig_Spine1": 1.0}
const THRUST_COIL := 0.4  # s: guard -> refined attack (the contract's 0.15 s smeared most of the 0.22 s windup)
const LOCOMOTION := ["LH_walk", "LH_run", "LH_walk_armed", "LH_run_armed", "LH_defrun"]

static var _facade: AnimationLibrary
static var _aim := {}                     # attack clip -> yaw (rad) that puts its spear point on the facing axis
static var _reactions: AnimationLibrary   # retargeted once per run: same rig and contract for every LH body

var contract: Dictionary
var character: Node3D           # the LH scene (imported PackedScene or GLTFDocument scene), child of this node
var skel: Skeleton3D
var player: AnimationPlayer     # the character's own player, advanced manually from tick()
var mesh: MeshInstance3D
var items := {}                 # "spear" | "caetra" | "helmet" -> pivot Node3D (the item is its child)
var anim: AnimationPlayer       # the facade Agent drives
var dead := false
## Set by the caller from its combat state when it has one; otherwise derived from the facade clip, as
## unit_presentation.gd does. high_guard holds the spear overhand: every strike is then the overhead thrust.
var combat_mode := false
var high_guard := false
var refined_attack := true      # false: the cooked attack clips at their own clock (the A/B in lineup.tscn)
var _strike_t := -1.0           # real s since the refined blow started, -1 outside one
var current := ""               # the LH clip playing
var oneshot := ""               # the Tribola one-shot the current LH one-shot follows, "" in loops
var _clip := StringName()
var _position := 0.0
var _fall := 0.0
var _morphs := {}
var _blend := {}                # item -> [from Transform3D, to Transform3D, elapsed s, duration s]
var death_mode := ""            # "clip" (retargeted Death01) or "rigid" (placeholder fall), set when the body dies
var hit := ""                   # the reaction playing on the torso layer, "" when none
var ground := Callable()        # (x, z) -> terrain height, as UnitFactory.ground, for the dropped spear; none: body y
var _hit_t := 0.0
var _hit_rest := {}             # bone index -> local rotation of the hit clip at t = 0
var _dead_t := 0.0
var released := {}              # slot -> hips sink (m) when it left the body
var _drop_from := {}            # slot -> [global Transform3D at release, death time at release]
var _hips := -1
var _hips_dead_y := 0.0
var _thin := {}                 # slot -> its pivot-space axis along which the mesh is thinnest (a caetra's face normal)
var _pitch_base = null          # the spear pivot's transform before this frame's aim pitch, or null


## Builds the body. `scene`: the LH character root (not yet in a tree). `kit`: "spear", "caetra", "helmet" item scenes.
## Returns false, and the caller keeps the legacy body, when the scene does not match the contract.
func build(p_contract: Dictionary, scene: Node3D, kit: Dictionary) -> bool:
	contract = p_contract
	character = scene
	add_child(character)
	var skels := character.find_children("*", "Skeleton3D", true, false)
	var players := character.find_children("*", "AnimationPlayer", true, false)
	if skels.is_empty() or players.is_empty():
		return false
	skel = skels[0]
	player = players[0]
	if skel.get_bone_count() != int(contract["conventions"]["bone_count"]):
		return false
	for clip: String in contract["clips"]:
		if not player.has_animation(clip):
			return false
		if absf(player.get_animation(clip).length - float(contract["clips"][clip]["length_s"])) > 0.002:
			return false
		# glTF carries no loop flag: every clip imports as LOOP_NONE and a loop would stop on its last frame.
		player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR if contract["clips"][clip]["loop"] else Animation.LOOP_NONE
	for m: MeshInstance3D in character.find_children("*", "MeshInstance3D", true, false):
		if m.mesh != null and m.mesh.get_blend_shape_count() > 0:
			mesh = m
	if mesh != null:
		for i in mesh.mesh.get_blend_shape_count():
			_morphs[mesh.mesh.get_blend_shape_name(i)] = i
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for slot: String in ["spear", "caetra", "helmet"]:
		if not kit.has(slot):
			return false
		var socket: Dictionary = contract["sockets"]["helmet" if slot == "helmet" else _default_socket(slot)]
		var att := BoneAttachment3D.new()
		att.bone_name = socket["bone"]
		skel.add_child(att)
		var pivot := Node3D.new()
		pivot.name = slot + "_pivot"
		att.add_child(pivot)
		pivot.add_child(kit[slot])
		items[slot] = pivot
		_thin[slot] = _thin_axis(pivot)
	_hips = skel.find_bone("mixamorig_Hips")
	if _aim.is_empty():
		_measure_aim()
	_switch(_loop_for("Idle"), 0.0)
	return true


## The cooked thrusts drive the point 0.25-0.5 m to the right of the facing axis (test_lh_battle.gd measured the shaft
## passing beside the defender's torso on every hit). Each attack turns the character by the yaw that puts the point on
## that axis when it reaches CONTACT_M ahead, the median distance of LH hits in that test. Measured once from the clip
## and the socket (local poses chained by hand: outside the tree the skeleton's global poses are not refreshed).
func _measure_aim() -> void:
	var hand := skel.find_bone(contract["sockets"]["spear_diag"]["bone"])
	var to_char := Transform3D()
	var n: Node = skel
	while n != null and n != character:
		if n is Node3D:
			to_char = (n as Node3D).transform * to_char
		n = n.get_parent()
	for clip: String in contract["spear_reach"]:
		if not contract["clips"].has(clip):
			continue
		var socket := pivot_of(contract["sockets"][contract["clips"][clip]["sockets"]["spear"]])
		var ph: Dictionary = contract["clips"][clip]["phases_s"]
		var t := float(ph["windup"][0])
		player.play(clip)
		while t <= float(ph["follow"][1]):
			skel.reset_bone_poses()  # as tick(): bones without a track start from the rest, not the previous clip
			player.seek(t, true)
			var g := Transform3D()
			var j := hand
			while j >= 0:
				g = skel.get_bone_pose(j) * g
				j = skel.get_bone_parent(j)
			var point := to_char * g * socket * Vector3(0, 0, float(contract["spear_reach"]["point_local_z_m"]))
			if t >= float(ph["windup"][1]) and point.z >= CONTACT_M:
				var yaw := atan2(-point.x, point.z)
				if absf(yaw) < 0.5:  # LH_attack_over holds the spear reversed (high guard only): no point ahead
					_aim[clip] = yaw
				break
			t += 1.0 / 60.0
	player.stop()
	skel.reset_bone_poses()


## On a slope the cooked thrust stays level and passes over or under a target standing higher or lower: the spear tilts
## in the fist towards the target's height, with the aim envelope `k`. Reads the Agent's target, changes nothing in it.
func _aim_pitch(k: float) -> void:
	var agent := get_parent() as Node3D
	var target = agent.get("target") if agent != null else null
	if target == null or not is_instance_valid(target) or not target is Node3D:
		return
	var d: Vector3 = (target as Node3D).global_position - agent.global_position
	var pitch := clampf(atan2(d.y, Vector2(d.x, d.z).length()), -MAX_PITCH, MAX_PITCH)
	if absf(pitch) < 0.02:
		return
	var spear: Node3D = items["spear"]
	_pitch_base = spear.transform
	var axis := (spear.global_basis.inverse() * character.global_basis.x).normalized()
	spear.transform.basis = spear.transform.basis * Basis(axis, -pitch * k)


## The aim yaw over a thrust: eased in through the windup, held through the follow-through, eased out in recovery.
func _aim_yaw() -> float:
	if oneshot == "" or not _aim.has(current):
		return 0.0
	var ph: Dictionary = contract["clips"][current]["phases_s"]
	var t := player.current_animation_position
	var k := 1.0
	if t < float(ph["windup"][1]):
		k = t / maxf(float(ph["windup"][1]), 0.01)
	elif t > float(ph["follow"][1]):
		k = 1.0 - (t - float(ph["follow"][1])) / maxf(float(ph["recover"][1]) - float(ph["follow"][1]), 0.01)
	k = clampf(k, 0.0, 1.0)
	return float(_aim[current]) * k * k * (3.0 - 2.0 * k)


## The contract Agent reads (as unit_presentation.gd): facade player, Skel/Body, kit stand-ins. No "pole" stand-in:
## the spear is a presentation item, so Agent never drops it.
func equip(library: AnimationLibrary, loadout: Dictionary) -> void:
	var stand := Node3D.new()
	stand.name = "Skel"
	add_child(stand)
	var body := MeshInstance3D.new()
	body.name = "Body"
	stand.add_child(body)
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
		stand.add_child(stand_in)
		kit[slot] = stand_in
	set_meta("kit", kit)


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


func _process(delta: float) -> void:
	tick(delta)


## One presentation step: read the facade, pick the LH clip, advance the character, place the kit.
func tick(delta: float) -> void:
	if anim == null or player == null:
		return
	if _pitch_base != null:  # undo last frame's aim pitch before any socket switch or blend reads the spear pivot
		items["spear"].transform = _pitch_base
		_pitch_base = null
	var clip := anim.current_animation
	var at := anim.current_animation_position if clip != &"" else 0.0
	var started := clip != _clip or at + 0.02 < _position  # Agent replays the same one-shot for the next blow
	_clip = clip
	_position = at
	if String(clip) == "Death01" or dead:
		_die(delta)
		return
	if started and String(clip).begins_with("Hit_"):
		_start_hit(REACTIONS.find_key(String(clip)) if REACTIONS.values().has(String(clip)) else "")
	if String(clip) in COMBAT or String(clip) in STRIKES:
		combat_mode = true
	elif String(clip) in ["Idle", "Crouch_Idle"]:
		combat_mode = false
	var target := lh_oneshot_for(String(clip), high_guard, contract) if started else ""
	if target != "":
		oneshot = String(clip)
		var blend := _blend_time(current, target)
		if refined_attack and warp_knots(target, contract).size() > 0:
			blend = minf(blend, WARP_ENTRY_BLEND)
		_switch(target, blend)
	elif oneshot != "" and (String(clip) != oneshot or player.current_animation != current):
		oneshot = ""  # the facade moved on, or the LH one-shot finished first
	if oneshot == "":
		var loop := _loop_for(String(clip))
		if loop != current:
			_switch(loop, _blend_time(current, loop))
	player.speed_scale = _rate()
	_strike_t = -1.0
	if refined_attack and oneshot != "" and String(player.current_animation) == current and anim.current_animation == oneshot:
		var knots := warp_knots(current, contract, anim.get_animation(oneshot).length / maxf(anim.speed_scale, 0.01))
		if knots.size() > 0 and delta > 0.0:
			# The blow's real time since it started, from the facade Agent time-scales to the archetype's total_s.
			# A held facade (speed 0, a charged player blow) holds the clip too.
			player.speed_scale = 0.0
			if anim.speed_scale > 0.01:
				_strike_t = anim.current_animation_position / anim.speed_scale
				var want := warp(knots, _strike_t)
				player.speed_scale = clampf((want - player.current_animation_position) / delta, 0.0, 6.0)
	skel.reset_bone_poses()  # Godot drops rest-only tracks: start every frame from the rest (validate.gd finding)
	player.advance(delta)
	var aim := _aim_yaw()
	character.rotation.y = aim
	_hit_layer(delta)
	_thrust_layer()
	_place_kit(delta)
	if absf(aim) > 0.0:
		_aim_pitch(aim / float(_aim[current]))


## The LH loop for a Tribola loop clip in the current mode, from the contract's tribola_map.
func _loop_for(clip: String) -> String:
	return lh_loop_for(clip, combat_mode, high_guard, contract)


static func lh_loop_for(clip: String, combat: bool, high: bool, data: Dictionary) -> String:
	var map: Dictionary = data["tribola_map"]
	var table: Dictionary = map["combat_loops"] if combat else map["relaxed_loops"]
	var lh: String = table.get(clip, table["_default"])
	if high and lh == "LH_guard":
		lh = "LH_guard_high"
	return lh


## The LH one-shot a Tribola one-shot starts, or "" for clips that are not one-shots of this character.
static func lh_oneshot_for(clip: String, high: bool, data: Dictionary) -> String:
	var map: Dictionary = data["tribola_map"]
	var table: Dictionary = map["oneshots_high"] if high else map["oneshots"]
	return table.get(clip, "")


func _blend_time(from: String, to: String) -> float:
	for pair: Array in contract["blends_s"]:
		if pair[0] == from and pair[1] == to:
			return float(pair[2])
	return float(contract["default_blend_s"])


func _switch(lh: String, blend: float) -> void:
	var c: Dictionary = contract["clips"][lh]
	player.play(lh, blend)
	if c["kind"] == "oneshot":
		player.seek(0.0, false)
	current = lh
	for slot: String in ["spear", "caetra"]:
		var socket = c["sockets"][slot]
		items[slot].visible = socket != null
		if socket == null:
			continue
		var to := pivot_of(contract["sockets"][socket])
		var pivot: Node3D = items[slot]
		if blend <= 0.0 or pivot.transform.is_equal_approx(to):
			pivot.transform = to
			_blend.erase(slot)
		else:
			_blend[slot] = [pivot.transform, to, 0.0, blend]
	items["helmet"].transform = pivot_of(contract["sockets"]["helmet"])
	for morph: String in c["morphs"]:
		if _morphs.has(morph):
			mesh.set_blend_shape_value(_morphs[morph], float(c["morphs"][morph]))


## Locomotion follows the agent's ground speed; one-shots follow the facade so both end together, including the
## held windup (facade speed 0) and the rates PresentationBridge sets from the simulation's timings.
func _rate() -> float:
	if oneshot != "" and anim.has_animation(oneshot):
		var facade_len := maxf(anim.get_animation(oneshot).length, 0.01)
		return anim.speed_scale * float(contract["clips"][current]["length_s"]) / facade_len
	if current in LOCOMOTION:
		var parent := get_parent()
		var speed := float(parent.get("speed_now")) if parent != null and parent.get("speed_now") != null else 0.0
		var natural := float(contract["clips"][current].get("ground_speed_mps", 1.0))
		return clampf(speed / maxf(natural, 0.1), 0.5, 1.6) if speed > 0.0 else 1.0
	return 1.0


## Socket pivots move with the clip blend (spear_diag <-> spear_over regrip, caetra carry <-> punch grip).
func _place_kit(delta: float) -> void:
	if _blend.is_empty():
		return
	for slot: String in _blend.keys():
		var b: Array = _blend[slot]
		b[2] = minf(b[2] + delta, b[3])
		var k: float = b[2] / b[3]
		items[slot].transform = (b[0] as Transform3D).interpolate_with(b[1], k * k * (3.0 - 2.0 * k))
		if k >= 1.0:
			_blend.erase(slot)


func _default_socket(slot: String) -> String:
	return "spear_diag" if slot == "spear" else "caetra_carry"


## [real s, clip s] knots of the refined clock for an attack clip with windup/strike phases, [] for any other clip.
## `total`: the blow's real duration (the facade's); <= 0 means the clip's own length.
static func warp_knots(lh: String, data: Dictionary, total := -1.0) -> Array:
	var c: Dictionary = data["clips"].get(lh, {})
	var phases: Dictionary = c.get("phases_s", {})
	if not (phases.has("windup") and phases.has("strike")):
		return []
	var w := float(phases["windup"][1])
	var out := float(phases["strike"][1]) + WARP_EXTEND_PAST_S
	var length := float(c["length_s"])
	var hold_end := out + WARP_HOLD_CLIP_S
	var back := w + WARP_HOLD_S + WARP_RETRACT_S
	var end := maxf(total if total > 0.0 else length, back + 0.05)
	return [[0.0, 0.0], [w - WARP_STAB_S, w], [w, out], [w + WARP_HOLD_S, hold_end],
		[back, hold_end + WARP_RETRACT_SHARE * (length - hold_end)], [end, length]]


static func warp(knots: Array, real_t: float) -> float:
	if real_t <= 0.0:
		return 0.0
	for i in range(1, knots.size()):
		if real_t <= knots[i][0]:
			var k: float = (real_t - knots[i - 1][0]) / maxf(knots[i][0] - knots[i - 1][0], 0.0001)
			return lerpf(knots[i - 1][1], knots[i][1], k)
	return knots[-1][1]


static func pivot_of(socket: Dictionary) -> Transform3D:
	var p: Array = socket["pivot"]
	return Transform3D(Basis(Vector3(p[0], p[1], p[2]), Vector3(p[3], p[4], p[5]), Vector3(p[6], p[7], p[8])),
		Vector3(p[9], p[10], p[11]))


## Builds the reaction clips once (UAL -> LH, world space) and adds them to this body's player as "reactions/...".
## `library`: Troops.lib (or any library with the UAL clips); `source`: a skeleton in the UAL rest (Troops.make_man's
## Skel). Returns false, and the body keeps the rigid fall and no hit layer, when either is missing.
func add_reactions(library: AnimationLibrary, source: Skeleton3D) -> bool:
	if _reactions == null and library != null and source != null:
		_reactions = retarget_reactions(library, source, skel, _skeleton_basis(), _track_prefix())
	if _reactions == null or _reactions.get_animation_list().size() != REACTIONS.size():
		return false
	if not player.has_animation_library(&"reactions"):
		player.add_animation_library(&"reactions", _reactions)
	return true


## convert_rig.py's UAL retarget in Godot: R_tgt(t) = D(t) * R_tgt_rest, D(t) = R_src(t) * R_src_rest^-1 (rotations
## in each skeleton's own space, mapped by m = target-from-source basis), hips translation scaled by hip height.
## Sampled at BAKE_FPS into rotation tracks for the mapped bones and a position track for the hips.
static func retarget_reactions(library: AnimationLibrary, source: Skeleton3D, target: Skeleton3D, m: Basis,
		prefix: String) -> AnimationLibrary:
	var out := AnimationLibrary.new()
	var src_rest := _globals(source, {})
	var tgt_rest := _globals(target, {})
	var pelvis := source.find_bone("pelvis")
	var hips := target.find_bone("mixamorig_Hips")
	if pelvis < 0 or hips < 0:
		return null
	var q_m := m.get_rotation_quaternion()
	var ratio: float = tgt_rest[hips].origin.y / maxf((m * src_rest[pelvis].origin).y, 0.01)
	for lh: String in REACTIONS:
		if not library.has_animation(REACTIONS[lh]):
			return null
		var src: Animation = library.get_animation(REACTIONS[lh])
		var tracks := {}      # source bone -> {type: track}
		for t in src.get_track_count():
			var path := src.track_get_path(t)
			# Troops.lib tracks are "Skel:bone"; a GLB read at runtime has bone nodes, "Armature/root/.../bone"
			var bone := String(path.get_concatenated_subnames()) if path.get_subname_count() > 0 \
				else String(path.get_name(path.get_name_count() - 1))
			if bone != "root" and source.find_bone(bone) >= 0:  # Troops._retarget drops the root too
				if not tracks.has(bone):
					tracks[bone] = {}
				tracks[bone][src.track_get_type(t)] = t
		var dst := Animation.new()
		dst.length = src.length
		dst.loop_mode = Animation.LOOP_NONE
		var rot := {}         # target bone index -> track
		for ual: String in UAL_TO_LH:
			var j := target.find_bone("mixamorig_" + UAL_TO_LH[ual])
			if j >= 0 and source.find_bone(ual) >= 0:
				rot[j] = dst.add_track(Animation.TYPE_ROTATION_3D)
				dst.track_set_path(rot[j], NodePath(prefix + ":" + target.get_bone_name(j)))
		var pos := dst.add_track(Animation.TYPE_POSITION_3D)
		dst.track_set_path(pos, NodePath(prefix + ":mixamorig_Hips"))
		var frames := int(ceil(src.length * BAKE_FPS))
		for f in frames + 1:
			var t := minf(f / BAKE_FPS, src.length)
			var local := {}
			for bone: String in tracks:
				var i := source.find_bone(bone)
				var rest := source.get_bone_rest(i)
				var q := rest.basis.get_rotation_quaternion()
				var p := rest.origin
				if tracks[bone].has(Animation.TYPE_ROTATION_3D):
					q = src.rotation_track_interpolate(tracks[bone][Animation.TYPE_ROTATION_3D], t)
				if tracks[bone].has(Animation.TYPE_POSITION_3D):
					p = src.position_track_interpolate(tracks[bone][Animation.TYPE_POSITION_3D], t)
				local[i] = Transform3D(Basis(q).scaled(rest.basis.get_scale()), p)
			var src_t := _globals(source, local)
			var world := {}   # target bone index -> posed global rotation, parents first
			for j in target.get_bone_count():
				var parent := target.get_bone_parent(j)
				var parent_q: Quaternion = world[parent] if parent >= 0 else Quaternion()
				var q: Quaternion = parent_q * target.get_bone_rest(j).basis.get_rotation_quaternion()
				if rot.has(j):
					var i := source.find_bone(_ual_of(target.get_bone_name(j)))
					var d: Quaternion = src_t[i].basis.get_rotation_quaternion() * src_rest[i].basis.get_rotation_quaternion().inverse()
					q = (q_m * d * q_m.inverse()) * tgt_rest[j].basis.get_rotation_quaternion()
					dst.rotation_track_insert_key(rot[j], t, (parent_q.inverse() * q).normalized())
				world[j] = q
			var dp: Vector3 = m * (src_t[pelvis].origin - src_rest[pelvis].origin) * ratio
			var hip_parent := target.get_bone_parent(hips)
			var p_global: Vector3 = tgt_rest[hips].origin + dp
			dst.position_track_insert_key(pos, t, tgt_rest[hip_parent].affine_inverse() * p_global if hip_parent >= 0 else p_global)
		out.add_animation(lh, dst)
	return out


static func _ual_of(lh_bone: String) -> String:
	return UAL_TO_LH.find_key(lh_bone.trim_prefix("mixamorig_"))


## Skeleton-space globals from rests, with `local` overriding some bones' local transforms.
static func _globals(s: Skeleton3D, local: Dictionary) -> Dictionary:
	var g := {}
	for i in s.get_bone_count():
		var l: Transform3D = local.get(i, s.get_bone_rest(i))
		var parent := s.get_bone_parent(i)
		g[i] = g[parent] * l if parent >= 0 else l
	return g


## Target skeleton space from the UAL skeleton's: both rigs face +Z with Y up in their character roots, so this is the
## LH skeleton's rotation inside its scene, inverted (identity for the V1.5 GLB).
func _skeleton_basis() -> Basis:
	var b := Basis()
	var n: Node = skel
	while n != null and n != self:
		if n is Node3D:
			b = (n as Node3D).transform.basis.orthonormalized() * b
		n = n.get_parent()
	return b.inverse()


func _track_prefix() -> String:
	var a := player.get_animation(contract["clips"].keys()[0])
	return String(a.track_get_path(0)).get_slice(":", 0)


func _die(delta: float) -> void:
	if not dead:
		dead = true
		hit = ""
		death_mode = "clip" if player.has_animation(&"reactions/LH_death") else "rigid"
		if death_mode == "clip":
			player.speed_scale = 1.0
			player.play(&"reactions/LH_death", DEATH_BLEND)
			current = "LH_death"
			_hips_dead_y = skel.get_bone_pose_position(_hips).y  # the root bone: its pose is skeleton space
	_dead_t += delta
	character.rotation.y = move_toward(character.rotation.y, 0.0, delta)  # a thrust's aim yaw eases out
	if death_mode == "rigid":
		_fall = minf(_fall + delta / FALL_TIME, 1.0)
		character.rotation.x = -PI * 0.47 * ease(_fall, 2.0)
		return
	skel.reset_bone_poses()
	player.advance(delta)
	_place_kit(delta)
	var sink := _hips_dead_y - skel.get_bone_pose_position(_hips).y
	for slot: String in DROPS:
		_drop(slot, sink)


## A kit item leaves the body at its DROPS threshold and falls, in free-fall time, to lie flat on the ground: the
## spear with its shaft level, the caetra face up or down (whichever is the smaller turn), and stays there.
func _drop(slot: String, sink: float) -> void:
	var item: Node3D = items[slot]
	if not item.visible or not item.is_inside_tree():
		return
	if not _drop_from.has(slot):
		if sink < float(DROPS[slot][0]) and _dead_t < float(DROPS[slot][1]):
			return
		item.top_level = true   # keeps its global transform
		_drop_from[slot] = [item.global_transform, _dead_t]
		released[slot] = sink
	var from: Transform3D = _drop_from[slot][0]
	var at := from.origin
	var floor_y := global_position.y
	if ground.is_valid():
		floor_y = float(ground.call(at.x, at.z))
	var lie: Basis
	if slot == "spear":
		var axis := from.basis.z.normalized()
		var flat := Vector3(axis.x, 0.0, axis.z)
		flat = flat.normalized() if flat.length() > 0.01 else Vector3.FORWARD
		lie = Basis(Quaternion(axis, flat)) * from.basis
	else:
		var normal: Vector3 = (from.basis * (_thin[slot] as Vector3)).normalized()
		lie = Basis(Quaternion(normal, Vector3.UP if normal.y >= 0.0 else Vector3.DOWN)) * from.basis
	var fall_s := maxf(sqrt(2.0 * maxf(at.y - floor_y, 0.0) / GRAVITY), 0.1)
	var k := minf((_dead_t - float(_drop_from[slot][1])) / fall_s, 1.0)
	var to := Transform3D(lie, Vector3(at.x, floor_y + 0.03, at.z))
	item.global_transform = from.interpolate_with(to, k * k)  # accelerates, as a fall


## The pivot-space axis along which the item's mesh is thinnest. Chained by hand: the body is built outside the tree.
static func _thin_axis(pivot: Node3D) -> Vector3:
	var meshes := pivot.find_children("*", "MeshInstance3D", true, false)
	if meshes.is_empty():
		return Vector3.UP
	var mi: MeshInstance3D = meshes[0]
	var b := Basis()
	var n: Node = mi
	while n != pivot:
		if n is Node3D:
			b = (n as Node3D).transform.basis * b
		n = n.get_parent()
	var s := mi.get_aabb().size
	var i := 0 if s.x <= s.y and s.x <= s.z else (1 if s.y <= s.z else 2)
	return b[i].normalized()


func _start_hit(lh: String) -> void:
	if lh == "":
		return
	var name_ := StringName("reactions/" + lh)
	if not player.has_animation(name_):
		return
	hit = lh
	_hit_t = 0.0
	_hit_rest.clear()
	var a := player.get_animation(name_)
	for t in a.get_track_count():
		var bone := String(a.track_get_path(t).get_concatenated_subnames()).trim_prefix("mixamorig_")
		if a.track_get_type(t) == Animation.TYPE_ROTATION_3D and bone in HIT_BONES:
			_hit_rest[skel.find_bone("mixamorig_" + bone)] = t


## Additive torso layer: each torso bone turns by d(t) = r(t) * r(0)^-1 of the retargeted hit, eased in and out.
## Drive of the trunk layer at real time t of a refined blow: a short wind-back, the turn into the stab peaking at the
## hit (the warp's full extension), a hold, and back to the clip by the end of the quick recovery.
static func thrust_drive(t: float) -> float:
	if t < 0.0:
		return 0.0
	var stab_start := 0.22 - WARP_STAB_S
	if t < stab_start:
		return -THRUST_COIL * smoothstep(0.0, stab_start, t)
	if t < 0.22:
		return lerpf(-THRUST_COIL, 1.0, pow((t - stab_start) / WARP_STAB_S, 1.5))
	return 1.0 - smoothstep(0.22 + WARP_HOLD_S, 0.22 + WARP_HOLD_S + WARP_RETRACT_S + 0.12, t)


func _thrust_layer() -> void:
	var e := thrust_drive(_strike_t)
	if absf(e) < 0.001:
		return
	var m := _skeleton_basis()  # skeleton space from the character's (+Z forward, Y up)
	var up := (m * Vector3.UP).normalized()
	var side := (m * Vector3.RIGHT).normalized()
	for bone: String in THRUST_YAW:
		_turn_bone(bone, up, deg_to_rad(float(THRUST_YAW[bone]) * e))
	for bone: String in THRUST_LEAN:
		_turn_bone(bone, side, deg_to_rad(float(THRUST_LEAN[bone]) * maxf(e, 0.0)))


## Turns a bone about a skeleton-space axis, on top of its current pose.
func _turn_bone(bone_name: String, axis: Vector3, angle: float) -> void:
	var j := skel.find_bone(bone_name)
	if j < 0:
		return
	var parent := skel.get_bone_parent(j)
	var pb := skel.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis()
	var local_axis := (pb.inverse() * axis).normalized()
	skel.set_bone_pose_rotation(j, (Quaternion(local_axis, angle) * skel.get_bone_pose_rotation(j)).normalized())


func _hit_layer(delta: float) -> void:
	if hit == "":
		return
	var a := player.get_animation(StringName("reactions/" + hit))
	_hit_t += delta
	if _hit_t >= a.length:
		hit = ""
		return
	var w := minf(minf(_hit_t / 0.05, (a.length - _hit_t) / 0.12), 1.0)
	for j: int in _hit_rest:
		var t: int = _hit_rest[j]
		var d := a.rotation_track_interpolate(t, _hit_t) * a.rotation_track_interpolate(t, 0.0).inverse()
		skel.set_bone_pose_rotation(j, Quaternion().slerp(d, w) * skel.get_bone_pose_rotation(j))
