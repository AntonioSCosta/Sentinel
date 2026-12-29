class_name VillageWatch
extends RefCounted
## R5B: a Roman raid fought inside the village it came for (HybridSim mission_kind "village_defence").
##
## The Romans have work to do, and killing the company is not it. Collectors load the granary and go. A punitive party
## fires the houses one after another and leads away whoever it catches. Every band turns on Lusitanians who come close,
## then goes back to its work. They leave when the work is done, when they are beaten, or when their time is up.
## The people run for the chief's yard (the refuge), where they are as safe as whoever stands in front of it. On the
## player's word they make for the way out instead. What is lost when the fight ends is what the campaign applies (`result`).
## Deterministic: no random draws, no wall clock. Numbers: data/campaign/places.json `village`.

const MILITIA_KEY := 4            ## the village's own men fight as a fourth band
const T := EaglesRoadMap.TILE

static var _rules := {}

var sim: HybridSim
var t: Dictionary
var kind := "punish"               ## tribute | requisition | punish
var houses: Array[Dictionary] = [] ## {pos, door, fire 0..1, burnt, before}
var stores := {}                   ## {pos, share 0..1 loaded or burnt, by: squad id carrying it, gone}
var people: Array[Dictionary] = [] ## {pos, state home|run|refuge|out|taken|gone, door, by, path, i, face, look}
var refuge := Vector2.ZERO
var evacuating := false
var leaving := false
var jobs := {}                     ## Roman squad id -> {kind stores|torch|guard, at: house index}
var faced := {}                    ## Roman squad id -> seconds it has stood before us without striking a blow
var events: Array[String] = []


static func rules() -> Dictionary:
	if _rules.is_empty():
		_rules = JSON.parse_string(FileAccess.get_file_as_string("res://data/campaign/places.json"))
	return _rules


## A village for the free-play list and for tests: the same block the campaign freezes in `site.village`.
static func sample(raid := "punish", warned := true) -> Dictionary:
	return {"id": "vau", "name": "Vau", "raid": raid, "families": 30, "look": {"mood": "calm", "stock": 2, "houses": 5, "burnt": 0, "planted": 1.0,
		"oxen": 2, "folk": 12, "smoke": 5, "waiting": 0, "standard": false, "keeps_distance": false, "greets": false},
		"elapsed": 0.0 if warned else 0.35, "warned": warned, "militia": 4, "way_in": "south-road", "ours": "east-trail"}


# ─────────────────────────── the ground ───────────────────────────

