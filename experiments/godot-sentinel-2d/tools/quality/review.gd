extends SceneTree

func _initialize():
	call_deferred("record")

func record():
	var review = load("res://scenes/motion_review.tscn").instantiate()
	root.add_child(review)
	review.paused = true
	var dest := OS.get_cmdline_user_args()[0]
	var n := 0
	for i in [0,1,2,3,4,5,6,7,8,9,10,11,12,13,14]:
		review.index = i
		for j in 26:
			review.play_time = float(j) / (20 if i in [0,1,2,10,12] else 42)
			review.queue_redraw()
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			if i == 3 and j == 6:
				img.save_png(dest + "/attack.png")
			if img.save_jpg(dest + "/%04d.jpg" % n, 0.96) != OK:
				quit(1)
				return
			n += 1
	quit()
