extends SceneTree
## For a 24 fps reel. Uses only public player orders and normal game speeds.
func _initialize():
	run.call_deferred()


func run():
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.hud.paused = true
	main.map.atlas = true
	for i in 6:
		await process_frame
	var folder = main._args().get("out","user://")
	for i in 360:
		match i:
			16:
				Commands.move_to(main.state,main.ctx,Vector2(4.5,20.5))
				main.hud.paused = false
				main.hud.speed = 1
			187:
				main.hud.speed = 2
			282:
				main.hud.speed = 3
			340:
				main.hud.paused = true
		await process_frame
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image().get_region(Rect2i(16,40,1120,728))
		if frame.save_png(folder.path_join("%04d.png" % i)) != OK:
			quit(1)
			return
	print("Final hour ",main.state.hours)
	quit()
