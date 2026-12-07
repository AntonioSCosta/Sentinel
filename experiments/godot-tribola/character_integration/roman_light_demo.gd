extends Node3D
## SENTINEL · Roman Light V1 (velite, 147 BC) next to Roman Heavy V2, on its own stage.
## Comparison: both units play the same state side by side. Free mode drives one unit across the floor.
## Keys and controls are listed in HELP below and on screen.

const LOCAL := "res://character_integration/local/"
const HUMANOIDS := LOCAL + "humanoids/"
const EQUIPMENT := LOCAL + "runtime/equipment/"
const HEAVY_LIB := HUMANOIDS + "heavy_v2s_m22_anims.res"
const VELITE_GLB := HUMANOIDS + "roman_light_v1.glb"
const HIPS := "mixamorig_Hips"
const Build := preload("res://character_integration/build_info.gd")  # the exporter stamps milestone and commit

## Per unit and state: [source clip, playback speed, extra torso lean in degrees].
## "lib/" = Roman Heavy V2 library, "vl/" = the velite's Meshy clips shared with the heavy (no heavy equivalent).
const UNITS := {
	"light": {
		"glb": "roman_light_v1.glb", "label": "Roman Light V1 · vélite", "x": -1.2, "turn": 11.0, "accel": 10.0,
		"clips": {
			"idle": ["VL_idle", 1.0, 0.0], "walk": ["MESHY_walking_man", 1.08, 2.0], "run": ["MESHY_running", 0.8, 4.0],
			# Meshy's "defrun" clip (action 9) is the true sprint: long flight, 41 deg lean, 5.9 m/s native. Its
			# "sprint" (action 509) is short-strided and hunched, which reads as the shield-forward defensive run.
			"sprint": ["VL_defrun", 0.9, 0.0], "guard": ["VL_stance", 1.0, 0.0], "defrun": ["VL_sprint", 0.85, 0.0],
			"throw": ["VL_throw_pitch", 1.1, 0.0], "block": ["VL_block", 1.0, 0.0], "attack": ["VL_attack", 1.15, 0.0],
			"hit": ["VL_hit", 1.0, 0.0], "death": ["VL_death", 1.0, 0.0],
		},
		"shield": "ROM-EQ-004", "javelin": "ROM-EQ-005", "sword": "ROM-EQ-002", "javelins": 3, "throw_speed": 21.0,
		# Meshy's relaxed clips let the left arm hang, which turns a centre-grip parma face down: these states
		# take the guard's shield arm instead, keeping a share of their own motion (Vector4: share going from x
		# to y between z and w seconds, negative = before the clip end: death lets go of the parma).
		"carry": {"idle": 0.25, "walk": 0.2, "run": 0.2, "sprint": 0.15, "defrun": 0.1, "throw": 0.2,
			"attack": 0.6, "hit": 0.4, "death": Vector4(0.0, 1.0, 0.0, 0.5)},
		# travelling, the parma rides lower than in guard: the elbow opens this many degrees and the wrist
		# takes it back, so the board drops to the hip and stays upright
		"carry_low": {"idle": 30.0, "walk": 30.0, "run": 25.0, "sprint": 20.0},
		# the borrowed clips have no shield: the sword arm would cut through the parma, so it stays back as in
		# guard (block), swings less across (run), and winds up and recovers from guard around the strike (attack)
		"carry_right": {"block": 0.0, "run": 0.5, "defrun": 0.15,
			"attack": [Vector4(0.0, 1.0, 0.1, 0.5), Vector4(1.0, 0.0, -1.05, -0.65)]},
		# the pitch follow-through folds the torso flat, laying the parma on the ground: keep half of it after release
		"carry_spine": {},
		# the walking clips swing the right fist with the weapon across the body (blade or shaft pointing left,
		# into the parma at the hip): the forearm and wrist turn it this many degrees to point ahead
		"turn_right": {"walk": 45.0, "run": 45.0},
		# the pitch follows through like a baseball throw (torso folded flat, rear leg kicked high): after the
		# release hips, legs and spine keep x -> y of their own motion between z and w seconds past it
		"follow_through": Vector4(1.0, 0.35, -0.02, 0.1),
		# and the hips pitching over still lever the rear foot up to the knee: above x metres it rises only y of the
		# way (the thigh swings down about the hip, the knee keeps its bend), so it pushes off and trails low
		"rear_foot": Vector2(0.10, 0.25),
	},
	"heavy": {
		"glb": "roman_heavy_v2_smooth_grip.glb", "label": "Roman Heavy V2 · legionário", "x": 1.2, "turn": 6.5, "accel": 5.5,
		"clips": {
			"idle": ["Alert", 1.0, 0.0], "walk": ["walking_2_inplace", 1.0, 0.0], "run": ["Running", 0.72, 2.0],
			"sprint": ["Running", 0.86, 5.0], "guard": ["Combat_Stance", 1.0, 0.0],
			"defrun": ["lib/Cautious_Crouch_Walk_Forward_inplace", 1.0, 0.0],
			"throw": ["vl/VL_throw_pitch", 0.9, 0.0], "block": ["vl/VL_block", 0.85, 0.0],
			"attack": ["Double_Combo_Attack", 1.0, 0.0], "hit": ["vl/VL_hit", 0.85, 0.0], "death": ["Dead", 1.0, 0.0],
		},
		"shield": "ROM-EQ-001", "javelin": "ROM-EQ-003", "sword": "ROM-EQ-002", "javelins": 1, "throw_speed": 16.0,
		# the scutum hangs right in its own clips but lies flat in the borrowed ones: hold it as in the stance
		"carry": {"defrun": 0.0, "throw": 0.3, "block": 0.15, "hit": 0.1},
		"carry_right": {},
		"carry_spine": {},
		"carry_low": {},
		"turn_right": {},
	},
}
## V1.1 parma carry for the light (P toggles it with "V1", the tested V1 carry, kept for comparison).
## Per carry, where the board rides in the frame of the chest turned by follow.x of its own yaw and follow.y
## of its lean: centre "c" from the chest (Spine2) in metres (x left, y up, z forward), face turned "yaw"
## degrees from straight ahead toward the left, "tilt" degrees up, "sway" share of the clip's own hand swing,
## "elbow" the way the elbow prefers to point. A state key overrides its carry's values.
const PARMA := {
	"V1": {},
	"B": {"name": "V1.1 · ao flanco",
		"walk": {"follow": Vector2(0.25, 0.5)}, "run": {"sway": 0.5}, "sprint": {"sway": 0.35, "follow": Vector2(0.4, 0.2), "yaw": 72.0},
		# at the left flank facing out: far enough off the hip to clear the thigh's swing, the arm keeping most of its own
		"relaxed": {"c": Vector3(0.38, -0.30, 0.10), "yaw": 62.0, "tilt": 2.0, "sway": 0.8, "follow": Vector2(0.5, 0.5), "elbow": Vector3(0.3, -1.0, -0.4)},
		# in front facing the enemy, bottom rim tipped out over the leading knee
		"defensive": {"c": Vector3(0.17, -0.08, 0.44), "yaw": 5.0, "tilt": 10.0, "sway": 0.3, "follow": Vector2(0.25, 0.5), "elbow": Vector3(0.5, -1.0, -0.2)}},
}
## The throw holds the parma upright whatever the torso does (the pitch folds it forward): high and forward over the
## stepping knee through the wind-up, then "then" = [centre, yaw, tilt, from-to seconds about the release] it pulls
## down to the flank, top rim out, as the throwing arm comes over, clear of the head ducking after the release. The block raises the board straight from
## the guard's to its own (V1) held pose at "to_own" seconds, the arm solved on the way (V1's raise whipped it
## through ~45 deg of tilt); from to_own + 0.12 s on it is the V1 block exactly.
const PARMA_CARRY := {"idle": "relaxed", "walk": "relaxed", "run": "relaxed", "sprint": "relaxed", "guard": "defensive",
	"defrun": "defensive", "throw": "defensive", "block": "defensive"}
const PARMA_ACTION := {
	"throw": {"c": Vector3(0.20, -0.02, 0.45), "yaw": 10.0, "tilt": 10.0, "follow": Vector2(0.5, 0.0), "sway": 0.0,
		"then": [Vector3(0.40, -0.40, -0.02), 60.0, -8.0, Vector2(-0.3, 0.14)]},
	"block": {"to_own": 0.36},  # the clip is 0.54 s: the last 0.06 s is the V1 hold
}
const CARRY_BONES := {"carry": ["LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand"],
	"carry_right": ["RightShoulder", "RightArm", "RightForeArm", "RightHand"], "carry_spine": ["Spine", "Spine1", "Spine2"]}
const LOWER_BODY := ["Hips", "LeftUpLeg", "LeftLeg", "LeftFoot", "RightUpLeg", "RightLeg", "RightFoot"]
const LOOPS := ["idle", "walk", "run", "sprint", "guard", "defrun"]
const LOCOMOTION := ["walk", "run", "sprint", "defrun"]
const HOLD := ["block", "death"]  # one-shots that stay on their last pose
const NAMES := {"idle": "repouso", "walk": "marcha", "run": "corrida", "sprint": "sprint", "guard": "guarda",
	"defrun": "corrida defensiva", "throw": "lançamento", "block": "bloqueio", "attack": "ataque", "hit": "golpe recebido",
	"death": "morte"}
