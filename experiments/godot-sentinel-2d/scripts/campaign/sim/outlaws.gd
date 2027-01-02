class_name Outlaws
extends RefCounted
## R6A: the people of the hills who are neither Rome's nor Viriato's. `state.bands` holds them, each a party with a place, men,
## food, arms and a purpose, moving whether or not anybody sees it:
##   bandit       lives in the woods, steals from villages, carts and travellers, runs from whoever is stronger
##   travellers   people of a village on the road to another, with a little food; they know what they passed
##   merchant     R6B: goes round the villages with a load and a purse (Trade)
##
## Where bandits come from: `state.bands_pool`, men without a home. It starts with a few, and grows only when a village
## burns, a man deserts or a beaten band scatters. A new band is made of men from the pool and of nothing else, and the arms
## it carries are a list, so what was taken from one is gone. Numbers: data/campaign/micro.json `outlaws`.

const KINDS := ["bandit", "travellers", "merchant"]


static func on(state: Dictionary, ctx: SimContext) -> bool:
	return ctx.rules.has("outlaws") and state.has("bands")


static func all(state: Dictionary) -> Array:
	return state.get("bands", [])


static func is_band(p: Dictionary) -> bool:
	return p.get("kind", "") in KINDS


## A new campaign, or an older save opened with this version: the hills already have somebody in them.
static func init(state: Dictionary, ctx: SimContext) -> void:
	if not ctx.rules.has("outlaws") or state.has("bands"):
		return
	var r: Dictionary = ctx.rules.outlaws
	var draw := SimRng.holder(int(state.seed) + int(r.seed))     # its own dice: the rest of the campaign falls as it did
	state["bands"] = []
	state["bands_pool"] = int(r.pool)
	state["bands_next"] = 1
	state["bands_day"] = Clock.day_of(state.hours) + int(r.first_gap)
	state["bands_rng"] = int(draw.rng)
	_form(state, ctx, int(r.first_men))


## The dice of the hills, kept apart from the campaign's.
static func _dice(state: Dictionary) -> Dictionary:
	return {"rng": int(state.bands_rng)}


static func _form(state: Dictionary, ctx: SimContext, men: int) -> Dictionary:
	var r: Dictionary = ctx.rules.outlaws
	men = mini(men, int(state.bands_pool))
	var dice := _dice(state)
	var lair := _lair(state, ctx, dice)
	if men < int(r.least) or lair == Vector2.INF:
		return {}
	state.bands_pool = int(state.bands_pool) - men
	var arms := []
	for i in men:
		arms.append(SimRng.pick(dice, r.arms))
	var p := {"id": "bandits_%d" % int(state.bands_next), "kind": "bandit", "home": [lair.x, lair.y], "men": men, "pos": [lair.x, lair.y], "path": [], "dest": null,
		"active": true, "goal": {"kind": "lair", "until": float(state.hours) + SimRng.int_in(dice, 6, 18)}, "food": float(r.food), "arms": arms, "robbed": [], "truce": 0.0}
	state.bands_next = int(state.bands_next) + 1
	state.bands_rng = int(dice.rng)
	state.bands.append(p)
	return p


## Woods or hills far from the villages, the forts and where the company stands.
static func _lair(state: Dictionary, ctx: SimContext, dice: Dictionary) -> Vector2:
	var best := []
	var cp := Vision.company_pos(state)
	for y in ctx.region.height:
		for x in ctx.region.width:
			var c := Vector2i(x, y)
			if not ctx.region.kind_at(c) in ["forest", "hills", "refuge"]:
				continue
			var at := Vector2(x + 0.5, y + 0.5)
			var near := at.distance_to(cp)
			for id in ctx.region.sites:
				near = minf(near, at.distance_to(ctx.region.site_pos(id)))
			if near >= float(ctx.rules.outlaws.lair_km) and not ctx.region.path(at, ctx.region.site_pos("vau"), "lus").is_empty():
				best.append(at)
	return SimRng.pick(dice, best) if not best.is_empty() else Vector2.INF


