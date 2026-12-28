class_name Rome
extends RefCounted
## Roman forts, patrols, supply convoys and the praetor's hunting column, and how Rome's attention (bands and gains
## from src/campaign/rome.js) changes its strategy. Every party has a goal; the map only draws what is simulated here.


static func party(state: Dictionary, id: String) -> Dictionary:
	for p in state.romans:
		if p.id == id:
			return p
	for p in Outlaws.all(state):     # R6A: whoever else walks the map is found the same way
		if p.id == id:
			return p
	return {}


static func fort(state: Dictionary, id: String) -> Dictionary:
	for f in state.forts:
		if f.id == id:
			return f
	return {}


static func pos_of(p: Dictionary) -> Vector2:
	return Vector2(p.pos[0], p.pos[1])


# --- attention ------------------------------------------------------------------------------------------------------

static func band(ctx: SimContext, attention: float) -> String:
	var id := "rotina"
	for b in ctx.campaign.rome.bands:
		if attention >= float(b.min):
			id = b.id
	return id


static func band_at_least(ctx: SimContext, state: Dictionary, id: String) -> bool:
	var order := ["rotina", "vigilancia", "castigo", "pretor"]
	return order.find(band(ctx, float(state.rome.attention))) >= order.find(id)


## Raises attention by a campaign gain kind (cobradores, patrulha, tributo, denuncia) or by a raw amount.
static func gain(state: Dictionary, ctx: SimContext, kind: String, amount: float = 0.0) -> void:
	var before := band(ctx, float(state.rome.attention))
	var add := float(ctx.campaign.rome.attention_gain.get(kind, 0.0)) if kind != "" else amount
	state.rome.attention = clampf(float(state.rome.attention) + add, 0.0, 100.0)
	var after := band(ctx, float(state.rome.attention))
	if after != before:
		Chronicle.add(state, ctx, "rome_band", {"from": before, "to": after})


# --- parties --------------------------------------------------------------------------------------------------------

static func _speed(ctx: SimContext, p: Dictionary) -> float:
	var base := float(ctx.rules.patrol.speed_kmh)
	if p.kind == "convoy":
		base = float(ctx.rules.convoy.speed_kmh)
	elif p.kind == "praetor":
		base = float(ctx.rules.praetor.speed_kmh)
	var pace := float(ctx.rules.get("travel", {}).get("pace", 1.0))
	return base * float(ctx.region.terrain_at(pos_of(p)).speed) * pace * Company.size_factor(ctx, int(p.men))


static func sight(state: Dictionary, ctx: SimContext, p: Dictionary) -> float:
	var s := float(ctx.rules.praetor.sight_km) if p.kind == "praetor" else float(ctx.rules.patrol.sight_km)
	if band_at_least(ctx, state, "vigilancia"):
		s += 1.0
	return s


## Moves a party along its path for `dt` hours. Returns true when it has arrived (path empty).
static func walk(ctx: SimContext, p: Dictionary, dt: float, speed: float) -> bool:
	var budget := speed * dt
	while budget > 0.0 and not p.path.is_empty():
		var here := pos_of(p)
		var nxt := Vector2(p.path[0][0], p.path[0][1])
		var d := here.distance_to(nxt)
		if d <= budget:
			p.pos = [nxt.x, nxt.y]
			p.path.remove_at(0)
			budget -= d
		else:
			var q := here + (nxt - here) / d * budget
			p.pos = [q.x, q.y]
			budget = 0.0
	return p.path.is_empty()


static func head_to(state: Dictionary, ctx: SimContext, p: Dictionary, to: Vector2) -> void:
	# R2: with Vau sworn, its boatmen have made the ford impassable to Rome; only the bridge is left
	p.path = ctx.region.path(pos_of(p), to, "rom", {}, ["ford"] if War.sworn(state, "vau") else [])
	p.dest = [to.x, to.y]


static func set_goal(p: Dictionary, goal: Dictionary) -> void:
	p.goal = goal
	p.path = []
	p.dest = null


## One tick of every Roman party, in id order.
static func tick(state: Dictionary, ctx: SimContext, dt: float) -> void:
	for p in state.romans:
		if not p.active:
			continue
		match p.kind:
			"patrol", "praetor":
				_soldiers(state, ctx, p, dt)
			"convoy":
				if ctx.rules.has("valley") and _watching(state, p) and Vision.sees_company(state, ctx, pos_of(p), sight(state, ctx, p)):
					_spotted(state, ctx, p)
				_convoy(state, ctx, p, dt)


static func _watching(state: Dictionary, p: Dictionary) -> bool:
	if not p.active or float(state.encounter.cooldowns.get(p.id, -1.0)) > float(state.hours):
		return false
	if p.kind == "convoy":
		return p.goal.kind == "travel" and Vision._loaded(p)
	return p.goal.kind not in ["rest", "raid", "camp", "demand"]


