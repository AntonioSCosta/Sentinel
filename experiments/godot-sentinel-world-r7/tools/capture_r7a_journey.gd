extends SceneTree
## Automated windowed exploration journey for R7-A screenshot verification.
## Run via: xvfb-run -a godot --rendering-driver opengl3 --audio-driver Dummy --path . -s res://tools/capture_r7a_journey.gd

var _scene: Node2D
var _out_dir := "res://docs/r7a-evidence"


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out_dir))
	var packed: PackedScene = load("res://scenes/main.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	_run_journey()


func _snap(filename: String) -> void:
	await process_frame
	await process_frame
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	var full := ProjectSettings.globalize_path(_out_dir + "/" + filename)
	img.save_png(full)
	print("  [SHOT] " + filename + " (" + str(img.get_width()) + "x" + str(img.get_height()) + ")")


func _run_journey() -> void:
	await process_frame
	await process_frame

	# 1. Starting valley view (Vau, fog active, route preview to Ribeira across Vau ford)
	_scene.map_canvas.hover_preview = _scene.pathfinder.preview_route(_scene.company_pos, _scene.world.site_pos("ribeira"), _scene.open_paths)
	_scene.select_site("ribeira")
	await _snap("01-r7a-start-valley.png")

	# 2. March across Vau ford to Ribeira & discover new territory
	_scene.command_march_to(_scene.world.site_pos("ribeira"))
	for i in 48:
		_scene.step_hours(0.25)
	_scene.camera.focus_world_point(_scene.map_canvas.km_to_px(_scene.company_pos), 1.15)
	_scene.select_site("fonte")
	await _snap("02-r7a-after-ford-crossing.png")

	# 3. Zoomed-out full region overview (fog toggled off to inspect complete hybrid geography)
	_scene.map_canvas.show_fog = false
	_scene.open_paths["shallows_north"] = true
	_scene.open_paths["pass_herminio"] = true
	_scene.selected_site = ""
	_scene._site_panel.visible = false
	_scene.map_canvas.hover_preview = {}
	_scene._sync_canvas()
	_scene.camera.focus_world_point(_scene.map_canvas.world_size_px() * 0.5, 0.88)
	await _snap("03-r7a-region-overview.png")

	# 4. PT-PT localization check focused on eastern trade frontier (Barca & Igaedis)
	_scene.toggle_language()
	_scene.select_site("igaedis")
	_scene.camera.focus_world_point(_scene.map_canvas.km_to_px(_scene.world.site_pos("barca")), 1.25)
	await _snap("04-r7a-eastern-frontier-pt.png")

	print("R7-A JOURNEY COMPLETE")
	quit(0)
