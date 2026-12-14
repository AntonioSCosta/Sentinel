extends SceneTree
## Windowed screenshot tool (needs a real display): godot --path . -s res://tools/capture_2d.gd -- --out=file.png
## [--cam=x,y,zoom] [--sky=0|1|2] [--px=24|32] [--battle=seconds] [--preset=a,b] [--frames=n]
## --battle starts the real ambush and advances the real simulation that many seconds before the shot.
var main: Node
var scene_path := "res://scenes/tactical_practice.tscn"
var show_ui := true
var out := "capture.png"
var frames := 8
var cam := Vector3(450, 300, 2.0)
var battle := 0.0
var preset: Array = []

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.get_slice("=", 1)
		elif a.begins_with("--frames="): frames = int(a.get_slice("=", 1))
		elif a.begins_with("--battle="): battle = float(a.get_slice("=", 1))
		elif a.begins_with("--cam="):
			var p := a.get_slice("=", 1).split(",")
			cam = Vector3(float(p[0]), float(p[1]), float(p[2]))
		elif a.begins_with("--preset="):
			preset = Array(a.get_slice("=", 1).split(","))
		elif a.begins_with("--scene="):
			scene_path = a.get_slice("=", 1)
		elif a.begins_with("--ui="):
			show_ui = a.get_slice("=", 1) != "0"
	main = load(scene_path).instantiate()
	root.add_child(main)
	_run.call_deferred()

func _run() -> void:
	await process_frame
	if main.has_method("set_ui_visible"):
		main.set_ui_visible(show_ui)
	elif main.get("hud") != null:
		main.hud.show_menu(false)
		main.hud.visible = show_ui
	if not preset.is_empty() and main.has_method("_apply_preset"):
		main._apply_preset(preset)
	if battle > 0.0 and main.has_method("_begin_ambush"):
		main._begin_ambush()
		main.hud.show_menu(false)
		var t := 0.0
		while t < battle:
			main.sim.step(BattleSim2D.FIXED_DT)
			t += BattleSim2D.FIXED_DT
	main.cam.frame(Vector2(cam.x, cam.y), cam.z)
	for i in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out)
	print("saved ", out)
	quit()
