class_name FortWatch
extends RefCounted
## R5B: the assault on a Roman marching camp (HybridSim mission_kind "fort_assault").
##
## Two things can be done there, and either is worth the march. Take the command tent's yard, hold it, and beat the garrison:
## the camp falls. Or reach the stores, carry off what the men there can lift, fire the rest, and get out: the camp stands but
## starves. The gates are watched. The men in the tents need a while to form after the alarm, longer at night; then they, and
## every rank with nobody in front of it, go where they are needed most; the light men leave their gates only when we are in
## the yard or at the stores. So a camp that has woken up fights as one body, and can be drawn away from what it guards.
## What was burnt, what came out on the men's backs and whether the camp fell is what the campaign applies (`result`).
## Deterministic: no random draws, no wall clock. Numbers: data/campaign/places.json `fort`.

const SCENARIO := "res://data/scenarios/roman-fort.json"
## The gate the company comes to, and the way it faces.
const SIDES := {"south": [Vector2(41, 43.5), Vector2.UP], "west": [Vector2(8.5, 20.5), Vector2.RIGHT], "east": [Vector2(71, 20.5), Vector2.LEFT], "north": [Vector2(41, 3), Vector2.DOWN]}
const T := EaglesRoadMap.TILE

var sim: HybridSim
var t: Dictionary
var food := 0                      ## rations in the stores when the fight began
var burnt := 0
var carried_out := 0
var load := {}                     ## warrior (fighter id) -> rations on his back
var stores := Vector2.ZERO
var stores_r := 46.0
var progress := 0.0                ## 0..1 of the work at the stores
var court_taken := false
var alarm_at := -1.0               ## sim time of the alarm; -1 while nobody has seen anything
var alarm_pos := Vector2.INF
var night := false
var reserve := {}                  ## Roman squad ids that begin in the tents
var faced := {}                    ## as in VillageWatch
var unseen: Array = []             ## R5E: the garrison nobody has made out yet; empty in a camp that was scouted
var events: Array[String] = []


## A camp for the free-play list and for tests: the block the campaign freezes in `site.fort`.
static func sample(side := "south", rations := 30) -> Dictionary:
	return {"id": "alta", "name": "Castra Alta", "side": side, "food": rations, "night": false}


# ─────────────────────────── the ground ───────────────────────────

## `v` is the frozen `site.fort`, `groups` [{role, men}], `lus` how many come.
static func build(v: Dictionary, groups: Array, _lus: int) -> Dictionary:
	var data := ScenarioMapLoader.load_file(SCENARIO)
	var map := EaglesRoadMap.new()
	var applied := ScenarioMapLoader.apply(map, data)
	assert(bool(applied.ok), "camp ground refused: %s" % str(applied.errors))
	var nav := Nav2D.new(map)
	var b: Dictionary = data.battle
	var court := ScenarioMapLoader.vec2(b.mission_zone)
	var side: Array = SIDES[v.side]
	var here: Vector2 = side[0] * T
	var fwd: Vector2 = side[1]
	var across := fwd.orthogonal()
	var squads := []
	for q in [[1, "Blades", fwd * 16.0 + across * 46.0, "espadeiro"], [2, "Spears", fwd * 16.0 - across * 46.0, "lanceiro"], [3, "Slingers", across * 6.0 - fwd * 34.0, "fundeiro"]]:
		squads.append({"id": q[0], "key": q[0], "name": q[1], "pos": nav.project_passable(here + q[2], here), "heading": fwd.angle(),
			"formation": Formation2D.FormationType.LINE, "roles": [q[3], q[3], q[3], q[3]], "order": "defend"})
	var exits: Array[Dictionary] = []
	for e in map.exits:
		exits.append(e)
	var romans := _garrison(data.roman_column, groups)
	return {"map": map, "encounter": {
		"id": "roman-fort", "title": str(v.name), "subtitle": "", "map_kind": "roman_camp", "camera_focus": here.lerp(court, 0.35), "camera_zoom": 1.5,
		"allow_extract_victory": false, "time_limit_s": float(VillageWatch.rules().fort.time_s), "mission_kind": "fort_assault",
		"mission_zone": court, "mission_radius": float(b.mission_radius), "mission_hold_s": float(b.mission_hold_s), "mission_required": 3,
		"hero": {"pos": nav.project_passable(here + fwd * 6.0, here), "heading": fwd.angle(), "role": "viriato", "weapon": HybridSim.WeaponKind.FALCATA, "ammo": 5, "max_hp": 165.0},
		"squads": squads, "romans": romans, "cart": {}, "objects": VillageWatch.ways_out(exits), "ambush_zones": [], "exits": exits, "objectives": [],
		"roman_exit": _way_out(map, nav, v.side),
		"fort": {"food": int(v.food), "night": bool(v.night), "stores": ScenarioMapLoader.vec2(b.stores_zone), "stores_r": float(b.stores_radius),
			"scouted": bool(v.get("scouted", true)), "reserve": romans.filter(func(r): return r.reserve).map(func(r): return r.id)}}}


