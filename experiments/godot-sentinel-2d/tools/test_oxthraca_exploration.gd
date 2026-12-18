extends SceneTree
## Playable Oxthraca check: scene bootstrap, Viriato movement and collision, follow camera, all ten discovery
## interactions, persistence across visits, the three exits, the canonical exit result and determinism.
##   godot --headless --path . --script res://tools/test_oxthraca_exploration.gd
## It drives the real scene and the real controller; no mocks and no direct writes to campaign state.

const SCENARIO_PATH := "res://data/scenarios/oxthraca-o3.json"
const SCENE_PATH := "res://scenes/oxthraca_exploration.tscn"
const TEST_DIR := "user://oxthraca_test"
const STATE_A := "user://oxthraca_test/state_a.json"
const EXIT_A := "user://oxthraca_test/exit_a.json"
const STATE_B := "user://oxthraca_test/state_b.json"
const EXIT_B := "user://oxthraca_test/exit_b.json"
const STATE_C := "user://oxthraca_test/state_c.json"
const EXIT_C := "user://oxthraca_test/exit_c.json"
const STATE_D := "user://oxthraca_test/state_d.json"
const EXIT_D := "user://oxthraca_test/exit_d.json"
const STATE_D_ENTRY := "user://oxthraca_test/state_entry.json"
const EXIT_D_ENTRY := "user://oxthraca_test/exit_entry.json"
const FIXED_DT := 1.0 / 60.0

const ENTRY_DOC := "user://oxthraca_test/entry.json"

var _failed := 0
var _passed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(name: String, condition: bool, detail := "") -> void:
	if condition:
		_passed += 1
		print("[PASS] %s%s" % [name, (" — " + detail) if not detail.is_empty() else ""])
	else:
		_failed += 1
		print("[FAIL] %s%s" % [name, (" — " + detail) if not detail.is_empty() else ""])


