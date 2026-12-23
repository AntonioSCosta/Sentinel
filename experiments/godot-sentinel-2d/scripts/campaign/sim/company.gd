class_name Company
extends RefCounted
## Viriato's company: named warriors with archetype, rank, health, equipment, morale and one trait; its food, silver,
## fame and spare equipment. Few numbers, each with a consequence on the map or in the encounter contract.

const GROUP_NAMES := ["Wolves", "Bears", "Lynx"]
const GROUP_SERVICE_CAP := 4

static func group_name(group: int) -> String:
	return GROUP_NAMES[group - 1] if group >= 1 and group <= GROUP_NAMES.size() else "Band %d" % group

static func group_service(w: Dictionary) -> int:
	# Old saves and frozen pre-V0.7 requests have no service field.
	return clampi(int(w.get("group_service", 0)), 0, GROUP_SERVICE_CAP)

## Same acting leader in the roster preview and in the frozen-request adapter.
static func field_leader(fit: Array) -> Dictionary:
	var best: Dictionary = {}
	for w in fit:
		if w.archetype == "chefe": return w
		if best.is_empty() or int(w.xp) > int(best.xp): best = w
	return best

static func training_tier(n: int, average: float) -> int:
	if n < 2: return 0
	return 2 if average >= 3.2 else (1 if average >= 2.0 else 0)

## Pure profile of deployed non-leader warriors. It is not a second XP pool:
## replacing or reassigning individuals naturally changes the group's training.
static func group_profile(members: Array, rules: Dictionary) -> Dictionary:
	var counts := {"spears": 0, "raiders": 0, "slingers": 0}
	var total_service := 0
	var veterans := 0
	var veteran_xp := int(rules.xp.ranks[-1].xp)
	for w in members:
		match str(w.archetype):
			"lanceiro", "batedor": counts.spears += 1
			"espadeiro": counts.raiders += 1
			"fundeiro": counts.slingers += 1
		total_service += group_service(w)
		if int(w.xp) >= veteran_xp: veterans += 1
	var n := members.size()
	var average := float(total_service) / maxf(1.0, float(n))
	var tier := training_tier(n, average)
	var specialty := "mixed"
	if n >= 2:
		for kind in counts:
			if int(counts[kind]) >= 2 and float(counts[kind]) / float(n) >= 0.6:
				specialty = kind
	return {"specialty": specialty, "tier": tier, "service": average, "veterans": veterans, "count": n}

## The existing once-only encounter transaction calls this after actual casualties.
## At least two survivors from the SAME frozen band must have qualified.
static func award_group_service(state: Dictionary, req: Dictionary, result: Dictionary) -> Array:
	var earned := {}
	var requested := {}
	for w in req.sides[0].warriors: requested[w.id] = w
	for r in result.warriors:
		if r.status == "dead" or not bool(r.get("group_service_earned", false)) or not requested.has(r.id): continue
		var original: Dictionary = requested[r.id]
		var w := warrior(state, r.id)
		if w.is_empty() or int(w.group) != int(original.group) or original.archetype == "chefe": continue
		var g := int(w.group)
		if not earned.has(g): earned[g] = []
		earned[g].append(w)
	var consequences := []
	for g in earned:
		var members: Array = earned[g]
		if members.size() < 2: continue
		var advanced := 0
		for w in members:
			var before := group_service(w)
			w["group_service"] = mini(GROUP_SERVICE_CAP, before + 1)
			if int(w.group_service) > before: advanced += 1
		if advanced > 0:
			consequences.append({"code": "group_service", "group": g, "n": advanced})
	return consequences


