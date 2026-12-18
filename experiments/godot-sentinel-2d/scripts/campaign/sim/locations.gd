class_name Locations
extends RefCounted
## Visiting a place on foot (V3 P5/P6): the location contract. Entering freezes what the visit may use and change
## (`sentinel.location.enter` v1); whoever plays the visit returns `sentinel.location.exit` v1, applied once under a
## receipt. Today an explicitly labelled AbstractLocationResolver plays every visit; a direct-control local scene
## (settlement, refuge, ruin) will later return the same exit result. Contract: contracts/location_visit.v1.md.
##
## What a place holds is data (world_rules.places): each find is taken at most once and stays taken
## (state.locations.visited), so the land remembers what the band did there.

const ENTER := "sentinel.location.enter"
const EXIT := "sentinel.location.exit"
const VERSION := 1


static func init(state: Dictionary) -> void:
	if not state.has("locations"):
		state.locations = {"pending": null, "next_id": 1, "receipts": {}, "visited": {}}


static func spec(ctx: SimContext, id: String) -> Dictionary:
	var places: Dictionary = ctx.rules.get("places", {})
	return places[id] if places.has(id) and places[id] is Dictionary else {}


## The playable local scene of a place (a scene path), or "" while the place has none or it is not ready.
static func scene_of(ctx: SimContext, id: String) -> String:
	var ls: Variant = spec(ctx, id).get("local_scene", null)
	if not (ls is Dictionary) or str(ls.get("status", "")) != "playable":
		return ""
	return str(ls.get("scene", ""))


## Finds of a place the band has not taken yet, as indices into its spec's finds.
static func left(state: Dictionary, ctx: SimContext, id: String) -> Array:
	var taken: Array = state.locations.visited.get(id, {}).get("taken", [])
	var out := []
	var finds: Array = spec(ctx, id).get("finds", [])
	for i in finds.size():
		if not taken.has(i):
			out.append(i)
	return out


## Why the company cannot visit `id` now ("" when it can).
static func why_not(state: Dictionary, ctx: SimContext, id: String) -> String:
	if state.encounter.pending != null or state.locations.pending != null:
		return "busy"
	if spec(ctx, id).is_empty():
		return "nothing"
	if not Exploration.knows(state, id):
		return "unknown"
	if Vision.company_pos(state).distance_to(ctx.region.site_pos(id)) > 1.0:
		return "too_far"
	if left(state, ctx, id).is_empty() and scene_of(ctx, id) == "":
		return "searched"
	if spec(ctx, id).get("needs", "") == "night" and not Clock.is_night(ctx, state.hours):
		return "needs_night"
	return ""


## Freezes a visit request and stores it as pending. Time stops until the visit is closed, as for an encounter.
static func enter(state: Dictionary, ctx: SimContext, id: String) -> Dictionary:
	var sp := spec(ctx, id)
	var warriors := []
	for w in state.company.warriors:
		var eq := {}
		for slot in w.equipment:
			var it := Company.item(state, w.equipment[slot])
			eq[slot] = null if it.is_empty() else {"id": it.id, "kind": it.kind}
		warriors.append({"id": w.id, "name": w.name, "archetype": w.archetype, "health": w.health,
			"morale": snappedf(float(w.morale), 0.1), "equipment": eq})
	var offers := []
	for i in left(state, ctx, id):
		var f: Dictionary = sp.finds[i].duplicate(true)
		f["find"] = i
		offers.append(f)
	var site: Dictionary = ctx.region.sites[id]
	var day := Clock.day_of(state.hours)
	var request := {
		"contract": ENTER, "contract_version": VERSION, "campaign_id": Encounters.campaign_id(state),
		"visit_id": "visit-%04d" % int(state.locations.next_id), "snapshot_revision": int(state.revision),
		"location": {"id": id, "kind": site.kind, "cell": site.cell.duplicate(), "era": sp.get("era", ""),
			"terrain": ctx.region.kind_at(Vector2i(site.cell[0], site.cell[1]))},
		"world_time": {"hours": state.hours, "day": day, "hour": Clock.hour_of(state.hours), "night": Clock.is_night(ctx, state.hours)},
		"weather": state.weather.id,
		"company": {"warriors": warriors, "food": snappedf(float(state.company.food), 0.1), "silver": state.company.silver,
			"items": state.company.items.duplicate(true), "fatigue": snappedf(float(state.company.get("fatigue", 0.0)), 0.1)},
		"offers": offers,
		"limits": {"max_hours": int(sp.get("hours", 2)), "attention_on_entry": float(sp.get("attention", 0.0))},
	}
	state.locations.next_id = int(state.locations.next_id) + 1
	state.locations.pending = request
	state.company.path = []
	state.company.target = null
	return request


