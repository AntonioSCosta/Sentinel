class_name HybridSim
extends RefCounted
## SENTINEL — Hybrid Action & Tactical Combat Simulation.
## Intimate, readable skirmish: Viriato + 12 Lusitanians (3 squads of 4) vs 20 Romans (4 groups + 1 supply cart).
## Supports identical play in Mode A (Pure Tactical Command) and Mode B (Direct Control of Viriato + Tactical).
## Key design pillars:
##   - Fluid direct hero combat: WASD, Sprint/Dodge, Falcata 3-hit combo, Spear thrust, Caetra Block + Perfect Parry,
##     aimed Javelins, and battlefield interactions (log ambush trap, javelin refills, signal fire, supply cart).
##   - Anti-blob soldier behavior: generous 32px-scale personal space, hard positional depenetration,
##     1-on-1 duel load-balancing (natural front lines!), and readable 0.28s attack wind-ups.

signal sfx_requested(kind: String, pos: Vector2)
signal fx_requested(ev: Dictionary)
signal battle_ended(result: Dictionary)
signal order_feedback(pos: Vector2, kind: String)

const FIXED_DT := 1.0 / 60.0
const PERSONAL_R_FRIEND := 23.0
const PERSONAL_R_ENEMY := 25.0
const HARD_MIN_DIST := 17.5
const WINDUP_S := 0.28           # Readable telegraph before AI strikes land (enables Perfect Parry!)
const PARRY_WINDOW_S := 0.24     # Timed RMB block window for Perfect Parry!

enum WeaponKind {
	FALCATA,
	SPEAR,
}

enum ControlMode {
	MODE_A_TACTICAL,
	MODE_B_HYBRID,
}

class Fighter extends RefCounted:
	var id := 0
	var side := "lus"            # lus | rom
	var role := "espadeiro"      # viriato | espadeiro | lanceiro | fundeiro | legionario | velite
	var is_hero := false
	var is_officer := false
	var group: Squad = null
	var slot_idx := 0

	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var goal := Vector2.ZERO
	var has_goal := false
	var heading := 0.0
	var aim_dir := Vector2.RIGHT
	var facing_left := false

	var hp := 100.0
	var max_hp := 100.0
	var stamina := 100.0
	var alive := true
	var extracted := false
	var wounded := false
	var morale := 100.0

	# Combat animation & telegraph state
	var weapon := WeaponKind.FALCATA
	var combo_step := 0          # 0, 1, 2 for Viriato's 3-hit Falcata cadence
	var combo_reset_t := 0.0
	var windup_t := 0.0          # > 0: raising weapon (telegraph!)
	var windup_target: Fighter = null
	var windup_dir := Vector2.RIGHT
	var windup_weapon := WeaponKind.FALCATA
	var windup_heavy := false
	var strike_anim_t := 0.0     # > 0: blade extended
	var cooldown_t := 0.0
	var blocking := false
	var block_hold_t := 0.0      # Used to detect timed Perfect Parry (< PARRY_WINDOW_S)
	var dodge_t := 0.0
	var dodge_cd := 0.0
	var dodge_dir := Vector2.ZERO
	var hit_flash_t := 0.0
	var stagger_t := 0.0
	var lunge_off := Vector2.ZERO
	var knock_off := Vector2.ZERO
	var anim_t := 0.0
	var running := false
	var ammo := 0
	var kills := 0
	var foot_dust_t := 0.0

	# 1-on-1 duel bookkeeping (anti-dogpile!)
	var target: Fighter = null
	var attackers_count := 0
	var strafe_sign := 1.0
	var detour_pt := Vector2.INF
	var detour_cd := 0.0

class Squad extends RefCounted:
	var id := 0
	var key := 0                 # 1..3 for Lusitanian squads (0 for Viriato solo in Mode A)
	var name := ""
	var side := "lus"
	var role := "espadeiro"
	var members: Array[Fighter] = []
	var selected := false
	var formation := Formation2D.FormationType.LINE
	var order := "defend"        # follow | defend | move | attack | retreat | patrol
	var anchor := Vector2.ZERO
	var goal_anchor := Vector2.ZERO
	var heading := 0.0
	var target_heading := 0.0
	var path := PackedVector2Array()
	var path_i := 0
	var target_squad: Squad = null
	var morale := 100.0
	var routed := false
	var alerted := false
	var order_pulse_t := 0.0

	func alive_members() -> Array[Fighter]:
		var out: Array[Fighter] = []
		for m in members:
			if m.alive and not m.extracted:
				out.append(m)
		return out

	func alive_count() -> int:
		var n := 0
		for m in members:
			if m.alive and not m.extracted: n += 1
		return n

	func centroid() -> Vector2:
		var sx := 0.0; var sy := 0.0; var n := 0
		for m in members:
			if m.alive and not m.extracted:
				sx += m.pos.x; sy += m.pos.y; n += 1
		return Vector2(sx / float(n), sy / float(n)) if n > 0 else anchor

class Cart extends RefCounted:
	var pos := Vector2.ZERO
	var heading := 0.0
	var road_dist := 0.0
	var bundles := 3
	var moving := true
	var captured := false
	var escaped := false
	var stalled_t := 0.0
	var anim_t := 0.0

class WorldObject extends RefCounted:
	var id := ""
	var kind := ""               # log_trap | javelins | brazier | cart_loot
	var label := ""
	var pos := Vector2.ZERO
	var radius := 44.0
	var used := false
	var active_t := 0.0

class Projectile extends RefCounted:
	var from := Vector2.ZERO
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var side := "lus"
	var kind := "javelin"        # javelin | sling
	var dmg := 48.0
	var t := 0.0
	var max_t := 0.85
	var arc_h := 16.0
	var attacker: Fighter = null
	var done := false

var map: EaglesRoadMap
var nav: Nav2D
var rng := RandomNumberGenerator.new()
var seed_v := 147

var control_mode := ControlMode.MODE_B_HYBRID
var ended := false
var sim_time := 0.0
var tick_count := 0

var hero: Fighter = null
var hero_squad: Squad = null
var lus_squads: Array[Squad] = []    # 3 squads of 4 (12 Lusitanians)
var rom_squads: Array[Squad] = []    # 4 squads of 5 (20 Romans)
var fighters: Array[Fighter] = []    # All 33 fighters (Viriato + 12 + 20)
var cart: Cart = null
var objects: Array[WorldObject] = []
var projectiles: Array[Projectile] = []

var stats := {}
var _ai_acc := 0.0
var _road_len := 0.0
var _road_cum := PackedFloat32Array()

# Live direct-control inputs written by HybridMain each frame
var input_move := Vector2.ZERO
var input_aim_world := Vector2.ZERO
var input_sprint := false
var input_block := false
var _buf_attack_t := 0.0
var _buf_throw_t := 0.0
var _buf_dodge_t := 0.0
var _want_interact := false

func _init(p_map: EaglesRoadMap, p_nav: Nav2D) -> void:
	map = p_map
	nav = p_nav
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
	for f in fighters:
		f.group = null
		f.target = null
		f.windup_target = null
	for sq in lus_squads:
		sq.members.clear()
		sq.target_squad = null
	for sq in rom_squads:
		sq.members.clear()
		sq.target_squad = null
	if hero_squad != null:
		hero_squad.members.clear()
		hero_squad.target_squad = null
	for p in projectiles:
		p.attacker = null
	hero = null
	hero_squad = null
	lus_squads.clear()
	rom_squads.clear()
	fighters.clear()
	objects.clear()
	projectiles.clear()
	cart = null

