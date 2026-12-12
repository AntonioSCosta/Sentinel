extends SceneTree
## Lusitanian Heavy V1.2, spearman: cooks the presentation clips from the approved V1 rig (posture, caetra carry,
## spear carry, guard and block, a low and a high underhand spear thrust) and writes them as JSON for inject_clips.py.
## Mesh, rig and textures are not touched. Derived from cook_v11.gd (V1.1, falcata), which stays as it was: the
## caetra, the body layers and the arm solvers are V1.1's; the weapon is the spear, held underhand in a diagonal grip
## (sockets.gd spear_diag) in every clip, so no clip changes the grip.
##
## Reuses the Roman Light V1.1 shield carry (roman_light_demo.gd, Unit._carry_parma, commit 7e78d91): a two-bone arm
## solve with the elbow on the circle where the wrist bends least, half the wrist twist in the forearm, the grip roll
## of a round board picked once for the least strain, the board placed in the chest frame turned by a share of its
## yaw and lean, with a share of the clip's own hand swing. Here it runs per pose, after the trunk, head and leg
## layers, and drives the weapon hand too. Hips centring follows Unit._flatten_hips.
##
## usage: godot --headless --path <this folder> -s cook_v12.gd -- --glb <V1 character.glb> --out <clips.json>
##        [--extra a.glb,b.glb]  (more source clips under "x/", e.g. UAL clips retargeted by convert_rig.py)

const S := preload("sockets.gd")
const P := "mixamorig_"
const HZ := 30.0
const SPINE := ["Spine", "Spine1", "Spine2"]

## Caetra placements, Roman Light V1.1 PARMA format: centre "c" from the chest (Spine2) in metres, in the chest frame
## turned by follow.x of its yaw and follow.y of its lean (x left, y up, z forward), or "rel": offset from the clip's
## own mean grip in that frame; face "yaw" degrees from straight ahead toward the left, "tilt" degrees up; "sway"
## share of the clip's own hand swing kept; "elbow" the way the elbow prefers to point; "carry": held on the rest
## socket (sockets.gd caetra_carry, face on the back of the hand) instead of the punch grip.
const CAETRA := {
	# at the flank, face out, the arm hanging and swinging with the clip
	# the clip's own arm on the rest socket, the hand turned toward the face direction as the falcata carry (RIGHT fk)
	# "sway": share of the clip's own arm swing kept about its mean (a 3 kg board damps it)
	"relaxed": {"fk": true, "carry": true, "yaw": 80.0, "tilt": 0.0, "follow": Vector2(0.5, 0.5), "sway": 0.6},
	"relaxed_run": {"fk": true, "carry": true, "yaw": 60.0, "tilt": 0.0, "follow": Vector2(0.5, 0.5), "sway": 0.2},
	# in front of the chest, face to the threat, bottom rim tipped out, top rim at the chin
	"defensive": {"c": Vector3(0.18, -0.10, 0.50), "yaw": 6.0, "tilt": 8.0, "sway": 0.3, "follow": Vector2(0.25, 0.5),
		"elbow": Vector3(0.6, -1.0, -0.2)},
	# the defensive run keeps the board 8 cm nearer: "defensive"'s depth opens its swinging elbow to 54°
	"defensive_run": {"c": Vector3(0.18, -0.10, 0.42), "yaw": 6.0, "tilt": 8.0, "sway": 0.3, "follow": Vector2(0.25, 0.5),
		"elbow": Vector3(0.6, -1.0, -0.2)},
	# pushed forward and up, top rim at the eyes
	"block": {"c": Vector3(0.08, 0.02, 0.56), "yaw": 6.0, "tilt": 12.0, "sway": 0.0, "follow": Vector2(0.25, 0.5),
		"elbow": Vector3(0.6, -1.0, -0.2)},
}

## Weapon-hand placements, same frame and keys: "dir" the item's +Z (blade tip, spear head) in the chest frame; the
## roll about it is the one with the least wrist strain, picked once. "fk": no IK, the clip's own arm and swing, the
## hand turned once (in its own frame) so the blade droops toward "dir" on average: an IK target fixed in the chest
## bent the wrist up to 114° and twisted the forearm 85° as the arm swung (V1.1 review, armed walk and run).
## Weapon arm's range in combat (degrees): forearm roll either way from the neutral grip (pronation/supination about
## 80°), wrist turn (flexion 80°, extension 70°, ulnar deviation 35°: 40° keeps every direction inside).
const ARM_RANGE := Vector2(80.0, 40.0)
## Weight of the elbow hint against the item's direction in _solve_within (per radian off): the elbow stays near the
## ribs and the blade gives up a few degrees, instead of the elbow flaring out to the side to get them (V1.1 review).
const ELBOW_PULL := 1.0

## Spear placements (the V1.1 weapon format above). Every one solves the arm within its own range (ARM_RANGE): the
## elbow near the ribs, the forearm roll and the wrist inside what a body does, the spear giving up the last degrees.
## The arm is held, not swung, in the gaits: a 2.3 m spear is steadied at the hip, and "sway" keeps a share of the
## clip's own hand swing about that.
const RIGHT := {
	# shaft at the hip, head up and a little forward: a sentry at ease (V1.1 spear_rest, now within the arm's range)
	"spear_rest": {"c": Vector3(-0.34, -0.28, 0.26), "dir": Vector3(-0.04, 0.98, 0.12), "sway": 0.4,
		"follow": Vector2(0.5, 0.5), "elbow": Vector3(-0.3, -1.0, -0.5), "range": ARM_RANGE},
	# walk and run: the upper arm near hanging, the elbow bent about 40° (60° running), the hand in front of the hip;
	# the head forward and as far up as the diagonal grip puts it with the wrist straight (the fist square to the
	# forearm, less SPEAR_DIAG), the butt behind and clear of the legs
	"spear_walk": {"c": Vector3(-0.24, -0.42, 0.23), "dir": Vector3(0.03, 0.26, 0.96), "sway": 0.4,
		"follow": Vector2(0.5, 0.5), "elbow": Vector3(-0.3, -1.0, -0.3), "range": ARM_RANGE},
	"spear_run": {"c": Vector3(-0.24, -0.35, 0.29), "dir": Vector3(0.03, 0.50, 0.86), "sway": 0.25,
		"follow": Vector2(0.5, 0.5), "elbow": Vector3(-0.3, -1.0, -0.3), "range": ARM_RANGE},
	# defensive run: the grip wider than the guard's so the butt clears the bouncing hip, the point forward, clear of the caetra
	"spear_defrun": {"c": Vector3(-0.28, -0.36, 0.27), "dir": Vector3(0.06, 0.32, 0.95), "sway": 0.4,
		"follow": Vector2(0.5, 0.5), "elbow": Vector3(-0.3, -1.0, -0.3), "range": ARM_RANGE},
	# guard: the hand in front of the right hip at the belt, the point at the opponent's chest, the shaft right of
	# the caetra's rim; world frame like the V1.1 guard (the bladed chest would carry the hand aside)
	"spear_guard": {"c": Vector3(-0.22, -0.34, 0.28), "dir": Vector3(0.05, 0.12, 0.99), "sway": 0.3,
		"follow": Vector2(0.0, 0.5), "elbow": Vector3(-0.2, -1.0, -0.15), "range": ARM_RANGE},
}

