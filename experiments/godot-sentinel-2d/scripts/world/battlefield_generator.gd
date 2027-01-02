class_name BattlefieldGenerator
extends RefCounted
## R5A: the ground of a battle, made from where it happens on the campaign map. It fills an EaglesRoadMap (the grid the
## simulation, the navigation and the renderer already read) and the encounter that goes on it, so nothing else changes.
##
##   spec_of(request) -> what the place is: {family, lean, road, ...}, read only from the frozen encounter request
##   generate(spec)   -> {map, encounter, report}: the same spec always gives the same ground
##
## What the ground does is what these tiles already did: trees hide Lusitanians who stand still and slow everybody, rock and
## walls stop feet (rock stops missiles too), land above a cliff is high ground. No family has a bonus of its own.
## A layout that fails `problems` is thrown away and drawn again with the next seed, `tries` times at most; after that comes
## a bare field that keeps the road and the size. `report` says which of the three happened. Numbers: data/campaign/fields.json.

const T := EaglesRoadMap.TILE
const K := EaglesRoadMap.TileKind
const FLAT := [K.GRASS, K.MEADOW, K.HEATHER, K.HIGH_GRASS, K.FOREST_FLOOR, K.CLIFF_BASE]
const SIDES := {"n": Vector2i(0, -1), "s": Vector2i(0, 1), "w": Vector2i(-1, 0), "e": Vector2i(1, 0)}
const TITLES := {"woodland": ["Wooded Road", "Deep Woods"], "open": ["Open Road", "Open Country"], "rocky": ["Rocky Defile", "Broken Hills"]}

static var _rules := {}

var spec: Dictionary
var map: EaglesRoadMap
var rng := RandomNumberGenerator.new()
var road_d := PackedFloat32Array()      # tiles from the road's middle, up to 8
var legion := 8                         # R10-B: men to a maniple and to a band of velites, larger on a larger field
var velites := 6
var _walk := PackedInt32Array()         # summed-area tables: tiles one can walk on, tiles that hide a man
var _hide := PackedInt32Array()


static func rules() -> Dictionary:
	if _rules.is_empty():
		_rules = JSON.parse_string(FileAccess.get_file_as_string("res://data/campaign/fields.json"))
	return _rules


## The place a request describes. The family is that of the cell the company stands in; a road, a river or a village belongs
## to whatever there is most of beside it. `lean` the land on each side, `road` the way through it if one
## passes within a kilometre: its kind and the direction it runs on the campaign map, the way the Romans were going.
static func spec_of(req: Dictionary) -> Dictionary:
	var kinds: Dictionary = rules().kinds
	var patch: Dictionary = req.site.patch
	var r := int(patch.radius)
	var at := func(x: int, y: int) -> String: return str(patch.legend.get(str(patch.rows[r + y])[r + x], ""))
	var weight := {"woodland": 0.0, "open": 0.0, "rocky": 0.0}
	for y in range(-1, 2):
		for x in range(-1, 2):
			var family := str(kinds.get(at.call(x, y), ""))
			if family != "":
				weight[family] += 9.0 if x == 0 and y == 0 else (1.0 if x == 0 or y == 0 else 0.7)
	var best := "open"
	for family in ["woodland", "rocky", "open"]:
		if weight[family] > weight[best]:
			best = family
	var lean := {}
	for side in SIDES:
		var d: Vector2i = SIDES[side]
		lean[side] = str(kinds.get(at.call(d.x, d.y), ""))
	var cargo: bool = req.sides[1].cargo != null
	return {"family": best, "lean": lean, "road": _road_of(req, at, cargo), "type": str(req.encounter_type), "initiative": str(req.initiative),
		"lus": int(req.sides[0].at_start), "friends": req.sides[0].get("allies", []).reduce(func(n, a): return n + int(a.men), 0), "groups": req.sides[1].groups.map(func(g): return {"role": str(g.role), "men": int(g.men)}),
		"cargo": cargo, "seed": int(req.seed)}


static func _road_of(req: Dictionary, at: Callable, cargo: bool) -> Dictionary:
	const WAYS := ["road", "track", "bridge", "ford"]
	var best := Vector2i(9, 9)
	for y in range(-1, 2):
		for x in range(-1, 2):
			var n := Vector2i(x, y)
			if at.call(x, y) in WAYS and (n.length_squared() < best.length_squared() or n.length_squared() == best.length_squared() \
					and at.call(x, y) == "road" and at.call(best.x, best.y) != "road"):
				best = n
	var heading := Vector2.ZERO
	var ground: Variant = req.get("battlefield")
	if ground is Dictionary and ground.get("heading") is Array:
		heading = Vector2(ground.heading[0], ground.heading[1])
	if best.x == 9:
		return {"kind": "track", "dir": _dir8(heading if heading != Vector2.ZERO else Vector2.RIGHT)} if cargo else {}
	var kind := "road" if at.call(best.x, best.y) in ["road", "bridge"] else "track"
	var line := Vector2.ZERO
	var from := Vector2i(9, 9)
	for y in range(-1, 2):            # the way through that cell: from one neighbour on it to the one most nearly opposite
		for x in range(-1, 2):
			var n := Vector2i(x, y)
			if n == Vector2i.ZERO or not at.call(best.x + x, best.y + y) in WAYS:
				continue
			if from.x == 9:
				from = n
				line = Vector2(n)
			elif Vector2(n).normalized().dot(Vector2(from).normalized()) < -0.3:
				line = Vector2(n - from)
	if line == Vector2.ZERO:
		line = heading if heading != Vector2.ZERO else Vector2.RIGHT
	if heading.dot(line) < 0.0 or heading.dot(line) == 0.0 and line.x < 0.0:
		line = -line
	return {"kind": kind, "dir": _dir8(line)}


