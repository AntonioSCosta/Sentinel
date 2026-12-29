class_name WorldBlueprintLoader
extends RefCounted
## Deterministically compiles a world blueprint JSON + settlement & exploration catalogues
## into a reusable WorldDefinition. Also builds parametric stress-test regions for scalability testing.

const DEFAULT_BLUEPRINT := "res://data/worlds/beira_herminia_v1.blueprint.json"
const DEFAULT_SETTLEMENTS := "res://data/settlements_catalogue.json"
const DEFAULT_EXPLORATION := "res://data/exploration_catalogue.json"


static func _read_json(path: String) -> Dictionary:
	var txt := FileAccess.get_file_as_string(path)
	var data: Variant = JSON.parse_string(txt)
	assert(data is Dictionary, "WorldBlueprintLoader: failed to parse JSON " + path)
	return data


static func load_default(seed_override: int = -1) -> WorldDefinition:
	return load_from_paths(DEFAULT_BLUEPRINT, DEFAULT_SETTLEMENTS, DEFAULT_EXPLORATION, seed_override)


static func load_from_paths(blueprint_path: String, settlements_path: String = DEFAULT_SETTLEMENTS,
		exploration_path: String = DEFAULT_EXPLORATION, seed_override: int = -1) -> WorldDefinition:
	var bp := _read_json(blueprint_path)
	var sc := _read_json(settlements_path)
	var ec := _read_json(exploration_path)
	return compile(bp, sc.get("settlements", {}), ec.get("locations", {}), seed_override)


