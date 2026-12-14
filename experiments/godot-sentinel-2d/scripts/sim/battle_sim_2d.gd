class_name BattleSim2D
extends RefCounted
## Core deterministic fixed-step (1/60s) 2D tactical guerrilla battle simulation.
## 25 Lusitanians (5 groups of 5) vs 50 Romans (6 convoy sections) + 2 Ox-drawn Supply Carts (6 bundles).
## Combines Tactical Command Lab V1 (2337e0d), G4 Preparation Planner, and CP5.1 combat contracts.

signal event_fired(kind: String, pos: Vector2, text: String)
signal battle_ended(result: Dictionary)

const FIXED_DT := 1.0 / 60.0
const CART_LOOT_TIME := 1.7
const CART_GUARD_RADIUS := 30.0
const ROMAN_SIGHT_BASE := 112.0
const VELITE_SIGHT_BASE := 148.0
const AMBUSH_SHOCK_S := 5.8

class Soldier extends RefCounted:
	var id := 0
	var side := "lus"          # lus | rom
	var role := "espadeiro"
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
	var alive := true
	var extracted := false
	var carrying := false
	var running := false
	var cooldown := 0.0
	var atk_anim_t := 0.0
	var hit_flash_t := 0.0
	var disorder_t := 0.0
	var ammo := 0
	var anim_t := 0.0
	var detour_pt := Vector2.INF
	var detour_cd := 0.0
	var target: Soldier = null
	var profile := {}

class Group2D extends RefCounted:
	var id := 0
	var key := 0               # 1..5 for Lusitanians
	var name := ""
	var role_label := ""
	var side := "lus"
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
	var phase := "hold"        # hold | move | reorg | attack | loot | retreat | march | lure
	var reorg_t := 0.0

	var hidden := false
	var discovered := false
	var alerted := false
	var routed := false
	var morale := 100.0
	var target_group: Group2D = null
	var target_cart: SupplyCart = null
	var target_exit := {}
	var is_scout := false
	var is_escort := false
	var escort_cart: SupplyCart = null
	var lure_t := 0.0
	var lure_pos := Vector2.ZERO
	var loot_progress := 0.0
	var order_queue := OrderQueue2D.new()

	func alive_members() -> Array[Soldier]:
		var out: Array[Soldier] = []
		for m in members:
			if m.alive and not m.extracted:
				out.append(m)
		return out

	func alive_count() -> int:
		return alive_members().size()

	func extracted_count() -> int:
		var n := 0
		for m in members:
			if m.alive and m.extracted: n += 1
		return n

	func carrying_count() -> int:
		var n := 0
		for m in members:
			if m.alive and not m.extracted and m.carrying: n += 1
		return n

	func centroid() -> Vector2:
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
		if alive_count() == 0:
			return "Extracted" if extracted_count() > 0 else "Fallen"
		if routed: return "Routing!"
		match phase:
			"move": return "Moving" + (" (+%d)" % order_queue.queue_count() if order_queue.queue_count() > 0 else "")
			"reorg": return "Reorganizing"
			"attack": return "Engaging"
			"loot": return "Raiding Cart"
			"retreat": return "Withdrawing"
			"lure": return "Investigating"
			"march": return "Marching"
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

class Projectile extends RefCounted:
	var from := Vector2.ZERO
	var to := Vector2.ZERO
	var pos := Vector2.ZERO
	var t := 0.0
	var dur := 0.5
	var side := "lus"
	var kind := "sling"        # sling | javelin
	var dmg := 18.0
	var target: Soldier = null
	var done := false

var map: EaglesRoadMap
var nav: Nav2D
var planner: G4Planner2D
var rng := RandomNumberGenerator.new()
var seed_v := 147

## Benchmark rosters: 25, 75 or 150 people. 75 is the game; the other two exist only so the real simulation can be
## measured at other scales (more or fewer groups of the same units). Set before start_new().
var roster := 75

var mode := "prep"             # prep | battle | ended
var sim_time := 0.0
var tick_count := 0
var signal_used := false
var horn_blown := false

var lus_groups: Array[Group2D] = []
var rom_groups: Array[Group2D] = []
var units: Array[Soldier] = []
var carts: Array[SupplyCart] = []
var projectiles: Array[Projectile] = []
var dropped_bundles: Array[Vector2] = []
var stats := {}

var _ai_acc := 0.0
var _road_len := 0.0
var _road_cum := PackedFloat32Array()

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
		g.target_group = null
		g.target_cart = null
		g.escort_cart = null
	for g in rom_groups:
		g.members.clear()
		g.target_group = null
		g.target_cart = null
		g.escort_cart = null
	for c in carts:
		c.escort = null
	for p in projectiles:
		p.target = null
	lus_groups.clear()
	rom_groups.clear()
	units.clear()
	carts.clear()
	projectiles.clear()
	dropped_bundles.clear()

func start_new(p_seed := 147, keep_preps := false) -> void:
	dispose()
	seed_v = p_seed
	rng.seed = p_seed
	if not keep_preps:
		planner.reset()
	else:
		planner.triggered.clear()
		planner.event_log.clear()
	mode = "prep"
	sim_time = 0.0
	tick_count = 0
	signal_used = false
	horn_blown = false
	_ai_acc = 0.0
	stats = {
		"seed": seed_v,
		"supplies_secured": 0,
		"supplies_total": 6,
		"lus_total": 25,
		"lus_extracted": 0,
		"lus_dead": 0,
		"rom_total": 50,
		"rom_dead": 0,
		"rom_routed": 0,
		"carts_escaped": 0,
		"viriato_alive": true,
		"traps_triggered": 0,
		"duration_s": 0.0,
		"verdict": "",
		"consequence": "",
	}
	_spawn_lusitanians()
	_spawn_roman_convoy()
	stats["lus_total"] = _count_side("lus")
	stats["rom_total"] = _count_side("rom")
	_update_concealment()

