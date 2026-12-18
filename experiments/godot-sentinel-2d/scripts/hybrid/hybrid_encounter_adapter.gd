class_name HybridEncounterAdapter
extends RefCounted
## Translates both native O Vau and imported `sentinel.godot2d.scenario/1` JSON files into the canonical
## encounter dictionary consumed by `HybridSim.start_encounter(data, mode, seed)`.
## Strict authoring discipline: NEVER silently relocates invalid deployment positions or interaction points.

const ROMAN_CAMP_PATH := "res://data/scenarios/roman-camp.json"
const MOUNTAIN_PASS_PATH := "res://data/scenarios/mountain-pass-ambush.json"

## Loads an imported `sentinel.godot2d.scenario/1` file into `map` via `ScenarioMapLoader` and returns
## `{ok, errors, encounter, map_report}`.
static func load_imported_scenario(path: String, map: EaglesRoadMap) -> Dictionary:
	var data := ScenarioMapLoader.load_file(path)
	if data.is_empty():
		return {"ok": false, "errors": ["Scenario file missing or invalid JSON: %s" % path], "encounter": {}, "map_report": {}}
	var report := ScenarioMapLoader.apply(map, data)
	if not bool(report.get("ok", false)):
		return {"ok": false, "errors": report.get("errors", ["Failed to apply scenario map"]), "encounter": {}, "map_report": report}
	var enc := from_scenario_data(data, map)
	return {"ok": true, "errors": [], "encounter": enc, "map_report": report}

## Builds a HybridSim encounter dictionary from an already-applied `sentinel.godot2d.scenario/1` dataset.
## Preserves authored deployments/exit positions verbatim. Retired obstruction
## anchors are intentionally ignored by the hybrid battle runtime.
static func from_scenario_data(data: Dictionary, map: EaglesRoadMap) -> Dictionary:
	var battle: Dictionary = data.get("battle", {})
	var spawns: Array = data.get("spawns", [])
	var hero_dict := {}
	var squads: Array[Dictionary] = []
	var next_key := 1

	for idx in spawns.size():
		var s: Dictionary = spawns[idx]
		var pos := ScenarioSource2D.vec2(s["px"])
		var hd := float(s.get("heading", 0.0))
		var roles_raw: Array = s.get("roles", [])
		var sq_roles: Array[String] = []
		for r in roles_raw:
			var rs := str(r)
			if rs == "viriato" and hero_dict.is_empty():
				hero_dict = {
					"pos": pos,
					"heading": hd,
					"role": "viriato",
					"weapon": HybridSim.WeaponKind.FALCATA,
					"ammo": 5,
					"max_hp": 165.0,
				}
			else:
				sq_roles.append(rs)
		if not sq_roles.is_empty():
			var form := Formation2D.FormationType.LINE
			if sq_roles[0] == "fundeiro" or sq_roles[0] == "fundibulario":
				form = Formation2D.FormationType.COLUMN
			elif next_key == 1:
				form = Formation2D.FormationType.WEDGE
			var sq_dict := {
				"id": int(s.get("id", next_key)),
				"key": next_key,
				"name": _title_case(str(s.get("name", "Squad %d" % next_key))),
				"pos": pos,
				"heading": hd,
				"formation": form,
				"roles": sq_roles,
				"order": "defend",
			}
			if s.has("experience"): sq_dict["experience"] = int(s["experience"])
			if s.has("exp_levels"): sq_dict["exp_levels"] = s["exp_levels"]
			squads.append(sq_dict)
			next_key += 1

	# Enemy column groups
	var romans: Array[Dictionary] = []
	for r: Dictionary in data.get("roman_column", []):
		var r_roles: Array[String] = []
		for rr in r.get("roles", []):
			r_roles.append(str(rr))
		var rom_dict := {
			"id": int(r.get("id", 101 + romans.size())),
			"name": str(r.get("name", "Cohort")),
			"pos": ScenarioSource2D.vec2(r["px"]),
			"heading": float(r.get("heading", PI)),
			"formation": Formation2D.FormationType.LINE,
			"roles": r_roles,
			"officer": bool(r.get("officer", false)),
			"scout": bool(r.get("scout", false)),
			"order": str(r.get("order", "patrol")),
		}
		if r.has("experience"): rom_dict["experience"] = int(r["experience"])
		if r.has("exp_levels"): rom_dict["exp_levels"] = r["exp_levels"]
		romans.append(rom_dict)

	# Authored exits (contract from ScenarioMapLoader -> map.exits)
	var exits: Array[Dictionary] = []
	for ex in map.exits:
		exits.append((ex as Dictionary).duplicate(true))

	# Authored preparation anchors -> interactive traps, ambush cover screens, and withdrawal cairns.
	# Never invents javelins or braziers unless explicitly authored.
	var objects: Array[Dictionary] = []
	var ambush_zones: Array[Dictionary] = []
	for a in map.prep_anchors:
		var kind := str(a.get("kind", ""))
		var pos: Vector2 = a["pos"]
		var rad := float(a.get("radius", 42.0))
		var eff: Dictionary = (a.get("effect", {}) as Dictionary).duplicate(true)
		if kind == "screen":
			ambush_zones.append({
				"id": str(a["id"]),
				"pos": pos,
				"r": rad,
			})
		elif kind == "withdrawalMark":
			objects.append({
				"id": str(a["id"]),
				"kind": "withdrawal",
				"label": "WITHDRAW",
				"pos": pos,
				"impact_pos": pos,
				"radius": maxf(rad, 44.0),
				"effect": eff,
			})
		elif kind in ["javelins", "brazier"]:
			objects.append({
				"id": str(a["id"]),
				"kind": kind,
				"label": kind.to_upper(),
				"pos": pos,
				"impact_pos": pos,
				"radius": maxf(rad, 40.0),
				"effect": eff,
			})

	var objectives: Array[Dictionary] = []
	for obj in data.get("objectives", []):
		objectives.append({
			"id": str(obj.get("id", "")),
			"kind": str(obj.get("kind", "")),
			"label": str(obj.get("label", "")),
			"pos": ScenarioSource2D.vec2(obj["px"]),
		})

	var cam_focus := ScenarioSource2D.vec2(battle.get("camera_focus", [EaglesRoadMap.W_PX * 0.5, EaglesRoadMap.H_PX * 0.5]))
	var rom_exit := _resolve_roman_exit(map)

	var enc := {
		"id": str(data.get("id", "imported-scenario")),
		"title": str(battle.get("title", data.get("title", "Imported Scenario"))),
		"subtitle": str(battle.get("subtitle", "")),
		"map_kind": "imported",
		"camera_focus": cam_focus,
		"camera_zoom": float(battle.get("camera_zoom", 2.0)),
		"allow_extract_victory": bool(battle.get("allow_extract_victory", true)),
		"time_limit_s": float(battle.get("time_limit_s", 240.0)),
		"hero": hero_dict,
		"squads": squads,
		"romans": romans,
		"cart": {},
		"objects": objects,
		"ambush_zones": ambush_zones,
		"exits": exits,
		"roman_exit": rom_exit,
		"objectives": objectives,
	}

	if battle.get("type") == "camp_assault":
		enc.mission_kind = "camp_assault"
		enc.mission_zone = ScenarioSource2D.vec2(battle.mission_zone)
		enc.mission_radius = float(battle.mission_radius)
		enc.mission_required = 3
		enc.mission_hold_s = float(battle.mission_hold_s)
	return enc

