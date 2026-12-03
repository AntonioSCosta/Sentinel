extends SceneTree
## Roman-only review against M4.1B, with the original clips and local asset package.

const Catalog := preload("res://character_integration/catalog.gd")
const Demo := preload("res://character_integration/character_demo.tscn")
const Legionary := preload("res://character_integration/legionary_visual.gd")
const Audit := preload("res://character_integration/pose_audit.gd")
const Refinement := preload("res://character_integration/roman_posture_refinement.gd")
const STEP := 1.0 / 60.0
const CASES := [
	["unarmed_walk", &"walk", false, false],
	["unarmed_run", &"run", false, false],
	["carry_idle", &"guard", true, false],
	["carry_walk", &"walk", true, false],
	["carry_run", &"run", true, false],
	["guard", &"guard", true, true],
	["defensive_walk", &"walk", true, true],
	["defensive_run", &"run", true, true],
	["attack", &"attack", true, true],
	["recovery", &"guard", true, true],
	["block", &"block", true, true],
]
const BODY_FIELDS := ["shoulder_forward_deg", "head_pitch_deg", "trunk_lean_deg"]
const KIT_FIELDS := ["torso_cover_pct", "face_visible_pct", "vision_open_pct", "leg_overlap_mm", "arm_overlap_mm",
	"grip_error_mm", "grip_error_deg", "wrist_deviation_deg", "shield_ground_mm", "sword_ground_mm", "sword_overlap_mm"]

var _failed := false
var _report := {}
var _foot_delta := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	if not condition:
		_failed = true
		printerr("FAIL | ", label)


func _spawn(demo: Node3D, catalog: Catalog, refine: bool, charge := false) -> Legionary:
	var actor: Node3D = demo._make_actor(catalog, "rom", "legionary", "legionario")
	actor.position = demo._origin
	var visual := Legionary.new()
	visual.setup(actor, true, true, refine, charge)
	if visual.posture != null:
		visual.posture.set_ground(demo.terrain.height_at)
	return visual


func _summarize(rows: Array, fields: Array) -> Dictionary:
	var result := {}
	for key in fields:
		var low := INF
		var high := -INF
		var total := 0.0
		for row: Dictionary in rows:
			var value: float = row[key]
			low = minf(low, value)
			high = maxf(high, value)
			total += value
		result[key] = {"min": snappedf(low, 0.01), "mean": snappedf(total / rows.size(), 0.01), "max": snappedf(high, 0.01)}
	return result


func _set_case(visual: Legionary, case: Array) -> void:
	for slot in ["shield", "sword"]:
		visual.actor.show_slot(slot, case[2])
	visual.posture.combat_mode = case[3]
	visual.set_state(case[1])


