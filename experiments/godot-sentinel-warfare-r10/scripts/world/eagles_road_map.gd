class_name EaglesRoadMap
extends RefCounted
## Authored 2D Iberian mountain ambush map: "Eagles' Road" (147 BC).
## 64x40 tiles (16 px/tile = 1024x640 world px) with 3 elevation tiers, granite cliffs,
## narrow mountain passes, cobbled ford, wooden footbridge, cork oak & pine groves,
## Lusitanian roundhouse hamlet, hidden trails, and G4 ambush preparation anchors.

const TILE := 16
const W_TILES := 64
const H_TILES := 40
const W_PX := W_TILES * TILE
const H_PX := H_TILES * TILE

## Combat maps retain the historic constants; an authored exploration export can be larger.
var width_tiles := W_TILES
var height_tiles := H_TILES
var width_px: int:
	get: return width_tiles * TILE
var height_px: int:
	get: return height_tiles * TILE
var ground_texture_path := ""
var road_style := "road"   # R5A: "road", "track" or "" (no way through: the line is still where the Romans come from)
var border_trees := 180     # trees drawn round the outside of the field
var art_seed := -1          # where the scenery falls; -1 = as the landscape profile says
var ground_padding := 0  # authored terrain apron, outside the playable grid
# Optional O3 channel samples (world x, world y, half-width); absent on combat maps.
var authored_stream := PackedVector3Array()
var authored_ford_y := -1000.0

enum TileKind {
	GRASS,
	MEADOW,
	HEATHER,
	FOREST_FLOOR,
	HIGH_GRASS,
	ROAD,
	ROAD_COBBLE,
	GOAT_TRAIL,
	FORD,
	BRIDGE,
	STAIRS,
	WATER,
	CLIFF_TOP,
	CLIFF_FACE,
	CLIFF_BASE,
	CRAG,
}

# Tile coordinates (col, row) inside assets/sprites/terrain_tiles.png
const TILE_ATLAS := {
	TileKind.GRASS: [Vector2i(0, 0), Vector2i(1, 0)],
	TileKind.MEADOW: [Vector2i(2, 0), Vector2i(3, 0)],
	TileKind.HEATHER: [Vector2i(4, 0)],
	TileKind.FOREST_FLOOR: [Vector2i(5, 0)],
	TileKind.HIGH_GRASS: [Vector2i(7, 0), Vector2i(3, 0)],
	TileKind.ROAD: [Vector2i(0, 1), Vector2i(1, 1)],
	TileKind.ROAD_COBBLE: [Vector2i(2, 1)],
	TileKind.GOAT_TRAIL: [Vector2i(3, 1)],
	TileKind.FORD: [Vector2i(4, 1)],
	TileKind.BRIDGE: [Vector2i(7, 1)],
	TileKind.STAIRS: [Vector2i(6, 1)],
	TileKind.WATER: [Vector2i(0, 2)],
	TileKind.CLIFF_TOP: [Vector2i(0, 3)],
	TileKind.CLIFF_FACE: [Vector2i(1, 3), Vector2i(2, 3)],
	TileKind.CLIFF_BASE: [Vector2i(3, 3)],
	TileKind.CRAG: [Vector2i(4, 3)],
}

var kind := PackedInt32Array()
var elev := PackedInt32Array()         # 0=water, 1=valley, 2=high ridge
var cost := PackedFloat32Array()       # <=0 impassable, else movement cost multiplier
var cover := PackedFloat32Array()      # 0..1 concealment / cover density
var reach := PackedByteArray()         # flood-filled reachability from Eagles' Road

var props: Array[Dictionary] = []      # {kind, pos: Vector2, tile: Vector2i, canopy: bool}
var road_waypoints := PackedVector2Array()
var trail_waypoints: Array[PackedVector2Array] = []   # imported authored trails; empty means infer from GOAT_TRAIL tiles
var exits: Array[Dictionary] = []      # {id, name, rect: Rect2, center: Vector2}
var prep_anchors: Array[Dictionary] = []
var hearth_lights: Array[Vector2] = []

