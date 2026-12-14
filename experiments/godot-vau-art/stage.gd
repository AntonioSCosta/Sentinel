extends Node2D
const Valley = preload("res://valley.gd")
const FX = preload("res://weather.gd")
const START = Vector2(347, 253)
const HOME = Vector2(480, 270)
const SHADOW = preload("res://art/shadow.png")
const LIGHT = preload("res://art/light.png")
const SHEETS = [preload("res://art/people24.png"), preload("res://art/people32.png")]
var ground = Valley.new()
var depth = Node2D.new()
var grade = ShaderMaterial.new()
var camera = Camera2D.new()
var effects = FX.new()
var grid = AStarGrid2D.new()
var rng = RandomNumberGenerator.new()
var hud = Label.new()
var canopies = []
var wind = []
var glows = []
var hot = [true, true, true]
var moving = []
var route = PackedVector2Array()
var hero: Node2D
var convoy: Node2D
var standard: Node2D
var t = 0.0
var count = 75
var size_px = 32
var weather = 0
var stopped = false
var drag = false
var campfires = []
var pt = OS.get_locale_language() == "pt"
var capture = false
var hovered = -1


func _ready():
	rng.seed = 147
	ground.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	add_child(ground)
	depth.y_sort_enabled = true
	add_child(depth)
	grade.shader = preload("res://light.gdshader")
	ground.material = grade
	add_child(camera)
	camera.position = HOME
	effects.stage = self
	add_child(effects)
	var layer = CanvasLayer.new()
	add_child(layer)
	layer.add_child(hud)
	hud.position = Vector2(10, 508)
	hud.add_theme_font_size_override("font_size", 12)
	hud.add_theme_color_override("font_color", Color("ffe7b0"))
	var bg = StyleBoxFlat.new()
	bg.bg_color = Color("141417e1")
	bg.set_content_margin_all(5)
	bg.content_margin_left = 10
	bg.content_margin_right = 10
	bg.set_corner_radius_all(3)
	hud.add_theme_stylebox_override("normal", bg)
	grid.region = Rect2i(-31, -22, 255, 153)
	grid.cell_size = Vector2(5, 5)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.update()
	for y in range(grid.region.position.y, grid.region.end.y):
		for x in range(grid.region.position.x, grid.region.end.x):
			if Valley.crossing(Vector2(x, y) * 5):
				grid.set_point_solid(Vector2i(x, y))
	landscape()
	populate()
	set_light()
	refresh()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			capture = true
			record.call_deferred(arg.trim_prefix("--capture="))
		if arg == "--test":
			capture = true
			check.call_deferred()


func sprite(parent: Node, tex: Texture2D, p: Vector2, scale_by := 1.0) -> Sprite2D:
	var sp = Sprite2D.new()
	sp.texture = tex
	sp.position = p
	sp.scale = Vector2.ONE * scale_by
	parent.add_child(sp)
	return sp


func block(p: Vector2, w: float, h: float):
	var cell = Vector2i((p / 5).round())
	var d = Vector2i(ceili(w / 10), ceili(h / 10))
	var area = Rect2i(cell - d, d * 2 + Vector2i.ONE).intersection(grid.region)
	if area.has_area():
		grid.fill_solid_region(area)


