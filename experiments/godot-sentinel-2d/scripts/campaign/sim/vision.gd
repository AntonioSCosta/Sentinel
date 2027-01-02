class_name Vision
extends RefCounted
## Who sees what. Sight comes from the observer (base, hills bonus, weather, night); cover of the target's cell shortens
## the distance at which it is seen. The company's knowledge of Roman parties lives in state.intel (last seen).


static func _conditions(state: Dictionary, ctx: SimContext) -> float:
	var m := 1.0
	for w in ctx.rules.weather:
		if w.id == state.weather.id:
			m *= float(w.sight)
	if Clock.is_night(ctx, state.hours):
		m *= float(ctx.rules.night.sight)
	return m


## Effective cover of a position (terrain, plus the company's own fieldcraft when it is the target).
static func cover_at(state: Dictionary, ctx: SimContext, p: Vector2, is_company: bool) -> float:
	var cover := float(ctx.region.terrain_at(p).cover)
	if is_company:
		var c: Dictionary = state.company
		if c.stance == "ambush":
			cover += float(ctx.rules.company.ambush_cover_bonus)
		if Company.has_trait(ctx, c, "calado"):
			cover += float(ctx.rules.traits.calado.cover_bonus)
	return clampf(cover, 0.0, 0.9)


static func company_sight(state: Dictionary, ctx: SimContext) -> float:
	var p := company_pos(state)
	return (Company.sight_km(state, ctx) + float(ctx.region.terrain_at(p).sight)) * _conditions(state, ctx)


static func company_pos(state: Dictionary) -> Vector2:
	return Vector2(state.company.pos[0], state.company.pos[1])


## Does the company see a point (a party standing there)?
static func company_sees(state: Dictionary, ctx: SimContext, p: Vector2) -> bool:
	var reach := company_sight(state, ctx) * (1.0 - cover_at(state, ctx, p, false))
	return company_pos(state).distance_to(p) <= maxf(1.0, reach)


## Does an observer with base sight `km` at `from` see the company?
static func sees_company(state: Dictionary, ctx: SimContext, from: Vector2, km: float) -> bool:
	return from.distance_to(company_pos(state)) <= detection_reach(state, ctx, from, km)


## Same omnidirectional threshold for observation and map telegraphing.
static func detection_reach(state: Dictionary, ctx: SimContext, from: Vector2, km: float) -> float:
	var p := company_pos(state)
	if War.sheltered(state, ctx):
		return 0.0
	var reach := (km + float(ctx.region.terrain_at(from).sight)) * _conditions(state, ctx) * (1.0 - cover_at(state, ctx, p, true))
	return maxf(0.5, reach)


## Updates what the player knows: explored cells, Roman parties in sight, and news from friendly villages.
static func update_intel(state: Dictionary, ctx: SimContext) -> void:
	var intel: Dictionary = state.intel
	var p := company_pos(state)
	var r := company_sight(state, ctx)
	var explored: String = intel.explored
	var w := ctx.region.width
	for y in range(maxi(0, floori(p.y - r)), mini(ctx.region.height, ceili(p.y + r) + 1)):
		for x in range(maxi(0, floori(p.x - r)), mini(w, ceili(p.x + r) + 1)):
			if p.distance_to(Vector2(x + 0.5, y + 0.5)) <= r:
				var i := y * w + x
				if explored[i] == "0":
					explored = explored.substr(0, i) + "1" + explored.substr(i + 1)
	intel.explored = explored
	for party in state.romans + Outlaws.all(state):
		if not party.active:
			continue
		var pp := Vector2(party.pos[0], party.pos[1])
		var how := ""
		if company_sees(state, ctx, pp):
			how = "seen"
		else:
			how = _village_news(state, ctx, pp)
		if how != "":
			var known: Dictionary = intel.known.get(party.id, {})
			if known.is_empty() or float(known.h) < float(state.hours) - 6.0:
				Chronicle.add(state, ctx, "sighted", {"id": party.id, "kind": party.kind, "how": how})
			var watched: bool = how == "seen" and known.get("how", "") == "seen" and float(state.hours) - float(known.h) <= float(ctx.rules.tick_hours) * 1.5
			intel.known[party.id] = {"pos": [pp.x, pp.y], "h": state.hours, "kind": party.kind, "men": party.men, "how": how,
				"since": known.get("since", known.h) if watched else state.hours,     # R5E: how long it has been in our own sight
				"goal": party.goal.kind, "manifest": party.get("manifest", ""), "loaded": _loaded(party),
				"supply": Rome.supply_read(state, ctx, party) if not Outlaws.is_band(party) else {}}   # V0.9d: qualitative, never the stores themselves
			var gone := pp - Vector2(known.pos[0], known.pos[1]) if watched else Vector2.ZERO
			if gone.length() > 0.01:     # R6A.1: which way it is walking, once it has been watched
				intel.known[party.id]["dir"] = [snappedf(gone.normalized().x, 0.01), snappedf(gone.normalized().y, 0.01)]
			elif known.has("dir") and float(state.hours) - float(known.h) < 12.0:
				intel.known[party.id]["dir"] = known.dir


## Whether a party is carrying goods worth taking (a loaded convoy or tribute collectors on their way back).
static func _loaded(party: Dictionary) -> bool:
	var cargo: Dictionary = party.get("cargo", {})
	return float(cargo.get("food", 0)) + float(cargo.get("silver", 0)) > 0.0


## Friendly villages report Roman parties near them (NEWS_RULE: committed and friendly villages always tell).
static func _village_news(state: Dictionary, ctx: SimContext, pp: Vector2) -> String:
	for s in state.settlements:
		var rule: Variant = ctx.campaign.news_rule.get(s.posture)
		if rule == null or float(rule.chance) < 1.0 or s.situation == "burnt":
			continue
		var reach := float(ctx.rules.villages.sight_km) + float(Settlements.profile(ctx, s.id).get("news_km", 0.0))
		if s.id == "vau" and War.sworn(state, "vau"):
			reach += float(ctx.rules.war.vau_news_km)
		if ctx.region.site_pos(s.id).distance_to(pp) <= reach:
			return "news:" + s.id
	var seen := Warbands.sees(state, ctx, pp)     # R9-A: allied men on the road send word
	return "news:" + seen if seen != "" else ""
