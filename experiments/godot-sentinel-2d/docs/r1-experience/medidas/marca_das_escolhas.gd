extends SceneTree
# R1 audit: does an opening choice leave a mark 20 days later? Same seed, one choice, then rest at a safe distance.
func _init() -> void:
	for scen in ["valley", "region"]:
		var ctx: SimContext = SimContext.micro_valley() if scen == "valley" else SimContext.load_from()
		for seed in [1, 2, 3]:
			var out := []
			for ch in ["nothing", "help", "give10", "buy10", "recruit3", "council", "ask", "beat_patrol"]:
				var s := WorldGen.new_campaign(seed, ctx); var v := "vau"
				s.company.pos = [ctx.region.site_pos(v).x, ctx.region.site_pos(v).y]; s.company.food = 60.0; s.company.silver = 40
				var ok := true
				match ch:
					"help": ok = Commands.help(s, ctx, v).ok
					"give10": ok = Commands.give_food(s, ctx, v, 10).ok
					"buy10": ok = Commands.buy_food(s, ctx, v, 10).ok
					"recruit3": ok = Commands.recruit(s, ctx, v, 3).ok
					"council": ok = Commands.village_service(s, ctx, v, "council").ok
					"ask": ok = Commands.ask(s, ctx, v).ok
					"beat_patrol": Rome.gain(s, ctx, "patrulha"); s.romans.filter(func(p): return p.kind == "patrol")[0].active = false
				for i in 20 * 96:
					if i == 24: s.company.pos = ([1.5, 1.5] if scen == "valley" else [ctx.region.site_pos(v).x - 14.0, ctx.region.site_pos(v).y + 9.0]); s.company.path = []; Commands.rest(s)
					WorldSim.step(s, ctx, 1); s.company.food = maxf(20.0, s.company.food)
					if s.encounter.pending != null and not Encounters.withdraw(s, ctx).ok: Commands.fight(s, ctx, TestTacticalAdapter.new(ctx.rules))
				var w: Dictionary = Settlements.by_id(s, v)
				out.append("%s%s: vau %s t%d f%d food%d | others %s | rome %d | men %d" % [ch, "" if ok else "(NO)", w.posture, w.trust, w.fear, w.food, s.settlements.filter(func(x): return x.id != v).slice(0, 4).map(func(x): return x.posture.left(4) + str(int(x.trust))), s.rome.attention, s.company.warriors.size()])
			for l in out: print("DV %s s%d %s" % [scen, seed, l])
	quit()