## Canonical O Vau demonstration encounter (preserves the original O Vau regression test as pure data!).
static func o_vau_encounter(map: EaglesRoadMap) -> Dictionary:
	var w_pos := map.tile_to_world(11, 16)
	var rom_exit := _resolve_roman_exit(map)
	return {
		"id": "o-vau",
		"title": "O Vau",
		"subtitle": "Ambush the supply column at the gorge ford",
		"map_kind": "o_vau",
		"camera_focus": map.tile_to_world(26, 18),
		"camera_zoom": 2.15,
		"allow_extract_victory": true,
		"time_limit_s": 240.0,
		"hero": {
			"pos": map.tile_to_world(20, 17),
			"heading": 0.30,
			"role": "viriato",
			"weapon": HybridSim.WeaponKind.FALCATA,
			"ammo": 5,
			"max_hp": 165.0,
		},
		"squads": [
			{"id": 1, "key": 1, "name": "Blades", "pos": map.tile_to_world(19, 15), "heading": 0.45, "formation": Formation2D.FormationType.WEDGE, "roles": ["espadeiro", "espadeiro", "espadeiro", "espadeiro"], "order": "defend"},
			{"id": 2, "key": 2, "name": "Spears", "pos": map.tile_to_world(23, 25), "heading": -0.45, "formation": Formation2D.FormationType.LINE, "roles": ["lanceiro", "lanceiro", "lanceiro", "lanceiro"], "order": "defend"},
			{"id": 3, "key": 3, "name": "Slingers", "pos": map.tile_to_world(22, 7), "heading": PI * 0.5, "formation": Formation2D.FormationType.COLUMN, "roles": ["fundeiro", "fundeiro", "fundeiro", "fundeiro"], "order": "defend"},
		],
		"romans": [
			{"id": 101, "name": "Road Velites", "pos": map.tile_to_world(28, 19), "heading": PI, "formation": Formation2D.FormationType.LINE, "roles": ["velite", "velite", "velite", "velite", "velite"], "officer": false, "scout": true, "order": "patrol"},
			{"id": 102, "name": "Ford Guard", "pos": map.tile_to_world(39, 20), "heading": PI, "formation": Formation2D.FormationType.LINE, "roles": ["legionario", "legionario", "legionario", "legionario", "legionario"], "officer": false, "scout": false, "order": "defend"},
			{"id": 103, "name": "Bridge Watch", "pos": map.tile_to_world(43, 31), "heading": -PI * 0.75, "formation": Formation2D.FormationType.LINE, "roles": ["legionario", "legionario", "legionario", "legionario", "legionario"], "officer": false, "scout": false, "order": "defend"},
			{"id": 104, "name": "Centurion Guard", "pos": map.tile_to_world(31, 19), "heading": PI, "formation": Formation2D.FormationType.LINE, "roles": ["legionario", "legionario", "legionario", "legionario", "legionario"], "officer": true, "scout": false, "order": "patrol"},
		],
		"cart": {"road_dist": 475.0, "bundles": 3},
		"objects": [
			{"id": "javelins_west", "kind": "javelins", "label": "JAVELINS", "pos": map.tile_to_world(21, 15), "impact_pos": map.tile_to_world(21, 15), "radius": 38.0, "effect": {}},
			{"id": "brazier_ridge", "kind": "brazier", "label": "BRAZIER", "pos": map.tile_to_world(25, 8), "impact_pos": map.tile_to_world(25, 8), "radius": 44.0, "effect": {}},
			{"id": "javelins_south", "kind": "javelins", "label": "JAVELINS", "pos": map.tile_to_world(26, 26), "impact_pos": map.tile_to_world(26, 26), "radius": 38.0, "effect": {}},
			{"id": "withdrawal_cairn", "kind": "withdrawal", "label": "WITHDRAW", "pos": w_pos, "impact_pos": w_pos, "radius": 46.0, "effect": {}},
		],
		"ambush_zones": [
			{"id": "grove_north", "pos": map.tile_to_world(19, 15), "r": 58.0},
			{"id": "hollow_south", "pos": map.tile_to_world(23, 25), "r": 58.0},
			{"id": "ridge_north", "pos": map.tile_to_world(22, 7), "r": 56.0},
		],
		"exits": [
			{"id": "west_trail", "name": "Western Mountain Trail", "rect": Rect2(w_pos - Vector2(44, 44), Vector2(88, 88)), "center": w_pos},
		],
		"roman_exit": rom_exit,
		"objectives": [
			{"id": "seize_cart", "kind": "seize", "label": "Break the escort or seize the Supply Cart", "pos": map.tile_to_world(31, 19)},
		],
	}

