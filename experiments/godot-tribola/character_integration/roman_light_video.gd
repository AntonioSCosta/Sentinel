extends SceneTree
## Roman Light V1 review videos at game speed, next to Roman Heavy V2:
##   godot --path . -s res://character_integration/roman_light_video.gd --write-movie out.avi --fixed-fps 30 -- --shot=<name>
## comparacao  every state side by side, camera moving from 3/4 front to side (and back for the gaits)
## livre-light / livre-heavy  one unit driven across the floor: gait changes, turns, guard, throws, sword, block, hit, death
## detalhe     close orbit on the velite with its equipment: guard, throw, attack, block
## sem-ik      the light's free run again with the foot IK off, for comparison

const Demo := preload("res://character_integration/roman_light_demo.tscn")
const FPS := 30.0

var demo


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_size(Vector2i(1280, 720))
	demo = Demo.instantiate()
	demo.capturing = true
	root.add_child(demo)
	await process_frame
	demo.help.hide()
	var shot := "comparacao"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--shot="):
			shot = argument.trim_prefix("--shot=")
	match shot:
		"comparacao":
			for state: String in ["idle", "walk", "run", "sprint", "guard", "defrun"]:
				demo.set_state(state)
				await _orbit(0.5, PI * 0.5, 3.0, 4.6)
				if state in ["walk", "run", "sprint"]:
					await _orbit(PI * 0.85, PI, 1.5, 4.6)
			for state: String in ["throw", "block", "attack", "hit", "death"]:
				demo.reset_units()
				demo.set_state("guard")
				await _orbit(0.6, 0.6, 0.5, 4.8)
				demo.set_state(state)
				await _orbit(0.6, 1.2, 3.6 if state != "death" else 3.0, 4.8)
		"livre-light", "livre-heavy", "sem-ik":
			if shot == "sem-ik":
				for unit in demo.units:
					unit.feet.enabled = false
			await _drive(0 if shot != "livre-heavy" else 1)
		"detalhe":
			demo.reset_units()
			demo.units[1].visible = false
			for state: String in ["guard", "throw", "guard", "attack", "block"]:
				demo.units[0].play(state)
				await _orbit(demo.orbit, demo.orbit + 1.3, 3.2, 2.6)
	quit()


func _orbit(from: float, to: float, seconds: float, distance: float) -> void:
	demo.distance = distance
	var frames := int(seconds * FPS)
	for frame in frames:
		demo.orbit = lerpf(from, to, float(frame) / frames)
		await process_frame


## Scripted free-mode run: [seconds, world heading in degrees or null to stop, gait, action].
func _drive(index: int) -> void:
	demo.free_mode = true
	demo.reset_units()
	demo.driven = index
	var unit = demo.units[index]
	for other in demo.units:
		other.visible = other == unit
	var plan := [
		[1.5, null, "", ""], [3.0, 0.0, "walk", ""], [2.5, 0.0, "run", ""], [3.0, 0.0, "sprint", ""],
		[2.0, 70.0, "run", ""], [2.0, 160.0, "walk", ""], [1.5, null, "", ""],
		[0.6, null, "", "guard"], [2.5, 200.0, "walk", ""], [1.2, null, "", ""], [0.3, null, "", "guard"],
		[2.8, null, "", "throw"], [2.8, null, "", "throw"], [2.8, null, "", "throw"],
		[3.2, null, "", "attack"], [1.8, null, "", "block"], [0.8, null, "", "unblock"],
		[2.2, null, "", "hit"], [1.0, null, "", ""], [3.5, null, "", "death"],
	]
	demo.distance = 5.2
	for step: Array in plan:
		match step[3]:
			"guard": demo.guard_mode = not demo.guard_mode
			"unblock": unit.play(unit.home)
			"throw", "attack", "block", "hit", "death":
				if unit.can(step[3]):
					unit.play(step[3])
		var moving: bool = step[1] != null
		var keys := {"move": Vector2(0, -1) if moving else Vector2.ZERO, "run": step[2] in ["run", "sprint"],
			"sprint": step[2] == "sprint"}
		if moving:
			keys["dir"] = Vector3(sin(deg_to_rad(step[1])), 0, cos(deg_to_rad(step[1])))
		for frame in int(step[0] * FPS):
			demo.drive(unit, 1.0 / FPS, keys)
			demo.orbit = lerp_angle(demo.orbit, unit.rotation.y + PI * 0.62, 0.04)  # follow from the 3/4 side
			await process_frame