## A new warrior with persistent id, kit items created in the company inventory and equipped.
static func make_warrior(state: Dictionary, ctx: SimContext, archetype: String, origin: String, name: String = "",
		with_kit: bool = true) -> Dictionary:
	var c: Dictionary = state.company
	var id := "w%03d" % int(c.next_warrior)
	c.next_warrior = int(c.next_warrior) + 1
	if name == "":
		name = _free_name(state, ctx)
	var w := {
		"id": id, "name": name, "archetype": archetype, "origin": origin, "xp": 0, "health": 100.0,
		"morale": float(ctx.rules.morale.start) + SimRng.range_f(state, -1.0, 1.0) * float(ctx.rules.morale.jitter),
		"trait": SimRng.pick(state, ctx.rules.traits.keys()), "group": 1, "group_service": 0,
		"equipment": {"weapon": "", "shield": "", "armor": ""}, "low_days": 0, "joined_day": Clock.day_of(state.hours),
	}
	var kit: Array = ctx.rules.archetypes[archetype].kit if with_kit else []
	for kind in kit:
		if kind != "":
			var item := add_item(state, kind)
			w.equipment[ctx.rules.items[kind].slot] = item.id
	c.warriors.append(w)
	return w


static func _free_name(state: Dictionary, ctx: SimContext) -> String:
	var used := {}
	for w in state.company.warriors + mending(state):
		used[w.name] = true
	for w in state.company.fallen:
		used[w.name] = true
	var names: Array = ctx.campaign.names
	var free := names.filter(func(n): return not used.has(n))
	if free.is_empty():
		return "%s %d" % [SimRng.pick(state, names), int(state.company.next_warrior)]
	return SimRng.pick(state, free)


static func add_item(state: Dictionary, kind: String) -> Dictionary:
	var c: Dictionary = state.company
	var item := {"id": "i%03d" % int(c.next_item), "kind": kind}
	c.next_item = int(c.next_item) + 1
	c.items.append(item)
	return item


static func item(state: Dictionary, id: String) -> Dictionary:
	for it in state.company.items:
		if it.id == id:
			return it
	return {}


static func warrior(state: Dictionary, id: String) -> Dictionary:
	for w in state.company.warriors:
		if w.id == id:
			return w
	return {}


static func equipped_ids(state: Dictionary) -> Dictionary:
	var out := {}
	for w in state.company.warriors + mending(state):   # a man left behind keeps his weapons
		for slot in w.equipment:
			if w.equipment[slot] != "":
				out[w.equipment[slot]] = w.id
	return out


## Items nobody carries, optionally only those of one slot.
static func spare_items(state: Dictionary, ctx: SimContext, slot: String = "") -> Array:
	var used := equipped_ids(state)
	return state.company.items.filter(func(it): return not used.has(it.id) and (slot == "" or ctx.rules.items[it.kind].slot == slot))


static func rank(ctx: SimContext, w: Dictionary) -> Dictionary:
	var best: Dictionary = ctx.rules.xp.ranks[0]
	for r in ctx.rules.xp.ranks:
		if int(w.xp) >= int(r.xp):
			best = r
	return best


static func is_fit(ctx: SimContext, w: Dictionary) -> bool:
	return float(w.health) >= float(ctx.rules.health.wounded_below)


static func fit_count(state: Dictionary, ctx: SimContext) -> int:
	return state.company.warriors.filter(func(w): return is_fit(ctx, w)).size()


## Fighting value of one warrior: archetype + rank + equipment, scaled by health and morale.
static func power(state: Dictionary, ctx: SimContext, w: Dictionary) -> float:
	var p := float(ctx.rules.archetypes[w.archetype].power) + float(rank(ctx, w).power)
	for slot in w.equipment:
		var it := item(state, w.equipment[slot])
		if not it.is_empty():
			p += float(ctx.rules.items[it.kind].power)
	return p * (0.4 + 0.6 * float(w.health) / 100.0) * (0.7 + 0.3 * float(w.morale) / 100.0)


static func has_trait(ctx: SimContext, company: Dictionary, t: String) -> bool:
	for w in company.warriors:
		if w.trait == t and is_fit(ctx, w):
			return true
	return false


## How far the company sees before terrain, weather and night.
static func sight_km(state: Dictionary, ctx: SimContext) -> float:
	var c: Dictionary = state.company
	var s := float(ctx.rules.company.sight_km)
	if has_trait(ctx, c, "olhos_de_lince"):
		s += float(ctx.rules.traits.olhos_de_lince.sight_km)
	for w in c.warriors:
		if w.archetype == "batedor" and is_fit(ctx, w):
			s += float(ctx.rules.archetypes.batedor.sight_km)
			break
	return s


