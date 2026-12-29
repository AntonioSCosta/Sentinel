class_name Danger
extends Node2D
## What the soldiers do to people, and what people do about it. On the plain every civilian acts for themselves: they run, hide,
## look for somebody, help, stand and fight, or cannot move; soldiers walk in from the ring and take whoever is nearest. In the
## wood soldiers keep watch and have to notice somebody first. The player can throw one man off for a moment, not win a battle.
## The outcome is written into the story as facts; words, sound and pictures are left to the game through `heard`.
## Not the battle of the main game: only its figures, its sounds and its rhythm (wind-up, blow, recovery) are used.

const MARCH := 40.0
const HUNT := 72.0            ## less than a man runs, more than one walks who is holding somebody up
const REACH := 17.0
const BLOW := 27.0            ## how far a blow lands
const HALF_CONE := 0.95       ## radians to each side of where the soldier faces
const NEAR := 30.0            ## closer than this they notice from any side
const AT_ONCE := 3            ## soldiers after the player and those with him at the same time; the others have others to take
const FIGHT := ["sling", "axe"]

var men: Array = []           ## soldiers: {p, g, mode, t, hp, face, notice, lost, target, leg, think, lure}
var folk: Array = []          ## civilians on their own: {p, id, nature, state, led, until, call, t, think}
var heard: Array = []         ## what the game should show or sound: [what, who or where, more]
var shots: Array = []         ## stones in the air: [from, to, seconds left]
var clock := 0.0
var grace := 0.0
var ease_off := 0             ## times struck down in this stretch: each makes them a little slower
var gap := Vector2.INF        ## the way out
var world: World
var story: Story
var me: Person
var _late: Array = []
var _rng := RandomNumberGenerator.new()
var _lured := false
var _me_safe := 0.0
var _shout := 0.0


func post(p_world: World, p_story: Story, p_me: Person) -> void:
	world = p_world; story = p_story; me = p_me
	men.clear(); folk.clear(); heard.clear(); shots.clear(); _late.clear()
	clock = 0.0; grace = 2.0; _lured = false; _me_safe = 0.0
	_rng.seed = 150
	gap = Vector2(world.map.gap[0], world.map.gap[1]) if world.map.has("gap") else Vector2.INF
	for g in story.guards:
		if g.map != story.beat().map or not story.holds(g.when): continue
		if g.has("late"): _late.append(g)
		else: _stand(g)
	for id in world.people:
		var p: Person = world.people[id]
		if not p.row.has("nature"): continue
		folk.append({"p": p, "id": id if story.people.has(id) and story.people[id].has("hp") else "", "nature": p.row.nature, "state": "free", "led": false, "knows": story.v.has("gap_known") and hash(id) % 2 == 0,
			"until": float(p.row.get("hold_out", 0)), "call": 1.5 + (hash(id) % 40) * 0.1, "t": 0.0, "think": 0.0})


func _stand(g: Dictionary) -> void:
	var p := Person.new()
	p.id = g.id
	p.dress(g.get("role", "legionario"), men.size() % 4)
	p.modulate = world.sky.tint
	p.position = Vector2(g.path[0][0], g.path[0][1])
	if g.get("face", "") == "l": p.left = true
	world.depth.add_child(p)
	if g.get("torch", false): world.light(Vector2(6, -16), 1.7, p)
	men.append({"p": p, "g": g, "mode": "go", "t": 0.0, "hp": 3, "face": Vector2.LEFT if p.left else Vector2.RIGHT, "notice": 0.0, "lost": 0.0, "target": null, "leg": 1 % g.path.size(), "think": men.size() * 0.07, "lure": 0.0})


## After the player was struck down: everybody back where they started, and a moment to get up.
func back_off() -> void:
	grace = 3.0
	ease_off += 1
	for m in men:
		if m.mode == "down": continue
		if m.mode == "hold": _let_go(m)
		m.p.position = Vector2(m.g.path[0][0], m.g.path[0][1])
		m.leg = 1 % m.g.path.size()
		m.notice = 0.0; m.lost = 0.0; m.target = null; m.mode = "go"; m.p.pose = ""