func prop(id: String, p: Vector2, k := 1.0):
	var tex = load("res://art/%s.png" % id)
	var tree = id in Valley.TREES
	var small = id in Valley.SHRUBS
	var cliff = id in Valley.WALL
	var w = tex.get_width() * k
	var h = tex.get_height() * k
	var shadow = sprite(ground, SHADOW, p + Vector2(w * .13, -h * .075))
	shadow.scale = Vector2(w * (1.64 if tree else 1.24) / 128.0, w * .51 / 64.0)
	shadow.modulate.a = .77 if tree else .6
	if tree:
		var canopy = sprite(ground, tex, p + Vector2(0, -h * .04))
		canopy.offset.y = -tex.get_height() / 2.0
		canopy.transform = Transform2D(Vector2(k, 0), Vector2(-k * .91, k * .52), canopy.position)
		canopy.modulate = Color(.07, .12, .17, .35)
	var sp = sprite(depth, tex, p, k)
	sp.material = grade
	sp.offset.y = -tex.get_height() / 2.0
	if tree or small or id in Valley.ROCKS:
		sp.flip_h = rng.randf() < .5
	if tree or small:
		sp.modulate = Color.WHITE.darkened(rng.randf_range(0, .14))
		wind.append([sp, rng.randf() * 6, .015 if tree else .042])
	if tree or cliff or id in Valley.ROCKS or id == "hut":
		canopies.append([sp, Rect2(p - Vector2(w * .44, h * .91), Vector2(w * .88, h * .91))])
		if tree:
			block(p - Vector2(0, 6), w * .15, 9)
		elif cliff:
			block(p - Vector2(0, h * .37), w * .84, h * .5)
		else:
			block(p - Vector2(0, h * .17), w * .73, h * .25)
	elif id == "fire":
		campfires.append(sp)
	elif id in ["logs", "fence"]:
		block(p - Vector2(0, 3), w * .73, 4)


func glow(p: Vector2, k: float, index: int):
	var sp = sprite(effects, LIGHT, p, k)
	var mat = CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	sp.material = mat
	glows.append([sp, index])


func landscape():
	for i in 235:
		var x = rng.randf_range(-187, 1160)
		var y = rng.randf_range(-115, 694)
		if (
			(y < 0 or y > 605 or x < -5 or x > 973)
			and absf(x - Valley.at(Valley.RIVER, y)) > 85
			and absf(y - Valley.at(Valley.ROAD, x)) > 65
		):
			prop(Valley.TREES[rng.randi_range(0, 5)], Vector2(x, y), rng.randf_range(.66, 1.3))
	for i in 230:
		var x = rng.randf_range(-90, 1080)
		var y = rng.randf_range(-50, 620)
		if absf(y - Valley.at(Valley.ROAD, x)) < 43 or absf(x - Valley.at(Valley.RIVER, y)) < 49:
			continue
		if x > 210 and x < 545 and ((y > 177 and y < 285) or (y > 365 and y < 477)):
			continue
		prop(["heather", "rock", "scrub"][i % 3], Vector2(x, y), rng.randf_range(.22, .52))
	for y in range(-95, 660, 11):
		if absf(y - 115) < 28 or absf(y - 262) < 54:
			continue
		for s in [-1, 1]:
			var p = Vector2(Valley.at(Valley.RIVER, y) + s * rng.randf_range(44, 59), y)
			prop(
				["rock", "reed", "granite", "scrub"][rng.randi_range(0, 3)],
				p,
				rng.randf_range(.3, .75)
			)
	for id in Valley.FEATURES:
		for loc in Valley.FEATURES[id]:
			prop(id, Vector2(loc[0], loc[1]), loc[2] if loc.size() > 2 else 1.0)
	for loc in Valley.HUTS:
		var p = Vector2(loc[0], loc[1])
		prop("hut", p)
		glow(p + Vector2(9, -9), .48, -1)
	for i in Valley.CAMP.size():
		var p = Vector2(Valley.CAMP[i][0], Valley.CAMP[i][1])
		prop("fire", p)
		glow(p - Vector2(0, 8), 1.23, i)
	for loc in [
		[11, 77],
		[47, 55],
		[78, 42],
		[110, 38],
		[142, 37],
		[173, 34],
		[205, 32],
		[239, 44],
		[19, 158],
		[49, 165],
		[80, 169],
		[179, 165],
		[210, 160],
		[240, 156],
		[277, 140],
		[770, 290],
		[802, 287],
		[832, 286]
	]:
		prop("fence", Vector2(loc[0], loc[1]))


