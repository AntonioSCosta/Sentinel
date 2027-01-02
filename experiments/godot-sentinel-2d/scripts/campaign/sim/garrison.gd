class_name Garrison
extends RefCounted
## R5D: the men of the company who are not marching with it. They live in one list, `state.company.mending` (V0.10b.1), each
## one the same record he always was plus `at`, the village he is in; `duty: "guard"` marks those posted to defend it. So a
## man is in the company or in one village, never both, with his own kit, wounds and experience wherever he is.
## `word` is the last the company knows of him ({h, health}): what the player is shown while the company is elsewhere.

const GUARD := "guard"


## The company's men in village `id`.
static func men_at(state: Dictionary, id: String) -> Array:
	return Company.mending(state).filter(func(w): return w.at == id)


static func is_guard(w: Dictionary) -> bool:
	return w.get("duty", "") == GUARD


## The men posted to defend `id`, on their feet or not.
static func guards(state: Dictionary, id: String) -> Array:
	return men_at(state, id).filter(is_guard)


static func fit_guards(state: Dictionary, ctx: SimContext, id: String) -> Array:
	return guards(state, id).filter(func(w): return Company.is_fit(ctx, w))


## One of the men who are away, or {}.
static func man(state: Dictionary, id: String) -> Dictionary:
	for w in Company.mending(state):
		if w.id == id:
			return w
	return {}


## How many guards a village takes in: its people have to want them there and to share their roof.
static func limit(state: Dictionary, ctx: SimContext, s: Dictionary) -> int:
	if s.situation == "burnt":
		return 0
	var by: Dictionary = ctx.rules.garrison.max
	return int(by.get("comprometida" if War.sworn(state, s.id) else s.posture, 0))


## Why no guard can be posted here now ("" when one can).
static func why_not(state: Dictionary, ctx: SimContext, s: Dictionary) -> String:
	if s.situation == "burnt":
		return "destroyed"
	if limit(state, ctx, s) == 0:
		return "no_welcome"
	if s.raid != null:
		return "under_raid"
	if guards(state, s.id).size() >= limit(state, ctx, s):
		return "garrison_full"
	return ""


## What a fit man eats a day at his hosts' table: what he ate on the march. A hurt one needs `care.left_food_day`.
static func ration(ctx: SimContext, w: Dictionary) -> float:
	return float(ctx.rules.care.left_food_day) if float(w.health) < 100.0 else 1.0 / float(ctx.campaign.men_per_food)


## Days the village can feed the men it has of ours (and `more` fit ones) from what it keeps above its winter reserve.
static func food_days(state: Dictionary, ctx: SimContext, s: Dictionary, more := 0) -> int:
	var eat := more / float(ctx.campaign.men_per_food)
	for w in men_at(state, s.id):
		eat += ration(ctx, w)
	return 999 if eat <= 0.0 else mini(999, floori(Settlements.spare_food(s) / eat))


## The company sees him, or a messenger has just spoken of him.
static func note(state: Dictionary, w: Dictionary) -> void:
	w["word"] = {"h": float(state.hours), "health": float(w.health)}


## The hour he should be on his feet, from the last the company heard and if his hosts can feed him.
static func fit_at(ctx: SimContext, w: Dictionary) -> float:
	var word: Dictionary = w.get("word", {"h": 0.0, "health": w.health})
	var probe := {"health": float(word.health)}
	var days := 0
	while not Company.is_fit(ctx, probe) and days < 60:
		probe.health += float(ctx.rules.health.heal_day.haven) * (0.5 if Company.grave(ctx, probe) else 1.0)
		days += 1
	return float(word.h) + days * 24.0


