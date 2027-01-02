extends SceneTree
## R10-A: hundreds of men in formation: how wide and deep a band stands, a whole army drawn along a line before the battle and
## in it, who may stand where, and how long a wide line takes to face about.
##   godot --headless --path . -s res://tools/test_formation.gd

var fails := 0
var ran := 0


func check(ok: bool, what: String) -> void:
	ran += 1
	if not ok:
		fails += 1
		print("FAIL: ", what)


func battle(men: int, ground := "open") -> HybridSim:
	var s := WarField.scenario("open_field")
	s.ground = ground
	var made := WarField.build(s, men, 147)
	var sim := HybridSim.new(made.map, Nav2D.new(made.map))
	sim.start_encounter(made.encounter, HybridSim.ControlMode.MODE_A_TACTICAL, 147)
	return sim


## The two nearest of these places, and how far apart they are.
func closest(places: Array) -> float:
	var best := INF
	for i in places.size():
		for j in i: best = minf(best, (places[i] as Vector2).distance_to(places[j]))
	return best


func slots_of(moves: Array) -> Array:
	return moves.reduce(func(all, m): return all + Array(m.slots), [])


func _initialize() -> void:
	await process_frame
	_shape()
	for men in [60, 300, 500]: _deployment(men)
	_deployment(300, "rocky")
	_in_battle()
	_ranks_close()
	print("FORMATION: %d checks, %d failed" % [ran, fails])
	quit(1 if fails > 0 else 0)


func _shape() -> void:
	var sim := battle(300)
	check(sim.files_of(20, 0) == 10 and sim.files_of(8, 0) == 4, "bands of today's size stand as they did")
	check(sim.files_of(80, 0) == 20 and sim.files_of(80, 1) == 9 and sim.files_of(80, 2) == 20, "eighty men: 20 abreast in Line, a square when Compact, 20 in Loose")
	var at := Vector2(sim.map.width_px, sim.map.height_px) * 0.5
	var wide := sim._compute_spaced_slots(60, at, 0.0, 0, false, 30, "legionario")
	var ys := Array(wide).map(func(p): return p.y)
	check(ys.max() - ys.min() > 29 * 26 * 0.95, "sixty men asked for a front of thirty have it (%d px)" % (ys.max() - ys.min()))
	# About face: three hundred ranks of walking for the man at the end of a wide line.
	var turn := func(files: int) -> float:
		var q: HybridSim.Squad = sim.lus_squads[-1]
		q.files = files
		q.heading = 0.0
		var t := 0.0
		while absf(angle_difference(q.heading, PI * 0.9)) > 0.1 and t < 30.0:
			q.heading = sim._wheel(q, PI * 0.9, 0.05)
			t += 0.05
		return t
	var narrow: float = turn.call(4)
	var broad: float = turn.call(25)
	check(broad > narrow * 2.5 and broad < 20.0, "a front of 25 takes longer to face about (%.1f s) than one of 4 (%.1f s)" % [broad, narrow])
	# They take the places they stand nearest to: a band that is where it should be does not stir.
	sim.dispose()
	sim = battle(300)
	sim.hunt = false
	var stood := {}
	for f in sim.fighters: stood[f.id] = f.pos
	for i in 120: sim.step()
	var far: float = sim.fighters.map(func(f): return f.pos.distance_to(stood[f.id])).max()
	check(far < 12.0, "two seconds after the start nobody has changed places (%.0f px at most)" % far)
	sim.dispose()


## Men fall here and there: the one behind steps up, nobody else changes his place, and no name is lost or doubled.
func _ranks_close() -> void:
	var sim := battle(300)
	sim.hunt = false
	for i in 30: sim.step()
	var sq: HybridSim.Squad = sim.rom_squads.filter(func(q): return q.role == "legionario")[0]
	sq.files = 5
	for i in 30: sim.step()
	var up := sq.alive_members()
	var names := sq.members.map(func(m): return m.id)
	var fallen: HybridSim.Fighter = up[2]
	fallen.alive = false
	for i in 6: sim.step()
	var now := sq.alive_members()
	check(now[2] == up[7] and now[7] == up[12], "the man behind takes the place of the fallen one, and the next one his")
	check(range(10).all(func(i): return i in [2, 7] or now[i] == up[i]), "the others of the first two ranks stay where they are")
	up[0].panicking = true
	up[6].extracted = true
	for i in 6: sim.step()
	now = sq.alive_members()
	check(now[0] == up[5] and now[1] == up[1] and now[-1] == up[0], "one who runs leaves his place too, and is out of the line")
	var after := sq.members.map(func(m): return m.id)
	names.sort()
	after.sort()
	check(names == after, "nobody is lost or doubled by it")
	sim.dispose()


