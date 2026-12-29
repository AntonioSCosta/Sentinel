class_name Trade
extends RefCounted
## R6B: buying and selling, with villages and with the merchants who go round the valley. There is one silver and one set of
## stores: the company's `food`, `silver`, `items` and `materials`; a village's `food`, `silver` and `goods`; a merchant's the
## same. A good is "food", a material (world_rules `materials`) or a kind of item (world_rules `items`), always by its id.
##
## Where goods come from, and nowhere else (data/campaign/micro.json `market`):
##   a village makes what its trade makes, up to `par`, while it is at peace and fed; what it has beyond that it uses up
##   a merchant comes into the valley with a fixed load and purse, goes round the villages, and leaves; days later he is back
##   a village earns its purse back slowly, and faster when somebody buys from it
## Opening the window makes nothing. Whatever is bought costs more, anywhere, than it can be sold for, anywhere (test_trade.gd).

const FOOD := "food"


static func on(state: Dictionary, ctx: SimContext) -> bool:
	return ctx.rules.has("market") and state.has("market")


## A new campaign, or a save from before there was a market: every village has what it usually has.
static func init(state: Dictionary, ctx: SimContext) -> void:
	if not ctx.rules.has("market") or state.has("market"):
		return
	var r: Dictionary = ctx.rules.market
	state["market"] = {"back": {}}
	for who in r.merchants:
		state.market.back[who] = Clock.day_of(state.hours) + int(r.merchants[who].first)
	for s in state.settlements:
		var v: Dictionary = r.villages.get(s.id, {})
		s["goods"] = {}
		s["silver"] = int(v.get("purse", 0)) if s.situation != "burnt" else 0
		if s.situation != "burnt":
			for good in v.get("makes", {}):
				s.goods[good] = int(v.makes[good].par)


# --- who can be dealt with --------------------------------------------------------------------------------------------

## The villages and merchants within reach of the company, the village first.
static func partners(state: Dictionary, ctx: SimContext) -> Array:
	var out := []
	if not on(state, ctx):
		return out
	var s := Company.settlement_here(state, ctx, Vision.company_pos(state))
	if not s.is_empty() and s.situation != "burnt":
		out.append(s.id)
	for p in Outlaws.all(state):
		if p.active and p.kind == "merchant" and Rome.pos_of(p).distance_to(Vision.company_pos(state)) <= 1.2:
			out.append(p.id)
	return out


## The village or merchant called `who` when he is within reach, else {}.
static func partner(state: Dictionary, ctx: SimContext, who: String) -> Dictionary:
	if not who in partners(state, ctx):
		return {}
	var s := Settlements.by_id(state, who)
	return s if not s.is_empty() else Rome.party(state, who)


static func _village(d: Dictionary) -> bool:
	return d.has("posture")


## Why nothing can be bought or sold there now ("" when it can).
static func shut(state: Dictionary, ctx: SimContext, who: String) -> String:
	var d := partner(state, ctx, who)
	if d.is_empty():
		return "not_here"
	if not _village(d):
		return ""
	if d.raid != null and d.raid.get("state", "") == "underway":
		return "raided"
	return "refuses" if not ctx.rules.trade.price.has(d.posture) else ""


# --- goods ------------------------------------------------------------------------------------------------------------

## Every good there is, in the order it is shown.
static func goods(ctx: SimContext) -> Array:
	return [FOOD] + ctx.rules.materials.keys().filter(func(k): return k != "about") + ctx.rules.items.keys()


## "food" | "material" | "weapon" | "shield" | "armor"
static func category(ctx: SimContext, good: String) -> String:
	return FOOD if good == FOOD else ("material" if ctx.rules.materials.has(good) else str(ctx.rules.items[good].slot))


static func value(ctx: SimContext, good: String) -> float:
	return float(ctx.rules.trade.food_value) if good == FOOD else float((ctx.rules.materials if ctx.rules.materials.has(good) else ctx.rules.items)[good].value)