## V1.1 clips. src: V1 clip ("LH_idle" is V1's UAL Idle_Loop), "x/..." an --extra clip, or "attack"/"brace"
## (procedural, on the cooked guard). head: degrees the eyes look down, turned to the threat (+Z). upright: cap on the forward trunk pitch (degrees). raise: hips up (m), feet kept.
## caetra: placement, or [from, to, span s] to move between two. right: weapon placement, or right_from: [clip, share]
## the arm takes that clip's first pose keeping a share of its own (Roman Light V1.1 carry_right).
## hips "keep": the V1 hips as they are (gaits whose legs must stay identical to V1). breath: degrees the chest opens
## and the shoulders rise on each breath (one per loop).
const RECIPES := {
	"LH_idle": {"src": "LH_idle", "loop": true, "head": 4.0, "breath": 1.2},
	"LH_idle_spear": {"src": "LH_idle", "loop": true, "head": 4.0, "breath": 1.2, "caetra": "relaxed", "right": "spear_rest"},
	"LH_walk_armed": {"src": "LH_walk", "loop": true, "hips": "keep", "caetra": "relaxed", "right": "spear_walk"},
	"LH_run_armed": {"src": "LH_run", "loop": true, "hips": "keep", "caetra": "relaxed_run", "right": "spear_run"},
	"LH_defrun": {"src": "LH_run", "loop": true, "hips": "keep", "caetra": "defensive_run", "right": "spear_defrun"},
	"LH_guard": {"src": "LH_guard", "loop": true, "upright": 7.0, "raise": 0.04, "head": 8.0, "caetra": "defensive",
		"right": "spear_guard"},
	# V1's block (Meshy) drops the head 33 cm and leans 23° aside: V1.1 braces on its own guard instead (BRACE)
	"LH_block": {"src": "brace", "loop": false,
		"caetra": ["defensive", "block", Vector2(0.0, 0.12), Vector2(0.5, 0.8)], "right_from": ["LH_guard", 0.0]},
	"LH_attack": {"src": "attack", "loop": false, "attack": "low"},
	"LH_attack_high": {"src": "attack", "loop": false, "attack": "high"},
}

## Underhand spear thrusts on the V1.2 guard: [time s, value] keys, cubic through the keys. Offsets from the guard's
## own pose: trunk yaw and pitch (degrees, + = toward the left / forward), hips (m, world), right clavicle protraction
## (degrees), the grip (m, world) and the spear direction ("guard" = the guard's own); shield centre offset (m, world).
## The trunk turns left into the strike so the right shoulder carries the hand forward, the hips step 6 cm into it;
## the thrust runs along the shaft. "elbow": where the elbow prefers to point (world), down by the ribs throughout.
const ATTACKS := {
	# low: drawn back 14 cm, driven 16 cm forward with the trunk turn and the hip step (the hand stays inside the arm's reach: at 40 cm the IK clamped it, the elbow locked straight and the upper arm roll flipped) at the opponent's belly and chest, held, recovered
	"low": {
		"length": 0.9,
		"pull": 1.0,
		"phases": {"windup": [0.0, 0.18], "strike": [0.18, 0.36], "follow": [0.36, 0.46], "recover": [0.46, 0.9]},
		"trunk_yaw": [[0.0, 0.0], [0.18, -8.0], [0.36, 14.0], [0.46, 14.0], [0.9, 0.0]],
		"trunk_pitch": [[0.0, 0.0], [0.18, -1.0], [0.36, 3.0], [0.46, 3.0], [0.9, 0.0]],
		"hips_yaw_share": 0.4,
		"hips": [[0.0, Vector3.ZERO], [0.18, Vector3(0.0, 0.0, -0.02)], [0.36, Vector3(0.0, -0.02, 0.06)],
			[0.46, Vector3(0.0, -0.02, 0.06)], [0.9, Vector3.ZERO]],
		"clav_r": [[0.0, 0.0], [0.18, -4.0], [0.36, 7.0], [0.46, 7.0], [0.9, 0.0]],
		"grip": [[0.0, Vector3.ZERO], [0.18, Vector3(-0.02, 0.0, -0.14)], [0.36, Vector3(0.04, 0.06, 0.16)],
			[0.46, Vector3(0.05, 0.05, 0.17)], [0.9, Vector3.ZERO]],
		"dir": [[0.0, "guard"], [0.18, "guard"], [0.36, Vector3(0.02, 0.10, 0.995)], [0.46, Vector3(0.02, 0.10, 0.995)],
			[0.9, "guard"]],
		"elbow": [[0.0, Vector3(-0.5, -0.85, -0.15)], [0.9, Vector3(-0.5, -0.85, -0.15)]],
		"shield": [[0.0, Vector3.ZERO], [0.18, Vector3(0.0, 0.0, -0.01)], [0.36, Vector3(0.03, 0.0, 0.03)],
			[0.46, Vector3(0.03, 0.0, 0.03)], [0.9, Vector3.ZERO]],
	},
	# high: the hand rises to the chest and back, then drives forward and up so the point passes over the caetra's top
	# rim at the face; the elbow stays under the hand (no overhand grip: that would need a regrip mid-clip)
	"high": {
		"length": 1.0,
		"pull": 1.0,
		"phases": {"windup": [0.0, 0.24], "strike": [0.24, 0.42], "follow": [0.42, 0.52], "recover": [0.52, 1.0]},
		"trunk_yaw": [[0.0, 0.0], [0.24, -10.0], [0.42, 16.0], [0.52, 16.0], [1.0, 0.0]],
		"trunk_pitch": [[0.0, 0.0], [0.24, -2.0], [0.42, 3.0], [0.52, 3.0], [1.0, 0.0]],
		"hips_yaw_share": 0.4,
		"hips": [[0.0, Vector3.ZERO], [0.24, Vector3(0.0, 0.0, -0.02)], [0.42, Vector3(0.0, -0.02, 0.06)],
			[0.52, Vector3(0.0, -0.02, 0.06)], [1.0, Vector3.ZERO]],
		"clav_r": [[0.0, 0.0], [0.24, -4.0], [0.42, 7.0], [0.52, 7.0], [1.0, 0.0]],
		# the hand at chest height, not higher: from the shoulder the underhand fist can only tip the point up (the
		# forearm level puts it 25-30° up at the wrist's limit), so a higher hand aims over the opponent's head
		"grip": [[0.0, Vector3.ZERO], [0.24, Vector3(0.0, 0.10, -0.12)], [0.42, Vector3(0.06, 0.16, 0.22)],
			[0.52, Vector3(0.06, 0.15, 0.24)], [1.0, Vector3.ZERO]],
		"dir": [[0.0, "guard"], [0.24, Vector3(0.03, 0.25, 0.97)], [0.42, Vector3(0.05, 0.15, 0.99)],
			[0.52, Vector3(0.05, 0.15, 0.99)], [1.0, "guard"]],
		"elbow": [[0.0, Vector3(-0.5, -0.85, -0.15)], [0.24, Vector3(-0.55, -0.8, -0.25)], [0.42, Vector3(-0.4, -0.9, 0.1)],
			[0.52, Vector3(-0.4, -0.9, 0.1)], [1.0, Vector3(-0.5, -0.85, -0.15)]],
		"shield": [[0.0, Vector3.ZERO], [0.24, Vector3(0.0, -0.01, -0.01)], [0.42, Vector3(0.03, -0.02, 0.03)],
			[0.52, Vector3(0.03, -0.02, 0.03)], [1.0, Vector3.ZERO]],
	},
}
var ATTACK: Dictionary = ATTACKS["low"]  # the attack being cooked (_cook sets it)

