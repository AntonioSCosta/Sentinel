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
## Land worked beyond the walls: seen, never walked.
const FAR_FIELDS: Array[Rect2i] = [Rect2i(-10, 6, 9, 9), Rect2i(-10, 38, 9, 10), Rect2i(51, -10, 14, 8)]
## Where the village's land ends, side by side: [from tile, to tile, what stands there, depth in tiles]. Plots end in dry-stone
## walls, the pasture in rails, and the rest where the ground itself stops you ("wild": outcrops, thicket or a grove).
const EDGES := {
	"n": [[0, 21, "wall", 3], [21, 45, "wild", 3], [45, 72, "wall", 3]],
	"s": [[0, 23, "wall", 3], [23, 52, "wild", 2], [52, 72, "rail", 3]],
	"w": [[0, 18, "wall", 4], [18, 36, "wild", 4], [36, 52, "wall", 4]],
	"e": [[0, 16, "wall", 3], [16, 38, "wild", 3], [38, 52, "rail", 3]],
}
## Groves and lone trees out in the country: [centre tile, how many]. Gaps between them are what makes it open.
const GROVES := [[Vector2i(-4, -5), 4], [Vector2i(31, -5), 3], [Vector2i(44, -8), 1], [Vector2i(15, -7), 1], [Vector2i(76, 2), 3],
	[Vector2i(75, 17), 1], [Vector2i(77, 33), 4], [Vector2i(74, 45), 1], [Vector2i(66, 57), 4], [Vector2i(48, 56), 1],
	[Vector2i(27, 57), 5], [Vector2i(9, 56), 2], [Vector2i(-6, 53), 3], [Vector2i(-5, 30), 2], [Vector2i(-8, 22), 1]]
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
## `country` is what stands along the edge and beyond it, as [{id, at, k, kind}] for the scene to place (kind "stand" = a v_* picture).
## `paths` are the ways people have worn, as [{points, width}], for VillageGround to draw.
static func build(s: Dictionary, look: Dictionary) -> Dictionary:
	var seed := absi(String(s.id).hash())
	var kinds := PackedStringArray()
	var cost := PackedFloat32Array()
	var cover := PackedFloat32Array()
	kinds.resize(W * H)
	cost.resize(W * H)
	cover.resize(W * H)
	var depth := _edge_depths(seed)
	for ty in H:
		for tx in W:
			var i := ty * W + tx
			kinds[i] = "MEADOW" if hash01(tx / 5, ty / 5, seed) < 0.22 else "GRASS"
			cost[i] = 1.0
			cover[i] = 0.0
			if ty < depth.n[tx] or ty >= H - depth.s[tx] or tx < depth.w[ty] or tx >= W - depth.e[ty]:
				cost[i] = 0.0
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
	# a few trees and bushes among the houses, none on anything built
	var keep_clear := func(t: Vector2i) -> bool:
		if cost[t.y * W + t.x] <= 0.0:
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
			if hash01(tx, ty, seed + 7) > 0.016 or keep_clear.call(t):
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
		"pen": PEN, "fields": FIELDS, "far_fields": FAR_FIELDS, "paths": paths, "country": _country(seed, depth, paths, houses),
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
		{"points": _bend(Vector2(62.0 * T, 25.0 * T), Vector2(63.0 * T, 15.5 * T), -10.0, 6), "width": 5.0},
		{"points": _bend(Vector2(20.0 * T, 32.4 * T), Vector2(-11.0 * T, 28.0 * T), 26.0, 8), "width": 6.0}]   # the lane to the far plots
	for h in houses:   # from each door to the nearest point of a way already worn
		var from: Vector2 = h.front + Vector2(0, -6)
		var best := c
		for way in out.slice(0, 5):
			for q: Vector2 in way.points:
				if absf(q.y) < H * T and q.distance_squared_to(from) < best.distance_squared_to(from):
					best = q
		out.append({"points": _bend(from, best, 9.0 if h.tile.x % 2 == 0 else -9.0, h.tile.x), "width": 6.0 if not h.burnt else 4.5})
	return out


## How far in from the map's side the edge lies at `s` px along it: walls and rails bow a little, wild ground wanders.
static func _edge_px(side: String, s: float, seed: int) -> float:
	if (side == "s" and s >= 33.0 * T and s < 41.0 * T) or (side == "e" and s >= 23.0 * T and s < 28.0 * T):
		return 2.0 * T                   # the road and the trail go through
	var k := float(seed % 97) + float(side.unicode_at(0))
	for run in EDGES[side]:
		if s < float(run[1] * T):
			if run[2] == "wild":
				var ease := minf(1.0, minf(s - float(run[0] * T), float(run[1] * T) - s) / 60.0)   # meets its neighbours where they stand
				return float(run[3] * T) + ease * (18.0 + sin(s * 0.034 + k) * 15.0 + sin(s * 0.0145 + k * 2.0) * 11.0)
			return float(run[3] * T) + sin(s * 0.0125 + k) * 11.0 + sin(s * 0.04 + k) * 2.5
	return 3.0 * T


## The same edge in whole tiles: {side: [tiles deep, for each tile along it]}.
static func _edge_depths(seed: int) -> Dictionary:
	var out := {}
	for side: String in EDGES:
		var a := PackedInt32Array()
		for i in (H if side in ["w", "e"] else W):
			a.append(maxi(2, roundi(_edge_px(side, (float(i) + 0.5) * T, seed) / T)))
		out[side] = a
	return out


