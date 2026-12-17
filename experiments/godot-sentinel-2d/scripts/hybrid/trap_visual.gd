extends Node2D
## Original, deterministic 2D trap animation. No physics or random state is
## advanced here: every frame is evaluated from the simulation clock.
const HAY_RADIUS := 15.0
const ROCK_COUNT := 9
const ROCK_CELL := 48
const ROCK_FRAME_COUNT := 24
const ROCK_DIRECTIONS := 8
const ROCK_ATLAS_PATH := "res://assets/vau/rockfall_roll.png"

var object: HybridSim.WorldObject
var elapsed := 0.0
var fire_progress := 0.0
var tint := Color.WHITE
var _stones: Array[Sprite2D] = []

func setup(o: HybridSim.WorldObject) -> void:
	object = o
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if object.kind == "rock_trap":
		# Each stone has its own ground pivot, depth sort and baked 3D rolling
		# frames. The atlas never rotates a flat landscape prop on screen.
		y_sort_enabled = true
		var atlas: Texture2D = load(ROCK_ATLAS_PATH)
		for i in ROCK_COUNT:
			var stone := Sprite2D.new()
			stone.texture = atlas
			stone.region_enabled = true
			stone.region_filter_clip_enabled = true
			stone.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			stone.scale = Vector2.ONE * (stone_radius(i) / 18.0)
			add_child(stone)
			_stones.append(stone)

func sync(sim: HybridSim, sky: Color) -> void:
	tint = sky
	elapsed = sim.rockfall_elapsed(object) if object.kind == "rock_trap" else (HybridSim.FIRE_ROLL_TRAVEL_S + HybridSim.FIRE_ROLL_BURN_S - object.active_t if object.used else 0.0)
	fire_progress = sim.fire_roll_progress(object, object.active_t) if object.used else 0.0
	# Depth follows the moving hazard; local drawing uses world coordinates
	# transformed relative to this origin.
	position = (object.pos.lerp(object.impact_pos, minf(elapsed / HybridSim.ROCKFALL_TRAVEL_S, 1.0)) if object.kind == "rock_trap" else sim.fire_roll_pos(object)) if object.used else object.pos
	if object.kind == "rock_trap":
		_sync_stones()
	queue_redraw()

static func _noise(i: int) -> float:
	return fposmod(sin(float(i + 1) * 127.1) * 43758.5453, 1.0)

static func stone_progress(i: int, t: float) -> float:
	var delay := float(i % 5) * 0.12
	var duration := HybridSim.ROCKFALL_TRAVEL_S - delay - (_noise(i + 27) * 0.36 if i != 0 else 0.0)
	var u := clampf((t - delay) / duration, 0.0, 1.0)
	# Slow release, accelerating descent, then a short, firm stop.
	return u * u * (3.0 - 2.0 * u)

static func stone_radius(i: int) -> float:
	var radii := [16.0, 13.0, 12.0, 10.0, 9.0, 8.0, 7.0, 6.5, 6.0]
	return radii[i % ROCK_COUNT]

static func stone_ground(i: int, origin: Vector2, target: Vector2, t: float) -> Vector2:
	var forward := origin.direction_to(target)
	var lateral := forward.orthogonal()
	if lateral.is_zero_approx(): lateral = Vector2.RIGHT
	var lane := float((i * 4) % ROCK_COUNT - 4) / 4.0
	var start := origin + lateral * lane * 17.0 - forward * float(i % 3) * 8.0
	var end := target + lateral * lane * 35.0 + forward * (_noise(i + 18) * 26.0 - 13.0)
	var u := stone_progress(i, t)
	return start.lerp(end, u) + lateral * sin(u * PI) * lane * 7.0

static func stone_bounce(i: int, u: float) -> float:
	# One short drop off the hillside, then decreasing, grounded rebounds.
	# A boulder is in contact with the ground between ballistic arches.
	var p := u - (float(i % 3) - 1.0) * 0.025
	for arc in [[0.28, 0.50, 0.85], [0.57, 0.72, 0.38], [0.80, 0.90, 0.14]]:
		if p >= arc[0] and p <= arc[1]:
			var q: float = (p - arc[0]) / (arc[1] - arc[0])
			return 4.0 * q * (1.0 - q) * stone_radius(i) * float(arc[2])
	return 0.0

static func stone_roll_phase(i: int, origin: Vector2, target: Vector2, t: float) -> float:
	return stone_ground(i, origin, target, 0.0).distance_to(stone_ground(i, origin, target, t)) / stone_radius(i) + float(i) * 1.17