func _init() -> void:
	kind.resize(width_tiles * height_tiles)
	elev.resize(width_tiles * height_tiles)
	cost.resize(width_tiles * height_tiles)
	cover.resize(width_tiles * height_tiles)
	reach.resize(width_tiles * height_tiles)
	_build_map()

func idx(tx: int, ty: int) -> int:
	return ty * width_tiles + tx

func in_bounds(tx: int, ty: int) -> bool:
	return tx >= 0 and ty >= 0 and tx < width_tiles and ty < height_tiles

func world_to_tile(p: Vector2) -> Vector2i:
	return Vector2i(clampi(int(floor(p.x / TILE)), 0, width_tiles - 1), clampi(int(floor(p.y / TILE)), 0, height_tiles - 1))

func tile_to_world(tx: int, ty: int) -> Vector2:
	return Vector2((tx + 0.5) * TILE, (ty + 0.5) * TILE)

func tile_kind(tx: int, ty: int) -> int:
	if not in_bounds(tx, ty): return TileKind.CRAG
	return kind[idx(tx, ty)]

func elevation_at(p: Vector2) -> int:
	var t := world_to_tile(p)
	return elev[idx(t.x, t.y)]

func cover_at(p: Vector2) -> float:
	var t := world_to_tile(p)
	return cover[idx(t.x, t.y)]

func passable_tile(tx: int, ty: int) -> bool:
	if not in_bounds(tx, ty): return false
	return cost[idx(tx, ty)] > 0.0

func passable(p: Vector2) -> bool:     # written out: a crowd asks it thousands of times a step
	if p.x < 8.0 or p.y < 8.0 or p.x > width_tiles * TILE - 8.0 or p.y > height_tiles * TILE - 8.0:
		return false
	return cost[int(p.y / TILE) * width_tiles + int(p.x / TILE)] > 0.0

func reachable(p: Vector2) -> bool:
	if not passable(p): return false
	var t := world_to_tile(p)
	return reach[idx(t.x, t.y)] == 1

## R10-A: how much the ground at a place pulls a formed line apart, 0 (meadow, road) .. 1: bad going, trees, the lip of a slope.
func broken_at(p: Vector2) -> float:
	var n := clampi(int(p.y / TILE), 0, height_tiles - 1) * width_tiles + clampi(int(p.x / TILE), 0, width_tiles - 1)
	var bad := clampf((cost[n] - 1.05) / 0.9, 0.0, 1.0) if cost[n] > 0.0 else 1.0
	if cover[n] >= 0.45: bad = maxf(bad, 0.85)
	elif kind[n] == TileKind.HEATHER: bad = maxf(bad, 0.4)
	if n > width_tiles and n < elev.size() - width_tiles and (elev[n - 1] != elev[n + 1] or elev[n - width_tiles] != elev[n + width_tiles]): bad = maxf(bad, 0.8)
	# R10-A.5: a boulder two paces away is a gap in the rank as well.
	var w := width_tiles * 2
	if bad < 0.7 and n >= w and n < cost.size() - w and (cost[n - 2] <= 0.0 or cost[n + 2] <= 0.0 or cost[n - w] <= 0.0 or cost[n + w] <= 0.0): bad = 0.7
	return bad

func speed_factor_at(p: Vector2) -> float:
	var c := cost[clampi(int(p.y / TILE), 0, height_tiles - 1) * width_tiles + clampi(int(p.x / TILE), 0, width_tiles - 1)]
	if c <= 0.0: return 0.35
	return clampf(1.0 / sqrt(c), 0.52, 1.12)

func road_y_at_tile(tx: int) -> float:
	# Graceful winding mountain road: west entry y=21 -> narrows at defile y=19.5 -> ford y=21 -> east exit y=18
	var u := float(tx) / float(width_tiles - 1)
	return 20.6 - 1.6 * sin(u * PI * 2.1 + 0.3) - 2.0 * smoothstep(0.55, 0.95, u)

func stream_x_at_tile(ty: int) -> float:
	# Mountain stream winding NW -> SE across the ford at (35, 21) and wooden footbridge at (42, 31)
	return 24.5 + float(ty) * 0.52 + 1.8 * sin(float(ty) * 0.23)

