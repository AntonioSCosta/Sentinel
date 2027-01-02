class_name Encounters
extends RefCounted
## Contact between the company and a Roman party freezes `sentinel.encounter.request` v1 (state.encounter.pending).
## A provider returns `sentinel.encounter.result` v1; `apply` validates it against the pending request and changes the
## world once, recording a receipt under the encounter id. Withdrawing also closes the encounter with a receipt.

const REQUEST := "sentinel.encounter.request"
const RESULT := "sentinel.encounter.result"
const VERSION := 1
const RULESET := "sentinel-world-v1"
const OUTCOMES := ["vitoria", "derrota", "retirada", "escapou"]
const RAID_OUTCOMES := ["complete", "partial", "none", "defeat"]   # RaidWatch.raid_outcome
const RAID_WITHDRAWALS := ["", "organised", "under_pressure", "held_field", "defeat"]   # RaidWatch.withdrawal


static func campaign_id(state: Dictionary) -> String:
	return "sw-%d" % int(state.seed)


## Checks for contact after the parties moved. Freezes at most one request per tick.
static func detect(state: Dictionary, ctx: SimContext, before: Dictionary = {}) -> void:
	if state.encounter.pending != null or state.over != null:
		return
	var c: Dictionary = state.company
	var cp := Vision.company_pos(state)
	var er: Dictionary = ctx.rules.encounter
	if ctx.rules.has("valley"):
		var away := Hunting.away(state)
		if not c.warriors.any(func(w): return Company.is_ready(ctx, w) and not away.has(w.id)):
			_overrun(state, ctx, before)
			return
		if c.stance == "ambush":
			for observer in state.romans:
				if Rome._watching(state, observer) and Vision.sees_company(state, ctx, Rome.pos_of(observer), Rome.sight(state, ctx, observer)):
					c.stance = "march"
					state.company.exposed_at = state.hours
					break
	for p in state.romans + Outlaws.all(state).filter(func(b): return b.kind == "bandit"):
		if not p.active or int(p.men) <= 0 and p.kind != "convoy":
			continue
		if p.kind == "convoy" and (p.goal.kind in ["idle", "prepare"] or not Vision._loaded(p)):
			continue   # an empty convoy going back is not worth a fight
		if float(state.encounter.cooldowns.get(p.id, -1.0)) > float(state.hours):
			continue
		var d := closest_approach(before.get("company", cp), cp, before.get(p.id, Rome.pos_of(p)), Rome.pos_of(p))
		var initiative := ""
		var following: bool = c.target != null and c.target.get("party", "") == p.id
		if p.goal.kind == "camp":
			if following and d <= float(er.contact_km):
				initiative = "player"
		elif c.stance == "ambush" and d <= float(ctx.rules.company.ambush_road_km) and p.goal.kind != "pursue" and not War.scouted(state, ctx, cp):
			initiative = "prepared"
		elif d <= float(er.contact_km):
			if following:
				initiative = "player"
			elif p.goal.kind in ["pursue", "hunt"]:
				initiative = "roman"
			elif not Outlaws.is_band(p):     # bandits who neither mean to fight nor are followed let the company go by
				initiative = "meeting"
		if initiative != "":
			freeze(state, ctx, p, initiative)
			return


## R2: Romans who catch a company with nobody fit to fight do not stand beside it for days. They take food and silver,
## lead some wounded away (the praetor's captives, who can still be freed) and leave; the rest crawl into cover.
static func _overrun(state: Dictionary, ctx: SimContext, before: Dictionary) -> void:
	var c: Dictionary = state.company
	if c.warriors.is_empty():
		return     # nobody to catch: the day ends the war (WorldSim._new_day)
	var cp := Vision.company_pos(state)
	for p in state.romans:
		if not p.active or int(p.men) <= 0 or p.kind == "convoy" or p.goal.kind in ["camp", "raid"] \
				or float(state.encounter.cooldowns.get(p.id, -1.0)) > float(state.hours):
			continue
		if closest_approach(before.get("company", cp), cp, before.get(p.id, Rome.pos_of(p)), Rome.pos_of(p)) > float(ctx.rules.encounter.contact_km):
			continue
		var taken := []
		var held := Rome.captives_held(state, ctx)
		var away := Hunting.away(state)
		var by_health: Array = c.warriors.filter(func(w): return w.archetype != "chefe" and not away.has(w.id))
		by_health.sort_custom(func(a, b): return a.id < b.id if a.health == b.health else a.health < b.health)
		for w in by_health.slice(0, int(ctx.rules.valley.overrun_captives)):
			c.warriors.erase(w)
			for slot in w.equipment:   # what he carried goes with him
				c.items.erase(Company.item(state, w.equipment[slot]))
			held[w.origin] = int(held.get(w.origin, 0)) + 1
			taken.append(w.name)
		if taken.is_empty():
			c.warriors.clear()   # only the chief was left; whoever was out hunting comes back to nobody
			viriato_gone(state, ctx, "taken")
		var food := floorf(float(c.food) * 0.5)
		var silver := int(c.silver) / 2
		c.food = float(c.food) - food
		c.silver = int(c.silver) - silver
		state.encounter.cooldowns[p.id] = float(state.hours) + float(ctx.rules.encounter.cooldown_hours)
		Rome.set_goal(p, {"kind": "return"})
		_fall_back(state, ctx)
		state.revision = int(state.revision) + 1
		Chronicle.add(state, ctx, "overrun", {"by": p.id, "n": taken.size(), "food": int(food), "silver": silver})
		return


## Closest distance between two parties moving in straight lines during one tick (a fast party cannot pass through).
static func closest_approach(a0: Vector2, a1: Vector2, b0: Vector2, b1: Vector2) -> float:
	var r0 := b0 - a0
	var dr := (b1 - a1) - r0
	var len2 := dr.length_squared()
	var t := 0.0 if len2 == 0.0 else clampf(-r0.dot(dr) / len2, 0.0, 1.0)
	return (r0 + dr * t).length()


static func _type(state: Dictionary, p: Dictionary, initiative: String) -> String:
	if p.kind == "fort":
		return "assalto-forte"
	if p.kind == "praetor" and p.goal.kind == "camp":
		return "assalto-acampamento"
	if p.kind == "convoy" or Vision._loaded(p):   # tribute collectors carrying a village's food are a column too
		return "assalto-coluna"
	if p.goal.kind == "raid":
		return "defesa-aldeia"
	if initiative == "prepared":
		return "emboscada"
	return "campo-aberto"


## The authored map this encounter wants (optional, additive field of request v1; absent means the default map).
## First match in world_rules.battlefields.list on type, terrain and nearby site (an empty list matches anything).
## Only a playable map is chosen; a pending one is kept as "wanted" so the gap shows. Pure and draws no random numbers.
static func battlefield(ctx: SimContext, type: String, terrain: String, site: String) -> Dictionary:
	var bf: Dictionary = ctx.rules.get("battlefields", {})
	var chosen := {"id": str(bf.get("default", "o_vau")), "scenario": "", "wanted": ""}
	for b in bf.get("list", []):
		if (b.types.is_empty() or b.types.has(type)) and (b.terrain.is_empty() or b.terrain.has(terrain)) \
				and (b.sites.is_empty() or b.sites.has(site)):
			if b.status == "playable":
				chosen.id = str(b.id)
				chosen.scenario = str(b.scenario)
				return chosen
			if chosen.wanted == "":
				chosen.wanted = str(b.id)
	return chosen


static func _site_near(ctx: SimContext, at: Vector2) -> String:
	for id in ctx.region.sites:
		if at.distance_to(ctx.region.site_pos(id)) <= 2.0:
			return id
	return ""


