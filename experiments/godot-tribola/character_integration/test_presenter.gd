extends SceneTree

const Catalog := preload("res://character_integration/catalog.gd")
const Presenter := preload("res://character_integration/presenter.gd")
const Legionary := preload("res://character_integration/legionary_visual.gd")
const Audit := preload("res://character_integration/pose_audit.gd")
const Demo := preload("res://character_integration/character_demo.tscn")
const Review := preload("res://character_integration/demo.gd").Review
const STEP := 1.0 / 60.0
const METRICS := [
	"face_visible_pct", "vision_open_pct", "torso_cover_pct", "leg_overlap_mm",
	"arm_overlap_mm", "grip_error_mm", "grip_error_deg", "blade_pitch_deg",
]
const POSTURE_METRICS := [
	"shield_ground_mm", "sword_ground_mm", "sword_overlap_mm",
	"wrist_deviation_deg", "shoulder_elevation_deg",
]

var failed := false
var _report := {}


func _initialize() -> void:
	_run.call_deferred()


func check(condition: bool, label: String) -> void:
	if not condition:
		failed = true
		printerr("FAIL | ", label)


func _spawn(catalog: Catalog, equipped: bool, relaxed_modes := false) -> Legionary:
	var actor := Presenter.new()
	root.add_child(actor)
	actor.setup(catalog, catalog.profile_for("rom", "legionary", "legionario"),
		["sword", "shield"], Callable())
	var visual := Legionary.new()
	visual.setup(actor, equipped, relaxed_modes)
	return visual


func _resources(catalog: Catalog) -> void:
	# Roman Light V1.1 added ROM-EQ-004 (parma) and ROM-EQ-005 (hasta velitaris) to the M3.5 seven.
	check(catalog.equipment.size() == 9 and catalog.profiles.size() == 5, "M3.5 catalog + Roman Light V1.1")
	check(catalog.profile_for("rom", "legionary", "legionario").get("id") == "roman_heavy_infantry", "legionary mapping")
	check(catalog.profile_for("lus", "viriato", "chefe").is_empty(), "Viriato outside this integration")
	check((Presenter.asset_basis({"tip_axis": "+Y"}, "+Z") * Vector3.UP).is_equal_approx(Vector3.BACK), "tip +Y to +Z")
	check(Presenter.asset_basis({"top_axis": "+Y"}, "+Z") == Basis.IDENTITY, "shield remains in asset basis")
	var scene := catalog.piece("ROM-EQ-001")
	if scene == null:
		check(not "--require-local" in OS.get_cmdline_user_args(), "local library staged")
		return
	check(scene == catalog.piece("ROM-EQ-001"), "packed scene cache")
	check(catalog.piece("LUS-EQ-004", "projectile") != null, "separate sling projectile")
	var first := scene.instantiate()
	var second := scene.instantiate()
	var first_mesh: MeshInstance3D = first.find_children("*", "MeshInstance3D")[0]
	var second_mesh: MeshInstance3D = second.find_children("*", "MeshInstance3D")[0]
	check(first_mesh.mesh == second_mesh.mesh and first_mesh.get_active_material(0) == second_mesh.get_active_material(0),
		"shared mesh and material")
	first.free()
	second.free()


func _grip(candidate: Legionary) -> void:
	for mesh: MeshInstance3D in candidate.actor.body.find_children("*", "MeshInstance3D", true, false):
		var left := mesh.find_blend_shape_by_name(&"Grip_Left")
		var right := mesh.find_blend_shape_by_name(&"Grip_Right")
		if left < 0 or right < 0:
			continue
		check(mesh.get_blend_shape_value(left) == 1.0 and mesh.get_blend_shape_value(right) == 1.0, "Grip GLB closes both hands")
		candidate.actor.show_slot("shield", false)
		check(mesh.get_blend_shape_value(left) == 0.0 and mesh.get_blend_shape_value(right) == 1.0, "left releases independently")
		candidate.actor.show_slot("shield", true)
		candidate.actor.show_slot("sword", false)
		check(mesh.get_blend_shape_value(left) == 1.0 and mesh.get_blend_shape_value(right) == 0.0, "right releases independently")
		candidate.actor.show_slot("sword", true)
		return
	check(false, "real Grip mesh found")


