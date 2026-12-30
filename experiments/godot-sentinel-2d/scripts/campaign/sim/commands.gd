class_name Commands
extends RefCounted
## Everything the player can order. Each command validates against the world, returns {ok, why, ...} and bumps the
## state revision when it changes something (the revision is frozen into encounter requests).

const ARCH_OF_WEAPON := {"falcata": "espadeiro", "gladius": "espadeiro", "lanca": "lanceiro", "pilum": "lanceiro",
	"funda": "fundeiro", "azagaia": "batedor"}


static func _ok(state: Dictionary, extra: Dictionary = {}) -> Dictionary:
	state.revision = int(state.revision) + 1
	var out := {"ok": true, "why": ""}
	out.merge(extra)
	return out


static func _no(why: String) -> Dictionary:
	return {"ok": false, "why": why}


static func _free(state: Dictionary) -> String:
	if state.encounter.pending != null:
		return "encounter_pending"
	if state.over != null:
		return "campaign_over"
	return ""


static func move_to(state: Dictionary, ctx: SimContext, to: Vector2) -> Dictionary:
	if _free(state) != "":
		return _no(_free(state))
	var path := ctx.region.path(Vision.company_pos(state), to, "lus", state.intel.paths)
	if path.is_empty():
		return _no("unreachable")
	var c: Dictionary = state.company
	c.path = path
	c.target = null
	c.stance = "march"
	c.scout = null
	return _ok(state)


## Follows a Roman party the company knows about (re-paths every hour).
static func follow(state: Dictionary, ctx: SimContext, party_id: String) -> Dictionary:
	if _free(state) != "":
		return _no(_free(state))
	if not state.intel.known.has(party_id):
		return _no("unknown")
	var c: Dictionary = state.company
	c.target = {"party": party_id}
	c.path = []
	c.stance = "march"
	c.scout = null
	return _ok(state)


static func halt(state: Dictionary) -> Dictionary:
	if _free(state) != "":
		return _no(_free(state))
	state.company.path = []
	state.company.target = null
	state.company.stance = "march"
	return _ok(state)


static func rest(state: Dictionary) -> Dictionary:
	if _free(state) != "":
		return _no(_free(state))
	state.company.path = []
	state.company.target = null
	state.company.stance = "rest"
	return _ok(state)


## Lies in wait beside a road or track, in cover. Romans passing close trigger an ambush with the initiative.
static func ambush(state: Dictionary, ctx: SimContext) -> Dictionary:
	var why := ambush_why(state, ctx)
	if why != "":
		return _no(why)
	state.company.path = []
	state.company.target = null
	state.company.stance = "ambush"
	return _ok(state)


## Why the company cannot lie in wait where it stands ("" when it can).
static func ambush_why(state: Dictionary, ctx: SimContext) -> String:
	if _free(state) != "":
		return _free(state)
	var p := Vision.company_pos(state)
	if not ctx.region.near_road(p, float(ctx.rules.company.ambush_road_km)):
		return "no_road"
	if float(ctx.region.terrain_at(p).cover) < 0.2:
		return "no_cover"
	# R4: men at drill are not lying in wait, nor (R6A) are those out hunting
	return "busy" if float(state.company.get("drill_until", 0.0)) > float(state.hours) or not Hunting.away(state).is_empty() else ""


static func scout(state: Dictionary, ctx: SimContext, fort_id: String) -> Dictionary:
	if _free(state) != "":
		return _no(_free(state))
	if Vision.company_pos(state).distance_to(ctx.region.site_pos(fort_id)) > float(ctx.rules.company.scout_km):
		return _no("too_far")
	state.company.path = []
	state.company.target = null
	state.company.stance = "scout"
	state.company.scout = {"fort": fort_id, "hours": 0.0}
	return _ok(state)


static func _here(state: Dictionary, ctx: SimContext, settlement_id: String) -> Dictionary:
	var s := Settlements.by_id(state, settlement_id)
	if s.is_empty() or Vision.company_pos(state).distance_to(ctx.region.site_pos(s.id)) > 1.0:
		return {}
	return s


