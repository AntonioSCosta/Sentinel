extends SceneTree
## R5B: village defences and fort assaults played through by scripted orders, the ones a player gives with the mouse. The
## requests are frozen by the campaign and go through the real adapter; the result comes back the same way. The numbers it prints
## measure the balance; tools/test_places.gd uses its functions.
##   godot --headless --path . -s res://tools/play_places.gd -- [--seeds=6] [--from=0] [--place=village|fort] [--raid=punish] [--plan=fight] [--company=start|poor|good] [--romans=20] [--rations=30] [--side=south|west|east|north] [--night] [--late]
##
## Village plans: fight (goes for whoever is nearest), workers (goes for the bands at work and those carrying something), guard
## (stands by the people), evacuate (sends the people out and covers them), leave. Fort plans: storm (the gate, the yard, then
## the rest), burn (the stores and out), rush (at whoever is nearest), leave.

const LIMIT := 500.0


func _initialize() -> void:
	var o := {"seeds": "6", "place": "", "raid": "", "plan": "", "company": "start", "romans": "0", "rations": "30", "late": "", "side": "south", "night": "", "from": "0"}
	for a in OS.get_cmdline_user_args():
		var k := a.get_slice("=", 0).trim_prefix("--")
		if o.has(k): o[k] = a.get_slice("=", 1) if a.contains("=") else "1"
	var ctx := SimContext.micro_valley()
	for raid in ["punish", "tribute"] if o.place in ["", "village"] else []:
		if o.raid not in ["", raid]: continue
		for plan in ["fight", "workers", "guard", "evacuate", "leave"]:
			if o.plan not in ["", plan]: continue
			var rows := []
			for i in int(o.seeds):
				var s := campaign(ctx, 700 + int(o.from) + i, o.company)
				var men := int(o.romans) if int(o.romans) > 0 else int(ctx.rules.valley.raid_men[raid])
				rows.append(play(ctx, s, village(s, ctx, raid, men, o.late == ""), plan))
			_print("village %s, %s" % [raid, plan], rows)
	for plan in ["storm", "burn", "rush", "leave"] if o.place in ["", "fort"] else []:
		if o.plan not in ["", plan]: continue
		var rows := []
		for i in int(o.seeds):
			var s := campaign(ctx, 800 + int(o.from) + i, o.company)
			rows.append(play(ctx, s, fort(s, ctx, int(o.romans) if int(o.romans) > 0 else 24, int(o.rations), o.side, o.night != ""), plan))
		_print("fort, %s" % plan, rows)
	quit()


func _print(label: String, rows: Array) -> void:
	var n := float(rows.size())
	var mean := func(k: String) -> float: return rows.reduce(func(a, r): return a + float(r[k]), 0.0) / n
	var says := {}
	for r in rows: says[r.verdict] = int(says.get(r.verdict, 0)) + 1
	print("%-26s %-42s dead %4.1f of %4.1f  Roman dead %4.1f of %4.1f  houses/stores lost %3d%%  people %3d%%  taken %4.1f burnt %4.1f  Viriato %4.1f kills, %3d%% alive  %3ds  %.1f ms/s" % [label, str(says).replace('"', ""),
		mean.call("dead"), mean.call("company"), mean.call("rom_dead"), mean.call("romans"), roundi(mean.call("lost") * 100), roundi(mean.call("people") * 100), mean.call("taken"), mean.call("burnt"),
		mean.call("hero_kills"), roundi(mean.call("hero") * 100), roundi(mean.call("s")), mean.call("ms")])