const HELP := ("1 repouso · 2 marcha · 3 corrida · 4 sprint · 5 guarda · 6 corrida defensiva\n"
	+ "7 lançar dardo · 8 bloquear · 9 ataque gládio · 0 golpe recebido · M morte · R repor\n"
	+ "F modo livre: WASD mover · Shift correr · Espaço sprint · C guarda · Q lançar · E atacar · B bloquear · X golpe · Tab unidade\n"
	+ "U equipamento · K IK dos pés · P parma V1/V1.1 · ← → ou botão direito rodar · roda zoom · F1 frente · F2 lado · F3 costas · H ajuda")


class Lean extends SkeletonModifier3D:
	## Pitches the spine forward after the clip has posed it; the neck takes it back so the head looks ahead.
	var target := 0.0
	var degrees := 0.0
	var _bones: PackedInt32Array

	func _process_modification_with_delta(delta: float) -> void:
		degrees = move_toward(degrees, target, delta * 40.0)
		var skeleton := get_skeleton()
		if skeleton == null or is_zero_approx(degrees):
			return
		if _bones.is_empty():
			for name_ in ["mixamorig_Spine", "mixamorig_Spine1", "mixamorig_Neck"]:
				_bones.append(skeleton.find_bone(name_))
		for i in _bones.size():
			var share := -1.0 if i == 2 else 0.5
			var pose := skeleton.get_bone_pose_rotation(_bones[i])
			skeleton.set_bone_pose_rotation(_bones[i], pose * Quaternion(Vector3.RIGHT, deg_to_rad(degrees * share)))


class FootPlanner extends SkeletonModifier3D:
	## Locks a foot to the floor while the animation has it planted and still in the world, and hands the
	## lock to a TwoBoneIK3D per leg. The contact is the heel or the ball, whichever is nearer the floor:
	## a running foot lands on the ball. The whole foot is shifted so that point stays put, keeping the
	## clip's roll. Releases when the clip lifts the foot or the lock is left behind.
	var legs: Array[Dictionary] = []
	var enabled := true

	func setup(skeleton: Skeleton3D, iks: Array, targets: Array, poles: Array) -> void:
		for i in 2:
			var side: String = ["Left", "Right"][i]
			var foot := skeleton.find_bone("mixamorig_%sFoot" % side)
			var toe := skeleton.find_bone("mixamorig_%sToeBase" % side)
			var rest := skeleton.get_bone_global_rest(foot)
			legs.append({"foot": foot, "toe": toe, "knee": skeleton.find_bone("mixamorig_%sLeg" % side),
				"hip": skeleton.find_bone("mixamorig_%sUpLeg" % side), "ik": iks[i], "target": targets[i],
				"pole": poles[i], "heel": rest.affine_inverse() * Vector3(rest.origin.x, 0.0, rest.origin.z),
				"ball_y": skeleton.get_bone_global_rest(toe).origin.y, "locked": false, "which": "",
				"lock": Vector3.ZERO, "last": {}, "weight": 0.0, "offset": Vector3.ZERO})

	func _process_modification_with_delta(delta: float) -> void:
		var skeleton := get_skeleton()
		var dt := maxf(delta, 1.0 / 240.0)
		var to_world := skeleton.global_transform
		var floor_y := to_world.origin.y
		for leg in legs:
			var foot := to_world * skeleton.get_bone_global_pose(leg["foot"])
			var knee := to_world * skeleton.get_bone_global_pose(leg["knee"]).origin
			var hip := to_world * skeleton.get_bone_global_pose(leg["hip"]).origin
			var points := {"heel": foot * (leg["heel"] as Vector3),
				"ball": to_world * skeleton.get_bone_global_pose(leg["toe"]).origin - Vector3(0, leg["ball_y"], 0)}
			var which := "heel" if points["heel"].y <= points["ball"].y else "ball"
			var contact: Vector3 = points[which]
			var height := contact.y - floor_y
			var last: Dictionary = leg["last"]
			var speed := INF
			if last.has(which):
				speed = Vector2(contact.x - last[which].x, contact.z - last[which].z).length() / dt
			leg["last"] = points
			if not enabled:
				leg["locked"] = false
			elif not leg["locked"] and height < 0.03 and speed < 1.5:  # a sprinting foot lands still moving
				leg["locked"] = true
				leg["which"] = which
				leg["lock"] = contact
			if leg["locked"]:
				var held: Vector3 = points[leg["which"]]
				var offset: Vector3 = leg["lock"] - held
				offset.y = 0.0
				if held.y - floor_y > 0.05 or offset.length() > 0.08:
					leg["locked"] = false
				else:
					leg["offset"] = offset
			# grip fast (a sprint contact lasts ~0.1 s), let go slowly so the lifted foot does not pop
			leg["weight"] = move_toward(leg["weight"], 1.0 if leg["locked"] else 0.0, dt / (0.04 if leg["locked"] else 0.12))
			(leg["target"] as Node3D).global_transform = Transform3D(foot.basis, foot.origin + leg["offset"])
			var bend := knee - (hip + foot.origin) * 0.5
			(leg["pole"] as Node3D).global_position = knee + (bend.normalized() if bend.length() > 0.001 else to_world.basis.z) * 0.6
			(leg["ik"] as SkeletonModifier3D).influence = leg["weight"]
			(leg["ik"] as SkeletonModifier3D).active = leg["weight"] > 0.0  # no solve when the foot is free


class ThrownJavelin extends Node3D:
	## A released javelin: ballistic flight, nose along the velocity, sticks in the ground.
	var velocity := Vector3.ZERO
	var stuck := 0.0
	var age := 0.0

	func _process(delta: float) -> void:
		if stuck > 0.0:
			stuck += delta
			if stuck > 9.0:
				queue_free()
			return
		velocity.y -= 9.8 * delta
		position += velocity * delta
		age += delta
		align(clampf(age / 0.1, 0.0, 1.0))  # leaves the hand as held, on the flight line within 0.1 s
		# the tip is ~0.77 m ahead of the grip: stop once the head is buried
		var tip := global_position + global_basis.y.normalized() * 0.77
		if velocity.y < 0.0 and tip.y <= -0.12:
			stuck = 0.001

	func align(weight := 1.0) -> void:
		var forward := velocity.normalized()
		var side := forward.cross(Vector3.UP)
		if side.length() < 0.01:
			side = Vector3.RIGHT
		side = side.normalized()
		var target := Basis(side, forward, side.cross(forward))
		global_basis = target if weight >= 1.0 else Basis(Quaternion(global_basis.orthonormalized()).slerp(Quaternion(target), weight))


