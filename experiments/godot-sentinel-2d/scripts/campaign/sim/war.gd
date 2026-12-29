class_name War
extends RefCounted
## R2: the first campaign, in the valley only (`ctx.rules.war`, data/campaign/micro.json). Gaius Vetilius lands with the
## autumn to make three communities submit before the rains; the band has until then to give them reasons to refuse.
## Everything here is world state in `state.war` (optional: older saves have none and play on without it), moved by the
## same clock, parties, stores and trust as the rest of the simulation. Strings are codes; the view finds the words.

const IDS := ["ribeira", "vau", "penedo"]
const STAGES := ["band", "shelter", "network", "resistance", "confederation"]


static func init(state: Dictionary, ctx: SimContext) -> void:
	var r: Dictionary = ctx.rules.war
	var d := Clock.day_of(state.hours)
	state.war = {"arrive": d + int(r.days_to_arrival), "end": d + int(r.days_to_rains), "came": false, "hurried": false,
		"men0": 0, "failures": 0, "hungry": 0, "levy": null, "next_levy": d + int(r.levy_first), "levies": 0,
		"reprisal": null, "pacts": {}, "deeds": {}, "harm": {}, "submitted": {}, "hidden": {}, "band": null,
		"council": false, "offer": null, "next_offer": 0, "reminded": {}, "carts": 0, "target": "", "visits": {}, "suspect": {}, "seen_h": -1.0, "losses": 0, "loss_day": d,
		"crossings": {}, "places": [], "stage": 0, "told_h": -99.0, "march_h": 0.0, "ending": null}


static func on(state: Dictionary) -> bool:
	return state.get("war") != null


static func sworn(state: Dictionary, id: String) -> bool:
	return on(state) and state.war.pacts.has(id)


## A band resting under the roof of a sworn community is not found by looking for it.
static func sheltered(state: Dictionary, ctx: SimContext) -> bool:
	return on(state) and state.company.stance == "rest" and sworn(state, Company.settlement_here(state, ctx, Vision.company_pos(state)).get("id", ""))


static func stage(state: Dictionary) -> int:
	var w: Dictionary = state.war
	return 4 if w.council and w.pacts.size() == IDS.size() else mini(3, w.pacts.size())


static func _praetor(state: Dictionary, ctx: SimContext) -> Dictionary:
	return Rome.party(state, ctx.rules.praetor.id)


static func _say(state: Dictionary, ctx: SimContext, code: String, args: Dictionary = {}) -> void:
	Chronicle.add(state, ctx, "war_" + code, args)


# --- the clock ------------------------------------------------------------------------------------------------------

## Every tick, after the Roman parties moved.
static func tick(state: Dictionary, ctx: SimContext, dt: float) -> void:
	if not on(state) or state.over != null:
		return
	var w: Dictionary = state.war
	var p := _praetor(state, ctx)
	for s in state.settlements:   # a siege ends with the order that began it, whatever interrupted that
		if s.raid != null and s.raid.kind == "siege" and _order_of(p).get("kind", "") != "demand":
			s.raid = null
	_band(state, ctx, dt)
	_learn(state, ctx)
	_informers(state, ctx)
	if w.came and (not p.active or int(p.men) <= int(ctx.rules.war.broken_men)):
		_end(state, ctx, "broken")


## The order behind what a party is doing now (a night camp hides the one it resumes at dawn).
static func _order_of(p: Dictionary) -> Dictionary:
	return p.goal.resume if p.goal.kind == "camp" else p.goal


## Every day, after Rome's own day.
static func day(state: Dictionary, ctx: SimContext) -> void:
	if not on(state) or state.over != null:
		return
	var w: Dictionary = state.war
	var r: Dictionary = ctx.rules.war
	var d := Clock.day_of(state.hours)
	_arrival(state, ctx, d)
	_levies(state, ctx, d)
	for id in w.hidden.keys():   # the pits are opened again: people have to eat
		if d >= int(w.hidden[id].until):
			Settlements.by_id(state, id).food += float(w.hidden[id].food)
			w.hidden.erase(id)
	if w.pacts.has("ribeira") and float(state.company.food) < float(r.larder):
		var rib := Settlements.by_id(state, "ribeira")
		var stock := Settlements.spare_food(rib) + float(w.hidden.get("ribeira", {}).get("food", 0.0))
		var give := minf(float(r.ribeira_food), stock)
		var pit := minf(give, float(w.hidden.get("ribeira", {}).get("food", 0.0)))
		if pit > 0.0:
			w.hidden.ribeira.food = float(w.hidden.ribeira.food) - pit
		rib.food = float(rib.food) - (give - pit)
		state.company.food = float(state.company.food) + give
	if w.band != null and d % 2 == 0 and int(w.band.men) < int(r.band_men):
		w.band.men = int(w.band.men) + 1
	if int(w.losses) > 0 and d - int(w.loss_day) >= int(r.forget_days):
		w.losses = int(w.losses) - 1
		w.loss_day = d
	w.places = w.places.filter(func(x): return d - int(x[2]) < int(r.place_days))
	if w.came:
		_offers(state, ctx, d)
		_hunger(state, ctx, d)
	_note_stage(state, ctx)