## What one of it weighs on the march, in rations.
static func weight(ctx: SimContext, good: String) -> float:
	return 1.0 if good == FOOD else (float(ctx.rules.materials[good].load) if ctx.rules.materials.has(good) else float(ctx.rules.travel.item_load))


## How many they would part with.
static func stock(d: Dictionary, good: String) -> int:
	if good != FOOD:
		return int(d.goods.get(good, 0))
	return floori(Settlements.spare_food(d) if _village(d) else float(d.food))


## How many of ours can be sold: whole rations, materials, and arms nobody is carrying.
static func ours(state: Dictionary, ctx: SimContext, good: String) -> int:
	var c: Dictionary = state.company
	if good == FOOD:
		return floori(float(c.food))
	if ctx.rules.materials.has(good):
		return int(c.get("materials", {}).get(good, 0))
	return Company.spare_items(state, ctx).filter(func(it): return it.kind == good).size()


static func _par(ctx: SimContext, d: Dictionary, good: String) -> int:
	var v: Dictionary = ctx.rules.market.villages.get(d.id, {})
	return int(v.get("makes", {}).get(good, {}).get("par", v.get("wants", {}).get(good, 0)))


## How many of ours they have a use for: nobody hoards.
static func wants(ctx: SimContext, d: Dictionary, good: String) -> int:
	var r: Dictionary = ctx.rules.market
	if good == FOOD:
		return int(r.food_room) if _village(d) else maxi(0, int(r.merchant_room) - roundi(float(d.food)))
	if _village(d):
		return maxi(0, _par(ctx, d, good) + int(r.room) - stock(d, good))
	return maxi(0, int(r.merchant_room) - d.goods.values().reduce(func(n, x): return n + int(x), 0))


## "scarce" | "usual" | "plenty": what they have against what they usually have. It is all that moves a price.
static func supply(ctx: SimContext, d: Dictionary, good: String) -> String:
	if not _village(d) or good == FOOD or _par(ctx, d, good) == 0:
		return "usual"
	var n := float(stock(d, good)) / _par(ctx, d, good)
	return "plenty" if n >= 1.0 else ("scarce" if n <= 0.34 else "usual")


## Silver for one of theirs; below 0 when they will not deal.
static func buy_price(state: Dictionary, ctx: SimContext, d: Dictionary, good: String) -> float:
	var r: Dictionary = ctx.rules.market
	var bargain := float(ctx.rules.traits.negociante.price_mult) if Company.has_trait(ctx, state.company, "negociante") else 1.0
	if not _village(d):
		return value(ctx, good) * float(r.merchant_food if good == FOOD else r.merchant_markup) * bargain
	if good == FOOD:
		return Settlements.food_price(ctx, d, state.company)
	if not r.posture.has(d.posture) or d.situation == "burnt":
		return -1.0
	return value(ctx, good) * float(ctx.rules.services.smith_markup) * float(r.posture[d.posture]) * float(r.supply[supply(ctx, d, good)]) * bargain


## Silver for one of ours.
static func sell_price(ctx: SimContext, d: Dictionary, good: String) -> float:
	var r: Dictionary = ctx.rules.market
	if good == FOOD:
		return float(r.food_paid)
	return value(ctx, good) * float(r.material_paid if ctx.rules.materials.has(good) else (ctx.rules.trade.sell_item_factor if _village(d) else r.merchant_pays))


# --- a deal -----------------------------------------------------------------------------------------------------------