## The village as a battlefield: {map, plan, encounter}. `v` is the frozen `site.village`, `men` [[role, men], …], `lus` the company.
static func build(v: Dictionary, men: Array, lus: int) -> Dictionary:
	var r: Dictionary = rules().village
	var look: Dictionary = v.look
	var plan := VillageLayout.build({"id": v.id}, look)
	var map := EaglesRoadMap.new()
	var applied := ScenarioMapLoader.apply(map, plan.scenario)
	assert(bool(applied.ok), "village ground refused: %s" % str(applied.errors))
	map.props = map.props.filter(func(p): return map.passable(p.pos))
	var nav := Nav2D.new(map)
	var open := func(p: Vector2, toward: Vector2) -> Vector2: return nav.project_passable(p, toward)
	var gate := {}
	for e in map.exits:
		gate[e.id] = e.center
	var way: Vector2 = gate[v.way_in]
	var plaza: Vector2 = plan.plaza
	var yard: Vector2 = plan.spots.chief + Vector2(0, 14)
	var inward := func(id: String, d: float) -> Vector2:      # so far along the road into the village
		var path := nav.find_path(gate[id], plaza)
		var at: Vector2 = gate[id]
		for q in path:
			if at.distance_to(q) >= d:
				return open.call(at.move_toward(q, d), plaza)
			d -= at.distance_to(q)
			at = q
		return at
	var warned: bool = v.warned
	var here: Vector2 = plaza if warned else inward.call(v.ours, 40.0)
	var face := ((way if warned else plaza) - here).angle()
	var fwd := Vector2.from_angle(face)
	var side := fwd.orthogonal()
	var spots := [here + fwd * 58.0 + side * 34.0, here + fwd * 58.0 - side * 40.0, here - fwd * 26.0 + side * 66.0] if warned \
		else [here + fwd * 34.0 + side * 30.0, here + fwd * 34.0 - side * 34.0, here - fwd * 4.0]
	var roles := ["espadeiro", "lanceiro", "fundeiro"]
	var squads := []
	for i in 3:
		squads.append({"id": i + 1, "key": i + 1, "name": ["Blades", "Spears", "Slingers"][i], "pos": open.call(spots[i], here), "heading": face,
			"formation": Formation2D.FormationType.LINE, "roles": [roles[i], roles[i], roles[i], roles[i]], "order": "defend"})
	if int(v.militia) > 0:
		var arms := range(int(v.militia)).map(func(i): return "fundeiro" if i % 3 == 2 else "lanceiro")
		squads.append({"id": MILITIA_KEY, "key": MILITIA_KEY, "name": "Village men", "pos": open.call(yard + Vector2(0, 26), yard), "heading": PI / 2.0,
			"formation": Formation2D.FormationType.LINE, "roles": arms, "order": "defend", "experience": 0, "militia": true})
	# The raiders: the heaviest band stands guard with the centurion, the rest work. Many of them come in by both ways.
	var romans := []
	var other: String = "east-trail" if v.way_in == "south-road" else "south-road"
	var both: bool = v.raid == "punish" and men.size() >= 3
	var doors: Array = plan.houses.filter(func(h): return not h.burnt).map(func(h): return h.front)
	for k in men.size():
		var at: Vector2
		var second: bool = both and k == men.size() - 1
		if warned:
			at = inward.call(other if second else v.way_in, 16.0 + 54.0 * (0 if second else k))
		elif k == 0:
			at = plaza + Vector2(0, -20)
		elif v.raid == "punish" and not doors.is_empty():
			at = doors[(k - 1) % doors.size()]
		else:
			at = plan.spots.granary + Vector2(-34.0 + 60.0 * (k - 1), 14.0)
		at = open.call(at, plaza)
		romans.append({"id": 101 + k, "name": "Centurion's Guard" if k == 0 else ("Skirmishers" if men[k][0] == "velite" else "Raiders"), "pos": at, "heading": (plaza - at).angle() if warned else face + PI,
			"formation": Formation2D.FormationType.LINE, "roles": range(int(men[k][1])).map(func(_x): return men[k][0]), "officer": k == 0, "scout": men[k][0] == "velite", "order": "patrol"})
	var exits: Array[Dictionary] = []
	for e in map.exits:
		exits.append(e)
	return {"map": map, "plan": plan, "encounter": {
		"id": "village", "title": str(v.name), "subtitle": "", "map_kind": "village", "camera_focus": here.lerp(plaza, 0.4), "camera_zoom": 1.7,
		"allow_extract_victory": false, "time_limit_s": float(r.time_s), "mission_kind": "village_defence",
		"hero": {"pos": open.call(here + fwd * 16.0, here), "heading": face, "role": "viriato", "weapon": HybridSim.WeaponKind.FALCATA, "ammo": 5, "max_hp": 165.0},
		"squads": squads, "romans": romans, "cart": {}, "objects": ways_out(exits), "ambush_zones": [], "exits": exits, "roman_exit": way, "objectives": [],
		"village": {"raid": v.raid, "elapsed": v.elapsed, "warned": warned, "families": v.families, "yard": open.call(yard, plaza),
			"stores": plan.spots.granary, "houses": plan.houses.map(func(h): return {"pos": h.px, "door": open.call(h.front, plaza), "burnt": h.burnt})}}}


## Where Viriato leaves the field with E, at every way out (the bands leave with V).
static func ways_out(exits: Array) -> Array:
	return exits.map(func(e): return {"id": "withdraw_" + str(e.id), "kind": "withdrawal", "label": "WITHDRAW", "pos": e.center, "impact_pos": e.center, "radius": 46.0, "effect": {}})


## The raiders of a request in bands: [[role, men], …], the heaviest legionaries first.
static func bands(groups: Array) -> Array:
	var r: Dictionary = rules().village
	var out := []
	for role in ["legionario", "velite"]:
		var men := 0
		for g in groups:
			if ("legionario" if g.role == "legionario" else "velite") == role: men += int(g.men)
		var n := ceili(men / float(r.legion if role == "legionario" else r.velites))
		for i in n:
			out.append([role, men / n + (1 if i < men % n else 0)])
	return out


# ─────────────────────────── the raid ───────────────────────────

