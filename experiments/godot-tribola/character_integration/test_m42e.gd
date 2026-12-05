extends SceneTree
## M4.2E: the caetra on the move.
##
## M4.2C handed the shield arm back to the authored clip in relaxed locomotion and let
## the wrist correct at most 26 deg. The playtest scored the carried shield 2/10, and
## the probe (probe_carry_m42e.gd) says why: over a whole cycle the outer face ran
## 117 deg (march) and 152 deg (run) off outboard -- turned INTO the body -- the rim
## swung 59 cm fore-aft and 26-36 deg/frame, and it passed 70 mm through the left
## thigh. These checks measure complete cycles, at the clip's own tempo, for both
## profiles in the march, the relaxed run and the defensive run.
##
## Tolerances are grounded in the model, not in what the layer happens to deliver:
##   * the caetra is 0.470 m across and 0.105 m thick, so its centre has to hang
##     0.205-0.300 m outboard of the left hip joint for the plate and the fist to clear
##     a 0.082 m thigh; the grip sits 0.079 m behind the centre;
##   * "predominantly outward" is a face inside 45 deg of the body's outward axis: at
##     45 the disc is halfway to edge-on and reads as a plate, and no frame may put the
##     face more than 90 deg off outward, i.e. turned inboard;
##   * a shield of that weight clears 0.14 m of fore-aft travel per step, not the
##     0.59 m an empty arm swings;
##   * a 47 cm disc on a moving arm may not turn more than 8 deg in one 60 Hz frame,
##     which is 480 deg/s; the delivered carry turns 5.0.

const Demo := preload("res://character_integration/character_demo_m42.tscn")
const BaseDemo := preload("res://character_integration/demo.gd")
const Audit := preload("res://character_integration/pose_audit.gd")
const Build := preload("res://character_integration/build_info.gd")
const STEP := 1.0 / 60.0
## Pivot +Z is the outer face of the mesh (umbo side).
const FACE := Vector3.BACK
const LABELS := ["sword", "spear"]
const GAITS := [
	["idle-relaxed", &"guard", false],
	["walk-relaxed", &"walk", false],
	["run-relaxed", &"run", false],
	["walk-combat", &"walk", true],
	["run-defensive", &"run", true],
]
const CARRY_OUT_MEAN := 45.0
const CARRY_OUT_LIMIT := 50.0
const SWING_MAX := 0.14
const LIFT_MAX := 0.11
const HIP_GAP := Vector2(0.14, 0.42)
const CHEST_GAP := Vector2(0.22, 0.42)
const STEP_MAX := 8.0
const TRANSITION_MAX := 12.0
## A weapon forearm rolling faster than this in one 60 Hz frame is the elbow spinning.
const ROLL_STEP_MAX := 12.0
## The shield forearm is slewed at 6 rad/s, so a flip shows as a sweep instead: +110 to
## -110 deg is 220 deg, more than one stride turns it.
const SHIELD_ROLL_SPAN := 180.0

var demo: Node
var failed := false
var report := {}
var reference_mode := "--reference" in OS.get_cmdline_user_args()
var _points := PackedVector3Array()
var _rim: TriangleMesh


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	if reference_mode:
		return
	if not condition:
		failed = true
		printerr("FAIL | ", label)