func start_skirmish(p_mode: int, p_seed := 147) -> void:
	dispose()
	control_mode = p_mode
	seed_v = p_seed
	rng.seed = p_seed
	ended = false
	sim_time = 0.0
	tick_count = 0
	_ai_acc = 0.0
	_buf_attack_t = 0.0
	_buf_throw_t = 0.0
	_buf_dodge_t = 0.0
	_want_interact = false

	stats = {
		"mode": "Mode A — Tactical" if p_mode == ControlMode.MODE_A_TACTICAL else "Mode B — Direct + Tactical",
		"lus_alive": 13,
		"lus_dead": 0,
		"rom_alive": 20,
		"rom_dead": 0,
		"rom_routed": 0,
		"hero_kills": 0,
		"hero_parries": 0,
		"hero_throws_hit": 0,
		"cart_captured": false,
		"trap_sprung": false,
		"brazier_lit": false,
		"verdict": "",
		"duration_s": 0.0,
	}

	_spawn_hero_and_warband()
	_spawn_romans_and_cart()
	_spawn_interactive_objects()

func set_control_mode(p_mode: int) -> void:
	control_mode = p_mode
	stats["mode"] = "Mode A — Tactical" if p_mode == ControlMode.MODE_A_TACTICAL else "Mode B — Direct + Tactical"
	if hero != null and hero.alive:
		hero.blocking = false
		hero.vel = Vector2.ZERO
		if p_mode == ControlMode.MODE_A_TACTICAL:
			hero_squad.anchor = hero.pos
			hero_squad.order = "defend"

func _spawn_hero_and_warband() -> void:
	# Viriato starts on the sheltered northern edge of the gorge road, ready to strike or command
	hero_squad = Squad.new()
	hero_squad.id = 0; hero_squad.key = 0; hero_squad.name = "Viriato"; hero_squad.side = "lus"; hero_squad.role = "viriato"
	hero_squad.anchor = nav.project_passable(map.tile_to_world(20, 17), map.tile_to_world(20, 17))
	hero_squad.goal_anchor = hero_squad.anchor
	hero_squad.heading = 0.35; hero_squad.target_heading = 0.35

	hero = _make_fighter(1, "lus", "viriato", true, false, hero_squad, 0, hero_squad.anchor, 0.35)
	hero.max_hp = 165.0; hero.hp = 165.0
	hero.weapon = WeaponKind.FALCATA
	hero.ammo = 5
	hero_squad.members.append(hero)
	fighters.append(hero)

	# 12 Lusitanian warriors in 3 crisp, readable squads of 4
	var defs := [
		{"id": 1, "key": 1, "name": "Blades", "role": "espadeiro", "pos": map.tile_to_world(19, 15), "h": 0.45, "form": Formation2D.FormationType.WEDGE},
		{"id": 2, "key": 2, "name": "Spears", "role": "lanceiro", "pos": map.tile_to_world(24, 24), "h": -0.45, "form": Formation2D.FormationType.LINE},
		{"id": 3, "key": 3, "name": "Slingers", "role": "fundeiro", "pos": map.tile_to_world(22, 7), "h": PI * 0.5, "form": Formation2D.FormationType.COLUMN},
	]
	var uid := 2
	for d: Dictionary in defs:
		var sq := Squad.new()
		sq.id = int(d["id"]); sq.key = int(d["key"]); sq.name = str(d["name"]); sq.side = "lus"; sq.role = str(d["role"])
		sq.anchor = nav.project_passable(d["pos"], d["pos"])
		sq.goal_anchor = sq.anchor
		sq.heading = float(d["h"]); sq.target_heading = sq.heading
		sq.formation = int(d["form"])
		sq.order = "defend"
		sq.selected = (sq.key == 1)
		var slots := _compute_spaced_slots(4, sq.anchor, sq.heading, sq.formation)
		for i in 4:
			var f := _make_fighter(uid, "lus", sq.role, false, false, sq, i, slots[i], sq.heading)
			sq.members.append(f)
			fighters.append(f)
			uid += 1
		lus_squads.append(sq)

func _spawn_romans_and_cart() -> void:
	# 1 Ox-drawn Roman Supply Cart approaching the gorge & ford
	cart = Cart.new()
	cart.road_dist = 475.0
	var csr := sample_road(cart.road_dist)
	cart.pos = csr["pos"]; cart.heading = float(csr["heading"])

	# 20 Romans in 4 clean tactical squads of 5 across sunlit road, east ford bank, bridge & cart escort
	var rdefs := [
		{"id": 101, "name": "Road Velites", "role": "velite", "pos": map.tile_to_world(28, 19), "h": PI, "officer": false, "order": "patrol"},
		{"id": 102, "name": "Ford Guard", "role": "legionario", "pos": map.tile_to_world(39, 20), "h": PI, "officer": false, "order": "defend"},
		{"id": 103, "name": "Bridge Watch", "role": "legionario", "pos": map.tile_to_world(40, 29), "h": -PI * 0.75, "officer": false, "order": "defend"},
		{"id": 104, "name": "Centurion Guard", "role": "legionario", "pos": map.tile_to_world(31, 19), "h": PI, "officer": true, "order": "patrol"},
	]
	var uid := 100
	for d: Dictionary in rdefs:
		var sq := Squad.new()
		sq.id = int(d["id"]); sq.name = str(d["name"]); sq.side = "rom"; sq.role = str(d["role"])
		sq.anchor = nav.project_passable(d["pos"], d["pos"])
		sq.goal_anchor = sq.anchor
		sq.heading = float(d["h"]); sq.target_heading = sq.heading
		sq.formation = Formation2D.FormationType.LINE
		sq.order = str(d["order"])
		var slots := _compute_spaced_slots(5, sq.anchor, sq.heading, sq.formation)
		for i in 5:
			var is_off := bool(d["officer"]) and i == 0
			var f := _make_fighter(uid, "rom", sq.role, false, is_off, sq, i, slots[i], sq.heading)
			if is_off:
				f.max_hp = 148.0; f.hp = 148.0
			sq.members.append(f)
			fighters.append(f)
			uid += 1
		rom_squads.append(sq)

func _spawn_interactive_objects() -> void:
	var ry26 := int(round(map.road_y_at_tile(26)))
	var objs := [
		{"id": "log_trap", "kind": "log_trap", "label": "Release Timber Trap", "pos": map.tile_to_world(26, ry26 - 2), "r": 46.0},
		{"id": "javelins_west", "kind": "javelins", "label": "Refill Javelins (+4)", "pos": map.tile_to_world(21, 15), "r": 38.0},
		{"id": "brazier_ridge", "kind": "brazier", "label": "Light War Brazier (Rally)", "pos": map.tile_to_world(25, 8), "r": 44.0},
		{"id": "javelins_south", "kind": "javelins", "label": "Refill Javelins (+4)", "pos": map.tile_to_world(26, 26), "r": 38.0},
	]
	for od: Dictionary in objs:
		var o := WorldObject.new()
		o.id = str(od["id"]); o.kind = str(od["kind"]); o.label = str(od["label"])
		o.pos = od["pos"]; o.radius = float(od["r"])
		objects.append(o)

func _make_fighter(uid: int, side: String, role: String, is_h: bool, is_off: bool, sq: Squad, sidx: int, pos: Vector2, h: float) -> Fighter:
	var f := Fighter.new()
	f.id = uid; f.side = side; f.role = role; f.is_hero = is_h; f.is_officer = is_off
	f.group = sq; f.slot_idx = sidx
	f.pos = pos; f.heading = h; f.aim_dir = Vector2(cos(h), sin(h)); f.facing_left = cos(h) < 0.0
	f.strafe_sign = 1.0 if (uid % 2 == 0) else -1.0
	match role:
		"viriato":
			f.max_hp = 165.0; f.weapon = WeaponKind.FALCATA; f.ammo = 5
		"espadeiro":
			f.max_hp = 105.0; f.weapon = WeaponKind.FALCATA
		"lanceiro":
			f.max_hp = 115.0; f.weapon = WeaponKind.SPEAR
		"fundeiro":
			f.max_hp = 78.0; f.ammo = 20
		"legionario":
			f.max_hp = 108.0; f.weapon = WeaponKind.FALCATA
		"velite":
			f.max_hp = 74.0; f.ammo = 4; f.weapon = WeaponKind.SPEAR
	f.hp = f.max_hp
	f.anim_t = float(uid % 7) * 0.25
	return f