## Builds and stores the request. Wounded warriors stay out of the fight (they are not in the request).
static func freeze(state: Dictionary, ctx: SimContext, p: Dictionary, initiative: String) -> Dictionary:
	var enc: Dictionary = state.encounter
	var type := _type(state, p, initiative)
	var cp := Vision.company_pos(state)
	var cell := Region.cell_of(cp)
	var warriors := []
	var groups := {}
	var away := Hunting.away(state)     # R6A: whoever is out hunting is not here
	for w in state.company.warriors + Garrison.beside(state, ctx, cp):   # R5D: and the garrison of the village we fight at
		if not Company.is_ready(ctx, w) or away.has(w.id):
			continue
		warriors.append(frozen(state, ctx, w))
		var gid := "g%d" % int(w.group)
		if not groups.has(gid):
			groups[gid] = []
		groups[gid].append(w.id)
	var lus_groups := []
	for gid in ["g1", "g2", "g3"]:
		if groups.has(gid):
			lus_groups.append({"id": gid, "warrior_ids": groups[gid]})
	var men := int(p.men)
	var rom_groups := roman_groups(men) if not Outlaws.is_band(p) else Outlaws.groups(ctx, p)
	var settlement: Variant = p.goal.get("village") if p.goal.kind == "raid" else null
	var objectives := []
	match type:
		"assalto-acampamento":
			objectives.append({"code": "capture-camp", "target_ref": {"kind": p.kind, "id": p.id}})
		"assalto-coluna":
			objectives.append({"code": "capture-cargo", "target_ref": {"kind": "convoy", "id": p.id}})
		"defesa-aldeia":
			objectives.append({"code": "save-settlement", "target_ref": {"kind": "settlement", "id": settlement}})
		"assalto-forte":
			objectives.append({"code": "storm-camp", "target_ref": {"kind": "fort", "id": p.id}})
			objectives.append({"code": "burn-stores", "target_ref": {"kind": "fort", "id": p.id}})
		"emboscada":
			objectives.append({"code": "destroy-party", "target_ref": {"kind": p.kind, "id": p.id}})
		_:
			objectives.append({"code": "break-enemy", "target_ref": {"kind": p.kind, "id": p.id}})
	var cover: Dictionary = ctx.region.best_cover_near(cp)
	var weather := {}
	for w in ctx.rules.weather:
		if w.id == state.weather.id:
			weather = {"id": w.id, "visibility": w.sight, "ground": "wet" if w.id == "rain" else "dry"}
	var patch := []
	for dy in range(-3, 4):
		var row := ""
		for dx in range(-3, 4):
			var c := cell + Vector2i(dx, dy)
			var k := ctx.region.kind_at(c)
			row += ctx.region.legend.find_key(k) if c.x >= 0 and c.y >= 0 and c.x < ctx.region.width and c.y < ctx.region.height else " "
		patch.append(row)
	var day := Clock.day_of(state.hours)
	var request := {
		"contract": REQUEST, "contract_version": VERSION,
		"campaign_id": campaign_id(state), "encounter_id": "enc-%04d" % int(enc.next_id),
		"snapshot_revision": int(state.revision), "seed": SimRng.int_in(state, 1, 2147483646), "ruleset_id": RULESET,
		"encounter_type": type, "initiative": initiative,
		"world_time": {"hours": state.hours, "day": day, "hour": Clock.hour_of(state.hours), "date": Clock.date(ctx, day),
			"night": Clock.is_night(ctx, state.hours)},
		"weather": weather,
		"site": {"anchor_km": [snappedf(cp.x, 0.01), snappedf(cp.y, 0.01)], "cell": [cell.x, cell.y],
			"terrain": ctx.region.kind_at(cell), "patch": {"radius": 3, "legend": ctx.region.legend, "rows": patch},
			"settlement_id": settlement, "road_near": ctx.region.near_road(cp, 1.0)},
		"sides": [
			{"side": "lusitanos", "source": {"kind": "company", "id": "company"}, "at_start": warriors.size(),
				"warriors": warriors, "groups": lus_groups,
				"cargo": {"food": snappedf(float(state.company.food), 0.1), "silver": state.company.silver}},
			{"side": "romanos", "source": {"kind": p.kind, "id": p.id}, "at_start": men, "groups": rom_groups,
				"cargo": p.cargo.duplicate(true) if p.kind == "convoy" or Vision._loaded(p) else null},
		],
		"objectives": objectives,
		"conditions": {"withdrawal_allowed": initiative != "roman" or float(cover.cover) >= float(ctx.rules.encounter.withdraw_cover),
			"withdrawal_costs": initiative == "roman", "max_minutes": 30},
		"provider_hint": "antigravity.battle_sim_2d",
		"battlefield": battlefield(ctx, type, ctx.region.kind_at(cell), _site_near(ctx, cp)),
	}
	if Outlaws.is_band(p):     # R6A, additive: what is in their hands and what they have put by
		request.sides[1]["arms"] = p.arms.duplicate()
		request.sides[1]["stores"] = {"food": floorf(float(p.food))}
	if type == "assalto-acampamento":
		request.sides[1]["captives"] = captives(state, ctx)   # V0.9b, additive: whom a raid on the camp could free
		if Rome.camp_stores(ctx, p) >= 0:
			request.sides[1]["supply"] = {"stores": Rome.camp_stores(ctx, p)}   # V0.9d, additive: what the stores really hold
		if p.kind == "praetor":
			request.sides[1]["arms"] = Rome.arms(ctx, p).duplicate()   # consolidation, additive: what the smithy really holds
	if type == "assalto-forte":     # R5B, additive: the camp as it stands today
		request.site["fort"] = _fort_block(state, ctx, p, cp)
	elif type == "defesa-aldeia" and ctx.rules.has("valley") and cp.distance_to(ctx.region.site_pos(settlement)) <= float(ctx.rules.valley.village_km):
		request.battlefield = {"id": "village", "scenario": "", "wanted": ""}     # R5B: near the houses, the fight is among them
		request.site["village"] = _village_block(state, ctx, Settlements.by_id(state, settlement), p, cp)
	if request.battlefield.id == "field":     # R5A, additive: which way they were going, so the road on the ground runs that way
		var step: Vector2 = Vector2(p.path[0][0], p.path[0][1]) - Rome.pos_of(p) if not p.path.is_empty() else cp - Rome.pos_of(p)
		if step.length() > 0.01:
			request.battlefield["heading"] = [snappedf(step.normalized().x, 0.01), snappedf(step.normalized().y, 0.01)]
	var friends := allies(state, ctx, p, cp)
	if not friends.is_empty():
		request.sides[0]["allies"] = friends     # R5C, additive: men who are not the company's and fight beside it
	if state.company.get("works", {}).values().any(func(n): return int(n) > 0):
		request.sides[0]["works"] = state.company.works.duplicate()     # R5E, additive: what the company built and carries
	request["deployment"] = terms(state, ctx, p, request)     # R5E, additive
	enc.next_id = int(enc.next_id) + 1
	enc.pending = request
	Hunting.call_back(state, ctx)     # they hear of it, and are back when it is over
	state.company.path = []
	Chronicle.add(state, ctx, "contact", {"encounter": request.encounter_id, "with": p.id, "type": type, "initiative": initiative})
	return request