func _run() -> void:
	# A build has to name itself: the M4.2D delivery played "M4.2C" in the HUD because
	# the milestone was a hardcoded string, and that is what this catches.
	_check(Build.MILESTONE == "M4.2E-FINAL", "the build identifies its milestone: " + Build.label())
	_check(not Build.label().contains("M4.2C"), "the HUD no longer claims an older milestone")
	demo = Demo.instantiate()
	root.add_child(demo)
	demo.set_physics_process(false)
	for index in 5:
		await process_frame
	for index in [1, 2]:
		demo.select_character(index)
		await process_frame
		if demo.visual == null or demo.visual.stance == null:
			printerr("no Lusitanian session for selection ", index)
			failed = true
			continue
		var visual = demo.visual
		var pose = visual.stance
		_points = _sample(pose.shield)
		_rim = _triangles(pose.shield)
		report[LABELS[index - 1]] = _profile(visual, pose, index == 2)
	demo.free()
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--report="):
			var file := FileAccess.open(argument.trim_prefix("--report="), FileAccess.WRITE)
			if file != null:
				file.store_string(JSON.stringify(report, "\t") + "\n")
	if reference_mode and not failed:
		print("M4.2E reference motion measured")
	else:
		print("M4.2E carried caetra | ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)


func _profile(visual, pose, spear: bool) -> Dictionary:
	var label: String = LABELS[1] if spear else LABELS[0]
	var result := {}
	for row: Array in GAITS:
		result[row[0]] = _gait(visual, pose, label, row[1], row[2])
	result["block"] = _block(visual, pose, label)
	result["transitions"] = _transitions(visual, pose, label)
	_distinct(label, result)
	return result


func _gait(visual, pose, label: String, state: StringName, defensive: bool) -> Dictionary:
	var tag := label + (" combat " if defensive else " relaxed ") + String(state)
	visual.actor.position = demo._origin
	visual.actor.rotation.y = 0.0
	visual.stance.combat_mode = defensive
	if visual.has_method("reset_guard"):
		visual.reset_guard()
	visual.set_state(state)
	for step in 90:
		_step_on_road(visual, state)
	var player: AnimationPlayer = visual.actor.player
	var span := maxi(20, int(round(player.current_animation_length / STEP)))
	var keys := {"step_deg": [], "roll_step": [], "shield_roll": []}
	var authored_fore_aft: Array[float] = []
	var delivered_fore_aft: Array[float] = []
	var previous := Basis.IDENTITY
	var roll: Vector2 = pose._roll
	for frame in span:
		_step_on_road(visual, state)
		var data := _read(visual, pose)
		for key: String in data:
			if key == "basis":
				continue
			if not keys.has(key):
				keys[key] = []
			(keys[key] as Array).append(data[key])
		if frame > 0:
			# The caetra is a round disc: a spin about its own face is invisible, so the
			# step that matters is the one its FACE normal takes.
			keys["step_deg"].append(rad_to_deg((previous.transposed() * data["basis"] as Basis)[2]
				.angle_to(Vector3.BACK)))
		previous = data["basis"]
		if frame > 0:
			keys["roll_step"].append(rad_to_deg(absf(pose._roll.y - roll.y)))
		roll = pose._roll
		keys["shield_roll"].append(rad_to_deg(roll.x))
		if state == &"run":
			delivered_fore_aft.append(data["fwd"])
			pose.restore_animation()
			var authored: Vector3 = pose.world("LeftHand").origin - pose.world("Hips").origin
			authored_fore_aft.append(authored.dot(visual.actor.global_basis.z))
	var out := {"frames": span, "seconds": snappedf(span * STEP, 0.01)}
	for key: String in keys:
		var values: Array = keys[key]
		if key == "inward":
			out["inward_frames"] = values.count(true)
			continue
		var low: float = values.min()
		var high: float = values.max()
		var total := 0.0
		for value: float in values:
			total += value
		out[key] = {"min": snappedf(low, 0.01), "max": snappedf(high, 0.01),
			"mean": snappedf(total / values.size(), 0.01), "span": snappedf(high - low, 0.01)}
	if state == &"run":
		out["clip_hand_fore_aft_m"] = authored_fore_aft.max() - authored_fore_aft.min()
		out["clip_phase_correlation"] = _correlation(authored_fore_aft, delivered_fore_aft)
		_check(out["fwd"]["span"] > (0.068 if defensive else 0.10), "%s: shield keeps a visible fore-aft swing" % tag)
		_check(out["shoulder_swing"]["span"] > (5.0 if defensive else 12.0), "%s: upper arm swings with the shield" % tag)
		_check(out["elbow_bend"]["span"] > (3.0 if defensive else 8.0), "%s: elbow flexes through the stride" % tag)
		_check(out["yaw"]["span"] > 3.0 and out["pitch"]["span"] > 1.5, "%s: face turns and tilts over the stride" % tag)
		_check(out["clip_phase_correlation"] > 0.30, "%s: shield swing follows the clip phase" % tag)
		_check(out["shaft_gap"]["max"] <= 0.0, "%s: spear clears the trunk and the hip: %.1f mm" % [tag, out["shaft_gap"]["max"]])
	# The face never turns inward: 90 deg off outward is the edge of a shield held edge-on
	# with its back plate to the body, which is what the played builds showed.
	if not defensive:
		_check(out["inward_frames"] == 0, "%s: the outer face never turns inboard (%d frames)" % [tag, out["inward_frames"]])
		_check(out["off_out"]["mean"] < CARRY_OUT_MEAN, "%s: caetra faces outboard: %.1f deg off outward" % [tag, out["off_out"]["mean"]])
		_check(out["off_out"]["max"] < CARRY_OUT_LIMIT, "%s: caetra never rolls towards the body: %.1f deg" % [tag, out["off_out"]["max"]])
		_check(out["hip_gap"]["mean"] > HIP_GAP.x and out["hip_gap"]["mean"] < HIP_GAP.y,
			"%s: caetra hangs beside the hip: %.3f m" % [tag, out["hip_gap"]["mean"]])
		_check(out["fwd"]["span"] < SWING_MAX, "%s: shield swing stays on a heavy shield: %.3f m" % [tag, out["fwd"]["span"]])
		_check(out["up"]["span"] < LIFT_MAX, "%s: shield does not pump up and down: %.3f m" % [tag, out["up"]["span"]])
		_check(out["elbow_bend"]["max"] < 100.0, "%s: shield arm keeps a natural bend: %.0f deg" % [tag, out["elbow_bend"]["max"]])
	elif state == &"run":
		# Defensive run: in at the chest, facing down the run, not at the eye line.
		_check(out["off_front"]["mean"] < 25.0, "%s: caetra faces the threat ahead: %.1f deg off front" % [tag, out["off_front"]["mean"]])
		_check(out["off_front"]["max"] < 32.0, "%s: caetra keeps facing the threat: %.1f deg" % [tag, out["off_front"]["max"]])
		_check(out["chest_gap"]["mean"] > CHEST_GAP.x and out["chest_gap"]["mean"] < CHEST_GAP.y,
			"%s: caetra is carried at the chest: %.3f m" % [tag, out["chest_gap"]["mean"]])
		_check(out["out"]["mean"] > 0.10 and out["out"]["mean"] < 0.28,
			"%s: caetra sits slightly to the shield side: %.3f m" % [tag, out["out"]["mean"]])
		_check(out["fwd"]["span"] < 0.10, "%s: carry rides the stride without pumping: %.3f m" % [tag, out["fwd"]["span"]])
		_check(out["elbow_bend"]["max"] < 150.0, "%s: elbow stays inside its range: %.0f deg" % [tag, out["elbow_bend"]["max"]])
		_check(out["eye_clearance"]["min"] > 0.0, "%s: the caetra stays below the eye line" % tag)
	# Common to every gait.
	_check(out["skin_gap"]["max"] <= 0.0, "%s: caetra clears the leg and the trunk: %.1f mm" % [tag, out["skin_gap"]["max"]])
	_check(out["weapon_crossing"]["max"] == 0.0, "%s: weapon clears the shield" % tag)
	_check(out["grip_span"]["span"] < 0.002, "%s: grip does not slide in the fist: %.3f mm" % [tag, out["grip_span"]["span"] * 1000.0])
	_check(out["hand_flex"]["max"] < 60.0, "%s: wrist stays inside its range: %.0f deg" % [tag, out["hand_flex"]["max"]])
	_check(out["step_deg"]["max"] < STEP_MAX, "%s: caetra turns without a snap: %.2f deg/frame" % [tag, out["step_deg"]["max"]])
	_check(out["roll_step"]["max"] < ROLL_STEP_MAX, "%s: weapon forearm roll never flips: %.1f deg/frame" % [tag, out["roll_step"]["max"]])
	_check(out["shield_roll"]["span"] < SHIELD_ROLL_SPAN, "%s: shield forearm roll never sweeps over: %.0f deg" % [tag, out["shield_roll"]["span"]])
	return out


func _correlation(left_values: Array[float], right_values: Array[float]) -> float:
	var left_mean := 0.0
	var right_mean := 0.0
	for index in left_values.size():
		left_mean += left_values[index] / left_values.size()
		right_mean += right_values[index] / right_values.size()
	var left_sq := 0.0
	var right_sq := 0.0
	var product := 0.0
	for index in left_values.size():
		var left_delta := left_values[index] - left_mean
		var right_delta := right_values[index] - right_mean
		left_sq += left_delta * left_delta
		right_sq += right_delta * right_delta
		product += left_delta * right_delta
	return product / maxf(0.000001, sqrt(left_sq * right_sq))


func _step_on_road(visual, state: StringName) -> void:
	if state in [&"walk", &"run"]:
		var speed := BaseDemo.RUN_SPEED if state == &"run" else BaseDemo.WALK_SPEED
		var x: float = visual.actor.position.x + STEP * speed
		var z: float = demo.valley.road_z(x) + 0.22
		visual.actor.position = demo._ground(x, z)
		visual.actor.rotation.y = atan2(0.1, demo.valley.road_z(x + 0.1) - demo.valley.road_z(x))
	visual.step(STEP)


## The braced block, for the comparison that keeps the defensive run distinct from it.
func _block(visual, pose, label: String) -> Dictionary:
	visual.stance.combat_mode = true
	if visual.has_method("reset_guard"):
		visual.reset_guard()
	visual.set_state(&"guard")
	for step in 90:
		visual.step(STEP)
	visual.set_state(&"block")
	for step in 120:
		visual.step(STEP)
	var data := _read(visual, pose)
	var out := {"off_front": snappedf(data["off_front"], 0.01), "chest_gap": snappedf(data["chest_gap"], 0.001)}
	return out


## Walking -> running -> defensive running -> guard and back: a carried shield may not
## snap when the state changes, which the M4.2C layer did by 131 deg in one frame.
func _transitions(visual, pose, label: String) -> Dictionary:
	var path: Array = [
		[&"walk", false], [&"run", false], [&"run", true], [&"walk", true],
		[&"guard", true], [&"run", false], [&"guard", false],
	]
	visual.stance.combat_mode = false
	if visual.has_method("reset_guard"):
		visual.reset_guard()
	visual.set_state(&"walk")
	for step in 90:
		_step_on_road(visual, &"walk")
	var previous := _item(visual.actor.skeleton, pose.shield).basis.orthonormalized()
	var hand := _hand(visual.actor.skeleton, pose.left[2]).basis.orthonormalized()
	var face_step := 0.0
	var hand_step := 0.0
	var basis_step := 0.0
	var worst_at := ""
	for entry: Array in path:
		visual.stance.combat_mode = entry[1]
		visual.set_state(entry[0])
		for step in 24:
			_step_on_road(visual, entry[0])
			var basis := _item(visual.actor.skeleton, pose.shield).basis.orthonormalized()
			var wrist := _hand(visual.actor.skeleton, pose.left[2]).basis.orthonormalized()
			var face := rad_to_deg(((previous.transposed() * basis)[2]).angle_to(Vector3.BACK))
			var turn := rad_to_deg(hand.get_rotation_quaternion().angle_to(wrist.get_rotation_quaternion()))
			var whole := rad_to_deg(previous.get_rotation_quaternion().angle_to(basis.get_rotation_quaternion()))
			if face > face_step:
				worst_at = "%s|%s" % [entry[0], entry[1]]
			face_step = maxf(face_step, face)
			hand_step = maxf(hand_step, turn)
			basis_step = maxf(basis_step, whole)
			previous = basis
			hand = wrist
	_check(face_step < TRANSITION_MAX, "%s: the caetra's face changes state without a snap: %.1f deg/frame (%s)" % [label, face_step, worst_at])
	_check(hand_step < TRANSITION_MAX, "%s: the wrist turns without a snap: %.1f deg/frame" % [label, hand_step])
	return {"face_step_deg": snappedf(face_step, 0.01), "hand_step_deg": snappedf(hand_step, 0.01),
		"basis_step_deg": snappedf(basis_step, 0.01), "at": worst_at}


## The defensive run must read as its own state, not as the block or the guard.
func _distinct(label: String, result: Dictionary) -> void:
	var defense: Dictionary = result["run-defensive"]
	var relaxed: Dictionary = result["run-relaxed"]
	var block: Dictionary = result["block"]
	var turn: float = absf(defense["off_front"]["mean"] - block["off_front"])
	_check(turn > 8.0, "%s: the defensive run is not the block: %.1f deg apart" % [label, turn])
	_check(block["chest_gap"] - defense["chest_gap"]["mean"] > 0.05,
		"%s: the defensive run carries the shield closer than the block: %.3f m vs %.3f m" % [label,
			defense["chest_gap"]["mean"], block["chest_gap"]])
	_check(defense["fwd"]["span"] < relaxed["fwd"]["span"], "%s: the defensive arm swings less" % label)


func _read(visual, pose) -> Dictionary:
	var actor = visual.actor
	var facing: Vector3 = actor.global_basis.z
	facing.y = 0.0
	facing = facing.normalized()
	var outward := Vector3.UP.cross(facing).normalized()
	var item := _item(actor.skeleton, pose.shield)
	var normal: Vector3 = (item.basis.orthonormalized() * FACE).normalized()
	var center: Vector3 = item.origin
	var hips: Vector3 = pose.world("Hips").origin
	var offset: Vector3 = center - hips
	var wrist: Vector3 = pose.world("LeftHand").origin
	var fore: Vector3 = pose.world("LeftForeArm").origin.direction_to(wrist)
	var upper: Vector3 = pose.world("LeftArm").origin.direction_to(pose.world("LeftForeArm").origin)
	var crest := -INF
	for point in _points:
		crest = maxf(crest, (item * point).y)
	var weapon := item.affine_inverse() * _item(actor.skeleton, pose.sword)
	var from := weapon * Vector3(0, pose._shaft_extent.x, 0)
	var to := weapon * Vector3(0, pose._shaft_extent.y, 0)
	var ray := _rim.intersect_ray(from, from.direction_to(to))
	return {
		"off_front": rad_to_deg(normal.angle_to(facing)),
		"off_out": rad_to_deg(normal.angle_to(outward)),
		"yaw": rad_to_deg(atan2(normal.dot(outward), normal.dot(facing))),
		"pitch": rad_to_deg(asin(clampf(normal.y, -1.0, 1.0))),
		"shoulder_swing": rad_to_deg(atan2(upper.dot(facing), -upper.y)),
		"inward": normal.dot(outward) < 0.0,
		"fwd": offset.dot(facing),
		"out": offset.dot(outward),
		"up": offset.y,
		"hip_gap": center.distance_to(pose.world("LeftUpLeg").origin),
		"chest_gap": center.distance_to(pose.world("Spine2").origin),
		"skin_gap": _skin_gap(pose, item),
		"shaft_gap": _shaft_gap(pose, actor.skeleton) if pose.spearman else 0.0,
		"eye_clearance": pose.world("Head").origin.y + 0.075 - crest,
		"weapon_crossing": float(not ray.is_empty() and from.distance_to(ray["position"]) < from.distance_to(to)),
		"hand_flex": rad_to_deg(fore.angle_to(pose.world("LeftHand").basis.y)),
		"elbow_bend": 180.0 - rad_to_deg(pose.world("LeftArm").origin.direction_to(
			pose.world("LeftForeArm").origin).angle_to(-fore)),
		"grip_span": wrist.distance_to(center),
		"basis": item.basis.orthonormalized(),
	}


## How far the caetra's skin is from the left leg and the trunk: positive is an
## intersection, in millimetres.
func _skin_gap(pose, item: Transform3D) -> float:
	var segments := [
		[pose.world("Hips").origin, pose.world("Spine2").origin, 0.115],
		[pose.world("Spine2").origin, pose.world("Neck").origin, 0.115],
		[pose.world("LeftUpLeg").origin, pose.world("LeftLeg").origin, 0.082],
		[pose.world("LeftLeg").origin, pose.world("LeftFoot").origin, 0.058],
		[pose.world("RightUpLeg").origin, pose.world("RightLeg").origin, 0.082],
	]
	var worst := 0.0
	for point in _points:
		worst = maxf(worst, Audit._overlap(item * point, segments))
	return snappedf(worst * 1000.0, 0.1)


## How far the spear shaft cuts into the trunk or the right thigh, in millimetres (0 for
## clear). The caetra checks never covered the shaft against the body.
func _shaft_gap(pose, rig: Skeleton3D) -> float:
	var segments := [
		[pose.world("Hips").origin, pose.world("Spine2").origin, 0.115],
		[pose.world("Spine2").origin, pose.world("Neck").origin, 0.115],
		[pose.world("RightUpLeg").origin, pose.world("RightLeg").origin, 0.082],
	]
	var spear := _item(rig, pose.sword)
	var worst := 0.0
	for index in 25:
		var along := lerpf(pose._shaft_extent.x, pose._shaft_extent.y, index / 24.0)
		worst = maxf(worst, Audit._overlap(spear * Vector3(0, along, 0), segments))
	return snappedf(worst * 1000.0, 0.1)


func _sample(pivot: Node3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	for mesh: MeshInstance3D in pivot.find_children("*", "MeshInstance3D", true, false):
		var local := pivot.global_transform.affine_inverse() * mesh.global_transform
		var faces := mesh.mesh.get_faces()
		var stride := maxi(1, faces.size() / 900)
		for index in range(0, faces.size(), stride):
			points.append(local * faces[index])
	return points


func _triangles(pivot: Node3D) -> TriangleMesh:
	var points := PackedVector3Array()
	for mesh: MeshInstance3D in pivot.find_children("*", "MeshInstance3D", true, false):
		var local := pivot.global_transform.affine_inverse() * mesh.global_transform
		for point in mesh.mesh.get_faces():
			points.append(local * point)
	var triangles := TriangleMesh.new()
	triangles.create_from_faces(points)
	return triangles


func _hand(rig: Skeleton3D, bone: int) -> Transform3D:
	return rig.global_transform * rig.get_bone_global_pose(bone)


func _item(rig: Skeleton3D, pivot: Node3D) -> Transform3D:
	var socket := pivot.get_parent() as BoneAttachment3D
	return rig.global_transform * rig.get_bone_global_pose(socket.bone_idx) * pivot.transform