## A valley campaign with a company of some quality: "start" is what the campaign gives, "poor" has bare hands and recruits, "good"
## is what a few weeks of care and spoils make of it.
static func campaign(ctx: SimContext, seed: int, company := "start") -> Dictionary:
	var s := WorldGen.new_campaign(seed, ctx)
	if company == "start": return s
	s.company.items = []
	for w in s.company.warriors:
		w.equipment = {"weapon": "", "shield": "", "armor": ""}
		if w.archetype != "chefe": w.xp = 0 if company == "poor" else 80
		if company == "good" or w.archetype == "chefe":
			var kinds := [["weapon", {"espadeiro": "falcata", "lanceiro": "lanca", "fundeiro": "funda", "batedor": "lanca", "chefe": "falcata"}[w.archetype]]]
			if w.archetype != "fundeiro": kinds.append(["shield", "caetra"])
			if company == "good": kinds.append(["armor", "cota"])
			for k in kinds:
				Company.add_item(s, k[1])
				w.equipment[k[0]] = s.company.items[-1].id
	return s


## The frozen request of a raid caught in the village. `warned`: the company is there before the raiders.
static func village(s: Dictionary, ctx: SimContext, raid := "punish", men := 20, warned := true, id := "") -> Dictionary:
	var home: Dictionary = s.settlements[0] if id == "" else Settlements.by_id(s, id)
	var at := ctx.region.site_pos(home.id)
	var p := Rome.party(s, "patrol_1")
	p.men = men
	s.company.pos = [at.x, at.y]
	var from := at + (ctx.region.site_pos(p.home) - at).normalized() * (1.0 if warned else 0.0)
	p.pos = [from.x, from.y]
	home.raid = raid
	Rome.set_goal(p, {"kind": "raid", "village": home.id, "raid": raid, "ends": null if warned else s.hours + ctx.rules.patrol.raid_hours * 0.6})
	return Encounters.freeze(s, ctx, p, "player")


## The frozen request of an assault on the first camp of the valley, holding `men` and `rations`.
static func fort(s: Dictionary, ctx: SimContext, men := 24, rations := 30, side := "south", night := false) -> Dictionary:
	var f: Dictionary = s.forts[0]
	f.garrison = men
	f.food = float(rations)
	var at: Vector2 = ctx.region.site_pos(f.id) + {"south": Vector2(0, 0.6), "west": Vector2(-0.6, 0), "east": Vector2(0.6, 0), "north": Vector2(0, -0.6)}[side]
	s.company.pos = [at.x, at.y]
	if night: s.hours = Clock.day_of(s.hours) * 24.0 + 23.0
	return Encounters.assault(s, ctx, f.id)


## The request made into a fight, ready to step.
static func battle(ctx: SimContext, req: Dictionary) -> HybridSim:
	var made: Dictionary
	if req.battlefield.id == "village":
		made = VillageWatch.build(req.site.village, VillageWatch.bands(req.sides[1].groups), req.sides[0].warriors.size())
	else:
		made = FortWatch.build(req.site.fort, req.sides[1].groups, req.sides[0].warriors.size())
	var adapted := HybridCampaignAdapter.to_encounter(req, ctx.rules, made.encounter)
	assert(adapted.ok, str(adapted.errors))
	var sim := HybridSim.new(made.map, Nav2D.new(made.map))
	var started := sim.start_encounter(adapted.encounter, HybridSim.ControlMode.MODE_A_TACTICAL, int(req.seed))
	assert(started.ok, str(started.errors))
	return sim


static func play(ctx: SimContext, _s: Dictionary, req: Dictionary, plan: String) -> Dictionary:
	var sim := battle(ctx, req)
	var t0 := Time.get_ticks_usec()
	var t := 0
	while not sim.ended and t < LIMIT * 60:
		if t % 30 == 0: command(sim, plan)
		sim.step()
		t += 1
	var result := HybridCampaignAdapter.to_result(sim, req, ctx.rules)
	var ours := sim.fighters.filter(func(f): return f.warrior_id != "")
	var rom := sim.fighters.filter(func(f): return f.side == "rom")
	var v: Dictionary = result.telemetry.village
	var w: Dictionary = result.telemetry.fort
	var out := {"verdict": str(sim.stats.verdict) if sim.ended else "UNFINISHED", "reason": str(sim.stats.get("reason", "")), "result": result, "company": ours.size(), "dead": ours.filter(func(f): return not f.alive).size(),
		"romans": rom.size(), "rom_dead": rom.filter(func(f): return not f.alive).size(), "hero_kills": sim.hero.kills, "hero": 1.0 if sim.hero.alive else 0.0,
		"lost": v.harm.stores if not v.is_empty() else w.stores, "people": v.harm.people if not v.is_empty() else 0.0, "taken": w.get("taken", 0), "burnt": w.get("burnt", 0),
		"s": sim.sim_time, "ms": (Time.get_ticks_usec() - t0) / 1000.0 / maxf(1.0, sim.sim_time)}
	sim.dispose()
	return out


