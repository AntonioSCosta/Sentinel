extends SceneTree
## Integration checks for Sentinel 2D V0.2: the O Vau art pack drawn over the tactical simulation.
##   godot --headless --path . --script res://tools/test_integration_2d.gd
## Covers: art pack and sheet layout, one sprite per simulated person, drawn obstacles == simulated obstacles,
## soldiers never inside drawn water/cliffs/huts during a real fight, altitude transitions, presentation never
## changing the simulation (same hash with and without the renderers).
var _main: Node
var _results: Array[Dictionary] = []

func _check(name: String, cond: bool, detail := "") -> void:
	_results.append({"name": name, "passed": cond})
	print("[%s] %s%s" % ["PASS" if cond else "FAIL", name, (" — " + detail) if not detail.is_empty() else ""])

func _initialize() -> void:
	_run.call_deferred()

func _trial_hash(s: BattleSim2D) -> String:
	var acc := 0.0
	for u in s.units:
		acc += snappedf(u.pos.x, 0.001) * 1.3 + snappedf(u.pos.y, 0.001) * 2.7 + snappedf(u.hp, 0.01)
	return "%.3f|%d|%d" % [acc, int(s.stats["rom_dead"]), int(s.stats["lus_dead"])]

func _run() -> void:
	# ── art pack ──
	var ok := true
	var detail := ""
	for px in [24, 32]:
		var tex := VauArt.sheet(px)
		var cell := VauArt.cell(px)
		var good := tex.get_width() == cell.x * VauArt.COLUMNS and tex.get_height() == cell.y * 40
		ok = ok and good
		detail += "%dpx=%dx%d " % [px, tex.get_width(), tex.get_height()]
	_check("Art: character sheets have 12 columns x 40 rows of cells", ok, detail)
	var needed := ["meadow", "road", "river", "ford", "bridge", "trail", "oak", "holm", "pine", "fir", "copper", "hut", "cliff",
		"granite", "rock", "heather", "scrub", "reed", "fence", "logs", "jar", "basket", "fire", "shadow", "light"]
	var missing := []
	for id in needed:
		if not ResourceLoader.exists("res://assets/vau/%s.png" % id):
			missing.append(id)
	_check("Art: every scenery texture exists", missing.is_empty(), str(missing))
	var sim_roles := ["viriato", "espadeiro", "lanceiro", "fundeiro", "legionario", "velite"]
	var rows_ok := true
	for r in sim_roles:
		rows_ok = rows_ok and VauArt.ROLE_ROW.has(r)
	_check("Art: every simulated role has a character row", rows_ok)
	var distinct := {}
	for r in sim_roles:
		distinct[VauArt.ROLE_ROW[r]] = true
	_check("Art: Romans and Lusitanians are visually distinct (6 roles, 6 rows; Romans rows 4-5, Lusitanians 0-3)",
		distinct.size() == 6 and VauArt.ROLE_ROW["legionario"] >= 4 and VauArt.ROLE_ROW["velite"] >= 4 and VauArt.ROLE_ROW["lanceiro"] < 4)
	var looks := {}
	for i in range(1, 60):
		looks[VauArt.look_of(i)] = true
	_check("Art: soldiers get all four modular looks", looks.size() == 4)

	# ── scene ──
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	await process_frame
	await process_frame
	var sim: BattleSim2D = _main.sim
	var map: EaglesRoadMap = _main.map
	var br: BattleRenderer2D = _main.battle_renderer
	var mr: MapRenderer2D = _main.map_renderer
	_main.hud.show_menu(false)
	_main.paused = true

	# ── drawn obstacles == simulated obstacles ──
	var face_ok := true
	var face_cover := {}
	for f: Dictionary in mr._faces:
		for tx in range(int(f["x"]) / 16, int(f["x"] + f["w"]) / 16):
			for ty in range(int(f["y"]) / 16, int(f["y"] + f["h"]) / 16):
				face_cover[Vector2i(tx, ty)] = true
				if map.passable_tile(tx, ty):
					face_ok = false
	_check("Coherence: every drawn cliff wall stands on blocked tiles", face_ok, "%d wall segments" % mr._faces.size())
	var all_faces := true
	for ty in EaglesRoadMap.H_TILES:
		for tx in EaglesRoadMap.W_TILES:
			if map.tile_kind(tx, ty) == EaglesRoadMap.TileKind.CLIFF_FACE and not face_cover.has(Vector2i(tx, ty)):
				all_faces = false
	_check("Coherence: every blocked cliff tile is covered by a drawn wall", all_faces)
	var water_ok := true
	var water_rows := 0
	for ty in EaglesRoadMap.H_TILES:
		var info: Array = mr._river[ty]
		var cx: float = info[0]
		var w: float = info[1]
		var tx0 := int(floor((cx - w * 0.5) / 16.0))
		var tx1 := int(floor((cx + w * 0.5 - 0.01) / 16.0))
		for tx in range(tx0, tx1 + 1):
			var tk := map.tile_kind(tx, ty)
			if not (tk in [EaglesRoadMap.TileKind.WATER, EaglesRoadMap.TileKind.FORD, EaglesRoadMap.TileKind.BRIDGE]):
				water_ok = false
		water_rows += 1
	_check("Coherence: the drawn river never covers a walkable tile (except the ford and the bridge)", water_ok, "%d rows" % water_rows)
	var blocked_water := true
	for ty in EaglesRoadMap.H_TILES:
		for tx in EaglesRoadMap.W_TILES:
			if map.tile_kind(tx, ty) == EaglesRoadMap.TileKind.WATER and map.passable_tile(tx, ty):
				blocked_water = false
	_check("Coherence: open water is blocked in the simulation", blocked_water)
	var crags := 0
	var crag_ok := true
	for p: Dictionary in map.props:
		if p["kind"] == "boulder_granite":
			crags += 1
			var t: Vector2i = p["tile"]
			crag_ok = crag_ok and not map.passable_tile(t.x, t.y)
	_check("Coherence: every boulder is drawn on a blocked tile", crag_ok and crags > 0, "%d boulders" % crags)
	var huts := 0
	var huts_ok := true
	for p: Dictionary in map.props:
		if p["kind"] == "roundhouse":
			huts += 1
			var t2: Vector2i = p["tile"]
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					huts_ok = huts_ok and not map.passable_tile(t2.x + dx, t2.y + dy)
	_check("Coherence: each roundhouse footprint is blocked", huts_ok and huts == mr.house_positions().size(), "%d huts" % huts)
	_check("Coherence: ford and bridge are drawn where the simulation allows crossing",
		mr._ford_rect.size.x > 0.0 and mr._bridge_rect.size.x > 0.0
		and map.passable(mr._ford_rect.get_center()) and map.passable(mr._bridge_rect.get_center()))
	# altitude: tier changes happen only on stairs, or at the feathered ends of the southern ridge
	var bad_steps := 0
	for ty in EaglesRoadMap.H_TILES:
		for tx in EaglesRoadMap.W_TILES:
			if not map.passable_tile(tx, ty):
				continue
			for d in [Vector2i(1, 0), Vector2i(0, 1)]:
				var nx: int = tx + d.x
				var ny: int = ty + d.y
				if not map.passable_tile(nx, ny):
					continue
				if map.elev[map.idx(tx, ty)] != map.elev[map.idx(nx, ny)]:
					# stairs and goat trails are the ways up; a ford is water level; the south ridge fades out sideways
					var ways := [EaglesRoadMap.TileKind.STAIRS, EaglesRoadMap.TileKind.GOAT_TRAIL, EaglesRoadMap.TileKind.FORD]
					var stairs: bool = map.tile_kind(tx, ty) in ways or map.tile_kind(nx, ny) in ways
					var ridge_end: bool = d.y == 0 and ((tx >= 3 and tx <= 6) or (tx >= 33 and tx <= 37))
					if not stairs and not ridge_end:
						bad_steps += 1
						print("  stray tier change at ", Vector2i(tx, ty), "->", Vector2i(nx, ny), " kinds ", map.tile_kind(tx, ty), "/", map.tile_kind(nx, ny), " elev ", map.elev[map.idx(tx, ty)], "/", map.elev[map.idx(nx, ny)])
	_check("Altitude: walkable tier changes are stairs, goat trails, the ford or the soft ends of the south ridge", bad_steps == 0, "%d stray" % bad_steps)

	# ── one sprite per person, in step with the simulation ──
	var presentation_ok := true
	for rost in [25, 75, 150]:
		sim.roster = rost
		_main.start_with_seed(147, false)
		_main.hud.show_menu(false)
		br._sync_actors(0.0)
		var alive_nodes := 0
		for u in sim.units:
			var a: Dictionary = br._actors.get(u.get_instance_id(), {})
			if a.is_empty():
				presentation_ok = false
				continue
			var sp: Sprite2D = a["sp"]
			var want_row: int = int(VauArt.ROLE_ROW[u.role]) * 4 + VauArt.look_of(u.id)
			if int(sp.get_meta("row")) != want_row or not (a["root"] as Node2D).visible:
				presentation_ok = false
			alive_nodes += 1
		if alive_nodes != sim.units.size() or br._actors.size() != sim.units.size():
			presentation_ok = false
		_check("Units<->sprites: %d people have exactly one sprite each, with their role and look" % rost,
			presentation_ok and sim.units.size() == rost, "%d units, %d sprites" % [sim.units.size(), br._actors.size()])
	sim.roster = 75
	_main.start_with_seed(147, false)
	_main.hud.show_menu(false)

	# ── a real fight, watched through the drawn geometry ──
	_main.planner.apply_ids(["obstruction_defile", "sling_perch_north"])
	_main.map_renderer.sync_preparations(_main.planner.selected)
	sim.begin_battle()
	var inside_water := 0
	var inside_wall := 0
	var inside_hut := 0
	var moved_sprites := true
	var strike_frames := 0
	var walk_frames := 0
	var corpse_ok := true
	var cart_ok := true
	for t in 3600:
		if t == 1100:
			sim.spring_ambush()
		sim.step(BattleSim2D.FIXED_DT)
		if t % 20 == 0:
			br._sync_actors(0.0)
			for u in sim.units:
				var a2: Dictionary = br._actors[u.get_instance_id()]
				var root2: Node2D = a2["root"]
				var sp2: Sprite2D = a2["sp"]
				if u.alive and not u.extracted:
					if root2.position != u.pos.round():
						moved_sprites = false
					var col := sp2.frame % VauArt.COLUMNS
					if col == VauArt.FRAME_STRIKE or col == VauArt.FRAME_WIND:
						strike_frames += 1
					elif col < 8:
						walk_frames += 1
					var tile := map.world_to_tile(u.pos)
					var tk := map.tile_kind(tile.x, tile.y)
					var row: Array = mr._river[tile.y]
					if absf(u.pos.x - float(row[0])) < float(row[1]) * 0.5 and not (tk in [EaglesRoadMap.TileKind.FORD, EaglesRoadMap.TileKind.BRIDGE]):
						inside_water += 1
					for f: Dictionary in mr._faces:
						if Rect2(f["x"], f["y"], f["w"], f["h"]).has_point(u.pos):
							inside_wall += 1
					for hp in mr.house_positions():
						if absf(u.pos.x - hp.x) < 20.0 and absf(u.pos.y - (hp.y - 8.0)) < 20.0:
							inside_hut += 1
				elif not u.alive and not u.extracted:
					if not a2.has("corpse") or (a2["corpse"] as Sprite2D).frame % VauArt.COLUMNS != VauArt.FRAME_FALLEN:
						corpse_ok = false
					if root2.visible:
						corpse_ok = false
			for c in sim.carts:
				var cd: Dictionary = br._carts[c.get_instance_id()]
				var crow: int = int((cd["sp"] as Sprite2D).get_meta("row"))
				if not c.escaped and crow != VauArt.ROLE_ROW["carroca"] * 4 + clampi(3 - c.bundles, 0, 3):
					cart_ok = false
		if sim.mode != "battle":
			break
	_check("Fight: every living sprite stands exactly on its simulated position", moved_sprites)
	_check("Fight: nobody stands in drawn water, on a drawn cliff wall or inside a hut", inside_water == 0 and inside_wall == 0 and inside_hut == 0,
		"water=%d wall=%d hut=%d" % [inside_water, inside_wall, inside_hut])
	_check("Fight: the real fight shows walking and striking frames", strike_frames > 0 and walk_frames > 0, "strike=%d walk=%d" % [strike_frames, walk_frames])
	_check("Fight: every fallen soldier lies on the ground as a fallen sprite, standing sprite hidden", corpse_ok)
	_check("Fight: carts show their remaining load", cart_ok)

	# ── presentation must not touch the simulation ──
	var m2 := EaglesRoadMap.new()
	var s2 := BattleSim2D.new(m2, Nav2D.new(m2), G4Planner2D.new(m2))
	s2.start_new(147, false)
	s2.planner.apply_ids(["obstruction_defile", "sling_perch_north"])
	s2.begin_battle()
	for t in 1800:
		if t == 1100: s2.spring_ambush()
		s2.step(BattleSim2D.FIXED_DT)
	var bare := _trial_hash(s2)
	_main.start_with_seed(147, false)
	_main.hud.show_menu(false)
	_main.planner.apply_ids(["obstruction_defile", "sling_perch_north"])
	_main.sim.begin_battle()
	for t in 1800:
		if t == 1100: _main.sim.spring_ambush()
		_main.sim.step(BattleSim2D.FIXED_DT)
		if t % 3 == 0:
			_main.battle_renderer.tick(0.05)
			_main.map_renderer.update_visuals(0.05, [])
	_check("Presentation never changes the simulation (same state with and without the renderers)", _trial_hash(_main.sim) == bare, "%s vs %s" % [bare, _trial_hash(_main.sim)])

	# ── encounter port (provisional contract adapter) ──
	var req := {"contractVersion": 1, "campaignId": "c-1", "encounterId": 7, "snapshotRevision": 12, "seed": 147,
		"preps": ["obstruction_defile", "sling_perch_north"], "groups": [{"id": "x"}]}
	var parsed := EncounterPort.parse_request(req)
	_check("Port: a request parses, keeps its identity and reports what is not supported yet",
		parsed["ok"] and parsed["identity"]["encounterId"] == 7 and parsed["unsupported"] == ["groups"])
	_check("Port: a bad seed and an unknown preparation are refused", not EncounterPort.parse_request({"seed": 0, "preps": ["nope"]})["ok"])
	_main.start_with_seed(int(parsed["seed"]), false)
	_main.hud.show_menu(false)
	_main.planner.apply_ids(parsed["preps"])
	_main.sim.begin_battle()
	for t in 6000:
		if t == 1100: _main.sim.spring_ambush()
		if _main.sim.mode != "battle": break
		_main.sim.step(BattleSim2D.FIXED_DT)
	if _main.sim.mode == "battle":
		_main.sim.finish_raid_early()
	var result := EncounterPort.build_result(_main.sim, parsed["identity"], parsed["unsupported"])
	_check("Port: the result echoes the identity, names an outcome and accounts for every man once",
		result["encounterId"] == 7 and result["snapshotRevision"] == 12 and result["outcome"] in ["vitoria", "derrota", "retirada"]
		and EncounterPort.conserves(result) and result["groups"].size() == 11, "%s · %d ticks" % [result["outcome"], result["ticksElapsed"]])

	# ── presentation switches ──
	for sk in 3:
		_main.map_renderer.set_sky(sk)
	_main.battle_renderer.set_sprite_size(24)
	var small := (_main.battle_renderer._actors.values()[0]["sp"] as Sprite2D).texture == VauArt.sheet(24)
	_main.battle_renderer.set_sprite_size(32)
	var big := (_main.battle_renderer._actors.values()[0]["sp"] as Sprite2D).texture == VauArt.sheet(32)
	_check("Switches: sky 0-2 and 24/32 px sprites apply without errors", small and big and _main.map_renderer.sky == 2)

	var passed := 0
	for r in _results:
		if r["passed"]: passed += 1
	print("=== SENTINEL 2D INTEGRATION: %d / %d PASSED ===" % [passed, _results.size()])
	quit(0 if passed == _results.size() else 1)
