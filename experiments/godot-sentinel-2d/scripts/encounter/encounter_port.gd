class_name EncounterPort
extends RefCounted
## Draft entry/exit port of a tactical encounter. PROVISIONAL: it speaks the *proposed* M3 vocabulary of
## docs/architecture/m3-campanha-batalha-tatica.md (contractVersion, campaignId, encounterId, snapshotRevision, seed,
## outcome, ticksElapsed, groups[{id, dead, aliveOnField, fled, withdrawn, escaped}]) so the world/campaign side can
## wire to it, but it does not define the final contract: the campaign owner may change names and fields, and only
## this file would change. The simulation and the presentation know nothing about it.
##
## Not supported yet (reported back in `unsupported`, never guessed): groups[] allocation, site/field recipes,
## cargo manifest, objective codes. The roster and the map are the fixed "Eagles' Road" ambush.

const IDENTITY_KEYS := ["contractVersion", "campaignId", "encounterId", "snapshotRevision"]
const UNSUPPORTED_KEYS := ["groups", "site", "sources", "objective", "conditions", "cargo", "rulesetId"]

## Validates a request and returns {ok, errors, seed, preps, identity, unsupported}.
static func parse_request(req: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	var seed_v := int(req.get("seed", 147))
	if seed_v <= 0:
		errors.append("seed must be a positive integer")
	var preps: Array = req.get("preps", [])
	var known := {}
	for a in EaglesRoadMap.new().prep_anchors:
		known[str(a["id"])] = true
	for p in preps:
		if not known.has(str(p)):
			errors.append("unknown preparation '%s'" % str(p))
	var identity := {}
	for k in IDENTITY_KEYS:
		if req.has(k):
			identity[k] = req[k]
	var unsupported: Array[String] = []
	for k in UNSUPPORTED_KEYS:
		if req.has(k):
			unsupported.append(k)
	return {"ok": errors.is_empty(), "errors": errors, "seed": seed_v, "preps": preps, "identity": identity, "unsupported": unsupported}

## Builds the result of a finished (or ended-early) encounter. `identity` is echoed untouched so the campaign can
## reject stale or foreign results.
static func build_result(sim: BattleSim2D, identity: Dictionary, unsupported: Array = []) -> Dictionary:
	var rows: Array[Dictionary] = []
	for g in sim.lus_groups + sim.rom_groups:
		var dead := 0
		var on_field := 0
		var withdrawn := 0
		var fled := 0
		for m in g.members:
			if not m.alive:
				dead += 1
			elif m.extracted:
				withdrawn += 1
			elif g.routed:
				fled += 1
			else:
				on_field += 1
		rows.append({"id": g.id, "side": g.side, "name": g.name, "atStart": g.start_count, "dead": dead,
			"aliveOnField": on_field, "fled": fled, "withdrawn": withdrawn, "escaped": 0})
	var res := identity.duplicate()
	res["provisional"] = true
	res["outcome"] = outcome_code(sim)
	res["verdict"] = str(sim.stats.get("verdict", ""))
	res["ticksElapsed"] = sim.tick_count
	res["groups"] = rows
	res["provisions"] = {"secured": int(sim.stats.get("supplies_secured", 0)), "total": int(sim.stats.get("supplies_total", 0))}
	res["unsupported"] = unsupported
	return res

static func outcome_code(sim: BattleSim2D) -> String:
	if sim.mode == "battle":
		return "tempo"
	var verdict := str(sim.stats.get("verdict", ""))
	if verdict.begins_with("DECISIVE") or verdict.begins_with("VICTORY") or verdict == "PARTIAL RAID":
		return "vitoria"
	if verdict == "TACTICAL WITHDRAWAL":
		return "retirada"
	return "derrota"

## Every man in the request's groups is accounted for exactly once (the conservation rule of the proposed contract).
static func conserves(result: Dictionary) -> bool:
	for row: Dictionary in result["groups"]:
		var total := int(row["dead"]) + int(row["aliveOnField"]) + int(row["fled"]) + int(row["withdrawn"]) + int(row["escaped"])
		if total != int(row["atStart"]):
			return false
	return true
