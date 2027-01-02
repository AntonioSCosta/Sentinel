class_name Deployment
extends RefCounted
## R5E: the company forms up before the battle.
##
## While a HybridSim holds one of these nothing in it moves: no blow, no clock, no weariness. The player puts his bands, Viriato
## and the prepared works where he wants them, inside the ground the encounter allows, and what he sees is the simulation's own
## men standing in their own slots. `begin` lets go of it, once; there is no way back.
##
## How much of this there is depends on how the two sides met (`Encounters.deployment`, frozen in the request):
##   full     the company chose the moment: an ambush, a fight it went looking for, a village reached first, an assault
##   limited  it saw them coming: the bands can be put in order where they stand, and nothing can be built
##   none     it did not, or it came late: the fight is already on
##
## The ground: every tile the bands could have walked to from where they are, so far and no farther, never through a wall, past
## the enemy or up to him. R6A.1: men who lay in wait had hours to cross the road before anybody came down it, so an ambush has
## ground on both sides of it, and the road itself stays open. Numbers: data/campaign/fields.json `deploy`.
##
## R10-A, for hundreds: who stands near whom is asked of a grid (`Crowd`), a band may be as wide as it has men,
## and whole armies are drawn along a line (HybridSim.line_up) or put in one of the orders of `ORDERS`.

const T := EaglesRoadMap.TILE
const MEN := 1      ## a man may stand here
const WORKS := 2    ## not a band, but a palisade or a ball of straw may be put here
const ROOM := 16.0  ## between two men, at the least
const ROADS := [EaglesRoadMap.TileKind.ROAD, EaglesRoadMap.TileKind.ROAD_COBBLE]

var sim: HybridSim
var mode := "full"
var why := "planned"
var ground := PackedByteArray()   ## per tile: 0, MEN or WORKS
var _r: Dictionary                ## the numbers of this kind of encounter
var across := ""                  ## an ambush: "" when the far side of the road may be used, or why not (tr() key)
var _foes := PackedVector2Array() ## every enemy who can be seen
var _enemy := Vector2.ZERO        ## the middle of them
var _walls := Rect2()             ## a camp's palisade: nobody forms up inside it
## What the army can be told to draw itself up in: how deep, and what the bands do about it (`drawn_up`).
const ORDERS := ["line", "deep", "reserve", "horns"]

## Who stands where, by squares of ROOM px: whether anybody is within ROOM of a place, without asking everybody.
class Crowd extends RefCounted:
	var _men := {}
	func add(p: Vector2) -> void:
		_men.get_or_add(Vector2i((p / ROOM).floor()), []).append(p)
	func near(p: Vector2) -> bool:
		var c := Vector2i((p / ROOM).floor())
		for y in range(c.y - 1, c.y + 2):
			for x in range(c.x - 1, c.x + 2):
				for o: Vector2 in _men.get(Vector2i(x, y), []):
					if o.distance_squared_to(p) < ROOM * ROOM: return true
		return false

var _home := {}                   ## squad id -> {at, form, files, order, hold, men: [[pos, heading, aim, left]]}


static func rules() -> Dictionary:
	return BattlefieldGenerator.rules().deploy


## `terms` {mode, why}. Only for a battle that has not begun.
func _init(p_sim: HybridSim, terms: Dictionary) -> void:
	sim = p_sim
	mode = str(terms.mode)
	why = str(terms.why)
	_r = rules()[why if rules().has(why) else ("planned" if mode == "full" else mode)]
	for sq in bands():
		_home[sq.id] = {"at": sq.anchor, "form": sq.formation, "files": sq.files, "heading": sq.heading, "order": sq.order, "hold": sq.ambush_hold,
			"men": sq.members.map(func(m): return [m.pos, m.heading, m.aim_dir, m.facing_left])}
	_survey()
	var stand := bands().map(func(q): return move(q))
	if problem(stand) != "": stand = arranged()     # posted closer together than so many men can stand
	_put(stand)
	for sq in bands():
		for i in sq.members.size(): _home[sq.id].men[i][0] = sq.members[i].pos


## Viriato and every band of our side.
func bands() -> Array:
	return ([sim.hero_squad] if sim.hero_squad != null else []) + sim.lus_squads


