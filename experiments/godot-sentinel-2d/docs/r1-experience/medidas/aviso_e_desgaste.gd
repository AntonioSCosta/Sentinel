extends SceneTree
# R1 audit: warning time before a raid, and how lasting a win over Rome is.
func _init() -> void:
	for scen in ["valley", "region"]:
		var ctx: SimContext = SimContext.micro_valley() if scen == "valley" else SimContext.load_from()
		var leads := []; var kinds := {}; var n := 0; var pursued := 0
		for seed in [1, 2, 3, 4]:
			var s := WorldGen.new_campaign(seed, ctx)
			Commands.rest(s)
			var open := {}; var seen := float(s.hours) - 1.0
			for i in 30 * 96:
				WorldSim.step(s, ctx, 1)
				s.company.food = 40.0
				if s.encounter.pending != null and not Encounters.withdraw(s, ctx).ok: Commands.fight(s, ctx, TestTacticalAdapter.new(ctx.rules))
				for e in Chronicle.since(s, seen):
					var id := str(e.get("p", e.get("params", e)).get("id", ""))
					if e.code == "threat" and not open.has(id): open[id] = float(e.h)
					if e.code == "raid_done":
						n += 1
						kinds[str(e.get("p", e.get("params", e)).get("kind", ""))] = int(kinds.get(str(e.get("p", e.get("params", e)).get("kind", "")), 0)) + 1
						leads.append(float(e.h) - open[id] if open.has(id) else 0.0); open.erase(id)
				seen = float(s.hours)
		leads.sort()
		var h: float = ctx.rules.speeds_hours_per_second[2]
		if n: print("WARN %s raids %d kinds %s lead h median %.2f p10 %.2f max %.2f = %.0f s at normal; without a warning %d" % [scen, n, kinds, leads[n / 2], leads[n / 10], leads[-1], leads[n / 2] / h, leads.count(0.0)])
		# destroy every patrol on day 1 and never fight again: how long is Rome weaker?
		var a := WorldGen.new_campaign(5, ctx); var b := WorldGen.new_campaign(5, ctx)
		for x in [a, b]: Commands.rest(x)
		for p in b.romans:
			if p.kind == "patrol": p.active = false; p.men = 0
		for d in 16:
			for x in [a, b]:
				for i in 96:
					WorldSim.step(x, ctx, 1); x.company.food = 40.0
					if x.encounter.pending != null and not Encounters.withdraw(x, ctx).ok: Commands.fight(x, ctx, TestTacticalAdapter.new(ctx.rules))
			var f := func(x): return [x.romans.filter(func(p): return p.active and p.kind == "patrol").size(), x.forts.map(func(q): return int(q.garrison))]
			if d in [0, 3, 5, 7, 11, 15]: print("HEAL %s day+%d untouched %s | all patrols destroyed %s" % [scen, d + 1, f.call(a), f.call(b)])
	quit()
