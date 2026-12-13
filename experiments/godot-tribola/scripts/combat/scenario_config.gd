class_name ScenarioConfig
extends Resource
## Authoritative, versioned scenario contract consumed by Match.start_scenario().
## Designed to power CP5.1e (3v3 skirmish) now and adapt external Battle Playground V3 JSON datasets
## (e.g. 4v6, 8v10, 12v16, 24v36) without duplicating Match or introducing a competing runtime.
## See experiments/godot-tribola/SCENARIO-CONFIG.md for the full schema and mapping guide.

const SCHEMA_VERSION := 1

const VALID_MODES: PackedStringArray = ["skirmish", "ambush"]
const VALID_COMBAT_MODES: PackedStringArray = ["core_cp5", "legacy_cp4"]
const VALID_START_PHASES: PackedStringArray = ["place", "battle"]
const VALID_SIDES: PackedStringArray = ["lus", "rom"]
const VALID_ORDERS: PackedStringArray = ["attack", "hold", "move", "march", "follow", "guard"]
const VALID_FORMATIONS: PackedStringArray = ["line", "loose", "column"]
const VALID_CONDITION_KINDS: PackedStringArray = ["eliminate_side", "hero_dead", "eliminate_group", "survive_time"]
## Reserved identifiers for deferred Three.js legacy objectives (accepted as metadata labels, not evaluated in CP5.1).
const DEFERRED_OBJECTIVE_KINDS: PackedStringArray = ["escort", "loot", "capture_cart", "release_boulder", "burn_tents", "free_captives"]

const OUTCOME_NONE := ""
const OUTCOME_VICTORY := "victory"
const OUTCOME_DEFEAT := "defeat"
const OUTCOME_DRAW := "draw"
const OUTCOME_TIMEOUT := "timeout"
const OUTCOME_RETREAT := "retreat"

@export var schema_version: int = SCHEMA_VERSION
@export var id: String = ""
@export var display_name: String = ""
@export var description: String = ""
@export var mode: String = "skirmish"
@export var combat_mode: String = "core_cp5"
@export var start_phase: String = "battle"
@export var default_seed: int = 1
@export var time_limit_s: float = 0.0
@export var difficulty: int = 1
@export var terrain_id: String = "tribola_gorge"
@export var anchor: Vector2 = Vector2(128.0, 64.0)
@export var relative_positions: bool = false
@export var arena_radius_m: float = 0.0
@export var spawn_boulders: bool = false
@export var spawn_cart: bool = false
@export var allow_routing: bool = false
@export var allow_scrub_limit: bool = false
@export var camera: Dictionary = {}
@export var factions: Dictionary = {
	"lus": {"display_name": "Lusitanos", "player_controlled": true},
	"rom": {"display_name": "Romanos", "player_controlled": false},
}
@export var groups: Array[Dictionary] = []
@export var objectives: Array[Dictionary] = []
@export var victory_conditions: Array[Dictionary] = []
@export var defeat_conditions: Array[Dictionary] = []
@export var metadata: Dictionary = {}


static func archetype_to_tribola(archetype: String) -> Dictionary:
	match archetype:
		"viriato":
			return {"role": "viriato", "outfit": "chefe"}
		"espadeiro":
			return {"role": "warrior", "outfit": "espadeiro"}
		"lanceiro":
			return {"role": "warrior", "outfit": "lanceiro"}
		"lusitanian_heavy":  # experimental Lusitanian Heavy V1.5 (CombatProfiles.LH_OUTFIT)
			return {"role": "warrior", "outfit": "guerreiro_pesado"}
		"fundeiro":
			return {"role": "slinger", "outfit": "fundeiro"}
		"legionario":
			return {"role": "legionary", "outfit": "legionario"}
		"velite":
			return {"role": "velite", "outfit": "velite"}
		"centuriao":
			return {"role": "officer", "outfit": "centuriao"}
	return {}


static func _parse_vec2(raw: Variant, fallback: Vector2) -> Vector2:
	if raw is Vector2:
		return raw as Vector2
	if raw is Array and (raw as Array).size() >= 2:
		var arr := raw as Array
		return Vector2(float(arr[0]), float(arr[1]))
	if raw is Dictionary:
		var d := raw as Dictionary
		return Vector2(float(d.get("x", fallback.x)), float(d.get("z", d.get("y", fallback.y))))
	return fallback


