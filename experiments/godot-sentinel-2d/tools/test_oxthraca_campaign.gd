extends SceneTree
## V0.7 P2 integration: the real GameRoot opens the playable Oxthraca scene from the place panel's Enter, the player
## reads a discovery and leaves by an exit, the campaign applies the result once and returns to the map; a second visit
## remembers the discovery from the campaign state; the standalone scene's file is neither read nor written; a visit
## frozen in a save resumes in the scene.
##   godot --headless --path . --script res://tools/test_oxthraca_campaign.gd

const STANDALONE_STATE := "user://oxthraca/visit_state.json"
const STANDALONE_EXIT := "user://oxthraca/exit_result.json"
const DT := 1.0 / 60.0
const Walker := preload("res://tools/location_walker.gd")
const HEARTH := "oxthraca-ruins.discovery.cold-hearth"

var _failed := 0
var _passed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(name: String, ok: bool, detail := "") -> void:
	if ok:
		_passed += 1
		print("[PASS] ", name, (" — " + detail) if detail != "" else "")
	else:
		_failed += 1
		print("[FAIL] ", name, (" — " + detail) if detail != "" else "")


func _run() -> void:
	# A standalone session left its own discoveries behind: the campaign must not see or touch them.
	var planted := JSON.stringify({"format": LocationVisitState.FORMAT, "location": "oxthraca", "visit_count": 7,
		"discovered": ["oxthraca-ruins.discovery.chief-house", "oxthraca-ruins.discovery.forge"]}, "\t")
	_write(STANDALONE_STATE, planted)
	if FileAccess.file_exists(STANDALONE_EXIT):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(STANDALONE_EXIT))

	var gr := GameRoot.new()
	gr.save_path = "user://v07_test_slot.save"
	gr.autosave_path = "user://v07_test_auto.save"
	root.add_child(gr)
	await process_frame
	var ctx: SimContext = gr.ctx
	var s := WorldGen.new_campaign(147, ctx)
	Exploration.reveal(s, ctx, "oxthraca", "seen")
	var at := ctx.region.site_pos("oxthraca")
	s.company.pos = [at.x, at.y]
	gr._start(s)
	await process_frame
	var items: int = s.company.items.size()

	# ── Enter from the place panel ────────────────────────────────────────────────────────────
	var acts: Array = Interactions.available(s, ctx, "oxthraca").map(func(a): return a.id)
	_check("The place panel offers Enter at Oxthraca", acts.has("enter") and not acts.has("investigate"), str(acts))
	gr._on_command("act", ["oxthraca", "enter"])
	await process_frame
	var scene = gr.place
	_check("Enter opens the playable scene", scene is LocationScene2D)
	if not (scene is LocationScene2D):
		return _finish()
	scene.set_process(false)
	_check("The map and its HUD are hidden while the band walks the ruins", not gr.world.visible and not gr.hud_layer.visible)
	_check("The visit is frozen in the campaign under its real id",
		s.locations.pending != null and scene.visit_id == str(s.locations.pending.visit_id), scene.visit_id)
	var h := float(s.hours)
	for i in 30:
		await process_frame
	_check("World time stands still during the visit", float(s.hours) == h)
	_check("The standalone discoveries are not read", scene.visit.total_found() == 0, str(scene.visit.total_found()))
	_check("The scene is titled with the campaign's name for the place", scene.hud.title.text == "OXTHRACA", scene.hud.title.text)

	# ── read a discovery, leave by an exit ─────────────────────────────────────────────────
	var hearth := _discovery(scene, HEARTH)
	_check("Viriato reaches the cold hearth", _walk_to(scene, hearth.px, HEARTH), str(scene.avatar.position))
	var got: Dictionary = scene.try_interact()
	_check("E reads the cold hearth", bool(got.get("new", false)) and got.get("id") == HEARTH, str(got))
	for code in [KEY_TAB, KEY_ESCAPE, KEY_TAB, KEY_E]:     # R6A.1: asked, stayed; asked again, and something else was done instead
		_press(scene, code)
	_check("Tab asks before leaving; Escape, or doing anything else, stays", not scene.ended and not scene._asking)
	var exit := _exit(scene, "south-track")
	_check("Viriato reaches the south track", _walk_to(scene, exit.center, "south-track"), str(scene.avatar.position))
	scene.advance(DT)
	got = scene.try_interact()
	_check("E at the exit closes the visit", scene.ended)
	_check("The result is applied once under the visit receipt",
		s.locations.pending == null and s.locations.receipts.size() == 1, str(s.locations.receipts.keys()))
	_check("The read discovery became its find (falcata, caetra, lanca)",
		s.locations.visited.oxthraca.taken == [0] and s.company.items.size() == items + 3,
		"taken %s, items +%d" % [s.locations.visited.oxthraca.taken, s.company.items.size() - items])
	_check("The receipt names the local scene, not the abstract resolver",
		str(s.locations.receipts.values()[0].provider.id) == "oxthraca_local_scene"
		and not bool(s.locations.receipts.values()[0].provider.is_abstract))
	var auto := SaveGame.read(gr.autosave_path)
	_check("The autosave holds the applied visit",
		auto.ok and auto.state.locations.visited.get("oxthraca", {}).get("taken", []) == [0],
		"ok %s, %s" % [auto.ok, auto.get("state", {}).get("locations", {}).get("visited", {}).get("oxthraca", auto.get("why"))])

	# ── back to the map ────────────────────────────────────────────────────────────────────
	_press(scene, KEY_E)
	await process_frame
	await process_frame
	_check("E on the end card returns to the map", gr.place == null and gr.world.visible and gr.hud_layer.visible)

	# ── second visit remembers, from the campaign state ───────────────────────────────────
	s.hours = float(s.company.busy_until)
	gr._on_command("act", ["oxthraca", "enter"])
	await process_frame
	scene = gr.place
	_check("A second visit opens", scene is LocationScene2D)
	if scene is LocationScene2D:
		scene.set_process(false)
		_check("It remembers the cold hearth from the save, and only it",
			scene.visit.total_found() == 1 and scene.visit.is_discovered(HEARTH), str(scene.visit.discovered))
		_walk_to(scene, hearth.px, HEARTH)
		got = scene.try_interact()
		_check("Re-reading it is not new", not bool(got.get("new", true)))
		_walk_to(scene, _exit(scene, "west-track").center, "west-track")
		scene.advance(DT)
		scene.try_interact()
		_check("Leaving takes nothing more", s.locations.visited.oxthraca.taken == [0]
			and s.company.items.size() == items + 3 and s.locations.receipts.size() == 2)
		_press(scene, KEY_E)
		await process_frame

	# ── no file of the standalone scene was touched ──────────────────────────────────────
	_check("The standalone discovery file is untouched", FileAccess.get_file_as_string(STANDALONE_STATE) == planted)
	_check("No standalone exit file was written", not FileAccess.file_exists(STANDALONE_EXIT))

	# ── a visit frozen in a save resumes in the scene ────────────────────────────────────
	s.hours = float(s.company.busy_until)
	Commands.visit(s, ctx, "oxthraca")
	var frozen := SaveGame.deserialize(SaveGame.serialize(s))
	gr._start(frozen.state)
	await process_frame
	await process_frame
	_check("Loading a save with a visit under way reopens the scene",
		gr.place is LocationScene2D and gr.place.visit_id == str(frozen.state.locations.pending.visit_id))
	gr.queue_free()
	await process_frame
	for path in [STANDALONE_STATE, "user://v07_test_slot.save", "user://v07_test_auto.save"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_finish()


## Walks with the scene's own movement input (LocationWalker); true once `id` (a discovery or an exit) is in reach.
func _walk_to(scene, target: Vector2, id: String) -> bool:
	return Walker.walk(scene, target,
		func(): return scene.nearest_discovery().get("id", "") == id or scene.exit_under_player().get("id", "") == id)


func _discovery(scene, id: String) -> Dictionary:
	for d: Dictionary in scene.discoveries:
		if str(d.id) == id:
			return d
	return {}


func _exit(scene, id: String) -> Dictionary:
	for e: Dictionary in scene.map.exits:
		if str(e.id) == id:
			return e
	return {}


func _press(scene, key: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = key
	ev.pressed = true
	scene._unhandled_input(ev)


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _finish() -> void:
	print("\n=== OXTHRACA IN THE CAMPAIGN: %d passed, %d failed ===" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)

