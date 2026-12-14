extends SceneTree


# Exercise user-visible behaviour without a rendering device.
func _init():
	run.call_deferred()


func run():
	var scene = load("res://vau.tscn").instantiate()
	root.add_child(scene)
	scene.set_process(false)
	scene.hero.position = scene.START
	for target in [Vector2(145, 153), Vector2(705, 171), Vector2(720, 340), Vector2(470, 440)]:
		scene.walk_to(target)
		if scene.route.is_empty() or scene.route[-1].distance_to(target) > 18:
			push_error("Could not reach " + str(target))
			quit(1)
			return
		var end = scene.route[-1]
		for j in 450:
			scene.pose(.065)
			if scene.route.is_empty():
				break
		if scene.hero.position.distance_to(end) > 1:
			quit(1)
			return
		print("Walked to ", end)
	var tree = scene.canopies.filter(func(pair): return pair[0].texture.resource_path.ends_with("oak.png"))[0]
	scene.hero.position = tree[1].get_center()
	scene.pose(.25)
	if tree[0].modulate.a > .4:
		quit(1)
		return
	scene.hero.position = scene.START
	scene.pose(.25)
	if tree[0].modulate.a < .99:
		quit(1)
		return
	var e = InputEventKey.new()
	e.pressed = true
	for code in [KEY_3, KEY_6, KEY_X, KEY_SPACE]:
		e.keycode = code
		scene._input(e)
	var time = scene.t
	scene._process(.5)
	if scene.t != time or scene.size_px != 24 or scene.count != 150 or scene.weather != 2:
		quit(1)
		return
	var mouse = InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	scene.hovered = 0
	scene._input(mouse)
	scene.pose(.01)
	if scene.hot[0] or scene.glows[4][0].modulate.a > 0:
		quit(1)
		return
	print("Occlusion, weather, density, scale, pause and fire passed")
	quit()