## The road the beaten garrison runs for: never through the company's own start.
static func _way_out(map: EaglesRoadMap, nav: Nav2D, side: String) -> Vector2:
	var south := map.road_waypoints[0]
	return nav.project_passable(Vector2(41, 3) * T if side == "south" else south, Vector2(41, 5) * T if side == "south" else south)


## The garrison at its posts: a quarter of the legionaries at the main gate, a quarter by the commander, a fifth at the stores
## and the rest in the tents; light men at the side gates. A smaller garrison leaves the later posts empty.
static func _garrison(posts: Array, groups: Array) -> Array:
	var legion := 0
	var light := 0
	for g in groups:
		if g.role == "legionario": legion += int(g.men)
		else: light += int(g.men)
	var by := {}
	for p in posts:
		by[p.name] = p
	var out := []
	var place := func(name: String, men: int, role: String, asleep: bool) -> void:
		if men <= 0: return
		var p: Dictionary = by[name]
		out.append({"id": 101 + out.size(), "name": name, "pos": ScenarioMapLoader.vec2(p.px), "heading": float(p.get("heading", PI / 2.0)), "formation": Formation2D.FormationType.LINE,
			"roles": range(men).map(func(_x): return role), "officer": name == "Commander's Guard", "scout": role == "velite", "order": "patrol", "reserve": asleep})
	var rest := legion
	for q in [["Commander's Guard", 0.25], ["Main Gate Guard", 0.25], ["Stores Guard", 0.2]]:
		var n := mini(rest, maxi(2, ceili(legion * q[1])))
		place.call(q[0], n, "legionario", false)
		rest -= n
	var tents := ["First Tents", "Second Tents", "Third Tents"]
	var blocks := mini(3, ceili(rest / 8.0))
	for i in blocks:
		place.call(tents[i], rest / blocks + (1 if i < rest % blocks else 0), "legionario", true)
	var gates := ["West Gate Skirmishers", "East Gate Skirmishers", "North Gate Skirmishers"].slice(0, 1 if light < 4 else (2 if light < 9 else 3))
	for i in gates.size():
		place.call(gates[i], light / gates.size() + (1 if i < light % gates.size() else 0), "velite", false)
	return out


# ─────────────────────────── the fight ───────────────────────────

func _init(p_sim: HybridSim, cfg: Dictionary) -> void:
	sim = p_sim
	t = VillageWatch.rules().fort
	food = int(cfg.food)
	night = bool(cfg.night)
	stores = cfg.stores
	stores_r = float(cfg.stores_r)
	for id in cfg.reserve:
		reserve[int(id)] = true
	if not bool(cfg.get("scouted", true)):
		unseen = sim.fighters.filter(func(f): return f.side == "rom")
		for f in unseen: f.lus_seen = false
		_look()


## R5E: whoever our men come near enough to make out is known from then on.
func _look() -> void:
	var eye := float(t.eye_px) * (float(t.night_eye) if night else 1.0)
	unseen = unseen.filter(func(f):
		f.lus_seen = not f.alive or sim.fighters.any(func(o): return o.side == "lus" and o.alive and not o.extracted and o.pos.distance_squared_to(f.pos) < eye * eye)
		return not f.lus_seen)