## One round of orders. `chief`: false when somebody else plays Viriato.
static func command(sim: HybridSim, plan: String, chief := true) -> void:
	var ours: Array = ([sim.hero_squad] if chief and sim.hero.alive else []) + sim.lus_squads
	ours = ours.filter(func(q): return q.alive_count() > 0 and not q.routed)
	if plan == "leave":
		if ours.any(func(q): return q.order != "retreat"): sim.cmd_retreat(ours)
		return
	if sim.place is VillageWatch:
		var v: VillageWatch = sim.place
		if plan == "evacuate" and not v.evacuating: v.toggle_evacuation()
		if plan == "evacuate" and v.people.all(func(p): return p.state in ["out", "gone"]) and not ours.is_empty():
			if ours[0].order != "retreat": sim.cmd_retreat(ours)
			return
		if plan in ["guard", "evacuate"]:
			for q in ours:
				if sim.in_melee(q): continue
				var near := _nearest_rom(sim, v.refuge)
				if near != null and near.centroid().distance_to(v.refuge) < 200.0:
					if q.order != "attack": sim.cmd_attack_nearest([q])
				elif q.order != "defend" or q.centroid().distance_to(v.refuge) > 90.0:
					sim.cmd_move_or_defend([q], v.refuge + Vector2(-50 + 34 * (q.key % 4), 70))
			return
		if plan == "workers":
			var at: HybridSim.Squad = null
			for r in sim.rom_squads:
				if r.routed or r.alive_count() == 0 or v.jobs[r.id].kind == "guard": continue
				if at == null or r.id == v.stores.by or r.centroid().distance_to(sim.hero.pos) < at.centroid().distance_to(sim.hero.pos): at = r
			if at != null:
				for q in ours:
					if not sim.in_melee(q) and (q.order != "attack" or int(sim.sim_time * 2.0) % 6 == 0): sim.cmd_attack_area([q], at.centroid())
				return
	elif sim.place is FortWatch:
		var w: FortWatch = sim.place
		var goal := Vector2.INF
		if plan == "burn":
			if w.progress >= 1.0:
				if ours.any(func(q): return q.order != "retreat"): sim.cmd_retreat(ours)
				return
			goal = w.stores
		elif plan == "storm" and not w.court_taken:
			goal = sim.mission_zone
		if goal != Vector2.INF:
			for q in ours:
				if sim.in_melee(q): continue
				var near := _nearest_rom(sim, q.centroid())
				if near != null and near.centroid().distance_to(q.centroid()) < 130.0:
					if q.order != "attack": sim.cmd_attack_nearest([q])
				elif q.centroid().distance_to(goal) > 34.0 and (q.order == "attack" or q.goal_anchor.distance_to(goal) > 60.0):
					sim.cmd_move_or_defend([q], goal + Vector2(-14 + 10 * (q.key % 4), 0))
			return
	var idle := ours.filter(func(q): return q.order in ["defend", "follow"] and not sim.in_melee(q))
	if not idle.is_empty(): sim.cmd_attack_nearest(idle)


static func _nearest_rom(sim: HybridSim, at: Vector2) -> HybridSim.Squad:
	var best: HybridSim.Squad = null
	for r in sim.rom_squads:
		if r.routed or r.alive_count() == 0: continue
		if best == null or r.centroid().distance_to(at) < best.centroid().distance_to(at): best = r
	return best
