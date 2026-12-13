extends SceneTree
## Acceptance test of the isolated Lusitanian Heavy integration example (lusitanian_heavy_body.gd) against the
## Tribola facade contract, outside the battle. Builds the body from the private V1.5 GLB, the Tribola kit spear and
## caetra and the V1.3 helmet, builds the facade from the real Tribola clip library (UAL1 + UAL2, CC0), then plays a
## scripted sequence on the facade the way Agent and PresentationBridge do, at a fixed 60 Hz, and checks:
## contract and GLB match, clip mapping and coverage, one-shot sync with the facade (including a held windup), kit
## placement and visibility per clip, regrip speed, pops in every switch, no NaN, hit reactions and the death
## (UAL clips retargeted at runtime), the rigid-fall fallback without them, determinism,
## and the loops: each loop state held for several cycles keeps moving (no freeze) and wraps without a pop.
##
## usage (from experiments/godot-tribola, nothing imported: every GLB is read at runtime):
##   godot --headless --path . -s res://character_integration/lh_example/test_lh_integration.gd -- \
##     --glb <lusitanian_heavy_v1_5.glb> --helmet <lusitanian_helmet_v1_3.glb> [--report <absolute json path>]

const Body := preload("res://character_integration/lh_example/lusitanian_heavy_body.gd")
const CONTRACT := "res://character_integration/data/lusitanian-heavy-integration.json"
const KIT := "res://assets/kit/models/"
const UAL := ["res://assets/chars/anim_ual1.glb", "res://assets/chars/anim_ual2.glb"]
const DT := 1.0 / 60.0
## Tribola clips Agent and PresentationBridge play (unit_presentation.gd, presentation_bridge.gd at CP5.1).
const TRIBOLA := ["Idle", "Crouch_Idle", "Idle_Shield", "Sword_Idle", "Walk", "Crouch_Fwd", "Jog_Fwd", "Sprint",
	"Sword_Attack", "Sword_Regular_A", "Sword_Regular_B", "Shield_OneShot", "Hit_Chest", "Hit_Head", "Hit_Knockback",
	"Death01", "OverhandThrow"]
## Bone speed that counts as a pop, as validate.gd: above 25° per frame at 60 Hz, at 1.0x clip rate.
const POP_DPS := 1500.0
## A loop state that holds still this long is frozen (a clip that stopped at its last frame).
const FREEZE_S := 0.25

var args := {}
var results := []
var fails := 0
var contract: Dictionary
var library: AnimationLibrary


class Mover extends Node3D:
	var speed_now := 0.0


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	for i in range(0, a.size() - 1, 2):
		args[a[i].trim_prefix("--")] = a[i + 1]
	await process_frame
	contract = JSON.parse_string(FileAccess.get_file_as_string(CONTRACT))
	_check("contract readable", contract is Dictionary and contract.has("clips"), CONTRACT)
	_check("contract made from this GLB", contract.get("source_glb_sha256", "") == FileAccess.get_sha256(args["glb"]),
		"contract %s, glb %s" % [str(contract.get("source_glb_sha256", "")).left(12), FileAccess.get_sha256(args["glb"]).left(12)])
	library = _tribola_library()
	for clip: String in TRIBOLA:
		_check("Tribola clip %s in the UAL library" % clip, library.has_animation(clip), "")
	_check_mapping()
	var first := _run(true)
	var second := _run(false)
	_check("deterministic (two runs, same bone poses)", first != "" and first == second, "pose hash %s / %s" % [first.left(12), second.left(12)])
	_check_bad_scene()
	_check_rigid_fallback()
	_report()


## A body without the reaction clips (no UAL source) still dies: the explicit rigid fall, reported in death_mode.
func _check_rigid_fallback() -> void:
	var body = Body.new()
	var kit := {"spear": _scene(KIT + "spear.glb"), "caetra": _scene(KIT + "caetra.glb"), "helmet": _scene(args["helmet"])}
	var ok: bool = body.build(contract, _scene(args["glb"]), kit)
	root.add_child(body)
	body.set_process(false)
	body.equip(library, {"pole": "spear", "shield": "caetra"})
	body.anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	body.anim.play("Death01")
	for f in int(Body.FALL_TIME * 60.0) + 2:
		body.anim.advance(DT)
		body.tick(DT)
	_check("without reaction clips the death is the explicit rigid fall", ok and body.death_mode == "rigid"
		and body.character.rotation.x < -1.3, "mode %s, rotation.x %.2f" % [body.death_mode, body.character.rotation.x])
	body.free()


