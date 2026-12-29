extends SceneTree
## R4: how much of a battle Viriato wins by himself. Real HybridSim fights, the hero played by scripted hands through the
## same inputs the mouse and keyboard use. Run it before and after touching the hero, the AI or the kit rules.
##   godot --headless --path . -s res://tools/measure_viriato.gd -- [--seeds=10] [--part=alone|battle|quality|fields] [--only=clicker] [--men=bare|start|veteran] [--from=0] [--small]
## R5C: "--small" gives the company the size it had before the valley grew, to tell the engine from the numbers.
## R5A: "fields" is the same company against the same Romans on generated ground, one land after another ([--ground=] [--start=prepared|meeting|roman] [--romans=16]):
## "tactical" goes straight at them, "wait" keeps still where it stands until they are close.
##
## Hands: "clicker" walks at the nearest Roman and never stops clicking; "fencer" does the same from the edge of his own
## reach, steps back from raised swords, blocks what he cannot avoid and rests when winded; "captain" fights only beside his men.

const PerfBattle := preload("res://tools/perf_battle.gd")
const TICKS := 60
const LIMIT_S := 240.0

var ctx: SimContext
var seeds := 10
var from := 0
var only := ""
var company := ""
var ground := ""
var meeting := ""
var romans := 16


func _initialize() -> void:
	var part := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seeds="): seeds = int(a.get_slice("=", 1))
		if a.begins_with("--from="): from = int(a.get_slice("=", 1))
		if a.begins_with("--part="): part = a.get_slice("=", 1)
		if a.begins_with("--only="): only = a.get_slice("=", 1)
		if a.begins_with("--ground="): ground = a.get_slice("=", 1)
		if a.begins_with("--start="): meeting = a.get_slice("=", 1)
		if a.begins_with("--romans="): romans = int(a.get_slice("=", 1))
		if a.begins_with("--men="): company = a.get_slice("=", 1)
	ctx = SimContext.micro_valley()
	if "--small" in OS.get_cmdline_user_args():
		var old := SimContext.load_from()
		ctx.rules.start_archetypes = old.rules.start_archetypes
		ctx.rules.company.start_items = old.rules.company.start_items
	if part in ["", "alone"]:
		print("ALONE: Viriato against one Roman maniple (a centurion leads from 5 up)")
		for hands in ["clicker", "fencer"].filter(_wanted):
			for n in [1, 2, 3, 5, 8, 12]:
				_print("%s vs %d" % [hands, n], range(seeds).map(func(i): return alone(hands, n, 200 + i)))
	if part in ["", "battle"]:
		print("BATTLE: the starting company against a real campaign patrol of 16")
		for how in ["alone", "clicker", "fencer", "captain", "tactical"].filter(_wanted):
			_print(how, range(seeds).map(func(i): return battle(how, "start", 300 + i)))
	if part in ["", "quality"]:
		print("QUALITY: the same patrol, other companions")
		for how in ["clicker", "captain", "tactical"].filter(_wanted):
			for men in ["bare", "start", "veteran"].filter(func(m): return company in ["", m]):
				_print(how + " + " + men, range(seeds).map(func(i): return battle(how, men, 400 + from + i)))
	if part in ["", "fields"]:
		print("FIELDS: the starting company against %d Romans on generated ground" % romans)
		for land in ["woodland", "open", "rocky"].filter(func(l): return ground in ["", l]):
			for start in ["prepared", "meeting", "roman"].filter(func(m): return meeting in ["", m]):
				for how in ["tactical", "wait"].filter(_wanted):
					_print("%s %s, %s" % [land, start, how], range(seeds).map(func(i): return battle(how, "start", 500 + i, land, start)))
	quit()


func _wanted(name: String) -> bool:
	return only == "" or only == name


