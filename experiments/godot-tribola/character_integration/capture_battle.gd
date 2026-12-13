extends SceneTree
## EXPERIMENTAL capture of the integrated Tribola battle (feature/tribola-full-battlefield): the Roman column with the
## supply cart, its yoke and the draft ox V1, the Lusitanians on the slopes, the ambush and the melee.
## Loads scenes/main.tscn as the game does and only places the camera; every frame is the game's own render.
## Modes:
##   aerial   high over the column as it marches (no attack)
##   convoy   three-quarter tracking shot on the cart and its oxen
##   ox       close side shot of the yoked pair walking
##   yoke     low, ahead of the pair and between them: the yoke on the necks and its ring on the drawbar tip
##   ground   eye-level camera at the roadside, the column passes
##   cine     one take, 40 s: aerial descent, the cart, the roadside, the Lobos (ordered onto the column at 5 s from
##            the game's own ambush position) coming down the slope, then the melee nearest the cart
## usage (from experiments/godot-tribola, xvfb-run or a display):
##   godot --path . --fixed-fps 30 --resolution 960x540 -s res://character_integration/capture_battle.gd -- \
##     --cap=<mode> --cap-dir=<abs dir> [--cap-seconds=N] [--lh]
## --lh is main.gd's own (the Lusitanian Heavy V1.5 for the heavy warriors).

var main: Node
var mode := ""
var dir := ""
var seconds := 12.0
var frame := 0
var focus := Vector3.INF
var eye_s := Vector3.INF
const CINE_ORDER_S := 5.0       # from the game's ambush position the Lobos reach the column ~23 s later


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
	var m: Match = main.match_node
	print("cart ox: ", "V1" if m.cart.ox_fallback == "" else "FALLBACK " + m.cart.ox_fallback)
	# every mode keeps the ambush where the game puts it; cine orders the Lobos onto the column at CINE_ORDER_S
	m.begin_battle()
	await _take()
	quit()


func _shot() -> void:
	await process_frame
	var img: Image = root.get_texture().get_image()
	img.save_jpg(dir.path_join("f%05d.jpg" % frame), 0.9)
	frame += 1


## Camera at `eye` looking at `at`, both eased (k per frame) so cuts inside a mode stay smooth.
func _cam(eye: Vector3, at: Vector3, k := 0.06) -> void:
	focus = at if focus == Vector3.INF else focus.lerp(at, k)
	eye_s = eye if eye_s == Vector3.INF else eye_s.lerp(eye, k)
	var e := eye_s
	e.y = maxf(e.y, main.terrain.height_at(e.x, e.z) + 0.5)
	var cam: Camera3D = main.cam
	cam.global_position = e
	cam.look_at(focus, Vector3.UP)


func _cart_frame() -> Array:
	var c: Cart = main.match_node.cart
	var fwd := Vector3(sin(c.rotation.y), 0, cos(c.rotation.y))
	var right := Vector3(fwd.z, 0, -fwd.x)
	return [c.global_position, fwd, right]


func _melee_centre() -> Vector3:
	var m: Match = main.match_node
	var fighting := m.agents.filter(func(a): return a.alive and a.target != null and a.target.alive and a.p2().distance_to(a.target.p2()) < 4.0)
	if fighting.is_empty():
		return Vector3.INF
	var cart_p: Vector3 = m.cart.global_position
	fighting.sort_custom(func(a, b): return a.global_position.distance_to(cart_p) < b.global_position.distance_to(cart_p))
	var c := Vector3.ZERO
	var n := mini(fighting.size(), 6)
	for i in n:
		c += fighting[i].global_position
	return c / n


func _take() -> void:
	var m: Match = main.match_node
	var t := 0.0
	var ordered := false
	while t < seconds:
		var cf := _cart_frame()
		var cp: Vector3 = cf[0]
		var fwd: Vector3 = cf[1]
		var right: Vector3 = cf[2]
		match mode:
			"aerial":
				_cam(cp - fwd * 10.0 + right * 22.0 + Vector3.UP * 30.0, cp + fwd * 8.0, 0.04)
			"convoy":
				var a := 0.9 - 0.05 * t   # swings from ahead-left toward the side
				var off := fwd * cos(a) * 7.5 + right * -sin(a) * 7.5
				_cam(cp + off + Vector3.UP * 2.4, cp + fwd * 1.6 + Vector3.UP * 0.9)
			"ox":
				_cam(cp + fwd * 2.6 - right * 4.6 + Vector3.UP * 1.1, cp + fwd * 2.6 + Vector3.UP * 0.8, 0.12)
			"yoke":
				_cam(cp + fwd * 5.2 - right * 0.9 + Vector3.UP * 0.75, cp + fwd * 2.9 + Vector3.UP * 0.95, 0.2)
			"ground":
				if ground_eye == Vector3.INF:
					var gx: float = cp.x + 16.0
					ground_eye = Vector3(gx, 0, main.valley.road_z(gx) - 5.5)
					ground_eye.y = main.terrain.height_at(ground_eye.x, ground_eye.z) + 1.6
				_cam(ground_eye, cp + Vector3.UP * 1.2, 0.05)
			"cine":
				_cine(t, cp, fwd, right)
				if not ordered and t > CINE_ORDER_S:
					for r in m.rom:
						if not r.scouts and r.count() > 0:
							m.order_attack(m.lus[0], r)
							ordered = true
							break
		if frame % 30 == 0:
			print("t %.0f cart moving %s station %.1f yoke y %.3f" % [t, m.cart.moving, m.cart.station, m.cart._yoke.position.y])
		await _shot()
		t += 1.0 / 30.0


var ground_eye := Vector3.INF

## cine, one take: the column from above (0-6 s), the cart and its oxen (6-13), eye level at the roadside (13-17),
## the Lobos coming down the slope (17-27), then the melee nearest the cart.
func _cine(t: float, cp: Vector3, fwd: Vector3, right: Vector3) -> void:
	if t < 6.0:
		var h := lerpf(34.0, 12.0, smoothstep(0.0, 6.0, t))
		_cam(cp - fwd * 6.0 + right * 18.0 + Vector3.UP * h, cp + fwd * 4.0, 0.05)
	elif t < 13.0:
		_cam(cp + fwd * 5.5 - right * 5.0 + Vector3.UP * 2.0, cp + fwd * 2.0 + Vector3.UP * 0.9, 0.05)
	elif t < 17.0:
		if ground_eye == Vector3.INF:
			var gx: float = cp.x + 10.0
			ground_eye = Vector3(gx, 0, main.valley.road_z(gx) + 6.0)
			ground_eye.y = main.terrain.height_at(ground_eye.x, ground_eye.z) + 1.7
		_cam(ground_eye, cp + Vector3.UP * 1.3, 0.05)
	elif t < 27.0:
		var c2: Vector2 = main.match_node.lus[0].centroid()
		var lc := Vector3(c2.x, main.terrain.height_at(c2.x, c2.y), c2.y)
		_cam(lc + Vector3(-9.0, 5.0, 7.0), lc + Vector3.UP * 0.9, 0.05)
	else:
		var mc := _melee_centre()
		var at := mc if mc != Vector3.INF else cp
		_cam(at - fwd * 4.0 + right * 7.0 + Vector3.UP * 3.0, at + Vector3.UP * 0.9, 0.05)