static func _arrival(state: Dictionary, ctx: SimContext, d: int) -> void:
	var w: Dictionary = state.war
	var r: Dictionary = ctx.rules.war
	if w.came:
		return
	if not w.hurried and Rome.band_at_least(ctx, state, "pretor"):   # too much noise: he does not wait for the season
		w.hurried = true
		w.arrive = maxi(d + 2, int(w.arrive) - int(r.hurry_days))
		_say(state, ctx, "hurried", {"days": int(w.arrive) - d})
	if d < int(w.arrive):
		return
	var p := _praetor(state, ctx)
	var f := Rome.fort(state, p.home)
	var at := ctx.region.site_pos("depot")
	w.came = true
	# The men he can lead into the hills are the men Castra Alta can feed: every cart that never arrived is missing here.
	p.men = maxi(int(r.vetilius_min), mini(int(r.vetilius_max), int(r.vetilius_base) + floori(float(f.food) / float(r.food_per_man))) \
		- int(r.men_per_cart) * int(w.get("carts", 0)))
	w.next_offer = d + int(r.offer_first)
	w.men0 = p.men
	p.active = true
	p.pos = [at.x, at.y]
	Rome.supply(ctx, p).food = float(Rome.supply(ctx, p).carry) * 0.5
	Rome.set_goal(p, {"kind": "return"})
	w.levy = null
	_say(state, ctx, "arrived", {"men": p.men})


## Tribute, announced two days ahead so it can be answered. Then the usual collectors come (Rome._send_raid).
static func _levies(state: Dictionary, ctx: SimContext, d: int) -> void:
	var w: Dictionary = state.war
	var r: Dictionary = ctx.rules.war
	if w.reprisal != null and d >= int(w.reprisal.day):
		var s := Settlements.by_id(state, w.reprisal.id)
		var p := _free_patrol(state)
		if s.raid == null and not p.is_empty():
			Rome._send_raid(state, ctx, p, s, "punish")
			w.reprisal = null
	if w.came:
		return
	if w.levy != null and d >= int(w.levy.day):
		var s := Settlements.by_id(state, w.levy.id)
		var p := _free_patrol(state)
		if s.raid == null and not p.is_empty():
			Rome._send_raid(state, ctx, p, s, "tribute")
			w.levy = null
			w.next_levy = d + int(r.levy_gap)
	elif w.levy == null and w.reprisal == null and d >= int(w.next_levy) and d + 2 < int(w.arrive):
		var order: Array = r.levy_order
		for k in order.size():
			var id: String = order[(int(w.levies) + k) % order.size()]
			var s := Settlements.by_id(state, id)
			if w.submitted.has(id) or s.raid != null or s.situation == "burnt":
				continue
			w.levies = int(w.levies) + k + 1
			w.levy = {"id": id, "day": d + int(r.levy_notice), "silver": int(r.levy_silver[id])}
			_say(state, ctx, "levy", {"id": id, "days": int(r.levy_notice)})
			break


## R3: what Rome cannot take it tries to buy. While his men are fed, Vetilius courts one sworn community at a time, never
## the one he is marching on: somebody has to go and answer, or its oath is gone when the days run out.
static func _offers(state: Dictionary, ctx: SimContext, d: int) -> void:
	var w: Dictionary = state.war
	var r: Dictionary = ctx.rules.war
	var fed: bool = str(Rome.supply(ctx, _praetor(state, ctx)).state) == "supplied"
	if w.get("offer") != null:
		var id: String = w.offer.id
		if not w.pacts.has(id):
			w.offer = null
		elif d >= int(w.offer.day):
			_close_offer(state, ctx)
			if not fed:
				_say(state, ctx, "offer_empty", {"id": id})
				return
			_say(state, ctx, "offer_taken", {"id": id})
			Settlements.shift(state, ctx, Settlements.by_id(state, id), -6.0, -10.0, "took_the_offer")
			_break(state, ctx, id)
		return
	if not fed or d < int(w.get("next_offer", 0)) or d + int(r.offer_notice) > int(w.end):
		return
	var best := ""
	for id in IDS:   # the least sure of us
		if w.pacts.has(id) and id != w.target and Settlements.by_id(state, id).raid == null \
				and (best == "" or float(Settlements.by_id(state, id).trust) < float(Settlements.by_id(state, best).trust)):
			best = id
	if best != "":
		w.offer = {"id": best, "day": d + int(r.offer_notice)}
		_say(state, ctx, "offer", {"id": best, "days": int(r.offer_notice)})


