extends SceneTree
## Lusitanian Heavy V1.5: V1.4's clips (cook_v14.gd, kept as it was) cooked on the V1.5 base (reshape_v15.py: the arms
## and hands at 90 % about the shoulder ball, a leaner body, no cuirass). Every hand target is brought in by the arm's
## own scale about the shoulder of its frame (_in_reach), so each arm takes the angles it took in V1.4; the grips come
## from the skeleton (sockets.gd grip_for). One key changed: the overhead strike's hand 2.5 cm higher (its wrist ran
## 0.5° past radial on the shorter arm).
## usage: COOK_WRIST=1 godot --headless --path <this folder> -s cook_v15.gd -- --glb <V1.5 base.glb> --out <clips.json>
##
## Lusitanian Heavy V1.4, spearman: V1.3's clips (cook_v13.gd, kept as it was) with four changes from the V1.3 review.
## (1) Shoulders: a posture layer caps each clavicle's forward angle in the chest frame (the T-pose rest is -10°):
## -7° in the carries and gaits, +1° in combat; V1.3 had the guard's right clavicle at +11° and the gaits' left at -4°,
## which read as shoulders rounded forward and in. (2) Caetra carry: the hand turns, every frame, so the board's face
## keeps the forearm 6° behind its plane; V1.3 turned it once per clip and the swinging forearm came out through the
## board in the armed walk (7.7 cm past its back face). (3) The low and the rising thrusts are longer and faster:
## a deeper wind-up, a real step of the front foot, more trunk turn and a straighter arm. (4) A high overhand guard and
## an overhead thrust over the shield rim at the face and neck, in the overhand grip (sockets.gd spear_over).
##
## Lusitanian Heavy V1.3, spearman: V1.2's clips with an anatomical wrist. V1.2 (cook_v12.gd, kept as it was) turned the
## hand inside a 40° cone in any direction after an 80° forearm roll, and solved the spear's direction exactly: the
## guard, block and both thrusts ended at 82-96° of pronation with 40° of ulnar deviation, the rest with the spear at 40°
## of radial deviation (a wrist gives about 20°), and the defensive run's forearm flipped 43° in one frame. V1.3 searches
## the forearm roll, the wrist flexion and the wrist deviation each inside its own range with a comfort cost, and takes
## the spear's direction as a soft target (a few degrees given up rather than a wrist at its end stop); every arm solve
## follows the previous frame. The rest of the V1.2 header holds.
##
## V1.2: cooks the presentation clips from the approved V1 rig (posture, caetra carry,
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
## usage: godot --headless --path <this folder> -s cook_v14.gd -- --glb <V1 character.glb> --out <clips.json>
##        [--extra a.glb,b.glb]  (more source clips under "x/", e.g. UAL clips retargeted by convert_rig.py)

const S := preload("sockets.gd")
const P := "mixamorig_"
var grips := {}  # each fist's grip on this rig (sockets.gd grip_for): V1.5 has shorter arms
## V1.5: the arms are a copy of V1's scaled by REACH[side] about the shoulder ball (reshape_v15.py), so every hand target
## is brought in by the same factor about the shoulder of its own frame: the arm then takes the very angles it took in
## V1.4 (elbows, wrists, shoulders, all validated there), with the kit that much closer to the body. 1.0 on V1's rig.
var reach := {"Left": 1.0, "Right": 1.0}
func _in_reach(side: String, target: Transform3D) -> Transform3D:
	var shoulder := _g(side + "Arm").origin
	return Transform3D(target.basis, shoulder + float(reach[side]) * (target.origin - shoulder))