## Recruits up to n: volunteers first (they bring their own weapon), then young men armed from spare weapons under the
## village's posture rule (communities.js recruitLimit and levy).
static func recruit(state: Dictionary, ctx: SimContext, settlement_id: String, n: int) -> Dictionary:
	if _free(state) != "":
		return _no(_free(state))
	var s := _here(state, ctx, settlement_id)
	if s.is_empty():
		return _no("not_here")
	var joined := []
	var prof := Settlements.profile(ctx, s.id)
	var kinds: Array = prof.get("recruits", ctx.rules.recruit_archetypes)
	while n > 0 and int(s.volunteers) > 0 and Settlements.youth(ctx, s) > 0:
		var w := Company.make_warrior(state, ctx, SimRng.pick(state, kinds), s.id)
		w.xp = int(w.xp) + int(prof.get("recruit_xp", 0))
		s.volunteers = int(s.volunteers) - 1
		s.away = int(s.away) + 1
		joined.append(w.id)
		n -= 1
	var spare := Company.spare_items(state, ctx, "weapon")
	var lim := Settlements.recruit_limit(ctx, s, spare.size())
	var take := mini(n, int(lim.limit))
	for i in take:
		var weapon: Dictionary = spare[i]
		var w := Company.make_warrior(state, ctx, ARCH_OF_WEAPON[weapon.kind], s.id, "", false)
		w.xp = int(w.xp) + int(prof.get("recruit_xp", 0))
		w.equipment.weapon = weapon.id
		var shield := Company.spare_items(state, ctx, "shield")
		if not shield.is_empty() and w.archetype != "fundeiro":
			w.equipment.shield = shield[0].id
		joined.append(w.id)
	if take > 0:
		Settlements.levy(state, ctx, s, take)
	if joined.is_empty():
		return _no(lim.why if lim.why != "" else "none")
	s.helped_day = Clock.day_of(state.hours)
	Chronicle.add(state, ctx, "recruited", {"id": s.id, "n": joined.size()})
	return _ok(state, {"joined": joined})


static func buy_food(state: Dictionary, ctx: SimContext, settlement_id: String, n: int) -> Dictionary:
	if _free(state) != "":
		return _no(_free(state))
	var s := _here(state, ctx, settlement_id)
	if s.is_empty():
		return _no("not_here")
	var price := Settlements.food_price(ctx, s, state.company)
	if price < 0.0:
		return _no("refuses")
	n = mini(n, floori(Settlements.spare_food(s)))
	n = mini(n, floori(float(state.company.silver) / price))
	if n <= 0:
		return _no("cannot_afford" if Settlements.spare_food(s) >= 1.0 else "no_spare")
	if Trade.on(state, ctx):     # R6B: the same deal as at the market
		var d := deal(state, ctx, settlement_id, {Trade.FOOD: n})
		return _ok(state, {"bought": n, "cost": d.cost}) if d.ok else d
	var cost := ceili(n * price)
	state.company.silver = int(state.company.silver) - cost
	state.company.food = float(state.company.food) + n
	s.food = float(s.food) - n
	s.helped_day = Clock.day_of(state.hours)
	return _ok(state, {"bought": n, "cost": cost})


static func sell_food(state: Dictionary, ctx: SimContext, settlement_id: String, n: int) -> Dictionary:
	if _free(state) != "":
		return _no(_free(state))
	var s := _here(state, ctx, settlement_id)
	if s.is_empty():
		return _no("not_here")
	var price := Settlements.food_price(ctx, s, state.company)
	if price < 0.0:
		return _no("refuses")
	n = mini(n, floori(float(state.company.food)))
	if n <= 0:
		return _no("no_food")
	if Trade.on(state, ctx):
		n = mini(n, floori(int(s.silver) / Trade.sell_price(ctx, s, Trade.FOOD)))
		var d := deal(state, ctx, settlement_id, {Trade.FOOD: -n}) if n > 0 else _no("they_no_silver")
		return _ok(state, {"sold": n, "gain": d.gain}) if d.ok else d
	var gain := floori(n * price * float(ctx.rules.trade.sell_food_factor))
	state.company.food = float(state.company.food) - n
	state.company.silver = int(state.company.silver) + gain
	s.food = float(s.food) + n
	return _ok(state, {"sold": n, "gain": gain})


