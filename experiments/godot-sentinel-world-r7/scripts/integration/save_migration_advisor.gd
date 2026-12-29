class_name SaveMigrationAdvisor
extends RefCounted
## Explicit world-version save envelope routing and compatibility verification (Section 14).
## Prevents silent migration or invalidation of existing micro04 / r2h saves.

const LEGACY_MICRO_SCENARIO := "micro04"
const LEGACY_R2H_SCENARIO := "r2h"
const RECOMMENDED_WORLD_ID := "beira_herminia_v1"
const RECOMMENDED_WORLD_VERSION := 1


## Evaluates how a loaded save header should be routed without silently mutating or invalidating it.
static func inspect_save_header(save_data: Dictionary) -> Dictionary:
	var fmt := str(save_data.get("format", ""))
	if fmt != "sentinel.world.save":
		return {"ok": false, "action": "reject", "why": "unknown_format", "target_world": ""}
	var state: Variant = save_data.get("state")
	if not (state is Dictionary):
		return {"ok": false, "action": "reject", "why": "missing_state", "target_world": ""}

	# Explicit R7-B world identifier takes precedence when present
	if state.has("world_id"):
		var wid := str(state.world_id)
		var wver := int(state.get("world_version", 1))
		if wid == RECOMMENDED_WORLD_ID and wver == RECOMMENDED_WORLD_VERSION:
			return {"ok": true, "action": "load_expanded", "why": "", "target_world": wid, "world_version": wver}
		if wid == RECOMMENDED_WORLD_ID and wver > RECOMMENDED_WORLD_VERSION:
			return {"ok": false, "action": "reject", "why": "newer_world_version", "target_world": wid}
		return {"ok": false, "action": "reject", "why": "unknown_world_id:" + wid, "target_world": wid}

	# Legacy saves without world_id stay safely on their original world (never silently migrated)
	var scenario := str(state.get("scenario", LEGACY_R2H_SCENARIO))
	if scenario == LEGACY_MICRO_SCENARIO:
		return {
			"ok": true,
			"action": "preserve_legacy_micro",
			"why": "legacy_micro04_save_kept_on_14x11_valley",
			"target_world": LEGACY_MICRO_SCENARIO,
			"world_version": 0,
		}
	return {
		"ok": true,
		"action": "preserve_legacy_r2h",
		"why": "legacy_r2h_save_kept_on_legacy_region",
		"target_world": scenario,
		"world_version": 0,
	}


## Stamps an explicit world identifier & version onto a newly created expanded-world campaign state.
static func stamp_new_expanded_state(state: Dictionary, world: WorldDefinition) -> Dictionary:
	state["scenario"] = world.world_id
	state["world_id"] = world.world_id
	state["world_version"] = world.world_version
	state["world_seed"] = world.seed_value
	return state
