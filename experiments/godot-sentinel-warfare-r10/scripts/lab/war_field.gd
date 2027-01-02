class_name WarField
extends BattlefieldGenerator
## R10-A: the ground and the two armies of a large battle, from one scenario of data/scenarios.json. The ground is made by the
## campaign's own generator (soil, woods, rock, cliffs, road); only its size and the places kept clear are the lab's. Our men
## form up in the west, the Romans in the east, and the same scenario, number of men and seed always give the same battle.

const SCENARIOS := "res://data/scenarios.json"
const EDGE := 70.0          ## nobody is posted closer than this to the edge of the field


static func data() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(SCENARIOS))


static func scenario(id: String) -> Dictionary:
	for s in data().scenarios:
		if s.id == id: return s
	return {}


## {map, encounter}. `men`: everybody on the field, both sides.
static func build(s: Dictionary, men: int, seed: int) -> Dictionary:
	var g := WarField.new()
	return g._make(s, men, seed)


func _make(s: Dictionary, men: int, seed: int) -> Dictionary:
	var d := data()
	var family := str(s.ground)
	spec = {"family": family, "lean": {"n": "", "s": "", "e": "", "w": ""}, "road": {"kind": "track", "dir": [1.0, 0.0]} if s.get("road", false) else {}, "seed": seed}
	rng.seed = hash([seed, str(s.id), men])
	map = EaglesRoadMap.new()
	var size: Dictionary = {}
	for row in d.sizes:
		if size.is_empty() and men <= int(row.men): size = row
	_reset(int(size.w), int(size.h))
	var land: Dictionary = (rules().families[family] as Dictionary).duplicate()
	land.merge(s.get("land", {}), true)
	map.border_trees = {"woodland": 340, "open": 120, "rocky": 170}[family]
	_road()
	_soil(land)
	var middle := Vector2(map.width_px, map.height_px) * 0.5
	var gap := float(s.get("gap", d.gap))
	var ours := _muster(s.lus, roundi(men * float(s.get("share", 0.5))) - 1, "lus")     # and Viriato
	var theirs := _muster(s.rom, men - roundi(men * float(s.get("share", 0.5))), "rom")
	var keep := []
	for side in [[ours, -1.0], [theirs, 1.0]]:
		_draw_up(side[0], middle + Vector2(gap * 0.5 * side[1], 0.0), side[1])
		for b in side[0]: keep.append([b.pos, maxf(b.reach.x, b.reach.y) * 0.5 + 22.0])
	var hero_at: Vector2 = middle - Vector2(gap * 0.5 - 46.0, 0.0)
	keep.append([hero_at, 40.0])
	var plan := {"keep": keep}
	var area := float(map.width_tiles * map.height_tiles) / 2560.0
	for i in roundi(float(land.scarps) * sqrt(area)): _scarp()
	for i in roundi(float(land.crags) * area): _crag(plan)
	for i in int(land.walls): _plot(plan)
	_close_gaps()
	map._compute_reachability()
	_drown_pockets()
	_plants(land, plan)
	map._compute_reachability()
	var out := _open_near(Vector2(map.width_px - 30.0, middle.y))
	var exits: Array[Dictionary] = []
	for e in [["rear", Vector2(40.0, middle.y)], ["side", Vector2(40.0, map.height_px * 0.14)]]:
		var at := _open_near(e[1])
		exits.append({"id": e[0], "name": "The way back", "rect": Rect2(at - Vector2(44, 44), Vector2(88, 88)), "center": at})
	map.exits = exits
	for b in ours + theirs: b.pos = _open_near(b.pos)
	return {"map": map, "encounter": {"id": s.id, "title": s.title, "subtitle": "", "map_kind": "field", "camera_focus": middle, "camera_zoom": 0.8,
		"allow_extract_victory": false, "time_limit_s": 1.0e9, "hunt": s.get("hunt", true),
		"hero": {"pos": _open_near(hero_at), "heading": 0.0, "role": "viriato", "weapon": HybridSim.WeaponKind.FALCATA, "ammo": 5, "max_hp": 165.0},
		"squads": ours, "romans": theirs, "cart": {}, "objects": [], "ambush_zones": [], "exits": exits, "roman_exit": out, "objectives": []}}


## So many men shared out by the scenario's list of kinds, in bands of the size the army's own size asks for.
func _muster(kinds: Array, men: int, side: String) -> Array:
	var out := []
	var left := men
	var band := clampi(ceili(men / 5.0), 6, 50)
	for i in kinds.size():
		var k: Dictionary = kinds[i]
		var n := left if i == kinds.size() - 1 else mini(left, roundi(men * float(k.share)))
		left -= n
		var bands := ceili(n / float(mini(band, int(k.get("most", 50)))))
		for b in bands:
			var size := n / bands + (1 if b < n % bands else 0)
			var roles := []
			for m in size: roles.append(k.role)
			out.append({"id": (1 if side == "lus" else 101) + out.size(), "key": out.size() + 1, "name": k.name if bands == 1 else "%s %d" % [k.name, b + 1], "roles": roles, "post": k.get("post", "line"),
				"experience": int(k.get("experience", 1)), "formation": Formation2D.FormationType.LINE, "order": "defend" if side == "lus" else "patrol",
				"officer": side == "rom" and k.role == "legionario" and b % 2 == 0, "flank_side": 1.0 if b % 2 == 0 else -1.0})
	return out


## The line of battle: bands of the line side by side and, when they do not fit, in a second line behind; throwers ahead;
## horse on the wings. `facing` -1: in the west, looking east.
func _draw_up(bands: Array, centre: Vector2, facing: float) -> void:
	var rows := {"front": [], "line": [], "wing": []}
	for b in bands:
		var abreast: int = front(b.roles.size(), b.roles[0])
		b["reach"] = Vector2(ceilf(b.roles.size() / float(abreast)) * 28.0, abreast * 28.0)
		b["heading"] = 0.0 if facing < 0.0 else PI
		rows[b.post].append(b)
	var room := map.height_px - EDGE * 2.0
	for post in ["front", "line"]:
		var lines := [[]]
		var used := 0.0
		for b in rows[post]:
			if used + b.reach.y > room and not lines[-1].is_empty():
				lines.append([])
				used = 0.0
			lines[-1].append(b)
			used += b.reach.y + 34.0
		var back := -95.0 if post == "front" else 0.0
		for line in lines:
			var wide: float = line.reduce(func(n, b): return n + b.reach.y + 34.0, -34.0)
			var y := centre.y - wide * 0.5
			var deep := 0.0
			for b in line:
				b["pos"] = Vector2(centre.x + back * facing, y + b.reach.y * 0.5)
				y += b.reach.y + 34.0
				deep = maxf(deep, b.reach.x)
			back += deep + 60.0
	for i in rows.wing.size():
		rows.wing[i]["pos"] = Vector2(centre.x + 40.0 * facing, EDGE + rows.wing[i].reach.y * 0.5 if i % 2 == 0 else map.height_px - EDGE - rows.wing[i].reach.y * 0.5) + Vector2(70.0 * facing * (i / 2), 0.0)


## Men abreast in a band drawn up by itself: what the engine of R9-A does, ten at the most.
static func front(men: int, _role: String) -> int:
	return mini(clampi(ceili(men / 2.0), 4, 10), men)
