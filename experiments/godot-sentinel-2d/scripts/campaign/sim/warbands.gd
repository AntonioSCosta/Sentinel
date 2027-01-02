class_name Warbands
extends RefCounted
## R9-A: the allied warbands, one per community at most: Penedo's (R2) and whatever other people raise beside us. They are not
## the company's men. Every one of them is a young man of his village (`away` counts him while he is out), whoever falls is gone
## from it for good, and nobody replaces him but another of its sons. `state.warbands`:
##   {id, home, leader, men, hurt, fallen, food, since, pos, path, task, target, until}
## `men` are alive, `hurt` of them cannot fight. task: "" (at home, or on the way there) | with | road | guard (`target`).
## R9-B.1, only while more of its village are called out for some days (`call_out`): term (the day they go home), base (how many it
## was before them), dead0. Numbers: rules.resistance.band_* and muster. Saves with R2's single `war.band` are converted once (`init`).


static func all(state: Dictionary) -> Array:
	return state.get("warbands", [])


## The warband of `home`, or {}.
static func of(state: Dictionary, home: String) -> Dictionary:
	for b in all(state):
		if b.home == home:
			return b
	return {}


static func by_id(state: Dictionary, id: String) -> Dictionary:
	for b in all(state):
		if b.id == id:
			return b
	return {}


static func fit(b: Dictionary) -> int:
	return maxi(0, int(b.men) - int(b.hurt))


static func at(b: Dictionary) -> Vector2:
	return Vector2(b.pos[0], b.pos[1])


static func at_home(ctx: SimContext, b: Dictionary) -> bool:
	return at(b).distance_to(ctx.region.site_pos(b.home)) <= 1.0


## A campaign saved before R9-A: Penedo's men were in `war.band` and nobody had counted them among its sons.
static func init(state: Dictionary, ctx: SimContext) -> void:
	if state.has("warbands"):
		return
	state["warbands"] = []
	var old: Variant = state.war.get("band") if War.on(state) else null
	if War.on(state):
		state.war.erase("band")
	for e in state.chronicle:
		if str(e.code).begins_with("war_band_"):
			e.args["from"] = "penedo"
			var to := str(e.code).trim_prefix("war_band_")
			if to in War.IDS:
				e.code = "war_band_guard"
				e.args["id"] = to
	if old == null:
		return
	var b := _new(ctx, "penedo", int(old.men), Clock.day_of(state.hours))
	for k in ["pos", "path", "task", "target", "until"]:
		b[k] = old[k]
	state.warbands.append(b)
	var s := Settlements.by_id(state, "penedo")
	s.away = mini(Settlements.youth_cap(ctx, s), int(s.away) + int(b.men))


static func _new(ctx: SimContext, home: String, men: int, day: int) -> Dictionary:
	var p := ctx.region.site_pos(home)
	var names: Array = ctx.campaign.names
	return {"id": "band_" + home, "home": home, "leader": str(names[absi(home.hash()) % names.size()]), "men": men, "hurt": 0, "fallen": 0, "food": 0.0,
		"since": day, "pos": [p.x, p.y], "path": [], "task": "", "target": "", "until": 0.0}


## How many `home` could send out now: never more than it has.
static func muster(ctx: SimContext, s: Dictionary) -> int:
	return mini(int(ctx.rules.resistance.band_men), Settlements.youth(ctx, s))


## The sons of `home` take up arms beside us, as many as it has (at most rules.band_men). {} when they would be too few.
static func raise(state: Dictionary, ctx: SimContext, home: String) -> Dictionary:
	var s := Settlements.by_id(state, home)
	var n := muster(ctx, s)
	if n < int(ctx.rules.resistance.band_least) or not of(state, home).is_empty():
		return {}
	s.away = int(s.away) + n
	s.volunteers = mini(int(s.volunteers), Settlements.youth(ctx, s))
	var b := _new(ctx, home, n, Clock.day_of(state.hours))
	state.warbands.append(b)
	return b


