extends SceneTree
## Automated windowed exploration journey for R7-B visual verification and screenshot evidence.
## Note: automated windowed verification, NOT human playtesting.

var _scene: Node2D
var _out_dir := "res://docs/r7b-evidence"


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

	# Advance ambient world slightly so merchants/patrols are actively moving on roads
	for i in 16:
		_scene.step_hours(0.25)

	# 1. Opening valley view: Vau with fog, route preview across Vau Ford to Ribeira + settlement card
	_scene.map_canvas.hover_preview = _scene.navigator.preview_route(_scene.company_pos, _scene.world.site_pos_km("ribeira"), "lus", _scene.open_paths)
	_scene._update_route_label(_scene.world.site_pos_km("ribeira"))
	_scene.select_site("ribeira")
	_scene.camera.focus_world_point(_scene.map_canvas.km_to_px(Vector2(12.5, 13.5)), 1.15)
	await _snap("01-r7b-start-valley.png")

	# 2. March across Vau Ford to Ribeira & Granite Lookout, uncovering fog & POIs
	_scene.command_march_to(_scene.world.site_pos_km("watch_torre_granito"))
	for i in 64:
		_scene.step_hours(0.25)
	_scene.select_site("watch_torre_granito")
	_scene.camera.focus_world_point(_scene.map_canvas.km_to_px(_scene.company_pos), 1.25)
	await _snap("02-r7b-ford-march-discovery.png")

	# 3. Full region Atlas overview (fog toggled off, hidden paths revealed, all 4 subregions visible)
	_scene.map_canvas.show_fog = false
	_scene.open_paths["shallows_north"] = true
	_scene.open_paths["pass_herminio"] = true
	_scene.selected_site = ""
	_scene._site_panel.visible = false
	_scene.map_canvas.hover_preview = {}
	_scene._sync_canvas()
	_scene._refresh_hud()
	_scene.camera.focus_world_point(_scene.map_canvas.world_size_px() * 0.5, 0.88)
	await _snap("03-r7b-full-region-atlas.png")

	# 4. Herminius Highlands: hidden mountain pass & stone shallows route preview (Souto -> Lancia)
	_scene.company_pos = _scene.world.site_pos_km("souto")
	_scene.company_path.clear()
	_scene.map_canvas.hover_preview = _scene.navigator.preview_route(_scene.company_pos, _scene.world.site_pos_km("lancia"), "lus", _scene.open_paths)
	_scene._update_route_label(_scene.world.site_pos_km("lancia"))
	_scene.select_site("lancia")
	_scene.camera.focus_world_point(_scene.map_canvas.km_to_px(Vector2(21.5, 7.5)), 1.32)
	await _snap("04-r7b-serra-hidden-pass.png")

	# 5. Eastern Trade Crossroads in European Portuguese (pt-PT): Barca, Drovers' Halt, Igaedis (attested)
	_scene.toggle_language()
	_scene.company_pos = _scene.world.site_pos_km("barca")
	_scene.map_canvas.hover_preview = _scene.navigator.preview_route(_scene.company_pos, _scene.world.site_pos_km("igaedis"), "lus", _scene.open_paths)
	_scene._update_route_label(_scene.world.site_pos_km("igaedis"))
	_scene.select_site("igaedis")
	_scene.camera.focus_world_point(_scene.map_canvas.km_to_px(Vector2(36.0, 15.0)), 1.28)
	await _snap("05-r7b-eastern-trade-pt.png")

	# 6. Southern Roman Frontier (EN): Castra Alta, Castra Ripae, Castra Hiberna, Via Romana convoys
	_scene.toggle_language()
	_scene.company_pos = _scene.world.site_pos_km("azinhal")
	_scene.map_canvas.hover_preview = _scene.navigator.preview_route(_scene.company_pos, _scene.world.site_pos_km("fort_alta"), "lus", _scene.open_paths)
	_scene._update_route_label(_scene.world.site_pos_km("fort_alta"))
	_scene.select_site("fort_alta")
	_scene.camera.focus_world_point(_scene.map_canvas.km_to_px(Vector2(24.0, 23.0)), 1.18)
	await _snap("06-r7b-roman-frontier.png")

	print("R7-B WINDOWED JOURNEY COMPLETE (bake_ms=%.2f)" % _scene.map_canvas.last_bake_ms)
	quit(0)