func _cycles(demo: Node3D, catalog: Catalog, scale: float) -> void:
	var baseline := _spawn(demo, catalog, false)
	var refined := _spawn(demo, catalog, true)
	if not _validate_assets(baseline, refined):
		baseline.actor.free()
		refined.actor.free()
		return
	var mount := refined.posture.shield.transform
	var shape := refined.posture.shield.get_child(0) as Node3D
	var native := baseline.posture.shield.get_child(0) as Node3D
	refined.refinement.set_shield_scale(scale, true)
	_check(shape.basis.get_scale().is_equal_approx(native.basis.get_scale() * scale), "uniform shield shape")
	_check(refined.posture.shield.transform == mount, "calibrated hand socket stays rigid")
	var audits := [Audit.new(baseline.actor, demo.terrain.height_at), Audit.new(refined.actor, demo.terrain.height_at)]
	var category := str(roundi(scale * 100.0))
	var results := {}
	for case in CASES:
		var name_: String = case[0]
		var action: StringName = case[1]
		if not case[2] and scale != 1.0:
			continue
		for version in [baseline, refined]:
			_set_case(version, case)
			version.step(0.0)
		var frames := ceili((Legionary.ATTACK_DURATION if action == &"attack" else refined.actor.player.current_animation_length + 0.57) / STEP)
		var rows := [[], []]
		var directions := PackedVector3Array()
		for frame in frames:
			var travel := 0.0
			if action in [&"walk", &"run"]:
				travel = frame * STEP * (demo.RUN_SPEED if action == &"run" else demo.WALK_SPEED)
			var x: float = demo._origin.x + travel
			var z: float = demo.valley.road_z(x) + 0.22
			var heading := atan2(0.1, demo.valley.road_z(x + 0.1) - demo.valley.road_z(x))
			for version in [baseline, refined]:
				version.actor.position = demo._ground(x, z)
				version.actor.rotation.y = heading
				version.step(STEP)
			await process_frame
			if action in [&"walk", &"run"]:
				for foot in ["LeftFoot", "RightFoot"]:
					var deviation := baseline.pose.world(foot).origin.distance_to(refined.pose.world(foot).origin)
					_foot_delta = maxf(_foot_delta, deviation)
			if frame < 34 and action != &"attack":
				continue
			for i in audits.size():
				var sample: Dictionary = audits[i].sample_posture()
				if case[2]:
					sample.merge(audits[i].sample())
				rows[i].append(sample)
			if action == &"attack":
				directions.append(rows[1][-1].blade_direction)
		var fields := BODY_FIELDS + KIT_FIELDS if case[2] else BODY_FIELDS
		var before := _summarize(rows[0], fields)
		var after := _summarize(rows[1], fields)
		var label := "%s%% %s" % [category, name_]
		var sweep := 0.0
		for direction in directions:
			sweep = maxf(sweep, rad_to_deg(directions[0].angle_to(direction)))
		if action == &"walk":
			_check(after.shoulder_forward_deg.max < before.shoulder_forward_deg.max - 7.0, label + " clavicle protraction reduced")
		if action == &"run":
			var nod: Dictionary = after.head_pitch_deg
			_check(nod.max < 3.0 and nod.min > -8.0 and nod.max - nod.min > 0.8, label + " forward gaze with retained nod")
			_check(after.trunk_lean_deg.mean > 7.0 and absf(after.trunk_lean_deg.mean - before.trunk_lean_deg.mean) < 2.0,
				label + " natural running lean")
		if case[2]:
			_check_kit(label, case, before, after, sweep)
		results[name_] = {"m41b": before, "m41c": after, "frames": frames, "strike_sweep_deg": sweep}
		print(label, " | shoulders max ", after.shoulder_forward_deg.max, " | head pitch ", after.head_pitch_deg.min, "/", after.head_pitch_deg.max,
			" | coverage ", after.get("torso_cover_pct", {}).get("mean", "-"),
			" | shield leg/arm ", after.get("leg_overlap_mm", {}).get("max", "-"), "/", after.get("arm_overlap_mm", {}).get("max", "-"))
	_report[category] = results
	if scale == Refinement.PREFERRED_SCALE:
		await _scale_transition(refined, audits[1])
	baseline.actor.free()
	refined.actor.free()


func _validate_assets(baseline: Legionary, refined: Legionary) -> bool:
	var available := baseline.posture != null and refined.refinement != null
	_check(available, "M4.1B and M4.1C staged on the Grip skeleton")
	return available


func _check_kit(label: String, case: Array, before: Dictionary, after: Dictionary, sweep: float) -> void:
	_check(after.grip_error_mm.max < 0.25 and after.grip_error_deg.max < 0.2, label + " rigid hand attachments")
	_check(after.wrist_deviation_deg.max < 37.0, label + " right wrist limit")
	_check(after.shield_ground_mm.min > 0.0 and after.sword_ground_mm.min > 0.0, label + " terrain clearance")
	_check(after.vision_open_pct.min >= 96.0 and after.face_visible_pct.min >= 80.0, label + " vision and face clearance")
	if not case[3]:
		_check(after.torso_cover_pct.max <= 24.0, label + " shield remains beside the body")
		_check(maxf(after.leg_overlap_mm.max, after.arm_overlap_mm.max) < 3.0 and after.sword_overlap_mm.max < 3.0,
			label + " relaxed limb clearance")
	elif case[1] == &"attack":
		_check(after.torso_cover_pct.min < 80.0 and sweep > 68.0, label + " strike path and shield opening")
		_check(after.leg_overlap_mm.max <= maxf(10.0, before.leg_overlap_mm.max + 0.1),
			label + " no worse shield overlap during the strike")
	else:
		var minimum := 69.0 if case[1] == &"run" else (78.0 if case[1] == &"walk" else 85.0)
		_check(after.torso_cover_pct.mean >= minimum, label + " shield coverage")
		_check(after.leg_overlap_mm.max <= 10.0, label + " shield/leg clearance")
	_check(after.arm_overlap_mm.max <= 5.0, label + " shield/arm clearance")