## Every Tribola clip resolves to an LH clip or to a documented fallback, in both modes and both guards.
func _check_mapping() -> void:
	var map: Dictionary = contract["tribola_map"]
	for clip: String in TRIBOLA:
		for combat: bool in [false, true]:
			for high: bool in [false, true]:
				var one: String = Body.lh_oneshot_for(clip, high, contract)
				var loop: String = Body.lh_loop_for(clip, combat, high, contract)
				var known: bool = contract["clips"].has(loop) and (one == "" or contract["clips"].has(one))
				_check("map %s combat=%s high=%s" % [clip, combat, high], known, "loop %s oneshot %s" % [loop, one])
		var covered: bool = map["oneshots"].has(clip) or map["relaxed_loops"].has(clip) or map["not_mapped"].has(clip)
		_check("map %s explicit (not only the default)" % clip, covered, "")
	for clip: String in ["Sword_Regular_A", "Sword_Regular_B", "Sword_Attack"]:
		_check("high guard %s -> LH_attack_over" % clip, Body.lh_oneshot_for(clip, true, contract) == "LH_attack_over", "")


func _run(record: bool) -> String:
	var mover := Mover.new()
	root.add_child(mover)
	var body = Body.new()
	var kit := {"spear": _scene(KIT + "spear.glb"), "caetra": _scene(KIT + "caetra.glb"), "helmet": _scene(args["helmet"])}
	var ok: bool = body.build(contract, _scene(args["glb"]), kit)  # outside the tree, as UnitFactory may build it
	mover.add_child(body)
	if record:
		_check("body builds from the GLB and the kit", ok, "")
	if not ok:
		mover.free()
		return ""
	body.set_process(false)
	body.equip(library, {"pole": "spear", "shield": "caetra"})
	# the UAL rest skeleton as the battle has it (Troops.make_man); the clip GLBs carry no skin
	var ual := Troops.new().make_man("legionario", 0)
	var reactions: bool = body.add_reactions(library, ual.get_node("Skel"))
	ual.free()
	if record:
		_check("hit and death clips retargeted from the UAL library (UAL -> LH, world space)", reactions,
			str(body.player.get_animation_library(&"reactions").get_animation_list()) if reactions else "")
	var facade: AnimationPlayer = body.anim
	facade.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	if record:
		_check("facade contract: Anim, Skel/Body, kit meta", body.get_node_or_null("Anim") is AnimationPlayer
			and body.get_node_or_null("Skel/Body") is MeshInstance3D and body.has_meta("kit")
			and not (body.get_meta("kit") as Dictionary).has("pole"), "")
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	var ctx := {"body": body, "facade": facade, "mover": mover, "hash": h, "record": record, "worst": 0.0, "worst_at": "",
		"spin": 0.0, "hits": {}, "nan": false, "sync": 0.0, "frames": 0, "still": 0, "frozen": {}}
	# [label, facade clip, seconds, agent speed m/s, high guard, facade speed scale, expected LH clip after]
	var plan := [
		["idle", "Idle", 1.0, 0.0, false, 1.0, "LH_idle_spear"],
		["walk", "Walk", 1.2, 1.4, false, 1.0, "LH_walk_armed"],
		["run", "Jog_Fwd", 1.2, 4.6, false, 1.0, "LH_run_armed"],
		["walk again", "Walk", 0.8, 1.4, false, 1.0, "LH_walk_armed"],
		["guard", "Idle_Shield", 1.0, 0.0, false, 1.0, "LH_guard"],
		["thrust A", "Sword_Regular_A", -1.0, 0.0, false, 1.0, "LH_attack"],
		["guard after A", "Idle_Shield", 0.5, 0.0, false, 1.0, "LH_guard"],
		["thrust B, scaled x1.4", "Sword_Regular_B", -1.0, 0.0, false, 1.4, "LH_attack_high"],
		["guard after B", "Idle_Shield", 0.5, 0.0, false, 1.0, "LH_guard"],
		["defensive run", "Jog_Fwd", 1.0, 4.6, false, 1.0, "LH_defrun"],
		["guard after run", "Idle_Shield", 0.6, 0.0, false, 1.0, "LH_guard"],
		["block", "Shield_OneShot", -1.0, 0.0, false, 1.0, "LH_block"],
		["guard after block", "Idle_Shield", 0.5, 0.0, false, 1.0, "LH_guard"],
		["high guard", "Idle_Shield", 1.0, 0.0, true, 1.0, "LH_guard_high"],
		["overhead thrust, held windup", "Sword_Attack", -1.0, 0.0, true, 1.0, "LH_attack_over"],
		["high guard after", "Idle_Shield", 0.6, 0.0, true, 1.0, "LH_guard_high"],
		["hit over the high guard (torso layer, loop continues)", "Hit_Chest", 0.4, 0.0, true, 1.0, "LH_guard_high"],
		["low guard", "Idle_Shield", 0.8, 0.0, false, 1.0, "LH_guard"],
		["hit to the chest in guard", "Hit_Chest", 0.5, 0.0, false, 1.0, "LH_guard"],
		["hit to the head in guard", "Hit_Head", 0.5, 0.0, false, 1.0, "LH_guard"],
		["knockback in guard", "Hit_Knockback", 0.9, 0.0, false, 1.0, "LH_guard"],
		["relaxed", "Idle", 1.0, 0.0, false, 1.0, "LH_idle_spear"],
		# held loops: three cycles or more of each continuous state, then consecutive thrusts back to the guard
		["held idle", "Idle", 8.0, 0.0, false, 1.0, "LH_idle_spear"],
		["held walk", "Walk", 3.5, 1.4, false, 1.0, "LH_walk_armed"],
		["held run", "Jog_Fwd", 2.5, 4.6, false, 1.0, "LH_run_armed"],
		["held guard", "Idle_Shield", 5.5, 0.0, false, 1.0, "LH_guard"],
		["held defensive run", "Jog_Fwd", 2.5, 4.6, false, 1.0, "LH_defrun"],
		["held guard again", "Idle_Shield", 1.0, 0.0, false, 1.0, "LH_guard"],
		["thrust 1 of 3", "Sword_Regular_A", -1.0, 0.0, false, 1.0, "LH_attack"],
		["thrust 2 of 3", "Sword_Regular_A", -1.0, 0.0, false, 1.0, "LH_attack"],
		["thrust 3 of 3", "Sword_Regular_B", -1.0, 0.0, false, 1.0, "LH_attack_high"],
		["guard after the thrusts", "Idle_Shield", 4.0, 0.0, false, 1.0, "LH_guard"],
		["held walk after the guard", "Walk", 2.5, 1.4, false, 1.0, "LH_walk_armed"],
	]
	for step: Array in plan:
		_step(ctx, step)
	_perf(body, facade, record)  # in both runs, so both reach the death from the same state
	# death: the retargeted Death01, the spear let go onto the ground
	facade.play("Death01")
	for f in int(2.6 * 60.0):
		_frame(ctx, "death")
	if record:
		# the hips are the root bone: their pose is skeleton space (global poses are not refreshed without a frame)
		var hips: Vector3 = body.skel.get_bone_pose_position(body.skel.find_bone("mixamorig_Hips"))
		var spear: Node3D = body.items["spear"]
		_check("death plays the retargeted clip and ends lying down", body.dead and body.death_mode == "clip"
			and body.current == "LH_death" and hips.y < 0.3, "mode %s, hips %.2f m over the feet" % [body.death_mode, hips.y])
		_check("death: the spear leaves the hand once the hips have sunk, and lies on the ground", spear.top_level
			and absf(spear.global_position.y) < 0.1 and body.released.get("spear", -1.0) >= body.DROPS["spear"][0],
			"top_level %s, y %.3f, hips sunk %.2f m at release" % [spear.top_level, spear.global_position.y, body.released.get("spear", -1.0)])
		var caetra: Node3D = body.items["caetra"]
		var up: float = absf((caetra.global_transform.basis * (body._thin["caetra"] as Vector3)).normalized().y)
		_check("death: the caetra leaves the arm once the body is down and lies flat", caetra.top_level
			and absf(caetra.global_position.y) < 0.1 and up > 0.98 and body.released.get("caetra", -1.0) >= body.DROPS["caetra"][0],
			"top_level %s, y %.3f, face normal·up %.3f, hips sunk %.2f m" % [caetra.top_level, caetra.global_position.y, up, body.released.get("caetra", -1.0)])
		_check("hits played the torso layer (chest, head, knockback)", ctx["hits"].size() == 3, str(ctx["hits"].keys()))
		_check("no pops in any switch (≤ %.0f °/s)" % POP_DPS, ctx["worst"] <= POP_DPS, "peak %.0f °/s at %s" % [ctx["worst"], ctx["worst_at"]])
		_check("regrip and carry switches: kit turns ≤ 720 °/s", ctx["spin"] <= 720.0, "peak %.0f °/s" % ctx["spin"])
		_check("no NaN in bones or kit", not ctx["nan"], "")
		_check("one-shots end with the facade (≤ 2 frames)", ctx["sync"] <= 2.0 * DT + 1e-6, "worst %.3f s" % ctx["sync"])
		_check("loops never freeze (no still stretch over %.2f s outside one-shots)" % FREEZE_S, ctx["frozen"].is_empty(),
			"frozen: %s" % ctx["frozen"])
		_check_seams()
	var digest := h.finish().hex_encode()
	mover.free()
	return digest