func _summarize(rows: Array, metrics: Array = METRICS) -> Dictionary:
	var stats := {}
	for field in metrics:
		var minimum := INF
		var maximum := -INF
		var total := 0.0
		for row: Dictionary in rows:
			var value: float = row[field]
			minimum = minf(value, minimum)
			maximum = maxf(value, maximum)
			total += value
		stats[field] = {"min": snappedf(minimum, 0.01), "mean": snappedf(total / rows.size(), 0.01), "max": snappedf(maximum, 0.01)}
	return stats


func _sample_cycles(baseline: Legionary, candidate: Legionary) -> void:
	var probes: Array[Audit] = [Audit.new(baseline.actor), Audit.new(candidate.actor)]
	var states := [&"guard", &"walk", &"run", &"attack", &"guard", &"block", &"guard"]
	var labels := ["guard", "walk", "run", "attack", "recovery", "block", "unblock"]
	var lower_delta := 0.0
	var history: Array[Dictionary] = []
	var shield_step := 0.0
	for index in states.size():
		var state: StringName = states[index]
		baseline.set_state(state)
		candidate.set_state(state)
		var clip := candidate.actor.player.get_animation(candidate._active)
		var frames := ceili((Legionary.ATTACK_DURATION if state == &"attack" else clip.length + 0.35) / STEP)
		var rows := [[], []]
		var directions := PackedVector3Array()
		for frame in frames:
			baseline.step(STEP)
			candidate.step(STEP)
			# Flush the skeleton and BoneAttachment update in both variants before sampling.
			await process_frame
			var old := probes[0].sample()
			var new_pose := probes[1].sample()
			if not history.is_empty():
				shield_step = maxf(shield_step, new_pose.shield_position.distance_to(history[-1].shield_position))
			history.append(new_pose)
			for bone in ["LeftUpLeg", "LeftLeg", "LeftFoot", "RightUpLeg", "RightLeg", "RightFoot"]:
				var id: int = candidate.pose.bones[bone]
				var old_rotation := baseline.actor.skeleton.get_bone_pose_rotation(id)
				var current := candidate.actor.skeleton.get_bone_pose_rotation(id)
				lower_delta = maxf(lower_delta, old_rotation.angle_to(current))
			if frame >= 21 or state == &"attack":
				rows[0].append(old)
				rows[1].append(new_pose)
				directions.append(new_pose.blade_direction)
		var reference := _summarize(rows[0])
		var adjusted := _summarize(rows[1])
		var sweep := 0.0
		for aim in directions:
			sweep = maxf(sweep, rad_to_deg(directions[0].angle_to(aim)))
		_report[labels[index]] = {"frames": frames, "clip_s": clip.length, "m40": reference, "m41": adjusted, "blade_sweep_deg": snappedf(sweep, 0.01)}
		print(labels[index], " | face min ", adjusted.face_visible_pct.min, " | torso mean ", adjusted.torso_cover_pct.mean,
			" | leg/arm max mm ", adjusted.leg_overlap_mm.max, "/", adjusted.arm_overlap_mm.max, " | blade ", sweep)
		if state in [&"walk", &"run"]:
			check(adjusted.torso_cover_pct.mean >= 65.0, labels[index] + " trunk cover")
		if state == &"block":
			check(adjusted.torso_cover_pct.mean >= _report.guard.m41.torso_cover_pct.mean,
				"block increases passive trunk coverage")
		if state == &"attack":
			check(sweep >= 70.0, "attack sword arc")
			check(adjusted.torso_cover_pct.min < _report.guard.m41.torso_cover_pct.mean - 10.0, "attack opens shield guard")
		else:
			check(adjusted.face_visible_pct.min >= 80.0, labels[index] + " face clearance")
		check(adjusted.leg_overlap_mm.max <= 10.0 and adjusted.arm_overlap_mm.max <= 5.0,
			labels[index] + " shield limb clearance")
		check(adjusted.grip_error_mm.max < 1.0 and adjusted.grip_error_deg.max < 0.2, labels[index] + " hand-to-item attachment")
	_report["transitions"] = {"max_shield_step_mm": snappedf(shield_step * 1000.0, 0.01), "max_leg_rotation_delta_deg": rad_to_deg(lower_delta)}
	check(absf(_report.recovery.m41.torso_cover_pct.mean - _report.guard.m41.torso_cover_pct.mean) <= 12.0, "attack returns to guard")
	check(lower_delta < deg_to_rad(0.13), "same local locomotion rotations in both versions")
	check(shield_step < 0.085, "shield transitions without a position jump")