func _survey() -> void:
	var map := sim.map
	for p in map.props:
		if p.kind == "camp_wall":
			_walls = Rect2(p.pos, Vector2.ZERO) if _walls == Rect2() else _walls.expand(p.pos)
	var near := INF
	for sq in sim.rom_squads:
		for m in sq.members:
			if m.lus_seen: _foes.append(m.pos)
	for p in _foes: _enemy += p / _foes.size()
	var own := bands().filter(func(q): return q.ally == "")
	var men: int = own.reduce(func(n, q): return n + q.members.size(), 0)
	var reach := float(_r.reach) + float(rules().per_man) * men
	var middle: Vector2 = own.reduce(func(sum, q): return sum + q.centroid(), Vector2.ZERO) / own.size()
	for p in _foes: near = minf(near, middle.distance_to(p))
	var toward := (_enemy - middle).normalized() if not _foes.is_empty() else Vector2.ZERO
	ground.resize(sim.map.width_tiles * sim.map.height_tiles)
	var from: Array = own.map(func(q): return sim.nav.project_passable(q.centroid(), q.members[0].pos))
	var ambush: bool = why == "ambush" and map.road_waypoints.size() > 1 and not _foes.is_empty()
	if ambush:
		var beyond := []
		for q in own:
			for along: float in [0.0, -160.0, 160.0]:
				var p := _over_the_road(q.centroid() + (_road_near(q.centroid())[1] as Vector2).normalized() * along)
				if p != Vector2.INF: beyond.append(p)
		from.append_array(beyond)
		if beyond.is_empty(): across = "Nobody can wait on the far side of the road here: the ground is closed."
	_flood(from, reach, float(_r.foe), middle, toward, near * float(_r.ahead), MEN, ambush)
	if ambush and across == "" and far_side() < men_room(): across = "There is little room on the far side of the road here."
	if float(_r.works) > 0.0:     # a palisade is carried closer to them than a band dares to stand
		_flood(from, reach * float(_r.works), minf(float(_r.foe), float(rules().works_foe)), middle, toward, near * (float(_r.ahead) + 0.25), WORKS)
	var watch := Array(_foes)
	var close := func(at_: Vector2) -> bool: return watch.any(func(p): return p.distance_to(at_) < float(rules().wall))
	for q in own:       # where they were posted they may stay, unless that is under the enemy's nose
		for f in q.members:
			if close.call(f.pos): continue
			var t := map.world_to_tile(f.pos)
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var n := map.idx(t.x + dx, t.y + dy)
					if map.passable_tile(t.x + dx, t.y + dy) and ground[n] != MEN and (dx == 0 and dy == 0 or not close.call(map.tile_to_world(t.x + dx, t.y + dy))): ground[n] = MEN


## The tiles the smallest band needs to stand in.
func men_room() -> int:
	return bands().filter(func(q): return q != sim.hero_squad and q.ally == "").reduce(func(n, q): return mini(n, q.members.size()), 99) * 3


## The nearest point of the road, and which way it runs there.
func _road_near(p: Vector2) -> Array:
	var way := sim.map.road_waypoints
	var best := [way[0], way[1] - way[0]]
	for i in way.size() - 1:
		var c := Geometry2D.get_closest_point_to_segment(p, way[i], way[i + 1])
		if c.distance_squared_to(p) < p.distance_squared_to(best[0]) or i == 0: best = [c, way[i + 1] - way[i]]
	return best


## 1.0 or -1.0: which side of the road.
func side_of(p: Vector2) -> float:
	var at_road := _road_near(p)
	return signf((at_road[1] as Vector2).cross(p - at_road[0]))


## Tiles a man may stand on, on the other side of the road from where most of the company was posted.
func far_side() -> int:
	var home := _home_side()
	var n := 0
	for i in ground.size():
		if ground[i] == MEN and side_of(Vector2((i % sim.map.width_tiles + 0.5) * T, (i / sim.map.width_tiles + 0.5) * T)) == -home: n += 1
	return n


func _home_side() -> float:
	return 1.0 if bands().reduce(func(sum, q): return sum + side_of(_home[q.id].at) * q.members.size(), 0.0) >= 0.0 else -1.0


