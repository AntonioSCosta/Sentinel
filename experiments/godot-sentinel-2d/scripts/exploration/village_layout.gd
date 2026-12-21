class_name VillageLayout
extends RefCounted
## The ground plan of a Lusitanian village (V0.10a), built as a `sentinel.godot2d.scenario/1` document so the existing
## ScenarioMapLoader, EaglesRoadMap and MapRenderer2D draw and collide with it like every other place. One plan serves every
## village: the same square, the same four places (chief's house, granary, forge, pen), a ring of roundhouses whose number
## follows the village's families, and a road in from the south. The id seeds the small differences (which plots the
## houses take, where the trees stand), so a village always looks like itself.
##
## Only geometry lives here. What the village is going through (smoke, burnt roofs, people, fields) is VillageLook.

const W := 72
const H := 52
const T := 16
const CENTRE := Vector2i(36, 30)
## Where the houses may stand (centre tiles), scattered as a settlement grows: no plot mirrors another. Each keeps clear of
## the four places, the road and the square.
const HOUSE_SLOTS: Array[Vector2i] = [Vector2i(26, 21), Vector2i(47, 20), Vector2i(26, 38), Vector2i(49, 37),
	Vector2i(30, 43), Vector2i(43, 43), Vector2i(15, 22), Vector2i(57, 21), Vector2i(25, 12), Vector2i(45, 11)]
## Blocked footprints, as tile rectangles (x, y, w, h). A building's model is centred on its block; the chief's forecourt
## and the forge's working front lie outside theirs.
const CHIEF_BLOCK := Rect2i(33, 14, 7, 4)
const GRANARY_BLOCK := Rect2i(47, 27, 7, 2)
const FORGE_BLOCK := Rect2i(18, 29, 7, 2)
const PEN := Rect2i(54, 39, 10, 6)
const FIELDS: Array[Rect2i] = [Rect2i(8, 10, 10, 6), Rect2i(54, 7, 11, 7), Rect2i(7, 38, 13, 7)]
## Half extents, in tiles, of the ground a house keeps for itself.
const HOUSE_BLOCK := Vector2i(5, 3)

static func tile_px(t: Vector2i) -> Vector2:
	return Vector2(t.x * T + T * 0.5, t.y * T + T * 0.5)


## Integer hash in 0..1 (no floats in the mix, so it is identical on every machine).
static func hash01(x: int, y: int, salt: int) -> float:
	var n: int = ((x * 374761393) + (y * 668265263) + (salt * 144665)) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float((n ^ (n >> 16)) & 0xffff) / 65535.0


