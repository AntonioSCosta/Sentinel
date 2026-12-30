extends SceneTree
## Captures a short deterministic sequence of 36 frames demonstrating:
## 1) Wide regional overview zooming smoothly into the starting valley,
## 2) Camera panning along Rio Zezere and Vau Ford,
## 3) Viriato's company marching east across the ford with discovery & animated entities.
## Frames are written to /tmp/r7b1_tour_frames/ and assembled into an animated WebP.

var _scene: Node2D


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/r7b1_tour_frames")
	var packed: PackedScene = load("res://scenes/main.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	_run_tour()


func _snap_frame(idx: int) -> void:
	for _i in 2:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.resize(960, 540, Image.INTERPOLATE_BILINEAR)
	img.save_png("/tmp/r7b1_tour_frames/frame_%03d.png" % idx)


func _run_tour() -> void:
	for _i in 6:
		await process_frame
	_scene.set_speed(0)
	_scene.hours = 10.5
	_scene.map_canvas.show_fog = true
	_scene.company_pos = _scene.world.site_pos_km("vau")
	_scene._update_discovery()
	_scene.command_march_to(_scene.world.site_pos_km("ribeira"))
	_scene.set_speed(0)

	var frame_i := 0
	# Phase 1 (12 frames): Zoom from regional view into Vau valley
	for i in 12:
		var t := float(i) / 11.0
		var s := t * t * (3.0 - 2.0 * t)
		var center_km := Vector2(21.0, 14.5).lerp(_scene.company_pos + Vector2(2.2, 0.0), s)
		var zoom := lerpf(0.62, 1.32, s)
		_scene.camera.focus_world_point(_scene.map_canvas.km_to_px(center_km), zoom)
		_scene._sync_canvas()
		await _snap_frame(frame_i)
		frame_i += 1

	# Phase 2 (18 frames): March Viriato's company east across Vau Ford toward Ribeira (fog expands dynamically!)
	for i in 18:
		_scene.step_hours(0.30)
		var zoom := lerpf(1.32, 1.48, float(i) / 17.0)
		_scene.camera.focus_world_point(_scene.map_canvas.km_to_px(_scene.company_pos + Vector2(0.8, 0.0)), zoom)
		await _snap_frame(frame_i)
		frame_i += 1

	# Phase 3 (6 frames): Gentle pull-out showing newly discovered territory around Ribeira & Rio Zezere
	for i in 6:
		var t := float(i) / 5.0
		var zoom := lerpf(1.48, 0.96, t)
		_scene.camera.focus_world_point(_scene.map_canvas.km_to_px(_scene.company_pos), zoom)
		await _snap_frame(frame_i)
		frame_i += 1

	print("Captured %d camera/travel tour frames -> /tmp/r7b1_tour_frames/" % frame_i)
	quit(0)
