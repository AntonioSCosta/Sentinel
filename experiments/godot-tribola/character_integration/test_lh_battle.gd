extends SceneTree
## EXPERIMENTAL Lusitanian Heavy V1.5 in the CP5.1 battle (feature/lusitanian-heavy-v15-integration).
## Runs real Matches with the real UnitFactory (strict: a fallback fails the suite) and real frames, and checks:
##   profiles: spear_lh only on the LH, the global spear and every other archetype unchanged, --lh-reach selection;
##   factory: LH body built, fallbacks explicit (counted, reason, meta), never silent;
##   battle: 1v1 and 3v3 on several seeds, and 3v3 on a slope: no NaN, no frozen loop, nobody moves after death,
##           hits and death played, caetra and spear grip, visual spear point vs simulated hits, reach 2.20 vs 2.75;
##   LH off: the ambush spawns exactly as before (same roles, outfits and positions, no LH).
## usage (from experiments/godot-tribola; private GLBs in character_integration/local/sentinel-assets/):
##   godot --headless --fixed-fps 60 --path . -s res://character_integration/test_lh_battle.gd -- [--report=<abs json>] [--quick]

const LH := preload("res://character_integration/lh_example/lusitanian_heavy_body.gd")
const SCENARIOS := "res://scenarios/"
const FREEZE_S := 0.25
const TORSO_R := 0.15        # m: half a torso; a shaft closer than this to the torso axis touches the body
const VISIBLE_MISS_M := 0.10     # m between shaft and torso surface: a gap a player can see at duel distance
const CONTACT_FRAMES := 9        # 0.15 s at 60 fps: the rest of the strike phase after the hit event
const STANCE_M := 0.02           # m over a toe's own lowest point: that toe is in stance
const GAIT_SLIDE_MPS := 0.25     # m/s: a planted foot sliding faster than this reads as skating at duel distance
const PLANTED_M := 0.03         # m: a toe this close to the lower toe's height bears weight on that frame
const DEATH_KNOCK_S := 0.4   # s: CP5.1 Agent.die slides every dead body 0.35 s (the blow's knock); measure after it
const SLOPE_ANCHOR := Vector2(150.0, 40.0)  # a side slope of the gorge (measured below, reported)

var report := {"checks": [], "runs": []}
var fails := 0
var valley: Valley
var terrain: Terrain
var nav: NavGrid
var troops: Troops
var sfx: Sfx
var contract: Dictionary


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	valley = Valley.new()
	terrain = Terrain.new(valley)
	terrain.build()
	nav = NavGrid.new(valley, terrain, [])
	troops = Troops.new()
	sfx = Sfx.new()
	root.add_child(terrain)
	root.add_child(sfx)
	contract = JSON.parse_string(FileAccess.get_file_as_string("res://character_integration/data/lusitanian-heavy-integration.json"))
	_check_profiles()
	_check_factory()
	await _check_lh_off()
	await _check_gait()
	var quick := "--quick" in OS.get_cmdline_user_args()  # one seed: for iterating, not for acceptance
	for reach: StringName in [&"spear_lh", &"spear"]:
		CombatProfiles.lh_weapon_id = reach
		for seed_v in ([1] if quick else [1, 2, 3]):
			await _battle("lh_duel_1v1", seed_v, reach)
			await _battle("lh_skirmish_3v3", seed_v, reach)
	CombatProfiles.lh_weapon_id = &"spear_lh"
	await _battle("lh_skirmish_3v3", 1, &"spear_lh", SLOPE_ANCHOR)
	_summary()