## What a deal would do. `lines`: good -> how many we take (above 0) or hand over (below 0). Changes nothing.
## {ok, why, good (the line at fault), cost, gain, silver (ours, after), load, cap, pace (after)}
static func quote(state: Dictionary, ctx: SimContext, who: String, lines: Dictionary) -> Dictionary:
	var c: Dictionary = state.company
	var out := {"ok": false, "why": shut(state, ctx, who), "good": "", "cost": 0, "gain": 0, "silver": int(c.silver), "load": Company.carried(state, ctx), "cap": Company.capacity(state, ctx), "pace": Company.load_factor(state, ctx)}
	if out.why != "":
		return out
	var d := partner(state, ctx, who)
	var known := goods(ctx)
	var cost := 0.0
	var gain := 0.0
	var weighs := 0.0
	for good in lines:
		var n: int = lines[good] if lines[good] is int else 0
		out.good = str(good)
		if not good in known or not lines[good] is int:
			out.why = "unknown"
			return out
		if n > stock(d, good):
			out.why = "no_stock"
			return out
		if -n > ours(state, ctx, good):
			out.why = "not_spare"
			return out
		if -n > wants(ctx, d, good):
			out.why = "enough"
			return out
		cost += maxi(n, 0) * buy_price(state, ctx, d, good)
		gain += maxi(-n, 0) * sell_price(ctx, d, good)
		weighs += n * weight(ctx, good)
	out.good = ""
	out.cost = ceili(cost - 0.0001)
	out.gain = floori(gain + 0.0001)
	out.silver = int(c.silver) - int(out.cost) + int(out.gain)
	out.load = float(out.load) + weighs
	out.pace = Company.pace_of(ctx, out.load, out.cap)
	if lines.values().all(func(n): return n == 0):
		out.why = "nothing"
	elif int(out.silver) < 0:
		out.why = "no_silver"
	elif int(d.silver) + int(out.cost) - int(out.gain) < 0:
		out.why = "they_no_silver"
	elif weighs > 0.0 and float(out.load) > float(out.cap) * float(ctx.rules.travel.carry_most):
		out.why = "too_heavy"
	out.ok = out.why == ""
	return out


## The whole deal at once, or none of it.
static func deal(state: Dictionary, ctx: SimContext, who: String, lines: Dictionary) -> Dictionary:
	var q := quote(state, ctx, who, lines)
	if not q.ok:
		return q
	var c: Dictionary = state.company
	var d := partner(state, ctx, who)
	c.silver = int(q.silver)
	d.silver = int(d.silver) + int(q.cost) - int(q.gain)
	q["items"] = []
	for good in lines:
		var n: int = lines[good]
		if good == FOOD:
			c.food = float(c.food) + n
			d.food = float(d.food) - n
			continue
		if n == 0:
			continue
		d.goods[good] = stock(d, good) - n
		if ctx.rules.materials.has(good):
			Company.stow(state, good, n)
			continue
		for i in n:
			q.items.append(Company.add_item(state, good).id)
		for it in Company.spare_items(state, ctx).filter(func(x): return x.kind == good).slice(0, maxi(0, -n)):
			c.items.erase(it)
	if _village(d) and int(q.cost) > 0:
		d.helped_day = Clock.day_of(state.hours)
	return q


# --- the villages' stores ---------------------------------------------------------------------------------------------

## Midnight: villages make and use, and merchants whose day has come take the road in.
static func day(state: Dictionary, ctx: SimContext) -> void:
	if not on(state, ctx):
		return
	var r: Dictionary = ctx.rules.market
	var d := Clock.day_of(state.hours)
	for s in state.settlements:
		if s.situation == "burnt":
			s.goods = {}
			s.silver = 0
			continue
		var v: Dictionary = r.villages.get(s.id, {})
		var makes: Dictionary = v.get("makes", {})
		if not s.has("made"):
			s["made"] = {}
		for good in s.goods.keys():
			if int(s.goods[good]) > _par(ctx, s, good) and d % int(r.use_days) == 0:
				s.goods[good] = int(s.goods[good]) - 1
		if s.situation == "punished" or s.hungry or s.raid != null:
			continue     # nobody cuts wood or works the forge
		for good in makes:
			if int(s.goods.get(good, 0)) >= int(makes[good].par):
				continue
			s.made[good] = float(s.made.get(good, 0.0)) + 1.0 / float(makes[good].days)
			while float(s.made[good]) >= 0.999:
				s.made[good] = float(s.made[good]) - 1.0
				s.goods[good] = mini(int(makes[good].par), int(s.goods.get(good, 0)) + 1)
		if int(s.silver) < int(v.get("purse", 0)) and d % int(r.earn_days) == 0:
			s.silver = int(s.silver) + 1
	for who in r.merchants:
		if state.market.back.get(who) != null and d >= int(state.market.back[who]):
			_arrive(state, ctx, who)


