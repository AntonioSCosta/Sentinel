extends RefCounted
## V0.9d test and balance bench for Roman logistics. Runs the real campaign world (WorldSim) with the praetor kept in
## the field (Rome's attention held at the praetor band, as a company that keeps the valley alarmed would) and applies
## the company's logistic attacks through the same calls Encounters.apply makes: Rome.supplies_burnt for a night raid
## on the camp, Rome.convoy_lost for a captured convoy. The tactical battles themselves are abstracted (always won,
## all stores burnt), so the numbers measure the strategic layer only.


## Where rumours put the company (30-60 km from the praetor's fort); the company itself stays far away.
const RUMOURS := [[120.5, 180.5], [100.5, 200.5], [130.5, 160.5], [165.5, 170.5]]


## Food anywhere in Rome's hands: depot, forts, cargoes on the road, the column's stores.
static func roman_food(state: Dictionary) -> float:
	var total := float(state.rome.get("depot_food", 0.0))
	for f in state.forts:
		total += float(f.food)
	for p in state.romans:
		total += float(p.get("cargo", {}).get("food", 0.0)) + float(p.get("supply", {}).get("food", 0.0))
	return total


static func ledger(state: Dictionary, key: String) -> float:
	return float(state.rome.get("ledger", {}).get(key, 0.0))


static func new_world(seed: int) -> Dictionary:
	var ctx := SimContext.load_from()
	var state := WorldGen.new_campaign(seed, ctx)
	return {"state": state, "ctx": ctx}


## plan: {raid_every (days, 0 = never), intercept (praetor's supply convoys), intercept_all (every loaded convoy),
## attack_from, attack_until (days)}. Returns the metrics of the run.
static func run(state: Dictionary, ctx: SimContext, days: int, plan: Dictionary = {}) -> Dictionary:
	var m := {"days": days, "active_days": 0, "sorties": 0, "raids": 0, "burnt": 0.0, "intercepts": 0, "seized": 0.0,
		"recovery_days": -1, "ms_per_day": 0.0, "hunt_days": 0.0}
	var pr := Rome.party(state, ctx.rules.praetor.id)
	var start_day := Clock.day_of(state.hours)
	var until := int(plan.get("attack_until", 1 << 30))
	var t0 := Time.get_ticks_usec()
	var was_active := false
	var last_raid := -999
	for i in days * int(24.0 / float(ctx.rules.tick_hours)):
		var d := Clock.day_of(state.hours) - start_day
		state.rome.attention = maxf(float(state.rome.attention), 90.0)
		if i % 192 == 0:   # every two days a rumour of the company somewhere in the hills sends the column hunting
			var at: Array = RUMOURS[(i / 192) % RUMOURS.size()]
			state.rome.last_sighting = {"pos": at.duplicate(), "h": state.hours}
		_keep_company(state, ctx)
		var attacking := d >= int(plan.get("attack_from", 0)) and d < until
		var every := int(plan.get("raid_every", 0))
		if attacking and every > 0 and d - last_raid >= every and pr.active and pr.goal.kind == "camp":
			var stores := Rome.camp_stores(ctx, pr)
			if stores > 0:
				m.burnt += Rome.supplies_burnt(state, ctx, pr, float(stores))
				m.raids += 1
				last_raid = d
		if attacking and (plan.get("intercept", false) or plan.get("intercept_all", false)):
			for cv in state.romans:
				if cv.kind == "convoy" and cv.goal.kind == "travel" and Vision._loaded(cv) \
						and (plan.get("intercept_all", false) or str(cv.get("for", "")) == pr.id) \
						and Rome.pos_of(cv).distance_to(ctx.region.site_pos("depot")) > 4.0:
					m.seized += float(cv.cargo.food)
					m.intercepts += 1
					Rome.convoy_lost(state, ctx, cv)   # as Encounters.apply on a captured cargo
					if str(cv.get("for", "")) == "":
						Rome.fort(state, cv.to).convoy_due = false
					cv.cargo = {"food": 0, "silver": 0, "items": []}
					Rome.set_goal(cv, {"kind": "back"})
		WorldSim.step(state, ctx, 1)
		if state.encounter.pending != null:
			_close_contact(state, ctx)
		var cur: Dictionary = pr.goal.resume if pr.goal.kind == "camp" else pr.goal
		if pr.active and cur.kind in ["hunt", "pursue", "investigate"]:
			m.hunt_days += float(ctx.rules.tick_hours) / 24.0   # time spent actually hunting the company
		if pr.active and not was_active:
			m.sorties += 1
		was_active = pr.active
		if Clock.day_of(state.hours) != d + start_day:   # a day ended
			if pr.active:
				m.active_days += 1
			if int(m.recovery_days) < 0 and d >= until and pr.active and pr.goal.kind in ["hunt", "camp"] \
					and Rome.autonomy(ctx, pr) >= float(ctx.rules.logistics.low_days):
				m.recovery_days = d - until
	m.ms_per_day = float(Time.get_ticks_usec() - t0) / 1000.0 / float(days)
	for k in ["province", "taken", "convoyed", "delivered", "eaten", "column_eaten", "lost", "convoys", "breakoffs"]:
		m[k] = ledger(state, k)
	var food := 0.0
	var fear := 0.0
	for v in state.settlements:
		food += float(v.food)
		fear += float(v.fear)
	m.villages_food = food
	m.villages_fear = fear / maxf(1.0, float(state.settlements.size()))
	return m


## The company lies low far from the roads (fed and rested) so the bench measures Rome, not skirmishes.
static func _keep_company(state: Dictionary, ctx: SimContext) -> void:
	state.company.food = maxf(float(state.company.food), 50.0)
	state.company.path = []


## Any contact is declined (or, when Rome forces the fight, closed as a withdrawal) so the world runs on.
static func _close_contact(state: Dictionary, ctx: SimContext) -> void:
	if not Encounters.withdraw(state, ctx).ok:
		Encounters._close(state, ctx, state.encounter.pending, {"outcome": "withdrawn", "provider": null, "consequences": []})