func _run() -> void:
	_clean()
	var data := ScenarioMapLoader.load_file(SCENARIO_PATH)
	_check("Scenario export loads", not data.is_empty(), SCENARIO_PATH)
	if data.is_empty():
		_finish()
		return

	var doc := LocationSceneContract.entry(data, "visit-0001")
	_check("Scene contract is sentinel.location.scene/1",
		str(doc.get("contract", "")) == LocationSceneContract.ENTER and int(doc.get("contract_version", 0)) == 1)
	_check("Contract carries the campaign location id",
		str((doc.get("location", {}) as Dictionary).get("id", "")) == "oxthraca")
	_check("Contract carries the spawn",
		(doc.get("spawn", {}) as Dictionary).get("px", []) == (data.get("exploration", {}) as Dictionary).get("spawn"))
	_check("Contract carries all thirteen persistent discoveries",
		(doc.get("persistent_discoveries", []) as Array).size() == 13)
	_check("Contract carries the three exits", (doc.get("exits", []) as Array).size() == 3)
	_check("Contract names the campaign result", str((doc.get("return", {}) as Dictionary).get("contract", ""))
		== LocationSceneContract.EXIT)
	_check("Contract keeps persistence scoped to the campaign",
		str((doc.get("persistence", {}) as Dictionary).get("scope", "")) == "campaign")

	var map := EaglesRoadMap.new()
	ScenarioMapLoader.apply(map, data)
	var nav := Nav2D.new(map)
	var spawn := ScenarioMapLoader.vec2((data.get("exploration", {}) as Dictionary)["spawn"])
	var unreachable: Array[String] = []
	for d: Dictionary in data.get("discoveries", []):
		if not bool(nav.validate_destination(spawn, ScenarioMapLoader.vec2(d.px)).valid):
			unreachable.append(str(d.id))
	_check("Every discovery point is reachable on foot", unreachable.is_empty(), "; ".join(unreachable))
	var closed: Array[String] = []
	for e: Dictionary in data.get("exits", []):
		if not bool(nav.validate_destination(spawn, ScenarioMapLoader.vec2(e.center)).valid):
			closed.append(str(e.id))
	_check("Every exit is reachable on foot", closed.is_empty(), "; ".join(closed))
	_check("Export has no Roman column", (data.get("roman_column", []) as Array).is_empty())
	_check("Export has no preparation anchors", (data.get("prep_anchors", []) as Array).is_empty())
	_check("Export has no battle timer", int((data.get("battle", {}) as Dictionary).get("time_limit_s", 0)) == 0)

	# ── first visit ────────────────────────────────────────────────────────────────
	var scene = _new_scene(STATE_A, EXIT_A, "visit-0001")
	await process_frame
	_check("Playable scene builds map, renderer and camera",
		scene.map != null and scene.map_renderer != null and scene.cam != null)
	_check("Viriato is spawned at the authored point", scene.avatar != null
		and scene.avatar.position.distance_to(spawn) < 0.5, str(scene.avatar.position if scene.avatar else Vector2.ZERO))
	_check("Viriato uses the existing Vau figure",
		scene.avatar.sprite.texture == VauArt.sheet(32) and int(scene.avatar.sprite.get_meta("row")) == 0)
	_check("Viriato starts on the idle frame", scene.avatar.sprite.frame == int(scene.avatar.sprite.get_meta("row")) * 12
		+ VauArt.FRAME_IDLE)
	_check("The visit starts with no discovery read", scene.visit.total_found() == 0, "visit %d" % scene.visit.visit_count)
	_check("The HUD shows the discovery count", scene.hud.counter.text.contains("0 / 13"), scene.hud.counter.text)
	_check("The scene has no battle simulation", scene.get("sim") == null)
	var timers = scene.find_children("*", "Timer", true, false)
	_check("The scene has no battle timer node", timers.is_empty())

	var camera_before: Vector2 = scene.cam.position
	var start_y = scene.avatar.position.y
	_advance(scene, 0.6, Vector2.UP)
	_check("WASD-style input moves Viriato north", scene.avatar.position.y < start_y - 24.0,
		"moved %.1f px" % (start_y - scene.avatar.position.y))
	_check("Movement stays on passable ground", scene.map.passable(scene.avatar.position))
	_check("The camera follows Viriato", scene.cam.position.y < camera_before.y - 12.0,
		"camera moved %.1f px" % (camera_before.y - scene.cam.position.y))
	_check("The walk cycle animates", scene.avatar.sprite.frame != int(scene.avatar.sprite.get_meta("row")) * 12 + VauArt.FRAME_IDLE)
	_advance(scene, 0.2, Vector2.ZERO)
	_check("Viriato returns to the idle frame", scene.avatar.sprite.frame == int(scene.avatar.sprite.get_meta("row")) * 12
		+ VauArt.FRAME_IDLE)

	var wall := _find_wall(map)
	if wall.x < 0:
		_check("Blocked ground exists for the collision check", false)
	else:
		var below: Vector2 = map.tile_to_world(wall.x, wall.y + 3)
		scene.avatar.place_at(below)
		_advance(scene, 1.2, Vector2.UP)
		_check("Collision stops Viriato at blocked ground", scene.map.passable(scene.avatar.position)
			and scene.avatar.position.y > float(wall.y * EaglesRoadMap.TILE) + 18.0,
			"tile %s, feet y %.1f" % [str(wall), scene.avatar.position.y])

	# ── discovery context and persistence ─────────────────────────────────────────
	var gate := _find_discovery(scene, "oxthraca-ruins.discovery.gate-stone")
	_check("Gate stone discovery is in the export", not gate.is_empty())
	_stand_near(scene, gate.px)
	scene.advance(FIXED_DT)
	_check("Approaching the gate stone raises a contextual prompt",
		scene.current_prompt().contains("Gate stone"), scene.current_prompt())
	var first = scene.try_interact()
	_check("E reads the discovery and reports it once", bool(first.get("new", false))
		and str(first.get("id", "")) == str(gate.id), str(first))
	_check("Discovery state is written at once", FileAccess.file_exists(STATE_A))
	_check("The state file names the discovery", _file_text(STATE_A).contains(str(gate.id)))
	_check("The HUD counts the discovery", scene.hud.counter.text.contains("1 / 13"), scene.hud.counter.text)
	_check("The note card shows the authored note",
		scene.hud.note_panel.visible and scene.hud.note_text.text == str(gate.note))
	var again = scene.try_interact()
	_check("Reading the same place again is not a new discovery", not bool(again.get("new", true)))
	_check("The visit still holds one discovery", scene.visit.discovered_this_visit().size() == 1)

	scene.queue_free()
	await process_frame
	var second = _new_scene(STATE_A, STATE_A.replace("state_a", "exit_second"), "visit-0002")
	await process_frame
	_check("A second visit loads the first visit's discoveries", second.visit.total_found() == 1
		and second.visit.is_discovered(str(gate.id)))
	_check("The second visit starts with nothing new read", second.visit.discovered_this_visit().is_empty()
		and second.visit.visit_count == 2, "visit %d" % second.visit.visit_count)
	_check("The HUD remembers the earlier discovery", second.hud.counter.text.contains("1 / 13"),
		second.hud.counter.text)
	_stand_near(second, gate.px)
	second.advance(FIXED_DT)
	_check("A read place is labelled in the prompt", second.current_prompt().contains("read before"),
		second.current_prompt())
	var repeated = second.try_interact()
	_check("Re-reading a known place changes no state", not bool(repeated.get("new", true))
		and second.visit.total_found() == 1)

	second.queue_free()
	await process_frame
	# Use the same state file for the rest of the first-visit flow.
	var third = _new_scene(STATE_A, EXIT_A, "visit-0001")
	await process_frame
	_check("Resuming keeps the discovery count", third.visit.total_found() == 1)
	for exit_id in ["west-track", "east-track", "hidden-cleft"]:
		var zone := _exit(third.map, exit_id)
		var reached := _stand_in_exit(third, zone)
		third.advance(FIXED_DT)
		_check("The %s exit is usable" % exit_id, reached and third.current_prompt().contains("Leave by"),
			third.current_prompt())

	# ── read every remaining discovery ────────────────────────────────────────────
	var unread := 0
	for d: Dictionary in third.discoveries:
		if third.visit.is_discovered(str(d.id)):
			continue
		unread += 1
		var reached := _stand_near(third, d.px)
		third.advance(FIXED_DT)
		var got = third.try_interact()
		if not reached or not bool(got.get("new", false)) or str(got.get("id", "")) != str(d.id):
			_check("Read the remaining discovery '%s'" % str(d.label), false, str(got))
	_check("All thirteen persistent discoveries can be read", third.visit.total_found() == 13
		and unread == 12, "read %d, new attempts %d" % [third.visit.total_found(), unread])
	var ids = third.visit.discovered_this_visit()
	_check("This visit reports its twelve new discoveries", ids.size() == 12, "%d ids" % ids.size())
	var finds = third.visit.find_indexes(third.discoveries)
	_check("New discoveries map to their authored find indexes",
		finds == [0, 1, 2, 3, 4, 6, 7, 8, 9, 10, 11, 12], str(finds))

	# ── exit and canonical result ─────────────────────────────────────────────────
	var west := _exit(third.map, "west-track")
	_stand_in_exit(third, west)
	third.advance(FIXED_DT)
	_check("An exit zone raises its own prompt", third.current_prompt().contains("Leave by the west track"),
		third.current_prompt())
	var result = third.leave("west-track", 1.5)
	_check("The exit returns sentinel.location.exit/1",
		str(result.get("contract", "")) == LocationSceneContract.EXIT and int(result.get("contract_version", 0)) == 1)
	_check("The exit echoes the campaign visit id", str(result.get("visit_id", "")) == "visit-0001")
	_check("The exit names the authored exit", str((result.get("provider", {}) as Dictionary).get("exit", "")) == "west-track")
	_check("The exit grants no loot", (result.get("taken", ["x"]) as Array).is_empty()
		and (result.get("hurt", ["x"]) as Array).is_empty())
	_check("The exit reports the visit time", is_equal_approx(float(result.get("hours", -1.0)), 1.5))
	var provider: Dictionary = result.get("provider", {})
	_check("The exit reports the new discoveries as metadata", (provider.get("discovered", []) as Array).size() == 12
		and (provider.get("discovered_finds", []) as Array) == finds)
	_check("The exit result is written for the campaign", FileAccess.file_exists(EXIT_A))
	var written: Variant = JSON.parse_string(_file_text(EXIT_A))
	var written_doc: Dictionary = written if typeof(written) == TYPE_DICTIONARY else {}
	var written_provider: Dictionary = written_doc.get("provider", {})
	_check("The written result matches the returned result", str(written_doc.get("visit_id", "")) == "visit-0001"
		and (written_provider.get("discovered", []) as Array).size() == 12)
	_check("The end card closes the visit", third.ended and third.hud.end_layer.visible
		and third.hud.end_lines.text.contains("Discoveries this visit: 12"))
	var frozen = third.avatar.position
	third.set_scripted_input(Vector2.UP)
	third.advance(1.0)
	_check("Input is ignored after the exit", third.avatar.position == frozen)

	var pending := {"visit_id": "visit-0001", "offers": [], "limits": {"max_hours": 4.0}}
	var fake_campaign := {"locations": {"pending": pending, "receipts": {}}, "company": {"warriors": []}}
	_check("The result passes the campaign's own validator", Locations.validate(fake_campaign, result) == "",
		Locations.validate(fake_campaign, result))
	third.queue_free()
	await process_frame

	# ── determinism ───────────────────────────────────────────────────────────────
	var run_one: Dictionary = await _scripted_visit(STATE_B, EXIT_B, "visit-0101")
	var run_two: Dictionary = await _scripted_visit(STATE_C, EXIT_C, "visit-0101")
	_check("The same inputs produce the same discovery file", str(run_one.state) == str(run_two.state))
	_check("The same inputs produce the same exit result", str(run_one.result) == str(run_two.result))
	_check("The deterministic run reads the same finds", str(run_one.ids) == str(run_two.ids)
		and (run_one.ids as Array).size() == 3, str(run_one.ids))

	# ── a fresh visit leaves no trace of the old one ───────────────────────────────
	var fresh = _new_scene(STATE_D, EXIT_D, "visit-0201")
	await process_frame
	_check("A new persistence file starts empty", fresh.visit.total_found() == 0 and fresh.visit.visit_count == 1)
	fresh.queue_free()
	await process_frame

	# ── a campaign-supplied entry document is honoured ────────────────────────────
	var supplied := LocationSceneContract.entry(data, "visit-0401", "campaign-147")
	var entry_file := FileAccess.open(ENTRY_DOC, FileAccess.WRITE)
	entry_file.store_string(JSON.stringify(supplied))
	entry_file.close()
	var handed = _new_scene(STATE_D_ENTRY, EXIT_D_ENTRY, "ignored", ENTRY_DOC)
	await process_frame
	_check("A supplied entry document overrides the export visit id", str(handed.entry.get("entry", {}).get("visit_id", "")) == "visit-0401"
		and handed.visit_id == "visit-0401")
	_check("A supplied entry document keeps the campaign id", str(handed.entry.get("entry", {}).get("campaign_id", "")) == "campaign-147")
	_check("A supplied entry document places Viriato at its spawn", handed.avatar.position.distance_to(spawn) < 0.5)
	_check("A supplied entry document loads its discoveries", handed.discoveries.size() == 13)
	handed.queue_free()
	await process_frame

	_clean()
	_finish()