## The open ground nearest to the place facing this one across the road, or INF.
func _over_the_road(p: Vector2) -> Vector2:
	var map := sim.map
	var c: Vector2 = _road_near(p)[0]
	var want := c + (c - p).limit_length(200.0)
	var from := side_of(p)
	var best := Vector2.INF
	var t := map.world_to_tile(want)
	for y in range(maxi(1, t.y - 8), mini(map.height_tiles - 1, t.y + 9)):
		for x in range(maxi(1, t.x - 8), mini(map.width_tiles - 1, t.x + 9)):
			var q := map.tile_to_world(x, y)
			if q.distance_squared_to(want) < best.distance_squared_to(want) and map.passable_tile(x, y) and map.reach[map.idx(x, y)] == 1 \
					and map.kind[map.idx(x, y)] not in ROADS and not _barred(q) and side_of(q) != from: best = q
	return best


## Outwards from every place in `from`, a tile at a time, by fours and by eights in turn (so far is as good as round).
func _flood(from: Array, reach: float, foe: float, middle: Vector2, toward: Vector2, ahead: float, mark: int, off_road := false) -> void:
	var map := sim.map
	var w := map.width_tiles
	var h := map.height_tiles
	var walls := _walls.grow(float(rules().wall)) if _walls.has_area() else Rect2()
	var seen := PackedByteArray()
	seen.resize(w * h)
	for f in _foes:     # everything too near the enemy counts as been to already
		var t0 := map.world_to_tile(f - Vector2(foe, foe))
		var t1 := map.world_to_tile(f + Vector2(foe, foe))
		for y in range(t0.y, t1.y + 1):
			for x in range(t0.x, t1.x + 1):
				if f.distance_squared_to(Vector2((x + 0.5) * T, (y + 0.5) * T)) < foe * foe: seen[y * w + x] = 1
	if off_road:
		for n in map.kind.size():
			if map.kind[n] in ROADS: seen[n] = 1
	var edge := PackedInt32Array()
	for p: Vector2 in from:
		var t := map.world_to_tile(p)
		seen[map.idx(t.x, t.y)] = 1
		edge.append(map.idx(t.x, t.y))
	for ring in ceili(reach / T) + 1:
		var next := PackedInt32Array()
		var steps := EIGHT if ring % 2 == 1 else FOUR
		for n in edge:
			if ground[n] == 0: ground[n] = mark
			var tx := n % w
			var ty := n / w
			for step in steps:
				var x := tx + step.x
				var y := ty + step.y
				if x < 1 or y < 1 or x >= w - 1 or y >= h - 1: continue
				var m := y * w + x
				if seen[m] == 1 or map.cost[m] <= 0.0 or map.reach[m] == 0: continue
				seen[m] = 1
				var p := Vector2((x + 0.5) * T, (y + 0.5) * T)
				if (p - middle).dot(toward) > ahead or walls.has_area() and walls.has_point(p): continue
				next.append(m)
		edge = next

const FOUR: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const EIGHT: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]


## Too near the enemy.
func _barred(p: Vector2) -> bool:
	var r := float(_r.foe)
	for f in _foes:
		if p.distance_squared_to(f) < r * r: return true
	return false


func at(p: Vector2) -> int:
	var t := sim.map.world_to_tile(p)
	return ground[sim.map.idx(t.x, t.y)]


# ─────────────────────────── the bands ───────────────────────────

## The bands (and Viriato) the player has chosen.
func chosen() -> Array:
	return bands().filter(func(q): return q.selected and q.alive_count() > 0)


## One move of one band: {squad, at, heading, form, files}; what is left out stays as it is.
func move(sq: HybridSim.Squad, change := {}) -> Dictionary:
	var m := {"squad": sq, "at": sq.anchor, "heading": sq.heading, "form": sq.formation, "files": sq.files}
	m.merge(change, true)
	m["slots"] = sim._compute_spaced_slots(sq.alive_count(), m.at, m.heading, m.form, false, m.files, sq.role)
	return m


## The bands as they stand to each other, so far over.
func shifted(squads: Array, by: Vector2) -> Array:
	return squads.map(func(q): return move(q, {"at": q.anchor + by}))


## The bands turned together round their middle.
func turned(squads: Array, by: float) -> Array:
	var c: Vector2 = squads.reduce(func(sum, q): return sum + q.anchor, Vector2.ZERO) / maxf(squads.size(), 1.0)
	return squads.map(func(q): return move(q, {"at": c + (q.anchor - c).rotated(by), "heading": wrapf(q.heading + by, -PI, PI)}))