## Soldiers in a village take or break part of what lies about in it. `part`: how much of the raid they carried through.
static func raided(state: Dictionary, ctx: SimContext, s: Dictionary, kind: String, part: float) -> void:
	if not on(state, ctx):
		return
	var left := 1.0 - part * float(ctx.rules.market.raid_loss[kind])
	for good in s.goods:
		s.goods[good] = floori(int(s.goods[good]) * left + 0.001)
	s.silver = floori(int(s.silver) * left + 0.001)


# --- the merchants ----------------------------------------------------------------------------------------------------

static func _gate(ctx: SimContext) -> Vector2:
	return Vector2(ctx.rules.market.gate[0], ctx.rules.market.gate[1])


## Into the valley with what he always brings.
static func _arrive(state: Dictionary, ctx: SimContext, who: String) -> void:
	var m: Dictionary = ctx.rules.market.merchants[who]
	var at := _gate(ctx)
	var p := {"id": "merchant_" + who, "kind": "merchant", "home": [at.x, at.y], "men": int(m.men), "pos": [at.x, at.y], "path": [], "dest": null,
		"active": true, "goal": {"kind": "stay", "until": float(state.hours) + 7.0}, "food": float(m.food), "silver": int(m.silver), "goods": {}, "arms": [], "robbed": [], "truce": 0.0, "seen": []}
	for good in m.goods:
		p.goods[good] = int(m.goods[good])
	state.market.back[who] = null
	state.bands = state.bands.filter(func(x): return x.id != p.id)
	state.bands.append(p)


## Out of the valley: he will be back with a new load, whether he sold this one or lost it.
static func _gone(state: Dictionary, ctx: SimContext, p: Dictionary) -> void:
	p.active = false
	var who := str(p.id).trim_prefix("merchant_")
	state.market.back[who] = Clock.day_of(state.hours) + int(ctx.rules.market.merchants[who].away)


static func merchant(state: Dictionary, ctx: SimContext, p: Dictionary, dt: float) -> void:
	var r: Dictionary = ctx.rules.market
	var h := float(state.hours)
	var there := Rome.walk(ctx, p, dt, Outlaws._speed(ctx, p))
	var g: Dictionary = p.goal
	if g.kind == "stay":
		if h >= float(g.until):
			_onward(state, ctx, p)
		return
	if there:
		if g.kind == "leave":
			_gone(state, ctx, p)
			return
		var s := Settlements.by_id(state, g.village)
		if s.situation != "burnt" and s.raid == null and not p.seen.has(s.id):
			p.seen.append(s.id)
			barter(state, ctx, p, s)
		p.goal = {"kind": "stay", "until": h + float(r.stay_hours)}
		return
	for x in state.romans:     # soldiers out for a village's grain do not ask whose cart it is on
		if x.active and x.goal.kind in ["raid", "march"] and float(p.food) > 0.0 and Rome.pos_of(x).distance_to(Rome.pos_of(p)) <= 1.0:
			Chronicle.add(state, ctx, "merchant_stripped", {"id": p.id, "by": x.id, "food": floori(float(p.food))})
			p.food = 0.0
	if g.kind != "run" and danger(state, ctx, Rome.pos_of(p), float(r.sight_km)):     # back among houses, whichever are nearest
		var best := {}
		for s in state.settlements:
			var d := ctx.region.site_pos(s.id).distance_to(Rome.pos_of(p))
			if s.situation != "burnt" and s.raid == null and (best.is_empty() or d < float(best.d)):
				best = {"id": s.id, "d": d}
		if not best.is_empty():
			Outlaws._go(ctx, p, ctx.region.site_pos(best.id), {"kind": "run", "village": best.id})