## Foot slide per locomotion clip, isolated: one LH on flat ground moving at the clip's ground speed, as Agent drives it.
## A toe is in stance while it is within STANCE_M of its own lowest height over the cycles measured; its horizontal
## world speed then is the slide. Reported per clip (median and p95).
func _check_gait() -> void:
	var f := UnitFactory.new(troops, func(_x: float, _z: float) -> float: return 0.0)
	f.strict = true
	var stub := GDScript.new()
	stub.source_code = "extends Node3D\nvar speed_now := 0.0\n"  # what the body reads from Agent
	stub.reload()
	var mover := Node3D.new()
	mover.set_script(stub)
	root.add_child(mover)
	var body = f.make("lus", "warrior", CombatProfiles.LH_OUTFIT, 0)
	mover.add_child(body)
	body.set_process(false)
	report["gait"] = {}
	for spec: Array in [["Walk", false, "LH_walk_armed"], ["Jog_Fwd", false, "LH_run_armed"], ["Jog_Fwd", true, "LH_defrun"]]:
		body.combat_mode = spec[1]
		body.anim.play(spec[0])
		var c: Dictionary = contract["clips"][spec[2]]
		var v := float(c["ground_speed_mps"])
		mover.set("speed_now", v)
		var n := int(round(float(c["length_s"]) * 60.0))
		var track := [[], []]
		for i in n * 4:
			body.anim.advance(1.0 / 60.0)
			body.tick(1.0 / 60.0)
			mover.position.z += v / 60.0
			if i >= n * 2:
				for k in 2:
					var bone: int = body.skel.find_bone("mixamorig_%sToeBase" % ["Left", "Right"][k])
					var g := Transform3D()
					var j: int = bone
					while j >= 0:
						g = body.skel.get_bone_pose(j) * g
						j = body.skel.get_bone_parent(j)
					track[k].append(mover.transform * body.transform * body.character.transform * g.origin)
		var slides := []
		var along := []   # signed world speed of the stance toe along the march: + = the foot skates forward
		for k in 2:
			var low: float = track[k].map(func(p: Vector3): return p.y).min()
			for i in range(1, track[k].size()):
				var p: Vector3 = track[k][i]
				var q: Vector3 = track[k][i - 1]
				if p.y - low < STANCE_M and q.y - low < STANCE_M:
					slides.append(Vector2(p.x - q.x, p.z - q.z).length() * 60.0)
					along.append((p.z - q.z) * 60.0)
		slides.sort()
		along.sort()
		var med: float = slides[slides.size() / 2] if not slides.is_empty() else -1.0
		var p95: float = slides[int(slides.size() * 0.95)] if not slides.is_empty() else -1.0
		report["gait"][spec[2]] = {"stance_frames": slides.size(), "slide_median_mps": snappedf(med, 0.01),
			"slide_p95_mps": snappedf(p95, 0.01), "ground_speed_mps": v, "playing": body.current,
			"stance_along_median_mps": snappedf(along[along.size() / 2], 0.01) if not along.is_empty() else 0.0}
		_check(body.current == spec[2] and not slides.is_empty() and med <= GAIT_SLIDE_MPS,
			"gait %s: planted foot slides ≤ %.2f m/s (median, at the clip's ground speed)" % [spec[2], GAIT_SLIDE_MPS],
			"median %.2f, p95 %.2f m/s over %d stance frames; along the march %+.2f m/s" % [med, p95, slides.size(),
			report["gait"][spec[2]]["stance_along_median_mps"]])
	mover.free()
	f.free()
	await process_frame


func _check(ok: bool, name_: String, detail := "") -> void:
	if not ok:
		fails += 1
	report["checks"].append({"pass": ok, "name": name_, "detail": detail})
	print("%s %s%s" % ["PASS" if ok else "FAIL", name_, (" · " + detail) if detail != "" else ""])