func _count_side(side: String) -> int:
	var n := 0
	for u in units:
		if u.side == side: n += 1
	return n

func _spawn_lusitanians() -> void:
	# 25 Lusitanian fighters across 5 distinct tactical groups (5 each)
	var defs := [
		{"id": 1, "key": 1, "name": "Wolves", "role_label": "Viriato & Blades", "pos": map.tile_to_world(19, 16), "heading": PI * 0.45,
			"roles": ["viriato", "espadeiro", "espadeiro", "espadeiro", "espadeiro"]},
		{"id": 2, "key": 2, "name": "Bears", "role_label": "Spearmen", "pos": map.tile_to_world(23, 15), "heading": PI * 0.50,
			"roles": ["lanceiro", "lanceiro", "lanceiro", "lanceiro", "lanceiro"]},
		{"id": 3, "key": 3, "name": "Lynx", "role_label": "Swordsmen", "pos": map.tile_to_world(22, 26), "heading": -PI * 0.45,
			"roles": ["espadeiro", "espadeiro", "espadeiro", "espadeiro", "espadeiro"]},
		{"id": 4, "key": 4, "name": "Hawks", "role_label": "Slingers", "pos": map.tile_to_world(22, 7), "heading": PI * 0.50,
			"roles": ["fundeiro", "fundeiro", "fundeiro", "fundeiro", "fundeiro"]},
		{"id": 5, "key": 5, "name": "Stags", "role_label": "Spearmen", "pos": map.tile_to_world(31, 27), "heading": -PI * 0.55,
			"roles": ["lanceiro", "lanceiro", "lanceiro", "lanceiro", "lanceiro"]},
	]
	if roster == 25:
		defs = [defs[0], defs[2]]
	elif roster == 150:
		for i in 5:
			var extra: Dictionary = defs[i].duplicate()
			extra["id"] = int(extra["id"]) + 5
			extra["key"] = int(extra["key"]) + 5
			extra["name"] = str(extra["name"]) + " II"
			var second_roles: Array = []
			for r in (extra["roles"] as Array):
				second_roles.append("espadeiro" if r == "viriato" else r)   # there is only one Viriato
			extra["roles"] = second_roles
			extra["pos"] = (extra["pos"] as Vector2) + Vector2(0.0, 22.0 if i % 2 == 0 else -22.0) + Vector2(34.0, 0.0)
			defs.append(extra)
	var uid := 1
	for d in defs:
		var g := Group2D.new()
		g.id = d["id"]; g.key = d["key"]; g.name = d["name"]; g.role_label = d["role_label"]; g.side = "lus"
		g.leader_pos = nav.project_passable(d["pos"], d["pos"])
		g.heading = d["heading"]; g.target_heading = d["heading"]
		g.start_count = 5
		var slots := Formation2D.compute_slots(5, g.leader_pos, g.heading, g.formation, 60.0, nav)
		var roles: Array = d["roles"]
		for i in 5:
			var s := _make_soldier(uid, "lus", roles[i], g, i, slots[i], g.heading)
			g.members.append(s)
			units.append(s)
			uid += 1
		lus_groups.append(g)

func _spawn_roman_convoy() -> void:
	# 50 Roman soldiers + 2 ox-drawn carts stretched cleanly along the western road approach
	var c1 := SupplyCart.new(); c1.id = 1; c1.name = "Supply Cart I"; c1.road_dist = 116.0
	var c2 := SupplyCart.new(); c2.id = 2; c2.name = "Supply Cart II"; c2.road_dist = 46.0
	for c in [c1, c2]:
		var sr := sample_road(c.road_dist)
		c.pos = sr["pos"]; c.heading = sr["heading"]
		carts.append(c)

	var rom_defs := [
		{"id": 101, "name": "Vanguard Scouts", "dist": 202.0, "roles": _rep("velite", 6), "scout": true, "escort": null},
		{"id": 102, "name": "First Maniple", "dist": 158.0, "roles": _rep("legionario", 12), "scout": false, "escort": null},
		{"id": 103, "name": "Cart I Escort", "dist": 110.0, "roles": _rep("legionario", 6), "scout": false, "escort": c1},
		{"id": 104, "name": "Skirmish Screen", "dist": 78.0, "roles": _rep("velite", 8), "scout": true, "escort": null},
		{"id": 105, "name": "Cart II Escort", "dist": 40.0, "roles": _rep("legionario", 6), "scout": false, "escort": c2},
		{"id": 106, "name": "Rearguard Maniple", "dist": 6.0, "roles": _rep("legionario", 12), "scout": false, "escort": null},
	]
	if roster == 25:
		rom_defs = [rom_defs[2], rom_defs[3], rom_defs[4]]
		rom_defs[1]["roles"] = _rep("velite", 3)
	elif roster == 150:
		rom_defs.append({"id": 107, "name": "Reserve Maniple I", "dist": 250.0, "roles": _rep("legionario", 12), "scout": false, "escort": null})
		rom_defs.append({"id": 108, "name": "Reserve Skirmishers", "dist": 290.0, "roles": _rep("velite", 8), "scout": true, "escort": null})
		rom_defs.append({"id": 109, "name": "Reserve Maniple II", "dist": 330.0, "roles": _rep("legionario", 12), "scout": false, "escort": null})
		rom_defs.append({"id": 110, "name": "Reserve Maniple III", "dist": 380.0, "roles": _rep("legionario", 12), "scout": false, "escort": null})
		rom_defs.append({"id": 111, "name": "Reserve Rearguard", "dist": 430.0, "roles": _rep("legionario", 6), "scout": false, "escort": null})
	var uid := 100
	for d in rom_defs:
		var g := Group2D.new()
		g.id = d["id"]; g.name = d["name"]; g.side = "rom"; g.formation = Formation2D.FormationType.COLUMN
		g.phase = "march"
		g.is_scout = d["scout"]
		g.escort_cart = d["escort"]
		g.is_escort = d["escort"] != null
		if g.escort_cart != null:
			g.escort_cart.escort = g
		var sr := sample_road(float(d["dist"]))
		g.leader_pos = nav.project_passable(sr["pos"], sr["pos"])
		g.heading = sr["heading"]; g.target_heading = sr["heading"]
		var roles: Array = d["roles"]
		g.start_count = roles.size()
		var slots := Formation2D.compute_slots(roles.size(), g.leader_pos, g.heading, Formation2D.FormationType.COLUMN, 46.0, nav)
		for i in roles.size():
			var s := _make_soldier(uid, "rom", roles[i], g, i, slots[i], g.heading)
			g.members.append(s)
			units.append(s)
			uid += 1
		g.set_path(_road_path_from(float(d["dist"])))
		rom_groups.append(g)

