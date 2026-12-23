class_name RaidWatch
extends RefCounted
## V0.9a camp raid rules, driven by HybridSim (mission_kind "camp_raid").
##
## - Roman sentries and patrols perceive Lusitanians: range (day/night, firelight, posture, cover) x facing (FOV) x
##   line of sight (impassable tiles block it; watchtowers see over their own palisade). Sleepers only hear.
## - Each observer squad fills a `watch` meter from what it actually saw. The camp alert escalates only from those
##   observed events: CALM -> SUSPICIOUS -> INVESTIGATING (a patrol walks to the last sighting) -> ALARM -> MOBILISED.
## - Romans act only on Lusitanians they have seen recently (Fighter.rom_known_t). The player sees only Romans a
##   Lusitanian can see (Fighter.lus_seen).
## Deterministic: no RNG draws, no wall clock; it runs inside HybridSim's fixed AI tick.

enum Alert { CALM, SUSPICIOUS, INVESTIGATING, ALARM, MOBILISED }
const ALERT_NAMES := ["Calm", "Suspicious", "Investigating", "Alarm", "Mobilised"]
const DEFAULTS := {
	"sight_day": 175.0, "sight_night": 105.0, "fov_deg": 100.0, "hear_r": 26.0, "tower_skip": 44.0,
	"stealth_range": 0.5, "run_range": 1.35, "concealed_range": 0.45, "gain": 1.0, "decay": 0.12,
	"suspicious": 0.25, "investigate": 0.55, "investigate_s": 6.0, "memory_s": 4.0, "witness_r": 90.0,
	"sleeper_hear": 30.0, "shout_s": 1.2, "mobilise_s": 12.0, "hunt_r": 240.0, "sweep_rate": 0.45,
	"lus_sight_day": 230.0, "lus_sight_night": 135.0, "stealth_speed": 0.55,
	"escort_speed": 0.8, "escort_range": 1.3,
}
const GOAL_KINDS := ["stores", "prisoners", "arms"]

var sim: HybridSim
var t := DEFAULTS.duplicate()
var night := true
var lights: Array = []           ## [{pos, r}] firelight: anyone inside is seen at day range
var alert := Alert.CALM
var alert_max := Alert.CALM
var alarm_t := -1.0               ## sim_time of the alarm
var alarm_reason := ""
var known_pos := Vector2.INF      ## the camp's last confirmed sighting (shared only after the alarm)
var first_suspicion_s := -1.0
var silenced := 0                 ## Romans killed with no awake witness
var bodies: Array[Vector2] = []   ## unwitnessed bodies a patrol may still find
var objective_id := "scout"
var objective_label := ""
var scout_s := 4.0
var scout_progress := 0.0         ## seconds a warrior has spent observing the objective (partial objectives)
var withdrawal := ""              ## organised | under_pressure | defeat | held_field (set at the end)
var contact_after_alarm := false  ## a band fought once the camp was roused: any withdrawal after that is hard-pressed
var events: Array[String] = []    ## short log of observable escalations (HUD / telemetry)
## V0.9b objectives tied to camp entities, one Dictionary each (data: roman-camp-raid.json `objectives`, picked by the
## camp's profile). Common keys: id, kind (stores|prisoners|arms), label, entity, pos, radius, until_alert, reward,
## consequence; runtime: known (seen by a warrior, or briefed), progress 0..1, state (hidden|available|locked|done).
## stores: amount, destroyed, work_s, smoke_at. prisoners: count, freed, evacuated, escort. arms: items (left in the
## depot), carried (on warriors), recovered, lost, goal. Work happens while an unhurried warrior stands at the entity.
var goals: Array[Dictionary] = []
var priority := ""                ## the objective the player chose to put first (scout id or a goal id)
var priority_initial := ""        ## the briefed priority, before any change during the raid
var camp_id := ""
var army_id := ""