static func _close_offer(state: Dictionary, ctx: SimContext) -> void:
	state.war.offer = null
	state.war.next_offer = Clock.day_of(state.hours) + int(ctx.rules.war.offer_gap)


static func _free_patrol(state: Dictionary) -> Dictionary:
	for p in state.romans:
		if p.active and p.kind == "patrol" and p.goal.kind in ["route", "rest", "investigate"] and not Vision._loaded(p):
			return p
	return {}


## The praetor's bread, day by day. Hungry days cost him men, and enough of them cost him the campaign.
static func _hunger(state: Dictionary, ctx: SimContext, d: int) -> void:
	var w: Dictionary = state.war
	var p := _praetor(state, ctx)
	if Rome.autonomy(ctx, p) < float(ctx.rules.war.hungry_below):
		w.hungry = int(w.hungry) + 1
		p.men = maxi(0, int(p.men) - int(ctx.rules.war.get("hungry_men", 1)))
		_say(state, ctx, "hungry", {"n": w.hungry})
		if int(w.hungry) >= int(ctx.rules.war.hungry_days):
			_end(state, ctx, "starved")
			return
	if d >= int(w.end):
		_end(state, ctx, "held" if w.submitted.is_empty() else ("partial" if w.submitted.size() < IDS.size() else "submitted"))


static func _note_stage(state: Dictionary, ctx: SimContext) -> void:
	var now := stage(state)
	if now != int(state.war.stage):
		_say(state, ctx, "stage", {"stage": STAGES[now], "up": now > int(state.war.stage)})
		state.war.stage = now


static func _end(state: Dictionary, ctx: SimContext, id: String) -> void:
	if state.over != null:
		return
	var w: Dictionary = state.war
	var kind := "partial" if id == "partial" else ("defeat" if id in ["submitted", "lost", "fell", "taken"] else "victory")
	w.ending = {"id": id, "kind": kind, "day": Clock.day_of(state.hours), "pacts": w.pacts.keys(), "submitted": w.submitted.keys(),
		"men": state.company.warriors.size(), "fallen": state.company.fallen.size(), "refused": w.failures}
	state.over = kind
	_say(state, ctx, "end_" + id)


## The band itself is gone (WorldSim._new_day decides that).
static func lost(state: Dictionary, ctx: SimContext) -> void:
	if on(state):
		_end(state, ctx, "lost")


# --- the praetor ----------------------------------------------------------------------------------------------------

## Vetilius's next order. He goes for the community where the band has been seen most, the granary first, and not twice in
## a row to one that shut its gates. He only knows what Rome was told: sightings, never where the band is.
static func order(state: Dictionary, ctx: SimContext) -> Dictionary:
	var w: Dictionary = state.war
	var r: Dictionary = ctx.rules.war
	var best := ""
	var top := -INF
	for id in IDS:
		var s := Settlements.by_id(state, id)
		if w.submitted.has(id) or s.situation == "burnt" or s.raid != null:
			continue
		var v := float(r.want[id]) + minf(3.0, float(w.suspect.get(id, 0))) - 4.0 * float(w.visits.get(id, 0))
		if v > top:
			top = v
			best = id
	if best == "" or state.over != null:
		return {"kind": "rest", "until": float(state.hours) + 24.0}
	if w.target != best:
		w.target = best
		w.march_h = float(state.hours) + float(r.muster_hours)   # a chase on the way does not start the day again
		_say(state, ctx, "target", {"id": best})
	return {"kind": "muster", "village": best, "until": maxf(float(state.hours), float(w.march_h))}