static func _dir8(v: Vector2) -> Array:
	var d := Vector2.from_angle(roundf(v.angle() / (PI / 4.0)) * PI / 4.0)
	return [snappedf(d.x, 0.01), snappedf(d.y, 0.01)]


## The name of the ground, in English (battle_pt.json has the other language).
static func title_of(s: Dictionary) -> String:
	return TITLES[s.family][0 if not (s.road as Dictionary).is_empty() else 1]


static func generate(s: Dictionary) -> Dictionary:
	var tries := int(rules().tries)
	var failed := []
	for attempt in tries + 1:
		var g := BattlefieldGenerator.new()
		g.spec = s
		var enc := g._build(attempt, attempt == tries)
		var wrong := g.problems(enc)
		if wrong.is_empty() or attempt == tries:
			if attempt == tries:
				push_warning("battlefield: no valid %s ground for seed %d in %d tries, using the bare field %s" % [s.family, int(s.seed), tries, str(failed)])
			return {"map": g.map, "encounter": enc, "report": {"family": s.family, "attempts": attempt + 1, "fallback": attempt == tries,
				"rejected": failed, "problems": wrong, "size": [g.map.width_tiles, g.map.height_tiles]}}
		failed.append(wrong[0])
	return {}


# --- the ground -----------------------------------------------------------------------------------------------------

func _build(attempt: int, bare: bool) -> Dictionary:
	var men := int(spec.lus) + int(spec.get("friends", 0))
	for g in spec.groups: men += int(g.men)
	var size: Dictionary = {}
	for row in rules().sizes:
		if size.is_empty() and men <= int(row.men): size = row
	legion = int(size.get("legion", rules().legion))
	velites = int(size.get("velites", rules().velites))
	var f: Dictionary = rules().families[spec.family]
	rng.seed = hash([int(spec.seed), str(spec.family), attempt])
	map = EaglesRoadMap.new()
	_reset(int(size.w), int(size.h))
	var land: Dictionary = {"forest": 0.0, "crags": 0, "scarps": 0, "walls": 0, "defile": false, "slow": 1.0, "gap_px": f.gap_px} if bare else f
	map.border_trees = {"woodland": 260, "open": 60, "rocky": 90}[spec.family]
	_road()
	_soil(land)
	var area := float(map.width_tiles * map.height_tiles) / 2560.0
	var plan := _plan(land)           # where everybody will stand: rock keeps clear of it
	if land.defile and not (spec.road as Dictionary).is_empty(): _defile(plan)
	for i in roundi(float(land.scarps) * sqrt(area)): _scarp()
	for i in roundi(float(land.crags) * area * rng.randf_range(0.8, 1.2)): _crag(plan)
	for i in int(land.walls): _plot(plan)
	_close_gaps()
	map._compute_reachability()
	_drown_pockets()
	_table()
	var enc := _encounter(plan, land)
	_trail(enc)
	_plants(land, plan)
	map._compute_reachability()
	return enc


func _reset(w: int, h: int) -> void:
	map.width_tiles = w
	map.height_tiles = h
	map.kind.resize(w * h)
	map.kind.fill(K.GRASS)
	map.elev.resize(w * h)
	map.elev.fill(1)
	map.cost.resize(w * h)
	map.cost.fill(1.0)
	map.cover.resize(w * h)
	map.cover.fill(0.0)
	map.reach.resize(w * h)
	map.props.clear()
	map.road_waypoints.clear()
	map.trail_waypoints.clear()
	map.exits.clear()
	map.prep_anchors.clear()
	map.hearth_lights.clear()
	map.art_seed = int(spec.seed) % 100000


## The road, wandering across the field in the direction it runs on the campaign map. Without one, the same line is kept
## unseen: the Romans still come from somewhere.
func _road() -> void:
	var road: Dictionary = spec.road
	map.road_style = str(road.get("kind", ""))
	var dir := Vector2(road.dir[0], road.dir[1]).normalized() if not road.is_empty() else Vector2.from_angle(roundf(rng.randf_range(0.0, 8.0)) * PI / 4.0)
	var size := Vector2(map.width_px, map.height_px)
	var side := dir.orthogonal()
	var middle := size * 0.5 + side * rng.randf_range(-0.09, 0.09) * size.y
	var bend := rng.randf_range(18.0, 46.0) * (1.0 if rng.randf() < 0.5 else -1.0)
	var turn := rng.randf_range(0.8, 1.7)
	var phase := rng.randf_range(0.0, TAU)
	var long := size.length() * 0.5
	var points := PackedVector2Array()
	var t := -long
	while t <= long:
		var p := middle + dir * t + side * sin(t / long * PI * turn + phase) * bend
		if Rect2(Vector2(2, 2), size - Vector2(4, 4)).has_point(p):
			points.append(p)
		t += 32.0
	map.road_waypoints = points
	road_d.resize(map.kind.size())
	road_d.fill(99.0)
	var half := {"road": 1.6, "track": 1.0, "": 0.0}[map.road_style] as float
	for i in range(1, points.size() + 1):     # to the very edge: the first and last stretches run on past the last point
		var a := points[i - 1]
		var b := points[i] if i < points.size() else a + (a - points[i - 2])
		if i == 1: a -= b - a
		for k in 5:
			var p := a.lerp(b, k / 4.0) / T
			for y in range(maxi(0, int(p.y) - 8), mini(map.height_tiles, int(p.y) + 9)):
				for x in range(maxi(0, int(p.x) - 8), mini(map.width_tiles, int(p.x) + 9)):
					var n := y * map.width_tiles + x
					road_d[n] = minf(road_d[n], Vector2(x + 0.5, y + 0.5).distance_to(p))
	if half > 0.0:
		for n in road_d.size():
			if road_d[n] <= half:
				map.kind[n] = K.ROAD
				map.cost[n] = 0.85 if half > 1.0 else 0.9