## ...and the inverse, for a solved item stored as a target (the guard snapshot the thrusts start from).
func _out_of_reach(side: String, at: Vector3) -> Vector3:
	var shoulder := _g(side + "Arm").origin
	return shoulder + (at - shoulder) / float(reach[side])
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
		"elbow": Vector3(0.6, -1.0, -0.2), "range": ARM_RANGE},
	# the defensive run keeps the board 8 cm nearer: "defensive"'s depth opens its swinging elbow to 54°
	"defensive_run": {"c": Vector3(0.18, -0.10, 0.42), "yaw": 6.0, "tilt": 8.0, "sway": 0.3, "follow": Vector2(0.25, 0.5),
		"elbow": Vector3(0.6, -1.0, -0.2), "range": ARM_RANGE},
	# pushed forward and up, top rim at the eyes
	"block": {"c": Vector3(0.11, 0.02, 0.56), "yaw": 6.0, "tilt": 12.0, "sway": 0.0, "follow": Vector2(0.25, 0.5),
		"elbow": Vector3(0.6, -1.0, -0.2), "range": ARM_RANGE},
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
	# V1.3 placements, each from cook_v13.gd EXPLORE (the hand over a grid on the clip's first pose, least wrist cost): with
	# the hammer grip the shaft leaves the fist about 65° from the forearm, so the forearm has to sit 65° (less the
	# ulnar deviation) off the shaft; a level spear with the hand at the belt is what put V1.2's forearm at 82-96° of
	# pronation. Only the forearm's angle to the shaft lowers the wrist's load (M4.2E.2-HOTFIX); turning the hand about
	# the shaft does not.
	# sentry at ease: the hand at the belly, forearm forward, the shaft upright with the head 17° forward and 6° in (the butt
	# then clears the right thigh: upright in the sagittal plane it touched it, 5.5 cm in) (V1.2: hand at the
	# hip, shaft upright, radial deviation 40°)
	"spear_rest": {"c": Vector3(-0.30, -0.18, 0.26), "dir": Vector3(0.10, 0.94, 0.30), "sway": 0.4,
		"follow": Vector2(0.5, 0.5), "elbow": Vector3(-0.3, -1.0, -0.5), "range": ARM_RANGE},
	# walk: the arm near hanging, the spear trailed at the hip, head forward and 15° up (M4.2E.2 relaxed carry)
	"spear_walk": {"c": Vector3(-0.24, -0.47, 0.12), "dir": Vector3(0.03, 0.26, 0.96), "sway": 0.4,
		"follow": Vector2(0.5, 0.5), "elbow": Vector3(-0.3, -1.0, -0.3), "range": ARM_RANGE},
	"spear_run": {"c": Vector3(-0.24, -0.35, 0.14), "dir": Vector3(0.03, 0.50, 0.86), "sway": 0.25,
		"follow": Vector2(0.5, 0.5), "elbow": Vector3(-0.3, -1.0, -0.3), "range": ARM_RANGE},
	# defensive run: the hand at the hip, wide of it for the butt, the point 22° up and forward
	"spear_defrun": {"c": Vector3(-0.32, -0.38, 0.14), "dir": Vector3(0.06, 0.38, 0.92), "sway": 0.4,
		"follow": Vector2(0.5, 0.5), "elbow": Vector3(-0.3, -1.0, -0.3), "range": ARM_RANGE},
	# guard (V1.3 after review): the underarm guard. The hand rides at the side of the right hip with the elbow bent back
	# about 75°, and the point is 30° up and 3° out at the opponent's face (pointing in, it crossed the caetra) (cook EXPLORE: wrist neutral, roll 0, deviation 0). With
	# the hammer grip a level point needs the forearm angled down along the thigh, i.e. an almost straight arm: V1.3-A
	# had that, elbow 16-25° (technical-artist review: "reads as a carry"). V1.2: hand at the belt, point level.
	"spear_guard": {"c": Vector3(-0.28, -0.41, 0.06), "dir": Vector3(-0.05, 0.50, 0.86), "sway": 0.3,
		"follow": Vector2(0.0, 0.5), "elbow": Vector3(-0.2, -0.8, -0.55), "range": ARM_RANGE},
	# V1.4 high guard, overhand grip (arm RightOver): the hand by the right ear, the elbow out at shoulder height, the point
	# forward and down at the opponent's face, the shaft over the caetra's rim
	# (cook EXPLORE: roll 10°, flexion -5°, deviation -2°, elbow 88°)
	"spear_high": {"arm": "RightOver", "c": Vector3(-0.31, 0.33, 0.04), "dir": Vector3(0.0, -0.30, 0.95), "sway": 0.3,
		"follow": Vector2(0.0, 0.5), "elbow": Vector3(-0.9, 0.15, -0.4), "pull": 3.0, "range": ARM_RANGE},
}

## V1.1 clips. src: V1 clip ("LH_idle" is V1's UAL Idle_Loop), "x/..." an --extra clip, or "attack"/"brace"
## (procedural, on the cooked guard). head: degrees the eyes look down, turned to the threat (+Z). upright: cap on the forward trunk pitch (degrees). raise: hips up (m), feet kept.
## caetra: placement, or [from, to, span s] to move between two. right: weapon placement, or right_from: [clip, share]
## the arm takes that clip's first pose keeping a share of its own (Roman Light V1.1 carry_right).
## hips "keep": the V1 hips as they are (gaits whose legs must stay identical to V1). breath: degrees the chest opens
## and the shoulders rise on each breath (one per loop).
const RECIPES := {
	"LH_idle": {"src": "LH_idle", "loop": true, "head": 4.0, "breath": 1.2},
	"LH_idle_spear": {"src": "LH_idle", "loop": true, "head": 4.0, "breath": 1.2, "caetra": "relaxed", "right": "spear_rest", "open": -7.0},
	"LH_walk_armed": {"src": "LH_walk", "loop": true, "hips": "keep", "caetra": "relaxed", "right": "spear_walk", "open": -7.0},
	"LH_run_armed": {"src": "LH_run", "loop": true, "hips": "keep", "caetra": "relaxed_run", "right": "spear_run", "open": -7.0},
	"LH_defrun": {"src": "LH_run", "loop": true, "hips": "keep", "caetra": "defensive_run", "right": "spear_defrun", "open": 1.0},
	"LH_guard": {"src": "LH_guard", "loop": true, "upright": 7.0, "raise": 0.04, "head": 8.0, "caetra": "defensive",
		"right": "spear_guard", "open": 1.0},
	# V1.4: the high guard, spear overhand by the ear, point at the face over the board's rim
	"LH_guard_high": {"src": "LH_guard", "loop": true, "upright": 7.0, "raise": 0.04, "head": 8.0, "caetra": "defensive",
		"right": "spear_high", "open": 1.0},
	# V1's block (Meshy) drops the head 33 cm and leans 23° aside: V1.1 braces on its own guard instead (BRACE)
	"LH_block": {"src": "brace", "loop": false,
		"caetra": ["defensive", "block", Vector2(0.0, 0.12), Vector2(0.5, 0.8)], "right_from": ["LH_guard", 0.0]},
	"LH_attack": {"src": "attack", "loop": false, "attack": "low"},
	"LH_attack_high": {"src": "attack", "loop": false, "attack": "high"},
	"LH_attack_over": {"src": "attack", "loop": false, "attack": "over"},
}

