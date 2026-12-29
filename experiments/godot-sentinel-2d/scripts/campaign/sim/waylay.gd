class_name Waylay
extends RefCounted
## R6A.1: an ambush laid ahead of a party the company knows of: see it, judge where it is going, choose the ground, go there
## and wait.
##
## Everything here comes from what the company knows (`state.intel`, the chronicle, the camps it has found) and from the lie of
## the land: where the party was last seen, which way it was walking, the road between there and the camp it is probably bound
## for. It never looks at where the party really is or what its orders are, so the guess can be wrong and the ambush can fail.
##
## The order is `state.company.waylay` {party, at, eta, near}: additive, absent when there is none.

const STEP := 1.0      ## km between two stretches of road that are looked at
const SPARE := 0.5     ## h the company wants to be there before them
const ROAD_AHEAD := 16 ## cells of road it is worth guessing at
const PATIENCE := 6.0  ## h it waits past the hour it expected them


## What is known of a party's journey: {known, age, seen, to, sure, road, wait}. `to`: the camp it is bound for, or "" (it keeps to its road); `sure`:
## somebody said so, rather than it being the road it was on; `road`: cells from where it was last seen to there; `wait`: why
## nothing can be said ("" | "unloaded" | "watch" | "nowhere").
static func read(state: Dictionary, ctx: SimContext, id: String) -> Dictionary:
	var k: Dictionary = state.intel.known.get(id, {})
	if k.is_empty():
		return {}
	var out := {"known": k, "age": float(state.hours) - float(k.h), "seen": k.how == "seen" and float(k.h) == float(state.hours), "to": "", "sure": false, "road": [], "wait": ""}
	if not k.get("loaded", false):
		out.wait = "unloaded"
		return out
	var told := _told(state, id)
	var from := Vector2(k.pos[0], k.pos[1])
	var shut: Array = ["ford"] if War.sworn(state, "vau") else []
	var way := Vector2(k.dir[0], k.dir[1]) if k.has("dir") else Vector2.ZERO
	if told == "" and way == Vector2.ZERO:
		out.wait = "watch"
		return out
	var best := 0.35     # it has to be walking that way, more or less
	for f in state.forts:
		if not Exploration.knows(state, f.id) or told != "" and f.id != told:
			continue
		var road := ctx.region.path(from, ctx.region.site_pos(f.id), "rom", {}, shut)
		if road.is_empty():
			continue
		var ahead: Array = road[mini(2, road.size() - 1)]
		var agrees := (Vector2(ahead[0], ahead[1]) - from).normalized().dot(way) if way != Vector2.ZERO else 1.0
		if agrees > best:
			best = agrees
			out.to = f.id
			out.road = road
			out.sure = told != ""
	if out.to == "":     # no camp we know of lies that way: all we can say is that it keeps to its road
		out.to = told
		out.sure = told != ""
		out.road = _along(ctx, from, way)
		if out.road.size() < 2:
			out.road = []
			out.wait = "nowhere"
	return out


## The road ahead of somebody walking that way, bend by bend, always taking the straightest one.
static func _along(ctx: SimContext, from: Vector2, way: Vector2) -> Array:
	var at := Region.cell_of(from)
	var been := {at: true}
	var out := []
	while way != Vector2.ZERO and out.size() < ROAD_AHEAD:
		var best := -0.2
		var to := at
		for y in range(-1, 2):
			for x in range(-1, 2):
				var n := at + Vector2i(x, y)
				if been.has(n) or not ctx.region.kind_at(n) in ["road", "track", "bridge", "ford"]:
					continue
				been[n] = true
				if Vector2(x, y).normalized().dot(way) > best:
					best = Vector2(x, y).normalized().dot(way)
					to = n
		if to == at:
			break
		way = (way + Vector2(to - at).normalized()).normalized()
		at = to
		out.append([at.x + 0.5, at.y + 0.5])
	return out


## Where somebody said it was going: a village, a camp the company watched, or the news of its leaving.
static func _told(state: Dictionary, id: String) -> String:
	for r in state.intel.get("rumours", []):
		if r.kind == "convoy" and r.args.get("about", "") == id:
			return str(r.args.get("to", ""))
	for f in state.intel.get("forts", {}):
		if state.intel.forts[f].get("convoy", {}).get("id", "") == id:
			return f
	for i in range(state.chronicle.size() - 1, -1, -1):
		var e: Dictionary = state.chronicle[i]
		if e.code == "convoy_left" and e.args.id == id:
			return str(e.args.to) if float(state.hours) - float(e.h) < 96.0 else ""
	return ""