static func sees(from: Vector2, face: Vector2, sight: float, at: Vector2, hidden: bool) -> bool:
	var d := from.distance_to(at)
	if hidden: return d < 16.0
	return d < sight and (d < NEAR or absf(face.angle_to(at - from)) < HALF_CONE)


func on() -> bool:
	return not men.is_empty() or not folk.is_empty() or not _late.is_empty()


func sweep() -> bool:
	return story.beat().get("danger", "") == "sweep"


## One step of everybody. `hidden`: the player is in a thicket, or otherwise out of sight.
func step(dt: float, hidden: bool) -> void:
	clock += dt
	grace = maxf(0.0, grace - dt)
	_me_safe = maxf(0.0, _me_safe - dt)
	_shout = maxf(0.0, _shout - dt)
	for g in _late.duplicate():
		if clock >= float(g.late):
			_late.erase(g)
			_stand(g)
	if story.v.has("lured") and not _lured:
		_lured = true
		for m in men: if m.g.get("camp", false) and m.mode == "go": m.lure = 15.0
	for f in folk.duplicate(): _person(f, dt)
	for m in men.duplicate(): _soldier(m, dt, hidden)
	for p in world.followers(): _mate(p, dt)
	for s in shots.duplicate():
		s[2] -= dt
		if s[2] <= 0.0: shots.erase(s)
	if story.beat().get("by", "") == "danger" and _late.is_empty() and men.all(func(m): return m.mode == "down"): story.v.torches_gone = 1


# ─────────────────────────── soldiers ───────────────────────────

func _soldier(m: Dictionary, dt: float, hidden: bool) -> void:
	var p: Person = m.p
	if m.mode == "down": return
	if m.mode in ["stun", "rest", "hold", "wind"]:
		m.t -= dt
		if m.target != null and not is_instance_valid(m.target): m.target = null
		if m.mode == "rest" and m.t < 0.75 and p.pose == "strike": p.pose = ""
		if m.mode == "hold":
			if m.target == null or not _reachable(m.target):
				m.mode = "go"
				return
			m.target.shaking = 0.2
			p.shaking = 0.1
			p.face(m.target.position)
			if _is_fighter(m.target): _struggle(m)
		if m.t > 0.0: return
		match m.mode:
			"hold": _take(m)
			"wind": _blow(m)
			_:
				m.mode = "go"
				p.pose = ""
		return
	if sweep(): _hunt_all(m, dt, hidden)
	else: _keep_watch(m, dt, hidden)


func _reachable(p: Person) -> bool:
	return p == me or world.people.has(p.id) or folk.any(func(f): return f.p == p)


## Walks towards a place; closer in, straight at somebody.
func _go(m: Dictionary, to: Vector2, speed: float, dt: float) -> void:
	var p: Person = m.p
	m.face = p.position.direction_to(to)
	var by_step := speed / (1.0 + 0.15 * ease_off) * dt
	var was := p.position
	p.shift(world.glide(was, was.move_toward(to, by_step)))
	if p.position.distance_to(was) < by_step * 0.3 and was.distance_to(to) > 2.0:      # something stands between: round it
		var round_it := world.way(was, to, 30.0)
		if round_it.size() > 1: p.shift(was.move_toward(round_it[0] if was.distance_to(round_it[0]) > 3.0 else round_it[1], by_step))
	for o in men:      # they do not walk in one another
		if o.p == p or o.mode == "down": continue
		var by: Vector2 = p.position - o.p.position
		if by.length() < 19.0: p.position = world.glide(p.position, p.position + (by.normalized() if by != Vector2.ZERO else Vector2.DOWN) * 30.0 * dt)


