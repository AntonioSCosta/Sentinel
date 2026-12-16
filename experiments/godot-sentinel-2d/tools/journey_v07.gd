extends SceneTree
## V0.7 complete journey, played through the game's own input paths (map clicks, place-panel buttons, keys, the local
## scene's movement input, the battle's orders). No placement, no staged state: the world runs at speed 4 and every
## step waits for the game to get there. It checks the journey as it goes and is also the footage recorder:
##   headless check:  godot --headless --fixed-fps 30 --path . --script res://tools/journey_v07.gd -- --seed=49
##   footage:         godot --fixed-fps 30 --write-movie out.avi --path . --script res://tools/journey_v07.gd -- --seed=49
## (--fixed-fps makes every frame the same length, so the run is the same each time.)

const Walker := preload("res://tools/location_walker.gd")
const READ := ["oxthraca-ruins.discovery.gate-stone", "oxthraca-ruins.discovery.cold-hearth",
	"oxthraca-ruins.discovery.chief-house"]

var gr: GameRoot
var _failed := 0
var _passed := 0
var _frame := 0
var _chapters := []


func _initialize() -> void:
	gr = load("res://scenes/main.tscn").instantiate()
	gr.save_path = "user://journey_v07_slot.save"
	gr.autosave_path = "user://journey_v07_auto.save"
	for p in [gr.save_path, gr.autosave_path, gr.autosave_path + ".bak", gr.save_path + ".bak"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	root.add_child(gr)
	_run.call_deferred()


func _check(name: String, ok: bool, detail := "") -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
	print("[%s] %s%s" % ["PASS" if ok else "FAIL", name, (" — " + detail) if detail != "" else ""])


func _chapter(name: String) -> void:
	_chapters.append([_frame, name])
	print("@%06d %5.1fs  %s" % [_frame, _frame / 30.0, name])


func _frames(n: int) -> void:
	for i in n:
		await process_frame
		_frame += 1


## Waits frame by frame until `cond` holds (or `cap` frames pass). Returns whether it held.
func _until(cond: Callable, cap: int) -> bool:
	for i in cap:
		if cond.call():
			return true
		await process_frame
		_frame += 1
	return cond.call()


func _key(k: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.pressed = true
	gr._unhandled_key_input(ev)


func _at(id: String) -> bool:
	var s: Dictionary = gr.state
	return s.company.path.is_empty() and Vision.company_pos(s).distance_to(gr.ctx.region.site_pos(id)) < 1.0 \
		and float(s.company.get("busy_until", 0.0)) <= float(s.hours)


## A left click on the place, as the player does it on the map.
func _travel(id: String) -> bool:
	gr._on_map_clicked(gr.ctx.region.site_pos(id), MOUSE_BUTTON_LEFT)
	return await _until(func(): return _at(id) or gr.state.encounter.pending != null, 30 * 240)


func _run() -> void:
	await _frames(20)
	var s: Dictionary = gr.state
	var ctx: SimContext = gr.ctx
	var seed := int(s.seed)
	var roster0: int = s.company.warriors.size()
	_chapter("1. Start: Viriato and the company (seed %d)" % seed)
	_check("The company starts with Viriato and its warriors", roster0 > 0
		and s.company.warriors.any(func(w): return w.archetype == "chefe" or str(w.name).begins_with("Viriato")), "%d warriors" % roster0)
	await _frames(45)
	_key(KEY_4)   # fastest map speed

	# ── 2-3. travel to a settlement, recruit and trade ───────────────────────────────────────────
	_chapter("2. Travel to the Vau")
	_check("The company walks to the Vau", await _travel("vau"))
	await _frames(30)
	_chapter("3. Recruit and buy food at the Vau")
	var silver0 := int(s.company.silver)
	var food0 := float(s.company.food)
	gr._on_command("act", ["vau", "recruit"])
	await _frames(40)
	_check("Volunteers join the company", s.company.warriors.size() > roster0, "%d -> %d" % [roster0, s.company.warriors.size()])
	gr._on_command("act", ["vau", "trade"])
	await _frames(40)
	_check("Food is bought with silver", float(s.company.food) > food0, "food %.0f -> %.0f" % [food0, s.company.food])

	# ── 4. a rumour about Oxthraca ───────────────────────────────────────────────────────────────
	_chapter("4. Ask the Vau for news: a rumour of Oxthraca")
	gr._on_command("act", ["vau", "ask"])
	await _frames(60)
	var heard: bool = s.intel.rumours.any(func(r): return r.kind == "site" and r.args.about == "oxthraca")
	_check("Asking the Vau brings a rumour of Oxthraca", heard and Exploration.status(s, "oxthraca") == "rumoured",
		Exploration.status(s, "oxthraca"))
	if not heard:
		return _finish()

	# ── 5. travel to Oxthraca and walk the ruins ────────────────────────────────────────────────
	_chapter("5. March to Oxthraca")
	var arrived: bool = await _travel("oxthraca")
	_check("The company reaches Oxthraca with no fight on the way", arrived and s.encounter.pending == null)
	if not arrived or s.encounter.pending != null:
		return _finish()
	await _frames(20)
	var acts: Array = Interactions.available(s, ctx, "oxthraca").filter(func(a): return a.id == "enter" and a.enabled)
	_check("Oxthraca is known on arrival and offers Enter", Exploration.knows(s, "oxthraca") and not acts.is_empty())
	_chapter("5b. Enter Oxthraca")
	var items0: int = s.company.items.size()
	var silver_before_ox := int(s.company.silver)
	gr._on_command("act", ["oxthraca", "enter"])
	await _frames(45)
	var scene = gr.place
	_check("Enter opens the ruins with the campaign's visit", scene is LocationScene2D
		and s.locations.pending != null and scene.visit_id == str(s.locations.pending.visit_id))
	if not (scene is LocationScene2D):
		return _finish()
	for id in READ:
		var d: Dictionary = scene.discoveries.filter(func(x): return x.id == id)[0]
		_chapter("5c. Walk to %s" % d.label)
		var reached: bool = await _walk(scene, d.px, func(): return scene.nearest_discovery().get("id", "") == id)
		var got: Dictionary = scene.try_interact()
		_check("Read %s" % d.label, reached and bool(got.get("new", false)), str(got))
		await _frames(75)   # the note card stays up
	_chapter("5d. Leave by the west track")
	var west: Dictionary = scene.map.exits.filter(func(e): return e.id == "west-track")[0]
	var out_ok: bool = await _walk(scene, west.center, func(): return scene.exit_under_player().get("id", "") == "west-track")
	scene.try_interact()
	_check("Leaving by the west track closes the visit", out_ok and scene.ended)
	_check("The visit is applied once with the read finds",
		s.locations.pending == null and s.locations.visited.oxthraca.taken == [0, 1, 5]
		and s.company.items.size() == items0 + 3 and int(s.company.silver) == silver_before_ox + 14,
		"taken %s items +%d silver +%d" % [s.locations.visited.oxthraca.taken, s.company.items.size() - items0,
		int(s.company.silver) - silver_before_ox])
	await _frames(90)

	# ── 6. back to the campaign ───────────────────────────────────────────────────────────────────
	_chapter("6. Back on the map")
	var ev := InputEventKey.new()
	ev.keycode = KEY_E
	ev.pressed = true
	scene._unhandled_input(ev)
	await _frames(90)
	_check("E returns to the map with the spoils ribbon", gr.place == null and gr.world.visible)

	# ── 7-9. a Roman force, the battle ──────────────────────────────────────────────────────────
	_chapter("7. Head home towards the Vau")
	await _travel("vau")
	var req: Variant = s.encounter.pending
	_check("A Roman force meets the company on the way", req != null)
	if req == null:
		return _finish()
	var ground := HybridCampaignAdapter.ground_of(req)
	_chapter("7b. Encounter: %s, ground %s" % [req.encounter_type, ground])
	_check("The encounter names its battlefield and it is playable", ground in ["o-vau", "mountain-pass"],
		str(req.get("battlefield", null)))
	await _frames(120)   # the card
	var ids_before: Array = s.company.warriors.map(func(w): return w.id)
	_chapter("8. Fight on %s" % ground)
	gr._on_command("fight_hybrid", [])
	await _frames(60)
	var b = gr.battle
	_check("Fight opens the V3 battle with the company", b is HybridMain
		and b.sim.fighters.filter(func(f): return f.side == "lus").size() == (req.sides[0].warriors as Array).size())
	if not (b is HybridMain):
		return _finish()
	b.hud.mode_chosen.emit(HybridSim.ControlMode.MODE_A_TACTICAL)   # the "Mode A" button
	await _frames(45)
	var sim: HybridSim = b.sim
	var all: Array = sim.lus_squads.duplicate()
	all.append(sim.hero_squad)
	sim.cmd_attack_area(all, sim.rom_squads[0].centroid())   # right-click attack on the nearest Romans
	var ended: bool = await _until(func(): return sim.ended, 30 * 300)
	_chapter("9. Battle over: %s" % str(sim.stats.get("verdict", "")))
	_check("The battle ends by itself", ended, "%s after %.0f s" % [str(sim.stats.get("verdict", "")), sim.sim_time])
	await _frames(150)   # the end card
	var eid := str(req.encounter_id)
	_check("The result is applied once under its receipt", s.encounter.pending == null and s.encounter.receipts.has(eid))
	var outcome := str(s.encounter.receipts.get(eid, {}).get("outcome", ""))
	b.hud.quit_requested.emit()   # "Return to the map"
	await _frames(90)

	# ── 10. the consequences ──────────────────────────────────────────────────────────────────
	_chapter("10. Consequences: %s" % outcome)
	_check("Back on the map, the battle closed", gr.battle == null and gr.world.visible)
	var ids_after: Array = s.company.warriors.map(func(w): return w.id)
	_check("The survivors are the same warriors (no new identities)", ids_after.all(func(i): return ids_before.has(i)),
		"%d -> %d warriors" % [ids_before.size(), ids_after.size()])
	var fallen := ids_before.filter(func(i): return not ids_after.has(i))
	_check("The fallen leave the roster and the chronicle names them",
		fallen.is_empty() or s.chronicle.any(func(c): return str(c.get("key", "")).contains("fell") or str(c.get("key", "")).contains("dead")),
		"%d fallen" % fallen.size())
	_key(KEY_TAB)
	await _frames(120)
	if s.encounter.pending != null:
		_check("A new encounter closes the company panel: one panel at a time",
			not gr.hud._roster.visible and gr.hud._card.visible)
	if gr.hud._roster.visible:
		_key(KEY_TAB)

	# ── 11. save, reload, continue ────────────────────────────────────────────────────────────
	_chapter("11. Save (F5), march on, load (F9), continue")
	_key(KEY_F5)
	await _frames(30)
	var saved := SaveGame.read(gr.save_path)
	_check("F5 writes the save", saved.ok)
	var digest := TestUtil.digest(saved.state) if saved.ok else ""
	if s.encounter.pending == null:
		gr._on_map_clicked(ctx.region.site_pos("vau"), MOUSE_BUTTON_LEFT)
	await _frames(60)
	_key(KEY_F9)
	# compared in the frame of the load: F9 does not pause, so a moving world ticks on afterwards
	_check("F9 brings back exactly the saved world", TestUtil.digest(gr.state) == digest)
	await _frames(10)
	s = gr.state
	_check("The reloaded save keeps Oxthraca's discoveries", LocationSceneAdapter.known(s, ctx, "oxthraca").size() == 3)
	_check("The reloaded save keeps the battle receipt", s.encounter.receipts.has(eid))
	var h := float(s.hours)
	if s.encounter.pending != null:
		var second: Dictionary = s.encounter.pending
		_chapter("11b. Another Roman force (%s): withdraw" % second.encounter_type)
		await _frames(90)
		gr._on_command("withdraw", [])   # the card's Withdraw button
		await _frames(45)
		var w := str(s.encounter.receipts.get(str(second.encounter_id), {}).get("outcome", ""))
		_check("Withdrawing closes the second encounter once, as a withdrawal",
			s.encounter.pending == null and s.encounter.receipts.has(str(second.encounter_id)), w)
		_check("The first battle is still applied once", s.encounter.receipts.keys().count(eid) == 1)
	_chapter("11c. March on")
	await _travel("vau")
	_check("The game continues after loading", float(gr.state.hours) > h, "%.1f h later" % (float(gr.state.hours) - h))
	await _frames(60)
	_finish()


## Holds the movement direction toward each tile of the route, one frame at a time, like a held key.
func _walk(scene, target: Vector2, reached: Callable) -> bool:
	for p: Vector2 in Walker.route(scene.map, scene.avatar.position, target):
		for i in 30 * 20:
			if reached.call():
				scene.clear_scripted_input()
				return true
			var to: Vector2 = p - scene.avatar.position
			if to.length() < 4.0:
				break
			scene.set_scripted_input(to.normalized())
			await process_frame
			_frame += 1
	scene.clear_scripted_input()
	return reached.call()


func _finish() -> void:
	print("\nCHAPTERS " + JSON.stringify(_chapters))
	print("=== JOURNEY V0.7: %d passed, %d failed (frames %d) ===" % [_passed, _failed, _frame])
	quit(1 if _failed > 0 else 0)
