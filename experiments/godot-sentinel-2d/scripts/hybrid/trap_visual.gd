extends Node2D
## Original, deterministic 2D trap animation. No physics or random state is
## advanced here: every frame is evaluated from the simulation clock.
const HAY_RADIUS := 15.0
const ROCK_COUNT := 9

var object: HybridSim.WorldObject
var elapsed := 0.0
var fire_progress := 0.0
var tint := Color.WHITE
var _rock: Texture2D
var _granite: Texture2D
var _fire: Texture2D

func setup(o: HybridSim.WorldObject) -> void:
	object = o
	_rock = VauArt.tex("rock")
	_granite = VauArt.tex("granite")
	_fire = VauArt.tex("fire")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func sync(sim: HybridSim, sky: Color) -> void:
	tint = sky
	elapsed = sim.rockfall_elapsed(object) if object.kind == "rock_trap" else (HybridSim.FIRE_ROLL_TRAVEL_S + HybridSim.FIRE_ROLL_BURN_S - object.active_t if object.used else 0.0)
	fire_progress = sim.fire_roll_progress(object, object.active_t) if object.used else 0.0
	# Depth follows the moving hazard; local drawing uses world coordinates
	# transformed relative to this origin.
	position = (object.pos.lerp(object.impact_pos, minf(elapsed / HybridSim.ROCKFALL_TRAVEL_S, 1.0)) if object.kind == "rock_trap" else sim.fire_roll_pos(object)) if object.used else object.pos
	queue_redraw()

static func _noise(i: int) -> float:
	return fposmod(sin(float(i + 1) * 127.1) * 43758.5453, 1.0)

static func stone_progress(i: int, t: float) -> float:
	var delay := float(i % 5) * 0.085
	var duration := HybridSim.ROCKFALL_TRAVEL_S - delay - (_noise(i + 27) * 0.28 if i != 0 else 0.0)
	var u := clampf((t - delay) / duration, 0.0, 1.0)
	return u * u * (1.45 - 0.45 * u)

static func stone_ground(i: int, origin: Vector2, target: Vector2, t: float) -> Vector2:
	var lateral := origin.direction_to(target).orthogonal()
	if lateral.is_zero_approx(): lateral = Vector2.RIGHT
	var start := origin + Vector2.from_angle(float(i) * 2.4) * (4.0 + _noise(i + 3) * 13.0)
	var end := target + Vector2.from_angle(float(i) * 2.4 + 0.5) * (5.0 + _noise(i + 18) * 30.0)
	var u := stone_progress(i, t)
	return start.lerp(end, u) + lateral * sin(u * PI) * (float(i % 3) - 1.0) * 15.0