## Whether `id` would stand against the praetor today: {score, need, parts: [[code, points]]}. The same sum decides it.
static func resolve_of(state: Dictionary, ctx: SimContext, id: String) -> Dictionary:
	var w: Dictionary = state.war
	var r: Dictionary = ctx.rules.war.resolve
	var s := Settlements.by_id(state, id)
	var p := _praetor(state, ctx)
	var parts := [["heart", roundi(float(s.trust) - 0.5 * float(s.fear))]]
	if w.pacts.has(id):
		parts.append(["pact", int(r.pact)])
	if w.council:
		parts.append(["council", int(r.council)])
	if s.kind == "castro":
		parts.append(["walls", int(r.walls)])
	if w.hidden.has(id):
		parts.append(["grain", int(r.grain)])
	if w.band != null and w.band.task == "guard" and w.band.target == id and int(w.band.men) >= 3 \
			and _at(w.band).distance_to(ctx.region.site_pos(id)) <= 1.0:
		parts.append(["band", int(r.band)])
	if Vision.company_pos(state).distance_to(ctx.region.site_pos(id)) <= 1.5 and Company.fit_count(state, ctx) >= int(r.company_men):
		parts.append(["company", int(r.company)])
	var guards := Garrison.fit_guards(state, ctx, id).size()
	if guards > 0:
		parts.append(["garrison", roundi(guards * float(ctx.rules.garrison.resolve))])
	if s.hungry:
		parts.append(["hunger", -int(r.hunger)])
	var score := 0
	for x in parts:
		score += int(x[1])
	var men: int = int(p.men) if w.came else int(ctx.rules.war.vetilius_max)   # nobody knows how many yet: they fear the worst
	var need: int = int(r.base) + roundi(men * float(r.get("per_man", 1.0))) + int(r.submitted) * w.submitted.size() + int(r.anger) * int(w.failures)
	if w.came and str(Rome.supply(ctx, p).state) != "supplied":
		need -= int(r.hungry_column)
	return {"score": score, "need": need, "parts": parts}


## The day he gave them is over: they open the gates or they do not.
static func answer(state: Dictionary, ctx: SimContext, p: Dictionary, id: String) -> void:
	var w: Dictionary = state.war
	var s := Settlements.by_id(state, id)
	var res := resolve_of(state, ctx, id)
	var sp := Rome.supply(ctx, p)
	s.raid = null
	w.target = ""
	w.visits[id] = int(w.visits.get(id, 0)) + 1
	if int(res.score) >= int(res.need):
		var burnt := Settlements.spare_food(s) * 0.5   # he burns what he finds outside the walls and eats part of it
		s.food = float(s.food) - burnt
		sp.food = minf(float(sp.carry), float(sp.food) + burnt * 0.3)
		p.men = maxi(0, int(p.men) - int(ctx.rules.war.refused_men))
		w.failures = int(w.failures) + 1
		Settlements.shift(state, ctx, s, 8.0, 6.0, "stood")
		state.company.fame = float(state.company.fame) + 4.0
		_say(state, ctx, "refused", {"id": id, "men": ctx.rules.war.refused_men})
		if int(w.failures) >= int(ctx.rules.war.failures_end) and w.submitted.is_empty():
			_end(state, ctx, "held")
		return
	w.submitted[id] = Clock.day_of(state.hours)
	w.deeds.erase(id)
	sp.food = float(sp.carry)
	s.food = maxf(float(s.families) * 0.5, float(s.food) * 0.6)
	s.volunteers = 0
	Settlements.shift(state, ctx, s, -10.0, 0.0, "submitted")
	s.fear = clampf(float(s.trust) + 45.0, 0.0, 100.0)
	s.trust = minf(float(s.trust), float(s.fear) - 40.0)
	Settlements.refresh_posture(state, ctx, s)
	_say(state, ctx, "submitted", {"id": id})
	_break(state, ctx, id)
	if w.submitted.size() == IDS.size():
		_end(state, ctx, "submitted")


static func _break(state: Dictionary, ctx: SimContext, id: String) -> void:
	var w: Dictionary = state.war
	if not w.pacts.has(id):
		return
	w.pacts.erase(id)
	w.council = false
	if id == "penedo":
		w.band = null
	_say(state, ctx, "pact_broken", {"id": id})
	_note_stage(state, ctx)


# --- what Rome learns -----------------------------------------------------------------------------------------------

## From its own sightings and losses only: which community the band is seen at, and which crossing it uses.
static func _learn(state: Dictionary, ctx: SimContext) -> void:
	var w: Dictionary = state.war
	var last: Variant = state.rome.last_sighting
	if last == null or float(last.h) - float(w.seen_h) < 6.0:
		return
	w.seen_h = last.h
	var at := Vector2(last.pos[0], last.pos[1])
	for id in IDS:
		if at.distance_to(ctx.region.site_pos(id)) <= 1.5:
			w.suspect[id] = int(w.suspect.get(id, 0)) + 1
	for i in ctx.rules.valley.crossings.size():
		var xy: Array = ctx.rules.valley.crossings[i]
		var k := str(i)
		if at.distance_to(Vector2(xy[0], xy[1])) > 2.0:
			continue
		w.crossings[k] = int(w.crossings.get(k, 0)) + 1
		if int(w.crossings[k]) < int(ctx.rules.war.crossing_seen):
			continue
		for p in state.romans:
			if p.active and p.kind == "patrol" and p.goal.kind == "route":
				w.crossings[k] = 0
				Rome.set_goal(p, {"kind": "investigate", "at": xy.duplicate(), "guard": true,
					"until": float(state.hours) + float(ctx.rules.war.crossing_hours)})
				_say(state, ctx, "crossing", {"which": "bridge" if ctx.region.kind_at(Region.cell_of(Vector2(xy[0], xy[1]))) == "bridge" else "ford"})
				break


