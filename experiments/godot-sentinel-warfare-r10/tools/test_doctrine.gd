extends SceneTree
## R10-A: equal numbers of Roman heavy infantry and Lusitanian warriors, on several kinds of ground, over several seeds: who wins,
## and why. Nothing here looks at a side to help it; the differences are data/doctrine.json, the ground and how the two meet.
##   godot --headless --path . -s res://tools/test_doctrine.gd -- --on=open|woodland|rocky|flank [--men=80] [--seeds=6] [--quiet]
## Without --on it checks the rules alone, without a battle.

var fails := 0
var ran := 0


func check(ok: bool, what: String) -> void:
	ran += 1
	if not ok:
		fails += 1
		print("FAIL: ", what)


func battle(ground: String, men: int, seed: int) -> HybridSim:
	var s := {"id": "equal", "title": "", "ground": ground if ground != "flank" else "open", "gap": 420, "share": 0.5,
		"land": {} if ground in ["woodland", "rocky"] else {"walls": 0, "crags": 0.0, "forest": 0.0, "scarps": 0.0},
		"lus": [{"name": "Spears", "role": "lanceiro", "share": 0.4}, {"name": "Blades", "role": "espadeiro", "share": 0.6}],
		"rom": [{"name": "Century", "role": "legionario", "share": 1.0}]}
	var made := WarField.build(s, men, seed)
	# Equal men: nobody on either side is a veteran, an officer or Viriato.
	for b in made.encounter.squads + made.encounter.romans: b.merge({"experience": 1, "officer": false}, true)
	var sim := HybridSim.new(made.map, Nav2D.new(made.map))
	sim.start_encounter(made.encounter, HybridSim.ControlMode.MODE_A_TACTICAL, seed)
	sim.hero.extracted = true
	sim.turns = 2      # as in a battle of 200; the steps cost half
	return sim


func _initialize() -> void:
	var opt := {"on": "", "men": "80", "seeds": "6", "from": "0"}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="): opt[a.get_slice("=", 0).trim_prefix("--")] = a.get_slice("=", 1)
	await process_frame
	if opt.on == "":
		_rules()
		print("DOCTRINE: %d checks, %d failed" % [ran, fails])
		quit(1 if fails > 0 else 0)
		return
	var won := {"us": 0, "them": 0, "nobody": 0}
	var sum := {"ours": 0, "theirs": 0, "order": 0.0, "thrown": 0, "relieved": 0, "time": 0.0, "rom_hand": 0.0, "rom_missile": 0.0, "lus_hand": 0.0, "lus_missile": 0.0}
	for k in int(opt.seeds):
		var sim := battle(opt.on, int(opt.men), 11 + int(opt.from) + k * 7)
		if opt.on == "flank": _from_two_sides(sim)
		var order := 0.0
		var loose := false
		var looks := 0
		while not sim.ended and sim.sim_time < 80.0 and not _decided(sim):
			if sim.tick_count % 240 == 0:
				var go := sim.lus_squads.filter(func(q): return q.alive_count() > 0 and not sim.in_melee(q))
				if opt.on == "flank" and not loose: go = go.filter(func(q): return q.id % 2 == 1)     # the others wait until they are busy in front
				sim.cmd_attack_nearest(go)
				loose = loose or sim.lus_squads.any(func(q): return sim.in_melee(q))
			sim.step()
			if sim.tick_count % 30 == 0:
				for f in sim._side.rom:
					if f.alive and not f.panicking and f.foes_near > 0:
						order += f.order_kept
						looks += 1
		var left_us := _up(sim._side.lus)
		var left_them := _up(sim._side.rom)
		var who := "us" if left_us > left_them * 2 else "them" if left_them > left_us * 2 else "nobody"
		won[who] += 1
		sum.ours += sim.stats.lus_dead
		sum.theirs += sim.stats.rom_dead
		sum.order += order / maxf(looks, 1.0) / int(opt.seeds)
		sum.thrown += int(sim.stats.get("thrown", 0))
		sum.relieved += int(sim.stats.get("relieved", 0))
		for how in ["rom_hand", "rom_missile", "lus_hand", "lus_missile"]: sum[how] += float(sim.stats.get(how, 0.0)) / int(opt.seeds)
		sum.time += sim.sim_time / int(opt.seeds)
		sim.dispose()
	print("%-9s %d against %d, %d seeds: Romans win %d, Lusitanians %d, neither %d | dead %d Romans, %d Lusitanians | Roman order in the fight %.2f | %d javelins, %d relieved | %.0f s | wounds given by Romans %d by hand %d thrown, by Lusitanians %d and %d" % [
		opt.on, int(opt.men) / 2, int(opt.men) / 2 - 1, int(opt.seeds), won.them, won.us, won.nobody, sum.theirs, sum.ours, sum.order, sum.thrown, sum.relieved, sum.time, sum.rom_hand, sum.rom_missile, sum.lus_hand, sum.lus_missile])
	quit()


