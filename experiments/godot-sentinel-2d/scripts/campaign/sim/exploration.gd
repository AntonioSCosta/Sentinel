class_name Exploration
extends RefCounted
## What the company knows of the land and how it learns more (V2 P1): sites unknown → rumoured → known, hidden paths,
## rumours told by inhabitants, and traces that events leave behind. Everything is drawn from the true world state with
## the campaign RNG, so it is deterministic and saved with the rest.

const ORDER := ["unknown", "rumoured", "known"]


static func init(state: Dictionary, ctx: SimContext) -> void:
	var ex: Dictionary = ctx.rules.exploration
	var sites := {}
	for id in ctx.region.sites:
		sites[id] = "known" if id in ex.start_known else ("rumoured" if id in ex.start_rumoured else "unknown")
	state.intel.sites = sites
	state.intel.paths = {}
	state.intel.rumours = []
	state.intel.routes = {}
	state.intel.next_rumour = 1
	state.traces = []
	state.next_trace = 1


## Fills what a save from before V2 lacks. An old campaign keeps everything it could see: all sites known.
static func upgrade(state: Dictionary) -> void:
	var intel: Dictionary = state.intel
	if not intel.has("sites"):
		var sites := {}
		for s in state.settlements:
			sites[s.id] = "known"
		intel.sites = sites   # forts, refuges and the road head are added as known by `status`
		intel.all_known = true
	for k in ["paths", "routes"]:
		if not intel.has(k):
			intel[k] = {}
	if not intel.has("rumours"):
		intel.rumours = []
	if not intel.has("next_rumour"):
		intel.next_rumour = 1
	if not state.has("traces"):
		state.traces = []
	if not state.has("next_trace"):
		state.next_trace = 1


static func status(state: Dictionary, id: String) -> String:
	return state.intel.sites.get(id, "known" if state.intel.get("all_known", false) else "unknown")


static func knows(state: Dictionary, id: String) -> bool:
	return status(state, id) == "known"


static func _raise(state: Dictionary, ctx: SimContext, id: String, to: String, how: String) -> bool:
	if ORDER.find(status(state, id)) >= ORDER.find(to):
		return false
	state.intel.sites[id] = to
	Chronicle.add(state, ctx, "discovered" if to == "known" else "heard_of", {"id": id, "how": how})
	return true


## Public entry points for other systems (locations): open a hidden path, make a site known, place a party on the map.
static func open_path(state: Dictionary, ctx: SimContext, id: String, how: String) -> bool:
	return _open_path(state, ctx, id, how)


static func reveal(state: Dictionary, ctx: SimContext, id: String, how: String) -> bool:
	return _raise(state, ctx, id, "known", how)


static func tell_party(state: Dictionary, p: Dictionary, how: String) -> void:
	_tell_party(state, p, how)


static func _open_path(state: Dictionary, ctx: SimContext, id: String, how: String) -> bool:
	if state.intel.paths.has(id):
		return false
	state.intel.paths[id] = true
	Chronicle.add(state, ctx, "path_found", {"id": id, "how": how})
	return true


## Every tick: sites in sight become known, scouts find hidden paths close by, traces in reach are read.
static func tick(state: Dictionary, ctx: SimContext) -> void:
	var cp := Vision.company_pos(state)
	var sight := Vision.company_sight(state, ctx)
	for id in ctx.region.sites:
		if status(state, id) != "known" and cp.distance_to(ctx.region.site_pos(id)) <= sight:
			_raise(state, ctx, id, "known", "seen")
	if _has_pathfinder(state, ctx):
		var reach := float(ctx.rules.exploration.path_find_km)
		for c in ctx.region.hidden:
			if not state.intel.paths.has(ctx.region.hidden[c].id) and cp.distance_to(Vector2(c) + Vector2(0.5, 0.5)) <= reach:
				_open_path(state, ctx, ctx.region.hidden[c].id, "scout")
	var tr: Dictionary = ctx.rules.traces
	for t in state.traces:
		if not t.read and cp.distance_to(Vector2(t.pos[0], t.pos[1])) <= sight * float(tr.read_sight_share):
			_read(state, ctx, t)


static func _has_pathfinder(state: Dictionary, ctx: SimContext) -> bool:
	var pf: Dictionary = ctx.rules.exploration.path_finders
	for w in state.company.warriors:
		if Company.is_fit(ctx, w) and (w.archetype == pf.archetype or w.trait == pf.trait):
			return true
	return false