func _sync_stones() -> void:
	var t := elapsed if object.used else 0.0
	var direction := posmod(roundi(object.pos.direction_to(object.impact_pos).angle() * ROCK_DIRECTIONS / TAU), ROCK_DIRECTIONS)
	for i in _stones.size():
		var stone := _stones[i]
		var r := stone_radius(i)
		var ground := stone_ground(i, object.pos, object.impact_pos, t) - position
		var bounce := stone_bounce(i, stone_progress(i, t))
		var frame := posmod(roundi(stone_roll_phase(i, object.pos, object.impact_pos, t) * ROCK_FRAME_COUNT / TAU), ROCK_FRAME_COUNT)
		stone.region_rect = Rect2(frame * ROCK_CELL, ((i % 3) * ROCK_DIRECTIONS + direction) * ROCK_CELL, ROCK_CELL, ROCK_CELL)
		stone.position = ground
		stone.offset = Vector2(0, -(r * 0.63 + bounce) / stone.scale.y)
		stone.modulate = tint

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
	# Ground dust appears at contact rather than as an airborne dotted line.
	if object.used:
		for i in ROCK_COUNT:
			for j in 3:
				var age := float(j) * 0.12 + 0.04
				var past := t - age
				if past <= 0.0 or past > HybridSim.ROCKFALL_TRAVEL_S: continue
				var u := stone_progress(i, past)
				if u <= 0.04 or u >= 1.0 or stone_bounce(i, u) > 2.5: continue
				var p := stone_ground(i, object.pos, object.impact_pos, past) - position
				p += Vector2(_noise(i * 5 + j) * 6.0 - 3.0, -age * 7.0)
				draw_circle(p, 2.0 + age * 7.0, Color(dust_col, 0.18 * (1.0 - age / 0.40)))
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
		var bounce := stone_bounce(i, u)
		var radius := stone_radius(i)
		draw_set_transform(ground + Vector2(0, 1), 0.0, Vector2(1.0, 0.40))
		draw_circle(Vector2.ZERO, radius * (0.78 + bounce * 0.012), Color(0.12, 0.10, 0.08, 0.27 - minf(bounce * 0.008, 0.12)))
	draw_set_transform(Vector2.ZERO)

func _draw_straw() -> void:
	var pos := Vector2(0, -HAY_RADIUS * 0.72)
	var burning := object.used and object.active_t > 0.0
	var moving := burning and fire_progress < 1.0
	var burn_strength := 1.0 if moving else clampf(object.active_t / 2.0, 0.0, 1.0)
	if burning:
		# A trail of independently aged smoke and sparks; sampled from the actual
		# fire path, so pausing freezes the whole animation.
		for i in 22 if moving else 10:
			var age := float(i) * 0.075
			if elapsed < age: continue
			var progress := clampf((elapsed - age) / HybridSim.FIRE_ROLL_TRAVEL_S, 0.0, 1.0)
			var p := object.pos.lerp(object.impact_pos, progress) - position + Vector2(sin(float(i) * 2.1 + elapsed * 3.0) * (2.0 + age * 3.0), -11.0 - age * 22.0)
			draw_circle(p, 3.0 + age * 4.0, Color(0.19, 0.17, 0.14, 0.22 * (1.0 - age / 1.7) * burn_strength))
			if i < 10:
				draw_rect(Rect2(p + Vector2(_noise(i + 89) * 9.0, 3.0), Vector2(1.7, 2.2)), Color(1.0, 0.63, 0.19, (1.0 - age / 1.0) * burn_strength))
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
			var h := (13.0 + 12.0 * flicker) * (1.0 if moving else 0.54) * burn_strength
			var tip := base_p + Vector2(sin(elapsed * 9.0 + i) * 5.0 - (3.0 if moving else 0.0), -h)
			draw_colored_polygon(PackedVector2Array([base_p + Vector2(-4, 4), base_p + Vector2(-5, -6), tip, base_p + Vector2(4, -8), base_p + Vector2(5, 3)]), Color(0.94, 0.36, 0.07, 0.90 * burn_strength))
			draw_colored_polygon(PackedVector2Array([base_p + Vector2(-2, 3), base_p.lerp(tip, 0.65), base_p + Vector2(3, 1)]), Color(1.0, 0.79, 0.25, 0.92 * burn_strength))