func _init(p_sim: HybridSim, cfg: Dictionary) -> void:
	sim = p_sim
	t = rules().village
	kind = str(cfg.raid)
	refuge = cfg.yard
	var elapsed := float(cfg.elapsed)
	for h in cfg.houses:
		houses.append({"pos": h.pos, "door": h.door, "burnt": bool(h.burnt), "before": bool(h.burnt), "fire": 1.0 if h.burnt else 0.0})
	stores = {"pos": cfg.stores, "share": elapsed if kind != "punish" else 0.0, "by": -1, "gone": false}
	if kind == "punish":     # what they did before the company came
		var live := houses.filter(func(h): return not h.burnt)
		for i in floori(live.size() * elapsed):
			live[i].burnt = true
			live[i].fire = 1.0
	var n := clampi(roundi(float(cfg.families) / float(t.people_per_family)), int(t.people_min), int(t.people_max))
	var homes := houses.filter(func(h): return not h.burnt)
	if homes.is_empty():
		homes = houses
	for i in n:
		var door: Vector2 = homes[i % homes.size()].door if not homes.is_empty() else refuge
		people.append({"pos": door + Vector2((i / maxi(1, homes.size())) * 9.0 - 6.0, 2.0), "door": door, "state": "home", "by": -1, "path": PackedVector2Array(), "i": 0, "left": false, "look": i})
	for i in sim.rom_squads.size():
		jobs[sim.rom_squads[i].id] = {"kind": "guard" if i == 0 and sim.rom_squads.size() > 1 else ("torch" if kind == "punish" else "stores"), "at": -1, "idle": 0.0}
	if bool(cfg.warned):       # they saw the dust: the people are on their way before the first Roman is in
		for p in people: _run(p)
		for i in roundi(float(t.head_start_s) * 60.0): step(1.0 / 60.0)
	elif kind == "punish":     # some were caught before we came, and can still be taken back
		var held := mini(int(t.hold_most), floori(n * elapsed * 0.6))
		for i in held:
			people[i].state = "taken"
			people[i].by = sim.rom_squads[0].id
			people[i].pos = sim.rom_squads[0].centroid()


## Every fixed step: only walking.
func step(dt: float) -> void:
	for p in people:
		if p.state == "run":
			while p.i < p.path.size() and p.pos.distance_to(p.path[p.i]) < 3.0:
				p.i += 1
			if p.i >= p.path.size():
				p.state = "out" if evacuating else "refuge"
				continue
			_walk(p, p.path[p.i], float(t.people_speed) * (0.9 + 0.04 * float(p.look % 5)) * dt)
		elif p.state == "taken":
			var sq := _squad(p.by)
			if sq != null:
				var back := sq.centroid() - Vector2.from_angle(sq.heading + 0.5 * float(p.look % 4 - 1)) * 20.0
				if p.pos.distance_to(back) > 6.0:
					_walk(p, back, 62.0 * dt)


func _walk(p: Dictionary, to: Vector2, d: float) -> void:
	if absf(to.x - p.pos.x) > 1.0:
		p.left = to.x < p.pos.x
	p.pos = (p.pos as Vector2).move_toward(to, d)


## Every AI tick: fear, seizures and the raiders' work.
func tick(dt: float) -> void:
	for p in people:
		match str(p.state):
			"home":
				if _roman_near(p.pos, float(t.see_px)) != null:
					_run(p)
			"run", "refuge":
				var by := _roman_near(p.pos, float(t.seize_px)) if kind == "punish" else null
				if by != null and by.target == null and people.filter(func(q): return q.state == "taken" and q.by == by.group.id).size() < int(t.hold_most):
					p.state = "taken"
					p.by = by.group.id
					events.append("taken")
					sim.sfx_requested.emit("invalid", p.pos)
	_carried()
	for sq in sim.rom_squads:
		if sq.routed or sq.alive_count() == 0 or leaving: continue
		_work(sq, dt)
	var hands := sim.rom_squads.filter(func(q): return jobs[q.id].kind != "guard" and not q.routed and q.alive_count() > 0)
	if not leaving and (hands.is_empty() or sim.sim_time >= sim.time_limit_s or _work_done()):
		leaving = true
		events.append("leaving")
		if stores.by < 0 and stores.share > 0.0 and not hands.is_empty():     # they take what is already in the sacks
			stores.by = hands[0].id