static func compile(bp: Dictionary, settlement_cat: Dictionary, exploration_cat: Dictionary, seed_override: int = -1) -> WorldDefinition:
	var w := WorldDefinition.new()
	w.world_id = str(bp.world_id)
	w.world_version = int(bp.get("world_version", 1))
	w.display_name = bp.get("display_name", {"en": w.world_id, "pt-PT": w.world_id}).duplicate(true)
	w.historical_scope = str(bp.get("historical_scope", ""))
	w.width = int(bp.width)
	w.height = int(bp.height)
	w.km_per_cell = float(bp.get("km_per_cell", 1.0))
	w.seed_value = seed_override if seed_override >= 0 else int(bp.get("default_seed", 147))

	w.cells.resize(w.width * w.height)
	w.elevation.resize(w.width * w.height)
	w.cells.fill("plain")

	# 1. Subregions
	for sr in bp.get("subregions", []):
		w.subregions.append(sr.duplicate(true))

	# 2. Macro elevation + seeded procedural minor terrain detail
	var rel: Dictionary = bp.get("relief", {})
	var base_elev := float(rel.get("base_elevation", 0.18))
	var mtn_t := float(rel.get("mountain_threshold", 0.73))
	var hill_t := float(rel.get("hills_threshold", 0.49))
	var wood_t := float(rel.get("woodland_threshold", 0.55))
	var south_bias := float(rel.get("south_open_bias", 0.22))
	var ridges: Array = rel.get("ridges", [])

	for y in w.height:
		var ny := float(y) / maxf(1.0, float(w.height))
		for x in w.width:
			var nx := float(x) / maxf(1.0, float(w.width))
			var h := base_elev
			for rg in ridges:
				var dx := (nx - float(rg.nx)) / maxf(0.02, float(rg.rx))
				var dy := (ny - float(rg.ny)) / maxf(0.02, float(rg.ry))
				h += float(rg.amp) * exp(-(dx * dx + dy * dy))
			var noise := (WorldRng.hash2d(w.seed_value, x, y, 1) - 0.5) * 0.12 \
				+ (WorldRng.hash2d(w.seed_value, x / 2, y / 2, 2) - 0.5) * 0.16
			h = clampf(h + noise, 0.05, 1.0)
			w.elevation[w.idx(x, y)] = h
			if h >= mtn_t:
				w.cells[w.idx(x, y)] = "mountain"
			elif h >= hill_t:
				w.cells[w.idx(x, y)] = "hills"
			else:
				var wood_n := WorldRng.hash2d(w.seed_value, x / 2, y / 2, 3) * 0.65 + WorldRng.hash2d(w.seed_value, x, y, 4) * 0.35
				var south_open := smoothstep(0.66, 0.94, ny)
				w.cells[w.idx(x, y)] = "forest" if (wood_n > wood_t + south_open * south_bias and h > 0.19) else "plain"

	for bar in rel.get("mountain_barriers", []):
		for y in range(int(bar.y0), int(bar.y1) + 1):
			for x in range(int(bar.x0), int(bar.x1) + 1):
				if w.in_bounds(Vector2i(x, y)):
					w.cells[w.idx(x, y)] = "mountain"
					w.elevation[w.idx(x, y)] = maxf(w.elevation[w.idx(x, y)], float(bar.get("min_elev", 0.82)))

	# 3. Authored rivers
	for rv in bp.get("rivers", []):
		var rcells := _raster_waypoints(rv.waypoints)
		var cell_arrays := []
		for c in rcells:
			if w.in_bounds(c):
				w.cells[w.idx(c.x, c.y)] = "river"
				w.elevation[w.idx(c.x, c.y)] = minf(w.elevation[w.idx(c.x, c.y)], 0.14)
				cell_arrays.append([c.x, c.y])
		var out_rv: Dictionary = rv.duplicate(true)
		out_rv["cells"] = cell_arrays
		w.rivers.append(out_rv)

	# 4. Strategic crossings (open & hidden)
	for cr in bp.get("crossings", []):
		var out_cr: Dictionary = cr.duplicate(true)
		var c := Vector2i(int(cr.cell[0]), int(cr.cell[1]))
		if w.in_bounds(c):
			if not bool(cr.get("hidden", false)):
				w.cells[w.idx(c.x, c.y)] = str(cr.kind)
			else:
				w.hidden_cells[c] = {"id": str(cr.id), "kind": str(cr.kind), "roman_usable": bool(cr.get("roman_usable", false))}
			for dx in [-1, 1]:
				var bank := Vector2i(c.x + dx, c.y)
				if w.in_bounds(bank) and w.kind_at(bank) == "river":
					w.cells[w.idx(bank.x, bank.y)] = "plain"
		w.crossings.append(out_cr)

	# 5. Strategic passages (hidden mountain passes & smugglers' tracks)
	for ps in bp.get("passages", []):
		var skip := {}
		for sc in ps.get("skip_cells", []):
			skip[Vector2i(int(sc[0]), int(sc[1]))] = true
		var pcells := _raster_waypoints(ps.waypoints)
		var kept := []
		for c in pcells:
			if not w.in_bounds(c) or skip.has(c):
				continue
			kept.append([c.x, c.y])
			if bool(ps.get("hidden", false)):
				w.hidden_cells[c] = {"id": str(ps.id), "kind": str(ps.kind), "roman_usable": bool(ps.get("roman_usable", false))}
			else:
				if w.kind_at(c) != "river":
					w.cells[w.idx(c.x, c.y)] = str(ps.kind)
		var out_ps: Dictionary = ps.duplicate(true)
		out_ps["cells"] = kept
		w.passages.append(out_ps)

	# 6. Authored roads & regional tracks
	for rd in bp.get("roads", []):
		var rcells := _raster_waypoints(rd.waypoints)
		var kept := []
		for c in rcells:
			if not w.in_bounds(c):
				continue
			kept.append([c.x, c.y])
			var cur := w.kind_at(c)
			if cur in ["river", "bridge", "ford"]:
				continue
			if cur == "road" and str(rd.kind) == "track":
				continue
			w.cells[w.idx(c.x, c.y)] = str(rd.kind)
		var out_rd: Dictionary = rd.duplicate(true)
		out_rd["cells"] = kept
		w.roads.append(out_rd)

	# 7. Settlements (merged with settlements_catalogue.json)
	for sp in bp.get("settlement_placements", []):
		var sid := str(sp.id)
		var entry: Dictionary = settlement_cat.get(sid, {}).duplicate(true)
		if entry.is_empty():
			entry = {"id": sid, "name": {"en": sid.capitalize(), "pt-PT": sid.capitalize()}, "kind": "village",
				"economy_archetype": "farming", "historical": {"category": "fictional", "basis": "Generated"},
				"default_intel": "unknown", "population": {"families": 30, "youth_rate": 0.5},
				"identity": {"office": "lavradores", "chief": {"name": "Bouto", "trait": "prudente"}, "trust": 30, "fear": 30},
				"profile": {"price_mult": 1.0, "recruits": ["lanceiro"], "recruit_xp": 0, "rumours_bonus": 0, "news_km": 1, "haven": false, "tribute_weight": 1, "needs": "protection", "local_scene": "village"},
				"market": {"purse": 18, "makes": {"straw": {"par": 12, "days": 1.0}}, "wants": {"timber": 6}}}
		entry["cell"] = [int(sp.cell[0]), int(sp.cell[1])]
		entry["subregion"] = str(sp.get("subregion", ""))
		entry["site_category"] = "settlement"
		var c := Vector2i(int(sp.cell[0]), int(sp.cell[1]))
		if w.in_bounds(c) and w.kind_at(c) == "river":
			w.cells[w.idx(c.x, c.y)] = "plain"
		w.settlements.append(entry)

	# 8. Roman camps & depots
	for rs in bp.get("roman_sites", []):
		var out_rs: Dictionary = rs.duplicate(true)
		out_rs["site_category"] = "roman"
		out_rs["historical"] = rs.get("historical", {"category": "fictional", "basis": "Roman military installation in the region."})
		var c := Vector2i(int(rs.cell[0]), int(rs.cell[1]))
		if w.in_bounds(c) and w.kind_at(c) == "river":
			w.cells[w.idx(c.x, c.y)] = "plain"
		w.roman_sites.append(out_rs)

	# 9. Exploration POIs (merged with exploration_catalogue.json)
	for pp in bp.get("poi_placements", []):
		var pid := str(pp.id)
		var entry: Dictionary = exploration_cat.get(pid, {}).duplicate(true)
		if entry.is_empty():
			entry = {"id": pid, "name": {"en": pid.capitalize(), "pt-PT": pid.capitalize()}, "category": "resource_location",
				"default_intel": "unknown", "historical": {"category": "fictional", "basis": "Generated"},
				"gameplay_purpose": "Resource or tactical site.", "effects": {}}
		entry["cell"] = [int(pp.cell[0]), int(pp.cell[1])]
		entry["subregion"] = str(pp.get("subregion", ""))
		entry["kind"] = "poi"
		entry["site_category"] = "poi"
		var c := Vector2i(int(pp.cell[0]), int(pp.cell[1]))
		if w.in_bounds(c):
			if w.kind_at(c) == "river":
				w.cells[w.idx(c.x, c.y)] = "plain"
			if str(entry.get("category", "")) == "hidden_refuge":
				w.cells[w.idx(c.x, c.y)] = "refuge"
		w.pois.append(entry)

	# 10. Dynamic entity definitions (patrols, convoys, merchants)
	w.patrol_routes = bp.get("patrol_routes", {}).duplicate(true)
	for pt in bp.get("patrols", []): w.patrols.append(pt.duplicate(true))
	for cv in bp.get("convoys", []): w.convoys.append(cv.duplicate(true))
	for mc in bp.get("merchant_circuits", []): w.merchant_circuits.append(mc.duplicate(true))

	w.rebuild_indexes()
	var start_id := str(bp.get("company_start_site", w.settlements[0].id if not w.settlements.is_empty() else ""))
	if start_id != "" and w.all_sites_by_id.has(start_id):
		w.company_start_km = w.site_pos_km(start_id)
	else:
		w.company_start_km = Vector2(float(w.width) * 0.25, float(w.height) * 0.5)
	var mg: Array = bp.get("merchant_gate_km", [w.company_start_km.x, w.company_start_km.y])
	w.merchant_gate_km = Vector2(float(mg[0]), float(mg[1]))
	return w


