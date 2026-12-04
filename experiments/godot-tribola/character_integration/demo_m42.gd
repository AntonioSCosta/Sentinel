extends "res://character_integration/demo.gd"

const Lusitanian := preload("res://character_integration/lusitanian_visual.gd")
const PROFILE_NAMES := ["Roman Legionary · M4.1F", "Lusitanian Swordsman", "Lusitanian Spearman"]
const PROFILE_NAMES_PT := ["Legionário romano · M4.1F", "Espadeiro lusitano", "Lanceiro lusitano"]
const LUSITANIAN_PROFILES := ["lusitanian_swordsman", "lusitanian_spearman"]

var selection := 0
var _selector: OptionButton
var _asset_error := ""


func _ready() -> void:
	var data := Catalog.read_object(Catalog.DATA + "m42-presentation.json")
	_catalog.models["lusitan_light_v1_smooth"]["variants"] = [data["variant"]]
	_catalog.attachment_profiles["mixamo28_lusitanian_grip"] = data["rig"]
	super._ready()
	# The original demo's idle comparison actor is now selectable.
	lusitanian.hide()


func _make_ui() -> void:
	super._make_ui()
	var stack := _status.get_parent()
	var controls := stack.get_child(1) as Label
	controls.text = ("WASD move  ·  Shift run  ·  LMB attack  ·  hold RMB block\nG posture  ·  E equipment  ·  1–3 character\nC camera  ·  V inspection  ·  ← → orbit  ·  R reset" if _english
		else "WASD mover  ·  Shift correr  ·  Esq. atacar  ·  manter Dir. bloquear\nG postura  ·  E equipamento  ·  1–3 personagem\nC câmara  ·  V inspeção  ·  ← → rodar  ·  R repor")
	_selector = OptionButton.new()
	_selector.focus_mode = Control.FOCUS_NONE
	var names := PROFILE_NAMES if _english else PROFILE_NAMES_PT
	for label: String in names:
		_selector.add_item(label)
	_selector.item_selected.connect(select_character)
	stack.add_child(_selector)
	stack.move_child(_selector, 0)


func select_character(index: int) -> void:
	if index < 0 or index >= PROFILE_NAMES.size() or selection == index:
		return
	selection = index
	_asset_error = ""
	var action := visual.state if visual.state in [&"walk", &"run"] else &"guard"
	_spawn_soldier(soldier.position, soldier.rotation.y)
	visual.set_state(action)
	_selector.select(selection)
	_place_camera()
	_update_status()


func _spawn_soldier(where: Vector3, yaw: float) -> void:
	if selection == 0:
		version = Review.M41F
		super._spawn_soldier(where, yaw)
		return
	if is_instance_valid(soldier):
		soldier.free()
	var actor := Presenter.new()
	add_child(actor)
	var slots: Array[String] = ["pole" if selection == 2 else "sword", "shield"]
	actor.setup(_catalog, _catalog.profiles[LUSITANIAN_PROFILES[selection - 1]], slots, Callable())
	actor.position = where
	actor.rotation.y = yaw
	soldier = actor
	var candidate := Lusitanian.new()
	if not candidate.setup_lusitanian(actor, selection == 2, terrain.height_at):
		_asset_error = "Lusitanian review assets are missing" if _english else "Faltam recursos lusitanos para a revisão"
		push_error(_asset_error)
		selection = 0
		_spawn_soldier(where, yaw)
		return
	visual = candidate
	candidate.stance.combat_mode = combat_mode
	_show_equipment()


func _show_equipment() -> void:
	if selection == 0:
		super._show_equipment()
		return
	for slot: String in soldier.mounted:
		soldier.show_slot(slot, _equipment_visible)
	if not _equipment_visible and visual.striking():
		visual.reset_guard()


func _unhandled_input(event: InputEvent) -> void:
	if _capturing:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_1, KEY_2, KEY_3:
				select_character(event.physical_keycode - KEY_1)
				return
			KEY_B:
				select_character((selection + 1) % PROFILE_NAMES.size())
				return
			KEY_G:
				if visual is Lusitanian:
					combat_mode = not combat_mode
					(visual as Lusitanian).stance.combat_mode = combat_mode
					_update_status()
					return
	if visual is Lusitanian and visual.state == &"block" and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		return
	super._unhandled_input(event)


func _update_status() -> void:
	if selection == 0:
		super._update_status()
		if not _asset_error.is_empty():
			_status.text = _asset_error + "\n" + _status.text
		return
	var armed := _equipment_visible
	var in_combat := armed and (combat_mode or visual.striking() or visual.state == &"block")
	var mode := "Unarmed" if not armed else ("Combat" if in_combat else "Relaxed")
	if not _english:
		mode = "Desequipado" if not armed else ("Combate" if in_combat else "Descontraído")
	var state := visual.state if visual.state != &"guard" or in_combat else &"idle"
	var names := {&"guard": "Guarda", &"idle": "Repouso", &"walk": "Marcha", &"run": "Corrida",
		&"attack": "Ataque", &"block": "Bloqueio", &"recovery": "Recuperação"}
	var view := ("Tactical" if tactical else "Third person") if _english else ("Tática" if tactical else "Terceira pessoa")
	if close_up:
		view = "Inspection" if _english else "Inspeção"
	_status.text = "M4.2B  /  %s  /  %s  /  %s" % [mode, String(state).capitalize() if _english else names[state], view]


func _capture(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	_status.get_parent().get_parent().hide()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.67
	var samples := [
		["idle", &"guard", false, 0.8], ["walk", &"walk", false, 0.76],
		["run", &"run", false, 0.86], ["combat-walk", &"walk", true, 0.76],
		["combat-run", &"run", true, 0.86], ["block", &"block", true, 0.58],
		["attack", &"attack", true, 0.0], ["recovery", &"recovery", true, 0.0],
	]
	for index in PROFILE_NAMES.size():
		selection = index
		for sample: Array in samples:
			if index == 0 and sample[0] not in ["idle", "run"]:
				continue
			_prepare_capture(true, sample[2], &"guard")
			if selection != index:
				get_tree().quit(1)
				return
			if sample[1] in [&"attack", &"recovery"]:
				var duration := (visual as Lusitanian).strike_time
				visual.request_strike()
				_review_steps(duration * 0.53 if sample[1] == &"attack" else duration + 0.11)
			else:
				visual.set_state(sample[1])
				_review_steps(sample[3])
			_heading = PI * 0.75
			if not await _save_capture(folder.path_join("%d-%s.png" % [index, sample[0]])):
				return
			if sample[0] in ["idle", "run", "block", "attack"]:
				_heading = PI * 0.5
				if not await _save_capture(folder.path_join("%d-%s-profile.png" % [index, sample[0]])):
					return
	get_tree().quit()
