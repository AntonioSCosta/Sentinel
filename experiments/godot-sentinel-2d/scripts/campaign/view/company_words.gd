class_name CompanyWords
extends RefCounted
## V0.10b.1: the company's condition said in sentences, for the elements the campaign already has (the toast after an
## order, the place panel, the company panel). Reads `Company.outlook` and the state; decides nothing.


## What camping at `pos` would mean, most important first. `place_only` leaves out what changes by the hour (our food,
## the Romans), for the place panel, which must hold still while time runs.
static func camp(state: Dictionary, ctx: SimContext, strings: Strings, pos: Vector2, place_only := false) -> String:
	var o := Company.outlook(state, ctx, pos)
	var out := PackedStringArray([strings.t("camp." + o.place, {"id": strings.name_of(ctx, o.id) if o.id != "" else ""})])
	if o.fit_hours < 0:
		out.append(strings.t("camp.wounded.never"))
	elif o.fit_hours > 0:
		out.append(strings.t("camp.wounded", {"time": span(strings, o.fit_hours)}))
		if o.meals > 0:
			out.append(strings.t("camp.meals", {"n": o.meals}))
	if o.share > 0.0:
		out.append(strings.t("camp.table.all" if o.share >= 1.0 else "camp.table.half"))
		out.append(strings.t("camp.nights.over") if o.nights <= 0 else _count(strings, "camp.nights", o.nights))
	if o.place == "haven" and Rome.band_at_least(ctx, state, "castigo"):
		out.append(strings.t("camp.punished"))
	if o.food_days <= 5.0 and not place_only:
		out.append(_count(strings, "camp.food", int(o.food_days)))
	if not o.romans.is_empty() and not place_only:
		out.append(strings.t("camp.romans", {"who": strings.name_of(ctx, o.romans.id), "km": maxi(1, roundi(o.romans.km))}))
	if not o.better.is_empty() and (o.fit_hours != 0 or float(state.company.get("fatigue", 0.0)) >= 30.0):
		out.append(strings.t("camp.better", {"id": strings.name_of(ctx, o.better.id), "km": maxi(1, roundi(o.better.km))}))
	return " ".join(out)


## The company as its captain would describe it: who can fight, how the men are, food, arms.
static func condition(state: Dictionary, ctx: SimContext, strings: Strings) -> String:
	var c: Dictionary = state.company
	var fit := Company.fit_count(state, ctx)
	var hurt: int = c.warriors.size() - fit
	var out := PackedStringArray([strings.t("cond.all_fit", {"n": fit}) if hurt == 0 else strings.t("cond.fit", {"n": fit, "all": c.warriors.size()})])
	if hurt > 0:
		out.append(strings.t("cond.wounded", {"n": roundi(100.0 * (1.0 - float(ctx.rules.company.wounded_speed_factor)))}))
	var away := {}
	for w in Company.mending(state):
		var k := [w.at, "cond.guarding" if Garrison.is_guard(w) else "cond.mending"]
		away[k] = int(away.get(k, 0)) + 1
	for k in away:
		out.append(_count(strings, k[1], away[k], {"id": strings.name_of(ctx, k[0])}))
	var tired := float(c.get("fatigue", 0.0))
	var step := "exhausted" if tired > float(ctx.rules.travel.fatigue_morale_above) else ("tired" if tired >= 30.0 else "rested")
	out.append(strings.t("cond." + step, {"time": span(strings, ceili(tired / float(ctx.rules.travel.fatigue_rest_hour)))}))
	var waver: int = c.warriors.filter(func(w): return w.archetype != "chefe" and float(w.morale) < 30.0).size()
	if waver > 0:
		out.append(_count(strings, "cond.waver", waver))
	else:
		var sum: float = c.warriors.reduce(func(a, w): return a + float(w.morale), 0.0)
		out.append(strings.t("cond.spirits." + ("high" if sum / maxf(1.0, c.warriors.size()) >= 65.0 else "steady")))
	var need := Company.food_per_day(state, ctx, ctx.region.kind_at(Region.cell_of(Vision.company_pos(state))))
	out.append(_count(strings, "camp.food", int(float(c.food) / maxf(0.1, need))))
	if Company.load_factor(state, ctx) < 1.0:
		out.append(strings.t("cond.load"))
	var bare: int = c.warriors.filter(func(w): return str(w.equipment.weapon) == "").size()
	if bare > 0:
		out.append(_count(strings, "cond.unarmed", bare))
	return " ".join(out)


## A standing order as it is now and what it costs: [label, consequence].
static func order(state: Dictionary, ctx: SimContext, strings: Strings, id: String) -> Array:
	var on: bool = state.company.get(id, false)
	var key := "order.%s.%s" % [id, "on" if on else "off"]
	return [strings.t(key), strings.t(key + ".why")]


static func span(strings: Strings, hours: int) -> String:
	return _count(strings, "span.days", ceili(hours / 24.0)) if hours > 36 else _count(strings, "span.hours", maxi(1, hours))


static func _count(strings: Strings, key: String, n: int, args := {}) -> String:
	args["n"] = n
	return strings.t(key + (".none" if n == 0 and strings.has(key + ".none") else ".one" if n == 1 and strings.has(key + ".one") else ""), args)
