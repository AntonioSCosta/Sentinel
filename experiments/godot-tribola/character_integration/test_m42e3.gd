extends SceneTree
## M4.2E.3 regression guard: verifies natural anatomy of the Lusitanian spearman
## (and swordsman left shoulder) without weakening any prior M4.2C/D/E/E.1/E.2 suite.
##
## Guards against recurrence of:
##   A. Double-frequency lateral right-elbow flapping during relaxed march.
##   B. Left/right humerus over-twist (>80 deg), left forearm hyper-supination
##      (+103 deg from inverted palm-side caetra socket), and proximal shoulder/elbow
##      mesh collapse (candy-wrapper), plus left-arm walk abduction and flat clavicles.
##   C. Misaligned/wide right hand at rest across all 3 selectable rest alternatives.

const Demo := preload("res://character_integration/character_demo_m42.tscn")
const STEP := 1.0 / 60.0
const HOLDING := ["RightHand", "RightForeArm"]
const RING := 8

var demo: Node
var failed := false
var _skins: Array = []
var _spear_radius := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, msg: String) -> void:
	if not cond:
		failed = true
		printerr("FAIL | ", msg)


func _run() -> void:
	demo = Demo.instantiate()
	root.add_child(demo)
	demo.set_physics_process(false)
	demo._capturing = true
	await process_frame
	await process_frame

	var report := {}
	demo.select_character(2)
	var visual = demo.visual
	if visual == null or visual.get("stance") == null or not visual.stance.spearman:
		printerr("FAIL | Lusitanian spearman missing")
		quit(1)
		return
	var actor: Node3D = visual.actor
	var skel: Skeleton3D = actor.skeleton
	var stance = visual.stance
	_check(not actor.used_fallback and actor.model_id == "lusitan_light_v1_smooth",
		"spearman uses approved Meshy model without fallback (%s)" % actor.model_id)
	_check(actor.attachment_profile == "mixamo28_lusitanian_grip",
		"spearman uses grip attachment profile (%s)" % actor.attachment_profile)
	for slot: String in actor.mounted:
		actor.show_slot(slot, true)

	_collect_skins(visual)
	_spear_radius = _radius(stance.sword) + 0.010  # +10 mm safety margin

	# 1. Default rest variant & cycling (P key contract)
	_check(stance.rest_variant == 2, "default rest variant is Alt. 3 (index 2), got %d" % stance.rest_variant)
	var cycle_order: Array[int] = [stance.rest_variant]
	for _i in 3:
		cycle_order.append(stance.cycle_rest_variant())
	_check(cycle_order == [2, 0, 1, 2], "rest variant cycles 2 -> 0 -> 1 -> 2, got %s" % str(cycle_order))
	stance.set_rest_variant(2, true)

	# 2. All 3 rest posture alternatives
	var alts_report := {}
	for vi in 3:
		stance.set_rest_variant(vi, true)
		var lbl_pt: String = stance.rest_variant_label(false, false)
		var lbl_en: String = stance.rest_variant_label(true, false)
		_check(not lbl_pt.is_empty() and not lbl_en.is_empty(), "alt %d has PT/EN labels" % (vi + 1))
		var r := _check_rest_variant(visual, vi)
		alts_report["alt%d" % (vi + 1)] = r
	report["rest_variants"] = alts_report
	stance.set_rest_variant(2, true)

	# 3. Relaxed march anti-chicken-wing + arm mobility + left abduction
	var walk_r := _check_relaxed_walk(visual)
	report["walk_relaxed"] = walk_r

	# 4. Deformed mesh proximal shoulder radius vs raw clip (no candy-wrapper collapse)
	var mesh_r := _check_shoulder_mesh(visual)
	report["shoulder_mesh_mm"] = mesh_r

	# 5. Elbow anatomical hinge & humerus roll across all spearman states
	var states_r := {}
	for row: Array in [
		["rest", &"guard", false, 30, 55.0, 50.0, 25.0],
		["walk_relaxed", &"walk", false, 62, 55.0, 50.0, 25.0],
		["run_relaxed", &"run", false, 38, 60.0, 50.0, 25.0],
		["run_defensive", &"run", true, 38, 60.0, 40.0, 66.0],
		["guard_combat", &"guard", true, 30, 55.0, 40.0, 66.0],
		["block", &"block", true, 30, 55.0, 40.0, 66.0],
	]:
		states_r[row[0]] = _check_arm_anatomy(visual, "spear_" + String(row[0]), row[1], row[2], row[3], row[4], row[5], false, row[6])
	report["spearman_anatomy"] = states_r

	# 6. Transition continuity (including rest variant toggles)
	report["transitions"] = _check_transitions(visual)

	# 7. Swordsman left shoulder & forearm also free of candy-wrapper twist
	demo.select_character(1)
	var sw = demo.visual
	for slot: String in sw.actor.mounted:
		sw.actor.show_slot(slot, true)
	report["swordsman_anatomy"] = {
		"rest": _check_arm_anatomy(sw, "sword_rest", &"guard", false, 30, 55.0, 50.0, true, 25.0),
		"walk": _check_arm_anatomy(sw, "sword_walk", &"walk", false, 62, 55.0, 50.0, true, 25.0),
		"run": _check_arm_anatomy(sw, "sword_run", &"run", false, 38, 60.0, 50.0, true, 25.0),
	}

	demo.free()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var f := FileAccess.open(arg.trim_prefix("--report="), FileAccess.WRITE)
			if f != null:
				f.store_string(JSON.stringify(report, "\t") + "\n")
				f.close()
	print("M4.2E.3 natural posture & anatomy | ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)


func _wb(skel: Skeleton3D, n: String) -> Transform3D:
	return skel.global_transform * skel.get_bone_global_pose(skel.find_bone("mixamorig_" + n))


func _item(skel: Skeleton3D, pivot: Node3D) -> Transform3D:
	var att := pivot.get_parent() as BoneAttachment3D
	return skel.global_transform * skel.get_bone_global_pose(att.bone_idx) * pivot.transform


func _twist_y(base_q: Quaternion, cur_q: Quaternion) -> float:
	var d := base_q.inverse() * cur_q
	return rad_to_deg(wrapf(2.0 * atan2(d.y, d.w), -PI, PI))


func _enter(visual, state: StringName, combat: bool, warm: int) -> void:
	visual.stance.combat_mode = combat
	demo.set("combat_mode", combat)
	visual.reset_guard()
	visual.set_state(state)
	for _i in warm:
		visual.step(STEP)


func _check_rest_variant(visual, vi: int) -> Dictionary:
	var tag := "rest-alt%d" % (vi + 1)
	var skel: Skeleton3D = visual.actor.skeleton
	var stance = visual.stance
	var inv_f: Basis = visual.actor.global_basis.orthonormalized().transposed()
	_enter(visual, &"guard", false, 150)
	var i_rh := skel.find_bone("mixamorig_RightHand")
	var palm_loc := skel.get_bone_global_rest(i_rh).basis.orthonormalized().inverse() * Vector3.DOWN
	var max_wrist := 0.0
	var max_flare := 0.0
	var max_side := 0.0
	var max_palm_y := -INF
	var p_min := INF
	var p_max := -INF
	var min_butt_gap := INF
	var max_l_clav := -INF
	var max_r_clav := -INF
	var crossings := 0
	for fr in 360:
		visual.step(STEP)
		var hips := _wb(skel, "Hips").origin
		var rta := _wb(skel, "RightArm")
		var rtf := _wb(skel, "RightForeArm")
		var rth := _wb(skel, "RightHand")
		var fore_d := (rth.origin - rtf.origin).normalized()
		max_wrist = maxf(max_wrist, rad_to_deg(fore_d.angle_to(rth.basis.y.normalized())))
		max_flare = maxf(max_flare, -(inv_f * (rtf.origin - rta.origin)).x)
		max_side = maxf(max_side, absf((inv_f * (rth.origin - hips)).x))
		var palm_w := (inv_f * (rth.basis.orthonormalized() * palm_loc)).normalized()
		max_palm_y = maxf(max_palm_y, palm_w.y)
		var spear := _item(skel, stance.sword)
		var sd := inv_f * spear.basis.y.normalized()
		var pd := rad_to_deg(asin(clampf(sd.y, -1.0, 1.0)))
		p_min = minf(p_min, pd)
		p_max = maxf(p_max, pd)
		var butt: Vector3 = spear * (Vector3.UP * stance._shaft_extent.x)
		var gy: float = stance.ground_height.call(butt.x, butt.z)
		min_butt_gap = minf(min_butt_gap, butt.y - gy)
		var lc := inv_f * (_wb(skel, "LeftArm").origin - _wb(skel, "LeftShoulder").origin).normalized()
		var rc := inv_f * (rta.origin - _wb(skel, "RightShoulder").origin).normalized()
		max_l_clav = maxf(max_l_clav, rad_to_deg(asin(clampf(lc.y, -1.0, 1.0))))
		max_r_clav = maxf(max_r_clav, rad_to_deg(asin(clampf(rc.y, -1.0, 1.0))))
		if fr % 30 == 0 and _shaft_crosses_mesh(stance):
			crossings += 1
	var breathe_span := p_max - p_min
	_check(max_wrist < 30.0, "%s: wrist flexion stays natural (<30 deg): %.1f deg" % [tag, max_wrist])
	_check(max_side < 0.315, "%s: right hand tucked near flank (<0.315 m): %.3f m" % [tag, max_side])
	_check(max_flare < 0.085, "%s: right elbow close to ribs (<0.085 m): %.3f m" % [tag, max_flare])
	_check(max_palm_y < -0.10, "%s: right forearm naturally pronated (palm.y < -0.10): %.3f" % [tag, max_palm_y])
	_check(breathe_span > 0.8, "%s: spear keeps idle breathing motion (>0.8 deg): %.2f deg" % [tag, breathe_span])
	_check(min_butt_gap > 0.05, "%s: spear butt clears ground (>0.05 m): %.3f m" % [tag, min_butt_gap])
	_check(max_l_clav < -4.0 and max_r_clav < -4.0, "%s: resting clavicles lowered (<-4 deg): L=%.1f R=%.1f" % [tag, max_l_clav, max_r_clav])
	_check(crossings == 0, "%s: spear (+10 mm margin) never enters body (%d samples)" % [tag, crossings])
	return {
		"label": stance.rest_variant_label(false, false),
		"wrist_max_deg": snappedf(max_wrist, 0.1),
		"hand_side_max_m": snappedf(max_side, 0.001),
		"elbow_flare_max_m": snappedf(max_flare, 0.001),
		"palm_y_max": snappedf(max_palm_y, 0.001),
		"pitch_min_deg": snappedf(p_min, 0.1),
		"pitch_max_deg": snappedf(p_max, 0.1),
		"breathe_span_deg": snappedf(breathe_span, 0.01),
		"butt_ground_min_m": snappedf(min_butt_gap, 0.001),
		"clavicle_rise_deg": [snappedf(max_l_clav, 0.1), snappedf(max_r_clav, 0.1)],
		"crossing_samples_plus10mm": crossings,
	}


func _check_relaxed_walk(visual) -> Dictionary:
	var skel: Skeleton3D = visual.actor.skeleton
	var inv_f: Basis = visual.actor.global_basis.orthonormalized().transposed()
	_enter(visual, &"walk", false, 100)
	var n := int(round(visual.actor.player.current_animation_length / STEP))
	var flares: Array[float] = []
	var zs: Array[float] = []
	var l_abds: Array[float] = []
	var bends: Array[float] = []
	var max_step := 0.0
	var prev := Vector3.INF
	for _i in n:
		visual.step(STEP)
		var hips := _wb(skel, "Hips").origin
		var rta := _wb(skel, "RightArm").origin
		var rtf := _wb(skel, "RightForeArm").origin
		var rth := _wb(skel, "RightHand").origin
		var lta := _wb(skel, "LeftArm").origin
		var ltf := _wb(skel, "LeftForeArm").origin
		var rel := inv_f * (rtf - hips)
		flares.append(-(inv_f * (rtf - rta)).x)
		zs.append(rel.z)
		var lu := inv_f * (ltf - lta).normalized()
		l_abds.append(rad_to_deg(atan2(lu.x, -lu.y)))
		bends.append(rad_to_deg((rtf - rta).normalized().angle_to((rth - rtf).normalized())))
		if prev != Vector3.INF:
			max_step = maxf(max_step, (rel - prev).length())
		prev = rel
	var dx: float = flares.max() - flares.min()
	var dz: float = zs.max() - zs.min()
	var ratio := dx / maxf(0.001, dz)
	var mean_x := 0.0
	for v in flares:
		mean_x += v / n
	var c2 := 0.0
	var s2 := 0.0
	for i in n:
		var ang := TAU * 2.0 * i / n
		c2 += (flares[i] - mean_x) * cos(ang)
		s2 += (flares[i] - mean_x) * sin(ang)
	var h2_mm := 2.0 * sqrt(c2 * c2 + s2 * s2) / n * 1000.0
	var l_abd_max: float = l_abds.max()
	var bend_span: float = bends.max() - bends.min()
	_check(dx < 0.045, "walk: right elbow lateral flap < 45 mm (was 109 mm): %.1f mm" % (dx * 1000.0))
	_check(flares.max() < 0.095, "walk: right elbow stays near flank (<95 mm, was 135 mm): %.1f mm" % (flares.max() * 1000.0))
	_check(dz > 0.140, "walk: right elbow keeps dynamic longitudinal swing (>140 mm): %.1f mm" % (dz * 1000.0))
	_check(ratio < 0.25, "walk: elbow motion is predominantly longitudinal (dX/dZ < 0.25, was 0.67): %.2f" % ratio)
	_check(h2_mm < 12.0, "walk: no double-frequency lateral flap (H2 < 12 mm): %.1f mm" % h2_mm)
	_check(max_step < 0.015, "walk: right elbow moves smoothly (<15 mm/fr, was 21.7 mm): %.1f mm" % (max_step * 1000.0))
	_check(bend_span > 4.0, "walk: right elbow flexes naturally (>4 deg, not frozen): %.1f deg" % bend_span)
	_check(l_abd_max < 31.0, "walk: left upper arm abduction relaxed (<31 deg, was 43.8 deg): %.1f deg" % l_abd_max)
	return {
		"right_elbow_flare_min_mm": snappedf(flares.min() * 1000.0, 0.1),
		"right_elbow_flare_max_mm": snappedf(flares.max() * 1000.0, 0.1),
		"right_elbow_dx_mm": snappedf(dx * 1000.0, 0.1),
		"right_elbow_dz_mm": snappedf(dz * 1000.0, 0.1),
		"dx_dz_ratio": snappedf(ratio, 0.01),
		"h2_flap_mm": snappedf(h2_mm, 0.1),
		"max_elbow_step_mm": snappedf(max_step * 1000.0, 0.1),
		"right_elbow_bend_span_deg": snappedf(bend_span, 0.1),
		"left_arm_abd_max_deg": snappedf(l_abd_max, 0.1),
	}


func _check_shoulder_mesh(visual) -> Dictionary:
	var skel: Skeleton3D = visual.actor.skeleton
	var mi := (visual.actor.body.find_children("*", "MeshInstance3D", true, false) as Array)[0] as MeshInstance3D
	var arrays := mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones_a: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights_a: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var stride := bones_a.size() / verts.size()
	var skin := mi.skin
	var binds: Array[Transform3D] = []
	var bmap := PackedInt32Array()
	for bi in skin.get_bind_count():
		binds.append(skin.get_bind_pose(bi))
		var b := skin.get_bind_bone(bi)
		if b < 0:
			b = skel.find_bone(skin.get_bind_name(bi))
		bmap.append(b)
	var idxs := {}
	var elbow_idxs := {}
	for side: String in ["Left", "Right"]:
		var pa := skel.get_bone_global_rest(skel.find_bone("mixamorig_" + side + "Arm")).origin
		var pf := skel.get_bone_global_rest(skel.find_bone("mixamorig_" + side + "ForeArm")).origin
		var ph := skel.get_bone_global_rest(skel.find_bone("mixamorig_" + side + "Hand")).origin
		var al := (pf - pa).length()
		var ad := (pf - pa) / al
		var fl := (ph - pf).length()
		var fd := (ph - pf) / fl
		var arr := PackedInt32Array()
		var earr := PackedInt32Array()
		for vi in verts.size():
			var proj := (verts[vi] - pa).dot(ad) / al
			if proj >= 0.05 and proj <= 0.22 and ((verts[vi] - pa) - ad * (proj * al)).length() < 0.11:
				arr.append(vi)
			var fproj := (verts[vi] - pf).dot(fd) / fl
			if fproj >= 0.02 and fproj <= 0.26 and ((verts[vi] - pf) - fd * (fproj * fl)).length() < 0.08:
				earr.append(vi)
		idxs[side] = arr
		elbow_idxs[side] = earr
	var measure := func() -> Dictionary:
		var mats: Array[Transform3D] = []
		mats.resize(skin.get_bind_count())
		for bi in skin.get_bind_count():
			mats[bi] = skel.get_bone_global_pose(bmap[bi]) * binds[bi]
		var out := {}
		for side: String in ["Left", "Right"]:
			var pa := skel.get_bone_global_pose(skel.find_bone("mixamorig_" + side + "Arm")).origin
			var pf := skel.get_bone_global_pose(skel.find_bone("mixamorig_" + side + "ForeArm")).origin
			var ph := skel.get_bone_global_pose(skel.find_bone("mixamorig_" + side + "Hand")).origin
			var ad := (pf - pa).normalized()
			var fd := (ph - pf).normalized()
			var s := 0.0
			var arr: PackedInt32Array = idxs[side]
			for vi in arr:
				var vp := Vector3.ZERO
				var bk := vi * stride
				for k in stride:
					var w := weights_a[bk + k]
					if w > 0.0:
						vp += (mats[bones_a[bk + k]] * verts[vi]) * w
				s += (vp - pa).slide(ad).length()
			out[side] = snappedf(s / maxf(1, arr.size()) * 1000.0, 0.1)
			var es := 0.0
			var earr: PackedInt32Array = elbow_idxs[side]
			for vi in earr:
				var vp := Vector3.ZERO
				var bk := vi * stride
				for k in stride:
					var w := weights_a[bk + k]
					if w > 0.0:
						vp += (mats[bones_a[bk + k]] * verts[vi]) * w
				es += (vp - pf).slide(fd).length()
			out[side + "_elbow"] = snappedf(es / maxf(1, earr.size()) * 1000.0, 0.1)
		return out

	visual.stance.restore_animation()
	visual.actor.player.play(&"preview_idle/Idle")
	visual.actor.player.seek(0.0, true)
	skel.force_update_all_bone_transforms()
	var ref_idle: Dictionary = measure.call()
	var out := {"raw_idle": ref_idle}
	for row: Array in [
		["rest", &"guard", false, 120],
		["walk_relaxed", &"walk", false, 105],
		["run_relaxed", &"run", false, 100],
		["guard_combat", &"guard", true, 120],
		["block", &"block", true, 120],
	]:
		_enter(visual, row[1], row[2], row[3])
		var m: Dictionary = measure.call()
		out[row[0]] = m
		for side: String in ["Left", "Right"]:
			var ratio: float = float(m[side]) / float(ref_idle[side])
			_check(ratio >= 0.85, "mesh %s %s shoulder preserves volume (>=85%% of raw, was 58%%): %.1f/%.1f mm (%.0f%%)" % [
				row[0], side, m[side], ref_idle[side], ratio * 100.0])
			var ek := side + "_elbow"
			var eratio: float = float(m[ek]) / float(ref_idle[ek])
			var emin := (0.90 if side == "Left" else 0.84) if not bool(row[2]) else 0.78
			_check(eratio >= emin, "mesh %s %s elbow/forearm preserves volume (>=%.0f%% of raw): %.1f/%.1f mm (%.0f%%)" % [
				row[0], side, emin * 100.0, m[ek], ref_idle[ek], eratio * 100.0])
	return out


func _check_arm_anatomy(visual, tag: String, state: StringName, combat: bool, n: int,
		max_roll_deg: float, max_oop_deg: float, left_only := false, max_left_fore_deg := 65.0) -> Dictionary:
	_enter(visual, state, combat, 100)
	var skel: Skeleton3D = visual.actor.skeleton
	var stance = visual.stance
	var out := {}
	for side_i in (1 if left_only else 2):
		var side := "Left" if side_i == 0 else "Right"
		var ia := skel.find_bone("mixamorig_" + side + "Arm")
		var ifa := skel.find_bone("mixamorig_" + side + "ForeArm")
		var rest_ar := skel.get_bone_rest(ia).basis.orthonormalized().get_rotation_quaternion()
		var rest_fa := skel.get_bone_rest(ifa).basis.orthonormalized().get_rotation_quaternion()
		var plane := Vector3.DOWN if side_i == 0 else Vector3.UP
		var u_rest := (skel.get_bone_global_rest(ifa).origin - skel.get_bone_global_rest(ia).origin).normalized()
		var h_loc := skel.get_bone_global_rest(ia).basis.orthonormalized().inverse() * plane.slide(u_rest).normalized()
		var worst_roll_rest := 0.0
		var worst_fore_twist := 0.0
		var worst_oop := 0.0
		for _f in n:
			visual.step(STEP)
			worst_roll_rest = maxf(worst_roll_rest, absf(_twist_y(rest_ar, skel.get_bone_pose_rotation(ia))))
			worst_fore_twist = maxf(worst_fore_twist, absf(_twist_y(rest_fa, skel.get_bone_pose_rotation(ifa))))
			var ta := _wb(skel, side + "Arm")
			var tf := _wb(skel, side + "ForeArm")
			var th := _wb(skel, side + "Hand")
			var bend := rad_to_deg((tf.origin - ta.origin).normalized().angle_to((th.origin - tf.origin).normalized()))
			if bend > 12.0:
				var h := (tf.origin - ta.origin).cross(th.origin - tf.origin).normalized()
				worst_oop = maxf(worst_oop, rad_to_deg(h.angle_to((ta.basis.orthonormalized() * h_loc).normalized())))
		var oop_limit := 15.0 if side_i == 1 else max_oop_deg
		_check(worst_roll_rest < max_roll_deg, "%s %s humerus local twist < %.0f deg: %.1f deg" % [tag, side, max_roll_deg, worst_roll_rest])
		var fore_limit := max_left_fore_deg if side_i == 0 else 75.0
		_check(worst_fore_twist < fore_limit, "%s %s forearm local twist < %.0f deg: %.1f deg" % [tag, side, fore_limit, worst_fore_twist])
		_check(worst_oop < oop_limit, "%s %s elbow hinge OOP < %.0f deg: %.1f deg" % [tag, side, oop_limit, worst_oop])
		out[side] = {
			"max_humerus_twist_deg": snappedf(worst_roll_rest, 0.1),
			"max_forearm_twist_deg": snappedf(worst_fore_twist, 0.1),
			"max_hinge_oop_deg": snappedf(worst_oop, 0.1),
		}
	return out


func _check_transitions(visual) -> Dictionary:
	var skel: Skeleton3D = visual.actor.skeleton
	var stance = visual.stance
	_enter(visual, &"guard", false, 120)
	var prev_sh := _item(skel, stance.sword).basis.orthonormalized().get_rotation_quaternion()
	var prev_el := _wb(skel, "RightForeArm").origin
	var out := {}
	var seq: Array = [
		["alt3_to_alt1", func(): stance.set_rest_variant(0, false), 45, 10.0, 18.0],
		["alt1_to_alt2", func(): stance.set_rest_variant(1, false), 45, 10.0, 18.0],
		["alt2_to_alt3", func(): stance.set_rest_variant(2, false), 45, 10.0, 18.0],
		["rest_to_walk", func(): visual.set_state(&"walk"), 60, 12.0, 22.0],
		["walk_to_run", func(): visual.set_state(&"run"), 45, 12.0, 38.0],
		["run_to_defrun", func(): stance.combat_mode = true, 45, 14.0, 42.0],
		["defrun_to_guard", func(): visual.set_state(&"guard"), 50, 14.0, 38.0],
		["guard_to_block", func(): visual.set_state(&"block"), 45, 12.0, 24.0],
		["block_to_rest", func(): stance.combat_mode = false; visual.set_state(&"guard"), 60, 14.0, 26.0],
		["rest_to_walk2", func(): visual.set_state(&"walk"), 50, 12.0, 22.0],
		["walk_to_rest", func(): visual.set_state(&"guard"), 60, 12.0, 22.0],
	]
	for seg: Array in seq:
		(seg[1] as Callable).call()
		var md := 0.0
		var me := 0.0
		for _f in int(seg[2]):
			visual.step(STEP)
			var cur_sh := _item(skel, stance.sword).basis.orthonormalized().get_rotation_quaternion()
			var cur_el := _wb(skel, "RightForeArm").origin
			md = maxf(md, rad_to_deg(prev_sh.angle_to(cur_sh)))
			me = maxf(me, prev_el.distance_to(cur_el) * 1000.0)
			prev_sh = cur_sh
			prev_el = cur_el
		_check(md < float(seg[3]), "transition %s spear step < %.0f deg/fr: %.1f" % [seg[0], seg[3], md])
		_check(me < float(seg[4]), "transition %s elbow step < %.0f mm/fr: %.1f" % [seg[0], seg[4], me])
		out[seg[0]] = {"max_spear_deg": snappedf(md, 0.2), "max_elbow_mm": snappedf(me, 0.1)}
	return out


func _collect_skins(visual) -> void:
	_skins.clear()
	var rig: Skeleton3D = visual.stance.skeleton
	for mesh: MeshInstance3D in visual.actor.find_children("*", "MeshInstance3D", true, false):
		if mesh.skin == null or mesh.mesh == null:
			continue
		var bind_bones := PackedInt32Array()
		var held := PackedByteArray()
		for bind in mesh.skin.get_bind_count():
			var bone := rig.find_bone(mesh.skin.get_bind_name(bind)) if mesh.skin.get_bind_name(bind) != &"" else mesh.skin.get_bind_bone(bind)
			bind_bones.append(bone)
			var bname := rig.get_bone_name(bone) if bone >= 0 else ""
			held.append(int(HOLDING.any(func(p): return bname.contains(p))))
		for s in mesh.mesh.get_surface_count():
			var arr := mesh.mesh.surface_get_arrays(s)
			var pts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bones = arr[Mesh.ARRAY_BONES]
			var weights = arr[Mesh.ARRAY_WEIGHTS]
			var per := int(bones.size() / pts.size())
			var skip := PackedByteArray()
			skip.resize(pts.size())
			for v in pts.size():
				var best := 0
				for k in per:
					if weights[v * per + k] > weights[v * per + best]:
						best = k
				skip[v] = held[bones[v * per + best]]
			var indices: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(pts.size()))
			_skins.append({"mesh": mesh, "binds": bind_bones, "points": pts, "bones": bones,
				"weights": weights, "per": per, "skip": skip, "indices": indices})