static func _soldiers(state: Dictionary, ctx: SimContext, p: Dictionary, dt: float) -> void:
	var here := pos_of(p)
	var g: Dictionary = p.goal
	var r: Dictionary = ctx.rules.patrol
	var h := float(state.hours)
	# A field general bivouacs once per night, away from the home fort.
	# Save the previous strategic order; do not interrupt raids or active pursuit.
	if p.kind == "praetor" and g.kind == "camp":
		if h >= float(g.until):
			set_goal(p, g.resume.duplicate(true))
		return
	if p.kind == "praetor" and g.kind in ["hunt", "return", "await", "march", "demand"] and Clock.is_night(ctx, h) and not Vision._loaded(p):
		var night_day := Clock.day_of(h - float(ctx.rules.night.to))
		if int(p.get("camp_night", -999)) != night_day and here.distance_to(ctx.region.site_pos(p.home)) > 1.0:
			p.camp_night = night_day
			var dawn := float((night_day + 1) * 24) + float(ctx.rules.night.to)
			set_goal(p, {"kind": "camp", "until": dawn, "resume": g.duplicate(true)})
			Exploration.leave_trace(state, ctx, "campfire", here, {"id": p.id})
			return
	# Spotting the company changes the goal (a raid in progress is not abandoned).
	if _watching(state, p) and Vision.sees_company(state, ctx, here, sight(state, ctx, p)):
		_spotted(state, ctx, p)
		g = p.goal
	match g.kind:
		"route":
			if ctx.rules.forts.has("reserve") and int(p.men) * 2 <= int(_patrol_spec(ctx, p).men):
				_go_home(p)   # R2: half a patrol does not patrol; it goes back to be made up
				return
			var route: Array = ctx.region.routes[p.route]
			if p.path.is_empty():
				if Clock.is_night(ctx, state.hours) and int(p.get("fire_day", -1)) != Clock.day_of(h):
					p.fire_day = Clock.day_of(h)   # one camp a night
					Exploration.leave_trace(state, ctx, "campfire", here, {"id": p.id})
				p.wp = (int(p.wp) + 1) % route.size()
				head_to(state, ctx, p, Vector2(route[p.wp][0] + 0.5, route[p.wp][1] + 0.5))
			walk(ctx, p, dt, _speed(ctx, p))
		"investigate":
			if p.path.is_empty() and p.dest == null:
				head_to(state, ctx, p, Vector2(g.at[0], g.at[1]))
			if walk(ctx, p, dt, _speed(ctx, p)) and h >= float(g.until):
				_back_to_work(state, ctx, p)
		"pursue":
			var cp := Vision.company_pos(state)
			if Vision.sees_company(state, ctx, here, sight(state, ctx, p)):
				g.last = [cp.x, cp.y]
				g.seen = h
			if h - float(g.seen) > float(r.lose_track_hours):
				Chronicle.add(state, ctx, "lost_track", {"id": p.id})
				set_goal(p, {"kind": "investigate", "at": g.last, "until": h + float(r.wait_hours)})
				return
			if p.path.is_empty() or int(state.ticks) % 4 == 0:
				head_to(state, ctx, p, Vector2(g.last[0], g.last[1]))
			walk(ctx, p, dt, _speed(ctx, p))
		"raid":
			var s := Settlements.by_id(state, g.village)
			if s.is_empty() or s.situation == "burnt":
				_back_to_work(state, ctx, p)
				return
			if g.get("muster", false):     # R5B: a raid is made up at the fort first, out of the men it really has
				if p.path.is_empty() and p.dest == null:
					head_to(state, ctx, p, ctx.region.site_pos(p.home))
				if walk(ctx, p, dt, _speed(ctx, p)):
					var f := fort(state, p.home)
					var more := clampi(int(ctx.rules.valley.raid_men[g.raid]) - int(p.men), 0, maxi(0, int(f.garrison) - int(ctx.rules.forts.patrol_min_garrison)))
					f.garrison = int(f.garrison) - more
					p.men = int(p.men) + more
					set_goal(p, {"kind": "raid", "village": g.village, "raid": g.raid, "ends": null})
			elif g.ends == null:
				if p.path.is_empty() and p.dest == null:
					head_to(state, ctx, p, ctx.region.site_pos(g.village))
				if walk(ctx, p, dt, _speed(ctx, p)):
					g.ends = h + float(r.raid_hours)
					s.raid.state = "underway"
					Chronicle.add(state, ctx, "raid_start", {"id": s.id, "by": p.id, "kind": g.raid})
					var on := Garrison.fit_guards(state, ctx, s.id).size()
					if on > 0:
						Chronicle.add(state, ctx, "garrison_attacked", {"id": s.id, "n": on, "romans": int(p.men), "hours": roundi(float(r.raid_hours))})
			elif h >= float(g.ends) and not Garrison.defend(state, ctx, p, s, g.raid):
				raid_over(state, ctx, p, s, g.raid)
		"return":
			if p.path.is_empty() and p.dest == null:
				head_to(state, ctx, p, ctx.region.site_pos(p.home))
			if walk(ctx, p, dt, _speed(ctx, p)):
				if Vision._loaded(p):   # tribute collectors home: the fort eats the village's food
					var hf := fort(state, p.home)
					hf.food = float(hf.food) + float(p.cargo.food)
					Chronicle.add(state, ctx, "tribute_delivered", {"id": p.id, "to": p.home, "from": p.cargo.get("from", "")})
					p.cargo = {"food": 0, "silver": 0, "items": []}
				if p.kind == "praetor" and ctx.rules.has("logistics"):
					_resupply_from_fort(state, ctx, p, fort(state, p.home))
				if p.kind == "patrol" and ctx.rules.forts.has("reserve") and not _refit(state, ctx, p):
					return
				if p.kind == "praetor" and not War.on(state) and (not band_at_least(ctx, state, "castigo") or g.get("sortie_over", false)):
					p.active = false
					set_goal(p, {"kind": "idle"})
					state.rome.praetor_next_day = Clock.day_of(state.hours) + int(ctx.rules.praetor.rest_days)
					Chronicle.add(state, ctx, "praetor_home", {})
				else:
					set_goal(p, {"kind": "rest", "until": h + float(r.rest_hours)})
		"rest":
			if h >= float(g.until):
				_back_to_work(state, ctx, p)
		"muster":   # R2: the heralds go first; the column follows a day later
			if h >= float(g.until):
				set_goal(p, {"kind": "march", "village": g.village})
		"march":
			if p.path.is_empty() and p.dest == null:
				head_to(state, ctx, p, ctx.region.site_pos(g.village))
			if walk(ctx, p, dt, _speed(ctx, p)):
				set_goal(p, {"kind": "demand", "village": g.village, "until": h + float(ctx.rules.war.demand_hours)})
				Settlements.by_id(state, g.village).raid = {"by": p.id, "kind": "siege", "state": "underway", "since": h}
				Chronicle.add(state, ctx, "war_demand", {"id": g.village})
		"demand":
			if h >= float(g.until):
				War.answer(state, ctx, p, g.village)
				_back_to_work(state, ctx, p)
		"hunt":
			var last: Variant = state.rome.last_sighting
			var at: Array = last.pos if last != null else [pos_of(p).x, pos_of(p).y]
			if p.path.is_empty() or int(state.ticks) % 8 == 0:
				head_to(state, ctx, p, Vector2(at[0], at[1]))
			walk(ctx, p, dt, _speed(ctx, p))
			if not band_at_least(ctx, state, "castigo"):
				_go_home(p)
			elif Clock.day_of(h) >= int(g.get("until_day", 1 << 30)):
				# The sortie is over: Rome has shown its force and the valley breathes a little.
				state.rome.attention = maxf(0.0, float(state.rome.attention) - float(ctx.rules.praetor.relief))
				set_goal(p, {"kind": "return", "sortie_over": true})


