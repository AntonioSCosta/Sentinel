extends SceneTree
## Viriato V1: cooks his presentation clips from the V1 kit body (build_kit.py) and writes them, with the kit's carriers
## and the baked paths of every hand-carried item, as JSON for inject_clips.py and the review scene.
## Nothing of the Lusitanian Heavy is changed: the arm solver below (pose access, body layers, the two-bone arm with
## the anatomical wrist of V1.3, the shoulder posture of V1.4) is copied unchanged from lusitanian_heavy/godot/
## cook_v15.gd; the recipes, the placements, the keyed clips and their engine are Viriato's.
##
## Two loadouts (data/viriato-integration.json): skirmish, two LUS-EQ-005 javelins (the right hand's to throw, the
## left's a spare), the caetra on the back and the falcata sheathed at the left hip; melee, the falcata and the caetra.
## The gaits are Quaternius UAL CC0 clips retargeted by convert_rig.py (lighter and quicker than the Meshy walk and run
## of the Lusitanian Heavy); the guard keeps the V1 Meshy stance, straightened; the throw, the reload, the draw, the
## block and both cuts are keyed here, compact, on the cooked pose they start from and end on.
##
## Keyed clips: body keys (trunk yaw and pitch, hips, the lead foot's step, right clavicle) on a cooked base pose, and
## per hand either an item path ("within": the item's centre and +Z keyed in the chest frame, the arm solved inside its
## anatomical range, as the Lusitanian Heavy thrusts) or a hand path ("exact": the hand keyed on items, sockets and
## snapshots, for the hand-overs of the draw). Every clip starts on its base pose and ends on its end pose, arms
## included, so it joins the loops either side without a pop.
##
## usage: godot --headless --path <this folder> -s cook_viriato.gd -- --glb <viriato_v1_kit.glb>
##        --extra <ual1.glb>,<ual2.glb> --sockets <viriato_kit_sockets.json> --out <clips.json>
##        COOK_WRIST=1 prints each solved arm's forearm roll, wrist flexion and deviation per clip.

const S := preload("vir_sockets.gd")
const P := "mixamorig_"
var grips := {"Left": S.GRIP_LEFT, "Right": S.GRIP_RIGHT}
var reach := {"Left": 1.0, "Right": 1.0}  # the solver's arm scaling (cook_v15.gd): 1 on Viriato's own rig
var kit_rest := {}  # rest socket -> [bone, model-space rest Transform3D] (build_kit.py)

## Placements in the chest frame (Spine2's origin; x left, y up, z forward; turned by follow.x of its yaw and follow.y
## of its lean), the cook_v15.gd format: "c" centre, "dir" the item's +Z (pole, blade) or "yaw"/"tilt" the board's
## face, "sway" the share of the clip's own hand swing kept, "elbow" where the elbow prefers to point, "range" the
## arm's range; "fk": the clip's own arm, the hand turned once so the item points along "dir" (or the board's face) on
## average. "arm": the hold (vir_sockets.gd) the hand has on the item.
const PLACE := {
	# melee: the caetra at the flank on the back of the hand (Lusitanian Heavy carry), the falcata hanging point down
	"caetra_relaxed": {"arm": "LeftCarry", "fk": true, "yaw": 80.0, "tilt": 0.0, "follow": Vector2(0.5, 0.5), "sway": 0.55},
	"caetra_relaxed_walk": {"arm": "LeftCarry", "fk": true, "yaw": 70.0, "tilt": 0.0, "follow": Vector2(0.5, 0.5), "sway": 0.55},
	"caetra_relaxed_run": {"arm": "LeftCarry", "fk": true, "yaw": 60.0, "tilt": 0.0, "follow": Vector2(0.5, 0.5), "sway": 0.25},
	# guard: the board nearer the chest than the Lusitanian Heavy's (0.44 m, not 0.50) and a little higher: compact
	"caetra_def": {"arm": "Left", "c": Vector3(0.16, -0.08, 0.44), "yaw": 8.0, "tilt": 8.0, "sway": 0.3,
		"follow": Vector2(0.25, 0.5), "elbow": Vector3(0.6, -1.0, -0.2), "range": ARM_RANGE},
	"caetra_def_run": {"arm": "Left", "c": Vector3(0.17, -0.05, 0.38), "yaw": 10.0, "tilt": 8.0, "sway": 0.3,
		"follow": Vector2(0.25, 0.5), "elbow": Vector3(0.6, -1.0, -0.2), "range": ARM_RANGE},
	"falcata_rest": {"arm": "Right", "fk": true, "dir": Vector3(-0.25, -0.55, 0.8), "follow": Vector2(0.5, 0.5), "sway": 0.6},
	"falcata_walk": {"arm": "Right", "fk": true, "dir": Vector3(-0.3, -0.55, 0.78), "follow": Vector2(0.5, 0.5), "sway": 0.7},
	# guard: the fist at the belt in front of the right hip, elbow bent near 65°, the blade raised 58° with the point
	# forward beside the board's rim (EXPLORE: wrist neutral there; the Lusitanian Heavy's level point needed the ulnar
	# deviation at its end and a straight arm)
	"falcata_guard": {"arm": "Right", "c": Vector3(-0.27, -0.29, 0.16), "dir": Vector3(-0.08, 0.85, 0.52), "sway": 0.3,
		"follow": Vector2(0.0, 0.5), "elbow": Vector3(-0.2, -1.0, -0.15), "range": ARM_RANGE},
	"falcata_run": {"arm": "Right", "c": Vector3(-0.23, -0.30, 0.22), "dir": Vector3(-0.25, 0.25, 0.93), "sway": 0.45,
		"follow": Vector2(0.5, 0.5), "elbow": Vector3(-0.15, -1.0, -0.3), "range": ARM_RANGE},
	# skirmish: at rest the javelin held at the waist, leaning forward and in, ready (EXPLORE: wrist neutral, elbow
	# 88°; upright at the hip needed the wrist flexed 40°); at the walk and the run trailed at the hip, point up
	"jav_rest": {"arm": "RightJav", "c": Vector3(-0.16, -0.20, 0.27), "dir": Vector3(0.15, 0.88, 0.45), "sway": 0.4,
		"follow": Vector2(0.5, 0.5), "elbow": Vector3(-0.3, -1.0, -0.4), "range": ARM_RANGE},
	"jav_walk": {"arm": "RightJav", "c": Vector3(-0.25, -0.30, 0.12), "dir": Vector3(0.02, 0.50, 0.87), "sway": 0.45,
		"follow": Vector2(0.5, 0.5), "elbow": Vector3(-0.3, -1.0, -0.3), "range": ARM_RANGE},
	"jav_run": {"arm": "RightJav", "c": Vector3(-0.21, -0.34, 0.15), "dir": Vector3(0.02, 0.36, 0.93), "sway": 0.3,
		"follow": Vector2(0.5, 0.5), "elbow": Vector3(-0.3, -1.0, -0.3), "range": ARM_RANGE},
	# the spare in the left fist, low on its shaft, carried on the clip's own arm with the point forward and up
	"jav_spare": {"arm": "LeftJav", "fk": true, "dir": Vector3(0.10, 0.20, 0.97), "follow": Vector2(0.5, 0.5), "sway": 0.55},
	"jav_spare_run": {"arm": "LeftJav", "fk": true, "dir": Vector3(0.10, 0.55, 0.83), "follow": Vector2(0.5, 0.5), "sway": 0.3},
}

