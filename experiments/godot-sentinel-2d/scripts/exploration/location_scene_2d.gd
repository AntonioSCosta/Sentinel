class_name LocationScene2D
extends Node2D
## A playable location visit over the existing tactical map, renderer, Vau figures and camera. One export, one scene:
## Viriato walks the place, reads its persistent discoveries and leaves by an authored exit. It adds no battle timer,
## no Roman column, no loot and no second campaign system. Reuse it for a village, a sanctuary or another ruin by
## pointing `scenario_path` at an exploration export and setting the persistence paths.
##
## Campaign handoff: contracts/location_scene.v1.md. The exit result is a valid `sentinel.location.exit` v1 document.

signal visit_finished(result)
## Campaign only: the player closed the end card and wants the map back.
signal returned

const INTERACT_RADIUS := 32.0

@export var scenario_path := "res://data/scenarios/oxthraca-ruins.json"
## Optional `sentinel.location.scene` entry document. When set, its visit id, spawn and discovery list win over the
## export, so a campaign adapter can hand the scene a frozen request. Exits still come from the export.
@export var entry_path := ""
@export var state_path := "user://oxthraca/visit_state.json"
@export var exit_path := "user://oxthraca/exit_result.json"
@export var visit_id := "visit-standalone"
@export var location_title := "OXTHRACA"
@export var location_subtitle := "A ruined Lusitanian settlement"
@export var location_note := "Abandoned before the campaign. The reconstruction is speculative."
@export var max_hours := 4.0
## Set by the campaign before the scene enters the tree (V0.7): the entry document, the discovery ids the campaign save
## says were already read, and no files. Empty paths keep the scene off the disk, so nothing leaks between campaigns.
var campaign_entry: Dictionary = {}
var known_discoveries: Array = []

var data: Dictionary = {}
var map: EaglesRoadMap
var map_renderer: MapRenderer2D
var cam: TacticalCamera2D
var avatar: ExplorationAvatar2D
var hud: LocationHud
var visit: LocationVisitState
var entry: Dictionary = {}
var discoveries: Array = []
var exit_result: Dictionary = {}
var last_interaction: Dictionary = {}
var elapsed := 0.0
var ended := false
var use_scripted_input := false
var scripted_input := Vector2.ZERO
var scripted_run := false

var _near: Dictionary = {}
var _prompt_text := ""
var _asking := false            ## asked whether to go


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.075, 0.082, 0.072))
	data = ScenarioMapLoader.load_file(scenario_path)
	if data.is_empty():
		push_error("Location scene found no export at %s" % scenario_path)
		return
	map = EaglesRoadMap.new()
	var report := ScenarioMapLoader.apply(map, data)
	if not bool(report.get("ok", false)):
		push_error("Location scene refused the export: %s" % str(report.get("errors", [])))
		return

	map_renderer = MapRenderer2D.new()
	map_renderer.name = "MapRenderer2D"
	add_child(map_renderer)
	map_renderer.setup(map)
	map_renderer.set_sky(VauArt.SKY_RAIN)

	var exploration: Dictionary = data.get("exploration", {})
	var spawn_doc: Array = exploration.get("spawn", [512.0, 320.0])
	var location_id := str((exploration.get("location", {}) as Dictionary).get("id", "location"))
	_read_discoveries(data.get("discoveries", []))
	entry = LocationSceneContract.entry(data, visit_id)
	if not entry_path.is_empty() and FileAccess.file_exists(entry_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(entry_path))
		if typeof(parsed) == TYPE_DICTIONARY and str((parsed as Dictionary).get("contract", "")) == LocationSceneContract.ENTER:
			entry = parsed
			location_id = str((entry.get("location", {}) as Dictionary).get("id", location_id))
			visit_id = str((entry.get("entry", {}) as Dictionary).get("visit_id", visit_id))
			spawn_doc = (entry.get("spawn", {}) as Dictionary).get("px", spawn_doc)
			_read_discoveries(entry.get("persistent_discoveries", []))
	if not campaign_entry.is_empty():
		entry = campaign_entry
		location_id = str((entry.get("location", {}) as Dictionary).get("id", location_id))
		visit_id = str((entry.get("entry", {}) as Dictionary).get("visit_id", visit_id))
		spawn_doc = (entry.get("spawn", {}) as Dictionary).get("px", spawn_doc)
		_read_discoveries(entry.get("persistent_discoveries", []))
	if data.get("metadata", {}).get("layout", "") == "o3":
		var weather := str(entry.get("entry", {}).get("weather", "clear")) if not campaign_entry.is_empty() or not entry_path.is_empty() else "clear"
		map_renderer.set_sky(VauArt.SKY_RAIN if weather in ["fog", "rain"] else VauArt.SKY_DAY)
	var spawn := ScenarioMapLoader.vec2(spawn_doc)

	avatar = ExplorationAvatar2D.new()
	avatar.name = "Viriato"
	add_child(avatar)
	avatar.setup(map, map_renderer.depth, map_renderer.ground)
	avatar.position = spawn
	avatar.sprite.modulate = VauArt.SKY_TINT[map_renderer.sky]
	avatar.sync_visual()

	cam = TacticalCamera2D.new()
	cam.name = "FollowCamera"
	add_child(cam)
	cam.world_size = Vector2(map.width_px, map.height_px)
	cam.terrain_apron = map.ground_padding
	cam.set_zoom_limits(0.8 if map.width_tiles > EaglesRoadMap.W_TILES else 1.35, 2.8)
	cam.frame(spawn, float(exploration.get("camera_zoom", 1.85)))
	queue_redraw()

	visit = LocationVisitState.new()
	visit.configure(location_id, discoveries.map(func(d): return str(d.id)), state_path)
	visit.remember(known_discoveries)
	visit.begin_visit()

	hud = LocationHud.new()
	hud.name = "LocationHud"
	add_child(hud)
	hud.show_title(location_title, location_subtitle, location_note)
	if not campaign_entry.is_empty():   # Esc does not close a campaign visit: only an exit does
		hud.hint.text = "WASD / arrows: move   Shift: run   E: look closer   Tab: leave"
	hud.set_discoveries(visit.total_found(), discoveries.size())
	last_interaction = {}
	_update_context()


