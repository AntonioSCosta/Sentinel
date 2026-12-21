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
## Where the roundhouses may stand (centre tiles). Each keeps clear of the four places, the road and the square.
const HOUSE_SLOTS: Array[Vector2i] = [Vector2i(26, 22), Vector2i(46, 22), Vector2i(24, 36), Vector2i(48, 36),
	Vector2i(30, 41), Vector2i(42, 41), Vector2i(14, 24), Vector2i(58, 23), Vector2i(27, 13), Vector2i(45, 13)]
## Blocked footprints, as tile rectangles (x, y, w, h).
const CHIEF_BLOCK := Rect2i(34, 15, 4, 3)
const GRANARY_BLOCK := Rect2i(51, 27, 5, 3)
const FORGE_BLOCK := Rect2i(17, 27, 5, 3)
const PEN := Rect2i(56, 41, 10, 6)
const FIELDS: Array[Rect2i] = [Rect2i(6, 6, 10, 7), Rect2i(57, 6, 10, 7), Rect2i(6, 42, 12, 6)]


static func tile_px(t: Vector2i) -> Vector2:
	return Vector2(t.x * T + T * 0.5, t.y * T + T * 0.5)


## Integer hash in 0..1 (no floats in the mix, so it is identical on every machine).
static func hash01(x: int, y: int, salt: int) -> float:
	var n: int = ((x * 374761393) + (y * 668265263) + (salt * 144665)) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float((n ^ (n >> 16)) & 0xffff) / 65535.0


## The plan for settlement `s` seen as `look` (VillageLook.of). Returns
## {scenario, chief, granary, forge, pen, fields, houses: [{tile, px, front, burnt}], spots, spawn, plaza}.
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
		block.call(Rect2i(t.x - 1, t.y - 1, 3, 3))
		var px := tile_px(t)
		var burnt := k < int(look.burnt)
		houses.append({"tile": t, "px": px, "front": px + Vector2(0, 34), "burnt": burnt})
		if not burnt:   # a burnt house is dressed by the scene; the renderer's roundhouse is a living one
			props.append({"kind": "roundhouse", "tile": [t.x, t.y], "px": [px.x, px.y], "canopy": false})
	block.call(Rect2i(PEN.position.x, PEN.position.y, PEN.size.x, 1))   # the fence, not the grass inside
	block.call(Rect2i(PEN.position.x, PEN.position.y + PEN.size.y - 1, PEN.size.x, 1))
	block.call(Rect2i(PEN.position.x, PEN.position.y, 1, PEN.size.y))
	block.call(Rect2i(PEN.position.x + PEN.size.x - 1, PEN.position.y, 1, PEN.size.y))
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
			if absi(t.x - h.tile.x) <= 3 and absi(t.y - h.tile.y) <= 3:
				return true
		for r in [CHIEF_BLOCK, GRANARY_BLOCK, FORGE_BLOCK]:
			if r.grow(2).has_point(t):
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
	var door := func(r: Rect2i) -> Vector2:
		return Vector2((r.position.x + r.size.x * 0.5) * T, (r.position.y + r.size.y) * T + 8.0)
	var plaza := tile_px(CENTRE)
	return {
		"scenario": scenario, "houses": houses, "plaza": plaza,
		"chief": {"block": CHIEF_BLOCK, "anchor": Vector2((CHIEF_BLOCK.position.x + 2) * T, (CHIEF_BLOCK.position.y + 3) * T)},
		"granary": {"block": GRANARY_BLOCK, "anchor": Vector2((GRANARY_BLOCK.position.x + 2.5) * T, (GRANARY_BLOCK.position.y + 3) * T - 2.0)},
		"forge": {"block": FORGE_BLOCK, "anchor": Vector2((FORGE_BLOCK.position.x + 2.5) * T, (FORGE_BLOCK.position.y + 3) * T - 2.0)},
		"pen": PEN, "fields": FIELDS,
		"spots": {"chief": door.call(CHIEF_BLOCK) + Vector2(0, 4), "granary": door.call(GRANARY_BLOCK), "forge": door.call(FORGE_BLOCK)},
		"spawn": Vector2(36.0 * T + 8.0, (H - 6.0) * T),
	}


static func _zeros(n: int) -> Array:
	var a := []
	a.resize(n)
	a.fill(0)
	return a