## The bands side by side at a place, facing one way, each as wide as it is and in the order it already has from left to right.
func abreast(squads: Array, dest: Vector2, heading: float, change := {}) -> Array:
	var right := -Vector2.from_angle(heading).orthogonal()
	var row := squads.duplicate()
	row.sort_custom(func(a, b): return a.anchor.dot(right) < b.anchor.dot(right))
	var width := func(q) -> float:
		var far := 0.0
		for s in move(q, change.merged({"at": dest, "heading": heading})).slots: far = maxf(far, absf((s - dest).dot(right)))
		return far * 2.0 + 30.0
	var total: float = row.reduce(func(sum, q): return sum + width.call(q), 0.0)
	var out := []
	var x := -total * 0.5
	for q in row:
		var wide: float = width.call(q)
		out.append(move(q, change.merged({"at": dest + right * (x + wide * 0.5), "heading": heading})))
		x += wide
	return out


## Another formation; its width goes back to what is usual for it. Bands that would then stand on each other make room.
func reformed(squads: Array, form: int) -> Array:
	var change := {"form": form, "files": 0}
	var moves := squads.map(func(q): return move(q, change))
	if squads.size() < 2 or problem(moves) == "": return moves
	var c: Vector2 = squads.reduce(func(sum, q): return sum + q.anchor, Vector2.ZERO) / squads.size()
	return abreast(squads, c, squads[0].heading, change)


## So many men more, or fewer, in the front rank.
func widened(squads: Array, by: int) -> Array:
	return squads.map(func(q): return move(q, {"files": clampi(sim.files_of(q.alive_count(), q.formation, q.files) + by, 1, q.alive_count())}))


## Why these moves will not do, taken together; "" when they will (tr() key). A few men of a band whose own place is a rock, or
## another man's, step into the nearest free one (`slots` changes); when too many would have to, the band does not fit.
## `lifted`: bands that count as not being on the field.
func problem(moves: Array, lifted := []) -> String:
	var mine := {}
	for m in moves: mine[m.squad] = true
	for sq in lifted: mine[sq] = true
	var others := Crowd.new()
	for f in sim.fighters:
		if f.side == "lus" and f.alive and not mine.has(f.group): others.add(f.pos)
	# R10-A: bands in open order could stand through one another without anybody touching anybody.
	var blocks := []
	for sq in bands():
		if not mine.has(sq) and sq.alive_count() > HybridSim.SMALL_BAND: blocks.append(_block(sq.alive_members().map(func(f): return f.pos), sq.heading))
	for m in moves:
		if m.slots.size() <= HybridSim.SMALL_BAND: continue
		for b in blocks:
			var inside := 0
			for s in m.slots: inside += 1 if (b[1] as Rect2).has_point((s as Vector2).rotated(-b[0])) else 0
			if inside > m.slots.size() / 7: return "Your men already stand there."
		blocks.append(_block(Array(m.slots), m.heading))
	for m in moves:
		var sq: HybridSim.Squad = m.squad
		var pushed := 0
		for i in m.slots.size():
			var no := _no(m.slots[i], sq, others)
			if no != "":
				pushed += 1
				var p := _beside(m.slots[i], m.at, sq, others) if pushed <= int(m.slots.size() * 0.4) else Vector2.INF
				if p == Vector2.INF: return no
				m.slots[i] = p
			others.add(m.slots[i])
		if sq.ally != "" and m.at.distance_to(_home[sq.id].at) > float(rules().ally): return "They will shift a little if you ask, no more."
	return ""


## The ground a band covers: [which way it faces, the rectangle round it when that is turned to the right].
func _block(places: Array, heading: float) -> Array:
	var box := Rect2((places[0] as Vector2).rotated(-heading), Vector2.ZERO)
	for p: Vector2 in places: box = box.expand(p.rotated(-heading))
	return [heading, box]


## Why a man of this band cannot stand there.
func _no(s: Vector2, sq: HybridSim.Squad, others: Crowd) -> String:
	if not sim.map.passable(s) or not sim.map.reachable(s): return "Nobody can stand there."
	if at(s) != MEN:
		if _barred(s): return "Too close to the bandits." if sim.wild else "Too close to the Romans."
		if sq.ally == "": return "That is outside the ground you have time to reach."
	return "Your men already stand there." if others.near(s) else ""


## The nearest free place to `s` for him, in sight of the middle of his band.
func _beside(s: Vector2, middle: Vector2, sq: HybridSim.Squad, others: Crowd) -> Vector2:
	for r: float in [17.0, 26.0, 36.0, 48.0]:
		for k in 12:
			var p := s + Vector2.from_angle(k * TAU / 12.0) * r
			if _no(p, sq, others) == "" and sim.nav.clear_line(middle, p): return p
	return Vector2.INF