func _print(label: String, rows: Array) -> void:
	var sum := {"win": 0.0, "hero_dead": 0.0, "hero_kills": 0.0, "share": 0.0, "rom_out": 0.0, "hp": 0.0, "lost": 0.0, "s": 0.0}
	for r in rows:
		for k in sum:
			sum[k] += float(r[k]) / rows.size()
	print("%-20s wins %3d%%  Viriato dead %3d%%  his health %3d%%  his kills %4.1f (%3d%% of all)  Romans out of it %4.1f  companions dead %4.1f  %3ds" % [label,
		roundi(sum.win * 100), roundi(sum.hero_dead * 100), roundi(sum.hp * 100), sum.hero_kills, roundi(sum.share * 100), sum.rom_out, sum.lost, roundi(sum.s)])


func alone(hands: String, n: int, seed: int) -> Dictionary:
	var map := EaglesRoadMap.new()
	var enc := HybridEncounterAdapter.o_vau_encounter(map)
	enc.squads = []
	enc.cart = {}
	enc.objects = []
	var roles := []
	for i in n:
		roles.append("legionario")
	enc.romans = [{"id": 101, "name": "Maniple", "pos": map.tile_to_world(31, 19), "heading": PI, "formation": Formation2D.FormationType.LINE,
		"roles": roles, "officer": n >= 5, "order": "patrol"}]
	enc.hero.pos = map.tile_to_world(26, 18)
	var sim := HybridSim.new(map, Nav2D.new(map))
	sim.start_encounter(enc, HybridSim.ControlMode.MODE_B_HYBRID, seed)
	return _run(sim, hands)


func battle(how: String, men: String, seed: int, land := "", start := "meeting") -> Dictionary:
	var s := WorldGen.new_campaign(seed, ctx)
	if men != "start":
		s.company.items = []
		for w in s.company.warriors:
			w.equipment = {"weapon": "", "shield": "", "armor": ""}
			w.xp = (0 if men == "bare" else 80) if w.archetype != "chefe" else int(w.xp)
			if men == "veteran":
				Company.add_item(s, {"espadeiro": "falcata", "lanceiro": "lanca", "fundeiro": "funda", "batedor": "lanca", "chefe": "falcata"}[w.archetype])
				w.equipment.weapon = s.company.items[-1].id
				if w.archetype != "fundeiro":
					Company.add_item(s, "caetra")
					w.equipment.shield = s.company.items[-1].id
				Company.add_item(s, "cota")
				w.equipment.armor = s.company.items[-1].id
	var party := Rome.party(s, "patrol_1")
	party.men = romans
	var req := Encounters.freeze(s, ctx, party, start)
	req.battlefield = {"id": "o_vau", "scenario": "", "wanted": ""}
	req.sides[1].cargo = null
	var map := EaglesRoadMap.new()
	var base := HybridEncounterAdapter.o_vau_encounter(map)
	if land != "":
		PerfBattle.place(req, land, "road" if seed % 3 != 0 else "")
		var made := BattlefieldGenerator.generate(BattlefieldGenerator.spec_of(req))
		map = made.map
		base = made.encounter
	var adapted := HybridCampaignAdapter.to_encounter(req, ctx.rules, base)
	assert(adapted.ok, str(adapted.errors))
	var sim := HybridSim.new(map, Nav2D.new(map))
	sim.start_encounter(adapted.encounter, HybridSim.ControlMode.MODE_A_TACTICAL if how in ["tactical", "wait"] else HybridSim.ControlMode.MODE_B_HYBRID, seed)
	if how == "alone":
		sim.cmd_retreat(sim.lus_squads)
	return _run(sim, "clicker" if how == "alone" else how)


