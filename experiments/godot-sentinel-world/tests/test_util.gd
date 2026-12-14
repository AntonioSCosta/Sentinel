class_name TestUtil
extends RefCounted
## Helpers shared by the suites.


## Runs up to `ticks`; on each encounter calls `on_encounter(state)` (which must close it). Stops early when
## `until.call(state)` is true. Returns the ticks actually run.
static func run(state: Dictionary, ctx: SimContext, ticks: int, on_encounter: Callable, until: Callable = Callable()) -> int:
	var total := 0
	while total < ticks:
		if until.is_valid() and until.call(state):
			break
		var n := WorldSim.step(state, ctx, 1)
		total += n
		if state.encounter.pending != null:
			on_encounter.call(state)
			if state.encounter.pending != null:
				break
		if state.over != null or (n == 0 and state.encounter.pending == null):
			break
	return total


static func digest(state: Dictionary) -> String:
	return JSON.stringify(SaveGame.normalize(JSON.parse_string(SaveGame.serialize(state))), "", true, true).sha256_text()


static func reloaded(state: Dictionary) -> Dictionary:
	var r := SaveGame.deserialize(SaveGame.serialize(state))
	assert(r.ok, "reload failed: " + str(r.why))
	return r.state


## Puts the company next to a party (for contract tests).
static func place_near(state: Dictionary, party: Dictionary, km: float = 0.1) -> void:
	state.company.pos = [float(party.pos[0]) + km, float(party.pos[1])]
	state.company.path = []
	state.company.stance = "march"


## A test double that always wins without losses (valid under the contract). Only for tests.
class ScriptedWin extends TacticalProvider:
	func info() -> Dictionary:
		return {"id": "scripted-win", "version": 1, "is_test_adapter": true}

	func resolve(req: Dictionary) -> Dictionary:
		var groups := []
		for g in req.sides[1].groups:
			groups.append({"id": g.id, "dead": int(g.men), "fled": 0, "alive_on_field": 0})
		var ws := []
		for w in req.sides[0].warriors:
			ws.append({"id": w.id, "status": "fit", "health_after": w.health, "xp_gained": 10})
		return {"contract": "sentinel.encounter.result", "contract_version": 1, "campaign_id": req.campaign_id,
			"encounter_id": req.encounter_id, "snapshot_revision": req.snapshot_revision, "provider": info(),
			"outcome": "vitoria", "elapsed": {"tactical_seconds": 600, "world_hours": 1.0}, "warriors": ws,
			"roman_groups": groups, "cargo": {"disposition": "captured" if req.sides[1].cargo != null else "none"},
			"loot": [{"kind": "gladius"}], "objective_evidence": []}