## March speed here (km/h): terrain, wounded slowing the column, mountain-born guides, and (V3) the campaign pace,
## the column's size, its fatigue and what it carries. Weather is applied by the caller.
static func speed_kmh(state: Dictionary, ctx: SimContext, terrain_kind: String) -> float:
	var c: Dictionary = state.company
	var v := float(ctx.rules.company.base_speed_kmh) * float(ctx.rules.terrain[terrain_kind].speed)
	if c.warriors.any(func(w): return not is_fit(ctx, w)):
		v *= float(ctx.rules.company.wounded_speed_factor)
	if terrain_kind in ["hills", "mountain"] and has_trait(ctx, c, "montanhes"):
		v *= float(ctx.rules.traits.montanhes.rough_speed_mult)
	return v * travel_factor(state, ctx)


## The V3 travel multiplier alone (1.0 without a `travel` section): pace x size x fatigue x load, and (V0.6) slower
## in the dark and with no food left.
static func travel_factor(state: Dictionary, ctx: SimContext) -> float:
	var tr: Dictionary = ctx.rules.get("travel", {})
	if tr.is_empty():
		return 1.0
	var c: Dictionary = state.company
	var f := float(tr.pace) * size_factor(ctx, c.warriors.size())
	f *= 1.0 - float(tr.fatigue_slow) * clampf(float(c.get("fatigue", 0.0)) / 100.0, 0.0, 1.0)
	if Clock.is_night(ctx, float(state.hours)):
		f *= float(tr.get("night_slow", 1.0))
	if float(c.food) <= 0.0:
		f *= float(tr.get("hungry_slow", 1.0))
	return f * load_factor(state, ctx)


## Bigger columns are slower: free up to size_free men, then size_slow per man, never below size_min. Rome uses it too.
static func size_factor(ctx: SimContext, men: int) -> float:
	var tr: Dictionary = ctx.rules.get("travel", {})
	if tr.is_empty():
		return 1.0
	return maxf(float(tr.size_min), 1.0 - maxf(0.0, men - float(tr.size_free)) * float(tr.size_slow))


## Carrying more food and spare gear than the men on their feet can bear slows the march, down to load_min.
static func load_factor(state: Dictionary, ctx: SimContext) -> float:
	var tr: Dictionary = ctx.rules.get("travel", {})
	var c: Dictionary = state.company
	var cap := maxf(1.0, fit_count(state, ctx) * float(tr.carry_per_man))
	var load := float(c.food) + spare_items(state, ctx).size() * float(tr.item_load)
	if load <= cap:
		return 1.0
	return maxf(float(tr.load_min), 1.0 - float(tr.load_slow) * (load - cap) / cap)


## Fatigue (0..100) for one tick: marching tires by terrain, standing still rests, a haven rests faster.
static func tire(state: Dictionary, ctx: SimContext, dt: float, marching: bool, terrain_kind: String) -> void:
	var tr: Dictionary = ctx.rules.get("travel", {})
	if tr.is_empty():
		return
	var c: Dictionary = state.company
	var f := float(c.get("fatigue", 0.0))
	if marching:
		f += float(tr.fatigue_per_hour.get(terrain_kind, 1.0)) * dt
	else:
		var haven: bool = c.stance == "rest" and _in_haven(state, ctx, Vector2(c.pos[0], c.pos[1]))
		f -= float(tr.fatigue_haven_hour if haven else tr.fatigue_rest_hour) * dt
	var above := float(tr.fatigue_morale_above)
	if f > above and float(c.get("fatigue", 0.0)) <= above:
		Chronicle.add(state, ctx, "worn_out", {})   # from here the men lose heart every day until they rest
	c.fatigue = clampf(f, 0.0, 100.0)


