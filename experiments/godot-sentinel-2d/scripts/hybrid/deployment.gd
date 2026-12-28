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
## the enemy or up to him. Numbers: data/campaign/fields.json `deploy`.

const T := EaglesRoadMap.TILE
const MEN := 1      ## a man may stand here
const WORKS := 2    ## not a band, but a palisade or a ball of straw may be put here

var sim: HybridSim
var mode := "full"
var why := "planned"
var ground := PackedByteArray()   ## per tile: 0, MEN or WORKS
var _r: Dictionary                ## the numbers of this kind of encounter
var _foes: Array = []             ## [middle, how far its farthest man is from it] of each enemy band that can be seen
var _walls := Rect2()             ## a camp's palisade: nobody forms up inside it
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


## Viriato and every band of our side.
func bands() -> Array:
	return ([sim.hero_squad] if sim.hero_squad != null else []) + sim.lus_squads


func _survey() -> void:
	var map := sim.map
	for p in map.props:
		if p.kind == "camp_wall":
			_walls = Rect2(p.pos, Vector2.ZERO) if _walls == Rect2() else _walls.expand(p.pos)
	for sq in sim.rom_squads:
		var c := sq.centroid()
		if not sq.members.any(func(m): return m.lus_seen): continue
		_foes.append([c, sq.members.reduce(func(far, m): return maxf(far, m.pos.distance_to(c)), 0.0)])
	var own := bands().filter(func(q): return q.ally == "")
	var men: int = own.reduce(func(n, q): return n + q.members.size(), 0)
	var reach := float(_r.reach) + float(rules().per_man) * men
	var middle: Vector2 = own.reduce(func(sum, q): return sum + q.centroid(), Vector2.ZERO) / own.size()
	var toward := Vector2.ZERO
	var near := INF
	for f in _foes:
		toward += f[0]
		near = minf(near, middle.distance_to(f[0]))
	toward = (toward / maxf(_foes.size(), 1) - middle).normalized()
	ground.resize(sim.map.width_tiles * sim.map.height_tiles)
	_flood(own, reach, float(_r.foe), middle, toward, near * float(_r.ahead), MEN)
	if float(_r.works) > 0.0:     # a palisade is carried closer to them than a band dares to stand
		_flood(own, reach * float(_r.works), minf(float(_r.foe), float(rules().works_foe)), middle, toward, near * (float(_r.ahead) + 0.25), WORKS)
	for q in own:       # where they were posted they may always stay
		for f in q.members:
			var t := map.world_to_tile(f.pos)
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					if map.passable_tile(t.x + dx, t.y + dy): ground[map.idx(t.x + dx, t.y + dy)] = MEN


## Outwards from every band, a tile at a time, by fours and by eights in turn (so far is as good as round).
func _flood(from: Array, reach: float, foe: float, middle: Vector2, toward: Vector2, ahead: float, mark: int) -> void:
	var map := sim.map
	var w := map.width_tiles
	var h := map.height_tiles
	var walls := _walls.grow(float(rules().wall)) if _walls.has_area() else Rect2()
	var seen := PackedByteArray()
	seen.resize(w * h)
	for f in _foes:     # everything too near the enemy counts as been to already
		var r: float = f[1] + foe
		var t0 := map.world_to_tile(f[0] - Vector2(r, r))
		var t1 := map.world_to_tile(f[0] + Vector2(r, r))
		for y in range(t0.y, t1.y + 1):
			for x in range(t0.x, t1.x + 1):
				if f[0].distance_squared_to(Vector2((x + 0.5) * T, (y + 0.5) * T)) < r * r: seen[y * w + x] = 1
	var edge := PackedInt32Array()
	for q in from:
		var t := map.world_to_tile(sim.nav.project_passable(q.centroid(), q.members[0].pos))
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
	return _foes.any(func(f): return p.distance_to(f[0]) < f[1] + float(_r.foe))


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
	m["slots"] = sim._compute_spaced_slots(sq.alive_count(), m.at, m.heading, m.form, false, m.files)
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
	var right := Vector2.from_angle(heading).orthogonal()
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
	return squads.map(func(q): return move(q, {"files": clampi(sim.files_of(q.alive_count(), q.formation, q.files) + by, 1, mini(q.alive_count(), 14))}))


## Why these moves will not do, taken together; "" when they will (tr() key).
func problem(moves: Array) -> String:
	var mine := {}
	for m in moves: mine[m.squad] = true
	var others := PackedVector2Array()
	for f in sim.fighters:
		if f.side == "lus" and f.alive and not mine.has(f.group): others.append(f.pos)
	for m in moves:
		var sq: HybridSim.Squad = m.squad
		for s: Vector2 in m.slots:
			if not sim.map.passable(s) or not sim.map.reachable(s): return "Nobody can stand there."
			if _barred(s) and at(s) != MEN: return "Too close to the bandits." if sim.wild else "Too close to the Romans."
			if sq.ally == "" and at(s) != MEN: return "That is outside the ground you have time to reach."
			for o in others:
				if o.distance_squared_to(s) < 14.0 * 14.0: return "Your men already stand there."
			others.append(s)
		if sq.ally != "" and m.at.distance_to(_home[sq.id].at) > float(rules().ally): return "They will shift a little if you ask, no more."
	return ""


## Puts the bands there, men and all. Nothing happens, and `false`, when they do not fit.
func place(moves: Array) -> bool:
	if sim.deployment != self or moves.is_empty() or problem(moves) != "": return false
	for m in moves:
		var sq: HybridSim.Squad = m.squad
		var men := sq.alive_members()
		for i in men.size(): _stand(men[i], m.slots[i], m.heading)
		sq.formation = m.form
		sq.files = m.files
		sq.heading = m.heading
		sim._settle(sq, m.at, m.heading)
	sim._update_terrain_flags()
	return true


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
