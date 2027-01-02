class_name Interactions
extends RefCounted
## What the band can do at a place (V3 P4): the rules behind the contextual action panel beside a site. The list
## depends on the place's kind and on the simulation (distance, posture, raids, night, what is left to find, silver).
## Presentation is not decided here: each action is {id, icon, enabled, why}; the view (provisional now, Astra's later)
## turns icons and ids into pictures and short English labels (strings.json `act.<id>`, `why.<why>`).
## Every action runs an existing command, so the panel adds no rules of its own beyond `services`.

const ICONS := {"enter": "door", "recruit": "spear", "trade": "grain", "rest": "fire", "treat": "herb", "smith": "anvil",
	"ask": "ear", "help": "hand", "leave_wounded": "herb", "provisions": "grain", "council": "fire", "shelter": "cave", "investigate": "eye", "scout": "eye", "free": "chain", "assault": "spear", "leave": "path"}


## Actions for site `id`, in display order. Empty when the site is not known.
static func available(state: Dictionary, ctx: SimContext, id: String) -> Array:
	if not ctx.region.sites.has(id) or not Exploration.knows(state, id):
		return []
	var site: Dictionary = ctx.region.sites[id]
	var here := Vision.company_pos(state).distance_to(ctx.region.site_pos(id)) <= 1.0
	var busy := Commands._free(state) != "" or state.get("locations", {}).get("pending") != null
	var out := []
	match str(site.kind):
		"village", "castro":
			var s := Settlements.by_id(state, id)
			var gone: bool = s.situation == "burnt"
			var serves: bool = not ctx.rules.services.no_service.has(s.posture) and not gone
			var price := Settlements.food_price(ctx, s, state.company)
			var lim := Settlements.recruit_limit(ctx, s, Company.spare_items(state, ctx, "weapon").size())
			out.append(_a("recruit", int(s.volunteers) > 0 or int(lim.limit) > 0, "no_recruits" if lim.why == "" else str(lim.why)))
			out.append(_a("trade", price >= 0.0 and Settlements.spare_food(s) >= 1.0, "refuses" if price < 0.0 else "no_spare"))
			if Settlements.profile(ctx, id).has("smith"):
				var ready := not Trade.on(state, ctx) or Trade.stock(s, smith_item(state, ctx, id)) > 0
				out.append(_a("smith", serves and ready and int(state.company.silver) >= smith_price(state, ctx, id), "refuses" if not serves else ("no_silver" if ready else "no_stock")))
			if not ctx.rules.has("valley") or site.kind == "village":
				var wounded := _wounded(state, ctx)
				var reason := "refuses" if not serves else ("no_wounded" if wounded == 0 else "")
				if reason == "" and state.company.silver < ctx.rules.services.treat_silver:
					reason = "no_silver"
				if reason == "" and ctx.rules.has("valley") and state.company.food < wounded * ctx.rules.valley.care_food:
					reason = "no_meals"
				out.append(_a("treat", reason == "", reason))
			if state.company.warriors.any(func(w): return w.archetype != "chefe" and not Company.is_fit(ctx, w)):
				out.append(_a("leave_wounded", s.raid == null and Company._in_haven(state, ctx, ctx.region.site_pos(id)), "cannot_nurse"))
			out.append(_a("ask", serves and int(state.company.silver) >= int(ctx.rules.services.ask_silver) and int(s.get("ask_day", -1)) != Clock.day_of(state.hours),
				"refuses" if not serves else ("asked" if int(s.get("ask_day", -1)) == Clock.day_of(state.hours) else "no_silver")))
			out.append(_a("help", not gone and int(s.get("help_day", -9)) != Clock.day_of(state.hours), "helped"))
			if Company._in_haven(state, ctx, ctx.region.site_pos(id)) or (ctx.rules.has("valley") and site.kind == "village" and serves):
				out.append(_a("rest", true, ""))
			for service in ["provisions", "council"]:
				var why := Commands.village_service_why(state, ctx, id, service)
				out.append(_a(service, why == "", why))
			var scene := str(Settlements.profile(ctx, id).get("local_scene", ""))
			out.append(_a("enter", scene != "" and not gone, "destroyed" if gone else "scene_later"))   # V0.10a: a village is walked
		"fort":
			out.append(_a("scout", Vision.company_pos(state).distance_to(ctx.region.site_pos(id)) <= float(ctx.rules.company.scout_km), "too_far"))
			if not Locations.spec(ctx, id).is_empty():
				var why := Locations.why_not(state, ctx, id)
				out.append(_a("free", why == "", why))
			if ctx.rules.has("valley"):
				var why_not := Encounters.assault_why(state, ctx, id)
				out.append(_a("assault", why_not == "", why_not))
		_:
			if site.kind in ["refuge", "cave"]:
				out.append(_a("shelter", true, ""))
			if not Locations.spec(ctx, id).is_empty():
				var why := Locations.why_not(state, ctx, id)
				# a place with a playable scene is entered and walked; the others are searched
				out.append(_a("enter" if Locations.scene_of(ctx, id) != "" else "investigate", why == "", why))
	out.append(_a("leave", true, ""))
	for a in out:   # the panel only acts where the band stands (scouting reaches further), and never mid-encounter
		if a.id == "leave":
			continue
		if busy:
			a.enabled = false
			a.why = "busy"
		elif not here and a.id != "scout":
			a.enabled = false
			a.why = "too_far"
	return out