## Meadow, heather and wood. The wood covers the family's share of the land exactly, whatever the noise; the sides that
## face forest on the campaign map get more of it, the ones that face plain less.
func _soil(land: Dictionary) -> void:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = rng.randi() & 0x7fffffff
	noise.frequency = 0.075 if spec.family == "woodland" else 0.11
	noise.fractal_octaves = 2
	var w := map.width_tiles
	var h := map.height_tiles
	var value := PackedFloat32Array()
	value.resize(w * h)
	var lean := float(rules().lean)
	var pull := {}
	for side in SIDES:
		pull[side] = lean if spec.lean[side] == "woodland" else (-lean if spec.lean[side] == "open" else 0.0)
	for y in h:
		var v := float(y) / h * 2.0 - 1.0
		for x in w:
			var u := float(x) / w * 2.0 - 1.0
			value[y * w + x] = noise.get_noise_2d(x, y * 1.25) + (pull.e * maxf(0.0, u) + pull.w * maxf(0.0, -u) + pull.s * maxf(0.0, v) + pull.n * maxf(0.0, -v))
	var sorted := value.duplicate()
	sorted.sort()
	var line: float = sorted[clampi(int(sorted.size() * (1.0 - float(land.forest))), 0, sorted.size() - 1)]
	var verge := 2.6 if map.road_style != "" else 0.0
	for n in value.size():
		if map.kind[n] == K.ROAD:
			continue
		var x := n % w
		var y := n / w
		var h1 := map._hash(x, y, int(spec.seed) % 9973)
		if value[n] > line and road_d[n] > verge + h1 * 0.9:
			map._set_tile(x, y, K.FOREST_FLOOR, 1, float(land.slow), 0.78)
		elif spec.family == "rocky":
			map._set_tile(x, y, K.HEATHER if h1 < 0.34 else (K.HIGH_GRASS if h1 < 0.5 else K.GRASS), 1, 1.05, 0.12 if h1 < 0.34 else 0.0)
		elif spec.family == "open":
			map._set_tile(x, y, K.MEADOW if h1 < 0.4 else (K.HIGH_GRASS if value[n] < -0.35 else K.GRASS), 1, 1.0, 0.0)
		else:
			map._set_tile(x, y, K.MEADOW if h1 < 0.25 else (K.HEATHER if h1 > 0.84 else K.GRASS), 1, 1.0, 0.12 if h1 > 0.84 else 0.0)


## A cliff facing south with high ground behind it: straight up is impossible, round the ends or by the cut it is a walk.
func _scarp() -> void:
	var w := map.width_tiles
	for n in 24:
		var length := rng.randi_range(9, 17)
		var x0 := rng.randi_range(4, w - length - 5)
		var y0 := rng.randi_range(8, map.height_tiles - 8)
		var depth := rng.randi_range(4, 6)
		var rows := []
		var y := y0
		var ok := true
		for x in range(x0, x0 + length):
			if x > x0 and (x - x0) % 5 == 0: y += rng.randi_range(-1, 1)
			rows.append(y)
			for yy in range(y - depth - 1, y + 4):
				if yy < 3 or yy >= map.height_tiles - 3 or road_d[yy * w + x] < 3.4 or map.kind[yy * w + x] in [K.CLIFF_FACE, K.CLIFF_TOP, K.STAIRS, K.CRAG] or map.elev[yy * w + x] == 2:
					ok = false
		if not ok:
			continue
		var cut := x0 + rng.randi_range(4, length - 5) if length >= 12 else -9
		for i in length:
			var x := x0 + i
			y = rows[i]
			var reach := mini(depth, 1 + mini(i, length - 1 - i) * 2)     # the plateau tapers to its ends
			for yy in range(y - reach, y):
				var h1 := map._hash(x, yy, 11)
				var wooded := map.kind[yy * w + x] == K.FOREST_FLOOR
				map._set_tile(x, yy, K.FOREST_FLOOR if wooded else (K.HEATHER if h1 < 0.4 else K.HIGH_GRASS), 2, 1.1, 0.78 if wooded else 0.18)
			var stairs := x == cut or x == cut + 1
			map._set_tile(x, y, K.STAIRS if stairs else K.CLIFF_FACE, 1, 1.25 if stairs else 0.0, 0.0)
			map._set_tile(x, y + 1, K.STAIRS if stairs else K.CLIFF_FACE, 1, 1.25 if stairs else 0.0, 0.0)
			map._set_tile(x, y + 2, K.CLIFF_BASE, 1, 1.1, 0.08)
			if stairs: map._set_tile(x, y - 1, K.STAIRS, 2, 1.2, 0.0)
		return


