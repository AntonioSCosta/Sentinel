class_name Settlements
extends RefCounted
## Villages and the allied castro: identity, food, youth, trust, fear and posture. Posture, recruit and levy rules are
## ports of src/campaign/communities.js, reading the same numbers from campaign_rules.json.


static func by_id(state: Dictionary, id: String) -> Dictionary:
	for s in state.settlements:
		if s.id == id:
			return s
	return {}


## A settlement's V2 profile (prices, recruits, rumours, haven, tribute, secret, local scene); {} if none.
static func profile(ctx: SimContext, id: String) -> Dictionary:
	return ctx.rules.get("settlement_profiles", {}).get(id, {})


static func identity(ctx: SimContext, s: Dictionary) -> Dictionary:
	return identity_of(ctx, s.id)


## Identity from the JS campaign (campaign_rules.json), or for a V3 settlement it lacks, from world_rules.json.
static func identity_of(ctx: SimContext, id: String) -> Dictionary:
	var js: Dictionary = ctx.campaign.communities.identity
	return js[id] if js.has(id) else ctx.rules.settlement_identity[id]


## Trust minus fear, minus the hunger margin while the village is hungry (communities.js `margin`).
static func margin(ctx: SimContext, s: Dictionary) -> float:
	return float(s.trust) - float(s.fear) - (float(ctx.campaign.hunger_margin) if s.hungry else 0.0)


## Posture of a margin with hysteresis against the previous posture (communities.js `postureFor`).
static func posture_for(ctx: SimContext, m: float, prev: String = "") -> String:
	var ps: Array = ctx.campaign.postures
	var hyst := float(ctx.campaign.hysteresis)
	var i := ps.size() - 1
	while i > 0 and m < float(ps[i].min):
		i -= 1
	var p := -1
	for k in ps.size():
		if ps[k].id == prev:
			p = k
	if p < 0 or i == p:
		return ps[i].id
	var k := p
	if i < p:
		while k > i and m < float(ps[k].min) - hyst:
			k -= 1
	else:
		while k < i and m >= float(ps[k + 1].min) + hyst:
			k += 1
	return ps[k].id


## Changes trust and fear (clamped 0..100), remembers why, and re-derives the posture. Logs posture changes.
static func shift(state: Dictionary, ctx: SimContext, s: Dictionary, trust: float, fear: float, motive: String) -> void:
	var traits: Dictionary = ctx.campaign.communities.traits
	var t: Dictionary = traits.get(identity(ctx, s).chief.trait, {})
	if trust > 0.0:
		trust *= float(t.get("trustGain", 1.0))
	if fear > 0.0:
		fear *= float(t.get("fearGain", 1.0))
	s.trust = clampf(float(s.trust) + trust, 0.0, 100.0)
	s.fear = clampf(float(s.fear) + fear, 0.0, 100.0)
	if motive != "" and (absf(trust) >= 1.0 or absf(fear) >= 1.0):
		s.motives.append({"code": motive, "trust": snappedf(trust, 0.1), "fear": snappedf(fear, 0.1), "day": Clock.day_of(state.hours)})
		if s.motives.size() > 6:
			s.motives.remove_at(0)
	refresh_posture(state, ctx, s)


static func refresh_posture(state: Dictionary, ctx: SimContext, s: Dictionary) -> void:
	var before: String = s.posture
	s.posture = posture_for(ctx, margin(ctx, s), before)
	if s.posture != before:
		Chronicle.add(state, ctx, "posture", {"id": s.id, "from": before, "to": s.posture})


static func youth_cap(ctx: SimContext, s: Dictionary) -> int:
	return floori(float(s.families) * float(identity(ctx, s).youthRate) * float(ctx.campaign.get("youth_mult", 1.0)))


static func youth(ctx: SimContext, s: Dictionary) -> int:
	return maxi(0, youth_cap(ctx, s) - int(s.away))