func _step(ctx: Dictionary, step: Array) -> void:
	var body = ctx["body"]
	var facade: AnimationPlayer = ctx["facade"]
	ctx["mover"].speed_now = step[3]
	body.high_guard = step[4]
	var clip: String = step[1]
	var oneshot: bool = contract["tribola_map"]["oneshots"].has(clip)
	facade.play(clip)
	facade.speed_scale = step[5]
	if oneshot:
		var length := facade.get_animation(clip).length
		var hold_at := -1.0
		if clip == "Sword_Attack":  # PresentationBridge freezes the facade at the apex while a charge is held
			hold_at = 0.2 * length
		var held := 0.0
		var lh_done_at := -1.0
		var t := 0.0
		while facade.is_playing() and t < 10.0:
			if hold_at >= 0.0 and facade.current_animation_position >= hold_at and held < 0.4:
				facade.speed_scale = 0.0
				held += DT
				if held >= 0.4:
					facade.speed_scale = step[5]
			_frame(ctx, step[0])
			t += DT
			if lh_done_at < 0.0 and body.oneshot == "":
				lh_done_at = t
			if ctx["record"] and absf(t - 2.0 * DT) < 1e-6:
				_check("%s starts %s" % [step[0], step[6]], body.current == step[6], "playing %s" % body.current)
		var end := t
		if lh_done_at < 0.0:
			lh_done_at = end
		ctx["sync"] = maxf(ctx["sync"], absf(end - lh_done_at))
		facade.speed_scale = 1.0
		return
	for f in int(step[2] * 60.0):
		_frame(ctx, step[0])
	if ctx["record"] and step[0].begins_with("held"):
		var c: Dictionary = contract["clips"][body.current]
		_check("%s: %s loops in the player (%.1f cycles)" % [step[0], body.current, step[2] / float(c["length_s"])],
			body.player.is_playing() and body.player.current_animation == body.current
			and body.player.get_animation(body.current).loop_mode == Animation.LOOP_LINEAR,
			"playing %s, loop_mode %d" % [body.player.current_animation, body.player.get_animation(body.current).loop_mode])
	if ctx["record"]:
		_check("%s plays %s" % [step[0], step[6]], body.current == step[6], "playing %s" % body.current)
		_check_kit(body, step[0])