func _deployment(men: int, ground := "open") -> void:
	var sim := battle(men, ground)
	var what := "%d people, %s" % [men, ground]
	var t := Time.get_ticks_usec()
	var dep := Deployment.new(sim, {"mode": "full", "why": "planned"})
	sim.deployment = dep
	print("%s: the ground looked at in %d ms" % [what, (Time.get_ticks_usec() - t) / 1000])
	check(dep.problem(dep.bands().map(func(q): return dep.move(q))) == "", what + ": where they are put they may stand")
	for order in Deployment.ORDERS:
		t = Time.get_ticks_usec()
		var moves := dep.drawn_up(order)
		var ms := (Time.get_ticks_usec() - t) / 1000.0
		check(not moves.is_empty(), "%s: room for '%s'" % [what, order])
		if moves.is_empty(): continue
		check(moves.size() == dep.bands().size(), "%s: everybody has a place in '%s'" % [what, order])
		check(moves.all(func(m): return absf(angle_difference(m.heading, 0.0)) < 0.9), "%s: '%s' faces the enemy" % [what, order])
		check(dep.place(moves), "%s: '%s' is taken up" % [what, order])
		var near := closest(sim.fighters.filter(func(f): return f.side == "lus").map(func(f): return f.pos))
		check(near >= 15.9, "%s: nobody stands on anybody in '%s' (%.1f px)" % [what, order, near])
		check(ms < 400.0, "%s: '%s' in %.0f ms" % [what, order, ms])
	# A line drawn by the player, every frame of the drag.
	var hand := dep.bands().filter(func(q): return q != sim.hero_squad)
	var c: Vector2 = hand.reduce(func(sum, q): return sum + q.anchor, Vector2.ZERO) / hand.size()
	t = Time.get_ticks_usec()
	var line := sim.line_up(hand, c + Vector2(0, -220), c + Vector2(0, 220))
	var no := dep.problem(line)
	var cost := (Time.get_ticks_usec() - t) / 1000.0
	check(cost < 16.0, "%s: a line being drawn costs %.1f ms a frame" % [what, cost])
	check(line.all(func(m): return absf(angle_difference(m.heading, 0.0)) < 0.01), what + ": a line drawn from left to right faces away from its back")
	if no == "": check(closest(slots_of(line)) >= 15.9, what + ": and nobody in it stands on anybody")
	# Nobody on top of another band, nor in the enemy's lap.
	var two: Array = sim.lus_squads.slice(0, 2)
	check(dep.problem([dep.move(two[0], {"at": two[1].anchor})]) != "", what + ": not on top of another band")
	check(dep.problem([dep.move(two[0], {"at": sim.rom_squads[0].anchor})]) != "", what + ": not among the Romans")
	check(dep.begin() and sim.deployment == null and not dep.begin(), what + ": it begins once")
	sim.step()
	check(sim.sim_time > 0.0, what + ": and then time runs")
	sim.dispose()


func _in_battle() -> void:
	var sim := battle(300)
	sim.hunt = false
	var all: Array = sim.lus_squads.duplicate()
	var c: Vector2 = all.reduce(func(sum, q): return sum + q.centroid(), Vector2.ZERO) / all.size()
	# A march of 200 px to a line that faces north-east.
	var right := Vector2.from_angle(PI * 0.25)
	var to := c + Vector2(150, 0)
	var moves := sim.line_up(all, to - right * 330, to + right * 330)
	check(sim.cmd_line_up(moves), "the army is sent to a line drawn in battle")
	for i in 60 * 26: sim.step()
	var off := 0.0
	var late := 0
	for q in all:
		var slots: PackedVector2Array = q._slot_cache
		var men: Array = q.alive_members()
		for i in men.size():
			if men[i].target != null: continue     # slingers with somebody in range have work to do
			var d: float = men[i].pos.distance_to(slots[i])
			off += d
			if d > 40.0:
				late += 1
				print("  late: %s, %d px off, goal %s, moving %.0f" % [q.name, d, men[i].has_goal, men[i].vel.length()])
	var n: int = all.reduce(func(sum, q): return sum + q.alive_count(), 0)
	check(off / n < 14.0 and late < n / 20, "after 26 s they stand in it: %.1f px from their places on average, %d of %d further than 40" % [off / n, late, n])
	check(all.all(func(q): return absf(angle_difference(q.heading, -PI * 0.25)) < 0.1), "facing as it was drawn")
	check(closest(all.reduce(func(l, q): return l + q.alive_members().map(func(m): return m.pos), [])) > 12.0, "and not on top of each other")
	# Several bands sent to one place go side by side.
	sim.cmd_move(all, c, 0.0)
	var goals: Array = all.map(func(q): return q.goal_anchor.y)
	goals.sort()
	var apart := INF
	for i in range(1, goals.size()): apart = minf(apart, goals[i] - goals[i - 1])
	check(apart > 150.0, "bands of %d sent to one place keep %d px apart" % [all[-1].members.size(), apart])
	var was: int = sim.files_of(all[-1].alive_count(), all[-1].formation, all[-1].files)
	sim.cmd_widen([all[-1]], 4)
	check(all[-1].files == was + 4, "four more abreast")
	sim.dispose()