## A raid ends and the raiders go home with what they came for. `harm` (R5B, after a fight in the village): the share of the
## stores, the houses and the people they had, 0 to 1; without it, all of it.
static func raid_over(state: Dictionary, ctx: SimContext, p: Dictionary, s: Dictionary, kind: String, harm := {}) -> void:
	var taken := Settlements.raid_done(state, ctx, s, kind, harm)
	s.raid = null
	if not harm.get("saved", false):
		War.raided(state, ctx, s, kind)
	if kind == "punish":
		take_captives(state, ctx, s.id, float(harm.get("people", 1.0)))
	if p.kind == "praetor":   # V0.9d: a foraging column eats what it takes, on the spot
		supply(ctx, p).food = float(supply(ctx, p).food) + taken
		_ledger(state, "taken", taken)
		_back_to_work(state, ctx, p)
		return
	if kind == "tribute" or (kind == "requisition" and ctx.rules.has("logistics")):
		var tr: Dictionary = ctx.rules.tribute   # V0.9d: requisitioned food reaches the fort too
		var silver := roundi(int(s.families) / 10 * int(tr.silver_per_10_families) * float(harm.get("stores", 1.0))) if kind == "tribute" else 0
		p.cargo = {"food": snappedf(taken, 1.0), "silver": silver, "items": [], "from": s.id}
		_ledger(state, "taken", float(p.cargo.food))
	_go_home(p)


static func _patrol_spec(ctx: SimContext, p: Dictionary) -> Dictionary:
	for s in ctx.rules.patrols:
		if s.id == p.id:
			return s
	return {"men": 0}


## R2: a worn patrol is made up from its fort's garrison. If the fort cannot spare enough men it stands down until it
## can (`_reform`). Returns whether it still exists.
static func _refit(state: Dictionary, ctx: SimContext, p: Dictionary) -> bool:
	var f := fort(state, p.home)
	var full := int(_patrol_spec(ctx, p).men)
	if int(p.men) > full:      # R5B: back from a raid, the extra men stay in the fort
		f.garrison = int(f.garrison) + int(p.men) - full
		p.men = full
		return true
	var give := clampi(full - int(p.men), 0, maxi(0, int(f.garrison) - int(ctx.rules.forts.patrol_min_garrison)))
	if (int(p.men) + give) * 2 > full:
		f.garrison = int(f.garrison) - give
		p.men = int(p.men) + give
		return true
	f.garrison = int(f.garrison) + int(p.men)
	p.men = 0
	p.active = false
	set_goal(p, {"kind": "reform", "at": Clock.day_of(state.hours) + 1})
	Chronicle.add(state, ctx, "patrol_stood_down", {"id": p.id})
	return false


## R2: replacements are few and travel with the supply convoys: Rome's reserve for this valley is spent man by man.
static func reserve(state: Dictionary, ctx: SimContext) -> int:
	return int(state.rome.get("reserve", ctx.rules.forts.get("reserve", 0)))


static func _back_to_work(state: Dictionary, ctx: SimContext, p: Dictionary) -> void:
	if p.kind == "patrol" and ctx.rules.has("valley") and int(p.men) > int(_patrol_spec(ctx, p).men):
		_go_home(p)   # R5B: a raid called off takes its extra men back to the fort before it patrols again
		return
	if p.kind == "praetor":
		var at_home := pos_of(p).distance_to(ctx.region.site_pos(p.home)) <= 1.0
		if ctx.rules.has("logistics") and at_home and autonomy(ctx, p) < float(ctx.rules.logistics.low_days):
			set_goal(p, {"kind": "rest", "until": float(state.hours) + float(ctx.rules.patrol.rest_hours)})   # not out again unfed
			return
		if War.on(state):
			set_goal(p, War.order(state, ctx))
			return
		set_goal(p, {"kind": "hunt", "until_day": int(state.rome.get("praetor_until", 1 << 30))} if band_at_least(ctx, state, "pretor") else {"kind": "return"})
	else:
		set_goal(p, {"kind": "route"})


static func _go_home(p: Dictionary) -> void:
	set_goal(p, {"kind": "return"})


## Being seen makes Rome watchful, never punitive: sightings alone stop at rome.sighting_cap (deeds go past it).
static func sighting_gain(state: Dictionary, ctx: SimContext) -> void:
	var rr: Dictionary = ctx.rules.rome
	var room := float(rr.sighting_cap) - float(state.rome.attention)
	if room > 0.0:
		gain(state, ctx, "", minf(float(rr.sighting_attention), room))


## A Roman party sees the company: Rome is told; strong enough parties give chase, weak ones call others.
static func _spotted(state: Dictionary, ctx: SimContext, p: Dictionary) -> void:
	var cp := Vision.company_pos(state)
	var h := float(state.hours)
	var rr: Dictionary = ctx.rules.rome
	var last: Variant = state.rome.last_sighting
	var fresh: bool = last == null or h - float(last.h) >= float(rr.sighting_gap_hours)
	if fresh:
		sighting_gain(state, ctx)
		Chronicle.add(state, ctx, "spotted", {"by": p.id})
	state.rome.last_sighting = {"pos": [cp.x, cp.y], "h": h}
	if p.kind == "convoy":
		return
	var strong := float(p.men) >= float(ctx.rules.patrol.pursue_ratio) * Company.fit_count(state, ctx)
	if strong and not _too_hungry_to_chase(ctx, p):
		if p.goal.kind != "pursue":
			set_goal(p, {"kind": "pursue", "last": [cp.x, cp.y], "seen": h})
	elif fresh and band_at_least(ctx, state, "vigilancia"):   # once per new sighting; in routine times nobody marches out
		_call_help(state, ctx, p, cp)