## Up to three places ahead of it where the company would be lying hidden before it came by, the soonest first:
## [{at, there: h until the company is there, eta: h until they pass, kind}].
static func spots(state: Dictionary, ctx: SimContext, id: String) -> Array:
	var r := read(state, ctx, id)
	if r.is_empty() or r.road.is_empty():
		return []
	var reach := float(ctx.rules.company.ambush_road_km)
	var here := Vision.company_pos(state)
	var out := []
	var last := Vector2(r.known.pos[0], r.known.pos[1])
	var hours := -float(r.age)
	var walked := 0.0
	for c in r.road:
		var p := Vector2(c[0], c[1])
		hours += last.distance_to(p) / maxf(0.1, _pace(ctx, last, int(r.known.men)))
		walked += last.distance_to(p)
		last = p
		if walked < STEP or hours <= SPARE or out.size() >= 3:
			continue
		var best := {}
		var n := Region.cell_of(p)
		for y in range(n.y - 1, n.y + 2):
			for x in range(n.x - 1, n.x + 2):
				var q := Vector2(x + 0.5, y + 0.5)
				var cover := float(ctx.region.terrain_at(q).cover)
				if cover < 0.2 or q.distance_to(p) > reach or not ctx.region.passable(Vector2i(x, y)) or not ctx.region.near_road(q, reach) or War.scouted(state, ctx, q):
					continue
				if out.any(func(o): return o.at.distance_to(q) < 2.0) or ctx.region.sites.values().any(func(s): return Vector2(s.cell[0] + 0.5, s.cell[1] + 0.5).distance_to(q) < 1.5):
					continue
				var score := cover - 0.05 * here.distance_to(q)
				if best.is_empty() or score > best.score:
					best = {"score": score, "at": q}
		if best.is_empty():
			continue
		var there := _march(state, ctx, here, best.at)
		if there + SPARE <= hours:
			out.append({"at": best.at, "there": there, "eta": hours, "kind": ctx.region.kind_at(Region.cell_of(best.at))})
			walked = 0.0
	return out


## Kilometres an hour a loaded column of so many men makes on this ground.
static func _pace(ctx: SimContext, at: Vector2, men: int) -> float:
	return float(ctx.rules.convoy.speed_kmh) * float(ctx.region.terrain_at(at).speed) * float(ctx.rules.get("travel", {}).get("pace", 1.0)) * Company.size_factor(ctx, men)


## Hours the company needs to be there.
static func _march(state: Dictionary, ctx: SimContext, from: Vector2, to: Vector2) -> float:
	if from.distance_to(to) < 0.1:
		return 0.0
	var h := maxf(0.0, float(state.company.busy_until) - float(state.hours))
	var last := from
	var road := ctx.region.path(from, to, "lus", state.intel.paths)
	if road.is_empty():
		return INF
	for c in road:
		var p := Vector2(c[0], c[1])
		h += last.distance_to(p) / maxf(0.1, Company.speed_kmh(state, ctx, ctx.region.kind_for(Region.cell_of(last), state.intel.paths)))
		last = p
	return h


## The company goes there and lies in wait for that party.
static func order(state: Dictionary, ctx: SimContext, id: String, at: Vector2) -> Dictionary:
	var spot := {}
	for s in spots(state, ctx, id):
		if s.at.distance_to(at) < 0.1:
			spot = s
	if spot.is_empty():
		return {"ok": false, "why": "too_late"}
	var c: Dictionary = state.company
	var r := {"ok": true, "why": ""}
	if Vision.company_pos(state).distance_to(at) > 0.1:
		r = Commands.move_to(state, ctx, at)
	if r.ok:
		c.waylay = {"party": id, "at": [at.x, at.y], "eta": snappedf(float(state.hours) + float(spot.eta), 0.25)}
		tick(state, ctx)
	return r


## Every tick: on the spot the company hides; when they do not come, or they saw it, it says so. Any other order ends it.
static func tick(state: Dictionary, ctx: SimContext) -> void:
	var c: Dictionary = state.company
	if not c.has("waylay") or state.encounter.pending != null:
		return
	var w: Dictionary = c.waylay
	var here := Vision.company_pos(state).distance_to(Vector2(w.at[0], w.at[1])) < 0.1
	if c.stance == "ambush" and here:
		var k: Dictionary = state.intel.known.get(w.party, {})
		var d := Vision.company_pos(state).distance_to(Vector2(k.pos[0], k.pos[1])) if k.get("how", "") == "seen" and float(k.h) == float(state.hours) else INF
		if d < float(w.get("near", INF)):
			w.near = snappedf(d, 0.01)
		var gone: bool = d != INF and d > float(w.near) + 1.5 and d > float(ctx.rules.company.ambush_road_km)
		if gone or float(state.hours) > float(w.eta) + PATIENCE:
			_end(state, ctx, "passed" if gone else "nobody")
	elif c.stance == "march" and c.path.is_empty() and c.target == null and here:
		if w.get("hidden", false):
			_end(state, ctx, "seen")
		elif Commands.ambush_why(state, ctx) != "":
			_end(state, ctx, "blocked")
		else:
			w.hidden = true
			c.stance = "ambush"
			Chronicle.add(state, ctx, "waylay_ready", {"with": w.party})
	elif c.stance != "march" or c.path.is_empty() or Vector2(c.path[-1][0], c.path[-1][1]).distance_to(Vector2(w.at[0], w.at[1])) > 0.1:
		c.erase("waylay")     # another order


static func _end(state: Dictionary, ctx: SimContext, how: String) -> void:
	Chronicle.add(state, ctx, "waylay_" + how, {"with": state.company.waylay.party})
	state.company.erase("waylay")
