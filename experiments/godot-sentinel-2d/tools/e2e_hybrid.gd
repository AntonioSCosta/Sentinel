extends SceneTree
## The EXPERIMENTAL hybrid engine through the real game scene, with the buttons' own commands:
## new campaign -> contact -> "Fight — hybrid (experimental)" -> the company fights in HybridSim (scripted player)
## -> result applied once -> back on the map. The default engine is untouched (tools/e2e_flow.gd covers it).
##   godot --path . -s res://tools/e2e_hybrid.gd -- --seed=147 --party=patrol_1 --out=DIR [--plan=attack|withdraw]
## This proves the wiring; it is not a playtest.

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
	game.save_path = "user://e2e_hybrid_manual.save"
	game.autosave_path = "user://e2e_hybrid_auto.save"
	root.add_child(game)
	_run.call_deferred()

func _run() -> void:
	for p in [game.save_path, game.autosave_path, game.autosave_path + ".bak"]:
		DirAccess.remove_absolute(p)
	await process_frame
	await process_frame
	var s: Dictionary = game.state
	TestUtil.place_near(s, Rome.party(s, party))
	WorldSim.step(s, game.ctx, 1)
	await process_frame
	await process_frame
	var req: Variant = s.encounter.pending
	_check("Contact freezes an encounter card", req != null)
	if req == null:
		quit(1)
		return
	await _snap("h01_encounter_card")
	game._on_command("fight_hybrid", [])
	await process_frame
	await process_frame
	_check("The hybrid button opens the hybrid engine, not the default one", game.battle is HybridMain)
	var b: HybridMain = game.battle
	var sim: HybridSim = b.sim
	var lus := 0
	for f in sim.fighters:
		lus += 1 if f.side == "lus" else 0
	_check("The company's own warriors fight (not the experiment's 13)", lus == req.sides[0].warriors.size(), "%d warriors" % lus)
	await _snap("h02_mode_picker")
	b._start_battle(HybridSim.ControlMode.MODE_A_TACTICAL)
	await _snap("h03_battle_start")
	var n := 0
	var shot_mid := false
	while not sim.ended and n < 6000:
		await process_frame
		n += 1
		for i in 6:
			sim.step()     # the scripted player is in a hurry; the sim is the same fixed step
		if n == 3:
			if plan == "withdraw":
				var all: Array = sim.lus_squads.duplicate()
				all.append(sim.hero_squad)
				sim.cmd_retreat(all)
			else:
				sim.cmd_attack_area(sim.lus_squads, sim.rom_squads[0].centroid())
		if not shot_mid and sim.sim_time > 14.0:
			shot_mid = true
			await _snap("h04_battle_mid")
	_check("The battle ends by itself", sim.ended, "%s after %.0f s" % [str(sim.stats.verdict), sim.sim_time])
	await process_frame
	await _snap("h05_end")
	_check("The result is applied once, with a receipt", s.encounter.pending == null and s.encounter.receipts.has(req.encounter_id))
	if s.encounter.receipts.has(req.encounter_id):
		var receipt: Dictionary = s.encounter.receipts[req.encounter_id]
		_log("     outcome %s · provider %s" % [receipt.outcome, str(receipt.provider.id)])
		_check("The receipt names the experimental hybrid provider", receipt.provider.id == HybridCampaignAdapter.PROVIDER_ID)
		if plan == "withdraw":
			_check("Withdrawing at the cairn is a retreat", receipt.outcome == "retirada")
	b.hud.quit_requested.emit()     # "Return to the map"
	await process_frame
	await process_frame
	_check("Back on the map, battle node gone, game still running", game.battle == null and game.world.visible)
	await _snap("h06_back_on_map")
	if out_dir != "":
		var f := FileAccess.open(out_dir.path_join("e2e_hybrid_log.txt"), FileAccess.WRITE)
		f.store_string("\n".join(_lines) + "\n")
	var failed := 0
	for l in _lines:
		if l.begins_with("[FAIL]"): failed += 1
	_log("=== E2E hybrid: %d failed ===" % failed)
	quit(1 if failed > 0 else 0)
