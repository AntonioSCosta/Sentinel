extends SceneTree
## R7-B.1 Visual & Functional Regression Test Suite.
## Verifies asset loading, shader integrity, deterministic landscape tracing,
## strict separation between decorative rendering and authoritative geography/pathfinding,
## fog-of-war discovery gating, camera zoom bounds, entity roles, and EN/PT-PT localisation.

var _passed := 0
var _failed := 0


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  [PASS] %s" % label)
	else:
		_failed += 1
		printerr("  [FAIL] %s" % label)


func _initialize() -> void:
	print("\n=== R7-B.1 Visual Overhaul & Immersion Regression Tests ===")

	# 1. Reused asset catalogue integrity (all 50 textures + 3 fonts + 9-patch)
	var expected_vau := [
		"meadow", "oak", "holm", "copper", "pine", "fir", "poplar", "scrub", "heather",
		"rock", "granite", "reed", "shadow", "logs", "river", "ford", "bridge", "road",
		"trail", "hut", "fire", "light", "basket", "people32", "civil32",
	]
	var expected_region := [
		"peak", "ridge", "hill", "farm", "castro", "hillfort", "market", "granary",
		"wheat", "vine", "marching_camp", "fort", "camp", "garrison", "oxthraca",
		"abandoned", "shelter", "high_refuge", "cave", "grotto", "dolmen",
		"sanctuary", "sacred_grove", "travellers",
	]
	var missing: Array[String] = []
	for id in expected_vau:
		if WorldAssets.tex(id) == null:
			missing.append("vau/" + id)
	for id in expected_region:
		if WorldAssets.tex(id) == null:
			missing.append("region/" + id)
	if WorldAssets.ui_panel_9patch() == null:
		missing.append("ui/iron_bronze_9patch")
	_check(missing.is_empty(), "all 50 reused visual textures load cleanly (missing=%s)" % str(missing))
	_check(WorldAssets.font_title() != null and WorldAssets.font_body() != null and WorldAssets.font_body_bold() != null,
		"Cinzel & EB Garamond fonts load cleanly")

	# 2. Atmosphere shader compiles cleanly
	var sh: Shader = load("res://scripts/view/world_atmosphere.gdshader")
	_check(sh != null and sh.code.contains("uniform sampler2D knowledge") and sh.code.contains("uniform bool atlas"),
		"world_atmosphere.gdshader loads with fog-of-war and lighting uniforms")

	# 3. Deterministic landscape trace & strict separation from authoritative geography
	var world := WorldBlueprintLoader.load_default(147)
	var cells_before := world.cells.duplicate()
	var elev_before := world.elevation.duplicate()
	var nav := WorldNavigator.new(world)
	var base_route := nav.preview_route(world.site_pos_km("vau"), world.site_pos_km("igaedis"), "lus", {})

	var trace_a := WorldLandscapeTrace.build(world, MapCanvas.CELL_PX)
	var trace_b := WorldLandscapeTrace.build(world, MapCanvas.CELL_PX)
	_check(world.cells == cells_before and world.elevation == elev_before,
		"WorldLandscapeTrace never mutates authoritative WorldDefinition cells or elevation")
	_check(trace_a.rivers.size() >= 2 and trace_a.rivers.size() == trace_b.rivers.size(),
		"landscape trace builds deterministic meandering rivers (%d streams)" % trace_a.rivers.size())
	_check(trace_a.rivers[0] == trace_b.rivers[0],
		"same seed produces bit-identical meandering river vertices")
	_check(trace_a.roads.size() == world.roads.size() and trace_a.roads.size() >= 3,
		"landscape trace builds organic ribbons for all %d regional roads/tracks" % trace_a.roads.size())
	_check(trace_a.banks.size() >= 15,
		"riverbank vegetation & stone scatter generated deterministically (%d props)" % trace_a.banks.size())

	# Crossings pinned strictly to river trace (every ford/bridge cell lies within 0.35 cell of a river point)
	var crossings_pinned := true
	for y in world.height:
		for x in world.width:
			var k := world.kind_at(Vector2i(x, y))
			if k == "ford" or k == "bridge":
				var cpx := world.km_to_px(world.cell_center_km(Vector2i(x, y)), MapCanvas.CELL_PX)
				var best_d := 99999.0
				for pt in trace_a.stream_points:
					best_d = minf(best_d, cpx.distance_to(pt))
				if best_d > MapCanvas.CELL_PX * 0.35:
					crossings_pinned = false
	_check(crossings_pinned, "every authoritative ford and bridge remains strictly pinned to the meandering river")

	# Decorative trace + rendering setup never alters route previews or site reachability
	var after_route := nav.preview_route(world.site_pos_km("vau"), world.site_pos_km("igaedis"), "lus", {})
	_check(base_route.reachable == after_route.reachable and is_equal_approx(float(base_route.hours), float(after_route.hours)),
		"decorative woodland/mountain presentation does not alter route hours or reachability")

	# 4. Elevation prominence agrees with authoritative mountain cells
	var mtn_prom_sum := 0.0
	var mtn_count := 0
	var plain_prom_sum := 0.0
	var plain_count := 0
	for y in world.height:
		for x in world.width:
			var c := Vector2i(x, y)
			var k := world.kind_at(c)
			var pr: float = trace_a.ridge_prominence[y * world.width + x]
			if k == "mountain":
				mtn_prom_sum += pr
				mtn_count += 1
			elif k == "plain":
				plain_prom_sum += pr
				plain_count += 1
	_check(mtn_count > 0 and plain_count > 0 and (mtn_prom_sum / float(mtn_count)) > (plain_prom_sum / float(plain_count)),
		"mountain relief prominence strictly exceeds open countryside prominence")

	# 5. Discovery gating in LandmarksLayer (never exposes unknown sites under fog)
	var intel := {}
	for s in world.all_sites:
		intel[str(s.id)] = str(s.get("default_intel", "unknown"))
	var landmarks := LandmarksLayer.new()
	landmarks.world = world
	landmarks.site_intel = intel
	landmarks.reveal_all = false
	var hidden_unknown_ok := true
	var visible_known_ok := true
	for s in world.all_sites:
		var sid := str(s.id)
		var st := str(intel[sid])
		var shown := landmarks.is_site_visible(sid)
		if st == "unknown" and shown:
			hidden_unknown_ok = false
		if st == "known" and not shown:
			visible_known_ok = false
	_check(hidden_unknown_ok and visible_known_ok,
		"LandmarksLayer hides unknown settlements/POIs when fog is active and shows known sites")
	landmarks.reveal_all = true
	_check(landmarks.is_site_visible("igaedis"),
		"debug atlas mode reveals uncharted sites only when reveal_all is enabled")
	landmarks.free()

	# 6. Ambient living-world entities include distinct visual roles
	var sim := AmbientWorldSim.new(world, nav, 147)
	sim.step(2.0)
	var roles := {}
	for e in sim.entities:
		roles[str(e.kind)] = int(roles.get(str(e.kind), 0)) + 1
	_check(roles.has("merchant") and roles.has("patrol") and roles.has("convoy") and roles.has("bandit") and roles.has("travellers"),
		"living world spawns merchants, patrols, convoys, bandits, and civilian travellers (%s)" % str(roles))

	# 7. Camera zoom range and clamping
	var cam := WorldCamera.new()
	_check(cam.min_zoom <= 0.50 and cam.max_zoom >= 2.20,
		"WorldCamera supports regional-to-local zoom range (%.2f .. %.2f)" % [cam.min_zoom, cam.max_zoom])
	cam.free()

	# 8. EN / PT-PT localisation parity and explicit [Debug] fog labelling
	var txt := FileAccess.get_file_as_string("res://data/strings.json")
	var parsed: Dictionary = JSON.parse_string(txt)
	var en: Dictionary = parsed.get("en", {})
	var pt: Dictionary = parsed.get("pt-PT", {})
	var missing_pt: Array[String] = []
	for k in en.keys():
		if not pt.has(k):
			missing_pt.append(str(k))
	_check(missing_pt.is_empty() and en.size() == pt.size(),
		"EN and PT-PT string catalogues have 100%% key parity (%d keys)" % en.size())
	_check(str(en.get("fog_toggle", "")).contains("Debug") and str(pt.get("fog_toggle", "")).contains("Debug"),
		"developer fog toggle is explicitly labelled as Debug in EN and PT-PT")

	# 9. R9-A geographical contract remains intact & decoupled from rendering
	var r9a := R9AWorldContract.new(world, nav)
	var snap := r9a.export_snapshot(intel, {})
	_check(str(snap.contract) == R9AWorldContract.CONTRACT_ID and (snap.settlements as Array).size() == 12,
		"R9AWorldContract snapshot remains unchanged (%s, 12 settlements)" % str(snap.contract))

	print("\nR7-B.1 VISUAL TESTS: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