## R5E: how far the company may form up before this fight, and why (`Deployment`): {mode: full | limited | none, why, warning_h}.
## Whoever chose the moment has all the time there is. Otherwise it is what was seen coming, and for how long: so the men on
## watch, the hills, the weather and the night decide it.
static func terms(state: Dictionary, ctx: SimContext, p: Dictionary, request: Dictionary) -> Dictionary:
	var known: Dictionary = state.intel.known.get(p.id, {})
	var seen := snappedf(float(state.hours) - float(known.get("since", state.hours)), 0.01) if known.get("how", "") == "seen" else 0.0
	var village: Variant = request.site.get("village")
	if village is Dictionary:
		return {"mode": "full" if village.warned else "none", "why": "village" if village.warned else "late", "warning_h": seen}
	if request.encounter_type in ["assalto-forte", "assalto-acampamento"]:
		return {"mode": "full", "why": "assault", "warning_h": seen}
	if request.initiative in ["prepared", "player"]:
		return {"mode": "full", "why": "ambush" if request.initiative == "prepared" else "planned", "warning_h": seen}
	if seen >= float(ctx.rules.encounter.stand_h):     # watched for that long, and the company stayed
		return {"mode": "full", "why": "stood", "warning_h": seen}
	var warned := seen >= float(ctx.rules.encounter.warning_h)
	return {"mode": "limited" if warned else "none", "why": "warned" if warned else "surprised", "warning_h": seen}


## One warrior as a request carries him: what he is and what he has in his hands, by kind.
static func frozen(state: Dictionary, ctx: SimContext, w: Dictionary) -> Dictionary:
	var eq := {}
	for slot in w.equipment:
		var it := Company.item(state, w.equipment[slot])
		eq[slot] = null if it.is_empty() else {"id": it.id, "kind": it.kind}
	return {"id": w.id, "name": w.name, "archetype": w.archetype, "rank": Company.rank(ctx, w).id,
		"xp": w.xp, "health": w.health, "morale": snappedf(float(w.morale), 0.1), "trait": w.trait, "group": w.group,
		"origin": w.origin, "equipment": eq, "group_service": Company.group_service(w),
		"path": w.get("path", ""), "loyalty": snappedf(float(w.get("loyalty", 50.0)), 0.1)}


## `men` Romans as a request divides them: seven in ten legionaries, the rest velites.
static func roman_groups(men: int) -> Array:
	var legio := ceili(men * 0.7)
	var out := [{"id": "r1", "role": "legionario", "men": legio}]
	if men - legio > 0:
		out.append({"id": "r2", "role": "velite", "men": men - legio})
	return out


## R5C: who fights beside the company and is not of it: an allied warband where it stands within reach, and the young men of a
## sworn community when Romans who outnumber us are at its door (a village under attack brings its own, `_village_block`).
## [{id, men}], the men each side really has: whoever falls is missing there afterwards.
static func allies(state: Dictionary, ctx: SimContext, p: Dictionary, cp: Vector2) -> Array:
	var r: Dictionary = ctx.rules.encounter
	var out := []
	if not r.has("ally_km") or not War.on(state):
		return out
	var by := {}     # the nearest, and every other one on the march with us (R9-B.1)
	for b in Warbands.all(state):
		if Warbands.fit(b) >= 3 and Warbands.at(b).distance_to(cp) <= minf(float(r.ally_km), Warbands.at(by).distance_to(cp) if not by.is_empty() else INF):
			by = b
	if not by.is_empty():
		out.append({"id": "warband", "men": Warbands.fit(by), "band": by.id, "home": by.home})
		for b in Warbands.all(state):
			if b.id != by.id and b.task == "with" and Warbands.fit(b) >= 3 and Warbands.at(b).distance_to(cp) <= float(r.ally_km):
				out.append({"id": "warband:" + str(b.home), "men": Warbands.fit(b), "band": b.id, "home": b.home})
		for a in out:
			var b := Warbands.by_id(state, a.band)
			if b.has("term") and int(b.men) > int(b.base) * 2: a["green"] = true     # most of them left a plough yesterday
	if int(p.men) < Company.fit_count(state, ctx) or p.kind == "fort":
		return out
	var near := {}
	for id in War.IDS:
		var s := Settlements.by_id(state, id)
		if not War.sworn(state, id) or state.war.submitted.has(id) or s.situation != "free" or p.goal.get("village", "") == id and p.goal.kind == "raid":
			continue
		var d := ctx.region.site_pos(id).distance_to(cp)
		if d <= float(r.ally_km) and (near.is_empty() or d < float(near.d)):
			near = {"id": id, "d": d, "men": mini(int(r.ally_max), floori(Settlements.youth(ctx, s) * float(r.ally_share)))}
	if not near.is_empty() and int(near.men) >= 3:
		out.append({"id": near.id, "men": near.men})
	return out


## R5C: the allies of the request and what the battle says became of them: "" when they agree.
static func _validate_allies(req: Dictionary, result: Dictionary) -> String:
	var asked: Array = req.sides[0].get("allies", [])
	var told: Array = result.get("telemetry", {}).get("allies", [])
	if told.is_empty():
		return ""
	if told.size() != asked.size():
		return "allies"
	for i in asked.size():
		if told[i].get("id") != asked[i].id or not _whole(told[i].get("dead")) or int(told[i].dead) < 0 or int(told[i].dead) > int(asked[i].men):
			return "allies"
	return ""


## R5E: the works of the request and what the battle says became of them: "" when they agree.
static func _validate_works(req: Dictionary, result: Dictionary) -> String:
	var told: Variant = result.get("telemetry", {}).get("works", {})
	if not told is Dictionary:
		return "works"
	for kind in told:
		var row: Variant = told[kind]
		if not row is Dictionary or not _whole(row.get("placed")) or not _whole(row.get("spent")) or int(row.spent) < 0 \
				or int(row.spent) > int(row.placed) or int(row.placed) > int(req.sides[0].get("works", {}).get(kind, 0)):
			return "works"
	return ""


## R5E: what was set down stays on the field unless the field is ours, and then only what was not used comes back.
static func _apply_works(state: Dictionary, result: Dictionary, held_field: bool, cons: Array) -> void:
	var told: Dictionary = result.get("telemetry", {}).get("works", {})
	for kind in told:
		var gone := int(told[kind].spent if held_field else told[kind].placed)
		if gone > 0:
			state.company.works[kind] = maxi(0, int(state.company.works[kind]) - gone)
			cons.append({"code": "works_gone", "kind": kind, "n": gone})


## The allied dead are missing where they came from: the warband, or the young men of their village.
static func _apply_allies(state: Dictionary, ctx: SimContext, req: Dictionary, result: Dictionary, cons: Array) -> void:
	var told: Array = result.get("telemetry", {}).get("allies", [])
	for i in told.size():
		var a: Dictionary = told[i]
		var n := int(a.dead)
		if n <= 0:
			continue
		if str(a.id).begins_with("warband"):
			var b := Warbands.by_id(state, req.sides[0].allies[i].get("band", "band_penedo"))     # a request frozen before R9-A names no band
			if not b.is_empty():
				Warbands.fell(state, ctx, b, n)
			cons.append({"code": "allies_fell", "id": a.id, "home": req.sides[0].allies[i].get("home", "penedo"), "n": n})
			continue
		Settlements.lose_young(ctx, Settlements.by_id(state, a.id), n)
		cons.append({"code": "allies_fell", "id": a.id, "n": n})


