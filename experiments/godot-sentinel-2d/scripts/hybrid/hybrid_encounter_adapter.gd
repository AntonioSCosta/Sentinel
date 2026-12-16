class_name HybridEncounterAdapter
extends RefCounted
## Translates both native O Vau and imported `sentinel.godot2d.scenario/1` JSON files into the canonical
## encounter dictionary consumed by `HybridSim.start_encounter(data, mode, seed)`.
## Strict authoring discipline: NEVER silently relocates invalid deployment positions or interaction points.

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
## Preserves authored positions verbatim (zero silent relocation).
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
			"heading": PI,
			"formation": Formation2D.FormationType.LINE,
			"roles": r_roles,
			"officer": bool(r.get("officer", false)),
			"scout": bool(r.get("scout", false)),
			"order": "patrol",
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
	var trap_idx := 0
	for a in map.prep_anchors:
		var kind := str(a.get("kind", ""))
		var pos: Vector2 = a["pos"]
		var rad := float(a.get("radius", 42.0))
		var eff: Dictionary = (a.get("effect", {}) as Dictionary).duplicate(true)
		if kind == "obstruction":
			var trap_kind := "log_trap" if (trap_idx % 2 == 0) else "rock_trap"
			trap_idx += 1
			var impact := _nearest_road_point(map, pos)
			objects.append({
				"id": str(a["id"]),
				"kind": trap_kind,
				"label": "TIMBER" if trap_kind == "log_trap" else "BOULDERS",
				"pos": pos,
				"impact_pos": impact if pos.distance_to(impact) <= 96.0 else pos,
				"radius": maxf(rad, 42.0),
				"effect": eff,
			})
		elif kind == "screen":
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

	return {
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

## Canonical O Vau demonstration encounter (preserves the original O Vau regression test as pure data!).
static func o_vau_encounter(map: EaglesRoadMap) -> Dictionary:
	var ry26 := int(round(map.road_y_at_tile(26)))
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
			{"id": "log_trap", "kind": "log_trap", "label": "TIMBER", "pos": map.tile_to_world(26, ry26 - 2), "impact_pos": map.tile_to_world(26, ry26), "radius": 46.0, "effect": {"stall_s": 14.0}},
			{"id": "rock_trap", "kind": "rock_trap", "label": "BOULDERS", "pos": map.tile_to_world(37, 15), "impact_pos": map.tile_to_world(36, 20), "radius": 48.0, "effect": {"stall_s": 16.0}},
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
static func validate_encounter(enc: Dictionary, map: EaglesRoadMap, nav: Nav2D) -> Dictionary:
	var errors: Array[String] = []
	var hero: Dictionary = enc.get("hero", {})
	if hero.is_empty() or not hero.has("pos"):
		errors.append("Encounter missing required hero spawn")
	else:
		_check_point(errors, "hero", hero["pos"], map)

	var squads: Array = enc.get("squads", [])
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

static func _nearest_road_point(map: EaglesRoadMap, p: Vector2) -> Vector2:
	var best := p
	var bd2 := 1e12
	for wp in map.road_waypoints:
		var d2 := p.distance_squared_to(wp)
		if d2 < bd2:
			bd2 = d2; best = wp
	return best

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

# ─────────────────────────── P4 Gameplay Review Scenarios ───────────────────────────

## P4 Review Scenario 1: Balanced 1 vs 1 Duel on O Vau open meadow (pure combat feel, stamina, blocking & parry review).
static func duel_encounter(map: EaglesRoadMap) -> Dictionary:
	var c := map.tile_to_world(21, 20)
	var w_pos := map.tile_to_world(11, 16)
	var rom_exit := _resolve_roman_exit(map)
	return {
		"id": "balanced-duel",
		"title": "Balanced Duel",
		"subtitle": "1 vs 1 — Stamina, directional blocking, guard exchanges & Perfect Parry",
		"map_kind": "o_vau",
		"camera_focus": c,
		"camera_zoom": 2.75,
		"allow_extract_victory": false,
		"allow_anytime_withdraw": false,
		"time_limit_s": 120.0,
		"hero": {
			"pos": c + Vector2(-42, 0),
			"heading": 0.0,
			"role": "espadeiro",
			"name": "Lusitanian Duelist",
			"weapon": HybridSim.WeaponKind.FALCATA,
			"ammo": 1,
			"max_hp": 108.0,
			"experience": 1,
		},
		"squads": [],
		"romans": [
			{"id": 101, "name": "Roman Legionary", "pos": c + Vector2(42, 0), "heading": PI, "formation": Formation2D.FormationType.LINE, "roles": ["legionario"], "experience": 1, "officer": false, "scout": false, "order": "patrol"},
		],
		"cart": {},
		"objects": [],
		"ambush_zones": [],
		"exits": [
			{"id": "west_trail", "name": "Western Trail", "rect": Rect2(w_pos - Vector2(44, 44), Vector2(88, 88)), "center": w_pos},
		],
		"roman_exit": rom_exit,
		"objectives": [
			{"id": "win_duel", "kind": "clear", "label": "Defeat the Roman Legionary", "pos": c},
		],
	}

## P4 Review Scenario 2: Small Skirmish (6 vs 8) at O Vau ford (fast tactical & hybrid review without full-battle scale).
static func small_skirmish_encounter(map: EaglesRoadMap) -> Dictionary:
	var ry26 := int(round(map.road_y_at_tile(26)))
	var w_pos := map.tile_to_world(11, 16)
	var rom_exit := _resolve_roman_exit(map)
	return {
		"id": "small-skirmish",
		"title": "Small Skirmish",
		"subtitle": "6 vs 8 — Ford skirmish with formations, flanks & one timber trap",
		"map_kind": "o_vau",
		"camera_focus": map.tile_to_world(26, 19),
		"camera_zoom": 2.30,
		"allow_extract_victory": true,
		"allow_anytime_withdraw": false,
		"time_limit_s": 180.0,
		"hero": {
			"pos": map.tile_to_world(20, 18),
			"heading": 0.20,
			"role": "viriato",
			"weapon": HybridSim.WeaponKind.FALCATA,
			"ammo": 4,
			"max_hp": 165.0,
			"experience": 3,
		},
		"squads": [
			{"id": 1, "key": 1, "name": "Blades", "pos": map.tile_to_world(19, 15), "heading": 0.35, "formation": Formation2D.FormationType.WEDGE, "roles": ["espadeiro", "espadeiro", "espadeiro"], "order": "defend"},
			{"id": 2, "key": 2, "name": "Spears", "pos": map.tile_to_world(22, 24), "heading": -0.35, "formation": Formation2D.FormationType.LINE, "roles": ["lanceiro", "lanceiro"], "order": "defend"},
		],
		"romans": [
			{"id": 101, "name": "Road Velites", "pos": map.tile_to_world(29, 19), "heading": PI, "formation": Formation2D.FormationType.LINE, "roles": ["velite", "velite", "velite"], "officer": false, "scout": true, "order": "patrol"},
			{"id": 102, "name": "Ford Maniple", "pos": map.tile_to_world(34, 20), "heading": PI, "formation": Formation2D.FormationType.LINE, "roles": ["legionario", "legionario", "legionario", "legionario", "legionario"], "officer": false, "scout": false, "order": "patrol"},
		],
		"cart": {},
		"objects": [
			{"id": "log_trap", "kind": "log_trap", "label": "TIMBER", "pos": map.tile_to_world(26, ry26 - 2), "impact_pos": map.tile_to_world(26, ry26), "radius": 46.0, "effect": {"stall_s": 14.0}},
			{"id": "withdrawal_cairn", "kind": "withdrawal", "label": "WITHDRAW", "pos": w_pos, "impact_pos": w_pos, "radius": 46.0, "effect": {}},
		],
		"ambush_zones": [
			{"id": "grove_north", "pos": map.tile_to_world(19, 15), "r": 56.0},
			{"id": "hollow_south", "pos": map.tile_to_world(22, 24), "r": 56.0},
		],
		"exits": [
			{"id": "west_trail", "name": "Western Mountain Trail", "rect": Rect2(w_pos - Vector2(44, 44), Vector2(88, 88)), "center": w_pos},
		],
		"roman_exit": rom_exit,
		"objectives": [
			{"id": "break_patrol", "kind": "clear", "label": "Break the Roman patrol or withdraw after inflicting losses", "pos": map.tile_to_world(31, 19)},
		],
	}

# ─────────────────────────── P1 Campaign Request & Result Compatibility (V0.6/V0.7 Contract) ───────────────────────────

## Translates a canonical `sentinel.encounter.request` v1 into a validated HybridSim encounter dictionary on the
## requested battlefield (`req.battlefield.scenario` or built-in O Vau). Never duplicates campaign rules; never silently
## falls back if an authored battlefield fails validation. Returns `{ok, errors, encounter, sky, battlefield_id}`.
static func from_campaign_request(req: Dictionary, rules: Dictionary, map: EaglesRoadMap) -> Dictionary:
	var errors := BattleRequestAdapter.validate(req)
	if not errors.is_empty():
		return {"ok": false, "errors": errors, "encounter": {}, "sky": VauArt.SKY_DAY, "battlefield_id": ""}

	# 1. Load requested battlefield geometry strictly (anchors & terrain only; rosters are replaced below!)
	var bf: Dictionary = req.get("battlefield", {})
	var bf_id := str(bf.get("id", "o_vau"))
	var sc_path := str(bf.get("scenario", ""))
	var base_enc := {}
	if not sc_path.is_empty():
		var loaded := load_imported_scenario(sc_path, map)
		if not bool(loaded.get("ok", false)):
			return {"ok": false, "errors": loaded.get("errors", ["Failed to load battlefield: " + sc_path]), "encounter": {}, "sky": VauArt.SKY_DAY, "battlefield_id": bf_id}
		base_enc = loaded["encounter"]
	else:
		base_enc = o_vau_encounter(map)

	# 2. Build real Lusitanian roster from req.sides[0] preserving every warrior's id, name, health, xp & equipment
	var side0: Dictionary = req["sides"][0]
	var by_id := {}
	for w in side0["warriors"]:
		by_id[str(w["id"])] = w
	var hero_w: Dictionary = {}
	for w in side0["warriors"]:
		if str(w.get("archetype", "")) == "chefe":
			hero_w = w; break
	if hero_w.is_empty():
		for w in side0["warriors"]:
			if hero_w.is_empty() or int(w.get("xp", 0)) > int(hero_w.get("xp", 0)):
				hero_w = w

	var hero_member := _campaign_member_dict(hero_w, rules)
	var base_hero: Dictionary = base_enc["hero"]
	var hero_dict := {
		"pos": base_hero["pos"],
		"heading": float(base_hero.get("heading", 0.0)),
		"role": hero_member["role"],
		"warrior_id": hero_member["warrior_id"],
		"name": hero_member["name"],
		"health": hero_member["health"],
		"xp": hero_member["xp"],
		"experience": HybridSim.xp_to_experience(int(hero_member["xp"]), hero_member["role"] == "viriato"),
		"weapon_power": hero_member["weapon_power"],
		"shield": hero_member["shield"],
		"armor": hero_member["armor"],
		"weapon_kind": HybridSim.WeaponKind.SPEAR if hero_member["role"] == "lanceiro" else HybridSim.WeaponKind.FALCATA,
		"ammo": 5 if hero_member["role"] == "viriato" else (20 if hero_member["role"] == "fundeiro" else 2),
	}

	var base_squads: Array = base_enc.get("squads", [])
	var max_anchors := maxi(base_squads.size(), 1)
	var squads_out: Array[Dictionary] = []
	var assigned_wids := {str(hero_w["id"]): true}
	var req_groups: Array = side0.get("groups", [])
	for grp in req_groups:
		var members: Array[Dictionary] = []
		var roles: Array[String] = []
		for wid_v in grp.get("warrior_ids", []):
			var wid := str(wid_v)
			if assigned_wids.has(wid) or not by_id.has(wid): continue
			assigned_wids[wid] = true
			var md := _campaign_member_dict(by_id[wid], rules)
			members.append(md)
			roles.append(str(md["role"]))
		if members.is_empty(): continue
		if squads_out.size() < max_anchors:
			var anc: Dictionary = base_squads[squads_out.size()]
			var k := squads_out.size() + 1
			squads_out.append({
				"id": k,
				"key": k,
				"group_id": str(grp.get("id", "g%d" % k)),
				"name": str(grp.get("name", "Band %d" % k)),
				"pos": anc["pos"],
				"heading": float(anc.get("heading", 0.0)),
				"formation": Formation2D.FormationType.COLUMN if roles[0] == "fundeiro" else Formation2D.FormationType.LINE,
				"roles": roles,
				"members": members,
				"order": "defend",
			})
		else:
			var target_sq: Dictionary = squads_out[squads_out.size() % max_anchors]
			(target_sq["members"] as Array).append_array(members)
			(target_sq["roles"] as Array).append_array(roles)

	# Safety catch: any warrior in side0.warriors not listed in side0.groups still spawns (never dropped!)
	var stray_members: Array[Dictionary] = []
	var stray_roles: Array[String] = []
	for w in side0["warriors"]:
		var wid := str(w["id"])
		if not assigned_wids.has(wid):
			assigned_wids[wid] = true
			var md := _campaign_member_dict(w, rules)
			stray_members.append(md)
			stray_roles.append(str(md["role"]))
	if not stray_members.is_empty():
		if not squads_out.is_empty():
			(squads_out[0]["members"] as Array).append_array(stray_members)
			(squads_out[0]["roles"] as Array).append_array(stray_roles)
		else:
			var anc0: Dictionary = base_squads[0] if not base_squads.is_empty() else {"pos": base_hero["pos"], "heading": 0.0}
			squads_out.append({
				"id": 1, "key": 1, "group_id": "g1", "name": "Band 1",
				"pos": anc0["pos"], "heading": float(anc0.get("heading", 0.0)),
				"formation": Formation2D.FormationType.LINE, "roles": stray_roles, "members": stray_members, "order": "defend",
			})

	# 3. Build real Roman roster from req.sides[1].groups across the battlefield's authored Roman spawn positions
	var side1: Dictionary = req["sides"][1]
	var base_roms: Array = base_enc.get("romans", [])
	var romans_out: Array[Dictionary] = []
	var total_rom_men := 0
	for rg in side1.get("groups", []):
		total_rom_men += int(rg.get("men", 0))
	var officer_given := false
	var r_idx := 0
	for rg in side1.get("groups", []):
		var men := int(rg.get("men", 0))
		if men <= 0: continue
		var role := str(rg.get("role", "legionario"))
		var gid := str(rg.get("id", "r%d" % (r_idx + 1)))
		var chunks := maxi(1, int(ceil(float(men) / 8.0)))
		var base_per := men / chunks
		var rem := men % chunks
		for ci in chunks:
			var cnt := base_per + (1 if ci < rem else 0)
			var anc: Dictionary = base_roms[r_idx % base_roms.size()]
			var r_roles: Array[String] = []
			for _k in cnt: r_roles.append(role)
			var give_off := (not officer_given) and role == "legionario" and total_rom_men >= 12
			if give_off: officer_given = true
			romans_out.append({
				"id": 101 + romans_out.size(),
				"group_id": gid,
				"name": "%s %d" % [role.capitalize(), romans_out.size() + 1],
				"pos": anc["pos"],
				"heading": float(anc.get("heading", PI)),
				"formation": Formation2D.FormationType.LINE,
				"roles": r_roles,
				"officer": give_off,
				"scout": role == "velite",
				"order": "patrol",
			})
			r_idx += 1

	# 4. Cart & objectives from request
	var enc_out := base_enc.duplicate(true)
	enc_out["id"] = str(req.get("encounter_id", bf_id))
	enc_out["hero"] = hero_dict
	enc_out["squads"] = squads_out
	enc_out["romans"] = romans_out
	enc_out["allow_anytime_withdraw"] = true
	var has_cargo := (side1.get("cargo", null) != null)
	if not has_cargo:
		enc_out["cart"] = {}
	elif (enc_out.get("cart", {}) as Dictionary).is_empty() and map.road_waypoints.size() >= 2:
		enc_out["cart"] = {"road_dist": 475.0, "bundles": 3}

	var objs_out: Array[Dictionary] = []
	for o in req.get("objectives", []):
		objs_out.append({
			"id": str(o.get("code", o.get("id", ""))),
			"code": str(o.get("code", o.get("id", ""))),
			"kind": str(o.get("kind", "primary")),
			"label": str(o.get("label", o.get("code", ""))),
			"pos": base_enc.get("camera_focus", Vector2(512, 320)),
		})
	if not objs_out.is_empty():
		enc_out["objectives"] = objs_out

	var sky := VauArt.SKY_DAY
	var wt: Dictionary = req.get("world_time", {})
	var weather: Dictionary = req.get("weather", {})
	if bool(wt.get("night", false)):
		sky = VauArt.SKY_NIGHT
	elif str(weather.get("id", "")) == "rain":
		sky = VauArt.SKY_RAIN

	return {"ok": true, "errors": [], "encounter": enc_out, "sky": sky, "battlefield_id": bf_id}

static func _campaign_member_dict(w: Dictionary, rules: Dictionary) -> Dictionary:
	var arch := str(w.get("archetype", "espadeiro"))
	var role := str(BattleRequestAdapter.ARCHETYPE_ROLE.get(arch, "espadeiro"))
	var m := {
		"warrior_id": str(w.get("id", "")),
		"name": str(w.get("name", role.capitalize())),
		"health": float(w.get("health", 100.0)),
		"xp": int(w.get("xp", 0)),
		"role": role,
		"weapon_power": 0.0,
		"shield": 0.0,
		"armor": 0.0,
	}
	var items_tbl: Dictionary = rules.get("items", {})
	var eq: Dictionary = w.get("equipment", {})
	for slot in eq:
		var it: Variant = eq[slot]
		if it == null: continue
		var kind := str(it.get("kind", "")) if (it is Dictionary) else str(it)
		if not items_tbl.has(kind): continue
		var item: Dictionary = items_tbl[kind]
		var islot := str(item.get("slot", ""))
		if islot == "weapon": m["weapon_power"] = float(item.get("power", 0.0))
		elif islot == "shield": m["shield"] = float(item.get("power", 0.0))
		elif islot == "armor": m["armor"] = float(item.get("power", 0.0))
	return m

## Generates a canonical `sentinel.encounter.result` v1 from a finished/abandoned HybridSim V3 battle.
## Every request warrior appears exactly once in request order; Roman headcounts conserve exact totals.
static func to_campaign_result(sim: HybridSim, req: Dictionary, rules: Dictionary) -> Dictionary:
	var summary := sim.build_encounter_summary()
	var type := str(req.get("encounter_type", "emboscada"))
	var captured := bool(summary["cart_captured"])
	var verdict := str(summary["verdict"])
	var outcome := "retirada"
	if verdict == "VICTORY":
		outcome = "vitoria"
	elif int(sim.stats.get("lus_extracted", 0)) == 0 and int(sim.stats.get("lus_alive", 0)) == 0:
		outcome = "derrota"
	elif type == "assalto-coluna" and not captured:
		outcome = "escapou"
	var won := (outcome == "vitoria")

	var xp_rules: Dictionary = rules.get("xp", {"fight": 8, "victory": 6, "survive_wounded": 2})
	var health_rules: Dictionary = rules.get("health", {"wounded_below": 50.0})
	var wounded_below := float(health_rules.get("wounded_below", 50.0))

	var by_wid := {}
	for wd: Dictionary in summary["warriors"]:
		var wid := str(wd["warrior_id"])
		if not wid.is_empty():
			by_wid[wid] = wd

	var warriors_res: Array[Dictionary] = []
	for w in req["sides"][0]["warriors"]:
		var wid := str(w["id"])
		if not by_wid.has(wid):
			warriors_res.append({"id": wid, "status": "fit", "health_after": float(w.get("health", 100.0)), "xp_gained": 0, "kills": 0, "damage_dealt": 0, "missing": true})
			continue
		var wd: Dictionary = by_wid[wid]
		var status := "dead"
		var hp_after := 0.0
		var xp_gained := 0
		if bool(wd["alive"]):
			hp_after = float(wd["health_pct"])
			status = "fit" if hp_after >= wounded_below else "wounded"
			xp_gained = int(xp_rules.get("fight", 8)) + (int(xp_rules.get("victory", 6)) if won else 0) + (int(xp_rules.get("survive_wounded", 2)) if status == "wounded" else 0)
		warriors_res.append({
			"id": wid,
			"status": status,
			"health_after": hp_after,
			"xp_gained": xp_gained,
			"kills": int(wd["kills"]),
			"damage_dealt": int(wd["damage_dealt"]),
		})

	var r_summary: Dictionary = summary["roman_groups"]
	var roman_groups: Array[Dictionary] = []
	for g in req["sides"][1]["groups"]:
		var gid := str(g["id"])
		var men := int(g["men"])
		var row: Dictionary = r_summary.get(gid, {"dead": 0, "fled": 0, "alive_on_field": men})
		var dead := int(row["dead"])
		var fled := int(row["fled"])
		var alive_f := int(row["alive_on_field"])
		var tot := dead + fled + alive_f
		if tot != men:
			alive_f = maxi(0, alive_f + men - tot)
			dead = mini(dead, men - alive_f)
			fled = mini(fled, men - alive_f - dead)
		roman_groups.append({"id": gid, "dead": dead, "fled": fled, "alive_on_field": alive_f})

	var cargo := {"disposition": "none"}
	if req["sides"][1].get("cargo", null) != null:
		cargo = {"disposition": "captured" if captured else "escaped", "share": 1.0 if captured else 0.0}

	var evidence: Array[Dictionary] = []
	for o in req.get("objectives", []):
		var code := str(o.get("code", ""))
		var met := won
		if code == "capture-cargo":
			met = captured
		evidence.append({"code": code, "met": met})

	var bf: Dictionary = req.get("battlefield", {})
	return {
		"contract": "sentinel.encounter.result",
		"contract_version": 1,
		"campaign_id": req["campaign_id"],
		"encounter_id": req["encounter_id"],
		"snapshot_revision": req["snapshot_revision"],
		"provider": {"id": "hybrid_combat_v3", "version": 1, "is_test_adapter": false, "experimental": true},
		"outcome": outcome,
		"elapsed": {"tactical_seconds": roundi(sim.sim_time), "world_hours": 2.0 if won else 1.0},
		"warriors": warriors_res,
		"roman_groups": roman_groups,
		"cargo": cargo,
		"loot": [],
		"objective_evidence": evidence,
		"telemetry": {
			"tactical_outcome": verdict,
			"rom_dead": int(sim.stats.get("rom_dead", 0)),
			"rom_routed": int(sim.stats.get("rom_routed", 0)),
			"lus_extracted": int(sim.stats.get("lus_extracted", 0)),
			"lus_routed": int(sim.stats.get("lus_routed", 0)),
			"hero_kills": int(sim.stats.get("hero_kills", 0)),
			"traps_used": int(summary["traps_used"]),
			"battlefield": str(bf.get("id", "o_vau")),
		},
	}
