extends SceneTree
## Roman Light V1 regression: the demo as the player gets it, at 60 fps.
##   godot --headless --path . -s res://character_integration/test_roman_light.gd --fixed-fps 60 -- [--report=out.json]
## Units and cooked states, grip morphs, equipment, ground speeds, planted-foot slip while driven,
## shield held upright, javelin release and flight, the switch to the gladius, death hold and drop.
## V1.1: the parma at the flank (relaxed) or facing the enemy (defensive) without cutting the legs, body or javelin
## over whole cycles, the parma arm still swinging, and a grounded throw that lets go along the flight line.

const Demo := preload("res://character_integration/roman_light_demo.tscn")
const DemoScript := preload("res://character_integration/roman_light_demo.gd")
const STEP := 1.0 / 60.0
const STATES := ["idle", "walk", "run", "sprint", "guard", "defrun", "throw", "block", "attack", "hit", "death"]
## Ground speed windows, m/s (Roman Light should be quicker than Roman Heavy in every gait).
const SPEEDS := {"walk": [1.2, 1.8], "run": [3.4, 4.4], "sprint": [4.6, 5.8], "defrun": [2.8, 4.0]}
## A foot flat on the floor (heel or ball within 1 cm of rest) that drifts faster than this reads as skating.
const SLIP_MAX := 0.25
## Shield face no steeper than this from vertical while carried (the flat "tray" was ~80-90 deg).
const SHIELD_TILT_MAX := 40.0
## Spare javelin shafts at least this far from the helmet centre (head bone + 10 cm): the helmet is ~13 cm round.
const SPARE_HELMET_MIN := 0.15
## Body as capsules round the bone lines (m): thigh, shin, torso (hips to neck), head (helmet centre), javelin shaft,
## parma forearm. A clearance is the gap left between the capsule and the board's surface (or between capsules);
## the radii are generous, so down to -1.5 cm is still a graze of cloth, not a limb through the board.
const RADIUS := {"thigh": 0.075, "shin": 0.055, "torso": 0.13, "head": 0.13, "shaft": 0.012, "arm": 0.045}
const CLEAR_MIN := -0.015

var demo
var failed := false
var report := {}
var _posed := {}  # contact points as rendered: read in skeleton_updated, after the foot IK has run


func _initialize() -> void:
	_run.call_deferred()


func _check(name: String, ok: bool, value: Variant = null) -> void:
	report[name] = {"ok": ok, "value": value}
	print("%s %s %s" % ["PASS" if ok else "FAIL", name, "" if value == null else str(value)])
	failed = failed or not ok


func _frames(count: int, keys := {}) -> void:
	for i in count:
		if not keys.is_empty():
			demo.drive(demo.units[demo.driven], STEP, keys)
		await process_frame