## Once a day the hosts feed our men, the worst hurt first; only those who ate mend. A village that turned from us, went
## hungry or has nothing above its winter reserve feeds nobody: the wounded wait, the guards lose heart and in the end go home.
static func day(state: Dictionary, ctx: SimContext) -> void:
	var men := Company.mending(state).duplicate()
	men.sort_custom(func(a, b): return a.id < b.id if a.health == b.health else a.health < b.health)
	var ready := {}
	for w in men:
		var s := Settlements.by_id(state, w.at)
		var need := ration(ctx, w)
		if not Company._shelters(ctx, s) or s.hungry or Settlements.spare_food(s) < need:
			if is_guard(w):
				_starve(state, ctx, w)
			continue
		w.low_days = 0
		s.food = float(s.food) - need
		if float(w.health) >= 100.0:
			continue
		var was := Company.is_fit(ctx, w)
		w.health = minf(100.0, float(w.health) + float(ctx.rules.health.heal_day.haven) * (0.5 if Company.grave(ctx, w) else 1.0))
		if not was and Company.is_fit(ctx, w) and s.posture in ["amiga", "comprometida"]:
			note(state, w)   # friends send word; elsewhere the company finds out when it comes by
			ready[s.id] = ready.get(s.id, []) + [w.name]
	for id in ready:
		Chronicle.add(state, ctx, "men_ready", {"id": id, "n": ready[id].size(), "names": ", ".join(ready[id])})
	for s in state.settlements:
		var on := guards(state, s.id)
		if not on.is_empty() and limit(state, ctx, s) == 0:   # nobody guards people who no longer want him: he lies low until we come
			for w in on:
				w.erase("duty")
			Chronicle.add(state, ctx, "guards_unwelcome", {"id": s.id, "n": on.size()})


static func _starve(state: Dictionary, ctx: SimContext, w: Dictionary) -> void:
	Company.set_morale(ctx, w, float(w.morale) + float(ctx.rules.morale.hunger_day))
	Company.shift_loyalty(w, float(ctx.rules.loyalty.hunger_day))
	if float(w.morale) >= float(ctx.rules.morale.desert_below):
		w.low_days = 0
		return
	w.low_days = int(w.low_days) + 1
	if int(w.low_days) >= int(ctx.rules.morale.desert_days) and state.encounter.pending == null:
		Company.leave(state, ctx, w, "deserted")
	elif int(w.low_days) == 1:
		Chronicle.add(state, ctx, "guards_starving", {"id": w.at, "n": guards(state, w.at).size()})


## Men of the garrisons near enough to `at` to stand in the company's line there.
static func beside(state: Dictionary, ctx: SimContext, at: Vector2) -> Array:
	var out := []
	for s in state.settlements:
		if at.distance_to(ctx.region.site_pos(s.id)) <= float(ctx.rules.garrison.near_km) and limit(state, ctx, s) > 0:
			out.append_array(fit_guards(state, ctx, s.id))
	return out


## A garrison man who fought in the company's line is the company's until the battle is settled (`fall_in`), then goes back
## to his village if he lived (`fall_out`): every rule for men in battle applies to him once, and he is never in two places.
static func fall_in(state: Dictionary, ids: Array) -> void:
	for id in ids:
		var w := man(state, id)
		if not w.is_empty():
			state.company.mending.erase(w)
			state.company.warriors.append(w)


static func fall_out(state: Dictionary) -> void:
	for w in state.company.warriors.duplicate():
		if w.has("at"):
			state.company.warriors.erase(w)
			state.company.mending.append(w)
			note(state, w)


## The young men who would stand at their own doors with time to arm: half of them if they believe in us, a few if they do not.
static func militia(ctx: SimContext, s: Dictionary) -> int:
	return mini(int(s.volunteers) + Settlements.youth(ctx, s) / (2 if s.posture in ["amiga", "comprometida"] else 5),
		int(VillageWatch.rules().village.militia_max))