static func sell_item(state: Dictionary, ctx: SimContext, settlement_id: String, item_id: String) -> Dictionary:
	if _free(state) != "":
		return _no(_free(state))
	var s := _here(state, ctx, settlement_id)
	if s.is_empty():
		return _no("not_here")
	if Settlements.food_price(ctx, s, state.company) < 0.0:
		return _no("refuses")
	var it := Company.item(state, item_id)
	if it.is_empty() or Company.equipped_ids(state).has(item_id):
		return _no("not_spare")
	if Trade.on(state, ctx):
		return deal(state, ctx, settlement_id, {it.kind: -1})
	var gain := floori(float(ctx.rules.items[it.kind].value) * float(ctx.rules.trade.sell_item_factor))
	state.company.items.erase(it)
	state.company.silver = int(state.company.silver) + gain
	return _ok(state, {"gain": gain})


## Gives food to a settlement: trust rises, twice as much when it is hungry.
static func give_food(state: Dictionary, ctx: SimContext, settlement_id: String, n: int) -> Dictionary:
	if _free(state) != "":
		return _no(_free(state))
	var s := _here(state, ctx, settlement_id)
	if s.is_empty():
		return _no("not_here")
	n = mini(n, floori(float(state.company.food)))
	if n <= 0:
		return _no("no_food")
	var hungry: bool = s.hungry
	state.company.food = float(state.company.food) - n
	s.food = float(s.food) + n
	var trust := float(ctx.rules.villages.give_food_trust_per_10) * n / 10.0 * (2.0 if hungry else 1.0)
	Settlements.shift(state, ctx, s, trust, 0.0, "fed_us")
	s.helped_day = Clock.day_of(state.hours)
	if hungry and float(s.food) >= float(s.families) * 0.5:
		s.hungry = false
		Settlements.refresh_posture(state, ctx, s)
	Chronicle.add(state, ctx, "gave_food", {"id": s.id, "n": n})
	Resistance.fed(state, ctx, s, n)
	return _ok(state, {"given": n})


## V3 services (world_rules.services). Buys the smith's next piece; the smiths' trust grows a little with trade.
static func buy_arms(state: Dictionary, ctx: SimContext, settlement_id: String) -> Dictionary:
	if _free(state) != "":
		return _no(_free(state))
	var s := _here(state, ctx, settlement_id)
	if s.is_empty() or not Settlements.profile(ctx, s.id).has("smith"):
		return _no("not_here")
	var kind := Interactions.smith_item(state, ctx, s.id)
	var price := Interactions.smith_price(state, ctx, s.id)
	if int(state.company.silver) < price:
		return _no("no_silver")
	var it := {}
	if Trade.on(state, ctx):
		var d := deal(state, ctx, settlement_id, {kind: 1})
		if not d.ok:
			return d
		it = Company.item(state, d["items"][0])
	else:
		state.company.silver = int(state.company.silver) - price
		it = Company.add_item(state, kind)
	s.smith_sold = int(s.get("smith_sold", 0)) + 1
	s.helped_day = Clock.day_of(state.hours)
	Chronicle.add(state, ctx, "bought_arms", {"id": s.id, "item": kind, "n": price})
	return _ok(state, {"item": it.id, "cost": price})


## Pays the village's healers: every wounded warrior heals `treat_heal`.
static func treat(state: Dictionary, ctx: SimContext, settlement_id: String) -> Dictionary:
	if _free(state) != "":
		return _no(_free(state))
	var s := _here(state, ctx, settlement_id)
	if s.is_empty():
		return _no("not_here")
	var sv: Dictionary = ctx.rules.services
	var meals := 0
	if ctx.rules.has("valley"):
		if s.kind != "village" or s.situation == "burnt" or s.posture in sv.no_service:
			return _no("refuses")
		meals = (state.company.warriors.size() - Company.fit_count(state, ctx)) * int(ctx.rules.valley.care_food)
		if state.company.food < meals:
			return _no("no_food")
	if int(state.company.silver) < int(sv.treat_silver):
		return _no("no_silver")
	var n := 0
	for w in state.company.warriors:
		if not Company.is_fit(ctx, w):
			w.health = minf(100.0, float(w.health) + float(sv.treat_heal))
			n += 1
	if n == 0:
		return _no("no_wounded")
	if meals:
		state.company.food -= meals
		rest(state)
	state.company.silver = int(state.company.silver) - int(sv.treat_silver)
	Chronicle.add(state, ctx, "treated", {"id": s.id, "n": n})
	return _ok(state, {"treated": n})


