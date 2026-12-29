extends SceneTree
## R5C: the player's orders do what they say, and the men carry them out.
##   godot --headless --path . -s res://tools/test_battle_command.gd [-- --part=orders|groups|formations|crowd|palisade|ball|screen|words]
const Perf := preload("res://tools/perf_battle.gd")
const LINE := Formation2D.FormationType.LINE
const COMPACT := Formation2D.FormationType.WEDGE
const LOOSE := Formation2D.FormationType.COLUMN
var failures := 0
var checks := 0
var refused: Array[String] = []


func check(ok: bool, label: String) -> void:
	checks += 1
	print(("[PASS] " if ok else "[FAIL] ") + label)
	if not ok: failures += 1


## A flat field (1024 x 640) with nothing on it but the men asked for. `walls` are tile rectangles nobody can cross.
## bands: [[role, men, position], …]; Romans the same. Viriato stands at `hero`.
func arena(bands: Array, romans: Array, hero := Vector2(120, 320), walls: Array = []) -> HybridSim:
	var map := EaglesRoadMap.new()
	map.cost.fill(1.0)
	map.kind.fill(EaglesRoadMap.TileKind.GRASS)
	map.cover.fill(0.0)
	map.elev.fill(0)
	map.reach.fill(1)
	var sim := HybridSim.new(map, Nav2D.new(map))
	var enc := HybridEncounterAdapter.o_vau_encounter(map)
	enc.cart = {}
	enc.objects = []
	enc.ambush_zones = []
	enc.hero.pos = hero
	enc.squads = []
	enc.romans = []
	var k := 1
	for b in bands:
		enc.squads.append({"id": k, "key": k, "name": ["Wolves", "Bears", "Lynx", "Village men"][k - 1], "pos": b[2], "heading": 0.0, "formation": LINE,
			"roles": range(int(b[1])).map(func(_i): return b[0]), "order": "defend"})
		k += 1
	k = 101
	for b in romans:
		enc.romans.append({"id": k, "name": "Maniple %d" % (k - 100), "pos": b[2], "heading": PI, "formation": LINE,
			"roles": range(int(b[1])).map(func(_i): return b[0]), "order": "patrol"})
		k += 1
	refused.clear()
	var ok := sim.start_encounter(enc, HybridSim.ControlMode.MODE_B_HYBRID, 7)
	assert(ok.ok, str(ok))
	sim.order_refused.connect(func(t, _who): refused.append(t))
	for r: Rect2i in walls:      # raised after the men are placed, so that some of them can be shut in
		shut(sim, r)
	sim.input_aim_world = hero + Vector2(10, 0)
	return sim


func shut(sim: HybridSim, r: Rect2i) -> void:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			sim.map.cost[sim.map.idx(x, y)] = 0.0
			sim.map.reach[sim.map.idx(x, y)] = 0


func run(sim: HybridSim, seconds: float) -> void:
	for i in int(seconds * 60.0):
		if sim.ended: return
		sim.step()


func fell(sq: HybridSim.Squad) -> void:
	for m in sq.members:
		m.hp = 0.0
		m.alive = false


func with_target(sim: HybridSim) -> int:
	return sim.fighters.filter(func(f): return f.side == "lus" and not f.is_hero and f.alive and f.target != null).size()


func orders(sim: HybridSim) -> Array:
	return sim.lus_squads.map(func(q): return q.order)


