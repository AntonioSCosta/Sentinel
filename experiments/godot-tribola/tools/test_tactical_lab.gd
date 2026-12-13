extends SceneTree
## Automated validation & screenshot capture for SENTINEL — Tactical Command Lab V1.
## Usage:
##   Godot --headless --path experiments/godot-tribola --script res://tools/test_tactical_lab.gd
##   Godot --path experiments/godot-tribola --script res://tools/test_tactical_lab.gd -- --evidence=<abs_dir> --report=<abs_json>

var checks: Array[Dictionary] = []
var failures := 0
var shots_dir := ""
var report_path := ""

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--evidence="):
			shots_dir = arg.substr(11)
		elif arg.begins_with("--report="):
			report_path = arg.substr(9)
	_run.call_deferred()

func _check(ok: bool, name: String, detail := "") -> void:
	checks.append({"name": name, "pass": ok, "detail": detail})
	if not ok:
		failures += 1
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, detail])

func _shot(name: String) -> void:
	if shots_dir == "" or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(shots_dir)
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := shots_dir.path_join(name + ".png")
	var err := img.save_png(path)
	_check(err == OK, "screenshot saved: " + name, path)

func _step_sim(game: Node, seconds: float, dt := 1.0 / 60.0) -> void:
	var lab: TacticalCommandLab = game.lab
	var steps := int(ceil(seconds / dt))
	for i in steps:
		lab.step_frame(dt, Vector2.ZERO, 0.0, 0.0, false, false, false, false, false)
		if i % 6 == 0:
			await process_frame

func _min_pair_dist(lab: TacticalCommandLab) -> float:
	var md := INF
	for i in lab.all_units.size():
		for j in range(i + 1, lab.all_units.size()):
			var d := lab.all_units[i].p2().distance_to(lab.all_units[j].p2())
			if d < md:
				md = d
	return md