func _init(p_sim: HybridSim, cfg: Dictionary) -> void:
	sim = p_sim
	for k in cfg.get("perception", {}):
		t[k] = float(cfg.perception[k])
	night = bool(cfg.get("night", true))
	lights = cfg.get("lights", [])
	var o: Dictionary = cfg.get("objective", {})
	objective_id = str(o.get("id", "scout"))
	objective_label = str(o.get("label", "objective"))
	scout_s = float(o.get("scout_s", 4.0))
	for sq in sim.rom_squads:
		sq.raid_base_heading = sq.heading
	camp_id = str(cfg.get("camp_id", ""))
	army_id = str(cfg.get("army_id", ""))
	for od: Dictionary in cfg.get("objectives", []):
		if not (str(od.get("kind", "")) in GOAL_KINDS): continue
		var g := od.duplicate(true)
		g.pos = Vector2(float(od.pos[0]), float(od.pos[1]))
		g.radius = float(od.get("radius", 28.0))
		g.until_alert = ALERT_NAMES.map(func(n): return n.to_lower()).find(str(od.get("until_alert", "mobilised")))
		if g.until_alert < 0: g.until_alert = Alert.MOBILISED
		g.known = bool(od.get("known", false))
		g.progress = 0.0
		g.state = "available" if g.known else "hidden"
		match str(g.kind):
			"stores": g.destroyed = 0; g.smoke_at = -1.0
			"prisoners": g.freed = false; g.evacuated = 0; g.escort = null
			"arms": g.items = (od.get("items", []) as Array).duplicate(); g.carried = 0; g.recovered = []; g.lost = []
		goals.append(g)
	priority = str(cfg.get("priority", objective_id))
	priority_initial = priority
	if bool(cfg.get("start_stealth", true)):
		for sq in sim.lus_squads: sq.stealth = true
		if sim.hero_squad != null: sim.hero_squad.stealth = true
	_lusitanian_perception()   # V0.9b: the plan is made before the first tick; show only what the band already sees

# ─────────────────────────── Tick (HybridSim AI cadence) ───────────────────────────

func tick(dt: float) -> void:
	if sim.sim_time >= sim.time_limit_s and night:
		night = false
		raise_alarm(Vector2.INF, "Dawn breaks over the camp")
	for f in sim.fighters:
		if f.side == "lus":
			f.rom_known_t = maxf(0.0, f.rom_known_t - dt)
			f.exposure = 0.0
	for sq in sim.lus_squads + ([sim.hero_squad] if sim.hero_squad != null else []):
		if alert >= Alert.ALARM and not contact_after_alarm and sim.in_melee(sq):
			contact_after_alarm = true
		if sq.stealth and sim.in_melee(sq):
			sq.stealth = false                 # fighting breaks the posture; the player must re-enter it
			events.append("%s broke stealth" % sq.name)
			sim.order_issued.emit({"kind": "stealth_off", "pos": sq.centroid(), "heading": sq.heading, "squad_ids": [sq.id], "origins": [sq.centroid()]})
	_roman_perception(dt)
	_lusitanian_perception()
	_update_objective(dt)
	_update_goals(dt)
	_update_alert()

func is_awake(sq: HybridSim.Squad) -> bool:
	return sq.raid_role != "garrison" or alert >= Alert.ALARM

func _roman_perception(dt: float) -> void:
	for sq in sim.rom_squads:
		var al := sq.alive_members()
		if sq.routed or al.is_empty(): continue
		if sq.shout_t > 0.0:
			sq.shout_t -= dt
			if sq.shout_t <= 0.0:
				raise_alarm(sq.centroid(), "%s shouted a warning" % sq.name)
		if not is_awake(sq):
			for m in al:
				var f := _nearest_lus(m.pos, t.sleeper_hear)
				if f != null:
					f.rom_known_t = t.memory_s
					raise_alarm(f.pos, "%s woke to a footstep" % sq.name)
					break
			continue
		var best := 0.0
		for m in al:
			for f in sim.fighters:
				if f.side != "lus" or not f.alive or f.extracted: continue
				var g := sight_gain(sq, m.pos, f)
				if g <= 0.0: continue
				f.rom_known_t = t.memory_s
				f.exposure = maxf(f.exposure, g)
				if g > best:
					best = g
					sq.last_seen = f.pos
			for b in bodies:
				if _sees_point(sq, m.pos, b, t.sight_night if night else t.sight_day):
					bodies.erase(b)
					raise_alarm(b, "%s found a body" % sq.name)
					break
		if best > 0.0:
			sq.watch = minf(1.2, sq.watch + best * t.gain * dt)
			if alert >= Alert.ALARM:
				known_pos = sq.last_seen
		else:
			sq.watch = maxf(0.0, sq.watch - t.decay * dt)
		if sq.watch >= 1.0 and alert < Alert.ALARM:
			raise_alarm(sq.last_seen, "%s spotted raiders" % sq.name)
		elif sq.watch >= t.investigate and sq.investigate_t <= 0.0 and alert < Alert.ALARM:
			_dispatch(sq)
		if sq.watch >= t.suspicious and first_suspicion_s < 0.0:
			first_suspicion_s = sim.sim_time