## Ground where Rome was ambushed lately is searched before a column passes: no surprise there.
static func scouted(state: Dictionary, ctx: SimContext, at: Vector2) -> bool:
	return on(state) and state.war.places.any(func(x): return at.distance_to(Vector2(x[0], x[1])) <= float(ctx.rules.war.place_km))


## More spears on the road for every convoy lost, until the losses are forgotten.
static func escort(state: Dictionary, ctx: SimContext) -> int:
	return int(ctx.rules.war.escort_per_loss) * mini(2, maxi(0, int(state.war.losses) - 1)) if on(state) else 0


## `lost`: the carts never arrive. Those Penedo's men rob go on with what is left, and Castra Alta's stores already tell of it (R5E).
static func _convoy_hit(state: Dictionary, ctx: SimContext, lost := true) -> void:
	state.war.losses = int(state.war.losses) + 1
	if lost:
		state.war.carts = int(state.war.get("carts", 0)) + 1
	state.war.loss_day = Clock.day_of(state.hours)
	if int(state.war.losses) == 2:
		_say(state, ctx, "escorts", {})


## People who opened their gates to Rome also tell it who passes.
static func _informers(state: Dictionary, ctx: SimContext) -> void:
	var w: Dictionary = state.war
	if w.submitted.is_empty() or float(state.hours) - float(w.told_h) < 12.0:
		return
	var cp := Vision.company_pos(state)
	for id in w.submitted:
		if cp.distance_to(ctx.region.site_pos(id)) <= 2.0:
			w.told_h = state.hours
			state.rome.last_sighting = {"pos": [cp.x, cp.y], "h": state.hours}
			Rome.sighting_gain(state, ctx)
			_say(state, ctx, "informed", {"id": id})
			return


# --- consequences of fights and raids -------------------------------------------------------------------------------

## A closed fight (Encounters.apply): what the communities make of it, and what Rome remembers.
static func fought(state: Dictionary, ctx: SimContext, req: Dictionary, result: Dictionary, robbed: String) -> void:
	if not on(state):
		return
	var w: Dictionary = state.war
	var seized: bool = result.cargo.disposition == "captured"
	var at := Vision.company_pos(state)
	if req.initiative == "prepared":
		_mark(state, Vector2(req.site.anchor_km[0], req.site.anchor_km[1]))
		_say(state, ctx, "ground_known", {})
	if seized and req.sides[1].source.id.begins_with("convoy"):
		_convoy_hit(state, ctx)
	if robbed != "":
		w.deeds[robbed] = true
	if req.encounter_type == "defesa-aldeia" and result.outcome == "vitoria":
		w.deeds[str(req.site.settlement_id)] = true
	if seized or result.outcome == "vitoria":
		if not w.deeds.has("penedo"):
			_say(state, ctx, "penedo_heard", {})
		w.deeds.penedo = true
		_blame(state, ctx, at)


## Roman blood is paid for by whoever lives within reach, and Ribeira lies on the road.
static func _blame(state: Dictionary, ctx: SimContext, _at_km: Vector2) -> void:
	var s := Settlements.by_id(state, "ribeira")
	if state.war.submitted.has("ribeira") or s.is_empty():
		return
	Settlements.shift(state, ctx, s, -3.0, 4.0, "blamed")
	s.helped_day = Clock.day_of(state.hours)


## A Roman raid on `s` has just ended (Rome._soldiers).
static func raided(state: Dictionary, ctx: SimContext, s: Dictionary, kind: String) -> void:
	if not on(state):
		return
	var w: Dictionary = state.war
	if kind == "tribute" and w.hidden.has(s.id):
		w.deeds[s.id] = true
		Rome.gain(state, ctx, "", 5.0)
		_say(state, ctx, "levy_thin", {"id": s.id})
		return
	if not w.pacts.has(s.id):
		return
	w.harm[s.id] = int(w.harm.get(s.id, 0)) + 1
	Settlements.shift(state, ctx, s, -8.0, 0.0, "you_swore")
	if int(w.harm[s.id]) >= int(ctx.rules.war.harm_breaks):
		w.harm.erase(s.id)
		w.deeds.erase(s.id)
		_break(state, ctx, s.id)
	else:
		_say(state, ctx, "unprotected", {"id": s.id})


# --- Tanginus's warband ---------------------------------------------------------------------------------------------

static func _at(b: Dictionary) -> Vector2:
	return Vector2(b.pos[0], b.pos[1])