## Loop clips: src (a clip of the kit body, "x/..." an --extra clip), loop, hips "keep" (gaits: legs as the source),
## upright cap (degrees), raise (m), head (degrees the eyes look down), breath (degrees), open (clavicle forward cap,
## degrees: negative opens the chest), right/left placements, kit (what each carrier holds).
const SKIRMISH := {"R": "javelin", "L": "javelin_spare", "back": "caetra", "hip": "falcata"}
const MELEE := {"R": "falcata", "L": "caetra", "hip": "scabbard_empty"}
const RECIPES := {
	"VIR_idle": {"src": "x/U_idle", "loop": true, "head": 1.0, "breath": 1.0, "open": -9.0, "right": "jav_rest", "left": "jav_spare", "kit": SKIRMISH},
	"VIR_walk": {"src": "x/U_walk", "loop": true, "hips": "keep", "head": 2.0, "open": -8.0, "right": "jav_walk", "left": "jav_spare", "kit": SKIRMISH},
	"VIR_run": {"src": "x/U_jog", "loop": true, "hips": "keep", "head": 3.0, "open": -6.0, "right": "jav_run", "left": "jav_spare_run", "kit": SKIRMISH},
	"VIR_idle_melee": {"src": "x/U_idle", "loop": true, "head": 1.0, "breath": 1.0, "open": -9.0, "right": "falcata_rest", "left": "caetra_relaxed", "kit": MELEE},
	"VIR_walk_melee": {"src": "x/U_walk", "loop": true, "hips": "keep", "head": 2.0, "open": -8.0, "right": "falcata_walk", "left": "caetra_relaxed_walk", "kit": MELEE},
	"VIR_run_melee": {"src": "x/U_jog", "loop": true, "hips": "keep", "head": 3.0, "open": 0.0, "right": "falcata_run", "left": "caetra_def_run", "kit": MELEE},
	"VIR_guard": {"src": "VIR_guard", "loop": true, "upright": 4.0, "raise": 0.03, "head": 5.0, "open": 0.0, "right": "falcata_guard", "left": "caetra_def", "kit": MELEE},
}

