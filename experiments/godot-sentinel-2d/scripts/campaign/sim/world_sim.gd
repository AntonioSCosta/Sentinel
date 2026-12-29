class_name WorldSim
extends RefCounted
## The world's clock. Each tick (rules.tick_hours) runs, in this fixed order: company, Roman parties, forts' watch,
## intel, contact detection; at midnight, weather, settlements, company upkeep and Roman strategy. A pending encounter
## stops time until it is resolved or declined.


## Runs up to `ticks` ticks. Returns how many ran (fewer if an encounter froze the world or the campaign ended).
static func step(state: Dictionary, ctx: SimContext, ticks: int) -> int:
	var dt := float(ctx.rules.tick_hours)
	var ran := 0
	for i in ticks:
		if state.encounter.pending != null or state.over != null or state.get("locations", {}).get("pending") != null:
			break
		var day_before := Clock.day_of(state.hours)
		state.hours = float(state.hours) + dt
		state.ticks = int(state.ticks) + 1
		var before := _positions(state)
		_company(state, ctx, dt)
		if ctx.rules.has("valley"):
			Company.village_care(state, ctx, dt)
		Rome.tick(state, ctx, dt)
		War.tick(state, ctx, dt)
		Outlaws.tick(state, ctx, dt)
		Hunting.tick(state, ctx)
		Atmosphere.tick(state, ctx, dt)
		_fort_watch(state, ctx)
		Vision.update_intel(state, ctx)
		Waylay.tick(state, ctx)
		Exploration.tick(state, ctx)
		Encounters.detect(state, ctx, before)
		if Clock.day_of(state.hours) != day_before:
			_new_day(state, ctx)
		ran += 1
	return ran


## Where everyone stood at the start of the tick, so contact can use the closest approach during it.
static func _positions(state: Dictionary) -> Dictionary:
	var at := {"company": Vision.company_pos(state)}
	for p in state.romans + Outlaws.all(state):
		at[p.id] = Rome.pos_of(p)
	return at


static func _new_day(state: Dictionary, ctx: SimContext) -> void:
	var d := Clock.day_of(state.hours)
	state.weather = {"id": SimRng.weighted(state, ctx.rules.weather).id, "day": d}
	Settlements.day(state, ctx)
	Company.day(state, ctx)
	Rome.day(state, ctx)
	War.day(state, ctx)
	Outlaws.day(state, ctx)
	Exploration.day(state, ctx)
	if state.company.warriors.is_empty():
		War.lost(state, ctx)
		state.over = "defeat"
		Chronicle.add(state, ctx, "company_lost", {})


static func _company(state: Dictionary, ctx: SimContext, dt: float) -> void:
	var c: Dictionary = state.company
	if c.has("making") and float(c.making.until) <= float(state.hours):     # R5E
		c["works"] = c.get("works", {})
		c.works[c.making.kind] = int(c.works.get(c.making.kind, 0)) + 1
		Chronicle.add(state, ctx, "built_" + str(c.making.kind), {})
		c.erase("making")
	var cell_kind := ctx.region.kind_for(Region.cell_of(Vision.company_pos(state)), state.intel.paths)
	var camped := Company.camped(state, ctx)
	Company.tire(state, ctx, dt, not c.path.is_empty() and float(c.busy_until) <= float(state.hours) and not camped, cell_kind)
	if camped or float(c.busy_until) > float(state.hours):
		return
	var target: Variant = c.target
	if target != null and target.has("party"):
		var known: Dictionary = state.intel.known.get(target.party, {})
		var p := Rome.party(state, target.party)
		if known.is_empty() or not p.active:
			c.target = null
		elif c.path.is_empty() or int(state.ticks) % 4 == 0:
			c.path = ctx.region.path(Vision.company_pos(state), Vector2(known.pos[0], known.pos[1]), "lus", state.intel.paths)
	if not c.path.is_empty():
		var here := Vision.company_pos(state)
		var kind := ctx.region.kind_for(Region.cell_of(here), state.intel.paths)
		var weather := 1.0
		for w in ctx.rules.weather:
			if w.id == state.weather.id:
				weather = float(w.speed)
		Rome.walk(ctx, c, dt, Company.speed_kmh(state, ctx, kind) * weather)
	var here := Company.settlement_here(state, ctx, Vision.company_pos(state))
	var at: String = here.get("id", "")
	if at != "" and not Company.mending(state).is_empty():
		Company.rejoin(state, ctx, here)
	if at != c.at:
		c.at = at
		if at != "":
			Chronicle.add(state, ctx, "visit", {"id": at})
			Exploration.talk(state, ctx, here)
	if c.stance == "scout" and c.scout != null:
		var f := Rome.fort(state, c.scout.fort)
		if Vision.company_pos(state).distance_to(ctx.region.site_pos(f.id)) <= float(ctx.rules.company.scout_km):
			c.scout.hours = float(c.scout.hours) + dt
			if float(c.scout.hours) >= float(ctx.rules.company.scout_hours) * (float(ctx.rules.paths.scout.scout_hours) if Company.has_path(ctx, c, "scout") else 1.0):
				_scouted(state, ctx, f)


## Hours of watching a fort reveal its garrison, its stores and its next convoy.
static func _scouted(state: Dictionary, ctx: SimContext, f: Dictionary) -> void:
	_note_fort(state, ctx, f)
	state.company.stance = "march"
	state.company.scout = null
	Chronicle.add(state, ctx, "scouted", {"id": f.id})


## What the company now knows of a fort: after watching it, or after fighting in it.
static func _note_fort(state: Dictionary, ctx: SimContext, f: Dictionary) -> void:
	var eat := Rome.fort_eat(ctx, f)
	var convoy := {}
	for p in state.romans:
		if p.kind == "convoy" and p.to == f.id:
			convoy = {"id": p.id, "goal": p.goal.kind, "men": p.men}
	if not state.intel.has("forts"):
		state.intel.forts = {}
	state.intel.forts[f.id] = {"garrison": f.garrison, "food_days": snappedf(float(f.food) / maxf(0.1, eat), 0.1),
		"convoy": convoy, "h": state.hours}


## Forts watch their surroundings like patrols do.
static func _fort_watch(state: Dictionary, ctx: SimContext) -> void:
	for f in state.forts:
		var at := ctx.region.site_pos(f.id)
		if Vision.sees_company(state, ctx, at, float(ctx.rules.forts.sight_km)):
			var last: Variant = state.rome.last_sighting
			var h := float(state.hours)
			if last == null or h - float(last.h) >= float(ctx.rules.rome.sighting_gap_hours):
				Rome.sighting_gain(state, ctx)
				Chronicle.add(state, ctx, "spotted", {"by": f.id})
			var cp := Vision.company_pos(state)
			state.rome.last_sighting = {"pos": [cp.x, cp.y], "h": h}