## A column short of bread looks for bread first: a band in plain sight cannot lead it about until it starves.
static func _too_hungry_to_chase(ctx: SimContext, p: Dictionary) -> bool:
	return p.kind == "praetor" and ctx.rules.has("logistics") and autonomy(ctx, p) < float(ctx.rules.logistics.low_days)


static func _call_help(state: Dictionary, ctx: SimContext, from: Dictionary, at: Vector2) -> void:
	var r: Dictionary = ctx.rules.patrol
	for o in state.romans:
		if o.active and o.kind == "patrol" and o.goal.kind == "route" and pos_of(o).distance_to(at) <= float(r.investigate_km):
			set_goal(o, {"kind": "investigate", "at": [at.x, at.y], "until": float(state.hours) + float(r.investigate_hours)})
			Chronicle.add(state, ctx, "investigate", {"id": o.id, "called_by": from.id})


static func _convoy(state: Dictionary, ctx: SimContext, p: Dictionary, dt: float) -> void:
	var g: Dictionary = p.goal
	var h := float(state.hours)
	match g.kind:
		"prepare":
			if h >= float(g.until):
				set_goal(p, {"kind": "travel"})
				Chronicle.add(state, ctx, "convoy_left", {"id": p.id, "to": p.to})
		"travel":
			if p.path.is_empty() and p.dest == null:
				head_to(state, ctx, p, Vector2(p.rv[0], p.rv[1]) if p.has("rv") else ctx.region.site_pos(p.to))
			if h - float(g.get("rut_h", -99.0)) >= float(ctx.rules.traces.rut_hours):
				g.rut_h = h
				Exploration.leave_trace(state, ctx, "ruts", pos_of(p), {"id": p.id, "to": p.to})
			if walk(ctx, p, dt, _speed(ctx, p)):
				if p.has("rv") and _hand_over(state, ctx, p):
					return   # food left over: the convoy goes on to its fort with it
				var f := fort(state, p.to)
				f.food = float(f.food) + float(p.cargo.food)
				_ledger(state, "convoyed", float(p.cargo.food))
				if int(p.get("recruits", 0)) > 0:
					var fresh := mini(int(p.recruits), int(p.men))
					p.men = int(p.men) - fresh
					f.garrison = int(f.garrison) + fresh
					p.erase("recruits")
					Chronicle.add(state, ctx, "replacements", {"id": f.id, "n": fresh})
				p.cargo = {"food": 0, "silver": 0, "items": []}
				f.convoy_due = false
				Chronicle.add(state, ctx, "convoy_arrived", {"id": p.id, "to": p.to})
				set_goal(p, {"kind": "back"})
		"back":
			if p.path.is_empty() and p.dest == null:
				head_to(state, ctx, p, ctx.region.site_pos("depot"))
			if walk(ctx, p, dt, _speed(ctx, p)):
				if ctx.rules.has("logistics") and float(p.cargo.get("food", 0.0)) > 0.0:   # V0.9d: unloaded, not lost
					state.rome.depot_food = depot_food(state, ctx) + float(p.cargo.food)
					p.cargo.food = 0.0
				set_goal(p, {"kind": "idle"})


## Loads a convoy at the depot: cargo from rules, escort grows with Rome's attention. V0.9d: the food comes out of the
## depot's stock (never more than it holds); `for_party` sends it to a field column instead (only the food it lacks).
static func load_convoy(state: Dictionary, ctx: SimContext, p: Dictionary, for_party: Dictionary = {}) -> void:
	var spec: Dictionary = {}
	for c in ctx.rules.convoys:
		if c.id == p.id:
			spec = c
	var bonus: Dictionary = ctx.rules.convoy.escort_bonus
	p.men = int(spec.men) + int(bonus.get(band(ctx, float(state.rome.attention)), 0))
	var m: Dictionary = SimRng.weighted(state, ctx.rules.convoy_manifests)
	p.manifest = m.id
	var food := float(roundi(float(spec.food) * float(m.food_mult)))
	if ctx.rules.forts.has("magazine_cap") and for_party.is_empty():   # R3: a full fort asks for men, not for more bread
		food = minf(food, maxf(float(ctx.rules.forts.cart_min), float(ctx.rules.forts.magazine_cap) - float(fort(state, p.to).food)))
	if ctx.rules.has("logistics"):
		var lg: Dictionary = ctx.rules.logistics
		if Clock.day_of(state.hours) < int(state.rome.get("route_guard_until", -1)):
			p.men = int(p.men) + int(lg.route_guard_bonus)   # Rome lost a convoy lately: more spears on the road
		p.erase("for")
		p.erase("rv")
		if not for_party.is_empty():
			var sp := supply(ctx, for_party)
			food = maxf(0.0, ceilf(float(sp.carry) - float(sp.food)))
			p["for"] = for_party.id
			p.rv = for_party.pos.duplicate()
		food = minf(food, depot_food(state, ctx))
		state.rome.depot_food = depot_food(state, ctx) - food
		p.men = int(p.men) + War.escort(state, ctx)
		_ledger(state, "convoys", 1.0)
	p.erase("recruits")
	if ctx.rules.forts.has("reserve") and for_party.is_empty():
		var missing := int(ctx.rules.forts[p.to].garrison) - int(fort(state, p.to).garrison)
		var fresh := clampi(missing, 0, mini(int(ctx.rules.forts.reserve_per_convoy), reserve(state, ctx)))
		if fresh > 0:
			p.recruits = fresh
			p.men = int(p.men) + fresh
			state.rome.reserve = reserve(state, ctx) - fresh
	p.cargo = {"food": food, "silver": roundi(float(spec.silver) * float(m.silver_mult)),
		"items": spec.items.duplicate() + m["items"]}
	p.pos = [ctx.region.site_pos("depot").x, ctx.region.site_pos("depot").y]
	p.active = true
	set_goal(p, {"kind": "prepare", "until": float(state.hours) + float(ctx.rules.convoy.prepare_hours)})


# --- daily strategy -------------------------------------------------------------------------------------------------