## Whoever is held, and the grain, follow the band that has them: off the field with it, or back to the village when it breaks.
func _carried() -> void:
	for p in people:
		if p.state != "taken": continue
		var sq := _squad(p.by)
		if sq == null:
			events.append("freed")
			sim.sfx_requested.emit("free_prisoner", p.pos)
			_run(p)
		elif sq.alive_members().is_empty():
			p.state = "gone"
	if stores.by >= 0 and not stores.gone:
		var sq := _squad(stores.by)
		if sq == null:
			stores.by = -1
			stores.share = 0.0
			events.append("grain_back")
			sim.sfx_requested.emit("loot", stores.pos)
		elif sq.alive_members().is_empty():
			stores.gone = true


func _run(p: Dictionary) -> void:
	p.state = "run"
	p.by = -1
	p.path = sim.nav.find_path(p.pos, _way_out() if evacuating else sim.nav.project_passable(refuge + Vector2(-32.0 + 13.0 * float(p.look % 6), 11.0 * float(p.look / 6)), refuge))
	p.i = 0


## Where the people leave by: the way out with the fewest Romans about it, and of two alike the one farther from them.
func _way_out() -> Vector2:
	var best := Vector2.INF
	var least := INF
	for e in sim.exits:
		var men := 0.0
		var d := 9999.0
		for sq in sim.rom_squads:
			if sq.routed or sq.alive_count() == 0: continue
			var far := sq.centroid().distance_to(e.center)
			d = minf(d, far)
			if far < float(t.way_out_px): men += sq.alive_count()
		if men - d / 10000.0 < least:
			least = men - d / 10000.0
			best = e.center
	return best


## The player's word to the village: out by the open road, or back to the chief's yard.
func toggle_evacuation() -> void:
	evacuating = not evacuating
	for p in people:
		if p.state in ["home", "run", "refuge"]: _run(p)
	sim.sfx_requested.emit("rally", refuge)


func _squad(id: int) -> HybridSim.Squad:
	for sq in sim.rom_squads:
		if sq.id == id:
			# dead or broken men hold nobody; men who walked off the field in order still do
			return null if sq.routed or not sq.members.any(func(m): return m.alive and not m.panicking) else sq
	return null


func _roman_near(at: Vector2, r: float) -> HybridSim.Fighter:
	for f in sim.fighters:
		if f.side == "rom" and f.alive and not f.extracted and not f.panicking and not f.group.routed and f.pos.distance_squared_to(at) <= r * r:
			return f
	return null


## What a band is standing at, and how the work goes on while nobody bothers it.
func _work(sq: HybridSim.Squad, dt: float) -> void:
	var job: Dictionary = jobs[sq.id]
	var at := _work_place(sq)
	if at == Vector2.INF or sq.centroid().distance_to(at) > float(t.work_r) or sim.in_melee(sq) or sq.quiet_t < 1.5:
		return
	var hands := minf(4.0, sq.alive_count()) / 4.0
	var fence := _fence_at(at)
	if fence != null:     # R6A.1: what a palisade is for in a village: nobody works behind one that stands
		fence.effect["torn"] = float(fence.effect.get("torn", 0.0)) + dt * hands / float(t.fence_s)
		if fence.effect.torn >= 1.0:
			fence.used = true
			sim._lay_fence()
			events.append("palisade_down")
			sim.fx_requested.emit({"kind": "trap_trigger", "pos": fence.pos, "dir": Vector2.DOWN, "scale": 1.0})
		return
	match str(job.kind):
		"stores":
			if stores.by < 0:
				stores.share = minf(1.0, stores.share + dt * hands / float(t.load_s))
				if stores.share >= 1.0:
					stores.by = sq.id
					events.append("grain_loaded")
		"torch":
			if job.at >= 0:
				var h: Dictionary = houses[job.at]
				h.fire = minf(1.0, h.fire + dt * hands / float(t.burn_s))
				if h.fire >= 1.0 and not h.burnt:
					h.burnt = true
					job.at = -1
					events.append("house_burnt")
					sim.sfx_requested.emit("trap_snap", h.pos)
					for p in people:
						if p.state == "home" and p.door == h.door: _run(p)


## The palisade that covers a place of work, or null.
func _fence_at(at: Vector2) -> HybridSim.WorldObject:
	for o in sim.prepared_works("stakes"):
		if not o.used and o.pos.distance_to(at) <= float(t.fence_px): return o
	return null