func _scale_transition(visual: Legionary, audit: Audit) -> void:
	visual.set_state(&"run")
	for frame in 64:
		visual.step(STEP)
		await process_frame
	var prior := audit.shield.global_position
	var largest_step := 0.0
	var leg_overlap := 0.0
	var arm_overlap := 0.0
	var visibility := 100.0
	for size in [0.90, 1.0, Refinement.PREFERRED_SCALE]:
		var seconds := absf(visual.refinement.visual_scale - size) / Refinement.SCALE_UNITS_PER_SECOND
		visual.refinement.set_shield_scale(size)
		for frame in ceili((seconds + 0.30) / STEP):
			visual.step(STEP)
			await process_frame
			var current := audit.shield.global_position
			largest_step = maxf(largest_step, current.distance_to(prior))
			var sample := audit.sample()
			leg_overlap = maxf(leg_overlap, sample.leg_overlap_mm)
			arm_overlap = maxf(arm_overlap, sample.arm_overlap_mm)
			visibility = minf(visibility, sample.vision_open_pct)
			_check(sample.grip_error_mm < 0.25, "grip stays anchored while changing sizes")
			prior = current
		_check(is_equal_approx(visual.refinement.visual_scale, size), "size change settles while running")
	_check(largest_step < 0.085, "size changes preserve shield movement continuity")
	_report["scale_switch"] = {
		"max_step_mm": largest_step * 1000.0,
		"leg_overlap_mm": leg_overlap,
		"arm_overlap_mm": arm_overlap,
		"vision_open_pct": visibility,
	}