func _frame(ctx: Dictionary, label: String) -> void:
	var body = ctx["body"]
	var skel: Skeleton3D = body.skel
	var before := []
	for i in skel.get_bone_count():
		before.append(skel.get_bone_pose_rotation(i))
	var kit_before := {}
	for slot: String in ["spear", "caetra"]:
		kit_before[slot] = (body.items[slot] as Node3D).transform.basis.get_rotation_quaternion()
	ctx["facade"].advance(DT)
	body.tick(DT)
	# A running game moves the attachments when the skeleton redraws; this loop never yields a frame, so do it here.
	for att: BoneAttachment3D in skel.find_children("*", "BoneAttachment3D", false, false):
		att.on_skeleton_update()
	var h: HashingContext = ctx["hash"]
	var still := true
	for i in skel.get_bone_count():
		var q := skel.get_bone_pose_rotation(i)
		if not q.is_finite():
			ctx["nan"] = true
		var dps := rad_to_deg(before[i].angle_to(q)) / DT
		still = still and q == before[i]
		# frame 0 leaves the bind pose; a clip played faster turns its bones faster in proportion (thrust x1.4)
		dps /= maxf(1.0, body.player.speed_scale)
		if dps > ctx["worst"] and not body.dead and ctx["frames"] > 0:
			ctx["worst"] = dps
			ctx["worst_at"] = "%s, %s" % [label, skel.get_bone_name(i)]
		h.update(var_to_bytes(q))
	for slot: String in ["spear", "caetra"]:
		var q := (body.items[slot] as Node3D).transform.basis.get_rotation_quaternion()
		if not q.is_finite():
			ctx["nan"] = true
		if not body.dead:  # the dropped spear leaves its socket
			ctx["spin"] = maxf(ctx["spin"], rad_to_deg(kit_before[slot].angle_to(q)) / DT)
	if body.hit != "" and not body.high_guard:
		ctx["hits"][body.hit] = true
	ctx["frames"] += 1
	# a loop holding still: every bone exactly unchanged (angle_to reads ~0.03° of float noise on equal quaternions),
	# for FREEZE_S in a row; one-shots and the death are excluded
	ctx["still"] = ctx["still"] + 1 if still and body.oneshot == "" and not body.dead else 0
	if ctx["still"] * DT > FREEZE_S:
		ctx["frozen"][label] = body.current


