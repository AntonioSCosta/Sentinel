class_name Region
extends RefCounted
## The region's terrain grid (1 km cells) and its queries: terrain, speed, cover, sight bonus and paths.
## Built once from data/region.json; holds no campaign state, so it is never saved.

var width: int
var height: int
var rows: PackedStringArray
var legend: Dictionary
var terrain: Dictionary
var sites: Dictionary = {}       ## id -> site dict from region.json
var routes: Dictionary = {}
var company_start: Vector2
var hidden := {}                 ## Vector2i -> {id, kind}: secret paths, drawn and walked as their base terrain until known
var _astar := {}                 ## side -> AStarGrid2D


func _init(region: Dictionary, terrain_rules: Dictionary) -> void:
	width = int(region.width)
	height = int(region.height)
	rows = PackedStringArray(region.rows)
	legend = region.legend
	terrain = terrain_rules
	for s in region.sites:
		sites[s.id] = s
	routes = region.routes
	company_start = Vector2(region.company_start[0] + 0.5, region.company_start[1] + 0.5)
	for hp in region.get("hidden_paths", []):
		for c in hp.cells:
			hidden[Vector2i(c[0], c[1])] = {"id": hp.id, "kind": hp.kind}
	_astar["lus"] = _build_grid(false)
	_astar["rom"] = _build_grid(true)


func _build_grid(roman: bool) -> AStarGrid2D:
	var g := AStarGrid2D.new()
	g.region = Rect2i(0, 0, width, height)
	g.cell_size = Vector2(1, 1)
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	g.default_compute_heuristic = AStarGrid2D.HEURISTIC_EUCLIDEAN
	g.update()
	for y in height:
		for x in width:
			var t: Dictionary = terrain[kind_at(Vector2i(x, y))]
			if float(t.speed) <= 0.0:
				g.set_point_solid(Vector2i(x, y), true)
			else:
				g.set_point_weight_scale(Vector2i(x, y), float(t.roman_cost) if roman else 1.0 / float(t.speed))
	return g


## Terrain kind name of a cell ("plain", "forest", ...). Outside the region reads as river (impassable).
func kind_at(c: Vector2i) -> String:
	if c.x < 0 or c.y < 0 or c.x >= width or c.y >= height:
		return "river"
	return legend[rows[c.y][c.x]]


## Terrain kind as the company knows it: a hidden path the company has found (`open` = intel.paths) reads as its path kind.
func kind_for(c: Vector2i, open: Dictionary) -> String:
	if hidden.has(c) and open.has(hidden[c].id):
		return hidden[c].kind
	return kind_at(c)


static func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x), floori(p.y))


func terrain_at(p: Vector2) -> Dictionary:
	return terrain[kind_at(cell_of(p))]


func passable(c: Vector2i) -> bool:
	return float(terrain[kind_at(c)].speed) > 0.0


## Cell centres from `from` to `to` (excluding the start cell), or [] if unreachable. `open` = the hidden paths the
## company has found (intel.paths); they are opened for this query only, so the shared grid never holds campaign state.
## Romans never get them.
## `shut`: terrain kinds closed for this query only (a ford its boatmen have ruined).
func path(from: Vector2, to: Vector2, side: String, open: Dictionary = {}, shut: Array = []) -> Array:
	var g: AStarGrid2D = _astar[side]
	var opened := []
	var closed := []
	if not shut.is_empty():
		for y in height:
			for x in width:
				var c := Vector2i(x, y)
				if kind_at(c) in shut and c != cell_of(from):
					g.set_point_solid(c, true)
					closed.append(c)
	if side == "lus":
		for c in hidden:
			if open.has(hidden[c].id):
				g.set_point_solid(c, false)
				g.set_point_weight_scale(c, 1.0 / float(terrain[hidden[c].kind].speed))
				opened.append(c)
	var a := cell_of(from)
	var b := _nearest_passable(cell_of(to))
	if not passable(a) and not opened.has(a):
		a = _nearest_passable(a)
	var ids := g.get_id_path(a, b)
	for c in closed:
		g.set_point_solid(c, false)
	for c in opened:   # back to the base terrain
		var t: Dictionary = terrain[kind_at(c)]
		g.set_point_solid(c, float(t.speed) <= 0.0)
		if float(t.speed) > 0.0:
			g.set_point_weight_scale(c, 1.0 / float(t.speed))
	var out := []
	for i in range(1, ids.size()):
		out.append([ids[i].x + 0.5, ids[i].y + 0.5])
	return out


func _nearest_passable(c: Vector2i) -> Vector2i:
	if passable(c):
		return c
	for r in range(1, 4):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var n := c + Vector2i(dx, dy)
				if passable(n):
					return n
	return c


func site_pos(id: String) -> Vector2:
	var c: Array = sites[id].cell
	return Vector2(c[0] + 0.5, c[1] + 0.5)


## True if a road or track cell lies within `km` of p.
func near_road(p: Vector2, km: float) -> bool:
	var c := cell_of(p)
	var r := ceili(km)
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var n := c + Vector2i(dx, dy)
			var k := kind_at(n)
			if (k == "road" or k == "track" or k == "bridge") and p.distance_to(Vector2(n) + Vector2(0.5, 0.5)) <= km:
				return true
	return false


## Highest cover among the cell and its eight neighbours (somewhere to slip away to).
func best_cover_near(p: Vector2) -> Dictionary:
	var c := cell_of(p)
	var best := {"cover": -1.0, "cell": c}
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var n := c + Vector2i(dx, dy)
			if passable(n) and float(terrain[kind_at(n)].cover) > float(best.cover):
				best = {"cover": float(terrain[kind_at(n)].cover), "cell": n}
	return best