static func _speed(ctx: SimContext, p: Dictionary) -> float:
	return float(ctx.rules.outlaws.speed_kmh[p.kind]) * float(ctx.region.terrain_at(Rome.pos_of(p)).speed) * float(ctx.rules.travel.pace)


static func _go(ctx: SimContext, p: Dictionary, to: Vector2, goal: Dictionary) -> void:
	p.goal = goal
	p.path = ctx.region.path(Rome.pos_of(p), to, "lus")
	p.dest = [to.x, to.y]


## One tick of everybody in the hills, after Rome and the war have moved.
static func tick(state: Dictionary, ctx: SimContext, dt: float) -> void:
	if not on(state, ctx):
		return
	for p in state.bands:
		if not p.active:
			continue
		if p.kind == "bandit":
			_bandit(state, ctx, p, dt)
		elif p.kind == "merchant":
			Trade.merchant(state, ctx, p, dt)
		else:
			_travellers(state, ctx, p, dt)


static func _bandit(state: Dictionary, ctx: SimContext, p: Dictionary, dt: float) -> void:
	var r: Dictionary = ctx.rules.outlaws
	var h := float(state.hours)
	var here := Rome.pos_of(p)
	var g: Dictionary = p.goal
	# Nobody runs all day: whoever keeps after them for some hours comes up with them.
	p["winded"] = maxf(0.0, float(p.get("winded", 0.0)) + (dt if g.kind == "flee" and not p.path.is_empty() else -dt * 0.5))
	Rome.walk(ctx, p, dt, _speed(ctx, p) * (1.0 if float(p.winded) < float(r.run_hours) else float(r.winded_pace)))
	if g.kind == "flee":
		if p.path.is_empty() or h >= float(g.until):
			p.goal = {"kind": "lair", "until": h + 12.0} if p.path.is_empty() else {"kind": "home"}
		return
	# Whoever is stronger and near enough to see is somebody to get away from.
	var fear := _threat(state, ctx, p)
	if fear != Vector2.INF:
		_flee(ctx, p, fear, h + 6.0)
		return
	var cp := Vision.company_pos(state)
	var sees := here.distance_to(cp) <= float(r.sight_km) and Vision.sees_company(state, ctx, here, float(r.sight_km))
	if sees and _dares(state, ctx, p):
		if g.kind != "pursue" or int(state.ticks) % 4 == 0:
			_go(ctx, p, cp, {"kind": "pursue"})
		return
	if g.kind == "pursue":
		_go(ctx, p, _home(p), {"kind": "home"})
		return
	if _rob_road(state, ctx, p):
		return
	if g.kind == "steal" and p.path.is_empty():
		_steal(state, ctx, p, str(g.village))
		return
	if g.kind == "home" and p.path.is_empty():
		p.goal = {"kind": "lair", "until": h + float(r.lair_hours)}
		return
	if g.kind == "watch" and p.path.is_empty():
		p.goal = {"kind": "lurk", "until": h + float(r.watch_hours)}
		return
	if g.kind in ["lair", "lurk"] and h >= float(g.until):
		_next(state, ctx, p)


static func _home(p: Dictionary) -> Vector2:
	return Vector2(p.home[0], p.home[1])