func person(role: int, look: int) -> Node2D:
	var root = Node2D.new()
	depth.add_child(root)
	var shadow = sprite(root, SHADOW, Vector2(3, 0))
	var k = size_px / 32.0
	shadow.scale = Vector2(0.255, .16) * k * (1.7 if role >= 7 else 1.0)
	shadow.modulate.a = .84 if role != 9 else 0
	var sp = sprite(root, SHEETS[int(size_px == 32)], Vector2.ZERO)
	sp.hframes = 9
	sp.vframes = 40
	sp.offset.y = 3 - size_px * .875
	root.set_meta("base", (role * 4 + look) * 9)
	sp.frame = root.get_meta("base") + 8
	moving.append(root)
	return root


func populate():
	var old = hero.position if is_instance_valid(hero) else START
	for actor in moving:
		actor.free()
	moving.clear()
	hero = person(0, 0)
	hero.position = old
	for i in range(1, count):
		var row = i <= count * 3 / 5
		var role = (
			(6 if i == 1 else (5 if i % 7 == 0 else 4)) if row else [1, 2, 1, 3, 2, 1, 3][i % 7]
		)
		person(role, (i * 7 + i / 4) % 4)
	convoy = person(8, 0)
	person(7, 1)
	person(7, 0)
	standard = person(9, 0)
	pose(0)
	set_light()


func animate(actor: Node2D, x: float, y: float, flip: bool, frame: int):
	actor.position = Vector2(x, y).round()
	var sp = actor.get_child(1)
	sp.flip_h = flip
	sp.frame = actor.get_meta("base") + frame
	sp.position.y = -1 if frame in [1, 5] else 0


func pose(delta: float):
	var k = size_px / 32.0
	grade.set_shader_parameter("time", t)
	var x_cart = fposmod(478.0 - t * 16, 956.0)
	var n = count * 3 / 5
	var ranks = 1 if n == 15 else (2 if n == 45 else 3)
	var cols = ceili(float(n) / ranks)
	var gap = 121.0
	var spacing = (956.0 - gap) / cols
	var near = Vector2.ZERO
	for i in n:
		var col = i / ranks
		var lane = i % ranks
		var x = (
			fposmod(
				(
					x_cart
					+ gap * .5
					+ 6
					+ col * spacing
					+ (sin(col * .76) * 9 if ranks < 3 else 0)
					+ lane * (14 if ranks == 2 else 8)
				),
				956
			)
			+ 2
		)
		var y = Valley.at(Valley.ROAD, x) + (lane - (ranks - 1) * .5) * 22 + 7 + sin(col * 73) * 2
		animate(moving[i + 1], x, y, true, int(t * 9 + i * 3) % 8)
		if i == 0:
			near = Vector2(x, y)
	animate(standard, near.x - 12 * k, near.y - 12 * k, true, 8)
	var cx = fposmod(x_cart + 18 * k, 956.0)
	animate(convoy, cx, Valley.at(Valley.ROAD, cx) + 9, true, int(t * 9) % 8)
	for i in 2:
		var x = fposmod(x_cart - 25 * k - i * 4, 956.0)
		animate(
			moving[count + 1 + i],
			x,
			Valley.at(Valley.ROAD, x) + i * 17 * k,
			true,
			int(t * 9 + i * 3) % 8
		)
	for i in range(n + 1, count):
		var j = i - n - 1
		var upper = j % 2 == 0
		var index = j / 2
		var rows = 1 if count == 25 else (2 if count == 75 else 4)
		var lane = index % rows
		var col = index / rows
		var phase = t * 1.14 + lane * 1.71 + col * .25
		var x = (
			(223 if upper else 298)
			+ col * (51 if rows == 1 else 32)
			+ lane * (14 if rows == 2 else 7)
		)
		var y = (
			(214 - (x - 250) * .123 if upper else 401 + (x - 298) * .025)
			+ lane * (34 if rows == 2 else 20)
			+ sin(col * 7 + lane) * 5
		)
		if count == 25:
			y += 14
		if upper:
			if y > 225:
				x += -16 if x < 347 else 20
			if x > 387 and y > 225:
				y -= 16
		x += sin(phase) * 8
		y += sin(phase * 1.3) * 2
		var step = int(t * 8 + j * 3) % 8 if absf(cos(phase)) > .26 else 8
		animate(moving[i], x, y, cos(phase) < 0, step)
	var dest = hero.position
	var direction = hero.get_child(1).flip_h
	if route.size() > 0 and delta > 0:
		direction = route[0].x < dest.x if route[0].x != dest.x else direction
		dest = dest.move_toward(route[0], delta * 88)
		if dest == route[0]:
			route.remove_at(0)
	animate(hero, dest.x, dest.y, direction, int(t * 12) % 8 if route.size() > 0 else 8)
	hero.position = dest
	for i in range(1, count):
		var body = moving[i]
		var diff = body.position - hero.position
		body.modulate.a = .39 if absf(diff.x) < 17 and diff.y >= 0 and diff.y < 27 else 1.0
	for pair in canopies:
		var sp = pair[0]
		sp.modulate.a = move_toward(
			sp.modulate.a, .36 if pair[1].has_point(dest) else 1.0, delta * 5
		)
	for item in wind:
		item[0].skew = sin(t * 1.7 + item[1]) * item[2] * (2.1 if weather == 1 else 1.0)
	for item in glows:
		var on = item[1] == -1 or hot[item[1]]
		item[0].modulate.a = ([.17, .43, .98][weather] + sin(t * 12 + item[1]) * .05) if on else 0.0
	effects.queue_redraw()


