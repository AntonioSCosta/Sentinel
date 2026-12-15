extends RefCounted
## Pure presentation. All dimensions below are world pixels, not screen pixels.
## One stream per row. The wider bank is damp soil, never extra blocked water.
const T = EaglesRoadMap.TILE
const K = EaglesRoadMap.TileKind
const ATLAS = preload("res://assets/vau/landscape.png")
const PAD = 176
const STRIP = 80
const FLATS = [K.GRASS, K.MEADOW, K.HEATHER, K.HIGH_GRASS, K.FOREST_FLOOR]
const STREAM = [K.WATER, K.FORD, K.BRIDGE]
enum Detail { EARTH, SHADE, FLOWER, DRY, WET, STEPS, GRIT, FOAM }
var ruins := false
var map: EaglesRoadMap
var rows: Array
var channels: Array[Vector2] = []
var river_pieces: Array = []
var flights: Array[Rect2] = []
var trails: Array[PackedVector2Array] = []
var road: PackedVector2Array
var ford: Rect2
var bridge: Rect2
var rng = RandomNumberGenerator.new()
var seed_value: int
var planted: Array = []
var gardens: Array[Vector2] = []
var bank_rocks: Array[Vector2] = []


func _init(
	source: EaglesRoadMap,
	spans: Array,
	steps: Array[Rect2],
	crossing: Rect2,
	deck: Rect2,
	profile: Resource
):
	map = source
	seed_value = profile.seed_value
	rows = spans
	ford = crossing
	bridge = deck
	for prop in map.props:
		if prop.kind == "ruin_hearth":
			ruins = true
		if prop.kind == "roundhouse":
			gardens.append(prop.pos)
	_group_steps(steps)
	_trace_paths()
	if rows.any(func(span): return span[1] > 0):
		_watercourse()
	_cluster_sites(profile.patch_count)


func _group_steps(steps: Array[Rect2]):
	var left = steps.duplicate()
	while not left.is_empty():
		var extent: Rect2 = left.pop_back()
		var changed = true
		while changed:
			changed = false
			for i in range(left.size() - 1, -1, -1):
				if extent.grow(.5).intersects(left[i]):
					extent = extent.merge(left.pop_at(i))
					changed = true
		flights.append(extent)


func _trace_paths():
	road = map.road_waypoints.duplicate()
	if road.size() > 1:
		road.insert(0, road[0] + (road[0] - road[1]).normalized() * 220)
		# A settlement causeway terminates in the courtyard.
		if not ruins:
			road.append(road[-1] + (road[-1] - road[-2]).normalized() * 220)
	if not map.trail_waypoints.is_empty():
		for run in map.trail_waypoints:
			trails.append(run.duplicate())
		return
	# Track continuous chains by proximity, never draw a line through a river gap.
	var active = []
	for x in EaglesRoadMap.W_TILES:
		var next = []
		var y = 0
		while y < EaglesRoadMap.H_TILES:
			if map.tile_kind(x, y) != K.GOAT_TRAIL:
				y += 1
				continue
			var first = y
			while map.tile_kind(x, y) == K.GOAT_TRAIL:
				y += 1
			var p = Vector2((x + .5) * T, (y + first) * .5 * T)
			var tag = -1
			for j in active:
				if absf(trails[j][-1].y - p.y) <= 3 * T:
					tag = j
					break
			if tag == -1:
				tag = trails.size()
				trails.append(PackedVector2Array())
			else:
				active.erase(tag)
			trails[tag].append(p)
			next.append(tag)
		active = next
	for path in trails:
		if path.size() < 2:
			continue
		if bridge.has_area():
			for end in [0, -1]:
				if bridge.grow(17).has_point(path[end]):
					path[end] = Vector2(path[end].x, bridge.get_center().y)
		if path[-1].x > EaglesRoadMap.W_PX - 90:
			path.append(path[-1] + Vector2(260, 0))


func _limits(y: int) -> Vector2:
	var s: Array = rows[clampi(floori(float(y) / T), 0, rows.size() - 1)]
	return Vector2(s[0] - s[1] * .5, s[0] + s[1] * .5)


func channel(y: float) -> Vector2:
	if channels.is_empty():
		return Vector2.ZERO
	return channels[clampi(floori(y) + PAD, 0, channels.size() - 1)]