## The edge you can see (walls, rails, rock, thicket) and the country past it.
static func _country(seed: int, depth: Dictionary, paths: Array, houses: Array) -> Array:
	var out := []
	var on_way := func(p: Vector2, r: float) -> bool:
		for way in paths:
			for i in range(1, way.points.size()):
				if p.distance_to(Geometry2D.get_closest_point_to_segment(p, way.points[i - 1], way.points[i])) < r + way.width:
					return true
		return false
	var put := func(id: String, at: Vector2, k: float, kind: String) -> void:
		out.append({"id": id, "at": at.round(), "k": k, "kind": kind})
	var salt := 0
	for side: String in EDGES:
		var upright := side in ["w", "e"]
		for run in EDGES[side]:
			salt += 1
			var wild: String = ["rock", "thicket", "grove"][(seed + salt) % 3]
			var step := {"wall": 13.0 if upright else 50.0, "rail": 20.0 if upright else 47.0}.get(run[2], 8.5) as float
			var s := float(run[0] * T) + step * 0.5
			var n := 0
			while s < float(run[1] * T):
				n += 1
				var d := _edge_px(side, s, seed) - 5.0
				var at := Vector2(s, d) if side == "n" else (Vector2(s, H * T - d + 6.0) if side == "s" else (Vector2(d, s) if side == "w" else Vector2(W * T - d, s)))
				s += step
				var across := clampi(int(at.x / T), 0, W - 1) if upright else clampi(int(at.y / T), 0, H - 1)
				if upright and (at.y < depth.n[across] * T - 9.0 or at.y > (H - depth.s[across]) * T + 9.0) \
						or not upright and (at.x < depth.w[across] * T - 12.0 or at.x > (W - depth.e[across]) * T + 4.0):
					continue                 # the corners belong to one side only
				var h := hash01(n, salt, seed + 61)
				if run[2] == "wall":
					if on_way.call(at, 6.0):
						continue
					if h < (0.03 if upright else 0.08):    # a fallen length
						put.call("rock", at + Vector2(3.0, 2.0), 0.36, "rock")
					else:
						put.call("v_wall_side" if upright else ("v_wall_a" if h < 0.55 else "v_wall_b"), at, 1.0, "stand")
				elif run[2] == "rail":
					if not on_way.call(at, 4.0):
						put.call("v_fence_side" if upright else ["v_fence_a", "v_fence_b", "v_fence_c"][n % 3], at, 1.0, "stand")
				else:
					var out_by := pow(hash01(n, salt, seed + 63), 1.6) * 44.0      # thickest at the line, thinning outwards
					var away: Vector2 = {"n": Vector2.UP, "s": Vector2.DOWN, "w": Vector2.LEFT, "e": Vector2.RIGHT}[side]
					at += away * out_by + away.orthogonal() * (hash01(n, salt, seed + 64) - 0.5) * 22.0
					if on_way.call(at, 11.0):
						continue
					var k := 0.55 + 0.4 * hash01(n, salt, seed + 65)
					if wild == "rock" and h < 0.62:
						put.call("granite" if h > 0.2 else "rock", at, k * (0.9 if h > 0.2 else 0.8), "rock")
					elif wild == "grove" and h < 0.17:
						put.call(["oak", "holm", "copper", "holm"][n % 4], at, 0.42 + 0.22 * k, "tree")
					elif h < 0.86:
						put.call("scrub" if h > 0.66 else "heather", at, k, "shrub")
					else:
						put.call("granite" if h < 0.94 else "rock", at, 0.5 * k, "rock")
	for i in 3:                          # the lane west is shut with a hurdle
		var gate := Vector2(_edge_px("w", 31.0 * T, seed) - 3.0, 0.0)
		for q: Vector2 in paths[9].points:
			if absf(q.x - gate.x) < 13.0:
				gate.y = q.y
		put.call("v_fence_side", gate + Vector2(0.0, 13.0 * float(i) - 8.0), 1.0, "stand")
	for g in GROVES:
		salt += 1
		var c := tile_px(g[0]) + Vector2(hash01(salt, 1, seed) - 0.5, hash01(salt, 2, seed) - 0.5) * 70.0
		for i in int(g[1]):
			var a := TAU * (float(i) / float(g[1]) + hash01(salt, i, seed + 71) * 0.12)
			var at := c + Vector2(cos(a) * 1.35, sin(a) * 0.8) * (26.0 + 22.0 * hash01(salt, i, seed + 72)) * (0.0 if g[1] == 1 else 1.0)
			if on_way.call(at, 24.0):
				continue
			put.call(["oak", "holm", "pine", "copper", "holm"][(salt + i * 2 + seed) % 5], at, 0.6 + 0.28 * hash01(salt, i, seed + 73), "tree")
			if i % 2 == 0:
				put.call("scrub", at + Vector2(24.0 * hash01(salt, i, 5) - 12.0, 9.0), 0.6, "shrub")
	put.call("holm", tile_px(CENTRE) + Vector2(-80.0, -64.0), 0.92, "tree")   # the old oak over the square
	for f in FIELDS:                     # stones the plough turned up, thrown to a corner
		salt += 1
		var c := Vector2(f.end * T) + Vector2(10.0, -6.0)
		for i in 3:
			var at := c + Vector2(hash01(salt, i, 3) * 17.0, hash01(salt, i, 4) * 12.0)
			if not on_way.call(at, 4.0):
				put.call("rock", at, 0.24 + 0.12 * hash01(salt, i, 6), "rock")
	for h in houses:                     # nettles and heath behind the walls, where nobody treads
		var at: Vector2 = h.px + Vector2(66.0 if hash01(h.tile.x, 3, seed) < 0.5 else -66.0, -12.0)
		if not on_way.call(at, 8.0):
			put.call("scrub" if h.tile.y % 2 == 0 else "heather", at, 0.62, "shrub")
			put.call("heather", at + Vector2(13.0, 9.0), 0.42, "shrub")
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