## Shield block on the V1.1 guard: the board punches out to "block" in 0.12 s, takes the hit with the hips sinking
## and the shoulder behind the board, and is back on the guard at 0.8 s. Same key format as ATTACK.
const BRACE := {
	"length": 0.8,
	"hips": [[0.0, Vector3.ZERO], [0.12, Vector3(0.0, -0.03, 0.02)], [0.3, Vector3(0.0, -0.05, -0.02)],
		[0.5, Vector3(0.0, -0.04, -0.01)], [0.8, Vector3.ZERO]],
	"trunk_pitch": [[0.0, 0.0], [0.12, 3.0], [0.3, 1.0], [0.5, 1.0], [0.8, 0.0]],
	"clav_l": [[0.0, 0.0], [0.12, 6.0], [0.3, 4.0], [0.5, 4.0], [0.8, 0.0]],
}

var skel: Skeleton3D
var player: AnimationPlayer
var ids := {}
var rest_hips := Vector3.ZERO
var hips_fix := {}  # source clip -> [drift xz per s, offset xz]
var arms := {}  # side -> solver data (rest frames of the arm and the item)
var out := {}


func _init() -> void:
	var args := {}
	var a := OS.get_cmdline_user_args()
	for i in range(0, a.size() - 1, 2):
		args[a[i].trim_prefix("--")] = a[i + 1]
	await process_frame
	var model := _scene(args["glb"])
	root.add_child(model)
	skel = model.find_children("*", "Skeleton3D", true, false)[0]
	player = model.find_children("*", "AnimationPlayer", true, false)[0]
	var lib := AnimationLibrary.new()
	for path: String in String(args.get("extra", "")).split(",", false):
		var op: AnimationPlayer = _scene(path).find_children("*", "AnimationPlayer", true, false)[0]
		for n in op.get_animation_list():
			lib.add_animation(n, op.get_animation(n))
	player.add_animation_library(&"x", lib)
	for i in skel.get_bone_count():
		ids[skel.get_bone_name(i).trim_prefix(P)] = i
	rest_hips = skel.get_bone_global_rest(ids["Hips"]).origin
	arms["Left"] = _arm_setup("Left", S.caetra())
	arms["Right"] = _arm_setup("Right", S.spear_diag())
	arms["LeftCarry"] = _arm_setup("Left", S.caetra_carry())
	var clips := {}
	var order: Array = RECIPES.keys()
	order.erase("LH_guard")
	order.push_front("LH_guard")  # the defensive run, the block and the attack take the cooked guard's arm
	for name: String in order:
		clips[name] = _cook(name, RECIPES[name])
		print("COOKED ", name, " ", clips[name]["times"].size(), " frames")
	var phases := {}
	for name: String in RECIPES:
		if RECIPES[name]["src"] == "attack":
			phases[name] = ATTACKS[RECIPES[name]["attack"]]["phases"]
	var doc := {"fps": HZ, "attack_phases": phases, "clips": clips}
	FileAccess.open(args["out"], FileAccess.WRITE).store_string(JSON.stringify(doc))
	print("WROTE ", args["out"])
	quit()