## Every day: a friendly settlement near the company may send a messenger with news (so a band lying low still hears
## of the world); rumours and traces grow stale and are forgotten.
static func day(state: Dictionary, ctx: SimContext) -> void:
	var rr: Dictionary = ctx.rules.rumours
	var cp := Vision.company_pos(state)
	var d := Clock.day_of(state.hours)
	# The longer the band has heard nothing, the likelier someone comes: after 1/chance days a messenger always comes.
	var waited := d - int(state.intel.get("messenger_day", d - 1))
	for s in state.settlements:
		if int(rr.per_posture.get(s.posture, 0)) > 0 and s.situation != "burnt" \
				and cp.distance_to(ctx.region.site_pos(s.id)) <= float(rr.messenger_km) and int(s.get("talk_day", -1)) != d \
				and SimRng.chance(state, minf(1.0, float(rr.messenger_chance) * waited)):
			var pool := _candidates(state, ctx, s)
			if not pool.is_empty():
				state.intel.messenger_day = d
				Chronicle.add(state, ctx, "messenger", {"id": s.id})
				_tell(state, ctx, s, SimRng.weighted(state, pool))
			break
	var h := float(state.hours)
	state.intel.rumours = state.intel.rumours.filter(func(r): return float(r.until) > h)
	var keep := float(ctx.rules.traces.days) * 24.0
	state.traces = state.traces.filter(func(t): return h - float(t.h) < keep)
	for pid in state.intel.routes.keys():
		if float(state.intel.routes[pid]) <= h:
			state.intel.routes.erase(pid)


# --- traces ---------------------------------------------------------------------------------------------------------

## Leaves a trace of an event at `pos` (oldest dropped past the cap).
static func leave_trace(state: Dictionary, ctx: SimContext, kind: String, pos: Vector2, args: Dictionary) -> void:
	state.traces.append({"id": int(state.next_trace), "kind": kind, "pos": [snappedf(pos.x, 0.01), snappedf(pos.y, 0.01)],
		"h": state.hours, "args": args, "read": false})
	state.next_trace = int(state.next_trace) + 1
	while state.traces.size() > int(ctx.rules.traces.max):
		state.traces.remove_at(0)


static func _read(state: Dictionary, ctx: SimContext, t: Dictionary) -> void:
	t.read = true
	var age := float(state.hours) - float(t.h)
	var args: Dictionary = t.args.duplicate()
	args["hours"] = int(age)
	match t.kind:
		"ruts":
			var p := Rome.party(state, t.args.id)
			if age <= float(ctx.rules.traces.fresh_hours) and not p.is_empty() and p.active:
				_tell_party(state, p, "tracks")
		"campfire":
			if float(state.intel.routes.get(t.args.id, -1.0)) > float(state.hours):
				return   # that patrol's round is already known: nothing new to tell
			if not Rome.party(state, t.args.id).is_empty():
				state.intel.routes[t.args.id] = float(state.hours) + 48.0
		"deserters":
			_tell_fort(state, ctx, t.args.id, "tracks")
	Chronicle.add(state, ctx, "trace_" + str(t.kind), args)


# --- rumours --------------------------------------------------------------------------------------------------------

## Inhabitants talk when the company arrives (once a day per settlement). Collaborators may denounce it instead.
static func talk(state: Dictionary, ctx: SimContext, s: Dictionary) -> void:
	var d := Clock.day_of(state.hours)
	if int(s.get("talk_day", -1)) == d or s.situation == "burnt":
		return
	s.talk_day = d
	var rr: Dictionary = ctx.rules.rumours
	var prof := Settlements.profile(ctx, s.id)
	if s.posture == "colabora":
		if SimRng.chance(state, float(rr.denounce_chance)):
			Rome.gain(state, ctx, "denuncia")
			Chronicle.add(state, ctx, "denounced", {"id": s.id})
		return
	_secret(state, ctx, s, prof)
	var n := int(rr.per_posture.get(s.posture, 0)) + int(prof.get("rumours_bonus", 0))
	var pool := _candidates(state, ctx, s)
	for i in n:
		if pool.is_empty():
			break
		var r := SimRng.weighted(state, pool)
		pool.erase(r)
		_tell(state, ctx, s, r)


## One paid rumour (Commands.ask). Returns false when the village has nothing new to tell.
static func ask(state: Dictionary, ctx: SimContext, s: Dictionary) -> bool:
	var pool := _candidates(state, ctx, s)
	if pool.is_empty():
		return false
	_tell(state, ctx, s, SimRng.weighted(state, pool))
	return true