class Unit extends Node3D:
	var id := ""
	var data: Dictionary
	var body: Node3D
	var skeleton: Skeleton3D
	var player: AnimationPlayer
	var lean: Lean
	var feet: FootPlanner
	var meshes: Array[Node] = []
	var state := "idle"
	var home := "idle"  # loop the one-shots return to
	var cooked := {}  # state -> {speed, contact, yaw, root, release}
	var offset := Vector3.ZERO  # root motion accumulated in comparison mode
	var speed := 0.0
	var weapon := "javelin"
	var javelins := 0
	var show_equipment := true
	var items := {}  # slot -> Node3D
	var released := false
	var _tweens: Array[Tween] = []
	var dropped := {}  # pivot -> its transform on the hand, while lying on the floor after death
	var _root_last := Vector3.ZERO
	var _hips := -1
	var _grip := {"Grip_Left": 0.0, "Grip_Right": 0.0}  # blend-shape targets, eased in _process
	## Cooked library and facts per unit type (and parma style): built by the first instance, shared by the rest.
	static var _cache := {}
	static var parma := "B"  # PARMA style the light cooks with

	func build(id_: String, data_: Dictionary) -> bool:
		id = id_
		data = data_
		var packed := load(HUMANOIDS + String(data["glb"])) as PackedScene
		if packed == null:
			push_error("Missing model: " + String(data["glb"]))
			return false
		body = packed.instantiate() as Node3D
		add_child(body)
		var skeletons := body.find_children("*", "Skeleton3D", true, false)
		var players := body.find_children("*", "AnimationPlayer", true, false)
		if skeletons.is_empty() or players.is_empty():
			push_error("%s: model has no Skeleton3D or AnimationPlayer" % data["glb"])
			return false
		skeleton = skeletons[0]
		player = players[0]
		meshes = body.find_children("*", "MeshInstance3D", true, false)
		_hips = skeleton.find_bone(HIPS)
		player.playback_default_blend_time = 0.0
		var key := id + ("/" + parma if id == "light" else "")
		if _cache.has(key):
			player.add_animation_library(&"c", _cache[key][0])
			cooked = _cache[key][1]
		else:
			if id == "heavy":  # the light plays only its own clips
				_add_library(&"lib", HEAVY_LIB, 0.892565, [])
				_add_library(&"vl", VELITE_GLB, 0.943889, ["VL_throw_pitch", "VL_block", "VL_hit"])
			_cook_all()
			_cache[key] = [player.get_animation_library(&"c"), cooked]
		lean = Lean.new()
		skeleton.add_child(lean)
		_add_feet()
		_mount_equipment()
		reset()
		return true

	func reset() -> void:
		javelins = int(data["javelins"])
		weapon = "javelin"
		offset = Vector3.ZERO
		home = "idle"
		state = "idle"
		_refresh_equipment()
		play("idle", 0.0)

	## Library clips store absolute hip positions for their own rig: scale them to this one.
	func _add_library(name_: StringName, path: String, source_hips: float, only: Array) -> void:
		var animations: Array[Animation] = []
		var names: Array[String] = []
		var resource := load(path)
		if resource is AnimationLibrary:
			for clip_: StringName in resource.get_animation_list():
				if String(clip_).ends_with("_rootpath"):
					continue  # root-path variants drive a "root" node these rigs do not have
				animations.append(resource.get_animation(clip_))
				names.append(String(clip_))
		elif resource is PackedScene:
			var scene: Node = resource.instantiate()
			var source := scene.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
			for clip_: String in only:
				animations.append(source.get_animation(clip_))
				names.append(clip_)
			scene.free()
		var ratio := skeleton.get_bone_rest(_hips).origin.y / source_hips
		var library := AnimationLibrary.new()
		for i in animations.size():
			var anim := animations[i].duplicate(true) as Animation
			var track := _hips_track(anim)
			if track >= 0:
				for key in anim.track_get_key_count(track):
					anim.track_set_key_value(track, key, anim.track_get_key_value(track, key) * ratio)
			library.add_animation(names[i], anim)
		player.add_animation_library(name_, library)

	func _hips_track(anim: Animation) -> int:
		for track in anim.get_track_count():
			if anim.track_get_type(track) == Animation.TYPE_POSITION_3D and String(anim.track_get_path(track)).ends_with(HIPS):
				return track
		return -1

	## Every state gets a cooked copy in library "c": hips drift removed (loops in place, one-shots keep it as
	## root motion applied to the unit), hips centred over the rest position, the planted ankle put at its rest
	## height, the throw trimmed to the wind-up, and per-loop facts measured (ground speed, travel yaw, phase).
	func _cook_all() -> void:
		var library := AnimationLibrary.new()
		player.add_animation_library(&"c", library)
		for state_: String in data["clips"]:
			var source: String = data["clips"][state_][0]
			if not player.has_animation(source):
				push_warning("%s: missing clip %s" % [id, source])
				continue
			var anim := player.get_animation(source).duplicate(true) as Animation
			var info := {"drift": null, "speed": 0.0, "contact": 0.0, "yaw": 0.0, "root": PackedVector3Array(), "release": -1.0}
			if state_ == "throw":
				library.add_animation(&"tmp", anim)
				var release := _peak_hand_time("c/tmp")
				if id == "light":  # the pitch's fastest hand is already the downswing: let go while it is still overhead
					release = _overhead_release("c/tmp", release)
				var aim := _release_heading("c/tmp", release)
				library.remove_animation(&"tmp")
				var start := maxf(0.0, release - 0.62)
				anim = _trim(anim, start)
				# the source is a pitch: the body stands side-on and throws to its own left; turn the whole clip so
				# the arm comes over the shoulder toward the unit's front, where the javelin flies (light only: the
				# heavy's throw stays as approved)
				if id == "light":
					_turn(anim, -aim)
				info["release"] = release - start
				info["exit"] = info["release"] + 0.6  # a skirmisher recovers fast: back to guard after the release
			anim.loop_mode = Animation.LOOP_LINEAR if state_ in LOOPS else Animation.LOOP_NONE
			_flatten_hips(anim, state_ in LOOPS, info)
			var style: Dictionary = PARMA.get(parma, {}) if id == "light" else {}
			var solved := not style.is_empty() and PARMA_CARRY.has(state_)
			for group in CARRY_BONES:
				var share: Variant = data[group].get(state_)
				if share != null and not (solved and group == "carry"):
					_carry(anim, CARRY_BONES[group], share if share is Array else [share if share is Vector4 else Vector4(share, share, 0.0, 0.0)])
			if solved:
				var spec: Dictionary = style[PARMA_CARRY[state_]].merged(style.get(state_, {}), true)
				spec.merge(PARMA_ACTION.get(state_, {}), true)
				spec["release"] = info["release"]
				_carry_parma(anim, spec, state_ in LOOPS)
			elif data["carry_low"].has(state_):
				_carry_low(anim, deg_to_rad(float(data["carry_low"][state_])))
			if data["turn_right"].has(state_):
				_turn_fist(anim, "Right", deg_to_rad(float(data["turn_right"][state_])))
			if state_ == "throw" and data.has("follow_through"):  # held from the pose it releases in
				var hold: Vector4 = data["follow_through"]
				var release: float = info["release"]
				_carry(anim, LOWER_BODY + ["Spine", "Spine1", "Spine2"], [Vector4(hold.x, hold.y, release + hold.z, release + hold.w)],
					anim.duplicate(true), release)
				_lower_foot(anim, "Right", data["rear_foot"])
				_aim_fist(anim, release)
			library.add_animation(state_, anim)
			if state_ != "death":
				_ground(anim, "c/" + state_)
			if state_ in LOOPS:
				_measure_loop("c/" + state_, info)
			cooked[state_] = info

	func _flatten_hips(anim: Animation, loop: bool, info: Dictionary) -> void:
		var track := _hips_track(anim)
		var count := anim.track_get_key_count(track) if track >= 0 else 0
		if count < 2:
			return
		var rest := skeleton.get_bone_rest(_hips).origin
		var first: Vector3 = anim.track_get_key_value(track, 0)
		var last: Vector3 = anim.track_get_key_value(track, count - 1)
		var length := maxf(anim.length, 0.001)
		var mean := Vector3.ZERO
		var values: Array[Vector3] = []
		for key in count:
			var v: Vector3 = anim.track_get_key_value(track, key)
			if loop:
				v -= Vector3(last.x - first.x, 0, last.z - first.z) * (anim.track_get_key_time(track, key) / length)
			values.append(v)
			mean += v / count
		var drift := Vector2(last.x - first.x, last.z - first.z) / length
		if loop and drift.length() > 0.5:  # a clip that travels: fallback ground speed if no clean contact
			info["drift"] = drift
		var root := PackedVector3Array()
		for key in count:
			var v := values[key]
			if loop:
				v = Vector3(v.x - mean.x + rest.x, v.y, v.z - mean.z + rest.z)
			else:
				root.append(Vector3(anim.track_get_key_time(track, key), v.x - first.x, v.z - first.z))
				v = Vector3(rest.x, v.y, rest.z)
			anim.track_set_key_value(track, key, v)
		info["root"] = root

	## Bones onto the guard pose (its first frame), keeping a share of the clip's own motion that goes from
	## x to y between z and w seconds; with several ramps the smallest share wins.
	## [from] / [at]: another pose to carry onto instead (the clip's own pose at a time, for the throw).
	func _carry(anim: Animation, bones: Array, ramps: Array, from: Animation = null, at := 0.0) -> void:
		# the guard clip as approved in V1: the actions keep their tested shield arm (block 9/10, sword clearances)
		var guard := from if from != null else player.get_animation(String(data["clips"]["guard"][0]))
		for bone: String in bones:
			var source := _rotation_track(guard, "mixamorig_" + bone)
			var track := _rotation_track(anim, "mixamorig_" + bone)
			if source < 0 or track < 0:
				continue
			var pose := guard.rotation_track_interpolate(source, at)
			var spans: Array[Vector4] = []
			for share: Vector4 in ramps:  # negative times count back from the clip end
				spans.append(Vector4(share.x, share.y, share.z + (anim.length if share.z < 0.0 else 0.0),
					share.w + (anim.length if share.w < 0.0 else 0.0)))
			for key in anim.track_get_key_count(track):
				var own: Quaternion = anim.track_get_key_value(track, key)
				var t := anim.track_get_key_time(track, key)
				var keep := 1.0
				for share: Vector4 in spans:
					keep = minf(keep, lerpf(share.x, share.y, smoothstep(share.z, share.w, t) if share.w > share.z else 0.0))
				anim.track_set_key_value(track, key, pose.slerp(own, keep))

	## The parma arm solved per key (30 Hz) onto a board placement (PARMA): the elbow sits on the two-bone circle
	## where the wrist bends least (and the elbow points its preferred way), the forearm takes half the wrist's
	## twist, and the grip roll, free on a round board, is the one with the least wrist strain, picked once.
	func _carry_parma(anim: Animation, spec: Dictionary, loop: bool) -> void:
		var ids := {}
		var rest := {}
		for n in ["Spine2", "LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand"]:
			ids[n] = skeleton.find_bone("mixamorig_" + n)
			rest[n] = skeleton.get_bone_global_rest(ids[n]).orthonormalized()
		var upper: float = (rest["LeftForeArm"].origin - rest["LeftArm"].origin).length()
		var fore: float = (rest["LeftHand"].origin - rest["LeftForeArm"].origin).length()
		var side: Dictionary = _profile()["Left"]
		var grip_inv: Transform3D = (rest["LeftHand"].affine_inverse() * Transform3D(side["shield"], side["center"])).affine_inverse()
		var up_axis: Vector3 = (rest["LeftForeArm"].origin - rest["LeftArm"].origin).normalized()
		var fore_axis: Vector3 = (rest["LeftHand"].origin - rest["LeftForeArm"].origin).normalized()
		var hinge := up_axis.cross(Vector3.BACK).normalized()  # T-pose, palm down: the elbow folds the forearm forward
		var frame_of := func(a: Vector3, b: Vector3) -> Basis:
			var c := a.cross(b).normalized()
			return Basis(a, c.cross(a), c)
		var rest_upper: Basis = frame_of.call(up_axis, hinge).inverse() * rest["LeftArm"].basis
		var rest_fore: Basis = frame_of.call(fore_axis, hinge).inverse() * rest["LeftForeArm"].basis
		var straight: Vector3 = rest["LeftHand"].basis.inverse() * fore_axis  # forearm line of a straight wrist, hand space
		var twist_axis: Vector3 = rest["LeftForeArm"].basis.inverse() * fore_axis
		var wrist_rest: Basis = rest["LeftForeArm"].basis.inverse() * rest["LeftHand"].basis
		var yaw := deg_to_rad(float(spec["yaw"]))
		var tilt := deg_to_rad(float(spec["tilt"]))
		var normal := Vector3(sin(yaw) * cos(tilt), sin(tilt), cos(yaw) * cos(tilt))
		var follow: Vector2 = spec["follow"]
		var elbow_hint: Vector3 = (spec["elbow"] as Vector3).normalized()

		# the clip as cooked so far, sampled at 30 Hz: chest, shoulder, clavicle and the clip's own hand
		var library := player.get_animation_library(&"c")
		library.add_animation(&"tmp", anim)
		player.play(&"c/tmp")
		var count := maxi(2, ceili(anim.length * 30.0) + 1)
		var samples := []
		var mean := Vector3.ZERO
		for i in count:
			var t := anim.length * i / (count - 1)
			player.seek(t, true)
			skeleton.force_update_all_bone_transforms()
			var chest := skeleton.get_bone_global_pose(ids["Spine2"]).orthonormalized()
			var turn := Quaternion(chest.basis * rest["Spine2"].basis.inverse())
			var yaw_part := Quaternion(0.0, turn.y, 0.0, turn.w).normalized()
			var lean_part := turn * yaw_part.inverse()
			var frame := Basis(Quaternion.IDENTITY.slerp(lean_part, follow.y) * Quaternion.IDENTITY.slerp(yaw_part, follow.x))
			var own := frame.inverse() * (skeleton.get_bone_global_pose(ids["LeftHand"]).origin - chest.origin)
			mean += own / count
			samples.append({"t": t, "chest": chest.origin, "frame": frame, "own": own,
				"board": skeleton.get_bone_global_pose(ids["LeftHand"]) * grip_inv.affine_inverse(),
				"shoulder": skeleton.get_bone_global_pose(ids["LeftArm"]).origin,
				"clavicle": skeleton.get_bone_global_pose(ids["LeftShoulder"]).basis.orthonormalized()})
		player.stop()
		library.remove_animation(&"tmp")

		var own_end := Transform3D()  # the clip's own board where the solve hands back to it
		if spec.has("to_own"):
			for s: Dictionary in samples:
				own_end = s["board"]
				if float(s["t"]) >= float(spec["to_own"]):
					break

		# one arm solve: [upper, forearm, hand] global bases and the strain (wrist bend + half its twist, radians)
		var solve := func(s: Dictionary, board: Basis) -> Array:
			var frame: Basis = s["frame"]
			var centre: Vector3 = spec["c"]
			var face := board
			if spec.has("then"):  # a second placement, reached over a span about the release
				var then: Array = spec["then"]
				var span: Vector2 = then[3] + Vector2.ONE * float(spec["release"])
				var w := smoothstep(span.x, span.y, float(s["t"]))
				var yaw2 := deg_to_rad(float(then[1]))
				var tilt2 := deg_to_rad(float(then[2]))
				centre = centre.lerp(then[0], w)
				face = Basis(Quaternion(normal, normal.slerp(Vector3(sin(yaw2) * cos(tilt2), sin(tilt2), cos(yaw2) * cos(tilt2)), w))) * board
			var target := Transform3D(frame * face, s["chest"] + frame * (centre
				+ (float(spec["sway"]) * ((s["own"] as Vector3) - mean) if loop else Vector3.ZERO)))
			if spec.has("to_own"):  # on to the clip's own board
				var w := 1.0 - pow(1.0 - clampf(float(s["t"]) / float(spec["to_own"]), 0.0, 1.0), 2.0)  # quick out, settles
				target = Transform3D(Basis(Quaternion(target.basis.orthonormalized()).slerp(Quaternion(own_end.basis.orthonormalized()), w)),
					target.origin.lerp(own_end.origin, w))
			var hand: Transform3D = target * grip_inv
			var shoulder: Vector3 = s["shoulder"]
			var reach := hand.origin - shoulder
			var length := clampf(reach.length(), absf(upper - fore) + 0.01, upper + fore - 0.005)
			var axis := reach.normalized()
			hand.origin = shoulder + axis * length  # out of reach: the board comes in along the arm
			var along := (upper * upper - fore * fore + length * length) / (2.0 * length)
			var radius := sqrt(maxf(upper * upper - along * along, 0.0))
			var u := axis.cross(Vector3.UP if absf(axis.y) < 0.95 else Vector3.RIGHT).normalized()
			var v := axis.cross(u)
			var wants: Vector3 = hand.basis.orthonormalized() * straight
			var best := -INF
			var elbow := Vector3.ZERO
			for k in 72:
				var e := shoulder + axis * along + (u * cos(TAU * k / 72.0) + v * sin(TAU * k / 72.0)) * radius
				var score := (hand.origin - e).normalized().dot(wants) + 0.35 * (e - shoulder).normalized().dot(frame * elbow_hint)
				if score > best:
					best = score
					elbow = e
			var du := (elbow - shoulder).normalized()
			var df := (hand.origin - elbow).normalized()
			var bend := du.cross(df)
			var h := bend.normalized() if bend.length() > 0.01 else (frame * hinge)
			var upper_b: Basis = frame_of.call(du, h) * rest_upper
			var fore_b: Basis = frame_of.call(df, h) * rest_fore
			var hand_b := hand.basis.orthonormalized()
			var off := Quaternion(fore_b.inverse() * hand_b * wrist_rest.inverse())  # wrist deviation, forearm space
			var proj := twist_axis * Vector3(off.x, off.y, off.z).dot(twist_axis)  # swing-twist split about the forearm
			var twist := Quaternion(proj.x, proj.y, proj.z, off.w).normalized()
			var angle := twist.get_angle() * signf(Vector3(twist.x, twist.y, twist.z).dot(twist_axis))
			fore_b = Basis(df, angle * 0.5) * fore_b
			return [upper_b, fore_b, hand_b, df.angle_to(wants) + absf(angle) * 0.25]

		# grip roll: the bar's turn about the board's face, the least strain on the first frame
		var roll_best := INF
		var board := Basis()
		for k in 36:
			var x := normal.cross(Vector3.UP).normalized().rotated(normal, TAU * k / 36.0)
			var candidate := Basis(x, normal.cross(x), normal)
			var strain: float = solve.call(samples[0], candidate)[3]
			if strain < roll_best:
				roll_best = strain
				board = candidate

		var tracks := {}
		var original := {}
		for n in ["LeftArm", "LeftForeArm", "LeftHand"]:
			tracks[n] = _rotation_track(anim, "mixamorig_" + n)
			if tracks[n] < 0:
				return
			var own_keys := []
			for s: Dictionary in samples:
				own_keys.append(anim.rotation_track_interpolate(tracks[n], s["t"]))
			original[n] = own_keys
			for key in range(anim.track_get_key_count(tracks[n]) - 1, -1, -1):
				anim.track_remove_key(tracks[n], key)
		var handover := float(spec.get("to_own", INF))
		for i in samples.size():
			var s: Dictionary = samples[i]
			var arm: Array = solve.call(s, board)
			var parents: Array = [s["clavicle"], arm[0], arm[1]]
			var names := ["LeftArm", "LeftForeArm", "LeftHand"]
			var back := smoothstep(handover, handover + 0.12, float(s["t"])) if handover != INF else 0.0  # into the clip's own arm
			for j in 3:
				var q := Quaternion((parents[j] as Basis).inverse() * (arm[j] as Basis)).normalized()
				anim.rotation_track_insert_key(tracks[names[j]], s["t"], q.slerp(original[names[j]][i], back))

	## Turn a fist about the forearm's long axis (half in the forearm, half at the wrist), weapon and all.
	func _turn_fist(anim: Animation, side: String, angle: float) -> void:
		var fore := skeleton.get_bone_global_rest(skeleton.find_bone("mixamorig_%sForeArm" % side))
		var hand := skeleton.get_bone_global_rest(skeleton.find_bone("mixamorig_%sHand" % side))
		var axis := (hand.origin - fore.origin).normalized()
		for pair in [["ForeArm", fore], ["Hand", hand]]:
			var track := _rotation_track(anim, "mixamorig_%s%s" % [side, pair[0]])
			if track < 0:
				continue
			var local_axis: Vector3 = ((pair[1] as Transform3D).basis.orthonormalized().inverse() * axis).normalized()
			var turn := Quaternion(local_axis, angle * 0.5)
			for key in anim.track_get_key_count(track):
				anim.track_set_key_value(track, key, (anim.track_get_key_value(track, key) as Quaternion) * turn)

	## Soft cap on a foot's height above its rest: past cap.x it rises only cap.y as much, the whole leg swung
	## down about the hip (knee and ankle keep their bend). Resamples the thigh's rotation at 30 Hz.
	func _lower_foot(anim: Animation, side: String, cap: Vector2) -> void:
		var thigh := skeleton.find_bone("mixamorig_%sUpLeg" % side)
		var foot := skeleton.find_bone("mixamorig_%sFoot" % side)
		var parent := skeleton.get_bone_parent(thigh)
		var rest_y := skeleton.get_bone_global_rest(foot).origin.y
		var track := _rotation_track(anim, "mixamorig_%sUpLeg" % side)
		if track < 0:
			return
		var library := player.get_animation_library(&"c")
		library.add_animation(&"tmp", anim)
		player.play(&"c/tmp")
		var keys := []
		var count := maxi(2, ceili(anim.length * 30.0) + 1)
		for i in count:
			var t := anim.length * i / (count - 1)
			player.seek(t, true)
			skeleton.force_update_all_bone_transforms()
			var hip := skeleton.get_bone_global_pose(thigh)
			var leg := skeleton.get_bone_global_pose(foot).origin - hip.origin
			var height := hip.origin.y + leg.y - rest_y
			var turn := Basis()
			if height > cap.x and leg.cross(Vector3.DOWN).length() > 0.001:
				var want := clampf((rest_y + cap.x + (height - cap.x) * cap.y - hip.origin.y) / leg.length(), -1.0, 1.0)
				turn = Basis(leg.cross(Vector3.DOWN).normalized(), leg.angle_to(Vector3.DOWN) - acos(-want))
			var up := skeleton.get_bone_global_pose(parent).basis.orthonormalized()
			keys.append([t, Quaternion(up.inverse() * turn * hip.basis.orthonormalized()).normalized()])
		player.stop()
		library.remove_animation(&"tmp")
		for key in range(anim.track_get_key_count(track) - 1, -1, -1):
			anim.track_remove_key(track, key)
		for key: Array in keys:
			anim.rotation_track_insert_key(track, key[0], key[1])

	## The pitch grips a ball: the javelin across the fist points sideways and would snap round as it leaves the
	## hand. Through the wind-up the forearm turns the fist (up to 75 deg, half at the wrist) so the shaft lines up
	## with the flight (the unit's front, 15 deg up), and turns back once it is gone.
	func _aim_fist(anim: Animation, release: float) -> void:
		var fore_id := skeleton.find_bone("mixamorig_RightForeArm")
		var hand_id := skeleton.find_bone("mixamorig_RightHand")
		var hand_rest := skeleton.get_bone_global_rest(hand_id).basis.orthonormalized()
		var flight := Vector3(0.0, 5.5, 21.0).normalized()
		var library := player.get_animation_library(&"c")
		library.add_animation(&"tmp", anim)
		player.play(&"c/tmp")
		var times := PackedFloat32Array()
		var angles := PackedFloat32Array()
		var count := maxi(2, ceili(anim.length * 30.0) + 1)
		for i in count:
			var t := anim.length * i / (count - 1)
			player.seek(t, true)
			skeleton.force_update_all_bone_transforms()
			var hand := skeleton.get_bone_global_pose(hand_id)
			var axis := (hand.origin - skeleton.get_bone_global_pose(fore_id).origin).normalized()
			var tip := hand.basis.orthonormalized() * (hand_rest.inverse() * Vector3.BACK)  # the weapon's +Y at rest is +Z
			var a := tip - axis * tip.dot(axis)
			var b := flight - axis * flight.dot(axis)
			var weight := smoothstep(release - 0.45, release - 0.2, t) * (1.0 - smoothstep(release + 0.05, release + 0.35, t))
			times.append(t)
			angles.append(clampf(atan2(axis.dot(a.cross(b)), a.dot(b)), -deg_to_rad(75.0), deg_to_rad(75.0)) * weight)
		player.stop()
		library.remove_animation(&"tmp")
		var fore_rest := skeleton.get_bone_global_rest(fore_id)
		var along := (skeleton.get_bone_global_rest(hand_id).origin - fore_rest.origin).normalized()
		for pair in [["RightForeArm", fore_rest.basis.orthonormalized()], ["RightHand", hand_rest]]:
			var track := _rotation_track(anim, "mixamorig_" + pair[0])
			if track < 0:
				continue
			var local_axis: Vector3 = ((pair[1] as Basis).inverse() * along).normalized()
			for key in anim.track_get_key_count(track):
				var t := anim.track_get_key_time(track, key)
				var i := clampi(times.bsearch(t), 1, count - 1)
				var angle := lerpf(angles[i - 1], angles[i], clampf((t - times[i - 1]) / maxf(times[i] - times[i - 1], 0.001), 0.0, 1.0))
				anim.track_set_key_value(track, key, (anim.track_get_key_value(track, key) as Quaternion) * Quaternion(local_axis, angle * 0.5))

	## Lower the carried shield: open the left elbow by [angle] about its hinge (guard pose) and turn the wrist
	## back by the same amount, so the board keeps its orientation and only drops.
	func _carry_low(anim: Animation, angle: float) -> void:
		var guard := String(data["clips"]["guard"][0])
		player.play(guard)
		player.seek(0.0, true)
		skeleton.force_update_all_bone_transforms()
		var pose := func(name_: String) -> Basis:
			return skeleton.get_bone_global_pose(skeleton.find_bone("mixamorig_" + name_)).basis.orthonormalized()
		var bone := func(name_: String) -> Vector3:
			return skeleton.get_bone_global_pose(skeleton.find_bone("mixamorig_" + name_)).origin
		var upper: Vector3 = bone.call("LeftForeArm") - bone.call("LeftArm")
		var fore: Vector3 = bone.call("LeftHand") - bone.call("LeftForeArm")
		var hinge := upper.cross(fore).normalized()
		player.stop()
		if hinge.length() < 0.5:
			return
		var turn := Basis(hinge, -angle)  # toward the upper arm: the elbow opens
		var arm: Basis = pose.call("LeftArm")
		var forearm: Basis = pose.call("LeftForeArm")
		# local' = parent^-1 * R * parent * local (forearm), and its inverse on the hand keeps the hand's world turn
		var fore_fix := Quaternion(arm.inverse() * turn * arm)
		var hand_fix := Quaternion(forearm.inverse() * turn.inverse() * forearm)
		for pair in [["LeftForeArm", fore_fix], ["LeftHand", hand_fix]]:
			var track := _rotation_track(anim, "mixamorig_" + pair[0])
			if track < 0:
				continue
			for key in anim.track_get_key_count(track):
				anim.track_set_key_value(track, key, (pair[1] as Quaternion) * (anim.track_get_key_value(track, key) as Quaternion))

	func _rotation_track(anim: Animation, bone: String) -> int:
		for track in anim.get_track_count():
			if anim.track_get_type(track) == Animation.TYPE_ROTATION_3D and String(anim.track_get_path(track)).ends_with(":" + bone):
				return track
		return -1

	func _sample(clip_: String, steps: int, bones: Array[int]) -> Array:
		var anim := player.get_animation(clip_)
		player.play(clip_)
		var out := []
		for i in steps + 1:
			var t := anim.length * i / steps
			player.seek(t, true)
			skeleton.force_update_all_bone_transforms()
			var row := [t]
			for bone in bones:
				row.append(skeleton.get_bone_global_pose(bone).origin)
			out.append(row)
		player.stop()
		return out

	func _peak_hand_time(clip_: String) -> float:
		var hand: Array[int] = [skeleton.find_bone("mixamorig_RightHand")]
		var rows := _sample(clip_, 120, hand)
		var best := 0.0
		var at := 0.0
		for i in range(1, rows.size()):
			var v: float = (rows[i][1] - rows[i - 1][1]).length() / (rows[i][0] - rows[i - 1][0])
			if v > best:
				best = v
				at = rows[i][0]
		return at

	## Fastest horizontal travel of the throwing hand while it is above the shoulders, in the 0.4 s before [peak].
	func _overhead_release(clip_: String, peak: float) -> float:
		var hand := skeleton.find_bone("mixamorig_RightHand")
		var shoulder := skeleton.get_bone_global_rest(skeleton.find_bone("mixamorig_RightArm")).origin.y
		player.play(clip_)
		var best := 0.0
		var at := peak
		var last := Vector3.INF
		for i in 41:
			var t := maxf(peak - 0.4 + i * 0.01, 0.0)
			player.seek(t, true)
			skeleton.force_update_all_bone_transforms()
			var p := skeleton.get_bone_global_pose(hand).origin
			if last != Vector3.INF and p.y > shoulder + 0.15:
				var v := Vector2(p.x - last.x, p.z - last.z).length() / 0.01
				if v > best:
					best = v
					at = t
			last = p
		player.stop()
		return at

	## Heading (radians from +Z toward +X) the throwing hand travels at the release.
	func _release_heading(clip_: String, release: float) -> float:
		var hand := skeleton.find_bone("mixamorig_RightHand")
		player.play(clip_)
		var at := []
		for t in [release - 0.05, release]:
			player.seek(maxf(t, 0.0), true)
			skeleton.force_update_all_bone_transforms()
			at.append(skeleton.get_bone_global_pose(hand).origin)
		player.stop()
		var v: Vector3 = at[1] - at[0]
		return atan2(v.x, v.z)

	## Turn a clip about the vertical through the rest hips: hips rotation and its horizontal travel.
	func _turn(anim: Animation, angle: float) -> void:
		var turn := Quaternion(Vector3.UP, angle)
		var pivot := skeleton.get_bone_rest(_hips).origin
		for track in anim.get_track_count():
			if not String(anim.track_get_path(track)).ends_with(HIPS):
				continue
			for key in anim.track_get_key_count(track):
				var value: Variant = anim.track_get_key_value(track, key)
				match anim.track_get_type(track):
					Animation.TYPE_ROTATION_3D:
						anim.track_set_key_value(track, key, turn * (value as Quaternion))
					Animation.TYPE_POSITION_3D:
						var p := value as Vector3
						var flat := turn * Vector3(p.x - pivot.x, 0.0, p.z - pivot.z)
						anim.track_set_key_value(track, key, Vector3(pivot.x + flat.x, p.y, pivot.z + flat.z))

	func _trim(anim: Animation, start: float) -> Animation:
		var out := Animation.new()
		out.length = anim.length - start
		for track in anim.get_track_count():
			var type := anim.track_get_type(track)
			var index := out.add_track(type)
			out.track_set_path(index, anim.track_get_path(track))
			out.track_set_interpolation_type(index, anim.track_get_interpolation_type(track))
			match type:
				Animation.TYPE_POSITION_3D: out.position_track_insert_key(index, 0.0, anim.position_track_interpolate(track, start))
				Animation.TYPE_ROTATION_3D: out.rotation_track_insert_key(index, 0.0, anim.rotation_track_interpolate(track, start))
				Animation.TYPE_SCALE_3D: out.scale_track_insert_key(index, 0.0, anim.scale_track_interpolate(track, start))
				Animation.TYPE_BLEND_SHAPE: out.blend_shape_track_insert_key(index, 0.0, anim.blend_shape_track_interpolate(track, start))
			for key in anim.track_get_key_count(track):
				var t := anim.track_get_key_time(track, key)
				if t > start + 0.0001:
					out.track_insert_key(index, t - start, anim.track_get_key_value(track, key))
		return out

	## Put the lowest ankle of the clip at the rest ankle height, so planted feet neither float nor sink.
	func _ground(anim: Animation, clip_: String) -> void:
		var feet_: Array[int] = [skeleton.find_bone("mixamorig_LeftFoot"), skeleton.find_bone("mixamorig_RightFoot")]
		var rows := _sample(clip_, 48, feet_)
		var low := INF
		for row in rows:
			low = minf(low, minf(row[1].y, row[2].y))
		var lift := skeleton.get_bone_global_rest(feet_[0]).origin.y - low
		var track := _hips_track(anim)
		if track < 0 or absf(lift) < 0.002:
			return
		for key in anim.track_get_key_count(track):
			anim.track_set_key_value(track, key, anim.track_get_key_value(track, key) + Vector3(0, lift, 0))

	## Ground speed and direction of a looping gait from the planted foot, and the phase where the left foot
	## is lowest (to keep the stride in step when switching gaits).
	func _measure_loop(clip_: String, info: Dictionary) -> void:
		var names := ["LeftFoot", "LeftToeBase", "RightFoot", "RightToeBase"]
		var bones: Array[int] = []
		var rest_y: Array[float] = []
		for n in names:
			bones.append(skeleton.find_bone("mixamorig_" + n))
			rest_y.append(skeleton.get_bone_global_rest(bones[-1]).origin.y)
		var rows := _sample(clip_, 90, bones)
		var length: float = rows[-1][0]
		var xs: Array[float] = []
		var zs: Array[float] = []
		var lowest := INF
		var planted := [false, false]
		for i in rows.size():
			if rows[i][1].y < lowest:
				lowest = rows[i][1].y
				info["contact"] = rows[i][0] / maxf(length, 0.001)
			# a foot is planted while its heel or ball is within 1 cm of rest (above that it is still landing or rolling off)
			for side in 2:
				var height := minf(rows[i][side * 2 + 1].y - rest_y[side * 2], rows[i][side * 2 + 2].y - rest_y[side * 2 + 1])
				if height < 0.01 and planted[side] and i > 0:
					var v: Vector3 = (rows[i][side * 2 + 2] - rows[i - 1][side * 2 + 2]) / (rows[i][0] - rows[i - 1][0])
					xs.append(v.x)
					zs.append(v.z)
				planted[side] = height < 0.01
		if xs.is_empty():
			if info["drift"] != null:  # no clean contact: fall back on the clip's own root speed
				info["speed"] = (info["drift"] as Vector2).length()
				info["yaw"] = atan2(info["drift"].x, info["drift"].y)
			return
		xs.sort()
		zs.sort()
		var travel := -Vector2(xs[xs.size() / 2], zs[zs.size() / 2])  # the body moves against the planted foot
		if travel.length() > 0.3:
			info["speed"] = travel.length()
			info["yaw"] = atan2(travel.x, travel.y)

	func _add_feet() -> void:
		var iks: Array = []
		var targets: Array = []
		var poles: Array = []
		feet = FootPlanner.new()
		skeleton.add_child(feet)
		for side in ["Left", "Right"]:
			var target := Marker3D.new()
			var pole := Marker3D.new()
			target.top_level = true
			pole.top_level = true
			add_child(target)
			add_child(pole)
			var ik := TwoBoneIK3D.new()
			ik.setting_count = 1
			ik.set_root_bone_name(0, "mixamorig_%sUpLeg" % side)
			ik.set_middle_bone_name(0, "mixamorig_%sLeg" % side)
			ik.set_end_bone_name(0, "mixamorig_%sFoot" % side)
			skeleton.add_child(ik)
			ik.set_target_node(0, ik.get_path_to(target))
			ik.set_pole_node(0, ik.get_path_to(pole))
			ik.influence = 0.0
			iks.append(ik)
			targets.append(target)
			poles.append(pole)
		feet.setup(skeleton, iks, targets, poles)

	# ---- equipment ------------------------------------------------------------------------------------------
	func _mount_equipment() -> void:
		var profile := _profile()
		items["shield"] = _attach(data["shield"], "Left", profile)
		items["javelin"] = _attach(data["javelin"], "Right", profile)
		items["sword"] = _attach(data["sword"], "Right", profile)
		var spares: Array = []
		if id == "light" and items["shield"] != null:
			for i in int(data["javelins"]) - 1:
				var spare := _item(data["javelin"])
				if spare == null:
					continue
				# behind the parma board, along its grip bar, tips forward; z clears the dished back (-0.05 at the rim)
				# and the iron edge binding (-0.058), so the shafts never cut through the rim; +5 cm toward the board top
				# keeps them off the helmet when the head tucks in (sprint, defrun, attack: see test_roman_light.gd)
				spare.transform = Transform3D(Basis(Vector3(0, -1, 0), Vector3(-1, 0, 0), Vector3(0, 0, -1)),
					Vector3(0.0, 0.05 + 0.03 * (i - 0.5), -0.072))
				(items["shield"] as Node3D).add_child(spare)
				spares.append(spare)
		items["spares"] = spares

	func _profile() -> Dictionary:
		if id == "heavy":
			var file := FileAccess.open(LOCAL + "attachment-profiles.json", FileAccess.READ)
			var json: Variant = JSON.parse_string(file.get_as_text()) if file else null
			if json is Dictionary:
				var equipment: Dictionary = json["profiles"]["mixamo28_grip"]["equipment"]
				equipment["ROM-EQ-003"] = equipment.get("ROM-EQ-002", {})  # the pilum shares the sword grip
				return equipment
			push_error("heavy: attachment-profiles.json missing or unreadable; equipment sockets fall back to the hand origin")
			return {}
		# Velite: handle lines of the procedural fist (build_velite_grip_curl.py), model space, axis across the fist.
		return {
			"Left": {"center": Vector3(0.7214, 1.2632, -0.0136),
				"weapon": Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0)),
				"shield": Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0))},
			"Right": {"center": Vector3(-0.7255, 1.2498, -0.0196),
				"weapon": Basis(Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)),
				"shield": Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0))},
		}

	func _item(asset: String) -> Node3D:
		for file in ResourceLoader.list_directory(EQUIPMENT + asset):  # works in the exported pack as well
			if file.ends_with(".glb"):
				var packed := load(EQUIPMENT + asset + "/" + file) as PackedScene
				return packed.instantiate() as Node3D if packed else null
		return null

	func _attach(asset: String, side: String, profile: Dictionary) -> Node3D:
		var item := _item(asset)
		if item == null:
			push_warning("%s: missing equipment %s" % [id, asset])
			return null
		var bone := skeleton.find_bone("mixamorig_%sHand" % side)
		var attachment := BoneAttachment3D.new()
		attachment.bone_idx = bone
		skeleton.add_child(attachment)
		var pivot := Node3D.new()
		attachment.add_child(pivot)
		pivot.add_child(item)
		if id == "heavy":
			var socket: Dictionary = profile.get(asset, {})
			var t: Array = socket.get("translation_m", [0, 0, 0])
			var r: Array = socket.get("rotation_deg_xyz", [0, 0, 0])
			var basis := Basis.from_euler(Vector3(deg_to_rad(r[0]), deg_to_rad(r[1]), deg_to_rad(r[2])))
			if asset != data["shield"]:
				basis *= Basis(Vector3.RIGHT, PI / 2.0)  # manifest tip +Y onto the profile's +Z
			pivot.transform = Transform3D(basis, Vector3(t[0], t[1], t[2]))
		else:
			var hand: Dictionary = profile[side]
			var kind := "shield" if asset == data["shield"] else "weapon"
			pivot.transform = skeleton.get_bone_global_rest(bone).affine_inverse() * Transform3D(hand[kind], hand["center"])
		return pivot

	func _refresh_equipment() -> void:
		var right := ""
		if show_equipment and not (weapon == "javelin" and (released or javelins <= 0)):
			right = weapon
		for slot in ["javelin", "sword"]:
			if items.get(slot) != null:
				(items[slot] as Node3D).visible = slot == right
		if items.get("shield") != null:
			(items["shield"] as Node3D).visible = show_equipment
		var spares: Array = items.get("spares", [])
		for i in spares.size():
			(spares[i] as Node3D).visible = i < javelins - (1 if weapon == "javelin" else 0)  # sword drawn: all on the parma
		_grip["Grip_Left"] = 1.0 if show_equipment else 0.0
		_grip["Grip_Right"] = 0.0 if right.is_empty() else 1.0

	## The fists close and open over ~0.08 s instead of in one frame (javelin release, weapon change).
	func _process(delta: float) -> void:
		for mesh: MeshInstance3D in meshes:
			for name_: String in _grip:
				var index := mesh.find_blend_shape_by_name(name_)
				if index >= 0:
					mesh.set_blend_shape_value(index, move_toward(mesh.get_blend_shape_value(index), _grip[name_], delta / 0.08))

	# ---- states ---------------------------------------------------------------------------------------------
	func can(state_: String) -> bool:
		return cooked.has(state_) and not (state == "death" and state_ != "idle")

	func play(state_: String, blend := -1.0) -> void:
		if not cooked.has(state_):
			return
		if state_ == "throw":
			if javelins <= 0:
				return
			weapon = "javelin"
		elif state_ == "attack" or (weapon == "javelin" and javelins <= 0):
			weapon = "sword"  # also after a last throw cut short past its release
		if state_ in ["idle", "guard"]:
			home = state_
		elif state_ in LOCOMOTION:
			home = "guard" if state_ == "defrun" else "idle"
		var previous := state
		var previous_time := player.current_animation_position if player.is_playing() else 0.0
		var previous_length := player.current_animation_length if player.is_playing() else 1.0
		state = state_
		released = false
		if state_ != "death":
			_pick_up()
		_refresh_equipment()
		var entry: Array = data["clips"][state_]
		player.play("c/" + state_, _blend(previous, state_) if blend < 0.0 else blend, entry[1])
		if previous in LOCOMOTION and state_ in LOCOMOTION and previous != state_:
			var phase := previous_time / maxf(previous_length, 0.001) - float(cooked[previous]["contact"])
			player.seek(fposmod(phase + float(cooked[state_]["contact"]), 1.0) * player.current_animation_length)
		_root_last = Vector3.ZERO
		lean.target = entry[2]

	func _blend(from: String, to: String) -> float:
		if to == "hit":
			return 0.08
		if to == "death":
			return 0.12
		if to == "attack" and id == "light" and from in ["idle", "walk", "run", "sprint"]:
			return 0.25  # the parma comes from the flank to the guard's place
		if to in ["attack", "throw", "block"]:
			return 0.16
		if from in ["attack", "throw", "hit", "block"]:
			return 0.35
		return 0.3

	func clip() -> String:
		return String(data["clips"].get(state, [""])[0])

	func ground_speed(state_: String) -> float:
		return float(cooked.get(state_, {}).get("speed", 0.0)) * float(data["clips"].get(state_, [0, 1.0])[1])

	func travel_yaw() -> float:
		return float(cooked.get(state, {}).get("yaw", 0.0)) if state in LOCOMOTION else 0.0

	## One-shot bookkeeping: root motion, javelin release, and the return to the home loop before the end.
	## Returns [root motion of this frame in unit space, held javelin pivot to launch or null].
	func tick() -> Array:
		var moved := Vector3.ZERO
		var launch: Node3D = null
		if state in LOOPS or not cooked.has(state):
			return [moved, launch]
		var info: Dictionary = cooked[state]
		var t := player.current_animation_position
		var root: PackedVector3Array = info["root"]
		if not root.is_empty():
			var at := _root_at(root, t)
			moved = body.basis * (at - _root_last)
			_root_last = at
		if state == "throw" and not released and t >= float(info["release"]):
			released = true
			launch = items.get("javelin")
			javelins -= 1
			_refresh_equipment()
		if state == "death" and dropped.is_empty() and t >= 0.45:  # the carry ramp has let go by then
			_drop()
		if not state in HOLD and t >= float(info.get("exit", player.current_animation_length - 0.32 * player.get_playing_speed())):
			if state == "throw" and javelins <= 0:
				weapon = "sword"
			play(home)
		return [moved, launch]

	## The hands let go while falling: shield and weapon tumble onto the floor and lie flat.
	func _drop() -> void:
		for slot in ["shield", "javelin", "sword"]:
			var pivot: Node3D = items.get(slot)
			if pivot == null or not pivot.visible:
				continue
			dropped[pivot] = pivot.transform
			var from := pivot.global_transform
			pivot.top_level = true
			pivot.global_transform = from
			var flat := func(v: Vector3) -> Vector3:
				v.y = 0.0
				return v.normalized() if v.length() > 0.01 else Vector3.RIGHT
			var basis: Basis
			var height := 0.025
			if slot == "shield":  # face up, lying on its rim
				var x: Vector3 = flat.call(from.basis.x)
				basis = Basis(x, Vector3.UP.cross(x), Vector3.UP)
				height = 0.1
			else:  # blade or shaft flat along its own heading
				var y: Vector3 = flat.call(from.basis.y)
				basis = Basis(y.cross(Vector3.UP), y, Vector3.UP)
			var to := Transform3D(basis, Vector3(from.origin.x, global_position.y + height, from.origin.z))
			var tween := create_tween()
			_tweens.append(tween)
			tween.finished.connect(func() -> void: _tweens.erase(tween))
			tween.tween_method(func(w: float) -> void: pivot.global_transform = from.interpolate_with(to, w),
				0.0, 1.0, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

	func _pick_up() -> void:
		for tween: Tween in _tweens:
			tween.kill()
		_tweens.clear()
		for pivot: Node3D in dropped:
			pivot.top_level = false
			pivot.transform = dropped[pivot]
		dropped.clear()

	func _root_at(root: PackedVector3Array, t: float) -> Vector3:
		var previous := root[0]
		for key in root:
			if key.x >= t:
				var w := clampf((t - previous.x) / maxf(key.x - previous.x, 0.0001), 0.0, 1.0)
				return Vector3(lerpf(previous.y, key.y, w), 0, lerpf(previous.z, key.z, w))
			previous = key
		return Vector3(root[-1].y, 0, root[-1].z)


var units: Array[Unit] = []
var camera: Camera3D
var hud: Label
var help: Label
var free_mode := false
var driven := 0
var orbit := 0.6
var distance := 4.6
var state := "idle"
var capturing := false
var guard_mode := false
var _drag := false


func _ready() -> void:
	_stage()
	for id: String in ["light", "heavy"]:
		var unit := Unit.new()
		add_child(unit)
		if not unit.build(id, UNITS[id]):
			continue
		units.append(unit)
	_ready_report()


## Rebuild the light with another PARMA style (cooked once per style, then cached).
func restyle(style: String) -> void:
	if not PARMA.has(style) or units.is_empty() or units[0].id != "light":
		return
	Unit.parma = style
	var old: Unit = units[0]
	var unit := Unit.new()
	add_child(unit)
	if not unit.build("light", UNITS["light"]):
		unit.queue_free()
		return
	units[0] = unit
	old.queue_free()
	reset_units()


func _ready_report() -> void:
	for unit in units:
		print("ROMAN-LIGHT %s ground speed: walk %.2f run %.2f sprint %.2f defrun %.2f m/s (defrun yaw %.0f°)" % [unit.id,
			unit.ground_speed("walk"), unit.ground_speed("run"), unit.ground_speed("sprint"), unit.ground_speed("defrun"),
			rad_to_deg(float(unit.cooked.get("defrun", {}).get("yaw", 0.0)))])


func _stage() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.45, 0.58, 0.75)
	sky_material.ground_bottom_color = Color(0.28, 0.25, 0.2)
	sky.sky_material = sky_material
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ssao_enabled = true
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-48), deg_to_rad(-35), 0)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	ground.mesh = plane
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.42, 0.40, 0.34)
	material.roughness = 0.95
	material.uv1_scale = Vector3(80, 80, 1)
	material.albedo_texture = _grid()
	ground.material_override = material
	add_child(ground)
	camera = Camera3D.new()
	camera.fov = 35
	add_child(camera)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(16, 12)
	hud.add_theme_font_size_override("font_size", 18)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	hud.add_theme_constant_override("outline_size", 6)
	layer.add_child(hud)
	help = Label.new()
	help.text = HELP + "