func _sample_m41b(catalog: Catalog, previous: Legionary, demo: Node3D) -> void:
	var candidate := _spawn(catalog, true, true)
	check(candidate.posture != null, "M4.1B posture on the real Grip rig")
	if candidate.posture == null:
		candidate.actor.free()
		return
	var ground := Callable(demo.terrain, "height_at")
	var origin: Vector3 = demo._origin
	candidate.posture.set_ground(ground)
	var probes := [Audit.new(previous.actor, ground), Audit.new(candidate.actor, ground)]
	var cases := [
		["unarmed_idle", &"guard", false, false],
		["unarmed_walk", &"walk", false, false],
		["carry_idle", &"guard", true, false],
		["carry_walk", &"walk", true, false],
		["carry_run", &"run", true, false],
		["defensive_walk", &"walk", true, true],
		["defensive_run", &"run", true, true],
		["attack", &"attack", true, true],
		["recovery", &"guard", true, true],
		["block", &"block", true, true],
		["unblock", &"guard", true, true],
	]
	var detail := {}
	var metrics := METRICS + POSTURE_METRICS
	var peak_foot_delta := 0.0
	for case in cases:
		var action: StringName = case[1]
		for actor_: Legionary in [previous, candidate]:
			for slot in ["shield", "sword"]:
				actor_.actor.show_slot(slot, case[2])
			actor_.set_state(action)
		candidate.posture.combat_mode = case[3]
		candidate.step(0.0)
		var clip := candidate.actor.player.get_animation(candidate._active)
		var count := ceili((Legionary.ATTACK_DURATION if action == &"attack" else clip.length + 0.67) / STEP)
		var old := []
		var new_pose := []
		var blade_path := PackedVector3Array()
		for frame in count:
			# Traverse the actual road surface at the same gait rate.
			var travel := 0.0
			if action in [&"walk", &"run"]:
				travel = frame * STEP * (demo.RUN_SPEED if action == &"run" else demo.WALK_SPEED)
			var position := Vector3(origin.x + travel, 0.0, demo.valley.road_z(origin.x + travel) + 0.22)
			position.y = ground.call(position.x, position.z)
			var heading := atan2(0.1, demo.valley.road_z(position.x + 0.1) - demo.valley.road_z(position.x))
			for actor_: Legionary in [previous, candidate]:
				actor_.actor.position = position
				actor_.actor.rotation.y = heading
				actor_.step(STEP)
			await process_frame
			if frame < 39 and action != &"attack":
				continue
			old.append(probes[0].sample())
			var sample: Dictionary = probes[1].sample()
			new_pose.append(sample)
			blade_path.append(sample.blade_direction)
			if action in [&"walk", &"run"]:
				for foot in ["LeftFoot", "RightFoot"]:
					var deviation := previous.pose.world(foot).origin.distance_to(candidate.pose.world(foot).origin)
					peak_foot_delta = maxf(peak_foot_delta, deviation)
		var current := _summarize(new_pose, metrics)
		var original := _summarize(old, metrics)
		detail[case[0]] = {"frames": count, "m41": original, "m41b": current}
		if case[2]:
			check(current.grip_error_mm.max < 0.25 and current.grip_error_deg.max < 0.2, case[0] + " locked grips")
			check(current.wrist_deviation_deg.max < 37.0, case[0] + " wrist limit")
			check(current.shield_ground_mm.min > 0.0 and current.sword_ground_mm.min > 0.0, case[0] + " ground clearance")
		if not case[2]:
			check(is_zero_approx(candidate.posture.guard_blend), case[0] + " no equipped stance")
		elif not case[3]:
			check(current.torso_cover_pct.max <= 24.0, case[0] + " shield carried at side")
			check(current.blade_pitch_deg.max < -25.0 and current.blade_pitch_deg.min > -78.0, case[0] + " gladius angled down")
			check(maxf(current.leg_overlap_mm.max, current.arm_overlap_mm.max) < 3.0
				and current.sword_overlap_mm.max < 3.0, case[0] + " limb clearance")
		else:
			check(current.vision_open_pct.min >= 96.0, case[0] + " defensive eye line")
			var leg_limit := maxf(original.leg_overlap_mm.max, 10.0) if action == &"attack" else 10.0
			check(current.leg_overlap_mm.max <= leg_limit and current.arm_overlap_mm.max <= 5.0, case[0] + " defensive shield clearance")
		if case[0].begins_with("defensive"):
			check(current.torso_cover_pct.mean >= original.torso_cover_pct.mean - 3.0, case[0] + " preserves shield coverage")
		if action == &"attack":
			var sweep := 0.0
			for axis in blade_path:
				sweep = maxf(sweep, rad_to_deg(blade_path[0].angle_to(axis)))
			detail[case[0]]["blade_sweep_deg"] = sweep
			check(sweep >= 68.0 and current.torso_cover_pct.min < 80.0, "strike sweeps and opens guard")
		print("M4.1B ", case[0], " | wrist ", current.wrist_deviation_deg.max,
			" | shoulder ", current.shoulder_elevation_deg.max, " | sword ground/overlap ",
			current.sword_ground_mm.min, "/", current.sword_overlap_mm.max, " | shield leg/arm ",
			current.leg_overlap_mm.max, "/", current.arm_overlap_mm.max, " | cover ", current.torso_cover_pct.mean)
	check(detail.unarmed_walk.m41b.shoulder_elevation_deg.max < detail.unarmed_walk.m41.shoulder_elevation_deg.max - 6.0,
		"unarmed clavicle lift reduced on the same walk")
	check(peak_foot_delta < 0.001, "same foot trajectories and locomotion rate")
	detail["max_foot_delta_mm"] = peak_foot_delta * 1000.0
	_report["m41b"] = detail
	await _mode_transitions(candidate, probes[1])
	_grip(candidate)
	candidate.actor.free()


