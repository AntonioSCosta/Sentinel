extends SceneTree


# Fixed camera and light for matching comparisons. Only the HUD is suppressed for close views.
func _initialize():
	run.call_deferred()


func run():
	var folder = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(folder)
	var practice = "res://scenes/tactical_practice.tscn"
	var scene = (
		load(practice if ResourceLoader.exists(practice) else "res://scenes/main.tscn")
		. instantiate()
	)
	root.add_child(scene)
	await process_frame
	scene.hud.show_menu(false)
	for i in 12:
		await process_frame
	scene.set_process(false)
	scene.set_physics_process(false)
	for shot in [
		["hud", 512, 320, 1.6, 0],
		["vale", 512, 320, 1.65, 0],
		["vau", 536, 297, 3.8, 0],
		["serra", 759, 143, 3.8, 0],
		["ponte", 571, 500, 3.8, 0],
		["bosque", 285, 227, 3.2, 0],
		["chuva", 534, 315, 2.4, 1],
		["noite", 750, 196, 2.7, 2]
	]:
		scene.hud.visible = shot[0] == "hud"
		scene.map_renderer.set_sky(shot[4])
		scene.battle_renderer.tick(0.0)
		scene.map_renderer.update_visuals(0.0, [])
		scene.cam.frame(Vector2(shot[1], shot[2]), shot[3])
		scene.cam.force_update_scroll()
		await process_frame
		await RenderingServer.frame_post_draw
		var err = root.get_texture().get_image().save_png(folder + "/" + shot[0] + ".png")
		if err != OK:
			quit(1)
			return
	quit()