## On the plain: takes whoever is nearest, and walks on into the ring when nobody is.
func _hunt_all(m: Dictionary, dt: float, hidden: bool) -> void:
	m.think -= dt
	if m.target != null and (not is_instance_valid(m.target) or not _reachable(m.target) or (m.target == me and (hidden or grace > 0.0))): m.target = null
	if m.think <= 0.0:
		m.think = 0.4
		m.target = _nearest_for(m, hidden)
	if m.target == null:
		var to := Vector2(m.g.path[m.leg][0], m.g.path[m.leg][1])
		_go(m, to, MARCH, dt)
		if m.p.position.distance_to(to) < 12.0: m.leg = (m.leg + 1) % m.g.path.size()
		return
	var d: float = m.p.position.distance_to(m.target.position)
	_go(m, m.target.position, HUNT if d < 130.0 else MARCH + 12.0, dt)
	if d < REACH: _reach(m)


func _nearest_for(m: Dictionary, hidden: bool) -> Person:
	var best: Person = null
	var least := 210.0
	var others := {}
	for o in men: if o != m and o.target != null and is_instance_valid(o.target) and o.mode != "down": others[o.target] = int(others.get(o.target, 0)) + 1
	var after_us := 0
	for p in others: if p == me or _is_mate(p): after_us += others[p]
	var from: Vector2 = m.p.position
	for f in folk:
		if f.state != "free" or clock < f.until or int(others.get(f.p, 0)) >= 2: continue
		var d: float = from.distance_to(f.p.position) + 90.0 * int(others.get(f.p, 0))
		if f.nature == "hide" and f.id == "" and clock < 38.0 and d > 26.0: continue
		if d < least: least = d; best = f.p
	if after_us >= AT_ONCE: return best
	for q in world.followers():
		if int(others.get(q, 0)) >= 2: continue
		var d := from.distance_to(q.position) + 70.0 * int(others.get(q, 0))
		if (not hidden or d < 24.0) and grace <= 0.0 and d < minf(least, 150.0): least = d; best = q
	if not hidden and grace <= 0.0 and int(others.get(me, 0)) < 2:
		var d := from.distance_to(me.position) + 60.0 * int(others.get(me, 0))
		if d < minf(least, 150.0): best = me
	return best


## In the wood: a round, or a post, and eyes. Notices, then comes; loses who gets out of sight.
func _keep_watch(m: Dictionary, dt: float, hidden: bool) -> void:
	var p: Person = m.p
	var at := me.position
	var sight := float(m.g.sight)
	var lit: bool = m.g.get("search", false) and not story.v.has("smothered") and p.position.distance_to(at) < 170.0     # a fire is seen from far
	var seen: bool = grace <= 0.0 and (lit or sees(p.position, m.face, sight, at, hidden)) and m.lure <= 0.0
	var near := 1.0 - clampf(p.position.distance_to(at) / sight, 0.0, 1.0)
	if seen: m.notice = minf(1.0, m.notice + dt * (0.5 + 1.5 * near) / (1.0 + 0.35 * ease_off))
	else: m.notice = maxf(0.0, m.notice - dt * 0.4)
	if m.notice >= 1.0:
		if m.lost <= 0.0: heard.append(["seen", p])
		m.lost = 3.0
	m.lost = maxf(0.0, m.lost - (0.0 if seen else dt))
	if m.lure > 0.0:
		m.lure -= dt
		var to := Vector2(world.map.lure[0], world.map.lure[1]) + Vector2(16, 8) * men.find(m)
		if p.position.distance_to(to) > 6.0: _go(m, to, 58.0, dt)
	elif m.lost > 0.0:
		var who := me
		for q in world.followers(): if p.position.distance_to(q.position) < p.position.distance_to(who.position) - 12.0: who = q
		m.target = who
		_go(m, who.position, HUNT, dt)
		if p.position.distance_to(who.position) < REACH: _reach(m)
	elif m.notice > 0.3:
		m.face = p.position.direction_to(at)     # stops and looks
		p.face(at)
	else:
		var to := Vector2(m.g.path[m.leg][0], m.g.path[m.leg][1])
		if p.position.distance_to(to) > 5.0: _go(m, to, float(m.g.speed), dt)
		elif m.g.path.size() == 1: m.face = Vector2.LEFT if m.g.get("face", "") == "l" else Vector2.RIGHT
		elif m.g.get("search", false) and m.leg == m.g.path.size() - 1: _gone(m)
		else: m.leg = (m.leg + 1) % m.g.path.size()
		if m.g.path.size() == 1 and p.position.distance_to(to) <= 5.0: p.left = m.g.get("face", "") == "l"


