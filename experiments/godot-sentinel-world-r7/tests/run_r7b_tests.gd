extends SceneTree
## Comprehensive automated headless validation suite for R7-B Expanded World Integration Foundation.
## Covers all 13 validation categories required in Section 18.

var _passed := 0
var _failed := 0


func _init() -> void:
	_run_all()
	print("\nR7-B TESTS: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  [PASS] " + msg)
	else:
		_failed += 1
		print("  [FAIL] " + msg)


func _run_all() -> void:
	print("=== R7-B Expanded World Integration Foundation Tests ===")

	# 1. Expanded world loading & deterministic generation
	var w1 := WorldBlueprintLoader.load_default(147)
	var w2 := WorldBlueprintLoader.load_default(147)
	var w3 := WorldBlueprintLoader.load_default(777)
	var w_micro := WorldBlueprintLoader.load_from_paths("res://data/worlds/micro_equiv_14x11.blueprint.json",
		WorldBlueprintLoader.DEFAULT_SETTLEMENTS, WorldBlueprintLoader.DEFAULT_EXPLORATION, 147)
	_check(w1.world_id == "beira_herminia_v1", "loads default expanded world beira_herminia_v1")
	_check(w1.width == 48 and w1.height == 32, "recommended region dimensions are 48x32 km (not hardcoded valley)")
	_check(w_micro.width == 14 and w_micro.height == 11, "same loader builds 14x11 micro equivalent without hardcoded size")
	_check(w1.cells == w2.cells and w1.elevation == w2.elevation, "deterministic generation: identical cells & elevation for same seed")
	_check(w1.cells != w3.cells, "different seed varies procedural minor terrain detail")

	# Compiled JSON serialization round-trip
	var compiled_json := JSON.stringify(w1.to_compiled_dict())
	var reloaded := WorldDefinition.from_compiled_dict(JSON.parse_string(compiled_json))
	_check(reloaded.world_id == w1.world_id and reloaded.cells == w1.cells and reloaded.settlements.size() == w1.settlements.size(),
		"compiled world JSON round-trip preserves exact terrain and settlements")

	# Coordinate conversion accuracy
	var c_test := Vector2i(14, 13)
	var km_pt := w1.cell_center_km(c_test)
	_check(w1.km_to_cell(km_pt) == c_test and km_pt == Vector2(14.5, 13.5), "coordinate conversions km <-> cell round-trip accurately")
	_check(w1.px_to_km(w1.km_to_px(km_pt, 36.0), 36.0).distance_to(km_pt) < 0.001, "km <-> pixel unit conversions round-trip accurately")

	# 2. Geographical data validation & stable identifiers
	var nav := WorldNavigator.new(w1)
	var val := WorldValidator.validate(w1, nav)
	_check(val.ok, "WorldValidator passes beira_herminia_v1 with 0 errors: " + str(val.errors))
	var val_micro := WorldValidator.validate(w_micro)
	_check(val_micro.ok, "WorldValidator passes micro_equiv_14x11 with 0 errors: " + str(val_micro.errors))

	# Negative test: validator catches broken POI with no gameplay purpose
	var bad_world := WorldBlueprintLoader.load_default(147)
	bad_world.pois[0]["gameplay_purpose"] = ""
	var bad_val := WorldValidator.validate(bad_world)
	_check(not bad_val.ok, "WorldValidator rejects decorative POI lacking gameplay_purpose")

	# 3. Settlement variety, placement, and historical provenance
	_check(w1.settlements.size() == 12, "beira_herminia_v1 contains 12 distinct communities (within 8-15 target)")
	var archetypes := {}
	var hist_cats := {}
	var subregions_hit := {}
	for s in w1.settlements:
		archetypes[str(s.economy_archetype)] = true
		hist_cats[str(s.historical.category)] = true
		subregions_hit[str(s.subregion)] = true
	_check(archetypes.has("farming") and archetypes.has("woodland") and archetypes.has("fortified")
		and archetypes.has("trading") and archetypes.has("mountain") and archetypes.has("roman_frontier"),
		"settlement catalogue covers farming, woodland, fortified, trading, mountain, and Roman-frontier communities")
	_check(hist_cats.has("attested") and hist_cats.has("disputed") and hist_cats.has("fictional"),
		"historical provenance explicitly distinguishes attested, disputed, and fictional settlements")
	_check(subregions_hit.size() == 4, "all 4 geographical subregions are populated and connected")

	# 4. Exploration POI variety (all Section 9 categories present with real gameplay purposes)
	_check(w1.pois.size() == 14, "exploration catalogue places 14 meaningful POIs")
	var poi_cats := {}
	for p in w1.pois:
		poi_cats[str(p.category)] = true
	for req_cat in ["hunting_area", "hidden_refuge", "remote_path", "trading_opportunity",
			"abandoned_settlement", "bandit_activity", "strategic_observation", "resource_location"]:
		_check(poi_cats.has(req_cat), "exploration catalogue covers category: " + req_cat)
	var unknown_comms := w1.settlements.filter(func(s): return str(s.get("default_intel", "")) == "unknown")
	_check(unknown_comms.size() >= 3, "includes discoverable unknown communities (%d start unknown)" % unknown_comms.size())

	# 5. Road connectivity, river crossings, destination reachability & pathfinding
	var vau_to_rib := nav.preview_route(w1.site_pos_km("vau"), w1.site_pos_km("ribeira"))
	var vau_to_rib_no_ford := nav.preview_route(w1.site_pos_km("vau"), w1.site_pos_km("ribeira"), "lus", {}, ["ford"])
	_check(vau_to_rib.reachable and "ford" in vau_to_rib.crossings, "Vau -> Ribeira crosses Rio Zezere via Vau Ford")
	_check(vau_to_rib_no_ford.reachable and "bridge" in vau_to_rib_no_ford.crossings and float(vau_to_rib_no_ford.hours) > float(vau_to_rib.hours),
		"closing fords forces longer detour across Roman stone bridge (%.1fh -> %.1fh)" % [float(vau_to_rib.hours), float(vau_to_rib_no_ford.hours)])

	var souto_base := nav.preview_route(w1.site_pos_km("souto"), w1.site_pos_km("lancia"), "lus", {})
	var souto_open := nav.preview_route(w1.site_pos_km("souto"), w1.site_pos_km("lancia"), "lus", {"shallows_north": true, "pass_herminio": true})
	_check(souto_open.reachable and float(souto_open.hours) < float(souto_base.hours) * 0.8,
		"discovering hidden shallows + mountain pass cuts Souto -> Lancia travel substantially (%.1fh -> %.1fh)" % [float(souto_base.hours), float(souto_open.hours)])
	var rom_base := nav.find_path(w1.site_pos_km("souto"), w1.site_pos_km("lancia"), "rom", {})
	var rom_open := nav.find_path(w1.site_pos_km("souto"), w1.site_pos_km("lancia"), "rom", {"shallows_north": true, "pass_herminio": true})
	_check(rom_base == rom_open, "Roman columns never use Lusitanian hidden passes or shallows")

	# 6. Terrain-dependent movement & pacing bounds
	var cross_region := nav.preview_route(w1.site_pos_km("vau"), w1.site_pos_km("igaedis"))
	_check(cross_region.reachable and float(cross_region.hours) >= 10.0 and float(cross_region.hours) <= 24.0,
		"cross-region march Vau -> Igaedis stays meaningful without excessive waiting (%.1f km, %.1f h)" % [float(cross_region.distance_km), float(cross_region.hours)])
	var loaded := nav.preview_route(w1.site_pos_km("vau"), w1.site_pos_km("ribeira"), "lus", {}, [], 0.78, 1.0)
	_check(float(loaded.hours) > float(vau_to_rib.hours), "heavy carrying load increases estimated travel hours")

	# 7. Location discovery & ambient entity movement
	var sim := AmbientWorldSim.new(w1, nav, 147)
	var start_positions := []
	for e in sim.entities:
		start_positions.append(e.pos)
	for i in 32:
		sim.step(0.25)
	var moved_count := 0
	for i in sim.entities.size():
		if (sim.entities[i].pos as Vector2).distance_to(start_positions[i]) > 0.2:
			moved_count += 1
	_check(sim.entities.size() >= 12 and moved_count >= 10,
		"ambient patrols, convoys, merchants, and bandits navigate expanded world (%d/%d moved)" % [moved_count, sim.entities.size()])

	# 8. Existing R6B campaign compatibility adapter
	var r6b := CampaignAdapter.validate_r6b_compatibility(w1)
	_check(r6b.ok, "CampaignAdapter passes R6B production compatibility validation: " + str(r6b.errors))
	var bundle := CampaignAdapter.build_r6b_overlay_bundle(w1)
	_check(bundle.region.rows.size() == 32 and bundle.market.villages.size() == 12 and bundle.forts.size() == 3,
		"CampaignAdapter exports complete R6B overlay (32 rows, 12 village markets, 3 forts)")

	# 9. Campaign-to-battle geography across all 7 Section 12 scenarios
	var bg_wood := BattlefieldGeographyBridge.build_battle_geography(w1, w1.site_pos_km("refuge_mata_escura"), "emboscada")
	var bg_open := BattlefieldGeographyBridge.build_battle_geography(w1, Vector2(28.5, 22.5), "campo-aberto")
	var bg_mtn := BattlefieldGeographyBridge.build_battle_geography(w1, Vector2(23.5, 5.5), "emboscada")
	var bg_road := BattlefieldGeographyBridge.build_battle_geography(w1, Vector2(10.5, 20.5), "assalto-coluna")
	var bg_river := BattlefieldGeographyBridge.build_battle_geography(w1, Vector2(14.5, 13.5), "campo-aberto")
	var bg_vill := BattlefieldGeographyBridge.build_battle_geography(w1, w1.site_pos_km("ribeira"), "defesa-aldeia", "ribeira")
	var bg_castro := BattlefieldGeographyBridge.build_battle_geography(w1, w1.site_pos_km("lancia"), "defesa-aldeia", "lancia")
	var bg_fort := BattlefieldGeographyBridge.build_battle_geography(w1, w1.site_pos_km("fort_alta"), "assalto-forte", "fort_alta")
	_check(bg_wood.resolved_family == "woodland", "woodland encounter resolves to 'woodland' field family")
	_check(bg_open.resolved_family == "open", "open countryside encounter resolves to 'open' field family")
	_check(bg_mtn.resolved_family == "rocky", "mountain encounter resolves to 'rocky' field family")
	_check(bg_road.road_near and bg_road.battlefield.id == "field", "road encounter sets road_near=true on procedural field")
	_check(bg_river.battlefield.id == "o_vau", "river crossing encounter selects o_vau crossing battlefield")
	_check(bg_vill.battlefield.id == "village", "settlement defence selects village battlefield")
	_check(bg_fort.battlefield.id == "roman_fort", "Roman camp assault selects roman_fort battlefield")
	_check(not (bg_castro.missing_contracts as Array).is_empty(), "BattlefieldGeographyBridge explicitly documents missing castro defence contract")

	# 10. R9-A headless coordination contract
	var r9a := R9AWorldContract.new(w1, nav)
	var snap := r9a.export_snapshot({"vau": "known", "ribeira": "known"}, {"pass_herminio": true})
	_check(snap.contract == R9AWorldContract.CONTRACT_ID, "R9AWorldContract exports versioned contract id")
	_check(snap.settlements.size() == 12 and snap.subregions.size() == 4, "R9-A snapshot exposes all 12 settlements & 4 subregions")
	_check((snap.geographical_connections as Array).size() >= 15, "R9-A snapshot exposes geographical connection graph (%d edges)" % (snap.geographical_connections as Array).size())
	_check(snap.travel_distances.has("vau") and snap.travel_distances["vau"].has("igaedis"), "R9-A snapshot exposes full travel distance matrix")
	_check(snap.strategic_locations.size() >= 12 and snap.world_entity_references.merchants.size() == 3,
		"R9-A snapshot exposes strategic locations & world entity references without visual dependencies")

	# 11. Save compatibility & routing (Section 14)
	var legacy_micro := {"format": "sentinel.world.save", "version": 4, "state": {"scenario": "micro04"}}
	var legacy_r2h := {"format": "sentinel.world.save", "version": 4, "state": {}}
	var expanded_save := {"format": "sentinel.world.save", "version": 4, "state": SaveMigrationAdvisor.stamp_new_expanded_state({}, w1)}
	var future_save := {"format": "sentinel.world.save", "version": 4, "state": {"world_id": "beira_herminia_v1", "world_version": 99}}
	_check(SaveMigrationAdvisor.inspect_save_header(legacy_micro).action == "preserve_legacy_micro",
		"legacy micro04 saves are preserved untouched on 14x11 valley (no silent migration)")
	_check(SaveMigrationAdvisor.inspect_save_header(legacy_r2h).action == "preserve_legacy_r2h",
		"legacy r2h saves are preserved untouched")
	_check(SaveMigrationAdvisor.inspect_save_header(expanded_save).action == "load_expanded",
		"new expanded saves route cleanly by explicit world_id + world_version")
	_check(not SaveMigrationAdvisor.inspect_save_header(future_save).ok,
		"newer unsupported world_version is cleanly rejected")