## Whether a palisade standing here covers a house or the granary they came for.
func covers(o: HybridSim.WorldObject) -> bool:
	var at: Array = houses.filter(func(h): return not h.burnt).map(func(h): return h.door) if kind == "punish" else [stores.pos]
	return at.any(func(p): return _fence_at(p) == o)


func _work_done() -> bool:
	if kind != "punish":
		return stores.by >= 0
	return houses.all(func(h): return h.burnt)


func _work_place(sq: HybridSim.Squad) -> Vector2:
	var job: Dictionary = jobs[sq.id]
	match str(job.kind):
		"stores":
			return stores.pos + Vector2(20.0 * float(sq.id % 2), 6.0)
		"torch":
			if job.at >= 0 and houses[job.at].burnt: job.at = -1
			if job.at < 0:
				var best := INF
				var c := sq.centroid()
				for i in houses.size():
					if houses[i].burnt or jobs.values().any(func(j): return j != job and j.kind == "torch" and j.at == i): continue
					var d := c.distance_squared_to(houses[i].door)
					if d < best:
						best = d
						job.at = i
			return houses[job.at].door if job.at >= 0 else Vector2.INF
	return Vector2.INF


## Orders of one Roman band (HybridSim's AI tick, instead of the open-field ones).
func orders(sq: HybridSim.Squad) -> void:
	var c := sq.centroid()
	var job: Dictionary = jobs[sq.id]
	var guard: bool = job.kind == "guard"
	var reach := float(t.guard_px if guard and not leaving else t.work_px)
	if hurt(sim, sq, 2.0):     # somebody is hurting them from farther off
		reach = maxf(reach, 230.0)
	var threat := sim._nearest_visible_lus_fighter(c, reach)
	if threat != null and (not leaving or hurt(sim, sq, 3.0)):     # on the way out they answer blows and nothing else
		job.idle = 0.0
		meet(sim, sq, threat, faced)
		return
	faced.erase(sq.id)
	if leaving:
		if c.distance_to(sim.roman_exit) < 70.0:
			sq.order = "retreat"      # in good order: they walk off the field (HybridSim._step_squad)
		else:
			_go(sq, sim.roman_exit)
		return
	job.idle += 0.15
	var at := _work_place(sq)
	if at == Vector2.INF:          # nothing left to fire, or on guard: watch the square, then go for the people
		at = sim.map.tile_to_world(VillageLayout.CENTRE.x, VillageLayout.CENTRE.y) + Vector2(0, 12)
		if kind == "punish" and job.idle > float(t.guard_wait_s) and people.any(func(p): return p.state in ["refuge", "run"]):
			at = refuge
	if c.distance_to(at) <= 26.0:
		sq.order = "defend"
		sq.anchor = at
		sq.goal_anchor = at
		sq.path = PackedVector2Array()
		sq.path_i = 0
	else:
		_go(sq, at)


## A band turns on a man who came close. A rank forms up and lets him come; when none of
## its own has struck for a while it goes at him (men who waver cut the air just out of reach, and it would wait for ever).
static func meet(p_sim: HybridSim, sq: HybridSim.Squad, threat: HybridSim.Fighter, waited: Dictionary) -> void:
	var c := sq.centroid()
	waited[sq.id] = 0.0 if sq.members.any(func(m): return m.alive and (m.cooldown_t > 0.0 or m.windup_t > 0.0)) else float(waited.get(sq.id, 0.0)) + 0.15
	sq.alerted = true
	if sq.role == "legionario" and c.distance_to(threat.pos) <= 165.0 and waited[sq.id] < float(rules().patience_s):
		p_sim._roman_line_orders(sq)
		return
	sq.order = "attack"
	sq.anchor = threat.pos
	sq.target_heading = (threat.pos - c).angle()
	if sq.repath_cd <= 0.0:
		sq.path = p_sim.nav.find_path(c, threat.pos)
		sq.path_i = 0
		sq.repath_cd = 0.9


## Struck, or striking, within the last `s` seconds (every band's clock starts at zero, so the first moments do not count).
static func hurt(p_sim: HybridSim, sq: HybridSim.Squad, s: float) -> bool:
	return sq.quiet_t < s and p_sim.sim_time > s + 0.2