func _sword_run(demo: Node3D, catalog: Catalog) -> void:
	var modes := [
		["unarmed", false, false, 0.95],
		["relaxed", true, false, 0.95],
		["combat", true, true, 0.95],
		["combat_100", true, true, 1.0],
		["combat_90", true, true, 0.90],
	]
	var results := {}
	var fields := BODY_FIELDS + KIT_FIELDS + ["right_hand_forward_mm", "blade_pitch_deg", "blade_body_overlap_mm", "blade_shield_hit"]
	for mode in modes:
		var baseline := _spawn(demo, catalog, true)
		var candidate := _spawn(demo, catalog, true)
		if baseline.refinement == null or candidate.refinement == null:
			_check(false, "running comparison uses the staged Grip assets")
			baseline.actor.free()
			candidate.actor.free()
			return
		candidate.refinement.sword_run_swing = true
		for visual in [baseline, candidate]:
			visual.refinement.set_shield_scale(mode[3], true)
			_set_case(visual, [mode[0], &"run", mode[1], mode[2]])
		var audits := [Audit.new(baseline.actor, demo.terrain.height_at), Audit.new(candidate.actor, demo.terrain.height_at)]
		var rows := [[], []]
		var frames := ceili((baseline.actor.player.current_animation_length * 2.0 + 0.65) / STEP)
		for frame in frames:
			var x: float = demo._origin.x + frame * STEP * demo.RUN_SPEED
			var z: float = demo.valley.road_z(x) + 0.22
			var heading := atan2(0.1, demo.valley.road_z(x + 0.1) - demo.valley.road_z(x))
			for visual in [baseline, candidate]:
				visual.actor.position = demo._ground(x, z)
				visual.actor.rotation.y = heading
				visual.step(STEP)
			await process_frame
			for foot in ["LeftFoot", "RightFoot"]:
				_foot_delta = maxf(_foot_delta, baseline.pose.world(foot).origin.distance_to(candidate.pose.world(foot).origin))
			if frame < 39:
				continue
			rows[0].append(_running_sample(baseline, audits[0], mode[1]))
			rows[1].append(_running_sample(candidate, audits[1], mode[1]))
		var used_fields := fields if mode[1] else BODY_FIELDS + ["right_hand_forward_mm"]
		var before := _summarize(rows[0], used_fields)
		var after := _summarize(rows[1], used_fields)
		var label: String = mode[0]
		var before_span: float = before.right_hand_forward_mm.max - before.right_hand_forward_mm.min
		var span: float = after.right_hand_forward_mm.max - after.right_hand_forward_mm.min
		var head_delta := 0.0
		for index in rows[0].size():
			head_delta = maxf(head_delta, absf(rows[0][index].head_pitch_deg - rows[1][index].head_pitch_deg))
		_check(head_delta < 0.1, label + " retains the approved running gaze")
		if mode[1]:
			var min_span := 70.0 if mode[2] else 135.0
			_check(span > min_span and span < 229.0 and span > before_span + 45.0, label + " stride-driven right arm")
			_check(after.wrist_deviation_deg.max < 25.0 and after.grip_error_mm.max < 0.25, label + " wrist and mount")
			_check(after.blade_body_overlap_mm.max < 3.0 and after.sword_overlap_mm.max < 3.0
				and after.sword_ground_mm.min > 0.0 and after.blade_shield_hit.max == 0.0, label + " blade clearance")
			if mode[2]:
				_check(after.torso_cover_pct.mean >= before.torso_cover_pct.mean - 4.0
					and after.vision_open_pct.min >= 96.0 and after.leg_overlap_mm.max < 10.0
					and after.arm_overlap_mm.max < 5.0, label + " keeps the scutum guard")
			else:
				_check(after.blade_pitch_deg.max < -25.0 and after.torso_cover_pct.max <= 24.0, label + " downward carry")
		results[label] = {"m41c": before, "m41d": after, "hand_range_mm": span, "reference_range_mm": before_span, "head_delta_deg": head_delta}
		print("M4.1D ", label, " | right hand swing ", snappedf(before_span, 0.01), " → ", snappedf(span, 0.01),
			" mm | cover ", after.get("torso_cover_pct", {}).get("mean", "-"), " | max wrist ",
			after.get("wrist_deviation_deg", {}).get("max", "-"))
		baseline.actor.free()
		candidate.actor.free()
	_check(results.combat.hand_range_mm < results.relaxed.hand_range_mm * 0.85, "combat swing is more compact than relaxed carry")
	_report["sword_run"] = results


func _running_sample(visual: Legionary, audit: Audit, equipped: bool) -> Dictionary:
	var sample := audit.sample_posture()
	var chest := visual.pose._chest(visual.actor.global_basis.z)
	sample["right_hand_forward_mm"] = (chest.affine_inverse() * visual.pose.world("RightHand").origin).z * 1000.0
	if not equipped:
		return sample
	sample.merge(audit.sample())
	var to_shield := audit.shield.global_transform.affine_inverse() * audit.sword.global_transform
	var hits := false
	for x in [-0.015, 0.0, 0.015]:
		hits = hits or audit._ray(to_shield * Vector3(x, 0.075, 0), to_shield * Vector3(x, 0.687, 0))
	var hips := visual.pose.world("Hips").origin
	var body := [[hips - Vector3.UP * 0.12, visual.pose.world("Spine").origin, 0.17],
		[visual.pose.world("Spine").origin, visual.pose.world("Neck").origin, 0.17]]
	var overlap := 0.0
	for point in audit.sword_points:
		if point.y > 0.075:
			overlap = maxf(overlap, Audit._overlap(audit.sword.global_transform * point, body))
	sample["blade_body_overlap_mm"] = overlap * 1000.0
	sample["blade_shield_hit"] = float(hits)
	return sample