func _check_profiles() -> void:
	var w := CombatProfiles.default_weapons()
	var base := CombatProfiles._base_weapons()
	_check(w.size() == base.size() + 1 and w.has(&"spear_lh"), "weapons: only spear_lh added", str(w.keys()))
	var spear: WeaponProfile = w[&"spear"]
	_check(is_equal_approx(spear.max_reach, 2.75) and is_equal_approx(spear.min_reach, 1.10) and is_equal_approx(spear.lunge_speed, 1.3),
		"global spear unchanged (2.75 / 1.10 / lunge 1.3)")
	var lh_w: WeaponProfile = w[&"spear_lh"]
	_check(is_equal_approx(lh_w.max_reach, CombatProfiles.LH_REACH_M) and is_equal_approx(lh_w.min_reach, 1.10)
		and is_equal_approx(lh_w.base_damage, spear.base_damage) and lh_w.timing_key == &"spear", "spear_lh: 2.20 m, otherwise the spear")
	var p := CombatProfiles.for_tribola("warrior", CombatProfiles.LH_OUTFIT)
	_check(p.id == &"lusitanian_heavy" and p.primary_weapon_id == &"spear_lh" and p.secondary_weapon_id == &"" and p.timing_archetype == &"lusitanian_heavy",
		"LH profile: spear_lh, no falcata, LH timings", "%s %s %s" % [p.id, p.primary_weapon_id, p.secondary_weapon_id])
	CombatProfiles.lh_weapon_id = &"spear"
	_check(CombatProfiles.for_tribola("warrior", CombatProfiles.LH_OUTFIT).primary_weapon_id == &"spear", "--lh-reach=2.75 selects the global spear")
	CombatProfiles.lh_weapon_id = &"spear_lh"
	# every other archetype: same profile as before this branch (ids and weapons as in CP5.1 8833410)
	var expect := {"viriato": ["viriato", "falcata"], "warrior/espadeiro": ["espadeiro", "falcata"], "warrior/lanceiro": ["lanceiro", "spear"],
		"warrior/guerreiro": ["lanceiro", "spear"], "slinger": ["fundeiro", "sling"], "legionary": ["legionario", "gladius"],
		"velite": ["velite", ""], "officer": ["centuriao", "gladius"]}
	for k: String in expect:
		var parts := k.split("/")
		var q := CombatProfiles.for_tribola(parts[0], parts[1] if parts.size() > 1 else "")
		var ok: bool = String(q.id) == expect[k][0] and (expect[k][1] == "" or String(q.primary_weapon_id) == expect[k][1])
		_check(ok, "archetype %s unchanged" % k, "%s %s" % [q.id, q.primary_weapon_id])
	_check(ScenarioConfig.archetype_to_tribola("lusitanian_heavy") == {"role": "warrior", "outfit": CombatProfiles.LH_OUTFIT}
		and ScenarioConfig.archetype_to_tribola("lanceiro") == {"role": "warrior", "outfit": "lanceiro"}, "scenario archetype lusitanian_heavy")
	var t := CombatTimingTable.load_default(true)
	_check(t.has_entry(&"lusitanian_heavy", &"spear") and t.has_entry(&"lusitanian_spearman", &"spear"), "timings: LH entry added, spearman kept")


func _factory() -> UnitFactory:
	var f := UnitFactory.new(troops, Callable(terrain, "height_at"))
	root.add_child(f)
	return f


func _check_factory() -> void:
	var f := _factory()
	f.strict = true
	var body := f.make("lus", "warrior", CombatProfiles.LH_OUTFIT, 3)
	_check(body.get_script() == LH and not body.has_meta("fallback") and f.fallbacks.is_empty()
		and f.by_profile.get("lusitanian_heavy", {}).get("approved", 0) == 1, "factory builds the V1.5 body", str(f.by_profile))
	body.free()
	f.strict = false
	f.approved = false
	body = f.make("lus", "warrior", CombatProfiles.LH_OUTFIT, 3)
	_check(body.get_script() != LH and body.has_meta("fallback") and f.fallbacks.size() == 1
		and String(f.fallbacks[0]["reason"]).begins_with("approved bodies off"), "approved off: explicit fallback", str(f.fallbacks))
	body.free()
	f.approved = true
	f._lh_check = "private asset missing: (simulated)"
	body = f.make("lus", "warrior", CombatProfiles.LH_OUTFIT, 3)
	_check(body.has_meta("fallback") and f.fallbacks.size() == 2 and f.fallbacks[1]["reason"] == "private asset missing: (simulated)"
		and f.by_profile["lusitanian_heavy"]["legacy"] == 2, "missing assets: explicit fallback with its reason", str(f.fallbacks[1]))
	body.free()
	f.free()


