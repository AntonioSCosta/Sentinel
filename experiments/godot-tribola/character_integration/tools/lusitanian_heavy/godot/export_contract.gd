extends SceneTree
## Writes the Lusitanian Heavy integration contract (data/lusitanian-heavy-integration.json) from the runtime GLB:
## the clips (length, loop, kit, sockets, attack phases, ground speed), the equipment pivots on their bones, the grips,
## the blend times the validator checks, and the Tribola clip mapping. Everything a battle needs to drive the
## character without this folder's tools. Measured, not typed: rerun after any new LH version and commit the diff.
##
## usage: godot --headless --path <this folder> -s export_contract.gd -- --glb <lusitanian_heavy_v1_5.glb>
##        --manifest <data/lusitanian-heavy-v1.5-manifest.json> --out <data/lusitanian-heavy-integration.json>
##        [--kit <assets/kit/models>: adds the spear reach measured on the Tribola kit spear]

const S := preload("sockets.gd")
const P := "mixamorig_"
const FPS := 60.0
## Same tables as validate.gd (V1.4 and later): the overhand clips hold the spear end for end; "out" clips carry the
## caetra at the flank (carry socket), the others hold it in the punch grip facing the threat.
const OVERHAND := ["LH_guard_high", "LH_attack_over"]
const CARRY := ["LH_idle_spear", "LH_walk_armed", "LH_run_armed"]
const UNARMED := ["LH_idle", "LH_walk", "LH_run"]
const ONESHOT := ["LH_block", "LH_attack", "LH_attack_high", "LH_attack_over"]
## validate.gd V1.4 transition pairs [from, to, blend s]: each was checked for pops (bone speed) and hip slide.
const BLENDS := [["LH_idle", "LH_walk", 0.25], ["LH_walk", "LH_run", 0.2], ["LH_run", "LH_walk", 0.2],
	["LH_idle_spear", "LH_walk_armed", 0.25], ["LH_walk_armed", "LH_idle_spear", 0.25],
	["LH_walk_armed", "LH_run_armed", 0.2], ["LH_run_armed", "LH_walk_armed", 0.2], ["LH_run_armed", "LH_defrun", 0.2],
	["LH_defrun", "LH_guard", 0.3], ["LH_idle_spear", "LH_guard", 0.4], ["LH_guard", "LH_idle_spear", 0.4],
	["LH_guard", "LH_attack", 0.15], ["LH_attack", "LH_guard", 0.3], ["LH_guard", "LH_attack_high", 0.15],
	["LH_attack_high", "LH_guard", 0.3], ["LH_guard", "LH_block", 0.12], ["LH_block", "LH_guard", 0.25],
	["LH_walk_armed", "LH_guard", 0.3], ["LH_guard", "LH_guard_high", 0.4], ["LH_guard_high", "LH_guard", 0.4],
	["LH_guard_high", "LH_attack_over", 0.15], ["LH_attack_over", "LH_guard_high", 0.3], ["LH_guard_high", "LH_block", 0.12]]