func _go(sq: HybridSim.Squad, goal: Vector2) -> void:
	if sq.repath_cd > 0.0 and sq.order == "move" and sq.goal_anchor.distance_to(goal) < 8.0:
		return
	sq.order = "move"
	sq.goal_anchor = goal
	sq.path = sim.nav.find_path(sq.centroid(), goal)
	sq.path_i = 0
	sq.repath_cd = 0.9


# ─────────────────────────── what is saved and what is lost ───────────────────────────

func on_extract(_f: HybridSim.Fighter) -> void:
	pass


func _count(states: Array) -> int:
	return people.filter(func(p): return p.state in states).size()


## The share of each thing Rome has had so far, 0 to 1. `abandoned`: the field is theirs, so whoever and whatever is left is too.
func harm(abandoned := false) -> Dictionary:
	if kind != "punish":
		return {"stores": 1.0 if abandoned else (snappedf(stores.share, 0.01) if stores.gone else 0.0), "houses": 0.0, "people": 0.0}
	var live := houses.filter(func(h): return not h.before)     # what stood when they came
	var burnt := 1.0 if abandoned else snappedf(live.filter(func(h): return h.burnt).size() / maxf(1.0, live.size()), 0.01)
	return {"stores": burnt, "houses": burnt,     # the grain goes with the houses that hold it
		"people": snappedf(_count(["gone", "taken"] + (["home", "run", "refuge"] if abandoned else [])) / maxf(1.0, people.size()), 0.01)}


func _worst() -> float:
	var h := harm()
	return float(h.stores) if kind != "punish" else (float(h.houses) + float(h.people)) * 0.5


## Called by HybridSim._check_end.
func check_end(_lus_n: int, rom_n: int) -> void:
	_carried()
	var ours := sim.fighters.any(func(f): return f.side == "lus" and f.group.key != MILITIA_KEY and f.alive and not f.extracted and not f.panicking)
	if rom_n == 0:
		var marched := sim.fighters.any(func(f): return f.side == "rom" and f.alive and f.extracted and not f.panicking and not f.group.routed)
		if not marched:
			_finish("VICTORY", "The raiders are broken. The village is safe.", false)
		elif _worst() < float(t.lost_at):
			_finish("VICTORY", "The raiders gave up and left with little.", false)
		else:
			_finish("DEFEAT", "The raiders did what they came for and marched away.", false)
	elif not ours:
		_finish("WITHDRAWAL" if int(sim.stats.get("lus_extracted", 0)) > 0 else "DEFEAT", "The village was left to the raiders.", true)


func _finish(verdict: String, reason: String, abandoned: bool) -> void:
	sim.stats["village"] = result(abandoned)
	sim._finish_mission(verdict, reason)


## `sentinel.village.result/1`: what the campaign applies once, whoever won.
func result(abandoned := false) -> Dictionary:
	var militia := sim.fighters.filter(func(f): return f.side == "lus" and f.group.key == MILITIA_KEY)
	return {"format": "sentinel.village.result/1", "raid": kind, "abandoned": abandoned, "harm": harm(abandoned),
		"people": {"total": people.size(), "out": _count(["out"]), "taken": _count(["gone", "taken"] + (["home", "run", "refuge"] if abandoned and kind == "punish" else []))},
		"houses": {"total": houses.size(), "burnt": houses.filter(func(h): return h.burnt).size()},
		"militia": {"total": militia.size(), "dead": militia.filter(func(f): return not f.alive).size()}}


func briefing() -> String:
	if kind == "punish":
		return tr_("They have come to burn. Keep them off the houses and the people, or get the people out (N).")
	return tr_("They have come for the grain. Stop them loading it, or take it back before they leave.")


func status_text() -> String:
	var left := ceili(maxf(0.0, sim.time_limit_s - sim.sim_time))
	var tail := tr_("They are leaving") if leaving else "%ds" % left
	if kind == "punish":
		return tr_("Houses standing %d/%d · People safe %d, taken %d of %d · %s") % [houses.filter(func(h): return not h.burnt).size(), houses.size(),
			_count(["refuge", "out"]), _count(["taken", "gone"]), people.size(), tail]
	if stores.gone:
		return tr_("The grain is gone · %s") % tail
	return (tr_("They have the grain: stop them · %s") if stores.by >= 0 else tr_("Grain loaded %d%% · %s").replace("%d", str(roundi(stores.share * 100.0)))) % tail


## The words of a battle, for both kinds of place.
static func tr_(text: String) -> String:
	return str(TranslationServer.translate(text))
