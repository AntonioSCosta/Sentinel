extends SceneTree
## R10-A.1: every man has one number of his own however large the armies, and each short cut of the engine finds what the long
## way round found. The long way is written out here as it was in R9-A.
##   godot --headless --path . -s res://tools/test_scale.gd [-- --part=identity|open|woodland|rocky|battle]

var checks := 0
var failures := 0


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: " + what)


func _initialize() -> void:
	await process_frame
	var part := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="): part = a.get_slice("=", 1)
	if part in ["", "identity"]: _identity()
	for ground in ["open", "woodland", "rocky"]:
		if part in ["", ground]: _shortcuts(ground)
	if part in ["", "battle"]:
		_retreat()
		_same_twice()
	print("SCALE: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func battle(ground: String, men: int, seed := 147) -> HybridSim:
	var s := WarField.scenario("open_field")
	s.ground = ground
	s.erase("land")
	var made := WarField.build(s, men, seed)
	var sim := HybridSim.new(made.map, Nav2D.new(made.map))
	check(sim.start_encounter(made.encounter, HybridSim.ControlMode.MODE_A_TACTICAL, seed).ok, "%d people form up on %s ground" % [men, ground])
	return sim


func _identity() -> void:
	for men in [50, 198, 260, 500]:
		var sim := battle("open", men)
		check(sim.fighters.size() == men, "%d people asked for, %d on the field" % [men, sim.fighters.size()])
		var ids := {}
		for f in sim.fighters: ids[f.id] = f
		check(ids.size() == men, "%d people, %d numbers" % [men, ids.size()])
		check(sim.hero.id == 1 and (men > 198 or sim.rom_squads[0].members[0].id == 100), "Viriato is 1 and, in a battle of today's size, the Romans start at 100")
		var under := MapRenderer2D.new()
		root.add_child(under)
		under.setup(sim.map)
		var figures := HybridRenderer.new()
		root.add_child(figures)
		figures.setup(sim, under)
		check(figures._nodes.size() == men, "%d people, %d figures" % [men, figures._nodes.size()])
		# A hundred steps of battle, a retreat and some deaths: the same people under the same numbers.
		sim.hunt = true
		for i in 100: sim.step()
		for k in range(5, men, 7): sim._damage_fighter(sim.fighters[k], 999.0, null, Vector2.RIGHT)
		sim.cmd_retreat(sim.lus_squads)
		for i in 60: sim.step()
		check(sim.fighters.all(func(f): return ids[f.id] == f and f.group.members.has(f)), "%d people: numbers and bands hold through deaths and a retreat" % men)
		check(int(sim.stats.lus_dead) + int(sim.stats.rom_dead) == sim.fighters.filter(func(f): return not f.alive).size(), "%d people: the count of the dead is the dead" % men)
		figures.free()
		under.free()
		sim.dispose()


func _shortcuts(ground: String) -> void:
	var sim := battle(ground, 240)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	sim.hunt = true
	var wrong := {"target": 0, "near": 0, "panic": 0, "gap": 0}
	var asked := 0
	for round in 14:
		for q in sim.lus_squads: if round % 3 == 0: sim.cmd_attack_nearest([q])
		for i in 90 + round % 3: sim.step()     # so that the squares are 0, 1 and 2 steps old
		for f in sim.fighters:
			if not f.alive or f.extracted or f.is_hero: continue
			asked += 1
			var r: float = [60.0, 130.0, 240.0][(f.idx + round) % 3]
			var pref: HybridSim.Squad = sim.rom_squads[0] if f.side == "lus" else sim.lus_squads[0]
			if sim._pick_duel_target(f, r, pref) != _long_target(sim, f, r, pref): wrong.target += 1
			var other := "rom" if f.side == "lus" else "lus"
			if sim._count_steady(f.side, f.pos, 44.0) != _long_count(sim, f.side, f.pos, 44.0) or sim._count_steady(other, f.pos, 108.0) != _long_count(sim, other, f.pos, 108.0): wrong.near += 1
			sim._look_round(f.idx)
			if f.support_allies != _long_count(sim, f.side, f.pos, 44.0) - (0 if f.panicking else 1) or f.foes_near != _long_count(sim, other, f.pos, 56.0): wrong.near += 1
			var mob := []
			var close := INF
			for o in sim.fighters:
				if not o.alive or o.extracted: continue
				if o.side == f.side and o.pos.distance_squared_to(f.pos) <= 6400.0: mob.append(o.idx)
				if o.side != f.side: close = minf(close, o.pos.distance_to(f.pos))
			if Array(sim._men_within(f.side, f.pos, 80.0)) != mob: wrong.panic += 1
			if f.group.foe_gap > close: wrong.gap += 1
	print("%s: %d men asked" % [ground, asked])
	for k in wrong: check(asked > 1000 and wrong[k] == 0, "%s ground, %s: %d of %d answers are not those of the long way" % [ground, k, wrong[k], asked])
	var m := sim.map
	var bad_line := 0
	var bad_way := 0
	for i in 1500:
		var a := Vector2(rng.randf_range(0, m.width_px), rng.randf_range(0, m.height_px))
		var b := Vector2(rng.randf_range(0, m.width_px), rng.randf_range(0, m.height_px)) if i % 2 == 0 else a + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0, 130)
		if sim.nav.clear_line(a, b) != _long_line(m, a, b): bad_line += 1
		if i % 75 == 0 and m.reachable(a) and m.reachable(b):
			var ours := sim.nav._astar.get_id_path(m.world_to_tile(a), m.world_to_tile(b)) if sim.nav.searches >= 0 else []
			if absf(_cost(m, ours) - _long_way(m, m.world_to_tile(a), m.world_to_tile(b))) > 0.01: bad_way += 1
	check(bad_line == 0, "%s ground: %d lines of sight are not those of the long way" % [ground, bad_line])
	check(bad_way == 0, "%s ground: %d ways cost more than the best" % [ground, bad_way])
	# A palisade goes up: both the sight and the ways know it.
	var t := m.world_to_tile(Vector2(m.width_px, m.height_px) * 0.5)
	var was := m.cost.duplicate()
	for y in range(t.y - 6, t.y + 7): m.cost[m.idx(t.x, y)] = 0.0
	sim.nav.ground_changed()
	var west := m.tile_to_world(t.x - 3, t.y)
	var east := m.tile_to_world(t.x + 3, t.y)
	check(not sim.nav.clear_line(west, east) and sim.nav.find_path(west, east).size() != 1, "%s ground: a wall across the way is seen and walked round" % ground)
	m.cost = was
	sim.nav.ground_changed()
	check(sim.nav.clear_line(west, east) == _long_line(m, west, east), "%s ground: and it is gone when it comes down" % ground)
	sim.dispose()


