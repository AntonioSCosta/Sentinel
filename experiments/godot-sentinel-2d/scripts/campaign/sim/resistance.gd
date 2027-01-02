class_name Resistance
extends RefCounted
## R9-A: what the communities ask of Viriato, what he promised them, and what they owe him for it. Nothing here is a second
## diplomacy: trust, fear, posture, stores, young men, raids and bandits are the ones the rest of the simulation moves; a request
## is only one of those facts said out loud by whoever suffers it, and it is over when the fact changes. The rest (who supports
## us, who is under pressure, who could help) is read from them each time it is asked. `state.resist` (optional: older saves get
## an empty one): {n, asks, log, owed: {id: n}, cool: {id: day}, seen: {id: day}, asked: {id: day}}. Works for any
## settlements the state holds. No dice: the same world always asks the same things. Numbers: rules.resistance (micro.json).

const KINDS := ["bread", "guard", "captives", "bandits", "timber", "distance"]     ## the most pressing first
const HARD := ["siege", "raid", "target", "reprisal", "levy"]     ## threats somebody could stand against
const FRIENDS := ["amiga", "comprometida"]


static func on(state: Dictionary) -> bool:
	return state.has("resist")


static func init(state: Dictionary, ctx: SimContext) -> void:
	if not ctx.rules.has("resistance"):
		return
	Warbands.init(state, ctx)
	if not on(state):
		state["resist"] = {"n": 0, "asks": [], "log": [], "owed": {}, "cool": {}, "seen": {}, "asked": {}}


# --- reading a community --------------------------------------------------------------------------------------------

## The open request of `id`, or {}. One at a time: people with two troubles speak of the worse one.
static func ask_of(state: Dictionary, id: String) -> Dictionary:
	if on(state):
		for a in state.resist.asks:
			if a.from == id:
				return a
	return {}


## The requests the company has heard, promised ones first.
static func heard(state: Dictionary) -> Array:
	if not on(state):
		return []
	var out: Array = state.resist.asks.filter(func(a): return a.heard)
	return out.filter(func(a): return a.state == "promised") + out.filter(func(a): return a.state != "promised")


static func owed(state: Dictionary, id: String) -> int:
	return int(state.resist.owed.get(id, 0)) if on(state) else 0


## What hangs over a community, worst first, as the campaign already knows it: codes of `ui.res.pressure.*`.
static func pressure(state: Dictionary, ctx: SimContext, s: Dictionary) -> Array:
	var out := []
	var threat := threat_of(state, s)
	if threat != "":
		out.append(threat)
	if s.situation == "punished":
		out.append("punished")
	if held(state, ctx, s.id) > 0:
		out.append("captives")
	if s.hungry:
		out.append("hungry")
	if on(state) and Clock.day_of(state.hours) - int(state.resist.seen.get(s.id, -99)) <= int(ctx.rules.resistance.seen_days):
		out.append("seen")
	if float(s.fear) > float(s.trust) + 10.0:
		out.append("afraid")
	return out


## Rome's next move against it, as announced or under way: a War.status, "raid" where there is no such campaign, or "".
static func threat_of(state: Dictionary, s: Dictionary) -> String:
	if War.on(state) and s.id in War.IDS:
		var st := War.status(state, s.id)
		return st if st in HARD + ["submitted", "offer"] else ""
	return "raid" if s.raid != null else ""


## Men of `id` the praetor holds.
static func held(state: Dictionary, _ctx: SimContext, id: String) -> int:
	return int(state.rome.get("captives", {}).get(id, 0))


## Where it stands in one word: lost | pressed | supports | friendly | neutral | wary.
static func stance(state: Dictionary, s: Dictionary) -> String:
	if s.situation == "burnt" or s.posture == "colabora" or War.gave_in(state, s.id):
		return "lost"
	if threat_of(state, s) in HARD:
		return "pressed"
	if War.sworn(state, s.id) or s.posture == "comprometida":
		return "supports"
	return {"amiga": "friendly", "receosa": "wary"}.get(s.posture, "neutral")


## The network, one line to each known community: everything derived, nothing kept.
static func network(state: Dictionary, ctx: SimContext) -> Array:
	return state.settlements.filter(func(s): return Exploration.knows(state, s.id)).map(func(s): return profile(state, ctx, s))


