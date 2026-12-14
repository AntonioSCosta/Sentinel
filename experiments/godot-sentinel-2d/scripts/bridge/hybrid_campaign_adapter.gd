class_name HybridCampaignAdapter
extends RefCounted
## EXPERIMENTAL provider: a campaign encounter fought in the Hybrid Combat V2 sim (scripts/hybrid) instead of BattleSim2D.
## Same border as BattleRequestAdapter / BattleResultAdapter: the canonical `sentinel.encounter.request` v1 in,
## the canonical `sentinel.encounter.result` v1 out. The company is the campaign's own (one fighter per warrior, same
## ids, health and kit); the Romans are the request's numbers. Never the experiment's fixed 13-vs-20 roster.
##
## Translations made here and nowhere else:
## - groups beyond the third are folded into the first three squads (the hybrid HUD has keys 1-3);
## - the hero is the chief (Viriato) when he is fit, otherwise the most experienced warrior;
## - kit power from world_rules.items: weapon -> damage dealt x(1+p), shield -> damage taken x(1-p), armour -> max hp x(1+p);
## - the battlefield is always O Vau (the only hybrid ground), whatever the encounter type.

const PROVIDER_ID := "hybrid_combat_v2"
const PROVIDER_VERSION := 1


static func provider_info() -> Dictionary:
	return {"id": PROVIDER_ID, "version": PROVIDER_VERSION, "is_test_adapter": false, "experimental": true}


## Returns {ok, errors, setup} where setup is HybridSim.campaign_setup.
static func to_setup(req: Dictionary, rules: Dictionary) -> Dictionary:
	var errors := BattleRequestAdapter.validate(req)
	if not errors.is_empty():
		return {"ok": false, "errors": errors}
	var side: Dictionary = req.sides[0]
	var by_id := {}
	for w in side.warriors:
		by_id[w.id] = w
	var hero_w: Dictionary = {}
	for w in side.warriors:
		if w.archetype == "chefe":
			hero_w = w
	if hero_w.is_empty():
		for w in side.warriors:
			if hero_w.is_empty() or int(w.xp) > int(hero_w.xp):
				hero_w = w
	var squads := []
	for grp in side.groups:
		var members := []
		for wid in grp.warrior_ids:
			if wid != hero_w.id:
				members.append(_member(by_id[wid], rules))
		if members.is_empty():
			continue
		if squads.size() < 3:
			squads.append({"name": "Band %d" % (squads.size() + 1), "members": members})
		else:
			(squads[squads.size() % 3].members as Array).append_array(members)
	for sq in squads:
		sq["role"] = _dominant(sq.members)
	var hero := _member(hero_w, rules)
	if hero_w.archetype == "chefe":
		hero.role = "viriato"
	var legio := 0
	var velites := 0
	for g in req.sides[1].groups:
		if g.role == "legionario":
			legio += int(g.men)
		else:
			velites += int(g.men)
	return {"ok": true, "errors": [], "setup": {"lus": {"hero": hero, "squads": squads}, "rom": {"legio": legio, "velites": velites}}}


static func _member(w: Dictionary, rules: Dictionary) -> Dictionary:
	var m := {"warrior_id": w.id, "name": w.name, "health": float(w.health),
		"role": BattleRequestAdapter.ARCHETYPE_ROLE[w.archetype], "weapon": 0.0, "shield": 0.0, "armor": 0.0}
	var eq: Dictionary = w.get("equipment", {})
	for slot in eq:
		var it: Variant = eq[slot]
		if it == null or not rules.items.has(it.kind):
			continue
		var item: Dictionary = rules.items[it.kind]
		if m.has(item.slot):
			m[item.slot] = float(item.power)
	return m


static func _dominant(members: Array) -> String:
	var counts := {}
	var best := "espadeiro"
	for m in members:
		counts[m.role] = int(counts.get(m.role, 0)) + 1
		if int(counts[m.role]) > int(counts.get(best, 0)):
			best = m.role
	return best


## Hybrid verdict -> campaign outcome. A band that got away (some warriors withdrew at the cairn) retreated, it did
## not lose; a convoy assault that ends with the cart still Roman and nobody dead on their side "escaped".
static func map_outcome(stats: Dictionary, type: String, cart_captured: bool) -> String:
	if str(stats.get("verdict", "")) == "VICTORY":
		return "vitoria"
	if int(stats.get("lus_extracted", 0)) == 0 and int(stats.get("lus_alive", 0)) == 0:
		return "derrota"
	if type == "assalto-coluna" and not cart_captured:
		return "escapou"
	return "retirada"


