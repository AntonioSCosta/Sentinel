extends SceneTree
## V0.9a night raid played through the real hybrid scene with the player's own inputs: menu buttons are clicked,
## bands are selected with number keys, moved with right clicks, stealth toggled with T and withdrawn with V.
## Game time passes through HybridMain._process (no direct sim.step calls). Screenshots go to --out=DIR.
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 -s res://tools/play_camp_raid.gd -- --out=DIR [--plan=quiet|loud]
## quiet: the Bears sneak round to the unwatched north gate, scout the praetor's tent and everyone withdraws.
## loud:  the Wolves walk upright at the south gate, the camp raises the alarm and the band withdraws under pressure.
## arms:  V0.9b — the raid plan's priority is set to the smithy; the Bears slip in by the north gate, carry arms off
##        and everyone withdraws without fighting the garrison.
## Add --fixed-fps 60 before -s: with frames of one length the patrols are met at the same moment on every run.
## Proves the wiring and gives evidence to look at; it is not a balance test.

var main: HybridMain
var out_dir := ""
var plan := "quiet"
var checks := 0
var failed := 0
var frame_ms: Array[float] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failed += 1
	print(("[PASS] " if ok else "[FAIL] ") + label)

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out_dir = a.substr(6)
		elif a.begins_with("--plan="): plan = a.substr(7)
	if out_dir != "": DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	root.size = Vector2i(1600, 900)
	main = HybridMain.new()
	root.add_child(main)
	_run.call_deferred()

func snap(name: String) -> void:
	await process_frame
	await process_frame
	if out_dir == "": return
	var img := root.get_texture().get_image()
	if img != null: img.save_png(out_dir.path_join(name + ".png"))
	print("  snap ", name, " t=", snappedf(main.sim.sim_time, 0.1), " status=", main.sim.mission_status_text())

func click(ctrl: Control) -> void:
	var p := ctrl.get_global_rect().get_center()
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = p
		ev.global_position = p
		Input.parse_input_event(ev)
		await process_frame