func _run() -> void:
	demo = Demo.instantiate()
	demo.capturing = true
	root.add_child(demo)
	await process_frame
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--parma="):  # another PARMA style than the default
			demo.restyle(argument.trim_prefix("--parma="))
			await process_frame
	_check("units", demo.units.size() == 2, demo.units.map(func(u): return u.id))
	var light = demo.units[0]
	var heavy = demo.units[1]
	for unit in demo.units:
		var missing := STATES.filter(func(s): return not unit.cooked.has(s))
		_check(unit.id + ".states", missing.is_empty(), missing)
	var morphs := 0
	for mesh: MeshInstance3D in light.meshes:
		for name_ in ["Grip_Left", "Grip_Right"]:
			morphs += int(mesh.find_blend_shape_by_name(name_) >= 0)
	_check("light.grip_morphs", morphs >= 2, morphs)
	for slot in ["shield", "javelin", "sword"]:
		_check("light.equipment." + slot, light.items.get(slot) != null)
	_check("light.spare_javelins", light.items["spares"].size() == 2, light.items["spares"].size())

	for gait: String in SPEEDS:
		var v: float = light.ground_speed(gait)
		var window: Array = SPEEDS[gait]
		_check("light.speed." + gait, v >= window[0] and v <= window[1], snappedf(v, 0.01))
		_check("light_faster." + gait, v > heavy.ground_speed(gait), [snappedf(v, 0.01), snappedf(heavy.ground_speed(gait), 0.01)])
	_check("light.gait_order", light.ground_speed("walk") < light.ground_speed("run") and light.ground_speed("run") < light.ground_speed("sprint"))

	# Driven across the floor, foot IK on: planted-foot slip and the shield carry per gait.
	light.skeleton.skeleton_updated.connect(func() -> void:
		for side in ["Left", "Right"]:
			_posed[side + "heel"] = _bone(light, side + "Foot") * _heel(light, side)
			_posed[side + "ball"] = _bone(light, side + "ToeBase").origin)
	demo.free_mode = true
	demo.driven = 0
	demo.reset_units()
	for gait in ["walk", "run", "sprint"]:
		var keys := {"move": Vector2(0, -1), "run": gait != "walk", "sprint": gait == "sprint", "dir": Vector3(0, 0, 1)}
		await _frames(90, keys)  # reach speed and settle
		var slips: Array[float] = []
		var locked := 0  # frames a foot is held by the IK
		var along := 0.0  # signed slip along the travel: + the planted foot is dragged forward (moving too fast)
		var tilt := 0.0
		var last := {}
		for i in 120:
			await _frames(1, keys)
			for side in ["Left", "Right"]:
				# contact point: the heel (on the floor under the ankle) or the ball, whichever is lower
				var heel: Vector3 = _posed[side + "heel"]
				var ball: Vector3 = _posed[side + "ball"]
				var point := heel if heel.y < ball.y - 0.0206 else ball
				var which := "heel" if point == heel else "ball"
				var planted := (heel.y if which == "heel" else ball.y - 0.0206) < 0.01
				if planted and last.has(side) and last[side][0] == which:
					var step: Vector3 = point - last[side][1]
					slips.append(Vector2(step.x, step.z).length() / STEP)
					along += step.z / STEP
				if planted:
					last[side] = [which, point]
				else:
					last.erase(side)
			for leg: Dictionary in light.feet.legs:
				locked += int(leg["weight"] > 0.5)
			tilt = maxf(tilt, _shield_tilt(light))
		slips.sort()
		var median := slips[slips.size() / 2] if not slips.is_empty() else INF
		_check("light.slip." + gait, median < SLIP_MAX,
			{"median": snappedf(median, 0.001), "along": snappedf(along / maxf(slips.size(), 1), 0.001), "samples": slips.size(), "ik_frames": locked})
		_check("light.shield_upright." + gait, tilt < SHIELD_TILT_MAX, snappedf(tilt, 0.1))
	await _frames(60, {"move": Vector2.ZERO, "run": false, "sprint": false})
	_check("light.idle_shield_upright", _shield_tilt(light) < SHIELD_TILT_MAX, snappedf(_shield_tilt(light), 0.1))

	# The parma stays upright through the actions too (the borrowed clips swing the left arm freely).
	for action in ["throw", "attack", "hit", "block"]:
		demo.reset_units()
		await _frames(20)
		light.play(action)
		var worst := 0.0
		for f in 120:
			await process_frame
			if light.state != action:
				break
			worst = maxf(worst, _shield_tilt(light))
		_check("light.shield_upright." + action, worst < SHIELD_TILT_MAX + 10.0, snappedf(worst, 0.1))
	# The throw never leaves the ground (V1 lifted both feet ~0.5 m after the release): some foot stays within
	# 8 cm of its rest height on every frame, and the throwing hand travels toward the unit's front at the release.
	demo.reset_units()
	light.play("guard")
	await _frames(30)
	light.play("throw")
	var airborne := 0.0
	var rest_y: float = light.skeleton.get_bone_global_rest(light.skeleton.find_bone("mixamorig_LeftFoot")).origin.y
	var hand_at := Vector3.ZERO
	var aim := INF
	for f in 120:
		await process_frame
		if light.state != "throw":
			break
		var low: float = minf(_bone(light, "LeftFoot").origin.y, _bone(light, "RightFoot").origin.y) - light.global_position.y - rest_y
		airborne = maxf(airborne, low)
		var hand: Vector3 = _bone(light, "RightHand").origin
		if light.released and aim == INF and hand_at != Vector3.ZERO:
			var v := (hand - hand_at) * Vector3(1, 0, 1)
			aim = rad_to_deg(v.angle_to(light.global_basis.z)) if v.length() > 0.001 else 180.0
		hand_at = hand
	_check("light.throw_grounded", airborne < 0.08, snappedf(airborne, 0.001))
	_check("light.throw_aims_forward", aim < 35.0, snappedf(aim, 0.1))

	# V1.1 throw: the rear foot trails low after the release (V1.1 preview kicked it 0.5 m up), and the held shaft
	# already points near the flight line when it leaves the hand (the pitch's grip held it ~100 deg off).
	demo.reset_units()
	light.play("guard")
	await _frames(30)
	light.play("throw")
	var rear := 0.0
	var off_line := INF
	var shaft_was := Vector3.ZERO
	var throw_clear := {}
	for f in 120:
		shaft_was = ((light.items["javelin"] as Node3D).get_child(0) as Node3D).global_basis.y.normalized()
		await process_frame
		if light.state != "throw":
			break
		rear = maxf(rear, _bone(light, "RightFoot").origin.y - light.global_position.y - rest_y)
		var clear := _clearances(light)
		for k in clear:
			throw_clear[k] = minf(throw_clear.get(k, INF), clear[k])
		if light.released and off_line == INF:
			var flight: Vector3 = light.global_basis.z.normalized() * float(DemoScript.UNITS["light"]["throw_speed"]) + Vector3.UP * 5.5
			off_line = rad_to_deg(shaft_was.angle_to(flight))
	_check("light.throw_rear_foot_low", rear < 0.3, snappedf(rear, 0.001))
	_check("light.throw_shaft_on_flight", off_line < 50.0, snappedf(off_line, 0.1))
	for k in throw_clear:  # the head ducks after the release: the parma is drawn down and in
		_check("light.parma_clear.throw." + k, throw_clear[k] > CLEAR_MIN, snappedf(throw_clear[k], 0.001))

	# V1.1 block from guard: the arm goes from the guard's board to the V1 block's without laying the parma flat
	# (a plain crossfade between the two arm poses swung it to ~70 deg on the way).
	demo.reset_units()
	light.play("guard")
	await _frames(30)
	light.play("block")
	var entry := 0.0
	for f in 40:
		await process_frame
		entry = maxf(entry, _shield_tilt(light))
	_check("light.block_entry_upright", entry < 35.0, snappedf(entry, 0.1))

	# V1.1 parma over whole cycles: clear of legs, body and the held javelin; at the flank facing out while relaxed,
	# facing the front in guard (V1 turned it ~95 deg to the right); the arm keeps a swing while walking.
	for state in ["idle", "walk", "run", "sprint", "guard", "defrun"]:
		demo.reset_units()
		light.play(state, 0.0)
		await _frames(10)
		var cycle := int(light.player.current_animation_length / light.player.get_playing_speed() / STEP) + 1
		var worst := {}
		var yaw := 0.0
		var elbow := Vector2(INF, -INF)
		for f in cycle:
			await process_frame
			var clear := _clearances(light)
			for k in clear:
				worst[k] = minf(worst.get(k, INF), clear[k])
			var n: Vector3 = light.global_basis.inverse() * (light.items["shield"] as Node3D).global_basis.z.normalized()
			yaw += rad_to_deg(atan2(n.x, n.z)) / cycle
			var e := rad_to_deg((_bone(light, "LeftArm").origin - _bone(light, "LeftForeArm").origin).angle_to(
				_bone(light, "LeftHand").origin - _bone(light, "LeftForeArm").origin))
			elbow = Vector2(minf(elbow.x, e), maxf(elbow.y, e))
		for k in worst:
			_check("light.parma_clear.%s.%s" % [state, k], worst[k] > CLEAR_MIN, snappedf(worst[k], 0.001))
		if state in ["guard", "defrun"]:
			_check("light.parma_faces_front." + state, absf(yaw) < 25.0, snappedf(yaw, 0.1))
		else:
			_check("light.parma_at_flank." + state, yaw > 35.0, snappedf(yaw, 0.1))
		if state == "walk":
			_check("light.parma_arm_swings.walk", elbow.y - elbow.x > 15.0, [snappedf(elbow.x, 0.1), snappedf(elbow.y, 0.1)])
	demo.reset_units()
	await _frames(20)

	# Gladius drawn: the blade never rests inside the parma board (one frame at the peak of a swing is allowed),
	# and the spare javelins behind the parma stay clear of the helmet.
	for action in ["idle", "walk", "run", "sprint", "defrun", "guard", "attack", "block", "hit"]:
		demo.reset_units()
		light.weapon = "sword"
		light.play("guard")
		await _frames(40)
		light.play(action)
		var run_ := 0
		var longest := 0
		var nearest := INF
		for f in 150:
			await process_frame
			if action in ["attack", "block", "hit"] and light.state != action:
				break
			run_ = run_ + 1 if _sword_in_shield(light) else 0
			longest = maxi(longest, run_)
			nearest = minf(nearest, _spares_to_helmet(light))
		_check("light.sword_clear_of_parma." + action, longest <= 1, longest)
		_check("light.spares_clear_of_helmet." + action, nearest > SPARE_HELMET_MIN, snappedf(nearest, 0.001))
	demo.reset_units()
	await _frames(20)

	# Three javelins, then the gladius.
	var flying := 0
	for i in 3:
		light.play("throw")
		var released := false
		for f in 150:
			await process_frame
			released = released or light.released
		_check("light.throw%d.released" % (i + 1), released)
	flying = demo.get_children().filter(func(n): return n.has_method("align")).size()
	_check("light.javelins_spent", light.javelins == 0, light.javelins)
	_check("light.thrown_in_world", flying >= 3, flying)
	_check("light.switches_to_gladius", light.weapon == "sword", light.weapon)
	_check("light.sword_visible", (light.items["sword"] as Node3D).visible)
	light.play("throw")
	_check("light.no_throw_when_empty", light.state != "throw", light.state)

	# Death: held at the end, equipment lying flat on the floor.
	light.play("death")
	await _frames(240)
	_check("light.death_holds", light.state == "death", light.state)
	var shield: Node3D = light.items["shield"]
	var normal := shield.global_basis.z.normalized()
	_check("light.shield_dropped_flat", normal.y > 0.95 and shield.global_position.y < 0.2,
		[snappedf(normal.y, 0.01), snappedf(shield.global_position.y, 0.01)])
	_check("light.death_blocks_actions", not light.can("attack"))
	demo.reset_units()
	await _frames(2)
	_check("light.reset_picks_up", not shield.top_level and light.javelins == 3, light.javelins)

	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--report="):
			var file := FileAccess.open(argument.trim_prefix("--report="), FileAccess.WRITE)
			if file == null:
				quit(1)
				return
			file.store_string(JSON.stringify(report, "\t") + "\n")
	print("RESULT ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)


func _bone(unit, name_: String) -> Transform3D:
	var skeleton: Skeleton3D = unit.skeleton
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("mixamorig_" + name_))


