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
}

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
	if bool(cfg.get("start_stealth", true)):
		for sq in sim.lus_squads: sq.stealth = true
		if sim.hero_squad != null: sim.hero_squad.stealth = true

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
		var obj := "the praetor's tent scouted" if objective_done() else "without scouting the tent"
		_finish("WITHDRAWAL", "%s withdrawal, %s." % ["Orderly" if not pressed else "Hard-pressed", obj])
	return true

func _finish(verdict: String, reason: String) -> void:
	sim.stats["raid"] = result()
	sim._finish_mission(verdict, reason)

## Result contract (`sentinel.raid.result/1`), stable for future partial objectives (fires, prisoners, theft).
func result() -> Dictionary:
	return {
		"format": "sentinel.raid.result/1",
		"withdrawal": withdrawal,
		"alert_max": ALERT_NAMES[alert_max].to_lower(),
		"alarm_at_s": snappedf(alarm_t, 0.1),
		"alarm_reason": alarm_reason,
		"first_suspicion_s": snappedf(first_suspicion_s, 0.1),
		"silenced": silenced,
		"night": night,
		"objectives": [{"id": objective_id, "kind": "scout", "label": objective_label,
			"progress": snappedf(scout_progress / scout_s, 0.01), "state": "done" if objective_done() else ("partial" if scout_progress > 0.0 else "missed")}],
	}

func briefing() -> String:
	return "Night raid: scout the %s, then withdraw (V). Stay unseen (T toggles stealth), or fight." % objective_label.to_lower()

func status_text() -> String:
	var k := known_alert()
	var camp: String = "Camp: " + (ALERT_NAMES[k] if k >= 0 else "no alarm heard")
	var obj: String = "Tent scouted" if objective_done() else ("Scouting %d%%" % roundi(100.0 * scout_progress / scout_s) if scout_progress > 0.0 else "Scout the " + objective_label.to_lower())
	var left := maxi(0, ceili(sim.time_limit_s - sim.sim_time))
	return "%s · %s · Dawn in %d:%02d" % [camp, obj, left / 60, left % 60]
