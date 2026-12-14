class_name Rome
extends RefCounted
## Roman forts, patrols, supply convoys and the praetor's hunting column, and how Rome's attention (bands and gains
## from src/campaign/rome.js) changes its strategy. Every party has a goal; the map only draws what is simulated here.


static func party(state: Dictionary, id: String) -> Dictionary:
	for p in state.romans:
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
	return base * float(ctx.region.terrain_at(pos_of(p)).speed)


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


static func head_to(ctx: SimContext, p: Dictionary, to: Vector2) -> void:
	p.path = ctx.region.path(pos_of(p), to, "rom")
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
				_convoy(state, ctx, p, dt)


static func _soldiers(state: Dictionary, ctx: SimContext, p: Dictionary, dt: float) -> void:
	var here := pos_of(p)
	var g: Dictionary = p.goal
	var r: Dictionary = ctx.rules.patrol
	# Spotting the company changes the goal (a raid in progress is not abandoned).
	if g.kind != "raid" and g.kind != "rest" and Vision.sees_company(state, ctx, here, sight(state, ctx, p)):
		_spotted(state, ctx, p)
		g = p.goal
	var h := float(state.hours)
	match g.kind:
		"route":
			var route: Array = ctx.region.routes[p.route]
			if p.path.is_empty():
				p.wp = (int(p.wp) + 1) % route.size()
				head_to(ctx, p, Vector2(route[p.wp][0] + 0.5, route[p.wp][1] + 0.5))
			walk(ctx, p, dt, _speed(ctx, p))
		"investigate":
			if p.path.is_empty() and p.dest == null:
				head_to(ctx, p, Vector2(g.at[0], g.at[1]))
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
				head_to(ctx, p, Vector2(g.last[0], g.last[1]))
			walk(ctx, p, dt, _speed(ctx, p))
		"raid":
			var s := Settlements.by_id(state, g.village)
			if s.is_empty() or s.situation == "burnt":
				_back_to_work(state, ctx, p)
				return
			if g.ends == null:
				if p.path.is_empty() and p.dest == null:
					head_to(ctx, p, ctx.region.site_pos(g.village))
				if walk(ctx, p, dt, _speed(ctx, p)):
					g.ends = h + float(r.raid_hours)
					s.raid.state = "underway"
					Chronicle.add(state, ctx, "raid_start", {"id": s.id, "by": p.id, "kind": g.raid})
			elif h >= float(g.ends):
				Settlements.raid_done(state, ctx, s, g.raid)
				s.raid = null
				_go_home(p)
		"return":
			if p.path.is_empty() and p.dest == null:
				head_to(ctx, p, ctx.region.site_pos(p.home))
			if walk(ctx, p, dt, _speed(ctx, p)):
				if p.kind == "praetor" and not band_at_least(ctx, state, "castigo"):
					p.active = false
					set_goal(p, {"kind": "idle"})
					Chronicle.add(state, ctx, "praetor_home", {})
				else:
					set_goal(p, {"kind": "rest", "until": h + float(r.rest_hours)})
		"rest":
			if h >= float(g.until):
				_back_to_work(state, ctx, p)
		"hunt":
			var last: Variant = state.rome.last_sighting
			var at: Array = last.pos if last != null else [pos_of(p).x, pos_of(p).y]
			if p.path.is_empty() or int(state.ticks) % 8 == 0:
				head_to(ctx, p, Vector2(at[0], at[1]))
			walk(ctx, p, dt, _speed(ctx, p))
			if not band_at_least(ctx, state, "castigo"):
				_go_home(p)


static func _back_to_work(state: Dictionary, ctx: SimContext, p: Dictionary) -> void:
	if p.kind == "praetor":
		set_goal(p, {"kind": "hunt"} if band_at_least(ctx, state, "pretor") else {"kind": "return"})
	else:
		set_goal(p, {"kind": "route"})


static func _go_home(p: Dictionary) -> void:
	set_goal(p, {"kind": "return"})