## Leaves the wounded (never Viriato) with a village that takes the band in: all of them, or the ones in `ids`. The company
## marches at full pace with fewer spears; they mend there and join it when it comes back.
static func leave_wounded(state: Dictionary, ctx: SimContext, settlement_id: String, ids := []) -> Dictionary:
	if _free(state) != "":
		return _no(_free(state))
	var s := _here(state, ctx, settlement_id)
	if s.is_empty():
		return _no("not_here")
	if s.raid != null or not Company._in_haven(state, ctx, ctx.region.site_pos(s.id)):
		return _no("cannot_nurse")
	var hurt: Array = state.company.warriors.filter(func(w): return w.archetype != "chefe" and not Company.is_fit(ctx, w) and (ids.is_empty() or ids.has(w.id)))
	if hurt.any(func(w): return Hunting.away(state).has(w.id)):
		return _no("man_away")
	if hurt.is_empty():
		return _no("no_wounded")
	_stay(state, s, hurt)
	s.helped_day = Clock.day_of(state.hours)
	Chronicle.add(state, ctx, "left_wounded", {"id": s.id, "n": hurt.size()})
	return _ok(state, {"left": hurt.size()})


static func _stay(state: Dictionary, s: Dictionary, men: Array) -> void:
	var away: Array = Company.mending(state)
	for w in men:
		state.company.warriors.erase(w)
		w["at"] = s.id
		Garrison.note(state, w)
		if not away.has(w):
			away.append(w)
	state.company.mending = away


## R5D: posts the warriors in `ids` to defend a village that wants them: men of the company who can stand, or men who have
## mended there. All of them or none, so what the player confirmed is what happens.
static func station(state: Dictionary, ctx: SimContext, settlement_id: String, ids: Array) -> Dictionary:
	if _free(state) != "":
		return _no(_free(state))
	var s := _here(state, ctx, settlement_id)
	if s.is_empty():
		return _no("not_here")
	var why := Garrison.why_not(state, ctx, s)
	if why != "":
		return _no(why)
	var men: Array = (state.company.warriors + Garrison.men_at(state, s.id)).filter(func(w): return ids.has(w.id) and not Garrison.is_guard(w))
	if men.is_empty() or men.size() != ids.size():
		return _no("invalid")
	if men.any(func(w): return w.archetype == "chefe"):
		return _no("chief_stays")
	if men.any(func(w): return Hunting.away(state).has(w.id)):
		return _no("man_away")
	if men.any(func(w): return not Company.is_fit(ctx, w)):
		return _no("unfit_guard")
	if Garrison.guards(state, s.id).size() + men.size() > Garrison.limit(state, ctx, s):
		return _no("garrison_full")
	_stay(state, s, men)
	for w in men:
		w["duty"] = Garrison.GUARD
		w["called"] = false
		Company.remember(state, w, "posted", {"id": s.id})
	s.helped_day = Clock.day_of(state.hours)   # Rome hears whose men they are
	Chronicle.add(state, ctx, "posted", {"id": s.id, "n": men.size()})
	return _ok(state, {"posted": men.size()})