func _new_scene(state: String, exit_doc: String, vid: String, entry_doc := ""):
	var packed: PackedScene = load(SCENE_PATH)
	var scene = packed.instantiate()
	scene.set("state_path", state)
	scene.set("exit_path", exit_doc)
	scene.set("visit_id", vid)
	if not entry_doc.is_empty():
		scene.set("entry_path", entry_doc)
	root.add_child(scene)
	scene.set_process(false)
	return scene


func _advance(scene, seconds: float, direction: Vector2) -> void:
	scene.set_scripted_input(direction)
	var steps := int(ceil(seconds / FIXED_DT))
	for i in steps:
		scene.advance(FIXED_DT)
	scene.clear_scripted_input()


## Places Viriato at the first walkable point near `point`. Returns false when the ring is blocked.
func _stand_near(scene, point: Vector2) -> bool:
	for radius: float in [0.0, 6.0, 10.0, 14.0, 20.0, 26.0, 30.0]:
		for k in 16:
			var candidate: Vector2 = point + Vector2.from_angle(float(k) * TAU / 16.0) * radius
			if scene.avatar.place_at(candidate):
				return true
	return false


func _stand_in_exit(scene, exit: Dictionary) -> bool:
	var centre: Vector2 = exit.center
	for radius: float in [0.0, 6.0, 12.0, 20.0, 30.0]:
		for k in 16:
			var candidate: Vector2 = centre + Vector2.from_angle(float(k) * TAU / 16.0) * radius
			if (exit.rect as Rect2).has_point(candidate) and scene.avatar.place_at(candidate):
				return true
	return false