" + Build.label()
	help.add_theme_font_size_override("font_size", 15)
	help.add_theme_color_override("font_outline_color", Color.BLACK)
	help.add_theme_constant_override("outline_size", 5)
	help.anchor_top = 1.0
	help.anchor_bottom = 1.0
	help.position = Vector2(16, -122)
	layer.add_child(help)


## A one-metre grid, so stride and speed read against the floor.
func _grid() -> ImageTexture:
	var image := Image.create(64, 64, true, Image.FORMAT_RGB8)
	image.fill(Color(0.5, 0.48, 0.42))
	for i in 64:
		for t in 2:
			image.set_pixel(i, t, Color(0.33, 0.31, 0.27))
			image.set_pixel(t, i, Color(0.33, 0.31, 0.27))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func set_state(state_: String) -> void:
	state = state_
	for unit in units:
		if unit.can(state_):
			if state_ in LOOPS:
				unit.offset = Vector3.ZERO  # back to its slot after a one-shot's root motion
			unit.play(state_)


func reset_units() -> void:
	for unit in units:
		unit.reset()
		unit.position = Vector3(UNITS[unit.id]["x"], 0, 0)
		unit.rotation.y = 0.0
		unit.speed = 0.0
	state = "idle"


func _unhandled_input(event: InputEvent) -> void:
	if capturing:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var keys := {KEY_1: "idle", KEY_2: "walk", KEY_3: "run", KEY_4: "sprint", KEY_5: "guard", KEY_6: "defrun",
			KEY_7: "throw", KEY_8: "block", KEY_9: "attack", KEY_0: "hit", KEY_M: "death"}
		if keys.has(event.physical_keycode) and not free_mode:
			set_state(keys[event.physical_keycode])
			return
		match event.physical_keycode:
			KEY_R: reset_units()
			KEY_F:
				free_mode = not free_mode
				reset_units()
			KEY_TAB: driven = (driven + 1) % maxi(units.size(), 1)
			KEY_U:
				for unit in units:
					unit.show_equipment = not unit.show_equipment
					unit._refresh_equipment()
			KEY_K:
				for unit in units:
					unit.feet.enabled = not unit.feet.enabled
			KEY_C: guard_mode = not guard_mode
			KEY_P:
				var styles := PARMA.keys()
				restyle(styles[(styles.find(Unit.parma) + 1) % styles.size()])
			KEY_Q: act("throw")
			KEY_E: act("attack")
			KEY_X: act("hit")
			KEY_B: act("block")
			KEY_F1: orbit = 0.0
			KEY_F2: orbit = PI * 0.5
			KEY_F3: orbit = PI
			KEY_H: help.visible = not help.visible
	elif event is InputEventKey and not event.pressed and event.physical_keycode == KEY_B and free_mode:
		var unit := units[driven]
		if unit.state == "block":
			unit.play(unit.home)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_drag = event.pressed
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			distance = maxf(1.6, distance * 0.9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			distance = minf(14.0, distance * 1.1)
	elif event is InputEventMouseMotion and _drag:
		orbit -= event.relative.x * 0.008


func act(state_: String) -> void:
	if free_mode and not units.is_empty() and units[driven].can(state_):
		units[driven].play(state_)


func _process(delta: float) -> void:
	if not capturing and free_mode and not units.is_empty():
		drive(units[driven], delta, _keys())
	if not capturing:
		orbit += (float(Input.is_physical_key_pressed(KEY_LEFT)) - float(Input.is_physical_key_pressed(KEY_RIGHT))) * delta * 1.6
	for unit in units:
		var result := unit.tick()
		var moved: Vector3 = unit.basis * (result[0] as Vector3)
		if free_mode:
			unit.position += moved
		else:
			unit.offset += moved
		if result[1] != null:
			_launch(unit, result[1])
		unit.body.rotation.y = lerp_angle(unit.body.rotation.y, -unit.travel_yaw(), minf(1.0, delta * 8.0))
	place_camera()
	_update_hud()


func _keys() -> Dictionary:
	return {"move": Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))),
		"run": Input.is_physical_key_pressed(KEY_SHIFT), "sprint": Input.is_physical_key_pressed(KEY_SPACE)}