## A community as a political body, for the view, the tests and whatever later reads the resistance.
static func profile(state: Dictionary, ctx: SimContext, s: Dictionary) -> Dictionary:
	var ident := Settlements.identity(ctx, s)
	var ask := ask_of(state, s.id)
	return {"id": s.id, "leader": ident.chief.name, "trait": ident.chief.trait, "office": ident.office, "families": int(s.families), "food": int(s.food),
		"spare": floori(Settlements.spare_food(s)), "youth": Settlements.youth(ctx, s), "militia": Garrison.militia(ctx, s), "guards": Garrison.guards(state, s.id).size(),
		"band": Warbands.of(state, s.id).get("id", ""), "posture": s.posture, "stance": stance(state, s), "pressure": pressure(state, ctx, s),
		"wants": wants(state, ctx, s).map(func(w): return w.kind), "ask": ask.get("id", "") if ask.get("heard", false) else "", "owed": owed(state, s.id),
		"helps": favours(state, ctx, s.id).filter(func(o): return o.why in ["", "too_far"]).map(func(o): return o.id)}


# --- what they ask --------------------------------------------------------------------------------------------------

## What the community really needs today and we could do something about, the most pressing first: [{kind, n, ...}]. Every line
## is a fact of the simulation; when it stops being true the request made of it is over.
static func wants(state: Dictionary, ctx: SimContext, s: Dictionary) -> Array:
	var r: Dictionary = ctx.rules.resistance
	var out := []
	if s.situation == "burnt" or s.posture == "colabora" or War.gave_in(state, s.id):
		return out
	var short := ceili(float(s.families) * float(r.bread_below) - float(s.food))
	if s.hungry or short > 0:
		out.append({"kind": "bread", "n": clampi(short + 4, int(r.bread_least), int(r.bread_most))})
	if s.raid == null and Garrison.limit(state, ctx, s) >= int(r.guard_men) and Garrison.guards(state, s.id).is_empty() and Warbands.guarding(state, ctx, s.id).is_empty() \
			and (threat_of(state, s) in ["target", "reprisal", "levy"] or _robbed_lately(state, ctx, s.id)):
		out.append({"kind": "guard", "n": int(r.guard_men), "days": int(r.guard_days)})
	if held(state, ctx, s.id) > 0:
		out.append({"kind": "captives", "n": held(state, ctx, s.id)})
	for p in state.get("bands", []):
		if p.active and p.kind == "bandit" and p.robbed.has(s.id) and float(p.get("warned", 0.0)) <= float(state.hours):
			out.append({"kind": "bandits", "n": int(p.men), "with": p.id})
			break
	if s.situation == "punished" and int(s.until) - Clock.day_of(state.hours) > int(r.timber_days):
		out.append({"kind": "timber", "n": int(r.timber)})
	if on(state) and not War.sworn(state, s.id) and float(s.fear) >= float(r.distance_fear) and Clock.day_of(state.hours) - int(state.resist.seen.get(s.id, -99)) <= 1:
		out.append({"kind": "distance", "n": int(r.distance_days)})
	return out


static func _robbed_lately(state: Dictionary, ctx: SimContext, id: String) -> bool:
	return float(state.hours) - float(state.get("bands_stole", {}).get(id, -INF)) <= 24.0 * float(ctx.rules.resistance.robbed_days)


## Whether the need behind request `a` is still there.
static func _stands(state: Dictionary, ctx: SimContext, a: Dictionary, s: Dictionary) -> bool:
	match str(a.kind):
		"bread": return s.hungry or float(s.food) < float(s.families) * float(ctx.rules.resistance.bread_below)
		"captives": return held(state, ctx, s.id) > 0
		"timber": return s.situation == "punished"
		"guard": return threat_of(state, s) in HARD or _robbed_lately(state, ctx, s.id)
		"bandits":
			var p := Rome.party(state, a.with)
			return not p.is_empty() and p.active and p.robbed.has(s.id)
	return true


## Every day, after everything else has moved: word travels, promises run, and somebody may speak up.
static func day(state: Dictionary, ctx: SimContext) -> void:
	if not on(state) or state.over != null:
		return
	var r: Dictionary = ctx.rules.resistance
	var d := Clock.day_of(state.hours)
	var last: Variant = state.rome.last_sighting
	for s in state.settlements:
		if last != null and float(state.hours) - float(last.h) <= 24.0 and Vector2(last.pos[0], last.pos[1]).distance_to(ctx.region.site_pos(s.id)) <= float(r.near_km):
			state.resist.seen[s.id] = d
	for a in state.resist.asks.duplicate():
		_run(state, ctx, a, d)
	if state.resist.asks.size() >= int(r.most) or d - int(state.resist.get("spoke", -99)) < int(r.gap_days):
		return
	var best := {}
	for s in state.settlements:
		if not ask_of(state, s.id).is_empty() or d - int(state.resist.cool.get(s.id, -99)) < int(r.cool_days) or not Exploration.knows(state, s.id):
			continue
		for w in wants(state, ctx, s):
			if best.is_empty() or KINDS.find(w.kind) < KINDS.find(best.kind):
				best = w.merged({"from": s.id})
			break
	if best.is_empty():
		return
	state.resist.n = int(state.resist.n) + 1
	state.resist["spoke"] = d
	var a := best.merged({"id": "req_%d" % state.resist.n, "day": d, "until": d + int(r.last_days[best.kind]), "state": "offered", "heard": false, "got": 0})
	state.resist.asks.append(a)
	_hear(state, ctx, a)


