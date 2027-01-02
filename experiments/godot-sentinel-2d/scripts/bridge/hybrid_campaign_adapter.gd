class_name HybridCampaignAdapter
extends RefCounted
## Campaign provider for Hybrid Combat V3 (scripts/hybrid): a campaign encounter fought in HybridSim instead of
## BattleSim2D. Same border as BattleRequestAdapter / BattleResultAdapter: the canonical `sentinel.encounter.request` v1
## in, the canonical `sentinel.encounter.result` v1 out.
##
## The ground is the request's `battlefield` (docs/BATTLEFIELD-CONTRACT-V06.md): O Vau or Mountain Pass, loaded with its
## own authored positions (HybridEncounterAdapter). Only the people change: the company is the campaign's own (one
## fighter per warrior, same ids, health, rank and kit), the Romans are the request's numbers on the ground's posts.
## Compatible V0.6 requests opt into objective rules below; all other campaign contacts keep their legacy rules.
##
## Translations made here and nowhere else:
## - campaign groups keep their persistent key and authored post (O Vau has 3, Mountain Pass 5); empty groups are omitted;
## - the hero is the chief (Viriato) when he is fit, otherwise the most experienced warrior;
## - rank -> V3 experience: recruta 0 (levy), guerreiro 1, veterano 2; the chief 3;
## - kit power from world_rules.items: weapon -> damage dealt x(1+p), shield -> damage taken x(1-p), armour -> max hp x(1+p);
## - R4: the weapon in his hand decides how a man fights (sword, spear, sling, javelins), and Company.fighting says what his trade,
##   path and kit are worth; without a shield he has nothing to block with;
## - Roman velites and legionaries fill the ground's Roman posts of their own kind, in order, up to each post's size;
##   any surplus joins those posts. A post left empty is dropped. Each man keeps his request group id
##   (`member_groups`), so the result counts every group's own dead, fled and standing (V3.1);
## - the ground's cart rolls only when the Romans carry cargo. A request with cargo on a ground without a cart is refused.

const PROVIDER_ID := "hybrid_combat_v3"
const PROVIDER_VERSION := 1
const GROUNDS := {"o_vau": "o-vau", "mountain_pass": "mountain-pass", "roman_camp": "roman-camp", "field": "field",
	"village": "village", "roman_fort": "roman-fort"}   ## campaign battlefield id -> hybrid scenario id
const ALLY_KEYS := {false: 4, true: 5}     ## the key of the men of a village, of an allied warband
const ALLY_MORE := 8                        ## R10-B: and of every further band, from here on (6 and 7 choose by kind)
const ALLY_BAND := 40                       ## the most men of one contingent in one band, until it would be more than five
const EXPERIENCE := {"recruta": 0, "guerreiro": 1, "veterano": 2}
const ROLE_OF_CLASS := {"sword": "espadeiro", "spear": "lanceiro", "javelin": "lanceiro", "sling": "fundeiro"}


static func provider_info() -> Dictionary:
	return {"id": PROVIDER_ID, "version": PROVIDER_VERSION, "is_test_adapter": false, "experimental": true}


## The hybrid scenario the request is fought on: "o-vau", "mountain-pass", "field" (R5A: made for the place); "" when the request names a ground this
## provider cannot play (refused, never replaced). No battlefield field (requests before V0.6) means O Vau.
static func ground_of(req: Dictionary) -> String:
	var bf: Variant = req.get("battlefield")
	if bf == null:
		return "o-vau"
	return str(GROUNDS.get(str((bf as Dictionary).get("id", "")), ""))


## Select a mission from the frozen request, not from free-play options or mutable world state.
static func mission_for(req: Dictionary) -> String:
	if ground_of(req) == "village" and req.encounter_type == "defesa-aldeia" and req.site.get("village") is Dictionary:
		return "village_defence"
	if ground_of(req) == "roman-fort" and req.encounter_type == "assalto-forte" and req.site.get("fort") is Dictionary:
		return "fort_assault"
	if ground_of(req) == "roman-camp" and req.encounter_type == "assalto-acampamento":
		return "camp_assault"
	if ground_of(req) in ["o-vau", "field"] and req.encounter_type == "assalto-coluna" and req.sides[1].cargo != null:
		return "raid_extract"
	if ground_of(req) == "mountain-pass" and req.encounter_type == "campo-aberto" and req.initiative == "roman":
		return "hold_zone"
	return ""