## One outcrop of `w` x `h` tiles with its picture. Nothing is put where somebody will stand, on the road or on a cliff.
func _rock(x0: int, y0: int, w: int, h: int, plan: Dictionary, verge := 2.7) -> bool:
	if x0 < 2 or y0 < 2 or x0 + w > map.width_tiles - 2 or y0 + h > map.height_tiles - 2:
		return false
	for y in range(y0 - 1, y0 + h + 1):
		for x in range(x0 - 1, x0 + w + 1):
			var n := y * map.width_tiles + x
			if road_d[n] < verge or map.kind[n] in [K.STAIRS, K.CLIFF_FACE, K.CLIFF_TOP, K.CLIFF_BASE] or map.kind[n] == K.CRAG and x >= x0 and x < x0 + w and y >= y0 and y < y0 + h:
				return false
	var c := Vector2(x0 + w * 0.5, y0 + h * 0.5) * T
	for p in plan.keep:
		if c.distance_to(p[0]) < float(p[1]) + maxf(w, h) * T * 0.5:
			return false
	for y in range(y0, y0 + h):
		for x in range(x0, x0 + w):
			map._set_tile(x, y, K.CRAG, 1, 0.0, 0.0)
	map.props.append({"kind": "outcrop", "pos": c + Vector2(0, h * T * 0.5 - 6.0), "tile": Vector2i(x0, y0), "canopy": false, "tiles": w})
	return true


func _crag(plan: Dictionary) -> void:
	for n in 12:
		var x := rng.randi_range(3, map.width_tiles - 7)
		var y := rng.randi_range(3, map.height_tiles - 6)
		if _rock(x, y, rng.randi_range(2, 4), 2, plan):
			if rng.randf() < 0.6:      # rock comes in groups
				_rock(x + rng.randi_range(-2, 3), y + (2 if rng.randf() < 0.5 else -2), rng.randi_range(2, 3), 2, plan)
			return


## A gorge ahead of the Romans: rock on both sides of the road up to its edge, three or four men abreast and no more.
func _defile(plan: Dictionary) -> void:
	var points := map.road_waypoints
	var i := clampi(int(points.size() * rng.randf_range(0.7, 0.78)), 2, points.size() - 4)
	for step in 3:
		var at := points[i + step - 1]
		var across := (points[i + step] - points[i + step - 2]).normalized().orthogonal()
		for side in [-1.0, 1.0]:
			var d := 2.5
			var placed := 0
			var deep := rng.randi_range(2, 5)
			while d < 14.0 and placed < deep:
				var p: Vector2 = at / T + across * side * d
				if _rock(floori(p.x) - 1, floori(p.y) - 1, 2 if placed == 0 else 3, 2, plan, 1.7):
					placed += 1
					d += 2.0
				else:
					d += 0.4


## A farm plot: dry-stone walls on three sides. They stop feet and hooves, never a javelin.
func _plot(plan: Dictionary) -> void:
	for n in 20:
		var w := rng.randi_range(8, 13)
		var h := rng.randi_range(6, 9)
		var x0 := rng.randi_range(4, map.width_tiles - w - 5)
		var y0 := rng.randi_range(4, map.height_tiles - h - 5)
		var open := rng.randi_range(0, 3)
		var stones := []
		for x in range(x0, x0 + w):
			if open != 0: stones.append([Vector2i(x, y0), false])
			if open != 1: stones.append([Vector2i(x, y0 + h - 1), false])
		for y in range(y0 + 1, y0 + h - 1):
			if open != 2: stones.append([Vector2i(x0, y), true])
			if open != 3: stones.append([Vector2i(x0 + w - 1, y), true])
		var gap := rng.randi_range(0, stones.size() - 4)      # and a gateway
		var box := Rect2(x0 * T, y0 * T, w * T, h * T).grow(20.0)
		if stones.any(func(s): return road_d[s[0].y * map.width_tiles + s[0].x] < 3.0 or map.cost[s[0].y * map.width_tiles + s[0].x] <= 0.0) \
				or plan.keep.any(func(p): return box.grow(float(p[1])).has_point(p[0])):
			continue
		for i in stones.size():
			var t: Vector2i = stones[i][0]
			if i >= gap and i < gap + 4:
				continue
			map._set_tile(t.x, t.y, K.GRASS, 1, 0.0, 0.0)
			map.props.append({"kind": "wall_v" if stones[i][1] else "wall_h", "pos": map.tile_to_world(t.x, t.y), "tile": t, "canopy": false})
		return


## No gap of a single tile between two obstacles: men jam in it. It is filled with rock.
func _close_gaps() -> void:
	var w := map.width_tiles
	for y in range(1, map.height_tiles - 1):
		for x in range(1, w - 1):
			var n := y * w + x
			if map.cost[n] <= 0.0 or map.kind[n] in [K.ROAD, K.STAIRS]:
				continue
			if map.cost[n - 1] <= 0.0 and map.cost[n + 1] <= 0.0 or map.cost[n - w] <= 0.0 and map.cost[n + w] <= 0.0:
				map._set_tile(x, y, K.CRAG, 1, 0.0, 0.0)
				map.props.append({"kind": "boulder_granite", "pos": map.tile_to_world(x, y), "tile": Vector2i(x, y), "canopy": false})