func _scene(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	assert(doc.append_from_file(path, st) == OK, "cannot read " + path)
	return doc.generate_scene(st)


# ---- pose access ---------------------------------------------------------------------------------------------------
func _g(b: String) -> Transform3D:
	return skel.get_bone_global_pose(ids[b])


func _set_global(b: String, basis: Basis) -> void:
	var parent := skel.get_bone_parent(ids[b])
	var up := skel.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis()
	skel.set_bone_pose_rotation(ids[b], Quaternion(up.inverse() * basis.orthonormalized()).normalized())
	skel.force_update_all_bone_transforms()


## Turn a bone in skeleton space about its own origin (its children follow).
func _turn(b: String, r: Basis) -> void:
	_set_global(b, r * _g(b).basis.orthonormalized())


## Source pose at t, every bone reset first (Godot drops tracks that only hold the rest pose: without the reset the
## previous clip leaks into those bones), hips centred as Unit._flatten_hips does.
func _pose_src(src: String, t: float, keep_hips := false) -> void:
	skel.reset_bone_poses()
	player.play(src, 0.0)
	player.seek(t, true)
	player.advance(0)
	if not keep_hips:
		if not hips_fix.has(src):
			hips_fix[src] = _hips_fix(src)
		var fix: Array = hips_fix[src]
		var p := skel.get_bone_pose_position(ids["Hips"])
		var d: Vector2 = fix[0] * t + fix[1]
		skel.set_bone_pose_position(ids["Hips"], p - Vector3(d.x, 0.0, d.y))
	skel.force_update_all_bone_transforms()


## Loops: drift removed and the mean centred over the rest hips; one-shots: first frame over the rest hips.
func _hips_fix(src: String) -> Array:
	var anim := player.get_animation(src)
	var loop := anim.loop_mode != Animation.LOOP_NONE or RECIPES.values().any(func(r): return r["src"] == src and r["loop"])
	var n := 60
	var pts: Array[Vector3] = []
	for i in n + 1:
		skel.reset_bone_poses()
		player.play(src, 0.0)
		player.seek(anim.length * i / n, true)
		player.advance(0)
		pts.append(skel.get_bone_pose_position(ids["Hips"]))
	if not loop:
		return [Vector2.ZERO, Vector2(pts[0].x - rest_hips.x, pts[0].z - rest_hips.z)]
	var drift := Vector2(pts[n].x - pts[0].x, pts[n].z - pts[0].z) / anim.length
	var mean := Vector2.ZERO
	for i in n + 1:
		mean += (Vector2(pts[i].x, pts[i].z) - drift * anim.length * i / n) / (n + 1)
	return [drift, mean - Vector2(rest_hips.x, rest_hips.z)]


func _snap() -> Dictionary:
	var rot := {}
	for b: String in ids:
		var q := skel.get_bone_pose_rotation(ids[b])
		rot[b] = [q.x, q.y, q.z, q.w]
	var h := skel.get_bone_pose_position(ids["Hips"])
	return {"rot": rot, "hips": [h.x, h.y, h.z]}


# ---- body layers ---------------------------------------------------------------------------------------------------
## Forward trunk pitch above [cap] degrees taken out over the three spine bones (about the left-right axis).
func _upright(cap: float) -> void:
	for pass_ in 4:  # the hips-to-spine segment does not turn, so one pass falls short of the cap
		var v := _g("Neck").origin - _g("Hips").origin
		var over := rad_to_deg(atan2(v.z, v.y)) - cap
		if over <= 0.1:
			return
		# about the chest's own left-right line: about world X a bladed chest (the guard is turned ~45°) would roll and
		# drop the right shoulder (measured 16° before this)
		var side := _g("LeftArm").origin - _g("RightArm").origin
		var axis := Vector3(side.x, 0.0, side.z).normalized()
		for b: String in SPINE:
			_turn(b, Basis(axis, -deg_to_rad(over) / 3.0))


## Eyes to the threat (+Z), [down] degrees below the horizon: 40 % in the neck, the rest in the head.
func _head(down: float) -> void:
	var want := Vector3(0.0, -sin(deg_to_rad(down)), cos(deg_to_rad(down)))
	for pair in [["Neck", 0.4], ["Head", 1.0]]:
		var face := (_g("HeadFront").origin - _g("Head").origin).normalized()
		_turn(pair[0], Basis(Quaternion.IDENTITY.slerp(Quaternion(face, want), pair[1])))


## Two-bone leg solve: the foot back on [feet] (side -> Transform3D), the knee kept in its own plane.
func _legs(feet: Dictionary) -> void:
	for side: String in feet:
		var target: Transform3D = feet[side]
		var hip := _g(side + "UpLeg").origin
		var knee := _g(side + "Leg").origin
		var a := (skel.get_bone_global_rest(ids[side + "Leg"]).origin - skel.get_bone_global_rest(ids[side + "UpLeg"]).origin).length()
		var b := (skel.get_bone_global_rest(ids[side + "Foot"]).origin - skel.get_bone_global_rest(ids[side + "Leg"]).origin).length()
		var d := target.origin - hip
		var length := clampf(d.length(), absf(a - b) + 0.001, a + b - 0.001)
		var axis := d.normalized()
		var pole := (knee - hip) - axis * (knee - hip).dot(axis)
		pole = pole.normalized() if pole.length() > 0.001 else Vector3.BACK
		var cos_a := (a * a + length * length - b * b) / (2.0 * a * length)
		var new_knee := hip + axis * a * cos_a + pole * a * sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
		_turn(side + "UpLeg", Basis(Quaternion((knee - hip).normalized(), (new_knee - hip).normalized())))
		var k2 := _g(side + "Leg").origin
		var f2 := _g(side + "Foot").origin
		_turn(side + "Leg", Basis(Quaternion((f2 - k2).normalized(), (target.origin - k2).normalized())))
		_set_global(side + "Foot", target.basis)


## Hips moved and turned in skeleton space, feet left where they were.
func _move_hips(offset: Vector3, yaw: float) -> void:
	var feet := {"Left": _g("LeftFoot"), "Right": _g("RightFoot")}
	var h := _g("Hips")
	skel.set_bone_pose_position(ids["Hips"], skel.get_bone_pose_position(ids["Hips"]) + offset)
	skel.force_update_all_bone_transforms()
	if yaw != 0.0:
		_turn("Hips", Basis(Vector3.UP, deg_to_rad(yaw)))
	_legs(feet)


# ---- arm solve (Roman Light V1.1 _carry_parma, per pose) -----------------------------------------------------------
func _arm_setup(side: String, item_rest: Transform3D) -> Dictionary:
	var r_arm := skel.get_bone_global_rest(ids[side + "Arm"]).orthonormalized()
	var r_fore := skel.get_bone_global_rest(ids[side + "ForeArm"]).orthonormalized()
	var r_hand := skel.get_bone_global_rest(ids[side + "Hand"]).orthonormalized()
	var up_axis := (r_fore.origin - r_arm.origin).normalized()
	var fore_axis := (r_hand.origin - r_fore.origin).normalized()
	var hinge := up_axis.cross(Vector3.BACK).normalized()  # T-pose, palm down: the elbow folds the forearm forward
	var grip := S.GRIP_LEFT if side == "Left" else S.GRIP_RIGHT
	return {"side": side, "grip_local": r_hand.affine_inverse() * grip, "upper": (r_fore.origin - r_arm.origin).length(), "fore": (r_hand.origin - r_fore.origin).length(),
		"grip_inv": (r_hand.affine_inverse() * item_rest).affine_inverse(), "hinge": hinge,
		"rest_upper": _frame_of(up_axis, hinge).inverse() * r_arm.basis,
		"rest_fore": _frame_of(fore_axis, hinge).inverse() * r_fore.basis,
		"straight": r_hand.basis.inverse() * fore_axis, "twist_axis": r_fore.basis.inverse() * fore_axis,
		"wrist_rest": r_fore.basis.inverse() * r_hand.basis}


func _frame_of(a: Vector3, b: Vector3) -> Basis:
	var c := a.cross(b).normalized()
	return Basis(a, c.cross(a), c)


## The item where the hand holds it now (skeleton space).
func _item_now(arm: Dictionary) -> Transform3D:
	return _g(arm["side"] + "Hand") * (arm["grip_inv"] as Transform3D).affine_inverse()


## Chest frame turned by follow.x of the chest's yaw and follow.y of its lean (Roman Light V1.1).
func _chest_frame(follow: Vector2) -> Basis:
	var turn := Quaternion(_g("Spine2").basis.orthonormalized() * skel.get_bone_global_rest(ids["Spine2"]).basis.orthonormalized().inverse())
	var yaw_part := Quaternion(0.0, turn.y, 0.0, turn.w).normalized()
	var lean_part := turn * yaw_part.inverse()
	return Basis(Quaternion.IDENTITY.slerp(lean_part, follow.y) * Quaternion.IDENTITY.slerp(yaw_part, follow.x))


## One arm solve onto an item target: [upper, forearm, hand] global bases and the strain (wrist bend + a quarter of
## its twist, radians). Out of reach, the item comes in along the arm.
var _cont := {}  # side -> [forearm twist (rad), elbow direction] of the previous frame (final pass only)
## [key] set: the frame follows the previous one of that key, so the elbow does not jump to the other side of its
## circle and the wrist twist is unwrapped instead of flipping 180° when it passes ±180° (the V1.1 cut did both).
func _solve(arm: Dictionary, target: Transform3D, frame: Basis, elbow_hint: Vector3, key := "", lim := Vector2.ZERO, pull := ELBOW_PULL) -> Array:
	if lim != Vector2.ZERO:
		return _solve_within(arm, target, frame, elbow_hint, key, lim, pull)
	var side: String = arm["side"]
	var upper: float = arm["upper"]
	var fore: float = arm["fore"]
	var hand: Transform3D = target * (arm["grip_inv"] as Transform3D)
	var shoulder := _g(side + "Arm").origin
	var reach := hand.origin - shoulder
	var length := clampf(reach.length(), absf(upper - fore) + 0.01, upper + fore - 0.005)
	var axis := reach.normalized()
	hand.origin = shoulder + axis * length
	var along := (upper * upper - fore * fore + length * length) / (2.0 * length)
	var radius := sqrt(maxf(upper * upper - along * along, 0.0))
	var u := axis.cross(Vector3.UP if absf(axis.y) < 0.95 else Vector3.RIGHT).normalized()
	var v := axis.cross(u)
	var wants: Vector3 = hand.basis.orthonormalized() * (arm["straight"] as Vector3)
	var best := -INF
	var elbow := Vector3.ZERO
	for k in 72:
		var e := shoulder + axis * along + (u * cos(TAU * k / 72.0) + v * sin(TAU * k / 72.0)) * radius
		var score := (hand.origin - e).normalized().dot(wants) + 0.35 * (e - shoulder).normalized().dot(frame * elbow_hint.normalized())
		if _cont.has(key):
			score += 0.6 * (e - shoulder).normalized().dot(_cont[key][1])
		if score > best:
			best = score
			elbow = e
	var du := (elbow - shoulder).normalized()
	var df := (hand.origin - elbow).normalized()
	var bend := du.cross(df)
	var h := bend.normalized() if bend.length() > 0.01 else frame * (arm["hinge"] as Vector3)
	var upper_b: Basis = _frame_of(du, h) * (arm["rest_upper"] as Basis)
	var fore_b: Basis = _frame_of(df, h) * (arm["rest_fore"] as Basis)
	var hand_b := hand.basis.orthonormalized()
	var off := Quaternion(fore_b.inverse() * hand_b * (arm["wrist_rest"] as Basis).inverse())
	var twist_axis: Vector3 = arm["twist_axis"]
	var proj := twist_axis * Vector3(off.x, off.y, off.z).dot(twist_axis)
	var twist := Quaternion(proj.x, proj.y, proj.z, off.w).normalized()
	var angle := twist.get_angle() * signf(Vector3(twist.x, twist.y, twist.z).dot(twist_axis))
	if _cont.has(key):
		angle += TAU * roundf((float(_cont[key][0]) - angle) / TAU)
	if key != "":
		_cont[key] = [angle, du]
	fore_b = Basis(df, angle * 0.5) * fore_b
	return [upper_b, fore_b, hand_b, df.angle_to(wants) + absf(angle) * 0.25]


## The hand turned within the arm's own range so the item's +Z points as near [want] as it can: first a forearm roll
## (pronation/supination) about the forearm [line] up to lim.x, then the wrist up to lim.y. All in one frame (the hand's
## own for fk, skeleton space for _solve). Returns [turn of the hand, roll, angle still off the wanted direction].
## [prev]: the previous frame's roll; the wanted roll is unwrapped toward it, so past the limit it does not jump from
## one end of the range to the other.
func _within(item: Vector3, line: Vector3, want: Vector3, lim: Vector2, prev := NAN) -> Array:
	var ip := item - line * item.dot(line)
	var wp := want - line * want.dot(line)
	var roll := 0.0 if is_nan(prev) else prev
	if ip.length() > 0.05 and wp.length() > 0.05:
		var a := ip.normalized().signed_angle_to(wp.normalized(), line)
		if not is_nan(prev):
			a += TAU * roundf((prev - a) / TAU)
		roll = clampf(a, -lim.x, lim.x)
	var rolled := item.rotated(line, roll)
	var axis := rolled.cross(want)
	var turn := minf(rolled.angle_to(want), lim.y)
	var t := Basis(axis.normalized(), turn) if axis.length() > 1e-5 else Basis()
	return [t * Basis(line, roll), roll, rolled.angle_to(want) - turn]


## Arm solve that only aims the item: the hand is the forearm's own (no twist on the elbow's hinge), turned within the
## arm's range (_within, lim = [forearm roll, wrist turn] radians) toward the target's +Z, and the elbow is the point on
## its circle from which that lands nearest, with the elbow hint and the previous frame (key) as tie-breakers. The item's
## roll about its +Z follows from the arm instead of being imposed: imposing it twisted the V1.1 guard's forearm 100°
## and the cut's 125° (V1.1 review). Same return as _solve; the strain is the angle the item is still off.
func _solve_within(arm: Dictionary, target: Transform3D, frame: Basis, elbow_hint: Vector3, key: String, lim: Vector2, pull: float) -> Array:
	var side: String = arm["side"]
	var upper: float = arm["upper"]
	var fore: float = arm["fore"]
	var item: Vector3 = (arm["grip_inv"] as Transform3D).affine_inverse().basis.z.normalized()  # item +Z, hand frame
	var want := target.basis.z.normalized()
	var shoulder := _g(side + "Arm").origin
	var hand_at := (target * (arm["grip_inv"] as Transform3D)).origin
	var hint := (frame * elbow_hint).normalized()
	var out := []
	for it in 2:  # the hand's origin depends on its turn: solve, put the grip back on the target, solve again
		var reach := hand_at - shoulder
		var length := clampf(reach.length(), absf(upper - fore) + 0.01, upper + fore - 0.005)
		var axis := reach.normalized()
		var wrist := shoulder + axis * length
		var along := (upper * upper - fore * fore + length * length) / (2.0 * length)
		var radius := sqrt(maxf(upper * upper - along * along, 0.0))
		var u := axis.cross(Vector3.UP if absf(axis.y) < 0.95 else Vector3.RIGHT).normalized()
		var v := axis.cross(u)
		var best := -INF
		for k in 72:
			var e := shoulder + axis * along + (u * cos(TAU * k / 72.0) + v * sin(TAU * k / 72.0)) * radius
			var du := (e - shoulder).normalized()
			var df := (wrist - e).normalized()
			var bend := du.cross(df)
			var h := bend.normalized() if bend.length() > 0.01 else frame * (arm["hinge"] as Vector3)
			var fb: Basis = _frame_of(df, h) * (arm["rest_fore"] as Basis)
			var hn: Basis = fb * (arm["wrist_rest"] as Basis)
			var got := _within(hn * item, df, want, lim, float(_cont[key][0]) if _cont.has(key) else NAN)
			var score := -float(got[2]) + pull * du.dot(hint)
			if _cont.has(key):
				# the forearm keeps turning the way it did: at the roll limit an elbow on the other side can land the item
				# a few degrees nearer with the opposite roll, a 160° forearm flip in one frame (V1.2 low thrust)
				score += 0.6 * du.dot(_cont[key][1]) - 0.5 * absf(float(got[1]) - float(_cont[key][0]))
			if score > best:
				best = score
				out = [_frame_of(du, h) * (arm["rest_upper"] as Basis), Basis(df, float(got[1]) * 0.5) * fb, (got[0] as Basis) * hn, float(got[2]), du, float(got[1])]
		hand_at = target.origin - (out[2] as Basis) * (arm["grip_local"] as Vector3)
	if key != "":
		_cont[key] = [out[5], out[4]]
	return [out[0], out[1], out[2], out[3]]


## A placement's arm range as _solve's lim (radians), or zero (the placement imposes the whole item basis).
func _lim(spec: Dictionary) -> Vector2:
	var r: Vector2 = spec.get("range", Vector2.ZERO)
	return Vector2(deg_to_rad(r.x), deg_to_rad(r.y))


func _apply_arm(side: String, solved: Array) -> void:
	_set_global(side + "Arm", solved[0])
	_set_global(side + "ForeArm", solved[1])
	_set_global(side + "Hand", solved[2])


## Item basis with +Z on [dir], rolled [roll] radians about it from a reference built on the world up.
func _item_basis(dir: Vector3, roll: float) -> Basis:
	var z := dir.normalized()
	var x := z.cross(Vector3.UP if absf(z.y) < 0.95 else Vector3.BACK).normalized().rotated(z, roll)
	return Basis(x, z.cross(x), z)


## Caetra board basis: face normal from yaw/tilt (chest frame), rolled about it.
func _normal(spec: Dictionary) -> Vector3:
	var yaw := deg_to_rad(float(spec["yaw"]))
	var tilt := deg_to_rad(float(spec["tilt"]))
	return Vector3(sin(yaw) * cos(tilt), sin(tilt), cos(yaw) * cos(tilt))


# ---- clips ---------------------------------------------------------------------------------------------------------
func _length(recipe: Dictionary) -> float:
	if recipe["src"] == "attack":
		ATTACK = ATTACKS[recipe["attack"]]
	if recipe["src"] in ["attack", "brace"]:
		return float((ATTACK if recipe["src"] == "attack" else BRACE)["length"])
	return player.get_animation(recipe["src"]).length


## Body layers of a recipe at t (everything but the arms).
func _body(recipe: Dictionary, t: float) -> void:
	if recipe["src"] == "attack":
		_attack_body(t)
		return
	if recipe["src"] == "brace":
		var guard: Dictionary = RECIPES["LH_guard"]
		_body(guard, 0.0)
		_move_hips(_key(BRACE["hips"], t), 0.0)
		for b: String in SPINE:
			_turn(b, Basis(Vector3.RIGHT, deg_to_rad(float(_key(BRACE["trunk_pitch"], t))) / 3.0))
		_turn("LeftShoulder", Basis(Vector3.UP, -deg_to_rad(float(_key(BRACE["clav_l"], t)))))  # left shoulder forward
		_head(float(guard["head"]))
		return
	_pose_src(recipe["src"], t, recipe.get("hips", "") == "keep")
	if recipe.has("raise"):
		_move_hips(Vector3(0.0, float(recipe["raise"]), 0.0), 0.0)
	if recipe.has("upright"):
		_upright(float(recipe["upright"]))
	if recipe.has("breath"):
		var b := float(recipe["breath"]) * (0.5 - 0.5 * cos(TAU * t / _length(recipe)))
		for bone: String in SPINE:
			_turn(bone, Basis(Vector3.RIGHT, -deg_to_rad(b) / 3.0))
		_turn("LeftShoulder", Basis(Vector3.BACK, deg_to_rad(b * 1.2)))
		_turn("RightShoulder", Basis(Vector3.BACK, -deg_to_rad(b * 1.2)))
	if recipe.has("head"):
		_head(float(recipe["head"]))


func _cook(name: String, recipe: Dictionary) -> Dictionary:
	var length := _length(recipe)
	var count := maxi(2, ceili(length * (HZ * 2.0 if recipe["src"] == "attack" else HZ)) + 1)  # the cut is fast
	var times: Array[float] = []
	for i in count:
		times.append(length * i / (count - 1))
	# pass 1: the clip's own grips in the chest frame (for sway and "rel" placements)
	var own := {"Left": [], "Right": []}
	var mean := {"Left": Vector3.ZERO, "Right": Vector3.ZERO}
	var specs := _specs(recipe)
	var fks := _fk_specs(recipe)
	var fk_mean := {}  # fk side -> the clip's mean local arm rotations ("sway" keeps that share of the swing about it)
	for side: String in fks:
		var sum := [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
		for t in times:
			_body(recipe, t)
			var loc := _local_arm(side)
			for k in 3:
				var q: Quaternion = loc[k]
				var v := Vector4(q.x, q.y, q.z, q.w)
				sum[k] += v if v.dot(sum[k]) >= 0.0 else -v
		fk_mean[side] = sum.map(func(v): return Quaternion(v.x, v.y, v.z, v.w).normalized())
	var fk_dir := {}  # fk side -> the wanted item direction in the hand's own frame, summed over the clip
	for t in times:
		_body(recipe, t)
		for side: String in fks:
			_blend_arm(side, fk_mean[side], float(fks[side][0].get("sway", 1.0)))
			fk_dir[side] = fk_dir.get(side, Vector3.ZERO) + _g(side + "Hand").basis.orthonormalized().inverse() * (_chest_frame(fks[side][0]["follow"]) * (fks[side][2] as Vector3))
		for side: String in specs:
			var spec: Dictionary = specs[side][0]
			var frame := _chest_frame(spec["follow"])
			var arm: Dictionary = arms[specs[side][2]]
			var grip: Vector3 = _g(arm["side"] + "Hand") * (arm["grip_local"] as Vector3)
			var o := frame.inverse() * (grip - _g("Spine2").origin)
			own[side].append(o)
			mean[side] += o / count
	# grip roll: least strain on the first frame, then kept (Roman Light V1.1)
	var rolls := {}
	for side: String in specs:
		_body(recipe, times[0])
		var best := INF
		for k in 36:
			var target := _target(side, specs[side], recipe, 0, times[0], own, mean, TAU * k / 36.0)
			var strain: float = _solve(arms[specs[side][2]], target, _chest_frame(specs[side][0]["follow"]), specs[side][0]["elbow"], "", _lim(specs[side][0]))[3]
			if strain < best:
				best = strain
				rolls[side] = TAU * k / 36.0
	var fk_turn := {}  # fk side -> [hand turn in its own frame, forearm roll]
	for side: String in fks:
		var fk: Dictionary = fks[side][0]
		var arm: Dictionary = arms[fks[side][1]]
		var item: Vector3 = (arm["grip_inv"] as Transform3D).affine_inverse().basis.z.normalized()
		var lim := Vector2(deg_to_rad(float(fk.get("max_roll", 30.0))), deg_to_rad(float(fk.get("max_turn", 35.0))))
		var got := _within(item, (arm["straight"] as Vector3).normalized(), (fk_dir[side] as Vector3).normalized(), lim)
		fk_turn[side] = [got[0], got[1]]
		if OS.has_environment("COOK_DEBUG"):
			print("DBG fk ", name, " ", side, " roll %.1f° , %.1f° off the wanted direction" % [rad_to_deg(got[1]), rad_to_deg(got[2])])
	var frames := []
	_cont = {}
	for i in count:
		var t := times[i]
		_body(recipe, t)
		if recipe.has("right_from"):
			_right_from(recipe["right_from"])
		for side: String in specs:
			var spec: Dictionary = specs[side][0]
			var target := _target(side, specs[side], recipe, i, t, own, mean, rolls[side])
			var held := _local_arm(side) if recipe["src"] != "attack" else ["Arm", "ForeArm", "Hand"].map(func(b): return _guard0["right_local"]["Right" + b])
			var hint: Vector3 = _key(ATTACK["elbow"], t) if recipe["src"] == "attack" and side == "Right" else spec["elbow"]
			_apply_arm(side, _solve(arms[specs[side][2]], target, _chest_frame(spec["follow"]), hint,
				side if recipe["src"] == "attack" and side == "Right" else "", _lim(spec), float(spec.get("pull", ELBOW_PULL))))
			if recipe["src"] == "attack" and side == "Right":
				# the guard's own arm at both ends (its elbow, not the solver's), the solved cut in between
				# the window is relative to the clip's end: the 0.9 s low thrust ended half on the guard with 0.8-1.0 s
				var L := float(ATTACK["length"])
				_blend_arm(side, held, smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(L - 0.2, L, t)))
				if OS.has_environment("COOK_TRACE"):
					print("TRACE %s t %.3f elbow %s strain %.1f" % [name, t, _g("RightForeArm").origin - _g("RightArm").origin, rad_to_deg(_solve(arms["Right"], target, _chest_frame(spec["follow"]), hint, "", _lim(spec), float(spec.get("pull", ELBOW_PULL)))[3])])
			if OS.has_environment("COOK_DEBUG") and i == 0:
				var got := _item_now(arms[specs[side][2]])
				print("DBG ", name, " ", side, " t %.3f" % t, " want z ", target.basis.z.normalized(), " got z ", got.basis.z.normalized(), " edge ", got.basis.y.normalized(), " elbow ", _g(side + "ForeArm").origin)
		for side: String in fks:
			_blend_arm(side, fk_mean[side], float(fks[side][0].get("sway", 1.0)))
			var hand := _g(side + "Hand").basis.orthonormalized() * (fk_turn[side][0] as Basis)
			var fore := _g(side + "ForeArm")
			_set_global(side + "ForeArm", Basis((_g(side + "Hand").origin - fore.origin).normalized(), float(fk_turn[side][1]) * 0.5) * fore.basis.orthonormalized())  # half the roll in the forearm, as _solve does
			_set_global(side + "Hand", hand)
		frames.append(_snap())
	if name == "LH_guard":  # the attack starts and ends on this pose, kit placements included
		_body(recipe, times[0])
		for side: String in specs:
			var sp: Dictionary = specs[side][0]
			var target := _target(side, specs[side], recipe, 0, times[0], own, mean, rolls[side])
			_apply_arm(side, _solve(arms[specs[side][2]], target, _chest_frame(sp["follow"]), sp["elbow"], "", _lim(sp)))
		var f0 := Transform3D(_chest_frame(CAETRA["defensive"]["follow"]), _g("Spine2").origin)
		var item := _item_now(arms["Right"])
		_guard0 = {"caetra": f0.affine_inverse() * _item_now(arms["Left"]), "grip": item.origin, "dir": item.basis.z.normalized(),
			"right_local": {}}
		for b in ["RightShoulder", "RightArm", "RightForeArm", "RightHand"]:
			_guard0["right_local"][b] = skel.get_bone_pose_rotation(ids[b])
	var rot := {}
	for b: String in ids:
		rot[b] = frames.map(func(f): return f["rot"][b])
		_keep_alive(b, rot[b], times, length)
	return {"loop": recipe["loop"], "length": length, "times": times, "rot": rot,
		"hips": frames.map(func(f): return f["hips"])}


var _weighted := {}
## Godot drops a track that holds a bone exactly at rest for the whole clip, and that bone then keeps whatever the
## previous clip left in it. A skinned bone that would be dropped gets a 0.05° sway (one cycle per clip, invisible:
## 0.1 mm at the toe tip) so its track survives the import and the clip resets it.
func _keep_alive(bone: String, keys: Array, times: Array[float], length: float) -> void:
	if _weighted.is_empty():
		var m: MeshInstance3D = skel.get_parent().find_children("*", "MeshInstance3D", true, false)[0]
		var arr := m.mesh.surface_get_arrays(0)
		var b: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		for k in b.size():
			if w[k] > 0.0:
				var bind := m.skin.get_bind_name(b[k])
				_weighted[skel.get_bone_name(skel.find_bone(bind) if bind != "" else m.skin.get_bind_bone(b[k])).trim_prefix(P)] = true
	if not _weighted.has(bone):
		return
	var rest := skel.get_bone_rest(ids[bone]).basis.get_rotation_quaternion()
	for k: Array in keys:
		if rad_to_deg(Quaternion(k[0], k[1], k[2], k[3]).angle_to(rest)) > 0.01:
			return
	for i in keys.size():
		var q := rest * Quaternion(Vector3.RIGHT, deg_to_rad(0.05) * sin(TAU * times[i] / length))
		keys[i] = [q.x, q.y, q.z, q.w]


## side -> [spec, second spec or null, arm key] for the arms a recipe solves.
func _specs(recipe: Dictionary) -> Dictionary:
	var s := {}
	if recipe["src"] == "attack":
		s["Left"] = [CAETRA["defensive"], null, "Left"]
		s["Right"] = [{"follow": Vector2.ZERO, "elbow": Vector3(-0.6, -0.8, -0.2), "range": ARM_RANGE, "pull": ATTACK["pull"]}, null, "Right"]
		return s
	if recipe.has("caetra"):
		var c: Variant = recipe["caetra"]
		if c is Array:
			s["Left"] = [CAETRA[c[0]], CAETRA[c[1]], "Left"]
		elif not CAETRA[c].get("fk", false):
			s["Left"] = [CAETRA[c], null, "Left"]
	if recipe.has("right") and not RIGHT[recipe["right"]].get("fk", false):
		s["Right"] = [RIGHT[recipe["right"]], null, "Right"]
	return s


## side -> [spec, arm key, wanted item +Z in the chest frame] for the arms a recipe carries on their own clip (fk).
func _fk_specs(recipe: Dictionary) -> Dictionary:
	var s := {}
	var r: Dictionary = RIGHT.get(String(recipe.get("right", "")), {})
	if r.get("fk", false):
		s["Right"] = [r, "Right", (r["dir"] as Vector3).normalized()]
	var c: Variant = recipe.get("caetra", "")
	if c is String and CAETRA.get(c, {}).get("fk", false):
		s["Left"] = [CAETRA[c], "LeftCarry" if CAETRA[c].get("carry", false) else "Left", _normal(CAETRA[c])]
	return s


func _local_arm(side: String) -> Array:
	return ["Arm", "ForeArm", "Hand"].map(func(b): return skel.get_bone_pose_rotation(ids[side + b]))


## Back toward [held] (local rotations) by 1 - [w] of the way.
func _blend_arm(side: String, held: Array, w: float) -> void:
	for k in 3:
		var id: int = ids[side + ["Arm", "ForeArm", "Hand"][k]]
		skel.set_bone_pose_rotation(id, (held[k] as Quaternion).slerp(skel.get_bone_pose_rotation(id), w))
	skel.force_update_all_bone_transforms()


## The item target of one arm at frame i.
func _target(side: String, entry: Array, recipe: Dictionary, i: int, t: float, own: Dictionary, mean: Dictionary, roll: float) -> Transform3D:
	if recipe["src"] == "attack":
		return _attack_target(side, t, roll)
	var spec: Dictionary = entry[0]
	var frame := _chest_frame(spec["follow"])
	var chest := _g("Spine2").origin
	var sway := float(spec["sway"]) * ((own[side][i] as Vector3) - (mean[side] as Vector3)) if recipe["loop"] else Vector3.ZERO
	var centre: Vector3 = (mean[side] as Vector3) + (spec["rel"] as Vector3) if spec.has("rel") else spec["c"]
	if side == "Left":
		var normal := _normal(spec)
		if spec.has("rel"):
			centre += normal * 0.06  # "rel" is from the grip: the board centre sits 6 cm out from it, along the face
		if entry[1] != null:  # a second placement over a span
			var span: Vector2 = recipe["caetra"][2]
			var w := smoothstep(span.x, span.y, t)
			if recipe["caetra"].size() > 3:  # and back
				var back: Vector2 = recipe["caetra"][3]
				w *= 1.0 - smoothstep(back.x, back.y, t)
			var spec2: Dictionary = entry[1]
			centre = centre.lerp(spec2["c"], w)
			normal = normal.slerp(_normal(spec2), w)
		var x := normal.cross(Vector3.UP).normalized().rotated(normal, roll)
		return Transform3D(frame * Basis(x, normal.cross(x), normal), chest + frame * (centre + sway))
	return Transform3D(frame * _item_basis(spec["dir"], roll), chest + frame * (centre + sway))


## The weapon arm takes another clip's first pose, keeping [share] of its own (Roman Light V1.1 carry_right).
func _right_from(spec: Array) -> void:
	var own := {}
	for b in ["RightShoulder", "RightArm", "RightForeArm", "RightHand"]:
		own[b] = skel.get_bone_pose_rotation(ids[b])
	var keep: Dictionary = _guard0["right_local"] if spec[0] == "LH_guard" and _guard0.has("right_local") else _cache_pose(spec[0])
	for b: String in own:
		skel.set_bone_pose_rotation(ids[b], (keep[b] as Quaternion).slerp(own[b], float(spec[1])))
	skel.force_update_all_bone_transforms()


var _poses := {}
func _cache_pose(src: String) -> Dictionary:
	if not _poses.has(src):
		var saved := {}
		for b: String in ids:
			saved[b] = [skel.get_bone_pose_rotation(ids[b]), skel.get_bone_pose_position(ids[b])]
		_pose_src(src, 0.0)
		var p := {}
		for b: String in ids:
			p[b] = skel.get_bone_pose_rotation(ids[b])
		_poses[src] = p
		for b: String in saved:
			skel.set_bone_pose_rotation(ids[b], saved[b][0])
			skel.set_bone_pose_position(ids[b], saved[b][1])
		skel.force_update_all_bone_transforms()
	return _poses[src]


# ---- spear thrusts ---------------------------------------------------------------------------------------------
var _guard0 := {}  # the V1.1 guard's first pose: grip, blade direction, shield centre


func _key(keys: Array, t: float) -> Variant:
	var j := 0
	while j < keys.size() - 2 and t > float(keys[j + 1][0]):
		j += 1
	var t0: float = keys[j][0]
	var t1: float = keys[j + 1][0]
	var pre: Array = keys[maxi(j - 1, 0)]
	var post: Array = keys[mini(j + 2, keys.size() - 1)]
	var w := clampf((t - t0) / (t1 - t0), 0.0, 1.0)
	var a: Variant = _val(keys[j][1])
	var b: Variant = _val(keys[j + 1][1])
	var pa: Variant = _val(pre[1])
	var pb: Variant = _val(post[1])
	var pt := float(pre[0]) - t0 if pre != keys[j] else -0.1
	var qt := float(post[0]) - t0 if post != keys[j + 1] else (t1 - t0) + 0.1
	if a is Vector3:
		return (a as Vector3).cubic_interpolate_in_time(b, pa, pb, w, t1 - t0, pt, qt)
	return cubic_interpolate_in_time(a, b, pa, pb, w, t1 - t0, pt, qt)


func _val(v: Variant) -> Variant:
	return _guard0["dir"] if v is String else v


func _attack_body(t: float) -> void:
	var guard: Dictionary = RECIPES["LH_guard"]
	assert(not _guard0.is_empty(), "cook LH_guard before LH_attack")
	_body(guard, 0.0)
	var yaw: float = _key(ATTACK["trunk_yaw"], t)
	_move_hips(_key(ATTACK["hips"], t), yaw * float(ATTACK["hips_yaw_share"]))
	var rest_yaw := yaw * (1.0 - float(ATTACK["hips_yaw_share"]))
	var pitch: float = _key(ATTACK["trunk_pitch"], t)
	var axis := (_g("Neck").origin - _g("Hips").origin).normalized()  # the trunk turns about its own line
	for b: String in SPINE:
		_turn(b, Basis(axis, deg_to_rad(rest_yaw) / 3.0) * Basis(Vector3.RIGHT, deg_to_rad(pitch) / 3.0))
	_turn("RightShoulder", Basis(Vector3.UP, deg_to_rad(float(_key(ATTACK["clav_r"], t)))))  # + brings the right shoulder forward
	_head(float(guard["head"]))


## Attack targets: the caetra on its defensive placement plus the shield offset; the spear on the keyed grip path and
## direction. Its roll about the shaft is the arm's own (_solve_within).
func _attack_target(side: String, t: float, roll: float) -> Transform3D:
	if side == "Left":  # the guard's own board, riding the chest as in the guard, plus the shield offset
		var f := Transform3D(_chest_frame(CAETRA["defensive"]["follow"]), _g("Spine2").origin) * (_guard0["caetra"] as Transform3D)
		return Transform3D(f.basis, f.origin + (_key(ATTACK["shield"], t) as Vector3))
	var dir: Vector3 = (_key(ATTACK["dir"], t) as Vector3).normalized()
	var grip: Vector3 = (_guard0["grip"] as Vector3) + (_key(ATTACK["grip"], t) as Vector3)
	return Transform3D(_item_basis(dir, roll), grip)