## What they do next: steal when the food is short, watch a road when it is not, and go home between the two.
static func _next(state: Dictionary, ctx: SimContext, p: Dictionary) -> void:
	var r: Dictionary = ctx.rules.outlaws
	if p.goal.kind == "lurk":
		_go(ctx, p, _home(p), {"kind": "home"})
		return
	if float(p.food) < _eat(ctx, p) * float(r.hungry_days):
		var best := {}
		for s in state.settlements:
			if float(p.get("warned", 0.0)) > float(state.hours):
				break
			if s.situation == "burnt" or not Garrison.guards(state, s.id).is_empty() or s.raid != null or Settlements.spare_food(s) < 2.0 \
					or float(state.get("bands_stole", {}).get(s.id, -999.0)) + 24.0 * float(r.steal_gap_days) > float(state.hours):
				continue
			var d := ctx.region.site_pos(s.id).distance_to(_home(p))
			if best.is_empty() or d < float(best.d):
				best = {"id": s.id, "d": d}
		if not best.is_empty():
			_go(ctx, p, ctx.region.site_pos(best.id), {"kind": "steal", "village": best.id})
			return
	var dice := _dice(state)
	var spots := []
	for y in ctx.region.height:
		for x in ctx.region.width:
			var c := Vector2i(x, y)
			var at := Vector2(x + 0.5, y + 0.5)
			if float(ctx.region.terrain[ctx.region.kind_at(c)].cover) >= 0.2 and ctx.region.near_road(at, 1.6) and at.distance_to(_home(p)) <= float(r.roam_km):
				spots.append(at)
	if spots.is_empty():
		p.goal = {"kind": "lair", "until": float(state.hours) + 24.0}
		return
	var to: Vector2 = SimRng.pick(dice, spots)
	state.bands_rng = int(dice.rng)
	_go(ctx, p, to, {"kind": "watch"})


static func _eat(ctx: SimContext, p: Dictionary) -> float:
	return int(p.men) / float(ctx.campaign.men_per_food)


## The nearest party they can see and could not beat: Romans under arms, or the company when it is the stronger.
static func _threat(state: Dictionary, ctx: SimContext, p: Dictionary) -> Vector2:
	var r: Dictionary = ctx.rules.outlaws
	var here := Rome.pos_of(p)
	var near := float(r.sight_km) * (0.6 if Clock.is_night(ctx, float(state.hours)) else 1.0)
	var out := Vector2.INF
	for x in state.romans:
		if x.active and int(x.men) * float(r.roman_worth) > int(p.men) and Rome.pos_of(x).distance_to(here) < near and not (x.kind == "convoy" and x.goal.kind != "travel"):
			near = Rome.pos_of(x).distance_to(here)
			out = Rome.pos_of(x)
	var cp := Vision.company_pos(state)
	if cp.distance_to(here) < near and float(p.truce) <= float(state.hours) and strength(state, ctx) > int(p.men) * float(r.fear) and Vision.sees_company(state, ctx, here, float(r.sight_km)):
		out = cp
	return out


static func _flee(ctx: SimContext, p: Dictionary, from: Vector2, until: float) -> void:
	var here := Rome.pos_of(p)
	var best := -INF
	var to := _home(p)
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			var c := Region.cell_of(here) + Vector2i(dx, dy)
			if ctx.region.passable(c):
				var at := Vector2(c) + Vector2(0.5, 0.5)
				var score := at.distance_to(from) * 2.0 + float(ctx.region.terrain[ctx.region.kind_at(c)].cover) * 3.0 - at.distance_to(here) * 0.5
				if score > best:
					best = score
					to = at
	_go(ctx, p, to, {"kind": "flee", "until": until})


## The company as bandits count it: men on their feet and not away.
static func strength(state: Dictionary, ctx: SimContext) -> int:
	var out := Hunting.away(state)
	return state.company.warriors.filter(func(w): return Company.is_fit(ctx, w) and not out.has(w.id)).size() + Warbands.marching_with(state, ctx)


## They go for the company only when it is plainly the weaker, not under a truce, and not beside a village.
static func _dares(state: Dictionary, ctx: SimContext, p: Dictionary) -> bool:
	return float(p.truce) <= float(state.hours) and float(state.encounter.cooldowns.get(p.id, -1.0)) <= float(state.hours) \
		and int(p.men) >= strength(state, ctx) * float(ctx.rules.outlaws.dare) and Company.settlement_here(state, ctx, Vision.company_pos(state)).is_empty()