# ─────────────────────────── Direct Hero Actions (Mode B) ───────────────────────────

func queue_hero_attack() -> void:
	_buf_attack_t = 0.16

func queue_hero_throw() -> void:
	_buf_throw_t = 0.16

func queue_hero_dodge() -> void:
	_buf_dodge_t = 0.16

func queue_hero_interact() -> void:
	_want_interact = true

func toggle_hero_weapon() -> int:
	if hero == null or not hero.alive: return WeaponKind.FALCATA
	hero.weapon = WeaponKind.SPEAR if hero.weapon == WeaponKind.FALCATA else WeaponKind.FALCATA
	hero.combo_step = 0
	sfx_requested.emit("order", hero.pos)
	return hero.weapon

## Returns nearest interactable object (or supply cart) within reach of Viriato, or null.
func nearest_interactable_for_hero() -> Dictionary:
	if hero == null or not hero.alive: return {}
	for o in objects:
		if not o.used and hero.pos.distance_to(o.pos) <= o.radius:
			return {"kind": o.kind, "label": o.label, "pos": o.pos, "obj": o}
	if cart != null and not cart.captured and not cart.escaped and hero.pos.distance_to(cart.pos) <= 44.0:
		if _count_side_near(cart.pos, 52.0, "rom") < 2:
			return {"kind": "cart", "label": "Seize Supply Cart", "pos": cart.pos, "obj": null}
	return {}

# ─────────────────────────── Tactical Commands (Both Modes A & B!) ───────────────────────────

func selected_squads() -> Array[Squad]:
	var out: Array[Squad] = []
	if control_mode == ControlMode.MODE_A_TACTICAL and hero_squad != null and hero_squad.selected and hero_squad.alive_count() > 0:
		out.append(hero_squad)
	for sq in lus_squads:
		if sq.selected and sq.alive_count() > 0:
			out.append(sq)
	return out

func select_squad_key(k: int, additive: bool) -> void:
	if not additive:
		for sq in lus_squads: sq.selected = false
		if hero_squad != null: hero_squad.selected = false
	if k == 4:
		for sq in lus_squads:
			if sq.alive_count() > 0: sq.selected = true
		if control_mode == ControlMode.MODE_A_TACTICAL and hero_squad != null and hero_squad.alive_count() > 0:
			hero_squad.selected = true
		return
	if k == 0 and control_mode == ControlMode.MODE_A_TACTICAL and hero_squad != null:
		hero_squad.selected = not hero_squad.selected if additive else true
		return
	for sq in lus_squads:
		if sq.key == k:
			sq.selected = not sq.selected if additive else true
			return

func cmd_follow_hero(squads: Array) -> void:
	if hero == null or not hero.alive: return
	for sq: Squad in squads:
		if sq == hero_squad or sq.alive_count() == 0: continue
		sq.order = "follow"
		sq.target_squad = null
		sq.order_pulse_t = 0.65
	if not squads.is_empty():
		sfx_requested.emit("order", hero.pos)
		order_feedback.emit(hero.pos, "follow")

func cmd_move_or_defend(squads: Array, dest: Vector2, heading := NAN, is_defend := true) -> bool:
	if squads.is_empty(): return false
	var h := heading
	if is_nan(h):
		var c := Vector2.ZERO
		for sq: Squad in squads: c += sq.centroid()
		c /= float(squads.size())
		var dv := dest - c
		h = atan2(dv.y, dv.x) if dv.length() > 6.0 else squads[0].heading
	var right := Vector2(-sin(h), cos(h))
	var ok := false
	for idx in squads.size():
		var sq: Squad = squads[idx]
		if sq.alive_count() == 0: continue
		var lat := (float(idx) - float(squads.size() - 1) * 0.5) * 66.0
		var pt := dest + right * lat
		var chk := nav.validate_destination(sq.centroid(), pt)
		if not chk["valid"]:
			chk = nav.validate_destination(sq.centroid(), dest)
		if not chk["valid"]: continue
		sq.anchor = chk["point"] if chk["path"].is_empty() else sq.centroid()
		sq.goal_anchor = chk["point"]
		sq.target_heading = h
		sq.path = chk["path"]
		sq.path_i = 0
		sq.target_squad = null
		sq.order = "defend" if is_defend else "move"
		sq.order_pulse_t = 0.65
		for m in sq.alive_members():
			m.target = null
		ok = true
	if ok:
		sfx_requested.emit("order", dest)
		order_feedback.emit(dest, "defend" if is_defend else "move")
	return ok

func cmd_attack_area(squads: Array, at_pos: Vector2) -> bool:
	if squads.is_empty(): return false
	var tgt := _nearest_roman_squad(at_pos, 320.0)
	if tgt == null:
		return cmd_move_or_defend(squads, at_pos, NAN, false)
	for sq: Squad in squads:
		if sq.alive_count() == 0: continue
		sq.order = "attack"
		sq.target_squad = tgt
		sq.goal_anchor = tgt.centroid()
		sq.path = nav.find_path(sq.centroid(), tgt.centroid())
		sq.path_i = 0
		sq.order_pulse_t = 0.65
	sfx_requested.emit("horn", tgt.centroid())
	order_feedback.emit(tgt.centroid(), "attack")
	return true

func cmd_retreat(squads: Array) -> void:
	if squads.is_empty(): return
	var safe_pt := map.tile_to_world(14, 15)
	for sq: Squad in squads:
		if sq.alive_count() == 0: continue
		sq.order = "retreat"
		sq.target_squad = null
		sq.goal_anchor = safe_pt
		sq.anchor = sq.centroid()
		sq.path = nav.find_path(sq.centroid(), safe_pt)
		sq.path_i = 0
		sq.order_pulse_t = 0.65
		for m in sq.alive_members():
			m.target = null
	sfx_requested.emit("disengage", squads[0].centroid())
	order_feedback.emit(safe_pt, "retreat")

func cycle_formation(squads: Array) -> int:
	if squads.is_empty(): return Formation2D.FormationType.LINE
	var nxt := (int(squads[0].formation) + 1) % 3
	for sq: Squad in squads:
		sq.formation = nxt
		sq.order_pulse_t = 0.55
	sfx_requested.emit("order", squads[0].centroid())
	return nxt