## 0 when unseen, else 0.15..1 (closer = faster detection). Pure function of the current state.
func sight_gain(sq: HybridSim.Squad, from: Vector2, f: HybridSim.Fighter) -> float:
	var r := _range_for(f)
	var d := from.distance_to(f.pos)
	if d > r: return 0.0
	if d > t.hear_r and absf(angle_difference(sq.heading, (f.pos - from).angle())) > deg_to_rad(t.fov_deg) * 0.5:
		return 0.0
	if not line_of_sight(from, f.pos, sq.raid_tower): return 0.0
	return clampf(1.0 - d / r, 0.0, 1.0) * 0.85 + 0.15

func _range_for(f: HybridSim.Fighter) -> float:
	var r: float = t.sight_night if night else t.sight_day
	if lit(f.pos) or f.strike_anim_t > 0.0 or f.windup_t > 0.0 or f.throwing:
		r = t.sight_day                       # firelight and the noise of a fight carry
	elif f.group != null and f.group.stealth:
		r *= t.stealth_range
	elif f.running or f.retreating:
		r *= t.run_range
	if f.group != null and f.group.raid_escort > 0:
		r *= t.escort_range                   # a file of freed captives is hard to hide
	if f.concealed:
		r *= t.concealed_range
	return r

func lit(p: Vector2) -> bool:
	for l in lights:
		if p.distance_to(l.pos) <= float(l.r): return true
	return false

## Impassable tiles (palisade, tents, trees, rocks) block sight. A watchtower sees over its first `tower_skip` px.
func line_of_sight(a: Vector2, b: Vector2, tower := false) -> bool:
	var dist := a.distance_to(b)
	var steps := int(dist / 6.0) + 1
	for i in range(1, steps):
		var p := a.lerp(b, float(i) / float(steps))
		if tower and p.distance_to(a) <= t.tower_skip: continue
		if not sim.map.passable(p): return false
	return true

func _sees_point(sq: HybridSim.Squad, from: Vector2, p: Vector2, r: float) -> bool:
	var d := from.distance_to(p)
	if d > r: return false
	if d > t.hear_r and absf(angle_difference(sq.heading, (p - from).angle())) > deg_to_rad(t.fov_deg) * 0.5: return false
	return line_of_sight(from, p, sq.raid_tower)

func _nearest_lus(p: Vector2, r: float) -> HybridSim.Fighter:
	var best: HybridSim.Fighter = null
	var bd := r
	for f in sim.fighters:
		if f.side != "lus" or not f.alive or f.extracted: continue
		var d := p.distance_to(f.pos)
		if d <= bd: bd = d; best = f
	return best

## What the player's warriors can see. No facing: a band watches all around, but night and walls still apply.
## Sentries carry torches: they are the camp's visible part, patrols and sleepers are found only up close.
func _lusitanian_perception() -> void:
	for f in sim.fighters:
		if f.side == "rom": f.lus_seen = false
	for l in sim.fighters:
		if l.side != "lus" or not l.alive or l.extracted: continue
		var r: float = t.lus_sight_night if night else t.lus_sight_day
		for f in sim.fighters:
			if f.side != "rom" or f.lus_seen or not f.alive or f.extracted: continue
			# Firelight, and the torch every sentry keeps, show a Roman from day range.
			var rr := maxf(r, t.lus_sight_day) if lit(f.pos) or (f.group != null and f.group.raid_role == "sentry") else r
			if l.pos.distance_to(f.pos) <= rr and line_of_sight(l.pos, f.pos, false):
				f.lus_seen = true
	for sq in sim.rom_squads:
		for m in sq.members:
			if m.lus_seen:
				sq.lus_last_pos = sq.centroid()
				sq.lus_seen_at = sim.sim_time
				break

func _update_objective(dt: float) -> void:
	if scout_progress >= scout_s: return
	for f in sim.fighters:
		if f.side == "lus" and f.alive and not f.extracted and not f.panicking and f.pos.distance_to(sim.mission_zone) <= sim.mission_radius:
			scout_progress = minf(scout_s, scout_progress + dt)
			if scout_progress >= scout_s:
				events.append("Praetor's tent scouted")
				sim.sfx_requested.emit("loot", sim.mission_zone)
			return

