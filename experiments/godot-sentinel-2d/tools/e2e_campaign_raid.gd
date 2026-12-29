extends SceneTree
## V0.9b: a night raid launched FROM THE CAMPAIGN through the real game scene. The praetor's army camps at night,
## the company closes on it, the encounter card offers "Night raid", the company's own warriors infiltrate the
## camp, burn the stores and free the captives taken from a punished village, withdraw, and the result is applied
## once to the same campaign (praetor's sortie, villages, receipt). Buttons are pressed through their own signals;
## the band is moved by the same commands the orders use (a scripted player, not a balance test).
##   godot --path . -s res://tools/e2e_campaign_raid.gd -- [--out=DIR]

var game: GameRoot
var out_dir := ""
var failed := 0

func check(ok: bool, label: String) -> void:
	print(("[PASS] " if ok else "[FAIL] ") + label)
	if not ok: failed += 1

func snap(name: String) -> void:
	await process_frame
	await process_frame
	if out_dir == "": return
	var img := root.get_texture().get_image()
	if img != null: img.save_png(out_dir.path_join(name + ".png"))

func find_button(node: Node, text: String) -> Button:
	if node is Button and (node as Button).text.begins_with(text): return node
	for ch in node.get_children():
		var b := find_button(ch, text)
		if b != null: return b
	return null

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out_dir = a.substr(6)
	if out_dir != "": DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	game = load("res://scenes/main.tscn").instantiate()
	game.save_path = "user://e2e_raid_manual.save"
	game.autosave_path = "user://e2e_raid_auto.save"
	root.add_child(game)
	_run.call_deferred()