## R5B: what the battle needs to know about the village, frozen: how it looks, how long the raiders have been at it, whether we
## were there before them, which of its own men stand with us, and the sides everybody comes from.
static func _village_block(state: Dictionary, ctx: SimContext, s: Dictionary, p: Dictionary, cp: Vector2) -> Dictionary:
	var at := ctx.region.site_pos(s.id)
	var rp := Rome.pos_of(p)
	var hours := float(ctx.rules.patrol.raid_hours)
	var elapsed := 0.0 if p.goal.ends == null else clampf(1.0 - (float(p.goal.ends) - float(state.hours)) / hours, 0.0, 1.0)
	var warned: bool = elapsed * hours < 1.0 and cp.distance_to(at) <= rp.distance_to(at) + 0.1
	var militia := Garrison.militia(ctx, s) if warned else 0     # R5C: with time to arm, any village stands at its own doors
	return {"id": s.id, "name": str(ctx.region.sites[s.id].get("name", str(s.id).capitalize())), "raid": p.goal.raid, "families": int(s.families), "look": VillageLook.of(ctx, s),
		"elapsed": snappedf(elapsed, 0.01), "warned": warned, "militia": militia,
		"way_in": _village_road((rp if rp.distance_to(at) > 0.3 else ctx.region.site_pos(p.home)) - at), "ours": _village_road(cp - at)}


static func _village_road(from: Vector2) -> String:
	return "east-trail" if from.x > absf(from.y) else "south-road"


## R5B: the camp as the assault finds it. The company comes to the gate on the side it stands on.
static func _fort_block(state: Dictionary, ctx: SimContext, p: Dictionary, cp: Vector2) -> Dictionary:
	var from := cp - Rome.pos_of(p)
	var side := "south"
	if absf(from.x) > absf(from.y) * 0.8 and absf(from.x) > 0.05:
		side = "east" if from.x > 0.0 else "west"
	elif from.y < -0.05:
		side = "north"
	return {"id": p.id, "name": str(ctx.region.sites[p.id].get("name", str(p.id).capitalize())), "side": side, "food": floori(float(Rome.fort(state, p.id).food)), "night": Clock.is_night(ctx, state.hours),
		"scouted": float(state.hours) - float(state.intel.get("forts", {}).get(p.id, {}).get("h", -INF)) <= float(ctx.rules.encounter.scouted_days) * 24.0}     # R5E


## R5B: the company goes for a camp. Freezes the request like any contact; the garrison is the one the fort really has.
static func assault(state: Dictionary, ctx: SimContext, id: String) -> Dictionary:
	var f := Rome.fort(state, id)
	var at := ctx.region.site_pos(id)
	return freeze(state, ctx, {"id": id, "kind": "fort", "men": int(f.garrison), "goal": {"kind": "hold"}, "path": [], "pos": [at.x, at.y],
		"cargo": {"food": 0, "silver": 0, "items": []}}, "player")


## Why a camp cannot be attacked now ("" when it can).
static func assault_why(state: Dictionary, ctx: SimContext, id: String) -> String:
	var f := Rome.fort(state, id)
	if f.is_empty() or not ctx.rules.has("valley"):
		return "unknown"
	if int(f.garrison) <= 0:
		return "empty_fort"
	for p in state.romans:
		if p.active and p.kind == "praetor" and Rome.pos_of(p).distance_to(ctx.region.site_pos(id)) <= 1.0:
			return "column_inside"
	if float(state.encounter.cooldowns.get(id, -1.0)) > float(state.hours):
		return "alerted"
	return "" if state.company.warriors.any(func(w): return Company.is_ready(ctx, w)) else "nobody_fit"


## R5B result blocks (`telemetry.village`, `telemetry.fort`) checked against the request: "" when absent or valid.
static func _validate_place(req: Dictionary, result: Dictionary) -> String:
	var tel: Dictionary = result.get("telemetry", {})
	if tel.get("village") is Dictionary and not tel.village.is_empty():
		var v: Dictionary = tel.village
		var asked: Variant = req.site.get("village")
		if not asked is Dictionary or v.get("format") != "sentinel.village.result/1" or v.get("raid") != asked.raid:
			return "village"
		for k in ["stores", "houses", "people"]:
			var share: Variant = v.get("harm", {}).get(k)
			if not (share is float or share is int) or not is_finite(float(share)) or float(share) < 0.0 or float(share) > 1.0:
				return "village_harm"
		if not _whole(v.get("militia", {}).get("dead")) or int(v.militia.dead) < 0 or int(v.militia.dead) > int(asked.militia):
			return "village_militia"
	if tel.get("fort") is Dictionary and not tel.fort.is_empty():
		var f: Dictionary = tel.fort
		var asked: Variant = req.site.get("fort")
		if not asked is Dictionary or f.get("format") != "sentinel.fort.result/1" or not f.get("fell") is bool:
			return "fort"
		if not _whole(f.get("taken")) or not _whole(f.get("burnt")) or int(f.taken) < 0 or int(f.burnt) < 0 or int(f.taken) + int(f.burnt) > int(asked.food):
			return "fort_stores"
		if bool(f.fell) != (result.outcome == "vitoria"):
			return "fort_fell"
	return ""


## What the raiders had of the village, whoever fought it out: the battle's own count, or all or nothing without one.
static func _village_harm(req: Dictionary, result: Dictionary) -> Dictionary:
	var v: Dictionary = result.get("telemetry", {}).get("village", {})
	var won: bool = result.outcome == "vitoria"
	var out := {"saved": won}
	for k in ["stores", "houses", "people"]:
		out[k] = float(v.harm[k]) if not v.is_empty() else (0.0 if won else 1.0)
	return out


## R5B: what the assault did to the camp (inside `apply`, so once): the garrison left, the stores carried off or burnt, and how
## Rome and the valley take it. Returns the fame earned.
static func _apply_fort(state: Dictionary, ctx: SimContext, req: Dictionary, result: Dictionary, f: Dictionary, alive: int, cons: Array) -> float:
	var r: Dictionary = ctx.rules.assault
	var won: bool = result.outcome == "vitoria"
	var tel: Dictionary = result.get("telemetry", {}).get("fort", {})
	var food := int(req.site.fort.food)
	var taken := int(tel.get("taken", 0))
	var burnt := int(tel.get("burnt", 0))
	if tel.is_empty() and won:      # a provider that does not play the camp: the men take what they can lift
		taken = mini(food, result.warriors.filter(func(w): return w.status != "dead").size() * int(VillageWatch.rules().fort.carry_won))
		burnt = food - taken
	f.garrison = alive
	f.food = maxf(0.0, float(f.food) - taken - burnt)
	state.company.food = float(state.company.food) + taken
	if ctx.rules.has("logistics"):
		Rome._ledger(state, "lost", float(taken + burnt))
	WorldSim._note_fort(state, ctx, f)
	cons.append({"code": "fort_stores", "id": f.id, "taken": taken, "burnt": burnt, "garrison": alive, "fell": won})
	if not won and taken + burnt <= 0:
		return float(ctx.rules.encounter.fame.defeat)
	# it counts for what was there: a camp already emptied of men and grain impresses nobody
	var worth := minf(1.0, maxf(float(req.sides[1].at_start) / float(r.full_men), (taken + burnt) / float(r.full_stores)))
	Rome.gain(state, ctx, "", float(r.attention_fell if won else r.attention_burnt) * worth)
	for s in state.settlements:
		if s.situation != "burnt":
			Settlements.shift(state, ctx, s, float(r.trust_fell if won else r.trust_burnt) * worth, 0.0, "fort_struck")
	return float(r.fame_fell if won else r.fame_burnt) * worth


## V0.9b: the men the praetor holds ({count, from[], by{id: n}}), read from Rome's persistent record (consolidation:
## they are taken by punitive raids and leave it when freed). Draws no random numbers.
static func captives(state: Dictionary, ctx: SimContext) -> Dictionary:
	var held := Rome.captives_held(state, ctx)
	var from := []
	var by := {}
	var count := 0
	for s in state.settlements:
		if int(held.get(s.id, 0)) > 0:
			from.append(s.id)
			by[s.id] = int(held[s.id])
			count += int(held[s.id])
	return {"count": count, "from": from, "by": by}