## Tribola clip -> LH clip, for the facade Agent drives (unit_presentation.gd contract). A design choice, not a
## measurement: reviewed with the contract (LUSITANIAN-HEAVY-INTEGRATION-CONTRACT.md, section 4).
const TRIBOLA_MAP := {
	"relaxed_loops": {"_default": "LH_idle_spear", "Idle": "LH_idle_spear", "Crouch_Idle": "LH_idle_spear",
		"Walk": "LH_walk_armed", "Crouch_Fwd": "LH_walk_armed", "Jog_Fwd": "LH_run_armed", "Sprint": "LH_run_armed",
		"Idle_Shield": "LH_guard", "Sword_Idle": "LH_guard"},
	"combat_loops": {"_default": "LH_guard", "Idle": "LH_guard", "Crouch_Idle": "LH_guard", "Idle_Shield": "LH_guard",
		"Sword_Idle": "LH_guard", "Walk": "LH_walk_armed", "Crouch_Fwd": "LH_walk_armed", "Jog_Fwd": "LH_defrun",
		"Sprint": "LH_defrun"},
	"oneshots": {"Sword_Regular_A": "LH_attack", "Sword_Regular_B": "LH_attack_high", "Sword_Attack": "LH_attack",
		"Shield_OneShot": "LH_block"},
	"oneshots_high": {"Sword_Regular_A": "LH_attack_over", "Sword_Regular_B": "LH_attack_over",
		"Sword_Attack": "LH_attack_over", "Shield_OneShot": "LH_block"},
	"not_mapped": {"Hit_Chest": "the loop continues; the body adds the UAL Hit_Chest on the torso, retargeted at runtime",
		"Hit_Head": "the loop continues; the body adds the UAL Hit_Head on the torso, retargeted at runtime",
		"Hit_Knockback": "the loop continues; the body adds the UAL Hit_Knockback on the torso, retargeted at runtime",
		"Death01": "the UAL Death01 retargeted at runtime (full body); without the UAL library, the rigid fall",
		"OverhandThrow": "not a thrower: never bind LH to a ranged role"},
}

var args := {}
var skel: Skeleton3D
var player: AnimationPlayer


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	for i in range(0, a.size() - 1, 2):
		args[a[i].trim_prefix("--")] = a[i + 1]
	await process_frame
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_file(args["glb"], st)
	if err != OK:
		push_error("cannot read " + args["glb"])
		quit(1)
		return
	var model := doc.generate_scene(st)
	root.add_child(model)
	skel = model.find_children("*", "Skeleton3D", true, false)[0]
	player = model.find_children("*", "AnimationPlayer", true, false)[0]
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args["manifest"]))
	var out := _contract(model, manifest)
	var f := FileAccess.open(args["out"], FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "  ", false) + "\n")
	f.close()
	print("CONTRACT %s: %d clips, %d sockets" % [args["out"], out["clips"].size(), out["sockets"].size()])
	quit(0)


func _contract(model: Node3D, manifest: Dictionary) -> Dictionary:
	var gl := S.grip_for(skel, "Left")
	var gr := S.grip_for(skel, "Right")
	var sockets := {
		"spear_diag": _socket("RightHand", S.spear_diag(gr), "spear, underhand grip: head leaves the thumb side 25° toward the fingers"),
		"spear_over": _socket("RightHand", S.spear_over(gr), "spear, overhand grip (high guard, overhead thrust): spear_diag turned end for end"),
		"caetra_combat": _socket("LeftHand", S.caetra(gl), "caetra in the punch grip, face along the forearm (to the threat)"),
		"caetra_carry": _socket("LeftHand", S.caetra_carry_v14(gl), "caetra carried at the flank: board on the back of the hand, tilted -25° about the handle"),
		"helmet": _socket("Head", S.helmet(), "helmet built in model space at the T-pose: identity in model space"),
	}
	var clips := {}
	var phases: Dictionary = manifest["character"]["attack_phases"]
	for clip: String in player.get_animation_list():
		if not clip.begins_with("LH_"):
			continue
		var anim := player.get_animation(clip)
		var armed := clip not in UNARMED
		var c := {
			"length_s": snappedf(anim.length, 0.0001),
			"loop": clip not in ONESHOT,  # how the body must play it: glTF has no loop flag, the GLB imports LOOP_NONE
			"kind": "oneshot" if clip in ONESHOT else "loop",
			"kit": {"spear": armed, "caetra": armed, "helmet": true},
			"sockets": {"spear": ("spear_over" if clip in OVERHAND else "spear_diag") if armed else null,
				"caetra": ("caetra_carry" if clip in CARRY else "caetra_combat") if armed else null, "helmet": "helmet"},
			"morphs": {"Grip_Left": 1.0 if armed else 0.0, "Grip_Right": 1.0 if armed else 0.0},
		}
		if phases.has(clip):
			c["phases_s"] = phases[clip]
		if c["kind"] == "loop":
			c["ground_speed_mps"] = snappedf(_ground_speed(clip), 0.01)
			c["hips_travel_m"] = snappedf(_hips_travel(clip), 0.001)
		clips[clip] = c
	var aabb := _rest_aabb(model)
	return {
		"schema_version": 1,
		"unit": "lusitanian_heavy",
		"version": "V1.5",
		"generated_by": "character_integration/tools/lusitanian_heavy/godot/export_contract.gd",
		"source_glb_sha256": FileAccess.get_sha256(args["glb"]),
		"status": manifest.get("status", ""),
		"conventions": {
			"units": "metres", "up": "+Y", "forward": "+Z (the character faces +Z; Tribola's Agent turns its body node)",
			"left": "+X", "rest_pose": "T-pose", "bone_prefix_godot": P, "bone_count": skel.get_bone_count(),
			"socket_basis": "pivot = hand bone global rest⁻¹ · item transform in model space at the T-pose; the item is a child of BoneAttachment3D(bone) → pivot",
			"pivot_format": "basis columns x, y, z then origin, 12 floats, bone-local",
			"height_m": snappedf(aabb.end.y - aabb.position.y, 0.001),
			"feet_y_m": snappedf(aabb.position.y, 0.001),
			"rest_aabb_m": [_r(aabb.position), _r(aabb.size)],
		},
		"grips_model_m": {"left": _r(gl), "right": _r(gr)},
		"sockets": sockets,
		"clips": clips,
		"proposed_combat_timings": _timings(phases),
		"spear_reach": _reach(phases, sockets) if args.has("kit") else {},
		"tribola_map": TRIBOLA_MAP,
		"blends_s": BLENDS,
		"default_blend_s": 0.2,
	}


