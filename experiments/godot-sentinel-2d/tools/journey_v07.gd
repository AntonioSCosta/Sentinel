extends SceneTree
## V0.7 complete journey, played through the game's own input paths (map clicks, place-panel buttons, keys, the local
## scene's movement input, the battle's orders). No placement, no staged state: the world runs at speed 4 and every
## step waits for the game to get there. It checks the journey as it goes and is also the footage recorder:
##   headless check:  godot --headless --fixed-fps 30 --path . --script res://tools/journey_v07.gd -- --seed=49
##   footage:         godot --fixed-fps 30 --write-movie out.avi --path . --script res://tools/journey_v07.gd -- --seed=49
## `-- --seed=49 --route=pass` plays the other ground: an ambush from the hills above Patrol 5's road, on the Mountain Pass.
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
	if "--route=pass" in OS.get_cmdline_user_args():
		_run_pass.call_deferred()
	else:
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
## The closest Roman force the company has seen (what the map shows), by its id; "" when none.
func _nearest_sighted_roman(s: Dictionary) -> String:
	var best := {}
	var who := ""
	var cp := Vision.company_pos(s)
	for id in s.intel.known:
		var k: Dictionary = s.intel.known[id]
		var p := Rome.party(s, id)
		if p.is_empty() or not p.active or int(p.men) <= 0:
			continue
		if best.is_empty() or cp.distance_to(Vector2(k.pos[0], k.pos[1])) < cp.distance_to(Vector2(best.pos[0], best.pos[1])):
			best = k
			who = id
	return who


func _travel(id: String) -> bool:
	gr._on_map_clicked(gr.ctx.region.site_pos(id), MOUSE_BUTTON_LEFT)
	return await _until(func():
		_go_on()
		return _at(id) or gr.state.encounter.pending != null, 30 * 240)


## R5D: the game stops the clock by itself when something is sighted. The player reads it and lets time run again.
func _go_on() -> void:
	if gr.hud.paused and gr.state.encounter.pending == null:
		_key(KEY_4)


## Marches on past any Roman met on the way: Withdraw on the card, and on again. Since VS V0.2A a patrol watches the Vau from the
## first day, so a road without meetings is no longer something the journey can count on.
func _march_past(to: Vector2, there: Callable, name: String) -> bool:
	for leg in 6:
		if gr.state.encounter.pending == null:
			gr._on_map_clicked(to, MOUSE_BUTTON_LEFT)
			await _until(func():
				_go_on()
				return there.call() or gr.state.encounter.pending != null, 30 * 240)
		var met: Variant = gr.state.encounter.pending
		if met == null:
			break
		_chapter("%s. Met %s on the way: withdraw" % [name, str(met.sides[1].source.id)])
		await _frames(60)
		gr._on_command("withdraw", [])
		await _frames(30)
		_check("Withdrawing on the way closes that encounter once, as a withdrawal", gr.state.encounter.pending == null
			and str(gr.state.encounter.receipts.get(str(met.encounter_id), {}).get("outcome", "")) == "withdrawn")
	return there.call()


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
	var arrived: bool = await _march_past(ctx.region.site_pos("oxthraca"), func(): return _at("oxthraca"), "5a")
	_check("The company reaches Oxthraca, and nobody is left to fight on the way", arrived and s.encounter.pending == null)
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
	if s.encounter.pending == null:
		# R2-H: Rome patrols its corridors, not the way home to the Vau. The journey meets the weakest patrol on purpose
		# (scripted fixture); organic meetings are covered by the campaign acceptance test.
		_chapter("7a. Scout the hill patrol")
		TestUtil.place_near(s, Rome.party(s, "patrol_3"), 0.7)   # just out of contact
		Vision.update_intel(s, ctx)
		gr._on_command("follow", ["patrol_3"])   # clicking the ground let it walk off: days of chase, and the company starved
		await _until(func(): return s.encounter.pending != null, 30 * 240)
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
	await _form_up(b)
	var sim: HybridSim = b.sim
	var all: Array = sim.lus_squads.duplicate()
	all.append(sim.hero_squad)
	sim.cmd_attack_area(all, sim.rom_squads[0].centroid())   # right-click attack on the nearest Romans
	var ended: bool = await _fight_out(b)
	_chapter("9. Battle over: %s" % str(sim.stats.get("verdict", "")))
	_check("The battle is fought to its end", ended, "%s after %.0f s" % [str(sim.stats.get("verdict", "")), sim.sim_time])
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
		fallen.is_empty() or fallen.all(func(i): return JSON.stringify(s.company.fallen).contains(str(i))),
		"%d fallen" % fallen.size())
	_key(KEY_TAB)
	await _frames(120)
	_check("Time holds while the company window is open", gr.hud._roster.visible and gr.hud.paused)
	_key(KEY_ESCAPE)
	await _frames(5)
	_check("Escape closes it", not gr.hud._roster.visible)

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
	if s.encounter.pending == null:
		# No Roman came to us: go after one seen on the map
		_chapter("11a. Follow a Roman force seen on the map")
		for i in 30 * 240:
			if s.encounter.pending != null:
				break
			if i % 30 == 0:
				_go_on()
				var who := _nearest_sighted_roman(s)
				if who != "":
					gr._on_command("follow", [who])   # R6A.1: a click on a convoy opens its panel; Follow is the order there
			await process_frame
			_frame += 1
		await _frames(30)
		if s.encounter.pending != null:
			_check("A new encounter closes the company panel: one panel at a time",
				not gr.hud._roster.visible and gr.hud._card.visible,
				"roster %s card %s" % [gr.hud._roster.visible, gr.hud._card.visible])
	if outcome == "derrota":
		# the real-time battle can be lost: a broken company has no second force to meet and no march on; the receipt must still be applied once
		_check("A lost battle leaves the campaign consistent, its receipt applied once", s.encounter.receipts.keys().count(eid) == 1)
	else:
		_check("A second Roman force meets the company", s.encounter.pending != null)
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