## They lay down their arms and are their village's again: the living, not the dead.
static func disband(state: Dictionary, ctx: SimContext, home: String) -> void:
	var b := of(state, home)
	if b.is_empty():
		return
	var s := Settlements.by_id(state, home)
	s.away = maxi(0, int(s.away) - int(b.men))
	s.food = float(s.food) + float(b.food)
	state.warbands.erase(b)
	Chronicle.add(state, ctx, "war_band_disbanded", {"from": home, "men": b.men})


## Whether its people still let it fight beside us.
static func willing(state: Dictionary, s: Dictionary) -> bool:
	return War.sworn(state, s.id) or s.posture in ["amiga", "comprometida"]


## `n` struck down in a fight nobody watched: half of them, rounded up, for good.
static func bleed(state: Dictionary, ctx: SimContext, b: Dictionary, n: int) -> void:
	n = mini(n, fit(b))
	var dead := ceili(n / 2.0)
	b.hurt = int(b.hurt) + n - dead
	fell(state, ctx, b, dead)


## `n` dead. They stay counted among those their village no longer has.
static func fell(state: Dictionary, ctx: SimContext, b: Dictionary, n: int) -> void:
	n = mini(n, int(b.men))
	b.men = int(b.men) - n
	b.hurt = mini(int(b.hurt), int(b.men))
	b.fallen = int(b.fallen) + n
	if b.has("term"):     # he was to be home in a week
		Settlements.shift(state, ctx, Settlements.by_id(state, b.home), float(ctx.rules.resistance.muster.grief) * n, 0.0, "sons_fell")
	if int(b.men) > 0:
		return
	state.warbands.erase(b)
	Chronicle.add(state, ctx, "war_band_lost", {"from": b.home, "n": b.fallen})
	Settlements.shift(state, ctx, Settlements.by_id(state, b.home), float(ctx.rules.resistance.band_lost_trust), 4.0, "band_lost")


# --- called out for some days (R9-B.1) -----------------------------------------------------------------------------

## The sons `s` would send out beside its warband, for so many days: {n, days, food, ours, why}. Some always stay with the herds and
## the walls. The village gives the bread it can spare above its winter reserve, and the company what is missing, down to two days of its own.
static func could_call(state: Dictionary, ctx: SimContext, s: Dictionary) -> Dictionary:
	var r: Dictionary = ctx.rules.resistance.muster
	var each := float(r.days) / float(ctx.campaign.men_per_food)
	var free := maxi(0, Settlements.youth(ctx, s) - int(s.volunteers) - ceili(Settlements.youth_cap(ctx, s) * float(r.stay)))
	var theirs := Settlements.spare_food(s)
	var ours := maxf(0.0, float(state.company.food) - 2.0 * Company.food_per_day(state, ctx, "plain"))
	var n := mini(free, floori((theirs + ours) / each))
	var b := of(state, s.id)
	var why := ""
	if not b.is_empty() and at(b).distance_to(ctx.region.site_pos(s.id)) > 1.5: why = "band_away"
	elif Clock.day_of(state.hours) < int(s.get("muster_rest", 0)): why = "muster_rest"
	elif free < int(r.least): why = "youth"
	elif n < int(r.least) or s.hungry: why = "no_spare"
	return {"n": n, "days": int(r.days), "food": ceili(minf(theirs, n * each)), "ours": ceili(maxf(0.0, n * each - theirs)), "why": why}


## `n` of them take up arms for `days`, in the warband of their village or as one if it has none.
static func call_out(state: Dictionary, ctx: SimContext, s: Dictionary, n: int, days: int) -> void:
	var d := Clock.day_of(state.hours)
	var b := of(state, s.id)
	if b.is_empty():
		b = _new(ctx, s.id, 0, d)
		state.warbands.append(b)
	var bread := n * days / float(ctx.campaign.men_per_food)
	var theirs := minf(Settlements.spare_food(s), bread)
	s.away = int(s.away) + n
	s.food = float(s.food) - theirs
	state.company.food = maxf(0.0, float(state.company.food) - (bread - theirs))
	b.merge({"base": int(b.men), "dead0": int(b.fallen), "term": d + days, "men": int(b.men) + n, "food": float(b.food) + bread}, true)
	if b.task == "with":
		b.until = maxf(float(b.until), float(state.hours) + days * 24.0)
	s["muster_rest"] = d + days + int(ctx.rules.resistance.muster.rest)