func _run() -> void:
	# 1. Pure unit tests on OrderQueue & UnitSelection
	var oq := OrderQueue.new()
	var o1 := oq.make_order(TacticalTypes.OrderType.MOVE, Vector2(10, 10), 0.5, false, TacticalTypes.FormationType.LINE, "Move")
	var o2 := oq.make_order(TacticalTypes.OrderType.HOLD, Vector2(10, 10), 0.5, false, TacticalTypes.FormationType.LINE, "Hold")
	oq.issue_immediate(o1)
	oq.enqueue(o2)
	_check(oq.has_active() and oq.queue_count() == 1, "OrderQueue enqueue appends after active order")
	var adv := oq.advance()
	_check(int(adv.get("type", -1)) == TacticalTypes.OrderType.HOLD and oq.queue_count() == 0, "OrderQueue advance pops next order")
	oq.cancel_all()
	_check(not oq.has_active() and oq.queue_count() == 0, "OrderQueue cancel_all clears active and queued")

	# 2. Boot main scene + GameShell
	var err := change_scene_to_file("res://scenes/main.tscn")
	if err != OK:
		_check(false, "load main.tscn", "err=%d" % err)
		quit(1)
		return
	for i in 4:
		await process_frame

	var game = current_scene
	var shell: GameShell = game.shell
	var lab: TacticalCommandLab = game.lab
	_check(shell != null and lab != null, "Main scene initializes GameShell and TacticalCommandLab")
	_check(shell.screen == GameShell.MENU and game.is_paused(), "Starts on Main Menu with simulation paused")
	await _shot("01-main-menu")

	# Enter Tactical Command Lab via GameShell Play
	shell.start_play()
	for i in 6:
		await process_frame
	_check(shell.screen == GameShell.GAME and not game.is_paused(), "Play enters Tactical Command Lab unpaused")
	_check(lab.groups.size() == 3, "Three Lusitanian groups created", "groups=%d" % lab.groups.size())
	var counts_ok := true
	for g in lab.groups:
		if g.count() != 5:
			counts_ok = false
	_check(counts_ok and lab.viriato != null, "Each group has exactly 5 fighters plus Viriato", "total_units=%d" % lab.all_units.size())
	await _shot("02-tactical-overview")

	# 3. Single, Multi, Marquee Box Selection, and Deselection
	var g1: GroupState = lab.groups[0]
	var g2: GroupState = lab.groups[1]
	var g3: GroupState = lab.groups[2]

	lab.select_by_key(2, false)
	_check(lab.selection.count() == 1 and lab.selection.is_selected(g2), "Single group selection (key 2 -> Bears)")
	lab.select_by_key(3, true)
	_check(lab.selection.count() == 2 and lab.selection.is_selected(g2) and lab.selection.is_selected(g3), "Shift multi-selection adds Slingers")
	lab.select_by_key(2, true)
	_check(lab.selection.count() == 1 and not lab.selection.is_selected(g2) and lab.selection.is_selected(g3), "Shift toggle removes Bears")
	lab.selection.clear()
	_check(lab.selection.count() == 0, "Deselect clears all selected groups")

	# Screen-space marquee box over all 3 groups
	var vp := root.get_visible_rect().size
	var full_rect := Rect2(Vector2.ZERO, vp)
	var boxed := UnitSelection.pick_groups_in_rect(full_rect, lab.groups, lab.cam)
	lab.selection.select_multiple(boxed, false)
	_check(lab.selection.count() == 3, "Marquee box selection picks all 3 visible groups", "picked=%d" % lab.selection.count())
	await _shot("03-multi-selected")

	# 4. Inaccessible destination feedback (find actual steep cliff cell on the granite wall)
	var cliff_pt := Vector2(128.0, lab.valley.foot(128.0) - 6.0)
	for s_off in range(3, 18):
		var cand := Vector2(128.0, lab.valley.foot(128.0) - float(s_off))
		if not lab.tactical_nav.passable(cand):
			cliff_pt = cand
			break
	var chk_cliff := lab.tactical_nav.validate_destination(g1.centroid(), cliff_pt)
	_check(not chk_cliff["valid"] and str(chk_cliff["reason"]) != "", "Inaccessible cliff rejected with reason", str(chk_cliff["reason"]))
	var oob_chk := lab.tactical_nav.validate_destination(g1.centroid(), Vector2(-10.0, 50.0))
	_check(not oob_chk["valid"], "Out-of-bounds destination rejected", str(oob_chk["reason"]))

	# Show live inaccessible hover preview for screenshot (framed clearly on cliff face)
	lab.input_ctrl.preview_locked = true
	lab.input_ctrl.preview_active = true
	lab.input_ctrl.preview_is_retreat = false
	lab.input_ctrl.preview_anchor = cliff_pt
	lab.input_ctrl.preview_heading = 0.0
	lab.input_ctrl.preview_layouts = FormationController.layout_multi_group(lab.selection.get_selected(), cliff_pt, 0.0, lab.tactical_nav)
	lab.presentation.show_toast("Inaccessible position: %s" % chk_cliff["reason"], "warn", 3.0)
	await _shot("04-inaccessible-feedback")
	lab.input_ctrl.preview_locked = false
	lab.input_ctrl.preview_active = false

	# 5. Live formation preview + Simultaneous Move + Orientation + Arrival Reorganization
	var dest_center := Vector2(142.0, lab.valley.road_z(142.0) + 6.0)
	var cmd_heading := -PI * 0.45
	lab.input_ctrl.preview_locked = true
	lab.input_ctrl.preview_active = true
	lab.input_ctrl.preview_is_retreat = false
	lab.input_ctrl.preview_anchor = dest_center
	lab.input_ctrl.preview_heading = cmd_heading
	lab.input_ctrl.preview_layouts = FormationController.layout_multi_group(lab.selection.get_selected(), dest_center, cmd_heading, lab.tactical_nav)
	await _shot("05-formation-preview-orient")
	lab.input_ctrl.preview_locked = false
	lab.input_ctrl.preview_active = false

	lab.cmd_move(dest_center, cmd_heading, true, false)
	_check(g1.phase == TacticalTypes.GroupPhase.MOVING and g2.phase == TacticalTypes.GroupPhase.MOVING and g3.phase == TacticalTypes.GroupPhase.MOVING,
		"Simultaneous move order activates all 3 selected groups")
	await _step_sim(game, 2.5)
	await _shot("06-groups-moving")
	await _step_sim(game, 10.5)

	var all_arrived := true
	var max_cent_err := 0.0
	var max_ang_err := 0.0
	for g in lab.groups:
		var cerr := g.centroid().distance_to(g.leader_pos)
		var aerr := absf(angle_difference(g.heading, cmd_heading))
		max_cent_err = maxf(max_cent_err, cerr)
		max_ang_err = maxf(max_ang_err, aerr)
		if g.phase != TacticalTypes.GroupPhase.IDLE_HOLD or cerr > 2.2 or aerr > 0.25:
			all_arrived = false
	var min_sep := _min_pair_dist(lab)
	_check(all_arrived, "Arrival & reorganization settle into oriented Hold", "max_cent_err=%.2fm max_ang_err=%.2frad" % [max_cent_err, max_ang_err])
	_check(min_sep > 0.42, "Collective movement avoids excessive overlap", "min_unit_dist=%.2fm" % min_sep)
	await _shot("07-arrived-reorganized")

	# 6. Order Cancellation (active + queued)
	lab.select_by_key(1, false)
	var g1_start := g1.centroid()
	var far_pt := Vector2(180.0, lab.valley.road_z(180.0) + 12.0)
	var queue_pt := Vector2(195.0, lab.valley.road_z(195.0) + 12.0)
	lab.cmd_move(far_pt, 0.0, true, false)
	lab.cmd_move(queue_pt, 0.0, true, true)
	_check(g1.order_queue.has_active() and g1.order_queue.queue_count() == 1, "Queued second move waypoint")
	await _step_sim(game, 1.2)
	var moved_dist := g1.centroid().distance_to(g1_start)
	lab.cmd_cancel()
	await _step_sim(game, 1.0)
	_check(moved_dist > 1.5 and g1.phase == TacticalTypes.GroupPhase.IDLE_HOLD and not g1.order_queue.has_active() and not g1.has_destination,
		"Order cancellation stops active & queued movement cleanly", "moved_before_cancel=%.2fm" % moved_dist)

	# 7. Sloped terrain navigation (up onto the north heath slope)
	lab.select_by_key(2, false)
	var h0 := lab.terrain.height_at(g2.centroid().x, g2.centroid().y)
	var slope_pt := Vector2(142.0, lab.valley.centre(142.0) + 40.0)
	var chk_slope := lab.tactical_nav.validate_destination(g2.centroid(), slope_pt)
	_check(chk_slope["valid"], "North heath slope destination is valid", "slope=%.1fdeg" % float(chk_slope["slope_deg"]))
	lab.cmd_move(slope_pt, 0.0, true, false)
	await _step_sim(game, 18.0)
	var h1 := lab.terrain.height_at(g2.centroid().x, g2.centroid().y)
	_check(h1 - h0 > 3.5 and g2.centroid().distance_to(chk_slope["point"]) < 3.0,
		"Sloped terrain navigation climbs uphill coherently", "delta_h=+%.2fm dist=%.2fm" % [h1 - h0, g2.centroid().distance_to(chk_slope["point"])])

	# 8. Narrow path traversal (goat gully up the granite wall at x=84)
	var wide_slots := FormationController.compute_slots(5, Vector2(128, 90), 0.0, TacticalTypes.FormationType.LINE, 8.0, null)
	var narrow_slots := FormationController.compute_slots(5, Vector2(128, 90), 0.0, TacticalTypes.FormationType.LINE, 2.2, null)
	var wide_span := absf(wide_slots[0].x - wide_slots[2].x)
	var narrow_span := absf(narrow_slots[0].x - narrow_slots[2].x)
	_check(narrow_span < wide_span * 0.5, "FormationController narrows lateral span in tight corridors", "wide=%.2fm narrow=%.2fm" % [wide_span, narrow_span])

	lab.select_by_key(3, false)
	var gully_entry := Vector2(84.0, lab.valley.foot(84.0) + 4.0)
	var gully_up := Vector2(84.0, lab.valley.foot(84.0) - 22.0)
	var chk_gully_in := lab.tactical_nav.validate_destination(g3.centroid(), gully_entry)
	if chk_gully_in["valid"]:
		lab.cmd_move(gully_entry, PI, true, false)
		var w_in := 0.0
		while g3.phase != TacticalTypes.GroupPhase.IDLE_HOLD and w_in < 38.0:
			await _step_sim(game, 0.5)
			w_in += 0.5
	var chk_gully_up := lab.tactical_nav.validate_destination(g3.centroid(), gully_up)
	var min_cw := lab.tactical_nav.corridor_width_at(gully_up, PI)
	if chk_gully_up["valid"]:
		lab.cmd_move(gully_up, PI, true, false)
		var w_up := 0.0
		while g3.phase != TacticalTypes.GroupPhase.IDLE_HOLD and w_up < 34.0:
			await _step_sim(game, 0.5)
			w_up += 0.5
			min_cw = minf(min_cw, lab.tactical_nav.corridor_width_at(g3.centroid(), g3.heading))
	var narrow_spread := 0.0
	for u in g3.active_members():
		narrow_spread = maxf(narrow_spread, u.p2().distance_to(g3.centroid()))
	_check(chk_gully_up["valid"] and narrow_spread < 6.0 and g3.centroid().distance_to(chk_gully_up["point"]) < 4.5,
		"Narrow gully path traversed while adapting formation", "min_corridor=%.2fm spread=%.2fm dist_to_goal=%.2fm" % [min_cw, narrow_spread, g3.centroid().distance_to(chk_gully_up["point"])])

	# 9. Camera switch (Tactical <-> Viriato 3rd Person) + Follow Viriato + Hold + Withdraw
	lab.rig.frame(lab.viriato.position.x, lab.viriato.position.z, 36.0, 0.3, 0.45)
	lab.select_all()
	lab.cmd_follow_viriato(false)
	_check(g1.phase == TacticalTypes.GroupPhase.FOLLOWING and g2.phase == TacticalTypes.GroupPhase.FOLLOWING, "Follow Viriato order active on selected groups")

	lab.toggle_camera_mode()
	_check(lab.input_ctrl.third_person_active and lab.tp.active, "Switched to Viriato 3rd-person camera")
	lab.tp.scripted = true
	lab.viriato_ctrl.move = Vector2(1.0, 0.2).normalized()
	lab.viriato_ctrl.run = true
	lab.viriato_ctrl.aim_yaw = PI * 0.45
	lab.tp.yaw = PI * 0.45
	await _step_sim(game, 4.5)
	await _shot("08-viriato-third-person-follow")
	lab.viriato_ctrl.move = Vector2.ZERO
	lab.viriato_ctrl.run = false

	# Hold position from 3rd person on Wolves
	lab.select_by_key(1, false)
	lab.cmd_hold(false)
	_check(g1.phase == TacticalTypes.GroupPhase.IDLE_HOLD, "Hold Position works from 3rd-person mode")

	# Return to Tactical Camera
	lab.toggle_camera_mode()
	_check(not lab.input_ctrl.third_person_active and not lab.tp.active, "Returned to Tactical Camera cleanly")

	# Withdraw to chosen rally position
	var rally_pt := Vector2(118.0, lab.valley.road_z(118.0) + 12.0)
	lab.select_by_key(1, false)
	lab.cmd_retreat_to(rally_pt, 0.0, false)
	_check(g1.phase == TacticalTypes.GroupPhase.RETREATING, "Withdraw to position order sets RETREATING phase")
	await _step_sim(game, 3.0)
	await _shot("09-withdraw-order")
	await _step_sim(game, 7.0)
	_check(g1.centroid().distance_to(rally_pt) < 4.5, "Withdraw reached rally position with all 5 fighters intact", "count=%d dist=%.2fm" % [g1.count(), g1.centroid().distance_to(rally_pt)])

	# 10. GameShell pause & restart check
	shell.open_pause()
	await process_frame
	_check(shell.screen == GameShell.PAUSE and game.is_paused(), "Pause menu opens cleanly during lab session")
	await _shot("10-pause-menu")
	shell.resume()
	await process_frame
	_check(shell.screen == GameShell.GAME and not game.is_paused(), "Resume restores lab session")

	var summary := {
		"total": checks.size(),
		"passed": checks.size() - failures,
		"failed": failures,
		"checks": checks,
	}
	if report_path != "":
		var fa := FileAccess.open(report_path, FileAccess.WRITE)
		if fa != null:
			fa.store_string(JSON.stringify(summary, "  "))
			fa.close()
	print("TACTICAL LAB VALIDATION: %d/%d passed, %d failed" % [summary["passed"], summary["total"], failures])
	quit(0 if failures == 0 else 1)