## Kit per clip: visibility from the contract, grips on the hands, the spear point ahead in guard, the caetra face to
## the threat in combat and to the flank in the carry, the helmet on the head.
func _check_kit(body, label: String) -> void:
	var c: Dictionary = contract["clips"][body.current]
	var skel: Skeleton3D = body.skel
	for slot: String in ["spear", "caetra"]:
		var want: bool = c["sockets"][slot] != null
		_check("%s: %s visible = %s" % [label, slot, want], (body.items[slot] as Node3D).visible == want, "")
	var spear: Transform3D = (body.items["spear"] as Node3D).global_transform
	var hand := skel.global_transform * skel.get_bone_global_pose(skel.find_bone("mixamorig_RightHand"))
	_check("%s: spear grip in the right fist (≤ 12 cm from the hand bone)" % label, spear.origin.distance_to(hand.origin) <= 0.12,
		"%.3f m" % spear.origin.distance_to(hand.origin))
	var caetra: Transform3D = (body.items["caetra"] as Node3D).global_transform
	var face := caetra.basis.z.normalized()
	var forward := skel.global_transform.basis.z.normalized()
	if c["sockets"]["caetra"] == "caetra_combat":
		_check("%s: caetra faces the threat" % label, face.dot(forward) >= 0.5, "face·forward %.2f" % face.dot(forward))
	elif c["sockets"]["caetra"] == "caetra_carry":
		var left := skel.global_transform.basis.x.normalized()
		_check("%s: caetra at the left flank, face out" % label, face.dot(left) >= 0.4, "face·left %.2f" % face.dot(left))
	if body.current in ["LH_guard", "LH_guard_high"]:
		var point := spear * Vector3(0, 0, float(contract["spear_reach"]["point_local_z_m"]))
		_check("%s: spear point ahead of the body" % label, (point - skel.global_transform.origin).dot(forward) >= 0.6,
			"%.2f m ahead" % (point - skel.global_transform.origin).dot(forward))
	# The helmet rides the Head bone and its skull centre (HELMET_CENTER in the helmet's own model space) sits just
	# above that bone's joint, as in the T-pose it was built in.
	var att := (body.items["helmet"] as Node3D).get_parent() as BoneAttachment3D
	var head := skel.global_transform * skel.get_bone_global_pose(skel.find_bone("mixamorig_Head"))
	var centre := (body.items["helmet"] as Node3D).global_transform * Vector3(-0.0025, 1.66, -0.016)
	_check("%s: helmet on the Head bone, skull centre 5-20 cm from the joint" % label, att.bone_name == "mixamorig_Head"
		and centre.distance_to(head.origin) >= 0.05 and centre.distance_to(head.origin) <= 0.2, "%.3f m" % centre.distance_to(head.origin))


## Cost of one body per frame, reported (not a gate): headless CPU time of tick() over 300 frames of guard.
func _perf(body, facade: AnimationPlayer, record: bool) -> void:
	facade.play("Idle_Shield")
	var t0 := Time.get_ticks_usec()
	for f in 300:
		facade.advance(DT)
		body.tick(DT)
	var us := float(Time.get_ticks_usec() - t0) / 300.0
	if not record:
		return
	results.append({"name": "cost per body and frame (report only)", "pass": true, "detail": "%.0f µs" % us})
	print("INFO cost per body and frame: %.0f µs" % us)