func step(_dt: float) -> void:
	pass


func tick(dt: float) -> void:
	if not unseen.is_empty():
		_look()
	if alarm_at < 0.0:
		_watch()
	var lus := 0
	var rom := 0
	for f in sim.fighters:
		if not f.alive or f.extracted or f.panicking or f.pos.distance_squared_to(stores) > stores_r * stores_r: continue
		if f.side == "lus": lus += 1
		else: rom += 1
	if progress < 1.0 and food > 0 and lus > 0 and rom == 0:
		progress = minf(1.0, progress + dt * minf(3.0, lus) / 3.0 / float(t.stores_s))
		if progress >= 1.0:
			_load_up()
	lus = 0
	rom = 0
	if court_taken: return
	for f in sim.fighters:
		if not f.alive or f.extracted or f.panicking or f.pos.distance_squared_to(sim.mission_zone) > sim.mission_radius * sim.mission_radius: continue
		if f.side == "lus": lus += 1
		else: rom += 1
	sim.mission_lus_in_zone = lus
	sim.mission_rom_in_zone = rom
	if lus >= sim.mission_required and rom == 0:
		sim.mission_hold_progress = minf(sim.mission_hold_s, sim.mission_hold_progress + dt)
		if sim.mission_hold_progress >= sim.mission_hold_s:
			court_taken = true
			events.append("court")
			sim.sfx_requested.emit("horn", sim.mission_zone)
			for sq in sim.rom_squads:      # they can see whose the commander's yard is
				sq.morale = maxf(0.0, sq.morale - float(t.court_shock))


## The gates see a man in the open at `sight_px`; a blow or a shout brings the whole camp up.
func _watch() -> void:
	var see := float(t.sight_px) * (float(t.night_sight) if night else 1.0)
	for sq in sim.rom_squads:
		if sq.alive_count() == 0: continue
		var c := sq.centroid()
		var f := sim._nearest_visible_lus_fighter(c, see * (0.4 if reserve.has(sq.id) else 1.0))
		if f == null and not VillageWatch.hurt(sim, sq, 1.0) and sq.alive_count() == sq.members.size(): continue
		alarm_at = sim.sim_time
		alarm_pos = f.pos if f != null else c
		events.append("alarm")
		sim.sfx_requested.emit("horn", c)
		return


## The stores are ours: every man there lifts what he can, the rest burns.
func _load_up() -> void:
	events.append("stores")
	sim.sfx_requested.emit("loot", stores)
	var left := food
	for f in sim.fighters:
		if f.side == "lus" and f.alive and not f.extracted and not f.panicking and f.pos.distance_to(stores) <= stores_r + 24.0:
			var n := mini(left, int(t.carry_each))
			if n <= 0: break
			load[f.id] = n
			f.raid_carry.append("rations")
			left -= n
	burnt = left


func on_extract(f: HybridSim.Fighter) -> void:
	carried_out += int(load.get(f.id, 0))
	load.erase(f.id)


func mustered() -> bool:
	return alarm_at >= 0.0 and sim.sim_time - alarm_at >= float(t.night_muster_s if night else t.muster_s)


## Where the men from the tents are needed: the yard, the stores or the post with most of us around it.
func _pressed() -> Vector2:
	var best := sim.mission_zone
	var top := 0
	var spots := [sim.mission_zone, stores]
	for sq in sim.rom_squads:
		if not reserve.has(sq.id) and sq.alive_count() > 0 and not sq.routed: spots.append(sq.camp_post)
	for i in spots.size():
		var n := 1 if i < 2 else 0          # at equal numbers the yard and the stores matter more than a gate
		var near := 0
		for f in sim.fighters:
			if f.side == "lus" and f.alive and not f.extracted and f.pos.distance_to(spots[i]) <= float(t.need_px): near += 1
		if near > 0 and near + n > top:
			top = near + n
			best = spots[i]
	return best