## Keyed clips (engine above). Item anchors: "back"/"scabbard" (the rest sockets on their bones), ["pull", d] (the
## scabbard's frame moved d out along the blade), ["c", centre, dir] (chest frame), ["board", centre, yaw, tilt, roll],
## ["rel", offset, dir or "base"] (from the base pose's item), ["snap", recipe, side] (a cooked clip's first-frame item),
## "base" (the base's own). Hand keys (exact): ["base"], ["snap", recipe], ["item", item, hold].
const KEYED := {
	# the board punches out and up in 0.10 s, takes the hit with the hips sinking, back on the guard at 0.7 s
	"VIR_block": {"base": "VIR_guard", "length": 0.7, "kit": MELEE,
		"phases": {"raise": [0.0, 0.10], "impact": [0.10, 0.32], "recover": [0.32, 0.7]},
		"hips": [[0.0, Vector3.ZERO], [0.10, Vector3(0.0, -0.025, 0.02)], [0.26, Vector3(0.0, -0.045, -0.02)], [0.42, Vector3(0.0, -0.035, -0.01)], [0.7, Vector3.ZERO]],
		"trunk_pitch": [[0.0, 0.0], [0.10, 3.0], [0.26, 1.0], [0.7, 0.0]],
		"L": {"mode": "within", "hold": "Left", "keys": [[0.0, "base"], [0.10, ["board", Vector3(0.11, 0.0, 0.50), 6.0, 13.0, 0.0]],
			[0.30, ["board", Vector3(0.11, -0.01, 0.47), 6.0, 12.0, 0.0]], [0.7, "base"]],
			"elbow": [[0.0, Vector3(0.6, -1.0, -0.2)], [0.7, Vector3(0.6, -1.0, -0.2)]]}},
	# the falcata's cut, from the hip guard: the hand up beside the right ear with the blade raised back (not wound far
	# behind the head), then down across the body in 0.14 s with a short step, the board pulled in, back by 0.9 s
	"VIR_cut": {"base": "VIR_guard", "length": 0.9, "kit": MELEE,
		"phases": {"windup": [0.0, 0.24], "strike": [0.24, 0.38], "follow": [0.38, 0.48], "recover": [0.48, 0.9]},
		"trunk_yaw": [[0.0, 0.0], [0.24, -18.0], [0.38, 18.0], [0.48, 22.0], [0.9, 0.0]],
		"trunk_pitch": [[0.0, 0.0], [0.24, -3.0], [0.38, 3.0], [0.48, 5.0], [0.9, 0.0]],
		"hips_yaw_share": 0.4,
		"hips": [[0.0, Vector3.ZERO], [0.24, Vector3(0.0, 0.0, -0.03)], [0.38, Vector3(0.0, -0.04, 0.09)], [0.48, Vector3(0.0, -0.045, 0.10)], [0.9, Vector3.ZERO]],
		"step": [[0.0, Vector3.ZERO], [0.22, Vector3.ZERO], [0.30, Vector3(0.0, 0.04, 0.08)], [0.38, Vector3(0.0, 0.0, 0.15)], [0.55, Vector3(0.0, 0.0, 0.15)], [0.75, Vector3(0.0, 0.03, 0.07)], [0.9, Vector3.ZERO]],
		"clav_r": [[0.0, 0.0], [0.24, -6.0], [0.38, 10.0], [0.48, 10.0], [0.9, 0.0]],
		"R": {"mode": "within", "hold": "Right", "pull": 0.6, "keys": [[0.0, "base"],
			[0.10, ["rel", Vector3(-0.06, 0.14, -0.06), Vector3(-0.25, 0.95, 0.15)]],
			[0.24, ["rel", Vector3(-0.04, 0.36, -0.18), Vector3(-0.2, 0.8, -0.56)]],
			[0.38, ["rel", Vector3(0.03, 0.08, 0.20), Vector3(0.05, 0.70, 0.71)]],
			[0.48, ["rel", Vector3(0.06, -0.22, 0.02), Vector3(0.50, 0.38, 0.78)]], [0.9, "base"]],
			"elbow": [[0.0, Vector3(-0.6, -0.8, -0.2)], [0.10, Vector3(-0.7, -0.3, -0.3)], [0.24, Vector3(-0.7, 0.4, -0.3)],
				[0.38, Vector3(-0.3, 0.8, 0.4)], [0.48, Vector3(-0.4, -0.4, 0.4)], [0.9, Vector3(-0.6, -0.8, -0.2)]]},
		"L": {"mode": "within", "hold": "Left", "keys": [[0.0, "base"], [0.24, ["rel", Vector3(0.0, 0.02, 0.02), "base"]],
			[0.38, ["rel", Vector3(0.06, -0.04, -0.08), "base"]], [0.48, ["rel", Vector3(0.08, -0.04, -0.09), "base"]], [0.9, "base"]],
			"elbow": [[0.0, Vector3(0.6, -1.0, -0.2)], [0.9, Vector3(0.6, -1.0, -0.2)]]}},
	# the point thrust: the hand draws back 16 cm with the chest turned away, then drives 42 cm in 0.12 s with a step
	"VIR_thrust": {"base": "VIR_guard", "length": 0.8, "kit": MELEE,
		"phases": {"windup": [0.0, 0.20], "strike": [0.20, 0.32], "follow": [0.32, 0.42], "recover": [0.42, 0.8]},
		"trunk_yaw": [[0.0, 0.0], [0.20, -14.0], [0.32, 20.0], [0.42, 20.0], [0.8, 0.0]],
		"trunk_pitch": [[0.0, 0.0], [0.20, -2.0], [0.32, 6.0], [0.42, 6.0], [0.8, 0.0]],
		"hips_yaw_share": 0.4,
		"hips": [[0.0, Vector3.ZERO], [0.20, Vector3(0.0, 0.0, -0.04)], [0.32, Vector3(0.0, -0.04, 0.13)], [0.42, Vector3(0.0, -0.04, 0.13)], [0.8, Vector3.ZERO]],
		"step": [[0.0, Vector3.ZERO], [0.20, Vector3.ZERO], [0.26, Vector3(0.0, 0.04, 0.10)], [0.32, Vector3(0.0, 0.0, 0.19)], [0.48, Vector3(0.0, 0.0, 0.19)], [0.66, Vector3(0.0, 0.03, 0.09)], [0.8, Vector3.ZERO]],
		"clav_r": [[0.0, 0.0], [0.20, -5.0], [0.32, 12.0], [0.42, 12.0], [0.8, 0.0]],
		"R": {"mode": "within", "hold": "Right", "keys": [[0.0, "base"], [0.20, ["rel", Vector3(0.0, 0.02, -0.16), "base"]],
			[0.32, ["rel", Vector3(0.04, -0.03, 0.34), Vector3(-0.05, 0.60, 0.80)]], [0.42, ["rel", Vector3(0.04, -0.03, 0.35), Vector3(-0.05, 0.60, 0.80)]], [0.8, "base"]],
			"elbow": [[0.0, Vector3(-0.2, -1.0, -0.15)], [0.20, Vector3(-0.2, -0.8, -0.6)], [0.32, Vector3(-0.5, -0.85, -0.15)], [0.42, Vector3(-0.5, -0.85, -0.15)], [0.8, Vector3(-0.2, -1.0, -0.15)]]},
		"L": {"mode": "within", "hold": "Left", "keys": [[0.0, "base"], [0.32, ["rel", Vector3(0.04, -0.02, -0.06), "base"]], [0.42, ["rel", Vector3(0.04, -0.02, -0.06), "base"]], [0.8, "base"]],
			"elbow": [[0.0, Vector3(0.6, -1.0, -0.2)], [0.8, Vector3(0.6, -1.0, -0.2)]]}},
	# the javelin throw: raised to the ear, drawn back with the left side to the target and the spare pointing at it,
	# a step and the hips, chest and shoulder in turn, released at 0.60 s a little above the shoulder, 35° up; no deep
	# crouch, no spin (the UAL OverhandThrow was both)
	"VIR_throw": {"base": "VIR_idle", "length": 1.45, "kit": SKIRMISH, "events": {"release": 0.60},
		"carriers": [[0.60, "javelin", "released"]],
		"phases": {"raise": [0.0, 0.28], "draw": [0.28, 0.46], "throw": [0.46, 0.60], "follow": [0.60, 0.74], "recover": [0.74, 1.45]},
		"trunk_yaw": [[0.0, 0.0], [0.28, -28.0], [0.46, -40.0], [0.60, 16.0], [0.74, 24.0], [1.45, 0.0]],
		"trunk_pitch": [[0.0, 0.0], [0.28, -2.0], [0.46, -6.0], [0.60, 6.0], [0.74, 11.0], [1.45, 0.0]],
		"hips_yaw_share": 0.45,
		"hips": [[0.0, Vector3.ZERO], [0.46, Vector3(0.0, -0.01, -0.06)], [0.60, Vector3(0.0, -0.03, 0.14)], [0.74, Vector3(0.0, -0.04, 0.16)], [1.05, Vector3(0.0, -0.02, 0.07)], [1.45, Vector3.ZERO]],
		"step": [[0.0, Vector3.ZERO], [0.40, Vector3.ZERO], [0.49, Vector3(0.0, 0.05, 0.12)], [0.57, Vector3(0.0, 0.0, 0.25)], [0.95, Vector3(0.0, 0.0, 0.25)], [1.2, Vector3(0.0, 0.04, 0.12)], [1.45, Vector3.ZERO]],
		"clav_r": [[0.0, 0.0], [0.46, -8.0], [0.60, 12.0], [0.74, 12.0], [1.45, 0.0]],
		"R": {"mode": "within", "hold": "RightJav", "keys": [[0.0, "base"],
			[0.14, ["c", Vector3(-0.20, -0.08, 0.16), Vector3(0.10, 0.91, 0.39)]],
			[0.28, ["c", Vector3(-0.28, 0.36, 0.00), Vector3(0.06, -0.17, 0.98)]],
			[0.46, ["c", Vector3(-0.24, 0.26, -0.16), Vector3(0.02, 0.30, 0.95)]],
			[0.60, ["c", Vector3(-0.30, 0.36, 0.10), Vector3(0.06, 0.05, 0.997)]],
			[0.67, ["c", Vector3(-0.15, 0.30, 0.36), Vector3(0.0, -0.5, 0.87)]], [1.45, "base"]],
			"free_after": [0.68, 1.25],
			"elbow": [[0.0, Vector3(-0.3, -1.0, -0.4)], [0.14, Vector3(-0.5, -0.9, -0.3)], [0.28, Vector3(-0.6, -0.8, -0.1)], [0.46, Vector3(-0.5, -0.8, -0.4)],
				[0.60, Vector3(-0.5, -0.7, 0.4)], [0.67, Vector3(-0.4, -0.8, 0.3)], [1.45, Vector3(-0.3, -1.0, -0.4)]]},
		"L": {"mode": "within", "hold": "LeftJav", "keys": [[0.0, "base"],
			[0.28, ["c", Vector3(0.21, 0.02, 0.44), Vector3(0.05, 0.82, 0.57)]],
			[0.46, ["c", Vector3(0.22, 0.05, 0.46), Vector3(0.05, 0.82, 0.57)]],
			[0.62, ["c", Vector3(0.24, -0.22, 0.20), Vector3(0.10, 0.61, 0.79)]], [1.45, "base"]],
			"elbow": [[0.0, Vector3(0.4, -1.0, -0.3)], [0.28, Vector3(0.7, -0.7, -0.1)], [0.62, Vector3(0.4, -1.0, -0.3)], [1.45, Vector3(0.4, -1.0, -0.3)]]}},
	# the right hand takes the spare from the left in front of the belly, each hand at its own place on the shaft
	"VIR_reload": {"base": "VIR_idle", "length": 0.9, "kit": {"R": "none", "L": "javelin_spare", "back": "caetra", "hip": "falcata"},
		"carriers": [[0.33, "javelin_spare", "R"]],
		"phases": {"reach": [0.0, 0.30], "take": [0.30, 0.36], "return": [0.36, 0.9]},
		"trunk_yaw": [[0.0, 0.0], [0.30, 8.0], [0.9, 0.0]],
		"trunk_pitch": [[0.0, 0.0], [0.30, 5.0], [0.9, 0.0]],
		"R": {"mode": "within", "hold": "RightJav", "keys": [[0.0, "base"], [0.30, ["c", Vector3(0.03, -0.20, 0.36), Vector3(0.10, 0.97, 0.20)]],
			[0.36, ["c", Vector3(0.02, -0.19, 0.36), Vector3(0.10, 0.97, 0.20)]], [0.9, "base"]],
			"elbow": [[0.0, Vector3(-0.3, -1.0, -0.4)], [0.33, Vector3(-0.6, -0.8, 0.0)], [0.9, Vector3(-0.3, -1.0, -0.4)]]},
		"L": {"mode": "within", "hold": "LeftJav", "keys": [[0.0, "base"], [0.30, ["c", Vector3(0.03, -0.20, 0.36), Vector3(0.10, 0.97, 0.20)]],
			[0.36, ["c", Vector3(0.03, -0.20, 0.36), Vector3(0.10, 0.97, 0.20)]], [0.9, "base"]],
			"elbow": [[0.0, Vector3(0.4, -1.0, -0.3)], [0.33, Vector3(0.6, -0.8, 0.0)], [0.9, Vector3(0.4, -1.0, -0.3)]]}},
	# skirmish -> melee, both javelins thrown: the left hand reaches over its shoulder to the board's rim, lifts it off
	# the sling and swings it round the left side to the front, where the right hand steadies it by its rim while the
	# left slides into the grip; the right hand then draws the falcata across the body and both come to the guard
	"VIR_draw": {"base": "VIR_idle", "end": "VIR_guard", "length": 1.9, "body_blend": [0.8, 1.6],
		"kit": {"R": "none", "L": "none", "back": "caetra", "hip": "falcata"},
		"carriers": [[0.40, "caetra", "L"], [0.86, "caetra", "R"], [1.02, "caetra", "L"], [1.30, "falcata", "R"]],
		"phases": {"reach": [0.0, 0.40], "swing": [0.40, 0.80], "regrip": [0.80, 1.02], "draw": [1.02, 1.55], "guard": [1.55, 1.9]},
		"trunk_yaw": [[0.0, 0.0], [0.40, -10.0], [0.75, 12.0], [1.1, 0.0], [1.30, 14.0], [1.55, -6.0], [1.9, 0.0]],
		"trunk_pitch": [[0.0, 0.0], [0.40, -2.0], [0.75, 2.0], [1.30, 6.0], [1.9, 0.0]],
		"hips_yaw_share": 0.3,
		"items": {
			"caetra": [[0.0, "back"], [0.40, "back"], [0.55, ["board", Vector3(0.24, 0.14, -0.06), 110.0, 10.0, 0.0]],
				[0.75, ["board", Vector3(0.28, 0.0, 0.24), 55.0, 5.0, 0.0]], [0.95, ["board", Vector3(0.18, -0.05, 0.38), 15.0, 6.0, 0.0]],
				[1.25, ["snap", "VIR_guard", "Left"]], [1.9, ["snap", "VIR_guard", "Left"]]],
			"falcata": [[0.0, "scabbard"], [1.30, "scabbard"], [1.50, ["pull", 0.64]], [1.75, ["snap", "VIR_guard", "Right"]], [1.9, ["snap", "VIR_guard", "Right"]]]},
		"L": {"mode": "exact", "keys": [[0.0, ["base"]], [0.40, ["item", "caetra", "LeftRim"]], [0.86, ["item", "caetra", "LeftRim"]],
			[1.02, ["item", "caetra", "Left"]], [1.9, ["item", "caetra", "Left"]]],
			"elbow": [[0.0, Vector3(0.4, -1.0, -0.3)], [0.40, Vector3(0.6, 0.6, -0.4)], [0.75, Vector3(0.8, -0.4, -0.3)], [1.02, Vector3(0.6, -1.0, -0.2)], [1.9, Vector3(0.6, -1.0, -0.2)]]},
		"R": {"mode": "exact", "keys": [[0.0, ["base"]], [0.50, ["base"]], [0.86, ["item", "caetra", "RightRim"]], [1.02, ["item", "caetra", "RightRim"]],
			[1.30, ["item", "falcata", "Right"]], [1.9, ["item", "falcata", "Right"]]],
			"elbow": [[0.0, Vector3(-0.3, -1.0, -0.4)], [0.86, Vector3(-0.3, -0.8, 0.6)], [1.30, Vector3(-0.3, -0.9, 0.3)], [1.50, Vector3(-0.6, 0.2, 0.0)], [1.9, Vector3(-0.2, -1.0, -0.15)]]}},
}


