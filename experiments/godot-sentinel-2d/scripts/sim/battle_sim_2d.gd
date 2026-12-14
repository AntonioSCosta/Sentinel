class_name BattleSim2D
extends RefCounted
## Core deterministic fixed-step (1/60s) 2D tactical guerrilla battle simulation (V2).
## Supports 3 distinct scenarios via ScenarioConfig2D (Convoy Ambush, Village Defense, Outpost Raid),
## living morale & chain panic, stamina/fatigue, formation trade-offs, Roman Shieldwall & officer shock,
## tactical Disengage & Rally, visceral knockback/lunge physics, and structured EncounterResult2D output.

signal event_fired(kind: String, pos: Vector2, text: String)
signal battle_ended(result: Dictionary)

const FIXED_DT := 1.0 / 60.0
const CART_LOOT_TIME := 1.55
const CART_GUARD_RADIUS := 30.0
const ROMAN_SIGHT_BASE := 112.0
const VELITE_SIGHT_BASE := 148.0
const AMBUSH_SHOCK_S := 5.8
const RALLY_COOLDOWN_S := 18.0
const DISENGAGE_COOLDOWN_S := 11.0
const DISENGAGE_DURATION_S := 2.6

class Soldier extends RefCounted:
	var id := 0
	var warrior_name := ""
	var side := "lus"          # lus | rom
	var role := "espadeiro"
	var is_officer := false
	var group: Group2D
	var index := 0
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var goal := Vector2.ZERO
	var has_goal := false
	var heading := 0.0
	var facing_left := false
	var hp := 100.0
	var max_hp := 100.0
	var stamina := 100.0
	var alive := true
	var extracted := false
	var carrying := false
	var carried_kind := "provisions" # provisions | weapons
	var carried_secured := false
	var running := false
	var cooldown := 0.0
	var atk_anim_t := 0.0
	var hit_flash_t := 0.0
	var disorder_t := 0.0
	var stagger_t := 0.0
	var lunge_off := Vector2.ZERO
	var knock_off := Vector2.ZERO
	var move_charge_dist := 0.0
	var ammo := 0
	var anim_t := 0.0
	var detour_pt := Vector2.INF
	var detour_cd := 0.0
	var clear_line_ok := true
	var kills := 0
	var damage_dealt := 0.0
	var target: Soldier = null
	var profile := {}

class Group2D extends RefCounted:
	var id := 0
	var key := 0
	var name := ""
	var role_label := ""
	var side := "lus"
	var ai_role := "convoy"    # convoy | raider | garrison | relief
	var wave_t := 0.0
	var spawned := true
	var spawn_cfg := {}
	var members: Array[Soldier] = []
	var start_count := 5
	var selected := false
	var formation := Formation2D.FormationType.LINE
	var gait_run := false

	var leader_pos := Vector2.ZERO
	var destination := Vector2.ZERO
	var has_destination := false
	var heading := 0.0
	var target_heading := 0.0
	var path := PackedVector2Array()
	var path_i := 0
	var crumbs := PackedVector2Array()
	var corridor_w := 60.0
	var phase := "hold"        # hold | move | reorg | attack | loot | retreat | march | lure | raid_building
	var reorg_t := 0.0

	var hidden := false
	var discovered := false
	var alerted := false
	var routed := false
	var morale := 100.0
	var outnumbered := false
	var outnumbering := false
	var disengage_t := 0.0
	var disengage_cd := 0.0
	var brace_t := 0.0
	var target_group: Group2D = null
	var target_cart: SupplyCart = null
	var target_cache: SupplyCache = null
	var target_pen: PrisonerPen = null
	var target_building: BuildingTarget = null
	var target_exit := {}
	var is_scout := false
	var is_escort := false
	var escort_cart: SupplyCart = null
	var lure_t := 0.0
	var lure_pos := Vector2.ZERO
	var loot_progress := 0.0
	var order_queue := OrderQueue2D.new()
	# Per-tick zero-allocation caches (rebuilt once per step() in _refresh_group_caches)
	var alive_cache: Array[Soldier] = []
	var cached_alive_n := 0
	var cached_centroid := Vector2.ZERO
	var _cache_valid := false
	var _last_cw_pos := Vector2.INF
	var _last_slot_pos := Vector2.INF
	var _last_slot_h := -99.0
	var _last_slot_form := -1
	var _last_slot_n := -1

	func alive_members() -> Array[Soldier]:
		if _cache_valid:
			return alive_cache
		var out: Array[Soldier] = []
		if not spawned: return out
		for m in members:
			if m.alive and not m.extracted:
				out.append(m)
		return out

	func alive_count() -> int:
		if _cache_valid:
			return cached_alive_n
		var n := 0
		if not spawned: return 0
		for m in members:
			if m.alive and not m.extracted: n += 1
		return n

	func extracted_count() -> int:
		var n := 0
		for m in members:
			if m.alive and m.extracted: n += 1
		return n

	func carrying_count() -> int:
		var n := 0
		var src := alive_cache if _cache_valid else members
		for m in src:
			if m.alive and not m.extracted and m.carrying: n += 1
		return n

	func avg_stamina() -> float:
		var al := alive_members()
		if al.is_empty(): return 100.0
		var s := 0.0
		for m in al: s += m.stamina
		return s / float(al.size())

	func fatigue_label() -> String:
		var st := avg_stamina()
		if st < 25.0: return "Exhausted"
		if st < 55.0: return "Winded"
		return "Fresh"

	func morale_label() -> String:
		if routed: return "BROKEN!"
		if morale < 34.0: return "Wavering"
		if morale < 58.0: return "Shaken"
		return "Steady"

	func centroid() -> Vector2:
		if _cache_valid:
			return cached_centroid if cached_alive_n > 0 else leader_pos
		var al := alive_members()
		if al.is_empty(): return leader_pos
		var s := Vector2.ZERO
		for m in al: s += m.pos
		return s / float(al.size())

	func set_path(p: PackedVector2Array) -> void:
		path = p
		path_i = 0
		crumbs = PackedVector2Array([leader_pos])

	func record_crumb(p: Vector2) -> void:
		if crumbs.is_empty() or crumbs[crumbs.size() - 1].distance_to(p) >= 8.0:
			crumbs.append(p)
			if crumbs.size() > 48:
				crumbs = crumbs.slice(crumbs.size() - 48)

	func crumb_behind(k: int) -> Vector2:
		if crumbs.is_empty(): return leader_pos
		return crumbs[maxi(crumbs.size() - 1 - k, 0)]

	func status_text() -> String:
		if not spawned: return "Approaching"
		if alive_count() == 0:
			return "Extracted" if extracted_count() > 0 else "Fallen"
		if routed: return "Routing!"
		if disengage_t > 0.0: return "Disengaging!"
		match phase:
			"move": return "Moving" + (" (+%d)" % order_queue.queue_count() if order_queue.queue_count() > 0 else "")
			"reorg": return "Forming Up"
			"attack": return "Engaging"
			"loot": return "Seizing Loot"
			"retreat": return "Withdrawing"
			"lure": return "Lured!"
			"raid_building": return "Torch Raid!"
			"march": return "Shieldwall" if brace_t > 0.0 else "Marching"
		return "Hidden" if hidden else ("Holding" + (" (+%d)" % order_queue.queue_count() if order_queue.queue_count() > 0 else ""))

class SupplyCart extends RefCounted:
	var id := 0
	var name := "Supply Cart I"
	var road_dist := 0.0
	var pos := Vector2.ZERO
	var heading := 0.0
	var bundles := 3
	var max_bundles := 3
	var moving := true
	var halted_by_raid := false
	var stalled_t := 0.0
	var escaped := false
	var anim_t := 0.0
	var escort: Group2D = null

class BuildingTarget extends RefCounted:
	var id := ""
	var name := ""
	var pos := Vector2.ZERO
	var hp := 100.0
	var max_hp := 100.0
	var villagers := 2
	var burning_t := 0.0
	var destroyed := false

class SupplyCache extends RefCounted:
	var id := ""
	var name := ""
	var pos := Vector2.ZERO
	var bundles := 2
	var max_bundles := 2
	var kind := "weapons"      # weapons | provisions

class PrisonerPen extends RefCounted:
	var id := ""
	var name := ""
	var pos := Vector2.ZERO
	var prisoners := 4
	var freed := false
	var progress := 0.0

class Projectile extends RefCounted:
	var from := Vector2.ZERO
	var to := Vector2.ZERO
	var pos := Vector2.ZERO
	var t := 0.0
	var dur := 0.5
	var side := "lus"
	var kind := "sling"        # sling | javelin
	var dmg := 18.0
	var attacker: Soldier = null
	var target: Soldier = null
	var done := false

var map: EaglesRoadMap
var nav: Nav2D
var planner: G4Planner2D
var spatial_grid := SpatialGrid2D.new()
var rng := RandomNumberGenerator.new()
var seed_v := 147
var scenario := {}
var scenario_id := "convoy_ambush"

var mode := "prep"             # prep | battle | ended
var sim_time := 0.0
var tick_count := 0
var signal_used := false
var rally_cd := 0.0
var horn_blown := false
var relief_eta_s := 0.0
var relief_spawned := false

var lus_groups: Array[Group2D] = []
var rom_groups: Array[Group2D] = []
var units: Array[Soldier] = []
var carts: Array[SupplyCart] = []
var buildings: Array[BuildingTarget] = []
var caches: Array[SupplyCache] = []
var prisoner_pens: Array[PrisonerPen] = []
var projectiles: Array[Projectile] = []
var dropped_bundles: Array[Dictionary] = [] # {pos: Vector2, kind: String}
var fx_events: Array[Dictionary] = []       # Consumed by BattleRenderer2D (presentation decoupled!)
var stats := {}
var last_result := {}

var _ai_acc := 0.0
var _road_len := 0.0
var _road_cum := PackedFloat32Array()
var _next_uid := 100
var profile_enabled := false
var _prof_ticks := 0
var _prof_us := {}

func reset_profile() -> void:
	_prof_ticks = 0
	_prof_us = {"ai_tick": 0, "step_groups": 0, "step_soldiers": 0, "separation": 0, "targeting": 0, "proj_obj": 0}

func get_profile_avg_ms() -> Dictionary:
	var out := {}
	var div := maxf(float(_prof_ticks) * 1000.0, 1.0)
	for k in _prof_us:
		out[k] = snappedf(float(_prof_us[k]) / div, 0.001)
	return out

func _init(p_map: EaglesRoadMap, p_nav: Nav2D, p_planner: G4Planner2D) -> void:
	map = p_map
	nav = p_nav
	planner = p_planner
	_build_road_lut()

func _build_road_lut() -> void:
	_road_cum.clear()
	_road_len = 0.0
	_road_cum.append(0.0)
	for i in range(1, map.road_waypoints.size()):
		_road_len += map.road_waypoints[i - 1].distance_to(map.road_waypoints[i])
		_road_cum.append(_road_len)