## How many the village lets you take now: {limit, why} (communities.js `recruitLimit`, arms = spare weapons).
static func recruit_limit(ctx: SimContext, s: Dictionary, arms: int) -> Dictionary:
	if s.situation == "burnt":
		return {"limit": 0, "why": "destroyed"}
	var avail := youth(ctx, s)
	var r: Dictionary = ctx.campaign.recruit_rule.get(s.posture, {})
	var by_posture := 0
	if r.has("volunteers"):
		by_posture = mini(int(r.volunteers), avail)
	elif r.has("over"):
		by_posture = maxi(1, floori(float(avail) / float(r.over))) if avail > 0 else 0
	var limit := maxi(0, mini(mini(by_posture, avail), arms))
	var why := ""
	if limit == 0:
		why = "posture" if not (r.has("volunteers") or r.has("over")) else ("youth" if by_posture <= 0 else "no_arms")
	return {"limit": limit, "why": why}


## The village gives n young men: away rises, and taking more than a sixth costs trust (communities.js `levy`).
static func levy(state: Dictionary, ctx: SimContext, s: Dictionary, n: int) -> void:
	var free := floori(float(youth_cap(ctx, s)) / float(ctx.campaign.levy.free))
	var over := maxi(0, int(s.away) + n - maxi(free, int(s.away)))
	s.away = int(s.away) + n
	s.volunteers = mini(int(s.volunteers), youth(ctx, s))
	if over > 0:
		shift(state, ctx, s, float(ctx.campaign.levy.trust) * over, 0.0, "sons_taken")


## Food the village can spare above its winter reserve (one unit per family, communities.js `winterReserve`).
static func spare_food(s: Dictionary) -> float:
	return maxf(0.0, float(s.food) - float(s.families))


## Daily production by season and office, halved while punished, reduced by the young men away.
static func produce_day(ctx: SimContext, s: Dictionary, season: String) -> float:
	var office: Dictionary = ctx.campaign.communities.offices[identity(ctx, s).office]
	var cap := youth_cap(ctx, s)
	var hands := 1.0 - 0.5 * (minf(1.0, float(s.away) / cap) if cap > 0 else 0.0)
	var punished := float(ctx.campaign.castigo_production) if s.situation == "punished" else 1.0
	var season_days := 0
	for m in ctx.campaign.calendar.months:
		if m.season == season:
			season_days += int(m.days)
	return float(s.families) * float(office.yield.get(season, 0.0)) * hands * punished / maxf(1.0, float(season_days))


## Price of one unit of food for the company, or -1 if the village will not trade.
static func food_price(ctx: SimContext, s: Dictionary, company: Dictionary) -> float:
	var base: Dictionary = ctx.rules.trade.price
	if not base.has(s.posture) or s.situation == "burnt":
		return -1.0
	var mult := 1.0
	if Company.has_trait(ctx, company, "negociante"):
		mult = float(ctx.rules.traits.negociante.price_mult)
	var scarcity := 1.5 if spare_food(s) < 10.0 else 1.0
	return float(base[s.posture]) * mult * scarcity * float(profile(ctx, s.id).get("price_mult", 1.0))


## Every day: production, hunger, punishment ending, volunteers.
static func day(state: Dictionary, ctx: SimContext) -> void:
	var season := Clock.season(ctx, state.hours)
	var d := Clock.day_of(state.hours)
	for s in state.settlements:
		if s.situation == "burnt":
			continue
		s.food = float(s.food) + produce_day(ctx, s, season)
		var hungry := float(s.food) < float(s.families) * 0.5
		if hungry != bool(s.hungry):
			s.hungry = hungry
			Chronicle.add(state, ctx, "hunger" if hungry else "hunger_over", {"id": s.id})
			refresh_posture(state, ctx, s)
		if s.situation == "punished" and d >= int(s.until):
			s.situation = "free"
			Chronicle.add(state, ctx, "punish_over", {"id": s.id})
		_volunteers(state, ctx, s, d)


## Fame draws volunteers to friendly villages: one waits there every few days, with his own weapon.
static func _volunteers(state: Dictionary, ctx: SimContext, s: Dictionary, d: int) -> void:
	var v: Dictionary = ctx.rules.villages
	if float(state.company.fame) < float(v.volunteer_fame) or not (s.posture in ["amiga", "comprometida"]):
		return
	if int(s.volunteers) >= 2 or youth(ctx, s) <= 0 or d - int(s.volunteer_day) < int(v.volunteer_days):
		return
	s.volunteers = int(s.volunteers) + 1
	s.volunteer_day = d
	Chronicle.add(state, ctx, "volunteer", {"id": s.id})