## Ground nobody can walk to is not ground: a pocket shut in by rock becomes rock.
func _drown_pockets() -> void:
	for n in map.cost.size():
		if map.cost[n] > 0.0 and map.reach[n] == 0:
			var t := Vector2i(n % map.width_tiles, n / map.width_tiles)
			map._set_tile(t.x, t.y, K.CRAG, 1, 0.0, 0.0)
			map.props.append({"kind": "boulder_granite", "pos": map.tile_to_world(t.x, t.y), "tile": t, "canopy": false})


## A path worn from the way out to the road, round whatever is in between. Quick to walk, and it shows where the way out is.
func _trail(enc: Dictionary) -> void:
	var nav := Nav2D.new(map)
	for ex in enc.exits:
		var from: Vector2 = ex.center
		var points := PackedVector2Array([from + (from - Vector2(map.width_px, map.height_px) * 0.5).normalized() * 90.0, from])
		var to: Vector2 = enc.hero.pos if ex.id == "rear" else map.road_waypoints[int(map.road_waypoints.size() * 0.5)]
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		for leg in nav.find_path(from, to):
			var a := points[-1]
			for i in range(1, maxi(2, int(a.distance_to(leg) / 40.0)) + 1):
				var u := i / float(maxi(2, int(a.distance_to(leg) / 40.0)))
				var p := a.lerp(leg, u) + (leg - a).normalized().orthogonal() * sin(u * PI * 2.0) * 7.0 * side
				points.append(p if map.passable(p) else a.lerp(leg, u))
		for i in range(1, points.size()):
			for k in 5:
				var p := points[i - 1].lerp(points[i], k / 4.0)
				if not map.passable(p): continue
				var t := map.world_to_tile(p)
				var n := t.y * map.width_tiles + t.x
				if map.kind[n] in FLAT:
					map._set_tile(t.x, t.y, K.GOAT_TRAIL, map.elev[n], 0.92, minf(map.cover[n], 0.3))
		map.trail_waypoints.append(points)


## Trees where the wood is, bushes in the heather, stones here and there. Pictures only: none of these stops anybody.
func _plants(land: Dictionary, plan: Dictionary) -> void:
	var salt := int(spec.seed) % 7919
	var conifers: bool = spec.family == "rocky" or map._hash(1, 2, salt) < 0.35
	for y in range(1, map.height_tiles - 1):
		for x in range(1, map.width_tiles - 1):
			var n := y * map.width_tiles + x
			var h := map._hash(x, y, salt)
			var at := map.tile_to_world(x, y) + Vector2((map._hash(x, y, salt + 1) - 0.5) * 12.0, (map._hash(x, y, salt + 2) - 0.5) * 9.0)
			if map.kind[n] == K.FOREST_FLOOR:
				if h < 0.27 and (x + y) % 2 == 0:
					map.props.append({"kind": "tree_pine" if (h < 0.2) == conifers else "tree_cork_oak", "pos": at, "tile": Vector2i(x, y), "canopy": true})
				elif h > 0.9:
					map.props.append({"kind": "bush_heather", "pos": at, "tile": Vector2i(x, y), "canopy": false})
			elif map.kind[n] == K.HEATHER and h < 0.13 or map.kind[n] in [K.GRASS, K.HIGH_GRASS] and h < 0.012:
				map.props.append({"kind": "bush_heather", "pos": at, "tile": Vector2i(x, y), "canopy": false})
			elif map.kind[n] in [K.GRASS, K.MEADOW] and h > 0.996 and road_d[n] > 3.0 and float(land.forest) > 0.0:
				map.props.append({"kind": "tree_cork_oak", "pos": at, "tile": Vector2i(x, y), "canopy": true})     # a lone tree


# --- who stands where -----------------------------------------------------------------------------------------------

## The two sides on the still bare ground: {rom, face, lus, keep}. `keep` lists the circles rock and walls stay out of.
func _plan(land: Dictionary) -> Dictionary:
	var points := map.road_waypoints
	var centre := Vector2(map.width_px, map.height_px) * 0.5
	var i := clampi(int(points.size() * rng.randf_range(0.4, 0.48)), 1, points.size() - 2)
	var rom := points[i]
	var along := (points[i + 1] - points[i - 1]).normalized()
	var ambush: bool = spec.initiative == "prepared"
	var gap := maxf(float(land.gap_px["ambush" if ambush else ("roman" if spec.initiative == "roman" else "meeting")]), _apart(ceili(spec.lus / 3.0), legion))
	var turn := (PI * 0.5 if ambush else [0.0, PI * 0.3, PI * 0.5][rng.randi_range(0, 2)] as float) * (1.0 if rng.randf() < 0.5 else -1.0)
	if not ambush and _column() and absf(turn) < 1.2:      # met from the front, the head of the column is nearer than its middle
		var blocks := _blocks()
		var light := blocks.filter(func(b): return b[0] == "velite").size()
		gap += maxf(125.0 + 70.0 * (light - 1) if light > 0 else 0.0, 52.0 + 62.0 * ((blocks.size() - light - 1) / 2)) * cos(turn)
	var best := Vector2.ZERO
	var most := -INF
	for flip in [1.0, -1.0]:        # of the two mirrored places, the one with more land behind it
		var to := along.rotated(turn * flip)
		var p := rom + to * gap
		var room := minf(minf(p.x, map.width_px - p.x), minf(p.y, map.height_px - p.y)) + 0.001 * p.distance_to(centre)
		if room > most:
			most = room
			best = to
	if not ambush and most < 90.0:  # the field is too low for that angle: slide the Romans back so both fit
		rom = (rom - best * (90.0 - most)).clamp(Vector2(90, 90), Vector2(map.width_px - 90, map.height_px - 90))
	var lus := (rom + best * gap).clamp(Vector2(84, 84), Vector2(map.width_px - 84, map.height_px - 84))
	var spread := 60.0 + 3.2 * float(spec.lus)
	var keep := [[lus, spread], [rom, 90.0]]
	return {"rom": rom, "road_i": i, "along": along, "face": best, "lus": lus, "ambush": ambush, "gap": gap, "keep": keep}


