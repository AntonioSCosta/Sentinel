class_name Spoils
extends RefCounted
## R4: what a battle leaves behind. `report` keeps the last battle's consequences for the player to read; `pot`
## (company.spoils) remembers what it brought in until the player divides it, once, between the men who fought, the
## company's stores and one village. The gains themselves enter the stores when the battle closes, so nothing is ever
## created or held twice: dividing only gives some of them away. The pot is emptied by the division, which is what makes a
## second one impossible, before or after a save.


static func pot(state: Dictionary) -> Dictionary:
	return state.company.get("spoils", {})


## Called once by Encounters.apply. `gain`: {food, silver, items: [item ids]}; `men`: ids of those who fought and live.
static func add(state: Dictionary, encounter_id: String, gain: Dictionary, men: Array) -> void:
	if float(gain.food) <= 0.0 and int(gain.silver) <= 0 and gain.items.is_empty():
		return
	var p := pot(state)
	if p.is_empty():   # a second battle before the division adds to the same pot, and to the same wait
		p = {"encounters": [], "food": 0.0, "silver": 0, "items": [], "men": [], "day": Clock.day_of(state.hours)}
		state.company["spoils"] = p
	p.encounters.append(encounter_id)
	p.food = float(p.food) + float(gain.food)
	p.silver = int(p.silver) + int(gain.silver)
	p.items.append_array(gain.items)
	for id in men:
		if not p.men.has(id):
			p.men.append(id)


## What of the pot can still be given away: food eaten, silver spent and arms in somebody's hands are gone from it.
static func left(state: Dictionary, ctx: SimContext) -> Dictionary:
	var p := pot(state)
	if p.is_empty():
		return {"food": 0, "silver": 0, "items": []}
	return {"food": mini(floori(float(p.food)), floori(float(state.company.food))), "silver": mini(int(p.silver), int(state.company.silver)),
		"items": Company.spare_items(state, ctx).filter(func(it): return p.items.has(it.id))}


## Whether there is enough to be worth dividing. A single spear goes to the stores and nobody asks; the next haul adds to it.
static func due(state: Dictionary, ctx: SimContext) -> bool:
	if pot(state).is_empty():
		return false
	var l := left(state, ctx)
	return worth(ctx, l.food, l.silver, l.items) >= float(ctx.rules.spoils.notice)


static func worth(ctx: SimContext, food: float, silver: float, items: Array) -> float:
	var r: Dictionary = ctx.rules.spoils
	return silver + food * float(r.food_worth) + items.reduce(func(a, it): return a + float(ctx.rules.items[it.kind].value) * float(r.item_factor), 0.0)


## The men who fought for it and are still with the company, marching or mending.
static func men(state: Dictionary) -> Array:
	var ids: Array = pot(state).get("men", [])
	return (state.company.warriors + Company.mending(state)).filter(func(w): return ids.has(w.id) and w.archetype != "chefe")


## What dividing it this way would do, without doing it: {expected, given, loyalty, morale, trust, fear}. The screen shows
## these numbers and `divide` applies them.
static func outcome(state: Dictionary, ctx: SimContext, plan: Dictionary) -> Dictionary:
	var r: Dictionary = ctx.rules.spoils
	var l := left(state, ctx)
	var total := worth(ctx, l.food, l.silver, l.items)
	var mine: Dictionary = _share(state, plan.get("men", {}))
	var given := worth(ctx, mine.food, mine.silver, mine.items)
	var expected := total * float(r.expect)
	var weight := clampf(total / maxf(1.0, men(state).size() * float(r.per_man)), 0.25, 1.0)
	var ratio := clampf(given / maxf(0.1, expected), 0.0, 2.0)
	var out := {"expected": expected, "given": given, "loyalty": _curve(r.loyalty, ratio) * weight, "morale": _curve(r.morale, ratio) * weight,
		"trust": 0.0, "fear": 0.0}
	var s := Settlements.by_id(state, str(plan.get("to", "")))
	if not s.is_empty():
		var theirs: Dictionary = _share(state, plan.get("village", {}))
		out.trust = worth(ctx, theirs.food, theirs.silver, theirs.items) / 10.0 * float(r.trust_per_10) * (2.0 if s.hungry else 1.0)
		out.fear = theirs.items.size() * float(r.arms_fear)   # a village with swords in the thatch sleeps better
	return out


static func _curve(points: Array, ratio: float) -> float:
	return lerpf(points[0], points[1], ratio) if ratio <= 1.0 else lerpf(points[1], points[2], ratio - 1.0)


static func _share(state: Dictionary, s: Dictionary) -> Dictionary:
	return {"food": int(s.get("food", 0)), "silver": int(s.get("silver", 0)),
		"items": s.get("items", []).map(func(id): return Company.item(state, str(id))).filter(func(it): return not it.is_empty())}