func _shaft_crosses_mesh(stance) -> bool:
	var rig: Skeleton3D = stance.skeleton
	var spear := _item(rig, stance.sword)
	var a: Vector3 = spear * (Vector3.UP * stance._shaft_extent.x)
	var b: Vector3 = spear * (Vector3.UP * stance._shaft_extent.y)
	var faces := PackedVector3Array()
	for s in _skins:
		var mesh: MeshInstance3D = s.mesh
		var pal: Array[Transform3D] = []
		for bind in s.binds.size():
			pal.append(rig.global_transform * rig.get_bone_global_pose(s.binds[bind]) * mesh.skin.get_bind_pose(bind))
		var pts: PackedVector3Array = s.points
		var def := PackedVector3Array()
		def.resize(pts.size())
		var per: int = s.per
		for v in pts.size():
			var sum := Vector3.ZERO
			for k in per:
				var w: float = s.weights[v * per + k]
				if w > 0.0:
					sum += (pal[s.bones[v * per + k]] * pts[v]) * w
			def[v] = sum
		var idx: PackedInt32Array = s.indices
		for t in range(0, idx.size(), 3):
			if s.skip[idx[t]] or s.skip[idx[t + 1]] or s.skip[idx[t + 2]]:
				continue
			faces.append(def[idx[t]])
			faces.append(def[idx[t + 1]])
			faces.append(def[idx[t + 2]])
	var body := TriangleMesh.new()
	body.create_from_faces(faces)
	var side := spear.basis.x.normalized()
	var front := spear.basis.z.normalized()
	for i in RING + 1:
		var off := Vector3.ZERO
		if i > 0:
			var ang := TAU * i / RING
			off = (side * cos(ang) + front * sin(ang)) * _spear_radius
		if not body.intersect_segment(a + off, b + off).is_empty():
			return true
	return false


func _radius(node: Node3D) -> float:
	var w := 0.0
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var xf := node.global_transform.affine_inverse() * mesh.global_transform
		for v in mesh.mesh.get_faces():
			var p := xf * v
			w = maxf(w, Vector2(p.x, p.z).length())
	return w