## A cart with too few men round it, or people on the road: they take what there is, once.
static func _rob_road(state: Dictionary, ctx: SimContext, p: Dictionary) -> bool:
	var here := Rome.pos_of(p)
	if Warbands.covers(state, ctx, here, int(p.men)):     # R9-A: not under the eyes of armed men
		return false
	for b in state.bands:
		if b.active and b.kind == "merchant" and b.goal.kind != "stay" and Rome.pos_of(b).distance_to(here) <= 1.0:     # R6B: not among the houses
			Trade.robbed(state, ctx, p, b)
			_go(ctx, p, _home(p), {"kind": "home"})
			return true
		if b.active and b.kind == "travellers" and Rome.pos_of(b).distance_to(here) <= 1.0:
			p.food = float(p.food) + float(b.food)
			b.food = 0.0
			b.active = false
			var s := Settlements.by_id(state, b.from)
			if not p.robbed.has(b.from):
				p.robbed.append(b.from)
			if not s.is_empty():
				Settlements.shift(state, ctx, s, 0.0, 4.0, "bandits")
			Chronicle.add(state, ctx, "travellers_robbed", {"id": b.from, "by": p.id})
			_go(ctx, p, _home(p), {"kind": "home"})
			return true
	for x in state.romans:
		if x.active and x.kind == "convoy" and x.goal.kind == "travel" and Vision._loaded(x) and not x.cargo.get("robbed", false) \
				and Rome.pos_of(x).distance_to(here) <= 1.0 and int(p.men) >= int(x.men) * float(ctx.rules.outlaws.roman_worth):
			var food := minf(floorf(float(x.cargo.food) * 0.5), _eat(ctx, p) * 8.0)
			x.cargo.food = float(x.cargo.food) - food
			x.cargo["robbed"] = true
			x.men = maxi(1, int(x.men) - 1)
			p.food = float(p.food) + food
			lose(state, p, 2)
			if state.intel.known.get(p.id, {}).get("h", -99.0) == state.hours or state.intel.known.get(x.id, {}).get("h", -99.0) == state.hours:
				Chronicle.add(state, ctx, "convoy_robbed_by", {"by": p.id, "food": int(food)})
			_go(ctx, p, _home(p), {"kind": "home"})
			return true
	return false


static func _steal(state: Dictionary, ctx: SimContext, p: Dictionary, id: String) -> void:
	var s := Settlements.by_id(state, id)
	_go(ctx, p, _home(p), {"kind": "home"})
	if s.is_empty() or not Garrison.guards(state, id).is_empty() or not Warbands.guarding(state, ctx, id).is_empty():
		return
	var food := minf(floorf(Settlements.spare_food(s)), ceilf(_eat(ctx, p) * float(ctx.rules.outlaws.steal_days)))
	if food < 1.0:
		return
	s.food = float(s.food) - food
	p.food = float(p.food) + food
	if not state.has("bands_stole"):
		state["bands_stole"] = {}
	state.bands_stole[id] = state.hours
	if not p.robbed.has(id):
		p.robbed.append(id)
	Settlements.shift(state, ctx, s, 0.0, 5.0, "bandits")
	Chronicle.add(state, ctx, "bandits_stole", {"id": id, "food": int(food)})
	if not s.posture in ctx.rules.services.no_service:     # whoever was robbed says which way they went
		Exploration._tell_party(state, p, "rumour")


## Men lost to a band: their arms go with them.
static func lose(state: Dictionary, p: Dictionary, n: int) -> void:
	n = mini(n, int(p.men))
	p.men = int(p.men) - n
	while p.arms.size() > int(p.men):
		p.arms.pop_back()