## V0.9b: a camp contact at night can be fought as a raid instead of an assault (the player's choice on the card).
static func raid_possible(req: Dictionary) -> bool:
	return ground_of(req) == "roman-camp" and req.encounter_type == "assalto-acampamento" and bool(req.get("world_time", {}).get("night", false))

## The raid overlay options for this request: the camp profile is the Roman party's kind, the army is its id, and the
## captives are those the campaign says the praetor holds (`sides[1].captives`, additive; absent = none).
static func raid_options(req: Dictionary) -> Dictionary:
	var src: Dictionary = req.sides[1].source
	var cap: Variant = req.sides[1].get("captives")
	var out := {"profile": str(src.kind), "army_id": str(src.id), "captives": int((cap as Dictionary).get("count", 0)) if cap is Dictionary else 0}
	var sup: Variant = req.sides[1].get("supply")
	if sup is Dictionary:
		out.rations = int((sup as Dictionary).get("stores", 0))   # V0.9d: the stores hold the column's real food
	if req.sides[1].get("arms") is Array:
		out.arms = (req.sides[1].arms as Array).duplicate()   # consolidation: the smithy holds the column's real arms
	return out

## R5E: how far the battle may be prepared. A request frozen before R5E says only who had the initiative.
static func deployment_of(req: Dictionary, approach := "") -> Dictionary:
	if approach == "raid": return {"mode": "none", "why": "raid"}
	if req.get("deployment") is Dictionary: return req.deployment
	var village: Variant = req.site.get("village")
	if village is Dictionary: return {"mode": "full", "why": "village"} if village.warned else {"mode": "none", "why": "late"}
	if mission_for(req) in ["camp_assault", "fort_assault"]: return {"mode": "full", "why": "assault"}
	return {"prepared": {"mode": "full", "why": "ambush"}, "player": {"mode": "full", "why": "planned"}}.get(str(req.initiative), {"mode": "none", "why": "surprised"})


## What was set down before the battle and what it cost: a ball that rolled and a palisade pulled down are gone.
static func works_of(sim: HybridSim) -> Dictionary:
	var out := {}
	for o in sim.prepared_works():
		var row: Dictionary = out.get_or_add(o.kind, {"placed": 0, "spent": 0})
		row.placed += 1
		if o.used: row.spent += 1
	return out


static func mission_requirement(req: Dictionary) -> int:
	return mini(3 if mission_for(req) in ["camp_assault", "fort_assault"] else 5, req.sides[0].warriors.size())