var snaps := {}  # recipe -> first cooked frame: {"local": bone -> Quaternion, "hips": Vector3, "hands"/"items": side -> chest-local Transform3D, "arms": side -> hold}
var K: Dictionary = {}  # the keyed clip being cooked
var _body_cache := {}  # recipe -> [bone -> [rotation, position]] of its body layers at t = 0 (keyed bases and ends)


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
	var sock: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args["sockets"]))["sockets"]
	for k: String in sock:
		kit_rest[k] = [String(sock[k]["bone"]).trim_prefix(P), _xform(sock[k]["model_rest_gltf"])]
	arms["Left"] = _arm_setup("Left", S.caetra())
	arms["LeftCarry"] = _arm_setup("Left", S.caetra_carry())
	arms["Right"] = _arm_setup("Right", S.falcata())
	arms["RightJav"] = _arm_setup("Right", S.javelin("Right"))
	arms["LeftJav"] = _arm_setup("Left", S.javelin("Left", -S.LEFT_JAV_LOW))
	if OS.has_environment("EXPLORE"):  # EXPLORE=<recipe>:<placement>[:x,y,z dir]: hand centres vs wrist cost, first pose
		var e := OS.get_environment("EXPLORE").split(":")
		var spec: Dictionary = PLACE[e[1]]
		var d: Vector3 = spec["dir"]
		if e.size() > 2:
			var p := e[2].split(",")
			d = Vector3(p[0].to_float(), p[1].to_float(), p[2].to_float())
		_explore(e[0], spec, d)
		quit()
		return
	var clips := {}
	for name: String in RECIPES:  # loops first: the keyed clips start and end on their cooked first frames
		clips[name] = _cook(name, RECIPES[name])
		print("COOKED ", name, " ", clips[name]["times"].size(), " frames")
	_rim_holds()
	if OS.has_environment("EXPLORE_DRAW"):  # the draw's grasps: rim holds and the scabbard's roll vs the wrist
		_explore_draw()
		quit()
		return
	if OS.has_environment("EXPLORE_KEY"):  # EXPLORE_KEY=<keyed clip>:<R|L>: each hand key vs nearby blade directions
		var e := OS.get_environment("EXPLORE_KEY").split(":")
		_explore_key(e[0], e[1], e.size() > 2 and e[2] == "pos")
		quit()
		return
	var items := {}
	for name: String in KEYED:
		var got := _cook_keyed(name, KEYED[name])
		clips[name] = got[0]
		items[name] = got[1]
		print("COOKED ", name, " ", clips[name]["times"].size(), " frames")
	var phases := {}
	var events := {}
	var kit := {}
	for name: String in KEYED:
		phases[name] = KEYED[name]["phases"]
		events[name] = {"events": KEYED[name].get("events", {}), "carriers": KEYED[name].get("carriers", [])}
		kit[name] = KEYED[name]["kit"]
	for name: String in RECIPES:
		kit[name] = RECIPES[name]["kit"]
	var holds := {}
	for k: String in arms:  # each hold as the item's transform in its hand bone's rest frame
		var side: String = arms[k]["side"]
		holds[k] = {"bone": P + side + "Hand", "item_in_hand": _flat((arms[k]["grip_inv"] as Transform3D).affine_inverse())}
	var clip_holds := {}  # clip -> side -> the hold its hand has on what it carries
	for name: String in RECIPES:
		clip_holds[name] = snaps[name]["arms"]
	for name: String in KEYED:
		var h: Dictionary = (snaps[KEYED[name]["base"]]["arms"] as Dictionary).duplicate()
		for side: String in ["Left", "Right"]:
			if KEYED[name].has(side.left(1)) and KEYED[name][side.left(1)].has("hold"):
				h[side] = KEYED[name][side.left(1)]["hold"]
		clip_holds[name] = h
	var doc := {"fps": HZ, "attack_phases": phases, "events": events, "kit": kit, "holds": holds, "clip_holds": clip_holds, "item_paths": items,
		"placements": _placements_used(), "clips": clips}
	FileAccess.open(args["out"], FileAccess.WRITE).store_string(JSON.stringify(doc))
	print("WROTE ", args["out"])
	quit()


func _xform(m: Array) -> Transform3D:
	var r: Array = m
	return Transform3D(Basis(Vector3(r[0][0], r[1][0], r[2][0]), Vector3(r[0][1], r[1][1], r[2][1]), Vector3(r[0][2], r[1][2], r[2][2])),
		Vector3(r[0][3], r[1][3], r[2][3]))


func _flat(t: Transform3D) -> Array:
	return [t.basis.x.x, t.basis.x.y, t.basis.x.z, t.basis.y.x, t.basis.y.y, t.basis.y.z, t.basis.z.x, t.basis.z.y, t.basis.z.z,
		t.origin.x, t.origin.y, t.origin.z]


func _placements_used() -> Dictionary:
	var d := {}
	for k: String in PLACE:
		d[k] = {"arm": PLACE[k]["arm"], "fk": PLACE[k].get("fk", false)}
	return d