func key(kc: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = kc
		ev.physical_keycode = kc
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await process_frame

## The player pans to the spot, then right-clicks it (a move order for the selected bands).
func order_move(world: Vector2) -> void:
	main.cam.frame(world, main.cam.zoom.x)
	await process_frame
	var p := main.cam.world_to_screen(world)
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_RIGHT
		ev.pressed = pressed
		ev.position = p
		ev.global_position = p
		Input.parse_input_event(ev)
		await process_frame

func find_button(node: Node, prefix: String) -> Button:
	if node is Button and (node as Button).text.begins_with(prefix): return node
	for ch in node.get_children():
		var b := find_button(ch, prefix)
		if b != null: return b
	return null

## Lets real frames run until `cond` holds or `max_s` of game time pass.
func wait_game(max_s: float, cond := Callable()) -> bool:
	var t0 := main.sim.sim_time
	while main.sim.sim_time - t0 < max_s and not main.sim.ended:
		var w0 := Time.get_ticks_usec()
		await process_frame
		frame_ms.append(float(Time.get_ticks_usec() - w0) / 1000.0)
		if cond.is_valid() and cond.call(): return true
	return cond.is_valid() and cond.call()

func squad(name: String) -> HybridSim.Squad:
	for sq in main.sim.lus_squads:
		if sq.name == name: return sq
	return null

func _run() -> void:
	Engine.time_scale = 3.0
	await process_frame
	await process_frame
	await click(main.hud._btn_sc_camp_raid)
	await click(find_button(main.hud, "MODE A"))
	var sim := main.sim
	check(main.current_scenario_id == "roman-camp-raid" and sim.raid != null and main._started, "Raid chosen and started from the menu (%s, started=%s)" % [main.current_scenario_id, str(main._started)])
	check(main._paused and main.hud._raid_panel.visible and sim.tick_count == 0, "The raid opens on its plan, paused")
	check(main.hud.raid_priority_button("captives_pen") == null, "The plan does not reveal the undiscovered captives' pen")
	if plan == "arms":
		await click(main.hud.raid_priority_button("smithy_arms"))
		check(sim.raid.priority == "smithy_arms" and main.hud.raid_priority_button("smithy_arms").text.begins_with("★"), "Priority chosen in the plan: smithy arms")
	await snap("00_raid_plan")
	await key(KEY_SPACE)
	check(not main._paused and not main.hud._raid_panel.visible, "GO closes the plan and the night begins")
	check(main.battle_renderer != null and main._sky_idx == 2, "Night grade is on")
	await wait_game(2.0)
	check(sim.raid.alert == RaidWatch.Alert.CALM and not sim.ended, "The raid opens quietly")
	var hidden := sim.rom_squads.filter(func(q): return q.members.all(func(m): return not m.lus_seen)).size()
	check(hidden >= 5, "The player cannot see most of the garrison (%d groups unseen)" % hidden)
	main.cam.frame(Vector2(616, 470), 1.7)
	await snap("01_raid_start_night")
	if plan == "loud":
		await _loud(sim)
	elif plan == "arms":
		await _arms(sim)
	else:
		await _quiet(sim)
	var avg := 0.0
	for v in frame_ms: avg += v
	avg /= maxf(1.0, float(frame_ms.size()))
	var sorted := frame_ms.duplicate()
	sorted.sort()
	var p95: float = sorted[int(sorted.size() * 0.95)] if not sorted.is_empty() else 0.0
	print("PERF frames=%d avg_ms=%.2f p95_ms=%.2f" % [frame_ms.size(), avg, p95])
	print("RESULT ", JSON.stringify(sim.stats.get("raid", {})), " verdict=", sim.stats.get("verdict", ""), " reason=", sim.stats.get("mission_outcome", ""))
	print("EVENTS ", sim.raid.events if sim.raid != null else [])
	print("=== Camp raid UI play (%s): %d checks, %d failed ===" % [plan, checks, failed])
	quit(failed)

## The ditch patrol begins by walking towards the Bears: they lie low until it has gone by (R5C's formations pass it too close).
func let_pass(sim: HybridSim, bears: HybridSim.Squad, ditch: HybridSim.Squad) -> void:
	await wait_game(30.0, func(): return ditch.centroid().x < bears.centroid().x - 60.0)
	check(sim.raid.alert == RaidWatch.Alert.CALM, "Lying low, the ditch patrol goes by without seeing anybody")

func _quiet(sim: HybridSim) -> void:
	var bears := squad("Bears")
	await key(KEY_2)
	check(bears.selected and bears.stealth, "Bears selected, already sneaking")
	while bears.formation != Formation2D.FormationType.COLUMN:
		await key(KEY_TAB)   # a column fits along the palisade
	check(bears.formation == Formation2D.FormationType.COLUMN, "Tab puts the Bears in column")
	var ditch: HybridSim.Squad = sim.rom_squads.filter(func(q): return q.name == "Ditch Patrol")[0]
	await let_pass(sim, bears, ditch)
	for wp in [Vector2(1010, 610), Vector2(1010, 40), Vector2(768, 40), Vector2(768, 104), Vector2(688, 150), Vector2(648, 198)]:
		if wp == Vector2(1010, 40):
			# Watch the ditch patrol (it is in view) and slip north once it has turned west.
			await wait_game(40.0, func(): return ditch.raid_route_i == 1 and ditch.centroid().x < 820.0)
		await order_move(wp)
		await wait_game(60.0, func(): return bears.centroid().distance_to(wp) < 30.0 or sim.raid.alert >= RaidWatch.Alert.ALARM)
		main.cam.frame(bears.centroid(), 1.9)
		if wp == Vector2(1010, 40): await snap("02_bears_round_the_east_side")
		if wp == Vector2(768, 104): await snap("03_inside_the_north_gate")
		if sim.raid.alert >= RaidWatch.Alert.ALARM: break
	var unseen := sim.raid.alert < RaidWatch.Alert.ALARM
	check(unseen, "Bears crossed into the camp without raising the alarm (alert %s)" % RaidWatch.ALERT_NAMES[sim.raid.alert])
	await wait_game(8.0, func(): return sim.raid.objective_done() or sim.raid.alert >= RaidWatch.Alert.ALARM)
	main.cam.frame(Vector2(640, 220), 2.0)
	await snap("04_scouting_the_praetors_tent")
	check(sim.raid.objective_done(), "The praetor's tent was scouted")
	# Everyone withdraws: select all bands (`) and Viriato (0), then R.
	await key(KEY_QUOTELEFT)
	await key(KEY_R)
	main.cam.frame(Vector2(616, 440), 1.6)
	await wait_game(12.0)
	await snap("05_withdrawing")
	await wait_game(150.0, func(): return sim.ended)
	check(sim.ended and sim.stats.verdict != "DEFEAT", "The raid ends by withdrawal (%s)" % str(sim.stats.get("verdict", "")))
	check(int(sim.stats.rom_alive) > 15, "The garrison was not destroyed (%d Romans left)" % int(sim.stats.rom_alive))
	await snap("06_end_screen")

func _loud(sim: HybridSim) -> void:
	var wolves := squad("Wolves")
	await key(KEY_1)
	await key(KEY_T)   # stand up: the Wolves (and Viriato) drop stealth
	check(not wolves.stealth, "T toggles the Wolves out of stealth")
	await order_move(Vector2(600, 540))
	var saw_investigation := await wait_game(30.0, func(): return sim.raid.alert >= RaidWatch.Alert.SUSPICIOUS)
	main.cam.frame(Vector2(616, 500), 2.0)
	await snap("02_sentry_suspicious")
	check(saw_investigation, "An upright band at the gate draws suspicion (%s)" % RaidWatch.ALERT_NAMES[sim.raid.alert_max])
	await wait_game(30.0, func(): return sim.raid.alert >= RaidWatch.Alert.ALARM)
	check(sim.raid.alert >= RaidWatch.Alert.ALARM, "Staying in view raises the alarm: %s" % sim.raid.alarm_reason)
	await snap("03_alarm")
	await wait_game(sim.raid.t.mobilise_s + 2.0, func(): return sim.raid.alert == RaidWatch.Alert.MOBILISED)
	check(sim.raid.alert == RaidWatch.Alert.MOBILISED, "The garrison mobilises after the alarm")
	await wait_game(6.0)
	main.cam.frame(Vector2(616, 430), 1.5)
	await snap("04_garrison_mobilised")
	await key(KEY_QUOTELEFT)
	await key(KEY_R)
	await wait_game(150.0, func(): return sim.ended)
	check(sim.ended, "The band disengages and the raid ends (%s, %s)" % [str(sim.stats.get("verdict", "")), str(sim.stats.get("raid", {}).get("withdrawal", ""))])
	check(int(sim.stats.rom_alive) > 15, "The garrison is still standing (%d)" % int(sim.stats.rom_alive))
	await snap("05_end_screen")

func _arms(sim: HybridSim) -> void:
	var bears := squad("Bears")
	var smithy: Dictionary = sim.raid.goal("smithy_arms")
	await key(KEY_2)
	while bears.formation != Formation2D.FormationType.COLUMN:
		await key(KEY_TAB)
	var ditch: HybridSim.Squad = sim.rom_squads.filter(func(q): return q.name == "Ditch Patrol")[0]
	await let_pass(sim, bears, ditch)
	for wp in [Vector2(1010, 610), Vector2(1010, 40), Vector2(768, 40), Vector2(768, 104), smithy.pos]:
		if wp == Vector2(1010, 40):
			await wait_game(40.0, func(): return ditch.raid_route_i == 1 and ditch.centroid().x < 820.0)
		await order_move(wp)
		await wait_game(60.0, func(): return bears.centroid().distance_to(wp) < 30.0 or sim.raid.alert >= RaidWatch.Alert.ALARM)
		if sim.raid.alert >= RaidWatch.Alert.ALARM: break
	await wait_game(25.0, func(): return int(smithy.carried) >= int(smithy.goal) or sim.raid.alert >= RaidWatch.Alert.ALARM)
	main.cam.frame(smithy.pos, 2.2)
	await snap("02_taking_arms_at_the_smithy")
	check(int(smithy.carried) >= int(smithy.goal), "The Bears carry %d items from the smithy (alert %s)" % [int(smithy.carried), RaidWatch.ALERT_NAMES[sim.raid.alert]])
	# Back out the way they came, then everyone withdraws (` then R).
	await order_move(Vector2(768, 40))
	await wait_game(30.0, func(): return bears.centroid().distance_to(Vector2(768, 40)) < 40.0)
	await key(KEY_QUOTELEFT)
	await key(KEY_R)
	await wait_game(12.0)
	main.cam.frame(bears.centroid(), 1.8)
	await snap("03_carrying_arms_out")
	await wait_game(200.0, func(): return sim.ended)
	var res: Dictionary = sim.stats.get("raid", {})
	check(sim.ended and sim.stats.verdict == "WITHDRAWAL", "The raid ends by withdrawal (%s)" % str(sim.stats.get("mission_outcome", "")))
	check(res.get("equipment_recovered", []).size() >= int(smithy.goal) and res.get("outcome", "") == "complete", "Arms carried out: %s, outcome %s" % [str(res.get("equipment_recovered", [])), str(res.get("outcome", ""))])
	check(int(sim.stats.rom_alive) > 20, "Strategic gain without defeating the garrison (%d Romans left)" % int(sim.stats.rom_alive))
	await snap("04_end_screen")