## Every day: forts eat and call convoys, broken units re-form, attention decays, Rome punishes and hunts.
static func day(state: Dictionary, ctx: SimContext) -> void:
	var d := Clock.day_of(state.hours)
	var fr: Dictionary = ctx.rules.forts
	if ctx.rules.has("logistics"):
		_logistics_day(state, ctx)
	for f in state.forts:
		var eat := fort_eat(ctx, f)
		if ctx.rules.has("logistics"):
			_ledger(state, "eaten", minf(eat, maxf(0.0, float(f.food))))
		f.food = float(f.food) - eat
		if float(f.food) <= 0.0:
			f.food = 0.0
			f.garrison = maxi(0, int(f.garrison) - int(fr.starve_desert_day))
			Chronicle.add(state, ctx, "fort_starving", {"id": f.id})
			Exploration.leave_trace(state, ctx, "deserters", ctx.region.site_pos(f.id) + Vector2(-1.5, 1.0), {"id": f.id})
			_requisition(state, ctx, f)
		var days_left := float(f.food) / maxf(0.1, eat)
		# R2: in the valley the fort also stocks bread for the praetor's coming and asks for the men it has lost
		var wanted: bool = fr.has("magazine") and (float(f.food) < float(fr.magazine) \
				or int(f.garrison) < int(fr[f.id].garrison) and reserve(state, ctx) > 0)
		if (days_left < float(fr.convoy_below_days) or wanted) and not f.convoy_due:
			for p in state.romans:
				if p.kind == "convoy" and p.to == f.id and p.goal.kind == "idle" and d >= int(p.get("ready_day", 0)):
					load_convoy(state, ctx, p)
					f.convoy_due = true
					Chronicle.add(state, ctx, "convoy_ordered", {"id": p.id, "to": f.id})
	for p in state.romans:
		if p.kind == "patrol" and not p.active and d >= int(p.goal.get("at", 0)):
			_reform(state, ctx, p)
		elif p.kind == "convoy" and not p.active and d >= int(p.goal.get("until_day", 0)):
			if ctx.rules.has("logistics"):
				_ledger(state, "lost", float(p.cargo.get("food", 0.0)))   # what the wrecked convoy still had is gone
			p.active = true
			p.men = 0
			p.cargo = {"food": 0, "silver": 0, "items": []}
			p.pos = [ctx.region.site_pos("depot").x, ctx.region.site_pos("depot").y]
			set_goal(p, {"kind": "idle"})
			Chronicle.add(state, ctx, "convoy_rebuilt", {"id": p.id})
	# Alarm is hard to sustain: besides the campaign's flat decay, a share of the attention fades every day.
	var decay := 1.0 / float(ctx.campaign.rome.attention_decay_days) + float(state.rome.attention) * float(ctx.rules.rome.decay_share)
	var last: Variant = state.rome.last_sighting
	if last == null or float(state.hours) - float(last.h) >= 24.0:
		decay += float(ctx.rules.rome.quiet_decay)   # a band that lies low for a day is soon half-forgotten
	state.rome.attention = maxf(0.0, float(state.rome.attention) - decay)
	_punish(state, ctx, d)
	if not War.on(state):   # R2: the campaign announces its levies and brings its own praetor
		_tribute(state, ctx, d)
		_praetor(state, ctx)


## Food a fort eats per day (the high fort, far from the road, eats more: fort_profiles.eat_mult).
static func fort_eat(ctx: SimContext, f: Dictionary) -> float:
	var mult := float(ctx.rules.get("fort_profiles", {}).get(f.id, {}).get("eat_mult", 1.0))
	return float(f.garrison) / 10.0 * float(ctx.rules.forts.food_per_10_men_day) * mult


## Tribute (communities.js TRIBUTE): every `days`, each fort sends a patrol to collect from one village, whether or not
## the company has done anything. The village is weighted by its profile's tribute_weight.
static func _tribute(state: Dictionary, ctx: SimContext, d: int) -> void:
	var t: Dictionary = ctx.campaign.rome.tribute
	if not state.rome.has("tribute_day"):
		state.rome.tribute_day = {}
	for f in state.forts:
		var due := int(state.rome.tribute_day.get(f.id, ctx.rules.tribute.first_day.get(f.id, 0)))
		if d < due:
			continue
		var targets := []
		var reach := float(ctx.rules.tribute.get("range_km", INF))   # remote villages are beyond the collectors' reach
		for s in state.settlements:
			var w := float(Settlements.profile(ctx, s.id).get("tribute_weight", 1.0))
			if w > 0.0 and s.raid == null and s.situation != "burnt" and s.kind != "castro" \
					and ctx.region.site_pos(s.id).distance_to(ctx.region.site_pos(f.id)) <= reach:
				targets.append({"id": s.id, "weight": w})
		var collector := {}
		for p in state.romans:
			if p.active and p.kind == "patrol" and p.home == f.id and p.goal.kind in ["route", "rest"] and not Vision._loaded(p):
				collector = p
				break
		if targets.is_empty() or collector.is_empty():
			continue   # try again tomorrow
		state.rome.tribute_day[f.id] = d + int(t.days)
		_send_raid(state, ctx, collector, Settlements.by_id(state, SimRng.weighted(state, targets).id), "tribute")


static func _reform(state: Dictionary, ctx: SimContext, p: Dictionary) -> void:
	var f := fort(state, p.home)
	var spec: Dictionary = {}
	for s in ctx.rules.patrols:
		if s.id == p.id:
			spec = s
	if int(f.garrison) < int(ctx.rules.forts.patrol_min_garrison) + int(spec.men):
		return
	f.garrison = int(f.garrison) - int(spec.men)
	p.men = int(spec.men)
	p.active = true
	p.pos = [ctx.region.site_pos(p.home).x, ctx.region.site_pos(p.home).y]
	set_goal(p, {"kind": "route"})
	Chronicle.add(state, ctx, "patrol_reformed", {"id": p.id})


