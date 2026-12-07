extends SceneTree
## Roman Light V1 regression: the demo as the player gets it, at 60 fps.
##   godot --headless --path . -s res://character_integration/test_roman_light.gd --fixed-fps 60 -- [--report=out.json]
## Units and cooked states, grip morphs, equipment, ground speeds, planted-foot slip while driven,
## shield held upright, javelin release and flight, the switch to the gladius, death hold and drop.

const Demo := preload("res://character_integration/roman_light_demo.tscn")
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