## The ambush without --lh spawns exactly as before; with it the "guerreiro" warriors are the only change.
func _check_lh_off() -> void:
	var snaps := []
	for on: bool in [false, true]:
		var f := _factory()
		var m := Match.new(valley, terrain, nav, troops, sfx)
		m.make_body = f.make
		m.lusitanian_heavy = on
		root.add_child(m)
		m.set_process(false)
		m.start_new(5)
		var s := []
		for a in m.agents:
			s.append([a.side, a.role, a.outfit, a.position.snapped(Vector3.ONE * 0.001)])
		snaps.append(s)
		m.free()
		f.free()
	var off: Array = snaps[0]
	var on: Array = snaps[1]
	var lh_off := off.filter(func(e): return e[2] == CombatProfiles.LH_OUTFIT).size()
	var lh_on := on.filter(func(e): return e[2] == CombatProfiles.LH_OUTFIT).size()
	var same := off.size() == on.size()
	for i in mini(off.size(), on.size()):
		var e0: Array = off[i]
		var e1: Array = on[i]
		var outfit_ok: bool = e0[2] == e1[2] or (e0[2] == "guerreiro" and e1[2] == CombatProfiles.LH_OUTFIT)
		same = same and e0[0] == e1[0] and e0[1] == e1[1] and e0[3] == e1[3] and outfit_ok
	_check(lh_off == 0, "LH off by default: no Lusitanian Heavy in the ambush", "%d agents" % off.size())
	_check(same and lh_on > 0, "--lh: same spawns and draws, only the guerreiro warriors change", "%d LH of %d" % [lh_on, on.size()])
	await process_frame