## The village that could take a share now: the company must stand there and be welcome.
static func village_here(state: Dictionary, ctx: SimContext) -> Dictionary:
	var s := Company.settlement_here(state, ctx, Vision.company_pos(state))
	return {} if s.is_empty() or s.situation == "burnt" or s.posture in ctx.rules.services.no_service else s


## "" when `plan` can be carried out: {men: {food, silver, items: [ids]}, village: {...}, to: settlement id}. Whatever it does
## not name stays in the stores.
static func why(state: Dictionary, ctx: SimContext, plan: Dictionary) -> String:
	if not due(state, ctx):
		return "no_spoils"
	var l := left(state, ctx)
	var ids: Array = l.items.map(func(it): return it.id)
	var a: Dictionary = plan.get("men", {})
	var b: Dictionary = plan.get("village", {})
	for k in ["food", "silver"]:
		var x := int(a.get(k, 0))
		var y := int(b.get(k, 0))
		if x < 0 or y < 0 or x + y > int(l[k]):
			return "not_enough"
	var seen := {}
	for id in a.get("items", []) + b.get("items", []):
		if not ids.has(id) or seen.has(id):
			return "not_spare"
		seen[id] = true
	if b.get("food", 0) or b.get("silver", 0) or not b.get("items", []).is_empty():
		if village_here(state, ctx).get("id", "") != str(plan.get("to", "")) or str(plan.get("to", "")) == "":
			return "not_here"
	return ""


## Applies `plan` and empties the pot. The caller (Commands.divide) has checked `why`.
static func divide(state: Dictionary, ctx: SimContext, plan: Dictionary) -> Dictionary:
	var o := outcome(state, ctx, plan)
	for w in men(state):
		Company.set_morale(ctx, w, float(w.morale) + o.morale)
		Company.shift_loyalty(w, o.loyalty)
	for k in ["men", "village"]:
		var s := _share(state, plan.get(k, {}))
		state.company.food = float(state.company.food) - s.food
		state.company.silver = int(state.company.silver) - s.silver
		for it in s.items:
			state.company.items.erase(it)
		if k == "village" and float(o.trust) > 0.0:
			var v := Settlements.by_id(state, str(plan.to))
			v.food = float(v.food) + s.food
			v.helped_day = Clock.day_of(state.hours)
			Settlements.shift(state, ctx, v, o.trust, o.fear, "shared_spoils")
			if v.hungry and float(v.food) >= float(v.families) * 0.5:
				v.hungry = false
				Settlements.refresh_posture(state, ctx, v)
	state.company.erase("spoils")
	if float(o.trust) > 0.0:
		Chronicle.add(state, ctx, "spoils_shared", {"id": plan.to})
	else:
		Chronicle.add(state, ctx, "spoils_divided" if float(o.given) > 0.0 else "spoils_kept", {})
	return o


## The division a fair captain would make without thinking: the men's expected part in silver, then food, then the pieces
## worth least. A starting point for the screen, and what the simulated players use.
static func fair(state: Dictionary, ctx: SimContext) -> Dictionary:
	var l := left(state, ctx)
	var owed := worth(ctx, l.food, l.silver, l.items) * float(ctx.rules.spoils.expect)
	var out := {"silver": mini(int(l.silver), ceili(owed)), "food": 0, "items": []}
	owed -= out.silver
	var items: Array = l.items.duplicate()
	items.sort_custom(func(a, b): return worth(ctx, 0, 0, [a]) < worth(ctx, 0, 0, [b]) if a.kind != b.kind else a.id < b.id)
	for it in items:
		if owed < worth(ctx, 0, 0, [it]) * 0.5:
			break
		out.items.append(it.id)
		owed -= worth(ctx, 0, 0, [it])
	if owed > 0.0:
		out.food = mini(int(l.food), ceili(owed / float(ctx.rules.spoils.food_worth)))
	return {"men": out}


## Each midnight: men who fought and saw nothing for it grumble; after close_days nobody expects a share any more.
static func day(state: Dictionary, ctx: SimContext) -> void:
	var p := pot(state)
	if p.is_empty() or state.encounter.pending != null:
		return
	if not due(state, ctx):
		p.day = Clock.day_of(state.hours)   # the wait starts when there is something to wait for
		return
	var r: Dictionary = ctx.rules.spoils
	var waited := Clock.day_of(state.hours) - int(p.day)
	if waited >= int(r.close_days):
		divide(state, ctx, {})
	elif waited >= int(r.wait_days):
		for w in men(state):
			Company.shift_loyalty(w, float(r.wait_loyalty))
		if waited == int(r.wait_days):
			Chronicle.add(state, ctx, "spoils_wait", {"n": int(r.close_days) - waited})