func _process(delta: float) -> void:
	advance(minf(delta, 0.05))


## One deterministic step. Tests and the recorder call this directly; the live scene calls it from `_process`.
func advance(dt: float) -> void:
	if ended or avatar == null:
		return
	var input := scripted_input if use_scripted_input else _read_input()
	avatar.step(dt, input, scripted_run if use_scripted_input else Input.is_key_pressed(KEY_SHIFT))
	cam.follow(avatar.position)
	cam.step(dt, Vector2.ZERO, false)
	map_renderer.update_visuals(dt, [avatar.position])
	elapsed += dt
	_update_context()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			cam.zoom_by(1.12)
			get_viewport().set_input_as_handled()
			return
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam.zoom_by(1.0 / 1.12)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).keycode
		if not campaign_entry.is_empty():
			if ended and key in [KEY_E, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]:
				returned.emit()
				get_viewport().set_input_as_handled()
				return
			if key in [KEY_ESCAPE, KEY_TAB]:   # asked first, and a second time to go: the hours spent here are counted
				ask_leave(key == KEY_ESCAPE)
				get_viewport().set_input_as_handled()
				return
		if key == KEY_ESCAPE:
			get_tree().quit()
			return
		if key == KEY_E or key == KEY_SPACE:
			try_interact()
			get_viewport().set_input_as_handled()


## The way out from anywhere: the first press asks and says what the visit has cost, the second goes, `back` stays.
func ask_leave(back := false) -> void:
	if ended:
		return
	if _asking and not back:
		var nearest: Dictionary = map.exits[0]
		for e: Dictionary in map.exits:
			if (e.rect as Rect2).get_center().distance_squared_to(avatar.position) < (nearest.rect as Rect2).get_center().distance_squared_to(avatar.position):
				nearest = e
		leave(str(nearest.id))
		return
	_asking = not _asking
	_update_context()


## Reads the nearest discovery or leaves by the exit under the figure. Returns {kind, ...}.
func try_interact() -> Dictionary:
	if ended:
		return {"kind": "ended"}
	_asking = false
	_update_context()
	if not _near.is_empty():
		var id := str(_near.get("id", ""))
		var was_read := visit.is_discovered(id)
		var fresh := visit.mark_discovered(id)
		hud.show_note(str(_near.get("label", "")), str(_near.get("note", "")), was_read)
		hud.set_discoveries(visit.total_found(), discoveries.size())
		last_interaction = {"kind": "discovery", "id": id, "new": fresh}
		return last_interaction
	var here := exit_under_player()
	if not here.is_empty():
		return leave(str(here.get("id", "")))
	last_interaction = {"kind": "none"}
	return last_interaction