## R5D: the company takes back the men in `ids` from the village it stands at, guards or wounded, mended or not. A man who
## has mended there comes back as always; one called back early keeps his wounds and marches with them.
static func take_back(state: Dictionary, ctx: SimContext, settlement_id: String, ids: Array) -> Dictionary:
	if _free(state) != "":
		return _no(_free(state))
	var s := _here(state, ctx, settlement_id)
	if s.is_empty():
		return _no("not_here")
	var men: Array = Garrison.men_at(state, s.id).filter(func(w): return ids.has(w.id))
	if men.is_empty() or men.size() != ids.size():
		return _no("invalid")
	var called := 0
	for w in men:
		if Company.is_fit(ctx, w) and not Garrison.is_guard(w):
			Company._return(state, ctx, w)
			continue
		called += 1
		if Garrison.is_guard(w):
			Company.remember(state, w, "relieved", {"id": s.id})
		Company.back(state, w)
	if called > 0:
		Chronicle.add(state, ctx, "called_back", {"id": s.id, "n": called})
	return _ok(state, {"back": men.size()})


## A standing order of the company: "night_camp" (sleep on the march) or "short_rations". They hold until changed.
static func standing_order(state: Dictionary, order: String, on: bool) -> Dictionary:
	if _free(state) != "":
		return _no(_free(state))
	if not order in ["night_camp", "short_rations"]:
		return _no("invalid")
	state.company[order] = on
	return _ok(state)


## Pays for news: one more rumour from this village, once a day.
static func ask(state: Dictionary, ctx: SimContext, settlement_id: String) -> Dictionary:
	if _free(state) != "":
		return _no(_free(state))
	var s := _here(state, ctx, settlement_id)
	if s.is_empty():
		return _no("not_here")
	var d := Clock.day_of(state.hours)
	if int(s.get("ask_day", -1)) == d:
		return _no("asked")
	if int(state.company.silver) < int(ctx.rules.services.ask_silver):
		return _no("no_silver")
	var told := Exploration.ask(state, ctx, s)
	if not told:
		return _no("nothing_new")
	s.ask_day = d
	state.company.silver = int(state.company.silver) - int(ctx.rules.services.ask_silver)
	return _ok(state)


## What a day's work here is worth today. R9-A: the same favour over and over is worth less each time, until it has been left
## alone for a while; people in real trouble never tire of it. Measured: this one button, pressed every day, won the campaign.
static func help_trust(state: Dictionary, ctx: SimContext, s: Dictionary) -> float:
	return float(ctx.rules.services.help_trust) / (1.0 + _help_worn(state, ctx, s))


static func _help_worn(state: Dictionary, ctx: SimContext, s: Dictionary) -> float:
	if not Resistance.on(state) or s.hungry or s.situation == "punished":
		return 0.0
	return maxf(0.0, float(s.get("help_worn", 0.0)) - (Clock.day_of(state.hours) - int(s.get("help_day", -99))) / float(ctx.rules.resistance.help_days))


## The band works for the village for a few hours (fields, walls, a burnt roof): trust, once a day.
static func help(state: Dictionary, ctx: SimContext, settlement_id: String) -> Dictionary:
	if _free(state) != "":
		return _no(_free(state))
	var s := _here(state, ctx, settlement_id)
	if s.is_empty() or s.situation == "burnt":
		return _no("not_here")
	var d := Clock.day_of(state.hours)
	if int(s.get("help_day", -9)) == d:
		return _no("helped")
	var trust := help_trust(state, ctx, s)
	if Resistance.on(state):
		s["help_worn"] = _help_worn(state, ctx, s) + 1.0
	s.help_day = d
	s.helped_day = d
	Settlements.shift(state, ctx, s, trust, 0.0, "worked_for_us")
	state.company.path = []
	state.company.busy_until = float(state.hours) + float(ctx.rules.services.help_hours)
	Chronicle.add(state, ctx, "helped", {"id": s.id})
	return _ok(state)


## Additional village services: a friendly chief can provision the band, or host a council
## to restore morale. Both use the real settlement state; saves keep cooldowns.
static func village_service_why(state: Dictionary, ctx: SimContext, id: String, action: String) -> String:
	if _free(state) != "" or state.locations.pending != null:
		return "busy"
	if not Exploration.knows(state, id):
		return "unknown"
	var s := _here(state, ctx, id)
	if s.is_empty():
		return "too_far"
	if s.situation == "burnt" or s.raid != null or s.posture in ctx.rules.services.no_service:
		return "refuses"
	if float(state.company.busy_until) > float(state.hours):
		return "busy"
	var day := Clock.day_of(state.hours)
	match action:
		"provisions":
			if not s.posture in ["amiga", "comprometida"]:
				return "need_allied"
			if s.hungry or Settlements.spare_food(s) < 4.0:
				return "no_spare"
			if day - int(s.get("provisions_day", -9)) < 3:
				return "provisions_recent"
		"council":
			if s.hungry or s.posture == "receosa":
				return "refuses"
			if state.company.food < 2:
				return "no_food"
			if day == int(state.company.get("council_day", -1)) or day - int(s.get("council_day", -9)) < 3:
				return "council_recent"
			if not state.company.warriors.any(func(w): return float(w.morale) < 95.0):
				return "morale_high"
		_:
			return "unknown"
	return ""