func objective_done() -> bool:
	return scout_progress >= scout_s

# ─────────────────────────── V0.9b objectives on camp entities ───────────────────────────

func goal(id: String) -> Dictionary:
	for g in goals:
		if g.id == id: return g
	return {}

## A warrior who can work at an objective: alive, on the field, not panicking and not locked in a fight, and either
## inside the ring or in a band anchored on it (a band ordered to the smithy spreads in formation around it).
func _workers(g: Dictionary) -> Array:
	var out := []
	for f in sim.fighters:
		if f.side != "lus" or not f.alive or f.extracted or f.panicking: continue
		var d := f.pos.distance_to(g.pos)
		var anchored: bool = f.group != null and f.group.anchor.distance_to(g.pos) <= g.radius and d <= g.radius * 2.2
		if (d <= g.radius or anchored) and not (f.group != null and sim.in_melee(f.group)):
			out.append(f)
	return out

func _update_goals(dt: float) -> void:
	for g in goals:
		if g.kind == "stores" and g.smoke_at >= 0.0 and sim.sim_time >= g.smoke_at:
			g.smoke_at = -1.0
			raise_alarm(g.pos, "Smoke rises from the %s" % str(g.label).to_lower())
		if not g.known and _seen_by_raiders(g.pos):
			g.known = true
			g.state = "available"
			events.append("Found: %s" % g.label)
		if g.state == "done" or not g.known: continue
		if alert >= g.until_alert:
			g.state = "locked"            # guarded once the camp is roused this far: no more work here
			continue
		g.state = "available"
		var ws := _workers(g)
		if ws.is_empty(): continue
		match str(g.kind):
			"stores":
				if g.progress <= 0.0:
					g.smoke_at = sim.sim_time + float(g.get("smoke_alarm_s", 35.0))   # the fire will be seen: a clock starts
					sim.sfx_requested.emit("trap_snap", g.pos)
				g.progress = minf(1.0, g.progress + dt * mini(ws.size(), 3) / float(g.work_s))
				g.destroyed = floori(float(g.amount) * g.progress + 0.0001)
				if g.progress >= 1.0:
					g.state = "done"
					lights.append({"pos": g.pos, "r": float(g.get("fire_r", 70.0))})   # the stores burn: the spot is lit
					events.append("%s destroyed" % g.label)
					sim.sfx_requested.emit("loot", g.pos)
			"prisoners":
				g.progress = minf(1.0, g.progress + dt / float(g.work_s))
				if g.progress >= 1.0:
					g.state = "done"
					g.freed = true
					g.escort = ws[0].group
					g.escort.raid_escort += int(g.count)
					events.append("%d captives freed: get them out" % int(g.count))
					sim.sfx_requested.emit("free_prisoner", g.pos)
			"arms":
				var porter: HybridSim.Fighter = null
				for f in ws:
					if f.raid_carry.size() < int(g.get("carry_max", 1)): porter = f; break
				if porter == null or g.items.is_empty(): continue
				g.progress = minf(1.0, g.progress + dt / float(g.work_s))
				if g.progress >= 1.0:
					g.progress = 0.0
					porter.raid_carry.append(str(g.items.pop_front()))
					g.carried += 1
					sim.sfx_requested.emit("loot", g.pos)
					if g.items.is_empty():
						g.state = "done"
						events.append("%s emptied" % g.label)

func _seen_by_raiders(p: Vector2) -> bool:
	var r: float = t.lus_sight_night if night else t.lus_sight_day
	for f in sim.fighters:
		if f.side == "lus" and f.alive and not f.extracted and f.pos.distance_to(p) <= r and line_of_sight(f.pos, p, false):
			return true
	return false

## A warrior leaving the field takes out what he carries; the first of an escort band out brings the captives.
func on_extract(f: HybridSim.Fighter) -> void:
	for g in goals:
		if g.kind == "arms" and not f.raid_carry.is_empty():
			g.recovered.append_array(f.raid_carry)
			g.carried -= f.raid_carry.size()
			f.raid_carry.clear()
		elif g.kind == "prisoners" and g.freed and g.escort == f.group and f.group.raid_escort > 0:
			g.evacuated += int(g.count)
			f.group.raid_escort = 0
			events.append("%d captives evacuated" % int(g.count))