## A finished (or abandoned) HybridSim -> the canonical result. `rules` is world_rules.json (xp, health).
static func to_result(sim: HybridSim, req: Dictionary, rules: Dictionary) -> Dictionary:
	var type: String = req.encounter_type
	var captured := sim.cart != null and sim.cart.captured
	var outcome := map_outcome(sim.stats, type, captured)
	var won := outcome == "vitoria"
	var xp_rules: Dictionary = rules.xp
	var wounded_below := float(rules.health.wounded_below)
	var by_wid := {}
	for f in sim.fighters:
		if f.warrior_id != "":
			by_wid[f.warrior_id] = f
	var warriors := []
	for w in req.sides[0].warriors:
		var f: HybridSim.Fighter = by_wid.get(w.id)
		if f == null:
			warriors.append({"id": w.id, "status": "fit", "health_after": float(w.health), "xp_gained": 0, "kills": 0, "missing": true})
			continue
		var status := "dead"
		var hp := 0.0
		var xp := 0
		if f.alive:
			hp = clampf(snappedf(f.hp / maxf(f.max_hp, 1.0) * 100.0, 0.1), 1.0, 100.0)
			status = "fit" if hp >= wounded_below else "wounded"
			xp = int(xp_rules.fight) + (int(xp_rules.victory) if won else 0) + (int(xp_rules.survive_wounded) if status == "wounded" else 0)
		warriors.append({"id": w.id, "status": status, "health_after": hp, "xp_gained": xp, "kills": f.kills})
	var groups := {}
	for g in req.sides[1].groups:
		groups[g.id] = {"id": g.id, "dead": 0, "fled": 0, "alive_on_field": 0, "men": int(g.men), "role": g.role}
	for f in sim.fighters:
		if f.side != "rom":
			continue
		for gid in groups:
			if groups[gid].role != f.role:
				continue
			if not f.alive:
				groups[gid].dead += 1
			elif f.panicking or f.group.routed:
				groups[gid].fled += 1
			else:
				groups[gid].alive_on_field += 1
			break
	var roman_groups := []
	for g in req.sides[1].groups:
		var row: Dictionary = groups[g.id]
		var tot: int = int(row.dead) + int(row.fled) + int(row.alive_on_field)
		if tot != row.men:     # two request groups of the same role share one pool: never invent or lose a man
			row.alive_on_field = maxi(0, int(row.alive_on_field) + int(row.men) - tot)
			row.dead = mini(int(row.dead), int(row.men) - int(row.alive_on_field))
			row.fled = mini(int(row.fled), int(row.men) - int(row.alive_on_field) - int(row.dead))
		roman_groups.append({"id": row.id, "dead": row.dead, "fled": row.fled, "alive_on_field": row.alive_on_field})
	var cargo := {"disposition": "none"}
	if req.sides[1].cargo != null:
		cargo = {"disposition": "captured" if captured else "escaped", "share": 1.0 if captured else 0.0}
	var rom_dead := int(sim.stats.get("rom_dead", 0))
	var evidence := []
	for o in req.objectives:
		var met := won
		if o.code == "capture-cargo":
			met = captured
		evidence.append({"code": o.code, "met": met})
	return {
		"contract": "sentinel.encounter.result", "contract_version": 1,
		"campaign_id": req.campaign_id, "encounter_id": req.encounter_id, "snapshot_revision": req.snapshot_revision,
		"provider": provider_info(), "outcome": outcome,
		"elapsed": {"tactical_seconds": roundi(sim.sim_time), "world_hours": 2.0 if won else 1.0},
		"warriors": warriors, "roman_groups": roman_groups, "cargo": cargo, "loot": [],
		"objective_evidence": evidence,
		"telemetry": {"tactical_outcome": str(sim.stats.get("verdict", "")), "rom_dead": rom_dead,
			"lus_extracted": int(sim.stats.get("lus_extracted", 0)), "hero_kills": int(sim.stats.get("hero_kills", 0)),
			"scenario": "o_vau_hybrid"},
	}