static func _travellers(state: Dictionary, ctx: SimContext, p: Dictionary, dt: float) -> void:
	if not Rome.walk(ctx, p, dt, _speed(ctx, p)):
		return
	p.active = false
	var s := Settlements.by_id(state, p.to)
	if not s.is_empty():
		s.food = float(s.food) + float(p.food)     # what they carried is eaten where they arrive
		p.food = 0.0
		if p.get("helped", false):
			Settlements.shift(state, ctx, s, 3.0, -2.0, "travellers")
			Chronicle.add(state, ctx, "travellers_arrived", {"id": p.to})


## Midnight: they eat, the hungry leave, broken bands scatter, the homeless gather, and now and then a family takes the road.
static func day(state: Dictionary, ctx: SimContext) -> void:
	if not on(state, ctx):
		return
	var r: Dictionary = ctx.rules.outlaws
	var d := Clock.day_of(state.hours)
	for s in state.settlements:     # whoever is burnt out of a village and has nowhere to go
		if s.situation == "burnt" and not state.get("bands_burnt", []).has(s.id):
			state["bands_burnt"] = state.get("bands_burnt", []) + [s.id]
			state.bands_pool = int(state.bands_pool) + int(r.burnt_men)
	for p in state.bands:
		if not p.active or p.kind != "bandit":
			continue
		var need := _eat(ctx, p)
		if float(p.food) < need:
			lose(state, p, 1)
			state.bands_pool = int(state.bands_pool) + 1
		p.food = maxf(0.0, float(p.food) - need)
		if int(p.men) < int(r.least):
			scatter(state, p)
	state.bands = state.bands.filter(func(p): return p.active or state.encounter.pending != null and state.encounter.pending.sides[1].source.id == p.id)
	var bandits: int = state.bands.filter(func(p): return p.kind == "bandit").size()
	if bandits < int(r.most) and d >= int(state.bands_day) and int(state.bands_pool) >= int(r.gather):
		var p := _form(state, ctx, int(r.gather_men))
		if not p.is_empty():
			state.bands_day = d + int(r.gap_days)
	if not state.bands.any(func(p): return p.kind == "travellers") and d % int(r.travel_days) == 0:
		_set_out(state, ctx, d)


static func scatter(state: Dictionary, p: Dictionary) -> void:
	state.bands_pool = int(state.bands_pool) + int(p.men)
	p.men = 0
	p.arms = []
	p.active = false


static func _set_out(state: Dictionary, ctx: SimContext, d: int) -> void:
	var homes: Array = state.settlements.filter(func(s): return s.situation == "free" and s.raid == null and Settlements.spare_food(s) >= 3.0)
	if homes.is_empty():
		return
	var dice := _dice(state)
	var from: Dictionary = SimRng.pick(dice, homes)
	var to: Dictionary = SimRng.pick(dice, state.settlements.filter(func(s): return s.id != from.id and s.situation != "burnt"))
	var men := SimRng.int_in(dice, 5, 8)
	state.bands_rng = int(dice.rng)
	if to == null or to.is_empty():
		return
	from.food = float(from.food) - 3.0
	var at := ctx.region.site_pos(from.id)
	var p := {"id": "travellers_%d" % d, "kind": "travellers", "home": [at.x, at.y], "from": from.id, "to": to.id, "men": men, "pos": [at.x, at.y], "path": [], "dest": null,
		"active": true, "goal": {}, "food": 3.0, "arms": [], "robbed": [], "truce": 0.0}
	_go(ctx, p, ctx.region.site_pos(to.id), {"kind": "road"})
	state.bands.append(p)


# --- the company and the hills --------------------------------------------------------------------------------------

const ROLE_OF_ARM := {"falcata": "espadeiro", "lanca": "lanceiro", "azagaia": "lanceiro", "funda": "fundeiro"}


## The band as an encounter request divides it: by what each man has in his hands.
static func groups(_ctx: SimContext, p: Dictionary) -> Array:
	var n := {}
	for i in int(p.men):
		var role: String = ROLE_OF_ARM.get(p.arms[i] if i < p.arms.size() else "lanca", "lanceiro")
		n[role] = int(n.get(role, 0)) + 1
	var out := []
	for role in ["espadeiro", "lanceiro", "fundeiro"]:
		if n.has(role):
			out.append({"id": "b%d" % (out.size() + 1), "role": role, "men": n[role]})
	return out