## A raider who falls drops what he carries; captives whose whole band falls scatter in the camp (not recovered).
func _on_lus_down(f: HybridSim.Fighter) -> void:
	for g in goals:
		if g.kind == "arms" and not f.raid_carry.is_empty():
			g.lost.append_array(f.raid_carry)
			g.carried -= f.raid_carry.size()
			f.raid_carry.clear()
		elif g.kind == "prisoners" and g.escort != null and g.escort == f.group and f.group.alive_count() == 0:
			f.group.raid_escort = 0

## The amount actually gained so far for an objective (units destroyed, captives out, items out, scouting done).
func gained(id: String) -> int:
	if id == objective_id: return 1 if objective_done() else 0
	var g := goal(id)
	if g.is_empty(): return 0
	match str(g.kind):
		"stores": return int(g.destroyed)
		"prisoners": return int(g.evacuated)
		"arms": return g.recovered.size()
	return 0

## Whether an objective was fully met: all stores burnt, all captives out, `goal` items out, tent scouted.
func fulfilled(id: String) -> bool:
	if id == objective_id: return objective_done()
	var g := goal(id)
	if g.is_empty(): return false
	match str(g.kind):
		"stores": return int(g.destroyed) >= int(g.amount)
		"prisoners": return int(g.evacuated) >= int(g.count)
		"arms": return g.recovered.size() >= int(g.get("goal", 1))
	return false

func set_priority(id: String) -> bool:
	if id != objective_id and (goal(id).is_empty() or not goal(id).known): return false   # never a target not yet found
	if id != priority and fulfilled(id): return false   # consolidation: a goal already met earns its gain, not 'complete'
	priority = id
	if sim.sim_time <= 0.0: priority_initial = id
	return true

## Objectives the player can know about now: the briefed tent and every goal a warrior has found.
func known_objectives() -> Array:
	var out := [{"id": objective_id, "kind": "scout", "label": objective_label}]
	for g in goals:
		if g.known: out.append({"id": g.id, "kind": g.kind, "label": g.label})
	return out

## complete | partial | none | defeat. Complete = the priority fully met; partial = something was gained.
func raid_outcome() -> String:
	if withdrawal == "defeat": return "defeat"
	if fulfilled(priority): return "complete"
	if gained(objective_id) > 0 or goals.any(func(g): return gained(g.id) > 0): return "partial"
	return "none"

## A suspicious observer sends the nearest awake patrol (or itself, if it is one) to look.
func _dispatch(seer: HybridSim.Squad) -> void:
	var who: HybridSim.Squad = seer if seer.raid_role == "patrol" else null
	if who == null:
		var bd := INF
		for sq in sim.rom_squads:
			if sq.raid_role != "patrol" or sq.routed or sq.alive_count() == 0: continue
			var d := sq.centroid().distance_to(seer.last_seen)
			if d < bd: bd = d; who = sq
	seer.investigate_t = t.investigate_s      # the seer itself keeps facing the spot meanwhile
	if who != null and who != seer:
		who.investigate_t = t.investigate_s
	if who != null:
		who.investigate_pos = seer.last_seen
		who.investigate_arrived = false
		events.append("%s investigates" % who.name)

func raise_alarm(at: Vector2, reason: String) -> void:
	if alert >= Alert.ALARM: return
	alert = Alert.ALARM
	alert_max = maxi(alert_max, alert)
	alarm_t = sim.sim_time
	alarm_reason = reason
	if at != Vector2.INF: known_pos = at
	events.append(reason)
	for sq in sim.rom_squads:
		sq.alerted = true
	sim.sfx_requested.emit("horn", at if at != Vector2.INF else sim.mission_zone)

func _update_alert() -> void:
	if alert == Alert.ALARM and sim.sim_time - alarm_t >= t.mobilise_s:
		alert = Alert.MOBILISED
		events.append("The garrison is mobilised")
	if alert < Alert.ALARM:
		var hi := 0.0
		var investigating := false
		for sq in sim.rom_squads:
			if sq.routed or sq.alive_count() == 0: continue
			hi = maxf(hi, sq.watch)
			investigating = investigating or (sq.raid_role == "patrol" and sq.investigate_t > 0.0)
		alert = Alert.INVESTIGATING if investigating else (Alert.SUSPICIOUS if hi >= t.suspicious else Alert.CALM)
	alert_max = maxi(alert_max, alert)