# ─────────────────────────── drawn up by itself ───────────────────────────

## R6A.1: the company drawn up as an old hand would do it, or [] when nothing better can be found. In an ambush the bands that
## fight hand to hand wait on either side of the road and those who throw stand behind, on high ground if there is any; anywhere
## else it is a line facing the enemy with the throwers behind it. Viriato stands with the first band.
func arranged() -> Array:
	var own: Array = bands().filter(func(q): return q.ally == "" and q.alive_count() > 0)
	var hand: Array = own.filter(func(q): return q != sim.hero_squad and not sim.is_ranged(q))
	var far: Array = own.filter(func(q): return q != sim.hero_squad and sim.is_ranged(q))
	var middle: Vector2 = own.reduce(func(sum, q): return sum + _home[q.id].at, Vector2.ZERO) / own.size()
	var foe := _enemy if not _foes.is_empty() else middle + Vector2.from_angle(own[-1].heading) * 200.0
	var wants := []     # [band, where, heading or NAN to face the enemy, what it likes]
	if why == "ambush" and not _foes.is_empty() and sim.map.road_waypoints.size() > 1:
		var road := _road_near(foe)
		var out: Vector2 = (road[1] as Vector2).normalized().orthogonal()
		if signf((road[1] as Vector2).cross(out)) != _home_side(): out = -out
		var deep := float(_r.foe) + 45.0
		for i in hand.size():
			var here := i % 2 == 0 or across != ""
			wants.append([hand[i], foe + out * deep * (1.0 if here else -1.0) + (road[1] as Vector2).normalized() * 90.0 * (i / 2 if across == "" else i), "cover"])
		for i in far.size(): wants.append([far[i], foe + out * (deep + 75.0) + (road[1] as Vector2).normalized() * 70.0 * (i + 1), "height"])
	else:
		var ahead := (foe - middle).normalized()
		var row := abreast(hand, middle + ahead * 20.0, ahead.angle(), {"files": 0, "form": 0}) if not hand.is_empty() else []
		row.reverse()     # from the right: Viriato goes with the first of them
		for m in row: wants.append([m.squad, m.at, ""])
		for i in far.size(): wants.append([far[i], middle - ahead * 70.0 + ahead.orthogonal() * 130.0 * (i - (far.size() - 1) * 0.5), "height"])
	if sim.hero_squad != null and sim.hero_squad.alive_count() > 0:
		var first: Vector2 = wants[0][1] if not wants.is_empty() else middle
		wants.append([sim.hero_squad, first + (foe - first).normalized() * 44.0, ""])
	var moves := []
	for w in wants:
		var m := _seat(w[0], w[1], foe, w[2], moves, own)
		if m.is_empty(): return []
		moves.append(m)
	return moves


## R10-A: the whole army in one of ORDERS, facing the enemy, as far forward as it may stand; [] when the ground has no room.
##   line     everybody in one line, four ranks deep
##   deep     half as wide and twice as deep
##   reserve  every second band in a line of its own behind the first
##   horns    a line whose outer bands stand forward and look inwards
func drawn_up(order: String) -> Array:
	var own: Array = bands().filter(func(q): return q.ally == "" and q.alive_count() > 0)
	var middle: Vector2 = own.reduce(func(sum, q): return sum + _home[q.id].at, Vector2.ZERO) / own.size()
	var foe := _enemy if not _foes.is_empty() else middle + Vector2.from_angle(own[-1].heading) * 200.0
	var ahead := (foe - middle).normalized()
	var hand := own.filter(func(q): return q != sim.hero_squad and not sim.is_horse(q) and not sim.is_ranged(q))
	if hand.is_empty(): hand = own
	var usual := 0.0
	for q in hand: usual += (sim.files_of(q.alive_count(), 0) - 1) * sim.gap_of(0, q.role, q.alive_count()).y + HybridSim.BAND_GAP
	var right := -ahead.orthogonal()     # Godot's turns to the left of the way the sim faces
	var wide: float = usual * {"deep": 0.5, "reserve": 0.55}.get(order, 1.0)
	for n in 126:       # as wide as it should be wherever there is room for that, and only then narrower
		var back := n / 9 % 7 * 60
		var side: float = [0.0, 50.0, -50.0, 100.0, -100.0, 160.0, -160.0, 220.0, -220.0][n % 9]
		var at_: Vector2 = middle + ahead * (60.0 - back) + right * side
		var half: float = wide * [0.5, 0.34][n / 63]
		var moves := sim.line_up(own, at_ - right * half, at_ + right * half)
		if order == "horns" and hand.size() > 2:
			var row := moves.filter(func(m): return m.squad in hand)
			row.sort_custom(func(p, q): return p.at.dot(right) < q.at.dot(right))
			for m in [row[0], row[-1]]:
				var out := -1.0 if m == row[0] else 1.0
				var arm: float = (m.files - 1) * sim.gap_of(m.form, m.squad.role, m.squad.alive_count()).y * 0.5
				m.heading = wrapf(m.heading - out * 0.6, -PI, PI)
				m.at += ahead * (arm * sin(0.6)) - right * out * (arm * (1.0 - cos(0.6)))
				m.slots = sim._compute_spaced_slots(m.squad.alive_count(), m.at, m.heading, m.form, false, m.files, m.squad.role)
		if problem(moves) == "": return moves
	return []