## Food eaten per day: foodPerDay from state.js (1 per 12 men, at least 1), plus gluttons, minus what hunters bring; less on
## short rations.
static func food_per_day(state: Dictionary, ctx: SimContext, terrain_kind: String) -> float:
	var c: Dictionary = state.company
	var n: int = c.warriors.size()
	var f := float(maxi(1, ceili(float(n) / float(ctx.campaign.men_per_food))))
	for w in c.warriors:
		if w.trait == "glutao":
			f += float(ctx.rules.traits.glutao.extra_food_day)
	if c.get("short_rations", false):
		f *= float(ctx.rules.care.short_ration)
	if terrain_kind in ["forest", "hills", "refuge"] and has_trait(ctx, c, "cacador"):
		f -= float(ctx.rules.traits.cacador.forage_food_day)
	return maxf(0.0, f)


## Every day: eat, heal, morale, desertion.
static func day(state: Dictionary, ctx: SimContext) -> void:
	var c: Dictionary = state.company
	var pos := Vector2(c.pos[0], c.pos[1])
	var kind := ctx.region.kind_for(Region.cell_of(pos), state.intel.paths)
	var need := food_per_day(state, ctx, kind)
	need -= _guest_night(state, ctx, pos, need)
	var short: bool = c.get("short_rations", false)
	var hungry := float(c.food) < need
	var was_enough := float(c.food) >= need * 3.0
	c.food = maxf(0.0, float(c.food) - need)
	if was_enough and float(c.food) < need * 3.0 and float(c.food) >= need:
		Chronicle.add(state, ctx, "food_low", {})   # V0.4: hunger is what empties the company; say so before it starts
	var haven := _in_haven(state, ctx, pos)
	var rest_kind := "haven" if (haven and c.stance == "rest") else ("rest" if c.stance == "rest" else "march")
	var heal := float(ctx.rules.health.heal_day[rest_kind])
	if has_trait(ctx, c, "curandeiro"):
		heal *= float(ctx.rules.traits.curandeiro.heal_mult)
	if short:
		heal *= float(ctx.rules.care.short_heal)
	var mr: Dictionary = ctx.rules.morale
	var gone := []
	var wavering := 0
	for w in c.warriors:
		if hungry:
			# hunger weakens, but it never takes a man below the line where he can still act (from PR #78)
			w.health = minf(float(w.health), maxf(float(ctx.rules.health.wounded_below), float(w.health) + float(ctx.rules.health.starving_day)))
		elif float(w.health) < 100.0 and (not ctx.rules.has("valley") or is_fit(ctx, w)):
			w.health = minf(100.0, float(w.health) + heal)
		var dm := float(mr.hunger_day) if hungry else (float(ctx.rules.care.short_morale_day) if short else 0.0)
		if c.stance == "rest":
			dm += float(mr.haven_day) if haven else float(mr.rest_day)
		if w.trait == "saudoso" and w.origin != "" and ctx.region.sites.has(w.origin):
			if pos.distance_to(ctx.region.site_pos(w.origin)) > float(ctx.rules.traits.saudoso.homesick_km):
				dm += float(ctx.rules.traits.saudoso.homesick_morale_day)
		if float(c.get("fatigue", 0.0)) > float(ctx.rules.get("travel", {}).get("fatigue_morale_above", 101)):
			dm += float(ctx.rules.travel.fatigue_morale_day)   # a column driven too hard loses heart
		set_morale(ctx, w, float(w.morale) + dm)
		if w.archetype != "chefe" and float(w.morale) < float(mr.desert_below):
			w.low_days = int(w.low_days) + 1
			if int(w.low_days) >= int(mr.desert_days) and state.encounter.pending == null:   # the frozen request counts on him
				gone.append(w)
			elif int(w.low_days) == int(mr.desert_days) - 1:
				wavering += 1
		else:
			w.low_days = 0
	if hungry:
		Chronicle.add(state, ctx, "company_hungry", {})
	if wavering > 0:
		Chronicle.add(state, ctx, "men_wavering", {"n": wavering})   # one more bad day and they go
	for w in gone:
		leave(state, ctx, w, "deserted")
	_mend(state, ctx)