## The men of Penedo, under orders: they walk the map, strike a weak convoy or turn a patrol away from a village.
static func _band(state: Dictionary, ctx: SimContext, dt: float) -> void:
	var b: Variant = state.war.band
	if b == null:
		return
	var r: Dictionary = ctx.rules.war
	if b.task == "with":      # R5C: they march behind the company, wherever it goes
		var at := Vision.company_pos(state)
		if b.path.is_empty() and _at(b).distance_to(at) > 0.4 or not b.path.is_empty() and Vector2(b.path[-1][0], b.path[-1][1]).distance_to(at) > 1.0:
			b.path = ctx.region.path(_at(b), at, "lus", {})
	Rome.walk(ctx, b, dt, (4.4 if b.task == "with" else 3.6) * float(ctx.region.terrain_at(_at(b)).speed) * float(ctx.rules.travel.pace))
	if b.task == "":
		return
	if float(state.hours) >= float(b.until) or int(b.men) < 3:
		_say(state, ctx, "band_home", {"men": b.men})
		_send(state, ctx, "", "")
		return
	for p in state.romans:
		if not p.active or int(p.men) <= 0 or _at(b).distance_to(Rome.pos_of(p)) > 1.3:
			continue
		if b.task == "road" and p.kind == "convoy" and p.goal.kind == "travel" and Vision._loaded(p) and not p.cargo.get("robbed", false):     # once each: what is left is not worth an ambush
			if int(p.men) > int(b.men) * 2 or scouted(state, ctx, _at(b)):     # R5E: Rome searches that ground for them as it does for us
				b.men = int(b.men) - 2
				_say(state, ctx, "band_beaten", {"men": p.men})
			else:
				var food := floorf(float(p.cargo.food) * 0.7)
				p.cargo.food = float(p.cargo.food) - food
				p.cargo["robbed"] = true
				p.men = maxi(1, int(p.men) - 2)
				b.men = int(b.men) - SimRng.int_in(state, 0, 2)
				_mark(state, _at(b))
				var share := floorf(food * 0.3)
				state.company.food = float(state.company.food) + share
				state.rome.route_guard_until = Clock.day_of(state.hours) + int(ctx.rules.logistics.route_guard_days)
				_convoy_hit(state, ctx, false)
				Rome.gain(state, ctx, "patrulha")
				_blame(state, ctx, _at(b))
				_say(state, ctx, "band_struck", {"food": int(food), "share": int(share)})
			_send(state, ctx, "", "")
			return
		if b.task == "guard" and p.kind == "patrol" and p.goal.kind == "raid" and p.goal.village == b.target:
			var s := Settlements.by_id(state, b.target)
			b.men = int(b.men) - SimRng.int_in(state, 1, 2)
			p.men = maxi(1, int(p.men) - 3)
			s.raid = null
			Rome.set_goal(p, {"kind": "return"})
			Rome.gain(state, ctx, "patrulha")
			state.war.deeds[b.target] = true
			Settlements.shift(state, ctx, s, 8.0, -6.0, "defended")
			_say(state, ctx, "band_held", {"id": b.target})
			return


## Rome was struck here, and will search the place for some days (scouted).
static func _mark(state: Dictionary, at: Vector2) -> void:
	state.war.places.append([at.x, at.y, Clock.day_of(state.hours)])


static func _send(state: Dictionary, ctx: SimContext, task: String, target: String) -> void:
	var b: Dictionary = state.war.band
	var to := ctx.region.site_pos("penedo")
	if task == "road":
		to = Vector2(ctx.rules.war.road_post[0], ctx.rules.war.road_post[1])
	elif task == "guard":
		to = ctx.region.site_pos(target)
	elif task == "with":
		to = Vision.company_pos(state)
	b.task = task
	b.target = target
	b.until = float(state.hours) + float(ctx.rules.war.band_hours)
	b.path = ctx.region.path(_at(b), to, "lus", {})


## R5C: Penedo's men on the march with the company, who eat from its stores.
static func marching_with(state: Dictionary, ctx: SimContext) -> int:
	if not on(state) or state.war.band == null or state.war.band.task != "with":
		return 0
	return int(state.war.band.men) if _at(state.war.band).distance_to(Vision.company_pos(state)) <= float(ctx.rules.encounter.ally_km) else 0


# --- what the player can do -----------------------------------------------------------------------------------------

## The state of a community in one word, worst news first.
static func status(state: Dictionary, id: String) -> String:
	var w: Dictionary = state.war
	var s := Settlements.by_id(state, id)
	if w.submitted.has(id): return "submitted"
	if s.raid != null: return "siege" if s.raid.kind == "siege" else "raid"
	if w.target == id: return "target"
	if w.reprisal != null and w.reprisal.id == id: return "reprisal"
	if w.levy != null and w.levy.id == id: return "levy"
	if w.get("offer") != null and w.offer.id == id: return "offer"
	if w.pacts.has(id): return "pact"
	return "ready" if w.deeds.has(id) else "ask"