func _road_path_from(start_dist: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	var d := start_dist + 22.0
	while d < _road_len:
		p.append(sample_road(d)["pos"])
		d += 24.0
	p.append(sample_road(_road_len)["pos"])
	return p

static func _rep(role: String, n: int) -> Array:
	var a := []
	for i in n: a.append(role)
	return a

func _make_soldier(uid: int, side: String, role: String, g: Group2D, idx: int, pos: Vector2, hd: float) -> Soldier:
	var s := Soldier.new()
	s.id = uid; s.side = side; s.role = role; s.group = g; s.index = idx
	s.pos = pos; s.heading = hd; s.facing_left = cos(hd) < 0.0
	s.profile = CombatProfiles2D.get_profile(role)
	s.hp = float(s.profile["max_hp"]); s.max_hp = s.hp
	s.ammo = int(s.profile["ammo"])
	s.anim_t = float(uid % 7) * 0.17
	return s

# ─────────────────────────── Player Commands & Preparation ───────────────────────────

func begin_battle() -> void:
	if mode != "prep": return
	mode = "battle"
	event_fired.emit("battle_start", map.tile_to_world(32, 20), "Roman convoy entering Eagles' Road!")

## Reposition a Lusitanian group instantly during PREP phase (validated onto passable ground).
func place_group_prep(g: Group2D, pos: Vector2) -> Dictionary:
	if mode != "prep" or g.side != "lus":
		return {"valid": false, "reason": "Only available during Preparation"}
	if pos.x < 170.0:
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
		event_fired.emit("order", anchor, "Move order issued")
	return {"ok": ok_n > 0, "accepted": ok_n, "reason": bad_reason}

func _activate_move(g: Group2D, dest: Vector2, path: PackedVector2Array, h: float, is_retreat: bool) -> void:
	g.leader_pos = g.centroid()
	g.destination = dest
	g.has_destination = true
	g.target_heading = h
	g.target_group = null
	g.target_cart = null
	g.set_path(path)
	g.phase = "retreat" if is_retreat else "move"

func cmd_hold(selected: Array) -> void:
	for g: Group2D in selected:
		if g.alive_count() == 0: continue
		g.order_queue.cancel_all()
		g.leader_pos = g.centroid()
		g.has_destination = false
		g.path = PackedVector2Array()
		g.target_group = null; g.target_cart = null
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
		g.target_cart = null
		g.has_destination = false
		g.phase = "attack"
		g.leader_pos = g.centroid()
		var p := nav.find_path(g.leader_pos, target_rom.centroid())
		if not p.is_empty(): g.set_path(p)
		_reveal(g)
	event_fired.emit("order", target_rom.centroid(), "Attacking " + target_rom.name)

func cmd_loot_cart(selected: Array, cart: SupplyCart) -> void:
	if cart == null or cart.escaped: return
	for g: Group2D in selected:
		if g.alive_count() == 0: continue
		var ord := g.order_queue.make_order(OrderQueue2D.OrderType.LOOT, cart.pos, NAN, true, cart.id, "Raid " + cart.name)
		g.order_queue.issue_immediate(ord)
		g.target_cart = cart
		g.target_group = null
		g.has_destination = true
		g.destination = cart.pos
		g.phase = "loot"
		g.leader_pos = g.centroid()
		var p := nav.find_path(g.leader_pos, cart.pos)
		if not p.is_empty(): g.set_path(p)
		_reveal(g)
	event_fired.emit("order", cart.pos, "Raiding " + cart.name)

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
		event_fired.emit("order", selected[0].centroid(), "Withdrawing to mountain refuge")

func _best_exit_for(from: Vector2, hint: Vector2) -> Dictionary:
	var best: Dictionary = map.exits[0]
	var bd := INF
	for ex: Dictionary in map.exits:
		var c: Vector2 = ex["center"]
		var d := c.distance_to(hint) if hint != Vector2.INF else from.distance_to(c)
		# Prefer exits with prepared withdrawalMark slightly
		if planner.withdrawal_speed_at(c) > 1.1:
			d *= 0.82
		if d < bd:
			bd = d; best = ex
	return best

## Springs the ambush! Reveals hidden Lusitanians with surprise shock against nearby unalerted Romans.
func spring_ambush() -> bool:
	if mode != "battle" or signal_used: return false
	signal_used = true
	var center := Vector2.ZERO
	var n := 0
	for g in lus_groups:
		if g.alive_count() == 0: continue
		center += g.centroid(); n += 1
		if g.phase == "hold":
			var foe := _nearest_roman_group(g.centroid())
			if foe != null:
				cmd_attack([g], foe, true)
	if n > 0: center /= float(n)
	for rg in rom_groups:
		if rg.alive_count() == 0: continue
		var d := rg.centroid().distance_to(center)
		if not rg.alerted and d < 320.0:
			_alert_roman(rg, center, true)
			rg.morale = maxf(0.0, rg.morale - 30.0)
			for s in rg.alive_members():
				s.disorder_t = maxf(s.disorder_t, AMBUSH_SHOCK_S)
	event_fired.emit("horn", center, "AMBUSH SIGNAL! Roman column thrown into disorder!")
	return true

# ─────────────────────────── Fixed-Step Simulation ───────────────────────────

func step(dt := FIXED_DT) -> void:
	if mode != "battle": return
	sim_time += dt
	tick_count += 1
	_ai_acc += dt
	if _ai_acc >= 0.25:
		_ai_acc = 0.0
		_ai_tick()

	_step_carts(dt)
	for g in lus_groups:
		_step_group(g, dt)
	for g in rom_groups:
		_step_group(g, dt)
	_step_soldiers(dt)
	_step_projectiles(dt)
	_step_looting_and_extraction(dt)
	_check_end()

func _reveal(g: Group2D) -> void:
	g.discovered = true
	g.hidden = false

func _update_concealment() -> void:
	for g in lus_groups:
		if g.alive_count() == 0:
			g.hidden = false
			continue
		var quiet := g.phase in ["hold", "move"] and not g.gait_run
		var cov := map.cover_at(g.centroid())
		var has_screen := planner.sight_factor_at(g.centroid()) < 0.8
		g.hidden = not g.discovered and quiet and (cov >= 0.55 or has_screen)

func _alert_roman(rg: Group2D, _at: Vector2, from_ambush: bool) -> void:
	if not rg.alerted:
		rg.alerted = true
		if not horn_blown:
			horn_blown = true
			event_fired.emit("horn", rg.centroid(), "Roman horn! The convoy sounds the alarm!" if not from_ambush else "Roman escorts scramble to defend the carts!")
		# Relay alert only to close convoy sections (isolated vanguard can be ambushed before rearguard reacts!)
		for other in rom_groups:
			if other != rg and not other.alerted and other.centroid().distance_to(rg.centroid()) < 115.0:
				other.alerted = true

func _ai_tick() -> void:
	_update_concealment()

	# 1. False Trail decoy check (lures Roman scouts & skirmish screen off the road!)
	for ft: Dictionary in planner.active_of_kind("falseTrail"):
		var fid := str(ft["id"])
		for rg in rom_groups:
			if not rg.is_scout or rg.routed or rg.alive_count() == 0 or rg.alerted: continue
			if rg.lure_t > 0.0 or planner.triggered.has(fid + "_" + str(rg.id)): continue
			if rg.centroid().distance_to(ft["pos"]) < 135.0:
				rg.lure_t = float(ft["effect"]["lure_s"])
				rg.lure_pos = ft["pos"]
				rg.phase = "lure"
				rg.set_path(nav.find_path(rg.centroid(), ft["pos"]))
				planner.triggered[fid + "_" + str(rg.id)] = true
				planner.mark_triggered(fid, "%s lured off-road by False Trail!" % rg.name)
				stats["traps_triggered"] += 1
				event_fired.emit("trap", ft["pos"], "%s lured by False Trail!" % rg.name)

	# 2. Roman perception (respects forest cover & G4 Ambush Screens)
	for rg in rom_groups:
		if rg.alive_count() == 0 or rg.routed: continue
		var base_sight := VELITE_SIGHT_BASE if rg.is_scout else ROMAN_SIGHT_BASE
		var rc := rg.centroid()
		for lg in lus_groups:
			if lg.alive_count() == 0: continue
			var lc := lg.centroid()
			var d := rc.distance_to(lc)
			var sight := base_sight
			if lg.hidden:
				sight *= 0.28 * planner.sight_factor_at(lc)
			if d <= sight:
				_reveal(lg)
				_alert_roman(rg, lc, false)

	# 3. Roman group decisions & morale
	for rg in rom_groups:
		var n := rg.alive_count()
		if n == 0 or rg.routed: continue
		var loss_frac := 1.0 - float(n) / maxf(rg.start_count, 1)
		if loss_frac >= 0.44 or rg.morale <= 18.0:
			_rout_roman(rg)
			continue
		if rg.phase == "lure":
			rg.lure_t -= 0.25
			if rg.lure_t <= 0.0 or rg.alerted:
				rg.phase = "march"
				rg.set_path(_road_path_from(_closest_road_dist(rg.centroid())))
			continue
		if not rg.alerted:
			continue
		# Alerted Romans: escorts guard their carts closely; maniples engage visible nearby Lusitanians
		var foe := _nearest_visible_lus(rg.centroid(), 165.0 if not rg.is_escort else 95.0)
		if rg.is_escort and rg.escort_cart != null and not rg.escort_cart.escaped:
			var raid_foe := _nearest_visible_lus(rg.escort_cart.pos, 78.0)
			if raid_foe != null:
				rg.phase = "attack"; rg.target_group = raid_foe; rg.formation = Formation2D.FormationType.LINE
			else:
				rg.phase = "march"
				rg.leader_pos = rg.escort_cart.pos - Vector2(cos(rg.escort_cart.heading), sin(rg.escort_cart.heading)) * 22.0
		elif foe != null:
			rg.phase = "attack"
			rg.target_group = foe
			rg.formation = Formation2D.FormationType.LINE
			if rg.path_i >= rg.path.size() or rg.centroid().distance_to(foe.centroid()) > 48.0:
				if nav.clear_line(rg.centroid(), foe.centroid()):
					rg.leader_pos = rg.centroid()
					rg.set_path(PackedVector2Array([foe.centroid()]))
				elif rg.path_i >= rg.path.size() or rg.path[rg.path.size() - 1].distance_to(foe.centroid()) > 32.0:
					var p := nav.find_path(rg.centroid(), foe.centroid())
					if not p.is_empty():
						rg.leader_pos = rg.centroid()
						rg.set_path(p)
		elif rg.phase == "attack":
			rg.phase = "march"
			rg.formation = Formation2D.FormationType.COLUMN
			rg.leader_pos = rg.centroid()
			rg.set_path(_road_path_from(_closest_road_dist(rg.centroid())))

	# 4. Update Lusitanian attack paths dynamically against moving Roman targets
	for lg in lus_groups:
		if lg.alive_count() == 0: continue
		if lg.phase == "attack" and lg.target_group != null:
			if lg.target_group.alive_count() == 0 or lg.target_group.routed:
				var nxt := _nearest_roman_group(lg.centroid(), 110.0)
				if nxt != null:
					lg.target_group = nxt
				else:
					lg.phase = "hold"; lg.leader_pos = lg.centroid()
					continue
			if nav.clear_line(lg.centroid(), lg.target_group.centroid()):
				lg.leader_pos = lg.centroid()
				lg.set_path(PackedVector2Array([lg.target_group.centroid()]))
			elif lg.path_i >= lg.path.size() or lg.path[lg.path.size() - 1].distance_to(lg.target_group.centroid()) > 28.0:
				var p := nav.find_path(lg.centroid(), lg.target_group.centroid())
				if not p.is_empty():
					lg.leader_pos = lg.centroid(); lg.set_path(p)
		elif lg.phase == "loot" and lg.target_cart != null:
			if lg.target_cart.escaped or lg.target_cart.bundles <= 0:
				lg.phase = "hold"; lg.leader_pos = lg.centroid(); lg.has_destination = false
			else:
				lg.destination = lg.target_cart.pos

func _rout_roman(rg: Group2D) -> void:
	rg.routed = true
	stats["rom_routed"] += rg.alive_count()
	var exit_pt := map.road_waypoints[0] if rg.centroid().x < EaglesRoadMap.W_PX * 0.45 else map.road_waypoints[map.road_waypoints.size() - 1]
	rg.leader_pos = rg.centroid()
	rg.set_path(nav.find_path(rg.leader_pos, exit_pt))
	rg.phase = "retreat"
	event_fired.emit("rout", rg.centroid(), "%s routed!" % rg.name)

func _step_carts(dt: float) -> void:
	for c in carts:
		if c.escaped: continue
		var obs := planner.obstruction_at(c.pos)
		if not obs.is_empty():
			var oid := str(obs["id"])
			if not planner.triggered.has(oid):
				planner.mark_triggered(oid, "%s halted by %s!" % [c.name, obs["name"]])
				stats["traps_triggered"] += 1
				event_fired.emit("trap", c.pos, "%s blocked by %s!" % [c.name, obs["name"]])
			var stall_s := float(obs["effect"]["stall_s"])
			var cleared := float(planner.triggered.get(oid + "_t", 0.0)) + dt
			planner.triggered[oid + "_t"] = cleared
			if cleared >= stall_s:
				planner.triggered[oid + "_cleared"] = 1.0
				event_fired.emit("info", c.pos, "Romans cleared " + str(obs["name"]))
			else:
				c.moving = false
				c.stalled_t = stall_s - cleared
				continue
		# Check if escort is engaged or raiders are beside oxen
		var blocked_by_raid := false
		for lg in lus_groups:
			for s in lg.alive_members():
				if s.pos.distance_to(c.pos) < 26.0:
					blocked_by_raid = true; break
		# Convoy spacing: never stack on top of a cart directly ahead on the road
		var blocked_by_ahead := false
		for other_c in carts:
			if other_c != c and not other_c.escaped and other_c.road_dist > c.road_dist and (other_c.road_dist - c.road_dist) < 48.0:
				blocked_by_ahead = true
				break
		var escort_fighting := c.escort != null and c.escort.alive_count() > 0 and c.escort.phase == "attack"
		c.moving = not blocked_by_raid and not escort_fighting and not c.halted_by_raid and not blocked_by_ahead
		if c.moving:
			var sp := 17.5 * map.speed_factor_at(c.pos)
			c.road_dist += sp * dt
			c.anim_t += dt * 3.0
			var sr := sample_road(c.road_dist)
			c.pos = sr["pos"]; c.heading = sr["heading"]
			if c.road_dist >= _road_len - 12.0:
				c.escaped = true
				stats["carts_escaped"] += 1
				event_fired.emit("warn", c.pos, "%s escaped East!" % c.name)

func _step_group(g: Group2D, dt: float) -> void:
	var al := g.alive_members()
	if al.is_empty(): return

	if g.phase in ["move", "retreat", "march", "lure"]:
		if g.path_i < g.path.size():
			var wait_k := 1.0
			var nearest := INF
			for s in al: nearest = minf(nearest, s.pos.distance_to(g.leader_pos))
			if nearest > 42.0: wait_k = 0.25
			elif nearest > 26.0: wait_k = 0.65
			var base_sp := float(al[0].profile["run"] if (g.phase == "retreat" or g.gait_run or bool(g.order_queue.current().get("run", false))) else al[0].profile["walk"])
			if g.side == "rom" and g.phase == "march":
				base_sp = 17.5
				var obs := planner.obstruction_at(g.leader_pos)
				if not obs.is_empty():
					base_sp *= float(obs["effect"]["speed_factor"])
			if g.side == "lus" and g.phase == "retreat":
				base_sp *= planner.withdrawal_speed_at(g.leader_pos)
			var sp := base_sp * map.speed_factor_at(g.leader_pos) * wait_k
			var tgt := g.path[g.path_i]
			var to := tgt - g.leader_pos
			var d := to.length()
			if d < 5.0:
				g.path_i += 1
				if g.path_i >= g.path.size():
					g.leader_pos = tgt
					if g.phase == "move":
						g.phase = "reorg"; g.reorg_t = 0.0
					elif g.phase == "march" and g.side == "rom" and g.leader_pos.x > EaglesRoadMap.W_PX - 36.0:
						for s in al: s.extracted = true
					elif g.phase == "retreat" and g.side == "rom":
						for s in al: s.extracted = true
			else:
				g.leader_pos += (to / d) * minf(sp * dt, d)
				g.record_crumb(g.leader_pos)
				g.heading = lerp_angle(g.heading, atan2(to.y, to.x), 1.0 - exp(-dt * 5.0))
		g.corridor_w = nav.corridor_width_at(g.leader_pos, g.heading)
		_assign_slots(g, al)
	elif g.phase == "reorg":
		g.reorg_t += dt
		g.corridor_w = nav.corridor_width_at(g.leader_pos, g.target_heading)
		g.heading = lerp_angle(g.heading, g.target_heading, 1.0 - exp(-dt * 6.0))
		_assign_slots(g, al)
		var max_err := 0.0
		var slots := Formation2D.compute_slots(al.size(), g.leader_pos, g.target_heading, g.formation, g.corridor_w, nav)
		for k in al.size():
			max_err = maxf(max_err, al[k].pos.distance_to(slots[k]))
		if (max_err < 7.5 and absf(angle_difference(g.heading, g.target_heading)) < 0.2) or g.reorg_t >= 4.0:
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
	elif g.phase == "hold":
		g.corridor_w = nav.corridor_width_at(g.leader_pos, g.heading)
		g.heading = lerp_angle(g.heading, g.target_heading, 1.0 - exp(-dt * 4.5))
		_assign_slots(g, al)
	elif g.phase == "loot" and g.target_cart != null:
		for k in al.size():
			var s := al[k]
			var ring_pt := g.target_cart.pos + Vector2.from_angle(float(k) * TAU / 5.0) * 14.0
			s.goal = nav.project_passable(ring_pt, g.target_cart.pos)
			s.has_goal = true
			s.running = true
	elif g.phase == "attack":
		_assign_combat_goals(g, al)

func _assign_slots(g: Group2D, al: Array[Soldier]) -> void:
	var use_trail := g.phase in ["move", "retreat", "march"] and g.corridor_w < 24.0
	var slots := Formation2D.compute_slots(al.size(), g.leader_pos, g.heading, g.formation, g.corridor_w, nav)
	var is_run := g.phase == "retreat" or g.gait_run or bool(g.order_queue.current().get("run", false))
	for k in al.size():
		var s := al[k]
		if use_trail and k > 0:
			s.goal = nav.project_passable(g.crumb_behind(k), g.leader_pos)
		else:
			s.goal = slots[k]
		s.has_goal = true
		s.running = is_run

func _assign_combat_goals(g: Group2D, al: Array[Soldier]) -> void:
	for s in al:
		var foe := _nearest_enemy_soldier(s, 90.0 if g.target_group == null else 180.0, g.target_group)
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
			elif d < 32.0 and s.role == "fundeiro":
				# Skirmishers step back slightly if swordsmen close in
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
				s.running = d > 36.0 or g.gait_run
			else:
				s.has_goal = false

func _step_soldiers(dt: float) -> void:
	var viriato_pos := Vector2.INF
	for s in units:
		if s.role == "viriato" and s.alive and not s.extracted:
			viriato_pos = s.pos
			break

	for i in units.size():
		var s := units[i]
		if not s.alive or s.extracted: continue
		s.cooldown = maxf(0.0, s.cooldown - dt)
		s.atk_anim_t = maxf(0.0, s.atk_anim_t - dt)
		s.hit_flash_t = maxf(0.0, s.hit_flash_t - dt)
		s.disorder_t = maxf(0.0, s.disorder_t - dt)

		# Opportunistic self-defense / ranged fire when holding or moving near enemies (if not hidden)
		if s.group.phase != "attack" and s.group.phase != "retreat" and not s.group.hidden:
			var check_r := float(s.profile["range_px"]) if (bool(s.profile["ranged"]) and s.ammo > 0) else 22.0
			if s.role == "fundeiro":
				check_r *= float(planner.sling_bonus_at(s.pos)["range"])
				if map.elevation_at(s.pos) >= 2: check_r *= 1.15
			var near := _nearest_enemy_soldier(s, check_r, null)
			if near != null:
				s.target = near
				_try_combat_action(s, near, viriato_pos)
		elif s.group.phase == "attack" and s.target != null and s.target.alive and not s.target.extracted:
			_try_combat_action(s, s.target, viriato_pos)

		# Locomotion (cached detour pathfinding so 75 soldiers never spam A* at 60Hz!)
		s.detour_cd = maxf(0.0, s.detour_cd - dt)
		var desired_v := Vector2.ZERO
		if s.has_goal and s.disorder_t <= 0.0:
			var sg := s.goal
			if s.pos.distance_to(sg) > 22.0 and not nav.clear_line(s.pos, sg):
				if s.detour_cd <= 0.0 or s.detour_pt == Vector2.INF or s.pos.distance_to(s.detour_pt) < 8.0:
					s.detour_cd = 0.45
					var det := nav.find_path(s.pos, sg)
					s.detour_pt = det[0] if not det.is_empty() else sg
				sg = s.detour_pt
			else:
				s.detour_pt = Vector2.INF
			var d := sg - s.pos
			var dist := d.length()
			if dist > 2.2:
				var max_sp := float(s.profile["run"] if s.running else s.profile["walk"])
				if s.side == "lus" and s.group.phase == "retreat":
					max_sp *= planner.withdrawal_speed_at(s.pos)
				if s.carrying:
					max_sp *= 0.84
				max_sp *= map.speed_factor_at(s.pos)
				if not s.running and dist > 18.0:
					max_sp *= 1.25
				desired_v = (d / dist) * minf(max_sp, dist / maxf(dt, 0.001))

		desired_v += Formation2D.separation_force(s.pos, s.goal if s.has_goal else s.pos, s.side, units, i) * 1.4
		s.vel = s.vel.lerp(desired_v, 1.0 - exp(-dt * 12.0))
		var np := s.pos + s.vel * dt
		if not map.passable(np):
			if map.passable(Vector2(np.x, s.pos.y)): np = Vector2(np.x, s.pos.y)
			elif map.passable(Vector2(s.pos.x, np.y)): np = Vector2(s.pos.x, np.y)
			else: np = s.pos
		var moved := (np - s.pos).length()
		s.pos = np
		if moved > 0.12:
			s.anim_t += dt * (8.5 if s.running else 5.5)
			s.heading = lerp_angle(s.heading, atan2(s.vel.y, s.vel.x), 1.0 - exp(-dt * 10.0))
			s.facing_left = cos(s.heading) < 0.0
		elif s.target != null and s.target.alive:
			var tv := s.target.pos - s.pos
			s.heading = lerp_angle(s.heading, atan2(tv.y, tv.x), 1.0 - exp(-dt * 10.0))
			s.facing_left = tv.x < 0.0
		elif s.group.phase == "hold":
			s.heading = lerp_angle(s.heading, s.group.heading, 1.0 - exp(-dt * 8.0))
			s.facing_left = cos(s.heading) < 0.0

func _try_combat_action(a: Soldier, t: Soldier, viriato_pos: Vector2) -> void:
	if a.cooldown > 0.0 or a.disorder_t > 0.0 or not t.alive or t.extracted:
		return
	var d := a.pos.distance_to(t.pos)
	var is_ranged := bool(a.profile["ranged"]) and a.ammo > 0
	if is_ranged:
		var rng_px := float(a.profile["range_px"])
		var sb := planner.sling_bonus_at(a.pos) if a.side == "lus" else {"active": false, "volley": 1.0, "range": 1.0}
		rng_px *= float(sb["range"])
		var elev_diff := map.elevation_at(a.pos) - map.elevation_at(t.pos)
		if elev_diff > 0: rng_px *= 1.18
		if d <= rng_px and d >= 22.0:
			a.ammo -= 1
			a.cooldown = float(a.profile["proj_cd"]) * rng.randf_range(0.88, 1.12)
			a.atk_anim_t = 0.28
			var dmg := float(a.profile["proj_dmg"]) * float(sb["volley"]) * (1.25 if elev_diff > 0 else 1.0)
			var p := Projectile.new()
			p.from = a.pos + Vector2(0, -10)
			p.to = t.pos + Vector2(rng.randf_range(-5.0, 5.0), rng.randf_range(-5.0, 5.0))
			p.pos = p.from
			p.dur = clampf(d / float(a.profile["proj_speed"]), 0.22, 1.15)
			p.side = a.side
			p.kind = "sling" if a.role == "fundeiro" else "javelin"
			p.dmg = dmg
			p.target = t
			projectiles.append(p)
			if a.side == "lus": _reveal(a.group)
			event_fired.emit("sling", a.pos, "")
		return

	# Melee strike (CP5.1 directional shield + flank/rear + surprise + elevation + Viriato aura)
	var reach := float(a.profile["reach"])
	if d > reach + 3.0: return
	a.cooldown = float(a.profile["cooldown"]) * rng.randf_range(0.88, 1.14)
	a.atk_anim_t = 0.26
	var raw := rng.randf_range(float(a.profile["melee_min"]), float(a.profile["melee_max"]))
	var to_att := (a.pos - t.pos).normalized()
	var t_fwd := Vector2(cos(t.heading), sin(t.heading))
	var dot := t_fwd.dot(to_att)
	if dot < -0.25:
		raw *= float(a.profile["flank_bonus"]) * 1.15   # rear ambush!
	elif dot < 0.35:
		raw *= float(a.profile["flank_bonus"])          # flank!
	elif bool(t.profile["has_shield"]) and t.disorder_t <= 0.0:
		raw *= float(t.profile["shield_front_mult"])    # frontal shield block!
	if t.disorder_t > 0.0:
		raw *= 1.48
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
			t.disorder_t = maxf(t.disorder_t, 2.2)
	_apply_damage(t, raw)
	event_fired.emit("clash", (a.pos + t.pos) * 0.5, "")

func _apply_damage(t: Soldier, dmg: float) -> void:
	if not t.alive or t.extracted: return
	t.hp -= dmg
	t.hit_flash_t = 0.16
	t.group.morale = maxf(0.0, t.group.morale - dmg * 0.08)
	if t.hp <= 0.0:
		t.alive = false
		t.group.morale = maxf(0.0, t.group.morale - 9.0)
		if t.carrying:
			t.carrying = false
			dropped_bundles.append(t.pos)
		if t.side == "lus":
			stats["lus_dead"] += 1
			if t.role == "viriato":
				stats["viriato_alive"] = false
				event_fired.emit("warn", t.pos, "Viriato has fallen!")
		else:
			stats["rom_dead"] += 1

func _step_projectiles(dt: float) -> void:
	for p in projectiles:
		if p.done: continue
		p.t += dt
		var u := clampf(p.t / maxf(p.dur, 0.01), 0.0, 1.0)
		p.pos = p.from.lerp(p.to, u) + Vector2(0, -sin(u * PI) * 26.0)
		if u >= 1.0:
			p.done = true
			if p.target != null and p.target.alive and not p.target.extracted and p.target.pos.distance_to(p.to) < 22.0:
				var dmg := p.dmg
				if bool(p.target.profile["has_shield"]) and p.target.disorder_t <= 0.0 and rng.randf() < 0.45:
					dmg *= 0.55
				_apply_damage(p.target, dmg)
				if p.target.side == "rom" and not p.target.group.alerted:
					_alert_roman(p.target.group, p.from, true)
	var alive_proj: Array[Projectile] = []
	for p in projectiles:
		if not p.done:
			alive_proj.append(p)
	projectiles = alive_proj

func _step_looting_and_extraction(dt: float) -> void:
	# 1. Raiding carts for provisions
	for g in lus_groups:
		if g.alive_count() == 0: continue
		var target_c: SupplyCart = g.target_cart
		if target_c == null:
			# Also allow looting automatically when standing close to a stopped unguarded cart
			for c in carts:
				if not c.escaped and c.bundles > 0 and g.centroid().distance_to(c.pos) < 28.0:
					target_c = c; break
		if target_c != null and not target_c.escaped and target_c.bundles > 0:
			var free_man: Soldier = null
			for s in g.alive_members():
				if not s.carrying and s.pos.distance_to(target_c.pos) < 28.0:
					free_man = s; break
			if free_man != null:
				target_c.halted_by_raid = true
				var guards := _romans_near(target_c.pos, CART_GUARD_RADIUS)
				if guards < 2:
					g.loot_progress += dt
					if g.loot_progress >= CART_LOOT_TIME:
						g.loot_progress = 0.0
						target_c.bundles -= 1
						free_man.carrying = true
						event_fired.emit("loot", target_c.pos, "+1 Provision captured from %s!" % target_c.name)

	# 2. Pick up dropped bundles on the ground
	for bi in range(dropped_bundles.size() - 1, -1, -1):
		var bp := dropped_bundles[bi]
		for g in lus_groups:
			var picked := false
			for s in g.alive_members():
				if not s.carrying and s.pos.distance_to(bp) < 16.0:
					s.carrying = true
					dropped_bundles.remove_at(bi)
					event_fired.emit("loot", bp, "Recovered dropped provisions!")
					picked = true; break
			if picked: break

	# 3. Extraction at North Mountain Refuge or South Gorge Trail
	for g in lus_groups:
		if g.phase != "retreat": continue
		for s in g.alive_members():
			for ex: Dictionary in map.exits:
				var r: Rect2 = ex["rect"]
				if r.has_point(s.pos):
					s.extracted = true
					stats["lus_extracted"] += 1
					if s.carrying:
						stats["supplies_secured"] += 1
						event_fired.emit("loot", s.pos, "Provisions secured at %s!" % ex["name"])
					break

func _check_end() -> void:
	var lus_field := 0
	for g in lus_groups: lus_field += g.alive_count()
	var carts_active := 0
	var bundles_on_carts := 0
	for c in carts:
		if not c.escaped:
			carts_active += 1
			bundles_on_carts += c.bundles
	var carrying_any := 0
	for g in lus_groups: carrying_any += g.carrying_count()

	var timed_out := sim_time >= 240.0
	var all_carts_gone := carts_active == 0 and carrying_any == 0 and dropped_bundles.is_empty()
	if lus_field == 0 or all_carts_gone or timed_out:
		_finish_battle()

func finish_raid_early() -> void:
	if mode != "battle": return
	_finish_battle()

func _finish_battle() -> void:
	mode = "ended"
	stats["duration_s"] = snappedf(sim_time, 0.1)
	var sup := int(stats["supplies_secured"])
	var ext := int(stats["lus_extracted"])
	var dead := int(stats["lus_dead"])
	var vir_ok := bool(stats["viriato_alive"])
	if sup >= 4 and vir_ok:
		stats["verdict"] = "DECISIVE GUERRILLA VICTORY"
		stats["consequence"] = "The convoy is gutted. %d provision loads reach the hillforts — winter rations secured and Rome's supply line is broken." % sup
	elif sup >= 2:
		stats["verdict"] = "VICTORY ON EAGLES' ROAD"
		stats["consequence"] = "%d provision loads secured with %d warriors returning to the Serra. Rome's march slows." % [sup, ext]
	elif sup == 1:
		stats["verdict"] = "PARTIAL RAID"
		stats["consequence"] = "Only 1 load of grain brought back (%d fallen). Enough to survive the week, not enough to rally new clans." % dead
	elif ext >= 12 and dead < 10:
		stats["verdict"] = "TACTICAL WITHDRAWAL"
		stats["consequence"] = "The band escaped empty-handed, but %d seasoned fighters live to ambush again." % ext
	else:
		stats["verdict"] = "DEFEAT"
		stats["consequence"] = "The convoy pushed through Eagles' Road with %d Lusitanian losses. The hillforts face hunger." % dead
	battle_ended.emit(stats.duplicate(true))

# ─────────────────────────── Queries ───────────────────────────

func _romans_near(p: Vector2, r: float) -> int:
	var n := 0
	for rg in rom_groups:
		for s in rg.alive_members():
			if s.pos.distance_to(p) <= r: n += 1
	return n

func _nearest_roman_group(p: Vector2, max_d := INF) -> Group2D:
	var best: Group2D = null
	var bd := max_d
	for rg in rom_groups:
		if rg.alive_count() == 0 or rg.routed: continue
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
	var best: Soldier = null
	var bd := max_d
	var list := rom_groups if a.side == "lus" else lus_groups
	for g in list:
		if a.side == "rom" and g.hidden: continue
		for o in g.alive_members():
			var d := a.pos.distance_to(o.pos)
			if prefer_group != null and g == prefer_group:
				d *= 0.65
			if d < bd:
				bd = d; best = o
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
	if c.bundles <= 0: return "Empty"
	if c.stalled_t > 0.1: return "%d/3 · Blocked (%.0fs)" % [c.bundles, c.stalled_t]
	var g := _romans_near(c.pos, CART_GUARD_RADIUS)
	if g >= 2: return "%d/3 · Guarded (%d)" % [c.bundles, g]
	return "%d/3 · Free to raid!" % c.bundles