## V0.9b raid block (`telemetry.raid`, sentinel.raid.result/1) checked against the request: "" when absent or valid.
static func _validate_raid(req: Dictionary, result: Dictionary) -> String:
	var raid: Dictionary = result.get("telemetry", {}).get("raid", {})
	if raid.is_empty():
		return ""
	if raid.get("format") != "sentinel.raid.result/1" or req.encounter_type != "assalto-acampamento":
		return "raid"
	if str(raid.get("camp", {}).get("army_id", "")) != str(req.sides[1].source.id):
		return "raid_army"
	# Consolidation: every field the campaign reads is checked here, so a refused result changes nothing.
	for k in ["objectives", "equipment_recovered"]:
		if not raid.get(k) is Array:
			return "raid_shape"
	for k in ["prisoners", "losses", "camp"]:
		if not raid.get(k) is Dictionary:
			return "raid_shape"
	# Quantities are whole numbers (a JSON round trip may make them 5.0, never 5.5) of the right type.
	var pq: Dictionary = raid.prisoners
	var lq: Dictionary = raid.losses
	for v in [raid.get("provisions_destroyed"), pq.get("held"), pq.get("freed"), pq.get("evacuated"), pq.get("not_recovered"),
			lq.get("roman_dead"), lq.get("lusitanian_dead")]:
		if not _whole(v):
			return "raid_shape"
	if not raid.equipment_recovered.all(func(k): return k is String) or not raid.objectives.all(func(o): return o is Dictionary):
		return "raid_shape"
	if not (str(raid.get("outcome")) in RAID_OUTCOMES) or not (str(raid.get("withdrawal")) in RAID_WITHDRAWALS):
		return "raid_outcome"
	if not raid.objectives.any(func(o): return o is Dictionary and o.get("id") == raid.get("priority")):
		return "raid_priority"
	var held := int((req.sides[1].get("captives", {}) as Dictionary).get("count", 0)) if req.sides[1].get("captives") is Dictionary else 0
	var pr: Dictionary = raid.prisoners
	var freed := int(pr.get("freed", -1))
	var out := int(pr.get("evacuated", -1))
	var stores := int((req.sides[1].get("supply", {}) as Dictionary).get("stores", 1 << 30)) if req.sides[1].get("supply") is Dictionary else 1 << 30
	if int(raid.provisions_destroyed) < 0 or int(raid.provisions_destroyed) > stores \
			or int(pr.get("held", -1)) != held or freed < 0 or freed > held or out < 0 or out > freed \
			or int(pr.get("not_recovered", -1)) != held - out:
		return "raid_counts"
	var dead: int = result.warriors.filter(func(w): return w.status == "dead").size()
	var roman_dead := 0
	for g in result.roman_groups:
		roman_dead += int(g.dead)
	if int(raid.losses.get("roman_dead", -1)) != roman_dead or int(raid.losses.get("lusitanian_dead", -1)) != dead:
		return "raid_losses"
	# The raid's verdict and the field's must agree: a defeat is a defeat in both, a lost field leaves nobody standing.
	if (str(raid.outcome) == "defeat") != (str(raid.withdrawal) == "defeat") or (str(raid.outcome) == "defeat" and result.outcome == "vitoria"):
		return "raid_outcome"
	if result.outcome == "derrota" and result.warriors.any(func(w): return w.status != "dead"):
		return "raid_losses"
	var rows := _raid_rows(raid)
	if rows != "":
		return rows
	# Equipment comes in once, through `loot`: the same kinds, and never more of a kind than the smithy holds.
	var counts := {}
	for kind in raid.equipment_recovered:
		counts[str(kind)] = int(counts.get(str(kind), 0)) + 1
	for l in result.loot:
		counts[str(l.get("kind"))] = int(counts.get(str(l.get("kind")), 0)) - 1
	if counts.values().any(func(n): return n != 0):
		return "raid_loot"
	if req.sides[1].get("arms") is Array:
		for kind in raid.equipment_recovered:
			counts[str(kind)] = int(counts.get(str(kind), 0)) + 1
		for kind in req.sides[1].arms:
			counts[str(kind)] = int(counts.get(str(kind), 0)) - 1
		if counts.values().any(func(n): return n > 0):
			return "raid_loot"
	return ""


## Whole number: an int, or a finite float with no fraction (what a JSON round trip makes of one).
static func _whole(v: Variant) -> bool:
	return v is int or (v is float and is_finite(v) and v == floorf(v))


## Result rows written by RaidWatch (they carry a `state`) must say what the totals say, and the graded outcome must be the
## one those rows give: complete = the priority row done, partial = anything gained, none = nothing. Earlier results with
## bare rows (id and kind only) have nothing to compare and are left to the checks above.
static func _raid_rows(raid: Dictionary) -> String:
	var rows: Array = raid.objectives
	if not rows.any(func(o): return o.has("state")):
		return ""
	var burnt := 0
	var freed := 0
	var out := 0
	var held := 0
	var arms := []
	var gained := false
	var prow := {}
	for o: Dictionary in rows:
		var done: bool = o.get("state") == "done"
		if o.get("id") == raid.priority:
			prow = o
		match str(o.get("kind")):
			"scout":
				gained = gained or done
			"stores":
				if not (_whole(o.get("destroyed")) and _whole(o.get("amount"))):
					return "raid_shape"
				if int(o.destroyed) < 0 or int(o.destroyed) > int(o.amount) or done != (int(o.destroyed) >= int(o.amount)):
					return "raid_rows"
				burnt += int(o.destroyed)
				gained = gained or int(o.destroyed) > 0
			"prisoners":
				if not (_whole(o.get("held")) and _whole(o.get("freed")) and _whole(o.get("evacuated"))):
					return "raid_shape"
				if int(o.evacuated) < 0 or int(o.evacuated) > int(o.freed) or int(o.freed) > int(o.held) or done != (int(o.evacuated) >= int(o.held)):
					return "raid_rows"
				held += int(o.held)
				freed += int(o.freed)
				out += int(o.evacuated)
				gained = gained or int(o.evacuated) > 0
			"arms":
				if not (o.get("recovered") is Array and _whole(o.get("goal"))):
					return "raid_shape"
				if done != (o.recovered.size() >= int(o.goal)):
					return "raid_rows"
				arms.append_array(o.recovered)
				gained = gained or not o.recovered.is_empty()
	if int(raid.provisions_destroyed) != burnt or int(raid.prisoners.held) != held or int(raid.prisoners.freed) != freed \
			or int(raid.prisoners.evacuated) != out:
		return "raid_rows"
	var a := arms.map(func(k): return str(k))
	var b: Array = raid.equipment_recovered.map(func(k): return str(k))
	a.sort()
	b.sort()
	if a != b:
		return "raid_rows"
	var expected := "defeat" if str(raid.withdrawal) == "defeat" else ("complete" if prow.get("state") == "done" else ("partial" if gained else "none"))
	return "" if str(raid.outcome) == expected else "raid_outcome"


