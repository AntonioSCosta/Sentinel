class_name WorldGen
extends RefCounted
## A new campaign: the authored region populated from the rules, with the seed choosing names, traits and small
## variations. Same seed, same world.

const START_HOUR := 8.0


static func new_campaign(seed: int, ctx: SimContext) -> Dictionary:
	var state := {
		"seed": seed, "rng": seed & SimRng.M32, "revision": 0, "hours": START_HOUR, "ticks": 0,
		"weather": {"id": "clear", "day": 0},
		"company": {}, "settlements": [], "forts": [], "romans": [],
		"rome": {"attention": 10.0, "last_sighting": null, "last_punish_day": -99, "tribute_day": {}, "praetor_next_day": 0},
		"intel": {"known": {}, "explored": "0".repeat(ctx.region.width * ctx.region.height)},
		"encounter": {"pending": null, "next_id": 1, "receipts": {}, "cooldowns": {}},
		"chronicle": [], "over": null,
	}
	if ctx.scenario != "r2h":
		state.scenario = ctx.scenario
	if ctx.rules.has("war"):
		state.hours = float(ctx.rules.war.start_day) * 24.0 + START_HOUR
	_settlements(state, ctx)
	_company(state, ctx)
	_rome(state, ctx)
	Exploration.init(state, ctx)
	Locations.init(state)
	Outlaws.init(state, ctx)
	Trade.init(state, ctx)
	Hunting.read_signs(state, ctx)
	Vision.update_intel(state, ctx)
	Exploration.tick(state, ctx)
	Chronicle.add(state, ctx, "campaign_start", {"seed": seed})
	if ctx.rules.has("war"):
		War.init(state, ctx)
		Resistance.init(state, ctx)
		state.chronicle[-1].code = "war_start"
	return state


static func _settlements(state: Dictionary, ctx: SimContext) -> void:
	var ids := []
	for id in ctx.region.sites:
		if ctx.region.sites[id].kind in ["village", "castro"]:
			ids.append(id)
	ids.sort()
	for id in ids:
		state.settlements.append(settlement(ctx, id))


## A settlement as a new campaign starts it (also used by the save migration for settlements an old world lacked).
static func settlement(ctx: SimContext, id: String) -> Dictionary:
	var ident := Settlements.identity_of(ctx, id)
	var s := {
		"id": id, "kind": ctx.region.sites[id].kind, "families": int(ident.families),
		"food": float(ident.families) * float(ctx.campaign.start_food) + float(ident.families),
		"away": 0, "trust": float(ident.trust), "fear": float(ident.fear), "posture": "", "hungry": false,
		"situation": "free", "until": 0, "motives": [], "helped_day": -99, "raid": null,
		"volunteers": 0, "volunteer_day": -99,
	}
	s.posture = Settlements.posture_for(ctx, Settlements.margin(ctx, s))
	return s


static func _company(state: Dictionary, ctx: SimContext) -> void:
	var cr: Dictionary = ctx.rules.company
	var start: Vector2 = ctx.region.company_start
	state.company = {
		"pos": [start.x, start.y], "path": [], "target": null, "stance": "rest",
		"food": float(ctx.campaign.start.food), "silver": int(cr.start_silver), "fame": float(ctx.campaign.start.fame),
		"items": [], "warriors": [], "fallen": [], "next_warrior": 0, "next_item": 1, "scout": null, "busy_until": 0.0, "at": "",
		"fatigue": 0.0,
	}
	var viriato := Company.make_warrior(state, ctx, "chefe", "", "Viriato")
	viriato.trait = "valente"
	viriato.morale = 80.0
	viriato.xp = 80
	var origins := []
	for s in state.settlements:
		origins.append(s.id)
	var n := 0
	for arch in ctx.rules.start_archetypes:
		var w := Company.make_warrior(state, ctx, arch, SimRng.pick(state, origins))
		w.xp = SimRng.int_in(state, 0, 30)
		if cr.get("bands", "") != "weapon":
			w.group = 1 + (n % int(cr.max_groups))
		w.loyalty = float(ctx.rules.loyalty.band)   # they followed him before the war began
		n += 1
	for s in state.settlements:
		s.away = state.company.warriors.filter(func(w): return w.origin == s.id).size()
	for kind in cr.start_items:
		Company.add_item(state, kind)


## Fort ids in the order world_rules.forts lists them (V2 forts first, so V2 seeds keep their order of play).
static func forts(ctx: SimContext) -> Array:
	var ids := []
	for id in ctx.rules.forts:
		if ctx.rules.forts[id] is Dictionary and ctx.region.sites.has(id):
			ids.append(id)
	return ids


static func _rome(state: Dictionary, ctx: SimContext) -> void:
	for id in forts(ctx):
		var f: Dictionary = ctx.rules.forts[id]
		state.forts.append({"id": id, "garrison": int(f.garrison), "food": float(f.food), "convoy_due": false})
	for spec in ctx.rules.patrols:
		var at := ctx.region.site_pos(spec.home)
		var p := {"id": spec.id, "kind": "patrol", "home": spec.home, "men": int(spec.men), "pos": [at.x, at.y], "path": [],
			"dest": null, "active": true, "route": spec.route, "wp": SimRng.int_in(state, 0, 2), "goal": {"kind": "route"}}
		state.romans.append(p)
	for spec in ctx.rules.convoys:
		var p := {"id": spec.id, "kind": "convoy", "home": "depot", "to": spec.to, "men": 0, "pos": [0.0, 0.0], "path": [],
			"dest": null, "active": true, "cargo": {}, "goal": {"kind": "idle"}}
		state.romans.append(p)
		Rome.load_convoy(state, ctx, p)
		Rome.fort(state, spec.to).convoy_due = true
	# The first convoy is already on the road when the campaign starts: there is something to find.
	var first := Rome.party(state, "convoy_1")
	first.goal.until = state.hours
	var pr: Dictionary = ctx.rules.praetor
	var hp := ctx.region.site_pos(pr.home)
	state.romans.append({"id": pr.id, "kind": "praetor", "home": pr.home, "men": int(pr.men), "pos": [hp.x, hp.y],
		"path": [], "dest": null, "active": false, "goal": {"kind": "idle"}})