func refresh():
	var skies = ["Dia", "Chuva", "Noite"] if pt else ["Day", "Rain", "Night"]
	var tips = (
		"Clique  Viriato    WASD  câmara    Roda  zoom    Espaço  pausa    R  centro    H  ocultar"
		if pt
		else "Click  Viriato    WASD  camera    Wheel  zoom    Space  pause    R  centre    H  hide"
	)
	hud.text = (
		"1–3  %s     X  %d px     4–6  %d      ·     %s    L  %s"
		% [skies[weather], size_px, count, tips, "EN" if pt else "PT"]
	)
	if stopped:
		hud.text += "    Ⅱ"


func set_light():
	grade.set_shader_parameter("sky", weather)
	for actor in moving:
		actor.get_child(1).modulate = [Color.WHITE, Color("d4e4ee"), Color("b1c7e7")][weather]
	refresh()


func nearest(p: Vector2) -> Vector2i:
	var cell = Vector2i((p / 5).round())
	for r in 12:
		for i in range(-r, r + 1):
			for j in range(-r, r + 1):
				if maxi(absi(i), absi(j)) != r:
					continue
				var c = cell + Vector2i(i, j)
				if grid.is_in_boundsv(c) and not grid.is_point_solid(c):
					return c
	return Vector2i(-999, -999)


func walk_to(p: Vector2):
	var a = nearest(hero.position)
	var b = nearest(p)
	if grid.is_in_boundsv(a) and grid.is_in_boundsv(b):
		route = grid.get_point_path(a, b)
		if route.size() > 1:
			route.remove_at(0)


func clamp_view():
	var half = HOME / camera.zoom
	camera.position = camera.position.clamp(Valley.BOUNDS.position + half, Valley.BOUNDS.end - half)


