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


## Save version 4 is the R2-H world (280x256 km). A version 1-3 save was played on the V0.6 grid (older worlds are its
## north-west corner). Every position is carried to the same neighbourhood on the new map: the nearest old place keeps
## its offset (at most 1.5 km) from that place's new cell, then moves off any river. Ids, resources, rosters, intel,
## discoveries, receipts and the pending encounter are not touched, so nothing is paid or applied twice. Walking
## orders (paths, targets, patrol goals) are dropped because their cells no longer exist; patrols return to their beat.
## Run it BEFORE `to_v3`, which then adds whatever the world lacks (the eight R2-H places) at their new positions.
const ANCHORS := "res://data/campaign/region_v06_anchors.json"
const MAX_OFFSET := 1.5


static func to_v4(state: Dictionary, ctx: SimContext) -> void:
	var anchors: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ANCHORS))
	state.company.pos = _carry(state.company.pos, anchors, ctx)
	state.company.path = []
	state.company.target = null
	state.company.scout = null
	for p in state.romans:
		p.pos = _carry(p.pos, anchors, ctx)
		p.path = []
		p.dest = null
		if p.kind == "patrol":
			p.goal = {"kind": "route"}
			p.wp = 0
			for spec in ctx.rules.patrols:   # a patrol re-homed in V0.2A keeps today's home and beat, not the one in the save
				if spec.id == p.id:
					p.home = spec.home
					p.route = spec.route
					var home := ctx.region.site_pos(spec.home)
					p.pos = [home.x, home.y]
		elif p.kind == "convoy":
			for spec in ctx.rules.convoys:
				if spec.id == p.id:
					p.to = spec.to
	for t in state.traces:
		t.pos = _carry(t.pos, anchors, ctx)
	_explored_v4(state, anchors, ctx)


static func _carry(pos: Array, anchors: Dictionary, ctx: SimContext) -> Array:
	var best := ""
	var best_d := INF
	for id in anchors:
		if not ctx.region.sites.has(id):
			continue
		var d := Vector2(float(pos[0]) - anchors[id][0] - 0.5, float(pos[1]) - anchors[id][1] - 0.5).length()
		if d < best_d:
			best_d = d
			best = id
	var a: Array = anchors[best]
	var to: Vector2 = ctx.region.site_pos(best)
	var off := Vector2(float(pos[0]) - a[0] - 0.5, float(pos[1]) - a[1] - 0.5).limit_length(MAX_OFFSET)
	var cell := Region.cell_of(to + off)
	if ctx.region.kind_at(cell) == "river":
		cell = _dry_near(ctx, cell)
	return [cell.x + 0.5, cell.y + 0.5]


static func _dry_near(ctx: SimContext, c: Vector2i) -> Vector2i:
	for r in range(1, 12):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) == r and ctx.region.kind_at(c + Vector2i(dx, dy)) != "river":
					return c + Vector2i(dx, dy)
	return c


## An explored old cell becomes the 3x3 around where its centre now stands, so the player keeps a trail, not a mask.
static func _explored_v4(state: Dictionary, anchors: Dictionary, ctx: SimContext) -> void:
	var old: String = state.intel.explored
	var ow := 160
	for size in [Vector2i(40, 26), Vector2i(80, 52)]:
		if old.length() == size.x * size.y:
			ow = size.x
	var w := ctx.region.width
	var h := ctx.region.height
	var mask := PackedByteArray()
	mask.resize(w * h)
	mask.fill(48)   # "0"
	for i in old.length():
		if old[i] != "1":
			continue
		var c := _carry([float(i % ow) + 0.5, float(i / ow) + 0.5], anchors, ctx)
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var x := int(c[0]) + dx
				var y := int(c[1]) + dy
				if x >= 0 and y >= 0 and x < w and y < h:
					mask[y * w + x] = 49
	state.intel.explored = mask.get_string_from_ascii()
