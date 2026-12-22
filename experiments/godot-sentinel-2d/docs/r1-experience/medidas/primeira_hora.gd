extends SceneTree
# R1 audit, throwaway: the first real hour on the map, in real seconds of map time at a fixed speed key.
const MARKS := [5, 15, 30, 60]
var ctx: SimContext
func _init() -> void:
	for scen in ["valley", "region"]:
		ctx = SimContext.micro_valley() if scen == "valley" else SimContext.load_from()
		for pol in ["idle", "tour", "hunter"]:
			for key in [2, 3, 4]:
				for seed in [1, 2, 3]:
					play(scen, pol, key, seed)
	quit()
func play(scen: String, pol: String, key: int, seed: int) -> void:
	var s := WorldGen.new_campaign(seed, ctx)
	var prov := TestTacticalAdapter.new(ctx.rules)
	var hps: float = ctx.rules.speeds_hours_per_second[key]
	var sec := 0.0; var orders := 0; var market := 0; var fights := 0; var refused := 0; var search := 0
	var last_touch := 0.0; var longest := 0.0; var gaps := []; var seen_codes := {}; var evs := 0
	var seen_h := float(s.hours) - 1.0; var mark := 0; var leg := 0; var moving := 0.0; var line := []; var nov := {}
	var route := ["vau", "ribeira", "penedo", "oxthraca"] if scen == "valley" else ["vau", "ribeira", "souto", "penedo", "oxthraca", "fonte"]
	if pol == "idle": Commands.rest(s)
	while mark < 4 and s.over == null:
		var c: Dictionary = s.company
		var touched := false
		if s.encounter.pending != null:
			touched = true
			var rq: Dictionary = s.encounter.pending
			var ok: bool = int(rq.sides[0].at_start) * (1.0 if pol == "hunter" else 0.8) >= int(rq.sides[1].at_start)
			if ok or not Encounters.withdraw(s, ctx).ok:
				Commands.fight(s, ctx, prov); fights += 1
			else: refused += 1
		elif pol != "idle" and c.path.is_empty() and c.target == null and float(c.busy_until) <= float(s.hours):
			if c.stance == "rest" and float(c.get("fatigue", 0)) > 20.0: pass
			elif float(c.get("fatigue", 0)) > 60.0: Commands.rest(s); touched = true
			else:
				var here := Company.settlement_here(s, ctx, Vision.company_pos(s))
				if not here.is_empty():
					if Commands.buy_food(s, ctx, here.id, 5).ok: market += 1
					if Commands.recruit(s, ctx, here.id, 3).ok: market += 1
				var prey := ""
				if pol == "hunter":
					for id in s.intel.known:
						var k: Dictionary = s.intel.known[id]
						if float(s.hours) - float(k.h) < 1.0 and Rome.party(s, id).get("kind", "") != "praetor": prey = id
				if prey != "" and Commands.follow(s, ctx, prey).ok: pass
				else:
					if Locations.why_not(s, ctx, route[leg]) == "" and Vision.company_pos(s).distance_to(ctx.region.site_pos(route[leg])) <= 1.0:
						if Commands.investigate(s, ctx, route[leg], AbstractLocationResolver.new()).ok: search += 1
					leg = (leg + 1) % route.size()
					Commands.move_to(s, ctx, ctx.region.site_pos(route[leg]))
				touched = true
		if touched:
			orders += 1; gaps.append(sec - last_touch); longest = maxf(longest, sec - last_touch); last_touch = sec
		WorldSim.step(s, ctx, 1)
		sec += float(ctx.rules.tick_hours) / hps
		if not s.company.path.is_empty(): moving += float(ctx.rules.tick_hours) / hps
		for e in Chronicle.since(s, seen_h):
			evs += 1
			if not nov.has(e.code): nov[e.code] = snappedf(sec / 60.0, 0.1)
		seen_h = float(s.hours)
		if sec >= MARKS[mark] * 60.0:
			line.append("%dm day%d ord%d mkt%d srch%d fgt%d ref%d ev%d new%d men%d rome%d" % [MARKS[mark], Clock.day_of(s.hours) - 0, orders, market, search, fights, refused, evs, nov.size(), s.company.warriors.size(), int(s.rome.attention)])
			mark += 1
	gaps.sort()
	print("HR %s %s key%d s%d | " % [scen, pol, key, seed], " | ".join(line), " || medgap %.0fs p90 %.0fs max %.0fs marching %d%% over=%s end=%.0fs" % [gaps[gaps.size() / 2] if gaps.size() else -1.0, gaps[int(gaps.size() * .9)] if gaps.size() else -1.0, maxf(longest, sec - last_touch), int(100 * moving / sec), s.over, sec])
	if seed == 1 and key == 2: print("  first ", nov)