## Per-squad state, for the observed cue drawn over a visible Roman group.
func squad_state(sq: HybridSim.Squad) -> int:
	if alert >= Alert.ALARM: return Alert.ALARM
	if not is_awake(sq): return -1
	if sq.investigate_t > 0.0: return Alert.INVESTIGATING
	if sq.watch >= t.suspicious: return Alert.SUSPICIOUS
	return Alert.CALM

## The alert as the player can know it: the horn is heard by all; below that, only what a visible Roman shows.
func known_alert() -> int:
	if alert >= Alert.ALARM: return alert
	var best := -1
	for sq in sim.rom_squads:
		if sq.routed or sq.alive_count() == 0: continue
		if sq.members.any(func(m): return m.lus_seen and m.alive):
			best = maxi(best, squad_state(sq))
	return best

# ─────────────────────────── Combat hooks ───────────────────────────

## A Roman hit but alive shouts unless silenced first; a Lusitanian hit by a Roman was already known.
func on_hit(victim: HybridSim.Fighter, attacker: HybridSim.Fighter) -> void:
	if attacker != null: attacker.rom_known_t = t.memory_s
	if victim.side == "rom" and victim.alive and victim.group != null and victim.group.shout_t <= 0.0 and alert < Alert.ALARM:
		victim.group.shout_t = t.shout_s

func on_death(victim: HybridSim.Fighter) -> void:
	if victim.side == "lus":
		_on_lus_down(victim)
		return
	if victim.side != "rom" or alert >= Alert.ALARM: return
	for sq in sim.rom_squads:
		for m in sq.alive_members():
			var d := m.pos.distance_to(victim.pos)
			if not is_awake(sq):
				if d <= t.sleeper_hear * 1.5:
					raise_alarm(victim.pos, "%s woke to a death cry" % sq.name)
					return
			elif d <= t.witness_r and line_of_sight(m.pos, victim.pos, sq.raid_tower):
				raise_alarm(victim.pos, "%s saw a comrade fall" % sq.name)
				return
	if victim.group != null and victim.group.alive_count() == 0:
		victim.group.shout_t = 0.0           # nobody left to shout
	silenced += 1
	bodies.append(victim.pos)

# ─────────────────────────── Roman orders (replace the generic AI in a raid) ───────────────────────────

func orders(sq: HybridSim.Squad) -> void:
	if sq.investigate_t > 0.0 and sq.raid_role != "patrol":
		sq.investigate_t -= 0.15
	if alert >= Alert.MOBILISED or (alert == Alert.ALARM and sq.raid_role != "garrison"):
		_hunt(sq)
		return
	if alert == Alert.ALARM:          # waking: form up on the post, face the trouble
		_hold(sq, sq.camp_post, (known_pos - sq.camp_post).angle() if known_pos != Vector2.INF else sq.raid_base_heading)
		return
	match sq.raid_role:
		"sentry":
			var h := sq.raid_base_heading + sq.raid_sweep * sin(sim.sim_time * t.sweep_rate + float(sq.id))
			if sq.investigate_t > 0.0 and sq.last_seen != Vector2.INF:
				h = (sq.last_seen - sq.centroid()).angle()
			_hold(sq, sq.camp_post, h)
		"patrol":
			_patrol(sq)
		_:
			_hold(sq, sq.camp_post, sq.raid_base_heading)

func _patrol(sq: HybridSim.Squad) -> void:
	var c := sq.centroid()
	if sq.investigate_t > 0.0 and sq.investigate_pos != Vector2.INF:
		if c.distance_to(sq.investigate_pos) <= 26.0 or sq.investigate_arrived:
			sq.investigate_arrived = true
			sq.investigate_t -= 0.15
			_hold(sq, c, sq.raid_base_heading + sim.sim_time * 1.3)   # look around
			if sq.investigate_t <= 0.0:
				sq.investigate_pos = Vector2.INF
				events.append("%s found nothing" % sq.name)
		else:
			_go(sq, sq.investigate_pos)
		return
	if sq.raid_route.is_empty():
		_hold(sq, sq.camp_post, sq.raid_base_heading)
		return
	var wp := sq.raid_route[sq.raid_route_i]
	if c.distance_to(wp) <= 22.0:
		sq.raid_route_i = (sq.raid_route_i + 1) % sq.raid_route.size()
		wp = sq.raid_route[sq.raid_route_i]
		sq.repath_cd = 0.0
	_go(sq, wp)