func _drawn_run_cycle(demo: Node3D, catalog: Catalog) -> void:
	var unarmed := _spawn(demo, catalog, true)
	var reference := _spawn(demo, catalog, true)
	var candidate := _spawn(demo, catalog, true, true)
	if not _validate_assets(unarmed, candidate) or candidate.drawn_run == null or reference.refinement == null:
		_check(false, "drawn running variant uses the staged Grip assets")
		for visual in [unarmed, reference, candidate]:
			visual.actor.free()
		return
	var versions := [unarmed, reference, candidate]
	var audits: Array[Audit] = []
	for visual: Legionary in versions:
		visual.refinement.sword_run_swing = true
		visual.refinement.set_shield_scale(0.95, true)
		_set_case(visual, ["drawn", &"run", visual != unarmed, false])
		audits.append(Audit.new(visual.actor, demo.terrain.height_at))
	var length := reference.actor.player.current_animation_length
	var frames := roundi(length / STEP)
	var phases := []
	var rows := [[], [], []]
	var head_error := 0.0
	for frame in frames * 3:
		var x: float = demo._origin.x + frame * STEP * demo.RUN_SPEED
		var z: float = demo.valley.road_z(x) + 0.22
		var heading := atan2(0.1, demo.valley.road_z(x + 0.1) - demo.valley.road_z(x))
		for visual: Legionary in versions:
			visual.actor.position = demo._ground(x, z)
			visual.actor.rotation.y = heading
			visual.step(STEP)
		await process_frame
		_match_feet(reference, candidate)
		_match_feet(unarmed, candidate)
		if frame < frames * 2:
			continue
		var phase := reference.actor.player.current_animation_position / length
		phases.append(phase)
		for index in versions.size():
			var visual: Legionary = versions[index]
			var sample := _running_sample(visual, audits[index], index > 0)
			sample.merge(_arm_angles(visual))
			rows[index].append(sample)
		var before := reference.pose.world("Head").basis.orthonormalized().get_rotation_quaternion()
		var after := candidate.pose.world("Head").basis.orthonormalized().get_rotation_quaternion()
		head_error = maxf(head_error, rad_to_deg(before.angle_to(after)))

	var before_fields := BODY_FIELDS + ["shoulder_deg", "elbow_deg", "wrist_deg", "thigh_deg", "elbow_behind_mm", "thorax_yaw_deg"]
	var armed_fields := before_fields + KIT_FIELDS + ["blade_pitch_deg", "blade_body_overlap_mm", "blade_shield_hit"]
	var unarmed_stats := _summarize(rows[0], before_fields)
	var old_stats := _summarize(rows[1], armed_fields)
	var new_stats := _summarize(rows[2], armed_fields)
	var shoulder_sync := _correlation(rows[0], "shoulder_deg", rows[2], "shoulder_deg")
	var leg_sync := _correlation(rows[2], "thigh_deg", rows[2], "shoulder_deg")
	_check(shoulder_sync > 0.95 and leg_sync < -0.75, "drawn shoulder follows the unarmed cycle and opposes its leg")
	var span: float = new_stats.shoulder_deg.max - new_stats.shoulder_deg.min
	_check(span > 55.0 and span < 90.0 and new_stats.elbow_behind_mm.max > 90.0, "wide shoulder arc and deliberate elbow drive")
	_check(new_stats.elbow_deg.min >= 50.0 and new_stats.elbow_deg.max <= 70.0, "running elbow flexion")
	_check(new_stats.wrist_deg.max < 13.0 and new_stats.wrist_deg.max - new_stats.wrist_deg.min < 0.15,
		"wrist stays firm in forearm space")
	_check(head_error < 0.13 and new_stats.trunk_lean_deg.mean > old_stats.trunk_lean_deg.mean + 2.0,
		"gaze preserved with extra torso lean")
	_check(new_stats.blade_pitch_deg.max > 22.0 and new_stats.blade_shield_hit.max == 0.0
		and new_stats.blade_body_overlap_mm.max < 3.0 and new_stats.sword_overlap_mm.max < 3.0
		and new_stats.sword_ground_mm.min > 0.0, "gladius stays clear and rises during the forward drive")
	_check(new_stats.leg_overlap_mm.max < 3.0 and new_stats.arm_overlap_mm.max < 3.0
		and new_stats.grip_error_mm.max < 0.25, "carry shield and original grips")
	var matched_phases := []
	for target in [0.0, 0.25, 0.50, 0.75]:
		var best := 0
		for index in phases.size():
			if absf(phases[index] - target) < absf(phases[best] - target):
				best = index
		var measurements := []
		for row in rows:
			var sample: Dictionary = row[best]
			measurements.append(Vector3(sample.shoulder_deg, sample.elbow_deg, sample.wrist_deg))
		matched_phases.append({"phase": phases[best], "angles": measurements.map(func(a: Vector3) -> Array: return [a.x, a.y, a.z])})
	var preservation := await _outside_drawn_run(reference, candidate, audits[1], audits[2])
	_report["drawn_run"] = {
		"unarmed_m41d": unarmed_stats, "drawn_m41d": old_stats, "drawn_m41e": new_stats,
		"right_shoulder_sync": shoulder_sync, "right_thigh_opposition": leg_sync, "head_delta_deg": head_error,
		"matched_phases": matched_phases, "outside_drawn_run": preservation,
	}
	print("Drawn run | shoulder %.2f..%.2f | elbow %.2f..%.2f | wrist %.2f..%.2f | thigh correlation %.3f" % [
		new_stats.shoulder_deg.min, new_stats.shoulder_deg.max, new_stats.elbow_deg.min, new_stats.elbow_deg.max,
		new_stats.wrist_deg.min, new_stats.wrist_deg.max, leg_sync])
	for visual: Legionary in versions:
		visual.actor.free()


