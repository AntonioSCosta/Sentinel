extends SceneTree
## EXPERIMENTAL capture of the Lusitanian Heavy V1.5 in the real game (feature/lusitanian-heavy-v15-integration).
## Loads scenes/main.tscn as the game does (same terrain, lighting, Match, UnitFactory, PresentationBridge), hides the
## HUD and the silhouettes, and only places the camera; every frame is the game's own render, saved as a JPG.
## Modes:
##   solo     one LH on the duel ground, the facade driven by hand: idle, walk, run, guard, thrusts, block, hits,
##            defensive run, death (the battle is stopped and hidden)
##   duel / skirmish / slope / group10 / group30 / group60: the lh_* scenarios, played by the AI, camera follows
##   ambush   the Tribola ambush with --lh: the Lobos ordered onto the column head (as main.gd's melee film)
## usage (from experiments/godot-tribola, a display or xvfb-run, any Vulkan device):
##   godot --path . --fixed-fps 30 --resolution 960x540 -s res://character_integration/capture_lh.gd -- \
##     --cap=<mode> --cap-dir=<abs dir> [--cap-seconds=20] [--scenario=lh_duel_1v1 --lh-strict | --lh --lh-strict]
## The scenario and --lh flags are main.gd's own; this script reads only --cap*.

const LH_OUTFIT := "guerreiro_pesado"

var main: Node
var mode := ""
var dir := ""
var seconds := 20.0
var frame := 0
var yaw := 0.6
var focus := Vector3.INF


class Mover extends Node3D:
	var speed_now := 0.0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--cap="): mode = arg.substr(6)
		elif arg.begins_with("--cap-dir="): dir = arg.substr(10)
		elif arg.begins_with("--cap-seconds="): seconds = float(arg.substr(14))
	DirAccess.make_dir_recursive_absolute(dir)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	_run.call_deferred()


func _run() -> void:
	for f in 5:
		await process_frame
	# without --scenario the game opens on the menu, paused; the match is already set up with its fixed seed
	main.shell.set_automated(true)
	main.set_paused(false)
	main.hud.visible = false
	main.hud_perf.visible = false
	if main.hud_mode != null:
		main.hud_mode.visible = false
	main.indicators = false
	main.troops.set_xray(false)
	main._cam_lock = true
	if mode == "solo":
		await _solo()
	else:
		await _battle()
	quit()


func _shot() -> void:
	await process_frame
	var img: Image = root.get_texture().get_image()
	img.save_jpg(dir.path_join("f%05d.jpg" % frame), 0.9)
	frame += 1


func _look(at: Vector3, dist: float, height: float, turn: float, follow := 0.08) -> void:
	focus = at if focus == Vector3.INF else focus.lerp(at, follow)
	yaw += turn
	var cam: Camera3D = main.cam
	var eye := focus + Vector3(sin(yaw), 0.0, cos(yaw)) * dist
	eye.y = maxf(focus.y + height, main.terrain.height_at(eye.x, eye.z) + 0.6)
	cam.global_position = eye
	cam.look_at(focus + Vector3.UP * 0.9, Vector3.UP)


func _lh_agents() -> Array:
	return main.match_node.agents.filter(func(a): return a.outfit == LH_OUTFIT)


## The scenarios and the ambush: the AI plays; the camera keeps the LH that are fighting (else all LH) in frame.
func _battle() -> void:
	var m: Match = main.match_node
	var dist: float = {"duel": 4.6, "skirmish": 7.5, "slope": 7.5, "group10": 10.0, "group30": 15.0, "group60": 20.0,
		"ambush": 11.0}.get(mode, 8.0)
	if mode == "ambush":
		var lobos: Squad = m.lus[0]
		var x := 30.0
		m.place_squad(lobos, Vector2(x, main.valley.road_z(x) + 11.0))
		m.begin_battle()
	var ordered := false
	var t := 0.0
	while t < seconds:
		if mode == "ambush" and not ordered and m.time > 3.0:
			for r in m.rom:
				if not r.scouts and r.count() > 0:
					m.order_attack(m.lus[0], r)
					ordered = true
					break
		var lhs := _lh_agents()
		var near := lhs.filter(func(a): return a.alive and a.target != null and a.target.alive and a.p2().distance_to(a.target.p2()) < 4.0)
		var pick: Array = near if not near.is_empty() else lhs.filter(func(a): return a.alive)
		if pick.is_empty():
			pick = lhs
		var c := Vector3.ZERO
		for a in pick:
			c += a.global_position
		_look(c / maxf(pick.size(), 1.0), dist, dist * 0.42, 0.0035)
		await _shot()
		t += 1.0 / 30.0
		if m.phase != "battle" and t > 3.0 and t > seconds - 4.0:
			break


## One LH on its own, the facade driven the way Agent and PresentationBridge drive it.
func _solo() -> void:
	var m: Match = main.match_node
	m.set_process(false)
	for a in m.agents:
		a.visible = false
	# along the road (no trees on it), walking east; the camera stays over the road ahead and to the side
	var x := 160.0
	var valley: Valley = main.valley
	var mover := Mover.new()
	main.add_child(mover)
	mover.position = Vector3(x, main.terrain.height_at(x, valley.road_z(x)), valley.road_z(x))
	var body: Node3D = main.body_factory.make("lus", "warrior", LH_OUTFIT, 0)
	mover.add_child(body)
	var facade: AnimationPlayer = body.get_node("Anim")
	# [facade clip, seconds (-1: until the one-shot ends), ground speed m/s]
	var plan := [["Idle", 2.5, 0.0], ["Walk", 3.0, 1.47], ["Jog_Fwd", 2.0, 4.6], ["Idle_Shield", 1.4, 0.0],
		["Sword_Regular_A", -1.0, 0.0], ["Idle_Shield", 0.5, 0.0], ["Sword_Regular_B", -1.0, 0.0],
		["Idle_Shield", 0.5, 0.0], ["Shield_OneShot", -1.0, 0.0], ["Idle_Shield", 0.6, 0.0], ["Hit_Chest", 0.6, 0.0],
		["Idle_Shield", 0.4, 0.0], ["Hit_Knockback", 0.9, 0.0], ["Idle_Shield", 0.6, 0.0], ["Jog_Fwd", 1.5, 4.6],
		["Idle_Shield", 0.8, 0.0], ["Death01", 3.2, 0.0]]
	for step: Array in plan:
		facade.play(step[0])
		mover.speed_now = step[2]
		var t := 0.0
		while (step[1] < 0.0 and facade.is_playing() and t < 4.0) or (step[1] >= 0.0 and t < step[1]):
			var dir := Vector2(1.0, valley.road_z(x + 0.5) - valley.road_z(x - 0.5)).normalized()
			mover.rotation.y = atan2(dir.x, dir.y)  # the body faces +Z: yaw from the road's heading
			if step[2] > 0.0:
				x += dir.x * step[2] / 30.0
				var z := valley.road_z(x)
				mover.position = Vector3(x, main.terrain.height_at(x, z), z)
			# three-quarter front view from over the road: 40 degrees off the heading, slowly swinging
			var side := 0.7 + 0.25 * sin(frame / 90.0)
			var view := dir.rotated(-side)
			yaw = atan2(view.x, view.y)
			_look(mover.global_position, 3.8, 0.75, 0.0, 0.35)
			await _shot()
			t += 1.0 / 30.0
