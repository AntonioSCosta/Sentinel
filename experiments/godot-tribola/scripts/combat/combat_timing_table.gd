class_name CombatTimingTable
extends Resource
## Data-driven timing table mapping (archetype, action_key) to fixed-step combat windows.
## Loaded from res://character_integration/data/combat-timings.json (pure public metadata; no local/ assets).

const DEFAULT_PATH: String = "res://character_integration/data/combat-timings.json"

@export var schema_version: int = 1
@export var defaults: Dictionary = {}
@export var archetypes: Dictionary = {}

static var _cached: CombatTimingTable


func _init() -> void:
	defaults = {
		"melee": _entry(0.30, 0.30, 0.50, 0.85, -1.0, 0.60, 0.08, 0.0, "provisional"),
		"bash": _entry(0.22, 0.22, 0.36, 0.66, -1.0, 0.50, 0.10, 0.0, "provisional"),
		"throw": _entry(0.50, 0.50, 0.55, 0.90, 0.50, 0.65, 0.10, 0.0, "provisional"),
		"swap": _entry(0.20, 0.20, 0.25, 0.35, 0.20, 0.0, 0.05, 0.0, "provisional"),
	}
	archetypes = {}


static func _entry(windup_s: float, hit_start_s: float, hit_end_s: float, total_s: float,
		release_s: float, feint_cutoff_ratio: float, recover_guard_delay_s: float,
		prep_raise_s: float, status: String) -> Dictionary:
	return {
		"windup_s": windup_s,
		"hit_start_s": hit_start_s,
		"hit_end_s": hit_end_s,
		"total_s": total_s,
		"release_s": release_s,
		"feint_cutoff_ratio": feint_cutoff_ratio,
		"recover_guard_delay_s": recover_guard_delay_s,
		"prep_raise_s": prep_raise_s,
		"status": status,
	}


static func load_default(force_reload: bool = false) -> CombatTimingTable:
	if _cached != null and not force_reload:
		return _cached
	_cached = load_from_json(DEFAULT_PATH)
	return _cached


static func load_from_json(path: String) -> CombatTimingTable:
	var table := CombatTimingTable.new()
	if not FileAccess.file_exists(path):
		return table
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return table
	var data: Dictionary = parsed as Dictionary
	table.schema_version = int(data.get("schema_version", 1))
	if data.get("defaults") is Dictionary:
		table.defaults = (data["defaults"] as Dictionary).duplicate(true)
	if data.get("archetypes") is Dictionary:
		table.archetypes = (data["archetypes"] as Dictionary).duplicate(true)
	return table


func has_entry(archetype: StringName, action_key: StringName) -> bool:
	var arch_key := String(archetype)
	var act_key := String(action_key)
	return archetypes.has(arch_key) and (archetypes[arch_key] as Dictionary).has(act_key)


func resolve(archetype: StringName, action_key: StringName, fallback_key: StringName = &"melee",
		telegraph_scale: float = 1.0, include_prep_raise: bool = false) -> Dictionary:
	var arch_key := String(archetype)
	var act_key := String(action_key)
	var fb_key := String(fallback_key)
	var raw: Dictionary = {}
	if archetypes.has(arch_key) and (archetypes[arch_key] as Dictionary).has(act_key):
		raw = (archetypes[arch_key] as Dictionary)[act_key] as Dictionary
	elif defaults.has(act_key):
		raw = defaults[act_key] as Dictionary
	elif defaults.has(fb_key):
		raw = defaults[fb_key] as Dictionary
	else:
		raw = defaults["melee"] as Dictionary

	var scale := maxf(telegraph_scale, 0.1)
	var base_windup: float = float(raw.get("windup_s", 0.30))
	var prep_extra: float = float(raw.get("prep_raise_s", 0.0)) if include_prep_raise else 0.0
	var windup_s: float = base_windup * scale + prep_extra
	var delta_windup: float = windup_s - base_windup
	var hit_start_s: float = maxf(windup_s, float(raw.get("hit_start_s", base_windup)) + delta_windup)
	var hit_end_s: float = maxf(hit_start_s + 0.01, float(raw.get("hit_end_s", base_windup + 0.20)) + delta_windup)
	var total_s: float = maxf(hit_end_s, float(raw.get("total_s", hit_end_s + 0.25)) + delta_windup)
	var raw_release: float = float(raw.get("release_s", -1.0))
	var release_s: float = raw_release + delta_windup if raw_release >= 0.0 else -1.0
	var feint_ratio: float = clampf(float(raw.get("feint_cutoff_ratio", 0.60)), 0.0, 1.0)
	return {
		"windup_s": windup_s,
		"hit_start_s": hit_start_s,
		"hit_end_s": hit_end_s,
		"total_s": total_s,
		"release_s": release_s,
		"feint_cutoff_s": windup_s * feint_ratio,
		"recover_guard_delay_s": maxf(0.0, float(raw.get("recover_guard_delay_s", 0.08))),
		"status": String(raw.get("status", "provisional")),
		"source": String(raw.get("source", "")),
	}


static func validate_entry(entry: Dictionary) -> bool:
	var windup_s: float = float(entry.get("windup_s", -1.0))
	var hit_start_s: float = float(entry.get("hit_start_s", -1.0))
	var hit_end_s: float = float(entry.get("hit_end_s", -1.0))
	var total_s: float = float(entry.get("total_s", -1.0))
	var release_s: float = float(entry.get("release_s", -1.0))
	var feint_ratio: float = float(entry.get("feint_cutoff_ratio", 0.0))
	var release_ok: bool = release_s < 0.0 or (release_s >= 0.0 and release_s <= total_s)
	return windup_s > 0.0 \
		and hit_start_s >= windup_s \
		and hit_end_s > hit_start_s \
		and total_s >= hit_end_s \
		and feint_ratio >= 0.0 \
		and feint_ratio <= 1.0 \
		and release_ok


func validate_all() -> PackedStringArray:
	var errors := PackedStringArray()
	for key: Variant in defaults:
		var entry: Variant = defaults[key]
		if not (entry is Dictionary) or not validate_entry(entry as Dictionary):
			errors.append("defaults/%s" % String(key))
	for arch_key: Variant in archetypes:
		var group: Variant = archetypes[arch_key]
		if not (group is Dictionary):
			errors.append("archetypes/%s" % String(arch_key))
			continue
		for act_key: Variant in (group as Dictionary):
			var entry: Variant = (group as Dictionary)[act_key]
			if not (entry is Dictionary) or not validate_entry(entry as Dictionary):
				errors.append("archetypes/%s/%s" % [String(arch_key), String(act_key)])
	return errors