func sample_road(dist: float) -> Dictionary:
	var d := clampf(dist, 0.0, _road_len)
	for i in range(1, _road_cum.size()):
		if d <= _road_cum[i] or i == _road_cum.size() - 1:
			var seg := maxf(_road_cum[i] - _road_cum[i - 1], 0.001)
			var u := clampf((d - _road_cum[i - 1]) / seg, 0.0, 1.0)
			var a := map.road_waypoints[i - 1]
			var b := map.road_waypoints[i]
			var dir := (b - a).normalized()
			return {"pos": a.lerp(b, u), "heading": atan2(dir.y, dir.x)}
	return {"pos": map.road_waypoints[0], "heading": 0.0}

func dispose() -> void:
	for s in units:
		s.group = null
		s.target = null
	for g in lus_groups:
		g.members.clear()
		g.alive_cache.clear()
		g._cache_valid = false
		g.target_group = null
		g.target_cart = null
		g.target_cache = null
		g.target_pen = null
		g.target_building = null
		g.escort_cart = null
	for g in rom_groups:
		g.members.clear()
		g.alive_cache.clear()
		g._cache_valid = false
		g.target_group = null
		g.target_cart = null
		g.target_cache = null
		g.target_pen = null
		g.target_building = null
		g.escort_cart = null
	for c in carts:
		c.escort = null
	for p in projectiles:
		p.target = null
		p.attacker = null
	lus_groups.clear()
	rom_groups.clear()
	units.clear()
	carts.clear()
	buildings.clear()
	caches.clear()
	prisoner_pens.clear()
	projectiles.clear()
	dropped_bundles.clear()
	fx_events.clear()

func start_new(p_seed := 147, keep_preps := false, p_scenario_id := "") -> void:
	dispose()
	if not p_scenario_id.is_empty():
		scenario_id = p_scenario_id
	scenario = ScenarioConfig2D.get_scenario(scenario_id, map)
	seed_v = p_seed
	rng.seed = p_seed
	if not keep_preps:
		planner.set_anchors(scenario["prep_anchors"])
	else:
		planner.triggered.clear()
		planner.event_log.clear()

	mode = "prep"
	sim_time = 0.0
	tick_count = 0
	signal_used = false
	rally_cd = 0.0
	horn_blown = false
	relief_eta_s = float(scenario.get("relief_eta_s", 0.0))
	relief_spawned = false
	_ai_acc = 0.0
	_next_uid = 100
	last_result = {}

	var rom_total := 0
	for rd: Dictionary in scenario["rom_groups"]:
		rom_total += (rd["roles"] as Array).size()
	var sup_total := 0
	for cd: Dictionary in scenario["carts"]:
		sup_total += int(cd["bundles"])
	for ca: Dictionary in scenario["caches"]:
		if str(ca["kind"]) == "provisions":
			sup_total += int(ca["bundles"])

	stats = {
		"seed": seed_v,
		"scenario_id": scenario_id,
		"supplies_secured": 0,
		"supplies_total": sup_total,
		"arms_secured": 0,
		"prisoners_freed": 0,
		"villagers_saved": 0,
		"buildings_saved": (scenario["buildings"] as Array).size(),
		"buildings_total": (scenario["buildings"] as Array).size(),
		"lus_total": 25,
		"lus_extracted": 0,
		"lus_dead": 0,
		"rom_total": rom_total,
		"rom_dead": 0,
		"rom_routed": 0,
		"officers_slain": 0,
		"flank_crits": 0,
		"shield_blocks": 0,
		"charge_impacts": 0,
		"enemy_routs": 0,
		"disengages_used": 0,
		"rallies_used": 0,
		"carts_escaped": 0,
		"viriato_alive": true,
		"traps_triggered": 0,
		"duration_s": 0.0,
		"verdict": "",
		"consequence": "",
	}

	_spawn_objectives()
	_spawn_lusitanians()
	_spawn_romans()
	_update_concealment()

func _spawn_objectives() -> void:
	for cd: Dictionary in scenario["carts"]:
		var c := SupplyCart.new()
		c.id = int(cd["id"]); c.name = str(cd["name"])
		c.road_dist = float(cd["road_dist"])
		c.bundles = int(cd["bundles"]); c.max_bundles = c.bundles
		var sr := sample_road(c.road_dist)
		c.pos = sr["pos"]; c.heading = sr["heading"]
		carts.append(c)

	for bd: Dictionary in scenario["buildings"]:
		var b := BuildingTarget.new()
		b.id = str(bd["id"]); b.name = str(bd["name"])
		b.pos = bd["pos"]; b.hp = float(bd["hp"]); b.max_hp = float(bd["max_hp"])
		b.villagers = int(bd["villagers"])
		buildings.append(b)

	for cad: Dictionary in scenario["caches"]:
		var ca := SupplyCache.new()
		ca.id = str(cad["id"]); ca.name = str(cad["name"])
		ca.pos = cad["pos"]; ca.bundles = int(cad["bundles"]); ca.max_bundles = ca.bundles
		ca.kind = str(cad["kind"])
		caches.append(ca)

	for pd: Dictionary in scenario["prisoner_pens"]:
		var pen := PrisonerPen.new()
		pen.id = str(pd["id"]); pen.name = str(pd["name"])
		pen.pos = pd["pos"]; pen.prisoners = int(pd["prisoners"])
		prisoner_pens.append(pen)

func _spawn_lusitanians() -> void:
	var uid := 1
	var name_i := 0
	for d: Dictionary in scenario["lus_spawns"]:
		var g := Group2D.new()
		g.id = int(d["id"]); g.key = int(d["key"])
		g.name = str(d["name"]); g.role_label = str(d["role_label"]); g.side = "lus"
		g.leader_pos = nav.project_passable(d["pos"], d["pos"])
		g.heading = float(d["heading"]); g.target_heading = g.heading
		var roles: Array = d["roles"]
		g.start_count = roles.size()
		# Give Spearmen Shield Wall by default, Swordsmen Wedge, Slingers Loose Skirmish!
		if str(roles[0]) == "lanceiro":
			g.formation = Formation2D.FormationType.LINE
		elif str(roles[0]) == "fundeiro":
			g.formation = Formation2D.FormationType.COLUMN
		else:
			g.formation = Formation2D.FormationType.WEDGE
		var slots := Formation2D.compute_slots(roles.size(), g.leader_pos, g.heading, g.formation, 60.0, nav)
		for i in roles.size():
			var wname: String = ScenarioConfig2D.WARRIOR_NAMES[name_i % ScenarioConfig2D.WARRIOR_NAMES.size()]
			name_i += 1
			var s := _make_soldier(uid, wname, "lus", str(roles[i]), str(roles[i]) == "viriato", g, i, slots[i], g.heading)
			g.members.append(s)
			units.append(s)
			uid += 1
		lus_groups.append(g)

func _spawn_romans() -> void:
	for d: Dictionary in scenario["rom_groups"]:
		var g := Group2D.new()
		g.id = int(d["id"]); g.name = str(d["name"]); g.side = "rom"
		g.ai_role = str(d.get("ai", "convoy"))
		g.wave_t = float(d.get("wave_t", 0.0))
		g.is_scout = bool(d.get("scout", false))
		g.spawn_cfg = d.duplicate(true)
		var ecid := int(d.get("escort_cart_id", 0))
		for c in carts:
			if c.id == ecid:
				g.escort_cart = c
				g.is_escort = true
				c.escort = g
				break
		if g.wave_t <= 0.01:
			_materialize_roman_group(g)
		else:
			g.spawned = false
			g.start_count = (d["roles"] as Array).size()
		rom_groups.append(g)

func _materialize_roman_group(g: Group2D) -> void:
	g.spawned = true
	var d := g.spawn_cfg
	var start_pos := Vector2.ZERO
	var start_h := 0.0
	if d.has("dist"):
		var sr := sample_road(float(d["dist"]))
		start_pos = sr["pos"]; start_h = float(sr["heading"])
		g.formation = Formation2D.FormationType.COLUMN
		g.phase = "march"
	else:
		start_pos = d["spawn_pos"]
		start_h = 0.0
		g.formation = Formation2D.FormationType.LINE if g.ai_role == "garrison" else Formation2D.FormationType.COLUMN
		g.phase = "hold" if g.ai_role == "garrison" else "march"

	g.leader_pos = nav.project_passable(start_pos, start_pos)
	g.heading = start_h; g.target_heading = start_h
	var roles: Array = d["roles"]
	g.start_count = roles.size()
	var has_off := bool(d.get("officer", false))
	var slots := Formation2D.compute_slots(roles.size(), g.leader_pos, g.heading, g.formation, 46.0, nav)
	for i in roles.size():
		var is_off := has_off and i == 0
		var rname := ("Centurion" if is_off else ("Velite" if str(roles[i]) == "velite" else "Legionary"))
		var s := _make_soldier(_next_uid, rname, "rom", str(roles[i]), is_off, g, i, slots[i], g.heading)
		if is_off:
			s.max_hp *= 1.45
			s.hp = s.max_hp
		g.members.append(s)
		units.append(s)
		_next_uid += 1

	if d.has("dist"):
		g.set_path(_road_path_from(float(d["dist"])))
	elif g.ai_role == "raider":
		g.alerted = true
		var b := _nearest_standing_building(g.leader_pos)
		if b != null:
			g.target_building = b
			g.phase = "raid_building"
			var p := nav.find_path(g.leader_pos, nav.project_passable(b.pos + Vector2(-24, 18), b.pos))
			if not p.is_empty(): g.set_path(p)
	elif g.ai_role == "relief":
		g.alerted = true
		g.phase = "march"
		var goal_pt := map.tile_to_world(46, 19)
		var p2 := nav.find_path(g.leader_pos, goal_pt)
		if not p2.is_empty(): g.set_path(p2)