## Strict validation: checks every authored deployment, trap, ambush zone, and exit without silently relocating anything.
## Optional cavalry trial on the already validated O Vau terrain. Legacy
## encounters and campaign rosters are untouched.
static func o_vau_equites_encounter(map: EaglesRoadMap) -> Dictionary:
	var enc := o_vau_encounter(map)
	enc.id = "o-vau-equites"
	enc.title = "O Vau — Equites"
	enc.subtitle = "Flank patrols reinforce the supply escort"
	enc.romans.append({"id": 105, "name": "North Equites", "pos": map.tile_to_world(37, 14), "heading": PI,
		"formation": Formation2D.FormationType.LINE, "roles": ["equites", "equites"], "experience": 2, "order": "defend", "flank_side": -1.0})
	enc.romans.append({"id": 106, "name": "South Equites", "pos": map.tile_to_world(35, 27), "heading": PI,
		"formation": Formation2D.FormationType.LINE, "roles": ["equites", "equites"], "experience": 2, "order": "defend", "flank_side": 1.0})
	return enc

## Different win conditions on trusted maps, never altering the campaign.
static func o_vau_raid_encounter(map: EaglesRoadMap) -> Dictionary:
	var enc := o_vau_encounter(map)
	enc.id = "o-vau-raid"
	enc.title = "O Vau — Supply Raid"
	enc.subtitle = "Seize supplies and withdraw Viriato and four companions"
	enc.mission_kind = "raid_extract"
	enc.mission_required = 5
	enc.time_limit_s = 180.0
	return enc