## Validates a result against the pending request. Returns "" when valid, else the reason.
static func validate(state: Dictionary, result: Dictionary) -> String:
	var req: Variant = state.encounter.pending
	if result.get("contract") != RESULT or int(result.get("contract_version", 0)) != VERSION:
		return "contract"
	if state.encounter.receipts.has(result.get("encounter_id", "")):
		return "already_applied"
	if req == null:
		return "no_pending"
	if result.campaign_id != req.campaign_id or result.encounter_id != req.encounter_id:
		return "wrong_encounter"
	if int(result.snapshot_revision) != int(req.snapshot_revision):
		return "stale_revision"
	if not (result.outcome in OUTCOMES):
		return "outcome"
	var share := float(result.get("cargo", {}).get("share", 1.0))
	if share < 0.0 or share > 1.0:
		return "cargo_share"
	var expected := {}
	for w in req.sides[0].warriors:
		expected[w.id] = true
	if result.warriors.size() != expected.size():
		return "warrior_count"
	for w in result.warriors:
		if not expected.has(w.id) or not (w.status in ["fit", "wounded", "dead"]):
			return "warrior:" + str(w.get("id"))
		expected.erase(w.id)
	var men := {}
	for g in req.sides[1].groups:
		men[g.id] = int(g.men)
	if result.roman_groups.size() != men.size():
		return "roman_groups"
	for g in result.roman_groups:
		if not men.has(g.id) or int(g.dead) < 0 or int(g.fled) < 0 or int(g.alive_on_field) < 0:
			return "roman_group:" + str(g.get("id"))
		if int(g.dead) + int(g.fled) + int(g.alive_on_field) != men[g.id]:
			return "conservation:" + str(g.id)
		men.erase(g.id)
	var place := _validate_place(req, result)
	if place == "":
		place = _validate_allies(req, result)
	if place == "":
		place = _validate_works(req, result)
	if place == "" and Outlaws.is_band(req.sides[1].source):     # R6A: nobody takes from bandits what they never had
		var arms: Array = req.sides[1].arms.duplicate()
		for l in result.loot:
			if not arms.has(l.kind):
				return "band_loot"
			arms.erase(l.kind)
	return place if place != "" else _validate_raid(req, result)