func _mode_transitions(candidate: Legionary, audit: Audit) -> void:
	candidate.set_state(&"walk")
	var prior := audit.sample()
	var max_shield_step := 0.0
	var max_sword_step := 0.0
	var min_ground := INF
	var max_wrist := 0.0
	var max_overlap := 0.0
	var biggest_turn := 0.0
	for mode in [false, true, false]:
		candidate.posture.combat_mode = mode
		for frame in 44:
			candidate.step(STEP)
			await process_frame
			var sample := audit.sample()
			max_shield_step = maxf(max_shield_step, sample.shield_position.distance_to(prior.shield_position))
			max_sword_step = maxf(max_sword_step, sample.sword_position.distance_to(prior.sword_position))
			biggest_turn = maxf(biggest_turn, rad_to_deg(sample.blade_direction.angle_to(prior.blade_direction)))
			min_ground = minf(min_ground, minf(sample.shield_ground_mm, sample.sword_ground_mm))
			max_wrist = maxf(max_wrist, sample.wrist_deviation_deg)
			max_overlap = maxf(max_overlap, maxf(sample.leg_overlap_mm, sample.arm_overlap_mm))
			prior = sample
		check(is_equal_approx(candidate.posture.guard_blend, float(mode)), "mode finishes interpolating")
		check(candidate._active == &"review/walk", "mode switch preserves the walk clip and phase")
	_report["m41b"]["mode_transitions"] = {
		"max_shield_step_mm": max_shield_step * 1000.0,
		"max_sword_step_mm": max_sword_step * 1000.0,
		"max_blade_step_deg": biggest_turn,
		"min_ground_mm": min_ground,
		"peak_wrist_deg": max_wrist,
		"peak_shield_overlap_mm": max_overlap,
	}
	check(max_shield_step < 0.07 and max_sword_step < 0.07 and biggest_turn < 18.0, "continuous mode transitions at 60 Hz")
	check(min_ground > 0.0 and max_wrist <= 27.0 and max_overlap < 12.0, "mode transitions keep clearance and wrist limits")