func _find_discovery(scene, id: String) -> Dictionary:
	for d: Dictionary in scene.discoveries:
		if str(d.id) == id:
			return d
	return {}


func _exit(map: EaglesRoadMap, id: String) -> Dictionary:
	for e: Dictionary in map.exits:
		if str(e.id) == id:
			return e
	return {}


## A blocked tile with open ground three tiles south of it: a wall the figure can walk into.
func _find_wall(map: EaglesRoadMap) -> Vector2i:
	for y in range(2, map.height_tiles - 4):
		for x in range(2, map.width_tiles - 2):
			if map.cost[map.idx(x, y)] > 0.0:
				continue
			if map.passable_tile(x, y + 1) and map.passable_tile(x, y + 2) and map.passable_tile(x, y + 3):
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func _scripted_visit(state: String, exit_doc: String, vid: String) -> Dictionary:
	var scene = _new_scene(state, exit_doc, vid)
	await process_frame
	for id in ["oxthraca-ruins.discovery.gate-stone", "oxthraca-ruins.discovery.cold-hearth",
			"oxthraca-ruins.discovery.old-granary"]:
		var d := _find_discovery(scene, id)
		_stand_near(scene, d.px)
		scene.advance(FIXED_DT)
		scene.try_interact()
	var result = scene.leave("east-track", 0.0)
	var out := {
		"state": scene.visit.state_bytes(),
		"result": JSON.stringify(result),
		"ids": (result.get("provider", {}) as Dictionary).get("discovered", []),
	}
	scene.queue_free()
	await process_frame
	return out


func _file_text(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	return FileAccess.get_file_as_string(path)


func _clean() -> void:
	for path: String in [STATE_A, EXIT_A, STATE_B, EXIT_B, STATE_C, EXIT_C, STATE_D, EXIT_D, STATE_D_ENTRY,
			EXIT_D_ENTRY, ENTRY_DOC]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		var stray := path.replace("state_a", "exit_second")
		if FileAccess.file_exists(stray):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(stray))


func _finish() -> void:
	print("\n%d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)