## Returns {ok, errors, encounter}: `base` (the ground's own encounter from HybridEncounterAdapter) with the campaign's
## people in it. `base` is not modified.
## `approach` "raid": `base` is the camp already overlaid with the raid (HybridEncounterAdapter.apply_raid); the
## mission stays camp_raid and the request's Romans fill the raid's posts (sentries, patrols, tents) by role.
static func to_encounter(req: Dictionary, rules: Dictionary, base: Dictionary, approach := "") -> Dictionary:
	var errors := BattleRequestAdapter.validate(req)
	if ground_of(req) == "":
		errors.append("battlefield")
	if approach == "raid" and not raid_possible(req):
		errors.append("raid_not_possible")
	if not errors.is_empty():
		return {"ok": false, "errors": errors}
	var side: Dictionary = req.sides[0]
	var by_id := {}
	for w in side.warriors:
		by_id[w.id] = w
	var hero_w := Company.field_leader(side.warriors)
	var enc := base.duplicate(true)
	if rules.has("valley") and req.initiative == "prepared":
		enc["shock"] = rules.valley.shock
	enc["campaign"] = true
	enc["works"] = side.get("works", {}).duplicate()     # R5E: what the company built, and nothing else
	enc["deployment"] = deployment_of(req, approach)
	enc["id"] = str(req.encounter_id)
	# Only compatible campaign requests opt into the new mission. Preserve original map and rosters.
	var mission := mission_for(req)
	enc.erase("mission_kind")
	if mission == "raid_extract":
		if ground_of(req) == "o-vau": enc.title = "O Vau — Supply Raid"
		enc.mission_kind = mission
		enc.mission_required = mission_requirement(req)
		enc.time_limit_s = 240.0
	elif mission == "camp_assault" and approach == "raid":
		enc.mission_kind = "camp_raid"   # keep the raid overlay's own time limit and objectives
	elif mission in ["village_defence", "fort_assault"]:     # R5B: the place's own rules, zones and time limit
		enc.mission_kind = mission
		enc.mission_required = mission_requirement(req)
	elif mission == "camp_assault":
		enc.mission_kind = mission
		enc.mission_required = mission_requirement(req)
		enc.time_limit_s = 420.0
	elif mission == "hold_zone":
		var trial := HybridEncounterAdapter.mountain_hold_encounter(enc)
		for k in ["title", "mission_kind", "mission_zone", "mission_radius", "mission_hold_s"]:
			enc[k] = trial[k]
		enc.mission_required = mission_requirement(req)
		enc.time_limit_s = 240.0
	var hero := _member(hero_w, rules)
	if hero_w.archetype == "chefe":
		hero.role = "viriato"
		hero.experience = 3
	var hd: Dictionary = enc.hero
	for k in hero:
		hd[k] = hero[k]
	var posts: Array = base.squads.filter(func(q): return not q.get("militia", false))
	var squads := []
	var assigned := {}
	for grp in side.groups:
		var sources := []
		for wid in grp.warrior_ids:
			if wid != hero_w.id and by_id.has(wid):
				if assigned.has(wid):
					errors.append("duplicate_group_member:" + str(wid))
				assigned[wid] = true
				sources.append(by_id[wid])
		if sources.is_empty(): continue
		var group_num := int(str(grp.id).trim_prefix("g"))
		if group_num < 1 or group_num > posts.size() or squads.any(func(q): return q.key == group_num):
			errors.append("unsupported_group:" + str(grp.id))
			continue
		# Group 2 remains Bears/key 2 even if Group 1 has no fit warriors.
		var sq: Dictionary = (posts[group_num - 1] as Dictionary).duplicate(true)
		sq.id = group_num
		sq.key = group_num
		sq.name = Company.group_name(group_num)
		sq.members = sources.map(func(w): return _member(w, rules))
		sq.roles = sq.members.map(func(m: Dictionary) -> String: return str(m.role))
		sq.profile = Company.group_profile(sources, rules)
		sq.erase("exp_levels")
		sq.erase("experience")
		squads.append(sq)
	squads.append_array(base.squads.filter(func(q): return q.get("militia", false)))     # R5B: the village's men are nobody's warriors
	# R5C: no warriors of ours, so no names; HybridSim finds them room beside the company. They wait outside a camp raided by stealth.
	for a in side.get("allies", []) if approach != "raid" else []:
		var band: bool = str(a.id).begins_with("warband")
		var n := clampi(ceili(int(a.men) / float(ALLY_BAND)), 1, 5)
		for part in n:
			var key: int = ALLY_KEYS[band]
			if squads.any(func(q): return q.key == key): key = squads.reduce(func(most, q): return maxi(most, q.key + 1), ALLY_MORE)
			squads.append({"id": key, "key": key, "name": "%s’s men" % str(a.get("home", "penedo")).capitalize() if band else "Village men", "ally": str(a.id), "militia": true,
				"pos": hd.pos, "heading": float(hd.get("heading", 0.0)), "formation": Formation2D.FormationType.LINE, "order": "defend", "experience": 1 if band and not a.get("green", false) else 0,
				"roles": range(int(a.men) / n + (1 if part < int(a.men) % n else 0)).map(func(i): return (["espadeiro", "espadeiro", "lanceiro"] if band else ["lanceiro", "lanceiro", "fundeiro"])[i % 3])})
	if assigned.size() != side.warriors.size() - 1:
		errors.append("incomplete_group_membership")
	enc.squads = squads
	var wild := Outlaws.is_band(req.sides[1].source)
	var left := {"legionario": [], "velite": []}   # role -> [request group id, role] of each man still to place
	for g in req.sides[1].groups:
		for i in int(g.men):
			left["velite" if g.role in ["velite", "fundeiro"] else "legionario"].append([str(g.id), str(g.role)])
	var romans := []
	var roman_posts: Array = base.romans.duplicate()
	if mission == "hold_zone":
		# A smaller attacking patrol must fill the forward posts first rather than
		# approach from the very back of a full-size demonstration column.
		var zone: Vector2 = enc.mission_zone
		roman_posts.sort_custom(func(a, b): return (a.pos as Vector2).distance_squared_to(zone) < (b.pos as Vector2).distance_squared_to(zone))
	if wild:
		romans = _bandits(req, roman_posts)
		left = {}
	for r in roman_posts:
		var role := str(r.roles[0])
		var queue: Array = left.get(role, [])
		var n := mini((r.roles as Array).size(), queue.size())
		if n <= 0:
			continue
		var rd: Dictionary = (r as Dictionary).duplicate(true)
		rd.roles = []
		rd.member_groups = []
		for i in n:
			var man: Array = queue.pop_front()
			rd.roles.append(man[1])
			rd.member_groups.append(man[0])
		romans.append(rd)
	for role in left:
		var same := romans.filter(func(rd: Dictionary) -> bool: return (rd.roles[0] in ["velite", "fundeiro"]) == (role == "velite"))
		if same.is_empty() and not left[role].is_empty():
			same = romans if not romans.is_empty() else []
		var i := 0
		for man in left[role]:
			if same.is_empty():
				errors.append("no_roman_post")
				break
			(same[i % same.size()].roles as Array).append(man[1])
			(same[i % same.size()].member_groups as Array).append(man[0])
			i += 1
	enc.romans = romans
	enc["wild"] = wild
	if req.sides[1].cargo == null:
		enc.cart = {}
	elif (base.get("cart", {}) as Dictionary).is_empty():
		errors.append("no_cart_on_ground")
	if not errors.is_empty():
		return {"ok": false, "errors": errors}
	return {"ok": true, "errors": [], "encounter": enc}