func spread(sq: HybridSim.Squad) -> float:
	var c := sq.centroid()
	return sq.alive_members().map(func(m): return m.pos.distance_to(c)).max()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var part := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="): part = a.get_slice("=", 1)
	for p in ["orders", "groups", "formations", "crowd", "palisade", "ball", "screen", "words"]:
		if part == "" or part == p: await call("_" + p)
	print("%d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


# ─────────────── orders ───────────────

func _orders() -> void:
	print("— attack is an attack")
	var three := [["espadeiro", 4, Vector2(200, 260)], ["lanceiro", 4, Vector2(200, 320)], ["fundeiro", 4, Vector2(180, 380)]]
	var s := arena(three, [["legionario", 6, Vector2(760, 240)], ["legionario", 6, Vector2(760, 420)]])
	s.select_all()
	var before := s.lus_squads[0].centroid()
	check(s.cmd_attack_area(s.selected_squads(), Vector2(380, 330)), "C with the pointer 380 px from any Roman is accepted")
	check(orders(s) == ["attack", "attack", "attack"], "and every band attacks: %s" % str(orders(s)))
	check(s.lus_squads.all(func(q): return q.target_squad != null), "each band knows which Romans it is going for")
	run(s, 4.0)
	check(s.lus_squads[0].centroid().x > before.x + 100.0, "and walks at them (%.0f px in 4 s)" % (s.lus_squads[0].centroid().x - before.x))
	s.dispose()
	s = arena(three, [["legionario", 6, Vector2(760, 240)], ["legionario", 6, Vector2(760, 420)]])
	s.cmd_attack_area(s.lus_squads, s.rom_squads[1].members[5].pos + Vector2(8, 6))
	check(s.lus_squads.all(func(q): return q.target_squad == s.rom_squads[1]), "pointing at any man of a group attacks that group, not the nearest one")
	print("— the target falls")
	fell(s.rom_squads[1])
	run(s, 0.5)
	check(orders(s) == ["attack", "attack", "attack"] and s.lus_squads.all(func(q): return q.target_squad == s.rom_squads[0]), "the bands turn on the Romans still standing: %s" % str(orders(s)))
	s.rom_squads[0].routed = true
	run(s, 0.2)
	check(not orders(s).has("attack") or s.ended, "with nobody left they stop attacking: %s" % str(orders(s)))
	s.dispose()
	print("— nobody to attack")
	s = arena(three, [["legionario", 6, Vector2(760, 240)]])
	s.cmd_attack_area(s.lus_squads, s.rom_squads[0].centroid())
	fell(s.rom_squads[0])
	s.cmd_hold(s.lus_squads)
	check(not s.cmd_attack_area(s.lus_squads, Vector2(500, 300)) and refused.size() == 1, "refused, with the reason: %s" % str(refused))
	check(orders(s) == ["defend", "defend", "defend"], "and the men keep the order they had")
	s.dispose()
	print("— Romans nobody can reach")
	# the first maniple stands inside a closed wall; the second in the open, farther away
	var box := [Rect2i(40, 8, 12, 1), Rect2i(40, 19, 12, 1), Rect2i(40, 8, 1, 12), Rect2i(51, 8, 1, 12)]
	s = arena(three, [["legionario", 4, Vector2(740, 220)], ["legionario", 4, Vector2(900, 500)]], Vector2(120, 320), box)
	check(s.cmd_attack_area(s.lus_squads, s.rom_squads[0].centroid()) and s.lus_squads.all(func(q): return q.target_squad == s.rom_squads[1]), "they go for the ones they can get at")
	s.dispose()
	s = arena(three, [["legionario", 4, Vector2(740, 220)]], Vector2(120, 320), box)
	check(not s.cmd_attack_area(s.lus_squads, s.rom_squads[0].centroid()) and refused.size() == 1, "none can be reached: refused, not a move (%s)" % str(refused))
	check(not orders(s).has("move") and not orders(s).has("attack"), "nobody sets off: %s" % str(orders(s)))
	s.dispose()

	print("— move, hold, follow, retreat")
	s = arena([["espadeiro", 6, Vector2(200, 300)]], [["legionario", 6, Vector2(470, 200)]])
	for f in s.rom_squads[0].members: f.speed_mult = 0.0      # they stand and watch
	check(s.cmd_move(s.lus_squads, Vector2(480, 340)) and orders(s) == ["move"], "X sends the band to a place")
	run(s, 2.5)
	check(with_target(s) == 0, "on the way it does not run after Romans 100 px to the side")
	run(s, 4.0)
	check(orders(s) == ["defend"] and s.lus_squads[0].centroid().distance_to(Vector2(480, 340)) < 60.0, "there it stops and holds (%.0f px from the place)" % s.lus_squads[0].centroid().distance_to(Vector2(480, 340)))
	s.dispose()
	s = arena([["espadeiro", 6, Vector2(200, 300)]], [["legionario", 4, Vector2(360, 300)]])
	s.cmd_move(s.lus_squads, Vector2(620, 300))
	var fought := false
	for i in 360:
		if s.ended: break
		s.step()
		fought = fought or s.lus_squads[0].members.any(func(m): return m.strike_anim_t > 0.0)
	check(fought, "Romans standing in the way are fought, not walked past with bare backs")
	s.dispose()
	s = arena([["espadeiro", 8, Vector2(300, 300)]], [["legionario", 4, Vector2(900, 100)]])
	for f in s.rom_squads[0].members: f.speed_mult = 0.0
	for i in 8: s.lus_squads[0].members[i].pos = Vector2(180 + 40 * i, 200 + 30 * (i % 5))
	var wide := spread(s.lus_squads[0])
	s.cmd_hold(s.lus_squads)
	var at := s.lus_squads[0].centroid()
	run(s, 4.0)
	check(orders(s) == ["defend"] and spread(s.lus_squads[0]) < wide * 0.5, "V holds: scattered men close up (%.0f -> %.0f px)" % [wide, spread(s.lus_squads[0])])
	check(s.lus_squads[0].centroid().distance_to(at) < 40.0, "where they were, not somewhere else")
	s.dispose()
	s = arena([["espadeiro", 6, Vector2(300, 320)]], [["legionario", 4, Vector2(420, 320)]], Vector2(330, 320))
	for f in s.rom_squads[0].members: f.speed_mult = 0.0
	s.cmd_follow_hero(s.lus_squads)
	s.input_move = Vector2(0, 1)
	run(s, 0.8)
	check(with_target(s) > 0, "Z: men beside a moving Viriato still fight the Romans next to them (%d with a target)" % with_target(s))
	s.input_move = Vector2(-1, 0)
	run(s, 6.0)
	check(s.lus_squads[0].centroid().distance_to(s.hero.pos) < 150.0, "and come away with him when he leaves (%.0f px behind)" % s.lus_squads[0].centroid().distance_to(s.hero.pos))
	s.dispose()
	s = arena([["espadeiro", 6, Vector2(300, 320)]], [["legionario", 4, Vector2(800, 320)]])
	s.cmd_retreat(s.lus_squads)
	run(s, 0.5)
	check(orders(s) == ["retreat"] and s.lus_squads[0].members.all(func(m): return m.retreating), "R is the only order that leaves the field")
	s.dispose()
	print("— impossible places")
	s = arena([["espadeiro", 4, Vector2(300, 320)]], [["legionario", 4, Vector2(800, 520)]], Vector2(120, 320), box)
	check(not s.cmd_move(s.lus_squads, Vector2(720, 220)) and refused.size() == 1 and orders(s) == ["defend"], "a place nobody can get to is refused with the reason: %s" % str(refused))
	check(not s.cmd_move(s.lus_squads, Vector2(-40, 220)) and refused.size() == 2, "so is one off the field: %s" % str(refused))
	s.dispose()


# ─────────────── groups ───────────────

func _groups() -> void:
	print("— choosing men")
	var s := arena([["espadeiro", 4, Vector2(200, 240)], ["fundeiro", 4, Vector2(200, 320)], ["lanceiro", 4, Vector2(200, 400)]], [["legionario", 6, Vector2(800, 320)]])
	s.select_kind(true)
	check(s.selected_squads() == [s.lus_squads[1]], "the ranged men can be called by themselves")
	s.select_kind(false)
	check(s.selected_squads() == [s.lus_squads[0], s.lus_squads[2]], "and so can those who fight hand to hand")
	s.select_kind(true)
	s.cmd_move(s.selected_squads(), Vector2(320, 520))
	check(orders(s) == ["defend", "move", "defend"], "an order reaches the chosen band and no other: %s" % str(orders(s)))
	s.dispose()
	print("— bands told to attack share the Romans out")
	s = arena([["espadeiro", 6, Vector2(200, 240)], ["espadeiro", 6, Vector2(200, 320)], ["espadeiro", 6, Vector2(200, 400)]],
		[["legionario", 3, Vector2(700, 200)], ["legionario", 3, Vector2(720, 320)], ["legionario", 3, Vector2(700, 440)]])
	s.cmd_attack_nearest(s.lus_squads)
	var aims := {}
	for q in s.lus_squads: aims[q.target_squad.id] = true
	check(aims.size() == 3, "three bands of six against three groups of three: one each")
	s.dispose()
	s = arena([["espadeiro", 4, Vector2(200, 240)], ["espadeiro", 4, Vector2(200, 320)], ["espadeiro", 4, Vector2(200, 400)]],
		[["legionario", 8, Vector2(700, 230)], ["legionario", 8, Vector2(700, 410)]])
	s.cmd_attack_nearest(s.lus_squads)
	aims = {}
	for q in s.lus_squads: aims[q.target_squad.id] = int(aims.get(q.target_squad.id, 0)) + 1
	check(aims.values().max() >= 2, "against groups of eight they go in together, not one band to each")
	s.dispose()


# ─────────────── formations ───────────────

func box_of(slots: PackedVector2Array) -> Vector2:
	var r := Rect2(slots[0], Vector2.ZERO)
	for p in slots: r = r.expand(p)
	return r.size      # heading 0: x is depth, y is the front


func closest(slots: PackedVector2Array) -> float:
	var best := INF
	for i in slots.size():
		for j in i: best = minf(best, slots[i].distance_to(slots[j]))
	return best


func _formations() -> void:
	print("— three shapes, three uses")
	var s := arena([["espadeiro", 12, Vector2(300, 320)]], [["velite", 8, Vector2(800, 320)]])
	var line := s._compute_spaced_slots(12, Vector2(400, 320), 0.0, LINE)
	var compact := s._compute_spaced_slots(12, Vector2(400, 320), 0.0, COMPACT)
	var loose := s._compute_spaced_slots(12, Vector2(400, 320), 0.0, LOOSE)
	check(box_of(line).y > box_of(compact).y * 2.0, "Line has the widest front (%.0f px against %.0f)" % [box_of(line).y, box_of(compact).y])
	check(box_of(compact).y <= 52.0, "Compact goes through a gate four tiles wide (%.0f px)" % box_of(compact).y)
	check(closest(loose) > closest(line) * 1.3 and closest(line) > closest(compact), "Loose keeps the men apart: %.0f, %.0f and %.0f px" % [closest(loose), closest(line), closest(compact)])
	s.dispose()
	print("— in a street the line narrows to what fits")
	s = arena([["espadeiro", 12, Vector2(300, 320)]], [["legionario", 4, Vector2(900, 320)]], Vector2(120, 320), [Rect2i(26, 0, 14, 17), Rect2i(26, 22, 14, 18)])
	var tight := s._compute_spaced_slots(12, Vector2(520, 312), 0.0, LINE)
	check(box_of(tight).y <= 80.0 and closest(tight) > 17.0, "front %.0f px between walls 80 px apart, nobody on top of anybody (%.0f px)" % [box_of(tight).y, closest(tight)])
	s.dispose()
	print("— under a shower of javelins")
	var hurt := {}
	for form in [LINE, COMPACT, LOOSE]:
		s = arena([["espadeiro", 12, Vector2(400, 320)]], [["velite", 8, Vector2(520, 320)]])
		var sq := s.lus_squads[0]
		sq.formation = form
		for m in sq.members:
			m.has_shield = false
			m.speed_mult = 0.0
		run(s, 5.0)
		hurt[form] = sq.members.reduce(func(a, m): return a + m.max_hp - maxf(m.hp, 0.0), 0.0)
		s.dispose()
	check(hurt[LOOSE] < hurt[LINE] and hurt[LINE] <= hurt[COMPACT], "Loose is hurt least, Compact most: %.0f, %.0f, %.0f" % [hurt[LOOSE], hurt[LINE], hurt[COMPACT]])
	print("— changing shape on the march keeps the order")
	s = arena([["espadeiro", 8, Vector2(200, 320)]], [["legionario", 4, Vector2(900, 120)]])
	s.cmd_move(s.lus_squads, Vector2(600, 420))
	s.cycle_formation(s.lus_squads)
	check(s.lus_squads[0].order == "move" and s.lus_squads[0].goal_anchor.distance_to(Vector2(600, 420)) < 24.0, "Tab does not stop a marching band")
	s.dispose()


# ─────────────── crowds, gates, dead ends ───────────────

func _crowd() -> void:
	print("— a gate")
	# a wall across the field with one opening four tiles wide
	var wall := [Rect2i(30, 0, 2, 18), Rect2i(30, 22, 2, 18)]
	for form in [LINE, COMPACT]:
		var s := arena([["espadeiro", 12, Vector2(300, 200)], ["espadeiro", 12, Vector2(300, 440)]], [["legionario", 2, Vector2(960, 60)]], Vector2(120, 320), wall)
		for f in s.rom_squads[0].members: f.speed_mult = 0.0
		for q in s.lus_squads: q.formation = form
		s.cmd_move(s.lus_squads, Vector2(660, 320))
		var t := 0.0
		while t < 25.0 and s.fighters.any(func(f): return f.side == "lus" and not f.is_hero and f.pos.x < 540.0):
			run(s, 0.5)
			t += 0.5
		var left := s.fighters.filter(func(f): return f.side == "lus" and not f.is_hero and f.pos.x < 540.0).size()
		check(left == 0, "%s: 24 men of two bands are through in %.1f s (%d left behind)" % ["Line" if form == LINE else "Compact", t, left])
		run(s, 6.0)
		check(orders(s) == ["defend", "defend"], "and settle on the other side: %s" % str(orders(s)))
		s.dispose()
	print("— many against few")
	var s := arena([["espadeiro", 12, Vector2(300, 240)], ["espadeiro", 12, Vector2(300, 400)]], [["legionario", 4, Vector2(560, 320)]])
	s.cmd_attack_nearest(s.lus_squads)
	var stacked := 0
	var seen := 0
	for i in 600:
		if s.ended: break
		s.step()
		if i % 10 == 0:
			for a in s.fighters:
				if a.side != "lus" or a.is_hero or not a.alive: continue
				seen += 1
				if s.fighters.any(func(b): return b != a and b.side == "lus" and b.alive and b.pos.distance_to(a.pos) < 12.0): stacked += 1
	check(seen > 0 and float(stacked) / seen < 0.02, "24 men on 4 legionaries do not stand inside one another (%.1f%% of the time)" % (100.0 * stacked / maxi(seen, 1)))
	check(s.ended or s.rom_squads[0].alive_count() < 4 or s.rom_squads[0].routed, "and the fight gets done")
	s.dispose()
	print("— the way is shut after they set out")
	s = arena([["espadeiro", 6, Vector2(300, 320)]], [["legionario", 2, Vector2(960, 60)]], Vector2(120, 320), wall)
	for f in s.rom_squads[0].members: f.speed_mult = 0.0
	s.cmd_move(s.lus_squads, Vector2(660, 320))
	run(s, 1.0)
	shut(s, Rect2i(30, 18, 2, 4))
	run(s, 14.0)
	check(orders(s) == ["defend"] and not refused.is_empty(), "a band that cannot go on stops, holds and says so: %s %s" % [str(orders(s)), str(refused)])
	s.dispose()
	print("— a foe out of reach")
	var pen := [Rect2i(36, 14, 6, 1), Rect2i(36, 25, 6, 1), Rect2i(36, 14, 1, 12), Rect2i(41, 14, 1, 12)]
	s = arena([["espadeiro", 6, Vector2(460, 320)]], [["legionario", 2, Vector2(620, 320)], ["legionario", 2, Vector2(520, 540)]], Vector2(120, 320), pen)
	for q in s.rom_squads:
		for f in q.members: f.speed_mult = 0.0
	s.cmd_attack_nearest(s.lus_squads)
	run(s, 12.0)
	check(s.rom_squads[1].members.any(func(m): return m.hp < m.max_hp), "the men leave the Roman behind the wall and fight the one they can reach")
	s.dispose()
	print("— slingers keep their distance")
	s = arena([["fundeiro", 6, Vector2(300, 320)]], [["legionario", 6, Vector2(640, 320)]])
	for f in s.rom_squads[0].members: f.speed_mult = 0.0
	s.cmd_attack_nearest(s.lus_squads)
	run(s, 9.0)
	var gap: float = s.lus_squads[0].members.map(func(m): return s.rom_squads[0].members.map(func(r): return r.pos.distance_to(m.pos)).min()).min()
	check(gap > 90.0 and s.rom_squads[0].members.any(func(r): return r.hp < r.max_hp), "they stand off and throw (nearest %.0f px)" % gap)
	s.dispose()


# ─────────────────────────── before the battle ───────────────────────────

func _palisade() -> void:
	print("\nThe palisade")
	for degrees: int in [0, 30, 45, 90, 135, 165]:
		var s := arena([["espadeiro", 6, Vector2(200, 320)]], [["legionario", 6, Vector2(900, 320)]])
		var at := Vector2(520, 320)
		var before := s.map.cost.duplicate()
		var angle := deg_to_rad(degrees)
		var ok := s.prepare_guerrilla("stakes", at, angle)
		var along := Vector2.from_angle(angle)
		var tip := along * HybridSim.STAKE_HALF_LENGTH
		var gaps := 0
		for i in range(-20, 21):
			var p := at + tip * (i / 21.0)
			if s.nav.clear_line(p - along.orthogonal() * 30.0, p + along.orthogonal() * 30.0): gaps += 1
		var stray := 0
		for n in before.size():
			if s.map.cost[n] == before[n]: continue
			var q := s.map.tile_to_world(n % s.map.width_tiles, n / s.map.width_tiles)
			if q.distance_to(Geometry2D.get_closest_point_to_segment(q, at - tip, at + tip)) > 16.0: stray += 1
		var round := s.nav.find_path(at - along.orthogonal() * 60.0, at + along.orthogonal() * 60.0)
		check(ok and gaps == 0 and stray == 0 and round.size() > 1, "turned %d degrees it bars its whole length and nothing else, and the paths go round it (%d gaps, %d stray)" % [degrees, gaps, stray])
		# a man who walks straight at it, and a blow through it
		s.tick_count = 1
		s.hero.pos = at - along.orthogonal() * 26.0
		s.input_move = along.orthogonal()
		var crossed := false
		for i in 90:
			s._step_hero_direct(HybridSim.FIXED_DT)
			if (s.hero.pos - at).dot(along.orthogonal()) > 0.0 and absf((s.hero.pos - at).dot(along)) < HybridSim.STAKE_HALF_LENGTH - 6.0: crossed = true
		check(not crossed, "nobody walks through it")
		s.start_encounter(HybridEncounterAdapter.o_vau_encounter(s.map), HybridSim.ControlMode.MODE_B_HYBRID, 7)
		check(s.map.cost == before, "and the ground is as it was when the battle is fought again")
		s.dispose()
	var a := arena([["espadeiro", 6, Vector2(200, 320)]], [["legionario", 6, Vector2(900, 320)]])
	check(not a.prepare_guerrilla("stakes", Vector2(200, 330), 0.0) and a.prep_problem == "Men are standing there.", "not on top of the men, and it says why")
	check(not a.prepare_guerrilla("stakes", Vector2(20, 320), 0.0) and a.prep_problem != "", "not half off the field")
	check(a.prepare_guerrilla("stakes", Vector2(520, 320), 0.3) and a.prepare_guerrilla("stakes", Vector2(526, 330), 1.1) and a._fence.size() == a.palisade_tiles(Vector2(526, 330), Vector2.from_angle(1.1)).size(), "moved and turned, it leaves nothing behind where it stood")
	check(a.remove_preparation() and a._fence.is_empty() and a.map.passable(Vector2(526, 330)), "taken away, the way is open again")
	a.dispose()
	# A gap 112 px wide between two rocks is the only way across the field.
	a = arena([["espadeiro", 6, Vector2(200, 320)]], [["legionario", 6, Vector2(900, 320)]])
	shut(a, Rect2i(32, 0, 2, 17))
	shut(a, Rect2i(32, 24, 2, 16))
	check(not a.prepare_guerrilla("stakes", Vector2(528, 328), PI / 2.0) and a.prep_problem == "That would close the only way through.", "it may not shut the only way through (%s)" % a.prep_problem)
	check(a.prepare_guerrilla("stakes", Vector2(528, 328), 0.0), "turned along the gap it may stand there")
	a.dispose()
	# Both sides fight round it: the same orders with and without it, and the same battle twice.
	var ends := []
	for fence in [false, true, true]:
		a = arena([["espadeiro", 6, Vector2(200, 320)]], [["legionario", 6, Vector2(800, 320)]])
		if fence: a.prepare_guerrilla("stakes", Vector2(500, 320), PI / 2.0)
		a.cmd_attack_nearest(a.lus_squads)
		var through := 0
		for i in 1500:
			if a.ended: break
			a.step()
			for f in a.fighters:
				if fence and f.alive and a.map.cost[a.map.idx(int(f.pos.x / 16.0), int(f.pos.y / 16.0))] <= 0.0: through += 1
		ends.append(a.fighters.map(func(f): return [f.pos, f.hp]))
		if fence: check(through == 0 and a.fighters.any(func(f): return f.side == "rom" and f.hp < f.max_hp), "the men go round it to the Romans and nobody stands inside it")
		a.dispose()
	check(ends[1] == ends[2] and ends[0] != ends[1], "the same palisade and orders give the same battle")
	# the drivers of a wagon pull it down, and it holds them up
	var map := EaglesRoadMap.new()
	a = HybridSim.new(map, Nav2D.new(map))
	a.start_encounter(HybridEncounterAdapter.o_vau_encounter(map), HybridSim.ControlMode.MODE_A_TACTICAL, 7)
	for f in a.fighters:
		if f.side == "lus": f.pos = Vector2(80, 80)
	var ahead := Vector2.INF
	for d in range(60, 400, 10):
		if ahead == Vector2.INF and a.prepare_guerrilla("stakes", a.sample_road(a.cart.road_dist + d).pos): ahead = a.sample_road(a.cart.road_dist + d).pos
	if ahead != Vector2.INF:
		var held := 0.0
		for i in 3600:
			a.tick_count += 1
			a._step_cart(HybridSim.FIXED_DT)
			if a.cart.stalled_t > 0.0: held += HybridSim.FIXED_DT
		check(held > 5.0 and held < 7.0 and a.prepared_trap().used and a._fence.is_empty() and a.cart.pos.distance_to(ahead) > 30.0, "a wagon is held up %.1f s by a palisade across the road, and then the road is open" % held)
	else:
		check(false, "a palisade across the road: " + a.prep_problem)
	a.dispose()


func _ball() -> void:
	print("\nThe burning ball")
	var s := arena([["espadeiro", 6, Vector2(200, 320)]], [["legionario", 6, Vector2(900, 320)]])
	var from := s.preparation_trigger("fire_roll", Vector2(520, 320))
	check(from != Vector2.INF and from.distance_to(Vector2(520, 320)) <= HybridSim.FIRE_PUSH_PX + 1.0 and from.x < 520.0, "on level ground it is pushed by hand, a short way, from our side (it could not be placed at all)")
	for y: int in range(14, 26): s.map.elev[s.map.idx(24, y)] = 2
	from = s.preparation_trigger("fire_roll", Vector2(520, 320))
	check(from != Vector2.INF and s.map.elevation_at(from) == 2, "beside a ridge it rolls down from the top")
	check(s.preparation_trigger("fire_roll", Vector2(392, 320)) == Vector2.INF and "ridge" in s.prep_problem, "aimed at the top of the ridge, it says what is wrong: " + s.prep_problem)
	shut(s, Rect2i(40, 18, 4, 4))
	check(s.preparation_trigger("fire_roll", Vector2(672, 320)) == Vector2.INF and s.prep_problem == "Nobody can get there.", "nor inside rock")
	check(s.prepared_trap() == null, "asking places nothing")
	s.dispose()
	var made := 0
	var placed := 0
	for seed in [203, 217]:
		for family in ["open", "woodland", "rocky"]:
			var ctx := SimContext.micro_valley()
			var req := Perf.request(ctx, 40, seed)
			Perf.place(req, family, "road")
			req.initiative = "prepared"
			req.sides[0]["works"] = {"fire_roll": 1}     # R5E: a company has only what it built and brought
			var field := BattlefieldGenerator.generate(BattlefieldGenerator.spec_of(req))
			var enc: Dictionary = HybridCampaignAdapter.to_encounter(req, ctx.rules, field.encounter, "").encounter
			var sim := HybridSim.new(field.map, Nav2D.new(field.map))
			sim.start_encounter(enc, HybridSim.ControlMode.MODE_B_HYBRID, seed)
			var mid := (sim.hero.pos + sim.rom_squads[0].centroid()) * 0.5
			made += 1
			var ok := false
			for r: float in [0.0, 40.0, 80.0, 120.0]:
				for k in 8:
					var p := mid + Vector2.from_angle(k * TAU / 8.0) * r
					if not ok and sim.prepare_guerrilla("fire_roll", p):
						ok = not sim.nav.find_path(sim.hero.pos, sim.prepared_trap().pos).is_empty()
			if ok: placed += 1
			sim.dispose()
	check(placed == made, "on every kind of field there is somewhere to set it between the two sides (%d of %d)" % [placed, made])


# ─────────────────────────── keys, buttons and what the screen says ───────────────────────────

func key(main: HybridMain, code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	main._unhandled_input(ev)


func click(main: HybridMain, world: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = button
		ev.pressed = down
		ev.position = main.cam.world_to_screen(world)
		main._unhandled_input(ev)


func _screen() -> void:
	print("\nKeys, buttons and what the screen says")
	root.size = Vector2i(1600, 900)
	var main := HybridMain.new()
	root.add_child(main)
	main.set_process(false)
	await process_frame
	main.load_scenario("o-vau")
	main.hud.mode_chosen.emit(HybridSim.ControlMode.MODE_B_HYBRID)
	await process_frame
	var hud := main.hud
	var sim := main.sim
	check(main._paused and hud._prep_panel.visible, "before the battle the panel is open")
	key(main, KEY_P)
	check(main._trap_selection == "stakes" and not hud._prep_turn.get_child(0).disabled, "P takes the palisade in hand and shows how to turn it")
	var spot := Vector2.INF
	for road in main.map.road_waypoints:
		var p := main.map.tile_to_world(main.map.world_to_tile(road).x, main.map.world_to_tile(road).y)
		if spot == Vector2.INF and [0, 1, 2, 3].all(func(k): return sim.preparation_trigger("stakes", p, sim.stake_axis(p).angle() + k * PI / 12.0) != Vector2.INF): spot = p
	main.cam.frame(spot, 1.6)
	main._update_trap_preview(main.cam.world_to_screen(spot))
	var turned0: float = sim.stake_axis(spot).angle()
	key(main, KEY_E)
	key(main, KEY_E)
	hud._prep_turn.get_child(1).pressed.emit()
	hud._prep_turn.get_child(0).pressed.emit()
	check(is_equal_approx(angle_difference(turned0, main._trap_angle), PI / 6.0) and sim.prepared_trap() == null, "E, E and the two buttons turn it thirty degrees, and nothing is placed yet")
	key(main, KEY_ESCAPE)
	check(main._trap_selection == "" and sim.prepared_trap() == null, "Escape puts it away without loss")
	key(main, KEY_P)
	main._update_trap_preview(main.cam.world_to_screen(spot))
	key(main, KEY_E)
	click(main, spot)
	var set_down: HybridSim.WorldObject = sim.prepared_trap()
	check(set_down != null and is_equal_approx(angle_difference(turned0, (set_down.effect.axis as Vector2).angle()), PI / 12.0), "a click sets it down as it was turned")
	key(main, KEY_E)
	check(is_equal_approx(angle_difference(turned0, (sim.prepared_trap().effect.axis as Vector2).angle()), PI / 6.0), "and it can still be turned where it stands")
	var posts: Array = main.battle_renderer._obj_nodes[sim.prepared_trap().id].posts
	check(is_zero_approx((posts[8].position - posts[0].position).normalized().cross(sim.prepared_trap().effect.axis)), "the posts on the screen stand along what it bars")
	key(main, KEY_B)
	main._update_trap_preview(Vector2(-50, -50))
	click(main, spot + Vector2(0, 0), MOUSE_BUTTON_RIGHT)
	check(main._trap_selection == "" and sim.prepared_trap() != null, "a right click puts the ball away and leaves the palisade")
	main.hud.trap_removed.emit()
	key(main, KEY_SPACE)

	key(main, KEY_6)
	check(sim.selected_squads().all(func(q): return not sim.is_ranged(q)) and not sim.selected_squads().is_empty(), "6 chooses the bands that fight hand to hand")
	key(main, KEY_7)
	check(sim.selected_squads().all(func(q): return sim.is_ranged(q)) and not sim.selected_squads().is_empty(), "7 the slingers")
	key(main, KEY_QUOTELEFT)
	check(sim.selected_squads().size() == sim.lus_squads.size(), "` everybody")
	key(main, KEY_C)
	hud.sync(sim)
	check(orders(sim) == ["attack", "attack", "attack"] and "Attacking" in hud._squad_btns[1].text, "C attacks from anywhere on the field, and the cards say so")
	key(main, KEY_V)
	hud.sync(sim)
	check(orders(sim) == ["defend", "defend", "defend"] and "Holding" in hud._squad_btns[1].text and hud._btn_order.hold.theme_type_variation == &"SelectedButton", "V holds, and no longer sends them off the field")
	key(main, KEY_R)
	check(orders(sim) == ["retreat", "retreat", "retreat"], "R retreats")
	key(main, KEY_Z)
	check(orders(sim) == ["follow", "follow", "follow"], "Z follows")
	var next: String = HybridHud.FORM_NAMES[(sim.lus_squads[0].formation + 1) % 3]
	key(main, KEY_TAB)
	hud.sync(sim)
	check(next in hud._btn_order.form.text and next in hud._squad_btns[1].text, "Tab names the formation it changes to")
	var there := sim.hero.pos + Vector2(40, 0)
	hud._btn_order.move.pressed.emit()
	check(main._placing_move and hud._said.visible and orders(sim) == ["follow", "follow", "follow"], "the Move button asks where")
	click(main, there)
	check(not main._placing_move and not hud._said.visible and orders(sim) == ["move", "move", "move"] and sim._buf_attack_t == 0.0, "the click sends them there and Viriato does not strike at the air")
	hud._btn_order.move.pressed.emit()
	click(main, there, MOUSE_BUTTON_RIGHT)
	check(not main._placing_move and not sim.input_block, "a right click thinks better of it")
	key(main, KEY_SPACE)
	var roman := sim.rom_squads[0].members[0]
	for m in sim.rom_squads[0].members: m.pos += Vector2(0, 40) if m != roman else Vector2(0, -20)
	main.cam.frame(roman.pos, 2.0)
	click(main, roman.pos + Vector2(6, 0), MOUSE_BUTTON_RIGHT)
	check(orders(sim) == ["attack", "attack", "attack"] and sim.lus_squads[0].target_squad == sim.rom_squads[0], "paused, a right click on any Roman of a group attacks that group, %d px from its middle" % roman.pos.distance_to(sim.rom_squads[0].centroid()))
	for q in sim.lus_squads: q.selected = false
	key(main, KEY_X)
	check(hud._said.visible and hud._said_label.text == "No band selected.", "an order to nobody says so")
	for q in sim.rom_squads: fell(q)
	key(main, KEY_QUOTELEFT)
	key(main, KEY_C)
	check(hud._said_label.text == "No enemy in sight." and orders(sim) == ["attack", "attack", "attack"], "and an attack with nobody left to attack")
	main.queue_free()
	await process_frame


func _words() -> void:
	print("\nThe words, in both languages")
	var texts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/campaign/battle_pt.json"))
	var said := {}
	for t in HybridHud.ORDER_TIP.values() + HybridHud.FORM_NAMES + HybridSim.NO_WAY.values() + HybridMain.PREP_HAND.values() + HybridMain.PLACED.values() + [HybridMain.PREP_LIMITED, HybridHud.HELP_PLAY]: said[t] = true
	for f in HybridHud.FORM_NAMES: said["Tab " + f] = true
	for w in [["scripts/hybrid/hybrid_sim.gd", "(?:_refuse\\([^\"]*|order_refused\\.emit\\(|prep_problem = |No way[^\"]*|\\t\\treturn )\"((?:[^\"\\\\]|\\\\.){9,})\""], ["scripts/hybrid/hybrid_main.gd", "(?:_refresh_preparation\\(|tr\\(|else )\"((?:[^\"\\\\]|\\\\.)+)\""],
			["scripts/hybrid/hybrid_hud.gd", "(?:return |tr\\()\"((?:[^\"\\\\]|\\\\.)+)\""]]:
		for m in RegEx.create_from_string(w[1]).search_all(FileAccess.get_file_as_string("res://" + w[0])):
			var t := m.get_string(1).c_unescape()
			if (" " in t and t != "%s: %s") or t in ["Moving", "Attacking", "Following", "Retreating", "Fleeing", "Holding"]: said[t] = true
	var missing := said.keys().filter(func(t): return not texts.has(t))
	check(said.size() >= 60 and missing.is_empty(), "%d texts of orders, bands and preparation have their Portuguese%s" % [said.size(), "" if missing.is_empty() else " — missing " + str(missing)])
	var same := said.keys().filter(func(t): return texts.get(t, "") == t)
	check(same.is_empty(), "none of them left in English%s" % ("" if same.is_empty() else " — " + str(same)))