static func village_service(state: Dictionary, ctx: SimContext, id: String, action: String) -> Dictionary:
	var why := village_service_why(state, ctx, id, action)
	if why != "":
		return _no(why)
	var s := _here(state, ctx, id)
	var day := Clock.day_of(state.hours)
	if action == "provisions":
		s.provisions_day = day
		s.food = float(s.food) - 4.0
		state.company.food = float(state.company.food) + 4.0
		Settlements.shift(state, ctx, s, -4.0, 0.0, "gave_provisions")
		Chronicle.add(state, ctx, "received_provisions", {"id": id, "n": 4})
		return _ok(state, {"provisions": 4})
	s.council_day = day
	state.company.council_day = day
	state.company.food = float(state.company.food) - 2.0
	for w in state.company.warriors:
		Company.set_morale(ctx, w, float(w.morale) + 8.0)
	state.company.path = []
	state.company.target = null
	state.company.scout = null
	state.company.stance = "march"
	state.company.busy_until = float(state.hours) + 2.0
	Chronicle.add(state, ctx, "village_council", {"id": id})
	return _ok(state, {"council": true})


## Visits a place (ruin, sacred place, cave, the camp's prisoner pen) through the location contract and applies the
## exit result once. `resolver` is anything with info() and resolve(request) -> exit result. A place with a playable
## local scene (Oxthraca) is walked by the player through `visit`, never searched by an abstract resolver.
static func investigate(state: Dictionary, ctx: SimContext, site_id: String, resolver: Variant) -> Dictionary:
	if Locations.scene_of(ctx, site_id) != "" and bool(resolver.info().get("is_abstract", true)):
		return _no("needs_scene")
	var v := visit(state, ctx, site_id)
	if not v.ok:
		return v
	var req: Dictionary = v.request
	var out := Locations.apply(state, ctx, resolver.resolve(req))
	out["visit_id"] = req.visit_id
	return out


## Opens a visit: checks the place can be visited now and freezes the request (time stops until the exit result is
## applied). The player then walks it in the local scene. Returns {ok, why, request}.
static func visit(state: Dictionary, ctx: SimContext, site_id: String) -> Dictionary:
	var why := Locations.why_not(state, ctx, site_id)
	if why != "":
		return _no(why)
	return {"ok": true, "why": "", "request": Locations.enter(state, ctx, site_id)}


## Gives an item to a warrior in the item's slot. What another man was carrying is an exchange (R5A): he takes what this one had there.
static func equip(state: Dictionary, ctx: SimContext, warrior_id: String, item_id: String) -> Dictionary:
	if _free(state) != "":
		return _no(_free(state))
	var w := Company.warrior(state, warrior_id)
	var it := Company.item(state, item_id)
	if w.is_empty() or it.is_empty():
		return _no("unknown")
	for o in Company.mending(state):
		if o.equipment.values().has(item_id):
			return _no("item_away")   # it is with a man mending in a village
	for id in Hunting.away(state):
		if id == warrior_id or Company.warrior(state, id).get("equipment", {}).values().has(item_id):
			return _no("man_away")
	var slot: String = ctx.rules.items[it.kind].slot
	for o in state.company.warriors:
		for sl in o.equipment:
			if o.equipment[sl] == item_id:
				o.equipment[sl] = w.equipment[slot]
	w.equipment[slot] = item_id
	return _ok(state)