## The heel in the foot bone's space: on the floor right under the ankle at rest.
func _heel(unit, side: String) -> Vector3:
	var skeleton: Skeleton3D = unit.skeleton
	var rest := skeleton.get_bone_global_rest(skeleton.find_bone("mixamorig_%sFoot" % side))
	return rest.affine_inverse() * Vector3(rest.origin.x, 0.0, rest.origin.z)


## Angle of the shield face from vertical: 0 upright, 90 lying flat.
func _shield_tilt(unit) -> float:
	var normal: Vector3 = (unit.items["shield"] as Node3D).global_basis.z.normalized()
	return rad_to_deg(asin(clampf(absf(normal.y), 0.0, 1.0)))


## Is the gladius blade (manifest tip +Y, 5-60 cm from the grip) inside the parma board? The board is dished:
## its mid-surface is z = -0.0433 + 0.045 (1 - (r/0.45)^2) from the grip bar, 14 mm thick (build_velite_equipment.py).
func _sword_in_shield(unit) -> bool:
	var sword: Node3D = unit.items["sword"]
	if not sword.visible:
		return false
	var local := (unit.items["shield"] as Node3D).global_transform.affine_inverse() * sword.global_transform
	var last := 0.0
	for i in 61:
		var p := local * Vector3(0, 0.05 + 0.55 * i / 60.0, 0)
		var r := Vector2(p.x, p.y).length()
		if r > 0.45:
			last = 0.0
			continue
		var side := p.z + 0.0433 - 0.045 * (1.0 - pow(r / 0.45, 2))
		if absf(side) < 0.007 or (last != 0.0 and signf(side) != signf(last)):
			return true
		last = side
	return false