func _run() -> void:
	for p in [game.save_path, game.autosave_path, game.autosave_path + ".bak"]:
		DirAccess.remove_absolute(p)
	await process_frame
	await process_frame
	var s: Dictionary = game.state
	var ctx: SimContext = game.ctx
	var general: Dictionary = {}
	for p in s.romans:
		if p.kind == "praetor": general = p
	general.active = true
	general.pos = s.company.pos.duplicate()
	Rome.set_goal(general, {"kind": "hunt", "until_day": 5})
	s.rome.praetor_until = 5
	var village: Dictionary = s.settlements[0]
	village.situation = "punished"
	s.hours = 22.0
	Rome._soldiers(s, ctx, general, 1.0)
	s.company.target = {"party": general.id}
	Vision.update_intel(s, ctx)   # the company sees the camp before it closes in
	var food_before := float(Rome.supply(ctx, general).food)
	Encounters.detect(s, ctx)
	for i in 4: await process_frame
	var req: Variant = s.encounter.pending
	check(req != null and req.encounter_type == "assalto-acampamento" and req.world_time.night, "Night contact with the praetor's camp freezes an encounter")
	if req == null:
		quit(1)
		return
	var items_before: int = s.company.items.size()
	var raid_btn := find_button(game.hud, game.strings.t("ui.enc.night_raid"))
	check(raid_btn != null and not raid_btn.disabled, "The encounter card offers a night raid")
	var read := game.strings.t("ui.supply.line", {"what": Hud.supply_text(game.strings, s.intel.known.get(general.id, {}))})
	check(game.hud.find_children("*", "Label", true, false).any(func(l): return (l as Label).text == read), "V0.9d: the card reads the column's supplies qualitatively (%s)" % read)
	await snap("c01_encounter_card")
	if raid_btn == null:
		quit(1)
		return
	raid_btn.pressed.emit()
	for i in 3: await process_frame
	var b: HybridMain = game.battle as HybridMain
	check(b != null and b.campaign_approach == "raid" and b.sim.raid != null, "The card opens the raid in the hybrid engine")
	var sim: HybridSim = b.sim
	check(sim.stats.lus_total == req.sides[0].at_start and sim.stats.rom_total == req.sides[1].at_start, "The company (%d) and the praetor's army (%d) are the campaign's own" % [int(sim.stats.lus_total), int(sim.stats.rom_total)])
	check(sim.raid.army_id == general.id and sim.raid.goal("captives_pen").count == 2, "The camp holds the punished village's captives")
	find_button(b.hud, "MODE A").pressed.emit()
	for i in 3: await process_frame
	check(b._paused and b.hud._raid_panel.visible, "The raid opens on its plan")
	b.hud.raid_priority_button("smithy_arms").pressed.emit()
	await process_frame
	check(sim.raid.priority == "smithy_arms", "Priority set from the plan: the smithy's arms")
	await snap("c02_raid_plan")
	b.hud.pause_toggled.emit()
	await process_frame
	b.set_process(false)   # the scripted player drives the fixed step itself below
	# One band slips round the east side and in by the unwatched north gate, takes arms at the smithy and leaves the
	# same way; the rest of the company waits outside the ditch. Nobody attacks the garrison.
	var band: HybridSim.Squad = sim.lus_squads.filter(func(q): return q.key == 2)[0]   # the Bears start east of the gate
	var smithy: Dictionary = sim.raid.goal("smithy_arms")
	var ditch: HybridSim.Squad = sim.rom_squads.filter(func(q): return q.name == "Ditch Patrol")[0]
	while band.formation != Formation2D.FormationType.COLUMN:
		sim.cycle_formation([band])   # the Tab key's command: a column fits along the palisade
	var route: Array = [Vector2(1010, 610), Vector2(1010, 40), Vector2(768, 40), Vector2(768, 104), smithy.pos, Vector2(768, 104), Vector2(768, 40)]
	var wi := 0
	# At the start the ditch patrol is coming along the palisade towards the band. Whoever sets out at once meets it at arm's
	# length (since R5C's formations, near enough to be seen): lie low until it has gone by, as a player would.
	while ditch.centroid().x > band.centroid().x - 60.0 and sim.sim_time < 30.0: sim.step()
	check(sim.raid.alert == RaidWatch.Alert.CALM, "Lying low, the ditch patrol goes by without seeing anybody (%.0f s)" % sim.sim_time)
	sim.cmd_move_or_defend([band], route[0], NAN, false)
	var shot := false
	var n := 0
	var leaving := false
	while not sim.ended and n < 30000:
		sim.step()
		n += 1
		if n % 30 == 0: await process_frame
		if leaving: continue
		var here: bool = band.centroid().distance_to(route[wi]) < 30.0
		if route[wi] == smithy.pos:
			here = int(smithy.carried) >= int(smithy.goal) or smithy.items.is_empty()
			if not shot and int(smithy.carried) >= 2:
				shot = true
				b.cam.frame(smithy.pos, 2.2)
				await snap("c03_taking_arms")
		elif route[wi] == Vector2(1010, 40) and wi == 1:
			here = here and ditch.raid_route_i == 1 and ditch.centroid().x < 820.0   # slip north behind the ditch patrol
		if here and wi < route.size() - 1:
			wi += 1
			sim.cmd_move_or_defend([band], route[wi], NAN, false)
		# Leave once out of the gate with the priority in hand, or as soon as the camp wakes: no need to beat the garrison.
		if (here and wi == route.size() - 1) or sim.raid.alert >= RaidWatch.Alert.ALARM:
			leaving = true
			var all: Array = sim.lus_squads.duplicate()
			all.append(sim.hero_squad)
			sim.cmd_retreat(all)
	b.set_process(true)
	check(sim.ended, "The raid ends (%s: %s)" % [str(sim.stats.get("verdict", "")), str(sim.stats.get("mission_outcome", ""))])
	await snap("c04_raid_end")
	var raid: Dictionary = sim.stats.get("raid", {})
	print("RAID ", JSON.stringify(raid))
	check(s.encounter.pending == null and s.encounter.receipts.has(req.encounter_id), "The result was applied to the campaign once, with a receipt")
	if s.encounter.receipts.has(req.encounter_id):
		var receipt: Dictionary = s.encounter.receipts[req.encounter_id]
		check(receipt.has("raid") and receipt.raid.army_id == general.id and int(receipt.raid.provisions_destroyed) == int(raid.provisions_destroyed), "Receipt: army %s, %d rations burnt, captives %s, arms %s" % [general.id, int(receipt.raid.provisions_destroyed), str(receipt.raid.prisoners), str(receipt.raid.equipment_recovered)])
		check(is_equal_approx(float(general.supply.food), food_before - float(raid.get("provisions_destroyed", 0))), "V0.9d: burnt rations leave the column's real stores (%.1f -> %.1f)" % [food_before, float(general.supply.food)])
		check(str(raid.get("outcome", "")) == "complete" and raid.equipment_recovered.size() >= 3, "Priority met: %s carried out (%s)" % [str(raid.equipment_recovered), str(raid.get("outcome", ""))])
		check(int(sim.stats.rom_alive) > 15, "Strategic gain without defeating the garrison (%d Romans left)" % int(sim.stats.rom_alive))
		check(s.company.items.size() == items_before + raid.equipment_recovered.size(), "The company's stores gain exactly those arms (%d -> %d)" % [items_before, s.company.items.size()])
		var applied_twice := Encounters.apply(s, ctx, HybridCampaignAdapter.to_result(sim, req, ctx.rules))
		check(not applied_twice.ok and applied_twice.why == "already_applied", "Applying the same raid again is refused")
	b.hud.quit_requested.emit()
	for i in 3: await process_frame
	check(game.battle == null and game.world.visible, "Back on the campaign map")
	await snap("c05_back_on_map")
	print("=== E2E campaign raid: %d failed ===" % failed)
	quit(1 if failed > 0 else 0)