## Rim holds for the draw: the left fist on the rim point nearest its shoulder with the board on its back socket, the
## right fist on the rim point nearest it with the board at the draw's front key (the hand-over).
func _rim_holds() -> void:
	_body(RECIPES["VIR_idle"], 0.0)
	var back := _socket("caetra_back")
	var p := back.affine_inverse() * _g("LeftArm").origin
	arms["LeftRim"] = _arm_setup("Left", S.caetra_rim("Left", atan2(p.y, p.x)))
	var front: Transform3D = _anchor(["board", Vector3(0.18, -0.05, 0.38), 15.0, 6.0, 0.0], 0.0, "Left")
	var q := front.affine_inverse() * _g("RightArm").origin
	arms["RightRim"] = _arm_setup("Right", S.caetra_rim("Right", 0.0))  # EXPLORE_DRAW: the wrist's best rim angle (0.27 vs 2.0 at the nearest point)
	print("RIM left %.0f° right %.0f°" % [rad_to_deg(atan2(p.y, p.x)), rad_to_deg(atan2(q.y, q.x))])


## A rest socket now: its bone's pose times the socket's rest offset from that bone.
func _socket(name: String) -> Transform3D:
	var bone: String = kit_rest[name][0]
	return _g(bone) * skel.get_bone_global_rest(ids[bone]).affine_inverse() * (kit_rest[name][1] as Transform3D)


## The rigid chest frame (Spine2's origin, turned with it): the frame of the keyed clips.
func _chest() -> Transform3D:
	return Transform3D(_chest_frame(Vector2.ONE), _g("Spine2").origin)


# ---- loop clips (cook_v15.gd's _cook, on PLACE) ------------------------------------------------------------------------
func _length(recipe: Dictionary) -> float:
	return player.get_animation(recipe["src"]).length


## Body layers of a recipe at t (everything but the arms): cook_v15.gd's, without its attack and brace sources.
func _body(recipe: Dictionary, t: float) -> void:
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


## side -> [spec, null, hold] for the arms a recipe solves (IK).
func _specs(recipe: Dictionary) -> Dictionary:
	var s := {}
	for side: String in ["Left", "Right"]:
		var k := String(recipe.get(side.to_lower(), ""))
		if k != "" and not PLACE[k].get("fk", false):
			s[side] = [PLACE[k], null, PLACE[k]["arm"]]
	return s


## side -> [spec, hold, wanted item +Z in the chest frame] for the arms a recipe carries on their own clip (fk).
func _fk_specs(recipe: Dictionary) -> Dictionary:
	var s := {}
	for side: String in ["Left", "Right"]:
		var k := String(recipe.get(side.to_lower(), ""))
		if k != "" and PLACE[k].get("fk", false):
			var spec: Dictionary = PLACE[k]
			s[side] = [spec, spec["arm"], _normal(spec) if spec.has("yaw") else (spec["dir"] as Vector3).normalized()]
	return s


## The item target of one IK arm at frame i (cook_v15.gd's _target; boards by "yaw", poles and blades by "dir").
func _target(side: String, entry: Array, recipe: Dictionary, i: int, t: float, own: Dictionary, mean: Dictionary, roll: float) -> Transform3D:
	var spec: Dictionary = entry[0]
	var frame := _chest_frame(spec["follow"])
	var chest := _g("Spine2").origin
	var sway := float(spec["sway"]) * ((own[side][i] as Vector3) - (mean[side] as Vector3)) if recipe["loop"] else Vector3.ZERO
	var centre: Vector3 = spec["c"]
	if spec.has("yaw"):
		var normal := _normal(spec)
		var x := normal.cross(Vector3.UP).normalized().rotated(normal, roll)
		return Transform3D(frame * Basis(x, normal.cross(x), normal), chest + frame * (centre + sway))
	return Transform3D(frame * _item_basis(spec["dir"], roll), chest + frame * (centre + sway))


func _cook(name: String, recipe: Dictionary) -> Dictionary:
	var length := _length(recipe)
	var count := maxi(2, ceili(length * HZ) + 1)
	var times: Array[float] = []
	for i in count:
		times.append(length * i / (count - 1))
	var own := {"Left": [], "Right": []}
	var mean := {"Left": Vector3.ZERO, "Right": Vector3.ZERO}
	var specs := _specs(recipe)
	var fks := _fk_specs(recipe)
	var fk_mean := {}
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
	var fk_dir := {}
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
	var fk_turn := {}
	for side: String in fks:
		var fk: Dictionary = fks[side][0]
		var arm: Dictionary = arms[fks[side][1]]
		var item: Vector3 = (arm["grip_inv"] as Transform3D).affine_inverse().basis.z.normalized()
		var lim := Vector2(deg_to_rad(float(fk.get("max_roll", 30.0))), deg_to_rad(float(fk.get("max_turn", 35.0))))
		var got := _within(item, (arm["straight"] as Vector3).normalized(), (fk_dir[side] as Vector3).normalized(), lim)
		fk_turn[side] = [got[0], got[1]]
	var frames := []
	_cont = {}
	_wrist_log = []
	for rep_ in (2 if recipe["loop"] else 1):  # a loop's second pass follows its own last frame (cook_v15.gd)
		frames = []
		_wrist_log = []
		for i in count:
			var t := times[i]
			_body(recipe, t)
			for side: String in specs:
				var spec: Dictionary = specs[side][0]
				var target := _target(side, specs[side], recipe, i, t, own, mean, rolls[side])
				_apply_arm(side, _solve(arms[specs[side][2]], target, _chest_frame(spec["follow"]), spec["elbow"],
					side if _lim(spec) != Vector2.ZERO else "", _lim(spec), float(spec.get("pull", ELBOW_PULL))))
			for side: String in fks:
				_blend_arm(side, fk_mean[side], float(fks[side][0].get("sway", 1.0)))
				var hand := _g(side + "Hand").basis.orthonormalized() * (fk_turn[side][0] as Basis)
				var fore := _g(side + "ForeArm")
				_set_global(side + "ForeArm", Basis((_g(side + "Hand").origin - fore.origin).normalized(), float(fk_turn[side][1]) * 0.5) * fore.basis.orthonormalized())
				_set_global(side + "Hand", hand)
				if fks[side][1] == "LeftCarry":
					_carry_clear()
			frames.append(_snap())
	_wrist_report(name)
	_snapshot(name, recipe, frames[0])
	var rot := {}
	for b: String in ids:
		rot[b] = frames.map(func(f): return f["rot"][b])
		_keep_alive(b, rot[b], times, length)
	return {"loop": recipe["loop"], "length": length, "times": times, "rot": rot, "hips": frames.map(func(f): return f["hips"])}


func _wrist_report(name: String) -> void:
	if not OS.has_environment("COOK_WRIST"):
		return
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
		if OS.get_environment("COOK_WRIST") == "frames":  # every frame's wrist, for the keyed clips' timing
			var line := ""
			for x: Array in rows:
				line += "%.0f/%.0f/%.0f:%.0f " % [x[1][0], x[1][1], x[1][2], x[2]]
			print("WRISTF %s %s %s" % [name, k, line])


func _apply_frame(f: Dictionary) -> void:
	for b: String in ids:
		var q: Array = f["rot"][b]
		skel.set_bone_pose_rotation(ids[b], Quaternion(q[0], q[1], q[2], q[3]))
	skel.set_bone_pose_position(ids["Hips"], Vector3(f["hips"][0], f["hips"][1], f["hips"][2]))
	skel.force_update_all_bone_transforms()


## A cooked clip's first frame, kept for the keyed clips: every bone, each hand and its item in the chest frame.
func _snapshot(name: String, recipe: Dictionary, f: Dictionary) -> void:
	_apply_frame(f)
	var chest_inv := _chest().affine_inverse()
	var s := {"local": {}, "hips": skel.get_bone_pose_position(ids["Hips"]), "hands": {}, "items": {}, "arms": {}}
	for b: String in ids:
		s["local"][b] = skel.get_bone_pose_rotation(ids[b])
	for side: String in ["Left", "Right"]:
		var hold: String = PLACE[recipe[side.to_lower()]]["arm"]
		s["arms"][side] = hold
		s["hands"][side] = chest_inv * _g(side + "Hand")
		s["items"][side] = chest_inv * _item_now(arms[hold])
	snaps[name] = s


# ---- keyed clips ---------------------------------------------------------------------------------------------------
func _ks(keys: Variant, t: float, default: Variant) -> Variant:
	return _key(keys, t) if keys is Array and not (keys as Array).is_empty() else default