func _gone(m: Dictionary) -> void:
	men.erase(m)
	m.p.queue_free()


## Close enough to touch: a blow for who may hit back, hands for the others.
func _reach(m: Dictionary) -> void:
	if m.target == me and _me_safe > 0.0: return
	if m.target == me or (_is_mate(m.target) and _skill(m.target) in FIGHT):
		m.mode = "wind"
		m.t = 0.5
		m.p.pose = "wind"
		m.p.face(m.target.position)
		return
	m.mode = "hold"
	m.target.halt()
	m.target.busy = true
	m.t = 2.4
	for f in folk:
		if f.p != m.target: continue
		f.state = "held"
		m.t = maxf(1.6 if f.id == "" else 3.2, f.until - clock) if f.nature == "resist" else (1.5 if f.id == "" else 3.0)
		if f.nature == "resist" and f.id == "": m.t = 4.0
	heard.append(["held", m.target])


func _is_mate(p: Person) -> bool:
	return p != me and p.row.get("follow", false)


func _skill(p: Person) -> String:
	if not story.people.has(p.id): return ""
	return story.people[p.id].get("skill", "") if p.id != "cumelius" or story.v.has("sling_kept") else ""


func _is_fighter(p: Person) -> bool:
	return folk.any(func(f): return f.p == p and f.nature == "resist")


## Two people hitting at one another, for as long as it lasts.
func _struggle(m: Dictionary) -> void:
	var beat := fmod(m.t, 1.1)
	m.p.pose = "wind" if beat > 0.75 else ("strike" if beat > 0.5 else "")
	m.target.pose = "work"
	m.target.face(m.p.position)
	if beat > 0.5 and beat < 0.52: heard.append(["clash", m.target])


## His hands close. Kneeling, or, for who fought, on the ground.
func _take(m: Dictionary) -> void:
	var p: Person = m.target
	m.mode = "rest"
	m.t = 2.2
	m.p.pose = ""
	m.target = null
	var fought := _is_fighter(p)
	for f in folk.duplicate():
		if f.p == p:
			f.state = "gone"
			folk.erase(f)
	if story.people.has(p.id) and story.people[p.id].has("hp"):
		if fought: story.v[p.id] = "dead"
		else: story.take(p.id)
		heard.append(["dead" if fought else "taken", p])
	else: heard.append(["down" if fought else "kneel", p])
	_lay(p, fought)


## Out of everybody's hands but the soldiers': stays where it happened.
func _lay(p: Person, fallen: bool) -> void:
	world.people.erase(p.id)
	p.row = {}
	p.halt()
	p.shaking = 0.0
	p.limp = false
	if fallen: p.pose = "lie"
	else: p.sit()


func _blow(m: Dictionary) -> void:
	m.p.pose = "strike"
	m.mode = "rest"
	m.t = 1.1 + 0.25 * ease_off
	var who: Person = m.target
	if who == null or not _reachable(who) or m.p.position.distance_to(who.position) > BLOW: return
	who.shaking = 0.35
	who.position = world.glide(who.position, who.position + m.p.position.direction_to(who.position) * 12.0)
	if who == me:
		_me_safe = 1.3
		heard.append(["fell" if story.hurt("viriato") else "struck", me])
		return
	if story.hurt(who.id):
		heard.append([story.fate(who.id), who])
		_lay(who, story.fate(who.id) == "dead")
	else: heard.append(["hurt", who])


func _let_go(m: Dictionary) -> void:
	var p: Person = m.target
	m.target = null
	if p == null or not is_instance_valid(p): return
	p.busy = false
	p.shaking = 0.0
	p.pose = ""
	for f in folk:
		if f.p == p and f.state == "held":
			f.state = "free"
			f.led = true
			if f.id != "" and f.nature == "resist": f.nature = "freeze"      # out of breath: now he can be pulled away
			f.until = maxf(f.until, clock + 9.0)
	if story.people.has(p.id): story.v["pulled." + p.id] = 1