## Friends send a messenger; from the others we hear when we are about.
static func _hear(state: Dictionary, ctx: SimContext, a: Dictionary) -> void:
	var s := Settlements.by_id(state, a.from)
	if a.heard or not (s.posture in FRIENDS or Vision.company_pos(state).distance_to(ctx.region.site_pos(a.from)) <= float(ctx.rules.resistance.word_km)):
		return
	a.heard = true
	Chronicle.add(state, ctx, "ask_heard", {"id": a.from, "ask": a.kind, "n": a.n})


static func _run(state: Dictionary, ctx: SimContext, a: Dictionary, d: int) -> void:
	var s := Settlements.by_id(state, a.from)
	_hear(state, ctx, a)
	if stance(state, s) == "lost":
		_close(state, ctx, a, "moot")
		return
	if a.kind == "guard" and (Garrison.fit_guards(state, ctx, s.id).size() >= int(a.n) or not Warbands.guarding(state, ctx, s.id).is_empty()):
		a.got = int(a.got) + 1
		if int(a.got) >= int(a.days) or not _stands(state, ctx, a, s):
			_close(state, ctx, a, "done")
		return
	if not _stands(state, ctx, a, s):
		_close(state, ctx, a, "moot")
	elif a.kind == "distance" and a.state == "promised" and d >= int(a.since) + 1 + int(a.n):
		_close(state, ctx, a, "done")
	elif d >= int(a.until):
		if a.state == "promised":
			_close(state, ctx, a, "failed")
		else:     # nobody can be blamed for what he never heard, nor for having kept away without being thanked
			_close(state, ctx, a, "moot" if not a.heard or a.kind == "distance" and int(state.resist.seen.get(a.from, -99)) < int(a.day) else "ignored")


## Every tick: only a promise to keep away can be broken between one day and the next.
static func tick(state: Dictionary, ctx: SimContext) -> void:
	if not on(state):
		return
	for a in state.resist.asks:
		if a.kind == "distance" and a.state == "promised" and float(state.hours) >= float(a.from_h) \
				and Vision.company_pos(state).distance_to(ctx.region.site_pos(a.from)) <= float(ctx.rules.resistance.near_km):
			_close(state, ctx, a, "failed")
			return


## A request ends, once: it leaves the open list before anybody is thanked or blamed for it.
## done | failed (promised and not kept) | refused | ignored | moot (the need passed by itself).
static func _close(state: Dictionary, ctx: SimContext, a: Dictionary, how: String) -> void:
	var r: Dictionary = ctx.rules.resistance
	var d := Clock.day_of(state.hours)
	var s := Settlements.by_id(state, a.from)
	var promised: bool = a.state == "promised"
	state.resist.asks.erase(a)
	state.resist.cool[a.from] = d
	a.state = how
	a["closed"] = d
	a["promised"] = promised
	state.resist.log.append(a)
	if state.resist.log.size() > int(r.log):
		state.resist.log.pop_front()
	match how:
		"done":
			state.resist.owed[a.from] = mini(int(r.owed_most), owed(state, a.from) + (2 if promised else 1))
			Settlements.shift(state, ctx, s, float(r.kept_trust if promised else r.done_trust), 0.0, "kept_word" if promised else "helped_us")
			if a.kind == "timber":
				s.until = int(s.until) - int(r.timber_days)
			elif a.kind == "distance":
				Settlements.shift(state, ctx, s, 0.0, float(r.distance_relief), "left_in_peace")
				if War.on(state):
					state.war.suspect[a.from] = maxi(0, int(state.war.suspect.get(a.from, 0)) - 1)
		"failed":
			state.resist.owed[a.from] = 0
			Settlements.shift(state, ctx, s, float(r.broken_trust), 0.0, "broke_word")
		"ignored":
			Settlements.shift(state, ctx, s, float(r.ignored_trust), 0.0, "no_answer")
		"refused":     # a plain no costs nothing, except from those who swore with us; and nobody asks again sooner than if we had said nothing
			state.resist.cool[a.from] = int(a.until)
			if War.sworn(state, a.from):
				Settlements.shift(state, ctx, s, float(r.ignored_trust), 0.0, "said_no")
	if a.heard:
		Chronicle.add(state, ctx, "ask_" + ("kept" if how == "done" and promised else how), {"id": a.from, "ask": a.kind})


