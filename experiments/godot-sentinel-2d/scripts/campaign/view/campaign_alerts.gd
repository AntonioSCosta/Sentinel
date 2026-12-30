class_name CampaignAlerts
extends RefCounted
## R5D: what needs the player's eye now, worst first: [{key, args, tone, go}], where `go` is the command a click on it gives.
## Everything here the company has seen, been told or can count for itself (the same facts the place panel, the chronicle
## and the map already show); a garrison far away speaks through its messengers. Reads the state and decides nothing.

const MAX := 6
const DAY := 24.0
const LATELY := 6.0     ## h a convoy that was seen or heard of is still worth a word


static func now(state: Dictionary, ctx: SimContext) -> Array:
	var bad := []
	var warn := []
	var good := []
	var h := float(state.hours)
	for s in state.settlements:
		if s.raid == null or not Exploration.knows(state, s.id):
			continue
		var p := Rome.party(state, str(s.raid.by))
		var on := Garrison.guards(state, s.id).size()
		if s.raid.kind == "siege":
			bad.append(_a("siege", {"id": s.id}, "bad", ["select", [s.id]]))
		elif s.raid.state == "underway" and p.get("goal", {}).get("ends") != null:
			bad.append(_a("raid.garrison" if on > 0 else "raid.now", {"id": s.id, "n": on, "hours": maxi(1, ceili(float(p.goal.ends) - h))}, "bad", ["select", [s.id]]))
		else:
			bad.append(_a("raid.coming", {"id": s.id, "kind": s.raid.kind}, "bad", ["select", [s.id]]))
	for e in Chronicle.since(state, h - 2.0 * DAY):
		if e.code in ["garrison_held", "garrison_broken", "garrison_hid", "guards_starving", "guards_unwelcome"]:
			(good if e.code == "garrison_held" else bad).append(_a(e.code, {"id": e.args.id}, "good" if e.code == "garrison_held" else "bad", ["villages", [e.args.id]]))
	for e in Chronicle.since(state, h - DAY):
		if e.code == "men_wavering":
			warn.append(_a("waver", {"n": e.args.n}, "warn", ["roster", ["men"]]))
		elif e.code == "deserted":
			warn.append(_a("deserted", {"name": e.args.name}, "warn", ["roster", ["gone"]]))
	for id in state.intel.known:
		var k: Dictionary = state.intel.known[id]
		if float(k.h) == h and k.get("how", "") == "seen":
			if k.get("kind", "") == "travellers":
				if Outlaws.beside(state, ctx).get("id", "") == id:
					good.append(_a("travellers.beside", {}, "good", ["meet", []]))
				continue
			if k.get("kind", "") == "merchant":     # R6B
				var beside: bool = id in Trade.partners(state, ctx)
				good.append(_a("merchant.beside" if beside else "merchant", {"with": id}, "good", ["market", [id]] if beside else ["follow", [id]]))
				continue
			if k.get("loaded", false):     # R6A.1
				if not state.company.has("waylay"):
					good.append(_a("convoy", {"with": id, "men": k.men}, "good", ["quarry", [id]]))
				continue
			var after: bool = k.get("goal", "") == "pursue"
			if k.get("kind", "") == "bandit":
				(bad if after else warn).append(_a("bandits.after" if after else "bandits", {"with": id, "men": k.men}, "bad" if after else "warn", []))
				continue
			(bad if after else warn).append(_a("hunted" if after else "romans", {"with": id, "men": k.men}, "bad" if after else "warn", []))
		elif k.get("loaded", false) and h - float(k.h) < LATELY and not state.company.has("waylay") and Rome.party(state, id).get("active", false):
			good.append(_a("convoy.late", {"with": id, "ago": int(h - float(k.h))}, "good", ["quarry", [id]]))
	var days := food_days(state, ctx)
	if days <= 5:
		(bad if days <= 2 else warn).append(_a(["food.none", "food.one"][days] if days < 2 else "food", {"n": days}, "bad" if days <= 2 else "warn", ["roster", ["stores"]]))
	if days <= 5 and Hunting.on(ctx) and not Company.hunted(state, ctx) and Hunting.away(state).is_empty() and not Clock.is_night(ctx, h):     # R6A: hungry, with meat about
		var signs: Dictionary = state.intel.get("game", {}).get(Hunting.key(Hunting.ground_of(ctx, Vision.company_pos(state))), {})
		for k in ["deer", "boar", "hare"]:
			if signs.get(k, "none") == "plenty":
				good.append(_a("game", {"game": k}, "good", ["hunt", []]))
				break
	if Spoils.due(state, ctx):
		warn.append(_a("spoils", {}, "warn", ["spoils", []]))
	for s in state.settlements:
		var ready := Garrison.men_at(state, s.id).filter(func(w): return not Garrison.is_guard(w) and Company.is_fit(ctx, w.get("word", w)))
		if not ready.is_empty():
			good.append(_a("ready.one" if ready.size() == 1 else "ready", {"id": s.id, "n": ready.size(), "name": ready[0].name}, "good", ["villages", [s.id]]))
	for a in Resistance.heard(state):     # R9-A
		var left := int(a.until) - Clock.day_of(h)
		if a.state == "offered":
			warn.append(_a("ask.new", {"id": a.from, "ask": a.kind}, "warn", ["villages", [a.from]]))
		elif left <= 2 and a.kind != "distance":
			warn.append(_a("ask.due.one" if left <= 1 else "ask.due", {"id": a.from, "ask": a.kind, "n": left}, "warn", ["villages", [a.from]]))
	var out := []
	for a in bad + warn + good:
		if not out.any(func(o): return o.key == a.key and o.args == a.args):
			out.append(a)
	return out.slice(0, MAX)


static func _a(key: String, args: Dictionary, tone: String, go: Array) -> Dictionary:
	return {"key": key, "args": args, "tone": tone, "go": go}


## Whole days the company can eat for on the ground it stands on.
static func food_days(state: Dictionary, ctx: SimContext) -> int:
	return int(float(state.company.food) / maxf(Company.food_per_day(state, ctx, ctx.region.kind_at(Region.cell_of(Vision.company_pos(state)))), 0.1))


static func say(a: Dictionary, strings: Strings, ctx: SimContext) -> String:
	var args := {}
	for k in a.args:
		if k == "game":
			args[k] = strings.t("game." + str(a.args[k]))
			continue
		if k == "ask":
			args[k] = strings.t("ask.name." + str(a.args[k]))
			continue
		args[k] = strings.name_of(ctx, str(a.args[k])) if k in ["id", "with"] else (strings.t("raid." + str(a.args[k])) if k == "kind" else a.args[k])
	return strings.t("alert." + str(a.key), args)