func _terrain_demo(demo: Node3D) -> void:
	check(is_instance_valid(demo.soldier) and is_instance_valid(demo.lusitanian), "two soldiers on the terrain")
	for actor: Node3D in [demo.soldier, demo.lusitanian]:
		check(is_equal_approx(demo.terrain.height_at(actor.position.x, actor.position.z), actor.position.y), "terrain placement")
	var before: Vector3 = demo.camera.position
	_key(KEY_C, true)
	_key(KEY_C, false)
	demo._place_camera()
	check(demo.tactical and demo.camera.position.y > before.y + 6.0, "tactical camera")
	_key(KEY_V, true)
	_key(KEY_V, false)
	demo._place_camera()
	check(demo.close_up and demo.camera.position.distance_to(demo.soldier.position) < 3.0, "inspection camera")
	_key(KEY_G, true)
	_key(KEY_G, false)
	check(demo.combat_mode and (demo.visual.posture == null or demo.visual.posture.combat_mode), "G selects combat mode")
	for frame in 36:
		demo._physics_process(STEP)
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	demo._unhandled_input(mouse)
	check(demo.visual.state == &"attack", "attack input")
	for frame in 66:
		demo._physics_process(STEP)
	check(demo.visual.state == &"guard", "player strike returns to guard")
	mouse = InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_RIGHT
	mouse.pressed = true
	Input.parse_input_event(mouse)
	Input.flush_buffered_events()
	demo._physics_process(STEP)
	check(demo.visual.state == &"block", "right mouse raises block")
	mouse = InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_RIGHT
	mouse.pressed = false
	Input.parse_input_event(mouse)
	Input.flush_buffered_events()
	demo._physics_process(STEP)
	check(demo.visual.state == &"guard", "release right mouse restores guard")
	var origin: Vector3 = demo.soldier.position
	_key(KEY_W, true)
	for frame in 18:
		demo._physics_process(STEP)
	check(demo.visual.state == &"walk" and demo.soldier.position.distance_to(origin) > 0.11, "W walks on terrain")
	_key(KEY_SHIFT, true)
	for frame in 20:
		demo._physics_process(STEP)
	check(demo.visual.state == &"run", "Shift accelerates into run")
	if demo.visual.refinement != null:
		var phase: float = demo.visual.actor.player.current_animation_position
		check(is_equal_approx(demo.visual.refinement.shield_scale, 0.95), "95% preferred at startup")
		for expected in [0.90, 1.0, 0.95]:
			_key(KEY_H, true)
			_key(KEY_H, false)
			check(is_equal_approx(demo.visual.refinement.shield_scale, expected), "H changes shield size")
			check(demo.visual.state == &"run" and demo.visual.actor.player.current_animation_position == phase,
				"size switch keeps the running phase")
		for frame in 16:
			demo._physics_process(STEP)
	_key(KEY_SHIFT, false)
	_key(KEY_W, false)
	_key(KEY_B, true)
	_key(KEY_B, false)
	check(demo.version == Review.M41E and demo.visual.drawn_run != null and not demo.visual.drawn_run.inward_gladius,
		"M4.1E retains the original grip orientation")
	_key(KEY_B, true)
	_key(KEY_B, false)
	check(demo.version == Review.M41D and demo.visual.drawn_run == null, "M4.1D posture comparison")
	_key(KEY_B, true)
	_key(KEY_B, false)
	check(demo.version == Review.M41C and (demo.visual.refinement == null or not demo.visual.refinement.sword_run_swing),
		"M4.1C posture comparison")
	_key(KEY_B, true)
	_key(KEY_B, false)
	check(demo.version == Review.M41B and demo.visual.refinement == null, "M4.1B posture comparison")
	_key(KEY_B, true)
	_key(KEY_B, false)
	check(demo.version == Review.M41 and demo.visual.posture == null, "M4.1 posture comparison")
	_key(KEY_B, true)
	_key(KEY_B, false)
	check(demo.version == Review.M40 and demo.visual.pose == null, "M4.0 socket comparison")
	_key(KEY_B, true)
	_key(KEY_B, false)
	check(demo.version == Review.M41F and demo.combat_mode and demo.visual.drawn_run != null
		and demo.visual.drawn_run.inward_gladius, "B restores M4.1F and the selected mode")
	_key(KEY_E, true)
	_key(KEY_E, false)
	for frame in 45:
		demo._physics_process(STEP)
	if demo.visual.posture != null:
		check(not demo.visual.has_equipment() and is_zero_approx(demo.visual.posture.guard_blend),
			"equipment off releases combat posture even with G selected")
		_key(KEY_G, true)
		_key(KEY_G, false)
		_key(KEY_E, true)
		_key(KEY_E, false)
		mouse = InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = true
		demo._unhandled_input(mouse)
		check(demo.visual.posture.preparing_strike, "LMB raises the gear before striking from relaxed mode")
		for frame in 25:
			demo._physics_process(STEP)
		check(demo.visual.state == &"attack", "prepared strike starts")
		for frame in 64 + 36:
			demo._physics_process(STEP)
		check(demo.visual.state == &"guard" and is_zero_approx(demo.visual.posture.guard_blend),
			"strike from relaxed returns to carry")


