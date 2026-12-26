extends "res://tools/measure_viriato.gd"
## R4: what Viriato can and cannot do, in real HybridSim fights played by scripted hands (measure_viriato.gd has the
## tables). An exceptional warrior, never an army. test_companions.gd has what his men are worth.

var checks := 0
var failed := 0


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
	print("[%s] %s" % ["PASS" if ok else "FAIL", what])


func _initialize() -> void:
	ctx = SimContext.micro_valley()
	var many := func(n: int, f: Callable) -> Array: return range(n).map(f)
	var wins := func(rows: Array) -> int: return rows.filter(func(r): return r.win > 0.0).size()
	check(wins.call(many.call(4, func(i): return alone("clicker", 1, 200 + i))) == 4, "he beats any legionary")
	check(wins.call(many.call(4, func(i): return alone("fencer", 3, 200 + i))) >= 3, "and three, if he fights with care")
	var crowd: Array = many.call(4, func(i): return alone("clicker", 8, 200 + i)) + many.call(4, func(i): return alone("fencer", 8, 200 + i))
	check(wins.call(crowd) == 0, "he never beats eight in order, alone, however he fights")
	var fled: Array = many.call(3, func(i): return battle("alone", "start", 300 + i))
	check(wins.call(fled) == 0, "sending the men home, killing five and dying is no victory over sixteen (%d of 3)" % wins.call(fled))
	limits()
	leading()
	print("=== Viriato: %d checks, %d failed ===" % [checks, failed])
	quit(1 if failed else 0)


func _field(n: int) -> HybridSim:
	var map := EaglesRoadMap.new()
	var enc := HybridEncounterAdapter.o_vau_encounter(map)
	enc.cart = {}
	enc.objects = []
	enc.romans = [{"id": 101, "name": "Maniple", "pos": map.tile_to_world(31, 19), "heading": PI, "formation": Formation2D.FormationType.LINE,
		"roles": range(n).map(func(_i): return "legionario"), "officer": false, "order": "patrol"}]
	var sim := HybridSim.new(map, Nav2D.new(map))
	sim.start_encounter(enc, HybridSim.ControlMode.MODE_B_HYBRID, 7)
	return sim


## One blow into a crowd, and what clicking without pause does to his breath.
func limits() -> void:
	var sim := _field(8)
	var h := sim.hero
	var foes := sim.fighters.filter(func(f): return f.side == "rom")
	for i in foes.size():
		foes[i].pos = h.pos + Vector2.from_angle(-0.35 + 0.1 * i) * 26.0
	sim.input_aim_world = h.pos + Vector2(60, 0)
	var hp := foes.map(func(f): return f.hp)
	sim.queue_hero_attack()
	for i in 40: sim._step_hero_direct(HybridSim.FIXED_DT)
	var hit := range(foes.size()).filter(func(i): return foes[i].hp < hp[i]).size()
	check(hit > 0 and hit <= 3, "one blow reaches three men at most (%d)" % hit)
	var breath := h.stamina
	for f in foes: f.pos = h.pos + Vector2(400, 0)
	for i in 60 * 6:
		if i % 10 == 0: sim.queue_hero_attack()
		sim._step_hero_direct(HybridSim.FIXED_DT)
	check(h.stamina < breath - 25.0, "striking without pause leaves him winded (%d to %d)" % [breath, h.stamina])


## Men beside him fight better than the same men far from him.
func leading() -> void:
	var sim := _field(3)
	var man: HybridSim.Fighter = sim.fighters.filter(func(f): return f.side == "lus" and not f.is_hero and f.has_shield)[0]
	var foe: HybridSim.Fighter = sim.fighters.filter(func(f): return f.side == "rom")[0]
	var with := func(led: bool) -> Array:
		man.led = led
		foe.hp = foe.max_hp
		foe.alive = true
		sim._damage_fighter(foe, 10.0, man, Vector2.RIGHT)
		return [foe.max_hp - foe.hp, sim._compute_block_chance(man, foe, "front", false)]
	var far: Array = with.call(false)
	var near: Array = with.call(true)
	check(near[0] > far[0] and near[1] > far[1], "a man beside Viriato strikes harder and guards better (%.1f to %.1f, %.2f to %.2f)" % [far[0], near[0], far[1], near[1]])
	man.pos = sim.hero.pos + Vector2(HybridSim.LEAD_RADIUS - 20.0, 0)
	for i in 30: sim.step()
	check(man.led or man.pos.distance_to(sim.hero.pos) > HybridSim.LEAD_RADIUS, "and being near him is all it takes")