func _battle(id: String, seed_v: int, reach: StringName, anchor := Vector2.INF) -> void:
	var cfg := ScenarioConfig.load_json(SCENARIOS + id + ".json")
	if anchor != Vector2.INF:
		cfg.anchor = anchor
		cfg.camera["x"] = anchor.x
		cfg.camera["z"] = anchor.y
	var f := _factory()
	f.strict = true
	var m := Match.new(valley, terrain, nav, troops, sfx)
	m.make_body = f.make
	m.record_combat_events = true
	root.add_child(m)
	var started := m.start_scenario(cfg, seed_v)
	var tag := "%s seed %d %s%s" % [id, seed_v, reach, " slope" if anchor != Vector2.INF else ""]
	var lhs: Array[Agent] = []
	for a in m.agents:
		if a.outfit == CombatProfiles.LH_OUTFIT:
			lhs.append(a)
	var all_lh := lhs.all(func(a: Agent): return a.ap.get_parent().get_script() == LH)
	_check(started and not lhs.is_empty() and all_lh and f.fallbacks.is_empty(), "%s: every LH is the V1.5 body, no fallback" % tag,
		"%d LH, by_profile %s" % [lhs.size(), f.by_profile])
	var st := {"frames": 0, "nan": false, "frozen": {}, "still": {}, "moved_dead": 0.0, "dead_at": {}, "hits_on_lh": 0, "hit_clips": 0,
		"lh_hits": [], "attacks": 0, "states": {}, "caetra_bad": 0, "caetra_n": 0, "grip_max": 0.0, "slide": [], "foot_err": [],
		"slope_max": 0.0, "prev_pose": {}, "prev_foot": {}, "dead_frames": {}, "rigid_deaths": {}, "prev_pos": {}, "gait": []}
	m.combat_events_emitted.connect(func(evs: Array): _on_events(m, lhs, evs, st))
	var limit := int(cfg.time_limit_s * 60.0) + 600
	while m.phase == "battle" and st["frames"] < limit:
		await process_frame
		st["frames"] += 1
		_contact(st)
		for a in lhs:
			_frame(m, a, st)
	var dead_lh := lhs.filter(func(a: Agent): return not a.alive).size()
	var r := {"run": tag, "result": m.phase, "time_s": snappedf(st["frames"] / 60.0, 0.01), "lh": lhs.size(), "lh_dead": dead_lh,
		"rom_dead": int(m.stats.get("rom_dead", 0)), "lh_attacks": st["attacks"], "lh_hits": st["lh_hits"].size(),
		"hits_on_lh": st["hits_on_lh"], "states": st["states"]}
	var gaps: Array = st["lh_hits"].map(func(h): return h["gap"])
	var centres: Array = st["lh_hits"].map(func(h): return h["centre"])
	if not gaps.is_empty():
		gaps.sort()
		centres.sort()
		r["hit_centre_m"] = [snappedf(centres[0], 0.01), snappedf(centres[centres.size() / 2], 0.01), snappedf(centres[-1], 0.01)]
		r["point_gap_m"] = [snappedf(gaps[0], 0.01), snappedf(gaps[gaps.size() / 2], 0.01), snappedf(gaps[-1], 0.01)]
		var contact: Array = st["lh_hits"].map(func(h): return h["min_gap"])
		contact.sort()
		r["contact_gap_m"] = [snappedf(contact[0], 0.01), snappedf(contact[contact.size() / 2], 0.01), snappedf(contact[-1], 0.01)]
		r["visible_misses"] = contact.filter(func(g): return g > VISIBLE_MISS_M).size()
		var phases: Array = st["lh_hits"].map(func(h): return snappedf(h["phase"], 0.01))
		phases.sort()
		r["hit_clip_phase"] = [phases[0], phases[phases.size() / 2], phases[-1]]
		r["miss_xyz_m"] = st["lh_hits"].slice(0, 6).map(func(h): return h["miss"])
	var slides: Array = st["slide"]
	if not slides.is_empty():
		slides.sort()
		r["planted_foot_slide_mps"] = [snappedf(slides[slides.size() / 2], 0.01), snappedf(slides[int(slides.size() * 0.95)], 0.01)]
	var gait: Array = st["gait"]
	if not gait.is_empty():
		var err: Array = gait.map(func(g): return absf(g[0] - g[1]))
		var lag: Array = gait.map(func(g): return absf(g[0] - g[2]))
		err.sort()
		lag.sort()
		r["gait_vs_real_speed_mps"] = [snappedf(err[err.size() / 2], 0.01), snappedf(err[int(err.size() * 0.95)], 0.01)]
		r["speed_now_vs_real_mps"] = [snappedf(lag[lag.size() / 2], 0.01), snappedf(lag[int(lag.size() * 0.95)], 0.01)]
	var ferr: Array = st["foot_err"]
	if not ferr.is_empty():
		ferr.sort()
		r["foot_vs_ground_m"] = [snappedf(ferr[0], 0.01), snappedf(ferr[ferr.size() / 2], 0.01), snappedf(ferr[-1], 0.01)]
	r["slope_max_deg"] = snappedf(st["slope_max"], 0.1)
	r["caetra_facing_ok"] = "%d/%d" % [st["caetra_n"] - st["caetra_bad"], st["caetra_n"]]
	r["grip_max_m"] = snappedf(st["grip_max"], 0.003)
	report["runs"].append(r)
	print("RUN ", JSON.stringify(r))
	_check(m.phase != "battle", "%s: the battle ends" % tag, "%s after %.1f s" % [m.phase, st["frames"] / 60.0])
	_check(not st["nan"], "%s: no NaN in LH bones or kit" % tag)
	_check(st["frozen"].is_empty(), "%s: no frozen LH (≤ %.2f s still, alive, outside one-shots)" % [tag, FREEZE_S], str(st["frozen"]))
	_check(st["moved_dead"] < 0.05, "%s: nobody moves after death (after the %.2f s knock)" % [tag, DEATH_KNOCK_S],
		"%.3f m" % st["moved_dead"])
	_check(st["rigid_deaths"].is_empty(), "%s: every LH death is the retargeted clip, no rigid fall" % tag,
		"%d rigid" % st["rigid_deaths"].size())
	var dead_bodies_ok := lhs.filter(func(a: Agent): return not a.alive).all(func(a: Agent): return a.ap.get_parent().dead)
	_check(dead_bodies_ok, "%s: every dead LH plays its death" % tag, "%d dead" % dead_lh)
	_check(st["hits_on_lh"] == 0 or st["hit_clips"] > 0, "%s: hits on an LH show a reaction" % tag,
		"%d hits, %d reactions" % [st["hits_on_lh"], st["hit_clips"]])
	_check(st["caetra_n"] == 0 or st["caetra_bad"] == 0, "%s: caetra faces the threat in guard" % tag, r["caetra_facing_ok"])
	if reach == &"spear_lh" and r.has("contact_gap_m"):
		_check(r["contact_gap_m"][1] <= 0.05, "%s: the spear visibly reaches the torso on most LH hits (median gap)" % tag,
			"contact gap min/median/max %s m, %d of %d hits miss by > %.2f m" % [r["contact_gap_m"], r["visible_misses"],
			st["lh_hits"].size(), VISIBLE_MISS_M])
	_check(st["grip_max"] <= 0.12, "%s: spear stays in the right fist (≤ 12 cm)" % tag, "%.3f m" % st["grip_max"])
	m.free()
	f.free()
	await process_frame