func _up(men: Array) -> int:
	return men.filter(func(f): return f.alive and not f.extracted and not f.panicking and not f.group.routed).size()


## One side is down to a third of what it was, and to less than half of the other.
func _decided(sim: HybridSim) -> bool:
	if sim.tick_count % 60 != 0: return false
	var a := _up(sim._side.lus)
	var b := _up(sim._side.rom)
	return mini(a, b) * 3 < sim._side.rom.size() and mini(a, b) * 2 < maxi(a, b)


## Half the Lusitanians meet them in front; the other half waits out on their flanks, and comes when the fight has begun.
func _from_two_sides(sim: HybridSim) -> void:
	var c: Vector2 = sim.rom_squads.reduce(func(sum, q): return sum + q.centroid(), Vector2.ZERO) / sim.rom_squads.size()
	for i in sim.lus_squads.size():
		if i % 2 == 0: continue
		var q := sim.lus_squads[i]
		var at := c + Vector2(40.0, 420.0 if i % 4 == 1 else -420.0)
		at.y = clampf(at.y, 90.0, sim.map.height_px - 90.0)
		var h := (c - at).angle()
		var slots := sim._compute_spaced_slots(q.alive_count(), at, h, q.formation, false, q.files, q.role)
		for m in q.members.size():
			q.members[m].pos = slots[m]
			q.members[m].heading = h
		q.heading = h
		sim._settle(q, at, h)


func _rules() -> void:
	var sim := battle("open", 200, 3)
	var q := sim.rom_squads[0]
	sim.hunt = false
	for i in 400: sim.step()
	var mean := func(sq: HybridSim.Squad) -> float: return sq.members.reduce(func(sum, m): return sum + m.order_kept, 0.0) / sq.members.size()
	var flat: float = mean.call(q)
	check(flat > 0.75, "a century standing in line on a meadow keeps its order (%.2f)" % flat)
	check(mean.call(sim.lus_squads[0]) < flat - 0.25, "warriors with less drill keep less of it (%.2f)" % mean.call(sim.lus_squads[0]))
	# The same line in a wood.
	for n in sim.map.cover.size(): sim.map.cover[n] = 0.78
	for i in 200: sim.step()
	var wood: float = mean.call(q)
	check(wood < flat * 0.35, "in a wood a century loses it (%.2f)" % wood)
	check(mean.call(sim.lus_squads[0]) > 0.2, "and men used to such ground hardly (%.2f)" % mean.call(sim.lus_squads[0]))
	# The same blow, by the same man, from the front: a line in order stops more of them.
	var a := sim.lus_squads[0].members[0]
	var d := q.members[0]
	d.order_kept = 1.0
	var with: float = sim._compute_block_chance(d, a, "front", false)
	var side: float = sim._compute_block_chance(d, a, "flank", false)
	d.order_kept = 0.0
	check(with > sim._compute_block_chance(d, a, "front", false) + 0.1 and side == sim._compute_block_chance(d, a, "flank", false), "order helps the shield in front and not on the flank")
	# A death weighs on a band by what part of it the man was.
	var big := sim.rom_squads[0]
	var was := big.morale
	sim._damage_fighter(big.members[3], 999.0, a, Vector2.RIGHT)
	check(was - big.morale < 6.0, "the first man to fall does not break a band of %d (%.1f off its nerve)" % [big.members.size(), was - big.morale])
	# The worn man of the front rank is relieved, in order only.
	var up := big.alive_members()
	var cols := sim.files_of(up.size(), big.formation, big.files)
	var f := up[1]
	for m in up:
		m.stamina = 100.0
		m.order_kept = 1.0
		m.foes_near = 0
	f.foes_near = 1
	f.stamina = 20.0
	var behind := up[1 + cols]
	sim._relieve(big)
	check(big.alive_members()[1] == behind and big.alive_members()[1 + cols] == f, "the man behind takes the place of the worn one")
	check(big.members.size() == big.members.filter(func(m): return big.members.count(m) == 1).size(), "and nobody is lost or doubled by it")
	sim._relieve(big)
	check(big.alive_members()[1] == behind, "the worn one is not sent back in")
	sim.dispose()