## How far from its middle a block of `men` reaches (HybridSim draws a line up two deep, four to ten abreast, 28 px between men).
static func _reach(men: int) -> float:
	var front := clampf(ceilf(men / 2.0), 4.0, maxf(10.0, ceilf(men / 4.0)))
	return maxf((front - 1.0) * 14.0, (ceilf(men / front) - 1.0) * 14.0)


## Between the middles of two enemy blocks at the start, so that the nearest men are still sixty pixels from each other.
static func _apart(a: int, b: int) -> float:
	return _reach(a) + _reach(b) + 60.0


func _table() -> void:
	var w := map.width_tiles + 1
	for table in [_walk, _hide]:
		table.resize(w * (map.height_tiles + 1))
		table.fill(0)
	for y in map.height_tiles:
		var walk := 0
		var hide := 0
		for x in map.width_tiles:
			var n := y * map.width_tiles + x
			if map.reach[n] == 1 and map.cost[n] > 0.0:
				walk += 1
				if map.cover[n] >= 0.45: hide += 1
			_walk[(y + 1) * w + x + 1] = _walk[y * w + x + 1] + walk
			_hide[(y + 1) * w + x + 1] = _hide[y * w + x + 1] + hide


## How much of the square of `r` tiles round p counts in one of the tables.
func _share(table: PackedInt32Array, p: Vector2, r: int) -> float:
	var t := map.world_to_tile(p)
	var w := map.width_tiles + 1
	var x0 := maxi(0, t.x - r)
	var y0 := maxi(0, t.y - r)
	var x1 := mini(map.width_tiles, t.x + r + 1)
	var y1 := mini(map.height_tiles, t.y + r + 1)
	return float(table[y1 * w + x1] - table[y0 * w + x1] - table[y1 * w + x0] + table[y0 * w + x0]) / float((2 * r + 1) * (2 * r + 1))


## The best place near `want` for `men` men: walkable room for all of them, then close by, then what `likes` asks for
## (cover to hide in, high ground to throw from), and never on top of the posts already given.
func _post(want: Vector2, men: int, likes: String, taken: Array, near_road := 0.0) -> Vector2:
	var r := clampi(ceili(sqrt(men * 3.0) * 0.6), 2, 7)
	var best := Vector2.INF
	var top := -INF
	var c := map.world_to_tile(want)
	for y in range(maxi(3, c.y - 9), mini(map.height_tiles - 3, c.y + 10)):
		for x in range(maxi(3, c.x - 9), mini(map.width_tiles - 3, c.x + 10)):
			var n := y * map.width_tiles + x
			if map.cost[n] <= 0.0 or map.reach[n] == 0 or road_d[n] < near_road or map.kind[n] == K.STAIRS:
				continue
			var p := map.tile_to_world(x, y)
			var room := _share(_walk, p, r)
			if room < 0.55:
				continue
			var score := room * 60.0 - p.distance_to(want) * 0.55
			if likes == "cover": score += 240.0 * _share(_hide, p, r)
			if likes == "height" and map.elev[n] == 2: score += 90.0
			for t in taken:
				score -= maxf(0.0, float(t[1]) - p.distance_to(t[0])) * 4.0
			if score > top:
				top = score
				best = p
	taken.append([best, 34.0 + r * T])
	return best