## What the company has cost the village it rests in tonight: its hosts feed it from what they have above their winter
## reserve, and tire of a band that stays. Returns the food they put on the table; nights away are forgiven one by one.
static func _guest_night(state: Dictionary, ctx: SimContext, pos: Vector2, need: float) -> float:
	var care: Dictionary = ctx.rules.care
	var fed := 0.0
	var here := settlement_here(state, ctx, pos) if state.company.stance == "rest" else {}
	for s in state.settlements:
		if s.id != here.get("id", ""):
			if int(s.get("guest_nights", 0)) > 0:
				s.guest_nights = int(s.guest_nights) - 1
	var share := host_share(ctx, here)
	if share <= 0.0:
		return 0.0
	fed = minf(need * share, Settlements.spare_food(here))
	here.food = float(here.food) - fed
	here.guest_nights = int(here.get("guest_nights", 0)) + 1
	here.helped_day = Clock.day_of(state.hours)   # Rome hears who sheltered the band
	if int(here.guest_nights) > int(care.host_nights):
		Settlements.shift(state, ctx, here, float(care.host_trust), 0.0, "overstayed")
		if int(here.guest_nights) == int(care.host_nights) + 1:
			Chronicle.add(state, ctx, "overstayed", {"id": here.id})
	return fed


## The share of the company's meals a village offers while it rests there: 0 unless it is a friend with food to spare.
static func host_share(ctx: SimContext, s: Dictionary) -> float:
	if s.is_empty() or s.hungry or s.situation == "burnt" or Settlements.spare_food(s) < 1.0:
		return 0.0
	return float(ctx.rules.care.host_table.get(s.posture, 0.0))


## Warriors left to mend in villages: [{...warrior, "at": settlement id}]. Absent in saves made before V0.10b.1.
static func mending(state: Dictionary) -> Array:
	return state.company.get("mending", [])


## Whether a village still takes care of the men left with it. If it burns or turns to Rome they lie low there, with no
## food and no healing, until the company comes for them: nobody crosses the map on his own.
static func _shelters(ctx: SimContext, s: Dictionary) -> bool:
	return s.situation != "burnt" and not s.posture in ctx.rules.services.no_service


## Once a day each one eats left_food_day from what his hosts have above the winter reserve, the worst hurt first; only
## those who ate mend. A hungry village, or one with less than a ration to spare, feeds nobody.
static func _mend(state: Dictionary, ctx: SimContext) -> void:
	var ration := float(ctx.rules.care.left_food_day)
	var men := mending(state).duplicate()
	men.sort_custom(func(a, b): return a.id < b.id if a.health == b.health else a.health < b.health)
	for w in men:
		var s := Settlements.by_id(state, w.at)
		if not _shelters(ctx, s) or s.hungry or Settlements.spare_food(s) < ration:
			continue
		s.food = float(s.food) - ration
		w.health = minf(100.0, float(w.health) + float(ctx.rules.health.heal_day.haven))


## The company is at `s`: whoever can stand joins it again; from a village that no longer shelters them, all of them.
static func rejoin(state: Dictionary, ctx: SimContext, s: Dictionary) -> void:
	for w in mending(state).duplicate():
		if w.at == s.id and (is_fit(ctx, w) or not _shelters(ctx, s)):
			_return(state, ctx, w)


static func _return(state: Dictionary, ctx: SimContext, w: Dictionary) -> void:
	Chronicle.add(state, ctx, "mended", {"warrior": w.id, "name": w.name, "id": w.at})
	state.company.mending.erase(w)
	w.erase("at")
	state.company.warriors.append(w)
	state.revision = int(state.revision) + 1


## Rome punished village `s`: the men it was hiding are hurt in the search, and the weakest do not live through it.
static func searched(state: Dictionary, ctx: SimContext, s: Dictionary) -> void:
	for w in mending(state).duplicate():
		if w.at != s.id:
			continue
		w.health = float(w.health) + float(ctx.rules.care.left_raid_health)
		if float(w.health) > 0.0:
			continue
		state.company.mending.erase(w)
		state.company.fallen.append({"id": w.id, "name": w.name, "origin": w.origin, "day": Clock.day_of(state.hours),
			"encounter": "", "archetype": w.archetype, "xp": w.xp})
		var home := Settlements.by_id(state, w.origin)
		if not home.is_empty():
			home.away = maxi(0, int(home.away) - 1)
			Settlements.shift(state, ctx, home, float(ctx.campaign.death_trust), 0.0, "son_lost")
		Chronicle.add(state, ctx, "found_and_killed", {"warrior": w.id, "name": w.name, "id": s.id})