func _input(e):
	if capture:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_1, KEY_2, KEY_3:
				weather = e.keycode - KEY_1
				set_light()
			KEY_4, KEY_5, KEY_6:
				count = [25, 75, 150][e.keycode - KEY_4]
				populate()
			KEY_X:
				size_px = 56 - size_px
				populate()
			KEY_SPACE:
				stopped = not stopped
			KEY_T:
				t = 0.0
				route.clear()
				hero.position = START
				hero.get_child(1).flip_h = false
			KEY_H:
				hud.visible = not hud.visible
			KEY_L:
				pt = not pt
			KEY_R:
				camera.position = HOME
				camera.zoom = Vector2.ONE
		refresh()
	if e is InputEventMouseButton:
		if e.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			drag = e.pressed
		elif e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			if hovered >= 0:
				hot[hovered] = not hot[hovered]
				campfires[hovered].modulate = Color.WHITE if hot[hovered] else Color(.36, .43, .48)
			else:
				walk_to(get_global_mouse_position())
		elif e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var before = get_global_mouse_position()
			camera.zoom = (
				Vector2.ONE
				* clampf(
					camera.zoom.x + (0.25 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -0.25),
					.8,
					3
				)
			)
			camera.force_update_scroll()
			camera.position += before - get_global_mouse_position()
			clamp_view()
	if e is InputEventMouseMotion:
		if drag:
			camera.position -= e.relative / camera.zoom
			clamp_view()
		hovered = -1
		for i in Valley.CAMP.size():
			var site = Valley.CAMP[i]
			if get_global_mouse_position().distance_to(Vector2(site[0], site[1] - 8)) < 15:
				hovered = i
		Input.set_default_cursor_shape(
			Input.CURSOR_POINTING_HAND if hovered >= 0 else Input.CURSOR_ARROW
		)


func _process(delta):
	if capture:
		return
	var move = Vector2(
		int(Input.is_key_pressed(KEY_D)) - int(Input.is_key_pressed(KEY_A)),
		int(Input.is_key_pressed(KEY_S)) - int(Input.is_key_pressed(KEY_W))
	)
	camera.position += move.normalized() * delta * 305 / camera.zoom
	clamp_view()
	if not stopped:
		t += delta
		pose(delta)
	else:
		pose(0)


func check():
	var ok = true
	for n in [25, 75, 150]:
		for s in [24, 32]:
			count = n
			size_px = s
			populate()
			t = 2.5
			pose(.05)
			ok = ok and moving.size() == n + 4
			for i in n:
				ok = ok and moving[i].get_meta("base") < 7 * 36
	for pair in [[Vector2(435, 115), Vector2(675, 115)], [Vector2(500, 282), Vector2(730, 217)]]:
		hero.position = pair[0]
		walk_to(pair[1])
		var via = false
		for p in route:
			ok = ok and not Valley.crossing(p)
			if absf(p.x - Valley.at(Valley.RIVER, p.y)) < 6 and absf(p.y - pair[0].y) < 42:
				via = true
		print("crossing ", pair, " path ", route.size(), " via ", via)
		ok = ok and via
		for f in 500:
			pose(.05)
		ok = ok and hero.position.distance_to(pair[1]) < 11
	print("VAU CHECK ", ok)
	get_tree().quit(0 if ok else 1)


func record(folder: String):
	hud.visible = false
	var motion = "--motion" in OS.get_cmdline_user_args()
	var weather_reel = "--skies" in OS.get_cmdline_user_args()
	for n in [75] if weather_reel else [25, 75, 150]:
		for s in [32] if weather_reel else [24, 32]:
			for sky in [0, 1, 2] if n == 75 and s == 32 and not motion else [0]:
				count = n
				size_px = s
				weather = sky
				set_light()
				populate()
				hero.position = START
				if weather_reel:
					walk_to(Vector2(507, 288))
				var frames = 96 if motion or weather_reel else 1
				for f in frames:
					t = 1.0 + f / 24.0
					pose(1.0 / 24)
					await RenderingServer.frame_post_draw
					var frame = get_viewport().get_texture().get_image()
					var path = folder + "/%d-%d-%d-%03d" % [n, s, sky, f]
					if frames > 1:
						frame.save_jpg(path + ".jpg", .985)
					else:
						frame.save_png(path + ".png")
	get_tree().quit()