## The choices the chief puts to the band: [{id, enabled, why, args}]. `far` ones (the warband's orders) need no visit.
static func options(state: Dictionary, ctx: SimContext, id: String) -> Array:
	if not on(state) or not id in IDS or state.over != null:
		return []
	var w: Dictionary = state.war
	var r: Dictionary = ctx.rules.war
	var c: Dictionary = state.company
	var s := Settlements.by_id(state, id)
	var out := []
	if w.submitted.has(id):
		var near: bool = state.romans.any(func(p): return p.active and Rome.pos_of(p).distance_to(ctx.region.site_pos(id)) <= 2.0)
		out.append(_o("war_rally", "no_food" if float(c.food) < float(r.rally_food) else ("romans_near" if near else ""), {"food": r.rally_food}))
	else:
		if w.levy != null and w.levy.id == id:
			out.append(_o("war_pay", "" if int(c.silver) >= int(w.levy.silver) else "no_silver", {"silver": w.levy.silver}))
			out.append(_o("war_refuse", "" if s.posture != "colabora" else "refuses", {}))
		if w.get("offer") != null and w.offer.id == id:
			var price: Array = r.offer_price[id]
			var have: int = int(c.silver) if price[0] == "silver" else (int(c.food) if price[0] == "food" else Company.spare_items(state, ctx, "weapon").size())
			out.append(_o("war_match_" + str(price[0]), "" if have >= int(price[1]) else "no_" + str(price[0]), {"n": price[1]}))
			out.append(_o("war_remind", "reminded" if w.get("reminded", {}).has(id) else ("" if float(s.trust) >= float(r.heed_trust) else "unheard"),
				{"hours": r.remind_hours}))
		if s.kind == "village" and not w.hidden.has(id) and (w.levy != null and w.levy.id == id or w.pacts.has(id) or w.target == id \
				or w.reprisal != null and w.reprisal.id == id):
			out.append(_o("war_hide", "" if Settlements.spare_food(s) >= 5.0 and s.raid == null else "no_spare", {"hours": r.hide_hours}))
		if not w.pacts.has(id):
			if w.deeds.has(id):
				out.append(_o("war_swear", "", {}))
			elif id == "vau":
				out.append(_o("war_boats_silver", "" if int(c.silver) >= int(r.boats_silver) else "no_silver", {"silver": r.boats_silver}))
				out.append(_o("war_boats_work", "", {"hours": r.boats_hours}))
			elif id == "penedo":
				out.append(_o("war_arms", "" if Company.spare_items(state, ctx, "weapon").size() >= int(r.arms) else "no_arms", {"n": r.arms}))
		elif w.pacts.size() == IDS.size() and not w.council:
			out.append(_o("war_council", "" if float(c.food) >= float(r.council_food) else "no_food", {"food": r.council_food}))
	var here := Vision.company_pos(state).distance_to(ctx.region.site_pos(id)) <= 1.0
	var busy := Commands._free(state) != "" or float(c.busy_until) > float(state.hours)
	for o in out:
		if not here or busy:
			o.enabled = false
			o.why = "too_far" if not here else "busy"
	if id == "penedo" and w.band != null:
		for t in ["with", "road", "ribeira", "vau", "penedo"]:
			if t == "with" and not ctx.rules.encounter.has("ally_km"):
				continue
			if w.submitted.has(t) or w.band.task != "" and (w.band.target == t or w.band.task == t):
				continue
			var searched: bool = t == "road" and scouted(state, ctx, Vector2(r.road_post[0], r.road_post[1]))
			out.append(_o("war_band_" + t, "band_weak" if int(w.band.men) < 4 else ("road_searched" if searched else ""), {"men": w.band.men}))
	return out


static func _o(id: String, why: String, args: Dictionary) -> Dictionary:
	return {"id": id, "enabled": why == "", "why": why, "args": args}