func _set_tile(tx: int, ty: int, k: int, e: int, c: float, cv := 0.0) -> void:
	if not in_bounds(tx, ty): return
	var i := idx(tx, ty)
	kind[i] = k
	elev[i] = e
	cost[i] = c
	cover[i] = cv

func _hash(x: int, y: int, s := 147) -> float:
	var n := int((x * 374761393 + y * 668265263 + s * 1442695041) & 0x7FFFFFFF)
	n = ((n ^ (n >> 13)) * 127412617) & 0x7FFFFFFF
	return float(n % 10000) / 10000.0

func _build_map() -> void:
	# 1. Base valley floor & elevation tiers
	for ty in height_tiles:
		for tx in width_tiles:
			var h := _hash(tx, ty, 1)
			# North High Ridge (Tier 2): y <= 9 (+ slight organic wave)
			var north_rim := 9 + int(round(sin(float(tx) * 0.16) * 0.9))
			# South High Ridge (Tier 2): y >= 32 in west-center (x = 4..36)
			var south_rim := 32 + int(round(cos(float(tx) * 0.19) * 0.8))
			if ty < north_rim:
				var tk := TileKind.HEATHER if h < 0.30 else TileKind.HIGH_GRASS
				_set_tile(tx, ty, tk, 2, 1.05, 0.18 if tk == TileKind.HEATHER else 0.05)
			elif ty == north_rim:
				_set_tile(tx, ty, TileKind.CLIFF_TOP, 2, 1.15, 0.10)
			elif ty == north_rim + 1 or ty == north_rim + 2:
				_set_tile(tx, ty, TileKind.CLIFF_FACE, 1, 0.0, 0.0)
			elif ty == north_rim + 3:
				_set_tile(tx, ty, TileKind.CLIFF_BASE, 1, 1.1, 0.08)
			elif tx >= 5 and tx <= 35 and ty > south_rim + 1:
				var tk2 := TileKind.HEATHER if h < 0.35 else TileKind.HIGH_GRASS
				_set_tile(tx, ty, tk2, 2, 1.08, 0.18)
			elif tx >= 5 and tx <= 35 and ty == south_rim + 1:
				_set_tile(tx, ty, TileKind.CLIFF_TOP, 2, 1.15, 0.10)
			elif tx >= 5 and tx <= 35 and (ty == south_rim or ty == south_rim - 1):
				_set_tile(tx, ty, TileKind.CLIFF_FACE, 1, 0.0, 0.0)
			else:
				var tk3 := TileKind.MEADOW if h < 0.25 else (TileKind.HEATHER if h > 0.84 else TileKind.GRASS)
				_set_tile(tx, ty, tk3, 1, 1.0, 0.12 if tk3 == TileKind.HEATHER else 0.0)

	# 2. Stepped mountain passes (narrow Zelda-style stairs up North & South ridges!)
	# West Goat Pass (x=15..16) and East Crag Pass (x=47..48) on North Cliff
	for pass_x in [15, 47]:
		for tx in [pass_x, pass_x + 1]:
			for ty in range(8, 15):
				if tile_kind(tx, ty) in [TileKind.CLIFF_FACE, TileKind.CLIFF_TOP, TileKind.CLIFF_BASE]:
					_set_tile(tx, ty, TileKind.STAIRS, 1 if ty >= 11 else 2, 1.25, 0.0)
	# South Ridge Pass (x=13..14)
	for tx in [13, 14]:
		for ty in range(30, 35):
			if tile_kind(tx, ty) in [TileKind.CLIFF_FACE, TileKind.CLIFF_TOP]:
				_set_tile(tx, ty, TileKind.STAIRS, 2 if ty >= 33 else 1, 1.25, 0.0)

	# 3. Mountain Stream (carves diagonally NW -> SE; impassable except at Ford & Wooden Footbridge)
	for ty in height_tiles:
		var sx := stream_x_at_tile(ty)
		var is_cliff := tile_kind(int(round(sx)), ty) == TileKind.CLIFF_FACE
		for tx in range(int(floor(sx - 2.2)), int(ceil(sx + 2.4))):
			if not in_bounds(tx, ty): continue
			var d := absf(float(tx) - sx)
			if d <= 1.25:
				_set_tile(tx, ty, TileKind.WATER, 0, 0.0, 0.0)
			elif d <= 2.0 and not is_cliff and tile_kind(tx, ty) != TileKind.CLIFF_FACE:
				var cur_e := elev[idx(tx, ty)]
				_set_tile(tx, ty, TileKind.MEADOW, cur_e, 1.25, 0.05)

	# 4. Eagles' Road (packed dirt & flagstones from West -> Defile -> Cobbled Ford -> East)
	road_waypoints.clear()
	for tx in width_tiles:
		var ry := road_y_at_tile(tx)
		if tx % 2 == 0 or tx == width_tiles - 1:
			road_waypoints.append(Vector2((tx + 0.5) * TILE, (ry + 0.5) * TILE))
		for ty in range(int(floor(ry - 1.2)), int(ceil(ry + 1.3))):
			if not in_bounds(tx, ty): continue
			if tile_kind(tx, ty) == TileKind.WATER:
				_set_tile(tx, ty, TileKind.FORD, 0, 1.65, 0.0)   # shallow cobbled ford!
			else:
				var near_ford := absf(float(tx) - stream_x_at_tile(ty)) < 4.0
				_set_tile(tx, ty, TileKind.ROAD_COBBLE if near_ford else TileKind.ROAD, 1, 0.85, 0.0)

	# 5. Hidden mountain goat-trails & wooden footbridge over southern stream
	# North hidden trail connecting West Pass -> High Ridge -> Lusitanian Hamlet
	for tx in range(15, 56):
		var ty := 6 + int(round(sin(float(tx) * 0.2) * 1.1))
		if passable_tile(tx, ty) and elev[idx(tx, ty)] == 2:
			_set_tile(tx, ty, TileKind.GOAT_TRAIL, 2, 0.92, 0.08)
	# South hidden flank trail crossing wooden footbridge at y=31..32
	for tx in range(14, 60):
		var ty := 31 if tx >= 36 else 35
		if tx >= 35 and tx <= 37:
			for st_y in range(31, 36):
				_set_tile(tx, st_y, TileKind.GOAT_TRAIL, 1, 0.95, 0.1)
		if tile_kind(tx, ty) == TileKind.WATER:
			_set_tile(tx, ty, TileKind.BRIDGE, 1, 0.90, 0.0)
			if in_bounds(tx, ty + 1) and tile_kind(tx, ty + 1) == TileKind.WATER:
				_set_tile(tx, ty + 1, TileKind.BRIDGE, 1, 0.90, 0.0)
		elif passable_tile(tx, ty):
			_set_tile(tx, ty, TileKind.GOAT_TRAIL, elev[idx(tx, ty)], 0.92, 0.10)

	# 6. Ambush Forests (organic curved woodland groves + concealment cover)
	# North-West Cork Oak Grove centered around (17.5, 15.8)
	for ty in range(12, 20):
		for tx in range(9, 25):
			var d := pow((float(tx) - 17.5) / 7.8, 2.0) + pow((float(ty) - 15.6) / 3.4, 2.0)
			if d + (_hash(tx, ty, 31) - 0.5) * 0.35 <= 1.0:
				if tile_kind(tx, ty) in [TileKind.GRASS, TileKind.MEADOW, TileKind.HEATHER, TileKind.CLIFF_BASE]:
					_set_tile(tx, ty, TileKind.FOREST_FLOOR, 1, 1.15, 0.78)
	# South-West Pine & Heather Hollow centered around (21.5, 26.2)
	for ty in range(22, 31):
		for tx in range(12, 31):
			var d2 := pow((float(tx) - 21.5) / 8.5, 2.0) + pow((float(ty) - 26.2) / 3.6, 2.0)
			if d2 + (_hash(tx, ty, 37) - 0.5) * 0.35 <= 1.0:
				if tile_kind(tx, ty) in [TileKind.GRASS, TileKind.MEADOW, TileKind.HEATHER]:
					_set_tile(tx, ty, TileKind.FOREST_FLOOR, 1, 1.15, 0.78)
	# East Hillside Woods centered around (49.0, 25.0)
	for ty in range(21, 30):
		for tx in range(41, 57):
			var d3 := pow((float(tx) - 49.0) / 7.6, 2.0) + pow((float(ty) - 25.0) / 3.6, 2.0)
			if d3 + (_hash(tx, ty, 43) - 0.5) * 0.35 <= 1.0:
				if tile_kind(tx, ty) in [TileKind.GRASS, TileKind.MEADOW, TileKind.HEATHER]:
					_set_tile(tx, ty, TileKind.FOREST_FLOOR, 1, 1.15, 0.72)

	# 7. Granite Defile Crags (narrow gorge chokepoints around x=24..30)
	var crag_tiles := [
		Vector2i(25, 16), Vector2i(26, 16), Vector2i(27, 17),
		Vector2i(26, 23), Vector2i(27, 23), Vector2i(28, 24),
		Vector2i(39, 15), Vector2i(40, 15), Vector2i(41, 16),
		Vector2i(8, 25), Vector2i(9, 25),
	]
	for ct: Vector2i in crag_tiles:
		if tile_kind(ct.x, ct.y) != TileKind.ROAD and tile_kind(ct.x, ct.y) != TileKind.WATER:
			_set_tile(ct.x, ct.y, TileKind.CRAG, 1, 0.0, 0.0)
			props.append({"kind": "boulder_granite", "pos": tile_to_world(ct.x, ct.y), "tile": ct, "canopy": false})

	# 8. Lusitanian Roundhouse Hamlet (North-East Ridge — 3 iconic casas redondas!)
	var houses := [Vector2i(51, 4), Vector2i(56, 3), Vector2i(55, 7)]
	for ht: Vector2i in houses:
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if in_bounds(ht.x + dx, ht.y + dy):
					cost[idx(ht.x + dx, ht.y + dy)] = 0.0
		var wp := tile_to_world(ht.x, ht.y)
		props.append({"kind": "roundhouse", "pos": wp, "tile": ht, "canopy": false})
		hearth_lights.append(wp + Vector2(0, 8))

	# 9. Trees & Heather Bushes (rich multi-layered Iberian woodland)
	for ty in range(2, height_tiles - 2):
		for tx in range(2, width_tiles - 2):
			var tk := tile_kind(tx, ty)
			if tk in [TileKind.ROAD, TileKind.ROAD_COBBLE, TileKind.WATER, TileKind.FORD, TileKind.BRIDGE, TileKind.STAIRS, TileKind.CLIFF_FACE, TileKind.CRAG, TileKind.GOAT_TRAIL]:
				continue
			if cost[idx(tx, ty)] <= 0.0:
				continue
			var h := _hash(tx, ty, 91)
			# Keep roundhouse courtyard clear
			if Vector2(tx, ty).distance_to(Vector2(54, 5)) < 6.0:
				continue
			# Keep slinger perches & road edges clear
			if absf(float(ty) - road_y_at_tile(tx)) < 2.2:
				continue
			if tk == TileKind.FOREST_FLOOR and h < 0.24 and (tx + ty) % 2 == 0:
				var tkind := "tree_cork_oak" if (ty < 22 or h < 0.14) else "tree_pine"
				props.append({"kind": tkind, "pos": tile_to_world(tx, ty) + Vector2((h - 0.12) * 20.0, 0.0), "tile": Vector2i(tx, ty), "canopy": true})
			elif elev[idx(tx, ty)] == 2 and h < 0.09:
				props.append({"kind": "tree_pine", "pos": tile_to_world(tx, ty), "tile": Vector2i(tx, ty), "canopy": true})
			elif tk == TileKind.HEATHER and h < 0.16:
				props.append({"kind": "bush_heather", "pos": tile_to_world(tx, ty), "tile": Vector2i(tx, ty), "canopy": false})

	# 10. Extraction Zones (North-East Hamlet Refuge & South-East Bridge Exit)
	exits = [
		{
			"id": "exit_north_hamlet",
			"name": "North Mountain Refuge",
			"rect": Rect2(57 * TILE, 2 * TILE, 6 * TILE, 7 * TILE),
			"center": tile_to_world(59, 5),
		},
		{
			"id": "exit_south_bridge",
			"name": "South Gorge Trail",
			"rect": Rect2(56 * TILE, 29 * TILE, 7 * TILE, 7 * TILE),
			"center": tile_to_world(59, 32),
		},
	]

	# 11. G4 Preparation Anchors (budget = 5 pts, max 3 items — matching G4 contract!)
	prep_anchors = [
		{
			"id": "obstruction_defile",
			"kind": "obstruction",
			"name": "Defile Roadblock",
			"cost": 3,
			"pos": tile_to_world(26, int(round(road_y_at_tile(26)))),
			"radius": 34.0,
			"desc": "Blocks Roman carts in the gorge defile (0.5x speed, 14s stall).",
			"effect": {"stall_s": 14.0, "speed_factor": 0.50},
		},
		{
			"id": "obstruction_ford",
			"kind": "obstruction",
			"name": "Ford Barricade",
			"cost": 3,
			"pos": tile_to_world(38, int(round(road_y_at_tile(38)))),
			"radius": 34.0,
			"desc": "Traps the convoy carts in the shallow river ford (14s stall).",
			"effect": {"stall_s": 14.0, "speed_factor": 0.45},
		},
		{
			"id": "screen_north",
			"kind": "screen",
			"name": "North Grove Blind",
			"cost": 1,
			"pos": tile_to_world(19, 16),
			"radius": 52.0,
			"desc": "Conceals ambushers in the cork oak grove (-55% Roman sight).",
			"effect": {"sight_factor": 0.45},
		},
		{
			"id": "screen_south",
			"kind": "screen",
			"name": "South Hollow Blind",
			"cost": 1,
			"pos": tile_to_world(22, 26),
			"radius": 52.0,
			"desc": "Hides southern flankers for a two-sided pincer (-55% sight).",
			"effect": {"sight_factor": 0.45},
		},
		{
			"id": "false_trail",
			"kind": "falseTrail",
			"name": "False Trail Lure",
			"cost": 2,
			"pos": tile_to_world(16, 14),
			"radius": 44.0,
			"desc": "Draws Roman Vanguard scouts off the road for 16s.",
			"effect": {"lure_s": 16.0},
		},
		{
			"id": "sling_perch_north",
			"kind": "slingPosition",
			"name": "High Ridge Perch",
			"cost": 2,
			"pos": tile_to_world(22, 7),
			"radius": 46.0,
			"desc": "Elevated stone parapet for slingers (+35% volley power, +28% range).",
			"effect": {"volley_factor": 1.35, "range_factor": 1.28},
		},
		{
			"id": "sling_perch_south",
			"kind": "slingPosition",
			"name": "South Crag Perch",
			"cost": 2,
			"pos": tile_to_world(26, 34),
			"radius": 44.0,
			"desc": "Southern high-ground parapet (+35% volley power, +28% range).",
			"effect": {"volley_factor": 1.35, "range_factor": 1.28},
		},
		{
			"id": "withdrawal_north",
			"kind": "withdrawalMark",
			"name": "Hamlet Escape Way",
			"cost": 2,
			"pos": tile_to_world(48, 12),
			"lane_end": tile_to_world(59, 5),
			"radius": 58.0,
			"desc": "Marked trail up East Crag Pass (+35% withdrawal & carry speed).",
			"effect": {"speed_factor": 1.35},
		},
		{
			"id": "withdrawal_south",
			"kind": "withdrawalMark",
			"name": "Bridge Escape Way",
			"cost": 2,
			"pos": tile_to_world(42, 31),
			"lane_end": tile_to_world(59, 32),
			"radius": 58.0,
			"desc": "Marked southern bridge escape (+35% withdrawal & carry speed).",
			"effect": {"speed_factor": 1.35},
		},
	]

	_compute_reachability()

func _compute_reachability() -> void:
	reach.fill(0)
	var start := world_to_tile(road_waypoints[2])
	var si := idx(start.x, start.y)
	reach[si] = 1
	var q: Array[int] = [si]
	var head := 0
	while head < q.size():
		var cur := q[head]; head += 1
		var cx := cur % width_tiles
		var cy := cur / width_tiles
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx := cx + d.x; var ny := cy + d.y
			if not in_bounds(nx, ny): continue
			var ni := idx(nx, ny)
			if reach[ni] == 0 and cost[ni] > 0.0:
				reach[ni] = 1
				q.append(ni)