## The garrison and the village against `romans` with the company away: the same coarse comparison of strengths that settles
## any battle nobody plays (`TestTacticalAdapter`), on ground our men know. {request, ratio}; ratio 1 is an even fight.
static func strength(state: Dictionary, ctx: SimContext, s: Dictionary, romans: int, men: Array) -> Dictionary:
	var g: Dictionary = ctx.rules.garrison
	var req := {"campaign_id": "", "encounter_id": "", "snapshot_revision": 0, "seed": 1, "encounter_type": "defesa-aldeia", "initiative": "",
		"sides": [{"warriors": men.map(func(w): return Encounters.frozen(state, ctx, w)), "allies": [{"id": s.id, "men": militia(ctx, s)}],
			"ground": float(g.castro if s.kind == "castro" else g.village)}, {"groups": Encounters.roman_groups(romans), "cargo": null}], "objectives": []}
	return {"request": req, "ratio": TestTacticalAdapter.ratio(req, ctx.rules)}


## What the player may expect of `men` as a garrison against a band of tribute collectors: "holds", "even", "slows" or "hides".
static func outlook(state: Dictionary, ctx: SimContext, s: Dictionary, men: Array, romans: int) -> String:
	var ratio: float = strength(state, ctx, s, romans, men).ratio
	if ratio < float(ctx.rules.garrison.hide_below) or men.is_empty():
		return "hides"
	var ta: Dictionary = ctx.rules.test_adapter
	return "holds" if ratio >= float(ta.win_ratio) else ("even" if ratio > float(ta.lose_ratio) else "slows")


## The raiders have had their hours in `s` and the company did not come. If our men are there they have fought: true when that
## settled the raid. Nobody is promised a win, and what they stop even in defeat is stores, houses and people saved.
static func defend(state: Dictionary, ctx: SimContext, p: Dictionary, s: Dictionary, kind: String) -> bool:
	var men := fit_guards(state, ctx, s.id)
	if men.is_empty() or limit(state, ctx, s) == 0:
		return false
	var plan := strength(state, ctx, s, int(p.men), men)
	if plan.ratio < float(ctx.rules.garrison.hide_below):   # a handful against a column: they take to the woods with the people
		Chronicle.add(state, ctx, "garrison_hid", {"id": s.id, "n": men.size(), "romans": int(p.men)})
		return false
	plan.request.seed = SimRng.int_in(state, 1, 2147483646)
	var r := TestTacticalAdapter.new(ctx.rules).resolve(plan.request)
	var held: bool = r.outcome == "vitoria"
	var harm := 0.0 if held else clampf(1.0 - float(ctx.rules.garrison.saved) * plan.ratio, 0.1, 1.0)
	var romans := 0
	for g in r.roman_groups:
		romans += int(g.dead)
	romans = mini(romans, int(p.men) - 1)   # somebody always gets home to tell it
	p.men = int(p.men) - romans
	var fell := []
	var hurt := []
	for x in r.warriors:
		var w := man(state, x.id)
		if x.status == "dead":
			fell.append(w)
			continue
		Company.came_through(state, ctx, w, x, "defesa-aldeia", r.outcome)
		note(state, w)
		if x.status == "wounded":
			hurt.append(w.name)
		Company.set_morale(ctx, w, float(w.morale) + float(ctx.rules.morale.victory if held else ctx.rules.morale.defeat))
	for w in fell:
		state.company.mending.erase(w)
		Company.bury(state, w, "")
		Company.drop_kit(state, w)   # his arms stay with the people he died for
		Company.mourned(state, ctx, w)
	var young := Settlements.lose_young(ctx, s, roundi(militia(ctx, s) * 0.3 * (0.3 if held else harm)))
	if held:
		Settlements.saved(state, ctx, s, 1.0)
		Rome.set_goal(p, {"kind": "return"})
	else:
		for w in state.company.warriors + Company.mending(state):
			if w.origin == s.id:
				Company.shift_loyalty(w, float(ctx.rules.loyalty.home_lost) * harm)
		Rome.raid_over(state, ctx, p, s, kind, {"stores": harm, "houses": harm, "people": harm, "fought": men.map(func(w): return w.id)})
	Chronicle.add(state, ctx, "garrison_held" if held else "garrison_broken", {"id": s.id, "n": men.size(), "romans": romans, "dead": fell.size(),
		"names": ", ".join(fell.map(func(w): return w.name)), "hurt": hurt.size(), "young": young, "saved": roundi(100.0 * (1.0 - harm))})
	return true