## A starving fort sends its patrol to take food from the nearest settlement.
static func _requisition(state: Dictionary, ctx: SimContext, f: Dictionary) -> void:
	for p in state.romans:
		if p.active and p.kind == "patrol" and p.home == f.id and p.goal.kind in ["route", "rest"]:
			var target := _nearest_settlement(state, ctx, ctx.region.site_pos(f.id))
			if not target.is_empty():
				_send_raid(state, ctx, p, target, "requisition")
			return


static func _nearest_settlement(state: Dictionary, ctx: SimContext, from: Vector2) -> Dictionary:
	var best := {}
	var bd := INF
	for s in state.settlements:
		if s.situation == "burnt" or s.raid != null or s.kind == "castro":
			continue
		var d := from.distance_to(ctx.region.site_pos(s.id))
		if d < bd:
			bd = d
			best = s
	return best


static func _send_raid(state: Dictionary, ctx: SimContext, p: Dictionary, s: Dictionary, kind: String) -> void:
	set_goal(p, {"kind": "raid", "village": s.id, "raid": kind, "ends": null})
	if p.kind == "patrol" and ctx.rules.get("valley", {}).has("raid_men"):
		p.goal["muster"] = true
	s.raid = {"by": p.id, "kind": kind, "state": "coming", "since": state.hours}
	Chronicle.add(state, ctx, "threat", {"id": s.id, "by": p.id, "kind": kind})


## From the castigo band, every few days Rome punishes the settlement that helped Viriato most recently.
static func _punish(state: Dictionary, ctx: SimContext, d: int) -> void:
	if not band_at_least(ctx, state, "castigo"):
		return
	if d - int(state.rome.last_punish_day) < int(ctx.rules.rome.punish_gap_days):
		return
	var suspect := {}
	for s in state.settlements:
		if s.raid != null or s.situation == "burnt" or d - int(s.helped_day) > int(ctx.campaign.rome.suspect_days):
			continue
		if suspect.is_empty() or int(s.helped_day) > int(suspect.helped_day):
			suspect = s
	if suspect.is_empty():
		return
	var sp := ctx.region.site_pos(suspect.id)
	var best := {}
	for p in state.romans:
		if p.active and p.kind == "patrol" and p.goal.kind in ["route", "rest"]:
			if best.is_empty() or pos_of(p).distance_to(sp) < pos_of(best).distance_to(sp):
				best = p
	if best.is_empty():
		return
	state.rome.last_punish_day = d
	_send_raid(state, ctx, best, suspect, "punish")


static func _praetor(state: Dictionary, ctx: SimContext) -> void:
	var p := party(state, ctx.rules.praetor.id)
	var d := Clock.day_of(state.hours)
	if not p.active and band_at_least(ctx, state, "pretor") and d >= int(state.rome.get("praetor_next_day", 0)):
		if ctx.rules.has("logistics"):
			_resupply_from_fort(state, ctx, p, fort(state, p.home))
			if autonomy(ctx, p) < float(ctx.rules.logistics.low_days):
				return   # the fort cannot feed a sortie yet: wait for its convoy
			state.intel.praetor_losses = 0.0   # the company's tally of what this sortie has lost
		p.active = true
		p.pos = [ctx.region.site_pos(p.home).x, ctx.region.site_pos(p.home).y]
		state.rome.praetor_until = d + int(ctx.rules.praetor.sortie_days)
		set_goal(p, {"kind": "hunt", "until_day": state.rome.praetor_until})
		Chronicle.add(state, ctx, "praetor_out", {})



# --- logistics (V0.9d) ----------------------------------------------------------------------------------------------
# Food has one source outside the valley (the province feeds the depot) and moves only by transfer: depot -> convoy ->
# fort or column, village -> tribute/requisition -> fort or column. It leaves by being eaten, burnt or captured.
# state.rome.ledger keeps the running totals (province, taken, convoyed, delivered, eaten, lost, convoys, breakoffs).

static func _ledger(state: Dictionary, key: String, amount: float) -> void:
	if not state.rome.has("ledger"):
		state.rome.ledger = {}
	state.rome.ledger[key] = float(state.rome.ledger.get(key, 0.0)) + amount


## Food the depot holds (older saves have none recorded: they start with logistics.depot_start).
static func depot_food(state: Dictionary, ctx: SimContext) -> float:
	if not state.rome.has("depot_food"):
		state.rome.depot_food = float(ctx.rules.logistics.depot_start)
	return float(state.rome.depot_food)


## Food a party eats per day at what it is doing now.
static func party_eat(ctx: SimContext, p: Dictionary) -> float:
	var kind: String = p.goal.kind
	var mult := float(ctx.rules.logistics.eat_mult.get(kind, 1.0))
	return float(p.men) / 10.0 * float(ctx.rules.forts.food_per_10_men_day) * mult


## Days the column can keep the field at hunting pace with what it carries.
static func autonomy(ctx: SimContext, p: Dictionary) -> float:
	var lg: Dictionary = ctx.rules.logistics
	var hunt := float(p.men) / 10.0 * float(ctx.rules.forts.food_per_10_men_day) * float(lg.eat_mult.hunt)
	return float(supply(ctx, p).food) / maxf(0.1, hunt)


## The column's supplies {food, carry, from, state, convoy}. A save from before V0.9d has none: a column already out
## starts full (it left its fort fed), one at home starts empty and loads from its fort like any sortie.
static func supply(ctx: SimContext, p: Dictionary) -> Dictionary:
	if not p.has("supply"):
		var lg: Dictionary = ctx.rules.logistics
		var carry := float(lg.carry_days) * float(ctx.rules.praetor.men) / 10.0 * float(ctx.rules.forts.food_per_10_men_day) * float(lg.eat_mult.hunt)
		p.supply = {"food": carry if p.active else 0.0, "carry": carry, "from": p.home, "state": "supplied", "convoy": ""}
	return p.supply


