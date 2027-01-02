extends SceneTree
## R10-A: horse and rider on both sides: hit, tired and lost apart, the same man before and after; charge, ride clear, come again;
## what bad ground and a formed line do to them; and the roll of everybody at the end.
##   godot --headless --path . -s res://tools/test_cavalry.gd

var fails := 0
var ran := 0


func check(ok: bool, what: String) -> void:
	ran += 1
	if not ok:
		fails += 1
		print("FAIL: ", what)


func battle(men: int, seed: int, hunt := true) -> HybridSim:
	var made := WarField.build(WarField.scenario("cavalry"), men, seed)
	made.encounter.hunt = hunt
	var sim := HybridSim.new(made.map, Nav2D.new(made.map))
	sim.start_encounter(made.encounter, HybridSim.ControlMode.MODE_A_TACTICAL, seed)
	return sim


func _initialize() -> void:
	await process_frame
	var sim := battle(60, 5, false)
	var riders := sim.fighters.filter(func(f): return f.mounted)
	check(riders.any(func(f): return f.side == "lus") and riders.any(func(f): return f.side == "rom"), "both sides have horse")
	var lus: HybridSim.Fighter = riders.filter(func(f): return f.side == "lus")[0]
	var rom: HybridSim.Fighter = riders.filter(func(f): return f.side == "rom")[0]

	# The horse dies under him.
	var who := [lus.id, lus.group, lus.group.members.size()]
	var hp := lus.hp
	var n := 0
	while lus.mounted and n < 200:
		n += 1
		lus.hp = lus.max_hp
		sim._damage_fighter(lus, 20.0, rom, Vector2.RIGHT)
	check(not lus.mounted and lus.alive and lus.horse_lost == "killed" and sim.fallen_horses.size() == 1, "a horse can be killed under a man who lives")
	check([lus.id, lus.group, lus.group.members.size()] == who and lus in sim.fighters and hp > 0.0, "he keeps his number and his band")
	check(sim._fighter_speed(lus) < 75.0 and not sim.cavalry_can_charge(lus), "on foot he neither gallops nor charges")
	# The rider dies and the horse runs.
	sim._damage_fighter(rom, 1.0, null, Vector2.RIGHT)
	rom.hp = 1.0
	sim._damage_fighter(rom, 50.0, null, Vector2.RIGHT)
	check(not rom.alive and rom.horse_lost == "loose", "a rider can be killed on a horse that lives")
	var roll := sim.roll()
	check(roll.size() == sim.fighters.size(), "everybody is on the roll")
	var of := func(f): return roll.filter(func(r): return r.id == f.id)
	check(of.call(lus).size() == 1 and of.call(lus)[0].horse == "killed" and of.call(lus)[0].fate == "standing" and of.call(rom)[0].horse == "loose" and of.call(rom)[0].fate == "dead", "the roll says what became of each of them and of his horse")
	check(roll.filter(func(r): return r.horse == "kept").size() == riders.size() - 2, "and the others still have theirs")

	# The same gallop on good ground and among trees; its breath.
	var h: HybridSim.Fighter = riders.filter(func(f): return f.side == "rom" and f.alive)[0]
	var t := sim.map.world_to_tile(h.pos)
	sim.map.kind[sim.map.idx(t.x, t.y)] = EaglesRoadMap.TileKind.MEADOW
	var flat := sim.cavalry_terrain_factor(h.pos)
	sim.map.kind[sim.map.idx(t.x, t.y)] = EaglesRoadMap.TileKind.FOREST_FLOOR
	check(flat == 1.0 and sim.cavalry_terrain_factor(h.pos) < 0.8, "a wood slows a horse")
	h.horse_wind = 100.0
	var fast := sim._fighter_speed(h)
	h.horse_wind = 10.0
	check(sim._fighter_speed(h) < fast * 0.8, "and so does want of breath")

	# A charge on a line in order, and on men who are in none.
	sim.map.kind[sim.map.idx(t.x, t.y)] = EaglesRoadMap.TileKind.MEADOW
	var hurt := func(order: float) -> float:
		var sum := 0.0
		for i in 300:
			var victim: HybridSim.Fighter = sim.lus_squads[-1].members[0]
			victim.hp = 1000.0
			victim.max_hp = 1000.0
			victim.role = "espadeiro"      # no braced spear
			victim.pos = h.pos + Vector2(-24, 0)
			victim.heading = 0.0
			victim.order_kept = order
			victim.stamina = 100.0
			victim.stagger_t = 0.0
			victim.panicking = false
			h.windup_target = victim
			h.windup_dir = Vector2.LEFT
			h.charge_windup = true
			sim._resolve_ai_strike(h)
			sum += 1000.0 - victim.hp
		return sum
	var loose: float = hurt.call(0.0)
	var formed: float = hurt.call(1.0)
	check(formed < loose * 0.6, "a charge does less to a formed line (%d) than to men in no order (%d)" % [formed, loose])
	sim.dispose()

	for id in ["equites", "ginete", "horse_fallen"]:     # whatever sheets there are, the game can cut them (docs/cavalry-assets.md)
		if VauArt.borrowed(id): continue
		var size := Vector2i(VauArt.tex(id).get_size())
		check(size.x % 72 == 0 and size.y % 56 == 0 and (size == Vector2i(72, 112) if id == "horse_fallen" else size.x / 72 >= 12), "%s.png is cut into cells of 72 by 56" % id)
	# Whole fights.
	var sums := {"charges": 0, "clear": 0, "horses": 0, "afoot": 0, "fought_afoot": 0, "kept": 0}
	for seed in [3, 8, 12]:
		sim = battle(60, seed)
		var start := sim.fighters.size()
		var again := 0
		for i in 60 * 60:
			if sim.tick_count % 240 == 0: sim.cmd_attack_nearest(sim.lus_squads.filter(func(q): return q.alive_count() > 0 and q.ride == "" and not sim.in_melee(q)))
			sim.step()
			if sim.ended: break
		var all := sim.roll()
		check(all.size() == start and all.map(func(r): return r.id).reduce(func(d, i): return d.merged({i: 1}), {}).size() == start, "seed %d: nobody is lost or doubled" % seed)
		check(int(sim.stats.rom_dead) == all.filter(func(r): return r.side == "rom" and r.fate == "dead").size() and int(sim.stats.lus_dead) == all.filter(func(r): return r.side == "lus" and r.fate == "dead").size(), "seed %d: the roll and the count agree" % seed)
		sums.charges += sim.stats.cavalry_charges
		sums.clear += int(sim.stats.get("rode_clear", 0))
		sums.horses += int(sim.stats.get("rom_horses_dead", 0)) + int(sim.stats.get("lus_horses_dead", 0))
		sums.afoot += sim.fighters.filter(func(f): return f.horse_lost == "killed").size()
		sums.fought_afoot += sim.fighters.filter(func(f): return f.horse_lost == "killed" and f.kills > 0).size()
		print("  seed %d: %s after %.0f s, %d Romans and %d of ours dead, %d charges, rode clear %d times, %d horses killed" % [seed, sim.stats.get("verdict", "still fighting"), sim.sim_time, sim.stats.rom_dead, sim.stats.lus_dead, sim.stats.cavalry_charges, int(sim.stats.get("rode_clear", 0)), int(sim.stats.get("rom_horses_dead", 0)) + int(sim.stats.get("lus_horses_dead", 0))])
		sim.dispose()
	check(sums.charges > 10, "they charge (%d)" % sums.charges)
	check(sums.clear > 3, "ride clear and come again (%d)" % sums.clear)
	check(sums.horses > 2 and sums.horses == sums.afoot, "horses die under them (%d)" % sums.horses)
	print("CAVALRY: %d checks, %d failed" % [ran, fails])
	quit(1 if fails > 0 else 0)