func _hunt(sq: HybridSim.Squad) -> void:
	sq.alerted = true
	var c := sq.centroid()
	var threat := sim._nearest_visible_lus_fighter(c, t.hunt_r if sq.raid_role != "sentry" else 120.0)
	if threat != null:
		sq.order = "attack"
		sq.anchor = threat.pos
		sq.target_heading = (threat.pos - c).angle()
		if sq.repath_cd <= 0.0:
			sq.path = sim.nav.find_path(c, threat.pos)
			sq.path_i = 0
			sq.repath_cd = 0.9
		return
	if sq.raid_role != "sentry" and known_pos != Vector2.INF:
		if c.distance_to(known_pos) > 28.0:
			_go(sq, known_pos)
		else:
			_hold(sq, c, sq.raid_base_heading + sim.sim_time * 0.9)   # secure the spot and search around it
		return
	_hold(sq, sq.camp_post, sq.raid_base_heading)

func _hold(sq: HybridSim.Squad, at: Vector2, heading: float) -> void:
	if sq.centroid().distance_to(at) > 24.0:
		_go(sq, at)
		return
	sq.order = "defend"
	sq.anchor = at
	sq.goal_anchor = at
	sq.target_heading = heading
	sq.path.clear()
	sq.path_i = 0

func _go(sq: HybridSim.Squad, goal: Vector2) -> void:
	sq.goal_anchor = goal
	if sq.repath_cd <= 0.0 or sq.order != "move":
		sq.order = "move"
		sq.path = sim.nav.find_path(sq.centroid(), goal)
		sq.path_i = 0
		sq.repath_cd = 0.9

# ─────────────────────────── End of the raid ───────────────────────────

## Called by HybridSim._check_end. Returns true when it finished the battle.
func check_end(lus_n: int, rom_n: int) -> bool:
	var hero := sim.hero
	var total := int(sim.stats.get("lus_total", 0))
	var out := int(sim.stats.get("lus_extracted", 0))
	if rom_n == 0:
		withdrawal = "held_field"
		_finish("VICTORY", "The garrison was destroyed.")
		return true
	if hero != null and not hero.alive:
		withdrawal = "defeat"
		_finish("DEFEAT", "%s fell inside the camp." % sim.hero_squad.name)
		return true
	if lus_n > 0: return false
	var lost := total - out
	if out == 0 or out * 2 < total:
		withdrawal = "defeat"
		_finish("DEFEAT", "The raiding party was broken.")
	else:
		var scattered := sim.fighters.any(func(f): return f.side == "lus" and f.alive and not f.extracted)   # fled in panic
		var pressed := alert >= Alert.ALARM and (lost > 0 or scattered or contact_after_alarm or sim.fighters.any(func(f): return f.side == "lus" and f.has_rallied))
		withdrawal = "under_pressure" if pressed else "organised"
		var obj: String = {"complete": "objective achieved", "partial": "partial success", "none": "nothing gained"}[raid_outcome()]
		_finish("WITHDRAWAL", tr("Orderly withdrawal, %s." if not pressed else "Hard-pressed withdrawal, %s.") % tr(obj))
	return true

func _finish(verdict: String, reason: String) -> void:
	sim.stats["raid"] = result()
	sim._finish_mission(verdict, reason)