static func act(state: Dictionary, ctx: SimContext, id: String, action: String) -> Dictionary:
	var o := {}
	for x in options(state, ctx, id):
		if x.id == action:
			o = x
	if o.is_empty() or not o.enabled:
		return {"ok": false, "why": o.get("why", "unknown")}
	var w: Dictionary = state.war
	var r: Dictionary = ctx.rules.war
	var c: Dictionary = state.company
	var s := Settlements.by_id(state, id)
	var d := Clock.day_of(state.hours)
	if not action.begins_with("war_band_"):
		s.helped_day = d
	match action:
		"war_pay":
			c.silver = int(c.silver) - int(w.levy.silver)
			_close_levy(state, ctx, d)
			w.deeds[id] = true
			Settlements.shift(state, ctx, s, 8.0, -8.0, "paid_for_us")
			Settlements.shift(state, ctx, Settlements.by_id(state, "penedo"), -4.0, 0.0, "silver_to_rome")
		"war_refuse":
			_close_levy(state, ctx, d)
			w.reprisal = {"id": id, "day": d + int(r.reprisal_days)}
			w.deeds[id] = true
			Rome.gain(state, ctx, "tributo")
			Settlements.shift(state, ctx, s, 6.0, 4.0, "refused_together")
			Settlements.shift(state, ctx, Settlements.by_id(state, "penedo"), 6.0, -2.0, "they_refused")
		"war_hide":
			var food := Settlements.spare_food(s)
			s.food = float(s.food) - food
			w.hidden[id] = {"food": food, "until": d + int(r.hide_days)}
			_busy(state, float(r.hide_hours))
			Settlements.shift(state, ctx, s, 4.0, 0.0, "worked_for_us")
		"war_boats_silver", "war_boats_work":
			if action == "war_boats_silver":
				c.silver = int(c.silver) - int(r.boats_silver)
			else:
				_busy(state, float(r.boats_hours))
			w.deeds[id] = true
			Settlements.shift(state, ctx, s, 8.0, 0.0, "boats")
		"war_arms":
			for it in Company.spare_items(state, ctx, "weapon").slice(0, int(r.arms)):
				c.items.erase(it)
			w.deeds[id] = true
			Settlements.shift(state, ctx, s, 6.0, 0.0, "gave_arms")
		"war_match_silver", "war_match_food", "war_match_arms":
			var n := int(r.offer_price[id][1])
			if action == "war_match_arms":
				for it in Company.spare_items(state, ctx, "weapon").slice(0, n):
					c.items.erase(it)
			else:
				var purse := action.trim_prefix("war_match_")
				c[purse] = c[purse] - n
			_close_offer(state, ctx)
			Settlements.shift(state, ctx, s, 6.0, 0.0, "matched_rome")
		"war_remind":
			if not w.has("reminded"):
				w.reminded = {}
			w.reminded[id] = d
			_busy(state, float(r.remind_hours))
			_close_offer(state, ctx)
			Settlements.shift(state, ctx, s, 3.0, 3.0, "remembered_galba")
		"war_swear":
			w.pacts[id] = d
			Settlements.shift(state, ctx, s, 8.0, -6.0, "sworn")
			s.volunteers = maxi(int(s.volunteers), mini(2, Settlements.youth(ctx, s)))
			var rival: String = {"ribeira": "penedo", "penedo": "ribeira"}.get(id, "")
			if rival != "":
				Settlements.shift(state, ctx, Settlements.by_id(state, rival), -float(r.rivalry), 0.0, "sworn_with_rival")
			if id == "penedo":
				var at := ctx.region.site_pos("penedo")
				w.band = {"men": int(r.band_men), "pos": [at.x, at.y], "path": [], "task": "", "target": "", "until": 0.0}
			_say(state, ctx, "sworn", {"id": id})
			_note_stage(state, ctx)
		"war_council":
			c.food = float(c.food) - float(r.council_food)
			w.council = true
			_busy(state, 6.0)
			for x in IDS:
				Settlements.shift(state, ctx, Settlements.by_id(state, x), 6.0, -6.0, "council_of_three")
			_note_stage(state, ctx)
		"war_rally":
			c.food = float(c.food) - float(r.rally_food)
			w.submitted.erase(id)
			w.deeds[id] = true
			s.trust = maxf(float(s.trust), 30.0)
			s.fear = minf(float(s.fear), float(s.trust) + 10.0)
			Settlements.refresh_posture(state, ctx, s)
			Rome.gain(state, ctx, "tributo")
			_busy(state, 8.0)
			_say(state, ctx, "rallied", {"id": id})
		"war_band_road", "war_band_with":
			_send(state, ctx, action.trim_prefix("war_band_"), "")
		_:
			_send(state, ctx, "guard", action.trim_prefix("war_band_"))
	state.revision = int(state.revision) + 1
	if not action in ["war_swear", "war_rally"]:
		_say(state, ctx, action.trim_prefix("war_"), {"id": id})
	return {"ok": true, "why": ""}


static func _close_levy(state: Dictionary, ctx: SimContext, d: int) -> void:
	state.war.levy = null
	state.war.next_levy = d + int(ctx.rules.war.levy_gap)


static func _busy(state: Dictionary, hours: float) -> void:
	state.company.path = []
	state.company.target = null
	state.company.busy_until = float(state.hours) + hours