func _key(code: Key, pressed_: bool) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.physical_keycode = code
	key.pressed = pressed_
	Input.parse_input_event(key)
	Input.flush_buffered_events()


func _run() -> void:
	var catalog := Catalog.new()
	_resources(catalog)
	var demo := Demo.instantiate()
	root.add_child(demo)
	demo.set_physics_process(false)
	if catalog.scene(Catalog.LOCAL + "humanoids/roman_heavy_v2_smooth_grip.glb") != null:
		var reference := Catalog.new()
		reference.attachment_profiles.erase("mixamo28_grip")
		var baseline := _spawn(reference, false)
		var candidate := _spawn(catalog, true)
		check(candidate.pose != null and baseline.actor.mounted.size() == 2, "both M4.0 and M4.1 assets mounted")
		if candidate.pose != null and baseline.actor.mounted.size() == 2:
			_grip(candidate)
			await _sample_cycles(baseline, candidate)
			await _sample_m41b(catalog, candidate, demo)
		baseline.actor.free()
		candidate.actor.free()
	else:
		check(not "--require-local" in OS.get_cmdline_user_args(), "Grip handoff staged")
	_terrain_demo(demo)
	demo.free()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--report="):
			var report := FileAccess.open(argument.trim_prefix("--report="), FileAccess.WRITE)
			if report != null:
				report.store_string(JSON.stringify(_report, "\t") + "\n")
	print("Character presentation | ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)
