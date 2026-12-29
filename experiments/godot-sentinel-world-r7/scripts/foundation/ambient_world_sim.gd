class_name AmbientWorldSim
extends RefCounted
## Lightweight deterministic movement simulation for dynamic regional entities
## (Roman patrols, Roman convoys, R6B merchants, and bandit bands) used by the R7-B
## navigable map and scalability benchmarks. Pure RefCounted, zero rendering dependency.

var world: WorldDefinition
var nav: WorldNavigator
var rng: WorldRng
var entities: Array[Dictionary] = []


func _init(p_world: WorldDefinition, p_nav: WorldNavigator, seed_value: int = 147) -> void:
	world = p_world
	nav = p_nav
	rng = WorldRng.new(seed_value ^ 0x5A17)
	_spawn_all()


func _spawn_all() -> void:
	entities.clear()

	# Roman patrols
	for pt in world.patrols:
		var home_id := str(pt.home)
		var start := world.site_pos_km(home_id) if world.all_sites_by_id.has(home_id) else world.company_start_km
		var rname := str(pt.route)
		var wps: Array = world.patrol_routes.get(rname, [])
		var wp_idx := rng.range_i(0, maxi(0, wps.size() - 1)) if not wps.is_empty() else 0
		entities.append({
			"id": str(pt.id), "kind": "patrol", "side": "rom", "men": int(pt.get("men", 10)),
			"speed_kmh": 3.6, "pos": start, "path": [], "waypoints": wps, "wp": wp_idx, "wait_h": 0.0,
		})

	# Roman convoys
	for cv in world.convoys:
		var from_id := str(cv.get("from", "depot_west"))
		var to_id := str(cv.to)
		if not world.all_sites_by_id.has(from_id) or not world.all_sites_by_id.has(to_id):
			continue
		var a := world.site_pos_km(from_id)
		var b := world.site_pos_km(to_id)
		entities.append({
			"id": str(cv.id), "kind": "convoy", "side": "rom", "men": int(cv.get("men", 10)),
			"speed_kmh": 2.6, "pos": a, "path": [],
			"waypoints": [[int(floor(b.x)), int(floor(b.y))], [int(floor(a.x)), int(floor(a.y))]],
			"wp": 0, "wait_h": rng.range_f(0.0, 6.0),
		})

	# R6B merchants
	for mc in world.merchant_circuits:
		var wps := []
		for sid in mc.get("stops", []):
			if world.settlements_by_id.has(sid):
				var cell: Array = world.settlements_by_id[sid].cell
				wps.append([int(cell[0]), int(cell[1])])
		if wps.is_empty():
			continue
		var start_idx := rng.range_i(0, wps.size() - 1)
		var start := world.cell_center_km(Vector2i(int(wps[start_idx][0]), int(wps[start_idx][1])))
		entities.append({
			"id": "merchant_" + str(mc.id), "kind": "merchant", "side": "lus", "men": int(mc.get("men", 4)),
			"speed_kmh": 3.0, "pos": start, "path": [], "waypoints": wps,
			"wp": (start_idx + 1) % wps.size(), "wait_h": rng.range_f(0.0, 4.0),
		})

	# Bandit bands anchored to bandit_activity POIs (or procedural fallback on stress maps)
	var band_idx := 1
	for p in world.pois:
		if str(p.get("category", "")) == "bandit_activity":
			var home := world.site_pos_km(p.id)
			var wps := _bandit_roam_waypoints(home)
			entities.append({
				"id": "bandits_%d" % band_idx, "kind": "bandit", "side": "lus", "men": 10,
				"speed_kmh": 3.8, "pos": home, "path": [], "waypoints": wps, "wp": 0, "wait_h": rng.range_f(1.0, 5.0),
			})
			band_idx += 1


func _bandit_roam_waypoints(home: Vector2) -> Array:
	var out := [[int(floor(home.x)), int(floor(home.y))]]
	for i in 3:
		var off := Vector2i(rng.range_i(-5, 5), rng.range_i(-5, 5))
		var target := nav.nearest_passable(world.km_to_cell(home) + off)
		out.append([target.x, target.y])
	return out


func step(dt_hours: float) -> void:
	for e in entities:
		if float(e.wait_h) > 0.0:
			e.wait_h = maxf(0.0, float(e.wait_h) - dt_hours)
			continue
		var path: Array = e.path
		if path.is_empty():
			var wps: Array = e.waypoints
			if wps.is_empty():
				continue
			var wp: Array = wps[int(e.wp)]
			var dest := world.cell_center_km(Vector2i(int(wp[0]), int(wp[1])))
			e.path = nav.find_path(e.pos, dest, str(e.side))
			e.wp = (int(e.wp) + 1) % wps.size()
			path = e.path
			if path.is_empty():
				e.wait_h = 2.0
				continue
		var rule: Dictionary = world.terrain_rule_at(e.pos)
		var speed := float(e.speed_kmh) * maxf(0.25, float(rule.speed)) * WorldNavigator.TRAVEL_PACE
		var budget := speed * dt_hours
		while budget > 0.0 and not path.is_empty():
			var nxt: Vector2 = path[0]
			var d: float = (e.pos as Vector2).distance_to(nxt)
			if d <= budget:
				e.pos = nxt
				path.remove_at(0)
				budget -= d
			else:
				e.pos = (e.pos as Vector2) + (nxt - (e.pos as Vector2)) / d * budget
				budget = 0.0
		if path.is_empty():
			e.wait_h = 3.0 if str(e.kind) == "merchant" else 1.5