## The plan for settlement `s` seen as `look` (VillageLook.of). Returns
## {scenario, chief, granary, forge, pen, fields, houses: [{tile, px, front, burnt, model}], paths, spots, spawn, plaza}.
## `paths` are the ways people have worn, as [{points, width}], for VillageGround to draw.
static func build(s: Dictionary, look: Dictionary) -> Dictionary:
	var seed := absi(String(s.id).hash())
	var kinds := PackedStringArray()
	var cost := PackedFloat32Array()
	var cover := PackedFloat32Array()
	kinds.resize(W * H)
	cost.resize(W * H)
	cover.resize(W * H)
	for ty in H:
		for tx in W:
			var i := ty * W + tx
			kinds[i] = "MEADOW" if hash01(tx / 5, ty / 5, seed) < 0.22 else "GRASS"
			cost[i] = 1.0
			cover[i] = 0.0
			if minf(minf(tx, W - 1 - tx), minf(ty, H - 1 - ty)) < 2.0:
				kinds[i] = "FOREST_FLOOR"
				cost[i] = 0.0
				cover[i] = 0.6
	var set_tile := func(t: Vector2i, kind: String, c: float) -> void:
		if t.x >= 0 and t.y >= 0 and t.x < W and t.y < H:
			kinds[t.y * W + t.x] = kind
			cost[t.y * W + t.x] = c
			cover[t.y * W + t.x] = 0.0
	var block := func(r: Rect2i) -> void:
		for ty in range(r.position.y, r.position.y + r.size.y):
			for tx in range(r.position.x, r.position.x + r.size.x):
				cost[ty * W + tx] = 0.0
	# the square, trodden earth around the hearth
	for ty in range(CENTRE.y - 5, CENTRE.y + 6):
		for tx in range(CENTRE.x - 6, CENTRE.x + 7):
			if Vector2(tx - CENTRE.x, (ty - CENTRE.y) * 1.25).length() <= 4.6:
				set_tile.call(Vector2i(tx, ty), "ROAD", 0.9)
	# the road in from the south, a little crooked, and the trail out to the east
	var road: Array = []
	for ty in range(H - 1, CENTRE.y + 3, -1):
		var cx := 36 + roundi(sin(float(ty) * 0.33) * 1.6)
		for tx in range(cx - 1, cx + 2):
			set_tile.call(Vector2i(tx, ty), "ROAD", 0.85)
		if (H - 1 - ty) % 6 == 0:
			road.append([float(cx * T + T / 2), float(ty * T + T / 2)])
	road.append([float(CENTRE.x * T + T / 2), float((CENTRE.y + 4) * T)])
	road.append([float(CENTRE.x * T + T / 2), float((CENTRE.y + 3) * T)])
	var trail: Array = []
	for tx in range(CENTRE.x + 5, W):
		var ty2 := 25 + roundi(sin(float(tx) * 0.4) * 0.8)
		set_tile.call(Vector2i(tx, ty2), "GOAT_TRAIL", 0.9)
		if (tx - CENTRE.x) % 6 == 0:
			trail.append([float(tx * T + T / 2), float(ty2 * T + T / 2)])
	# a footpath from the square up to the chief's door
	var chief_path: Array = []
	for ty in range(CHIEF_BLOCK.position.y + CHIEF_BLOCK.size.y, CENTRE.y - 3):
		set_tile.call(Vector2i(CENTRE.x, ty), "GOAT_TRAIL", 0.9)
		if (ty - CHIEF_BLOCK.position.y) % 3 == 0:
			chief_path.append([float(CENTRE.x * T + T / 2), float(ty * T + T / 2)])
	chief_path.append([float(CENTRE.x * T + T / 2), float((CENTRE.y - 3) * T)])
	# the four places and the houses
	for r in [CHIEF_BLOCK, GRANARY_BLOCK, FORGE_BLOCK]:
		block.call(r)
	var order := range(HOUSE_SLOTS.size())
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in range(order.size() - 1, 0, -1):   # seeded shuffle: which plots a small village builds on
		var j := rng.randi_range(0, i)
		var tmp: int = order[i]
		order[i] = order[j]
		order[j] = tmp
	var houses := []
	var props := []
	for k in mini(int(look.houses), HOUSE_SLOTS.size()):
		var t: Vector2i = HOUSE_SLOTS[order[k]]
		block.call(Rect2i(t.x - 2, t.y - 1, HOUSE_BLOCK.x, HOUSE_BLOCK.y))
		var px := tile_px(t)
		var burnt := k < int(look.burnt)
		houses.append({"tile": t, "px": px, "front": px + Vector2(0, 38), "burnt": burnt, "model": (k + seed) % 3})
	block.call(Rect2i(PEN.position.x, PEN.position.y, PEN.size.x, 1))   # the fence, not the grass inside
	block.call(Rect2i(PEN.position.x, PEN.position.y + PEN.size.y - 1, PEN.size.x, 1))
	block.call(Rect2i(PEN.position.x, PEN.position.y, 1, PEN.size.y))
	block.call(Rect2i(PEN.position.x + PEN.size.x - 1, PEN.position.y, 1, PEN.size.y))
	var paths := _paths(houses)
	# trees and scrub: dense at the edge, sparse between, none on anything built
	var keep_clear := func(t: Vector2i) -> bool:
		if cost[t.y * W + t.x] <= 0.0 and minf(minf(t.x, W - 1 - t.x), minf(t.y, H - 1 - t.y)) >= 2.0:
			return true
		var k := kinds[t.y * W + t.x]
		if k == "ROAD" or k == "GOAT_TRAIL":
			return true
		for f in FIELDS:
			if Rect2i(f.position - Vector2i(1, 1), f.size + Vector2i(2, 2)).has_point(t):
				return true
		if PEN.grow(1).has_point(t):
			return true
		for h in houses:
			if absi(t.x - h.tile.x) <= 5 and t.y >= h.tile.y - 5 and t.y <= h.tile.y + 8:   # a crown to the south would hide the door
				return true
		for r in [CHIEF_BLOCK, GRANARY_BLOCK, FORGE_BLOCK]:
			if r.grow_individual(3, 3, 3, 6).has_point(t):
				return true
		for way in paths:
			for q: Vector2 in way.points:
				if q.distance_squared_to(tile_px(t)) < 1100.0:
					return true
		return (Vector2(t.x - CENTRE.x, (t.y - CENTRE.y) * 1.3).length() < 11.0)
	for ty in range(2, H - 2):
		for tx in range(2, W - 2):
			var t := Vector2i(tx, ty)
			var edge := minf(minf(tx, W - 1 - tx), minf(ty, H - 1 - ty))
			var density := 0.5 if edge <= 4.0 else 0.012
			if hash01(tx, ty, seed + 7) > density or keep_clear.call(t):
				continue
			var pick := hash01(tx, ty, seed + 19)
			var kind := "tree_cork_oak" if pick < 0.5 else ("tree_pine" if pick < 0.72 else ("bush_heather" if pick < 0.93 else "boulder_granite"))
			var at := tile_px(t) + Vector2((hash01(tx, ty, seed + 3) - 0.5) * 10.0, (hash01(tx, ty, seed + 5) - 0.5) * 8.0)
			props.append({"kind": kind, "tile": [tx, ty], "px": [at.x, at.y], "canopy": kind.begins_with("tree")})
	var exits := [
		{"id": "south-road", "name": "road", "rect": [32 * T, (H - 3) * T, 9 * T, 3 * T], "center": [36.0 * T + 8.0, (H - 2.0) * T]},
		{"id": "east-trail", "name": "east trail", "rect": [(W - 3) * T, 23 * T, 3 * T, 5 * T], "center": [(W - 1.0) * T, 25.0 * T + 8.0]},
	]
	var scenario := {
		"format": "sentinel.godot2d.scenario/1", "export": "sentinel.godot2d.export/1", "id": "village-" + String(s.id),
		"title": String(s.id), "seed": seed, "tile_px": T,
		"grid": {"w": W, "h": H, "kinds": Array(kinds), "elev": _zeros(W * H), "cost": Array(cost), "cover": Array(cover)},
		"props": props, "road": {"waypoints": road}, "trails": [trail, chief_path], "exits": exits,
		"prep_anchors": [], "battle": {"type": "exploration"}, "metadata": {"exploration": true, "settlement": String(s.id)},
	}
	var middle := func(r: Rect2i) -> Vector2:
		return Vector2(r.position * T) + Vector2(r.size * T) * 0.5
	var plaza := tile_px(CENTRE)
	return {
		"scenario": scenario, "houses": houses, "plaza": plaza,
		"chief": {"block": CHIEF_BLOCK, "at": middle.call(CHIEF_BLOCK) + Vector2(0, -6)},
		"granary": {"block": GRANARY_BLOCK, "at": middle.call(GRANARY_BLOCK)},
		"forge": {"block": FORGE_BLOCK, "at": middle.call(FORGE_BLOCK)},
		"pen": PEN, "fields": FIELDS, "paths": paths,
		"spots": {"chief": middle.call(CHIEF_BLOCK) + Vector2(0, 48), "granary": middle.call(GRANARY_BLOCK) + Vector2(4, 36),
			"forge": middle.call(FORGE_BLOCK) + Vector2(6, 38)},
		"spawn": Vector2(36.0 * T + 8.0, (H - 6.0) * T),
	}


