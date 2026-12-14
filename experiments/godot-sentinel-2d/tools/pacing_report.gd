extends SceneTree
## Campaign pacing measurement (P5). Plays fixed seeds for N days with two scripted players and prints what a player
## would feel (idle rests; careful roams but only takes convoys and defends villages; roamer fights whatever it can beat): travel times, food runway, how often something happens, the longest quiet stretch, recruitment,
## Roman pressure and losses. Scripted players are crude: the numbers show tendencies, not fun.
## Run: godot --headless --path . --script res://tools/pacing_report.gd -- --days=30 --seeds=8

const QUIET_CODES := ["sighted", "visit", "promoted", "encounter_closed", "posture"]

var ctx: SimContext


func _init() -> void:
	ctx = SimContext.load_from()
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	var days := int(args.get("days", "30"))
	var seeds := int(args.get("seeds", "8"))
	_travel_table()
	for policy in ["idle", "careful", "roamer"]:
		var rows := []
		for sd in seeds:
			rows.append(_play(sd + 1, days, policy))
		_summary(policy, rows, days)
	quit()


func _travel_table() -> void:
	var c := WorldGen.new_campaign(1, ctx)
	var speed := Company.speed_kmh(c, ctx, "plain")
	var pairs := [["company_start", "vau"], ["vau", "ribeira"], ["ribeira", "souto"], ["souto", "penedo"], ["vau", "penedo"],
		["vau", "fort_aquae"], ["depot", "fort_aquae"], ["fort_aquae", "fort_alta"]]
	print("== Travel (company, clear day, hours) ==")
	for p in pairs:
		var a: Vector2 = ctx.region.site_pos(p[0]) if p[0] != "company_start" else Vector2(ctx.region.company_start[0] + 0.5, ctx.region.company_start[1] + 0.5)
		var path := ctx.region.path(a, ctx.region.site_pos(p[1]), "lus")
		var h := 0.0
		var prev := a
		for q in path:
			var v := Vector2(q[0], q[1])
			h += prev.distance_to(v) / Company.speed_kmh(c, ctx, ctx.region.kind_at(Region.cell_of(prev.lerp(v, 0.5))))
			prev = v
		print("  %-14s → %-10s %5.1f h" % [p[0], p[1], h])
	print("  base speed %.1f km/h; food per day for 13 men: %.2f" % [speed, Company.food_per_day(c, ctx, "plain")])


func _play(seed: int, days: int, policy: String) -> Dictionary:
	var s := WorldGen.new_campaign(seed, ctx)
	var provider := TestTacticalAdapter.new(ctx.rules)
	var m := {"enc": 0, "won": 0, "withdrawn": 0, "recruits": 0, "dead": 0, "deserted": 0, "raids": 0, "threats": 0,
		"hungry_days": 0, "max_gap": 0.0, "gaps_over_24": 0, "band_max": "rotina", "praetor": false, "food_end": 0.0,
		"men_end": 0, "events": 0, "food_out_day": -1, "kinds": {}, "codes": {}, "praetor_days": 0.0, "castigo_days": 0.0}
	var last_event := float(s.hours)
	var seen_h := float(s.hours) - 1.0   # the chronicle is capped, so read it by time, not by index
	var route := ["vau", "ribeira", "souto", "penedo"]
	var leg := 0
	if policy == "idle":
		Commands.rest(s)
	var end := float(s.hours) + days * 24.0
	while float(s.hours) < end and s.over == null:
		if policy != "idle" and s.encounter.pending == null:
			leg = _roam(s, route, leg, m)
		WorldSim.step(s, ctx, 4)
		if s.encounter.pending != null:
			m.enc += 1
			var req: Dictionary = s.encounter.pending
			var k := "%s/%s/%s/%s" % [req.encounter_type, req.initiative, req.sides[1].source.id, Rome.party(s, req.sides[1].source.id).goal.kind]
			m.kinds[k] = int(m.kinds.get(k, 0)) + 1
			var ours := int(req.sides[0].at_start)
			var theirs := int(req.sides[1].at_start)
			var wants: bool = ours >= theirs if policy == "roamer" else (req.encounter_type != "campo-aberto" and ours >= theirs)
			if wants or not req.conditions.withdrawal_allowed:
				var r := Commands.fight(s, ctx, provider)
				if r.ok and r.result.outcome == "vitoria":
					m.won += 1
			elif not Encounters.withdraw(s, ctx).ok:
				Commands.fight(s, ctx, provider)
			else:
				m.withdrawn += 1
		for e in Chronicle.since(s, seen_h):
			m.codes[e.code] = int(m.codes.get(e.code, 0)) + 1
			match e.code:
				"deserted": m.deserted += 1
				"raid_done": m.raids += 1
				"threat": m.threats += 1
				"company_hungry":
					m.hungry_days += 1
					if m.food_out_day < 0:
						m.food_out_day = Clock.day_of(e.h)
				"praetor_out": m.praetor = true
			if not (e.code in QUIET_CODES):
				m.events += 1
				var gap := float(e.h) - last_event
				m.max_gap = maxf(m.max_gap, gap)
				if gap > 24.0:
					m.gaps_over_24 += 1
				last_event = float(e.h)
		seen_h = float(s.hours)
		var band := Rome.band(ctx, float(s.rome.attention))
		if Rome.party(s, "praetor").active:
			m.praetor_days += 1.0 / 24.0
		if band in ["castigo", "pretor"]:
			m.castigo_days += 1.0 / 24.0
		if ["rotina", "vigilancia", "castigo", "pretor"].find(band) > ["rotina", "vigilancia", "castigo", "pretor"].find(m.band_max):
			m.band_max = band
	m.recruits = int(s.company.next_warrior) - 13
	m.dead = s.company.fallen.size()
	m.food_end = float(s.company.food)
	m.men_end = s.company.warriors.size()
	m.max_gap = maxf(m.max_gap, float(s.hours) - last_event)
	return m