## After a fight (Encounters.apply; p.men is already what is left of them). What was picked up came out of their own list of
## arms; a band beaten off its ground leaves its food there, and too few to go on scatter into the hills.
static func fought(state: Dictionary, ctx: SimContext, result: Dictionary, p: Dictionary, won: bool, held_field: bool, cons: Array) -> void:
	for l in result.loot:
		p.arms.erase(l.kind)
	while p.arms.size() > int(p.men):
		p.arms.pop_back()
	if held_field and float(p.food) >= 1.0:
		var food := floorf(float(p.food))
		p.food = float(p.food) - food
		state.company.food = float(state.company.food) + food
		cons.append({"code": "band_food", "food": food})
	if held_field and int(p.get("silver", 0)) > 0:
		state.company.silver = int(state.company.silver) + int(p.silver)
		p.silver = 0
	if held_field and p.has("goods"):     # R6B: a merchant's load, on its way back to somebody who will use it
		for good in p.goods:
			if ctx.rules.materials.has(good):
				Company.stow(state, good, int(p.goods[good]))
			else:
				for i in int(p.goods[good]):
					Company.add_item(state, good)
		cons.append({"code": "band_goods", "goods": p.goods})
		p.erase("goods")
	if not won:
		return
	for id in p.robbed:
		var s := Settlements.by_id(state, id)
		if not s.is_empty() and s.situation != "burnt":
			Settlements.shift(state, ctx, s, float(ctx.rules.outlaws.trust), -4.0, "bandits_beaten")
			cons.append({"code": "band_avenged", "id": id})
			Resistance.avenged(state, ctx, id, p.id)
	p.robbed = []
	if int(p.men) < int(ctx.rules.outlaws.least):
		scatter(state, p)
		cons.append({"code": "party_destroyed", "id": p.id})
		Chronicle.add(state, ctx, "band_broken", {"id": p.id})


## Contact is broken: they make off, home by the far side of wherever the company stands.
static func run(state: Dictionary, ctx: SimContext, p: Dictionary) -> void:
	_flee(ctx, p, Vision.company_pos(state), float(state.hours) + 8.0)


## What can be said to the band that stands in front of us instead of fighting: {pay, silver, warn, join}, each {why, ...}.
static func terms(state: Dictionary, ctx: SimContext, p: Dictionary) -> Dictionary:
	var r: Dictionary = ctx.rules.outlaws
	var men := int(p.men)
	var us := strength(state, ctx)
	var food := ceili(men * float(r.pay_food))
	var silver := ceili(men * float(r.pay_silver))
	var take := mini(int(r.join_most), men)
	return {
		"pay": {"why": "" if float(state.company.food) >= food else "no_food", "n": food},
		"silver": {"why": "" if int(state.company.silver) >= silver else "no_silver", "n": silver},
		"warn": {"why": "" if us >= men * float(r.warn_ratio) else "not_afraid", "n": ceili(men * float(r.warn_ratio))},
		"join": {"why": "little_fame" if float(state.company.fame) < float(r.join_fame) else ("not_afraid" if us < men else ""), "n": take, "fame": int(r.join_fame)},
	}