## The ways worn into the grass: the road, the trail, and the footpaths that branch off them to every door in use. Each is
## bent by the hash, never straight, and no two are the same width.
static func _paths(houses: Array) -> Array:
	var c := tile_px(CENTRE)
	var road: Array[Vector2] = []
	for ty in range(H + 11, CENTRE.y + 1, -2):
		road.append(Vector2(36.5 * T + sin(float(ty) * 0.33) * 1.6 * T, ty * T))
	road.append(c + Vector2(4, 12))
	var trail: Array[Vector2] = [c + Vector2(20, -4), c + Vector2(76, -26)]
	for tx in range(CENTRE.x + 9, W + 11, 3):
		trail.append(Vector2(tx * T, (25.5 + sin(float(tx) * 0.4) * 0.8) * T))
	var out := [{"points": road, "width": 15.0}, {"points": trail, "width": 9.0},
		{"points": _bend(c + Vector2(-2, -10), Vector2(36.6 * T, 19.6 * T), 13.0, 1), "width": 10.0},
		{"points": _bend(c + Vector2(-18, 4), Vector2(22.0 * T, 32.4 * T), -16.0, 2), "width": 10.0},
		{"points": _bend(c + Vector2(76, -26), Vector2(50.6 * T, 29.8 * T), 12.0, 3), "width": 9.0},
		{"points": _bend(road[4], Vector2(55.5 * T, 46.5 * T), 18.0, 4), "width": 7.0},
		{"points": _bend(Vector2(22.0 * T, 32.4 * T), Vector2(16.5 * T, 37.8 * T), 10.0, 5), "width": 5.5},
		{"points": _bend(Vector2(36.6 * T, 21.5 * T), Vector2(17.5 * T, 14.0 * T), 20.0, 7), "width": 4.5},
		{"points": _bend(Vector2(62.0 * T, 25.0 * T), Vector2(63.0 * T, 15.5 * T), -10.0, 6), "width": 5.0}]
	for h in houses:   # from each door to the nearest point of a way already worn
		var from: Vector2 = h.front + Vector2(0, -6)
		var best := c
		for way in out.slice(0, 5):
			for q: Vector2 in way.points:
				if absf(q.y) < H * T and q.distance_squared_to(from) < best.distance_squared_to(from):
					best = q
		out.append({"points": _bend(from, best, 9.0 if h.tile.x % 2 == 0 else -9.0, h.tile.x), "width": 6.0 if not h.burnt else 4.5})
	return out


static func _bend(a: Vector2, b: Vector2, sag: float, salt: int) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var side := (b - a).normalized().orthogonal()
	var n := maxi(3, int(a.distance_to(b) / 22.0))
	for i in n + 1:
		var u := float(i) / float(n)
		var stray := (hash01(i, salt, 77) - 0.5) * 9.0 if i > 0 and i < n else 0.0
		out.append(a.lerp(b, u) + side * (sin(u * PI) * sag + stray))
	return out


static func _zeros(n: int) -> Array:
	var a := []
	a.resize(n)
	a.fill(0)
	return a