## Applies a valid result once. Returns {ok, why, consequences}.
static func apply(state: Dictionary, ctx: SimContext, result: Dictionary) -> Dictionary:
	var why := validate(state, result)
	if why != "":
		return {"ok": false, "why": why}
	var req: Dictionary = state.encounter.pending
	var cons := []
	var won: bool = result.outcome == "vitoria"
	var c: Dictionary = state.company
	var fort := Rome.fort(state, req.sides[1].source.id) if req.sides[1].source.kind == "fort" else {}
	var site := ctx.region.site_pos(fort.id) if not fort.is_empty() else Rome.pos_of(Rome.party(state, req.sides[1].source.id))
	var mr: Dictionary = ctx.rules.morale
	var d := Clock.day_of(state.hours)
	var before := {"food": float(c.food), "silver": int(c.silver), "next_item": int(c.next_item)}
	# R4: whoever is left on the field strips it. Absent (older providers): the winner.
	var held_field: bool = result.get("field_held", won)
	var report := {"encounter": req.encounter_id, "type": req.encounter_type, "outcome": result.outcome, "day": d, "with": req.sides[1].source.id,
		"dead": [], "hurt": [], "xp": [], "lost": []}
	var lr: Dictionary = ctx.rules.loyalty
	Garrison.fall_in(state, result.warriors.map(func(r): return r.id))   # R5D: guards who stood in our line
	# Warriors: health, XP, the dead remembered by name and mourned by their village.
	var dead := []
	var fought := []
	for r in result.warriors:
		var w := Company.warrior(state, r.id)
		if r.status == "dead":
			dead.append(w)
			w.service.kills = int(w.service.kills) + int(r.get("kills", 0))
			w.service.battles = int(w.service.battles) + 1
			continue
		if w.get("called", false):
			w.called = false
			Company.shift_loyalty(w, float(lr.called_hurt))
		var rank_before: String = Company.rank(ctx, w).id
		if bool(r.get("fought", int(r.xp_gained) > 0)):
			fought.append(w.id)
		Company.came_through(state, ctx, w, r, req.encounter_type, result.outcome)
		if r.status == "wounded":
			report.hurt.append({"id": w.id, "name": w.name, "health": roundi(float(w.health))})
		if int(r.xp_gained) > 0:
			var rank_now: String = Company.rank(ctx, w).id
			report.xp.append({"id": w.id, "name": w.name, "xp": int(r.xp_gained), "kills": int(r.get("kills", 0)),
				"rank": rank_now if rank_now != rank_before else ""})
	for w in dead:
		c.warriors.erase(w)
		Company.bury(state, w, req.encounter_id)
		report.dead.append({"id": w.id, "name": w.name, "rank": Company.rank(ctx, w).id, "battles": w.service.battles})
		if not held_field:
			report.lost.append_array(Company.drop_kit(state, w))   # nobody went back for him
		for o in c.warriors:
			Company.set_morale(ctx, o, float(o.morale) + float(mr.kin_dies if o.origin == w.origin else mr.friend_dies))
			if o.origin == w.origin:
				Company.shift_loyalty(o, float(lr.kin_dies))
		Company.mourned(state, ctx, w)
		cons.append({"code": "warrior_fell", "id": w.id, "name": w.name})
	_apply_allies(state, ctx, req, result, cons)
	_apply_works(state, result, held_field, cons)
	for row in cons.filter(func(x): return x.code == "works_gone"):
		report["works"] = report.get("works", []) + [{"kind": row.kind, "n": row.n}]
	# Only the real Hybrid provider measures joint combat exposure; other providers
	# and old result contracts must not invent training.
	if result.provider.get("id", "") == "hybrid_combat_v3":
		cons.append_array(Company.award_group_service(state, req, result))
	var raid: Dictionary = result.get("telemetry", {}).get("raid", {})
	var stores: Dictionary = result.get("telemetry", {}).get("fort", {})
	var raid_gain := str(raid.get("outcome", "")) in ["complete", "partial"] or float(stores.get("stores", 0.0)) >= 1.0   # a raid that achieved something is no defeat
	for w in c.warriors:
		var dm := float(mr.victory) if won or raid_gain else float(mr.defeat)
		Company.set_morale(ctx, w, float(w.morale) + dm)
		Company.shift_loyalty(w, float(lr.victory if won or raid_gain else lr.defeat))
	if won and c.warriors.any(func(w): return w.trait == "valente"):
		for w in c.warriors:
			Company.set_morale(ctx, w, float(w.morale) + float(ctx.rules.traits.valente.victory_morale))
	# The Roman party: survivors flee home or stay on the field; a wiped-out unit must be re-formed or rebuilt.
	var p := Rome.party(state, req.sides[1].source.id)
	var alive := 0
	var killed := 0
	for g in result.roman_groups:
		alive += int(g.alive_on_field) + int(g.fled)
		killed += int(g.dead)
	if fort.is_empty():
		p.men = alive
	cons.append({"code": "romans_killed", "n": killed})
	var er: Dictionary = ctx.rules.encounter
	var fame := 0.0
	var robbed_of := ""
	match req.encounter_type:
		"assalto-coluna":
			if result.cargo.disposition == "captured":
				var cargo: Dictionary = req.sides[1].cargo
				# V1 + optional `cargo.share` (0..1): the part of the cargo the battle actually carried off. Absent = all.
				var share := clampf(float(result.cargo.get("share", 1.0)), 0.0, 1.0)
				var food := snappedf(float(cargo.food) * share, 0.1)
				var silver := roundi(float(cargo.silver) * share)
				var items: Array = cargo["items"].slice(0, ceili(float(cargo["items"].size()) * share))
				c.food = float(c.food) + food
				c.silver = int(c.silver) + silver
				for kind in items:
					Company.add_item(state, kind)
				if ctx.rules.has("market"):     # R6B: the carts themselves are good wood
					var wood := roundi(float(ctx.rules.market.cart_timber) * share)
					Company.stow(state, "timber", wood)
					cons.append({"code": "carts_broken_up", "n": wood})
				var f := Rome.fort(state, p.get("to", p.home))
				if p.kind == "convoy":
					f.convoy_due = false
				var robbed := Settlements.by_id(state, str(cargo.get("from", "")))
				if not robbed.is_empty():   # the village's own tribute taken back from Rome
					robbed_of = robbed.id
					Settlements.shift(state, ctx, robbed, float(ctx.rules.tribute.recovered_trust), 0.0, "tribute_recovered")
					cons.append({"code": "tribute_recovered", "id": robbed.id})
				Rome.convoy_lost(state, ctx, p)   # V0.9d: the recipient never gets it; Rome guards that road
				p.cargo = {"food": 0, "silver": 0, "items": []}
				Rome.gain(state, ctx, ctx.rules.rome.convoy_taken)
				fame += float(er.fame.convoy)
				cons.append({"code": "cargo_captured", "food": food, "silver": silver, "items": items, "share": share})
		"defesa-aldeia":
			var s := Settlements.by_id(state, req.site.settlement_id)
			var harm := _village_harm(req, result)
			var kept := 1.0 - maxf(harm.stores, (harm.houses + harm.people) * 0.5) if req.site.get("village") is Dictionary else 1.0
			if req.site.get("village") is Dictionary and not s.is_empty() and s.raid != null:     # R5B: fought among the houses, so it ends here
				var had := {"food": float(s.food), "families": int(s.families)}
				var fallen := int(result.get("telemetry", {}).get("village", {}).get("militia", {}).get("dead", 0))
				Settlements.lose_young(ctx, s, fallen)
				if alive > 0:
					Rome.raid_over(state, ctx, p, s, req.site.village.raid, harm)
				elif not won or kept < 1.0:
					Settlements.raid_done(state, ctx, s, req.site.village.raid, harm)
				s.raid = null
				report["village"] = {"id": s.id, "food": roundi(had.food - float(s.food)), "families": had.families - int(s.families), "fallen": fallen, "saved": won, "kept": snappedf(kept, 0.01)}
				if not won:
					for w in c.warriors + Company.mending(state):
						if w.origin == s.id:
							Company.shift_loyalty(w, float(lr.home_lost) * (1.0 - kept))
					cons.append({"code": "settlement_lost", "id": s.id, "kept": snappedf(kept, 0.01)})
			if won and not s.is_empty():
				Settlements.saved(state, ctx, s, kept)
				fame += float(er.fame.defence)
				cons.append({"code": "settlement_saved", "id": s.id})
	if not raid.is_empty():
		fame += _apply_raid(state, ctx, req, raid, p, cons)
	if not fort.is_empty():
		fame += _apply_fort(state, ctx, req, result, fort, alive, cons)
		if not won:
			_fall_back(state, ctx)
	elif won:
		if Outlaws.is_band(p):
			fame += float(ctx.rules.outlaws.fame)
		elif req.encounter_type != "assalto-coluna":
			Rome.gain(state, ctx, ctx.rules.rome.patrol_beaten)
			fame += float(er.fame.victory)
		# Beaten: soldiers go home, a convoy's survivors go back to the road head (convoys have no "return" goal).
		if not Outlaws.is_band(p):
			Rome.set_goal(p, {"kind": "back"} if p.kind == "convoy" else {"kind": "return"})
	else:
		fame += float(er.fame.defeat)
		_fall_back(state, ctx)
	for l in result.loot:
		Company.add_item(state, l.kind)
	if not result.loot.is_empty():
		cons.append({"code": "loot", "items": result.loot.map(func(l): return l.kind)})
	if Outlaws.is_band(p):
		Outlaws.fought(state, ctx, result, p, won, held_field, cons)
	elif alive <= 0 and fort.is_empty():
		p.active = false
		if p.kind == "convoy":
			Rome.set_goal(p, {"kind": "rebuild", "until_day": d + int(ctx.rules.convoy.rebuild_days)})
		elif p.kind == "patrol":
			Rome.set_goal(p, {"kind": "reform", "at": d + int(ctx.rules.forts.patrol_reform_days)})
		else:
			Rome.set_goal(p, {"kind": "idle"})
		cons.append({"code": "party_destroyed", "id": p.id})
	c.fame = maxf(0.0, float(c.fame) + fame)
	cons.append({"code": "fame", "delta": fame})
	var gain := {"food": maxf(0.0, float(c.food) - before.food), "silver": maxi(0, int(c.silver) - before.silver),
		"items": c.items.filter(func(it): return str(it.id).substr(1).to_int() >= before.next_item).map(func(it): return it.id)}
	Spoils.add(state, req.encounter_id, gain, fought)
	report.merge({"food": gain.food, "silver": gain.silver, "items": gain.items.map(func(id): return Company.item(state, id).kind),
		"romans": killed, "fame": fame, "field": held_field})
	c["report"] = report
	c.busy_until = float(state.hours) + float(result.elapsed.world_hours)
	var receipt := {"outcome": result.outcome, "provider": result.provider, "consequences": cons,
		"elapsed": result.elapsed}
	var mission: Dictionary = result.get("telemetry", {}).get("mission", {})
	if not raid.is_empty():
		receipt["raid"] = {"camp_id": raid.camp.id, "army_id": raid.camp.army_id, "outcome": raid.outcome,
			"priority": raid.priority, "provisions_destroyed": int(raid.provisions_destroyed),
			"prisoners": (raid.prisoners as Dictionary).duplicate(), "equipment_recovered": (raid.equipment_recovered as Array).duplicate(),
			"losses": (raid.losses as Dictionary).duplicate(), "withdrawal": raid.withdrawal}
	if not fort.is_empty():
		var row: Dictionary = cons.filter(func(x): return x.code == "fort_stores")[0]
		receipt["fort"] = {"id": fort.id, "taken": row.taken, "burnt": row.burnt, "garrison": row.garrison, "fell": row.fell}
		report["fort"] = receipt.fort.duplicate()
	if report.has("village"):
		receipt["village"] = report.village.duplicate()
	if str(mission.get("kind", "")) in ["raid_extract", "hold_zone", "camp_assault", "camp_raid"]:
		receipt["mission"] = mission.duplicate(true)
		receipt["mission"]["wounded"] = result.warriors.filter(func(w): return w.status == "wounded").size()
		var experience := 0
		for w in result.warriors:
			experience += int(w.xp_gained)
		receipt["mission"]["xp_gained"] = experience
	_close(state, ctx, req, receipt)
	if not Outlaws.is_band(p):
		War.fought(state, ctx, req, result, robbed_of)
	if ctx.rules.has("valley"):
		_aftermath(state, ctx, req, result, site)
	Garrison.fall_out(state)
	if dead.any(func(w): return w.archetype == "chefe"):
		viriato_gone(state, ctx, "fell")
	return {"ok": true, "why": "", "consequences": cons}


## R5C: the war is Viriato's. When he is killed, or taken with nobody left beside him, it ends there and then, however many
## men are still standing: nobody takes his place.
static func viriato_gone(state: Dictionary, ctx: SimContext, how: String) -> void:
	if state.over != null:
		return
	if War.on(state):
		War._end(state, ctx, how)
	else:
		state.over = "defeat"
		Chronicle.add(state, ctx, "war_end_" + how, {})