static func _copy_dict_array(raw: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if raw is Array:
		for item: Variant in raw as Array:
			if item is Dictionary:
				out.append((item as Dictionary).duplicate(true))
	return out


static func from_dict(data: Dictionary) -> ScenarioConfig:
	var cfg := ScenarioConfig.new()
	cfg.schema_version = int(data.get("schema_version", SCHEMA_VERSION))
	cfg.id = String(data.get("id", ""))
	cfg.display_name = String(data.get("display_name", cfg.id))
	cfg.description = String(data.get("description", ""))
	cfg.mode = String(data.get("mode", "skirmish"))
	cfg.combat_mode = String(data.get("combat_mode", "core_cp5"))
	cfg.start_phase = String(data.get("start_phase", "battle"))
	cfg.default_seed = int(data.get("default_seed", 1))
	cfg.time_limit_s = float(data.get("time_limit_s", 0.0))
	cfg.difficulty = int(data.get("difficulty", 1))
	cfg.terrain_id = String(data.get("terrain_id", "tribola_gorge"))
	cfg.anchor = _parse_vec2(data.get("anchor", [128.0, 64.0]), Vector2(128.0, 64.0))
	cfg.relative_positions = bool(data.get("relative_positions", false))
	cfg.arena_radius_m = float(data.get("arena_radius_m", 0.0))
	cfg.spawn_boulders = bool(data.get("spawn_boulders", false))
	cfg.spawn_cart = bool(data.get("spawn_cart", false))
	cfg.allow_routing = bool(data.get("allow_routing", false))
	cfg.allow_scrub_limit = bool(data.get("allow_scrub_limit", false))
	if data.get("camera") is Dictionary:
		cfg.camera = (data["camera"] as Dictionary).duplicate(true)
	if data.get("factions") is Dictionary:
		cfg.factions = (data["factions"] as Dictionary).duplicate(true)
	cfg.groups = _copy_dict_array(data.get("groups", []))
	cfg.objectives = _copy_dict_array(data.get("objectives", []))
	cfg.victory_conditions = _copy_dict_array(data.get("victory_conditions", []))
	cfg.defeat_conditions = _copy_dict_array(data.get("defeat_conditions", []))
	if data.get("metadata") is Dictionary:
		cfg.metadata = (data["metadata"] as Dictionary).duplicate(true)
	return cfg


static func load_json(path: String) -> ScenarioConfig:
	if not FileAccess.file_exists(path):
		push_error("ScenarioConfig: file not found: %s" % path)
		return null
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		push_error("ScenarioConfig: root JSON must be an object in %s" % path)
		return null
	return from_dict(parsed as Dictionary)


func to_dict() -> Dictionary:
	return {
		"schema_version": schema_version,
		"id": id,
		"display_name": display_name,
		"description": description,
		"mode": mode,
		"combat_mode": combat_mode,
		"start_phase": start_phase,
		"default_seed": default_seed,
		"time_limit_s": time_limit_s,
		"difficulty": difficulty,
		"terrain_id": terrain_id,
		"anchor": [anchor.x, anchor.y],
		"relative_positions": relative_positions,
		"arena_radius_m": arena_radius_m,
		"spawn_boulders": spawn_boulders,
		"spawn_cart": spawn_cart,
		"allow_routing": allow_routing,
		"allow_scrub_limit": allow_scrub_limit,
		"camera": camera.duplicate(true),
		"factions": factions.duplicate(true),
		"groups": _copy_dict_array(groups),
		"objectives": _copy_dict_array(objectives),
		"victory_conditions": _copy_dict_array(victory_conditions),
		"defeat_conditions": _copy_dict_array(defeat_conditions),
		"metadata": metadata.duplicate(true),
	}


## Expands count shorthand entries into explicit per-unit descriptors preserving deterministic declaration order.
static func expand_group_units(group: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var raw_units: Variant = group.get("units", [])
	if not (raw_units is Array):
		return out
	for entry_v: Variant in raw_units as Array:
		if not (entry_v is Dictionary):
			continue
		var entry := entry_v as Dictionary
		var cnt := maxi(0, int(entry.get("count", 1)))
		for i in cnt:
			var item := entry.duplicate(true)
			item["count"] = 1
			if cnt > 1 and i > 0:
				item.erase("offset")
				item.erase("position")
			out.append(item)
	return out


func group_world_position(group: Dictionary) -> Vector2:
	var base := _parse_vec2(group.get("position", [0.0, 0.0]), Vector2.ZERO)
	return anchor + base if relative_positions else base


func unit_counts_by_side() -> Dictionary:
	var counts := {"lus": 0, "rom": 0}
	for g: Dictionary in groups:
		var side := String(g.get("side", ""))
		if not counts.has(side):
			counts[side] = 0
		counts[side] = int(counts[side]) + expand_group_units(g).size()
	return counts


## Returns an empty PackedStringArray when valid; otherwise lists human-readable schema errors.
func validate() -> PackedStringArray:
	var errs := PackedStringArray()
	if schema_version != SCHEMA_VERSION:
		errs.append("unsupported schema_version=%d (expected %d)" % [schema_version, SCHEMA_VERSION])
	if id.strip_edges().is_empty():
		errs.append("id must be non-empty")
	if not (mode in VALID_MODES):
		errs.append("invalid mode '%s'" % mode)
	if not (combat_mode in VALID_COMBAT_MODES):
		errs.append("invalid combat_mode '%s'" % combat_mode)
	if not (start_phase in VALID_START_PHASES):
		errs.append("invalid start_phase '%s'" % start_phase)
	if time_limit_s < 0.0:
		errs.append("time_limit_s must be >= 0")
	if difficulty < 0 or difficulty > 2:
		errs.append("difficulty must be 0, 1 or 2")
	if arena_radius_m < 0.0:
		errs.append("arena_radius_m must be >= 0")
	if groups.is_empty():
		errs.append("groups must contain at least one group")

	var known_units := CombatProfiles.default_units()
	var known_weapons := CombatProfiles.default_weapons()
	var group_ids := {}
	var side_totals := {"lus": 0, "rom": 0}

	for gi in groups.size():
		var g: Dictionary = groups[gi]
		var gid := String(g.get("id", ""))
		if gid.strip_edges().is_empty():
			errs.append("groups[%d].id must be non-empty" % gi)
		elif group_ids.has(gid):
			errs.append("duplicate group id '%s'" % gid)
		else:
			group_ids[gid] = true
		var side := String(g.get("side", ""))
		if not (side in VALID_SIDES):
			errs.append("groups[%d] ('%s') invalid side '%s'" % [gi, gid, side])
		var order := String(g.get("order", "hold"))
		if not (order in VALID_ORDERS):
			errs.append("groups[%d] ('%s') invalid order '%s'" % [gi, gid, order])
		var formation := String(g.get("formation", "line"))
		if not (formation in VALID_FORMATIONS):
			errs.append("groups[%d] ('%s') invalid formation '%s'" % [gi, gid, formation])
		var raw_units: Variant = g.get("units", [])
		if not (raw_units is Array) or (raw_units as Array).is_empty():
			errs.append("groups[%d] ('%s') units must be a non-empty array" % [gi, gid])
			continue
		for ui in (raw_units as Array).size():
			var u_v: Variant = (raw_units as Array)[ui]
			if not (u_v is Dictionary):
				errs.append("groups[%d].units[%d] must be an object" % [gi, ui])
				continue
			var u := u_v as Dictionary
			var arch := String(u.get("archetype", ""))
			if not known_units.has(StringName(arch)) or archetype_to_tribola(arch).is_empty():
				errs.append("groups[%d].units[%d] unknown archetype '%s'" % [gi, ui, arch])
			var cnt := int(u.get("count", 1))
			if cnt <= 0:
				errs.append("groups[%d].units[%d] count must be >= 1" % [gi, ui])
			elif side in VALID_SIDES:
				side_totals[side] = int(side_totals[side]) + cnt
			for wfield: String in ["primary_weapon", "secondary_weapon"]:
				var wid := String(u.get(wfield, ""))
				if not wid.is_empty() and not known_weapons.has(StringName(wid)):
					errs.append("groups[%d].units[%d] unknown %s '%s'" % [gi, ui, wfield, wid])

	for gi in groups.size():
		var tg := String(groups[gi].get("target_group", ""))
		if not tg.is_empty() and not group_ids.has(tg):
			errs.append("groups[%d] references unknown target_group '%s'" % [gi, tg])

	if int(side_totals["lus"]) <= 0 and int(side_totals["rom"]) <= 0:
		errs.append("scenario must spawn at least one unit")

	for label: String in ["victory_conditions", "defeat_conditions"]:
		var arr: Array[Dictionary] = victory_conditions if label == "victory_conditions" else defeat_conditions
		for ci in arr.size():
			var cond := arr[ci]
			var kind := String(cond.get("kind", ""))
			if not (kind in VALID_CONDITION_KINDS):
				errs.append("%s[%d] invalid kind '%s'" % [label, ci, kind])
				continue
			if kind == "eliminate_side":
				var ts := String(cond.get("target_side", ""))
				if not (ts in VALID_SIDES):
					errs.append("%s[%d] eliminate_side requires target_side lus|rom" % [label, ci])
			elif kind == "eliminate_group":
				var tg := String(cond.get("group_id", ""))
				if not group_ids.has(tg):
					errs.append("%s[%d] eliminate_group unknown group_id '%s'" % [label, ci, tg])
			elif kind == "hero_dead":
				var hs := String(cond.get("side", "lus"))
				if not (hs in VALID_SIDES):
					errs.append("%s[%d] hero_dead requires side lus|rom" % [label, ci])
			elif kind == "survive_time":
				if float(cond.get("seconds", 0.0)) <= 0.0:
					errs.append("%s[%d] survive_time requires seconds > 0" % [label, ci])

	return errs