## Bandits, or soldiers on their way to a raid, near `at`.
static func danger(state: Dictionary, _ctx: SimContext, at: Vector2, km: float) -> bool:
	return state.bands.any(func(x): return x.active and x.kind == "bandit" and Rome.pos_of(x).distance_to(at) <= km) \
		or state.romans.any(func(x): return x.active and x.goal.kind in ["raid", "march"] and Rome.pos_of(x).distance_to(at) <= km)


## The next village he has not been to and can reach without walking into trouble; then the way out. With none of them safe
## he stays where he is some hours more.
static func _onward(state: Dictionary, ctx: SimContext, p: Dictionary) -> void:
	var r: Dictionary = ctx.rules.market
	var here := Rome.pos_of(p)
	var ways := []
	for s in state.settlements:
		if not p.seen.has(s.id) and s.situation != "burnt" and s.raid == null:
			ways.append({"to": ctx.region.site_pos(s.id), "goal": {"kind": "road", "village": s.id}})
	ways.sort_custom(func(a, b): return a.goal.village < b.goal.village if here.distance_to(a.to) == here.distance_to(b.to) else here.distance_to(a.to) < here.distance_to(b.to))
	if ways.is_empty():
		ways.append({"to": _gate(ctx), "goal": {"kind": "leave"}})
	for w in ways:
		var path: Array = ctx.region.path(here, w.to, "lus")
		if not path.any(func(xy): return danger(state, ctx, Vector2(xy[0], xy[1]), float(r.keep_km))):
			Outlaws._go(ctx, p, w.to, w.goal)
			return
	p.goal = {"kind": "stay", "until": float(state.hours) + 6.0}


## Merchant and village: he buys part of what it makes, and leaves what it lacks. The same goods, the same silver.
static func barter(state: Dictionary, ctx: SimContext, p: Dictionary, s: Dictionary) -> void:
	var v: Dictionary = ctx.rules.market.villages.get(s.id, {})
	for good in v.get("wants", {}):
		_pass(ctx, p, s, good, mini(stock(p, good), int(v.wants[good]) - stock(s, good)))
	if Settlements.spare_food(s) < 1.0:
		_pass(ctx, p, s, FOOD, mini(stock(p, FOOD), 6))
	for good in v.get("makes", {}):
		_pass(ctx, s, p, good, mini(ceili(stock(s, good) / 3.0), wants(ctx, p, good)))
	state.market["trips"] = int(state.market.get("trips", 0)) + 1


static func _pass(ctx: SimContext, from: Dictionary, to: Dictionary, good: String, n: int) -> void:
	var each := value(ctx, good)
	n = mini(n, floori(int(to.silver) / each))
	var paid := floori(n * each)
	if n <= 0 or paid <= 0:
		return
	to.silver = int(to.silver) - paid
	from.silver = int(from.silver) + paid
	if good == FOOD:
		from.food = float(from.food) - n
		to.food = float(to.food) + n
	else:
		from.goods[good] = stock(from, good) - n
		to.goods[good] = stock(to, good) + n


## Everything a robbed merchant had goes into the robbers' packs, and out of them again when they are beaten (Outlaws.fought).
static func robbed(state: Dictionary, ctx: SimContext, by: Dictionary, p: Dictionary) -> void:
	by.food = float(by.food) + float(p.food)
	by["silver"] = int(by.get("silver", 0)) + int(p.silver)
	if not by.has("goods"):
		by["goods"] = {}
	for good in p.goods:
		by.goods[good] = int(by.goods.get(good, 0)) + int(p.goods[good])
	p.food = 0.0
	p.silver = 0
	p.goods = {}
	Chronicle.add(state, ctx, "merchant_robbed", {"id": p.id, "by": by.id})
	_gone(state, ctx, p)