func _run(sim: HybridSim, hands: String) -> Dictionary:
	var t := 0
	while not sim.ended and t < LIMIT_S * TICKS and (hands in ["tactical", "wait"] or sim.hero.alive or not sim.lus_squads.is_empty()):
		if t % 90 == 0:
			var idle: Array = sim.lus_squads.filter(func(q): return q.order in ["defend", "follow"] and q.alive_count() > 0 and not sim.in_melee(q))
			if hands == "wait" and sim.sim_time < 60.0 and not sim.rom_squads.any(func(r): return not r.routed and r.alive_count() > 0 and sim.lus_squads.any(func(q): return q.alive_count() > 0 and q.centroid().distance_to(r.centroid()) < 95.0)):
				idle = []
			elif hands in ["tactical", "wait"]:
				if sim.hero_squad.order == "defend": idle.append(sim.hero_squad)
			if not idle.is_empty():
				sim.cmd_attack_nearest(idle)
		if hands not in ["tactical", "wait"] and sim.hero.alive and not sim.hero.extracted:
			_hands(sim, hands, t)
		sim.step()
		t += 1
	var rom := sim.fighters.filter(func(f): return f.side == "rom")
	var dead := rom.filter(func(f): return not f.alive).size()
	var out := rom.filter(func(f): return not f.alive or f.panicking or f.extracted).size()
	return {"win": 1.0 if str(sim.stats.verdict) == "VICTORY" else 0.0, "hero_dead": 0.0 if sim.hero.alive else 1.0,
		"hp": sim.hero.hp / sim.hero.max_hp if sim.hero.alive else 0.0, "hero_kills": sim.hero.kills, "share": float(sim.hero.kills) / maxf(1.0, dead),
		"rom_out": out, "lost": sim.fighters.filter(func(f): return f.side == "lus" and not f.is_hero and not f.alive).size(), "s": sim.sim_time}


## What a player does with the keys, at a human pace: a click every sixth of a second, a glance every tenth.
func _hands(sim: HybridSim, hands: String, t: int) -> void:
	var h := sim.hero
	var foe: HybridSim.Fighter = null
	var near := 0
	var raised: HybridSim.Fighter = null
	var best := INF
	for f in sim.fighters:
		if f.side != "rom" or not f.alive or f.extracted:
			continue
		var d := h.pos.distance_to(f.pos) + (400.0 if f.panicking else 0.0)
		if d < 34.0: near += 1
		if f.target == h and d < 40.0 and (f.windup_t > 0.0): raised = f
		if d < best:
			best = d
			foe = f
	sim.input_move = Vector2.ZERO
	sim.input_block = false
	sim.input_sprint = false
	if foe == null:
		return
	if hands == "captain":   # goes where his men are thickest, and strikes what comes to them
		var c := Vector2.ZERO
		var n := 0
		for f in sim.fighters:
			if f.side == "lus" and f.alive and not f.extracted and not f.is_hero and f.role != "fundeiro":
				c += f.pos
				n += 1
		if n > 0 and h.pos.distance_to(c / n) > 62.0 and best > 34.0:
			sim.input_move = h.pos.direction_to(c / n)
			sim.input_sprint = h.pos.distance_to(c / n) > 140.0
			return
	sim.input_aim_world = foe.pos
	var to := h.pos.direction_to(foe.pos)
	if not sim.nav.clear_line(h.pos, foe.pos):   # round the water, like anybody
		for wp in sim.nav.find_path(h.pos, foe.pos):
			if h.pos.distance_to(wp) > 14.0:
				sim.input_move = h.pos.direction_to(wp)
				return
	var d := h.pos.distance_to(foe.pos)
	if hands == "clicker":
		sim.input_move = to if d > 26.0 else Vector2.ZERO
		sim.input_sprint = d > 120.0
		if d < 44.0 and t % 10 == 0: sim.queue_hero_attack()
		return
	# fencer and captain
	if h.ammo > 0 and d > 70.0 and d < 190.0 and t % 20 == 0:
		sim.queue_hero_throw()
	if raised != null and h.cooldown_t > 0.05:
		sim.input_aim_world = raised.pos
		sim.input_block = true
		return
	if h.stamina < 30.0 or near >= 3:
		sim.input_move = -to
		sim.input_block = near > 0 and h.stamina > 10.0
		return
	if d > 36.0:
		sim.input_move = to
		sim.input_sprint = d > 120.0
	elif d < 31.0:
		sim.input_move = -to
	if d < 37.0 and t % 10 == 0:
		sim.queue_hero_attack()