func _watercourse():
	var water = VauArt.tex("river").get_image()
	var dry = [Color("655531"), Color("796438"), Color("997944"), Color("b0905c"), Color("716248")]
	var wet = [Color("285654"), Color("38756a"), Color("539782"), Color("84b79b")]
	var noise = FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = .075
	rng.seed = seed_value + 75
	for y in range(-PAD, EaglesRoadMap.H_PX + PAD):
		var edges = _limits(y)
		var lo = edges.x
		var hi = edges.y
		# Round staircase corners inward by at most one tile. Never move a bank
		# past the actual simulation edge to make the stream look wider.
		for d in range(-15, 16):
			var other = _limits(y + d)
			lo = maxf(lo, other.x - absf(d) * 1.12)
			hi = minf(hi, other.y + absf(d) * 1.12)
		var spare = clampf((hi - lo - 12) / 12, 0, 1)
		lo += (1.3 + noise.get_noise_1d(y) * 4) * spare
		hi -= (1.3 + noise.get_noise_1d(y + 980) * 4) * spare
		channels.append(
			Vector2(clampf(roundf(lo), edges.x, edges.y), clampf(roundf(hi), edges.x, edges.y))
		)
	# Bake only small transparent, disposable river sections. Textures above and
	# below them are independent. This runs once per terrain, never per frame.
	for start in range(-PAD, EaglesRoadMap.H_PX + PAD, STRIP):
		var stop = mini(start + STRIP, EaglesRoadMap.H_PX + PAD)
		var left = 99999
		var right = -99999
		for y in range(start, stop):
			var b = channel(y)
			left = mini(left, int(b.x) - 23)
			right = maxi(right, int(b.y) + 23)
		var piece = Image.create_empty(right - left, stop - start, false, Image.FORMAT_RGBA8)
		for y in range(start, stop):
			var b = channel(y)
			if b.x >= b.y:
				continue
			var shallows = 0.0
			if ford.has_area():
				shallows = smoothstep(0, 20, minf(y - ford.position.y, ford.end.y - y))
			for x in range(int(b.x) - 21, int(b.y) + 21):
				var d = minf(x - b.x, b.y - 1 - x)
				var grain = noise.get_noise_2d(x, y)
				var col: Color
				if d >= 0:
					col = water.get_pixel(45 + posmod(x, 52), posmod(y, 256))
					var depth = clampf((d + grain * 5) / 8.0, 0, 1)
					col = wet[clampi(int((grain + .6) * 3.3), 0, 3)].lerp(col, depth * .8 + .2)
					col = col.lerp(Color("839170"), (.51 + grain * .25) * shallows)
					if d == 0 and grain > .16:
						col = Color("acd7b1")
				else:
					var v = -d + grain * 9 + rng.randf() * 1.7
					var scale = 1.0 - .65 * shallows
					if v > 17 * scale:
						continue
					col = dry[clampi(floori(v * .39), 0, 4)]
					col.a = clampf((16 * scale - v) / 10, .0, .93)
				piece.set_pixel(x - left, y - start, col)
		river_pieces.append([ImageTexture.create_from_image(piece), Vector2(left, start)])


func site_allowed(p: Vector2) -> bool:
	var a = map.world_to_tile(p)
	if not map.passable(p) or not map.tile_kind(a.x, a.y) in FLATS:
		return false
	for anchor in map.prep_anchors:
		if p.distance_squared_to(anchor.pos) < 400:
			return false
	for ex in map.exits:
		if ex.rect.has_point(p):
			return false
	for f in flights:
		if f.grow(12).has_point(p):
			return false
	return true


func _cluster_sites(count: int):
	rng.seed = seed_value + 33
	# A broad patch supports a few smaller satellites. The open centre remains
	# low contrast even when a group is in motion.
	for i in count:
		var p = Vector2(
			rng.randf_range(0, EaglesRoadMap.W_PX), rng.randf_range(0, EaglesRoadMap.H_PX)
		)
		if not site_allowed(p):
			continue
		var t = map.world_to_tile(p)
		var kind = map.tile_kind(t.x, t.y)
		var dense = kind in [K.FOREST_FLOOR, K.HEATHER] or map.elevation_at(p) == 2
		if not dense and rng.randf() < .5:
			continue
		for j in rng.randi_range(3, 6) if dense else 3:
			var q: Vector2 = p + Vector2(rng.randfn(0, 14), rng.randfn(0, 7))
			if site_allowed(q.round()):
				planted.append([q.round(), j, dense])
	for y in range(0, EaglesRoadMap.H_PX, 6):
		if (
			rng.randf() > .35
			or ford.grow(14).has_point(Vector2(rows[y / T][0], y))
			or bridge.grow(18).has_point(Vector2(rows[y / T][0], y))
		):
			continue
		var b = channel(y)
		if b.x < b.y:
			var side = rng.randi_range(0, 1)
			bank_rocks.append(Vector2(b[side] + rng.randf_range(-4, 4), y))