func _val(v: Variant) -> Variant:
	return v


## The body of a keyed clip at t: its base's first cooked frame (blended to its end's over "body_blend"), then the trunk,
## hips and step keys (cook_v15.gd's _attack_body).
func _keyed_body(t: float) -> void:
	var base: Dictionary = snaps[K["base"]]
	var end: Dictionary = snaps[K.get("end", K["base"])]
	var w := 0.0
	if K.has("body_blend"):
		w = smoothstep(float(K["body_blend"][0]), float(K["body_blend"][1]), t)
	for b: String in ids:
		skel.set_bone_pose_rotation(ids[b], (base["local"][b] as Quaternion).slerp(end["local"][b], w))
	skel.set_bone_pose_position(ids["Hips"], (base["hips"] as Vector3).lerp(end["hips"], w))
	skel.force_update_all_bone_transforms()
	var yaw: float = _ks(K.get("trunk_yaw"), t, 0.0)
	var lead := _g("LeftFoot")
	_move_hips(_ks(K.get("hips"), t, Vector3.ZERO), yaw * float(K.get("hips_yaw_share", 0.4)))
	if K.has("step"):
		_legs({"Left": Transform3D(lead.basis, lead.origin + (_key(K["step"], t) as Vector3))})
	var rest_yaw := yaw * (1.0 - float(K.get("hips_yaw_share", 0.4)))
	var pitch: float = _ks(K.get("trunk_pitch"), t, 0.0)
	var axis := (_g("Neck").origin - _g("Hips").origin).normalized()
	for b: String in SPINE:
		_turn(b, Basis(axis, deg_to_rad(rest_yaw) / 3.0) * Basis(Vector3.RIGHT, deg_to_rad(pitch) / 3.0))
	_turn("RightShoulder", Basis(Vector3.UP, deg_to_rad(float(_ks(K.get("clav_r"), t, 0.0)))))
	var head := float(RECIPES[K.get("end", K["base"])].get("head", 0.0)) if w > 0.5 else float(RECIPES[K["base"]].get("head", 0.0))
	_head(head)


## An item anchor now (skeleton space): see KEYED.
func _anchor(a: Variant, t: float, side: String) -> Transform3D:
	var chest := _chest()
	if a is String:
		if a == "back":
			return _socket("caetra_back")
		if a == "scabbard":
			return _socket("scabbard")
		return chest * (snaps[K["base"]]["items"][side] as Transform3D)  # "base"
	var v: Array = a
	match String(v[0]):
		"pull":
			return _socket("scabbard") * Transform3D(Basis(), Vector3(0.0, 0.0, -float(v[1])))
		"c":
			return chest * Transform3D(_item_basis(v[2], 0.0), v[1])
		"board":
			var spec := {"yaw": v[2], "tilt": v[3]}
			var n := _normal(spec)
			var x := n.cross(Vector3.UP).normalized().rotated(n, deg_to_rad(float(v[4])))
			return chest * Transform3D(Basis(x, n.cross(x), n), v[1])
		"snap":
			return chest * (snaps[v[1]]["items"][v[2]] as Transform3D)
		"rel":
			var b: Transform3D = snaps[K["base"]]["items"][side]
			var d: Vector3 = b.basis.z if v[2] is String else (v[2] as Vector3).normalized()
			return chest * Transform3D(_item_basis(d, 0.0), b.origin + (v[1] as Vector3))
	assert(false, "unknown anchor %s" % [a])
	return Transform3D()


## Cubic through keyed transforms (each evaluated now by [eval]): origins Catmull-Rom in time, bases spherical cubic.
func _path(keys: Array, t: float, eval: Callable) -> Transform3D:
	var j := 0
	while j < keys.size() - 2 and t > float(keys[j + 1][0]):
		j += 1
	var t0: float = keys[j][0]
	var t1: float = keys[j + 1][0]
	var w := clampf((t - t0) / maxf(t1 - t0, 1e-6), 0.0, 1.0)
	var a: Transform3D = eval.call(j)
	if _same(keys[j][1], keys[j + 1][1]):  # a hold: the neighbours' tangents made it bulge (the sheathed falcata fell out)
		return a
	var b: Transform3D = eval.call(j + 1)
	var pa: Transform3D = eval.call(j - 1) if j > 0 and not _same(keys[j - 1][1], keys[j][1]) else a  # out of a hold at rest
	var pb: Transform3D = eval.call(j + 2) if j + 2 < keys.size() and not _same(keys[j + 2][1], keys[j + 1][1]) else b
	var pt := float(keys[j - 1][0]) - t0 if pa != a else -0.1
	var qt := float(keys[j + 2][0]) - t0 if pb != b else (t1 - t0) + 0.1
	var o := a.origin.cubic_interpolate_in_time(b.origin, pa.origin, pb.origin, w, t1 - t0, pt, qt)
	var qa := a.basis.get_rotation_quaternion()
	var qb := b.basis.get_rotation_quaternion()
	var qpa := pa.basis.get_rotation_quaternion()
	var qpb := pb.basis.get_rotation_quaternion()
	return Transform3D(Basis(qa.spherical_cubic_interpolate_in_time(qb, qpa, qpb, w, t1 - t0, pt, qt)), o)


## Two keyed anchors alike (a String and an Array never are; == between them is an error).
func _same(a: Variant, b: Variant) -> bool:
	return typeof(a) == typeof(b) and a == b


## An item's keyed path now (the draw's caetra and falcata).
func _item_at(item: String, t: float) -> Transform3D:
	var keys: Array = K["items"][item]
	return _path(keys, t, func(j): return _anchor(keys[j][1], t, ""))


## A hand key now (exact mode): the hand on a keyed item in a hold, or a snapshot's hand.
func _hand_key(k: Array, t: float, side: String) -> Transform3D:
	match String(k[0]):
		"base":
			return _chest() * (snaps[K["base"]]["hands"][side] as Transform3D)
		"snap":
			return _chest() * (snaps[k[1]]["hands"][side] as Transform3D)
		"item":
			return _item_at(k[1], t) * (arms[k[2]]["grip_inv"] as Transform3D)
	assert(false, "unknown hand key %s" % [k])
	return Transform3D()


## Exact mode: the hand now. Between two keys on the same item the hand slides over the item in the item's own frame
## (the left fist from the rim to the grip while the right steadies the board); otherwise it follows the cubic path.
func _hand_at(spec: Dictionary, t: float, side: String) -> Transform3D:
	var keys: Array = spec["keys"]
	var j := 0
	while j < keys.size() - 2 and t > float(keys[j + 1][0]):
		j += 1
	var ka: Array = keys[j][1]
	var kb: Array = keys[j + 1][1]
	if ka[0] == "item" and kb[0] == "item" and ka[1] == kb[1] and ka[2] != kb[2]:
		var w := smoothstep(float(keys[j][0]), float(keys[j + 1][0]), t)
		var ra: Transform3D = arms[ka[2]]["grip_inv"]
		var rb: Transform3D = arms[kb[2]]["grip_inv"]
		var rel := Transform3D(Basis(ra.basis.get_rotation_quaternion().slerp(rb.basis.get_rotation_quaternion(), w)), ra.origin.lerp(rb.origin, w))
		return _item_at(ka[1], t) * rel
	return _path(keys, t, func(i): return _hand_key(keys[i][1], t, side))