static func _a(id: String, ok: bool, why: String) -> Dictionary:
	return {"id": id, "icon": ICONS[id], "enabled": ok, "why": "" if ok else why}


static func _wounded(state: Dictionary, ctx: SimContext) -> int:
	return state.company.warriors.filter(func(w): return float(w.health) < 100.0 and not Company.is_fit(ctx, w)).size()


## The next piece a smith village forges (its list in turn) and its price in silver: value times the markup.
static func smith_item(state: Dictionary, ctx: SimContext, id: String) -> String:
	var items: Array = Settlements.profile(ctx, id).smith.items
	var s := Settlements.by_id(state, id)
	for i in items.size():     # R6B: the next one he has made; with none ready, the one he would sell next
		var kind: String = items[(int(s.get("smith_sold", 0)) + i) % items.size()]
		if not Trade.on(state, ctx) or Trade.stock(s, kind) > 0:
			return kind
	return items[int(s.get("smith_sold", 0)) % items.size()]


static func smith_price(state: Dictionary, ctx: SimContext, id: String) -> int:
	if Trade.on(state, ctx):
		return ceili(maxf(0.0, Trade.buy_price(state, ctx, Settlements.by_id(state, id), smith_item(state, ctx, id))) - 0.0001)
	return ceili(float(ctx.rules.items[smith_item(state, ctx, id)].value) * float(ctx.rules.services.smith_markup))


## Runs action `action` at site `id`. Returns the command's {ok, why, ...}. `resolver` plays location visits.
static func run(state: Dictionary, ctx: SimContext, id: String, action: String, resolver: Variant = null) -> Dictionary:
	if action.begins_with("war_"):
		return War.act(state, ctx, id, action)
	if action.begins_with("res_"):     # R9-A
		return Resistance.act(state, ctx, id, action)
	var offered := false
	for a in available(state, ctx, id):
		if a.id == action:
			if not a.enabled:
				return {"ok": false, "why": a.why}
			offered = true
			break
	if not offered:
		return {"ok": false, "why": "unknown"}
	if action == "enter" and ctx.region.sites[id].kind in ["village", "castro"]:
		return {"ok": true, "why": "", "scene": str(Settlements.profile(ctx, id).local_scene)}   # the view opens it (VillageScene2D)
	match action:
		"recruit":
			return Commands.recruit(state, ctx, id, 2)
		"trade":
			return Commands.buy_food(state, ctx, id, 5)
		"smith":
			return Commands.buy_arms(state, ctx, id)
		"treat":
			return Commands.treat(state, ctx, id)
		"leave_wounded":
			return Commands.leave_wounded(state, ctx, id)
		"ask":
			return Commands.ask(state, ctx, id)
		"help":
			return Commands.help(state, ctx, id)
		"provisions", "council":
			return Commands.village_service(state, ctx, id, action)
		"rest", "shelter":
			return Commands.rest(state)
		"scout":
			return Commands.scout(state, ctx, id)
		"assault":
			Encounters.assault(state, ctx, id)
			return {"ok": true, "why": ""}
		"investigate", "free", "enter":
			return Commands.investigate(state, ctx, id, resolver if resolver != null else AbstractLocationResolver.new())
		"leave":
			return {"ok": true, "why": ""}
	return {"ok": false, "why": "unknown"}