## A blow of the player's: the staff, or the knife he kept. A man with his hands full, or his back turned, is thrown off; one who
## faces it takes it on his shield. "" when nothing was in reach.
func strike(face: Vector2) -> String:
	var best := {}
	var d := 32.0
	for m in men:
		if m.mode == "down": continue
		var by: Vector2 = m.p.position - me.position
		if by.length() < d and (by.length() < 18.0 or face.dot(by.normalized()) > 0.1):
			d = by.length()
			best = m
	if best.is_empty(): return ""
	var open: bool = best.mode in ["hold", "rest", "stun"] or best.face.dot(best.p.position.direction_to(me.position)) < 0.2
	return _strike(best, 2.4 if open else 0.7, open and story.v.has("knife"), me.position)


func _strike(m: Dictionary, stun: float, cut: bool, from: Vector2) -> String:
	if m.mode == "hold": _let_go(m)
	m.mode = "stun"
	m.t = stun
	m.notice = 1.0
	m.p.pose = ""
	m.p.shaking = 0.3
	m.p.position = world.glide(m.p.position, m.p.position + from.direction_to(m.p.position) * 9.0)
	if cut:
		m.hp -= 1
		if m.hp <= 0:
			m.mode = "down"
			m.p.pose = "lie"
			heard.append(["soldier_down", m.p])
			return "down"
	return "off" if stun > 1.0 else "shield"


# ─────────────────────────── those who follow ───────────────────────────

func _mate(p: Person, dt: float) -> void:
	var skill := _skill(p)
	p.limp = story.hp(p.id) < story.whole(p.id) or p.row.get("lame", false)
	if skill not in FIGHT or p.busy and men.any(func(m): return m.mode == "hold" and m.target == p): return
	p.act_left -= dt        # until the next blow or stone
	var far := 150.0 if skill == "sling" else 74.0
	var foe := {}
	for m in men:
		if m.mode == "down" or not (sweep() or m.lost > 0.0 or m.mode in ["hold", "wind"]): continue
		var d := p.position.distance_to(m.p.position)
		if d < far and (m.mode in ["hold", "wind"] or m.target != null and is_instance_valid(m.target) and (m.target == me or _is_mate(m.target))):
			far = d
			foe = m
	if foe.is_empty():
		if p.busy or p.pose != "": p.pose = ""
		p.busy = false
		if skill == "sling" and p.role == "fundeiro" and p.act_left < 0.0: p.carry()
		return
	p.face(foe.p.position)
	if skill == "sling":
		if p.act_left < 0.35 and p.act_left > 0.0 and p.pose == "wind": p.pose = "strike"
		if p.act_left > 0.0: return
		if p.pose != "wind" and p.pose != "strike":      # whirls it first
			if p.role != "fundeiro": p.carry("fundeiro")
			p.pose = "wind"
			p.act_left = 0.9
			return
		p.pose = ""
		p.act_left = 2.2
		shots.append([p.position + Vector2(0, -26), foe.p.position + Vector2(0, -18), 0.12])
		heard.append(["stone", p])
		_strike(foe, 1.1, true, p.position)
		return
	p.busy = true
	if p.position.distance_to(foe.p.position) > 19.0: p.shift(world.glide(p.position, p.position.move_toward(foe.p.position, 92.0 * dt)))
	elif p.act_left <= 0.0:
		p.act_left = 1.5
		p.pose = "work"
		heard.append(["clash", p])
		_strike(foe, 0.6, true, p.position)
		if foe.mode != "down": foe.target = p


# ─────────────────────────── everybody else ───────────────────────────