func _on_events(m: Match, lhs: Array[Agent], evs: Array, st: Dictionary) -> void:
	for ev: CombatEvent in evs:
		var att := m.agent_by_id(ev.attacker_id)
		var def := m.agent_by_id(ev.defender_id)
		if ev.type == CombatEvent.Type.ATTACK_ACTIVE and att in lhs:
			st["attacks"] += 1
		if ev.type == CombatEvent.Type.HIT_LANDED and def in lhs:
			st["hits_on_lh"] += 1
		if ev.type == CombatEvent.Type.HIT_LANDED and att in lhs and def != null:
			var body = att.ap.get_parent()
			var point: Vector3 = (body.items["spear"] as Node3D).global_transform * Vector3(0, 0, float(contract["spear_reach"]["point_local_z_m"]))
			var grip: Vector3 = (body.items["spear"] as Node3D).global_position
			# the shaft (grip -> point) against the defender's torso axis (0.9-1.5 m over its feet), 0.15 m of body radius
			var c := Geometry3D.get_closest_points_between_segments(grip, point, def.position + Vector3.UP * 0.9,
				def.position + Vector3.UP * 1.5)
			var gap := c[0].distance_to(c[1]) - TORSO_R
			var phase: float = body.player.current_animation_position / maxf(body.player.current_animation_length, 0.01)
			# the miss in the attacker's frame: x right, y up, z forward (where the shaft passes the torso axis)
			var miss: Vector3 = Basis(Vector3.UP, att.yaw).inverse() * (c[0] - c[1])
			st["lh_hits"].append({"centre": att.p2().distance_to(def.p2()), "gap": maxf(gap, 0.0), "clip": body.current,
				"phase": phase, "miss": [snappedf(miss.x, 0.01), snappedf(miss.y, 0.01), snappedf(miss.z, 0.01)],
				"att": att, "def": def, "left": CONTACT_FRAMES, "min_gap": maxf(gap, 0.0)})


## The closest the shaft comes to the defender's torso from the hit event through CONTACT_FRAMES more frames: the
## simulation resolves the blow when the strike window opens, a few frames before the point arrives.
func _contact(st: Dictionary) -> void:
	for h: Dictionary in st["lh_hits"]:
		if h["left"] <= 0:
			continue
		h["left"] -= 1
		var body = (h["att"] as Agent).ap.get_parent()
		var spear := body.items["spear"] as Node3D
		var def := h["def"] as Agent
		var c := Geometry3D.get_closest_points_between_segments(spear.global_position,
			spear.global_transform * Vector3(0, 0, float(contract["spear_reach"]["point_local_z_m"])),
			def.position + Vector3.UP * 0.9, def.position + Vector3.UP * 1.5)
		h["min_gap"] = minf(h["min_gap"], maxf(c[0].distance_to(c[1]) - TORSO_R, 0.0))