func orders(sq: HybridSim.Squad) -> void:
	var c := sq.centroid()
	var asleep: bool = reserve.has(sq.id) and not mustered()
	var lost := court_taken or progress >= 1.0
	var goal := sq.camp_post
	var leash := 138.0                      # a guard goes no farther than this from his post
	var inside := sim.mission_lus_in_zone > 0 or progress > 0.0
	if mustered() and (sq.role == "legionario" or inside) or lost:
		goal = _pressed()
		leash = INF
	var threat := sim._nearest_visible_lus_fighter(c, 70.0 if asleep else 160.0)
	if threat != null and (leash == INF or threat.pos.distance_to(sq.camp_post) < leash or VillageWatch.hurt(sim, sq, 2.0)):
		VillageWatch.meet(sim, sq, threat, faced)
		return
	faced.erase(sq.id)
	if c.distance_to(goal) <= 26.0:
		sq.order = "defend"
		sq.anchor = goal
		sq.goal_anchor = goal
		sq.path = PackedVector2Array()
		sq.path_i = 0
	elif sq.repath_cd <= 0.0 or sq.order != "move":
		sq.order = "move"
		sq.goal_anchor = goal
		sq.path = sim.nav.find_path(c, goal)
		sq.path_i = 0
		sq.repath_cd = 0.9


# ─────────────────────────── the end ───────────────────────────

func check_end(lus_n: int, rom_n: int) -> void:
	var out := int(sim.stats.get("lus_extracted", 0))
	if rom_n == 0:
		_finish("VICTORY", "The garrison is beaten. The camp is yours.")
	elif lus_n == 0:
		if out == 0:
			_finish("DEFEAT", "The assault was broken at the camp.")
		else:
			_finish("WITHDRAWAL", "The stores burn behind you. The camp still stands." if progress >= 1.0 else "You drew off. The camp still stands.")
	elif sim.sim_time >= sim.time_limit_s:
		_finish("WITHDRAWAL" if out + lus_n > 0 else "DEFEAT", "Horns answer from the road: the patrols are coming back. You draw off.")


func _finish(verdict: String, reason: String) -> void:
	if verdict == "VICTORY":           # nobody is left to stop them: every man loads up, and what they cannot carry burns
		for id in load: carried_out += int(load[id])
		load.clear()
		if progress < 1.0:
			var men := sim.fighters.filter(func(f): return f.warrior_id != "" and f.alive).size()
			carried_out = mini(food, men * int(t.carry_won))
			progress = 1.0
	sim.stats["fort"] = result(verdict == "VICTORY")
	sim._finish_mission(verdict, reason)


## `sentinel.fort.result/1`: what the campaign applies once. `taken` came out on men's backs; `burnt` is gone for everybody.
## What a man dropped when he fell is lost with him.
func result(fell: bool) -> Dictionary:
	var gone := food if progress >= 1.0 else floori(food * progress)
	return {"format": "sentinel.fort.result/1", "fell": fell, "court": court_taken, "stores": snappedf(progress, 0.01), "food": food,
		"taken": carried_out, "burnt": gone - carried_out, "alarm_s": snappedf(alarm_at, 0.1)}


func briefing() -> String:
	return VillageWatch.tr_("Storm the commander's yard and break the garrison, or reach the stores, fire them and get out.")


func status_text() -> String:
	var tr_ := VillageWatch.tr_
	var yard: String = tr_.call("Yard taken") if court_taken else tr_.call("Yard %d/%ds") % [floori(sim.mission_hold_progress), ceili(sim.mission_hold_s)]
	var grain: String = tr_.call("No stores here") if food <= 0 else (tr_.call("Stores fired, %d rations on your men") % (carried_out + load.values().reduce(func(a, b): return a + b, 0)) if progress >= 1.0 else tr_.call("Stores %d%%") % roundi(progress * 100.0))
	var state: String = tr_.call("Quiet") if alarm_at < 0.0 else (tr_.call("The tents are up") if mustered() else tr_.call("Alarm: the tents are waking"))
	return "%s · %s · %s · %ds" % [yard, grain, state, ceili(maxf(0.0, sim.time_limit_s - sim.sim_time))]