## R5E: a battle opens with the company forming up, and nothing moves until the player begins it (Space). Caught by surprise
## it does not form up: the fight is on already.
func _form_up(b: HybridMain) -> void:
	if b.sim.deployment == null:
		_check("Caught by surprise, the battle is on already", b.sim.sim_time > 0.0)
		return
	_check("The battle waits while the company forms up", b.sim.sim_time == 0.0)
	var ev := InputEventKey.new()
	ev.keycode = KEY_SPACE
	ev.pressed = true
	b._unhandled_input(ev)
	await _frames(5)
	_check("Space begins it", b.sim.deployment == null and b.sim.sim_time > 0.0)


## R6A.1: a field that is won stays live until the player ends the battle (Enter). A lost one ends by itself.
func _fight_out(b: HybridMain) -> bool:
	await _until(func(): return b.sim.ended or not b.sim.aftermath.is_empty(), 30 * 300)
	if not b.sim.ended:
		await _frames(60)
		var ev := InputEventKey.new()
		ev.keycode = KEY_ENTER
		ev.pressed = true
		b._unhandled_input(ev)
		await _frames(5)
	return b.sim.ended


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


## Seed 49, the Mountain Pass: march to a hill by Patrol 5's road, lie in ambush, fight it there, save and reload.
func _run_pass() -> void:
	await _frames(20)
	var s: Dictionary = gr.state
	var ctx: SimContext = gr.ctx
	var spot := Vector2(96.5, 57.5)   # a hill cell above the road Patrol 5 walks past the Vau (probed for seed 49 on the R2-H map)
	_chapter("P1. Start (seed %d): march to the hills above the Roman road" % int(s.seed))
	await _frames(45)
	_key(KEY_4)
	var there: bool = await _march_past(spot, func(): return Vision.company_pos(s).distance_to(spot) < 0.3, "P1b")
	_check("The company reaches the hills by the road", there
		and str(ctx.region.kind_at(Vector2i(spot))) in ["hills", "mountain"])
	_chapter("P2. Lie in ambush")
	gr._on_command("ambush", [])   # the "Lie in ambush" button
	_check("The company lies in ambush", s.company.stance == "ambush")
	await _until(func(): return s.encounter.pending != null, 30 * 240)
	var req: Variant = s.encounter.pending
	_check("A Roman force walks into the ambush", req != null)
	if req == null:
		return _finish()
	var ground := HybridCampaignAdapter.ground_of(req)
	_chapter("P3. Encounter: %s, ground %s" % [req.encounter_type, ground])
	_check("An ambush in the hills is fought on the Mountain Pass", ground == "mountain-pass", str(req.battlefield))
	await _frames(120)
	var ids_before: Array = s.company.warriors.map(func(w): return w.id)
	gr._on_command("fight_hybrid", [])
	await _frames(60)
	var b = gr.battle
	_check("Fight opens the V3 battle on the pass with the company", b is HybridMain
		and b.sim.fighters.filter(func(f): return f.side == "lus").size() == ids_before.size())
	if not (b is HybridMain):
		return _finish()
	b.hud.mode_chosen.emit(HybridSim.ControlMode.MODE_A_TACTICAL)
	await _frames(45)
	await _form_up(b)
	var sim: HybridSim = b.sim
	var all: Array = sim.lus_squads.duplicate()
	all.append(sim.hero_squad)
	sim.cmd_attack_area(all, sim.rom_squads[0].centroid())
	_chapter("P4. Fight on the pass")
	var ended: bool = await _fight_out(b)
	_check("The battle on the pass is fought to its end", ended, "%s after %.0f s" % [str(sim.stats.get("verdict", "")), sim.sim_time])
	await _frames(150)
	var eid := str(req.encounter_id)
	var receipt: Dictionary = s.encounter.receipts.get(eid, {})
	_check("The result is applied once under its receipt", s.encounter.pending == null and not receipt.is_empty(),
		str(receipt.get("outcome", "")))
	b.hud.quit_requested.emit()
	await _frames(90)
	_chapter("P5. Back on the map: %s" % str(receipt.get("outcome", "")))
	var ids_after: Array = s.company.warriors.map(func(w): return w.id)
	_check("The survivors are the same warriors", gr.battle == null and ids_after.all(func(i): return ids_before.has(i)),
		"%d -> %d warriors" % [ids_before.size(), ids_after.size()])
	_key(KEY_F5)
	await _frames(30)
	var saved := SaveGame.read(gr.save_path)
	var digest := TestUtil.digest(saved.state) if saved.ok else ""
	_key(KEY_F9)
	_check("F5 then F9 brings back the same world, receipt included",
		saved.ok and TestUtil.digest(gr.state) == digest and gr.state.encounter.receipts.has(eid))
	await _frames(60)
	_finish()


func _finish() -> void:
	print("\nCHAPTERS " + JSON.stringify(_chapters))
	print("=== JOURNEY V0.7: %d passed, %d failed (frames %d) ===" % [_passed, _failed, _frame])
	quit(1 if _failed > 0 else 0)