## Every loop clip wraps without a pop: the step from the last frame (1/30 s before the end) to the first is no larger
## than 1.5x the clip's largest step between neighbouring frames (a run turns a foot ~39° in 1/30 s), and the end pose
## is within 12° of the start pose on every bone (validate.gd's seam bound).
## The one-shots must stay one-shots.
func _check_seams() -> void:
	var scene := _scene(args["glb"])
	root.add_child(scene)
	var player: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
	var skel: Skeleton3D = scene.find_children("*", "Skeleton3D", true, false)[0]
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for clip: String in contract["clips"]:
		var c: Dictionary = contract["clips"][clip]
		if c["kind"] != "loop":
			_check("%s is a one-shot (does not loop)" % clip, not c["loop"], "contract loop %s" % c["loop"])
			continue
		_check("%s is a loop in the contract" % clip, c["loop"], "contract loop %s" % c["loop"])
		var length: float = c["length_s"]
		var n := int(round(length * 30.0))
		var poses := []
		for f in n + 1:
			player.play(clip)
			player.seek(minf(f / 30.0, length), true)
			var pose := []
			for i in skel.get_bone_count():
				pose.append(skel.get_bone_pose_rotation(i))
			poses.append(pose)
		var inner := 0.0
		for f in range(1, n):
			for i in skel.get_bone_count():
				inner = maxf(inner, rad_to_deg(poses[f - 1][i].angle_to(poses[f][i])))
		var seam := 0.0
		var end := 0.0
		for i in skel.get_bone_count():
			seam = maxf(seam, rad_to_deg(poses[n - 1][i].angle_to(poses[0][i])))
			end = maxf(end, rad_to_deg(poses[n][i].angle_to(poses[0][i])))
		_check("%s wraps without a pop" % clip, seam <= maxf(1.5 * inner, 1.0) and end < 12.0,
			"last→first step %.2f°, largest inner step %.2f°, end vs start %.2f°" % [seam, inner, end])
	scene.free()


## A scene without the contract's clips is refused, so UnitFactory can keep the legacy body.
func _check_bad_scene() -> void:
	var bad := Node3D.new()
	var skel := Skeleton3D.new()
	bad.add_child(skel)
	bad.add_child(AnimationPlayer.new())
	var body = Body.new()
	root.add_child(body)
	var kit := {"spear": Node3D.new(), "caetra": Node3D.new(), "helmet": Node3D.new()}
	var ok: bool = body.build(contract, bad, kit)
	_check("a scene that does not match the contract is refused", not ok, "")
	body.free()
	for item: Node3D in kit.values():
		item.free()


func _tribola_library() -> AnimationLibrary:
	var out := AnimationLibrary.new()
	for path: String in UAL:
		var scene := _scene(path)
		for p: AnimationPlayer in scene.find_children("*", "AnimationPlayer", true, false):
			for name_: StringName in p.get_animation_list():
				var tribola := String(name_).trim_suffix("_Loop")  # as Troops._retarget names them
				if not out.has_animation(tribola):
					out.add_animation(tribola, p.get_animation(name_))
		scene.free()
	return out


func _scene(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var file := ProjectSettings.globalize_path(path) if path.begins_with("res://") else path
	if doc.append_from_file(file, st) != OK:
		push_error("cannot read " + path)
		return Node3D.new()
	return doc.generate_scene(st)


func _check(name_: String, ok: bool, detail: String) -> void:
	results.append({"name": name_, "pass": ok, "detail": detail})
	if not ok:
		fails += 1
	print("%s %s %s" % ["PASS" if ok else "FAIL", name_, ("· " + detail) if detail != "" else ""])


func _report() -> void:
	var total := results.size()
	print("RESULT %d/%d" % [total - fails, total])
	if args.has("report"):
		var f := FileAccess.open(args["report"], FileAccess.WRITE)
		f.store_string(JSON.stringify({"test": "lh_example/test_lh_integration.gd", "passed": total - fails, "total": total,
			"glb_sha256": FileAccess.get_sha256(args["glb"]), "results": results}, "  "))
		f.close()
	quit(1 if fails > 0 else 0)