func _match_feet(reference: Legionary, candidate: Legionary) -> void:
	for foot in ["LeftFoot", "RightFoot"]:
		_foot_delta = maxf(_foot_delta, reference.pose.world(foot).origin.distance_to(candidate.pose.world(foot).origin))


func _gladius_orientation(demo: Node3D, catalog: Catalog) -> void:
	var reference := _spawn(demo, catalog, true, true)
	var candidate := _spawn(demo, catalog, true, true)
	if not _validate_assets(reference, candidate) or candidate.drawn_run == null:
		reference.actor.free()
		candidate.actor.free()
		return
	var versions := [reference, candidate]
	var audits: Array[Audit] = []
	for visual: Legionary in versions:
		visual.refinement.sword_run_swing = true
		visual.refinement.set_shield_scale(0.95, true)
		_set_case(visual, ["drawn", &"run", true, false])
		audits.append(Audit.new(visual.actor, demo.terrain.height_at))
	candidate.drawn_run.inward_gladius = true
	var rig := candidate.actor.skeleton
	var hand := candidate.pose.right[2]
	var mount := audits[1].sword.transform
	var frames := roundi(candidate.actor.player.current_animation_length / STEP)
	var rows := [[], []]
	var palm_step := 0.0
	var palm_span := 0.0
	var first_palm := Quaternion.IDENTITY
	var last_palm := Quaternion.IDENTITY
	for frame in frames * 4:
		var x: float = demo._origin.x + frame * STEP * demo.RUN_SPEED
		var z: float = demo.valley.road_z(x) + 0.22
		var heading := atan2(0.1, demo.valley.road_z(x + 0.1) - demo.valley.road_z(x))
		for visual: Legionary in versions:
			visual.actor.position = demo._ground(x, z)
			visual.actor.rotation.y = heading
			visual.step(STEP)
		await process_frame
		_match_feet(reference, candidate)
		for joint in rig.get_bone_count():
			if joint != hand:
				_check(rig.get_bone_pose(joint).is_equal_approx(reference.actor.skeleton.get_bone_pose(joint)),
					"bones other than the right hand retain the M4.1E pose")
		_check(rig.get_bone_pose_position(hand).is_equal_approx(reference.actor.skeleton.get_bone_pose_position(hand)),
			"the hand's position remains driven by the original arm")
		_check(audits[1].shield.global_transform.is_equal_approx(audits[0].shield.global_transform), "shield motion matches M4.1E")
		if frame < frames * 2:
			continue
		for index in versions.size():
			var visual: Legionary = versions[index]
			var sample := _running_sample(visual, audits[index], true)
			var blade: Vector3 = visual.actor.global_basis.inverse() * sample.blade_direction
			sample["blade_yaw_deg"] = rad_to_deg(atan2(blade.x, blade.z))
			sample["blade_abs_pitch_deg"] = absf(sample.blade_pitch_deg)
			sample["blade_forward_angle_deg"] = rad_to_deg(blade.angle_to(Vector3.BACK))
			rows[index].append(sample)
		var palm := rig.get_bone_pose_rotation(hand)
		if frame == frames * 2:
			first_palm = palm
		else:
			palm_step = maxf(palm_step, rad_to_deg(last_palm.angle_to(palm)))
			palm_span = maxf(palm_span, rad_to_deg(first_palm.angle_to(palm)))
		last_palm = palm
	var fields := ["blade_yaw_deg", "blade_pitch_deg", "blade_abs_pitch_deg", "blade_forward_angle_deg", "sword_overlap_mm", "blade_body_overlap_mm",
		"blade_shield_hit", "sword_ground_mm", "grip_error_mm"]
	var before := _summarize(rows[0], fields)
	var after := _summarize(rows[1], fields)
	_check(before.blade_yaw_deg.max < 0.0 and after.blade_yaw_deg.min > 0.0
		and after.blade_forward_angle_deg.mean < before.blade_forward_angle_deg.mean,
		"blade points to the other side at a shallower angle")
	_check(after.blade_abs_pitch_deg.max < before.blade_abs_pitch_deg.max and after.blade_abs_pitch_deg.mean < before.blade_abs_pitch_deg.mean,
		"less vertical tilt over the gait cycle")
	_check(audits[1].sword.transform == mount and after.grip_error_mm.max < 0.25 and palm_step < 4.2,
		"rigid weapon mount and continuous wrist adjustment")
	_check(after.sword_overlap_mm.max < 3.0 and after.blade_body_overlap_mm.max < 3.0 and after.blade_shield_hit.max == 0.0
		and after.sword_ground_mm.min > 0.0, "gladius clearance during relaxed running")
	var preservation := await _outside_drawn_run(reference, candidate, audits[0], audits[1])
	_report["relaxed_run_gladius"] = {"m41e": before, "m41f": after, "max_wrist_step_deg_at_60hz": palm_step,
		"max_wrist_delta_from_cycle_start_deg": palm_span,
		"outside_drawn_run": preservation}
	print("Gladius | yaw %.1f to %.1f -> %.1f to %.1f | max pitch %.1f -> %.1f | wrist step %.2f" % [
		before.blade_yaw_deg.min, before.blade_yaw_deg.max, after.blade_yaw_deg.min, after.blade_yaw_deg.max,
		before.blade_abs_pitch_deg.max, after.blade_abs_pitch_deg.max, palm_step])
	for visual: Legionary in versions:
		visual.actor.free()


