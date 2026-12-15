extends SceneTree
## Records real gameplay of the playable Oxthraca scene with the real controller and renderer.
##   godot --path . --resolution 1280x720 -s res://tools/record_oxthraca_exploration.gd -- --out=<dir> [--stills=<dir>]
## Frames are PNGs for tools/playtest_gif.py. The tour only sets movement input, presses the same interaction path as
## the player and zooms the camera; it changes no rule and draws no overlay.

const SCENE := "res://scenes/oxthraca_exploration.tscn"
const CAPTURE_DT := 1.0 / 12.0
const FRAME_WIDTH := 960
const STATE := "user://oxthraca_record/visit_state.json"
const EXIT := "user://oxthraca_record/exit_result.json"

var out_dir := "user://oxthraca_frames"
var still_dir := ""
var scene
var nav: Nav2D
var steps: Array = []
var step_i := 0
var step_time := 0.0
var path := PackedVector2Array()
var path_i := 0
var done := false
var frame := 0
var pending_still := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.get_slice("=", 1)
		elif a.begins_with("--stills="):
			still_dir = a.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	if not still_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(still_dir))
	for p: String in [STATE, EXIT]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	var packed: PackedScene = load(SCENE)
	scene = packed.instantiate()
	scene.set("state_path", STATE)
	scene.set("exit_path", EXIT)
	scene.set("visit_id", "visit-0301")
	root.add_child(scene)
	_run.call_deferred()


func _run() -> void:
	await process_frame
	nav = Nav2D.new(scene.map)
	_build_steps()
	var started := Time.get_ticks_msec()
	var last := started
	var capture := 0.0
	while not done and Time.get_ticks_msec() - started < 90000:
		await process_frame
		var now := Time.get_ticks_msec()
		var dt := minf(float(now - last) / 1000.0, 0.1)
		last = now
		_tick(dt)
		capture += dt
		if not pending_still.is_empty():
			await RenderingServer.frame_post_draw
			_save_still(pending_still)
			pending_still = ""
		if capture >= CAPTURE_DT:
			capture = 0.0
			await RenderingServer.frame_post_draw
			_save_frame()
	await RenderingServer.frame_post_draw
	if not pending_still.is_empty():
		_save_still(pending_still)
	print("recorded %d frames to %s" % [frame, out_dir])
	quit()


func _build_steps() -> void:
	var gate := _approach(_discovery("oxthraca-ruins.discovery.gate-stone").px)
	var hearth := _approach(_discovery("oxthraca-ruins.discovery.cold-hearth").px)
	var granary := _approach(_discovery("oxthraca-ruins.discovery.old-granary").px)
	var chief := _approach(_discovery("oxthraca-ruins.discovery.chief-house").px)
	steps = [
		{"wait": 2.2},
		{"still": "01-arrival"},
		{"walk": gate, "until": 10.0},
		{"still": "02-gate-stone"},
		{"act": true},
		{"wait": 1.8},
		{"walk": hearth, "until": 10.0},
		{"act": true},
		{"wait": 1.6},
		{"still": "03-cold-hearth"},
		{"zoom": 0.82},
		{"wait": 0.9},
		{"zoom": 1.0 / 0.82},
		{"wait": 0.6},
		{"walk": granary, "until": 9.0},
		{"still": "04-granary"},
		{"act": true},
		{"wait": 1.3},
		{"walk": chief, "until": 9.0},
		{"act": true},
		{"wait": 1.5},
		{"walk": Vector2(504.0, 386.0), "until": 12.0},
		{"wait": 0.6},
		{"walk": Vector2(23.0, 384.0), "until": 8.0, "timeout": 45.0},
		{"still": "05-west-exit"},
		{"act": true},
		{"wait": 2.8},
		{"still": "06-visit-closed"},
	]


func _tick(dt: float) -> void:
	if step_i >= steps.size():
		done = true
		scene.clear_scripted_input()
		return
	var step: Dictionary = steps[step_i]
	if step.has("wait"):
		step_time += dt
		if step_time >= float(step.wait):
			_next()
	elif step.has("walk"):
		var target: Vector2 = step.walk
		if path.is_empty():
			path = nav.find_path(scene.avatar.position, target)
			path_i = 0
			if path.is_empty():
				print("no path to %s" % str(target))
				_next()
				return
		while path_i < path.size() and scene.avatar.position.distance_to(path[path_i]) < 6.0:
			path_i += 1
		if path_i >= path.size() or scene.avatar.position.distance_to(target) <= float(step.get("until", 8.0)):
			scene.clear_scripted_input()
			_next()
			return
		scene.set_scripted_input((path[path_i] - scene.avatar.position).normalized())
		step_time += dt
		if step_time > float(step.get("timeout", 25.0)):
			print("walk timed out near %s" % str(scene.avatar.position))
			scene.clear_scripted_input()
			_next()
	elif step.has("act"):
		scene.try_interact()
		_next()
	elif step.has("zoom"):
		scene.adjust_zoom(float(step.zoom))
		_next()
	elif step.has("still"):
		pending_still = "res://docs/oxthraca-playable/%s.png" % str(step.still) if still_dir.is_empty() \
			else "%s/%s.png" % [still_dir, str(step.still)]
		_next()


func _next() -> void:
	step_i += 1
	step_time = 0.0
	path = PackedVector2Array()
	path_i = 0


func _discovery(id: String) -> Dictionary:
	for d: Dictionary in scene.discoveries:
		if str(d.id) == id:
			return d
	return {}


## A walkable point within reach of a discovery or exit, so the figure stops beside the object, not inside it.
func _approach(point: Vector2) -> Vector2:
	for radius: float in [10.0, 14.0, 18.0, 22.0, 26.0, 0.0]:
		for k in 16:
			var candidate: Vector2 = point + Vector2.from_angle(float(k) * TAU / 16.0) * radius
			if not scene.map.passable(candidate):
				continue
			if scene.avatar.position.distance_to(candidate) < 8.0:
				return candidate
			if not nav.find_path(scene.avatar.position, candidate).is_empty():
				return candidate
	return point


func _save_frame() -> void:
	var img := root.get_viewport().get_texture().get_image()
	img.resize(FRAME_WIDTH, int(FRAME_WIDTH * 9.0 / 16.0), Image.INTERPOLATE_LANCZOS)
	img.save_png("%s/frame_%04d.png" % [out_dir, frame])
	frame += 1


func _save_still(name: String) -> void:
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(name)
	print("still ", name)
