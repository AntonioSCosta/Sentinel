class_name BattleResultAdapter
extends RefCounted
## A finished BattleSim2D -> the canonical `sentinel.encounter.result` v1 the campaign validates and applies once.
## EXPLICIT ADAPTER (docs/CONTRACT.md): the tactical engine's own result (EncounterResult2D, "sentinel.encounter_result.v1")
## is telemetry for the battle's end screen. It is NOT what the campaign consumes: its XP, reputation and loot
## numbers belong to the tactical prototype and would double-count against the campaign's own rules.
## The campaign's rules (data/campaign/world_rules.json) decide XP, wounds and what loot means.

const PROVIDER_ID := "antigravity.battle_sim_2d"
const PROVIDER_VERSION := 2


static func provider_info() -> Dictionary:
	return {"id": PROVIDER_ID, "version": PROVIDER_VERSION, "is_test_adapter": false}


## Tactical outcome code -> the campaign's outcome vocabulary.
static func map_outcome(code: String, type: String, sim_stats: Dictionary) -> String:
	match code:
		"decisive_victory", "victory":
			return "vitoria"
		"defeat":
			return "derrota"
	# partial / withdrawal: the band got away. A convoy that slipped through while we left empty-handed "escaped".
	if type == "assalto-coluna" and int(sim_stats.get("supplies_secured", 0)) == 0 and int(sim_stats.get("carts_escaped", 0)) > 0:
		return "escapou"
	return "retirada"


## `rules` is the campaign's world_rules.json (xp, health). Returns the canonical result.
static func to_result(sim: BattleSim2D, req: Dictionary, rules: Dictionary) -> Dictionary:
	var tac: Dictionary = sim.last_result if not sim.last_result.is_empty() else EncounterResult2D.build(sim)
	var type: String = req.encounter_type
	var outcome := map_outcome(str(tac["outcome_code"]), type, sim.stats)
	var won := outcome == "vitoria"
	var xp_rules: Dictionary = rules.xp
	var wounded_below := float(rules.health.wounded_below)
	var warriors := []
	var by_wid := {}
	for g in sim.lus_groups:
		for s in g.members:
			if s.warrior_id != "":
				by_wid[s.warrior_id] = s
	# exactly the request's warriors, in the request's order
	for w in req.sides[0].warriors:
		var s: BattleSim2D.Soldier = by_wid.get(w.id)
		if s == null:
			warriors.append({"id": w.id, "status": "fit", "health_after": float(w.health), "xp_gained": 0, "kills": 0, "missing": true})
			continue
		var status := "dead"
		var hp := 0.0
		var xp := 0
		if s.alive:
			hp = clampf(snappedf(s.hp / maxf(s.max_hp, 1.0) * 100.0, 0.1), 1.0, 100.0)
			status = "fit" if hp >= wounded_below else "wounded"
			xp = int(xp_rules.fight) + (int(xp_rules.victory) if won else 0) + (int(xp_rules.survive_wounded) if status == "wounded" else 0)
		warriors.append({"id": w.id, "status": status, "health_after": hp, "xp_gained": xp,
			"kills": s.kills, "damage_dealt": int(round(s.damage_dealt))})
	# Romans: r1 = legionaries, r2 = velites. Dead, running (routed), or still on the field.
	var groups := {}
	for g in req.sides[1].groups:
		groups[g.id] = {"id": g.id, "dead": 0, "fled": 0, "alive_on_field": 0, "role": g.role, "men": int(g.men)}
	for rg in sim.rom_groups:
		for s in rg.members:
			var gid: String = "r1" if s.role == "legionario" else "r2"
			if not groups.has(gid):
				continue
			if not s.alive:
				groups[gid].dead += 1
			elif rg.routed:
				groups[gid].fled += 1
			else:
				groups[gid].alive_on_field += 1
	# Romans that never entered the field (a wave still on its way) count as still there
	for rg in sim.rom_groups:
		if not rg.spawned:
			for r in (rg.spawn_cfg["roles"] as Array):
				var gid2: String = "r1" if r == "legionario" else "r2"
				if groups.has(gid2):
					groups[gid2].alive_on_field += 1
	var roman_groups := []
	for g in req.sides[1].groups:
		var row: Dictionary = groups[g.id]
		var tot: int = int(row.dead) + int(row.fled) + int(row.alive_on_field)
		if tot != row.men:     # a count that does not add up is absorbed on the field, never invented or lost
			row.alive_on_field = maxi(0, int(row.alive_on_field) + int(row.men) - tot)
			row.dead = mini(int(row.dead), int(row.men) - int(row.alive_on_field))
		roman_groups.append({"id": row.id, "dead": row.dead, "fled": row.fled, "alive_on_field": row.alive_on_field})
	var loads_total := int(sim.stats.get("supplies_total", 0))
	var loads := int(sim.stats.get("supplies_secured", 0))
	var cargo := {"disposition": "none"}
	if req.sides[1].cargo != null:
		var share := 0.0 if loads_total <= 0 else clampf(float(loads) / float(loads_total), 0.0, 1.0)
		cargo = {"disposition": "captured" if share > 0.0 else "escaped", "share": snappedf(share, 0.01)}
	var rom_dead := int(sim.stats.get("rom_dead", 0))
	var loot := _loot(tac, rom_dead, won or outcome == "retirada")
	var evidence := []
	for o in req.objectives:
		evidence.append({"code": o.code, "met": _objective_met(str(o.code), tac, outcome)})
	return {
		"contract": "sentinel.encounter.result", "contract_version": 1,
		"campaign_id": req.campaign_id, "encounter_id": req.encounter_id, "snapshot_revision": req.snapshot_revision,
		"provider": provider_info(), "outcome": outcome,
		"elapsed": {"tactical_seconds": roundi(sim.sim_time), "world_hours": 2.0 if won else 1.0},
		"warriors": warriors, "roman_groups": roman_groups, "cargo": cargo, "loot": loot,
		"objective_evidence": evidence,
		"telemetry": {"tactical_outcome": str(tac["outcome_code"]), "verdict": str(tac["verdict"]),
			"loads_secured": loads, "loads_total": loads_total, "rom_dead": rom_dead,
			"villagers_saved": int(sim.stats.get("villagers_saved", 0)), "buildings_saved": int(sim.stats.get("buildings_saved", 0)),
			"scenario": str(sim.scenario.get("type", ""))},
	}


## Roman kit the tactical result recovered, in the campaign's item kinds. At most one item per dead Roman.
static func _loot(tac: Dictionary, rom_dead: int, allowed: bool) -> Array:
	if not allowed:
		return []
	var w: Dictionary = tac["rewards"]["weapons_captured"]
	var eq: Dictionary = tac["rewards"]["equipment_recovered"]
	var out := []
	for pair in [["gladius", int(w.get("gladii", 0))], ["scutum", int(w.get("scuta", 0))], ["pilum", int(w.get("pila", 0))], ["cota", int(eq.get("iron_mail", 0))]]:
		for i in int(pair[1]):
			if out.size() < rom_dead:
				out.append({"kind": pair[0]})
	return out


static func _objective_met(code: String, tac: Dictionary, outcome: String) -> bool:
	match code:
		"capture-cargo":
			return int(tac.get("supplies_secured", 0)) > 0
		"save-settlement":
			return int(tac["rewards"].get("buildings_saved", 0)) >= 2
		_:
			return outcome == "vitoria"