func _encounter(plan: Dictionary, land: Dictionary) -> Dictionary:
	var face: Vector2 = plan.face
	var across := face.orthogonal()
	var to_rom := (-face).angle()
	var each := ceili(maxi(1, int(spec.lus) - 1) / 3.0)
	var romans := _romans(plan)
	var taken := romans.map(func(r): return [r.pos, _apart(each, r.roles.size())])     # nobody of ours is posted among them
	var ambush: bool = plan.ambush
	var likes := "cover" if ambush else ""
	var verge := 4.2 if ambush and map.road_style != "" else 0.0
	var apart := 58.0 + 5.0 * each
	var first := _post(plan.lus + across * apart * 0.8, each, likes, taken, verge)
	# an ambush may close from both sides of the road; a line of battle never does
	var pincer := ambush and rng.randf() < 0.4
	var second := _post(plan.rom - face * plan.gap if pincer else plan.lus - across * apart * 0.8, each, likes, taken, verge)
	var third := _post(plan.lus + face * (52.0 if not ambush else 34.0), each, "height", taken, verge)
	var hero_at := _post(first.lerp(plan.rom, 0.16) if first != Vector2.INF else plan.lus, 1, likes, romans.map(func(r): return [r.pos, _reach(r.roles.size()) + 70.0]), verge)
	var line := Formation2D.FormationType.LINE
	var squads := []
	for q in [[1, "Blades", first, "espadeiro", Formation2D.FormationType.WEDGE if each <= 6 else line], [2, "Spears", second, "lanceiro", line], [3, "Slingers", third, "fundeiro", line]]:
		var h: float = (plan.rom - q[2]).angle() if q[2] != Vector2.INF else to_rom
		squads.append({"id": q[0], "key": q[0], "name": q[1], "pos": q[2], "heading": h, "formation": q[4], "roles": [q[3], q[3], q[3], q[3]], "order": "defend"})
	var exits := _exits(plan)
	var objects := []
	for ex in exits:
		objects.append({"id": "withdraw_" + str(ex.id), "kind": "withdrawal", "label": "WITHDRAW", "pos": ex.center, "impact_pos": ex.center, "radius": 46.0, "effect": {}})
	if ambush:     # they had time to bring spare javelins up
		var cache := _post(hero_at + across * 40.0, 1, "", [[hero_at, 30.0]], verge)
		objects.append({"id": "javelins", "kind": "javelins", "label": "JAVELINS", "pos": cache, "impact_pos": cache, "radius": 38.0, "effect": {}})
	map.exits = exits
	var out: Vector2 = map.road_waypoints[0]
	var end := map.road_waypoints[-1]
	if spec.cargo or end.distance_to(plan.lus) >= out.distance_to(plan.lus):
		out = end
	out = _open_near(out)
	return {
		"id": "field", "title": title_of(spec), "subtitle": "", "map_kind": "field",
		"camera_focus": (plan.lus + plan.rom) * 0.5, "camera_zoom": clampf(760.0 / (float(plan.gap) + 260.0), 1.3, 2.15),
		"allow_extract_victory": true, "time_limit_s": 240.0,
		"hero": {"pos": hero_at, "heading": to_rom, "role": "viriato", "weapon": HybridSim.WeaponKind.FALCATA, "ammo": 5, "max_hp": 165.0},
		"squads": squads, "romans": romans,
		"cart": {"road_dist": _road_length(int(plan.road_i)), "bundles": 3} if spec.cargo else {},
		"objects": objects, "ambush_zones": [], "exits": exits, "roman_exit": out,
		"hunt": spec.initiative in ["roman", "meeting"],
		"objectives": [{"id": "break", "kind": "seize", "label": "Break the Romans", "pos": romans[0].pos if not romans.is_empty() else plan.rom}],
	}


func _road_length(upto: int) -> float:
	var d := 0.0
	for i in range(1, upto + 1):
		d += map.road_waypoints[i - 1].distance_to(map.road_waypoints[i])
	return d


## On the march along the road; but a force large enough for larger bands that sees us coming is drawn up for battle (R10-B).
func _column() -> bool:
	return map.road_style != "" and spec.initiative != "roman" and (legion <= int(rules().legion) or spec.initiative == "prepared")


## The Romans in blocks of one kind: [[role, men]], light men first.
func _blocks() -> Array:
	var blocks := []
	for role in ["velite", "legionario"]:
		var men := 0
		for g in spec.groups:
			if ("legionario" if g.role == "legionario" else "velite") == role: men += int(g.men)
		var most := legion if role == "legionario" else velites
		var n := ceili(men / float(most))
		for i in n:
			blocks.append([role, men / n + (1 if i < men % n else 0)])
	return blocks


## Maniples in column along the road, the light men in front; or, off the road or coming for the company, abreast.
func _romans(plan: Dictionary) -> Array:
	var blocks := _blocks()
	var out := []
	var taken := []
	var column := _column()
	var length := _road_length(map.road_waypoints.size() - 1)
	var start := _road_length(int(plan.road_i))
	var face: Vector2 = plan.face
	var ranks := {"velite": 0, "legionario": 0}
	var officers := 1 + (blocks.size() - 1) / 4
	for k in blocks.size():
		var role: String = blocks[k][0]
		var i := int(ranks[role])
		ranks[role] = i + 1
		var want: Vector2
		var heading := face.angle()
		if column:
			# the wagon's place is `start`: legionaries before and behind it, velites ahead of everybody
			var deep := 28.0 * maxf(0.0, ceilf(int(blocks[k][1]) / (_reach(int(blocks[k][1])) / 14.0 + 1.0)) - 2.0)     # R10-B: a large maniple is deeper than the two ranks these distances were made for
			var step := (125.0 + 70.0 * i + deep * (i + 1)) if role == "velite" else (52.0 + 62.0 * (i / 2) + deep * (i / 2 + 0.5)) * (1.0 if i % 2 == 0 else -1.0)
			var on := _road_at(clampf(start + step, 40.0, length - 40.0))
			want = on[0]
			heading = on[1]
		else:
			var n: int = blocks.filter(func(b): return b[0] == role).size()
			want = plan.rom + face * (46.0 if role == "velite" else 0.0) + face.orthogonal() * (float(i) - (n - 1) * 0.5) * maxf(92.0, 2.0 * _reach(int(blocks[k][1])) + 40.0)
		want = want.clamp(Vector2(60, 60), Vector2(map.width_px - 60, map.height_px - 60))
		var officer: bool = role == "legionario" and i < officers
		out.append({"id": 101 + k, "name": "Velites" if role == "velite" else ("Centurion's Maniple" if officer else "Maniple"), "pos": _post(want, int(blocks[k][1]), "", taken),
			"heading": heading, "formation": Formation2D.FormationType.LINE, "roles": range(int(blocks[k][1])).map(func(_x): return role),
			"officer": officer, "scout": role == "velite", "order": "patrol"})
	return out