static func _member(w: Dictionary, rules: Dictionary) -> Dictionary:
	var m := {"warrior_id": w.id, "name": w.name, "health": float(w.health),
		"role": BattleRequestAdapter.ARCHETYPE_ROLE[w.archetype], "experience": int(EXPERIENCE.get(str(w.get("rank", "")), 1)),
		"morale": clampf(float(w.get("morale", 100.0)) + (float(w.get("loyalty", rules.loyalty.band)) - float(rules.loyalty.band)) * float(rules.fighting.loyalty_heart), 0.0, 100.0),
		"group_service": Company.group_service(w)}
	m.merge(Company.fighting(w, rules))
	m.role = ROLE_OF_CLASS.get(m["class"], m.role)
	m["javelins"] = m["class"] == "javelin"
	return m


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


## What became of the allies of the request, in its order.
static func side_allies(sim: HybridSim, req: Dictionary) -> Array:
	return req.sides[0].get("allies", []).map(func(a): return {"id": a.id, "men": int(a.men),
		"dead": sim.fighters.filter(func(f): return f.side == "lus" and not f.alive and f.group.ally == str(a.id)).size()})


## A finished (or abandoned) HybridSim -> the canonical result. `rules` is world_rules.json (xp, health).
static func to_result(sim: HybridSim, req: Dictionary, rules: Dictionary) -> Dictionary:
	var type: String = req.encounter_type
	var seized := sim.cart != null and sim.cart.captured
	# A tactical claim is not a campaign delivery. Failed extraction earns no cargo.
	var captured := seized
	if sim.mission_kind == "raid_extract":
		captured = sim.ended and sim.stats.verdict == "VICTORY" and sim.raid_supplies_recovered()
	var outcome := map_outcome(sim.stats, type, captured)
	if sim.mission_kind != "" and outcome != "vitoria":
		# Routed and withdrawn warriors still live; only annihilation is a total defeat.
		var survivors := sim.fighters.any(func(f): return f.warrior_id != "" and f.alive)     # the company's, not the village's
		outcome = ("escapou" if type == "assalto-coluna" else "retirada") if survivors else "derrota"
	var won := outcome == "vitoria"
	var xp_rules: Dictionary = rules.xp
	var wounded_below := float(rules.health.wounded_below)
	var by_wid := {}
	for f in sim.fighters:
		if f.warrior_id != "":
			by_wid[f.warrior_id] = f
	var groups := {}
	for g in req.sides[1].groups:
		groups[g.id] = {"id": g.id, "dead": 0, "fled": 0, "alive_on_field": 0, "men": int(g.men), "role": g.role}
	for f in sim.fighters:
		if f.side != "rom" or not groups.has(f.roman_group_id):
			continue
		var row: Dictionary = groups[f.roman_group_id]
		if not f.alive:
			row.dead += 1
		elif f.panicking or f.extracted or f.group.routed:
			row.fled += 1
		else:
			row.alive_on_field += 1
	var roman_groups := []
	for g in req.sides[1].groups:
		var row: Dictionary = groups[g.id]
		assert(int(row.dead) + int(row.fled) + int(row.alive_on_field) == int(row.men), "Roman headcount not conserved")
		roman_groups.append({"id": row.id, "dead": row.dead, "fled": row.fled, "alive_on_field": row.alive_on_field})
	# R4: arms are stripped from the Roman dead, and our own fallen picked up (R5C), only by whoever is left on the field: won, and
	# no Roman still standing in it.
	var field_held: bool = won and roman_groups.all(func(g): return int(g.alive_on_field) == 0)
	var breath := SimRng.holder(int(req.seed) + 5)     # its own stream, like the spoils
	var warriors := []
	for w in req.sides[0].warriors:
		var f: HybridSim.Fighter = by_wid.get(w.id)
		if f == null:
			warriors.append({"id": w.id, "status": "fit", "health_after": float(w.health), "xp_gained": 0, "kills": 0, "missing": true})
			continue
		var status := "dead"
		var hp := 0.0
		var xp := 0
		# R5C: struck down is not always dead. Where the field is ours some are found breathing, Viriato always; elsewhere none are.
		var found: bool = not f.alive and field_held and rules.health.has("found_alive") \
			and (w.archetype == "chefe" or SimRng.next(breath) < float(rules.health.found_alive))
		if found:
			hp = float(rules.health.grave_health)
			status = "wounded"
		elif f.alive:
			hp = clampf(snappedf(f.hp / maxf(f.max_hp, 1.0) * 100.0, 0.1), 1.0, 100.0)
			status = "fit" if hp >= wounded_below else "wounded"
		# R4: only a man who struck or was struck learns from it, or who carried a raid's work off the field.
		var fought: bool = f.fought or (sim.mission_kind in ["raid_extract", "camp_raid"] and f.extracted and won)
		if status != "dead" and fought:
			xp = int(xp_rules.fight) + (int(xp_rules.victory) if won else 0) + (int(xp_rules.survive_wounded) if status == "wounded" else 0)
		warriors.append({"id": w.id, "status": status, "health_after": hp, "xp_gained": xp, "kills": f.kills, "fought": fought,
			"group_service_earned": f.alive and not f.is_hero and f.shared_combat_s >= HybridSim.GROUP_COMBAT_SECONDS})
	var cargo := {"disposition": "none"}
	if req.sides[1].cargo != null:
		cargo = {"disposition": "captured" if captured else "escaped", "share": 1.0 if captured else 0.0}
	var rom_dead := int(sim.stats.get("rom_dead", 0))
	var village: Dictionary = sim.stats.get("village", sim.place.result(true) if sim.place is VillageWatch else {})
	var fort: Dictionary = sim.stats.get("fort", sim.place.result(false) if sim.place is FortWatch else {})
	var evidence := []
	for o in req.objectives:
		var met := won
		if o.code == "capture-cargo":
			met = captured
		elif o.code == "break-enemy" and sim.mission_kind == "hold_zone":
			met = int(sim.stats.get("rom_alive", 0)) == 0
		elif o.code == "burn-stores":
			met = float(fort.get("stores", 0.0)) >= 1.0
		evidence.append({"code": o.code, "met": met})
	var mission: Dictionary = {}
	var loot := []
	var raid: Dictionary = sim.stats.get("raid", sim.raid.result() if sim.raid != null else {})
	if sim.mission_kind == "camp_raid":
		mission = {"kind": "camp_raid", "completed": str(raid.get("outcome", "")) == "complete",
			"progress": str(raid.get("outcome", "none")), "required": str(raid.get("priority", ""))}
		for kind in raid.get("equipment_recovered", []):
			loot.append({"kind": kind})   # the existing loot path gives items to the company, exactly once
	elif sim.mission_kind != "":
		mission = {"kind": sim.mission_kind, "completed": won,
			"progress": (maxi(sim.raid_extracted, sim.mission_required) if won else sim.raid_extracted) if sim.mission_kind == "raid_extract" else snappedf(sim.mission_hold_progress, 0.1),
			"required": sim.mission_required if sim.mission_kind == "raid_extract" else sim.mission_hold_s}
	if field_held and sim.mission_kind != "camp_raid":
		var draw := SimRng.holder(int(req.seed) + 4)   # its own stream: the fight's draws stay as they were
		var arms: Array = req.sides[1].arms.duplicate() if Outlaws.is_band(req.sides[1].source) else []     # R6A: what these had, and no more
		for g in roman_groups:
			for i in int(g.dead):
				if not arms.is_empty():
					if SimRng.next(draw) < float(rules.spoils.field_arms):
						loot.append({"kind": arms.pop_at(SimRng.int_in(draw, 0, arms.size() - 1))})
				elif SimRng.next(draw) < float(rules.spoils.field_arms):
					loot.append({"kind": SimRng.pick(draw, rules.spoils["from_" + str(groups[g.id].role)])})
	return {
		"contract": "sentinel.encounter.result", "contract_version": 1,
		"campaign_id": req.campaign_id, "encounter_id": req.encounter_id, "snapshot_revision": req.snapshot_revision,
		"provider": provider_info(), "outcome": outcome,
		"elapsed": {"tactical_seconds": roundi(sim.sim_time), "world_hours": 2.0 if won else 1.0},
		"warriors": warriors, "roman_groups": roman_groups, "cargo": cargo, "loot": loot, "field_held": field_held,
		"objective_evidence": evidence,
		"telemetry": {"tactical_outcome": str(sim.stats.get("verdict", "")), "rom_dead": rom_dead,
			"lus_extracted": int(sim.stats.get("lus_extracted", 0)), "hero_kills": int(sim.stats.get("hero_kills", 0)),
			"allies": side_allies(sim, req), "scenario": ground_of(req), "lus_routed": int(sim.stats.get("lus_routed", 0)), "mission": mission, "raid": raid, "village": village, "fort": fort, "works": works_of(sim)},
	}