## The best place near `want` for one band, facing the enemy, with the others already seated.
func _seat(sq: HybridSim.Squad, want: Vector2, foe: Vector2, likes: String, seated: Array, lifted: Array) -> Dictionary:
	var map := sim.map
	var c := map.world_to_tile(want)
	var spots := []
	for y in range(maxi(1, c.y - 14), mini(map.height_tiles - 1, c.y + 15)):
		for x in range(maxi(1, c.x - 14), mini(map.width_tiles - 1, c.x + 15)):
			var n := map.idx(x, y)
			if ground[n] != MEN: continue
			var p := map.tile_to_world(x, y)
			var score := p.distance_to(want)
			if likes == "cover" and map.cover[n] >= 0.45: score -= 50.0
			if likes == "height" and map.elev[n] == 2: score -= 70.0
			spots.append([score, p])
	spots.sort_custom(func(a, b): return a[0] < b[0])
	for i in range(0, mini(spots.size(), 420), 3):     # shortcut: one spot in three; look at all of them if bands start missing obvious places
		var at_: Vector2 = spots[i][1]
		var m := move(sq, {"at": at_, "heading": (foe - at_).angle(), "form": 0 if sq != sim.hero_squad else sq.formation, "files": 0})
		if problem(seated + [m], lifted) == "": return m
	return {}


## Puts the bands there, men and all. Nothing happens, and `false`, when they do not fit.
func place(moves: Array) -> bool:
	if sim.deployment != self or moves.is_empty() or problem(moves) != "": return false
	_put(moves)
	return true


func _put(moves: Array) -> void:
	for m in moves:
		var sq: HybridSim.Squad = m.squad
		var men := sq.alive_members()
		for i in men.size(): _stand(men[i], m.slots[i], m.heading)
		sq.formation = m.form
		sq.files = m.files
		sq.heading = m.heading
		sim._settle(sq, m.at, m.heading)
	sim._update_terrain_flags()


func _stand(f: HybridSim.Fighter, p: Vector2, heading: float) -> void:
	f.pos = p
	f.heading = heading
	f.aim_dir = Vector2.from_angle(heading)
	f.facing_left = f.aim_dir.x < 0.0


## Everybody back where the encounter had put him, and every work back on the carts.
func reset() -> void:
	if sim.deployment != self: return
	while sim.remove_preparation(): pass
	for sq in bands():
		var h: Dictionary = _home[sq.id]
		sq.formation = h.form
		sq.files = h.files
		sq.heading = h.heading
		sim._settle(sq, h.at, h.heading)
		sq.order = h.order
		sq.ambush_hold = h.hold
		for i in sq.members.size():
			var was: Array = h.men[i]
			_stand(sq.members[i], was[0], was[1])
	sim._update_terrain_flags()


# ─────────────────────────── the works ───────────────────────────

## Why nothing can be put here ("" when it can). `from`: where a ball starts rolling.
func work_problem(kind: String, p: Vector2, from: Vector2) -> String:
	if float(_r.works) <= 0.0: return "There is no time to build anything."
	if at(from) == 0: return "That is outside the ground you have time to reach."
	return ""


# ─────────────────────────── the start ───────────────────────────

## The battle starts from what stands on the field. True once.
func begin() -> bool:
	if sim.deployment != self: return false
	sim.deployment = null
	if sim.hero_squad != null: sim.hero_squad.selected = false
	return true