func _retreat() -> void:
	var sim := battle("rocky", 300)
	for i in 30: sim.step()
	sim.cmd_retreat(sim.lus_squads)
	var most := 0
	for i in 10:
		var before := sim.nav.searches
		sim.step()
		most = maxi(most, sim.nav.searches - before)
	check(most <= 150 / 8 + 6, "150 men ordered off look for no more than %d ways in one step" % most)
	var away := 0
	for i in 60 * 40:
		sim.step()
		if sim.ended: break
	for sq in sim.lus_squads: for f in sq.members: if f.extracted or not f.alive: away += 1
	check(away >= 148, "%d of 149 men are off the field forty seconds later" % away)
	sim.dispose()


## The same scenario, people, seed and orders: the same battle to the last man.
func _same_twice() -> void:
	var ends := []
	for k in 3:
		var sim := battle("woodland", 220, 5)
		sim.one_core = k == 2
		sim.hunt = true
		for i in 1100:
			if i % 240 == 0: sim.cmd_attack_nearest(sim.lus_squads)
			sim.step()
		ends.append(sim.fighters.map(func(f): return [f.id, f.pos, f.hp, f.morale, f.kills]).hash())
		check(sim.stats.rom_dead + sim.stats.lus_dead > 0, "there was a fight")
		sim.dispose()
	check(ends[0] == ends[1], "The same battle twice ends the same")
	check(ends[0] == ends[2], "and on one core the same as on several")


# ───────────── the long way round, as in R9-A ─────────────

func _long_target(sim: HybridSim, f: HybridSim.Fighter, max_r: float, pref: HybridSim.Squad) -> HybridSim.Fighter:
	var best: HybridSim.Fighter = null
	var best_score := 1e9
	var roman := f.side == "rom"
	for o: HybridSim.Fighter in sim._side["lus" if roman else "rom"]:
		var d := f.pos.distance_to(o.pos)
		if d > max_r or not o.alive or o.extracted or (o.group == f.shun and f.shun_t > 0.0): continue
		if roman and o.concealed and d > 58.0: continue
		var score := d
		if o.panicking: score += 65.0
		var load := o.attackers_count - (1 if f.target == o else 0)
		if load >= 1: score += float(load) * 46.0
		if load >= 2: score += 120.0
		if pref != null and o.group == pref: score -= 24.0
		if o == f.target: score -= 10.0
		if score >= best_score: continue
		if d > 26.0 and not _long_line(sim.map, f.pos, o.pos): score += 140.0
		if score < best_score:
			best_score = score
			best = o
	return best


func _long_count(sim: HybridSim, side: String, p: Vector2, r: float) -> int:
	return sim._side[side].filter(func(o): return o.alive and not o.extracted and not o.panicking and o.pos.distance_squared_to(p) <= r * r).size()


func _long_line(m: EaglesRoadMap, a: Vector2, b: Vector2) -> bool:
	var steps := int(a.distance_to(b) / 6.0) + 1
	for i in steps + 1:
		if not m.passable(a.lerp(b, float(i) / float(steps))): return false
	return true


func _cost(m: EaglesRoadMap, cells: Array) -> float:
	var sum := 0.0 if not cells.is_empty() else -1.0
	for i in range(1, cells.size()):
		sum += m.cost[m.idx(cells[i].x, cells[i].y)] * Vector2(cells[i] - cells[i - 1]).length()
	return sum


## The cost of the best way there is (Dijkstra, no guessing), -1 when there is none.
func _long_way(m: EaglesRoadMap, from: Vector2i, to: Vector2i) -> float:
	var best := {from: 0.0}
	var edge := [[0.0, from]]
	while not edge.is_empty():
		var at: Array = edge.pop_front()
		if at[1] == to: return at[0]
		if at[0] > best[at[1]]: continue
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			var n: Vector2i = at[1] + d
			if not m.passable_tile(n.x, n.y) or not m.passable_tile(at[1].x, n.y) or not m.passable_tile(n.x, at[1].y): continue
			var c: float = at[0] + m.cost[m.idx(n.x, n.y)] * Vector2(d).length()
			if c < best.get(n, INF) - 0.000001:
				best[n] = c
				edge.insert(edge.bsearch_custom([c], func(p, q): return p[0] < q[0]), [c, n])
	return -1.0
