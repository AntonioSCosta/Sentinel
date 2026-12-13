class_name GameShell
extends CanvasLayer
## Game shell — interface layer of the future commercial demo (feature/tribola-game-shell).
## Phase 1 owns the main menu and the pause menu; Phase 2 adds the settings screens.
## The game scene (scripts/main.gd) creates this node and drives it through the small public API the
## game exposes for it (start_ambush, set_paused, is_paused). This module must not touch combat, AI,
## navigation, terrain, camera internals or traps; it only reads shell-level state and calls the
## game.

const MENU := "menu"
const PAUSE := "pause"
const GAME := "game"
const PAPER: Color = Color(0.93, 0.89, 0.8)

var game: Node
var screen := GAME
var seed := 1
var playtest_seed := -1  # Only the dedicated launcher pins the opening ambush.
var _run_started := false
var _automated := false

var _font: FontFile
var _title_font: FontFile
var _menu: Control
var _pause: Control
var _confirm: Control
var _pending := ""

func _ready() -> void:
	_font = load("res://assets/fonts/eb-garamond-latin-400-normal.woff2") as FontFile
	_title_font = load("res://assets/fonts/cinzel-latin-700-normal.woff2") as FontFile
	_build_menu()
	_build_pause()
	_build_confirm()

## Automated run modes (benchmarks, evidence bots, films) start straight into the game, skipping menus.
func set_automated(on: bool) -> void:
	_automated = on
	_set_screen(GAME if on else MENU)

func is_automated() -> bool:
	return _automated

func open_initial() -> void:
	_set_screen(GAME if _automated else MENU)

func _build_menu() -> void:
	var panel := PanelContainer.new(); panel.name = "MenuPanel"
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.06, 0.05, 0.04, 0.66); sb.set_corner_radius_all(6)
	sb.content_margin_left = 40; sb.content_margin_right = 40; sb.content_margin_top = 24; sb.content_margin_bottom = 24
	panel.add_theme_stylebox_override("panel", sb)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 12); vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := _label("SENTINEL", 46, _title_font, Color(0.93, 0.86, 0.72)); title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var play := _button("Play", true); play.custom_minimum_size = Vector2(340, 52)
	var skirmish := _button("Skirmish 3v3 · CP5.1", false); skirmish.custom_minimum_size = Vector2(340, 52)
	var duel := _button("Duel · Combat Lab", false); duel.custom_minimum_size = Vector2(340, 52)
	var quit := _button("Quit", false); quit.custom_minimum_size = Vector2(340, 52)
	vb.add_child(title); vb.add_child(play); vb.add_child(skirmish); vb.add_child(duel); vb.add_child(quit)
	panel.add_child(vb)
	panel.anchor_left = 0.5; panel.anchor_right = 0.5; panel.anchor_top = 0.5; panel.anchor_bottom = 0.5
	panel.offset_left = -180; panel.offset_right = 180; panel.offset_top = -204; panel.offset_bottom = 204
	add_child(panel); _menu = panel
	play.pressed.connect(_on_play)
	skirmish.pressed.connect(_on_skirmish_3v3)
	duel.pressed.connect(_on_duel)
	quit.pressed.connect(_on_quit_from_menu)

func _build_pause() -> void:
	var panel := PanelContainer.new(); panel.name = "PausePanel"
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.06, 0.05, 0.04, 0.7); sb.set_corner_radius_all(6)
	sb.content_margin_left = 30; sb.content_margin_right = 30; sb.content_margin_top = 20; sb.content_margin_bottom = 20
	panel.add_theme_stylebox_override("panel", sb)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 10); vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var resume := _button("Resume", true); resume.custom_minimum_size = Vector2(300, 48)
	var restart := _button("Restart", false); restart.custom_minimum_size = Vector2(300, 48)
	var ret := _button("Return to Main Menu", false); ret.custom_minimum_size = Vector2(300, 48)
	var quit := _button("Quit", false); quit.custom_minimum_size = Vector2(300, 48)
	vb.add_child(resume); vb.add_child(restart); vb.add_child(ret); vb.add_child(quit)
	panel.add_child(vb)
	panel.anchor_left = 0.5; panel.anchor_right = 0.5; panel.anchor_top = 0.5; panel.anchor_bottom = 0.5
	panel.offset_left = -150; panel.offset_right = 150; panel.offset_top = -220; panel.offset_bottom = 220
	add_child(panel); _pause = panel
	resume.pressed.connect(_on_resume)
	restart.pressed.connect(_on_restart)
	ret.pressed.connect(_on_return_to_menu)
	quit.pressed.connect(_on_quit_from_pause)