## The village's own dead: young men it no longer has to give. R9-A: a volunteer still at home was one of them too, and does not
## come back as another young man.
static func lose_young(ctx: SimContext, s: Dictionary, n: int) -> int:
	n = mini(n, youth(ctx, s))
	s.away = int(s.away) + n
	s.volunteers = mini(maxi(0, int(s.volunteers) - n), youth(ctx, s))
	return n


## A raid was beaten off here, by the company or by its garrison: what the village and the men born in it make of it.
## `kept` is the share of the village that came through.
static func saved(state: Dictionary, ctx: SimContext, s: Dictionary, kept: float) -> void:
	var v: Dictionary = ctx.rules.villages
	s.raid = null
	s.helped_day = Clock.day_of(state.hours)
	shift(state, ctx, s, float(v.defended_trust) * kept, float(v.defended_fear) * kept, "defended")
	s.volunteers = mini(int(s.volunteers) + int(v.volunteers_on_defence), youth(ctx, s))
	Rome.gain(state, ctx, ctx.rules.rome.village_defended)
	Resistance.talk(state, ctx, s, "neighbour_saved")
	for w in state.company.warriors + Company.mending(state):
		if w.origin == s.id:
			Company.shift_loyalty(w, float(ctx.rules.loyalty.home_saved) * kept)


## A raid ends unopposed: Rome takes food (and, when punishing, families), fear rises; witnesses lose trust in Viriato.
## Tribute takes communities.js TRIBUTE.share of the food and costs the village's trust in a band that did not protect
## it. Returns the food taken. `harm` (R5B): the raid was fought over, and this is the share of the stores, houses and people
## Rome had before it ended (0 to 1), `saved` when we held the village.
static func raid_done(state: Dictionary, ctx: SimContext, s: Dictionary, kind: String, harm := {}) -> float:
	var grain := float(harm.get("stores", 1.0))
	var folk := float(harm.get("people", 1.0))
	var ruin := (float(harm.get("houses", 1.0)) + folk) * 0.5
	var r: Dictionary = ctx.rules.rome
	var punish: Dictionary = ctx.campaign.rome.punish
	var before := float(s.food)
	if kind == "tribute":
		var t: Dictionary = ctx.campaign.rome.tribute
		s.food = float(s.food) - spare_food(s) * float(t.share) * grain
		shift(state, ctx, s, float(t.trust) * grain, 0.0, "tribute")
	elif kind == "punish":
		s.food = float(s.food) * (1.0 - float(r.raid_food_loss) * grain)
		var had := int(s.families)
		s.families = maxi(1, int(round(float(s.families) * (1.0 - float(r.raid_family_loss) * folk))))
		if ctx.rules.has("atmosphere"):
			Atmosphere.flee(state, ctx, s, had - int(s.families))   # the families Rome drove out go somewhere
		if ruin >= 0.5:      # a village half standing goes on with its life
			s.situation = "punished"
			s.until = Clock.day_of(state.hours) + int(punish.days)
			Company.searched(state, ctx, s, harm.get("fought", []))
		shift(state, ctx, s, 0.0, float(punish.fear) * ruin, "punished")
		if ruin >= 0.5:
			Resistance.talk(state, ctx, s, "neighbour_punished")
	else:
		s.food = float(s.food) * (1.0 - float(r.requisition_food_loss) * grain)
		shift(state, ctx, s, 0.0, float(r.requisition_fear) * grain, "requisitioned")
	s.away = mini(int(s.away), youth_cap(ctx, s))
	Trade.raided(state, ctx, s, kind, ruin if kind == "punish" else grain)     # R6B
	if harm.get("saved", false):
		return before - float(s.food)
	var seen: bool = harm.is_empty() and Vision.company_sees(state, ctx, ctx.region.site_pos(s.id))
	if seen:
		shift(state, ctx, s, float(ctx.rules.villages.witnessed_raid_trust), 0.0, "you_watched")
	Chronicle.add(state, ctx, "raid_done", {"id": s.id, "kind": kind, "witnessed": seen})
	Exploration.leave_trace(state, ctx, "raid", ctx.region.site_pos(s.id) + Vector2(0.6, 0.6), {"id": s.id, "kind": kind})
	return before - float(s.food)
