extends SceneTree
## Use the existing Main scene. No replacement world, camera controller or simulation.
## Run from the project directory (also works with an absolute script path on the checkpoint):
## godot --headless --script res://tools/review_environment.gd -- --bench-only --seed=3
## godot --resolution 1600x900 --fixed-fps 24 --script res://tools/review_environment.gd -- --bench-only --seed=3 --stills=/absolute/path
## godot --resolution 960x448 --fixed-fps 12 --script res://tools/review_environment.gd -- --bench-only --seed=3 --sequence=/absolute/path
## Pass --expect=<SHA256> to match the terrain and navigation of a previous run on the same platform.

const VIEWS := [
	["aerea", Vector3(177, 132, 195), Vector3(120, 6, 88), 41.0],
	["tatica", Vector3(136, 48, 156), Vector3(124, 3, 95), 40.0],
	["soldados", Vector3(118.5, 4.92, 113.1), Vector3(120.4, 4.7, 100), 47.0],
	["caminho", Vector3(93, 4.64, 81.7), Vector3(131, 8, 86), 44.0],
	["ribeiro", Vector3(158, 3.38, 86), Vector3(123, 6, 94), 41.0],
	["granito", Vector3(112.3, 11.86, 118.4), Vector3(114.3, 11.25, 125), 41.0],
	["sobreiro", Vector3(111, 3.25, 96.2), Vector3(106.4, 4.34, 95), 49.0],
	["coluna", Vector3(9.6, 5.43, 74.55), Vector3(0.2, 5.2, 72.1), 34.0],
	["banco", Vector3(111, 3.75, 96.3), Vector3(100, 4, 94), 30.0],
	["vale", Vector3(184, 23, 107), Vector3(112, 12, 89), 38.0],
	["vau", Vector3(218, 18, 114), Vector3(200, 2, 81), 44.0],
	["crista", Vector3(129, 41, 53), Vector3(117, 6, 109), 47.0],
	["laje", Vector3(118.6, 14.9, 131.2), Vector3(114.25, 11.4, 125.35), 42.0],
	["socalco", Vector3(124.5, 19, 84), Vector3(118.5, 19.5, 73.2), 40.0],
	["marcha", Vector3(16.5, 17.4, 87.6), Vector3(-1.7, 3.98, 70), 43.0],
	["fetos", Vector3(110.3, 3.65, 98.8), Vector3(107.8, 2.95, 96.2), 38.0],
]

const TRACKS := [
	[Vector3(175, 35, 122), Vector3(158, 26, 119), Vector3(124, 11, 85), Vector3(115, 9, 88), 37.0],
	[Vector3(159, 3.95, 85.4), Vector3(151, 3.26, 86.8), Vector3(126, 5.6, 90), Vector3(119, 5.2, 95), 39.0],
	[Vector3(88, 4.77, 80.25), Vector3(97, 4.25, 82.96), Vector3(131, 7.3, 85), Vector3(135, 8.0, 86), 43.0],
	[Vector3(9.4, 5.39, 75.1), Vector3(11.9, 5.24, 76.4), Vector3(1.0, 5.19, 72.4), Vector3(6, 5.08, 73.3), 34.0],
]

var game
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func _fingerprint() -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for bytes in [game.terrain.heights.to_byte_array(), var_to_bytes(game.vegetation.blockers),
			game.nav.cost.to_byte_array(), game.nav.reach]:
		if not bytes.is_empty(): ctx.update(bytes)
	return ctx.finish().hex_encode()

func _aim(eye: Vector3, target: Vector3, fov: float) -> void:
	game.cam.fov = fov
	game.cam.look_at_from_position(eye, target)
	game.atmosphere.update_height(eye.y, game.terrain.height_at(eye.x, eye.z), 0.0)
	RenderingServer.global_shader_parameter_set("lod_cam", eye)
	game.terrain.ground_mat.set_shader_parameter("camera_position", eye)
	game._t1_frame(0.0)

func _run() -> void:
	var stills := ""
	var sequence := ""
	var expected := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stills="): stills = arg.trim_prefix("--stills=")
		if arg.begins_with("--sequence="): sequence = arg.trim_prefix("--sequence=")
		if arg.begins_with("--expect="): expected = arg.trim_prefix("--expect=")
	if sequence != "": seed(147)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	var initial := _fingerprint()
	print("Terrain, blockers, navigation and reach: ", initial)
	_check(expected == "" or initial == expected, "Checkpoint mismatch")
	_check(game.vegetation.blockers.size() == 469, "Unexpected number of obstacles")
	if stills != "" or sequence != "":
		if DisplayServer.get_name() == "headless" or (stills != "" and sequence != ""):
			push_error("Choose one capture mode and use a graphics device")
			quit(1)
			return
		game.indicators = false
		game.troops.set_xray(false)
		for c in game.get_children():
			if c is CanvasLayer: c.visible = false
		if stills != "":
			await _stills(stills)
		else:
			await _sequence(sequence)
	else:
		for preset in ["low", "high", "medium"]:
			game._apply_quality(preset)
			for refine in [false, true]:
				game._set_refine(refine)
				game._set_b(refine)
				_check(_fingerprint() == initial, "Geometry changed on " + preset)
				_check(game.vegetation.preset == preset and game.atmosphere.preset == preset, "Preset mismatch")
				_check(game.vegetation.b_refine == refine, "Undergrowth toggle mismatch")
			print("Checked ", preset)
	print("Failures: ", failures)
	quit(1 if failures else 0)

func _stills(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(path)
	for view in VIEWS:
		_aim(view[1], view[2], view[3])
		for i in 2: await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		_check(img.save_png(path.path_join(view[0] + ".png")) == OK, "Could not save " + view[0])
		print(view[0], "  ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				" draws  ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " primitives")

func _sequence(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(path)
	for i in TRACKS.size():
		var track: Array = TRACKS[i]
		if i == 3: game.match_node.begin_battle()
		for f in range(-2, 36):
			var u := clampf(float(f) / 35.0, 0.0, 1.0)
			_aim(track[0].lerp(track[1], u), track[2].lerp(track[3], u), track[4])
			await RenderingServer.frame_post_draw
			if f >= 0:
				var file := path.path_join("%d_%04d.jpg" % [i, f])
				_check(root.get_texture().get_image().save_jpg(file, .97) == OK, "Could not save " + file)