func _frame(m: Match, a: Agent, st: Dictionary) -> void:
	var body = a.ap.get_parent()
	var skel: Skeleton3D = body.skel
	var id := a.sim_id
	st["states"][body.current] = st["states"].get(body.current, 0) + 1
	if body.hit != "":
		st["hit_clips"] += 1
	var pose := PackedVector4Array()
	for i in skel.get_bone_count():
		var q := skel.get_bone_pose_rotation(i)
		if not q.is_finite():
			st["nan"] = true
		pose.append(Vector4(q.x, q.y, q.z, q.w))
	if a.alive and body.oneshot == "" and not body.dead:
		st["still"][id] = st["still"].get(id, 0) + 1 if st["prev_pose"].get(id) == pose else 0
		if st["still"][id] / 60.0 > FREEZE_S:
			st["frozen"]["%d %s" % [id, body.current]] = true
	st["prev_pose"][id] = pose
	# death: after CP5.1's death knock the agent's position is final (a body that walked on would move here)
	if not a.alive:
		st["dead_frames"][id] = st["dead_frames"].get(id, 0) + 1
		if st["dead_frames"][id] / 60.0 >= DEATH_KNOCK_S:
			if not st["dead_at"].has(id):
				st["dead_at"][id] = a.position
			st["moved_dead"] = maxf(st["moved_dead"], (a.position - st["dead_at"][id]).length())
		if body.death_mode != "clip":
			st["rigid_deaths"][id] = true
		return
	var hand := skel.global_transform * skel.get_bone_global_pose(skel.find_bone("mixamorig_RightHand"))
	var spear: Transform3D = (body.items["spear"] as Node3D).global_transform
	if not spear.origin.is_finite():
		st["nan"] = true
	st["grip_max"] = maxf(st["grip_max"], spear.origin.distance_to(hand.origin))
	# a regrip still blending, or a hit turning the torso, is not the held guard
	if body.current == "LH_guard" and not body._blend.has("caetra") and body.hit == "":
		var face := (body.items["caetra"] as Node3D).global_transform.basis.z.normalized()
		st["caetra_n"] += 1
		if face.dot(skel.global_transform.basis.z.normalized()) < 0.5:
			st["caetra_bad"] += 1
	# feet: each toe on its own; a toe within PLANTED_M of the lower one is planted on that frame (a gait's stance foot)
	# and its ground speed is the slide. The lower toe's height over the terrain is the ground contact error.
	var feet := []
	for side in ["Left", "Right"]:
		var t := skel.global_transform * skel.get_bone_global_pose(skel.find_bone("mixamorig_%sToeBase" % side))
		feet.append(t.origin)
	var low: Vector3 = feet[0] if feet[0].y < feet[1].y else feet[1]
	var ground := terrain.height_at(low.x, low.z)
	if body.current in ["LH_guard", "LH_idle_spear"]:
		st["foot_err"].append(low.y - ground)
	if body.current in ["LH_walk_armed", "LH_run_armed", "LH_defrun"] and st["prev_pos"].has(id):
		# the gait's own speed (clip ground speed x playback rate) against how fast the agent really moves
		var real := Vector2(a.position.x - st["prev_pos"][id].x, a.position.z - st["prev_pos"][id].z).length() * 60.0
		var gait: float = float(contract["clips"][body.current]["ground_speed_mps"]) * body.player.speed_scale
		st["gait"].append([real, gait, float(a.get("speed_now"))])
	st["prev_pos"][id] = a.position
	if body.current in ["LH_walk_armed", "LH_run_armed", "LH_defrun"] and st["prev_foot"].has(id):
		for k in 2:
			var prev: Vector3 = st["prev_foot"][id][k]
			if feet[k].y - low.y < PLANTED_M and prev.y - low.y < PLANTED_M:
				st["slide"].append(Vector2(feet[k].x - prev.x, feet[k].z - prev.z).length() * 60.0)
	st["prev_foot"][id] = feet
	var n := terrain.normal_at(a.position.x, a.position.z) if terrain.has_method("normal_at") else Vector3.UP
	st["slope_max"] = maxf(st["slope_max"], rad_to_deg(n.angle_to(Vector3.UP)))


func _summary() -> void:
	report["passed"] = report["checks"].filter(func(c): return c["pass"]).size()
	report["total"] = report["checks"].size()
	print("RESULT %d/%d checks passed" % [report["passed"], report["total"]])
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var fa := FileAccess.open(arg.substr(9), FileAccess.WRITE)
			fa.store_string(JSON.stringify(report, "  "))
	sfx.free()
	terrain.free()
	quit(0 if fails == 0 else 1)