## Validates an exit result against the pending visit. "" when valid.
static func validate(state: Dictionary, result: Dictionary) -> String:
	var req: Variant = state.locations.pending
	if result.get("contract") != EXIT or int(result.get("contract_version", 0)) != VERSION:
		return "contract"
	if state.locations.receipts.has(result.get("visit_id", "")):
		return "already_applied"
	if req == null or result.get("visit_id") != req.visit_id:
		return "no_pending"
	var offered := {}
	for o in req.offers:
		offered[int(o.find)] = true
	for i in result.get("taken", []):
		if not offered.has(int(i)):
			return "not_offered:%s" % str(i)
	var ids := {}
	for w in state.company.warriors:
		ids[w.id] = true
	for h in result.get("hurt", []):
		if not ids.has(h.get("id", "")):
			return "unknown_warrior"
	if float(result.get("hours", 0.0)) < 0.0 or float(result.get("hours", 0.0)) > float(req.limits.max_hours) * 3.0:
		return "hours"
	return ""


## Applies an exit result once: finds taken, warriors hurt, the time the visit took, Rome's notice. Returns {ok, why}.
static func apply(state: Dictionary, ctx: SimContext, result: Dictionary) -> Dictionary:
	var why := validate(state, result)
	if why != "":
		return {"ok": false, "why": why}
	var req: Dictionary = state.locations.pending
	var id: String = req.location.id
	var sp := spec(ctx, id)
	var visited: Dictionary = state.locations.visited.get(id, {"taken": []})
	var got := []
	for i in result.get("taken", []):
		_take(state, ctx, id, sp.finds[int(i)])
		visited.taken.append(int(i))
		got.append(str(sp.finds[int(i)].kind))
	visited["day"] = Clock.day_of(state.hours)
	state.locations.visited[id] = visited
	for h in result.get("hurt", []):
		var w := Company.warrior(state, h.id)
		w.health = clampf(float(h.health), 1.0, 100.0)
	if float(req.limits.attention_on_entry) > 0.0:
		Rome.gain(state, ctx, "", float(req.limits.attention_on_entry))
	# The visit takes time: the company stays put while the world goes on.
	state.company.busy_until = float(state.hours) + float(result.get("hours", 0.0))
	state.locations.receipts[req.visit_id] = {"location": id, "taken": result.get("taken", []), "h": state.hours,
		"provider": result.get("provider", {})}
	state.locations.pending = null
	state.revision = int(state.revision) + 1
	Chronicle.add(state, ctx, "visited", {"id": id, "outcome": str(result.get("outcome", "done")), "n": got.size()})
	return {"ok": true, "why": "", "got": got}


## Leaves without doing anything: the visit is closed with an empty result, under the same receipt rule.
static func leave(state: Dictionary, ctx: SimContext) -> Dictionary:
	var req: Variant = state.locations.pending
	if req == null:
		return {"ok": false, "why": "no_pending"}
	return apply(state, ctx, {"contract": EXIT, "contract_version": VERSION, "visit_id": req.visit_id, "outcome": "left",
		"taken": [], "hurt": [], "hours": 0.0, "provider": {"id": "campaign", "version": 1, "is_abstract": true}})


static func _take(state: Dictionary, ctx: SimContext, id: String, f: Dictionary) -> void:
	var c: Dictionary = state.company
	match str(f.kind):
		"items":
			for k in f.items:
				Company.add_item(state, k)
		"food":
			c.food = float(c.food) + float(f.n)
		"silver":
			c.silver = int(c.silver) + int(f.n)
		"fame":
			c.fame = float(c.fame) + float(f.n)
		"morale":
			for w in c.warriors:
				Company.set_morale(ctx, w, float(w.morale) + float(f.n))
		"survivors":
			for i in int(f.n):
				var w := Company.make_warrior(state, ctx, f.archetypes[i % f.archetypes.size()], "")
				Chronicle.add(state, ctx, "joined_found", {"id": id, "name": w.name})
		"path":
			Exploration.open_path(state, ctx, f.id, "found:" + id)
		"site":
			Exploration.reveal(state, ctx, f.id, "found:" + id)
		"lore":
			pass   # a place's story (Oxthraca's discoveries): seen, nothing to carry away
		"route_intel":
			for p in state.romans:
				if p.active and p.kind in ["patrol", "convoy"]:
					state.intel.routes[p.id] = float(state.hours) + float(f.hours)
					Exploration.tell_party(state, p, "found")

