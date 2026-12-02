extends SceneTree
## Godot --path experiments/godot-tribola --script res://tools/test_game_shell.gd
## Pass -- --evidence=<absolute directory> to save rendered menu screenshots.

var failures := 0
var evidence := ""

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--evidence="): evidence = arg.substr(11)
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	print("SHELL ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func _button(node: Node, title: String) -> Button:
	if node is Button and (node as Button).text == title: return node as Button
	for child in node.get_children():
		var found := _button(child, title)
		if found != null: return found
	return null

func _count(node: Node, kind: String) -> int:
	var n := 0
	if kind == "Match":
		if node is Match: n = 1
	elif node.get_class() == kind: n = 1
	for child in node.get_children(): n += _count(child, kind)
	return n

func _click(button: Button) -> void:
	var at := button.get_global_rect().get_center()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.position = at
	press.global_position = at
	press.pressed = true
	root.push_input(press, true)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = at
	release.global_position = at
	release.pressed = false
	root.push_input(release, true)

func _shot(title: String) -> void:
	if evidence == "": return
	DirAccess.make_dir_recursive_absolute(evidence)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var err := image.save_png(evidence.path_join(title + ".png"))
	_check(err == OK, "rendered screenshot " + title)

func _run() -> void:
	var err := change_scene_to_file("res://scenes/main.tscn")
	if err != OK:
		_check(false, "load main scene")
		quit(1)
		return
	for i in 4: await process_frame
	var game = current_scene
	var shell: GameShell = game.shell
	var match_node: Match = game.match_node
	if "--click-check" in OS.get_cmdline_user_args():
		_click(_button(shell._menu, "Play"))
		await process_frame
		_check(shell.screen == GameShell.GAME and not game.is_paused(), "mouse click activates Play")
		if failures == 0:
			shell.open_pause()
			for i in 4: await process_frame
			_check(shell.screen == GameShell.PAUSE and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "pause menu accepts pointer input")
			_click(_button(shell._pause, "Resume"))
			await process_frame
			_check(shell.screen == GameShell.GAME and not game.is_paused(), "mouse click activates Resume")
		print("SHELL RESULT ", "PASS" if failures == 0 else "FAIL")
		quit(0 if failures == 0 else 1)
		return
	if "--quit-menu-check" in OS.get_cmdline_user_args():
		print("SHELL checking Quit from Main Menu")
		_button(shell._menu, "Quit").pressed.emit()
		await create_timer(1.0).timeout
		_check(false, "Quit from Main Menu exits")
		quit(1)
		return
	if "--quit-match-check" in OS.get_cmdline_user_args():
		_button(shell._menu, "Play").pressed.emit()
		shell.open_pause()
		_button(shell._pause, "Quit").pressed.emit()
		_check(shell.screen == "confirm", "Quit during a match requires confirmation")
		if failures > 0:
			quit(1)
			return
		print("SHELL checking confirmed Quit")
		_button(shell._confirm, "Abandon").pressed.emit()
		await create_timer(1.0).timeout
		_check(false, "confirmed Quit exits")
		quit(1)
		return
	if "--bench-only" in OS.get_cmdline_user_args():
		_check(shell.screen == GameShell.GAME and not game.is_paused() and Engine.time_scale > 0.0, "automated mode skips menus")
		print("SHELL RESULT ", "PASS" if failures == 0 else "FAIL")
		quit(0 if failures == 0 else 1)
		return
	_check(shell.screen == GameShell.MENU and game.is_paused() and Engine.time_scale == 0.0, "main menu freezes the match")
	_check(shell._menu.visible and not game.hud.visible, "menu and HUD visibility")
	await _shot("01-main-menu")

	_button(shell._menu, "Play").pressed.emit()
	_check(shell.screen == GameShell.GAME and not game.is_paused() and game.hud.visible, "Play starts the match")
	for i in 3: await process_frame
	var agents := match_node.agents.size()
	var audio := _count(game, "AudioStreamPlayer3D")
	_check(agents > 0 and _count(game, "Match") == 1, "one match with agents")

	match_node.begin_battle()
	match_node.prepare(match_node.lus[1], "stay")
	var prepared := match_node.lus[1].prepared.duplicate(true)
	game._toggle_third()
	for i in 3: await process_frame
	var order: String = match_node.lus[0].order
	var hero = game.tp.hero
	var breath: float = match_node.lus[0].breath
	var stamina: float = game.pc.stamina
	var javelins: int = game.pc.jav
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	game._unhandled_input(escape)
	_check(shell.screen == GameShell.PAUSE and game.is_paused() and game._third and game.tp.active, "third-person pause preserves perspective")
	_check(match_node.lus[0].order == order and game.tp.hero == hero, "pause preserves orders and hero")
	var frozen_at := match_node.time
	for i in 3: await process_frame
	_check(is_equal_approx(match_node.time, frozen_at) and match_node.lus[1].prepared == prepared, "pause preserves match time and prepared orders")
	_check(is_equal_approx(match_node.lus[0].breath, breath) and is_equal_approx(game.pc.stamina, stamina) and game.pc.jav == javelins, "pause preserves breath, stamina and javelins")
	_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "cursor visible on pause")
	await _shot("02-pause")
	_button(shell._pause, "Resume").pressed.emit()
	_check(shell.screen == GameShell.GAME and not game.is_paused() and game._third, "Resume restores third person")
	_check(match_node.lus[0].order == order and match_node.lus[1].prepared == prepared, "Resume preserves orders")
	_check(is_equal_approx(match_node.lus[0].breath, breath) and game.pc.jav == javelins, "Resume preserves T2.2 resources")
	if DisplayServer.get_name() != "headless":
		_check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "Resume captures cursor")

	game._unhandled_input(escape)
	_button(shell._pause, "Return to Main Menu").pressed.emit()
	_check(shell.screen == "confirm" and game.is_paused(), "Return requires confirmation")
	await _shot("03-confirm-abandon")
	_button(shell._confirm, "Cancel").pressed.emit()
	_check(shell.screen == GameShell.PAUSE and match_node.lus[0].order == order, "Cancel keeps the match")
	_button(shell._pause, "Restart").pressed.emit()
	_check(shell.screen == "confirm", "Restart requires confirmation")
	_button(shell._confirm, "Abandon").pressed.emit()
	for i in 3: await process_frame
	_check(shell.screen == GameShell.GAME and match_node.agents.size() == agents, "Restart resets without duplicating agents")
	_check(_count(game, "Match") == 1 and _count(game, "AudioStreamPlayer3D") == audio, "Restart preserves match and audio counts")
	_check(game.pc.jav == PlayerController.JAVELINS and is_equal_approx(match_node.lus[0].breath, 100.0), "Restart resets T2.2 resources")

	shell.open_pause()
	_check(shell.screen == GameShell.PAUSE and game.is_paused() and not game._third, "tactical pause freezes the match")
	_button(shell._pause, "Resume").pressed.emit()
	_check(shell.screen == GameShell.GAME and not game.is_paused() and not game._third, "tactical Resume restores the match")
	shell.open_pause()
	_button(shell._pause, "Return to Main Menu").pressed.emit()
	_button(shell._confirm, "Abandon").pressed.emit()
	_check(shell.screen == GameShell.MENU and game.is_paused() and not game.hud.visible, "Return to Main Menu freezes and hides HUD")
	_button(shell._menu, "Play").pressed.emit()
	for i in 3: await process_frame
	_check(shell.screen == GameShell.GAME and match_node.agents.size() == agents and _count(game, "AudioStreamPlayer3D") == audio, "second Play does not duplicate agents or audio")
	shell.open_pause()
	_button(shell._pause, "Quit").pressed.emit()
	_check(shell.screen == "confirm", "Quit during a match requires confirmation")
	_button(shell._confirm, "Cancel").pressed.emit()
	_check(shell.screen == GameShell.PAUSE, "Cancel Quit returns to pause")
	if failures == 0: print("SHELL RESULT PASS")
	else: print("SHELL RESULT FAIL ", failures)
	Engine.time_scale = 1.0
	quit(0 if failures == 0 else 1)