func _arm_angles(visual: Legionary) -> Dictionary:
	var pose := visual.pose
	var arm := pose.world("RightArm")
	var fore := pose.world("RightForeArm")
	var hand := pose.world("RightHand")
	var forward := visual.actor.global_basis.z
	var upper := arm.origin.direction_to(fore.origin)
	var elbow := fore.origin.direction_to(hand.origin)
	var thigh := pose.world("RightUpLeg").origin.direction_to(pose.world("RightLeg").origin)
	var wrist := fore.basis.orthonormalized().inverse() * hand.basis.orthonormalized()
	var rest := pose.skeleton.get_bone_rest(pose.bones.RightHand).basis
	var chest_rest := pose.skeleton.get_bone_global_rest(pose.bones.Spine2).basis
	var chest := pose.world("Spine2").basis.orthonormalized() * chest_rest.inverse()
	return {
		"shoulder_deg": rad_to_deg(atan2(upper.dot(forward), -upper.y)),
		"elbow_deg": rad_to_deg(upper.angle_to(elbow)),
		"wrist_deg": rad_to_deg(rest.get_rotation_quaternion().angle_to(wrist.get_rotation_quaternion())),
		"thigh_deg": rad_to_deg(atan2(thigh.dot(forward), -thigh.y)),
		"elbow_behind_mm": (pose.world("Hips").origin - fore.origin).dot(forward) * 1000.0,
		"thorax_yaw_deg": rad_to_deg(forward.signed_angle_to(chest.z.slide(Vector3.UP), Vector3.UP)),
	}


