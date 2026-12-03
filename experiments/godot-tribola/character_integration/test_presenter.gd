extends SceneTree

const Catalog := preload("res://character_integration/catalog.gd")
const Presenter := preload("res://character_integration/presenter.gd")
const Legionary := preload("res://character_integration/legionary_visual.gd")
const Audit := preload("res://character_integration/pose_audit.gd")
const Demo := preload("res://character_integration/character_demo.tscn")
const STEP := 1.0 / 60.0
const METRICS := [
	"face_visible_pct", "vision_open_pct", "torso_cover_pct", "leg_overlap_mm",
	"arm_overlap_mm", "grip_error_mm", "grip_error_deg", "blade_pitch_deg",
]

var failed := false
var _report := {}


func _initialize() -> void:
	_run.call_deferred()


func check(condition: bool, label: String) -> void:
	if not condition:
		failed = true
		printerr("FAIL | ", label)


func _spawn(catalog: Catalog, equipped: bool) -> Legionary:
	var actor := Presenter.new()
	root.add_child(actor)
	actor.setup(catalog, catalog.profile_for("rom", "legionary", "legionario"),
		["sword", "shield"], Callable())
	var visual := Legionary.new()
	visual.setup(actor, equipped)
	return visual


func _resources(catalog: Catalog) -> void:
	check(catalog.equipment.size() == 7 and catalog.profiles.size() == 5, "M3.5 catalog")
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


func _summarize(rows: Array) -> Dictionary:
	var stats := {}
	for field in METRICS:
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


func _terrain_demo() -> void:
	var demo := Demo.instantiate()
	root.add_child(demo)
	demo.set_physics_process(false)
	check(is_instance_valid(demo.soldier) and is_instance_valid(demo.lusitanian), "two soldiers on the terrain")
	for actor: Node3D in [demo.soldier, demo.lusitanian]:
		check(is_equal_approx(demo.terrain.height_at(actor.position.x, actor.position.z), actor.position.y), "terrain placement")
	var before: Vector3 = demo.camera.position
	demo.tactical = true
	demo._place_camera()
	check(demo.camera.position.y > before.y + 6.0, "tactical camera")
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
	_key(KEY_SHIFT, false)
	_key(KEY_W, false)
	demo.comparison = true
	demo._spawn_soldier(demo.soldier.position, demo.soldier.rotation.y)
	check(demo.visual.pose == null, "M4.0 socket comparison")
	demo.free()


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
	if catalog.scene(Catalog.LOCAL + "humanoids/roman_heavy_v2_smooth_grip.glb") != null:
		var reference := Catalog.new()
		reference.attachment_profiles.erase("mixamo28_grip")
		var baseline := _spawn(reference, false)
		var candidate := _spawn(catalog, true)
		check(candidate.pose != null and baseline.actor.mounted.size() == 2, "both M4.0 and M4.1 assets mounted")
		if candidate.pose != null and baseline.actor.mounted.size() == 2:
			_grip(candidate)
			await _sample_cycles(baseline, candidate)
		baseline.actor.free()
		candidate.actor.free()
	else:
		check(not "--require-local" in OS.get_cmdline_user_args(), "Grip handoff staged")
	_terrain_demo()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--report="):
			var report := FileAccess.open(argument.trim_prefix("--report="), FileAccess.WRITE)
			if report != null:
				report.store_string(JSON.stringify(_report, "\t") + "\n")
	print("M4.1 presentation | ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)