## Visits villages in turn; buys food for a week and recruits when there.
func _roam(s: Dictionary, route: Array, leg: int, m: Dictionary) -> int:
	var c: Dictionary = s.company
	if not c.path.is_empty() or c.target != null or float(c.busy_until) > float(s.hours):
		return leg
	var here := Company.settlement_here(s, ctx, Vision.company_pos(s))
	if not here.is_empty():
		var need := Company.food_per_day(s, ctx, "plain") * 7.0 - float(c.food)
		if need > 0:
			Commands.buy_food(s, ctx, here.id, ceili(need))
		Commands.recruit(s, ctx, here.id, 2)
		leg = (leg + 1) % route.size()
	Commands.move_to(s, ctx, ctx.region.site_pos(route[leg]))
	return leg


func _summary(policy: String, rows: Array, days: int) -> void:
	print("\n== Policy: %s (%d seeds × %d days) ==" % [policy, rows.size(), days])
	var keys := ["enc", "won", "withdrawn", "recruits", "dead", "deserted", "threats", "raids", "hungry_days", "food_out_day",
		"events", "max_gap", "gaps_over_24", "men_end", "food_end", "praetor_days", "castigo_days"]
	for k in keys:
		var vals := rows.map(func(r): return float(r[k]))
		var lo: float = vals.min()
		var hi: float = vals.max()
		var mean: float = vals.reduce(func(a, b): return a + b, 0.0) / vals.size()
		print("  %-13s mean %6.1f   min %6.1f   max %6.1f" % [k, mean, lo, hi])
	print("  band_max      ", rows.map(func(r): return r.band_max))
	var kinds := {}
	for r in rows:
		for k in r.kinds:
			kinds[k] = int(kinds.get(k, 0)) + int(r.kinds[k])
	var ks := kinds.keys()
	ks.sort_custom(func(a, b): return kinds[a] > kinds[b])
	for k in ks.slice(0, 8):
		print("  enc kind  %-48s %d" % [k, kinds[k]])
	var codes := {}
	for r in rows:
		for k in r.codes:
			codes[k] = int(codes.get(k, 0)) + int(r.codes[k])
	var cs := codes.keys()
	cs.sort_custom(func(a, b): return codes[a] > codes[b])
	print("  chronicle /seed ", ", ".join(cs.slice(0, 18).map(func(k): return "%s %.1f" % [k, codes[k] / float(rows.size())])))
	print("  praetor out   ", rows.filter(func(r): return r.praetor).size(), "/", rows.size())