func _road_path_from(start_dist: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	var d := start_dist + 22.0
	while d < _road_len:
		p.append(sample_road(d)["pos"])
		d += 24.0
	p.append(sample_road(_road_len)["pos"])
	return p

func _make_soldier(uid: int, wname: String, side: String, role: String, officer: bool, g: Group2D, idx: int, pos: Vector2, hd: float) -> Soldier:
	var s := Soldier.new()
	s.id = uid; s.warrior_name = wname; s.side = side; s.role = role; s.is_officer = officer
	s.group = g; s.index = idx
	s.pos = pos; s.heading = hd; s.facing_left = cos(hd) < 0.0
	s.profile = CombatProfiles2D.get_profile(role)
	s.hp = float(s.profile["max_hp"]); s.max_hp = s.hp
	s.stamina = 100.0
	s.ammo = int(s.profile["ammo"])
	s.anim_t = float(uid % 7) * 0.17
	return s

func _emit_fx(kind: String, pos: Vector2, dir := Vector2.RIGHT, scale := 1.0, text := "") -> void:
	fx_events.append({"kind": kind, "pos": pos, "dir": dir, "scale": scale, "text": text})
	if fx_events.size() > 96:
		fx_events.remove_at(0)

# ─────────────────────────── Player Commands & Preparation ───────────────────────────

func begin_battle() -> void:
	if mode != "prep": return
	mode = "battle"
	var msg := str(scenario.get("subtitle", "Battle joined!"))
	event_fired.emit("battle_start", scenario.get("camera_focus", map.tile_to_world(32, 20)), msg)

func place_group_prep(g: Group2D, pos: Vector2) -> Dictionary:
	if mode != "prep" or g.side != "lus":
		return {"valid": false, "reason": "Only available during Preparation"}
	if pos.x < float(scenario.get("prep_min_x", 165.0)):
		return {"valid": false, "reason": "Too close to Roman approach"}
	var chk := nav.validate_destination(g.centroid(), pos)
	if not chk["valid"]:
		return chk
	g.leader_pos = chk["point"]
	var slots := Formation2D.compute_slots(g.alive_count(), g.leader_pos, g.heading, g.formation, 52.0, nav)
	var al := g.alive_members()
	for i in al.size():
		al[i].pos = slots[i]
	_update_concealment()
	return {"valid": true, "reason": "", "point": chk["point"]}

func cmd_move(selected: Array, anchor: Vector2, heading := NAN, force_run := false, queue := false) -> Dictionary:
	if selected.is_empty(): return {"ok": false, "reason": "No group selected"}
	var h := heading
	if is_nan(h):
		var c := Vector2.ZERO
		for g in selected: c += g.centroid()
		c /= float(selected.size())
		var dv := anchor - c
		h = atan2(dv.y, dv.x) if dv.length() > 4.0 else selected[0].heading
	var layouts := Formation2D.layout_multi_group(selected, anchor, h, nav)
	var ok_n := 0
	var bad_reason := ""
	for lay in layouts:
		var g: Group2D = lay["group"]
		if g.alive_count() == 0: continue
		if not lay["valid"]:
			if bad_reason == "": bad_reason = str(lay["reason"])
			continue
		var run := g.gait_run or force_run
		var ord := g.order_queue.make_order(OrderQueue2D.OrderType.MOVE, lay["anchor"], h, run, -1, "Run" if run else "Move")
		if queue:
			g.order_queue.enqueue(ord)
			if g.phase == "hold" and g.order_queue.current().get("id", 0) == ord["id"]:
				_activate_move(g, lay["anchor"], lay["path"], h, false)
		else:
			g.order_queue.issue_immediate(ord)
			_activate_move(g, lay["anchor"], lay["path"], h, false)
		if run: _reveal(g)
		ok_n += 1
	if ok_n > 0:
		event_fired.emit("order", anchor, "Moving in " + Formation2D.formation_name(selected[0].formation))
	return {"ok": ok_n > 0, "accepted": ok_n, "reason": bad_reason}

func _activate_move(g: Group2D, dest: Vector2, path: PackedVector2Array, h: float, is_retreat: bool) -> void:
	g.leader_pos = g.centroid()
	g.destination = dest
	g.has_destination = true
	g.target_heading = h
	g.target_group = null
	g.target_cart = null
	g.target_cache = null
	g.target_pen = null
	g.set_path(path)
	g.phase = "retreat" if is_retreat else "move"

func cmd_hold(selected: Array) -> void:
	for g: Group2D in selected:
		if g.alive_count() == 0: continue
		g.order_queue.cancel_all()
		g.leader_pos = g.centroid()
		g.has_destination = false
		g.path = PackedVector2Array()
		g.target_group = null; g.target_cart = null; g.target_cache = null; g.target_pen = null
		g.target_heading = g.heading
		g.phase = "hold"

func cmd_cancel(selected: Array) -> void:
	cmd_hold(selected)

func cmd_attack(selected: Array, target_rom: Group2D, force_run := false) -> void:
	if target_rom == null or target_rom.alive_count() == 0: return
	for g: Group2D in selected:
		if g.alive_count() == 0: continue
		var ord := g.order_queue.make_order(OrderQueue2D.OrderType.ATTACK, target_rom.centroid(), NAN, g.gait_run or force_run, target_rom.id, "Attack " + target_rom.name)
		g.order_queue.issue_immediate(ord)
		g.target_group = target_rom
		g.target_cart = null; g.target_cache = null; g.target_pen = null
		g.has_destination = false
		g.phase = "attack"
		g.leader_pos = g.centroid()
		var p := nav.find_path(g.leader_pos, target_rom.centroid())
		if not p.is_empty(): g.set_path(p)
		_reveal(g)
	event_fired.emit("order", target_rom.centroid(), "Charging " + target_rom.name + "!")

func cmd_loot_cart(selected: Array, cart: SupplyCart) -> void:
	if cart == null or cart.escaped: return
	for g: Group2D in selected:
		if g.alive_count() == 0: continue
		var ord := g.order_queue.make_order(OrderQueue2D.OrderType.LOOT, cart.pos, NAN, true, cart.id, "Raid " + cart.name)
		g.order_queue.issue_immediate(ord)
		g.target_cart = cart; g.target_cache = null; g.target_pen = null; g.target_group = null
		g.has_destination = true; g.destination = cart.pos
		g.phase = "loot"
		g.leader_pos = g.centroid()
		var p := nav.find_path(g.leader_pos, cart.pos)
		if not p.is_empty(): g.set_path(p)
		_reveal(g)
	event_fired.emit("order", cart.pos, "Raiding " + cart.name)

func cmd_loot_cache(selected: Array, cache: SupplyCache) -> void:
	if cache == null or cache.bundles <= 0: return
	for g: Group2D in selected:
		if g.alive_count() == 0: continue
		g.order_queue.cancel_all()
		g.target_cache = cache; g.target_cart = null; g.target_pen = null; g.target_group = null
		g.has_destination = true; g.destination = cache.pos
		g.phase = "loot"
		g.leader_pos = g.centroid()
		var p := nav.find_path(g.leader_pos, cache.pos)
		if not p.is_empty(): g.set_path(p)
		_reveal(g)
	event_fired.emit("order", cache.pos, "Seizing " + cache.name)

func cmd_free_prisoners(selected: Array, pen: PrisonerPen) -> void:
	if pen == null or pen.freed: return
	for g: Group2D in selected:
		if g.alive_count() == 0: continue
		g.order_queue.cancel_all()
		g.target_pen = pen; g.target_cart = null; g.target_cache = null; g.target_group = null
		g.has_destination = true; g.destination = pen.pos
		g.phase = "loot"
		g.leader_pos = g.centroid()
		var p := nav.find_path(g.leader_pos, pen.pos)
		if not p.is_empty(): g.set_path(p)
		_reveal(g)
	event_fired.emit("order", pen.pos, "Breaking open Captive Pen!")

## Tactical Disengage (E): breaks melee glue cleanly with a dust/smoke cloud & sprint burst!
func cmd_disengage(selected: Array) -> bool:
	if mode != "battle": return false
	var any := false
	for g: Group2D in selected:
		if g.alive_count() == 0 or g.disengage_cd > 0.0: continue
		g.disengage_t = DISENGAGE_DURATION_S
		g.disengage_cd = DISENGAGE_COOLDOWN_S
		g.target_group = null
		var c := g.centroid()
		var foe := _nearest_roman_group(c, 220.0)
		var away := (c - foe.centroid()).normalized() if foe != null else Vector2(0.0, -1.0)
		var dest := nav.project_passable(c + away * 68.0, c)
		var p := nav.find_path(c, dest)
		if not p.is_empty():
			_activate_move(g, dest, p, atan2(away.y, away.x), false)
		for s in g.alive_members():
			s.stamina = maxf(0.0, s.stamina - 14.0)
			s.target = null
		_emit_fx("disengage", c, away, 1.2)
		any = true
	if any:
		stats["disengages_used"] += 1
		event_fired.emit("disengage", selected[0].centroid(), "Break away! Disengaging from melee!")
	return any

func cmd_withdraw(selected: Array, chosen_exit_pos := Vector2.INF) -> void:
	for g: Group2D in selected:
		if g.alive_count() == 0: continue
		var ex := _best_exit_for(g.centroid(), chosen_exit_pos)
		var dest: Vector2 = ex["center"]
		var p := nav.find_path(g.centroid(), dest)
		if p.is_empty(): continue
		var ord := g.order_queue.make_order(OrderQueue2D.OrderType.RETREAT, dest, 0.0, true, -1, "Withdraw")
		g.order_queue.issue_immediate(ord)
		g.target_exit = ex
		_activate_move(g, dest, p, 0.0, true)
	if not selected.is_empty():
		event_fired.emit("order", selected[0].centroid(), "Withdrawing to mountain refuge!")

func _best_exit_for(from: Vector2, hint: Vector2) -> Dictionary:
	var best: Dictionary = map.exits[0]
	var bd := INF
	for ex: Dictionary in map.exits:
		var c: Vector2 = ex["center"]
		var d := c.distance_to(hint) if hint != Vector2.INF else from.distance_to(c)
		if planner.withdrawal_speed_at(c) > 1.1:
			d *= 0.82
		if d < bd:
			bd = d; best = ex
	return best

## B Key: First press springs the Ambush Signal (surprise shock!); later presses sound Viriato's Carnyx Rally!
func spring_ambush() -> bool:
	if mode != "battle": return false
	if not signal_used:
		signal_used = true
		rally_cd = 10.0
		var center := Vector2.ZERO
		var n := 0
		for g in lus_groups:
			if g.alive_count() == 0: continue
			center += g.centroid(); n += 1
			g.morale = minf(100.0, g.morale + 14.0)
			if g.phase == "hold" and g.members[0].role != "fundeiro":
				var foe := _nearest_roman_group(g.centroid(), 240.0)
				if foe != null:
					cmd_attack([g], foe, true)
		if n > 0: center /= float(n)
		for rg in rom_groups:
			if rg.alive_count() == 0: continue
			var d := rg.centroid().distance_to(center)
			if not rg.alerted and d < 320.0:
				_alert_roman(rg, center, true)
				rg.morale = maxf(0.0, rg.morale - 32.0)
				for s in rg.alive_members():
					s.disorder_t = maxf(s.disorder_t, AMBUSH_SHOCK_S)
		_emit_fx("rally_wave", center, Vector2.RIGHT, 1.5)
		event_fired.emit("horn", center, "AMBUSH SIGNAL! Roman column thrown into disorder!")
		return true
	return trigger_rally()

func trigger_rally() -> bool:
	if mode != "battle" or rally_cd > 0.0: return false
	var vpos := _viriato_pos()
	if vpos == Vector2.INF: return false
	rally_cd = RALLY_COOLDOWN_S
	stats["rallies_used"] += 1
	for g in lus_groups:
		if g.alive_count() == 0: continue
		if g.centroid().distance_to(vpos) <= 210.0:
			g.morale = minf(100.0, g.morale + 28.0)
			g.routed = false
			for s in g.alive_members():
				s.stamina = minf(100.0, s.stamina + 24.0)
				s.disorder_t = 0.0
	_emit_fx("rally_wave", vpos, Vector2.RIGHT, 1.35)
	event_fired.emit("rally", vpos, "VIRIATO'S CARNYX! Morale & stamina rallied!")
	return true

# ─────────────────────────── Fixed-Step Simulation ───────────────────────────

func step(dt := FIXED_DT) -> void:
	if mode != "battle": return
	sim_time += dt
	tick_count += 1
	if rally_cd > 0.0:
		rally_cd = maxf(0.0, rally_cd - dt)

	_step_waves()
	_refresh_group_caches()
	spatial_grid.rebuild(units)
	var t_ai := Time.get_ticks_usec() if profile_enabled else 0
	_ai_acc += dt
	if _ai_acc >= 0.25:
		_ai_acc = 0.0
		_ai_tick()
	if profile_enabled:
		_prof_ticks += 1
		_prof_us["ai_tick"] += Time.get_ticks_usec() - t_ai

	var t_g := Time.get_ticks_usec() if profile_enabled else 0
	_step_carts(dt)
	_step_buildings(dt)
	for g in lus_groups:
		_step_group(g, dt)
	for g in rom_groups:
		if g.spawned:
			_step_group(g, dt)
	if profile_enabled:
		_prof_us["step_groups"] += Time.get_ticks_usec() - t_g

	var t_s := Time.get_ticks_usec() if profile_enabled else 0
	_step_soldiers(dt)
	if profile_enabled:
		_prof_us["step_soldiers"] += Time.get_ticks_usec() - t_s

	var t_p := Time.get_ticks_usec() if profile_enabled else 0
	_step_projectiles(dt)
	_step_objectives_and_extraction(dt)
	_check_end()
	if profile_enabled:
		_prof_us["proj_obj"] += Time.get_ticks_usec() - t_p

func _refresh_group_caches() -> void:
	for g in lus_groups:
		g.alive_cache.clear()
		var sx := 0.0
		var sy := 0.0
		for m in g.members:
			if m.alive and not m.extracted:
				g.alive_cache.append(m)
				sx += m.pos.x
				sy += m.pos.y
		var n := g.alive_cache.size()
		g.cached_alive_n = n
		g.cached_centroid = Vector2(sx / float(n), sy / float(n)) if n > 0 else g.leader_pos
		g._cache_valid = true
	for g in rom_groups:
		g.alive_cache.clear()
		if not g.spawned:
			g.cached_alive_n = 0
			g.cached_centroid = g.leader_pos
			g._cache_valid = true
			continue
		var sx := 0.0
		var sy := 0.0
		for m in g.members:
			if m.alive and not m.extracted:
				g.alive_cache.append(m)
				sx += m.pos.x
				sy += m.pos.y
		var n := g.alive_cache.size()
		g.cached_alive_n = n
		g.cached_centroid = Vector2(sx / float(n), sy / float(n)) if n > 0 else g.leader_pos
		g._cache_valid = true

func _step_waves() -> void:
	for rg in rom_groups:
		if rg.spawned: continue
		var trigger_t := rg.wave_t
		if rg.ai_role == "relief" and relief_eta_s > 0.0:
			trigger_t = relief_eta_s
		if sim_time >= trigger_t:
			_materialize_roman_group(rg)
			if rg.ai_role == "relief":
				if not relief_spawned:
					relief_spawned = true
					event_fired.emit("horn", rg.leader_pos, "ROMAN RELIEF COLUMN ARRIVING FROM THE WEST!")
			else:
				event_fired.emit("horn", rg.leader_pos, "%s advancing on the hamlet!" % rg.name)

func _reveal(g: Group2D) -> void:
	g.discovered = true
	g.hidden = false

func _update_concealment() -> void:
	for g in lus_groups:
		if g.alive_count() == 0:
			g.hidden = false
			continue
		var quiet := g.phase in ["hold", "move"] and not g.gait_run and g.disengage_t <= 0.0
		var cov := map.cover_at(g.centroid())
		var has_screen := planner.sight_factor_at(g.centroid()) < 0.8
		# Allowing re-stealth when breaking contact deep inside woods!
		if g.discovered and quiet and cov >= 0.70 and _nearest_roman_group(g.centroid(), 95.0) == null:
			g.discovered = false
		g.hidden = not g.discovered and quiet and (cov >= 0.55 or has_screen)

func _alert_roman(rg: Group2D, _at: Vector2, from_ambush: bool) -> void:
	if not rg.alerted:
		rg.alerted = true
		if not horn_blown:
			horn_blown = true
			if scenario_id == "outpost_raid" and not relief_spawned and relief_eta_s > sim_time + 16.0:
				relief_eta_s = maxf(sim_time + 16.0, relief_eta_s - 8.0)
				event_fired.emit("horn", rg.centroid(), "Garrison alarm! Relief Column rushing (-8s ETA)!")
			else:
				event_fired.emit("horn", rg.centroid(), "Roman horn! The column sounds the alarm!" if not from_ambush else "Roman escorts scramble to hold the line!")
		for other in rom_groups:
			if other != rg and other.spawned and not other.alerted and other.centroid().distance_to(rg.centroid()) < 115.0:
				other.alerted = true

func _ai_tick() -> void:
	_update_concealment()
	_update_morale_and_numbers()

	# 1. False Trail decoy check
	for ft: Dictionary in planner.active_of_kind("falseTrail"):
		var fid := str(ft["id"])
		for rg in rom_groups:
			if not rg.spawned or not rg.is_scout or rg.routed or rg.alive_count() == 0: continue
			if rg.alerted and scenario_id != "village_defense": continue
			if rg.lure_t > 0.0 or planner.triggered.has(fid + "_" + str(rg.id)): continue
			if rg.centroid().distance_to(ft["pos"]) < 150.0:
				rg.lure_t = float(ft["effect"]["lure_s"])
				rg.lure_pos = ft["pos"]
				rg.phase = "lure"
				rg.set_path(nav.find_path(rg.centroid(), ft["pos"]))
				planner.triggered[fid + "_" + str(rg.id)] = true
				planner.mark_triggered(fid, "%s lured by %s!" % [rg.name, ft["name"]])
				stats["traps_triggered"] += 1
				_emit_fx("trap_trigger", ft["pos"], Vector2.UP, 1.1)
				event_fired.emit("trap", ft["pos"], "%s lured off-position by False Trail!" % rg.name)

	# 2. Roman perception (directional cone bonus + forest cover + G4 screens)
	for rg in rom_groups:
		if not rg.spawned or rg.alive_count() == 0 or rg.routed: continue
		var base_sight := VELITE_SIGHT_BASE if rg.is_scout else ROMAN_SIGHT_BASE
		var rc := rg.centroid()
		var rfwd := Vector2(cos(rg.heading), sin(rg.heading))
		for lg in lus_groups:
			if lg.alive_count() == 0: continue
			var lc := lg.centroid()
			var d := rc.distance_to(lc)
			var dir_to := (lc - rc).normalized() if d > 1.0 else rfwd
			var cone_mult := 1.12 if rfwd.dot(dir_to) > 0.35 else 0.72
			var sight := base_sight * cone_mult
			if lg.hidden:
				sight *= 0.28 * planner.sight_factor_at(lc)
			if d <= sight:
				_reveal(lg)
				_alert_roman(rg, lc, false)

	# 3. Roman reactive AI decisions (Shieldwall bracing, Cart defense, Building Arson, Morale Rout)
	for rg in rom_groups:
		if not rg.spawned: continue
		var n := rg.alive_count()
		if n == 0 or rg.routed: continue
		var loss_frac := 1.0 - float(n) / maxf(rg.start_count, 1)
		if loss_frac >= 0.48 or rg.morale <= 16.0:
			_rout_roman(rg)
			continue
		if rg.phase == "lure":
			rg.lure_t -= 0.25
			if rg.lure_t <= 0.0:
				rg.phase = "raid_building" if rg.ai_role == "raider" else "march"
				if rg.ai_role == "convoy":
					rg.set_path(_road_path_from(_closest_road_dist(rg.centroid())))
			continue
		if rg.brace_t > 0.0:
			rg.formation = Formation2D.FormationType.LINE
		if not rg.alerted:
			continue

		if rg.ai_role == "raider":
			var near_lus := _nearest_visible_lus(rg.centroid(), 110.0)
			if near_lus != null:
				rg.phase = "attack"; rg.target_group = near_lus
				_update_group_chase_path(rg, near_lus.centroid())
			else:
				var b := _nearest_standing_building(rg.centroid())
				if b != null:
					rg.target_building = b; rg.phase = "raid_building"
					var tgt_pt := nav.project_passable(b.pos + Vector2(-22, 18), b.pos)
					_update_group_chase_path(rg, tgt_pt)
				else:
					var any_lus := _nearest_visible_lus(rg.centroid(), 380.0)
					if any_lus != null:
						rg.phase = "attack"; rg.target_group = any_lus
						_update_group_chase_path(rg, any_lus.centroid())
			continue

		if rg.ai_role == "garrison":
			var foe_g := _nearest_visible_lus(rg.centroid(), 160.0)
			if foe_g != null:
				# Cautious heavy infantry avoid chasing deep into thick woods when winded or outnumbered
				var deep_woods := map.cover_at(foe_g.centroid()) >= 0.70
				if deep_woods and (rg.outnumbered or rg.avg_stamina() < 40.0):
					rg.phase = "hold"; rg.formation = Formation2D.FormationType.LINE
				else:
					rg.phase = "attack"; rg.target_group = foe_g; rg.formation = Formation2D.FormationType.LINE
					_update_group_chase_path(rg, foe_g.centroid())
			else:
				rg.phase = "hold"
			continue

		# Convoy & Relief AI
		var foe := _nearest_visible_lus(rg.centroid(), 165.0 if not rg.is_escort else 95.0)
		if rg.is_escort and rg.escort_cart != null and not rg.escort_cart.escaped:
			var raid_foe := _nearest_visible_lus(rg.escort_cart.pos, 82.0)
			if raid_foe != null:
				rg.phase = "attack"; rg.target_group = raid_foe; rg.formation = Formation2D.FormationType.LINE
				_update_group_chase_path(rg, raid_foe.centroid())
			else:
				rg.phase = "march"
				rg.leader_pos = rg.escort_cart.pos - Vector2(cos(rg.escort_cart.heading), sin(rg.escort_cart.heading)) * 22.0
		elif foe != null:
			rg.phase = "attack"; rg.target_group = foe
			rg.formation = Formation2D.FormationType.LINE
			_update_group_chase_path(rg, foe.centroid())
		elif rg.phase == "attack":
			rg.phase = "march"
			rg.formation = Formation2D.FormationType.COLUMN
			if rg.ai_role == "relief":
				_update_group_chase_path(rg, map.tile_to_world(46, 19))
			else:
				rg.leader_pos = rg.centroid()
				rg.set_path(_road_path_from(_closest_road_dist(rg.centroid())))

	# 4. Dynamic Lusitanian pursuit updates
	for lg in lus_groups:
		if lg.alive_count() == 0: continue
		if lg.phase == "attack" and lg.target_group != null:
			if lg.target_group.alive_count() == 0 or lg.target_group.routed:
				var nxt := _nearest_roman_group(lg.centroid(), 105.0)
				if nxt != null:
					lg.target_group = nxt
				else:
					lg.phase = "hold"; lg.leader_pos = lg.centroid()
					continue
			_update_group_chase_path(lg, lg.target_group.centroid())
		elif lg.phase == "loot" and lg.target_cart != null:
			if lg.target_cart.escaped or lg.target_cart.bundles <= 0:
				lg.phase = "hold"; lg.leader_pos = lg.centroid(); lg.has_destination = false
			else:
				lg.destination = lg.target_cart.pos

func _update_group_chase_path(g: Group2D, tgt: Vector2) -> void:
	# Never reset leader_pos onto centroid if already marching along a valid path toward the same target!
	if g.path_i < g.path.size() and g.path[g.path.size() - 1].distance_to(tgt) <= 28.0:
		return
	var c := g.centroid()
	if nav.clear_line(c, tgt):
		g.leader_pos = c
		g.set_path(PackedVector2Array([tgt]))
	else:
		var p := nav.find_path(c, tgt)
		if not p.is_empty():
			g.leader_pos = c; g.set_path(p)

func _update_morale_and_numbers() -> void:
	var vpos := _viriato_pos()
	var all_groups: Array[Group2D] = []
	for g in lus_groups: all_groups.append(g)
	for g in rom_groups:
		if g.spawned: all_groups.append(g)

	for g in all_groups:
		var n := g.alive_count()
		if n == 0 or g.routed: continue
		var c := g.centroid()
		var cnts := spatial_grid.count_both_in_radius(c, 74.0, units)
		var allies := cnts.x if g.side == "lus" else cnts.y
		var foes := cnts.y if g.side == "lus" else cnts.x
		g.outnumbered = (foes >= 3 and float(foes) >= float(maxi(allies, 1)) * 1.75)
		g.outnumbering = (allies >= 4 and foes >= 2 and float(allies) >= float(foes) * 1.65)
		var fmods := Formation2D.formation_mods(g.formation)
		var dm := float(fmods["morale_regen"]) * 0.25
		if g.outnumbered:
			dm -= 1.65
		elif g.outnumbering:
			dm += 0.9
		if g.avg_stamina() < 25.0:
			dm -= 0.75
		if g.side == "lus" and vpos != Vector2.INF and c.distance_to(vpos) < 110.0:
			dm += 1.2
		if g.side == "rom" and _has_living_officer(g):
			dm += 0.7
		g.morale = clampf(g.morale + dm, 0.0, 100.0)

func _has_living_officer(g: Group2D) -> bool:
	for s in g.alive_members():
		if s.is_officer: return true
	return false

func _rout_roman(rg: Group2D) -> void:
	rg.routed = true
	stats["rom_routed"] += rg.alive_count()
	stats["enemy_routs"] += 1
	var rc := rg.centroid()
	var exit_pt := map.road_waypoints[0] if rc.x < EaglesRoadMap.W_PX * 0.45 else map.road_waypoints[map.road_waypoints.size() - 1]
	rg.leader_pos = rc
	rg.set_path(nav.find_path(rg.leader_pos, exit_pt))
	rg.phase = "retreat"
	_emit_fx("morale_break", rc, Vector2.UP, 1.3)
	# Chain-panic wave shocks nearby Roman sections!
	for other in rom_groups:
		if other != rg and other.spawned and not other.routed and other.alive_count() > 0:
			if other.centroid().distance_to(rc) <= 118.0:
				other.morale = maxf(0.0, other.morale - 17.0)
				for s in other.alive_members():
					s.disorder_t = maxf(s.disorder_t, 1.2)
	event_fired.emit("rout", rc, "%s shattered and routed!" % rg.name)

func _step_carts(dt: float) -> void:
	for c in carts:
		if c.escaped: continue
		var obs := planner.obstruction_at(c.pos)
		if not obs.is_empty():
			var oid := str(obs["id"])
			if not planner.triggered.has(oid):
				planner.mark_triggered(oid, "%s halted by %s!" % [c.name, obs["name"]])
				stats["traps_triggered"] += 1
				_emit_fx("trap_trigger", c.pos, Vector2.RIGHT, 1.35)
				event_fired.emit("trap", c.pos, "%s blocked by %s!" % [c.name, obs["name"]])
			var stall_s := float(obs["effect"]["stall_s"])
			var cleared := float(planner.triggered.get(oid + "_t", 0.0)) + dt
			planner.triggered[oid + "_t"] = cleared
			if cleared >= stall_s:
				planner.triggered[oid + "_cleared"] = 1.0
				event_fired.emit("info", c.pos, "Romans cleared " + str(obs["name"]))
			else:
				c.moving = false; c.stalled_t = stall_s - cleared
				continue
		c.stalled_t = 0.0
		var blocked_by_raid := spatial_grid.has_any_in_radius(c.pos, 26.0, units, "lus")
		var blocked_by_ahead := false
		for other_c in carts:
			if other_c != c and not other_c.escaped and other_c.road_dist > c.road_dist and (other_c.road_dist - c.road_dist) < 48.0:
				blocked_by_ahead = true; break
		var escort_fighting := c.escort != null and c.escort.alive_count() > 0 and c.escort.phase == "attack"
		c.moving = not blocked_by_raid and not escort_fighting and not c.halted_by_raid and not blocked_by_ahead
		if c.moving:
			var sp := 21.0 * map.speed_factor_at(c.pos)
			c.road_dist += sp * dt
			c.anim_t += dt * 3.2
			var sr := sample_road(c.road_dist)
			c.pos = sr["pos"]; c.heading = sr["heading"]
			if c.road_dist >= _road_len - 12.0:
				c.escaped = true
				stats["carts_escaped"] += 1
				event_fired.emit("warn", c.pos, "%s escaped East!" % c.name)

func _step_buildings(dt: float) -> void:
	if buildings.is_empty(): return
	var saved := 0
	for b in buildings:
		if b.destroyed: continue
		saved += 1
		var raiders := _romans_near(b.pos, 72.0)
		var defenders := _lus_near(b.pos, 56.0)
		if raiders > 0 and defenders < 2:
			b.burning_t = minf(3.0, b.burning_t + dt * 2.0)
			var dmg := float(mini(raiders, 5)) * 7.5 * dt
			b.hp = maxf(0.0, b.hp - dmg)
			if int(tick_count) % 55 == 0:
				_emit_fx("building_hit", b.pos + Vector2(0, -8), Vector2.UP, 1.0)
			if b.hp <= 0.0:
				b.destroyed = true
				saved -= 1
				event_fired.emit("warn", b.pos, "%s burned to the ground!" % b.name)
		else:
			b.burning_t = maxf(0.0, b.burning_t - dt * 0.8)
	stats["buildings_saved"] = saved

func _step_group(g: Group2D, dt: float) -> void:
	var al := g.alive_members()
	if al.is_empty(): return
	if g.disengage_t > 0.0: g.disengage_t = maxf(0.0, g.disengage_t - dt)
	if g.disengage_cd > 0.0: g.disengage_cd = maxf(0.0, g.disengage_cd - dt)
	if g.brace_t > 0.0: g.brace_t = maxf(0.0, g.brace_t - dt)

	var fmods := Formation2D.formation_mods(g.formation)
	if g.phase in ["move", "retreat", "march", "lure", "raid_building"]:
		# Infantry obstruction stall on barricaded mountain passes!
		if g.side == "rom" and g.phase in ["march", "raid_building"] and not g.routed:
			var obs := planner.obstruction_at(g.leader_pos)
			if not obs.is_empty():
				var oid := str(obs["id"])
				if not planner.triggered.has(oid):
					planner.mark_triggered(oid, "%s stalled by %s!" % [g.name, obs["name"]])
					stats["traps_triggered"] += 1
					_emit_fx("trap_trigger", obs["pos"], Vector2.UP, 1.25)
					event_fired.emit("trap", obs["pos"], "%s stalled by %s!" % [g.name, obs["name"]])
				var stall_s := float(obs["effect"]["stall_s"])
				var cleared := float(planner.triggered.get(oid + "_t", 0.0)) + dt
				planner.triggered[oid + "_t"] = cleared
				if cleared >= stall_s:
					planner.triggered[oid + "_cleared"] = 1.0
				elif g.ai_role in ["raider", "relief"]:
					_assign_slots(g, al)
					return

		if g.path_i < g.path.size():
			var wait_k := 1.0
			var nearest := INF
			for s in al: nearest = minf(nearest, s.pos.distance_to(g.leader_pos))
			if nearest > 42.0: wait_k = 0.25
			elif nearest > 26.0: wait_k = 0.65
			var is_run := g.phase in ["retreat", "raid_building"] or g.gait_run or g.disengage_t > 0.0 or bool(g.order_queue.current().get("run", false))
			var base_sp := float(al[0].profile["run"] if is_run else al[0].profile["walk"])
			if g.side == "rom" and g.phase == "march" and g.ai_role == "convoy":
				base_sp = 21.0
				var obs2 := planner.obstruction_at(g.leader_pos)
				if not obs2.is_empty():
					base_sp *= float(obs2["effect"]["speed_factor"])
			base_sp *= float(fmods["speed_mult"])
			if g.disengage_t > 0.0:
				base_sp *= 1.25
			if g.side == "lus" and g.phase == "retreat":
				base_sp *= planner.withdrawal_speed_at(g.leader_pos)
			var sp := base_sp * map.speed_factor_at(g.leader_pos) * wait_k
			var tgt := g.path[g.path_i]
			var to := tgt - g.leader_pos
			var d := to.length()
			if d < 5.5:
				g.path_i += 1
				if g.path_i >= g.path.size():
					g.leader_pos = tgt
					if g.phase == "move":
						g.phase = "reorg"; g.reorg_t = 0.0
					elif g.phase == "march" and g.side == "rom" and g.ai_role == "convoy" and g.leader_pos.x > EaglesRoadMap.W_PX - 36.0:
						for s in al: s.extracted = true
					elif g.phase == "retreat" and g.side == "rom":
						for s in al: s.extracted = true
			else:
				g.leader_pos += (to / d) * minf(sp * dt, d)
				g.record_crumb(g.leader_pos)
				g.heading = lerp_angle(g.heading, atan2(to.y, to.x), 1.0 - exp(-dt * 5.0))
		if g._last_cw_pos == Vector2.INF or g.leader_pos.distance_squared_to(g._last_cw_pos) >= 64.0:
			g.corridor_w = nav.corridor_width_at(g.leader_pos, g.heading)
			g._last_cw_pos = g.leader_pos
		_assign_slots(g, al)
	elif g.phase == "reorg":
		g.reorg_t += dt
		if g._last_cw_pos == Vector2.INF or g.leader_pos.distance_squared_to(g._last_cw_pos) >= 64.0:
			g.corridor_w = nav.corridor_width_at(g.leader_pos, g.target_heading)
			g._last_cw_pos = g.leader_pos
		g.heading = lerp_angle(g.heading, g.target_heading, 1.0 - exp(-dt * 6.5))
		_assign_slots(g, al)
		var max_err := 0.0
		var slots := Formation2D.compute_slots(al.size(), g.leader_pos, g.target_heading, g.formation, g.corridor_w, nav)
		for k in al.size():
			max_err = maxf(max_err, al[k].pos.distance_to(slots[k]))
		if (max_err < 7.8 and absf(angle_difference(g.heading, g.target_heading)) < 0.22) or g.reorg_t >= 3.6:
			g.heading = g.target_heading
			var nxt := g.order_queue.advance()
			if not nxt.is_empty() and int(nxt["type"]) == OrderQueue2D.OrderType.MOVE:
				var chk := nav.validate_destination(g.centroid(), nxt["target_pos"])
				if chk["valid"]:
					var nh: float = nxt["target_heading"] if not is_nan(float(nxt["target_heading"])) else g.heading
					_activate_move(g, chk["point"], chk["path"], nh, false)
					return
			g.phase = "hold"
			g.has_destination = false
			if g.side == "lus":
				_emit_fx("order_complete", g.leader_pos, Vector2.UP, 1.0)
				event_fired.emit("order_done", g.leader_pos, "")
	elif g.phase == "hold":
		g.heading = lerp_angle(g.heading, g.target_heading, 1.0 - exp(-dt * 4.5))
		var need_slots := (
			g._last_slot_pos == Vector2.INF
			or g.leader_pos.distance_squared_to(g._last_slot_pos) > 0.25
			or absf(angle_difference(g.heading, g._last_slot_h)) > 0.02
			or g.formation != g._last_slot_form
			or al.size() != g._last_slot_n
		)
		if need_slots:
			if g._last_cw_pos == Vector2.INF or g.leader_pos.distance_squared_to(g._last_cw_pos) >= 64.0:
				g.corridor_w = nav.corridor_width_at(g.leader_pos, g.heading)
				g._last_cw_pos = g.leader_pos
			_assign_slots(g, al)
			g._last_slot_pos = g.leader_pos
			g._last_slot_h = g.heading
			g._last_slot_form = g.formation
			g._last_slot_n = al.size()
	elif g.phase == "loot":
		var lp := g.destination
		if g.target_cart != null: lp = g.target_cart.pos
		elif g.target_cache != null: lp = g.target_cache.pos
		elif g.target_pen != null: lp = g.target_pen.pos
		for k in al.size():
			var s := al[k]
			var ring_pt := lp + Vector2.from_angle(float(k) * TAU / 5.0) * 14.0
			s.goal = nav.project_passable(ring_pt, lp)
			s.has_goal = true
			s.running = true
	elif g.phase == "attack":
		_assign_combat_goals(g, al)

func _assign_slots(g: Group2D, al: Array[Soldier]) -> void:
	var use_trail := g.phase in ["move", "retreat", "march"] and g.corridor_w < 24.0
	var slots := Formation2D.compute_slots(al.size(), g.leader_pos, g.heading, g.formation, g.corridor_w, nav)
	var is_run := g.phase == "retreat" or g.gait_run or g.disengage_t > 0.0 or bool(g.order_queue.current().get("run", false))
	for k in al.size():
		var s := al[k]
		if use_trail and k > 0:
			s.goal = nav.project_passable(g.crumb_behind(k), g.leader_pos)
		else:
			s.goal = slots[k]
		s.has_goal = true
		s.running = is_run

func _assign_combat_goals(g: Group2D, al: Array[Soldier]) -> void:
	var max_d := 95.0 if g.target_group == null else 185.0
	var max_d2 := max_d * max_d
	var tk_c := tick_count
	for s in al:
		var foe := s.target
		var valid_foe := (
			foe != null and foe.alive and not foe.extracted
			and (s.side != "rom" or not foe.group.hidden)
			and s.pos.distance_squared_to(foe.pos) <= max_d2
		)
		if not valid_foe or ((tk_c + s.id) & 3) == 0:
			foe = _nearest_enemy_soldier(s, max_d, g.target_group)
			s.target = foe
		if foe == null:
			s.has_goal = false
			continue
		var d := s.pos.distance_to(foe.pos)
		var ranged: bool = bool(s.profile["ranged"]) and s.ammo > 0
		if ranged:
			var rng_px := float(s.profile["range_px"])
			if s.side == "lus":
				var sb := planner.sling_bonus_at(s.pos)
				rng_px *= float(sb["range"])
				if map.elevation_at(s.pos) > map.elevation_at(foe.pos):
					rng_px *= 1.18
			if d > rng_px * 0.92:
				s.goal = foe.pos; s.has_goal = true; s.running = false
			elif d < 34.0 and s.role == "fundeiro":
				s.goal = nav.project_passable(s.pos + (s.pos - foe.pos).normalized() * 34.0, s.pos)
				s.has_goal = true; s.running = true
			else:
				s.has_goal = false
		else:
			var reach := float(s.profile["reach"])
			if d > reach * 0.92:
				var flank_off := Vector2.from_angle(float((s.index % 3) - 1) * 0.65) * 8.0
				s.goal = foe.pos + (s.pos - foe.pos).normalized() * (reach * 0.72) + flank_off
				s.has_goal = true
				s.running = d > 34.0 or g.gait_run or g.formation == Formation2D.FormationType.WEDGE
			else:
				s.has_goal = false

func _step_soldiers(dt: float) -> void:
	var viriato_pos := _viriato_pos()
	var k_lunge := 1.0 - exp(-dt * 16.0)
	var k_knock := 1.0 - exp(-dt * 11.0)
	var k_vel := 1.0 - exp(-dt * 12.0)
	var k_hd10 := 1.0 - exp(-dt * 10.0)
	var k_hd8 := 1.0 - exp(-dt * 8.0)
	var inv_dt := 1.0 / maxf(dt, 0.001)
	var tk_c := tick_count
	var map_w := EaglesRoadMap.W_TILES
	var map_h := EaglesRoadMap.H_TILES
	var map_kinds := map.kind
	var map_costs := map.cost
	var map_covers := map.cover
	var map_elevs := map.elev
	var max_px := float(EaglesRoadMap.W_PX) - 8.0
	var max_py := float(EaglesRoadMap.H_PX) - 8.0

	for i in units.size():
		var s := units[i]
		if not s.alive or s.extracted: continue
		if s.cooldown > 0.0: s.cooldown = maxf(0.0, s.cooldown - dt)
		if s.atk_anim_t > 0.0: s.atk_anim_t = maxf(0.0, s.atk_anim_t - dt)
		if s.hit_flash_t > 0.0: s.hit_flash_t = maxf(0.0, s.hit_flash_t - dt)
		if s.disorder_t > 0.0: s.disorder_t = maxf(0.0, s.disorder_t - dt)
		if s.stagger_t > 0.0: s.stagger_t = maxf(0.0, s.stagger_t - dt)
		if s.detour_cd > 0.0: s.detour_cd = maxf(0.0, s.detour_cd - dt)
		if s.lunge_off.length_squared() > 0.0004:
			s.lunge_off = s.lunge_off.lerp(Vector2.ZERO, k_lunge)
		else:
			s.lunge_off = Vector2.ZERO
		if s.knock_off.length_squared() > 0.0004:
			s.knock_off = s.knock_off.lerp(Vector2.ZERO, k_knock)
		else:
			s.knock_off = Vector2.ZERO

		var tx := clampi(int(s.pos.x * 0.0625), 0, map_w - 1)
		var ty := clampi(int(s.pos.y * 0.0625), 0, map_h - 1)
		var ti := ty * map_w + tx
		var grp := s.group

		# Opportunistic / assigned combat (skip melee lock while actively Disengaging!)
		if grp.disengage_t <= 0.0 and s.stagger_t <= 0.0:
			if grp.phase != "attack" and grp.phase != "retreat" and not grp.hidden:
				if s.cooldown <= 0.0:
					var check_r := float(s.profile["range_px"]) if (bool(s.profile["ranged"]) and s.ammo > 0) else 22.0
					if s.role == "fundeiro":
						check_r *= float(planner.sling_bonus_at(s.pos)["range"])
						if map_elevs[ti] >= 2: check_r *= 1.15
					var near := s.target
					var keep_near := (
						near != null and near.alive and not near.extracted
						and (s.side != "rom" or not near.group.hidden)
						and s.pos.distance_squared_to(near.pos) <= check_r * check_r
					)
					if not keep_near or ((tk_c + s.id) & 3) == 0:
						near = _nearest_enemy_soldier(s, check_r, null)
						s.target = near
					if near != null:
						_try_combat_action(s, near, viriato_pos)
			elif grp.phase == "attack" and s.target != null and s.target.alive and not s.target.extracted:
				_try_combat_action(s, s.target, viriato_pos)

		# Fatigue / Stamina dynamics (zero-allocation direct tile lookup)
		var fmods := Formation2D.formation_mods(grp.formation)
		var fatigue_k := float(fmods["fatigue_mult"])
		var tk := map_kinds[ti]
		var heavy_terrain := tk == EaglesRoadMap.TileKind.FOREST_FLOOR or tk == EaglesRoadMap.TileKind.FORD or tk == EaglesRoadMap.TileKind.STAIRS
		if s.role == "legionario" and heavy_terrain:
			fatigue_k *= 1.45
		var v2 := s.vel.length_squared()
		if s.running and v2 > 25.0:
			s.stamina = maxf(0.0, s.stamina - 6.8 * fatigue_k * dt)
		elif v2 < 10.0:
			var rec := 11.5 if map_covers[ti] >= 0.55 else 7.5
			if s.side == "lus" and planner.withdrawal_speed_at(s.pos) > 1.1:
				rec += 5.0
			s.stamina = minf(100.0, s.stamina + rec * dt)
		else:
			s.stamina = minf(100.0, s.stamina + 2.5 * dt)

		# Locomotion (staggered clear_line + cached detour + inline tile speed)
		var desired_v := Vector2.ZERO
		if s.has_goal and s.disorder_t <= 0.0 and s.stagger_t <= 0.0:
			var sg := s.goal
			var goal_d2 := s.pos.distance_squared_to(sg)
			if goal_d2 > 484.0: # 22.0^2
				if ((tk_c + s.id) & 3) == 0:
					s.clear_line_ok = nav.clear_line(s.pos, sg)
				if not s.clear_line_ok:
					if s.detour_cd <= 0.0 or s.detour_pt == Vector2.INF or s.pos.distance_squared_to(s.detour_pt) < 64.0:
						s.detour_cd = 0.45
						var det := nav.find_path(s.pos, sg)
						s.detour_pt = det[0] if not det.is_empty() else sg
					sg = s.detour_pt
				else:
					s.detour_pt = Vector2.INF
			else:
				s.clear_line_ok = true
				s.detour_pt = Vector2.INF
			var dx := sg.x - s.pos.x
			var dy := sg.y - s.pos.y
			var dist2 := dx * dx + dy * dy
			if dist2 > 4.84: # 2.2^2
				var dist := sqrt(dist2)
				var max_sp := float(s.profile["run"] if s.running else s.profile["walk"])
				max_sp *= float(fmods["speed_mult"])
				if s.stamina < 25.0: max_sp *= 0.74
				elif s.stamina < 55.0: max_sp *= 0.89
				if grp.disengage_t > 0.0: max_sp *= 1.25
				if s.side == "lus" and grp.phase == "retreat":
					max_sp *= planner.withdrawal_speed_at(s.pos)
				if s.carrying: max_sp *= 0.86
				var tc := map_costs[ti]
				max_sp *= (0.35 if tc <= 0.0 else clampf(1.0 / sqrt(tc), 0.52, 1.12))
				if not s.running and dist > 18.0: max_sp *= 1.22
				var sp_scale := minf(max_sp, dist * inv_dt) / dist
				desired_v = Vector2(dx * sp_scale, dy * sp_scale)

		var t_sep := Time.get_ticks_usec() if profile_enabled else 0
		desired_v += Formation2D.separation_force_grid(s.pos, s.goal if s.has_goal else s.pos, s.side, units, i, spatial_grid) * 1.4
		if profile_enabled:
			_prof_us["separation"] += Time.get_ticks_usec() - t_sep
		s.vel = s.vel.lerp(desired_v, k_vel)
		var npx := s.pos.x + s.vel.x * dt
		var npy := s.pos.y + s.vel.y * dt
		if npx < 8.0 or npy < 8.0 or npx > max_px or npy > max_py or map_costs[clampi(int(npy * 0.0625), 0, map_h - 1) * map_w + clampi(int(npx * 0.0625), 0, map_w - 1)] <= 0.0:
			if npx >= 8.0 and npx <= max_px and map_costs[ty * map_w + clampi(int(npx * 0.0625), 0, map_w - 1)] > 0.0:
				npy = s.pos.y
			elif npy >= 8.0 and npy <= max_py and map_costs[clampi(int(npy * 0.0625), 0, map_h - 1) * map_w + tx] > 0.0:
				npx = s.pos.x
			else:
				npx = s.pos.x; npy = s.pos.y
		var mdx := npx - s.pos.x
		var mdy := npy - s.pos.y
		var moved2 := mdx * mdx + mdy * mdy
		s.pos.x = npx
		s.pos.y = npy
		if moved2 > 0.0196: # 0.14^2
			var moved := sqrt(moved2)
			s.anim_t += dt * (8.5 if s.running else 5.5)
			if s.running or grp.formation == Formation2D.FormationType.WEDGE:
				s.move_charge_dist = minf(48.0, s.move_charge_dist + moved)
			else:
				s.move_charge_dist = maxf(0.0, s.move_charge_dist - dt * 12.0)
			s.heading = lerp_angle(s.heading, atan2(s.vel.y, s.vel.x), k_hd10)
			s.facing_left = cos(s.heading) < 0.0
		else:
			if s.move_charge_dist > 0.0:
				s.move_charge_dist = maxf(0.0, s.move_charge_dist - dt * 22.0)
			if s.target != null and s.target.alive:
				var tvx := s.target.pos.x - s.pos.x
				var tvy := s.target.pos.y - s.pos.y
				s.heading = lerp_angle(s.heading, atan2(tvy, tvx), k_hd10)
				s.facing_left = tvx < 0.0
			elif grp.phase == "hold":
				s.heading = lerp_angle(s.heading, grp.heading, k_hd8)
				s.facing_left = cos(s.heading) < 0.0

func _try_combat_action(a: Soldier, t: Soldier, viriato_pos: Vector2) -> void:
	if a.cooldown > 0.0 or a.disorder_t > 0.0 or a.stagger_t > 0.0 or not t.alive or t.extracted:
		return
	var d := a.pos.distance_to(t.pos)
	var fatigue_cd := 1.28 if a.stamina < 25.0 else (1.10 if a.stamina < 55.0 else 1.0)
	var is_ranged := bool(a.profile["ranged"]) and a.ammo > 0
	if is_ranged:
		var rng_px := float(a.profile["range_px"])
		var sb := planner.sling_bonus_at(a.pos) if a.side == "lus" else {"active": false, "volley": 1.0, "range": 1.0}
		rng_px *= float(sb["range"])
		var elev_diff := map.elevation_at(a.pos) - map.elevation_at(t.pos)
		if elev_diff > 0: rng_px *= 1.18
		if d <= rng_px and d >= 22.0:
			a.ammo -= 1
			a.cooldown = float(a.profile["proj_cd"]) * fatigue_cd * rng.randf_range(0.88, 1.12)
			a.atk_anim_t = 0.28
			a.stamina = maxf(0.0, a.stamina - 2.5)
			var dmg := float(a.profile["proj_dmg"]) * float(sb["volley"]) * (1.25 if elev_diff > 0 else 1.0)
			var p := Projectile.new()
			p.from = a.pos + Vector2(0, -10)
			p.to = t.pos + Vector2(rng.randf_range(-5.0, 5.0), rng.randf_range(-5.0, 5.0))
			p.pos = p.from
			p.dur = clampf(d / float(a.profile["proj_speed"]), 0.22, 1.15)
			p.side = a.side
			p.kind = "sling" if a.role == "fundeiro" else "javelin"
			p.dmg = dmg
			p.attacker = a
			p.target = t
			projectiles.append(p)
			if a.side == "lus": _reveal(a.group)
			event_fired.emit("sling", a.pos, "")
		return

	# Melee strike with tactile lunge, knockback, shield blocks, flank crits & Wedge charge!
	var reach := float(a.profile["reach"])
	if d > reach + 3.5: return
	a.cooldown = float(a.profile["cooldown"]) * fatigue_cd * rng.randf_range(0.88, 1.14)
	a.atk_anim_t = 0.26
	a.stamina = maxf(0.0, a.stamina - 4.2)

	var strike_dir := (t.pos - a.pos).normalized() if d > 0.5 else Vector2(cos(a.heading), sin(a.heading))
	a.lunge_off = strike_dir * 4.6

	var raw := rng.randf_range(float(a.profile["melee_min"]), float(a.profile["melee_max"]))
	var a_fmods := Formation2D.formation_mods(a.group.formation)
	var t_fmods := Formation2D.formation_mods(t.group.formation)

	var is_charge := a.move_charge_dist >= 22.0 and (a.group.formation == Formation2D.FormationType.WEDGE or a.running)
	a.move_charge_dist = 0.0

	var to_att := (a.pos - t.pos).normalized() if d > 0.5 else -strike_dir
	var t_fwd := Vector2(cos(t.heading), sin(t.heading))
	var dot := t_fwd.dot(to_att)
	var is_flank := dot < 0.35
	var is_rear := dot < -0.25
	var blocked := false

	if is_charge:
		raw *= float(a_fmods["charge_dmg_mult"])
		t.group.morale = maxf(0.0, t.group.morale - float(a_fmods["charge_morale_shock"]) * 0.45)
		t.stagger_t = maxf(t.stagger_t, 0.42)
		stats["charge_impacts"] += 1
	elif is_rear:
		raw *= float(a.profile["flank_bonus"]) * 1.18 * float(t_fmods["flank_vuln"])
	elif is_flank:
		raw *= float(a.profile["flank_bonus"]) * float(t_fmods["flank_vuln"])
	elif bool(t.profile["has_shield"]) and t.disorder_t <= 0.0 and t.stagger_t <= 0.0:
		var block_mult := clampf(float(t.profile["shield_front_mult"]) - float(t_fmods["front_block_bonus"]), 0.22, 0.90)
		raw *= block_mult
		blocked = true
		stats["shield_blocks"] += 1

	if t.disorder_t > 0.0:
		raw *= 1.45
	if map.elevation_at(a.pos) > map.elevation_at(t.pos):
		raw *= 1.18
	if a.side == "lus" and viriato_pos != Vector2.INF and a.pos.distance_to(viriato_pos) < 96.0:
		raw *= 1.24
	if t.side == "lus" and viriato_pos != Vector2.INF and t.pos.distance_to(viriato_pos) < 96.0:
		raw *= 0.78
	if a.side == "lus":
		_reveal(a.group)
		if not t.group.alerted:
			_alert_roman(t.group, a.pos, true)
			t.disorder_t = maxf(t.disorder_t, 2.4)

	var mid := (a.pos + t.pos) * 0.5
	var kb_resist := float(t_fmods["knockback_resist"])
	if is_charge:
		t.knock_off += strike_dir * (8.5 / kb_resist)
		_emit_fx("charge_impact", mid, strike_dir, 1.3)
		event_fired.emit("crit_cleave", mid, "")
	elif blocked:
		t.knock_off += strike_dir * (2.2 / kb_resist)
		_emit_fx("shield_block", mid, strike_dir, 1.0)
		event_fired.emit("shield_block", mid, "")
	elif is_flank or t.disorder_t > 0.0:
		stats["flank_crits"] += 1
		t.knock_off += strike_dir * (6.2 / kb_resist)
		t.stagger_t = maxf(t.stagger_t, 0.24)
		t.group.morale = maxf(0.0, t.group.morale - 3.2)
		_emit_fx("flank_crit", mid, strike_dir, 1.15)
		event_fired.emit("crit_cleave", mid, "")
	else:
		t.knock_off += strike_dir * (3.6 / kb_resist)
		_emit_fx("thrust" if a.role == "lanceiro" else "slash", mid, strike_dir, 1.0)
		event_fired.emit("clash", mid, "")

	_apply_damage(t, raw, a, strike_dir)

func _apply_damage(t: Soldier, dmg: float, attacker: Soldier, dir := Vector2.RIGHT) -> void:
	if not t.alive or t.extracted: return
	t.hp -= dmg
	t.hit_flash_t = 0.16
	if attacker != null:
		attacker.damage_dealt += dmg
	t.group.morale = maxf(0.0, t.group.morale - dmg * 0.09)
	if t.hp <= 0.0:
		t.alive = false
		t.group._cache_valid = false
		t.knock_off = dir * 8.0
		if attacker != null:
			attacker.kills += 1
		t.group.morale = maxf(0.0, t.group.morale - 10.0)
		_emit_fx("kill", t.pos, dir, 1.2 if t.is_officer else 1.0)
		event_fired.emit("kill_drop", t.pos, "")
		if t.carrying:
			t.carrying = false
			dropped_bundles.append({"pos": t.pos, "kind": t.carried_kind})
		if t.side == "lus":
			stats["lus_dead"] += 1
			if t.role == "viriato":
				stats["viriato_alive"] = false
				for lg in lus_groups:
					lg.morale = maxf(0.0, lg.morale - 22.0)
				event_fired.emit("warn", t.pos, "Viriato has fallen!")
		else:
			stats["rom_dead"] += 1
			if t.is_officer:
				stats["officers_slain"] += 1
				for rg in rom_groups:
					if rg.spawned and not rg.routed and rg.centroid().distance_to(t.pos) <= 145.0:
						rg.morale = maxf(0.0, rg.morale - 24.0)
						for m in rg.alive_members():
							m.disorder_t = maxf(m.disorder_t, 2.2)
				_emit_fx("morale_break", t.pos, Vector2.UP, 1.4)
				event_fired.emit("rout", t.pos, "Roman Centurion slain! Enemy morale collapses!")

func _step_projectiles(dt: float) -> void:
	for p in projectiles:
		if p.done: continue
		p.t += dt
		var u := clampf(p.t / maxf(p.dur, 0.01), 0.0, 1.0)
		p.pos = p.from.lerp(p.to, u) + Vector2(0, -sin(u * PI) * 26.0)
		if u >= 1.0:
			p.done = true
			if p.target != null and p.target.alive and not p.target.extracted and p.target.pos.distance_to(p.to) < 22.0:
				var fmods := Formation2D.formation_mods(p.target.group.formation)
				var dmg := p.dmg * float(fmods["ranged_dmg_mult"])
				if bool(p.target.profile["has_shield"]) and p.target.disorder_t <= 0.0 and rng.randf() < 0.42:
					dmg *= 0.52
					_emit_fx("shield_block", p.target.pos, (p.to - p.from).normalized(), 0.85)
				else:
					_emit_fx("slash", p.target.pos, (p.to - p.from).normalized(), 0.75)
				_apply_damage(p.target, dmg, p.attacker, (p.to - p.from).normalized())
				if p.target.side == "rom":
					# Romans react to slinger fire by bracing into Shield Wall!
					p.target.group.brace_t = 4.5
					if not p.target.group.alerted:
						_alert_roman(p.target.group, p.from, true)
	var alive_proj: Array[Projectile] = []
	for p in projectiles:
		if not p.done:
			alive_proj.append(p)
	projectiles = alive_proj

func _step_objectives_and_extraction(dt: float) -> void:
	# 1. Cart raiding (Convoy Ambush)
	for g in lus_groups:
		if g.alive_count() == 0: continue
		var target_c: SupplyCart = g.target_cart
		if target_c == null:
			for c in carts:
				if not c.escaped and c.bundles > 0 and g.centroid().distance_to(c.pos) < 30.0:
					target_c = c; break
		if target_c != null and not target_c.escaped and target_c.bundles > 0:
			var free_man: Soldier = null
			for s in g.alive_members():
				if not s.carrying and s.pos.distance_to(target_c.pos) < 30.0:
					free_man = s; break
			if free_man != null:
				target_c.halted_by_raid = true
				if _romans_near(target_c.pos, CART_GUARD_RADIUS) < 2:
					g.loot_progress += dt
					if g.loot_progress >= CART_LOOT_TIME:
						g.loot_progress = 0.0
						target_c.bundles -= 1
						free_man.carrying = true
						free_man.carried_kind = "provisions"
						event_fired.emit("loot", target_c.pos, "+1 Provision captured from %s!" % target_c.name)

	# 2. Outpost Arms/Supply Caches (Outpost Raid)
	for g in lus_groups:
		if g.alive_count() == 0: continue
		for ca in caches:
			if ca.bundles <= 0: continue
			if g.centroid().distance_to(ca.pos) < 30.0 and _romans_near(ca.pos, 32.0) < 2:
				var free_m: Soldier = null
				for s in g.alive_members():
					if not s.carrying and s.pos.distance_to(ca.pos) < 32.0:
						free_m = s; break
				if free_m != null:
					g.loot_progress += dt
					if g.loot_progress >= 1.35:
						g.loot_progress = 0.0
						ca.bundles -= 1
						free_m.carrying = true
						free_m.carried_kind = ca.kind
						var lbl := "Roman Arms" if ca.kind == "weapons" else "Provisions"
						event_fired.emit("loot", ca.pos, "+1 %s seized from %s!" % [lbl, ca.name])
					break

	# 3. Prisoner Pen Liberation (Outpost Raid)
	for pen in prisoner_pens:
		if pen.freed: continue
		if _lus_near(pen.pos, 32.0) > 0 and _romans_near(pen.pos, 32.0) < 2:
			pen.progress += dt
			if pen.progress >= 1.55:
				pen.freed = true
				stats["prisoners_freed"] += pen.prisoners
				for lg in lus_groups:
					lg.morale = minf(100.0, lg.morale + 18.0)
				_emit_fx("prisoner_freed", pen.pos, Vector2.UP, 1.4)
				event_fired.emit("free_prisoner", pen.pos, "%d Lusitanian captives freed! Escort out!" % pen.prisoners)

	# 4. Recover dropped bundles
	for bi in range(dropped_bundles.size() - 1, -1, -1):
		var bd: Dictionary = dropped_bundles[bi]
		var bp: Vector2 = bd["pos"]
		for g in lus_groups:
			var picked := false
			for s in g.alive_members():
				if not s.carrying and s.pos.distance_to(bp) < 16.0:
					s.carrying = true
					s.carried_kind = str(bd["kind"])
					dropped_bundles.remove_at(bi)
					event_fired.emit("loot", bp, "Recovered dropped loot!")
					picked = true; break
			if picked: break

	# 5. Extraction at Mountain Refuges
	for g in lus_groups:
		if g.phase != "retreat": continue
		for s in g.alive_members():
			for ex: Dictionary in map.exits:
				var r: Rect2 = ex["rect"]
				if r.has_point(s.pos):
					s.extracted = true
					g._cache_valid = false
					stats["lus_extracted"] += 1
					if s.carrying:
						s.carried_secured = true
						if s.carried_kind == "weapons":
							stats["arms_secured"] += 1
							event_fired.emit("loot", s.pos, "Roman Arms secured at %s!" % ex["name"])
						else:
							stats["supplies_secured"] += 1
							event_fired.emit("loot", s.pos, "Provisions secured at %s!" % ex["name"])
					break

func _check_end() -> void:
	var lus_field := 0
	for g in lus_groups: lus_field += g.alive_count()
	var timed_out := sim_time >= float(scenario.get("time_limit_s", 210.0))

	if scenario_id == "village_defense":
		var rom_remaining := 0
		for rg in rom_groups:
			if not rg.spawned:
				rom_remaining += rg.start_count
			elif not rg.routed:
				rom_remaining += rg.alive_count()
		var b_saved := int(stats["buildings_saved"])
		if lus_field == 0 or b_saved == 0 or rom_remaining == 0 or timed_out:
			var v_saved := 0
			for b in buildings:
				if not b.destroyed: v_saved += b.villagers
			stats["villagers_saved"] = v_saved
			_finish_battle()
		return

	if scenario_id == "outpost_raid":
		if lus_field == 0 or timed_out:
			_finish_battle()
		return

	# Convoy Ambush
	var carts_active := 0
	for c in carts:
		if not c.escaped: carts_active += 1
	var carrying_any := 0
	for g in lus_groups: carrying_any += g.carrying_count()
	var all_carts_gone := carts_active == 0 and carrying_any == 0 and dropped_bundles.is_empty()
	if lus_field == 0 or all_carts_gone or timed_out:
		_finish_battle()

func finish_raid_early() -> void:
	if mode != "battle": return
	if scenario_id == "village_defense":
		var v_saved := 0
		for b in buildings:
			if not b.destroyed: v_saved += b.villagers
		stats["villagers_saved"] = v_saved
	_finish_battle()

func _finish_battle() -> void:
	mode = "ended"
	stats["duration_s"] = snappedf(sim_time, 0.1)
	last_result = EncounterResult2D.build(self)
	stats["verdict"] = last_result["verdict"]
	stats["consequence"] = last_result["consequence"]
	battle_ended.emit(last_result.duplicate(true))

func last_result_json() -> String:
	return JSON.stringify(last_result, "  ")

# ─────────────────────────── Queries ───────────────────────────

func _viriato_pos() -> Vector2:
	for s in units:
		if s.role == "viriato" and s.alive and not s.extracted:
			return s.pos
	return Vector2.INF

func _romans_near(p: Vector2, r: float) -> int:
	return spatial_grid.count_side_in_radius(p, r, "rom", units)

func _lus_near(p: Vector2, r: float) -> int:
	return spatial_grid.count_side_in_radius(p, r, "lus", units)

func _nearest_standing_building(p: Vector2) -> BuildingTarget:
	var best: BuildingTarget = null
	var bd := INF
	for b in buildings:
		if b.destroyed: continue
		var d := p.distance_to(b.pos)
		if d < bd: bd = d; best = b
	return best

func _nearest_roman_group(p: Vector2, max_d := INF) -> Group2D:
	var best: Group2D = null
	var bd := max_d
	for rg in rom_groups:
		if not rg.spawned or rg.alive_count() == 0 or rg.routed: continue
		var d := rg.centroid().distance_to(p)
		if d < bd: bd = d; best = rg
	return best

func _nearest_visible_lus(p: Vector2, max_d: float) -> Group2D:
	var best: Group2D = null
	var bd := max_d
	for lg in lus_groups:
		if lg.alive_count() == 0 or lg.hidden: continue
		var d := lg.centroid().distance_to(p)
		if d < bd: bd = d; best = lg
	return best

func _nearest_enemy_soldier(a: Soldier, max_d: float, prefer_group: Group2D) -> Soldier:
	var t0 := Time.get_ticks_usec() if profile_enabled else 0
	var enemy_groups := rom_groups if a.side == "lus" else lus_groups
	var best: Soldier = spatial_grid.find_nearest_enemy(a.pos, a.side, max_d, prefer_group, units, enemy_groups)
	if profile_enabled:
		_prof_us["targeting"] += Time.get_ticks_usec() - t0
	return best

func _closest_road_dist(p: Vector2) -> float:
	var best_d := 0.0
	var bd := INF
	var d := 0.0
	while d <= _road_len:
		var sr := sample_road(d)
		var dist := p.distance_to(sr["pos"])
		if dist < bd: bd = dist; best_d = d
		d += 24.0
	return best_d

func cart_status_text(c: SupplyCart) -> String:
	if c.escaped: return "Escaped"
	if c.bundles <= 0: return "EMPTY"
	if c.stalled_t > 0.1: return "%d/3 · STALLED (%.0fs)" % [c.bundles, c.stalled_t]
	var g := _romans_near(c.pos, CART_GUARD_RADIUS)
	if g >= 2: return "%d/3 · GUARDED (%d)" % [c.bundles, g]
	return "%d/3 · RAIDABLE!" % c.bundles

func objective_summary_lines() -> Array[String]:
	var lines: Array[String] = []
	if scenario_id == "village_defense":
		var rem_rom := 0
		for rg in rom_groups:
			if not rg.spawned: rem_rom += rg.start_count
			elif not rg.routed: rem_rom += rg.alive_count()
		lines.append("Roundhouses Standing: %d / %d" % [int(stats["buildings_saved"]), int(stats["buildings_total"])])
		lines.append("Roman Raiders Remaining: %d" % rem_rom)
		var left_s := maxf(0.0, float(scenario.get("time_limit_s", 105.0)) - sim_time)
		lines.append("Hold Until Dawn: %.0fs (or break all waves)" % left_s)
	elif scenario_id == "outpost_raid":
		lines.append("Captives Freed: %d / 4" % int(stats["prisoners_freed"]))
		lines.append("Arms & Supplies Secured: %d" % (int(stats["arms_secured"]) + int(stats["supplies_secured"])))
		if relief_spawned:
			lines.append("ALERT: Roman Relief Column on the field!")
		else:
			lines.append("Relief Column ETA: %.0fs" % maxf(0.0, relief_eta_s - sim_time))
	else:
		var carried := 0
		for g in lus_groups: carried += g.carrying_count()
		lines.append("Provisions Secured: %d / 6%s" % [int(stats["supplies_secured"]), (" (+%d carried)" % carried) if carried > 0 else ""])
		for c in carts:
			lines.append("%s: %s" % [c.name, cart_status_text(c)])
	return lines
