class_name LocationSceneContract
extends RefCounted
## Handoff between the campaign and a playable local scene (contracts/location_scene.v1.md).
## `entry` is the read-only document a local scene needs. `exit_result` is a valid `sentinel.location.exit` v1 result,
## so the campaign's existing `Locations.validate` / `Locations.apply` own every consequence. The scene never writes
## campaign state and never invents a reward.

const ENTER := "sentinel.location.scene"
const EXIT := "sentinel.location.exit"
const VERSION := 1


static func provider_id(location_id: String) -> String:
	return "%s_local_scene" % location_id


## Builds the scene entry document from an exported `sentinel.godot2d.scenario/1`.
static func entry(data: Dictionary, visit_id := "visit-standalone", campaign_id := "") -> Dictionary:
	var exploration: Dictionary = data.get("exploration", {})
	var location: Dictionary = (exploration.get("location", {}) as Dictionary).duplicate(true)
	var location_id := str(location.get("id", ""))
	var discoveries := []
	for d: Dictionary in data.get("discoveries", []):
		discoveries.append({
			"id": str(d.get("id", "")),
			"find": int(d.get("find", -1)),
			"kind": str(d.get("kind", "")),
			"label": str(d.get("label", "")),
			"object_id": str(d.get("object_id", "")),
			"note": str(d.get("note", "")),
			"px": (d.get("px", []) as Array).duplicate(),
			"tile": (d.get("tile", []) as Array).duplicate(),
		})
	var exits := []
	for e: Dictionary in data.get("exits", []):
		exits.append({
			"id": str(e.get("id", "")),
			"name": str(e.get("name", "")),
			"rect": (e.get("rect", []) as Array).duplicate(),
			"center": (e.get("center", []) as Array).duplicate(),
		})
	var spawn := {"px": [], "tile": [], "facing": "north"}
	if exploration.has("spawn"):
		spawn["px"] = (exploration["spawn"] as Array).duplicate()
	if exploration.has("spawn_tile"):
		spawn["tile"] = (exploration["spawn_tile"] as Array).duplicate()
	return {
		"contract": ENTER,
		"contract_version": VERSION,
		"provider": {"id": provider_id(location_id), "version": 1, "is_abstract": false},
		"location": location,
		"entry": {
			"state": "arrived",
			"visit_id": visit_id,
			"campaign_id": campaign_id,
			"from": "campaign",
			"weather": "rain",
			"world_time": null,
			"company": null,
		},
		"spawn": spawn,
		"persistent_discoveries": discoveries,
		"exits": exits,
		"persistence": {"key": location_id, "fields": ["discovered"], "scope": "campaign"},
		"return": {
			"contract": EXIT,
			"contract_version": VERSION,
			"taken": "campaign-owned",
			"discovered_in": "provider.discovered",
			"applied_by": "Locations.apply",
		},
	}


## Builds the return document. `taken` stays empty: this scene grants no loot. The campaign maps
## `provider.discovered_finds` through its own rules if it wants to award anything.
static func exit_result(entry_doc: Dictionary, exit_id: String, outcome: String, hours: float,
		discovered_ids: Array, discovered_finds: Array) -> Dictionary:
	var visit_id := str((entry_doc.get("entry", {}) as Dictionary).get("visit_id", "visit-standalone"))
	var location_id := str((entry_doc.get("location", {}) as Dictionary).get("id", ""))
	return {
		"contract": EXIT,
		"contract_version": VERSION,
		"visit_id": visit_id,
		"outcome": outcome,
		"taken": [],
		"hurt": [],
		"hours": snappedf(clampf(hours, 0.0, 12.0), 0.1),
		"provider": {
			"id": provider_id(location_id),
			"version": 1,
			"is_abstract": false,
			"scene_contract": "%s/%d" % [ENTER, VERSION],
			"location": location_id,
			"exit": exit_id,
			"discovered": discovered_ids.duplicate(),
			"discovered_finds": discovered_finds.duplicate(),
		},
	}
