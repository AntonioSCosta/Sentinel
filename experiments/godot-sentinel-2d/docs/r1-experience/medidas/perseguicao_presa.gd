extends SceneTree
# R1 audit: why do contacts stop? Follow patrols and company day by day.
func _init() -> void:
	var ctx := SimContext.micro_valley()
	for seed in [3, 4]:
		var s := WorldGen.new_campaign(seed, ctx); var leg := 0; var r := ["ribeira", "vau", "penedo"]; var fights := 0
		for d in 24:
			var goals := {}; var near := 99.0; var moved := {}; var stance := {}
			for i in 96:
				s.company.food = 40.0; s.company.fatigue = 0.0
				if s.encounter.pending != null: Commands.fight(s, ctx, TestTacticalAdapter.new(ctx.rules)); fights += 1
				if s.company.path.is_empty(): leg += 1; Commands.move_to(s, ctx, ctx.region.site_pos(r[leg % 3]))
				WorldSim.step(s, ctx, 1)
				stance[s.company.stance] = int(stance.get(s.company.stance, 0)) + 1
				for p in s.romans:
					if p.active and p.kind == "patrol":
						goals[p.id + ":" + str(p.goal.kind)] = int(goals.get(p.id + ":" + str(p.goal.kind), 0)) + 1
						near = minf(near, Rome.pos_of(p).distance_to(Vision.company_pos(s))); moved[p.id] = [snappedf(p.pos[0], 0.1), snappedf(p.pos[1], 0.1), p.men]
			if d in [2, 5, 9, 12, 16, 20, 23]: print("ST s%d d%d fights%d near %.1f co %s men%d fit%d cooldown %s goals %s at %s known %s" % [seed, d + 1, fights, near, stance, s.company.warriors.size(), s.company.warriors.filter(func(w): return Company.is_fit(ctx, w)).size(), s.encounter.get("cooldown_until", s.encounter.keys()), goals, moved, s.intel.known.keys()])
	quit()