## The days are over and they are home: the living go back to their fields, with what bread is left.
static func _dismiss(state: Dictionary, ctx: SimContext, b: Dictionary) -> void:
	var s := Settlements.by_id(state, b.home)
	var n := maxi(0, int(b.men) - int(b.base))
	s.away = maxi(0, int(s.away) - n)
	s.food = float(s.food) + float(b.food)
	Chronicle.add(state, ctx, "muster_home", {"id": b.home, "n": n, "dead": int(b.fallen) - int(b.dead0)})
	b.men = int(b.men) - n
	b.hurt = mini(int(b.hurt), int(b.men))
	b.food = 0.0
	for k in ["base", "dead0", "term"]: b.erase(k)
	if int(b.men) == 0:
		state.warbands.erase(b)


## Whether they eat their own bread today, beside us or not.
static func _own_bread(ctx: SimContext, b: Dictionary) -> bool:
	return b.has("term") and float(b.food) >= int(b.men) / float(ctx.campaign.men_per_food)


# --- the clock ------------------------------------------------------------------------------------------------------

## Every tick: they walk the map, strike a weak convoy or turn a patrol away from a village.
static func tick(state: Dictionary, ctx: SimContext, dt: float) -> void:
	for b in all(state).duplicate():
		_tick(state, ctx, b, dt)


static func _tick(state: Dictionary, ctx: SimContext, b: Dictionary, dt: float) -> void:
	if b.task == "with":      # R5C: they march behind the company, wherever it goes
		var to := Vision.company_pos(state)
		if b.path.is_empty() and at(b).distance_to(to) > 0.4 or not b.path.is_empty() and Vector2(b.path[-1][0], b.path[-1][1]).distance_to(to) > 1.0:
			b.path = ctx.region.path(at(b), to, "lus", {})
	if b.task == "" and b.path.is_empty():
		return
	Rome.walk(ctx, b, dt, (4.4 if b.task == "with" else 3.6) * float(ctx.region.terrain_at(at(b)).speed) * float(ctx.rules.travel.pace))
	if b.task == "":
		return
	if float(state.hours) >= float(b.until) or fit(b) < 3:
		Chronicle.add(state, ctx, "war_band_home", {"from": b.home, "men": b.men})
		_send(state, ctx, b, "", "")
		return
	for p in state.romans:
		if not p.active or int(p.men) <= 0 or at(b).distance_to(Rome.pos_of(p)) > 1.3:
			continue
		if b.task == "road" and p.kind == "convoy" and p.goal.kind == "travel" and Vision._loaded(p) and not p.cargo.get("robbed", false):     # once each: what is left is not worth an ambush
			_strike(state, ctx, b, p)
			return
		if b.task == "guard" and p.kind == "patrol" and p.goal.kind == "raid" and p.goal.village == b.target:
			var s := Settlements.by_id(state, b.target)
			bleed(state, ctx, b, SimRng.int_in(state, 1, 2))
			p.men = maxi(1, int(p.men) - 3)
			s.raid = null
			Rome.set_goal(p, {"kind": "return"})
			Rome.gain(state, ctx, "patrulha")
			if War.on(state):
				state.war.deeds[b.target] = true
			Settlements.shift(state, ctx, s, 8.0, -6.0, "defended")
			Chronicle.add(state, ctx, "war_band_held", {"from": b.home, "id": b.target})
			return