func _socket(bone: String, model_xf: Transform3D, note: String) -> Dictionary:
	var pivot := skel.get_bone_global_rest(skel.find_bone(P + bone)).affine_inverse() * model_xf
	var b := pivot.basis
	var e := b.get_euler(EULER_ORDER_YXZ)
	return {"bone": P + bone, "pivot": _r(b.x) + _r(b.y) + _r(b.z) + _r(pivot.origin),
		"pivot_euler_yxz_deg": _r(Vector3(rad_to_deg(e.x), rad_to_deg(e.y), rad_to_deg(e.z)), 3), "note": note}


func _r(v: Vector3, digits := 6) -> Array:
	var s := pow(10.0, -digits)
	return [snappedf(v.x, s), snappedf(v.y, s), snappedf(v.z, s)]


func _rest_aabb(model: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var b := m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


func _pose(clip: String, t: float) -> void:
	skel.reset_bone_poses()
	player.play(clip, 0.0)
	player.seek(t, true)
	player.advance(0)


func _g(bone: String) -> Vector3:
	return skel.get_bone_global_pose(skel.find_bone(P + bone)).origin


## Natural ground speed: how fast the planted foot moves back relative to the root (in-place clips) or the hips move
## forward over the planted foot (root motion): the median over frames where the contact point of the lower leg is
## within 3 cm of its lowest. The contact point is the ankle (Foot) or the ball (ToeBase), whichever is nearer its own
## floor on that frame: a walk rolls from heel to toe, a run lands on the ball. The ankle against the swaying hips read
## 4.81 m/s for a run whose planted ball moves back at about 5.2 (test_lh_battle.gd _check_gait: it skated 0.5 m/s).
func _ground_speed(clip: String) -> float:
	var n := int(player.get_animation(clip).length * FPS)
	var samples := []
	var bones := ["LeftFoot", "LeftToeBase", "RightFoot", "RightToeBase"]
	var lows := {}
	for b: String in bones:
		lows[b] = INF
	var track := []
	for f in n + 1:
		_pose(clip, f / FPS)
		var fr := {"Hips": _g("Hips")}
		for b: String in bones:
			fr[b] = _g(b)
			lows[b] = minf(lows[b], fr[b].y)
		track.append(fr)
	var root_motion := _hips_travel(clip) > 0.2
	for f in range(1, track.size()):
		var best := ""
		var best_h := INF
		for b: String in bones:
			var h: float = maxf(track[f][b].y - lows[b], track[f - 1][b].y - lows[b])
			if h < best_h:
				best_h = h
				best = b
		if best_h > 0.03:
			continue
		# in place, the root carries the body at the ground speed and the hips sway about it: measure from the root
		var rel_now: Vector3 = track[f][best] - (track[f]["Hips"] if root_motion else Vector3.ZERO)
		var rel_before: Vector3 = track[f - 1][best] - (track[f - 1]["Hips"] if root_motion else Vector3.ZERO)
		samples.append(Vector2(rel_now.x - rel_before.x, rel_now.z - rel_before.z).length() * FPS)
	if samples.is_empty():
		return 0.0
	samples.sort()
	return samples[samples.size() / 2]


func _hips_travel(clip: String) -> float:
	_pose(clip, 0.0)
	var a := _g("Hips")
	_pose(clip, player.get_animation(clip).length)
	var b := _g("Hips")
	return Vector2(b.x - a.x, b.z - a.z).length()


## The attack windows in the schema of CP5.1's combat-timings.json (seconds at 1.0x), one entry per LH thrust: a
## proposal for a "lusitanian_heavy" archetype, measured on the cooked clips, not tuned in battle.
func _timings(phases: Dictionary) -> Dictionary:
	var out := {}
	for clip: String in phases:
		var ph: Dictionary = phases[clip]
		out[clip] = {"windup_s": ph["strike"][0], "hit_start_s": ph["strike"][0], "hit_end_s": ph["strike"][1],
			"total_s": snappedf(player.get_animation(clip).length, 0.0001), "release_s": -1.0,
			"status": "clip_measured", "source": "LH V1.5 cooked clip phases (lusitanian-heavy-v1.5-manifest.json)"}
	return out


## How far the Tribola kit spear's point reaches in each thrust: the largest forward (+Z) distance of the point from
## the hips during the strike window, and its height there. For WeaponProfile.max_reach (measured from the body
## centre; the simulation adds its own body radius rules).
func _reach(phases: Dictionary, sockets: Dictionary) -> Dictionary:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(String(args["kit"]).path_join("spear.glb"), st) != OK:
		return {}
	var spear := doc.generate_scene(st)
	var box := AABB()
	var first := true
	for m: MeshInstance3D in spear.find_children("*", "MeshInstance3D", true, false):
		var b := m.transform * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	spear.free()
	var out := {"spear_length_m": snappedf(box.size.z, 0.001), "point_local_z_m": snappedf(box.end.z, 0.001)}
	for clip: String in phases:
		var socket: Dictionary = sockets["spear_over" if clip in OVERHAND else "spear_diag"]
		var pv := Transform3D(Basis(Vector3(socket["pivot"][0], socket["pivot"][1], socket["pivot"][2]),
			Vector3(socket["pivot"][3], socket["pivot"][4], socket["pivot"][5]),
			Vector3(socket["pivot"][6], socket["pivot"][7], socket["pivot"][8])),
			Vector3(socket["pivot"][9], socket["pivot"][10], socket["pivot"][11]))
		var best := -INF
		var height := 0.0
		var t: float = phases[clip]["strike"][0]
		while t <= float(phases[clip]["strike"][1]) + 1e-6:
			_pose(clip, t)
			var hand := skel.get_bone_global_pose(skel.find_bone("mixamorig_RightHand"))
			var point := hand * pv * Vector3(0, 0, box.end.z)
			var hips := _g("Hips")
			if point.z - hips.z > best:
				best = point.z - hips.z
				height = point.y
			t += 1.0 / FPS
		out[clip] = {"forward_from_hips_m": snappedf(best, 0.001), "point_height_m": snappedf(height, 0.001)}
	return out