## Loads the column from a fort's stores (a real transfer), leaving the fort fort_keep_days of its own food.
static func _resupply_from_fort(state: Dictionary, ctx: SimContext, p: Dictionary, f: Dictionary) -> float:
	if f.is_empty():
		return 0.0
	var sp := supply(ctx, p)
	var keep := float(ctx.rules.logistics.fort_keep_days) * fort_eat(ctx, f)
	var take := maxf(0.0, minf(float(sp.carry) - float(sp.food), float(f.food) - keep))
	f.food = float(f.food) - take
	sp.food = float(sp.food) + take
	sp.from = f.id
	# Deliberate abstraction (no Roman equipment economy yet): the column's armoury refits in full whenever it is resupplied
	# at its own fort (arrival home, sortie start, resting there), and never in the field. Only a column that has lost arms
	# has a record to refit. Arms the company carried off stay taken; Rome does not count what the fort spends on the refit.
	if p.has("arms"):
		p.arms = (ctx.rules.raid.armoury as Array).duplicate()
	if autonomy(ctx, p) >= float(ctx.rules.logistics.low_days):
		sp.state = "supplied"
	return take


## A supply convoy reaches its meeting point. The column takes what it can carry if it is there; the rest goes on to the
## convoy's fort. Returns true when food is left over (the convoy keeps travelling).
static func _hand_over(state: Dictionary, ctx: SimContext, cv: Dictionary) -> bool:
	var col := party(state, str(cv.get("for", "")))
	cv.erase("for")
	cv.erase("rv")
	if not col.is_empty() and col.active and pos_of(col).distance_to(pos_of(cv)) <= 3.0:
		var sp := supply(ctx, col)
		var took := minf(float(cv.cargo.food), maxf(0.0, float(sp.carry) - float(sp.food)))
		sp.food = float(sp.food) + took
		cv.cargo.food = float(cv.cargo.food) - took
		_ledger(state, "delivered", took)
		if sp.convoy == cv.id:
			sp.convoy = ""
		Chronicle.add(state, ctx, "supply_delivered", {"id": cv.id})
	if float(cv.cargo.food) > 0.0:
		cv.path = []
		cv.dest = null
		return true
	cv.cargo = {"food": 0, "silver": 0, "items": []}
	set_goal(cv, {"kind": "back"})
	return false


## Every day: the province feeds the depot, the column eats and decides.
static func _logistics_day(state: Dictionary, ctx: SimContext) -> void:
	var lg: Dictionary = ctx.rules.logistics
	var inflow := minf(float(lg.depot_inflow_day), float(lg.depot_cap) - depot_food(state, ctx))
	if inflow > 0.0:
		state.rome.depot_food = depot_food(state, ctx) + inflow
		_ledger(state, "province", inflow)
	var p := party(state, ctx.rules.praetor.id)
	if p.is_empty() or not p.active:
		return
	var sp := supply(ctx, p)
	var eat := minf(float(sp.food), party_eat(ctx, p))
	sp.food = float(sp.food) - eat
	_ledger(state, "eaten", eat)
	_ledger(state, "column_eaten", eat)
	logistics(state, ctx, p)


## The column's logistic decision, from what Rome itself knows: its own stores, whether its convoy is still on the road,
## the villages around it. Never from where the company is. Also called when Rome sees its stores burn.
static func logistics(state: Dictionary, ctx: SimContext, p: Dictionary) -> void:
	if not ctx.rules.has("logistics") or p.is_empty() or not p.active or p.kind != "praetor":
		return
	var lg: Dictionary = ctx.rules.logistics
	var sp := supply(ctx, p)
	var h := float(state.hours)
	var g: Dictionary = p.goal
	var cur: Dictionary = g.resume if g.kind == "camp" else g   # a camped column acts at dawn
	if cur.kind == "return" and cur.get("supply", false) and autonomy(ctx, p) >= float(lg.low_days):
		sp.state = "supplied"   # broke off hungry, then fed (a late convoy, a village): back to the hunt
		_decide(p, g, _field_order(state, ctx))
		return
	if cur.kind in ["return", "raid", "demand"] or cur.kind == "pursue" and not _too_hungry_to_chase(ctx, p):
		return   # already going home, foraging, or after the company: decided tomorrow
	var at_home := pos_of(p).distance_to(ctx.region.site_pos(p.home)) <= 1.0
	if at_home:
		_resupply_from_fort(state, ctx, p, fort(state, p.home))
	var days := autonomy(ctx, p)
	var cv := party(state, str(sp.get("convoy", "")))
	var coming: bool = not cv.is_empty() and str(cv.get("for", "")) == p.id and cv.goal.kind in ["prepare", "travel"] and Vision._loaded(cv)
	if not coming:
		sp.convoy = ""
	if days >= float(lg.low_days):
		sp.state = "supplied"
		if cur.kind == "await":
			_decide(p, g, _field_order(state, ctx))
		return
	if at_home:
		return   # resting at its fort until the fort can feed it (Rome._back_to_work)
	if days < float(lg.critical_days) and not (coming and cv.goal.kind == "travel"):
		_break_off(state, ctx, p, g)   # a convoy already on the road is worth a hungry day's wait
		return
	if coming:
		if cur.kind != "await":
			_decide(p, g, {"kind": "await", "until": h + float(lg.await_hours)})
			sp.state = "awaiting"
			Chronicle.add(state, ctx, "praetor_awaits", {})
			return
		if h < float(cur.until):
			return
	elif sp.convoy == "" and cur.kind != "await":
		var free: Array = state.romans.filter(func(o): return o.kind == "convoy" and o.active and o.goal.kind == "idle" \
				and Clock.day_of(h) >= int(o.get("ready_day", 0)))
		free.sort_custom(func(a, b): return a.to == p.home and b.to != p.home)   # its own fort's convoy first
		for o in free:
			if depot_food(state, ctx) >= 1.0:
				load_convoy(state, ctx, o, p)
				sp.convoy = o.id
				_decide(p, g, {"kind": "await", "until": h + float(lg.await_hours)})
				sp.state = "awaiting"
				Chronicle.add(state, ctx, "supply_convoy_ordered", {"id": o.id})
				return
	var s := _forage_target(state, ctx, pos_of(p))
	if s.is_empty():
		_break_off(state, ctx, p, g)
		return
	sp.state = "foraging"
	set_goal(p, {"kind": "raid", "village": s.id, "raid": "requisition", "ends": null})
	s.raid = {"by": p.id, "kind": "requisition", "state": "coming", "since": state.hours}
	Chronicle.add(state, ctx, "threat", {"id": s.id, "by": p.id, "kind": "requisition"})