## R6A: how a band of bandits stands: those with blades and spears in knots of eight at most where a patrol would have stood,
## the slingers in one of their own; loose, with no centurion, and nobody has drilled them.
static func _bandits(req: Dictionary, posts: Array) -> Array:
	var knots := [[]]
	var slings := []
	for g in req.sides[1].groups:
		for i in int(g.men):
			if g.role == "fundeiro":
				slings.append([str(g.id), "fundeiro"])
				continue
			if knots[-1].size() == 8:
				knots.append([])
			knots[-1].append([str(g.id), str(g.role)])
	knots.append(slings)
	knots = knots.filter(func(k): return not k.is_empty())
	var out := []
	for k in knots.size():
		var rd: Dictionary = (posts[k % posts.size()] as Dictionary).duplicate(true)
		var row := k / posts.size()
		rd.erase("id")
		rd.pos += Vector2.from_angle(float(rd.get("heading", 0.0)) + PI / 2.0) * 46.0 * (ceilf(row / 2.0) * (1.0 if row % 2 else -1.0))
		rd.roles = knots[k].map(func(m): return m[1])
		rd.member_groups = knots[k].map(func(m): return m[0])
		rd.erase("exp_levels")
		rd.merge({"name": "Bandits", "formation": Formation2D.FormationType.COLUMN, "officer": false, "experience": 1}, true)
		out.append(rd)
	return out