## True while the men sleep on a march ordered to camp at night. They walk on when a hunt is on their heels, when they
## are following somebody, or when the end of the march is near.
static func camped(state: Dictionary, ctx: SimContext) -> bool:
	var c: Dictionary = state.company
	if not c.get("night_camp", false) or c.path.is_empty() or c.target != null or not Clock.is_night(ctx, float(state.hours)):
		return false
	var end: Array = c.path[-1]
	if Vision.company_pos(state).distance_to(Vector2(end[0], end[1])) <= float(ctx.rules.care.camp_near_km):
		return false
	return not hunted(state, ctx)


## A party last seen coming after the company is taken to be still coming for as long as Rome's parties keep up a chase
## without contact. Only what was seen or reported counts, never the party's real orders.
static func hunted(state: Dictionary, ctx: SimContext) -> bool:
	var keep := float(ctx.rules.patrol.lose_track_hours)
	return state.intel.known.values().any(func(k): return k.get("goal", "") == "pursue" and float(state.hours) - float(k.h) <= keep)


static func set_morale(ctx: SimContext, w: Dictionary, v: float) -> void:
	var floor_v := float(ctx.rules.traits.valente.morale_floor) if w.trait == "valente" else 0.0
	w.morale = clampf(v, floor_v, 100.0)


## A warrior leaves the company alive (deserted): his gear stays, he goes home.
static func leave(state: Dictionary, ctx: SimContext, w: Dictionary, why: String) -> void:
	state.company.warriors.erase(w)
	var s := Settlements.by_id(state, w.origin)
	if not s.is_empty():
		s.away = maxi(0, int(s.away) - 1)
	Chronicle.add(state, ctx, why, {"warrior": w.id, "name": w.name, "origin": w.origin})


## Resting somewhere safe: a refuge, or a settlement that is friendly to Viriato.
static func _in_haven(state: Dictionary, ctx: SimContext, pos: Vector2) -> bool:
	for id in ctx.region.sites:   # a refuge only shelters a company that has found it
		if ctx.region.sites[id].kind in ["refuge", "cave"] and Exploration.knows(state, id) and pos.distance_to(ctx.region.site_pos(id)) <= 1.0:
			return true
	var s := settlement_here(state, ctx, pos)
	if s.is_empty() or s.hungry or s.situation == "burnt":   # people who cannot feed themselves cannot nurse a band
		return false
	if Settlements.profile(ctx, s.id).get("haven", false) and s.posture != "colabora":
		return true   # the serra village hides the band even when not yet friendly
	return s.posture in ["amiga", "comprometida"]


## The settlement the company stands at (within 1 km), or {}.
static func settlement_here(state: Dictionary, ctx: SimContext, pos: Vector2) -> Dictionary:
	for s in state.settlements:
		if pos.distance_to(ctx.region.site_pos(s.id)) <= 1.0:
			return s
	return {}


