extends SceneTree
## Automated headless validation suite for the R7-A navigable world prototype.

var _passed := 0
var _failed := 0


func _init() -> void:
	_run_all()
	print("\nR7-A TESTS: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  [PASS] " + msg)
	else:
		_failed += 1
		print("  [FAIL] " + msg)


func _run_all() -> void:
	print("=== R7-A World Prototype Tests ===")

	# 1. Deterministic generation
	var w1 := WorldPrototypeData.build(147)
	var w2 := WorldPrototypeData.build(147)
	var w3 := WorldPrototypeData.build(999)
	_check(w1.cells == w2.cells, "same seed produces identical terrain cells")
	_check(w1.elevation == w2.elevation, "same seed produces identical elevation grid")
	_check(w1.cells != w3.cells, "different seed changes procedural minor terrain variation")
	_check(w1.sites.size() == 22, "prototype defines 22 total sites (12 communities, 4 Roman, 6 POIs)")

	# 2. Settlement placement & bounds
	var ids := {}
	var all_passable := true
	var communities := 0
	for s in w1.sites:
		var id := str(s.id)
		_check(not ids.has(id), "unique site id: " + id)
		ids[id] = true
		var c := Vector2i(s.cell[0], s.cell[1])
		if not w1.in_bounds(c) or not w1.passable(c):
			all_passable = false
		if s.kind in ["village", "castro"]:
			communities += 1
	_check(all_passable, "all sites sit inside bounds on passable non-river cells")
	_check(communities == 12, "recommended first region holds 12 communities (within 8-15 target)")

	# 3. Reachability & river crossings
	var pf := WorldPathfinder.new(w1)
	var start := w1.site_pos("vau")
	var all_reachable := true
	for s in w1.sites:
		if s.id == "vau":
			continue
		var p := pf.find_path(start, w1.site_pos(s.id), "lus")
		if p.is_empty():
			all_reachable = false
			print("    unreachable site: " + s.id)
	_check(all_reachable, "every settlement, Roman camp, and POI is reachable from Vau")

	# Roman road reachability between depot and forts
	var rom_path := pf.find_path(w1.site_pos("depot_west"), w1.site_pos("castra_ripae"), "rom")
	_check(not rom_path.is_empty(), "Roman columns can march from depot_west to castra_ripae")

	# River crossings & closed ford rerouting
	var vau_to_rib_open := pf.preview_route(w1.site_pos("vau"), w1.site_pos("ribeira"))
	var vau_to_rib_no_ford := pf.find_path(w1.site_pos("vau"), w1.site_pos("ribeira"), "lus", {}, ["ford"])
	_check(vau_to_rib_open.reachable and "ford" in vau_to_rib_open.crossings, "Vau -> Ribeira crosses river via ford")
	_check(not vau_to_rib_no_ford.is_empty() and vau_to_rib_no_ford.size() > (vau_to_rib_open.points as Array).size(),
		"closing fords forces longer detour via Roman bridge")

	# 4. Hidden paths shortcut & Roman exclusion
	var souto_to_lancia_base := pf.preview_route(w1.site_pos("souto"), w1.site_pos("lancia"), {})
	var souto_to_lancia_open := pf.preview_route(w1.site_pos("souto"), w1.site_pos("lancia"), {"shallows_north": true, "pass_herminio": true})
	_check(float(souto_to_lancia_open.hours) < float(souto_to_lancia_base.hours),
		"discovered hidden paths shorten mountain/river crossing (%.1fh -> %.1fh)" % [float(souto_to_lancia_base.hours), float(souto_to_lancia_open.hours)])
	var rom_hidden := pf.find_path(w1.site_pos("souto"), w1.site_pos("lancia"), "rom", {"shallows_north": true, "pass_herminio": true})
	var rom_base := pf.find_path(w1.site_pos("souto"), w1.site_pos("lancia"), "rom", {})
	_check(rom_hidden == rom_base, "Roman pathfinding never uses Lusitanian hidden paths")

	# 5. Terrain-dependent travel speed
	var road_spd := float(WorldPrototypeData.TERRAIN_RULES["road"].speed)
	var plain_spd := float(WorldPrototypeData.TERRAIN_RULES["plain"].speed)
	var forest_spd := float(WorldPrototypeData.TERRAIN_RULES["forest"].speed)
	var mtn_spd := float(WorldPrototypeData.TERRAIN_RULES["mountain"].speed)
	_check(road_spd > plain_spd and plain_spd > forest_spd and forest_spd > mtn_spd,
		"terrain travel speeds follow road > plain > forest > mountain")