## Preview slots for Tactical Right-Drag (matches generous anti-blob spacing!).
func preview_formation(squads: Array, dest: Vector2, heading: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var right := Vector2(-sin(heading), cos(heading))
	for idx in squads.size():
		var sq: Squad = squads[idx]
		var lat := (float(idx) - float(squads.size() - 1) * 0.5) * 66.0
		var chk := nav.validate_destination(sq.centroid(), dest + right * lat)
		var pt: Vector2 = chk["point"] if chk["valid"] else (dest + right * lat)
		out.append({
			"valid": chk["valid"],
			"anchor": pt,
			"heading": heading,
			"slots": _compute_spaced_slots(maxi(sq.alive_count(), 1), pt, heading, sq.formation),
		})
	return out

# ─────────────────────────── Fixed-Step Update ───────────────────────────

func step(dt := FIXED_DT) -> void:
	if ended: return
	sim_time += dt
	tick_count += 1

	for o in objects:
		if o.active_t > 0.0:
			o.active_t = maxf(0.0, o.active_t - dt)

	# 1. Direct Hero Controller (Mode B)
	if control_mode == ControlMode.MODE_B_HYBRID and hero != null and hero.alive:
		_step_hero_direct(dt)

	# 2. Periodic AI & Duel Load-Balancing (every 0.15s)
	_ai_acc += dt
	if _ai_acc >= 0.15:
		_ai_acc = 0.0
		_ai_tick()

	# 3. Cart & Squad locomotion
	_step_cart(dt)
	if control_mode == ControlMode.MODE_A_TACTICAL and hero_squad != null:
		_step_squad(hero_squad, dt)
	for sq in lus_squads:
		_step_squad(sq, dt)
	for sq in rom_squads:
		_step_squad(sq, dt)

	# 4. Individual fighter wind-ups, strikes, footwork, separation & hard depenetration!
	_step_fighters(dt)
	_step_projectiles(dt)
	_check_end()

# ─────────────────────────── Viriato Direct Action Feel (Mode B) ───────────────────────────

func _step_hero_direct(dt: float) -> void:
	var h := hero
	h.cooldown_t = maxf(0.0, h.cooldown_t - dt)
	h.strike_anim_t = maxf(0.0, h.strike_anim_t - dt)
	h.hit_flash_t = maxf(0.0, h.hit_flash_t - dt)
	h.stagger_t = maxf(0.0, h.stagger_t - dt)
	h.dodge_t = maxf(0.0, h.dodge_t - dt)
	h.dodge_cd = maxf(0.0, h.dodge_cd - dt)
	h.combo_reset_t = maxf(0.0, h.combo_reset_t - dt)
	if h.combo_reset_t <= 0.0:
		h.combo_step = 0
	h.lunge_off = h.lunge_off.lerp(Vector2.ZERO, 1.0 - exp(-dt * 18.0))
	h.knock_off = h.knock_off.lerp(Vector2.ZERO, 1.0 - exp(-dt * 12.0))

	# Aim smoothly toward cursor
	var to_aim := input_aim_world - h.pos
	if to_aim.length_squared() > 4.0:
		h.aim_dir = to_aim.normalized()
		h.heading = atan2(h.aim_dir.y, h.aim_dir.x)
		h.facing_left = h.aim_dir.x < 0.0

	# Interact (E)
	if _want_interact:
		_want_interact = false
		_try_hero_interact()

	_buf_attack_t = maxf(0.0, _buf_attack_t - dt)
	_buf_throw_t = maxf(0.0, _buf_throw_t - dt)
	_buf_dodge_t = maxf(0.0, _buf_dodge_t - dt)

	# Dodge step (Space-free: Shift tap / Ctrl)
	if _buf_dodge_t > 0.0 and h.dodge_cd <= 0.0 and h.stamina >= 16.0 and h.stagger_t <= 0.0:
		_buf_dodge_t = 0.0
		h.dodge_t = 0.20
		h.dodge_cd = 0.65
		h.stamina -= 16.0
		h.dodge_dir = input_move.normalized() if input_move.length_squared() > 0.05 else -h.aim_dir
		fx_requested.emit({"kind": "dust", "pos": h.pos, "dir": -h.dodge_dir, "scale": 1.15})
		sfx_requested.emit("disengage", h.pos)

	# Directional Caetra Shield Block + Timed Parry window
	var can_block := input_block and h.stagger_t <= 0.0 and h.dodge_t <= 0.0 and h.windup_t <= 0.0 and h.stamina >= 4.0
	if can_block:
		if not h.blocking:
			h.blocking = true
			h.block_hold_t = 0.0
		else:
			h.block_hold_t += dt
	else:
		h.blocking = false
		h.block_hold_t = 0.0

	# Attack (LMB): Falcata 3-hit combo OR Spear long thrust! (0.16s input buffer for crisp responsiveness!)
	if _buf_attack_t > 0.0 and h.cooldown_t <= 0.0 and h.windup_t <= 0.0 and h.stagger_t <= 0.0 and h.dodge_t <= 0.0:
		_buf_attack_t = 0.0
		h.blocking = false
		h.windup_weapon = h.weapon
		h.windup_dir = h.aim_dir
		if h.weapon == WeaponKind.FALCATA:
			h.windup_heavy = (h.combo_step == 2)
			h.windup_t = 0.13 if h.windup_heavy else 0.08
			h.stamina = maxf(0.0, h.stamina - (10.0 if h.windup_heavy else 6.0))
		else:
			h.windup_heavy = false
			h.windup_t = 0.11
			h.stamina = maxf(0.0, h.stamina - 8.0)

	# Resolve Viriato's melee windup -> instant visceral strike!
	if h.windup_t > 0.0:
		h.windup_t -= dt
		if h.windup_t <= 0.0:
			_execute_hero_melee()

	# Throw Javelin (F)
	if _buf_throw_t > 0.0 and h.ammo > 0 and h.cooldown_t <= 0.0 and h.stagger_t <= 0.0:
		_buf_throw_t = 0.0
		h.ammo -= 1
		h.cooldown_t = 0.42
		h.strike_anim_t = 0.22
		h.lunge_off = h.aim_dir * 5.0
		var p := Projectile.new()
		p.from = h.pos
		p.pos = h.pos + h.aim_dir * 8.0
		p.vel = h.aim_dir * 420.0
		p.side = "lus"
		p.kind = "javelin"
		p.dmg = 58.0
		p.max_t = 0.65
		p.arc_h = 10.0
		p.attacker = h
		projectiles.append(p)
		sfx_requested.emit("sling", h.pos)
		fx_requested.emit({"kind": "thrust", "pos": h.pos + h.aim_dir * 12.0, "dir": h.aim_dir, "scale": 1.2})

	# Responsive WASD movement + Sprint + Obstacle sliding
	var desired_v := Vector2.ZERO
	if h.dodge_t > 0.0:
		desired_v = h.dodge_dir * 255.0
		h.running = true
	elif h.stagger_t <= 0.0:
		var mv := input_move
		if mv.length_squared() > 0.01:
			mv = mv.normalized()
			var sprinting := input_sprint and not h.blocking and h.stamina > 8.0
			var sp := 162.0 if sprinting else (64.0 if h.blocking else 112.0)
			if h.wounded: sp *= 0.88
			sp *= map.speed_factor_at(h.pos)
			desired_v = mv * sp
			h.running = sprinting
			if sprinting:
				h.stamina = maxf(0.0, h.stamina - 16.0 * dt)
				h.foot_dust_t += dt
				if h.foot_dust_t >= 0.16:
					h.foot_dust_t = 0.0
					fx_requested.emit({"kind": "dust", "pos": h.pos, "dir": -mv, "scale": 0.65})
			else:
				h.stamina = minf(100.0, h.stamina + 14.0 * dt)
		else:
			h.running = false
			h.stamina = minf(100.0, h.stamina + (10.0 if h.blocking else 24.0) * dt)

	h.vel = h.vel.lerp(desired_v, 1.0 - exp(-dt * 20.0))
	var np := _slide_passable(h.pos, h.pos + h.vel * dt)
	var moved := h.pos.distance_to(np)
	h.pos = np
	if moved > 0.12:
		h.anim_t += dt * (9.5 if h.running else 6.5)

func _execute_hero_melee() -> void:
	var h := hero
	var dir := h.windup_dir
	var is_spear := (h.windup_weapon == WeaponKind.SPEAR)
	var reach := 56.0 if is_spear else (42.0 if h.windup_heavy else 36.0)
	var half_cone := 0.48 if is_spear else (1.10 if h.windup_heavy else 0.95)
	var base_dmg := 38.0 if is_spear else (48.0 if h.windup_heavy else (32.0 if h.combo_step == 1 else 28.0))

	h.strike_anim_t = 0.24
	h.cooldown_t = 0.34 if is_spear else (0.38 if h.windup_heavy else 0.24)
	h.lunge_off = dir * (11.0 if is_spear else (13.0 if h.windup_heavy else 8.0))
	# Forward footwork step on swing!
	h.pos = _slide_passable(h.pos, h.pos + dir * (7.0 if h.windup_heavy else 4.5))

	if not is_spear:
		h.combo_step = (h.combo_step + 1) % 3
		h.combo_reset_t = 0.95

	var fx_kind := "hero_spear" if is_spear else ("hero_heavy" if h.windup_heavy else "hero_slash")
	fx_requested.emit({"kind": fx_kind, "pos": h.pos + dir * (reach * 0.45), "dir": dir, "scale": 1.35 if h.windup_heavy else 1.1, "flip": h.combo_step == 2})

	var hit_any := false
	for f in fighters:
		if f.side == "lus" or not f.alive or f.extracted: continue
		var to_f := f.pos - h.pos
		var d := to_f.length()
		if d > reach or d < 0.1: continue
		var ang := absf(angle_difference(atan2(dir.y, dir.x), atan2(to_f.y, to_f.x)))
		if ang > half_cone and d > 16.0: continue

		hit_any = true
		var f_fwd := Vector2(cos(f.heading), sin(f.heading))
		var from_front := f_fwd.dot(-to_f.normalized()) > 0.35
		var blocked := from_front and f.role == "legionario" and f.stagger_t <= 0.0 and not h.windup_heavy and not is_spear
		var dmg := base_dmg * (0.38 if blocked else (0.78 if (from_front and is_spear) else 1.25))
		if f.stagger_t > 0.0:
			dmg *= 1.45   # Punishing a parried / staggered Roman deals massive counter damage!

		var kb := 16.0 if h.windup_heavy else (13.0 if is_spear else 9.0)
		if blocked:
			f.knock_off += dir * 4.5
			fx_requested.emit({"kind": "shield_block", "pos": (h.pos + f.pos) * 0.5, "dir": dir, "scale": 1.1})
			sfx_requested.emit("shield_block", f.pos)
		else:
			f.knock_off += dir * kb
			f.pos = _slide_passable(f.pos, f.pos + dir * (kb * 0.45))
			f.stagger_t = maxf(f.stagger_t, 0.48 if h.windup_heavy else 0.25)
			f.windup_t = 0.0   # Interrupts enemy swing!
			fx_requested.emit({"kind": "flank_crit" if (h.windup_heavy or f.stagger_t > 0.3) else "slash", "pos": (h.pos + f.pos) * 0.5, "dir": dir, "scale": 1.25 if h.windup_heavy else 1.0})
			sfx_requested.emit("crit_cleave" if h.windup_heavy else "clash", f.pos)
		_damage_fighter(f, dmg, h, dir)
		if is_spear:
			break   # Spear pierces the first target in thrust line

	if not hit_any:
		sfx_requested.emit("sling", h.pos)

func _try_hero_interact() -> void:
	var hit := nearest_interactable_for_hero()
	if hit.is_empty(): return
	var k := str(hit["kind"])
	if k == "cart":
		cart.captured = true
		cart.moving = false
		stats["cart_captured"] = true
		fx_requested.emit({"kind": "rally_wave", "pos": cart.pos, "dir": Vector2.UP, "scale": 1.3})
		sfx_requested.emit("loot", cart.pos)
		return
	var obj: WorldObject = hit["obj"]
	if obj == null or obj.used: return
	obj.used = true
	obj.active_t = 2.0
	if k == "javelins":
		hero.ammo = mini(8, hero.ammo + 4)
		hero.stamina = 100.0
		hero.hp = minf(hero.max_hp, hero.hp + 25.0)
		fx_requested.emit({"kind": "order_complete", "pos": obj.pos, "dir": Vector2.UP, "scale": 1.2})
		sfx_requested.emit("loot", obj.pos)
	elif k == "log_trap":
		stats["trap_sprung"] = true
		var impact_pt := obj.pos + Vector2(0, 34)
		fx_requested.emit({"kind": "trap_trigger", "pos": impact_pt, "dir": Vector2.DOWN, "scale": 1.6})
		sfx_requested.emit("trap_snap", impact_pt)
		if cart != null and cart.pos.distance_to(impact_pt) < 80.0:
			cart.stalled_t = 12.0
		for f in fighters:
			if f.side == "rom" and f.alive and f.pos.distance_to(impact_pt) <= 78.0:
				var push := (f.pos - impact_pt).normalized()
				f.knock_off += push * 16.0
				f.stagger_t = 1.6
				f.windup_t = 0.0
				f.group.morale = maxf(0.0, f.group.morale - 18.0)
				_damage_fighter(f, 36.0, hero, push)
	elif k == "brazier":
		stats["brazier_lit"] = true
		fx_requested.emit({"kind": "rally_wave", "pos": obj.pos, "dir": Vector2.UP, "scale": 1.6})
		sfx_requested.emit("rally", obj.pos)
		for sq in lus_squads:
			sq.morale = 100.0
			sq.routed = false
			for m in sq.alive_members():
				m.stamina = 100.0
				m.hp = minf(m.max_hp, m.hp + 15.0)

# ─────────────────────────── Anti-Blob Squad & Duel AI ───────────────────────────

func _ai_tick() -> void:
	# Reset duel load-balance counters so fighters fan out into clean 1-on-1 front lines!
	for f in fighters:
		f.attackers_count = 0
	for f in fighters:
		if f.alive and not f.extracted and not f.is_hero and f.target != null and f.target.alive and not f.target.extracted:
			f.target.attackers_count += 1

	# Roman squad awareness, morale & orders
	for rsq in rom_squads:
		var n := rsq.alive_count()
		if n == 0 or rsq.routed: continue
		if n <= 1 or rsq.morale <= 18.0:
			rsq.routed = true
			rsq.order = "retreat"
			stats["rom_routed"] += n
			var ex := map.road_waypoints[map.road_waypoints.size() - 1]
			rsq.path = nav.find_path(rsq.centroid(), ex)
			rsq.path_i = 0
			fx_requested.emit({"kind": "morale_break", "pos": rsq.centroid(), "dir": Vector2.UP, "scale": 1.2})
			sfx_requested.emit("rout", rsq.centroid())
			for other in rom_squads:
				if other != rsq and not other.routed and other.centroid().distance_to(rsq.centroid()) < 135.0:
					other.morale = maxf(0.0, other.morale - 18.0)
			continue

		var rc := rsq.centroid()
		var near_lus := _nearest_lus_fighter(rc, 165.0)
		if near_lus != null:
			rsq.alerted = true
			rsq.order = "attack"
			rsq.anchor = near_lus.pos
			if rsq.path_i >= rsq.path.size() or rsq.path[rsq.path.size() - 1].distance_to(near_lus.pos) > 38.0:
				rsq.path = nav.find_path(rc, near_lus.pos)
				rsq.path_i = 0
		elif rsq.alerted and rsq.order == "attack":
			var far_lus := _nearest_lus_fighter(rc, 360.0)
			if far_lus != null:
				rsq.anchor = far_lus.pos
				if rsq.path_i >= rsq.path.size() or rsq.path[rsq.path.size() - 1].distance_to(far_lus.pos) > 48.0:
					rsq.path = nav.find_path(rc, far_lus.pos)
					rsq.path_i = 0

	# Lusitanian squad follow-hero updates
	if hero != null and hero.alive:
		var f_idx := 0
		for sq in lus_squads:
			if sq.alive_count() == 0 or sq.order != "follow": continue
			var side_off := Vector2(-hero.aim_dir.y, hero.aim_dir.x) * (46.0 if f_idx % 2 == 0 else -46.0)
			var back_off := -hero.aim_dir * (38.0 + float(f_idx / 2) * 32.0)
			sq.anchor = nav.project_passable(hero.pos + side_off + back_off, hero.pos)
			sq.target_heading = hero.heading
			f_idx += 1

	# Allow Mode A Lusitanian squads to also trigger traps / capture cart when standing beside them!
	for sq in lus_squads:
		if sq.alive_count() == 0: continue
		var sc := sq.centroid()
		if cart != null and not cart.captured and not cart.escaped and sc.distance_to(cart.pos) < 42.0:
			if _count_side_near(cart.pos, 52.0, "rom") < 2:
				cart.captured = true
				cart.moving = false
				stats["cart_captured"] = true
				fx_requested.emit({"kind": "rally_wave", "pos": cart.pos, "dir": Vector2.UP, "scale": 1.3})
				sfx_requested.emit("loot", cart.pos)

func _step_cart(dt: float) -> void:
	if cart == null or cart.captured or cart.escaped: return
	if cart.stalled_t > 0.0:
		cart.stalled_t = maxf(0.0, cart.stalled_t - dt)
		cart.moving = false
		return
	var lus_near := _count_side_near(cart.pos, 48.0, "lus")
	var rom_fighting := false
	for rsq in rom_squads:
		if rsq.alerted and rsq.alive_count() > 0 and rsq.centroid().distance_to(cart.pos) < 95.0:
			rom_fighting = true; break
	cart.moving = (lus_near == 0 and not rom_fighting)
	if cart.moving:
		cart.road_dist += 11.0 * dt
		cart.anim_t += dt * 2.5
		var sr := sample_road(cart.road_dist)
		cart.pos = sr["pos"]; cart.heading = float(sr["heading"])
		if cart.road_dist >= _road_len - 16.0:
			cart.escaped = true

func _step_squad(sq: Squad, dt: float) -> void:
	if sq.order_pulse_t > 0.0:
		sq.order_pulse_t = maxf(0.0, sq.order_pulse_t - dt)
	var al := sq.alive_members()
	if al.is_empty(): return

	if sq.order in ["move", "defend", "attack", "retreat"] and sq.path_i < sq.path.size():
		var tgt := sq.path[sq.path_i]
		var c := sq.centroid()
		var sp := 82.0 if sq.side == "lus" else 56.0
		var step_v := (tgt - c)
		if step_v.length() < 20.0:
			sq.path_i += 1
			if sq.path_i >= sq.path.size():
				sq.anchor = tgt
				if sq.order == "retreat" and sq.side == "rom":
					for m in al: m.extracted = true
				elif sq.order == "move":
					sq.order = "defend"
		else:
			sq.anchor = c + step_v.normalized() * minf(sp * dt * 2.2, step_v.length())
			sq.heading = lerp_angle(sq.heading, atan2(step_v.y, step_v.x), 1.0 - exp(-dt * 5.0))
	elif sq.order == "defend" or sq.order == "follow":
		sq.heading = lerp_angle(sq.heading, sq.target_heading, 1.0 - exp(-dt * 5.0))

	var slots := _compute_spaced_slots(al.size(), sq.anchor, sq.heading, sq.formation)
	var engage_r := 115.0 if sq.order == "defend" else (140.0 if sq.order == "follow" else (240.0 if sq.order == "attack" else 0.0))

	for k in al.size():
		var f := al[k]
		if f.is_hero and control_mode == ControlMode.MODE_B_HYBRID:
			continue
		if sq.order == "retreat":
			f.target = null
			f.goal = slots[k]
			f.has_goal = true
			f.running = true
			continue

		# 1-on-1 Duel target assignment (spreads warriors across enemy front line instead of dogpiling!)
		var ranged := (f.role == "fundeiro" or (f.role == "velite" and f.ammo > 0))
		var search_r := 200.0 if ranged else engage_r
		var foe := f.target
		var keep := foe != null and foe.alive and not foe.extracted and f.pos.distance_to(foe.pos) <= search_r * 1.15
		if not keep or ((tick_count + f.id) & 7) == 0:
			foe = _pick_duel_target(f, search_r, sq.target_squad)
			if foe != f.target:
				if f.target != null: f.target.attackers_count = maxi(0, f.target.attackers_count - 1)
				f.target = foe
				if foe != null: foe.attackers_count += 1

		if foe != null and sq.order != "move":
			var d := f.pos.distance_to(foe.pos)
			if ranged:
				var ideal_r := 165.0 if f.role == "fundeiro" else 115.0
				if d > ideal_r:
					f.goal = foe.pos; f.has_goal = true; f.running = false
				elif d < 52.0:
					f.goal = nav.project_passable(f.pos + (f.pos - foe.pos).normalized() * 44.0, f.pos)
					f.has_goal = true; f.running = true
				else:
					f.has_goal = false
			else:
				# Ideal duel spacing (Spears hold 32px reach; Swordsmen duel cleanly at 23px with lateral footwork!)
				var ideal_d := 31.0 if f.weapon == WeaponKind.SPEAR else 22.0
				var dir_from_foe := (f.pos - foe.pos).normalized() if d > 0.5 else Vector2.RIGHT
				var lat := Vector2(-dir_from_foe.y, dir_from_foe.x) * f.strafe_sign * 7.0
				if d > ideal_d + 4.0:
					f.goal = foe.pos + dir_from_foe * ideal_d + lat
					f.has_goal = true
					f.running = (d > 58.0 or sq.order == "attack")
				elif d < ideal_d - 5.0:
					# Step slightly back to preserve natural breathing room!
					f.goal = foe.pos + dir_from_foe * ideal_d
					f.has_goal = true
					f.running = false
				else:
					f.has_goal = false
		else:
			f.goal = slots[k]
			f.has_goal = f.pos.distance_to(slots[k]) > 5.0
			f.running = (sq.order == "follow" and f.pos.distance_to(slots[k]) > 48.0)

func _pick_duel_target(f: Fighter, max_d: float, pref_sq: Squad) -> Fighter:
	if max_d <= 0.0: return null
	var best: Fighter = null
	var best_score := max_d
	var is_ranged := (f.role == "fundeiro" or (f.role == "velite" and f.ammo > 0))
	for o in fighters:
		if o.side == f.side or not o.alive or o.extracted: continue
		var d := f.pos.distance_to(o.pos)
		if d > max_d: continue
		var sc := d
		if pref_sq != null and o.group == pref_sq:
			sc *= 0.72
		# ANTI-BLOBBING: strongly prefer unengaged enemies so front lines form naturally 1-on-1!
		if not is_ranged:
			var existing := o.attackers_count - (1 if f.target == o else 0)
			if existing == 1: sc += 44.0
			elif existing >= 2: sc += 115.0
		if sc < best_score:
			best_score = sc
			best = o
	return best

func _step_fighters(dt: float) -> void:
	for i in fighters.size():
		var f := fighters[i]
		if not f.alive or f.extracted: continue
		if f.is_hero and control_mode == ControlMode.MODE_B_HYBRID:
			continue

		f.cooldown_t = maxf(0.0, f.cooldown_t - dt)
		f.strike_anim_t = maxf(0.0, f.strike_anim_t - dt)
		f.hit_flash_t = maxf(0.0, f.hit_flash_t - dt)
		f.stagger_t = maxf(0.0, f.stagger_t - dt)
		f.detour_cd = maxf(0.0, f.detour_cd - dt)
		f.lunge_off = f.lunge_off.lerp(Vector2.ZERO, 1.0 - exp(-dt * 16.0))
		f.knock_off = f.knock_off.lerp(Vector2.ZERO, 1.0 - exp(-dt * 11.0))

		# Readable wind-up telegraph -> strike resolution!
		if f.windup_t > 0.0:
			f.windup_t -= dt
			if f.stagger_t > 0.0:
				f.windup_t = 0.0   # Stagger cancels enemy windup!
			elif f.windup_t <= 0.0:
				_resolve_ai_strike(f)
		elif f.stagger_t <= 0.0 and f.cooldown_t <= 0.0 and f.target != null and f.target.alive and not f.target.extracted:
			_try_start_ai_attack(f, f.target)

		# Locomotion + smooth separation
		var desired_v := Vector2.ZERO
		if f.has_goal and f.stagger_t <= 0.0 and f.windup_t <= 0.0:
			var sg := f.goal
			if f.pos.distance_to(sg) > 28.0 and not nav.clear_line(f.pos, sg):
				if f.detour_cd <= 0.0 or f.detour_pt == Vector2.INF or f.pos.distance_to(f.detour_pt) < 10.0:
					f.detour_cd = 0.40
					var det := nav.find_path(f.pos, sg)
					f.detour_pt = det[0] if not det.is_empty() else sg
				sg = f.detour_pt
			else:
				f.detour_pt = Vector2.INF
			var to := sg - f.pos
			var dist := to.length()
			if dist > 2.5:
				var sp := _fighter_speed(f) * map.speed_factor_at(f.pos)
				desired_v = (to / dist) * minf(sp, dist / maxf(dt, 0.001))

		# Generous 32px-scale personal space separation (zero clumping!)
		desired_v += _separation_vec(f, i)
		f.vel = f.vel.lerp(desired_v, 1.0 - exp(-dt * 12.0))
		var np := _slide_passable(f.pos, f.pos + f.vel * dt)
		var moved := f.pos.distance_to(np)
		f.pos = np
		if moved > 0.14:
			f.anim_t += dt * (8.5 if f.running else 5.5)
			f.heading = lerp_angle(f.heading, atan2(f.vel.y, f.vel.x), 1.0 - exp(-dt * 10.0))
			f.facing_left = cos(f.heading) < 0.0
		elif f.target != null and f.target.alive:
			var tv := f.target.pos - f.pos
			f.heading = lerp_angle(f.heading, atan2(tv.y, tv.x), 1.0 - exp(-dt * 10.0))
			f.facing_left = tv.x < 0.0
		elif f.group != null:
			f.heading = lerp_angle(f.heading, f.group.heading, 1.0 - exp(-dt * 6.0))
			f.facing_left = cos(f.heading) < 0.0

	# Hard positional depenetration pass: guarantees TWO WARRIORS NEVER STACK ON THE SAME PIXEL!
	for i in fighters.size():
		var a := fighters[i]
		if not a.alive or a.extracted: continue
		for j in range(i + 1, fighters.size()):
			var b := fighters[j]
			if not b.alive or b.extracted: continue
			var diff := b.pos - a.pos
			var d2 := diff.length_squared()
			if d2 < HARD_MIN_DIST * HARD_MIN_DIST and d2 > 0.0001:
				var d := sqrt(d2)
				var push := (diff / d) * ((HARD_MIN_DIST - d) * 0.5)
				if a.is_hero and control_mode == ControlMode.MODE_B_HYBRID:
					b.pos = _slide_passable(b.pos, b.pos + push * 1.6)
				elif b.is_hero and control_mode == ControlMode.MODE_B_HYBRID:
					a.pos = _slide_passable(a.pos, a.pos - push * 1.6)
				else:
					a.pos = _slide_passable(a.pos, a.pos - push)
					b.pos = _slide_passable(b.pos, b.pos + push)

func _try_start_ai_attack(f: Fighter, t: Fighter) -> void:
	var d := f.pos.distance_to(t.pos)
	var is_ranged := (f.role == "fundeiro" or (f.role == "velite" and f.ammo > 0))
	if is_ranged:
		var max_r := 185.0 if f.role == "fundeiro" else 130.0
		if d <= max_r and d >= 34.0:
			f.ammo -= 1
			f.cooldown_t = (1.65 if f.role == "fundeiro" else 2.0) * rng.randf_range(0.88, 1.15)
			f.strike_anim_t = 0.24
			var lead := t.pos + t.vel * 0.18 + Vector2(rng.randf_range(-8.0, 8.0), rng.randf_range(-8.0, 8.0))
			var dir := (lead - f.pos).normalized()
			var p := Projectile.new()
			p.from = f.pos
			p.pos = f.pos + dir * 6.0
			p.vel = dir * (250.0 if f.role == "fundeiro" else 285.0)
			p.side = f.side
			p.kind = "sling" if f.role == "fundeiro" else "javelin"
			p.dmg = 22.0 if f.role == "fundeiro" else 24.0
			p.max_t = clampf(d / p.vel.length() + 0.15, 0.25, 0.95)
			p.arc_h = 22.0 if f.role == "fundeiro" else 14.0
			p.attacker = f
			projectiles.append(p)
			sfx_requested.emit("sling", f.pos)
		return

	var reach := 36.0 if f.weapon == WeaponKind.SPEAR else 28.0
	if d <= reach:
		f.windup_t = WINDUP_S
		f.windup_target = t
		f.windup_dir = (t.pos - f.pos).normalized() if d > 0.5 else Vector2(cos(f.heading), sin(f.heading))
		f.heading = atan2(f.windup_dir.y, f.windup_dir.x)
		f.facing_left = f.windup_dir.x < 0.0

func _resolve_ai_strike(f: Fighter) -> void:
	var t := f.windup_target
	f.windup_target = null
	f.strike_anim_t = 0.22
	f.cooldown_t = (0.95 if f.side == "lus" else 1.12) * rng.randf_range(0.85, 1.15)
	f.lunge_off = f.windup_dir * 6.0
	if t == null or not t.alive or t.extracted: return
	var reach := 40.0 if f.weapon == WeaponKind.SPEAR else 32.0
	if f.pos.distance_to(t.pos) > reach: return
	if t.dodge_t > 0.0:
		return   # Viriato dodged cleanly through the strike!

	var dir := (t.pos - f.pos).normalized()
	var dmg := rng.randf_range(16.0, 24.0) if f.side == "lus" else rng.randf_range(13.0, 20.0)
	if f.is_officer: dmg *= 1.25
	if f.is_hero: dmg *= 1.45

	# Check Viriato's active directional Caetra block & PERFECT PARRY!
	if t.is_hero and t.blocking:
		var block_dot := t.aim_dir.dot(-dir)
		if block_dot > 0.25:
			if t.block_hold_t <= PARRY_WINDOW_S:
				# PERFECT PARRY!!
				stats["hero_parries"] += 1
				t.stamina = minf(100.0, t.stamina + 18.0)
				f.stagger_t = 1.35
				f.knock_off -= dir * 13.0
				f.pos = _slide_passable(f.pos, f.pos - dir * 8.0)
				fx_requested.emit({"kind": "parry", "pos": (f.pos + t.pos) * 0.5, "dir": t.aim_dir, "scale": 1.45})
				sfx_requested.emit("rally", t.pos)
				return
			else:
				# Standard shield block
				t.stamina = maxf(0.0, t.stamina - 8.0)
				t.knock_off += dir * 4.0
				fx_requested.emit({"kind": "shield_block", "pos": (f.pos + t.pos) * 0.5, "dir": dir, "scale": 1.1})
				sfx_requested.emit("shield_block", t.pos)
				_damage_fighter(t, dmg * 0.15, f, dir)
				return

	# Standard directional AI shield / flank resolution
	var t_fwd := Vector2(cos(t.heading), sin(t.heading))
	var dot := t_fwd.dot(-dir)
	var mid := (f.pos + t.pos) * 0.5
	if dot < 0.25:
		dmg *= 1.42
		t.knock_off += dir * 8.5
		t.stagger_t = maxf(t.stagger_t, 0.22)
		fx_requested.emit({"kind": "flank_crit", "pos": mid, "dir": dir, "scale": 1.0})
		sfx_requested.emit("crit_cleave", mid)
	elif dot > 0.45 and t.role in ["legionario", "lanceiro", "espadeiro"] and t.stagger_t <= 0.0 and rng.randf() < 0.42:
		dmg *= 0.42
		t.knock_off += dir * 3.0
		fx_requested.emit({"kind": "shield_block", "pos": mid, "dir": dir, "scale": 0.9})
		sfx_requested.emit("shield_block", mid)
	else:
		t.knock_off += dir * 5.0
		fx_requested.emit({"kind": "thrust" if f.weapon == WeaponKind.SPEAR else "slash", "pos": mid, "dir": dir, "scale": 0.95})
		sfx_requested.emit("clash", mid)

	_damage_fighter(t, dmg, f, dir)

func _damage_fighter(t: Fighter, dmg: float, attacker: Fighter, dir: Vector2) -> void:
	if not t.alive or t.extracted: return
	t.hp -= dmg
	t.hit_flash_t = 0.16
	if t.hp < t.max_hp * 0.40:
		t.wounded = true
	if t.group != null:
		t.group.morale = maxf(0.0, t.group.morale - dmg * 0.14)
	if t.hp <= 0.0:
		t.alive = false
		t.knock_off = dir * 11.0
		t.pos = _slide_passable(t.pos, t.pos + dir * 6.0)
		if attacker != null:
			attacker.kills += 1
			if attacker.is_hero:
				stats["hero_kills"] += 1
		if t.group != null:
			t.group.morale = maxf(0.0, t.group.morale - 14.0)
		fx_requested.emit({"kind": "kill", "pos": t.pos, "dir": dir, "scale": 1.35 if (t.is_officer or t.is_hero) else 1.0})
		sfx_requested.emit("kill_drop", t.pos)
		if t.side == "lus":
			stats["lus_dead"] += 1
			if t.is_hero and control_mode == ControlMode.MODE_B_HYBRID:
				# Viriato falls -> seamlessly keep camera in Tactical Command so battle concludes naturally
				control_mode = ControlMode.MODE_A_TACTICAL
		else:
			stats["rom_dead"] += 1
			if t.is_officer:
				for rsq in rom_squads:
					if not rsq.routed:
						rsq.morale = maxf(0.0, rsq.morale - 26.0)
				fx_requested.emit({"kind": "morale_break", "pos": t.pos, "dir": Vector2.UP, "scale": 1.4})
				sfx_requested.emit("rout", t.pos)

func _step_projectiles(dt: float) -> void:
	var keep: Array[Projectile] = []
	for p in projectiles:
		if p.done: continue
		p.t += dt
		p.pos += p.vel * dt
		if p.t >= p.max_t or _projectile_blocked(p.pos):
			p.done = true
			continue
		var dir := p.vel.normalized()
		for f in fighters:
			if f.side == p.side or not f.alive or f.extracted or f.dodge_t > 0.0: continue
			if p.pos.distance_squared_to(f.pos) <= 18.0 * 18.0:
				p.done = true
				if f.is_hero and f.blocking and f.aim_dir.dot(-dir) > 0.2:
					fx_requested.emit({"kind": "shield_block", "pos": p.pos, "dir": dir, "scale": 1.1})
					sfx_requested.emit("shield_block", p.pos)
				else:
					if p.attacker != null and p.attacker.is_hero:
						stats["hero_throws_hit"] += 1
					f.knock_off += dir * 10.0
					f.stagger_t = maxf(f.stagger_t, 0.35)
					fx_requested.emit({"kind": "flank_crit" if p.kind == "javelin" else "slash", "pos": p.pos, "dir": dir, "scale": 1.1})
					sfx_requested.emit("crit_cleave" if p.kind == "javelin" else "clash", p.pos)
					_damage_fighter(f, p.dmg, p.attacker, dir)
				break
		if not p.done:
			keep.append(p)
	projectiles = keep

func _check_end() -> void:
	var lus_n := 0
	for f in fighters:
		if f.side == "lus" and f.alive and not f.extracted: lus_n += 1
	var rom_n := 0
	for rsq in rom_squads:
		if not rsq.routed: rom_n += rsq.alive_count()
	stats["lus_alive"] = lus_n
	stats["rom_alive"] = rom_n

	if rom_n == 0 or (cart != null and cart.captured and rom_n <= 4):
		_finish("VICTORY")
	elif lus_n == 0 or (cart != null and cart.escaped and rom_n > 6):
		_finish("DEFEAT")

func _finish(verdict: String) -> void:
	if ended: return
	ended = true
	stats["verdict"] = verdict
	stats["duration_s"] = snappedf(sim_time, 0.1)
	battle_ended.emit(stats.duplicate(true))

# ─────────────────────────── Helpers & Anti-Blob Geometry ───────────────────────────

func _compute_spaced_slots(n: int, anchor: Vector2, heading: float, form: int) -> PackedVector2Array:
	var fwd := Vector2(cos(heading), sin(heading))
	var right := Vector2(-fwd.y, fwd.x)
	var out := PackedVector2Array()
	for i in n:
		var local := Vector2.ZERO
		if form == Formation2D.FormationType.WEDGE:
			var row := (i + 1) / 2
			var sgn := 0.0 if i == 0 else (-1.0 if i % 2 == 1 else 1.0)
			local = Vector2(18.0 - float(row) * 26.0, sgn * float(row) * 26.0)
		elif form == Formation2D.FormationType.COLUMN:
			# Open skirmish spacing (36px between fighters!)
			var c := i % 2
			var r := i / 2
			local = Vector2(16.0 - float(r) * 32.0, (float(c) - 0.5) * 36.0)
		else:
			# Natural Shield Wall front line (28px lateral breathing room!)
			var cols := mini(n, 4)
			var c := i % cols
			var r := i / cols
			local = Vector2(12.0 - float(r) * 28.0, (float(c) - float(cols - 1) * 0.5) * 28.0)
		var wp := nav.project_passable(anchor + fwd * local.x + right * local.y, anchor)
		out.append(wp)
	return out

func _separation_vec(f: Fighter, my_idx: int) -> Vector2:
	var push := Vector2.ZERO
	for j in fighters.size():
		if j == my_idx: continue
		var o := fighters[j]
		if not o.alive or o.extracted: continue
		var diff := f.pos - o.pos
		var d2 := diff.length_squared()
		var r := PERSONAL_R_FRIEND if o.side == f.side else PERSONAL_R_ENEMY
		if d2 >= r * r or d2 < 0.0004: continue
		var d := sqrt(d2)
		var strength := (r - d) * 3.8 + maxf(0.0, 14.0 - d) * 4.5
		push += (diff / d) * strength
	return push

func _fighter_speed(f: Fighter) -> float:
	var base := 58.0 if f.side == "lus" else 44.0
	if f.role == "velite" or f.role == "fundeiro": base += 10.0
	if f.running: base *= 1.48
	if f.wounded: base *= 0.86
	return base

func _projectile_blocked(p: Vector2) -> bool:
	var t := map.world_to_tile(p)
	if t.x < 0 or t.y < 0 or t.x >= EaglesRoadMap.W_TILES or t.y >= EaglesRoadMap.H_TILES:
		return true
	var tk := map.tile_kind(t.x, t.y)
	return tk == EaglesRoadMap.TileKind.CLIFF_FACE or tk == EaglesRoadMap.TileKind.CRAG

func _slide_passable(from: Vector2, to: Vector2) -> Vector2:
	if map.passable(to): return to
	if map.passable(Vector2(to.x, from.y)): return Vector2(to.x, from.y)
	if map.passable(Vector2(from.x, to.y)): return Vector2(from.x, to.y)
	return from

func _count_side_near(p: Vector2, r: float, side: String) -> int:
	var n := 0
	var r2 := r * r
	for f in fighters:
		if f.side == side and f.alive and not f.extracted and f.pos.distance_squared_to(p) <= r2:
			n += 1
	return n

func _nearest_lus_fighter(p: Vector2, max_d: float) -> Fighter:
	var best: Fighter = null; var bd2 := max_d * max_d
	for f in fighters:
		if f.side != "lus" or not f.alive or f.extracted: continue
		var d2 := p.distance_squared_to(f.pos)
		if d2 < bd2: bd2 = d2; best = f
	return best

func _nearest_roman_squad(p: Vector2, max_d: float) -> Squad:
	var best: Squad = null; var bd := max_d
	for rsq in rom_squads:
		if rsq.routed or rsq.alive_count() == 0: continue
		var d := rsq.centroid().distance_to(p)
		if d < bd: bd = d; best = rsq
	return best
