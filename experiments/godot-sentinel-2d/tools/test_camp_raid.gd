extends SceneTree
## V0.9a camp raid: perception, progressive alert, stealth, withdrawal, information limits and determinism.
## Headless and deterministic (fixed seed, fixed step).
var failed := 0
var checks := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	print(("[PASS] " if ok else "[FAIL] ") + label)
	if not ok: failed += 1

func new_raid(mode := HybridSim.ControlMode.MODE_A_TACTICAL, p_seed := 147) -> HybridSim:
	var map := EaglesRoadMap.new()
	var loaded := HybridEncounterAdapter.load_imported_scenario(HybridEncounterAdapter.ROMAN_CAMP_PATH, map)
	var enc := HybridEncounterAdapter.apply_raid(loaded.encounter, HybridEncounterAdapter.load_raid_data())
	var sim := HybridSim.new(map, Nav2D.new(map))
	sim.start_encounter(enc, mode, p_seed)
	return sim

func squad(sim: HybridSim, name: String) -> HybridSim.Squad:
	for sq in sim.rom_squads + sim.lus_squads:
		if sq.name == name: return sq
	return null

func run(sim: HybridSim, seconds: float) -> void:
	for i in int(seconds / HybridSim.FIXED_DT):
		sim.step()
		if sim.ended: return

## Moves a whole band (and nothing else) to `p`, keeping it out of everyone's way.
func place(sq: HybridSim.Squad, p: Vector2) -> void:
	for m in sq.members:
		m.pos = p
		m.goal = p
		m.has_goal = false
	sq.anchor = p
	sq.goal_anchor = p
	sq.order = "defend"
	sq.path.clear()

func park_all_lus(sim: HybridSim, p: Vector2) -> void:
	for sq in sim.lus_squads + [sim.hero_squad]:
		place(sq, p)