func _correlation(first: Array, axis: String, second: Array, other_axis: String) -> float:
	var x := 0.0
	var y := 0.0
	var xx := 0.0
	var yy := 0.0
	var xy := 0.0
	for index in first.size():
		var a: float = first[index][axis]
		var b: float = second[index][other_axis]
		x += a
		y += b
		xx += a * a
		yy += b * b
		xy += a * b
	var n := float(first.size())
	return (n * xy - x * y) / sqrt(maxf(0.001, (n * xx - x * x) * (n * yy - y * y)))


func _outside_drawn_run(reference: Legionary, candidate: Legionary, old_audit: Audit, new_audit: Audit) -> Dictionary:
	var modes := [["walk", &"walk", true, false], ["idle", &"guard", true, false],
		["block", &"block", true, true], ["attack", &"attack", true, true],
		["combat_run", &"run", true, true], ["unarmed_run", &"run", false, false]]
	var report := {}
	for mode in modes:
		_set_case(reference, mode)
		_set_case(candidate, mode)
		var pose_delta := 0.0
		var cover_delta := 0.0
		var guard_cover := 0.0
		var counted := 0
		for frame in 92:
			reference.step(STEP)
			candidate.step(STEP)
			await process_frame
			if frame < 35:
				continue
			for joint in reference.actor.skeleton.get_bone_count():
				var q1 := reference.actor.skeleton.get_bone_pose_rotation(joint)
				var q2 := candidate.actor.skeleton.get_bone_pose_rotation(joint)
				pose_delta = maxf(pose_delta, rad_to_deg(q1.angle_to(q2)))
			if mode[0] == "combat_run":
				var before := old_audit.sample()
				var after := new_audit.sample()
				cover_delta = maxf(cover_delta, absf(before.torso_cover_pct - after.torso_cover_pct))
				guard_cover += after.torso_cover_pct
				counted += 1
		var name_: String = mode[0]
		_check(pose_delta < 0.13 and cover_delta < 0.01, name_ + " retains the reference pose")
		report[name_] = {"max_bone_rotation_delta_deg": pose_delta, "max_torso_cover_delta_pct": cover_delta,
			"guard_cover_mean_pct": guard_cover / maxi(1, counted)}
	return report


func _run() -> void:
	var demo := Demo.instantiate()
	root.add_child(demo)
	demo.set_physics_process(false)
	var catalog := Catalog.new()
	var options := OS.get_cmdline_user_args()
	if not "--gladius-only" in options:
		if not "--drawn-run-only" in options:
			if not "--sword-run-only" in options:
				for scale in Refinement.SHIELD_SCALES:
					await _cycles(demo, catalog, scale)
			await _sword_run(demo, catalog)
		await _drawn_run_cycle(demo, catalog)
	await _gladius_orientation(demo, catalog)
	demo.free()
	_check(_foot_delta < 0.001, "leg and foot trajectories match the reference")
	_report["max_foot_delta_mm"] = _foot_delta * 1000.0
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--report="):
			var report := FileAccess.open(argument.trim_prefix("--report="), FileAccess.WRITE)
			if report != null:
				report.store_string(JSON.stringify(_report, "\t") + "\n")
	print("Roman posture | ", "FAIL" if _failed else "PASS")
	quit(1 if _failed else 0)