func detail(c: CanvasItem, row: int, p: Vector2, scale_by: Vector2, alpha := 1.0, variant := -1):
	var v = variant if variant >= 0 else rng.randi_range(0, 3)
	var bounds = [
		Vector2(128, 64),
		Vector2(128, 64),
		Vector2(44, 34),
		Vector2(22, 12),
		Vector2(22, 12),
		Vector2(42, 64),
		Vector2(46, 22),
		Vector2(34, 12)
	][row]
	var size: Vector2 = (bounds * scale_by).round()
	var src = Rect2(Vector2(128 * v + 64, 64 * row + 32) - bounds * .5, bounds)
	c.draw_texture_rect_region(
		ATLAS, Rect2((p - size * .5).round(), size), src, Color(1, 1, 1, alpha)
	)


func _path(c: CanvasItem, points: PackedVector2Array, major := false):
	if points.size() < 2:
		return
	var tex = VauArt.tex("road" if major else "trail")
	var path = PackedVector2Array()
	# Two corner cuts, then shared cross-sections, so adjacent strips have
	# exactly one common boundary, including the switchback near the bridge.
	path.append_array(points)
	for iteration in 2:
		var next = PackedVector2Array([path[0]])
		for i in range(1, path.size()):
			next.append(path[i - 1].lerp(path[i], .25))
			next.append(path[i - 1].lerp(path[i], .75))
		next.append(path[-1])
		path = next
	var distance = 0.0
	var a: Vector2
	var b: Vector2
	for i in path.size():
		var p = path[i]
		var normal = (
			(path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized().orthogonal()
		)
		var width = 29 + sin(p.x * .029) * 2.1 if major else 12 + sin(p.x * .036 + p.y * .021) * 1.6
		if not major:
			var taper = minf(p.distance_to(path[0]), p.distance_to(path[-1]))
			width *= lerpf(.48, 1.0, smoothstep(0, 13, taper))
			width *= .81 + .09 * sin(p.y * .17 + p.x * .027)
		if ruins:
			width *= (.73 if major else .81) + .09 * sin(p.x*.061+p.y*.09)
			if major:
				width *= lerpf(.34,1.,smoothstep(0,40,p.distance_to(path[-1])))
		var u: Vector2 = p - normal * width
		var v: Vector2 = p + normal * width
		if i > 0:
			var d = distance + p.distance_to(path[i - 1]) / tex.get_width()
			var alpha = (
				1.0
				if major
				else lerpf(
					.29,
					.92,
					smoothstep(0, 16, minf(p.distance_to(path[0]), p.distance_to(path[-1])))
				)
			)
			c.draw_primitive(
				PackedVector2Array([a, u, v, b]),
				PackedColorArray([Color(.93,.88,.82,alpha*.84) if ruins else Color(1,1,1,alpha)]),
				PackedVector2Array(
					[Vector2(distance, 0), Vector2(d, 0), Vector2(d, 1), Vector2(distance, 1)]
				),
				tex
			)
			distance = d
		a = u
		b = v


func draw(c: CanvasItem):
	rng.seed = seed_value + 8
	for site in planted:
		var q: Vector2 = site[0]
		if site[1] == 0:
			detail(
				c,
				Detail.SHADE if site[2] else Detail.EARTH,
				q,
				Vector2(rng.randf_range(.53, 1.67), rng.randf_range(.57, 1.45)),
				.63
			)
		elif site[1] == 1 and not site[2]:
			detail(c, Detail.GRIT, q, Vector2.ONE, .59)
		else:
			detail(c, Detail.FLOWER, q, Vector2.ONE * rng.randf_range(.46, 1.03), .86)
	for p in gardens:
		detail(c, Detail.EARTH, p + Vector2(0, 15), Vector2(1.34, 1.57), 1.0, 1)
		detail(c, Detail.GRIT, p + Vector2(8, 25), Vector2(1.4, 1.45), .9)
		if map.hearth_lights.size() > 0:
			var centre = Vector2.ZERO
			for position in map.hearth_lights:
				centre += position
			centre /= map.hearth_lights.size()
			if p.distance_to(centre) < 110:
				_path(
					c,
					PackedVector2Array(
						[p + Vector2(8, 16), centre + Vector2(4, 7), centre + Vector2(19, 5)]
					)
				)
	if ruins:
		for prop in map.props:
			if prop.kind in ["ruin_hut","ruin_footing","ruin_hearth","ruin_gate"]:
				detail(c,Detail.EARTH,prop.pos + Vector2(0,6), Vector2(.99,1.12),.86)
				detail(c,Detail.GRIT,prop.pos + Vector2(10,11),Vector2(1.11,1.14),.7)
	for path in trails:
		_path(c, path)
	for f in flights:
		var p = f.get_center()
		var start = p - Vector2(0, f.size.y * .5)
		var end = p + Vector2(0, f.size.y * .5)
		var bend = 1 if int(p.x) % 3 == 0 else -1
		var line = PackedVector2Array(
			[
				start - Vector2(8 * bend, 29),
				start - Vector2(2 * bend, 11),
				p,
				end,
				end + Vector2(15 * bend, 20),
				end + Vector2(29 * bend, 27)
			]
		)
		for index in [0, -1]:
			var best = 37.0
			for path in trails:
				for point in path:
					if line[index].distance_to(point) < best:
						best = line[index].distance_to(point)
						line[index] = point
		# Extend only the downslope end to the road. Do not invent a passage
		# through an obstacle, a water tile or a second scarp.
		var axis = ford.get_center().y if ford.has_area() else EaglesRoadMap.H_PX * .5
		var lower = -1 if p.y < axis else 0
		var downhill = line[lower]
		var offset = 1 if lower == -1 else -1
		var aim = road[0] if not road.is_empty() else downhill
		for point in road:
			if (
				point.distance_to(downhill + Vector2(bend * 26, 0))
				< aim.distance_to(downhill + Vector2(bend * 26, 0))
			):
				aim = point
		if aim.distance_to(downhill) < 160:
			var ext = PackedVector2Array()
			for i in range(1, 21):
				var u = i / 20.0
				var sample = downhill.lerp(aim, u) + Vector2(sin(u * TAU) * 9 * bend, 0)
				if not map.passable(sample):
					break
				if i % 4 == 0:
					ext.append(sample)
			for sample in ext:
				if offset == 1:
					line.append(sample)
				else:
					line.insert(0, sample)
		_path(c, line)
		detail(
			c,
			Detail.STEPS,
			p,
			Vector2(minf(1.0, f.size.x / 29), f.size.y / 60),
			1.0,
			flights.find(f) % 4
		)
	_path(c, road, true)
	for i in range(1, road.size()):
		var p = road[i]
		for s in [-1, 1]:
			detail(
				c,
				Detail.GRIT,
				p + Vector2(rng.randf_range(-10, 10), s * rng.randf_range(18, 25)),
				Vector2.ONE * .77,
				.7
			)
	for section in river_pieces:
		c.draw_texture(section[0], section[1])
	for p in bank_rocks:
		detail(c, Detail.WET, p, Vector2.ONE * rng.randf_range(.48, .79))
		detail(c, Detail.FOAM, p + Vector2(0, 3), Vector2(.58, .64), .8)
	if ford.has_area():
		_shallows(c)


func _shallows(c: CanvasItem):
	# A worn fan of cobbles, increasingly scattered on both dry approaches.
	var mid = ford.get_center()
	for y in range(int(ford.position.y) + 2, int(ford.end.y), 5):
		var b = channel(y)
		var x = b.x - 34 + rng.randf_range(0, 10)
		while x < b.y + 34:
			var p = Vector2(x, y + rng.randf_range(-2.2, 2.2))
			var offset = absf(p.y - mid.y - .105 * (x - mid.x))
			var inside = x >= b.x and x < b.y
			var chance = .89 if inside else clampf(1.0 - maxf(b.x - x, x - b.y) / 34, .0, .83)
			if offset > 19:
				chance *= .2
			if rng.randf() < chance:
				detail(
					c,
					Detail.WET if inside else Detail.DRY,
					p,
					Vector2(rng.randf_range(.37, .84), rng.randf_range(.64, 1.0)),
					.93
				)
				if inside and rng.randf() < .26:
					detail(c, Detail.FOAM, p + Vector2(0, 3), Vector2(.54, .44), .76)
			x += rng.randf_range(5, 10)