func _initialize() -> void:
	# 1. A raid starts without combat: the garrison stays on its posts and nobody is fighting.
	var sim := new_raid()
	check(sim.last_validation.ok and sim.mission_kind == "camp_raid" and sim.raid != null, "Raid encounter validates and starts")
	check(sim.lus_squads.all(func(q): return q.stealth) and sim.hero_squad.stealth, "Raiders start in stealth posture")
	run(sim, 12.0)
	check(sim.raid.alert == RaidWatch.Alert.CALM and sim.stats.rom_dead == 0 and int(sim.stats.get("lus_dead", 0)) == 0, "12 s in: camp calm, no casualties")
	check(not sim.rom_squads.any(func(q): return q.order == "attack"), "No Roman group is attacking at the start")
	var patrol := squad(sim, "Courtyard Patrol")
	check(patrol.centroid().distance_to(patrol.camp_post) > 60.0, "Patrols walk their routes")
	var garrison := squad(sim, "First Cohort Tents")
	check(garrison.centroid().distance_to(garrison.camp_post) < 12.0, "Sleeping tents stay put")

	# 1b. R6B validation: sneaking past a sentry's back nobody strikes him; upright, or once he turns on them, they do.
	for how in ["sneaking", "upright", "he turns"]:
		sim = new_raid()
		var tower := squad(sim, "North-East Tower")
		var bears := squad(sim, "Bears")
		var at := tower.centroid()
		tower.heading = -PI * 0.5
		place(bears, at + Vector2(-14, 22))
		bears.stealth = how != "upright"
		sim.cmd_move([bears], at + Vector2(-50, 64))
		if how == "he turns":
			sim.raid.raise_alarm(at, "test")
			for m in bears.members: m.rom_known_t = 9.0
		var struck := false
		for i in (90 if how == "he turns" else 20):
			sim.step()
			struck = struck or bears.members.any(func(f): return f.target != null)
		check(struck == (how != "sneaking"), "%s, a marching band %s the sentry beside it" % [how.capitalize(), "goes for" if struck else "leaves"])

	# 2. Perception: facing, line of sight, night and posture.
	sim = new_raid()
	var gate := squad(sim, "South Gate Watch")   # tower at the south gate, facing south
	var probe: HybridSim.Fighter = sim.lus_squads[0].members[0]
	var r := sim.raid
	gate.heading = PI * 0.5
	probe.pos = gate.centroid() + Vector2(0, 70)
	sim.lus_squads[0].stealth = false
	check(r.sight_gain(gate, gate.centroid(), probe) > 0.0, "Sentry sees an upright raider 70 px ahead at night")
	gate.heading = -PI * 0.5
	check(r.sight_gain(gate, gate.centroid(), probe) == 0.0, "...but not with its back turned (FOV)")
	gate.heading = PI * 0.5
	sim.lus_squads[0].stealth = true
	check(r.sight_gain(gate, gate.centroid(), probe) == 0.0, "...and not a stealthy raider at the same distance")
	probe.pos = gate.centroid() + Vector2(0, 40)
	check(r.sight_gain(gate, gate.centroid(), probe) > 0.0, "A stealthy raider is still seen up close")
	sim.lus_squads[0].stealth = false
	probe.pos = gate.centroid() + Vector2(0, 140)
	check(r.sight_gain(gate, gate.centroid(), probe) == 0.0, "Night limits sight to %d px" % int(r.t.sight_night))
	r.night = false
	check(r.sight_gain(gate, gate.centroid(), probe) > 0.0, "Daylight would reveal the same raider")
	r.night = true
	var inner := squad(sim, "First Cohort Tents").camp_post
	check(not r.line_of_sight(Vector2(456, 520), inner), "The palisade blocks sight from outside")
	check(r.line_of_sight(gate.centroid(), gate.centroid() + Vector2(0, 60), true), "A gate tower sees over its own palisade")
	probe.pos = Vector2(712, 470)   # in the hearth's light, beside the south-east tents
	check(r.lit(probe.pos) and r._range_for(probe) == float(r.t.sight_day), "Firelight reveals at day range")

	# 3. Cross part of the field unseen: a stealthy band walks the west approach while the camp stays calm.
	sim = new_raid()
	var ravens := squad(sim, "Ravens")
	park_all_lus(sim, Vector2(120, 600))
	place(ravens, Vector2(120, 296))
	check(sim.cmd_move_or_defend([ravens], Vector2(152, 72), NAN, false), "Ravens ordered north along the tree line")
	run(sim, 14.0)
	check(ravens.centroid().distance_to(Vector2(120, 296)) > 120.0, "Ravens covered ground in stealth (%d px)" % int(ravens.centroid().distance_to(Vector2(120, 296))))
	check(sim.raid.alert == RaidWatch.Alert.CALM and sim.raid.first_suspicion_s < 0.0, "...and nobody noticed them")
	check(not sim.rom_squads.any(func(q): return q.raid_role != "sentry" and q.members.any(func(m): return m.alive and m.lus_seen and m.pos.distance_to(ravens.centroid()) > sim.raid.t.lus_sight_night + 40.0)), "The player sees no unlit Roman beyond night sight")
	var west_watch := squad(sim, "West Gate Watch")
	park_all_lus(sim, Vector2(160, 296))
	sim.raid.tick(0.0)
	check(west_watch.members[0].lus_seen and not squad(sim, "Courtyard Patrol").members[0].lus_seen, "Torch-bearing sentries are visible from afar; the patrol inside is not")

	# 4. A partial sighting brings an investigation, not a general alarm; then the camp settles.
	sim = new_raid()
	park_all_lus(sim, Vector2(60, 600))
	gate = squad(sim, "South Gate Watch")
	var wolves := squad(sim, "Wolves")
	wolves.stealth = false
	place(wolves, gate.centroid() + Vector2(0, 95))   # edge of night sight, straight ahead
	var t0 := sim.sim_time
	var states: Array[int] = []
	while sim.sim_time - t0 < 3.0 and sim.raid.alert < RaidWatch.Alert.INVESTIGATING:
		gate.heading = PI * 0.5
		gate.target_heading = PI * 0.5
		sim.step()
	states.append(sim.raid.alert)
	place(wolves, Vector2(60, 600))                     # slip away
	check(states[0] == RaidWatch.Alert.INVESTIGATING, "A brief sighting at the edge of sight leads to investigation")
	check(sim.raid.alert < RaidWatch.Alert.ALARM and sim.rom_squads.all(func(q): return q.raid_role != "garrison" or q.order == "defend"), "...without waking the garrison")
	var investigator: HybridSim.Squad = null
	for q in sim.rom_squads:
		if q.raid_role == "patrol" and q.investigate_pos != Vector2.INF: investigator = q
	check(investigator != null, "A patrol was sent to look")
	var start_d := investigator.centroid().distance_to(investigator.investigate_pos) if investigator != null else 0.0
	run(sim, 4.0)
	check(investigator != null and investigator.centroid().distance_to(gate.last_seen) < start_d, "The patrol walks toward the last sighting")
	run(sim, 40.0)
	check(sim.raid.alert <= RaidWatch.Alert.SUSPICIOUS and sim.raid.alert_max == RaidWatch.Alert.INVESTIGATING, "Nothing found: the camp settles without an alarm")

	# 5. An alarm changes the garrison's behaviour: it forms on its post, then mobilises and hunts.
	sim = new_raid()
	park_all_lus(sim, Vector2(60, 600))
	garrison = squad(sim, "Second Cohort Tents")
	var post := garrison.camp_post
	sim.raid.raise_alarm(Vector2(616, 300), "test")
	run(sim, 1.0)
	check(sim.raid.alert == RaidWatch.Alert.ALARM and garrison.alerted, "Alarm: the garrison is awake")
	check(garrison.centroid().distance_to(post) < 30.0, "...but forms on its post before the mobilisation")
	run(sim, sim.raid.t.mobilise_s)
	check(sim.raid.alert == RaidWatch.Alert.MOBILISED, "After %ds the garrison is mobilised" % int(sim.raid.t.mobilise_s))
	run(sim, 6.0)
	check(garrison.centroid().distance_to(post) > 40.0, "The mobilised garrison sweeps to the last known position")

	# 6. Romans never use what they have not seen.
	sim = new_raid()
	park_all_lus(sim, Vector2(60, 600))
	sim.raid.raise_alarm(Vector2.INF, "test")
	run(sim, sim.raid.t.mobilise_s + 1.0)
	var hidden: HybridSim.Fighter = sim.lus_squads[0].members[0]
	hidden.pos = Vector2(440, 104)    # inside the camp, behind the store tent from the skirmisher tents
	var skirm := squad(sim, "Skirmisher Tents")
	check(not sim.raid.line_of_sight(skirm.centroid(), hidden.pos), "Probe: the store tent hides the raider from the skirmishers")
	hidden.rom_known_t = 0.0
	check(sim._nearest_visible_lus_fighter(skirm.centroid(), 300.0) == null or sim._nearest_visible_lus_fighter(skirm.centroid(), 300.0) != hidden, "An unseen raider is not a target, even mid-alarm")

	# 7. A silent takedown leaves no alarm; a patrol that finds the body raises it.
	sim = new_raid()
	park_all_lus(sim, Vector2(60, 600))
	var tower := squad(sim, "South-East Tower")
	var victim: HybridSim.Fighter = tower.members[0]
	sim._damage_fighter(victim, 999.0, sim.lus_squads[0].members[0], Vector2.RIGHT)
	check(not victim.alive and sim.raid.silenced == 1 and sim.raid.alert < RaidWatch.Alert.ALARM, "A lone sentry killed in one blow: no alarm")
	var ditch := squad(sim, "Ditch Patrol")
	place(ditch, victim.pos + Vector2(-60, 0))
	ditch.heading = 0.0
	ditch.target_heading = 0.0
	run(sim, 0.4)
	check(sim.raid.alert >= RaidWatch.Alert.ALARM and sim.raid.alarm_reason.contains("body"), "A patrol finds the body and raises the alarm")
	sim = new_raid()
	park_all_lus(sim, Vector2(60, 600))
	victim = squad(sim, "First Cohort Tents").members[0]
	sim._damage_fighter(victim, 999.0, sim.lus_squads[0].members[0], Vector2.RIGHT)
	check(sim.raid.alert >= RaidWatch.Alert.ALARM, "Killing a sleeper among his tent-mates wakes the camp")
	sim = new_raid()
	park_all_lus(sim, Vector2(60, 600))
	victim = squad(sim, "South-East Tower").members[0]
	sim._damage_fighter(victim, 5.0, sim.lus_squads[0].members[0], Vector2.RIGHT)
	run(sim, sim.raid.t.shout_s + 0.3)
	check(sim.raid.alert >= RaidWatch.Alert.ALARM and sim.raid.alarm_reason.contains("shouted"), "A wounded sentry left alive shouts the alarm")

	# 8. Stealth posture: slower, toggled by the player, broken by melee.
	sim = new_raid(HybridSim.ControlMode.MODE_A_TACTICAL)
	var f: HybridSim.Fighter = squad(sim, "Bears").members[0]
	var slow := sim._fighter_speed(f)
	squad(sim, "Bears").stealth = false
	check(slow < sim._fighter_speed(f) * 0.6, "Stealth moves at %d%% speed" % roundi(100.0 * slow / sim._fighter_speed(f)))
	check(sim.cmd_toggle_stealth([squad(sim, "Bears")]) and squad(sim, "Bears").stealth, "Player can re-enter stealth")
	check(sim.cmd_toggle_stealth([squad(sim, "Bears")]) and not squad(sim, "Bears").stealth, "...and leave it")
	squad(sim, "Bears").stealth = true
	f.hit_flash_t = 0.1
	sim.raid.tick(0.15)
	check(not squad(sim, "Bears").stealth, "Melee breaks stealth")
	check(not sim.cmd_toggle_stealth([squad(sim, "Bears")]) or not squad(sim, "Bears").stealth, "No stealth while locked in melee")
	var plain := HybridSim.new(EaglesRoadMap.new(), null)
	check(not plain.cmd_toggle_stealth([]), "Stealth is a raid-only posture")

	# 9. Withdrawal without destroying the garrison: orderly, then hard-pressed, then defeat.
	sim = new_raid()
	park_all_lus(sim, Vector2(616, 600))   # beside the south exit
	sim.raid.scout_progress = sim.raid.scout_s
	sim.select_all()
	sim.cmd_retreat(sim.lus_squads + [sim.hero_squad])
	run(sim, 20.0)
	check(sim.ended and sim.stats.verdict == "WITHDRAWAL" and sim.stats.raid.withdrawal == "organised", "Unseen withdrawal: organised (%s)" % str(sim.stats.get("mission_outcome", "")))
	check(int(sim.stats.rom_alive) > 20, "...with the garrison intact")
	check(sim.stats.raid.format == "sentinel.raid.result/1" and sim.stats.raid.objectives[0].state == "done", "Result contract carries objective state")
	check(HybridCampaignAdapter.map_outcome(sim.stats, "assalto-acampamento", false) == "retirada", "Campaign reads a withdrawal as a retreat, not a defeat")
	sim = new_raid()
	park_all_lus(sim, Vector2(616, 600))
	sim.raid.raise_alarm(Vector2(616, 600), "test")
	sim.lus_squads[0].members[0].alive = false
	sim.cmd_retreat(sim.lus_squads + [sim.hero_squad])
	run(sim, 20.0)
	check(sim.ended and sim.stats.raid.withdrawal == "under_pressure" and sim.stats.raid.objectives[0].state == "missed", "Withdrawal after the alarm with losses: under pressure")
	sim = new_raid()
	park_all_lus(sim, Vector2(616, 600))
	sim.raid.raise_alarm(Vector2(616, 600), "test")
	sim.raid.contact_after_alarm = true   # a band fought on its way out, no one lost
	sim.cmd_retreat(sim.lus_squads + [sim.hero_squad])
	run(sim, 20.0)
	check(sim.ended and sim.stats.raid.withdrawal == "under_pressure", "Fighting free after the alarm, without losses: still under pressure")
	sim = new_raid()
	for q in sim.lus_squads:
		for m in q.members: m.alive = false
	sim.hero_squad.members[0].pos = Vector2(616, 600)
	sim.cmd_retreat([sim.hero_squad])
	run(sim, 10.0)
	check(sim.ended and sim.stats.verdict == "DEFEAT" and sim.stats.raid.withdrawal == "defeat", "Losing most of the band is a military defeat")

	# 10. Determinism: the same seed and orders give the same raid.
	var a := _scripted_hash()
	var b := _scripted_hash()
	check(a == b, "Same seed and orders, same raid (%s)" % a.left(12))

	print("=== Camp raid: %d checks, %d failed ===" % [checks, failed])
	quit(failed)

func _scripted_hash() -> String:
	var sim := new_raid(HybridSim.ControlMode.MODE_A_TACTICAL, 311)
	sim.cmd_move_or_defend([squad(sim, "Wolves"), squad(sim, "Bears")], Vector2(616, 400), NAN, false)
	var log := ""
	for i in 1800:
		sim.step()
		if i % 60 == 0:
			log += "%d|%s|" % [sim.raid.alert, str(sim.raid.events.size())]
			for fi in sim.fighters:
				log += "%d,%d;" % [roundi(fi.pos.x), roundi(fi.pos.y)]
		if sim.ended: break
	return log.sha256_text()
