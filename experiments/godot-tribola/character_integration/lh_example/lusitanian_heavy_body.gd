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

## Placeholder death for a character without an approved death clip: a rigid fall backwards, in seconds (as
## unit_presentation.gd).
const FALL_TIME := 0.55
const COMBAT := ["Idle_Shield", "Sword_Idle"]
const STRIKES := ["Sword_Attack", "Sword_Regular_A", "Sword_Regular_B"]
const LOCOMOTION := ["LH_walk", "LH_run", "LH_walk_armed", "LH_run_armed", "LH_defrun"]

static var _facade: AnimationLibrary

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
var current := ""               # the LH clip playing
var oneshot := ""               # the Tribola one-shot the current LH one-shot follows, "" in loops
var _clip := StringName()
var _position := 0.0
var _fall := 0.0
var _morphs := {}
var _blend := {}                # item -> [from Transform3D, to Transform3D, elapsed s, duration s]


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
	_switch(_loop_for("Idle"), 0.0)
	return true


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
	var clip := anim.current_animation
	var at := anim.current_animation_position if clip != &"" else 0.0
	var started := clip != _clip or at + 0.02 < _position  # Agent replays the same one-shot for the next blow
	_clip = clip
	_position = at
	if String(clip) == "Death01" or dead:
		# shortcut: no approved death clip for LH yet; a rigid fall stands in until one is approved
		dead = true
		_fall = minf(_fall + delta / FALL_TIME, 1.0)
		character.rotation.x = -PI * 0.47 * ease(_fall, 2.0)
		return
	if String(clip) in COMBAT or String(clip) in STRIKES:
		combat_mode = true
	elif String(clip) in ["Idle", "Crouch_Idle"]:
		combat_mode = false
	var target := lh_oneshot_for(String(clip), high_guard, contract) if started else ""
	if target != "":
		oneshot = String(clip)
		_switch(target, _blend_time(current, target))
	elif oneshot != "" and (String(clip) != oneshot or player.current_animation != current):
		oneshot = ""  # the facade moved on, or the LH one-shot finished first
	if oneshot == "":
		var loop := _loop_for(String(clip))
		if loop != current:
			_switch(loop, _blend_time(current, loop))
	player.speed_scale = _rate()
	skel.reset_bone_poses()  # Godot drops rest-only tracks: start every frame from the rest (validate.gd finding)
	player.advance(delta)
	_place_kit(delta)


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
	for slot: String in _blend.keys():
		var b: Array = _blend[slot]
		b[2] = minf(b[2] + delta, b[3])
		var k: float = b[2] / b[3]
		items[slot].transform = (b[0] as Transform3D).interpolate_with(b[1], k * k * (3.0 - 2.0 * k))
		if k >= 1.0:
			_blend.erase(slot)


func _default_socket(slot: String) -> String:
	return "spear_diag" if slot == "spear" else "caetra_carry"


static func pivot_of(socket: Dictionary) -> Transform3D:
	var p: Array = socket["pivot"]
	return Transform3D(Basis(Vector3(p[0], p[1], p[2]), Vector3(p[3], p[4], p[5]), Vector3(p[6], p[7], p[8])),
		Vector3(p[9], p[10], p[11]))
