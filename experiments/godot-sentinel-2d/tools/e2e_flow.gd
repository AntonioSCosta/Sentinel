extends SceneTree
## The real game, windowed, through its real scene and the same commands the buttons send:
## new campaign -> contact -> Fight -> real battle (scripted player) -> aftermath -> back on the map -> save -> load.
##   godot --path . -s res://tools/e2e_flow.gd -- --seed=147 --party=patrol_1 --out=DIR [--plan=attack|withdraw]
## Screenshots land in --out. This proves the wiring; it is not a playtest.

var game: GameRoot
var out_dir := ""
var party := "patrol_1"
var plan := "attack"
var seed_arg := "147"
var _lines: PackedStringArray = []

func _log(msg: String) -> void:
	print(msg)
	_lines.append(msg)

func _check(name: String, cond: bool, detail := "") -> void:
	_log("[%s] %s%s" % ["PASS" if cond else "FAIL", name, (" — " + detail) if detail != "" else ""])

func _snap(name: String) -> void:
	await process_frame
	await process_frame
	if out_dir == "":
		return
	var img := root.get_texture().get_image()
	if img != null:
		img.save_png(out_dir.path_join(name + ".png"))

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out_dir = a.substr(6)
		elif a.begins_with("--party="): party = a.substr(8)
		elif a.begins_with("--plan="): plan = a.substr(7)
		elif a.begins_with("--seed="): seed_arg = a.substr(7)
	if out_dir != "":
		DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	game = load("res://scenes/main.tscn").instantiate()
	game.save_path = "user://e2e_manual.save"
	game.autosave_path = "user://e2e_auto.save"
	root.add_child(game)
	_run.call_deferred()

func _run() -> void:
	for p in [game.save_path, game.autosave_path, game.autosave_path + ".bak"]:
		DirAccess.remove_absolute(p)
	await process_frame
	await process_frame
	_check("Starts on the regional map", game.battle == null and game.world.visible and game.state.encounter.pending == null)
	var s: Dictionary = game.state
	await _snap("01_map")
	var roster0 := {}
	for w in s.company.warriors:
		roster0[w.id] = {"name": w.name, "xp": int(w.xp)}
	# contact with the chosen Roman party (the same placement the world's own tests use)
	TestUtil.place_near(s, Rome.party(s, party))
	WorldSim.step(s, game.ctx, 1)
	await process_frame
	await process_frame
	var req: Variant = s.encounter.pending
	_check("Contact freezes an encounter card", req != null, str(req.encounter_type) if req != null else "")
	_check("The frozen request is autosaved before anybody fights", FileAccess.file_exists(game.autosave_path))
	await _snap("02_encounter_card")
	var hours := float(s.hours)
	game._on_command("fight", [])
	await process_frame
	await process_frame
	_check("Fight opens the real battle and hides the map", game.battle != null and not game.world.visible)
	var b: TacticalMain = game.battle
	var sim: BattleSim2D = b.sim
	_check("The battle fields the company's own warriors", sim.stats["lus_total"] == req.sides[0].at_start, "%d soldiers" % sim.stats["lus_total"])
	await _snap("03_battle_prep" if b.sim.mode == "prep" else "03_battle_start")
	if sim.mode == "prep":
		b.planner.apply_ids(["obstruction_defile", "sling_perch_north"])
		b.map_renderer.sync_preparations(b.planner.selected)
		sim._update_concealment()
		b._begin_ambush()
	b.sim_speed = 4.0
	var t0 := Time.get_ticks_msec()
	var shot_mid := false
	var n := 0
	while sim.mode != "ended" and Time.get_ticks_msec() - t0 < 240000:
		await process_frame
		n += 1
		if sim.tick_count == 0:
			continue
		if sim.mode == "battle" and not sim.signal_used and sim.sim_time > 2.0:
			b._spring_ambush()
		if plan == "attack" and n % 40 == 0 and sim.signal_used:
			for g in sim.lus_groups:
				if g.alive_count() == 0: continue
				var best: BattleSim2D.Group2D = null
				var bd := 1.0e9
				for rg in sim.rom_groups:
					if rg.spawned and not rg.routed and rg.alive_count() > 0 and g.centroid().distance_to(rg.centroid()) < bd:
						bd = g.centroid().distance_to(rg.centroid())
						best = rg
				if best != null:
					sim.cmd_attack([g], best, true)
		if plan == "withdraw" and sim.signal_used and sim.sim_time > 6.0 and not shot_mid:
			sim.cmd_withdraw(sim.lus_groups)
		if not shot_mid and sim.signal_used and sim.sim_time > 10.0:
			shot_mid = true
			await _snap("04_battle_fight")
	_check("The battle ends by itself", sim.mode == "ended", "%.0f s of battle" % sim.sim_time)
	await _snap("05_aftermath")
	_check("The result is applied the instant the fighting ends (before the player clicks anything)",
		s.encounter.pending == null and s.encounter.receipts.has(req.encounter_id) and game.battle != null)
	var receipt: Dictionary = s.encounter.receipts[req.encounter_id]
	_log("     outcome %s · provider %s · consequences %s" % [receipt.outcome, str(receipt.provider.id), str(receipt.consequences.map(func(c): return c.code))])
	_check("The receipt names the real battle, not the test adapter", receipt.provider.id == "antigravity.battle_sim_2d" and receipt.provider.is_test_adapter == false)
	_check("The autosave holds the applied result", SaveGame.read(game.autosave_path).ok and SaveGame.read(game.autosave_path).state.encounter.receipts.has(req.encounter_id))
	b.returned.emit()
	await process_frame
	await process_frame
	_check("Back on the map, battle node gone", game.battle == null and game.world.visible and game.hud_layer.visible)
	await _snap("06_back_on_map")
	var fallen := 0
	for id in roster0:
		if Company.warrior(s, id).is_empty():
			fallen += 1
	_check("Dead warriors are gone from the roster and named among the fallen", fallen == s.company.fallen.size(), "%d fallen" % fallen)
	_check("Time is continuous: the world clock never went back and the company is busy after the fight", float(s.hours) >= hours and float(s.company.busy_until) > hours)
	# save, keep playing, load: the world returns to the saved moment
	game._on_command("save", [])
	var digest_saved := TestUtil.digest(s)
	WorldSim.step(s, game.ctx, 48)
	game._on_command("load", [])
	await process_frame
	_check("Save, play on, load: the saved world comes back exactly", TestUtil.digest(game.state) == digest_saved)
	game.hud.roster_visible_for_test() if game.hud.has_method("roster_visible_for_test") else null
	game.hud.toggle_roster()
	await process_frame
	await process_frame
	await _snap("07_roster_after")
	if out_dir != "":
		var f := FileAccess.open(out_dir.path_join("e2e_log.txt"), FileAccess.WRITE)
		f.store_string("\n".join(_lines) + "\n")
	var failed := 0
	for l in _lines:
		if l.begins_with("[FAIL]"): failed += 1
	_log("=== E2E: %d failed ===" % failed)
	quit(1 if failed > 0 else 0)