# --- what others tell it (hooks) -----------------------------------------------------------------------------------

## Bread was given to `s` (Commands.give_food).
static func fed(state: Dictionary, ctx: SimContext, s: Dictionary, n: int) -> void:
	var a := ask_of(state, s.id)
	if a.get("kind", "") == "bread":
		a.got = int(a.got) + n
		if int(a.got) >= int(a.n):
			_close(state, ctx, a, "done")


## The bandits who robbed `id` were beaten, warned off or taken in by us.
static func avenged(state: Dictionary, ctx: SimContext, id: String, band: String) -> void:
	var a := ask_of(state, id)
	if a.get("kind", "") == "bandits" and a.with == band:
		_close(state, ctx, a, "done")


## Men of `id` came home from the praetor's camp.
static func freed(state: Dictionary, ctx: SimContext, id: String) -> void:
	var a := ask_of(state, id)
	if a.get("kind", "") == "captives" and held(state, ctx, id) <= 0:
		_close(state, ctx, a, "done")


## What happened to `s` is talked about where people know it: how far a punishment frightens, and a defence gives heart.
static func talk(state: Dictionary, ctx: SimContext, s: Dictionary, code: String) -> void:
	if not on(state):
		return
	var by: Array = ctx.rules.resistance.talk[code]
	for x in state.settlements:
		if x.id != s.id and x.situation != "burnt" and ctx.region.site_pos(x.id).distance_to(ctx.region.site_pos(s.id)) <= float(ctx.rules.resistance.talk_km):
			Settlements.shift(state, ctx, x, float(by[0]), float(by[1]), code)


# --- what we answer, and what we ask of them ------------------------------------------------------------------------

static func _here(state: Dictionary, ctx: SimContext, id: String) -> bool:
	return Vision.company_pos(state).distance_to(ctx.region.site_pos(id)) <= 1.0


static func _o(id: String, why: String, args: Dictionary) -> Dictionary:
	return {"id": id, "enabled": why == "", "why": why, "args": args}


## The answers to a request we heard: [{id, enabled, why, args}]. A messenger carries a yes or a no from anywhere; goods have to
## be brought.
static func answers(state: Dictionary, ctx: SimContext, id: String) -> Array:
	var a := ask_of(state, id)
	if a.is_empty() or not a.heard or state.over != null:
		return []
	var out := []
	if a.state == "offered":
		out.append(_o("res_promise", Commands._free(state), {"ask": a.kind}))
		out.append(_o("res_refuse", Commands._free(state), {"ask": a.kind}))
	if a.kind in ["bread", "timber"]:
		var n := int(a.n) - int(a.got)
		var have := floori(float(state.company.food)) if a.kind == "bread" else int(state.company.get("materials", {}).get("timber", 0))
		var why := "too_far" if not _here(state, ctx, id) else (Commands._free(state) if Commands._free(state) != "" else ("" if have >= n else ("no_food" if a.kind == "bread" else "short_timber")))
		out.append(_o("res_give_" + a.kind, why, {"n": n}))
	return out


