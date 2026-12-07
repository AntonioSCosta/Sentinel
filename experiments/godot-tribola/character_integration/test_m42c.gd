extends SceneTree
## M4.2C: clip-owned locomotion and rest, the M4.2B strike kept intact, a softer
## fighting stance and a braced caetra block. The Roman must stay untouched.

const Demo := preload("res://character_integration/character_demo_m42.tscn")
const BaseDemo := preload("res://character_integration/demo.gd")
const Lusitanian := preload("res://character_integration/lusitanian_visual.gd")
const Catalog := preload("res://character_integration/catalog.gd")
const Legionary := preload("res://character_integration/legionary_visual.gd")
const Refinement := preload("res://character_integration/roman_posture_refinement.gd")
const Audit := preload("res://character_integration/pose_audit.gd")
const STEP := 1.0 / 60.0
const CASES := [
	["idle", &"guard", false], ["walk", &"walk", false], ["run", &"run", false],
	["combat_idle", &"guard", true], ["combat_walk", &"walk", true], ["combat_run", &"run", true],
	["block", &"block", true], ["attack", &"attack", true],
]

var failed := false
var report := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	if not condition:
		failed = true
		printerr("FAIL | ", label)


func _press(demo: BaseDemo, key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	demo._unhandled_input(event)


func _run() -> void:
	var demo := Demo.instantiate()
	root.add_child(demo)
	demo.set_physics_process(false)
	_roman(demo)
	_press(demo, KEY_V)
	_check(demo.close_up, "V retains inspection camera")
	_press(demo, KEY_C)
	_check(demo.tactical and not demo.close_up, "C retains tactical camera")
	_press(demo, KEY_C)
	_check(not demo.tactical, "C returns to third person")
	for index in [1, 2]:
		_press(demo, KEY_1 + index)
		_check(demo.selection == index and demo.visual is Lusitanian, "character selection %d" % index)
		if demo.visual is Lusitanian:
			_lusitanian(demo, index)
	_press(demo, KEY_1)
	_check(demo.selection == 0 and demo.visual.drawn_run.inward_gladius, "return to approved Roman")
	demo.free()
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--report="):
			var file := FileAccess.open(argument.trim_prefix("--report="), FileAccess.WRITE)
			if file != null:
				file.store_string(JSON.stringify(report, "\t") + "\n")
	print("M4.2C character integration | ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)


func _roman(demo: BaseDemo) -> void:
	var included := demo.visual
	var actor := demo._make_actor(Catalog.new(), "rom", "legionary", "legionario")
	actor.position = demo.soldier.position
	var approved := Legionary.new()
	approved.setup(actor, true, true, true, true)
	approved.posture.set_ground(demo.terrain.height_at)
	approved.refinement.sword_run_swing = true
	approved.refinement.set_shield_scale(Refinement.PREFERRED_SCALE, true)
	approved.drawn_run.inward_gladius = true
	var identical := true
	for row: Array in CASES:
		for visual: Legionary in [included, approved]:
			visual.posture.combat_mode = row[2]
			visual.set_state(row[1])
		for step in 90:
			included.step(STEP)
			approved.step(STEP)
			for joint in actor.skeleton.get_bone_count():
				identical = identical and included.actor.skeleton.get_bone_pose(joint).is_equal_approx(actor.skeleton.get_bone_pose(joint))
			for slot: String in actor.mounted:
				var current: Node3D = included.actor.mounted[slot]["node"]
				var reference: Node3D = actor.mounted[slot]["node"]
				identical = identical and _item_transform(included.actor.skeleton, current).is_equal_approx(_item_transform(actor.skeleton, reference))
	_check(identical, "M4.2C Roman poses match approved M4.1F through every state")
	report["roman_m41f_pose_match"] = identical
	actor.free()


func _lusitanian(demo: BaseDemo, index: int) -> void:
	var visual := demo.visual as Lusitanian
	var actor := visual.actor
	var weapon := "pole" if index == 2 else "sword"
	var label := "spear" if index == 2 else "sword"
	_check(actor.mounted.size() == 2 and actor.mounted.has(weapon) and actor.mounted.has("shield"), "correct modular kit")
	_check(actor.attachment_profile == "mixamo28_lusitanian_grip" and not actor.used_fallback, "Lusitanian native grip rig")
	_check(_hands(actor, 1.0), "both hands close on mounted items")
	_press(demo, KEY_E)
	_check(_hands(actor, 0.0), "both hands open after removing equipment")
	visual.request_strike()
	_check(not visual.striking(), "unequipped state rejects a weapon strike")
	_press(demo, KEY_E)
	var pose := visual.stance
	var summary := {}
	summary["stance"] = _stance(visual, pose, demo, summary)
	summary["strike"] = _strike(visual, pose, demo, label, index == 2)
	summary["block"] = _block(visual, pose, demo, label)
	summary["gait"] = _gait(visual, pose, demo, label)
	summary["locomotion"] = _locomotion(visual, pose, demo, label)
	summary["rest"] = _rest(visual, pose, demo, label)
	report[label] = summary


## Knees softly flexed, weight settled, feet planted, torso expressive but upright.
func _stance(visual: Lusitanian, pose: RefCounted, demo: BaseDemo, summary: Dictionary) -> Dictionary:
	visual.stance.combat_mode = true
	visual.reset_guard()
	visual.set_state(&"guard")
	for step in 100:
		visual.step(STEP)
	var feet_start: Array[Vector3] = [pose.world("LeftFoot").origin, pose.world("RightFoot").origin]
	var knees: Array[float] = []
	var pitch := 0.0
	var lean := 0.0
	for step in 90:
		visual.step(STEP)
		var left := _knee(pose.world("LeftUpLeg").origin, pose.world("LeftLeg").origin, pose.world("LeftFoot").origin)
		var right := _knee(pose.world("RightUpLeg").origin, pose.world("RightLeg").origin, pose.world("RightFoot").origin)
		knees.append(minf(left, right))
		var facing: Vector3 = visual.actor.global_basis.z
		var torso: Vector3 = pose.world("Hips").origin.direction_to(pose.world("Neck").origin)
		pitch = maxf(pitch, rad_to_deg(atan2(torso.dot(facing), torso.y)))
		lean = maxf(lean, absf(rad_to_deg(torso.signed_angle_to(Vector3.UP, facing.cross(Vector3.UP).normalized()))))
	var drift := maxf(feet_start[0].distance_to(pose.world("LeftFoot").origin), feet_start[1].distance_to(pose.world("RightFoot").origin))
	var flex: float = 180.0 - knees.min()
	# M4.2C: ready, not crouched.
	_check(flex > 14.0 and flex < 34.0, "fighting stance flexes the knees without crouching: %.1f deg" % flex)
	_check(drift < 0.012, "fighting stance keeps the feet planted: %.1f mm" % (drift * 1000.0))
	_check(pitch > 1.0 and pitch < 13.0, "torso is expressive but not hunched: %.1f deg" % pitch)
	_check(lean < 6.0, "stance has no permanent side bend: %.1f deg" % lean)
	return {"knee_flex_deg": flex, "foot_drift_mm": drift * 1000.0, "torso_pitch_deg": pitch, "side_bend_deg": lean}


func _strike(visual: Lusitanian, pose: RefCounted, demo: BaseDemo, label: String, spear: bool) -> Dictionary:
	var actor := visual.actor
	actor.rotation.y = 0.0
	visual.stance.combat_mode = true
	visual.reset_guard()
	visual.set_state(&"guard")
	for step in 90:
		visual.step(STEP)
	var reach := _item_transform(actor.skeleton, pose.sword)
	var grip := _hand_transform(actor.skeleton, pose.right[2]).affine_inverse() * reach
	var chest_origin: Vector3 = pose.world("Spine2").origin
	var facing: Vector3 = actor.global_basis.z
	var start_hand: Vector3 = pose.world("RightHand").origin
	var start_tip: Vector3 = _tip(pose, reach)
	var hand_arc: Array[Vector3] = []
	var tip_arc: Array[Vector3] = []
	var twist_peak := 0.0
	var knee_low := INF
	var knee_high := -INF
	var hip_drop := 0.0
	var step_max := 0.0
	var step_start := 0.0
	var step_end := 0.0
	var rigid := 0.0
	var min_ground := INF
	var max_overlap := 0.0
	var phases := {}
	var previous: Quaternion = pose.world("RightHand").basis.get_rotation_quaternion()
	var shield_points := _points(pose.shield)
	var weapon_points := _points(pose.sword)
	var shield_triangles := _triangles(pose.shield)
	var crossings := 0
	visual.request_strike()
	var frames := ceili(visual.strike_time * 60.0) + 30
	for frame in frames:
		visual.step(STEP)
		var progress: float = clampf(visual.stance.strike_progress, 0.0, 1.0)
		var hand: Vector3 = pose.world("RightHand").origin
		var item := _item_transform(actor.skeleton, pose.sword)
		var hand_basis: Basis = pose.world("RightHand").basis
		var step := rad_to_deg(previous.angle_to(hand_basis.get_rotation_quaternion()))
		previous = hand_basis.get_rotation_quaternion()
		step_max = maxf(step_max, step)
		if visual.state == &"attack" and (progress < 0.12 or progress > 0.86):
			step_start = maxf(step_start, step)
		if visual.state in [&"recovery", &"guard"]:
			step_end = maxf(step_end, step)
		var socket_now: Transform3D = _hand_transform(actor.skeleton, pose.right[2]).affine_inverse() * item
		rigid = maxf(rigid, rad_to_deg(socket_now.basis.get_rotation_quaternion().angle_to(grip.basis.get_rotation_quaternion())))
		hand_arc.append(hand)
		tip_arc.append(_tip(pose, item))
		# Trunk twist over the pelvis: the honest measure of torso participation.
		var chest_forward: Vector3 = -(pose.world("Spine2").basis.z)
		var hips_forward: Vector3 = -(pose.world("Hips").basis.z)
		chest_forward.y = 0.0
		hips_forward.y = 0.0
		twist_peak = maxf(twist_peak, rad_to_deg(chest_forward.angle_to(hips_forward)))
		var knee := _knee(pose.world("LeftUpLeg").origin, pose.world("LeftLeg").origin, pose.world("LeftFoot").origin)
		knee_low = minf(knee_low, knee)
		knee_high = maxf(knee_high, knee)
		var feet := minf(pose.world("LeftFoot").origin.y, pose.world("RightFoot").origin.y)
		hip_drop = maxf(hip_drop, pose.world("Hips").origin.y - feet)
		phases[visual.strike_phase_name()] = true
		var inner := item.affine_inverse() * _item_transform(actor.skeleton, pose.shield)
		var a := inner * Vector3(0, pose._shaft_extent.x, 0)
		var b := inner * Vector3(0, pose._shaft_extent.y, 0)
		var ray := shield_triangles.intersect_ray(a, a.direction_to(b))
		if not ray.is_empty() and a.distance_to(ray["position"]) < a.distance_to(b):
			crossings += 1
			var guard_item := _item_transform(actor.skeleton, pose.shield)
			print("CROSS ", label, " frame=", frame, " progress=", snappedf(progress, 0.01),
				" shield=", guard_item.origin, " nose=", guard_item.basis.z, " tip=", tip_arc[-1])
		var legs := _body_capsules(pose)
		for point in weapon_points:
			var world: Vector3 = item * point
			min_ground = minf(min_ground, world.y - demo.terrain.height_at(world.x, world.z))
			var weapon_hit := Audit._overlap(world, legs)
			if weapon_hit > max_overlap:
				max_overlap = weapon_hit
				print("OVERLAP weapon frame=", frame, " progress=", snappedf(progress, 0.01), " mm=", snappedf(weapon_hit * 1000.0, 0.1), " point=", world)
		for point in shield_points:
			var world: Vector3 = _item_transform(actor.skeleton, pose.shield) * point
			min_ground = minf(min_ground, world.y - demo.terrain.height_at(world.x, world.z))
			var shield_hit := Audit._overlap(world, legs)
			if shield_hit > max_overlap:
				max_overlap = shield_hit
				print("OVERLAP shield frame=", frame, " progress=", snappedf(progress, 0.01), " mm=", snappedf(shield_hit * 1000.0, 0.1), " point=", world)
	_check(visual.state == &"guard", "strike returns to guard")
	_check(phases.size() == 4, "strike reports all four presentation phases")
	_check(step_start < 20.0, "no pose snap entering the strike: %.1f deg/frame" % step_start)
	_check(step_end < 20.0, "no pose snap on recovery: %.1f deg/frame" % step_end)
	_check(step_max < 62.0, "hand rotation stays within the authored motion: %.1f deg/frame" % step_max)
	_check(rigid < 0.4, "weapon stays rigid in the hand: %.2f deg drift" % rigid)
	_check(min_ground > 0.01, "weapons clear the ground: %.1f mm" % (min_ground * 1000.0))
	_check(max_overlap < 0.012, "weapons clear the body: %.1f mm" % (max_overlap * 1000.0))
	_check(crossings == 0, "weapon never passes through the caetra")
	var tip_travel := 0.0
	for point: Vector3 in tip_arc:
		tip_travel = maxf(tip_travel, point.distance_to(start_tip))
	var forward := 0.0
	for point: Vector3 in hand_arc:
		forward = maxf(forward, (point - start_hand).dot(facing))
	var yaw_arc := twist_peak
	var knee_arc := knee_high - knee_low
	# The M4.2B strike is approved: these bands are the record of what was shipped.
	if spear:
		_check(yaw_arc > 72.0 and yaw_arc < 82.0, "M4.2B thrust keeps its trunk turn: %.1f deg" % yaw_arc)
		_check(forward > 0.66 and forward < 0.76, "M4.2B thrust keeps its hand drive: %.2f m" % forward)
		_check(tip_travel > 0.82 and tip_travel < 0.94, "M4.2B spear tip travel: %.2f m" % tip_travel)
		_check(knee_arc > 46.0 and knee_arc < 64.0, "M4.2B thrust keeps its leg drive: %.1f deg" % knee_arc)
		_check(hip_drop > 0.68, "thrust stays over the planted feet")
	else:
		_check(yaw_arc > 44.0 and yaw_arc < 52.0, "M4.2B slash keeps its trunk turn: %.1f deg" % yaw_arc)
		_check(knee_arc > 44.0 and knee_arc < 62.0, "M4.2B slash keeps its leg drive: %.1f deg" % knee_arc)
		_check(tip_travel > 1.38 and tip_travel < 1.50, "M4.2B falcata tip travel: %.2f m" % tip_travel)
		_check(forward > 0.60 and forward < 0.70, "M4.2B slash keeps its hand drive: %.2f m" % forward)
	return {"hand_step_max_deg": step_max, "entry_step_deg": step_start, "recovery_step_deg": step_end,
		"grip_drift_deg": rigid, "trunk_yaw_deg": yaw_arc, "knee_arc_deg": knee_arc,
		"hand_forward_m": forward, "tip_travel_m": tip_travel, "ground_mm": min_ground * 1000.0,
		"overlap_mm": max_overlap * 1000.0, "shield_crossings": crossings}


## The block has to read as the body taking the hit, not a shield on a stick.
func _block(visual: Lusitanian, pose: RefCounted, demo: BaseDemo, label: String) -> Dictionary:
	var actor := visual.actor
	visual.reset_guard()
	visual.set_state(&"guard")
	for step in 90:
		visual.step(STEP)
	var facing: Vector3 = actor.global_basis.z
	var chest: Vector3 = pose.world("Spine2").origin
	var guard_shield := _item_transform(actor.skeleton, pose.shield).origin - chest
	var guard_yaw := rad_to_deg((-(pose.world("Spine2").basis.z)).signed_angle_to(facing, Vector3.UP))
	var guard_flex: float = 180.0 - _knee(pose.world("LeftUpLeg").origin, pose.world("LeftLeg").origin, pose.world("LeftFoot").origin)
	var guard_height := guard_shield.y
	var guard_arm: Vector3 = pose.world("LeftArm").origin.direction_to(pose.world("LeftForeArm").origin)
	visual.set_state(&"block")
	var forward := -INF
	var yaw := 0.0
	var shoulder := 0.0
	var height := 0.0
	var flex := 0.0
	var elbow_drop := 0.0
	var min_ground := INF
	var max_overlap := 0.0
	var shield_points := _points(pose.shield)
	for step in 120:
		visual.step(STEP)
		var offset: Vector3 = _item_transform(actor.skeleton, pose.shield).origin - pose.world("Spine2").origin
		forward = maxf(forward, offset.dot(facing))
		height = offset.y
		var chest_yaw := rad_to_deg((-(pose.world("Spine2").basis.z)).signed_angle_to(facing, Vector3.UP))
		yaw = maxf(yaw, absf(wrapf(chest_yaw - guard_yaw, -180.0, 180.0)))
		var arm: Vector3 = pose.world("LeftArm").origin.direction_to(pose.world("LeftForeArm").origin)
		shoulder = maxf(shoulder, rad_to_deg(arm.angle_to(guard_arm)))
		# The elbow has to drop under the rim; a wing-shaped arm reads as a prop.
		var elbow: Vector3 = pose.world("LeftForeArm").origin
		var wrist: Vector3 = pose.world("LeftHand").origin
		elbow_drop = maxf(elbow_drop, rad_to_deg((wrist - elbow).normalized().angle_to(Vector3.DOWN)))
		flex = maxf(flex, 180.0 - _knee(pose.world("LeftUpLeg").origin, pose.world("LeftLeg").origin, pose.world("LeftFoot").origin))
		var legs := _body_capsules(pose)
		for point in shield_points:
			var world: Vector3 = _item_transform(actor.skeleton, pose.shield) * point
			min_ground = minf(min_ground, world.y - demo.terrain.height_at(world.x, world.z))
			max_overlap = maxf(max_overlap, Audit._overlap(world, legs))
	# The braced shield comes up and in rather than reaching out: the travel that
	# matters is the lift, the trunk turn and the knees taking the load.
	_check(forward - guard_shield.dot(facing) > 0.04, "block brings the caetra onto the threat: %.2f m" % (forward - guard_shield.dot(facing)))
	_check(yaw > 12.0, "block turns the trunk behind the shield: %.1f deg" % yaw)
	_check(absf(height - guard_height) > 0.05, "block lifts the caetra off the carry line: %.2f m" % (height - guard_height))
	_check(elbow_drop > 35.0, "block hangs the forearm under the rim: %.1f deg from vertical" % elbow_drop)
	_check(flex > guard_flex + 5.0, "block sinks through the knees: %.1f deg over the guard" % (flex - guard_flex))
	_check(min_ground > 0.01, "blocked caetra clears the ground")
	_check(max_overlap < 0.012, "blocked caetra clears the body")
	return {"shield_forward_m": forward - guard_shield.dot(facing), "trunk_turn_deg": yaw,
		"shield_arm_deg": shoulder, "shield_lift_m": height - guard_height, "forearm_from_vertical_deg": elbow_drop,
		"knee_flex_over_guard_deg": flex - guard_flex, "ground_mm": min_ground * 1000.0,
		"overlap_mm": max_overlap * 1000.0}


## The approved march must not be touched: feet stay exactly where the clip puts
## them, and the clip has to play at its authored tempo.
func _gait(visual: Lusitanian, pose: RefCounted, demo: BaseDemo, label: String) -> Dictionary:
	var drift := 0.0
	var rates := {}
	for row: Array in [["walk", &"walk", false], ["run", &"run", true]]:
		visual.stance.combat_mode = row[2]
		visual.reset_guard()
		visual.set_state(row[1])
		for step in 70:
			visual.step(STEP)
		rates[row[0]] = _playback(visual)
		for step in 40:
			visual.step(STEP)
			var feet: Array[Vector3] = [pose.world("LeftFoot").origin, pose.world("RightFoot").origin]
			pose.restore_animation()
			drift = maxf(drift, feet[0].distance_to(pose.world("LeftFoot").origin))
			drift = maxf(drift, feet[1].distance_to(pose.world("RightFoot").origin))
	_check(drift < 0.0005, "gait keeps the clip footfall: %.3f mm" % (drift * 1000.0))
	_check(absf(rates["walk"] - 1.0) < 0.04, "march plays at the authored tempo: %.2f x" % rates["walk"])
	_check(absf(rates["run"] - 1.0) < 0.04, "run plays at the authored tempo: %.2f x" % rates["run"])
	return {"foot_override_mm": drift * 1000.0, "walk_rate": rates["walk"], "run_rate": rates["run"]}


## Relaxed locomotion is the clip; the defensive version lifts the gear.
func _locomotion(visual: Lusitanian, pose: RefCounted, demo: BaseDemo, label: String) -> Dictionary:
	var summary := {}
	summary["walk"] = _carry(visual, pose, demo, &"walk", false)
	summary["run"] = _carry(visual, pose, demo, &"run", false)
	var guarded := _carry(visual, pose, demo, &"run", true)
	# The swing makes a relaxed run's shield reach further at its peak; what
	# separates the two runs is the height it is held at and how little it drops back.
	var lift: float = guarded["shield_height_m"] - summary["run"]["shield_height_m"]
	var held: float = guarded["shield_back_m"] - summary["run"]["shield_back_m"]
	_check(lift > 0.06, "defensive run lifts the caetra: %.2f m over the relaxed run" % lift)
	_check(held > 0.03, "defensive run keeps the caetra off the hip: %.2f m further forward at its lowest" % held)
	_check(guarded["free_arm_m"] > 0.04, "defensive run holds the gear instead of hanging it: %.2f m" % guarded["free_arm_m"])
	_check(guarded["playback"] < 1.06, "defensive run keeps the authored tempo: %.2f x" % guarded["playback"])
	summary["run_defensive"] = guarded
	return summary


func _carry(visual: Lusitanian, pose: RefCounted, demo: BaseDemo, state: StringName, defensive: bool) -> Dictionary:
	var actor := visual.actor
	var spear := visual.spearman
	visual.stance.combat_mode = defensive
	visual.reset_guard()
	visual.set_state(state)
	for step in 80:
		visual.step(STEP)
	var playback := _playback(visual)
	var grip := _hand_transform(actor.skeleton, pose.right[2]).affine_inverse() * _item_transform(actor.skeleton, pose.sword)
	var facing: Vector3 = actor.global_basis.z
	var side := Vector3.UP.cross(facing).normalized()
	var swing_low := INF
	var swing_high := -INF
	var flex_low := INF
	var flex_high := -INF
	var lateral := 0.0
	var gaze := 0.0
	var reach_high := -INF
	var reach_low := INF
	var rigid := 0.0
	var shield_height := -INF
	var shield_back := INF
	var ground := INF
	for step in 70:
		visual.step(STEP)
		var shoulder: Vector3 = pose.world("RightArm").origin
		var elbow: Vector3 = pose.world("RightForeArm").origin
		var wrist: Vector3 = pose.world("RightHand").origin
		var upper := (elbow - shoulder).normalized()
		var fore := (wrist - elbow).normalized()
		var drop := rad_to_deg(acos(clampf(upper.dot(Vector3.DOWN), -1.0, 1.0)))
		var flex := 180.0 - rad_to_deg(acos(clampf(upper.dot(fore), -1.0, 1.0)))
		swing_low = minf(swing_low, drop)
		swing_high = maxf(swing_high, drop)
		flex_low = minf(flex_low, flex)
		flex_high = maxf(flex_high, flex)
		lateral = maxf(lateral, absf((wrist - pose.world("Spine2").origin).dot(side)))
		# Fore/aft travel of the wrist: the honest measure of an arm swing.
		reach_high = maxf(reach_high, (wrist - shoulder).dot(facing))
		reach_low = minf(reach_low, (wrist - shoulder).dot(facing))
		var look: Vector3 = (pose.world("Head").basis * pose._head_forward).normalized()
		gaze = maxf(gaze, absf(rad_to_deg(atan2(look.dot(side), look.dot(facing)))))
		var item := _item_transform(actor.skeleton, pose.sword)
		var socket := _hand_transform(actor.skeleton, pose.right[2]).affine_inverse() * item
		rigid = maxf(rigid, rad_to_deg(socket.basis.get_rotation_quaternion().angle_to(grip.basis.get_rotation_quaternion())))
		var shield: Vector3 = _item_transform(actor.skeleton, pose.shield).origin - pose.world("Spine2").origin
		shield_height = maxf(shield_height, shield.y)
		shield_back = minf(shield_back, shield.dot(facing))
		for point in _points(pose.sword):
			var world: Vector3 = item * point
			ground = minf(ground, world.y - demo.terrain.height_at(world.x, world.z))
	# The clip's own hand placement, for comparison with what the layer produced. Per
	# arm: the swing arm belongs to the clip (checked below), while M4.2E solves the
	# carried shield arm on purpose, so that one is reported and measured by test_m42e.
	var live: Array[Vector3] = [pose.world("LeftHand").origin, pose.world("RightHand").origin]
	var clips := _clip_hands(pose, actor)
	var free_arm := live[1].distance_to(clips[1])
	var carry_arm := live[0].distance_to(clips[0])
	var names := "defensive " if defensive else ""
	_check(playback > 0.94 and playback < 1.06, "%s%s plays at the authored tempo: %.2f x" % [names, state, playback])
	_check(rigid < 0.4, "%s%s keeps the weapon rigid: %.2f deg" % [names, state, rigid])
	_check(ground > 0.01, "%s%s keeps the weapon off the ground: %.1f mm" % [names, state, ground * 1000.0])
	if not defensive:
		_check(reach_high - reach_low > (0.05 if spear else 0.15), "%s swings the arm with the stride: %.2f m" % [state, reach_high - reach_low])
		_check(flex_low > 45.0 and flex_high < 178.0, "%s keeps the elbow inside a natural range: %.0f-%.0f deg" % [state, flex_low, flex_high])
		_check(lateral < (0.46 if spear else 0.42), "%s keeps the hands near the body: %.2f m" % [state, lateral])
		_check(gaze < 16.0, "%s looks along the direction of travel: %.0f deg" % [state, gaze])
		if not spear:
			# The swordsman's arm is the clip's; the carried spear is held steady on purpose.
			_check(free_arm < 0.03, "%s leaves the sword arm to the clip: %.0f mm" % [state, free_arm * 1000.0])
	return {"playback": playback, "shoulder_swing_deg": swing_high - swing_low, "hand_travel_m": reach_high - reach_low,
		"elbow_flex_min_deg": flex_low, "elbow_flex_max_deg": flex_high, "hand_lateral_m": lateral,
		"gaze_yaw_deg": gaze, "grip_drift_deg": rigid, "free_arm_m": free_arm, "carry_arm_m": carry_arm,
		"shield_height_m": shield_height, "shield_back_m": shield_back, "ground_mm": ground * 1000.0}


## A person standing, not a rig pose. Checked without equipment so the clip shows.
func _rest(visual: Lusitanian, pose: RefCounted, demo: BaseDemo, label: String) -> Dictionary:
	var actor := visual.actor
	visual.stance.combat_mode = false
	visual.reset_guard()
	demo._equipment_visible = false
	for slot: String in demo.soldier.mounted:
		demo.soldier.show_slot(slot, false)
	for step in 150:
		visual.step(STEP)
	var playback := _playback(visual)
	var feet: Array[Vector3] = [pose.world("LeftFoot").origin, pose.world("RightFoot").origin]
	var flex_low := INF
	var pitch := 0.0
	var sway := 0.0
	for step in 150:
		visual.step(STEP)
		var left := _knee(pose.world("LeftUpLeg").origin, pose.world("LeftLeg").origin, pose.world("LeftFoot").origin)
		var right := _knee(pose.world("RightUpLeg").origin, pose.world("RightLeg").origin, pose.world("RightFoot").origin)
		flex_low = minf(flex_low, 180.0 - minf(left, right))
		var facing: Vector3 = actor.global_basis.z
		var torso: Vector3 = pose.world("Hips").origin.direction_to(pose.world("Neck").origin)
		pitch = maxf(pitch, absf(rad_to_deg(atan2(torso.dot(facing), torso.y))))
		sway = maxf(sway, absf(rad_to_deg(torso.signed_angle_to(Vector3.UP, facing.cross(Vector3.UP).normalized()))))
	var drift := maxf(feet[0].distance_to(pose.world("LeftFoot").origin), feet[1].distance_to(pose.world("RightFoot").origin))
	var live: Array[Vector3] = [pose.world("LeftHand").origin, pose.world("RightHand").origin]
	var clips := _clip_hands(pose, actor)
	var free_arm := live[1].distance_to(clips[1])
	var carry_arm := live[0].distance_to(clips[0])
	# What the Idle clip already gives; the layer may only add a soft knee.
	var clip_flex := 180.0 - minf(
		_knee(pose.world("LeftUpLeg").origin, pose.world("LeftLeg").origin, pose.world("LeftFoot").origin),
		_knee(pose.world("RightUpLeg").origin, pose.world("RightLeg").origin, pose.world("RightFoot").origin))
	var lateral := 0.0
	for index in 2:
		lateral = maxf(lateral, absf((live[index] - pose.world("Spine2").origin).dot(Vector3.UP.cross(actor.global_basis.z))))
	demo._equipment_visible = true
	for slot: String in demo.soldier.mounted:
		demo.soldier.show_slot(slot, true)
	_check(absf(playback - 1.0) < 0.04, "rest plays at the authored tempo: %.2f x" % playback)
	_check(flex_low - clip_flex > 1.0 and flex_low - clip_flex < 9.0, "rest only relaxes the knees: %.1f deg over the clip's %.1f" % [flex_low - clip_flex, clip_flex])
	_check(flex_low < 28.0, "rest stands rather than crouches: %.1f deg" % flex_low)
	_check(drift < 0.004, "rest keeps the feet planted: %.1f mm" % (drift * 1000.0))
	_check(pitch < 5.0, "rest keeps a natural standing pitch: %.1f deg" % pitch)
	_check(sway < 3.0, "rest has no permanent side bend: %.1f deg" % sway)
	# At rest the sword arm still hangs from the clip; the carried caetra's arm is
	# solved, and test_m42e.gd owns that arm's numbers.
	_check(free_arm < 0.03, "rest leaves the sword arm to the clip: %.1f mm" % (free_arm * 1000.0))
	_check(lateral < 0.44, "rest keeps the arms close to the body: %.2f m" % lateral)
	return {"playback": playback, "knee_flex_deg": flex_low, "clip_knee_flex_deg": clip_flex,
		"foot_drift_mm": drift * 1000.0, "torso_pitch_deg": pitch, "side_bend_deg": sway,
		"free_arm_m": free_arm, "carry_arm_m": carry_arm, "hand_lateral_m": lateral}


func _clip_hands(pose: RefCounted, actor: Node3D) -> Array[Vector3]:
	pose.restore_animation()
	actor.skeleton.force_update_all_bone_transforms()
	var hands: Array[Vector3] = [pose.world("LeftHand").origin, pose.world("RightHand").origin]
	return hands


func _playback(visual: Lusitanian) -> float:
	var player: AnimationPlayer = visual.actor.player
	var length := player.current_animation_length
	var start := player.current_animation_position
	for step in 30:
		visual.step(STEP)
	var travelled := player.current_animation_position - start
	if travelled < 0.0:
		travelled += length
	return travelled / (30.0 * STEP)


func _hands(actor: Node3D, expected: float) -> bool:
	for mesh: MeshInstance3D in actor.body.find_children("*", "MeshInstance3D", true, false):
		var left_index := mesh.find_blend_shape_by_name(&"Grip_Left")
		var right_index := mesh.find_blend_shape_by_name(&"Grip_Right")
		if left_index >= 0 and right_index >= 0:
			return is_equal_approx(mesh.get_blend_shape_value(left_index), expected) and is_equal_approx(mesh.get_blend_shape_value(right_index), expected)
	return false


func _body_capsules(pose: RefCounted) -> Array:
	return [[pose.world("Hips").origin, pose.world("Spine2").origin, 0.12],
		[pose.world("Spine2").origin, pose.world("Neck").origin, 0.12],
		[pose.world("LeftUpLeg").origin, pose.world("LeftLeg").origin, 0.075],
		[pose.world("RightUpLeg").origin, pose.world("RightLeg").origin, 0.075],
		[pose.world("LeftLeg").origin, pose.world("LeftFoot").origin, 0.055],
		[pose.world("RightLeg").origin, pose.world("RightFoot").origin, 0.055]]


func _points(pivot: Node3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	for mesh: MeshInstance3D in pivot.find_children("*", "MeshInstance3D", true, false):
		var local := pivot.global_transform.affine_inverse() * mesh.global_transform
		var faces := mesh.mesh.get_faces()
		for vertex in range(0, faces.size(), maxi(1, faces.size() / 160)):
			points.append(local * faces[vertex])
	return points


func _triangles(pivot: Node3D) -> TriangleMesh:
	var faces := PackedVector3Array()
	for mesh: MeshInstance3D in pivot.find_children("*", "MeshInstance3D", true, false):
		var local := pivot.global_transform.affine_inverse() * mesh.global_transform
		for point in mesh.mesh.get_faces():
			faces.append(local * point)
	var triangle_mesh := TriangleMesh.new()
	triangle_mesh.create_from_faces(faces)
	return triangle_mesh


func _item_transform(rig: Skeleton3D, pivot: Node3D) -> Transform3D:
	var socket := pivot.get_parent() as BoneAttachment3D
	return rig.global_transform * rig.get_bone_global_pose(socket.bone_idx) * pivot.transform


func _hand_transform(rig: Skeleton3D, bone: int) -> Transform3D:
	return rig.global_transform * rig.get_bone_global_pose(bone)


func _tip(pose: RefCounted, item: Transform3D) -> Vector3:
	return item * Vector3(0.0, pose._shaft_extent.y, 0.0)


func _knee(a: Vector3, b: Vector3, c: Vector3) -> float:
	return rad_to_deg(a.direction_to(b).angle_to(c.direction_to(b)))