## A convoy on the road, with nobody of ours there.
static func _strike(state: Dictionary, ctx: SimContext, b: Dictionary, p: Dictionary) -> void:
	if int(p.men) > fit(b) * 2 or War.scouted(state, ctx, at(b)):     # R5E: Rome searches that ground for them as it does for us
		Chronicle.add(state, ctx, "war_band_beaten", {"from": b.home, "men": p.men})
		bleed(state, ctx, b, 2)
	else:
		var food := floorf(float(p.cargo.food) * 0.7)
		p.cargo.food = float(p.cargo.food) - food
		p.cargo["robbed"] = true
		p.men = maxi(1, int(p.men) - 2)
		var share := floorf(food * 0.3)
		state.company.food = float(state.company.food) + share
		var home := Settlements.by_id(state, b.home)
		home.food = float(home.food) + food - share     # R9-A: what is not ours goes home with them
		state.rome.route_guard_until = Clock.day_of(state.hours) + int(ctx.rules.logistics.route_guard_days)
		if War.on(state):
			War.struck(state, ctx, at(b))
		Rome.gain(state, ctx, "patrulha")
		Chronicle.add(state, ctx, "war_band_struck", {"from": b.home, "food": int(food), "share": int(share)})
		bleed(state, ctx, b, SimRng.int_in(state, 0, 2))
	_send(state, ctx, b, "", "")


## Every day: they eat, mend at home, and a son of the village now and then takes the place of one who fell.
static func day(state: Dictionary, ctx: SimContext) -> void:
	var r: Dictionary = ctx.rules.get("resistance", {})
	var d := Clock.day_of(state.hours)
	for b in all(state).duplicate():
		var s := Settlements.by_id(state, b.home)
		if not willing(state, s):
			disband(state, ctx, b.home)
			continue
		if b.has("term") and d >= int(b.term):
			if at_home(ctx, b):
				_dismiss(state, ctx, b)
				continue
			if b.task != "":
				Chronicle.add(state, ctx, "war_band_home", {"from": b.home, "men": b.men})
				_send(state, ctx, b, "", "")
		if at_home(ctx, b):
			if not b.has("term"):
				s.food = float(s.food) + float(b.food)     # what they did not eat on the road
				b.food = 0.0
			if d % int(r.band_mend_days) == 0 and int(b.hurt) > 0 and not s.hungry:
				b.hurt = int(b.hurt) - 1
			elif d % int(r.band_join_days) == 0 and int(b.men) < int(r.band_men) and Settlements.youth(ctx, s) > int(s.volunteers) and s.situation == "free":
				b.men = int(b.men) + 1
				s.away = int(s.away) + 1
			continue
		if beside(state, ctx, b) and not _own_bread(ctx, b):     # they eat from the company's stores (Company.food_per_day)
			continue
		var eat := int(b.men) / float(ctx.campaign.men_per_food)
		if float(b.food) < eat and b.task != "":
			Chronicle.add(state, ctx, "war_band_hungry", {"from": b.home})
			_send(state, ctx, b, "", "")
		b.food = maxf(0.0, float(b.food) - eat)


static func _send(state: Dictionary, ctx: SimContext, b: Dictionary, task: String, target: String) -> void:
	var to := ctx.region.site_pos(b.home)
	if task == "road":
		to = Vector2(ctx.rules.war.road_post[0], ctx.rules.war.road_post[1])
	elif task == "guard":
		to = ctx.region.site_pos(target)
	elif task == "with":
		to = Vision.company_pos(state)
	if task != "" and at_home(ctx, b):     # bread for the days they will be out, as far as their village has it to give
		var s := Settlements.by_id(state, b.home)
		var pack := minf(Settlements.spare_food(s), int(b.men) / float(ctx.campaign.men_per_food) * ceilf(float(ctx.rules.resistance.band_hours) / 24.0) - float(b.food))
		s.food = float(s.food) - maxf(0.0, pack)
		b.food = float(b.food) + maxf(0.0, pack)
	b.task = task
	b.target = target
	b.until = float(state.hours) + float(ctx.rules.resistance.band_hours)
	if b.has("term") and task == "with":     # for as long as they were called
		b.until = maxf(b.until, float(state.hours) + (int(b.term) - Clock.day_of(state.hours)) * 24.0)
	b.path = ctx.region.path(at(b), to, "lus", {})


# --- what they are worth to others ----------------------------------------------------------------------------------

## On the march with the company, and there.
static func beside(state: Dictionary, ctx: SimContext, b: Dictionary) -> bool:
	return b.task == "with" and at(b).distance_to(Vision.company_pos(state)) <= float(ctx.rules.encounter.get("ally_km", 0.0))


