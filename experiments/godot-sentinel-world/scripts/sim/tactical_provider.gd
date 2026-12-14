class_name TacticalProvider
extends RefCounted
## Interface of whatever resolves an encounter. The tactical engine (Antigravity's, experiments/godot-sentinel-2d)
## implements `resolve` on `sentinel.encounter.request` v1 and returns `sentinel.encounter.result` v1
## (contracts/encounter_request.v1.md, contracts/encounter_result.v1.md). The campaign never simulates combat itself.


## Provider identity written into every result: {id, version, is_test_adapter}.
func info() -> Dictionary:
	return {"id": "none", "version": 0, "is_test_adapter": false}


## Resolves a frozen request. Must not read or change campaign state.
func resolve(_request: Dictionary) -> Dictionary:
	push_error("TacticalProvider.resolve is abstract")
	return {}