func _person(f: Dictionary, dt: float) -> void:
	var p: Person = f.p
	if not is_instance_valid(p):
		folk.erase(f)
		return
	if f.id != "" and story.fate(f.id) != "":      # with the player now, or lost
		folk.erase(f)
		return
	if f.id != "":
		f.call -= dt
		if f.call <= 0.0:
			f.call = 6.0 + _rng.randf() * 3.0
			heard.append(["call", p, f.state])
	if f.state != "free": return
	f.think -= dt
	if not f.led and f.id == "" and p.position.distance_to(me.position) < 46.0 and gap != Vector2.INF:
		f.led = true      # somebody who knows where he is going
		p.carry()
		if _shout <= 0.0:
			_shout = 7.0
			heard.append(["lead", me])
	if (f.led or f.knows and f.nature == "flee") and f.id == "":
		if p.goal != gap: world.send(p, gap, true)
		if p.position.distance_to(gap) < 26.0:
			world.people.erase(p.id)
			folk.erase(f)
			p.leaving = true
			world.send(p, gap + Vector2(70, 10), true)
			story.v.others = int(story.v.get("others", 0)) + 1
		return
	if f.nature == "come":      # he can walk, and he knows whom he is looking for
		if p.position.distance_to(me.position) < 36.0:
			story.v[f.id] = "with"
			story.v["from_plain." + f.id] = 1
			p.halt()
			heard.append(["joined", p])
		elif f.think <= 0.0:
			f.think = 0.5
			world.send(p, me.position, true)
		return
	if f.nature != "resist" and (p.goal != Vector2.INF or f.think > 0.0): return
	f.think = 0.5
	match f.nature:
		"flee", "search":     # away from the nearest of them, without knowing where to
			var from := _soldier_near(p.position)
			var best := p.position
			var far := -INF
			for q in world.map.run:
				var to := Vector2(q[0], q[1])
				var worth := from.distance_to(to) - 0.6 * p.position.distance_to(to) + _rng.randf() * 90.0
				if to.distance_to(p.position) > 40.0 and worth > far: far = worth; best = to
			world.send(p, best, f.nature == "flee")
			if f.nature == "search": heard.append(["search", p])
		"hide":
			if p.row.has("hides"):
				if p.pose == "" and p.position.distance_to(Vector2(p.row.hides[0], p.row.hides[1])) < 8.0: p.sit()
				else: world.send(p, Vector2(p.row.hides[0], p.row.hides[1]), true)
			else:
				var best: Array = world.map.cover[0]
				for c in world.map.cover: if p.position.distance_to(Vector2(c[0], c[1])) < p.position.distance_to(Vector2(best[0], best[1])): best = c
				if p.position.distance_to(Vector2(best[0], best[1])) > 20.0: world.send(p, Vector2(best[0], best[1]) + Vector2(_rng.randf_range(-12, 12), 6), true)
				else: p.sit()
		"help":
			for m in men:
				if m.mode == "hold" and m.target != p and p.position.distance_to(m.p.position) < 260.0:
					world.send(p, m.target.position + Vector2(14, 4), true)
					break
		"resist":
			var foe := {}
			var d := 190.0
			for m in men:
				if m.mode in ["go", "rest"] and p.position.distance_to(m.p.position) < d:
					d = p.position.distance_to(m.p.position)
					foe = m
			if foe.is_empty(): return
			p.shift(world.glide(p.position, p.position.move_toward(foe.p.position, 80.0 * dt)))
			f.think = 0.0
			if d < REACH and clock > 1.5:
				foe.target = p
				_reach(foe)


func _soldier_near(at: Vector2) -> Vector2:
	var best := at + Vector2.UP * 400.0
	for m in men: if m.mode != "down" and m.p.position.distance_to(at) < best.distance_to(at): best = m.p.position
	return best


## 0 quiet, 1 they are upon him: for the sound and the edge of the picture.
func alarm() -> float:
	var a := 0.0
	for m in men:
		if m.mode == "down": continue
		if sweep(): a = maxf(a, 1.0 - clampf((m.p.position.distance_to(me.position) - 40.0) / 180.0, 0.0, 0.7))
		else: a = maxf(a, 1.0 if m.lost > 0.0 else m.notice * 0.8)
	return a
