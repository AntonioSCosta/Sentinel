class_name ScenarioSource2D
extends RefCounted
## Builds the tactical scenario dictionary that `BattleSim2D` already consumes from a Godot 2D tile export.
## It only assembles data: no combat, campaign or victory rules of its own. Objectives stay metadata because the
## active battle has no objective runtime.

static func vec2(value: Array) -> Vector2:
	return Vector2(float(value[0]), float(value[1]))


static func battle_scenario(data: Dictionary, map: EaglesRoadMap) -> Dictionary:
	var battle: Dictionary = data.get("battle", {})
	var lus: Array = []
	for s: Dictionary in data.get("spawns", []):
		lus.append({
			"id": int(s["id"]),
			"key": int(s["id"]),
			"name": str(s["name"]),
			"role_label": str(s.get("role_label", "")),
			"pos": vec2(s["px"]),
			"heading": float(s.get("heading", 0.0)),
			"roles": (s["roles"] as Array).duplicate(),
		})
	var rom: Array = []
	for r: Dictionary in data.get("roman_column", []):
		rom.append({
			"id": int(r["id"]),
			"name": str(r["name"]),
			"spawn_pos": vec2(r["px"]),
			"roles": (r["roles"] as Array).duplicate(),
			"scout": bool(r.get("scout", false)),
			"escort_cart_id": 0,
			"officer": bool(r.get("officer", false)),
			"ai": str(r.get("ai", "raider")),
			"wave_t": 0.0,
		})
	var anchors: Array[Dictionary] = []
	for a in map.prep_anchors:
		anchors.append((a as Dictionary).duplicate(true))
	var fallback := Vector2(EaglesRoadMap.W_PX * 0.5, EaglesRoadMap.H_PX * 0.5)
	var first: Vector2 = anchors[0]["pos"] if not anchors.is_empty() else fallback
	var second: Vector2 = anchors[1]["pos"] if anchors.size() > 1 else first
	return {
		"id": str(data.get("id", "scenario")),
		"type": str(battle.get("type", "ambush")),
		"title": str(battle.get("title", data.get("title", ""))),
		"subtitle": str(battle.get("subtitle", "")),
		"briefing": str(battle.get("briefing", "")),
		"camera_focus": vec2(battle.get("camera_focus", [EaglesRoadMap.W_PX * 0.5, EaglesRoadMap.H_PX * 0.5])),
		"camera_zoom": float(battle.get("camera_zoom", 2.0)),
		"prep_min_x": float(battle.get("prep_min_x", 0.0)),
		"allow_extract_victory": bool(battle.get("allow_extract_victory", true)),
		"time_limit_s": float(battle.get("time_limit_s", 240.0)),
		"end_mode": "clear",
		"relief_eta_s": float(battle.get("relief_eta_s", 0.0)),
		"lus_spawns": lus,
		"carts": [],
		"rom_groups": rom,
		"buildings": [],
		"caches": [],
		"prisoner_pens": [],
		"prep_anchors": anchors,
		"presets": (data.get("presets", []) as Array).duplicate(true),
		"default_anchor_pos": first,
		"alt_anchor_pos": second,
		"objectives": (data.get("objectives", []) as Array).duplicate(true),
	}