func _launch(unit: Unit, held: Node3D) -> void:
	var javelin := ThrownJavelin.new()
	add_child(javelin)
	javelin.add_child((held.get_child(0) as Node3D).duplicate())
	javelin.global_transform = held.global_transform
	javelin.velocity = unit.global_basis.z.normalized() * float(UNITS[unit.id]["throw_speed"]) + Vector3.UP * 5.5
	if unit.id != "light":  # the heavy's throw stays as approved: on the flight line at once
		javelin.age = 1.0
		javelin.align()


## Free-mode driving; also used by the video script with scripted input.
func drive(unit: Unit, delta: float, keys: Dictionary) -> void:
	var input: Vector2 = keys["move"]
	var busy := not unit.state in LOOPS
	var wanted := "guard" if guard_mode else "idle"
	if input.length() > 0.1:
		if guard_mode:
			wanted = "defrun"
		else:
			wanted = "sprint" if keys["sprint"] else ("run" if keys["run"] else "walk")
	if not busy and unit.state != wanted:
		unit.play(wanted)
	var target_speed := 0.0 if busy else unit.ground_speed(wanted)
	unit.speed = move_toward(unit.speed, target_speed, float(UNITS[unit.id]["accel"]) * delta)
	if input.length() > 0.1 and not busy:
		var direction: Vector3 = keys.get("dir", (Basis(Vector3.UP, camera.global_rotation.y) * Vector3(input.x, 0, input.y)).normalized())
		unit.rotation.y = rotate_toward(unit.rotation.y, atan2(direction.x, direction.z), float(UNITS[unit.id]["turn"]) * delta)
	unit.position += unit.global_basis.z * unit.speed * delta