## A Roman party sees the company: Rome is told; strong enough parties give chase, weak ones call others.
static func _spotted(state: Dictionary, ctx: SimContext, p: Dictionary) -> void:
	var cp := Vision.company_pos(state)
	var h := float(state.hours)
	var rr: Dictionary = ctx.rules.rome
	var last: Variant = state.rome.last_sighting
	if last == null or h - float(last.h) >= float(rr.sighting_gap_hours):
		gain(state, ctx, "", float(rr.sighting_attention))
		Chronicle.add(state, ctx, "spotted", {"by": p.id})
	state.rome.last_sighting = {"pos": [cp.x, cp.y], "h": h}
	if p.kind == "convoy":
		return
	var strong := float(p.men) >= float(ctx.rules.patrol.pursue_ratio) * Company.fit_count(state, ctx)
	if strong:
		if p.goal.kind != "pursue":
			set_goal(p, {"kind": "pursue", "last": [cp.x, cp.y], "seen": h})
	else:
		_call_help(state, ctx, p, cp)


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
				head_to(ctx, p, ctx.region.site_pos(p.to))
			if walk(ctx, p, dt, _speed(ctx, p)):
				var f := fort(state, p.to)
				f.food = float(f.food) + float(p.cargo.food)
				p.cargo = {"food": 0, "silver": 0, "items": []}
				f.convoy_due = false
				Chronicle.add(state, ctx, "convoy_arrived", {"id": p.id, "to": p.to})
				set_goal(p, {"kind": "back"})
		"back":
			if p.path.is_empty() and p.dest == null:
				head_to(ctx, p, ctx.region.site_pos("depot"))
			if walk(ctx, p, dt, _speed(ctx, p)):
				set_goal(p, {"kind": "idle"})


## Loads a convoy at the depot: cargo from rules, escort grows with Rome's attention.
static func load_convoy(state: Dictionary, ctx: SimContext, p: Dictionary) -> void:
	var spec: Dictionary = {}
	for c in ctx.rules.convoys:
		if c.id == p.id:
			spec = c
	var bonus: Dictionary = ctx.rules.convoy.escort_bonus
	p.men = int(spec.men) + int(bonus.get(band(ctx, float(state.rome.attention)), 0))
	p.cargo = {"food": spec.food, "silver": spec.silver, "items": spec.items.duplicate()}
	p.pos = [ctx.region.site_pos("depot").x, ctx.region.site_pos("depot").y]
	p.active = true
	set_goal(p, {"kind": "prepare", "until": float(state.hours) + float(ctx.rules.convoy.prepare_hours)})


# --- daily strategy -------------------------------------------------------------------------------------------------

## Every day: forts eat and call convoys, broken units re-form, attention decays, Rome punishes and hunts.
static func day(state: Dictionary, ctx: SimContext) -> void:
	var d := Clock.day_of(state.hours)
	var fr: Dictionary = ctx.rules.forts
	for f in state.forts:
		var eat := float(f.garrison) / 10.0 * float(fr.food_per_10_men_day)
		f.food = float(f.food) - eat
		if float(f.food) <= 0.0:
			f.food = 0.0
			f.garrison = maxi(0, int(f.garrison) - int(fr.starve_desert_day))
			Chronicle.add(state, ctx, "fort_starving", {"id": f.id})
			_requisition(state, ctx, f)
		var days_left := float(f.food) / maxf(0.1, eat)
		if days_left < float(fr.convoy_below_days) and not f.convoy_due:
			for p in state.romans:
				if p.kind == "convoy" and p.to == f.id and p.goal.kind == "idle":
					load_convoy(state, ctx, p)
					f.convoy_due = true
					Chronicle.add(state, ctx, "convoy_ordered", {"id": p.id, "to": f.id})
	for p in state.romans:
		if p.kind == "patrol" and not p.active and d >= int(p.goal.get("at", 0)):
			_reform(state, ctx, p)
		elif p.kind == "convoy" and not p.active and d >= int(p.goal.get("until_day", 0)):
			p.active = true
			p.men = 0
			p.cargo = {"food": 0, "silver": 0, "items": []}
			p.pos = [ctx.region.site_pos("depot").x, ctx.region.site_pos("depot").y]
			set_goal(p, {"kind": "idle"})
			Chronicle.add(state, ctx, "convoy_rebuilt", {"id": p.id})
	var decay := 1.0 / float(ctx.campaign.rome.attention_decay_days)
	state.rome.attention = maxf(0.0, float(state.rome.attention) - decay)
	_punish(state, ctx, d)
	_praetor(state, ctx)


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
	if not p.active and band_at_least(ctx, state, "pretor"):
		p.active = true
		p.pos = [ctx.region.site_pos(p.home).x, ctx.region.site_pos(p.home).y]
		set_goal(p, {"kind": "hunt"})
		Chronicle.add(state, ctx, "praetor_out", {})