## Result contract (`sentinel.raid.result/1`). V0.9b adds fields only (old readers keep working): the camp and army
## identity, the priority, the graded outcome, what was destroyed, freed, evacuated and carried off, and the losses.
func result() -> Dictionary:
	var objs := [{"id": objective_id, "kind": "scout", "label": objective_label,
		"progress": snappedf(scout_progress / scout_s, 0.01), "state": "done" if objective_done() else ("partial" if scout_progress > 0.0 else "missed")}]
	var destroyed := 0
	var held := 0
	var freed := 0
	var evacuated := 0
	var recovered: Array = []
	var lost_items: Array = []
	for g in goals:
		var row := {"id": g.id, "kind": g.kind, "label": g.label, "entity": g.get("entity", {}), "known": g.known,
			"reward": g.get("reward", {}), "consequence": g.get("consequence", {}), "gained": gained(g.id),
			"state": "done" if fulfilled(g.id) else ("partial" if gained(g.id) > 0 or g.progress > 0.0 or (g.kind == "prisoners" and g.freed) else ("hidden" if not g.known else "missed"))}
		match str(g.kind):
			"stores":
				destroyed += int(g.destroyed)
				row.merge({"amount": int(g.amount), "destroyed": int(g.destroyed), "progress": snappedf(g.progress, 0.01)})
			"prisoners":
				held += int(g.count)
				freed += int(g.count) if g.freed else 0
				evacuated += int(g.evacuated)
				row.merge({"held": int(g.count), "freed": int(g.count) if g.freed else 0, "evacuated": int(g.evacuated),
					"progress": snappedf(float(g.evacuated) / maxf(1.0, float(g.count)), 0.01)})
			"arms":
				recovered.append_array(g.recovered)
				lost_items.append_array(g.lost)
				row.merge({"recovered": g.recovered.duplicate(), "left": g.items.size(), "goal": int(g.get("goal", 1)),
					"progress": snappedf(float(g.recovered.size()) / maxf(1.0, float(g.get("goal", 1))), 0.01)})
		objs.append(row)
	for f in sim.fighters:   # still carried at the end (never got out): not recovered
		if f.side == "lus" and not f.extracted: lost_items.append_array(f.raid_carry)
	var lus_dead := sim.fighters.filter(func(f): return f.side == "lus" and not f.alive).size()
	var rom_dead := sim.fighters.filter(func(f): return f.side == "rom" and not f.alive).size()
	return {
		"format": "sentinel.raid.result/1",
		"withdrawal": withdrawal,
		"alert_max": ALERT_NAMES[alert_max].to_lower(),
		"alarm_at_s": snappedf(alarm_t, 0.1),
		"alarm_reason": alarm_reason,
		"first_suspicion_s": snappedf(first_suspicion_s, 0.1),
		"silenced": silenced,
		"night": night,
		"objectives": objs,
		"camp": {"id": camp_id, "army_id": army_id},
		"priority": priority, "priority_initial": priority_initial,
		"outcome": raid_outcome(),
		"provisions_destroyed": destroyed,
		"prisoners": {"held": held, "freed": freed, "evacuated": evacuated, "not_recovered": held - evacuated},
		"equipment_recovered": recovered,
		"equipment_lost": lost_items,
		"losses": {"lusitanian_dead": lus_dead, "roman_dead": rom_dead},
	}

func briefing() -> String:
	var known := known_objectives().map(func(o): return tr(str(o.label)).to_lower())
	return tr("Night raid: choose a priority (%s), get it done and withdraw (V). Stay unseen (T toggles stealth).") % ", ".join(known)

func label_of(id: String) -> String:
	if id == objective_id: return tr(objective_label)
	return tr(str(goal(id).get("label", id)))

## Progress of one objective as the player reads it.
func progress_text(id: String) -> String:
	if id == objective_id:
		return tr("scouted") if objective_done() else "%d%%" % roundi(100.0 * scout_progress / scout_s)
	var g := goal(id)
	if g.is_empty(): return ""
	var lock := tr(" (guarded)") if g.state == "locked" else ""
	match str(g.kind):
		"stores": return tr("%d/%d burnt%s") % [int(g.destroyed), int(g.amount), lock]
		"prisoners": return (tr("%d out") % int(g.evacuated) if g.evacuated > 0 else (tr("%d freed, escort them out") % int(g.count) if g.freed else tr("%d held%s") % [int(g.count), lock]))
		"arms": return tr("%d out, %d carried / %d%s") % [g.recovered.size(), int(g.carried), int(g.get("goal", 1)), lock]
	return ""

func status_text() -> String:
	var k := known_alert()
	var camp: String = tr("Camp: ") + tr(ALERT_NAMES[k] if k >= 0 else "no alarm heard")
	var obj := "★ %s %s" % [label_of(priority), progress_text(priority)]
	var risk := ""
	for g in goals:
		if g.kind == "stores" and g.smoke_at >= 0.0:
			risk = tr(" · Smoke seen in %ds") % ceili(g.smoke_at - sim.sim_time)
	var left := maxi(0, ceili(sim.time_limit_s - sim.sim_time))
	return tr("%s · %s%s · V withdraw · Dawn in %d:%02d") % [camp, obj, risk, left / 60, left % 60]
