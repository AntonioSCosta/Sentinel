extends SceneTree
# Run with -- --lang=pt-PT --seed=147 --out=/absolute/path
func _initialize():
	run.call_deferred()


func run():
	var main=load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.hud.paused=true
	var folder = main._args().get("out","user://")
	var before := JSON.stringify(main.state)
	for shot in ["exploracao","atlas","poente","noite","terra"]:
		main.map.atlas = shot!="exploracao"
		main.map.preview = {"poente":2,"noite":3,"exploracao":0}.get(shot,1)
		main.map.names_visible = shot!="terra"
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var img = root.get_texture().get_image()
		if shot!="exploracao":
			img = img.get_region(Rect2i(16,40,1120,728))
		if img.save_png(folder.path_join(shot+".png"))!=OK:
			quit(1)
			return
	if JSON.stringify(main.state)!=before:
		push_error("Campaign changed during art review")
		quit(1)
		return
	# Reproduce actual first-day observations through a normal march order.
	if not Commands.move_to(main.state,main.ctx,Vector2(4.5,20.5)).ok:
		quit(1)
		return
	main.map.names_visible = true
	main.map.preview = 0
	WorldSim.step(main.state,main.ctx,11)
	if not main.state.intel.known.has("convoy_1") or not main.state.intel.known.has("patrol_2"):
		push_error("Missing expected observations. Use --seed=147.")
		quit(1)
		return
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	var view := root.get_texture().get_image().get_region(Rect2i(16,40,1120,728))
	quit(view.save_png(folder.path_join("marcha.png")))
