extends SceneTree
# Staged copy in memory. Never writes a save.
func _initialize():
	call_deferred("run")

func run():
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.hud.paused = true
	var staged: Dictionary = main.state.duplicate(true)
	var region: Region = main.ctx.region
	staged.intel.explored = "1".repeat(region.width * region.height)
	for id in region.sites:
		staged.intel.sites[id] = "known"
	staged.company.pos = [62.5, 36.5]
	main._start(staged)
	main.hud.paused = true
	main._follow = false
	main.map.atlas = true
	main.map.scale = Vector2(1.8,1.8)
	main.map.position = Vector2(760,445) - region.site_pos("oxthraca") * 28 * 1.8
	for i in [1,3]:
		main.map.preview = i
		for j in 9:
			await process_frame
		await RenderingServer.frame_post_draw
		var path = OS.get_cmdline_user_args()[0].path_join("region%d.png" % i)
		root.get_texture().get_image().save_png(path)
		print(path)
	var grim := staged.duplicate(true)
	var village = Settlements.by_id(grim, "souto")
	village.situation = "punished"
	Atmosphere.flee(grim, main.ctx, village, 4)
	grim.company.fatigue = 80.0
	var at := region.site_pos("souto")
	grim.company.pos = [at.x - 3, at.y + 1]
	main._start(grim)
	main.hud.paused = true
	main._follow = false
	main.map.position = Vector2(740,450) - at * 28 * 1.8
	main.map.preview = 1
	for j in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join("region2.png"))
	quit()