func place_camera() -> void:
	var target := Vector3(0, 1.0, 0)
	if free_mode and not units.is_empty():
		target = units[driven].position + Vector3.UP
	else:
		# Side by side across the view, whatever the orbit, so the pair never overlaps.
		var right := Vector3(cos(orbit), 0, -sin(orbit))
		var shown := 0
		target = Vector3.ZERO
		for unit in units:
			unit.position = right * float(UNITS[unit.id]["x"]) + unit.offset
			if unit.visible:  # aim at the units shown, so root motion (throw, hit, death) stays in frame
				target += unit.position
				shown += 1
		target = target / maxi(shown, 1) + Vector3.UP
	camera.position = target + Vector3(sin(orbit), 0.18, cos(orbit)) * distance
	camera.look_at(target)


func _update_hud() -> void:
	var lines: Array[String] = []
	for unit in units:
		var arms := "gládio" if unit.weapon == "sword" else "dardo"
		lines.append("%s%s — %s · %s · %.1f m/s · %s · dardos %d%s" % ["▶ " if free_mode and unit == units[driven] else "",
			UNITS[unit.id]["label"], NAMES.get(unit.state, unit.state), unit.clip(),
			unit.speed if free_mode else unit.ground_speed(unit.state), arms, unit.javelins,
			"" if unit.feet.enabled else " · IK pés desligado"])
	lines.append("parma " + String(PARMA[Unit.parma].get("name", "V1 (antes)")))
	if not capturing:
		lines.append("%d fps%s" % [Engine.get_frames_per_second(), " · guarda" if guard_mode else ""])
	hud.text = "\n".join(lines)