## V0.9b raid gains on the campaign (inside `apply`, so they happen once): burnt rations are lost from the column's real
## stores (V0.9d: Rome.supplies_burnt, which also makes Rome reconsider), evacuated captives go back to their villages
## as volunteers. Returns the fame earned.
static func _apply_raid(state: Dictionary, ctx: SimContext, req: Dictionary, raid: Dictionary, p: Dictionary, cons: Array) -> float:
	var rr: Dictionary = ctx.rules.raid
	var burnt := int(raid.provisions_destroyed)
	if burnt > 0:
		var lost := Rome.supplies_burnt(state, ctx, p, float(burnt))
		cons.append({"code": "provisions_burnt", "rations": burnt, "lost": lost, "army": p.id})
	if p.kind == "praetor":
		var stock := Rome.arms(ctx, p)
		for kind in raid.equipment_recovered:
			stock.erase(str(kind))   # carried out of the camp: the smithy no longer holds it
	var out := int(raid.prisoners.get("evacuated", 0))
	var cap: Dictionary = req.sides[1].get("captives", {}) if req.sides[1].get("captives") is Dictionary else {}
	var from: Array = cap.get("from", [])
	var share := {}   # round-robin over the villages they were taken from, in request order, never more than each gave
	var by: Dictionary = cap.get("by", {})
	var j := 0
	while out > 0 and not from.is_empty() and j < out * from.size() + from.size():
		var id := str(from[j % from.size()])
		j += 1
		if by.has(id) and int(share.get(id, 0)) >= int(by[id]): continue
		share[id] = int(share.get(id, 0)) + 1
		out -= 1
	var held := Rome.captives_held(state, ctx)
	for id in share:
		held[id] = maxi(0, int(held.get(id, 0)) - int(share[id]))   # freed: they leave Rome's record
		if int(held[id]) == 0:
			held.erase(id)
		var s := Settlements.by_id(state, id)
		if s.is_empty(): continue
		s.volunteers = mini(int(s.volunteers) + int(share[id]), Settlements.youth(ctx, s))
		Settlements.shift(state, ctx, s, float(rr.captive_trust), 0.0, "captives_returned")
		cons.append({"code": "captives_returned", "id": s.id, "n": share[id]})
		Resistance.freed(state, ctx, id)
	match str(raid.outcome):
		"complete": return float(rr.fame_complete)
		"partial": return float(rr.fame_partial)
	return 0.0


## The existing receipt is the map record. Only committed battles can consume supplies or divert a patrol.
static func _aftermath(state: Dictionary, ctx: SimContext, req: Dictionary, result: Dictionary, site: Vector2) -> void:
	var rules: Dictionary = ctx.rules.valley
	var receipt: Dictionary = state.encounter.receipts[req.encounter_id]
	var c: Dictionary = state.company
	var seized: bool = result.cargo.disposition == "captured"
	if result.outcome != "vitoria" and receipt.get("fort", {}).get("burnt", 0) <= 0:     # driven off, not gone as planned
		var cost := float(rules.defeat_food if result.outcome == "derrota" else rules.retreat_food)
		receipt.lost_food = minf(float(c.food), cost)
		c.food -= receipt.lost_food
		if Outlaws.is_band(req.sides[1].source):     # it is in their packs now
			var p := Rome.party(state, req.sides[1].source.id)
			p.food = float(p.food) + float(receipt.lost_food)
		c.fatigue = minf(100, float(c.fatigue) + 18.0)
	if result.outcome != "vitoria" and not seized:
		return
	if Outlaws.is_band(req.sides[1].source):
		return     # Rome does not turn out for dead bandits
	receipt.wreck = "cart" if seized else "patrol"
	receipt.debris_at = [site.x, site.y]
	receipt.expires = float(state.hours) + float(rules.wreck_hours)
	# Retask one existing, available patrol. The camp has no knowledge of the player's next destination.
	var crossing: Array = rules.crossings[0]
	var best := INF
	for xy in rules.crossings:
		var distance := site.distance_to(Vector2(xy[0], xy[1]))
		if distance < best:
			best = distance
			crossing = xy
	for unit in state.romans:
		if unit.id != receipt["with"] and unit.kind == "patrol" and unit.goal.kind == "route" and Rome._watching(state, unit):
			var until := float(state.hours) + float(rules.guard_hours)
			Rome.set_goal(unit, {"kind": "investigate", "at": crossing.duplicate(), "until": until, "guard": true})
			receipt.guard = unit.id
			receipt.crossing = crossing.duplicate()
			receipt.guard_until = until
			break


## Declines the fight (or calls off an ambush). Costs food and fame only when the Romans had the initiative.
static func withdraw(state: Dictionary, ctx: SimContext) -> Dictionary:
	var req: Variant = state.encounter.pending
	if req == null:
		return {"ok": false, "why": "no_pending"}
	if not req.conditions.withdrawal_allowed:
		return {"ok": false, "why": "cannot_withdraw"}
	var cons := []
	if req.conditions.withdrawal_costs:
		var er: Dictionary = ctx.rules.encounter
		var left := minf(float(state.company.food), float(er.withdraw_food))
		state.company.food = float(state.company.food) - left
		var p := Rome.party(state, req.sides[1].source.id)
		if Outlaws.is_band(p):
			p.food = float(p.food) + left
		state.company.fame = maxf(0.0, float(state.company.fame) - float(er.withdraw_fame))
		cons.append({"code": "withdraw_cost", "food": er.withdraw_food, "fame": er.withdraw_fame})
		_fall_back(state, ctx)
	_close(state, ctx, req, {"outcome": "withdrawn", "provider": null, "consequences": cons})
	if req.sides[1].source.kind == "fort":
		state.encounter.cooldowns.erase(req.sides[1].source.id)     # nobody was seen: the camp can still be attacked
	return {"ok": true, "why": "", "consequences": cons}


## The company slips into the nearest cover.
static func _fall_back(state: Dictionary, ctx: SimContext) -> void:
	var cover: Dictionary = ctx.region.best_cover_near(Vision.company_pos(state))
	var cell: Vector2i = cover.cell
	state.company.pos = [cell.x + 0.5, cell.y + 0.5]
	state.company.path = []
	state.company.target = null
	state.company.stance = "march"
	Works.lost(state)     # R6B


static func _close(state: Dictionary, ctx: SimContext, req: Dictionary, receipt: Dictionary) -> void:
	var enc: Dictionary = state.encounter
	receipt["applied_revision"] = int(state.revision)
	receipt["type"] = req.encounter_type
	receipt["with"] = req.sides[1].source.id
	receipt["at"] = req.site.anchor_km   # where it happened: the map keeps the mark
	receipt["h"] = state.hours           # and for how long the ground shows it (Atmosphere)
	enc.receipts[req.encounter_id] = receipt
	enc.cooldowns[req.sides[1].source.id] = float(state.hours) + float(ctx.rules.encounter.cooldown_hours)
	enc.pending = null
	# The Roman party breaks contact: a chase or a search ends and it goes home (no pursuit loop after a fight).
	var p := Rome.party(state, req.sides[1].source.id)
	if Outlaws.is_band(p) and p.active:
		Outlaws.run(state, ctx, p)
	elif p.get("active", false) and p.goal.kind in ["pursue", "investigate"]:
		Rome.set_goal(p, {"kind": "return"})
	state.company.target = null
	state.company.erase("waylay")
	if state.company.stance == "ambush":
		state.company.stance = "march"
	state.revision = int(state.revision) + 1
	Chronicle.add(state, ctx, "encounter_closed", {"encounter": req.encounter_id, "outcome": receipt.outcome,
		"type": req.encounter_type, "with": receipt["with"]})