static func mountain_hold_encounter(enc: Dictionary) -> Dictionary:
	var trial := enc.duplicate(true)
	trial.id = "mountain-hold"
	trial.title = "Mountain Pass — Hold the Neck"
	trial.subtitle = "Hold the central neck for 40 uncontested seconds"
	trial.mission_kind = "hold_zone"
	trial.mission_zone = Vector2(472, 328)
	trial.mission_radius = 72.0
	trial.mission_required = 5
	trial.mission_hold_s = 40.0
	trial.time_limit_s = 180.0
	return trial

static func validate_encounter(enc: Dictionary, map: EaglesRoadMap, nav: Nav2D) -> Dictionary:
	var errors: Array[String] = []
	var hero: Dictionary = enc.get("hero", {})
	if hero.is_empty() or not hero.has("pos"):
		errors.append("Encounter missing required hero spawn")
	else:
		_check_point(errors, "hero", hero["pos"], map)

	var squads: Array = enc.get("squads", [])   # may be empty (V3.1): a company of one is the hero alone
	for sq: Dictionary in squads:
		_check_point(errors, "squad:%s" % str(sq.get("name", "?")), sq["pos"], map)

	var romans: Array = enc.get("romans", [])
	if romans.is_empty():
		errors.append("Encounter has no enemy groups")
	for r: Dictionary in romans:
		_check_point(errors, "enemy:%s" % str(r.get("name", "?")), r["pos"], map)

	for o: Dictionary in enc.get("objects", []):
		_check_point(errors, "object:%s" % str(o.get("id", "?")), o["pos"], map)

	for z: Dictionary in enc.get("ambush_zones", []):
		_check_point(errors, "ambush_zone:%s" % str(z.get("id", "?")), z["pos"], map)

	var exits: Array = enc.get("exits", [])
	if exits.is_empty():
		errors.append("Encounter has no extraction exits")
	else:
		for ex: Dictionary in exits:
			_check_point(errors, "exit:%s" % str(ex.get("id", "?")), ex["center"], map)

	if enc.has("roman_exit"):
		_check_point(errors, "roman_exit", enc["roman_exit"], map)
	if str(enc.get("mission_kind", "")) in ["hold_zone", "camp_assault"]:
		_check_point(errors, "mission_zone", enc.get("mission_zone", Vector2.INF), map)
	if str(enc.get("mission_kind", "")) == "raid_extract" and (enc.get("cart", {}) as Dictionary).is_empty():
		errors.append("Supply raid requires a cart")

	# Verify reachability from hero to at least one exit and first enemy group
	if errors.is_empty() and nav != null:
		var hpos: Vector2 = hero["pos"]
		var any_exit := false
		for ex: Dictionary in exits:
			if bool(nav.validate_destination(hpos, ex["center"])["valid"]):
				any_exit = true; break
		if not any_exit:
			errors.append("No extraction exit is reachable from hero spawn %s" % str(hpos))
		var first_rom: Vector2 = romans[0]["pos"]
		if not bool(nav.validate_destination(hpos, first_rom)["valid"]):
			errors.append("First enemy group %s is unreachable from hero spawn" % str(first_rom))

	return {"ok": errors.is_empty(), "errors": errors}

static func _check_point(errors: Array[String], label: String, p: Vector2, map: EaglesRoadMap) -> void:
	if not map.passable(p):
		var t := map.world_to_tile(p)
		errors.append("Invalid impassable point [%s] at %s (tile %s)" % [label, str(p), str(t)])
	elif not map.reachable(p):
		var t := map.world_to_tile(p)
		errors.append("Unreachable point [%s] at %s (tile %s)" % [label, str(p), str(t)])

static func _resolve_roman_exit(map: EaglesRoadMap) -> Vector2:
	if map.road_waypoints.is_empty():
		return Vector2(EaglesRoadMap.W_PX - 16.0, EaglesRoadMap.H_PX * 0.5)
	var last := map.road_waypoints[map.road_waypoints.size() - 1]
	# Clamp map-border endpoint (e.g. x=1024 -> x=1012) cleanly inside tile bounds
	var p := Vector2(clampf(last.x, 12.0, EaglesRoadMap.W_PX - 12.0), clampf(last.y, 12.0, EaglesRoadMap.H_PX - 12.0))
	if map.passable(p) and map.reachable(p):
		return p
	for i in range(map.road_waypoints.size() - 2, -1, -1):
		var cand := map.road_waypoints[i]
		var cp := Vector2(clampf(cand.x, 12.0, EaglesRoadMap.W_PX - 12.0), clampf(cand.y, 12.0, EaglesRoadMap.H_PX - 12.0))
		if map.passable(cp) and map.reachable(cp):
			return cp
	return p

static func _title_case(s: String) -> String:
	if s.is_empty(): return s
	return s.substr(0, 1).to_upper() + s.substr(1)

