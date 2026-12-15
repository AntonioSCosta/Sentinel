class_name WorldUpgrade
extends RefCounted
## Save migration to the current world (save version 3, the V0.6 160x104 world). A version 1 save was played on the
## 40x26 valley and a version 2 save on the 80x52 V3 world; each older world is the north-west corner of the current
## one cell for cell, so every position stays valid. The migration:
##   - re-lays the explored mask into the wider grid (old cells keep their place; new land is unexplored);
##   - adds the settlements, forts and Roman parties the old world lacked, in rules order, without drawing from the RNG
##     except to load a new convoy's cargo (same save in, same campaign out);
##   - marks the new places unknown (or rumoured, as a new campaign would) so the old campaign has a world to discover;
##   - adds the V3 fields: company fatigue and the location visits.
## The name is historical (it was written for V3); it now upgrades any older world to the current one.
## It only fills what is missing, so running it on a version 2 save changes nothing.


static func to_v3(state: Dictionary, ctx: SimContext) -> void:
	_explored(state, ctx)
	Locations.init(state)
	if not state.company.has("fatigue"):
		state.company.fatigue = 0.0
	var added := []
	var have := {}
	for s in state.settlements:
		have[s.id] = true
	var ids := []
	for id in ctx.region.sites:
		if ctx.region.sites[id].kind in ["village", "castro"] and not have.has(id):
			ids.append(id)
	ids.sort()
	for id in ids:
		state.settlements.append(WorldGen.settlement(ctx, id))
		added.append(id)
	var forts := {}
	for f in state.forts:
		forts[f.id] = true
	for id in WorldGen.forts(ctx):
		if not forts.has(id):
			state.forts.append({"id": id, "garrison": int(ctx.rules.forts[id].garrison), "food": float(ctx.rules.forts[id].food),
				"convoy_due": false})
			added.append(id)
	var parties := {}
	for p in state.romans:
		parties[p.id] = true
	for spec in ctx.rules.patrols:
		if not parties.has(spec.id):
			var at := ctx.region.site_pos(spec.home)
			state.romans.append({"id": spec.id, "kind": "patrol", "home": spec.home, "men": int(spec.men), "pos": [at.x, at.y],
				"path": [], "dest": null, "active": true, "route": spec.route, "wp": 0, "goal": {"kind": "route"}})
	for spec in ctx.rules.convoys:
		if not parties.has(spec.id):
			var at := ctx.region.site_pos("depot")
			state.romans.append({"id": spec.id, "kind": "convoy", "home": "depot", "to": spec.to, "men": 0, "pos": [at.x, at.y],
				"path": [], "dest": null, "active": true, "cargo": {"food": 0, "silver": 0, "items": []}, "goal": {"kind": "idle"}})
	var ex: Dictionary = ctx.rules.exploration
	for id in ctx.region.sites:
		if not state.intel.sites.has(id) and (added.has(id) or not state.intel.get("all_known", false) or _new_place(id)):
			state.intel.sites[id] = "rumoured" if id in ex.start_rumoured else "unknown"


## Sites a V2 world never had (an old save that "knows everything" still has to find these).
static func _new_place(id: String) -> bool:
	return not id in ["ribeira", "vau", "souto", "penedo", "fort_aquae", "fort_alta", "depot", "lapa", "mata_escura", "penhas"]


static func _explored(state: Dictionary, ctx: SimContext) -> void:
	var old: String = state.intel.explored
	var w := ctx.region.width
	var h := ctx.region.height
	if old.length() == w * h:
		return
	var ow := 0
	for size in [Vector2i(40, 26), Vector2i(80, 52)]:   # the older grids: the V2 valley, the V3 world
		if old.length() == size.x * size.y:
			ow = size.x
	if ow == 0 or ow > w:
		push_error("WorldUpgrade: explored mask of %d cells matches no known world" % old.length())
		return
	var oh := old.length() / ow
	var rows := PackedStringArray()
	for y in h:
		var row := "0".repeat(w)
		if y < oh:
			row = old.substr(y * ow, ow) + "0".repeat(w - ow)
		rows.append(row)
	state.intel.explored = "".join(rows)