## One of `terms`, once, in the place of the fight. The encounter closes without blood.
static func settle(state: Dictionary, ctx: SimContext, how: String) -> Dictionary:
	var req: Variant = state.encounter.pending
	if req == null:
		return {"ok": false, "why": "no_pending"}
	var p := Rome.party(state, req.sides[1].source.id)
	if p.get("kind", "") != "bandit":
		return {"ok": false, "why": "unknown"}
	var t := terms(state, ctx, p)
	if not t.has(how):
		return {"ok": false, "why": "unknown"}
	if t[how].why != "":
		return {"ok": false, "why": t[how].why}
	var r: Dictionary = ctx.rules.outlaws
	var c: Dictionary = state.company
	var n := int(t[how].n)
	var cons := []
	match how:
		"pay":
			c.food = float(c.food) - n
			p.food = float(p.food) + n
			p.truce = float(state.hours) + 24.0 * float(r.truce_days)
		"silver":
			c.silver = int(c.silver) - n
			p["silver"] = int(p.get("silver", 0)) + n
			p.truce = float(state.hours) + 24.0 * float(r.truce_days)
		"warn":     # they leave the villages alone for a while, and the company too
			p["warned"] = float(state.hours) + 24.0 * float(r.warn_days)
			p.truce = p.warned
			for id in p.robbed:
				Resistance.avenged(state, ctx, id, p.id)
		"join":
			for id in p.robbed:     # whoever they stole from sees them at Viriato's side
				var s := Settlements.by_id(state, id)
				if not s.is_empty():
					Settlements.shift(state, ctx, s, float(r.join_trust), 0.0, "took_bandits")
					Resistance.avenged(state, ctx, id, p.id)
			for i in n:
				var kind: String = p.arms.pop_front()
				var w := Company.make_warrior(state, ctx, Commands.ARCH_OF_WEAPON[kind], "hills", "", false)
				w.equipment.weapon = Company.add_item(state, kind).id
				w.loyalty = float(r.join_loyalty)
				cons.append({"code": "band_joined", "id": w.id, "name": w.name})
			p.men = int(p.men) - n
			p.truce = float(state.hours) + 24.0 * float(r.truce_days)
			if int(p.men) < int(r.least):
				scatter(state, p)
	Chronicle.add(state, ctx, "band_" + how, {"id": p.id, "n": n})
	Encounters._close(state, ctx, req, {"outcome": "settled", "provider": null, "consequences": cons})
	return {"ok": true, "why": "", "n": n}


## Travellers of this land close enough to speak to and not yet spoken to, or {}.
static func beside(state: Dictionary, _ctx: SimContext) -> Dictionary:
	for p in all(state):
		if p.active and p.kind == "travellers" and not p.get("met", false) and Rome.pos_of(p).distance_to(Vision.company_pos(state)) <= 1.2:
			return p
	return {}


## Speaking to travellers, once: they say what is on the roads, or are given bread for the way, which their people hear of.
static func greet(state: Dictionary, ctx: SimContext, how: String) -> Dictionary:
	var p := beside(state, ctx)
	if p.is_empty():
		return {"ok": false, "why": "nobody"}
	if how == "give":
		if float(state.company.food) < 2.0:
			return {"ok": false, "why": "no_food"}
		state.company.food = float(state.company.food) - 2.0
		p.food = float(p.food) + 2.0
		p["helped"] = true
	elif how != "ask":
		return {"ok": false, "why": "unknown"}
	p["met"] = true
	var told := {}
	var here := Rome.pos_of(p)
	for x in state.romans + state.bands:
		if not x.active or x.id == p.id or x.kind == "travellers" or float(state.intel.known.get(x.id, {}).get("h", -99.0)) == float(state.hours):
			continue
		var d := Rome.pos_of(x).distance_to(here)
		if d <= float(ctx.rules.outlaws.told_km) and (told.is_empty() or d < float(told.d)):
			told = {"id": x.id, "d": d}
	if not told.is_empty():
		Exploration._tell_party(state, Rome.party(state, told.id), "rumour")
	Chronicle.add(state, ctx, "travellers_told" if not told.is_empty() else "travellers_nothing", {"id": told.id, "from": p.from} if not told.is_empty() else {"from": p.from})
	state.revision = int(state.revision) + 1
	return {"ok": true, "why": "", "told": told.get("id", ""), "from": p.from}