## R4: what he carries in `slot` goes back to the company's stores.
static func unequip(state: Dictionary, warrior_id: String, slot: String) -> Dictionary:
	if _free(state) != "":
		return _no(_free(state))
	var w := Company.warrior(state, warrior_id)
	if w.is_empty() or str(w.equipment.get(slot, "")) == "":
		return _no("unknown")
	if Hunting.away(state).has(warrior_id):
		return _no("man_away")
	w.equipment[slot] = ""
	return _ok(state)


## R4: why today's drill cannot be held ("" when it can). With a warrior and a path, the drill is his alone: he learns it for good.
static func train_why(state: Dictionary, ctx: SimContext, warrior_id := "", path := "") -> String:
	if _free(state) != "":
		return _free(state)
	var t: Dictionary = ctx.rules.training
	if warrior_id != "":
		var w := Company.warrior(state, warrior_id)
		if w.is_empty() or w.archetype == "chefe" or not (ctx.rules.paths.get(path) is Dictionary):
			return "unknown"
		if str(w.get("path", "")) != "":
			return "has_path"
		if not Company.is_fit(ctx, w):
			return "man_hurt"
		if int(w.xp) < int(t.path_xp):
			return "too_green"
		var weapons: Array = ctx.rules.paths[path].weapons
		if not weapons.is_empty() and not weapons.has(Company.weapon_class(w, ctx.rules, state)):
			return "wrong_weapon"
	elif Company.pupils(state, ctx).is_empty():
		return "no_pupils"
	if state.get("locations", {}).get("pending") != null or float(state.company.busy_until) > float(state.hours):
		return "busy"
	if int(state.company.get("train_day", -1)) == Clock.day_of(state.hours):
		return "trained_today"
	if Company.hunted(state, ctx):
		return "hunted"
	return "no_food" if float(state.company.food) < float(t.food) else ""


## R4: the day's drill. It takes hours, food and breath, so Rome marches while the men learn. Without a warrior it teaches
## every fit recruit, up to the rank a drill can give; with one, it gives him his path.
static func train(state: Dictionary, ctx: SimContext, warrior_id := "", path := "") -> Dictionary:
	var why := train_why(state, ctx, warrior_id, path)
	if why != "":
		return _no(why)
	var t: Dictionary = ctx.rules.training
	var c: Dictionary = state.company
	var learnt := []
	if warrior_id != "":
		var w := Company.warrior(state, warrior_id)
		w.path = path
		Company.remember(state, w, "path", {"path": path})
		Chronicle.add(state, ctx, "learnt_path", {"warrior": w.id, "name": w.name, "path": path})
		learnt.append(w.id)
	else:
		var xp := int(t.xp) + (int(t.teacher_xp) if not Company.teacher(state, ctx).is_empty() else 0)
		for w in Company.pupils(state, ctx):
			Company.gain_xp(state, ctx, w, mini(xp, int(t.cap) - int(w.xp)))
			learnt.append(w.id)
		Chronicle.add(state, ctx, "drilled", {"n": learnt.size(), "xp": xp})
	c.train_day = Clock.day_of(state.hours)
	c.food = float(c.food) - float(t.food)
	c.fatigue = minf(100.0, float(c.get("fatigue", 0.0)) + float(t.fatigue))
	c.path = []
	c.target = null
	c.scout = null
	if c.stance != "rest":
		c.stance = "march"
	c.busy_until = float(state.hours) + float(t.hours)
	c.drill_until = c.busy_until
	return _ok(state, {"learnt": learnt})


## R5E, R6B: why the company cannot build `n` of `kind` here and now ("" when it can).
static func make_why(state: Dictionary, ctx: SimContext, kind: String, n := 1) -> String:
	return _free(state) if _free(state) != "" else Works.build_why(state, ctx, kind, n)


static func make(state: Dictionary, ctx: SimContext, kind: String, n := 1) -> Dictionary:
	var why := make_why(state, ctx, kind, n)
	return _no(why) if why != "" else _ok(state, Works.build(state, ctx, kind, n))


## R6B: why nobody can cut timber or straw here and now.
static func cut_why(state: Dictionary, ctx: SimContext, good: String) -> String:
	return _free(state) if _free(state) != "" else Works.cut_why(state, ctx, good)