func _road_at(d: float) -> Array:
	for i in range(1, map.road_waypoints.size()):
		var a := map.road_waypoints[i - 1]
		var b := map.road_waypoints[i]
		if d <= a.distance_to(b) or i == map.road_waypoints.size() - 1:
			return [a.lerp(b, clampf(d / a.distance_to(b), 0.0, 1.0)), (b - a).angle()]
		d -= a.distance_to(b)
	return [map.road_waypoints[0], 0.0]


## Two ways out for the company: the nearest edge behind it, and another well away from the first and from the Romans.
func _exits(plan: Dictionary) -> Array[Dictionary]:
	var edge := []
	for x in range(5, map.width_tiles - 5, 3):
		edge.append(Vector2i(x, 3))
		edge.append(Vector2i(x, map.height_tiles - 4))
	for y in range(5, map.height_tiles - 5, 3):
		edge.append(Vector2i(3, y))
		edge.append(Vector2i(map.width_tiles - 4, y))
	var out: Array[Dictionary] = []
	for id in ["rear", "side"]:
		var best := Vector2.INF
		var top := -INF
		for t: Vector2i in edge:
			var p := map.tile_to_world(t.x, t.y)
			if not map.reachable(p) or _share(_walk, p, 2) < 0.6 or road_d[t.y * map.width_tiles + t.x] < 4.0:
				continue
			var score := p.distance_to(plan.rom) * 0.6 - p.distance_to(plan.lus)
			if id == "side":
				score = p.distance_to(plan.rom) * 0.6 - absf(p.distance_to(plan.lus) - 380.0) + minf(0.0, p.distance_to(out[0].center) - 420.0) * 3.0
			if score > top:
				top = score
				best = p
		out.append({"id": id, "name": "The way back" if id == "rear" else "The other way", "rect": Rect2(best - Vector2(44, 44), Vector2(88, 88)), "center": best})
	return out


func _open_near(p: Vector2) -> Vector2:
	var t := map.world_to_tile(p.clamp(Vector2(24, 24), Vector2(map.width_px - 24, map.height_px - 24)))
	for r in 6:
		for y in range(t.y - r, t.y + r + 1):
			for x in range(t.x - r, t.x + r + 1):
				if map.reachable(map.tile_to_world(x, y)) if map.in_bounds(x, y) else false:
					return map.tile_to_world(x, y)
	return p


# --- is it a field one can fight on? --------------------------------------------------------------------------------

## What is wrong with this ground; empty means it can be fought on. Everything a player or a Roman must be able to do is
## walked here with the game's own navigation.
func problems(enc: Dictionary) -> Array:
	var out := []
	for sq in enc.squads + enc.romans + [enc.hero]:
		if sq.pos == Vector2.INF:
			return ["no room for " + str(sq.get("name", "the hero"))]
	for ex in enc.exits:
		if ex.center == Vector2.INF:
			return ["no way out"]
	var nav := Nav2D.new(map)
	var check := HybridEncounterAdapter.validate_encounter(enc, map, nav)
	out.append_array(check.errors)
	var open := 0
	for c in map.cost:
		if c > 0.0: open += 1
	if open < int(map.cost.size() * 0.7):
		out.append("too much rock")
	for i in map.road_waypoints.size() - 1:     # the whole road, wide enough for a wagon and the men beside it
		for k in 4:
			var p := map.road_waypoints[i].lerp(map.road_waypoints[i + 1], k / 4.0)
			var t := map.world_to_tile(p)
			for d in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if map.in_bounds(t.x + d.x, t.y + d.y) and map.cost[map.idx(t.x + d.x, t.y + d.y)] <= 0.0:
					out.append("the road is blocked")
					return out
	if not out.is_empty():
		return out
	for sq in enc.squads:
		for to in [enc.exits[0].center, enc.exits[1].center, enc.romans[0].pos]:
			if nav.find_path(sq.pos, to).is_empty():
				return ["%s cannot get about" % sq.name]
	for sq in enc.romans:
		if nav.find_path(sq.pos, enc.roman_exit).is_empty():
			return ["%s cannot get away" % sq.name]
	var nearest := INF
	var each := ceili(maxi(1, int(spec.lus) - 1) / 3.0)
	for a in enc.squads:
		for b in enc.romans:
			nearest = minf(nearest, (a.pos as Vector2).distance_to(b.pos) - _apart(each, b.roles.size()))
	if nearest < 0.0:
		out.append("the sides start on top of each other")
	elif nearest > 420.0:
		out.append("the sides start too far apart")
	return out