## One keyed clip: [clip, item paths]. Each keyed hand is solved per frame after the body; the clip's two ends are
## blended onto its base and end poses' own arms over the first and last 0.12-0.2 s (cook_v15.gd's attack ends).
func _cook_keyed(name: String, spec: Dictionary) -> Array:
	K = spec
	var length := float(spec["length"])
	var count := ceili(length * HZ * 2.0) + 1  # the strikes are fast: twice the frame rate, as the Lusitanian Heavy's
	var times: Array[float] = []
	for i in count:
		times.append(length * i / (count - 1))
	var frames := []
	var paths := {}
	_cont = {}
	_wrist_log = []
	var base: Dictionary = snaps[spec["base"]]
	var end: Dictionary = snaps[spec.get("end", spec["base"])]
	var freed := {}  # side -> the arm's last solved local rotations, for "free_after"
	for i in count:
		var t := times[i]
		_keyed_body(t)
		for side: String in ["Left", "Right"]:
			if not spec.has(side.left(1)):
				continue
			var hs: Dictionary = spec[side.left(1)]
			var frame := _chest_frame(Vector2.ONE)
			var hint: Vector3 = _key(hs["elbow"], t)
			var solved: Array
			if hs.has("free_after") and t >= float(hs["free_after"][0]):  # the hand empty: its arm back to the end's
				var w := smoothstep(float(hs["free_after"][0]), float(hs["free_after"][1]), t)
				var held_free := []
				for k in 3:
					held_free.append((freed[side][k] as Quaternion).slerp(end["local"][side + ["Arm", "ForeArm", "Hand"][k]], w))
				_blend_arm(side, held_free, 0.0)
				continue
			if hs["mode"] == "within":
				var keys: Array = hs["keys"]
				var target := _path(keys, t, func(j): return _anchor(keys[j][1], t, side))
				solved = _solve(arms[hs["hold"]], target, frame, hint, side, Vector2(deg_to_rad(ARM_RANGE.x), deg_to_rad(ARM_RANGE.y)), float(hs.get("pull", ELBOW_PULL)))
			else:
				var hand := _hand_at(hs, t, side)
				if not paths.has(side + "_target"):
					paths[side + "_target"] = []
				paths[side + "_target"].append(_flat(hand))  # the keyed hand, for validate_viriato.gd's contact check
				var arm: Dictionary = arms["Left" if side == "Left" else "Right"]
				solved = _solve(arm, hand * (arm["grip_inv"] as Transform3D).affine_inverse(), frame, hint, side)
			_apply_arm(side, solved)
			var held := []
			var w_in := smoothstep(0.0, 0.12, t)
			var w_out := smoothstep(length - 0.2, length, t)
			for b in ["Arm", "ForeArm", "Hand"]:
				held.append((base["local"][side + b] as Quaternion).slerp(end["local"][side + b], w_out))
			_blend_arm(side, held, w_in * (1.0 - w_out))
			freed[side] = _local_arm(side)
		if spec.has("items"):
			for item: String in spec["items"]:
				if not paths.has(item):
					paths[item] = []
				paths[item].append(_flat(_item_at(item, t)))
		for side: String in ["Left", "Right"]:  # every hold's item where the hand is now (hand-carried items)
			if spec.has(side.left(1)):
				var hs: Dictionary = spec[side.left(1)]
				var key := side + "_hand"
				if not paths.has(key):
					paths[key] = []
				var hold: String = hs.get("hold", "Left" if side == "Left" else "Right")
				paths[key].append(_flat(_item_now(arms[hold])))
		frames.append(_snap())
	_wrist_report(name)
	var rot := {}
	for b: String in ids:
		rot[b] = frames.map(func(f): return f["rot"][b])
		_keep_alive(b, rot[b], times, length)
	return [{"loop": false, "length": length, "times": times, "rot": rot, "hips": frames.map(func(f): return f["hips"])},
		{"times": times, "paths": paths}]


## EXPLORE (cook_v15.gd's, on PLACE): on the recipe's first pose, the hand over a grid of centres around the
## placement's (chest frame), aiming [dir]; prints the best centre at each height with its wrist and elbow.
func _explore(recipe_name: String, spec: Dictionary, dir: Vector3) -> void:
	_body(RECIPES[recipe_name], 0.0)
	var frame := _chest_frame(spec["follow"])
	var c0: Vector3 = spec["c"]
	if OS.get_environment("EXPLORE_C") != "":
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
				var got := _solve(arms[spec["arm"]], target, frame, spec["elbow"], "x", _lim(spec), float(spec.get("pull", ELBOW_PULL)))
				var w: Array = _cont["x"][2]
				var elbow := rad_to_deg((got[0] as Basis).y.angle_to((got[1] as Basis).y))
				rows.append([_comfort(w[0], w[1], w[2]) + pow(rad_to_deg(float(got[3])) / AIM_DEG, 2), c, w, rad_to_deg(float(got[3])), elbow])
	rows.sort_custom(func(a, b): return a[0] < b[0])
	var seen := {}
	for r: Array in rows:
		var y := snappedf((r[1] as Vector3).y, 0.01)
		if seen.has(y):
			continue
		seen[y] = true
		print("EXP y %.2f cost %.2f c %s roll %.0f flex %.0f dev %.0f off %.1f elbow %.0f" % [y, r[0], r[1], r[2][0], r[2][1], r[2][2], r[3], r[4]])


## EXPLORE_KEY: at each keyed hand target of a "within" hand, the item's direction turned up to 45° about the chest's
## up and side axes; prints the keyed one and the three cheapest (wrist comfort, aim miss, and the turn from the key).
func _explore_key(clip: String, s: String, pos: bool) -> void:
	K = KEYED[clip]
	var side := "Left" if s == "L" else "Right"
	var hs: Dictionary = K[s]
	for key: Array in hs["keys"]:
		if key[1] is String:
			continue
		var t := float(key[0])
		if OS.get_environment("EXPLORE_T") != "" and not OS.get_environment("EXPLORE_T").split(",").has("%.2f" % t):
			continue
		_keyed_body(t)
		var frame := _chest_frame(Vector2.ONE)
		var chest := _chest()
		var target := _anchor(key[1], t, side)
		var d0 := target.basis.z
		var rows := []
		var cands := []  # [world dir, chest-frame offset of the hand]
		if pos:  # the hand moved up to 6 cm and the item turned up to 15°, together
			for ix in range(-1, 2):
				for iy in range(-1, 2):
					for iz in range(-1, 2):
						for iyaw in range(-1, 2):
							for ip in range(-1, 2):
								cands.append([d0.rotated(chest.basis.y.normalized(), deg_to_rad(iyaw * 15.0)).rotated(chest.basis.x.normalized(), deg_to_rad(ip * 15.0)), Vector3(ix, iy, iz) * 0.06])
		else:
			for iy in range(-6, 7):
				for ip in range(-6, 7):
					cands.append([d0.rotated(chest.basis.y.normalized(), deg_to_rad(iy * 7.5)).rotated(chest.basis.x.normalized(), deg_to_rad(ip * 7.5)), Vector3.ZERO])
		for cand: Array in cands:
			var d: Vector3 = cand[0]
			_cont = {}
			_wrist_log = []
			var got := _solve(arms[hs["hold"]], Transform3D(_item_basis(d, 0.0), target.origin + chest.basis * (cand[1] as Vector3)), frame,
				_key(hs["elbow"], t), "x", Vector2(deg_to_rad(ARM_RANGE.x), deg_to_rad(ARM_RANGE.y)), float(hs.get("pull", ELBOW_PULL)))
			var w: Array = _cont["x"][2]
			var off := rad_to_deg(float(got[3]))
			var turn := rad_to_deg(d.angle_to(d0)) + (cand[1] as Vector3).length() * 100.0  # 1 cm weighs as 1°
			# the arm's shape as validate_viriato.gd reads it: elevation from the trunk's down line, elbow flexion
			var up_arm := (got[0] as Basis).y.normalized()
			var elev := rad_to_deg(up_arm.angle_to(-chest.basis.y.normalized()))
			var flex := rad_to_deg(up_arm.angle_to((got[1] as Basis).y.normalized()))
			var shape := 100.0 if elev > 120.0 or flex > 145.0 or flex < 10.0 else 0.0
			rows.append([_comfort(w[0], w[1], w[2]) + pow(off / AIM_DEG, 2) + pow(turn / 20.0, 2) + shape,
				[(chest.basis.inverse() * d).normalized(), cand[1]] if pos else (chest.basis.inverse() * d).normalized(), w + [elev, flex], off, turn, turn == 0.0])
		rows.sort_custom(func(a, b): return a[0] < b[0])
		for r: Array in rows.filter(func(r): return r[5]) + rows.slice(0, 3):
			print("KEY %s %s t %.2f %s cost %.2f dir %s roll %.0f flex %.0f dev %.0f elev %.0f elbow %.0f off %.1f turn %.0f" % [clip, s, t,
				"keyed" if r[5] else "best ", r[0], r[1], r[2][0], r[2][1], r[2][2], r[2][3], r[2][4], r[3], r[4]])


