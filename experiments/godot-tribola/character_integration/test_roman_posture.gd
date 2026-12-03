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


func _spawn(demo: Node3D, catalog: Catalog, refine: bool) -> Legionary:
	var actor: Node3D = demo._make_actor(catalog, "rom", "legionary", "legionario")
	actor.position = demo._origin
	var visual := Legionary.new()
	visual.setup(actor, true, true, refine)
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


func _run() -> void:
	var demo := Demo.instantiate()
	root.add_child(demo)
	demo.set_physics_process(false)
	var catalog := Catalog.new()
	if not "--sword-run-only" in OS.get_cmdline_user_args():
		for scale in Refinement.SHIELD_SCALES:
			await _cycles(demo, catalog, scale)
	await _sword_run(demo, catalog)
	demo.free()
	_check(_foot_delta < 0.001, "leg and foot trajectories match M4.1B")
	_report["max_foot_delta_mm"] = _foot_delta * 1000.0
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--report="):
			var report := FileAccess.open(argument.trim_prefix("--report="), FileAccess.WRITE)
			if report != null:
				report.store_string(JSON.stringify(_report, "\t") + "\n")
	print("Roman posture | ", "FAIL" if _failed else "PASS")
	quit(1 if _failed else 0)