## R5C: allied men on the march with the company, who eat from its stores (R9-B.1: once the bread they brought is gone).
static func marching_with(state: Dictionary, ctx: SimContext) -> int:
	return all(state).reduce(func(n, b): return n + (int(b.men) if beside(state, ctx, b) and not _own_bread(ctx, b) else 0), 0)


## A warband set to guard `id` and standing in it, or {}.
static func guarding(state: Dictionary, ctx: SimContext, id: String) -> Dictionary:
	for b in all(state):
		if b.task == "guard" and b.target == id and fit(b) >= 3 and at(b).distance_to(ctx.region.site_pos(id)) <= 1.0:
			return b
	return {}


## Whether `men` bandits would think twice about robbing anybody at `where`: a warband as strong as they are is near.
static func covers(state: Dictionary, ctx: SimContext, where: Vector2, men: int) -> bool:
	return all(state).any(func(b): return b.task != "" and fit(b) >= men and at(b).distance_to(where) <= float(ctx.rules.encounter.get("ally_km", 0.0)))


## The home of a warband that sees `where` and would send us word, or "".
static func sees(state: Dictionary, ctx: SimContext, where: Vector2) -> String:
	for b in all(state):
		if b.task != "" and fit(b) >= 1 and at(b).distance_to(where) <= float(ctx.rules.resistance.band_sight_km):
			return b.home
	return ""


# --- orders ---------------------------------------------------------------------------------------------------------

## The orders the warband of `home` would take now, from wherever we are: [{id, key, enabled, why, args}]. A guard is offered
## for the nearest known communities, so the list stays short however large the region is.
static func orders(state: Dictionary, ctx: SimContext, home: String) -> Array:
	var b := of(state, home)
	if b.is_empty() or state.over != null:
		return []
	var out := []
	var weak := "band_weak" if fit(b) < 4 else ""
	var args := {"from": home, "men": fit(b)}
	var doors := "own_doors" if weak == "" and b.has("term") and Resistance.threat_of(state, Settlements.by_id(state, home)) in Resistance.HARD else weak     # they stand in front of them
	if b.task != "with" and ctx.rules.encounter.has("ally_km"):
		out.append({"id": "war_band_with", "enabled": doors == "", "why": doors, "args": args})
	if b.task != "road" and ctx.rules.get("war", {}).has("road_post"):
		var why: String = doors
		if why == "" and War.scouted(state, ctx, Vector2(ctx.rules.war.road_post[0], ctx.rules.war.road_post[1])):
			why = "road_searched"
		out.append({"id": "war_band_road", "enabled": why == "", "why": why, "args": args})
	var near: Array = state.settlements.filter(func(s): return Exploration.knows(state, s.id) and s.situation != "burnt" and not War.gave_in(state, s.id) \
		and not (b.task != "" and b.target == s.id) and ctx.region.site_pos(s.id).distance_to(ctx.region.site_pos(home)) <= float(ctx.rules.resistance.band_reach_km))
	near.sort_custom(func(x, y): return ctx.region.site_pos(x.id).distance_to(ctx.region.site_pos(home)) < ctx.region.site_pos(y.id).distance_to(ctx.region.site_pos(home)))
	for s in near.slice(0, 4):
		out.append({"id": "war_band_" + s.id, "key": "war_band_guard", "enabled": weak == "", "why": weak, "args": args.merged({"id": s.id})})
	return out


static func order(state: Dictionary, ctx: SimContext, home: String, action: String) -> Dictionary:
	for o in orders(state, ctx, home):
		if o.id != action:
			continue
		if not o.enabled:
			return {"ok": false, "why": o.why}
		var guard: bool = o.has("key")
		_send(state, ctx, of(state, home), "guard" if guard else action.trim_prefix("war_band_"), str(o.args.get("id", "")))
		state.revision = int(state.revision) + 1
		Chronicle.add(state, ctx, "war_band_guard" if guard else action, o.args)
		return {"ok": true, "why": ""}
	return {"ok": false, "why": "unknown"}