## Wrist as validate_viriato.gd reads it (lusitanian_heavy/validate.gd _wrist_parts): [flexion, ulnar, pronation].
func _wrist_now(side: String) -> Array:
	var gr := func(b: String) -> Transform3D: return skel.get_bone_global_rest(ids[b])
	var s := _g(side + "Arm").origin
	var e := _g(side + "ForeArm").origin
	var hand := _g(side + "Hand")
	var fd := (hand.origin - e).normalized()
	var rb: Basis = (gr.call(side + "Hand") as Transform3D).basis.orthonormalized().inverse()
	var f0 := rb * ((gr.call(side + "Hand") as Transform3D).origin - (gr.call(side + "ForeArm") as Transform3D).origin).normalized()
	var fh := hand.basis.orthonormalized().inverse() * fd
	var flex := rad_to_deg(atan2(-fh.dot(rb * Vector3.DOWN), fh.dot(f0)))
	var ulnar := rad_to_deg(atan2(fh.dot(rb * Vector3.BACK), fh.dot(f0)))
	var up := s - e
	var ref := up - fd * up.dot(fd)
	var thumb := hand.basis.orthonormalized() * (rb * Vector3.BACK)
	var tp := thumb - fd * thumb.dot(fd)
	var pron := 0.0
	if ref.length() > 1e-4 and tp.length() > 1e-4:
		pron = rad_to_deg(ref.normalized().signed_angle_to(tp.normalized(), fd)) * (1.0 if side == "Left" else -1.0)
	return [flex, ulnar, pron]


## Cost of a wrist against validate_viriato.gd's limits: each part over its limit, squared (1 = at the limit).
func _wrist_cost(w: Array) -> float:
	return pow(w[0] / (50.0 if w[0] > 0.0 else 45.0), 2) + pow(w[1] / (32.0 if w[1] > 0.0 else 15.0), 2) + pow(w[2] / (75.0 if w[2] > 0.0 else 80.0), 2)


## The elbow hint (of 12 around the arm) with the least wrist cost for an exact grasp at t: [cost, wrist, hint].
func _best_hint(side: String, arm: Dictionary, t: float, item_at: Callable) -> Array:
	var best := [INF, [], Vector3.ZERO]
	var sx := 1.0 if side == "Left" else -1.0
	for h: Vector3 in [Vector3(0.4, -1, -0.4), Vector3(0.4, -1, 0.4), Vector3(0.8, -0.4, 0), Vector3(0.8, 0.4, 0), Vector3(0.4, 0.6, -0.6),
			Vector3(0.4, 0.6, 0.6), Vector3(0, -1, 0.8), Vector3(0, -0.4, 1), Vector3(-0.3, -0.8, 0.6), Vector3(0.2, -0.2, -1), Vector3(0.6, 0.8, 0), Vector3(0, -1, 0)]:
		_keyed_body(t)
		var hint := Vector3(h.x * sx, h.y, h.z)
		var got := _solve(arm, item_at.call(), _chest_frame(Vector2.ONE), hint, "")
		_apply_arm(side, got)
		var w := _wrist_now(side)
		if _wrist_cost(w) < float(best[0]):
			best = [_wrist_cost(w), w.map(func(x): return snappedf(x, 1.0)), hint]
	best[1].append(best[2])
	return best


## EXPLORE_DRAW: the hold of each draw grasp that keeps the wrist inside anatomy over its keyed moments: the left rim
## grasp on the back and while carrying the board round, the right rim grasp in front, and the scabbard's roll about
## its own axis for the right hand on the hilt. Prints each candidate's worst wrist over its moments.
func _explore_draw() -> void:
	K = KEYED["VIR_draw"]
	var sets := [["Left", [0.40, 0.55, 0.75, 0.86], "L"], ["Right", [0.86, 0.95, 1.02], "R"]]
	for st: Array in sets:
		var side: String = st[0]
		var rows := []
		for ti in 12:
			var theta := ti * TAU / 12.0
			var base := S.caetra_rim(side, theta)
			var u := Vector3(cos(theta), sin(theta), 0.0)
			var tg := Vector3(-sin(theta), cos(theta), 0.0)
			var rim := u * S.RIM_R
			for fl in 4:  # palm on either face, either way along the rim
				var turn := Basis() if fl == 0 else Basis(tg, PI) if fl == 1 else Basis(u, PI) if fl == 2 else Basis(Vector3(0, 0, 1), PI) * Basis(tg, PI)
				var flip := Transform3D(turn, rim - turn * rim)  # the board turned about the grasp point
				var arm := _arm_setup(side, base * flip.affine_inverse())
				var worst := 0.0
				var parts := []
				for t: float in st[1]:
					var bw := _best_hint(side, arm, t, func(): return _item_at("caetra", t))
					worst = maxf(worst, float(bw[0]))
					parts.append(bw[1])
				rows.append([worst, rad_to_deg(theta), fl, parts])
		rows.sort_custom(func(a, b): return a[0] < b[0])
		for r: Array in rows.slice(0, 4):
			print("DRAW %s rim theta %.0f flip %d worst %.2f wrists %s" % [side, r[1], r[2], r[0], r[3]])
	var rows := []
	for ri in 24:
		var roll := ri * TAU / 24.0
		var worst := 0.0
		var parts := []
		for t: float in [1.30, 1.42, 1.50]:
			var bw := _best_hint("Right", arms["Right"], t, func(): return _item_at("falcata", t) * Transform3D(Basis(Vector3(0, 0, 1), roll), Vector3.ZERO))
			worst = maxf(worst, float(bw[0]))
			parts.append(bw[1])
		rows.append([worst, rad_to_deg(roll), parts])
	rows.sort_custom(func(a, b): return a[0] < b[0])
	for r: Array in rows.slice(0, 5):
		print("DRAW scabbard roll %.0f worst %.2f wrists %s" % [r[1], r[0], r[2]])


# ---- solver, copied unchanged from lusitanian_heavy/godot/cook_v15.gd -----------------------------------------------
func _in_reach(side: String, target: Transform3D) -> Transform3D:
	var shoulder := _g(side + "Arm").origin
	return Transform3D(target.basis, shoulder + float(reach[side]) * (target.origin - shoulder))


## ...and the inverse, for a solved item stored as a target (the guard snapshot the thrusts start from).
func _out_of_reach(side: String, at: Vector3) -> Vector3:
	var shoulder := _g(side + "Arm").origin
	return shoulder + (at - shoulder) / float(reach[side])


const HZ := 30.0
const SPINE := ["Spine", "Spine1", "Spine2"]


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


var skel: Skeleton3D


var player: AnimationPlayer


var ids := {}


var rest_hips := Vector3.ZERO


var hips_fix := {}  # source clip -> [drift xz per s, offset xz]


var arms := {}  # side -> solver data (rest frames of the arm and the item)


var out := {}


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


func _local_arm(side: String) -> Array:
	return ["Arm", "ForeArm", "Hand"].map(func(b): return skel.get_bone_pose_rotation(ids[side + b]))


## Back toward [held] (local rotations) by 1 - [w] of the way.
func _blend_arm(side: String, held: Array, w: float) -> void:
	for k in 3:
		var id: int = ids[side + ["Arm", "ForeArm", "Hand"][k]]
		skel.set_bone_pose_rotation(id, (held[k] as Quaternion).slerp(skel.get_bone_pose_rotation(id), w))
	skel.force_update_all_bone_transforms()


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