## Underhand spear thrusts on the V1.2 guard: [time s, value] keys, cubic through the keys. Offsets from the guard's
## own pose: trunk yaw and pitch (degrees, + = toward the left / forward), hips (m, world), right clavicle protraction
## (degrees), the grip (m, world) and the spear direction ("guard" = the guard's own); shield centre offset (m, world).
## The trunk turns left into the strike so the right shoulder carries the hand forward, the hips step 6 cm into it;
## the thrust runs along the shaft. "elbow": where the elbow prefers to point (world), down by the ribs throughout.
const ATTACKS := {
	# low (V1.4, after "too tame"): from the hip guard the hand draws back 24 cm with the chest turned 24° away and the weight
	# back; then in 0.14 s the front foot steps 25 cm, the hips go 20 cm forward and 5 cm down, the trunk turns 30° into it
	# and leans 10°, the right shoulder comes forward and the arm straightens: the hand drives 62 cm (V1.3: 16 cm back,
	# 0.18 s, 40 cm, no step, 18° turn). The point drops from 30° to 10°; held 0.1 s, recovered by 0.95 s
	"low": {
		"length": 0.95,
		"pull": 1.0,
		"phases": {"windup": [0.0, 0.22], "strike": [0.22, 0.36], "follow": [0.36, 0.46], "recover": [0.46, 0.95]},
		"trunk_yaw": [[0.0, 0.0], [0.22, -24.0], [0.36, 30.0], [0.46, 30.0], [0.95, 0.0]],
		"trunk_pitch": [[0.0, 0.0], [0.22, -4.0], [0.36, 10.0], [0.46, 10.0], [0.95, 0.0]],
		"hips_yaw_share": 0.4,
		"hips": [[0.0, Vector3.ZERO], [0.22, Vector3(0.0, 0.0, -0.06)], [0.36, Vector3(0.0, -0.05, 0.20)],
			[0.46, Vector3(0.0, -0.05, 0.20)], [0.56, Vector3(0.0, -0.03, 0.08)], [0.95, Vector3.ZERO]],
		"step": [[0.0, Vector3.ZERO], [0.22, Vector3.ZERO], [0.29, Vector3(0.0, 0.05, 0.12)], [0.36, Vector3(0.0, 0.0, 0.25)],
			[0.5, Vector3(0.0, 0.0, 0.25)], [0.72, Vector3(0.0, 0.04, 0.12)], [0.95, Vector3.ZERO]],
		"clav_r": [[0.0, 0.0], [0.22, -6.0], [0.36, 12.0], [0.46, 12.0], [0.95, 0.0]],
		"grip": [[0.0, Vector3.ZERO], [0.22, Vector3(0.0, 0.0, -0.24)], [0.36, Vector3(-0.04, -0.07, 0.62)],
			[0.46, Vector3(-0.03, -0.07, 0.64)], [0.56, Vector3(-0.025, -0.055, 0.43)], [0.95, Vector3.ZERO]],
		"dir": [[0.0, "guard"], [0.22, "guard"], [0.36, Vector3(0.03, 0.17, 0.98)], [0.46, Vector3(0.03, 0.17, 0.98)],
			[0.95, "guard"]],
		"elbow": [[0.0, Vector3(-0.2, -0.8, -0.55)], [0.22, Vector3(-0.2, -0.7, -0.7)], [0.36, Vector3(-0.5, -0.85, -0.15)],
			[0.46, Vector3(-0.5, -0.85, -0.15)], [0.95, Vector3(-0.2, -0.8, -0.55)]],
		"shield": [[0.0, Vector3.ZERO], [0.22, Vector3(0.03, -0.03, -0.01)], [0.36, Vector3(0.05, 0.0, -0.05)],
			[0.46, Vector3(0.05, 0.0, -0.05)], [0.95, Vector3.ZERO]],
	},
	# high (V1.4): the rising thrust at the face, same build-up: hand 20 cm back and 4 cm down with the chest 24° away, then
	# a 24 cm step, hips 18 cm forward, trunk 28° into it, the hand 62 cm forward and 8 cm up, the point from 30° to 22°
	"high": {
		"length": 1.0,
		"pull": 1.0,
		"phases": {"windup": [0.0, 0.24], "strike": [0.24, 0.39], "follow": [0.39, 0.49], "recover": [0.49, 1.0]},
		"trunk_yaw": [[0.0, 0.0], [0.24, -24.0], [0.39, 28.0], [0.49, 28.0], [1.0, 0.0]],
		"trunk_pitch": [[0.0, 0.0], [0.24, 3.0], [0.39, 2.0], [0.49, 2.0], [1.0, 0.0]],
		"hips_yaw_share": 0.4,
		"hips": [[0.0, Vector3.ZERO], [0.24, Vector3(0.0, -0.04, -0.06)], [0.39, Vector3(0.0, -0.02, 0.18)],
			[0.49, Vector3(0.0, -0.02, 0.18)], [0.59, Vector3(0.0, -0.01, 0.08)], [1.0, Vector3.ZERO]],
		"step": [[0.0, Vector3.ZERO], [0.24, Vector3.ZERO], [0.31, Vector3(0.0, 0.05, 0.12)], [0.39, Vector3(0.0, 0.0, 0.24)],
			[0.53, Vector3(0.0, 0.0, 0.24)], [0.76, Vector3(0.0, 0.04, 0.12)], [1.0, Vector3.ZERO]],
		"clav_r": [[0.0, 0.0], [0.24, -5.0], [0.39, 12.0], [0.49, 12.0], [1.0, 0.0]],
		"grip": [[0.0, Vector3.ZERO], [0.24, Vector3(0.0, -0.04, -0.20)], [0.39, Vector3(-0.04, 0.08, 0.62)],
			[0.49, Vector3(-0.04, 0.08, 0.64)], [0.59, Vector3(-0.03, 0.065, 0.45)], [1.0, Vector3.ZERO]],
		"dir": [[0.0, "guard"], [0.24, "guard"], [0.39, Vector3(0.04, 0.37, 0.93)],
			[0.49, Vector3(0.04, 0.37, 0.93)], [1.0, "guard"]],
		"elbow": [[0.0, Vector3(-0.2, -0.8, -0.55)], [0.24, Vector3(-0.2, -0.7, -0.7)], [0.39, Vector3(-0.5, -0.85, -0.15)],
			[0.49, Vector3(-0.5, -0.85, -0.15)], [1.0, Vector3(-0.2, -0.8, -0.55)]],
		"shield": [[0.0, Vector3.ZERO], [0.24, Vector3(0.03, -0.03, -0.01)], [0.39, Vector3(0.05, -0.03, -0.05)],
			[0.49, Vector3(0.05, -0.03, -0.05)], [1.0, Vector3.ZERO]],
	},
	# over (V1.4): the overhead thrust over the shield rim, overhand grip (sockets.gd spear_over), from the high guard.
	# References (practitioner sources, no period manual): the overarm grip is the way to clear the top of a shield, the
	# point travels down at the face, neck or upper chest, the elbow comes up to shoulder height; its reach comes from the
	# step and the body, not a straight arm (cook EXPLORE: with the overhand grip the wrist is near neutral with the hand
	# above the head and the elbow bent 40-75°, the point 17-33° down; pushed straight forward the wrist runs out, 22-41° off).
	# Wind-up 0.24 s: hand 12 cm back, 5 cm up and 18 cm out to the right (it stays over the turning shoulder), the elbow out, point lifted to 10° down, chest 18° away, weight back. Strike 0.16 s:
	# front foot 26 cm, hips 20 cm forward and 5 cm down, trunk 28° into it and 10° over, the right shoulder forward, the
	# hand 48 cm forward and 3.5 cm down (V1.5: 2.5 cm higher, the shorter arm's wrist ran 0.5° past radial), the point to 25° down over the board's rim. Held 0.12 s, back on the guard by 1.15 s.
	"over": {
		"length": 1.15,
		"pull": 6.0,  # the elbow stays out to the side (it drifted in front of the chest at pull 1)
		"base": "LH_guard_high",
		"arm": "RightOver",
		"phases": {"windup": [0.0, 0.24], "strike": [0.24, 0.40], "follow": [0.40, 0.52], "recover": [0.52, 1.15]},
		"trunk_yaw": [[0.0, 0.0], [0.24, -18.0], [0.40, 28.0], [0.52, 28.0], [1.15, 0.0]],
		"trunk_pitch": [[0.0, 0.0], [0.24, -3.0], [0.40, 10.0], [0.52, 10.0], [1.15, 0.0]],
		"hips_yaw_share": 0.4,
		"hips": [[0.0, Vector3.ZERO], [0.24, Vector3(0.0, 0.0, -0.05)], [0.40, Vector3(0.0, -0.05, 0.20)],
			[0.52, Vector3(0.0, -0.05, 0.20)], [0.66, Vector3(0.0, -0.03, 0.08)], [1.15, Vector3.ZERO]],
		"step": [[0.0, Vector3.ZERO], [0.24, Vector3.ZERO], [0.32, Vector3(0.0, 0.05, 0.13)], [0.40, Vector3(0.0, 0.0, 0.26)],
			[0.56, Vector3(0.0, 0.0, 0.26)], [0.84, Vector3(0.0, 0.04, 0.13)], [1.15, Vector3.ZERO]],
		"clav_r": [[0.0, 0.0], [0.24, -5.0], [0.40, 12.0], [0.52, 12.0], [1.15, 0.0]],
		"grip": [[0.0, Vector3.ZERO], [0.24, Vector3(-0.18, 0.05, -0.14)], [0.40, Vector3(-0.02, -0.035, 0.48)],
			[0.52, Vector3(-0.02, -0.035, 0.50)], [0.66, Vector3(-0.015, -0.03, 0.30)], [1.15, Vector3.ZERO]],
		"dir": [[0.0, "guard"], [0.24, Vector3(0.0, -0.17, 0.98)], [0.40, Vector3(0.02, -0.42, 0.91)],
			[0.52, Vector3(0.02, -0.42, 0.91)], [1.15, "guard"]],
		"elbow": [[0.0, Vector3(-0.9, 0.15, -0.4)], [0.24, Vector3(-0.7, 0.5, -0.5)], [0.40, Vector3(-0.8, -0.1, -0.3)],
			[0.52, Vector3(-0.8, -0.1, -0.3)], [1.15, Vector3(-0.9, 0.15, -0.4)]],
		"shield": [[0.0, Vector3.ZERO], [0.24, Vector3(0.03, 0.0, -0.01)], [0.40, Vector3(0.06, -0.06, -0.04)],
			[0.52, Vector3(0.06, -0.06, -0.04)], [1.15, Vector3.ZERO]],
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
	"clav_l": [[0.0, 0.0], [0.12, 1.0], [0.3, 0.5], [0.5, 0.5], [0.8, 0.0]],  # V1.4: 6/4° rounded the left shoulder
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
	grips = {"Left": S.grip_for(skel, "Left"), "Right": S.grip_for(skel, "Right")}
	for side: String in reach:
		reach[side] = skel.get_bone_rest(ids[side + "ForeArm"]).origin.length() / float(S.FOREARM_V1[side])
	print("GRIPS ", grips, " REACH ", reach)
	arms["Left"] = _arm_setup("Left", S.caetra(grips["Left"]))
	arms["Right"] = _arm_setup("Right", S.spear_diag(grips["Right"]))
	arms["LeftCarry"] = _arm_setup("Left", S.caetra_carry_v14(grips["Left"]))
	arms["RightOver"] = _arm_setup("Right", S.spear_over(grips["Right"]))
	var clips := {}
	var order: Array = RECIPES.keys()
	for g in ["LH_guard_high", "LH_guard"]:
		order.erase(g)
		order.push_front(g)  # the defensive run, the block and the attacks take a cooked guard's arm
	if OS.has_environment("EXPLORE"):  # EXPLORE=<recipe>:<placement>[:dir x,y,z]: hand positions vs wrist cost on its first pose
		var e := OS.get_environment("EXPLORE").split(":")
		_explore(e[0], RIGHT[e[1]], Vector3(e[2].split(",")[0].to_float(), e[2].split(",")[1].to_float(), e[2].split(",")[2].to_float()) if e.size() > 2 else RIGHT[e[1]]["dir"])
		quit()
		return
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
	var err := doc.append_from_file(path, st)  # outside assert: release builds drop the expression
	assert(err == OK, "cannot read " + path)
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
	var grip: Vector3 = grips[side]
	return {"side": side, "grip_local": r_hand.affine_inverse() * grip, "upper": (r_fore.origin - r_arm.origin).length(), "fore": (r_hand.origin - r_fore.origin).length(),
		"grip_inv": (r_hand.affine_inverse() * item_rest).affine_inverse(), "hinge": hinge,
		"rest_upper": _frame_of(up_axis, hinge).inverse() * r_arm.basis,
		"rest_fore": _frame_of(fore_axis, hinge).inverse() * r_fore.basis,
		"straight": r_hand.basis.inverse() * fore_axis, "twist_axis": r_fore.basis.inverse() * fore_axis,
		"palm": r_hand.basis.inverse() * Vector3.DOWN, "thumb": r_hand.basis.inverse() * Vector3.BACK,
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
	target = _in_reach(side, target)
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


## V1.3 anatomical wrist (degrees): the solver's ranges, inside validate.gd's WRIST test limits (flexion 50, extension
## 45, ulnar 32, radial 15, pronation 75, supination 80); and the comfort scale of each: a pose costs (angle / scale)²,
## the spear's direction costs (degrees off / AIM_DEG)², so 6° off weighs as much as 45° of forearm roll.
const ROLL_MAX := 70.0
const FLEX_MAX := 40.0
const ULNAR_MAX := 28.0
const RADIAL_MAX := 12.0
const ROLL_SCALE := 45.0
const FLEX_SCALE := 35.0
const ULNAR_SCALE := 22.0
const RADIAL_SCALE := 8.0
const AIM_DEG := 6.0
## Previous frame (degrees): a change of STEP_DEG in roll, flexion or deviation costs 0.5, so the wrist moves on smoothly
## instead of jumping to another pose of near equal cost.
const STEP_DEG := 8.0


## Pose cost of a hand turn: forearm roll r, wrist flexion f, wrist deviation d (+ ulnar), degrees.
func _comfort(r: float, f: float, d: float) -> float:
	return pow(r / ROLL_SCALE, 2) + pow(f / FLEX_SCALE, 2) + pow(d / (ULNAR_SCALE if d > 0.0 else RADIAL_SCALE), 2)


## The wrist's own turn in the hand's frame: flexion f (palm toward the forearm) then deviation d (+ ulnar), degrees.
func _wrist_turn(arm: Dictionary, f: float, d: float) -> Basis:
	var f0: Vector3 = arm["straight"]
	var af := f0.cross(arm["palm"]).normalized()
	var ad := f0.cross(-(arm["thumb"] as Vector3)).normalized()
	return Basis(ad, deg_to_rad(d)) * Basis(af, deg_to_rad(f))


## Best hand for one elbow: searches roll, flexion and deviation (coarse grid, then a finer one about the best) for the
## least (aim + comfort + continuity) cost. [hn]: the hand with the wrist straight and no roll; [prev]: [roll, flex,
## dev] of the previous frame or []. Returns [cost, hand basis, roll, flex, dev, degrees off].
func _anat_hand(arm: Dictionary, hn: Basis, df: Vector3, item: Vector3, want: Vector3, prev: Array) -> Array:
	var best := [INF]
	for pass_ in 2:
		var r0 := 0.0 if pass_ == 0 else float(best[2])
		var f0 := 0.0 if pass_ == 0 else float(best[3])
		var d0 := 0.0 if pass_ == 0 else float(best[4])
		var rs := range(-7, 8) if pass_ == 0 else range(-3, 4)
		var fs := range(-4, 5) if pass_ == 0 else range(-3, 4)
		var ds := range(-2, 5) if pass_ == 0 else range(-3, 4)
		var step := Vector3(10.0, 10.0, 7.0) if pass_ == 0 else Vector3(2.5, 2.5, 2.0)
		var turns := []
		for i in fs:
			for j in ds:
				var f := clampf(f0 + i * step.y, -FLEX_MAX, FLEX_MAX)
				var d := clampf(d0 + j * step.z, -RADIAL_MAX, ULNAR_MAX)
				var w := _wrist_turn(arm, f, d)
				turns.append([f, d, w * item, w])
		for k in rs:
			var r := clampf(r0 + k * step.x, -ROLL_MAX, ROLL_MAX)
			var b := Basis(df, deg_to_rad(r)) * hn
			var wl := b.inverse() * want
			for t: Array in turns:
				var off := rad_to_deg((t[2] as Vector3).angle_to(wl))
				var cost := pow(off / AIM_DEG, 2) + _comfort(r, t[0], t[1])
				if not prev.is_empty():
					cost += 0.5 * (pow((r - float(prev[0])) / STEP_DEG, 2) + pow((float(t[0]) - float(prev[1])) / STEP_DEG, 2) + pow((float(t[1]) - float(prev[2])) / STEP_DEG, 2))
				if cost < float(best[0]):
					best = [cost, b * (t[3] as Basis), r, t[0], t[1], off]
	return best


## Arm solve that only aims the item: the hand is the forearm's own (no twist on the elbow's hinge), turned within the
## arm's range (_within, lim = [forearm roll, wrist turn] radians) toward the target's +Z, and the elbow is the point on
## its circle from which that lands nearest, with the elbow hint and the previous frame (key) as tie-breakers. The item's
## roll about its +Z follows from the arm instead of being imposed: imposing it twisted the V1.1 guard's forearm 100°
## and the cut's 125° (V1.1 review). Same return as _solve; the strain is the angle the item is still off.
func _solve_within(arm: Dictionary, target: Transform3D, frame: Basis, elbow_hint: Vector3, key: String, lim: Vector2, pull: float) -> Array:
	var side: String = arm["side"]
	target = _in_reach(side, target)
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
		for k in 48:
			var e := shoulder + axis * along + (u * cos(TAU * k / 48.0) + v * sin(TAU * k / 48.0)) * radius
			var du := (e - shoulder).normalized()
			var df := (wrist - e).normalized()
			var bend := du.cross(df)
			var h := bend.normalized() if bend.length() > 0.01 else frame * (arm["hinge"] as Vector3)
			var fb: Basis = _frame_of(df, h) * (arm["rest_fore"] as Basis)
			var hn: Basis = fb * (arm["wrist_rest"] as Basis)
			var got := _anat_hand(arm, hn, df, item, want, (_cont[key][2] as Array) if _cont.has(key) else [])
			# elbow: the hint weighs 2 per unit of pull (cosine), the previous frame's elbow 3: the elbow keeps its side
			var score := -float(got[0]) + 2.0 * pull * du.dot(hint)
			if _cont.has(key):
				score += 3.0 * du.dot(_cont[key][1])
			if score > best:
				best = score
				out = [_frame_of(du, h) * (arm["rest_upper"] as Basis), Basis(df, deg_to_rad(float(got[2])) * 0.5) * fb, got[1], deg_to_rad(float(got[5])), du, [got[2], got[3], got[4]]]
		hand_at = target.origin - (out[2] as Basis) * (arm["grip_local"] as Vector3)
	if key != "":
		_cont[key] = [0.0, out[4], out[5]]
	if OS.has_environment("COOK_WRIST") and key != "":
		_wrist_log.append([key, out[5], rad_to_deg(float(out[3]))])
	return [out[0], out[1], out[2], out[3]]


var _wrist_log := []  # COOK_WRIST: [key, [roll, flex, dev], degrees off] per keyed solve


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
		_guard0 = _guards[ATTACK.get("base", "LH_guard")]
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
	if recipe.has("open"):
		_open_shoulders(float(recipe["open"]))


## V1.4: each clavicle's forward angle in the chest frame (degrees, + = front; T-pose rest -10°), as validate.gd
## _clav_fwd measures it.
func _clav_fwd(side: String) -> float:
	var ci := (_g("Spine2").basis.orthonormalized() * skel.get_bone_global_rest(ids["Spine2"]).basis.orthonormalized().inverse()).inverse()
	var cl: Vector3 = ci * (_g(side + "Arm").origin - _g(side + "Shoulder").origin)
	return rad_to_deg(atan2(cl.z, absf(cl.x)))


## V1.4 posture: a clavicle forward of [cap] degrees turns back about the chest's own vertical line to it, and one
## dropped more than LIFT_MIN below its rest rises about the chest's forward line to it (a dropped clavicle narrows the
## shoulders as much as a forward one). The arm and whatever it carries follow; the arm solves start from there.
const LIFT_MIN := -8.0
func _open_shoulders(cap: float) -> void:
	var chest := _g("Spine2").basis.orthonormalized() * skel.get_bone_global_rest(ids["Spine2"]).basis.orthonormalized().inverse()
	for side: String in ["Left", "Right"]:
		var sign := 1.0 if side == "Left" else -1.0
		for pass_ in 3:  # the angles are measured in the chest frame, not about the bone's own axis: converge
			var over := _clav_fwd(side) - cap
			var drop := LIFT_MIN - _clav_lift(side)
			if over <= 0.05 and drop <= 0.05:
				break
			if over > 0.05:
				_turn(side + "Shoulder", Basis((chest * Vector3.UP).normalized(), deg_to_rad(over) * sign))
			if drop > 0.05:
				_turn(side + "Shoulder", Basis((chest * Vector3.BACK).normalized(), deg_to_rad(drop) * sign))


## V1.4: a clavicle's elevation against its rest in the chest frame (degrees, + = up), validate.gd's shrug.
func _clav_lift(side: String) -> float:
	var chest := _g("Spine2").basis.orthonormalized() * skel.get_bone_global_rest(ids["Spine2"]).basis.orthonormalized().inverse()
	var c := chest.inverse() * (_g(side + "Arm").origin - _g(side + "Shoulder").origin).normalized()
	var c0 := (skel.get_bone_global_rest(ids[side + "Arm"]).origin - skel.get_bone_global_rest(ids[side + "Shoulder"]).origin).normalized()
	return rad_to_deg(asin(clampf(c.y, -1.0, 1.0)) - asin(clampf(c0.y, -1.0, 1.0)))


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
	_wrist_log = []
	# V1.3: a loop is solved twice and the second pass kept, so its first frame follows its last one (the solve follows
	# the previous frame: one pass left the run's seam 17-23° apart)
	for rep_ in (2 if recipe["loop"] else 1):
		frames = []
		_wrist_log = []
		_cook_frames(name, recipe, count, times, specs, fks, fk_mean, fk_turn, own, mean, rolls, frames)
	if OS.has_environment("COOK_WRIST"):
		for k in ["Right", "Left"]:
			var rows := _wrist_log.filter(func(x): return x[0] == k)
			if rows.is_empty():
				continue
			var lo := [INF, INF, INF]
			var hi := [-INF, -INF, -INF]
			var off := 0.0
			for x: Array in rows:
				for j in 3:
					lo[j] = minf(lo[j], float(x[1][j]))
					hi[j] = maxf(hi[j], float(x[1][j]))
				off = maxf(off, float(x[2]))
			print("WRIST %s %s roll %.0f..%.0f flex %.0f..%.0f dev %.0f..%.0f off<=%.1f" % [name, k, lo[0], hi[0], lo[1], hi[1], lo[2], hi[2], off])
	if name in ["LH_guard", "LH_guard_high"]:  # an attack starts and ends on its guard's pose, kit placements included
		_body(recipe, times[0])
		# V1.3: the guard clip's own first frame (its arm solves follow the previous frame, so a fresh solve can land on
		# another elbow: the thrusts then ended 7-16° off the guard)
		for b in ["RightShoulder", "RightArm", "RightForeArm", "RightHand", "LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand"]:
			var q: Array = frames[0]["rot"][b]
			skel.set_bone_pose_rotation(ids[b], Quaternion(q[0], q[1], q[2], q[3]))
		skel.force_update_all_bone_transforms()
		var f0 := Transform3D(_chest_frame(CAETRA["defensive"]["follow"]), _g("Spine2").origin)
		var item := _item_now(arms[_specs(recipe)["Right"][2]])
		var board := _item_now(arms["Left"])
		board.origin = _out_of_reach("Left", board.origin)  # V1.5: stored as targets, unscaled
		_guard0 = {"caetra": f0.affine_inverse() * board, "grip": _out_of_reach("Right", item.origin), "dir": item.basis.z.normalized(),
			"right_local": {}}
		for b in ["RightShoulder", "RightArm", "RightForeArm", "RightHand", "LeftArm", "LeftForeArm", "LeftHand"]:  # V1.3: both arms
			_guard0["right_local"][b] = skel.get_bone_pose_rotation(ids[b])
		_guards[name] = _guard0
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
		s["Right"] = [{"follow": Vector2.ZERO, "elbow": Vector3(-0.6, -0.8, -0.2), "range": ARM_RANGE, "pull": ATTACK["pull"]}, null, ATTACK.get("arm", "Right")]
		return s
	if recipe.has("caetra"):
		var c: Variant = recipe["caetra"]
		if c is Array:
			s["Left"] = [CAETRA[c[0]], CAETRA[c[1]], "Left"]
		elif not CAETRA[c].get("fk", false):
			s["Left"] = [CAETRA[c], null, "Left"]
	if recipe.has("right") and not RIGHT[recipe["right"]].get("fk", false):
		s["Right"] = [RIGHT[recipe["right"]], null, RIGHT[recipe["right"]].get("arm", "Right")]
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
	var keep: Dictionary = _guards[spec[0]]["right_local"] if _guards.has(spec[0]) else _cache_pose(spec[0])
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


## V1.4 caetra carry: the board's face turned about the wrist so the forearm runs CARRY_BEHIND degrees behind its plane
## (the hand at the handle, 6 cm behind the face; the forearm's skin then clears the board's back): V1.3 turned the hand
## once per clip and the swinging forearm came out through the board.
const CARRY_BEHIND := 15.0
func _carry_clear() -> void:
	var n := _item_now(arms["LeftCarry"]).basis.z.normalized()
	var d := (_g("LeftForeArm").origin - _g("LeftHand").origin).normalized()  # wrist -> elbow
	var k := d.cross(n)
	if k.length() < 1e-4:
		return
	var delta := asin(clampf(d.dot(n), -1.0, 1.0)) + deg_to_rad(CARRY_BEHIND)
	_set_global("LeftHand", Basis(k.normalized(), delta) * _g("LeftHand").basis.orthonormalized())


# ---- spear thrusts ---------------------------------------------------------------------------------------------
var _guard0 := {}  # the attack's guard's first pose: grip, blade direction, shield centre (_length sets it)
var _guards := {}  # guard clip -> its _guard0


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
	var guard: Dictionary = RECIPES[ATTACK.get("base", "LH_guard")]
	assert(not _guard0.is_empty(), "cook the guard before its attack")
	_body(guard, 0.0)
	var yaw: float = _key(ATTACK["trunk_yaw"], t)
	var lead := _g("LeftFoot")  # V1.4: the front foot steps (world offset keys), the rear foot stays planted
	_move_hips(_key(ATTACK["hips"], t), yaw * float(ATTACK["hips_yaw_share"]))
	if ATTACK.has("step"):
		_legs({"Left": Transform3D(lead.basis, lead.origin + (_key(ATTACK["step"], t) as Vector3))})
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


## EXPLORE: on the recipe's first pose, the right hand over a grid of centres around the placement's (chest frame, m),
## aiming [dir]: prints each centre with its solve (cost, roll, flexion, deviation, degrees off, elbow flexion).
func _explore(recipe_name: String, spec: Dictionary, dir: Vector3) -> void:
	_body(RECIPES[recipe_name], 0.0)
	var frame := _chest_frame(spec["follow"])
	var c0: Vector3 = spec["c"]
	if OS.has_environment("EXPLORE_C"):  # another grid centre, "x,y,z" in the chest frame
		var p := OS.get_environment("EXPLORE_C").split(",")
		c0 = Vector3(p[0].to_float(), p[1].to_float(), p[2].to_float())
	var rows := []
	for ix in range(-2, 3):
		for iy in range(-3, 4):
			for iz in range(-3, 4):
				var c := c0 + Vector3(ix * 0.04, iy * 0.05, iz * 0.05)
				var target := Transform3D(frame * _item_basis(dir, 0.0), _g("Spine2").origin + frame * c)
				_cont = {}
				_wrist_log = []
				var got := _solve(arms[spec.get("arm", "Right")], target, frame, spec["elbow"], "x", _lim(spec), float(spec.get("pull", ELBOW_PULL)))
				var w: Array = _cont["x"][2]
				var du: Vector3 = _cont["x"][1]
				var hand: Basis = got[2]
				var df := (got[1] as Basis) * Vector3.ZERO
				# elbow flexion (0 = straight): angle between the solved upper arm and forearm (bones run along +Y)
				var elbow := rad_to_deg((got[0] as Basis).y.angle_to((got[1] as Basis).y))
				rows.append([_comfort(w[0], w[1], w[2]) + pow(rad_to_deg(float(got[3])) / AIM_DEG, 2), c, w, rad_to_deg(float(got[3])), elbow])
	rows.sort_custom(func(a, b): return a[0] < b[0])
	var seen := {}
	for r: Array in rows:  # the best centre at each height
		var y := snappedf((r[1] as Vector3).y, 0.01)
		if seen.has(y):
			continue
		seen[y] = true
		if OS.has_environment("EXPLORE_ALL"):
			print("EXA c %s cost %.2f roll %.0f flex %.0f dev %.0f off %.1f elbow %.0f" % [r[1], r[0], r[2][0], r[2][1], r[2][2], r[3], r[4]])
			continue
		print("EXP y %.2f cost %.2f c %s roll %.0f flex %.0f dev %.0f off %.1f elbow %.0f" % [y, r[0], r[1], r[2][0], r[2][1], r[2][2], r[3], r[4]])


## One pass over a clip's frames (V1.2's frame loop, unchanged): appends each frame's snapshot to [frames].
func _cook_frames(name: String, recipe: Dictionary, count: int, times: Array[float], specs: Dictionary, fks: Dictionary, fk_mean: Dictionary, fk_turn: Dictionary, own: Dictionary, mean: Dictionary, rolls: Dictionary, frames: Array) -> void:
	for i in count:
		var t := times[i]
		_body(recipe, t)
		if recipe.has("right_from"):
			_right_from(recipe["right_from"])
		for side: String in specs:
			var spec: Dictionary = specs[side][0]
			var target := _target(side, specs[side], recipe, i, t, own, mean, rolls[side])
			var held := _local_arm(side) if recipe["src"] != "attack" else ["Arm", "ForeArm", "Hand"].map(func(b): return _guard0["right_local"][side + b])
			var hint: Vector3 = _key(ATTACK["elbow"], t) if recipe["src"] == "attack" and side == "Right" else spec["elbow"]
			# V1.3: every arm solve follows its previous frame (V1.2 only the thrust's)
			_apply_arm(side, _solve(arms[specs[side][2]], target, _chest_frame(spec["follow"]), hint,
				side if _lim(spec) != Vector2.ZERO else "", _lim(spec), float(spec.get("pull", ELBOW_PULL))))
			if recipe["src"] == "attack":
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
			if fks[side][1] == "LeftCarry":
				_carry_clear()
		frames.append(_snap())