## Generates a deterministic parametric stress-test region for scalability benchmarks (Section 15).
static func build_stress_world(p_id: String, p_width: int, p_height: int, n_communities: int, n_forts: int,
		n_patrols: int, n_merchants: int, seed_value: int = 147) -> WorldDefinition:
	var rng := WorldRng.new(seed_value)
	var river_x := int(p_width * 0.45)
	var river_x2 := int(p_width * 0.72)
	var road_y := int(p_height * 0.68)
	var track_y := int(p_height * 0.38)
	var bp := {
		"world_id": p_id, "world_version": 1,
		"display_name": {"en": "Stress Region %dx%d" % [p_width, p_height], "pt-PT": "Região Teste %dx%d" % [p_width, p_height]},
		"width": p_width, "height": p_height, "km_per_cell": 1.0, "default_seed": seed_value,
		"subregions": [{"id": "stress_all", "name": {"en": "Stress Region", "pt-PT": "Região Teste"}, "biome": "mixed", "bounds_km": [0, 0, p_width, p_height], "roman_control": "contested"}],
		"relief": {
			"base_elevation": 0.18, "mountain_threshold": 0.75, "hills_threshold": 0.50, "woodland_threshold": 0.55,
			"ridges": [{"nx": 0.35, "ny": 0.14, "rx": 0.25, "ry": 0.18, "amp": 0.75}, {"nx": 0.75, "ny": 0.18, "rx": 0.20, "ry": 0.18, "amp": 0.62}]
		},
		"rivers": [
			{"id": "r1", "name": {"en": "West River", "pt-PT": "Rio Oeste"}, "waypoints": [[river_x, 0], [river_x, p_height - 1]]},
			{"id": "r2", "name": {"en": "East River", "pt-PT": "Rio Leste"}, "waypoints": [[river_x2, 0], [river_x2, p_height - 1]]},
		],
		"crossings": [
			{"id": "cr_ford1", "kind": "ford", "cell": [river_x, track_y], "river_id": "r1", "roman_usable": true, "hidden": false},
			{"id": "cr_bridge1", "kind": "bridge", "cell": [river_x, road_y], "river_id": "r1", "roman_usable": true, "hidden": false},
			{"id": "cr_ford2", "kind": "ford", "cell": [river_x2, track_y], "river_id": "r2", "roman_usable": true, "hidden": false},
			{"id": "cr_bridge2", "kind": "bridge", "cell": [river_x2, road_y], "river_id": "r2", "roman_usable": true, "hidden": false},
		],
		"passages": [],
		"roads": [
			{"id": "via_main", "kind": "road", "roman_usable": true, "waypoints": [[1, road_y], [p_width - 2, road_y]]},
			{"id": "track_main", "kind": "track", "roman_usable": true, "waypoints": [[2, track_y], [p_width - 3, track_y]]},
		],
		"settlement_placements": [], "roman_sites": [], "poi_placements": [],
		"patrol_routes": {}, "patrols": [], "convoys": [], "merchant_circuits": [],
	}
	var used := {}
	for i in n_communities:
		var sx := clampi(int((float(i % 8) + 0.5) * float(p_width - 6) / 8.0) + 3, 2, p_width - 3)
		var sy := clampi(int((float(i / 8) + 0.5) * float(p_height - 6) / maxf(1.0, ceilf(float(n_communities) / 8.0))) + 3, 2, p_height - 3)
		if sx == river_x or sx == river_x2:
			sx += 2
		while used.has(Vector2i(sx, sy)):
			sx = clampi(sx + 1, 2, p_width - 3)
		used[Vector2i(sx, sy)] = true
		bp.settlement_placements.append({"id": "comm_%02d" % i, "cell": [sx, sy], "subregion": "stress_all"})

	bp.roman_sites.append({"id": "depot_west", "name": {"en": "Depot", "pt-PT": "Depósito"}, "kind": "depot", "cell": [1, road_y], "subregion": "stress_all", "garrison_base": 0, "food_base": 0, "default_intel": "rumoured"})
	for f in n_forts:
		var fx := clampi(int((float(f) + 1.0) * float(p_width - 6) / float(n_forts + 1)) + 2, 3, p_width - 3)
		if fx == river_x or fx == river_x2:
			fx += 2
		bp.roman_sites.append({"id": "fort_%02d" % f, "name": {"en": "Castra %d" % f, "pt-PT": "Castra %d" % f}, "kind": "fort", "cell": [fx, clampi(road_y + 1, 2, p_height - 2)], "subregion": "stress_all", "garrison_base": 36, "food_base": 30, "default_intel": "unknown"})

	for p in n_patrols:
		var home_id := "fort_%02d" % (p % maxi(1, n_forts))
		var rname := "route_%02d" % p
		var wp1 := [rng.range_i(3, p_width - 4), road_y]
		var wp2 := [rng.range_i(3, p_width - 4), track_y]
		bp.patrol_routes[rname] = [wp1, wp2]
		bp.patrols.append({"id": "patrol_%02d" % p, "home": home_id, "route": rname, "men": 10})

	for m in n_merchants:
		var stops := []
		for k in mini(5, n_communities):
			stops.append("comm_%02d" % ((m * 3 + k) % n_communities))
		bp.merchant_circuits.append({"id": "merch_%02d" % m, "men": 4, "first_day": 1 + m, "away_days": 5, "silver": 35, "food": 12, "goods": {"straw": 6, "timber": 6}, "stops": stops})

	bp["company_start_site"] = "comm_00"
	bp["merchant_gate_km"] = [1.5, float(road_y) + 0.5]
	return compile(bp, {}, {}, seed_value)


static func _raster_waypoints(waypoints: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var seen := {}
	for i in range(waypoints.size() - 1):
		var a := Vector2i(int(waypoints[i][0]), int(waypoints[i][1]))
		var b := Vector2i(int(waypoints[i + 1][0]), int(waypoints[i + 1][1]))
		var cur := a
		while cur != b:
			if not seen.has(cur):
				seen[cur] = true
				out.append(cur)
			var dx := b.x - cur.x
			var dy := b.y - cur.y
			if absi(dx) >= absi(dy):
				cur.x += signi(dx)
			else:
				cur.y += signi(dy)
		if not seen.has(b):
			seen[b] = true
			out.append(b)
	return out