static func _candidates(state: Dictionary, ctx: SimContext, here: Dictionary) -> Array:
	var w: Dictionary = ctx.rules.rumours.weights
	var told := {}   # what the band already heard and still remembers is not news
	for r in state.intel.rumours:
		told["%s/%s" % [r.kind, r.args.about]] = true
	var out := []
	for s in state.settlements:
		if s.raid != null and s.id != here.id:
			out.append({"kind": "threat", "about": s.id, "weight": w.threat})
	for p in state.romans:
		if not p.active:
			continue
		if p.kind == "convoy" and p.goal.kind in ["prepare", "travel"]:
			out.append({"kind": "convoy", "about": p.id, "weight": w.convoy})
		elif p.kind == "patrol" and Vision._loaded(p):
			out.append({"kind": "convoy", "about": p.id, "weight": w.convoy})
		elif p.kind == "patrol" and p.goal.kind == "route" and not state.intel.routes.has(p.id):
			out.append({"kind": "route", "about": p.id, "weight": w.route})
	for id in ctx.region.sites:
		if status(state, id) == "unknown":
			out.append({"kind": "site", "about": id, "weight": w.site})
	for f in state.forts:
		if not state.intel.get("forts", {}).has(f.id):
			out.append({"kind": "fort", "about": f.id, "weight": w.fort})
	var paths := {}
	for c in ctx.region.hidden:
		paths[ctx.region.hidden[c].id] = true
	for id in paths:
		if not state.intel.paths.has(id):
			out.append({"kind": "path", "about": id, "weight": w.path})
	return out.filter(func(c): return not told.has("%s/%s" % [c.kind, c.about]))


## Acts on one rumour (it sets intel at once) and remembers it for the player until it goes stale.
static func _tell(state: Dictionary, ctx: SimContext, from: Dictionary, r: Dictionary) -> void:
	var args := {"from": from.id, "about": r.about}
	match r.kind:
		"threat":
			var s := Settlements.by_id(state, r.about)
			args["by"] = s.raid.by
			args["raid"] = s.raid.kind
			_tell_party(state, Rome.party(state, s.raid.by), "rumour")
		"convoy":
			var p := Rome.party(state, r.about)
			args["to"] = p.get("to", p.home)
			args["manifest"] = p.get("manifest", "tribute" if p.kind == "patrol" else "")
			args["leaves_in"] = maxi(0, int(float(p.goal.get("until", state.hours)) - float(state.hours))) if p.goal.kind == "prepare" else 0
			_tell_party(state, p, "rumour")
		"site":
			_raise(state, ctx, r.about, "rumoured", "rumour")
		"route":
			state.intel.routes[r.about] = float(state.hours) + float(ctx.rules.rumours.days) * 24.0
		"fort":
			_tell_fort(state, ctx, r.about, "rumour")
		"path":
			_open_path(state, ctx, r.about, "rumour")
	var rumour := {"id": int(state.intel.next_rumour), "kind": r.kind, "args": args, "h": state.hours,
		"until": float(state.hours) + float(ctx.rules.rumours.days) * 24.0}
	state.intel.next_rumour = int(state.intel.next_rumour) + 1
	state.intel.rumours.append(rumour)
	Chronicle.add(state, ctx, "rumour_" + str(r.kind), args)


static func _tell_party(state: Dictionary, p: Dictionary, how: String) -> void:
	if p.is_empty():
		return
	state.intel.known[p.id] = {"pos": p.pos.duplicate(), "h": state.hours, "kind": p.kind, "men": p.men, "how": how,
		"goal": p.goal.kind, "manifest": p.get("manifest", ""), "loaded": Vision._loaded(p)}


static func _tell_fort(state: Dictionary, ctx: SimContext, id: String, how: String) -> void:
	var f := Rome.fort(state, id)
	if not state.intel.has("forts"):
		state.intel.forts = {}
	var eat := Rome.fort_eat(ctx, f)
	state.intel.forts[id] = {"garrison": f.garrison, "food_days": snappedf(float(f.food) / maxf(0.1, eat), 1.0), "convoy": {},
		"h": state.hours, "how": how}


## A friendly enough settlement shares its secret once: a hidden path, a hidden site or a band of its young men.
static func _secret(state: Dictionary, ctx: SimContext, s: Dictionary, prof: Dictionary) -> void:
	var sec: Dictionary = prof.get("secret", {})
	if sec.is_empty() or s.get("secret_given", false):
		return
	var ps: Array = ctx.campaign.postures.map(func(p): return p.id)
	if ps.find(s.posture) < ps.find(sec.posture):
		return
	s.secret_given = true
	match sec.kind:
		"path":
			_open_path(state, ctx, sec.id, "secret:" + s.id)
		"site":
			_raise(state, ctx, sec.id, "known", "secret:" + s.id)
		"warband":
			s.volunteers = int(s.volunteers) + int(sec.n)
			Chronicle.add(state, ctx, "warband", {"id": s.id, "n": sec.n})