## What a friendly community would do for us, for what it owes us; past that it is asking too much, and costs `trust`.
static func favours(state: Dictionary, ctx: SimContext, id: String) -> Array:
	if not on(state) or state.over != null:
		return []
	var r: Dictionary = ctx.rules.resistance
	var s := Settlements.by_id(state, id)
	if s.is_empty():
		return []
	var all_why := Commands._free(state)
	if stance(state, s) == "lost" or not Warbands.willing(state, s):
		all_why = "need_allied"
	elif s.raid != null:
		all_why = "raided"
	elif Clock.day_of(state.hours) - int(state.resist.asked.get(id, -99)) < int(r.favour_days):
		all_why = "favour_recent"
	var spare := floori(Settlements.spare_food(s))
	var food := mini(int(r.favour_food), spare)
	var men := mini(2 - int(s.volunteers), Settlements.youth(ctx, s) - int(s.volunteers))
	var out := []
	for x in [["news", "", {}], ["food", "no_spare" if food < 3 or s.hungry else "", {"n": food}], ["men", "men_wait" if int(s.volunteers) >= 2 else ("youth" if men < 1 else ""), {"n": men}],
			["band", "" if War.sworn(state, id) or s.posture == "comprometida" else "need_sworn", {"n": Warbands.muster(ctx, s)}]]:
		if x[0] == "band" and not Warbands.of(state, id).is_empty():
			continue
		var why: String = all_why if all_why != "" else x[1]
		if why == "" and x[0] == "band" and int(x[2].n) < int(r.band_least):
			why = "youth"
		if why == "" and not _here(state, ctx, id):
			why = "too_far"
		var cost := int(r.favour_cost[x[0]])
		out.append(_o("res_" + x[0], why, x[2].merged({"cost": cost, "owed": owed(state, id), "trust": roundi(float(r.lean_trust) * maxi(0, cost - owed(state, id)))})))
	if r.has("muster") and not Warbands.of(state, id).has("term"):     # R9-B.1
		var call := Warbands.could_call(state, ctx, s)
		var no: String = all_why if all_why != "" else ("need_sworn" if not (War.sworn(state, id) or s.posture == "comprometida") else str(call.why))
		if no == "" and not _here(state, ctx, id):
			no = "too_far"
		var price := int(r.favour_cost.muster)
		out.append(_o("res_muster", no, {"n": call.n, "days": call.days, "food": call.food, "ours": call.ours, "cost": price, "owed": owed(state, id), "trust": roundi(float(r.lean_trust) * maxi(0, price - owed(state, id)))}))
	return out


static func act(state: Dictionary, ctx: SimContext, id: String, action: String) -> Dictionary:
	var o := {}
	for x in answers(state, ctx, id) + favours(state, ctx, id):
		if x.id == action:
			o = x
	if o.is_empty() or not o.enabled:
		return {"ok": false, "why": o.get("why", "unknown")}
	var a := ask_of(state, id)
	var s := Settlements.by_id(state, id)
	match action:
		"res_promise":
			a.state = "promised"
			a["since"] = Clock.day_of(state.hours)
			a["from_h"] = float(state.hours) + 24.0     # a day to be gone from their doors
			if a.kind == "distance":
				a.until = int(a.since) + 2 + int(a.n)
			Chronicle.add(state, ctx, "ask_promised", {"id": id, "ask": a.kind})
		"res_refuse":
			_close(state, ctx, a, "refused")
		"res_give_bread":
			return Commands.give_food(state, ctx, id, int(o.args.n))
		"res_give_timber":
			Company.stow(state, "timber", -int(o.args.n))
			s.helped_day = Clock.day_of(state.hours)
			_close(state, ctx, a, "done")
		_:
			_favour(state, ctx, s, action.trim_prefix("res_"), o.args)
	state.revision = int(state.revision) + 1
	return {"ok": true, "why": ""}


static func _favour(state: Dictionary, ctx: SimContext, s: Dictionary, what: String, args: Dictionary) -> void:
	state.resist.owed[s.id] = maxi(0, int(args.owed) - int(args.cost))
	state.resist.asked[s.id] = Clock.day_of(state.hours)
	if int(args.trust) != 0:
		Settlements.shift(state, ctx, s, float(args.trust), 0.0, "asked_too_much")
	var told := {"id": s.id, "n": int(args.get("n", 0))}
	match what:
		"news":     # what their herdsmen saw: parties that are really there
			var here := ctx.region.site_pos(s.id)
			told.n = 0
			for p in state.romans + Outlaws.all(state):
				if p.active and int(p.get("men", 0)) > 0 and not p.kind in ["travellers", "merchant"] and Rome.pos_of(p).distance_to(here) <= float(ctx.rules.resistance.news_km):
					Exploration._tell_party(state, p, "rumour")
					told.n += 1
		"food":
			s.food = float(s.food) - int(args.n)
			state.company.food = float(state.company.food) + int(args.n)
		"men":     # they wait at the village with their own weapon, like any volunteer (Commands.recruit counts them out)
			s.volunteers = int(s.volunteers) + int(args.n)
		"band", "muster":     # armed men in a village are seen, and Rome counts them against it
			if what == "muster":
				Warbands.call_out(state, ctx, s, int(args.n), int(args.days))
				told["days"] = int(args.days)
			else:
				told.n = int(Warbands.raise(state, ctx, s.id).men)
			Settlements.shift(state, ctx, s, 0.0, float(ctx.rules.resistance.band_fear), "armed_for_us")
			if War.on(state):
				state.war.suspect[s.id] = int(state.war.suspect.get(s.id, 0)) + 1
	Chronicle.add(state, ctx, "favour_" + what, told)