func _build_confirm() -> void:
	var panel := PanelContainer.new(); panel.name = "ConfirmPanel"
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.06, 0.05, 0.04, 0.8); sb.set_corner_radius_all(6)
	sb.content_margin_left = 30; sb.content_margin_right = 30; sb.content_margin_top = 20; sb.content_margin_bottom = 20
	panel.add_theme_stylebox_override("panel", sb)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 10); vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := _label("Abandon the ambush?", 20, _font, Color(0.95, 0.9, 0.8)); label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var yes := _button("Abandon", true); yes.custom_minimum_size = Vector2(200, 44)
	var no := _button("Cancel", false); no.custom_minimum_size = Vector2(200, 44)
	vb.add_child(label); vb.add_child(yes); vb.add_child(no)
	panel.add_child(vb)
	panel.anchor_left = 0.5; panel.anchor_right = 0.5; panel.anchor_top = 0.5; panel.anchor_bottom = 0.5
	panel.offset_left = -170; panel.offset_right = 170; panel.offset_top = -120; panel.offset_bottom = 120
	add_child(panel); _confirm = panel
	yes.pressed.connect(_on_confirm_yes)
	no.pressed.connect(_on_confirm_no)

func _set_screen(s: String) -> void:
	screen = s
	if is_instance_valid(_menu): _menu.visible = s == MENU
	if is_instance_valid(_pause): _pause.visible = s == PAUSE
	if is_instance_valid(_confirm): _confirm.visible = s == "confirm"

func open_pause() -> void:
	var m: Match = game.get_node("Match") as Match
	if screen != GAME or m == null: return
	_set_screen(PAUSE)
	game.call("set_paused", true)

func close_pause() -> void:
	_set_screen(GAME)
	game.call("set_paused", false)

func toggle_pause() -> void:
	if screen == PAUSE: close_pause()
	elif screen == GAME: open_pause()

var _mode := "ambush"

func start_play() -> void:
	seed = playtest_seed if playtest_seed >= 0 else randi()
	_mode = "ambush"
	_run_started = true
	_set_screen(GAME)
	game.call("start_ambush", seed)

func start_skirmish_3v3() -> void:
	seed = randi()
	_mode = "skirmish_3v3"
	_run_started = true
	_set_screen(GAME)
	game.call("start_skirmish_3v3", seed)

func resume() -> void:
	_set_screen(GAME)
	game.call("set_paused", false)

func restart() -> void:
	_pending = ""
	_set_screen(GAME)
	if _mode == "skirmish_3v3":
		game.call("start_skirmish_3v3", seed)
	else:
		game.call("start_ambush", seed)

func return_to_menu() -> void:
	_set_screen(MENU)
	_run_started = false
	game.call("set_paused", true)   # the run is frozen; the world is reset by the next Play through start_ambush

func quit_game() -> void:
	get_tree().quit()

func _needs_confirm() -> bool:
	if not _run_started: return false
	var m: Match = game.get_node("Match") as Match
	return m.phase != "end"

func _do_return_to_menu() -> void:
	_set_screen(MENU)
	_run_started = false
	game.call("set_paused", true)

func _do_quit() -> void:
	get_tree().quit()

func _on_play() -> void:
	start_play()

func _on_skirmish_3v3() -> void:
	start_skirmish_3v3()

## TRIBOLA PLAYGROUND V2: the Combat Lab V1 duel (scenes/combat_lab.tscn). The menu holds the world paused at
## time scale 0, so the clock is restored before the lab takes over the tree.
func _on_duel() -> void:
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file("res://scenes/combat_lab.tscn")

func _on_resume() -> void:
	resume()

func _on_restart() -> void:
	if _needs_confirm():
		_pending = "restart"
		_set_screen("confirm")
		return
	restart()

func _on_return_to_menu() -> void:
	if _needs_confirm():
		_pending = "return"
		game.call("set_paused", true)
		_set_screen("confirm")
		return
	return_to_menu()

func _on_quit_from_menu() -> void:
	quit_game()

func _on_quit_from_pause() -> void:
	if _needs_confirm():
		_pending = "quit"
		_set_screen("confirm")
		return
	quit_game()

func _on_confirm_yes() -> void:
	if _pending == "return":
		_do_return_to_menu()
	elif _pending == "restart":
		restart()
	else:
		_do_quit()

func _on_confirm_no() -> void:
	_pending = ""
	_set_screen(PAUSE)

func _label(t: String, size: int, f: FontFile = null, col: Color = PAPER) -> Label:
	var l := Label.new()
	l.text = t
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", f if f != null else _font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_constant_override("outline_size", 5)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.65))
	return l

func _button(t: String, primary: bool) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(320, 48)
	var normal := StyleBoxFlat.new(); normal.bg_color = Color(0.12, 0.1, 0.08); normal.set_corner_radius_all(5)
	var hover := StyleBoxFlat.new(); hover.bg_color = Color(0.16, 0.13, 0.1); hover.set_corner_radius_all(5)
	if primary:
		normal.border_color = Color(1.0, 0.86, 0.42); normal.set_border_width_all(2)
		hover.border_color = Color(1.0, 0.86, 0.42); hover.set_border_width_all(2)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", 18)
	b.add_theme_color_override("font_color", Color(0.93, 0.89, 0.8))
	return b