static func _field_order(state: Dictionary, ctx: SimContext) -> Dictionary:
	return War.order(state, ctx) if War.on(state) else {"kind": "hunt", "until_day": int(state.rome.get("praetor_until", 1 << 30))}


## Sets the column's next goal now, or at dawn when it is camped.
static func _decide(p: Dictionary, g: Dictionary, next: Dictionary) -> void:
	if g.kind == "camp":
		g.resume = next
	else:
		set_goal(p, next)


static func _break_off(state: Dictionary, ctx: SimContext, p: Dictionary, g: Dictionary) -> void:
	supply(ctx, p).state = "returning"
	_decide(p, g, {"kind": "return", "sortie_over": true, "supply": true})
	_ledger(state, "breakoffs", 1.0)
	Chronicle.add(state, ctx, "praetor_breaks_off", {})


## The nearest village within forage_km that has food to spare and is not already being raided.
static func _forage_target(state: Dictionary, ctx: SimContext, from: Vector2) -> Dictionary:
	var best := {}
	var bd := float(ctx.rules.logistics.forage_km)
	for s in state.settlements:
		if s.situation == "burnt" or s.raid != null or s.kind == "castro" or Settlements.spare_food(s) <= 0.0:
			continue
		var d := from.distance_to(ctx.region.site_pos(s.id))
		if d <= bd:
			bd = d
			best = s
	return best


## Consolidation: the arms the praetor's camp holds, a persistent stock. Lazily set to the armoury in the rules (also for
## saves made before it existed); a raid takes from it, and only a refit at the column's fort restores it.
static func arms(ctx: SimContext, p: Dictionary) -> Array:
	if not p.has("arms"):
		p.arms = (ctx.rules.get("raid", {}).get("armoury", []) as Array).duplicate()
	return p.arms


## Consolidation: men the praetor holds, by village ({id: n}), taken only when a punitive raid ends (`take_captives`).
## Saves made before the record existed hold what the old rule implied: captives_per_punished per punished village.
static func captives_held(state: Dictionary, ctx: SimContext) -> Dictionary:
	if not state.rome.has("captives"):
		var rr: Dictionary = ctx.rules.get("raid", {})
		state.rome.captives = {}
		var room := int(rr.get("max_captives", 0))
		for s in state.settlements:
			if s.situation == "punished" and room > 0:
				state.rome.captives[s.id] = mini(room, int(rr.get("captives_per_punished", 0)))
				room -= int(state.rome.captives[s.id])
	return state.rome.captives


## A punitive raid on `id` ends: the praetor takes captives_per_punished of its men, up to max_captives held in all.
static func take_captives(state: Dictionary, ctx: SimContext, id: String, share := 1.0) -> void:
	var rr: Dictionary = ctx.rules.get("raid", {})
	var held := captives_held(state, ctx)
	var total := 0
	for k in held:
		total += int(held[k])
	var n := mini(ceili(int(rr.get("captives_per_punished", 0)) * share), int(rr.get("max_captives", 0)) - total)
	if n > 0:
		held[id] = int(held.get(id, 0)) + n


## Food the camp's stores hold (what a night raid could burn): a share of what the column carries.
static func camp_stores(ctx: SimContext, p: Dictionary) -> int:
	if not ctx.rules.has("logistics") or p.kind != "praetor":
		return -1
	return floori(float(supply(ctx, p).food) * float(ctx.rules.logistics.camp_stores_share))


## The column's stores burn (a raid result, applied once by Encounters). Never more than it has. Rome saw the fire, so
## it reconsiders at once. Returns the food actually lost.
static func supplies_burnt(state: Dictionary, ctx: SimContext, p: Dictionary, amount: float) -> float:
	if not ctx.rules.has("logistics") or p.kind != "praetor":
		return 0.0
	var sp := supply(ctx, p)
	var lost := clampf(amount, 0.0, float(sp.food))
	sp.food = float(sp.food) - lost
	_ledger(state, "lost", lost)
	state.intel.praetor_losses = float(state.intel.get("praetor_losses", 0.0)) + lost
	logistics(state, ctx, p)
	return lost


## A convoy's cargo is gone (captured or destroyed). Rome learns it on that road, so the next convoys go better guarded.
static func convoy_lost(state: Dictionary, ctx: SimContext, cv: Dictionary) -> void:
	if not ctx.rules.has("logistics"):
		return
	var food := float(cv.cargo.get("food", 0.0))
	_ledger(state, "lost", food)
	if str(cv.get("for", "")) == ctx.rules.praetor.id:
		state.intel.praetor_losses = float(state.intel.get("praetor_losses", 0.0)) + food
	cv.erase("for")
	cv.erase("rv")
	state.rome.route_guard_until = Clock.day_of(state.hours) + int(ctx.rules.logistics.route_guard_days)
	cv.ready_day = Clock.day_of(state.hours) + int(ctx.rules.logistics.regroup_days)   # the survivors regroup first
	Chronicle.add(state, ctx, "route_guarded", {"id": cv.id})


## What the company can tell of a column's supplies: {id, sure}. Behaviour seen (or reported) is confirmed; otherwise
## it is an estimate from the losses the company itself inflicted this sortie. Never reads the column's stores.
static func supply_read(state: Dictionary, ctx: SimContext, p: Dictionary) -> Dictionary:
	if not ctx.rules.has("logistics") or p.kind != "praetor":
		return {}
	var g: Dictionary = p.goal
	var cur: Dictionary = g.resume if g.kind == "camp" else g
	if cur.kind == "raid" and cur.get("raid", "") == "requisition":
		return {"id": "foraging", "sure": true}
	if cur.kind == "return":
		return {"id": "retreating", "sure": g.kind != "camp"}
	if cur.kind == "await":
		return {"id": "awaiting", "sure": g.kind == "await"}
	var carry := float(supply(ctx, p).carry)
	var reduced := float(state.intel.get("praetor_losses", 0.0)) >= float(ctx.rules.logistics.estimate_reduced_share) * carry
	return {"id": "reduced" if reduced else "well_supplied", "sure": false}
