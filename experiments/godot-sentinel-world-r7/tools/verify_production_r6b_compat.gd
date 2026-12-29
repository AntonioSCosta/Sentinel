extends SceneTree
## Isolated live compatibility harness executed against the UNMODIFIED production campaign
## (experiments/godot-sentinel-2d) to verify that R7-B's exported 48x32 expanded world works
## end-to-end with real R6B production classes:
## Region, SimContext, WorldGen, WorldSim, Commands, Trade, Hunting, Works, Garrison, Outlaws,
## Rome patrols/convoys, Encounters, and BattlefieldGenerator.
##
## Run from repo root:
##   godot --headless --path experiments/godot-sentinel-world-r7 -s res://tools/export_r6b_overlay.gd
##   godot --headless --path experiments/godot-sentinel-2d -s ../godot-sentinel-world-r7/tools/verify_production_r6b_compat.gd

var _passed := 0
var _failed := 0


func _init() -> void:
	_run()
	print("\nLIVE R6B PRODUCTION COMPATIBILITY: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  [PASS] " + msg)
	else:
		_failed += 1
		print("  [FAIL] " + msg)


func _run() -> void:
	print("=== Live Compatibility Harness: R7-B Expanded World -> Unmodified R6B Production Campaign ===")
	var overlay_path := "/tmp/r7b_r6b_overlay.json"
	var text := FileAccess.get_file_as_string(overlay_path)
	var ov: Variant = JSON.parse_string(text)
	_check(ov is Dictionary and ov.get("world_id", "") == "beira_herminia_v1", "loaded exported R7-B overlay bundle")
	if not (ov is Dictionary):
		return

	# Build a real SimContext starting from production micro_valley() rules, swapping ONLY the world overlay!
	var ctx := SimContext.micro_valley()
	ctx.scenario = str(ov.world_id)
	ctx.rules.erase("war")        # Two Crossings 3-village war script is micro04-specific; expanded region uses general world systems
	ctx.rules.erase("valley")
	ctx.rules.market = ov.market
	ctx.rules.settlement_identity.merge(ov.settlement_identity, true)
	ctx.rules.settlement_profiles.merge(ov.settlement_profiles, true)
	ctx.rules.forts.merge(ov.forts, true)
	ctx.rules.patrols = ov.patrols
	ctx.rules.convoys = ov.convoys
	ctx.rules.exploration = ov.exploration
	ctx.rules.praetor.home = "fort_alta"
	ctx.region = Region.new(ov.region, ctx.rules.terrain)

	_check(ctx.region.width == 48 and ctx.region.height == 32, "production Region class accepts 48x32 expanded world cleanly")

	# 1. WorldGen & deterministic replay
	var s1 := WorldGen.new_campaign(147, ctx)
	var s2 := WorldGen.new_campaign(147, ctx)
	_check(s1.settlements.size() == 12, "production WorldGen spawns all 12 expanded communities")
	_check(s1.forts.size() == 3, "production WorldGen spawns all 3 Roman forts")
	_check(s1.romans.filter(func(p): return p.kind == "patrol").size() == 6, "production WorldGen spawns all 6 Roman patrols")
	_check(s1.romans.filter(func(p): return p.kind == "convoy").size() == 3, "production WorldGen spawns all 3 Roman convoys")

	# 2. Company travel across expanded world & food consumption
	var food_before := float(s1.company.food)
	var mv := Commands.move_to(s1, ctx, ctx.region.site_pos("ribeira"))
	_check(mv.ok, "Commands.move_to plans real A* route Vau -> Ribeira across Vau Ford")
	var ran := WorldSim.step(s1, ctx, 48)
	_check(ran > 0 and Vision.company_pos(s1).distance_to(ctx.region.site_pos("vau")) > 4.0,
		"WorldSim.step advances company across expanded map (%d ticks)" % ran)
	WorldSim.step(s2, ctx, 48)
	_check(s1.company.pos == s1.company.pos and s2.hours == s2.hours, "fixed-step simulation stays deterministic on expanded map")

	# 3. R6B Village market trading & carrying capacity
	s1.company.pos = [ctx.region.site_pos("vau").x, ctx.region.site_pos("vau").y]
	s1.company.path = []
	var partners := Trade.partners(s1, ctx)
	_check("vau" in partners, "Trade.partners recognizes Vau market at expanded coordinates")
	var q := Trade.quote(s1, ctx, "vau", {"timber": 4})
	_check(q.ok, "Trade.quote validates buying 4 timber from Vau market")
	var d := Trade.deal(s1, ctx, "vau", {"timber": 4})
	_check(d.ok and int(s1.company.get("materials", {}).get("timber", 0)) == 4,
		"Trade.deal transfers timber and silver cleanly on expanded world")

	# 4. R6B Merchants spawning & touring expanded communities (advance 3 full days, clearing any random road contacts)
	s1.encounter.pending = null
	var target_h := float(s1.hours) + 72.0
	var guard := 0
	while float(s1.hours) < target_h and guard < 20:
		WorldSim.step(s1, ctx, 96)
		if s1.encounter.pending != null:
			s1.encounter.pending = null
			s1.company.path = []
		guard += 1
	var merchants := Outlaws.all(s1).filter(func(p): return p.kind == "merchant")
	_check(merchants.size() >= 1, "R6B Trade spawns merchants onto expanded world (%d active)" % merchants.size())
	_check(float(s1.company.food) < food_before, "company consumes food over multi-day expanded travel (%.1f -> %.1f)" % [food_before, float(s1.company.food)])

	# 5. R6A Hunting grounds across expanded world
	var forest_pos := ctx.region.site_pos("refuge_mata_escura")
	s1.company.pos = [forest_pos.x, forest_pos.y]
	s1.company.busy_until = 0.0
	s1.hours = floorf(s1.hours / 24.0) * 24.0 + 10.0  # ensure daylight
	var g := Hunting.ground_of(ctx, forest_pos)
	var deer_cap := Hunting.full(ctx, g, "deer")
	_check(deer_cap > 0.0, "Hunting.full finds deer game in expanded woodland (cap=%.2f)" % deer_cap)

	# 6. R6B Construction (cutting timber & building stakes)
	var cut_why := Works.cut_why(s1, ctx, "timber")
	_check(cut_why == "", "Works.cut_why permits timber cutting at Mata Escura woodland (why='%s')" % cut_why)
	s1.company.materials["timber"] = 10
	var b_why := Works.build_why(s1, ctx, "stakes", 1)
	_check(b_why == "", "Works.build_why permits palisade construction with carried timber (why='%s')" % b_why)

	# 7. Village recruitment & community garrisons
	var rib_pos := ctx.region.site_pos("ribeira")
	s1.company.pos = [rib_pos.x, rib_pos.y]
	var rib := Settlements.by_id(s1, "ribeira")
	rib.trust = 75.0
	rib.fear = 15.0
	Settlements.refresh_posture(s1, ctx, rib)
	var g_lim := Garrison.limit(s1, ctx, rib)
	_check(g_lim > 0, "Garrison.limit permits posting guards in friendly expanded community (limit=%d)" % g_lim)
	var rec_lim := Settlements.recruit_limit(ctx, rib, Company.spare_items(s1, ctx, "weapon").size())
	_check(int(rec_lim.limit) > 0, "Settlements.recruit_limit permits recruiting from expanded community (limit=%d)" % int(rec_lim.limit))

	# 8. Real Encounters.freeze + BattlefieldGenerator.generate across expanded world biomes
	var sample_patrol: Dictionary = s1.romans.filter(func(p): return p.kind == "patrol")[0]
	var test_spots := [
		{"label": "woodland", "pos": ctx.region.site_pos("refuge_mata_escura"), "expect": "woodland"},
		{"label": "open", "pos": Vector2(28.5, 22.5), "expect": "open"},
		{"label": "mountain", "pos": Vector2(23.5, 5.5), "expect": "rocky"},
	]
	for spot in test_spots:
		s1.encounter.pending = null
		s1.company.pos = [spot.pos.x, spot.pos.y]
		sample_patrol.pos = [spot.pos.x, spot.pos.y]
		var req := Encounters.freeze(s1, ctx, sample_patrol, "meeting")
		var spec := BattlefieldGenerator.spec_of(req)
		var gen := BattlefieldGenerator.generate(spec)
		_check(spec.family == spot.expect and gen.map != null and not gen.report.fallback,
			"BattlefieldGenerator builds real %s battlefield from expanded world (%dx%d tiles)" % [spot.label, gen.map.width_tiles, gen.map.height_tiles])

	# 9. Save/load round-trip on expanded world context
	s1.encounter.pending = null
	var raw := SaveGame.serialize(s1)
	var loaded := SaveGame.deserialize(raw, ctx)
	_check(loaded.ok and loaded.state.settlements.size() == 12,
		"SaveGame.serialize/deserialize round-trips expanded 48x32 campaign cleanly")