## Small original pixel-art icon for the trap selector. The larger in-world
## sphere is animated with the same straw and flame colour palette below.
static func straw_icon() -> Texture2D:
	var img := Image.create_empty(36, 36, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	for y in range(36):
		for x in range(36):
			var p := Vector2(x, y) - Vector2(18, 22)
			var r := p.length()
			if r <= 11.0:
				var grain := _noise(x + y * 36)
				var arc := 0.5 + 0.5 * sin(p.angle() * 13.0 + r * 2.4)
				var shade := clampf(0.45 + arc * 0.24 + grain * 0.15 - r * 0.016, 0.0, 1.0)
				var col := Color(0.35, 0.21, 0.06).lerp(Color(1.0, 0.78, 0.36), shade)
				if r >= 10.1: col = col.darkened(0.36)
				img.set_pixel(x, y, col)
			if y < 22 and absf(p.x) < 10.0:
				var h := 8.0 + 13.0 * absf(sin(float(x) * 1.31))
				if float(22 - y) < h and absf(p.x) < 9.0 - (22.0 - y) * 0.25:
					img.set_pixel(x, y, Color(1.0, 0.69, 0.16) if float(22 - y) < h * 0.53 else Color(0.94, 0.30, 0.06))
	return ImageTexture.create_from_image(img)

func _draw() -> void:
	if object == null: return
	if object.kind == "rock_trap":
		_draw_rockfall()
	else:
		_draw_straw()

func _draw_rockfall() -> void:
	var t := elapsed if object.used else 0.0
	var dust_col := Color(0.65, 0.59, 0.48)
	# Separate staggered boulders: rolling angle, ballistic bounce, different
	# sizes and landing positions; no translated/darkened pile.
	if object.used:
		for i in ROCK_COUNT:
			for j in 4:
				var age := float(j) * 0.11 + 0.04
				var past := t - age
				if past <= 0.0 or past > HybridSim.ROCKFALL_TRAVEL_S: continue
				var u := stone_progress(i, past)
				if u <= 0.0 or u >= 1.0: continue
				var p := stone_ground(i, object.pos, object.impact_pos, past) - position
				p += Vector2(_noise(i * 5 + j) * 8.0 - 4.0, -age * 15.0)
				draw_circle(p, 3.5 + age * 10.0, Color(dust_col, 0.22 * (1.0 - age / 0.50)))
		for i in 12:
			var a := float(i) * 2.4
			var p := object.impact_pos - position + Vector2.from_angle(a) * (9.0 + _noise(i + 47) * 35.0)
			if t >= HybridSim.ROCKFALL_TRAVEL_S:
				draw_colored_polygon(PackedVector2Array([p, p + Vector2(4, -2), p + Vector2(6, 2), p + Vector2(1, 4)]), Color(0.38, 0.35, 0.30))
				var settle := clampf((t - HybridSim.ROCKFALL_TRAVEL_S) / HybridSim.ROCKFALL_SETTLE_S, 0.0, 1.0)
				draw_circle(p + Vector2.from_angle(a) * settle * 18.0 + Vector2(0, -settle * 12.0), 5.0 + 10.0 * settle, Color(dust_col, 0.27 * (1.0 - settle)))
	for i in ROCK_COUNT:
		var u := stone_progress(i, t)
		var ground := stone_ground(i, object.pos, object.impact_pos, t) - position
		var bounce := absf(sin(u * PI * (2.0 + float(i % 3)))) * sin(u * PI) * (8.0 + _noise(i + 7) * 14.0)
		var tex := _granite if i % 3 == 0 else _rock
		var width := 10.0 + _noise(i + 21) * 16.0
		var sz := Vector2(width, width * float(tex.get_height()) / float(tex.get_width()))
		var angle := u * TAU * (1.5 + _noise(i + 12) * 2.0) * (-1.0 if i % 2 == 0 else 1.0)
		if bounce > 1.0:
			draw_set_transform(ground + Vector2(0, 2), 0.0, Vector2(1.0, 0.36))
			draw_circle(Vector2.ZERO, width * 0.40, Color(0.12, 0.10, 0.08, 0.22))
		draw_set_transform(ground - Vector2(0, bounce), angle)
		draw_texture_rect(tex, Rect2(-sz * 0.5, sz), false, tint)
	draw_set_transform(Vector2.ZERO)

func _draw_straw() -> void:
	var pos := Vector2(0, -HAY_RADIUS * 0.72)
	var burning := object.used and object.active_t > 0.0
	var moving := burning and fire_progress < 1.0
	if burning:
		# A trail of independently aged smoke and sparks; sampled from the actual
		# fire path, so pausing freezes the whole animation.
		for i in 22:
			var age := float(i) * 0.075
			if elapsed < age: continue
			var progress := clampf((elapsed - age) / HybridSim.FIRE_ROLL_TRAVEL_S, 0.0, 1.0)
			var p := object.pos.lerp(object.impact_pos, progress) - position + Vector2(sin(float(i) * 2.1 + elapsed * 3.0) * (2.0 + age * 3.0), -11.0 - age * 22.0)
			draw_circle(p, 4.0 + age * 6.0, Color(0.19, 0.17, 0.14, 0.26 * (1.0 - age / 1.7)))
			if i < 10:
				draw_rect(Rect2(p + Vector2(_noise(i + 89) * 9.0, 3.0), Vector2(1.7, 2.2)), Color(1.0, 0.63, 0.19, 1.0 - age / 1.0))
	# A new hand-authored straw sphere, not the existing timber sprite.
	var angle := object.pos.distance_to(object.impact_pos) * fire_progress / HAY_RADIUS
	if object.impact_pos.x < object.pos.x: angle *= -1.0
	draw_set_transform(pos, angle)
	var char_amount := clampf((elapsed - HybridSim.FIRE_ROLL_TRAVEL_S) / HybridSim.FIRE_ROLL_BURN_S, 0.0, 1.0) if object.used else 0.0
	var base := Color(0.53, 0.35, 0.14).lerp(Color(0.18, 0.14, 0.10), char_amount)
	draw_circle(Vector2.ZERO, HAY_RADIUS + 0.8, Color(0.21, 0.14, 0.08))
	draw_circle(Vector2.ZERO, HAY_RADIUS, base)
	for i in 90:
		var center := Vector2.from_angle(float(i) * 2.39996) * sqrt(_noise(i + 4)) * (HAY_RADIUS - 3.5)
		var d := Vector2.from_angle(float(i) * 0.51 + center.angle() * 0.6)
		var shade := _noise(i + 112)
		var col := Color(0.35 + shade * 0.48, 0.22 + shade * 0.40, 0.07 + shade * 0.19)
		col = col.darkened(char_amount * 0.69)
		draw_polyline(PackedVector2Array([center - d * 2.3, center + d.orthogonal() * 0.8, center + d * 3.0]), col, 1.05)
	for y in [-7.0, 6.0]:
		var half := sqrt(HAY_RADIUS * HAY_RADIUS - y * y) - 1.0
		draw_polyline(PackedVector2Array([Vector2(-half, y), Vector2(0, y + 3.0), Vector2(half, y)]), Color(0.30, 0.20, 0.10), 1.6)
	draw_set_transform(Vector2.ZERO)
	if burning:
		# Independent flame tongues wrap the sphere without spinning with it.
		for i in 7:
			var x := (float(i) - 3.0) * 3.4
			var flicker := 0.7 + 0.3 * sin(elapsed * (14.0 + float(i)) + i * 2.1)
			var base_p := pos + Vector2(x, -1.0 + absf(x) * 0.35)
			var h := 13.0 + 12.0 * flicker
			var tip := base_p + Vector2(sin(elapsed * 9.0 + i) * 5.0 - (3.0 if moving else 0.0), -h)
			draw_colored_polygon(PackedVector2Array([base_p + Vector2(-4, 4), base_p + Vector2(-5, -6), tip, base_p + Vector2(4, -8), base_p + Vector2(5, 3)]), Color(0.94, 0.36, 0.07, 0.90))
			draw_colored_polygon(PackedVector2Array([base_p + Vector2(-2, 3), base_p.lerp(tip, 0.65), base_p + Vector2(3, 1)]), Color(1.0, 0.79, 0.25, 0.92))
		if not moving:
			for i in 3:
				var p := Vector2.from_angle(float(i) * TAU / 3.0) * 12.0
				var sz := Vector2(15, 11) * (0.9 + sin(elapsed * 13.0 + i) * 0.12)
				draw_texture_rect(_fire, Rect2(p - sz * 0.5, sz), false)