## What a camp at `pos` would mean, for the view to put into words. Same numbers the days are played with; changes
## nothing. place: refuge | haven | hungry | village | cover | open. fit_hours: until every wounded man can fight (-1:
## not here). romans: the nearest known party seen within a day and 8 km. better: the nearest place that would take the
## company in, when this one would not. meals: food the healing itself takes (valley only).
static func outlook(state: Dictionary, ctx: SimContext, pos: Vector2) -> Dictionary:
	var c: Dictionary = state.company
	var s := settlement_here(state, ctx, pos)
	var haven := _in_haven(state, ctx, pos)
	var kind := ctx.region.kind_for(Region.cell_of(pos), state.intel.paths)
	var place := "open"
	if s.is_empty():
		place = "refuge" if haven else ("cover" if float(ctx.region.terrain_at(pos).cover) >= 0.3 else "open")
	else:
		place = "haven" if haven else ("hungry" if s.hungry else "village")
	var worst := 100.0
	for w in c.warriors:
		worst = minf(worst, float(w.health))
	var missing := float(ctx.rules.health.wounded_below) - worst
	var fit_hours := 0
	if missing > 0.0:
		if ctx.rules.has("valley"):
			var tended: bool = (s.get("kind", "") == "village" or War.sworn(state, s.get("id", ""))) and s.situation != "burnt" and not s.posture in ctx.rules.services.no_service
			fit_hours = ceili(missing / float(ctx.rules.valley.care_heal)) * ceili(float(ctx.rules.valley.care_hours)) if tended and float(c.food) >= float(ctx.rules.valley.care_food) else -1
		else:
			var heal := float(ctx.rules.health.heal_day["haven" if haven else "rest"])
			if has_trait(ctx, c, "curandeiro"):
				heal *= float(ctx.rules.traits.curandeiro.heal_mult)
			if c.get("short_rations", false):
				heal *= float(ctx.rules.care.short_heal)
			fit_hours = ceili(missing / heal) * 24
	var share := host_share(ctx, s)
	var romans := {}
	for id in state.intel.known:
		var k: Dictionary = state.intel.known[id]
		var km := pos.distance_to(Vector2(k.pos[0], k.pos[1]))
		if float(state.hours) - float(k.h) <= 24.0 and km <= 8.0 and km < float(romans.get("km", INF)):
			romans = {"id": id, "km": km}
	var better := {}
	if not haven:
		for id in ctx.region.sites:
			var at := ctx.region.site_pos(id)
			var km := pos.distance_to(at)
			if km <= 40.0 and km < float(better.get("km", INF)) and Exploration.knows(state, id) and _in_haven(state, ctx, at):
				better = {"id": id, "km": km}
	var meals := 0   # the valley's healing is paid in food, by the hour and the man
	if fit_hours > 0 and ctx.rules.has("valley") and not War.sworn(state, s.id):
		for w in c.warriors:
			meals += maxi(0, ceili((float(ctx.rules.health.wounded_below) - float(w.health)) / float(ctx.rules.valley.care_heal))) * int(ctx.rules.valley.care_food)
	return {"place": place, "id": s.get("id", ""), "fit_hours": fit_hours, "meals": meals, "share": share,
		"nights": int(ctx.rules.care.host_nights) - int(s.get("guest_nights", 0)),
		"food_days": float(c.food) / maxf(0.1, food_per_day(state, ctx, kind) * (1.0 - share)), "romans": romans, "better": better}


## Adds XP and logs a promotion when the rank changes.
static func gain_xp(state: Dictionary, ctx: SimContext, w: Dictionary, xp: int) -> void:
	var before: String = rank(ctx, w).id
	w.xp = int(w.xp) + xp
	var after: String = rank(ctx, w).id
	if after != before:
		Chronicle.add(state, ctx, "promoted", {"warrior": w.id, "name": w.name, "rank": after})


## A village rest trades time and provisions for care. One meal per patient, no free healing on the road.
static func village_care(state: Dictionary, ctx: SimContext, dt: float) -> void:
	var c: Dictionary = state.company
	var rules: Dictionary = ctx.rules.valley
	var village := settlement_here(state, ctx, Vision.company_pos(state))
	if c.stance != "rest" or (village.get("kind") != "village" and not War.sworn(state, village.get("id", ""))) or village.situation == "burnt" or village.posture in ctx.rules.services.no_service or float(c.food) < float(rules.care_food) or fit_count(state, ctx) == c.warriors.size():
		c.care_hours = 0.0
		return
	c.care_hours = float(c.get("care_hours", 0.0)) + dt
	if c.care_hours < float(rules.care_hours):
		return
	c.care_hours = 0.0
	for w in c.warriors:
		if not is_fit(ctx, w) and float(c.food) >= float(rules.care_food):
			if War.sworn(state, village.id) and Settlements.spare_food(village) >= float(rules.care_food):
				village.food = float(village.food) - float(rules.care_food)   # sworn people nurse the band at their own table
			else:
				c.food -= float(rules.care_food)
			w.health = minf(100, float(w.health) + float(rules.care_heal))
			state.revision += 1