static func cut(state: Dictionary, ctx: SimContext, good: String) -> Dictionary:
	var why := cut_why(state, ctx, good)
	return _no(why) if why != "" else _ok(state, Works.cut(state, ctx, good))


static func stop_work(state: Dictionary, ctx: SimContext) -> Dictionary:
	if _free(state) != "":
		return _no(_free(state))
	if Works.job(state).is_empty():
		return _no("no_work")
	Works.stop(state, ctx)
	return _ok(state)


## R6B: a deal with a village or a merchant beside the company (Trade.quote says what it would do).
static func deal(state: Dictionary, ctx: SimContext, who: String, lines: Dictionary) -> Dictionary:
	if _free(state) != "":
		return _no(_free(state))
	var q := Trade.deal(state, ctx, who, lines)
	return _ok(state, {"cost": q.cost, "gain": q.gain, "items": q["items"]}) if q.ok else _no(q.why)


## R6A: sends `ids` out after the game of the ground the company stands on (Hunting).
static func hunt(state: Dictionary, ctx: SimContext, kind: String, ids: Array) -> Dictionary:
	if _free(state) != "":
		return _no(_free(state))
	var why := Hunting.why_not(state, ctx, kind, ids)
	if why != "":
		return _no(why)
	Hunting.go(state, ctx, kind, ids)
	return _ok(state, {"hours": ctx.rules.hunting.species[kind].hours, "n": ids.size()})


## R6A: the horn calls the hunters in, with nothing.
static func end_hunt(state: Dictionary, ctx: SimContext) -> Dictionary:
	if _free(state) != "":
		return _no(_free(state))
	if Hunting.away(state).is_empty():
		return _no("nobody")
	Hunting.call_back(state, ctx)
	return _ok(state)


## R6A: something other than a fight with the bandits in front of us (Outlaws.terms: pay, silver, warn, join).
static func settle(state: Dictionary, ctx: SimContext, how: String) -> Dictionary:
	return Outlaws.settle(state, ctx, how)


## R6A: a word with the travellers beside the company: "ask" or "give".
static func greet(state: Dictionary, ctx: SimContext, how: String) -> Dictionary:
	return _no(_free(state)) if _free(state) != "" else Outlaws.greet(state, ctx, how)


## R4: a hurt man is told to fight the next battle all the same (or let off again). He goes in as he is, and remembers it.
static func call_up(state: Dictionary, ctx: SimContext, warrior_id: String, on: bool) -> Dictionary:
	if _free(state) != "":
		return _no(_free(state))
	var w := Company.warrior(state, warrior_id)
	if w.is_empty() or Company.is_fit(ctx, w):
		return _no("unknown")
	if on and float(w.health) < float(ctx.rules.health.call_above):
		return _no("too_hurt")
	w["called"] = on
	return _ok(state)


## R4: divides the spoils of the last battles, once (Spoils.why says what a plan may hold).
static func divide(state: Dictionary, ctx: SimContext, plan: Dictionary) -> Dictionary:
	if _free(state) != "":
		return _no(_free(state))
	var why := Spoils.why(state, ctx, plan)
	if why != "":
		return _no(why)
	return _ok(state, {"outcome": Spoils.divide(state, ctx, plan)})


static func set_group(state: Dictionary, ctx: SimContext, warrior_id: String, group: int) -> Dictionary:
	if _free(state) != "":
		return _no(_free(state))
	var w := Company.warrior(state, warrior_id)
	if w.is_empty() or group < 1 or group > int(ctx.rules.company.max_groups):
		return _no("invalid")
	if int(w.group) == group:
		return {"ok": true, "why": ""}
	w.group = group
	w["group_service"] = 0  # keep personal XP, relearn teamwork in the new band
	return _ok(state)


## Resolves the pending encounter with a provider and applies the result once.
static func fight(state: Dictionary, ctx: SimContext, provider: TacticalProvider) -> Dictionary:
	var req: Variant = state.encounter.pending
	if req == null:
		return _no("no_pending")
	var result := provider.resolve(req)
	var out := Encounters.apply(state, ctx, result)
	out["result"] = result
	return out