## Gap between the parma board's surface (dished mid-surface z = -0.0433 + 0.045 (1 - (r/0.45)^2), 14 mm thick)
## and a point, outside the rim measured to the rim's edge.
func _to_board(unit, p: Vector3) -> float:
	var local: Vector3 = (unit.items["shield"] as Node3D).global_transform.affine_inverse() * p
	var r := Vector2(local.x, local.y).length()
	if r <= 0.45:
		return absf(local.z + 0.0433 - 0.045 * (1.0 - pow(r / 0.45, 2))) - 0.007
	return Vector2(r - 0.45, local.z + 0.0433).length() - 0.007


func _line(a: Vector3, b: Vector3, steps := 8) -> Array:
	var out := []
	for i in steps + 1:
		out.append(a.lerp(b, float(i) / steps))
	return out


## Clearances (see RADIUS) of the parma to the left leg, the right thigh, torso and head, and of the held
## javelin's shaft to the parma and to the body and parma arm.
func _clearances(unit) -> Dictionary:
	var head := _bone(unit, "Head")
	var body := {
		"left_thigh": [_line(_bone(unit, "LeftUpLeg").origin, _bone(unit, "LeftLeg").origin), RADIUS["thigh"]],
		"left_shin": [_line(_bone(unit, "LeftLeg").origin, _bone(unit, "LeftFoot").origin), RADIUS["shin"]],
		"right_thigh": [_line(_bone(unit, "RightUpLeg").origin, _bone(unit, "RightLeg").origin), RADIUS["thigh"]],
		"torso": [_line(_bone(unit, "Hips").origin, _bone(unit, "Neck").origin), RADIUS["torso"]],
		"head": [[head.origin + head.basis.y.normalized() * 0.1], RADIUS["head"]],
	}
	var out := {}
	for part in body:
		out[part] = INF
		for p: Vector3 in body[part][0]:
			out[part] = minf(out[part], _to_board(unit, p) - float(body[part][1]))
	var javelin: Node3D = unit.items["javelin"]
	if javelin.is_visible_in_tree():
		var item := javelin.get_child(0) as Node3D
		body["arm"] = [_line(_bone(unit, "LeftArm").origin, _bone(unit, "LeftHand").origin), RADIUS["arm"]]
		out["javelin_board"] = INF
		out["javelin_body"] = INF
		for i in 25:
			var p := item.global_transform * Vector3(0, -0.42 + 1.19 * i / 24.0, 0)
			out["javelin_board"] = minf(out["javelin_board"], _to_board(unit, p) - RADIUS["shaft"])
			for part in ["torso", "head", "left_thigh", "right_thigh", "arm"]:
				for q: Vector3 in body[part][0]:
					out["javelin_body"] = minf(out["javelin_body"], p.distance_to(q) - float(body[part][1]) - RADIUS["shaft"])
	return out


## Nearest point of the visible spare shafts to the helmet centre (head bone + 10 cm up).
func _spares_to_helmet(unit) -> float:
	var head := _bone(unit, "Head")
	var centre := head.origin + head.basis.y.normalized() * 0.1
	var best := INF
	for spare: Node3D in unit.items["spares"]:
		if spare.is_visible_in_tree():
			for i in 21:
				best = minf(best, (spare.global_transform * Vector3(0, -0.42 + 1.19 * i / 20.0, 0)).distance_to(centre))
	return best