## Closes the visit with the canonical result and writes it. `hours_override` is for tests and recordings; the live
## scene derives the time from play at one in-game hour per real minute, capped by `max_hours`.
func leave(exit_id: String, hours_override := -1.0) -> Dictionary:
	if ended:
		return exit_result
	var used := hours_override if hours_override >= 0.0 else minf(elapsed / 60.0, max_hours)
	var found_ids := visit.discovered_this_visit()
	var found_finds := visit.find_indexes(discoveries)
	exit_result = LocationSceneContract.exit_result(entry, exit_id, "done", used, found_ids, found_finds)
	if not exit_path.is_empty():
		_write_json(exit_path, exit_result)
	ended = true
	_prompt_text = ""
	hud.set_prompt("")
	hud.show_end(tr("YOU LEAVE %s") % location_title, tr("The %s.") % tr(_exit_name(exit_id)), found_ids.size(),
		visit.total_found(), discoveries.size())
	if not campaign_entry.is_empty():
		hud.end_lines.text += "\n\n" + tr("[E] Return to the map")
	visit_finished.emit(exit_result)
	return exit_result


func entry_document() -> Dictionary:
	return entry


## The discovery nearest to the figure, or {} when none is in reach.
func nearest_discovery() -> Dictionary:
	if avatar == null:
		return {}
	var best: Dictionary = {}
	var best_distance := INTERACT_RADIUS
	for d: Dictionary in discoveries:
		var distance: float = avatar.position.distance_to(d.px)
		if distance <= best_distance:
			best = d
			best_distance = distance
	return best


## The authored exit whose zone holds the figure, or {}.
func exit_under_player() -> Dictionary:
	if avatar == null:
		return {}
	for e: Dictionary in map.exits:
		if (e.rect as Rect2).has_point(avatar.position):
			return e
	return {}


func current_prompt() -> String:
	return _prompt_text


func adjust_zoom(factor: float) -> void:
	if cam != null:
		cam.zoom_by(factor)


## A recorder or a test drives the same movement path as the keyboard, without pressing keys.
func set_scripted_input(direction: Vector2, sprint := false) -> void:
	use_scripted_input = true
	scripted_input = direction.limit_length(1.0)
	scripted_run = sprint


func clear_scripted_input() -> void:
	use_scripted_input = false
	scripted_input = Vector2.ZERO
	scripted_run = false


func _read_input() -> Vector2:
	var v := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		v.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		v.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		v.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		v.y += 1.0
	return v.limit_length(1.0)


func _update_context() -> void:
	if hud == null:
		return
	_near = nearest_discovery()
	var text := ""
	if _asking:
		text = tr("Leave now? The visit has taken %.1f h.   [Tab] Leave   [Esc] Stay") % minf(elapsed / 60.0, max_hours)
	elif not _near.is_empty():
		var suffix := tr(" · read before") if visit.is_discovered(str(_near.id)) else ""
		text = "[E] %s%s" % [tr(str(_near.label)), suffix]
	else:
		var here := exit_under_player()
		if not here.is_empty():
			text = tr("[E] Leave by the %s") % tr(str(here.name))
	if text != _prompt_text:
		_prompt_text = text
		hud.set_prompt(text)


func _read_discoveries(source: Array) -> void:
	discoveries.clear()
	for d: Dictionary in source:
		discoveries.append({
			"id": str(d.get("id", "")),
			"find": int(d.get("find", -1)),
			"kind": str(d.get("kind", "")),
			"label": str(d.get("label", "")),
			"note": str(d.get("note", "")),
			"object_id": str(d.get("object_id", "")),
			"px": ScenarioMapLoader.vec2(d.get("px", [0.0, 0.0])),
		})


func _exit_name(id: String) -> String:
	for e: Dictionary in map.exits:
		if str(e.id) == id:
			return str(e.name)
	return id


## Low, worn threshold stones at each exit. They mark a way out of the place, not a game portal.
func _draw() -> void:
	if map == null:
		return
	for e: Dictionary in map.exits:
		var centre: Vector2 = e.center
		var rect: Rect2 = e.rect
		var across := Vector2(0.0, 1.0) if rect.size.x > rect.size.y else Vector2(1.0, 0.0)
		draw_line(centre - across * 9.0, centre + across * 9.0, Color(0.30, 0.28, 0.23, 0.55), 2.0)
		for side in [-1.0, 1.0]:
			var p: Vector2 = centre + across * 9.0 * side + Vector2(0.0, 2.0)
			draw_rect(Rect2(p + Vector2(-3.0, -4.0), Vector2(6.0, 5.0)), Color(0.40, 0.38, 0.33))
			draw_line(p + Vector2(-3.0, -4.0), p + Vector2(3.0, -4.0), Color(0.56, 0.53, 0.45), 1.0)


func _write_json(path: String, doc: Dictionary) -> void:
	var dir := path.get_base_dir()
	if not dir.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Cannot write %s" % path)
		return
	file.store_string(JSON.stringify(doc, "\t"))
	file.close()

