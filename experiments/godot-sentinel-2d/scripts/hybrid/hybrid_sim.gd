class_name HybridSim
extends RefCounted
## SENTINEL — Hybrid Action & Tactical Combat V2 Simulation.
## Wolf-guerrilla skirmish at O Vau: Viriato + 12 Lusitanians (3 squads of 4) vs 20 Romans (4 squads + Centurion) + Ox-Cart.
## V2 upgrades:
##   - Structured diegetic order feedback (`order_issued` with origins, heading, slots, squad_ids).
##   - Expressive combat state: coiled ready stance, directional hit recoil, shield-block recoil,
##     unmistakable Perfect Parry window, physical death-fall timer (`death_t`), stronger Falcata & Spear contrast.
##   - Visible systemic morale & panic: isolation/encirclement, casualties, officer death, flanks, ambush strikes,
##     and trap impacts visibly crack Roman composure (Steady -> Wavering -> Panicking + dropped shields!).
##   - Rich guerrilla terrain & traps: Timber Avalanche (`log_trap`), Boulder Drop (`rock_trap`), Javelin Caches,
##     Ridge War Brazier, Ambush Cover concealment (+40% ambush strike), High Ground (+25% ranged / +15% melee),
##     Ford slowdown (0.68x heavy infantry), and Prepared Withdrawal Cairn (`withdrawal_mark`).

signal sfx_requested(kind: String, pos: Vector2)
signal fx_requested(ev: Dictionary)
signal battle_ended(result: Dictionary)
signal order_feedback(pos: Vector2, kind: String)
signal order_issued(ev: Dictionary)

const FIXED_DT := 1.0 / 60.0
const PERSONAL_R_FRIEND := 23.0
const PERSONAL_R_ENEMY := 25.0
const HARD_MIN_DIST := 17.5
const WINDUP_S := 0.28           # Readable telegraph before AI strikes land (enables timed Perfect Parry!)
const PARRY_WINDOW_S := 0.26     # Crisp timed RMB block window for Perfect Parry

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
	var wavering := false
	var panicking := false
	var shield_dropped := false

	# Terrain & guerrilla stealth state
	var concealed := false
	var ambush_ready := false    # True when emerging from cover -> next strike is an Ambush Strike!
	var ambush_grace_t := 0.0
	var in_combat := false
	var on_high_ground := false
	var in_ford := false

	# Expressive combat animation & recoil state
	var weapon := WeaponKind.FALCATA
	var combo_step := 0          # 0, 1, 2 for Viriato's 3-hit Falcata cadence
	var combo_reset_t := 0.0
	var windup_t := 0.0          # > 0: coiled wind-up telegraph
	var windup_max := WINDUP_S
	var windup_target: Fighter = null
	var windup_dir := Vector2.RIGHT
	var windup_weapon := WeaponKind.FALCATA
	var windup_heavy := false
	var strike_anim_t := 0.0     # > 0: blade/spear extended follow-through
	var strike_dir := Vector2.RIGHT
	var cooldown_t := 0.0
	var blocking := false
	var block_hold_t := 0.0
	var block_recoil_t := 0.0
	var parry_flash_t := 0.0
	var dodge_t := 0.0
	var dodge_cd := 0.0
	var dodge_dir := Vector2.ZERO
	var hit_flash_t := 0.0
	var hit_recoil_t := 0.0
	var hit_dir := Vector2.RIGHT
	var stagger_t := 0.0
	var death_t := 0.0           # Counts down 0.30 -> 0.0 for physical collapse tumble
	var death_dir := Vector2.RIGHT
	var bleed_t := 0.0
	var order_ack_t := 0.0       # Short confirmation pulse when squad receives an order
	var lunge_off := Vector2.ZERO
	var knock_off := Vector2.ZERO
	var anim_t := 0.0
	var running := false
	var retreating := false
	var ammo := 0
	var kills := 0
	var foot_dust_t := 0.0

	# 1-on-1 duel bookkeeping (anti-dogpile!)
	var target: Fighter = null
	var attackers_count := 0
	var strafe_sign := 1.0
	var detour_pt := Vector2.INF
	var detour_cd := 0.0
	var flee_path := PackedVector2Array()
	var flee_i := 0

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
	var wavering := false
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
	var kind := ""               # log_trap | rock_trap | javelins | brazier | withdrawal
	var label := ""
	var pos := Vector2.ZERO
	var impact_pos := Vector2.ZERO
	var radius := 44.0
	var effect := {}
	var used := false
	var active_t := 0.0

class Projectile extends RefCounted:
	var from := Vector2.ZERO
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var side := "lus"
	var kind := "javelin"        # javelin | sling
	var dmg := 48.0
	var high_ground := false
	var ambush_shot := false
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
var lus_squads: Array[Squad] = []
var rom_squads: Array[Squad] = []
var fighters: Array[Fighter] = []
var cart: Cart = null
var objects: Array[WorldObject] = []
var ambush_zones: Array[Dictionary] = []
var exits: Array[Dictionary] = []
var withdrawal_pos := Vector2.ZERO
var roman_exit := Vector2.ZERO
var objectives: Array[Dictionary] = []
var allow_extract_victory := true
var time_limit_s := 240.0
var encounter_id := ""
var encounter_title := ""
var last_validation := {"ok": true, "errors": []}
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
	ambush_zones.clear()
	exits.clear()
	objectives.clear()
	projectiles.clear()
	cart = null

## Backwards-compatible entry point for the original O Vau regression demonstration.
func start_skirmish(p_mode: int, p_seed := 147) -> Dictionary:
	return start_encounter(HybridEncounterAdapter.o_vau_encounter(map), p_mode, p_seed)

## Reusable multi-scenario entry point. Validates every deployment/interaction/exit position strictly
## without silently relocating invalid coordinates. Returns `{ok, errors}`.
func start_encounter(data: Dictionary, p_mode := ControlMode.MODE_B_HYBRID, p_seed := 147) -> Dictionary:
	dispose()
	_build_road_lut()
	last_validation = HybridEncounterAdapter.validate_encounter(data, map, nav)
	if not bool(last_validation.get("ok", false)):
		for err in last_validation.get("errors", []):
			push_error("HybridSim.start_encounter validation failed: %s" % str(err))
		ended = true
		return last_validation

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

	encounter_id = str(data.get("id", "encounter"))
	encounter_title = str(data.get("title", "Skirmish"))
	allow_extract_victory = bool(data.get("allow_extract_victory", true))
	time_limit_s = float(data.get("time_limit_s", 240.0))

	exits.clear()
	for ex in data.get("exits", []):
		exits.append((ex as Dictionary).duplicate(true))
	withdrawal_pos = exits[0]["center"] if not exits.is_empty() else Vector2(160, 260)
	roman_exit = data.get("roman_exit", HybridEncounterAdapter._resolve_roman_exit(map))
	objectives.clear()
	for obj in data.get("objectives", []):
		objectives.append((obj as Dictionary).duplicate(true))

	_spawn_from_encounter(data)

	var lus_tot := 0
	var rom_tot := 0
	for f in fighters:
		if f.side == "lus": lus_tot += 1
		else: rom_tot += 1

	stats = {
		"encounter_id": encounter_id,
		"mode": "Mode A" if p_mode == ControlMode.MODE_A_TACTICAL else "Mode B",
		"lus_total": lus_tot,
		"lus_alive": lus_tot,
		"lus_dead": 0,
		"lus_extracted": 0,
		"rom_total": rom_tot,
		"rom_alive": rom_tot,
		"rom_dead": 0,
		"rom_routed": 0,
		"rom_panicked": 0,
		"hero_kills": 0,
		"hero_parries": 0,
		"hero_throws_hit": 0,
		"ambush_strikes": 0,
		"cart_captured": false,
		"trap_sprung": false,
		"rock_trap_sprung": false,
		"brazier_lit": false,
		"verdict": "",
		"duration_s": 0.0,
	}

	_update_terrain_flags()
	return last_validation

func set_control_mode(p_mode: int) -> void:
	control_mode = p_mode
	stats["mode"] = "Mode A" if p_mode == ControlMode.MODE_A_TACTICAL else "Mode B"
	if hero != null and hero.alive:
		hero.blocking = false
		hero.vel = Vector2.ZERO
		if p_mode == ControlMode.MODE_A_TACTICAL:
			hero_squad.anchor = hero.pos
			hero_squad.goal_anchor = hero.pos
			hero_squad.order = "defend"

func _spawn_from_encounter(data: Dictionary) -> void:
	var hdata: Dictionary = data["hero"]
	var hpos: Vector2 = hdata["pos"]
	var hhead := float(hdata.get("heading", 0.0))

	hero_squad = Squad.new()
	hero_squad.id = 0; hero_squad.key = 0; hero_squad.name = "Viriato"; hero_squad.side = "lus"; hero_squad.role = "viriato"
	hero_squad.anchor = hpos
	hero_squad.goal_anchor = hpos
	hero_squad.heading = hhead; hero_squad.target_heading = hhead

	hero = _make_fighter(1, "lus", "viriato", true, false, hero_squad, 0, hpos, hhead)
	hero.max_hp = float(hdata.get("max_hp", 165.0)); hero.hp = hero.max_hp
	hero.weapon = int(hdata.get("weapon", WeaponKind.FALCATA))
	hero.ammo = int(hdata.get("ammo", 5))
	hero_squad.members.append(hero)
	fighters.append(hero)

	var uid := 2
	for d: Dictionary in data.get("squads", []):
		var roles: Array = d.get("roles", [])
		if roles.is_empty(): continue
		var sq := Squad.new()
		sq.id = int(d.get("id", lus_squads.size() + 1))
		sq.key = int(d.get("key", lus_squads.size() + 1))
		sq.name = str(d.get("name", "Squad %d" % sq.key))
		sq.side = "lus"
		sq.role = _norm_role(str(roles[0]))
		sq.anchor = d["pos"]
		sq.goal_anchor = sq.anchor
		sq.heading = float(d.get("heading", 0.0)); sq.target_heading = sq.heading
		sq.formation = int(d.get("formation", Formation2D.FormationType.LINE))
		sq.order = str(d.get("order", "defend"))
		sq.selected = (sq.key == 1)
		var slots := _compute_spaced_slots(roles.size(), sq.anchor, sq.heading, sq.formation)
		for i in roles.size():
			var r_role := _norm_role(str(roles[i]))
			var f := _make_fighter(uid, "lus", r_role, false, false, sq, i, slots[i], sq.heading)
			sq.members.append(f)
			fighters.append(f)
			uid += 1
		lus_squads.append(sq)

	var cdata: Dictionary = data.get("cart", {})
	if not cdata.is_empty() and _road_len > 10.0:
		cart = Cart.new()
		cart.road_dist = float(cdata.get("road_dist", 475.0))
		cart.bundles = int(cdata.get("bundles", 3))
		var csr := sample_road(cart.road_dist)
		cart.pos = csr["pos"]; cart.heading = float(csr["heading"])

	var ruid := 100
	for rd: Dictionary in data.get("romans", []):
		var roles: Array = rd.get("roles", [])
		if roles.is_empty(): continue
		var sq := Squad.new()
		sq.id = int(rd.get("id", 101 + rom_squads.size()))
		sq.name = str(rd.get("name", "Cohort"))
		sq.side = "rom"
		sq.role = _norm_role(str(roles[0]))
		sq.anchor = rd["pos"]
		sq.goal_anchor = sq.anchor
		sq.heading = float(rd.get("heading", PI)); sq.target_heading = sq.heading
		sq.formation = int(rd.get("formation", Formation2D.FormationType.LINE))
		sq.order = str(rd.get("order", "patrol"))
		var slots := _compute_spaced_slots(roles.size(), sq.anchor, sq.heading, sq.formation)
		var has_off := bool(rd.get("officer", false))
		for i in roles.size():
			var is_off := has_off and i == 0
			var r_role := _norm_role(str(roles[i]))
			var f := _make_fighter(ruid, "rom", r_role, false, is_off, sq, i, slots[i], sq.heading)
			if is_off:
				f.max_hp = 152.0; f.hp = 152.0
			sq.members.append(f)
			fighters.append(f)
			ruid += 1
		rom_squads.append(sq)

	for z: Dictionary in data.get("ambush_zones", []):
		ambush_zones.append({"id": str(z.get("id", "")), "pos": z["pos"], "r": float(z.get("r", 54.0))})

	for od: Dictionary in data.get("objects", []):
		var o := WorldObject.new()
		o.id = str(od.get("id", ""))
		o.kind = str(od.get("kind", ""))
		o.label = str(od.get("label", o.kind.to_upper()))
		o.pos = od["pos"]
		o.impact_pos = od.get("impact_pos", o.pos)
		o.radius = float(od.get("radius", 44.0))
		o.effect = (od.get("effect", {}) as Dictionary).duplicate(true)
		objects.append(o)

func _norm_role(r: String) -> String:
	if r == "fundibulario": return "fundeiro"
	return r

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
			f.max_hp = 108.0; f.weapon = WeaponKind.FALCATA
		"lanceiro":
			f.max_hp = 118.0; f.weapon = WeaponKind.SPEAR
		"fundeiro":
			f.max_hp = 80.0; f.ammo = 20
		"legionario":
			f.max_hp = 110.0; f.weapon = WeaponKind.FALCATA
		"velite":
			f.max_hp = 76.0; f.ammo = 4; f.weapon = WeaponKind.SPEAR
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

func nearest_interactable_for_hero() -> Dictionary:
	if hero == null or not hero.alive or hero.extracted: return {}
	for o in objects:
		if o.kind == "withdrawal":
			var can_extract := bool(stats.get("cart_captured", false)) or (int(stats.get("rom_dead", 0)) + int(stats.get("rom_routed", 0)) >= (4 if cart == null else 8))
			if hero.pos.distance_to(o.pos) <= o.radius and can_extract:
				return {"kind": o.kind, "label": o.label, "pos": o.pos, "obj": o}
			continue
		if not o.used and hero.pos.distance_to(o.pos) <= o.radius:
			return {"kind": o.kind, "label": o.label, "pos": o.pos, "obj": o}
	if cart != null and not cart.captured and not cart.escaped and hero.pos.distance_to(cart.pos) <= 44.0:
		if _count_side_near(cart.pos, 52.0, "rom") < 2:
			return {"kind": "cart", "label": "CART", "pos": cart.pos, "obj": null}
	return {}

## Allows Mode A players to press [E] to trigger a trap/object right beside any selected Lusitanian squad!
func try_squad_interact(squads: Array) -> bool:
	for sq: Squad in squads:
		if sq.alive_count() == 0: continue
		var sc := sq.centroid()
		for o in objects:
			if o.used or o.kind == "withdrawal": continue
			if sc.distance_to(o.pos) <= o.radius + 16.0:
				_activate_world_object(o, sq.alive_members()[0])
				return true
	return false

# ─────────────────────────── Tactical Commands (Both Modes A & B!) ───────────────────────────

func selected_squads() -> Array[Squad]:
	var out: Array[Squad] = []
	if control_mode == ControlMode.MODE_A_TACTICAL and hero_squad != null and hero_squad.selected and hero_squad.alive_count() > 0:
		out.append(hero_squad)
	for sq in lus_squads:
		if sq.selected and sq.alive_count() > 0:
			out.append(sq)
	return out

func select_all() -> void:
	for sq in lus_squads:
		if sq.alive_count() > 0: sq.selected = true
	if control_mode == ControlMode.MODE_A_TACTICAL and hero_squad != null and hero_squad.alive_count() > 0:
		hero_squad.selected = true

func select_squad_key(k: int, additive: bool) -> void:
	if not additive:
		for sq in lus_squads: sq.selected = false
		if hero_squad != null: hero_squad.selected = false
	if k < 0 or (k == 4 and lus_squads.size() == 3):
		select_all()
		return
	if k == 0 and control_mode == ControlMode.MODE_A_TACTICAL and hero_squad != null:
		hero_squad.selected = not hero_squad.selected if additive else true
		return
	for sq in lus_squads:
		if sq.key == k:
			sq.selected = not sq.selected if additive else true
			return

func _ack_squads(squads: Array) -> Dictionary:
	var ids: Array[int] = []
	var origins: Array[Vector2] = []
	for sq: Squad in squads:
		if sq.alive_count() == 0: continue
		sq.order_pulse_t = 0.65
		ids.append(sq.id)
		origins.append(sq.centroid())
		for m in sq.alive_members():
			m.order_ack_t = 0.48
	return {"ids": ids, "origins": origins}

func cmd_follow_hero(squads: Array) -> void:
	if hero == null or not hero.alive: return
	var active: Array[Squad] = []
	for sq: Squad in squads:
		if sq == hero_squad or sq.alive_count() == 0: continue
		sq.order = "follow"
		sq.target_squad = null
		active.append(sq)
	if not active.is_empty():
		var ack := _ack_squads(active)
		sfx_requested.emit("order", hero.pos)
		order_feedback.emit(hero.pos, "follow")
		order_issued.emit({
			"kind": "follow",
			"pos": hero.pos,
			"heading": hero.heading,
			"squad_ids": ack["ids"],
			"origins": ack["origins"],
		})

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
	var ok_squads: Array[Squad] = []
	var dest_pts: Array[Vector2] = []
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
		for m in sq.alive_members():
			m.target = null
			m.retreating = false
		ok_squads.append(sq)
		dest_pts.append(chk["point"])
	if not ok_squads.is_empty():
		var ack := _ack_squads(ok_squads)
		var kind := "defend" if is_defend else "move"
		sfx_requested.emit("order_done" if is_defend else "order", dest)
		order_feedback.emit(dest, kind)
		order_issued.emit({
			"kind": kind,
			"pos": dest,
			"heading": h,
			"squad_ids": ack["ids"],
			"origins": ack["origins"],
			"dests": dest_pts,
		})
		return true
	sfx_requested.emit("invalid", dest)
	return false

func cmd_attack_area(squads: Array, at_pos: Vector2) -> bool:
	if squads.is_empty(): return false
	var tgt := _nearest_roman_squad(at_pos, 320.0)
	if tgt == null:
		return cmd_move_or_defend(squads, at_pos, NAN, false)
	var active: Array[Squad] = []
	for sq: Squad in squads:
		if sq.alive_count() == 0: continue
		sq.order = "attack"
		sq.target_squad = tgt
		sq.goal_anchor = tgt.centroid()
		sq.path = nav.find_path(sq.centroid(), tgt.centroid())
		sq.path_i = 0
		for m in sq.alive_members():
			m.retreating = false
		active.append(sq)
	var ack := _ack_squads(active)
	var tc := tgt.centroid()
	sfx_requested.emit("horn", tc)
	order_feedback.emit(tc, "attack")
	order_issued.emit({
		"kind": "attack",
		"pos": tc,
		"heading": atan2(tc.y - active[0].centroid().y, tc.x - active[0].centroid().x) if not active.is_empty() else 0.0,
		"squad_ids": ack["ids"],
		"origins": ack["origins"],
	})
	return true

func _nearest_exit_for(p: Vector2) -> Vector2:
	if exits.is_empty(): return withdrawal_pos
	var best: Vector2 = exits[0]["center"]
	var bd2 := p.distance_squared_to(best)
	for ex in exits:
		var c: Vector2 = ex["center"]
		var d2 := p.distance_squared_to(c)
		if d2 < bd2:
			bd2 = d2; best = c
	return best

func _inside_any_exit(p: Vector2) -> bool:
	for ex in exits:
		var r: Rect2 = ex.get("rect", Rect2())
		if r.size.x > 0.0 and r.has_point(p):
			return true
		if p.distance_to(ex["center"]) < 44.0:
			return true
	return p.distance_to(withdrawal_pos) < 44.0

func cmd_retreat(squads: Array) -> void:
	if squads.is_empty(): return
	var active: Array[Squad] = []
	var lead_exit := withdrawal_pos
	for sq: Squad in squads:
		if sq.alive_count() == 0: continue
		var sc := sq.centroid()
		var ex_pt := _nearest_exit_for(sc)
		if active.is_empty(): lead_exit = ex_pt
		sq.order = "retreat"
		sq.target_squad = null
		sq.goal_anchor = ex_pt
		sq.anchor = sc
		sq.path = nav.find_path(sc, ex_pt)
		sq.path_i = 0
		for m in sq.alive_members():
			m.target = null
			m.retreating = true
			m.flee_path = nav.find_path(m.pos, ex_pt)
			m.flee_i = 0
		active.append(sq)
	if not active.is_empty():
		var ack := _ack_squads(active)
		sfx_requested.emit("disengage", active[0].centroid())
		order_feedback.emit(lead_exit, "retreat")
		order_issued.emit({
			"kind": "retreat",
			"pos": lead_exit,
			"heading": atan2(lead_exit.y - active[0].centroid().y, lead_exit.x - active[0].centroid().x),
			"squad_ids": ack["ids"],
			"origins": ack["origins"],
		})

func cycle_formation(squads: Array) -> int:
	if squads.is_empty(): return Formation2D.FormationType.LINE
	var nxt := (int(squads[0].formation) + 1) % 3
	var all_slots := PackedVector2Array()
	var active: Array[Squad] = []
	for sq: Squad in squads:
		if sq.alive_count() == 0: continue
		sq.formation = nxt
		var sl := _compute_spaced_slots(sq.alive_count(), sq.centroid(), sq.heading, nxt)
		for p in sl: all_slots.append(p)
		active.append(sq)
	if not active.is_empty():
		var ack := _ack_squads(active)
		sfx_requested.emit("order_done", active[0].centroid())
		order_feedback.emit(active[0].centroid(), "form")
		order_issued.emit({
			"kind": "form",
			"pos": active[0].centroid(),
			"heading": active[0].heading,
			"form": nxt,
			"slots": all_slots,
			"squad_ids": ack["ids"],
			"origins": ack["origins"],
		})
	return nxt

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

	if control_mode == ControlMode.MODE_B_HYBRID and hero != null and hero.alive and not hero.extracted:
		_step_hero_direct(dt)

	_ai_acc += dt
	if _ai_acc >= 0.15:
		_ai_acc = 0.0
		_update_terrain_flags()
		_ai_tick()

	_step_cart(dt)
	if control_mode == ControlMode.MODE_A_TACTICAL and hero_squad != null:
		_step_squad(hero_squad, dt)
	for sq in lus_squads:
		_step_squad(sq, dt)
	for sq in rom_squads:
		_step_squad(sq, dt)

	_step_fighters(dt)
	_step_projectiles(dt)
	_check_end()

func _update_terrain_flags() -> void:
	for f in fighters:
		if not f.alive or f.extracted: continue
		var t := map.world_to_tile(f.pos)
		var tk := map.tile_kind(t.x, t.y)
		f.in_ford = (tk == EaglesRoadMap.TileKind.FORD)
		f.on_high_ground = (map.elevation_at(f.pos) >= 2)

		# Ambush concealment for Lusitanians in groves / high forest cover
		if f.side == "lus":
			var in_grove := map.cover_at(f.pos) >= 0.45
			if not in_grove:
				for z in ambush_zones:
					if f.pos.distance_squared_to(z["pos"]) <= float(z["r"]) * float(z["r"]):
						in_grove = true; break
			var quiet := not f.running and f.strike_anim_t <= 0.0 and f.windup_t <= 0.0 and f.cooldown_t <= 0.25
			var rom_too_close := _count_side_near(f.pos, 56.0, "rom") > 0
			var was_hidden := f.concealed
			f.concealed = in_grove and quiet and not rom_too_close
			if f.concealed:
				f.ambush_ready = true
				f.ambush_grace_t = 2.4
			elif was_hidden:
				f.ambush_grace_t = maxf(f.ambush_grace_t, 2.2)
		else:
			f.concealed = false

		# Coiled combat ready stance when enemy is within 108px
		var foe_side := "rom" if f.side == "lus" else "lus"
		f.in_combat = (not f.panicking) and _count_side_near(f.pos, 108.0, foe_side) > 0

# ─────────────────────────── Viriato Direct Action Feel (Mode B) ───────────────────────────

func _step_hero_direct(dt: float) -> void:
	var h := hero
	h.cooldown_t = maxf(0.0, h.cooldown_t - dt)
	h.strike_anim_t = maxf(0.0, h.strike_anim_t - dt)
	h.hit_flash_t = maxf(0.0, h.hit_flash_t - dt)
	h.hit_recoil_t = maxf(0.0, h.hit_recoil_t - dt)
	h.block_recoil_t = maxf(0.0, h.block_recoil_t - dt)
	h.parry_flash_t = maxf(0.0, h.parry_flash_t - dt)
	h.stagger_t = maxf(0.0, h.stagger_t - dt)
	h.dodge_t = maxf(0.0, h.dodge_t - dt)
	h.dodge_cd = maxf(0.0, h.dodge_cd - dt)
	h.order_ack_t = maxf(0.0, h.order_ack_t - dt)
	h.combo_reset_t = maxf(0.0, h.combo_reset_t - dt)
	if h.ambush_grace_t > 0.0:
		h.ambush_grace_t = maxf(0.0, h.ambush_grace_t - dt)
		if h.ambush_grace_t <= 0.0 and not h.concealed:
			h.ambush_ready = false
	if h.combo_reset_t <= 0.0:
		h.combo_step = 0
	h.lunge_off = h.lunge_off.lerp(Vector2.ZERO, 1.0 - exp(-dt * 18.0))
	h.knock_off = h.knock_off.lerp(Vector2.ZERO, 1.0 - exp(-dt * 12.0))

	var to_aim := input_aim_world - h.pos
	if to_aim.length_squared() > 4.0:
		h.aim_dir = to_aim.normalized()
		h.heading = atan2(h.aim_dir.y, h.aim_dir.x)
		h.facing_left = h.aim_dir.x < 0.0

	if _want_interact:
		_want_interact = false
		_try_hero_interact()

	_buf_attack_t = maxf(0.0, _buf_attack_t - dt)
	_buf_throw_t = maxf(0.0, _buf_throw_t - dt)
	_buf_dodge_t = maxf(0.0, _buf_dodge_t - dt)

	if _buf_dodge_t > 0.0 and h.dodge_cd <= 0.0 and h.stamina >= 16.0 and h.stagger_t <= 0.0:
		_buf_dodge_t = 0.0
		h.dodge_t = 0.21
		h.dodge_cd = 0.62
		h.stamina -= 16.0
		h.dodge_dir = input_move.normalized() if input_move.length_squared() > 0.05 else -h.aim_dir
		fx_requested.emit({"kind": "dust", "pos": h.pos, "dir": -h.dodge_dir, "scale": 1.25})
		sfx_requested.emit("disengage", h.pos)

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

	if _buf_attack_t > 0.0 and h.cooldown_t <= 0.0 and h.windup_t <= 0.0 and h.stagger_t <= 0.0 and h.dodge_t <= 0.0:
		_buf_attack_t = 0.0
		h.blocking = false
		h.windup_weapon = h.weapon
		h.windup_dir = h.aim_dir
		if h.weapon == WeaponKind.FALCATA:
			h.windup_heavy = (h.combo_step == 2)
			h.windup_max = 0.13 if h.windup_heavy else 0.08
			h.windup_t = h.windup_max
			h.stamina = maxf(0.0, h.stamina - (10.0 if h.windup_heavy else 6.0))
		else:
			h.windup_heavy = false
			h.windup_max = 0.11
			h.windup_t = h.windup_max
			h.stamina = maxf(0.0, h.stamina - 8.0)

	if h.windup_t > 0.0:
		h.windup_t -= dt
		if h.windup_t <= 0.0:
			_execute_hero_melee()

	if _buf_throw_t > 0.0 and h.ammo > 0 and h.cooldown_t <= 0.0 and h.stagger_t <= 0.0:
		_buf_throw_t = 0.0
		h.ammo -= 1
		h.cooldown_t = 0.42
		h.strike_anim_t = 0.24
		h.strike_dir = h.aim_dir
		h.lunge_off = h.aim_dir * 6.0
		var is_ambush := h.ambush_ready
		h.ambush_ready = false
		var p := Projectile.new()
		p.from = h.pos
		p.pos = h.pos + h.aim_dir * 8.0
		p.vel = h.aim_dir * (470.0 if h.on_high_ground else 425.0)
		p.side = "lus"
		p.kind = "javelin"
		p.dmg = (64.0 if h.on_high_ground else 58.0) * (1.35 if is_ambush else 1.0)
		p.high_ground = h.on_high_ground
		p.ambush_shot = is_ambush
		p.max_t = 0.78 if h.on_high_ground else 0.65
		p.arc_h = 12.0
		p.attacker = h
		projectiles.append(p)
		sfx_requested.emit("sling", h.pos)
		fx_requested.emit({"kind": "thrust", "pos": h.pos + h.aim_dir * 12.0, "dir": h.aim_dir, "scale": 1.25})

	var desired_v := Vector2.ZERO
	if h.dodge_t > 0.0:
		desired_v = h.dodge_dir * 260.0
		h.running = true
	elif h.stagger_t <= 0.0:
		var mv := input_move
		if mv.length_squared() > 0.01:
			mv = mv.normalized()
			var sprinting := input_sprint and not h.blocking and h.stamina > 8.0
			var sp := 165.0 if sprinting else (64.0 if h.blocking else 114.0)
			if h.wounded: sp *= 0.88
			sp *= map.speed_factor_at(h.pos)
			if h.in_ford: sp *= 0.84
			desired_v = mv * sp
			h.running = sprinting
			if sprinting:
				h.stamina = maxf(0.0, h.stamina - 16.0 * dt)
				h.foot_dust_t += dt
				if h.foot_dust_t >= 0.15:
					h.foot_dust_t = 0.0
					fx_requested.emit({"kind": "splash" if h.in_ford else "dust", "pos": h.pos, "dir": -mv, "scale": 0.72})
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
		h.anim_t += dt * (9.8 if h.running else 6.6)
		if h.in_ford and int(h.anim_t * 3.0) % 7 == 0 and h.foot_dust_t <= 0.0:
			fx_requested.emit({"kind": "splash", "pos": h.pos, "dir": -h.vel.normalized(), "scale": 0.55})

func _execute_hero_melee() -> void:
	var h := hero
	var dir := h.windup_dir
	var is_spear := (h.windup_weapon == WeaponKind.SPEAR)
	var reach := 58.0 if is_spear else (44.0 if h.windup_heavy else 37.0)
	var half_cone := 0.50 if is_spear else (1.14 if h.windup_heavy else 0.96)
	var base_dmg := 42.0 if is_spear else (54.0 if h.windup_heavy else (34.0 if h.combo_step == 1 else 30.0))
	if h.on_high_ground: base_dmg *= 1.15
	var is_ambush := h.ambush_ready
	if is_ambush:
		base_dmg *= 1.40
		h.ambush_ready = false

	h.strike_anim_t = 0.26
	h.strike_dir = dir
	h.cooldown_t = 0.33 if is_spear else (0.37 if h.windup_heavy else 0.23)
	h.lunge_off = dir * (13.0 if is_spear else (15.0 if h.windup_heavy else 9.0))
	h.pos = _slide_passable(h.pos, h.pos + dir * (8.0 if h.windup_heavy else 5.0))

	if not is_spear:
		h.combo_step = (h.combo_step + 1) % 3
		h.combo_reset_t = 0.95

	var fx_kind := "hero_spear" if is_spear else ("hero_heavy" if h.windup_heavy else "hero_slash")
	fx_requested.emit({"kind": fx_kind, "pos": h.pos + dir * (reach * 0.45), "dir": dir, "scale": 1.38 if h.windup_heavy else 1.12, "flip": h.combo_step == 2, "ambush": is_ambush})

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
		var blocked := from_front and f.role == "legionario" and f.stagger_t <= 0.0 and not f.panicking and not h.windup_heavy and not is_spear
		var dmg := base_dmg * (0.36 if blocked else (0.85 if (from_front and is_spear) else 1.25))
		if f.stagger_t > 0.0:
			dmg *= 1.50
		if f.in_ford:
			dmg *= 1.12

		var kb := 18.0 if h.windup_heavy else (15.0 if is_spear else 10.0)
		if blocked:
			f.knock_off += dir * 5.0
			f.block_recoil_t = 0.20
			fx_requested.emit({"kind": "shield_block", "pos": (h.pos + f.pos) * 0.5, "dir": dir, "scale": 1.15})
			sfx_requested.emit("shield_block", f.pos)
		else:
			f.knock_off += dir * kb
			f.pos = _slide_passable(f.pos, f.pos + dir * (kb * 0.48))
			f.stagger_t = maxf(f.stagger_t, 0.52 if h.windup_heavy else 0.28)
			f.windup_t = 0.0
			var mor_hit := 18.0 if is_ambush else (14.0 if h.windup_heavy or not from_front else 7.0)
			_shock_morale(f, mor_hit)
			if is_ambush:
				stats["ambush_strikes"] += 1
			fx_requested.emit({"kind": "flank_crit" if (h.windup_heavy or is_ambush or not from_front) else "slash", "pos": (h.pos + f.pos) * 0.5, "dir": dir, "scale": 1.3 if h.windup_heavy else 1.05})
			sfx_requested.emit("crit_cleave" if (h.windup_heavy or is_ambush) else "clash", f.pos)
		_damage_fighter(f, dmg, h, dir)
		if is_spear:
			break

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
		order_issued.emit({"kind": "interact", "subkind": "cart", "pos": cart.pos, "heading": 0.0, "squad_ids": [], "origins": [hero.pos]})
		return
	var obj: WorldObject = hit["obj"]
	if obj != null:
		_activate_world_object(obj, hero)

func _activate_world_object(obj: WorldObject, actor: Fighter) -> void:
	if obj.kind == "withdrawal":
		if actor != null and actor.is_hero:
			actor.extracted = true
			stats["lus_extracted"] += 1
			sfx_requested.emit("disengage", obj.pos)
			order_issued.emit({"kind": "interact", "subkind": "withdrawal", "pos": obj.pos, "heading": PI, "squad_ids": [], "origins": [actor.pos]})
		return
	if obj.used: return
	obj.used = true
	obj.active_t = 2.0
	order_issued.emit({"kind": "interact", "subkind": obj.kind, "pos": obj.pos, "heading": 0.0, "squad_ids": [], "origins": [actor.pos if actor != null else obj.pos]})

	if obj.kind == "javelins":
		if hero != null and hero.alive:
			hero.ammo = mini(8, hero.ammo + 4)
			hero.stamina = 100.0
			hero.hp = minf(hero.max_hp, hero.hp + 22.0)
		fx_requested.emit({"kind": "order_complete", "pos": obj.pos, "dir": Vector2.UP, "scale": 1.15})
		sfx_requested.emit("loot", obj.pos)
	elif obj.kind == "log_trap":
		stats["trap_sprung"] = true
		var impact_pt := obj.impact_pos
		fx_requested.emit({"kind": "trap_trigger", "pos": impact_pt, "dir": Vector2.DOWN, "scale": 1.65})
		sfx_requested.emit("trap_snap", impact_pt)
		if cart != null and cart.pos.distance_to(impact_pt) < 88.0:
			cart.stalled_t = float(obj.effect.get("stall_s", 14.0))
		for f in fighters:
			if f.side == "rom" and f.alive and f.pos.distance_to(impact_pt) <= 84.0:
				var push := (f.pos - impact_pt).normalized()
				f.knock_off += push * 18.0
				f.stagger_t = 1.75
				f.windup_t = 0.0
				_shock_morale(f, 26.0)
				_damage_fighter(f, 40.0, actor, push)
	elif obj.kind == "rock_trap":
		stats["rock_trap_sprung"] = true
		var impact_pt := obj.impact_pos
		fx_requested.emit({"kind": "rock_avalanche", "pos": impact_pt, "dir": Vector2.DOWN, "scale": 1.75})
		sfx_requested.emit("trap_snap", impact_pt)
		if cart != null and cart.pos.distance_to(impact_pt) < 92.0:
			cart.stalled_t = float(obj.effect.get("stall_s", 16.0))
		for f in fighters:
			if f.side == "rom" and f.alive and f.pos.distance_to(impact_pt) <= 88.0:
				var push := (f.pos - impact_pt).normalized()
				f.knock_off += push * 20.0
				f.stagger_t = 1.95
				f.windup_t = 0.0
				_shock_morale(f, 28.0)
				_damage_fighter(f, 44.0, actor, push)
	elif obj.kind == "brazier":
		stats["brazier_lit"] = true
		fx_requested.emit({"kind": "rally_wave", "pos": obj.pos, "dir": Vector2.UP, "scale": 1.65})
		sfx_requested.emit("rally", obj.pos)
		for sq in lus_squads:
			sq.morale = 100.0
			sq.wavering = false
			sq.routed = false
			for m in sq.alive_members():
				m.morale = 100.0
				m.wavering = false
				m.panicking = false
				m.stamina = 100.0
				m.hp = minf(m.max_hp, m.hp + 18.0)
		for rsq in rom_squads:
			if not rsq.routed:
				rsq.morale = maxf(0.0, rsq.morale - 12.0)

# ─────────────────────────── Systemic Morale & Wolf-Guerrilla Breaking ───────────────────────────

func _shock_morale(f: Fighter, amount: float) -> void:
	if f == null or not f.alive or f.extracted or f.is_hero: return
	f.morale = clampf(f.morale - amount, 0.0, 100.0)
	if f.group != null:
		f.group.morale = clampf(f.group.morale - amount * 0.48, 0.0, 100.0)
	_evaluate_fighter_composure(f)

func _evaluate_fighter_composure(f: Fighter) -> void:
	if f.is_hero or not f.alive or f.extracted or f.panicking: return
	var eff_m := f.morale * 0.65 + (f.group.morale * 0.35 if f.group != null else f.morale * 0.35)
	f.wavering = eff_m < 44.0
	if eff_m < 17.0:
		_trigger_fighter_panic(f)

func _trigger_fighter_panic(f: Fighter) -> void:
	if f.panicking or f.is_hero: return
	f.panicking = true
	f.wavering = true
	f.target = null
	f.windup_t = 0.0
	f.blocking = false
	var exit_pt := roman_exit if f.side == "rom" else _nearest_exit_for(f.pos)
	f.flee_path = nav.find_path(f.pos, exit_pt)
	f.flee_i = 0
	var flee_dir := (exit_pt - f.pos).normalized()
	if not f.shield_dropped:
		f.shield_dropped = true
		fx_requested.emit({"kind": "shield_drop", "pos": f.pos, "dir": flee_dir, "side": f.side})
	fx_requested.emit({"kind": "morale_break", "pos": f.pos, "dir": flee_dir, "scale": 0.95})
	if f.side == "rom":
		stats["rom_panicked"] += 1
		# Contagion: nearby Romans seeing a comrade break lose nerve!
		for o in fighters:
			if o != f and o.side == "rom" and o.alive and not o.panicking and o.pos.distance_squared_to(f.pos) < 88.0 * 88.0:
				o.morale = maxf(0.0, o.morale - 9.0)
				o.wavering = o.morale < 44.0
	sfx_requested.emit("rout", f.pos)

# ─────────────────────────── Anti-Blob Squad & Duel AI ───────────────────────────

func _ai_tick() -> void:
	for f in fighters:
		f.attackers_count = 0
	for f in fighters:
		if f.alive and not f.extracted and not f.is_hero and f.target != null and f.target.alive and not f.target.extracted:
			f.target.attackers_count += 1

	# Individual isolation / encirclement morale pressure (wolves isolating stragglers!)
	for f in fighters:
		if not f.alive or f.extracted or f.is_hero or f.panicking: continue
		var foe_side := "rom" if f.side == "lus" else "lus"
		var allies := _count_side_near(f.pos, 64.0, f.side) - 1
		var foes := _count_side_near(f.pos, 72.0, foe_side)
		if foes >= 2 and allies <= 1:
			f.morale = maxf(0.0, f.morale - (4.6 if f.side == "rom" else 2.2))
		elif f.wounded and foes >= 1:
			f.morale = maxf(0.0, f.morale - 1.6)
		elif foes == 0 and not (f.group != null and f.group.routed):
			f.morale = minf(100.0, f.morale + 1.4)
		_evaluate_fighter_composure(f)

	# Roman squad awareness, morale, wavering & rout
	for rsq in rom_squads:
		var n := rsq.alive_count()
		if n == 0 or rsq.routed: continue
		var panicked_in_sq := 0
		for m in rsq.alive_members():
			if m.panicking: panicked_in_sq += 1
		if n <= 2:
			rsq.morale = maxf(0.0, rsq.morale - 2.6)
		rsq.wavering = rsq.morale < 45.0
		if n <= 1 or rsq.morale <= 18.0 or panicked_in_sq * 2 >= n:
			rsq.routed = true
			rsq.wavering = true
			rsq.order = "retreat"
			stats["rom_routed"] += n
			var ex := roman_exit
			rsq.path = nav.find_path(rsq.centroid(), ex)
			rsq.path_i = 0
			for m in rsq.alive_members():
				_trigger_fighter_panic(m)
			for other in rom_squads:
				if other != rsq and not other.routed and other.centroid().distance_to(rsq.centroid()) < 150.0:
					other.morale = maxf(0.0, other.morale - 18.0)
			continue

		var rc := rsq.centroid()
		var near_lus := _nearest_visible_lus_fighter(rc, 165.0)
		if near_lus != null:
			rsq.alerted = true
			rsq.order = "attack"
			rsq.anchor = near_lus.pos
			if rsq.path_i >= rsq.path.size() or rsq.path[rsq.path.size() - 1].distance_to(near_lus.pos) > 38.0:
				rsq.path = nav.find_path(rc, near_lus.pos)
				rsq.path_i = 0
		elif rsq.alerted and rsq.order == "attack":
			var far_lus := _nearest_visible_lus_fighter(rc, 340.0)
			if far_lus != null:
				rsq.anchor = far_lus.pos
				if rsq.path_i >= rsq.path.size() or rsq.path[rsq.path.size() - 1].distance_to(far_lus.pos) > 48.0:
					rsq.path = nav.find_path(rc, far_lus.pos)
					rsq.path_i = 0

	# Lusitanian squad follow-hero updates
	if hero != null and hero.alive and not hero.extracted:
		var f_idx := 0
		for sq in lus_squads:
			if sq.alive_count() == 0 or sq.order != "follow": continue
			var side_off := Vector2(-hero.aim_dir.y, hero.aim_dir.x) * (46.0 if f_idx % 2 == 0 else -46.0)
			var back_off := -hero.aim_dir * (38.0 + float(f_idx / 2) * 32.0)
			sq.anchor = nav.project_passable(hero.pos + side_off + back_off, hero.pos)
			sq.goal_anchor = sq.anchor
			sq.target_heading = hero.heading
			f_idx += 1

	# Squad cart capture & automatic withdrawal extraction at cairn
	for sq in lus_squads:
		if sq.alive_count() == 0: continue
		sq.wavering = sq.morale < 40.0
		var sc := sq.centroid()
		if cart != null and not cart.captured and not cart.escaped and sc.distance_to(cart.pos) < 42.0:
			if _count_side_near(cart.pos, 52.0, "rom") < 2:
				cart.captured = true
				cart.moving = false
				stats["cart_captured"] = true
				fx_requested.emit({"kind": "rally_wave", "pos": cart.pos, "dir": Vector2.UP, "scale": 1.3})
				sfx_requested.emit("loot", cart.pos)
		if sq.order == "retreat":
			var any_ext := false
			for m in sq.alive_members():
				if _inside_any_exit(m.pos):
					m.extracted = true
					stats["lus_extracted"] += 1
					any_ext = true
			if any_ext:
				sfx_requested.emit("order_done", sc)
	if hero_squad != null and hero != null and hero.alive and not hero.extracted:
		if hero_squad.order == "retreat" and _inside_any_exit(hero.pos):
			hero.extracted = true
			stats["lus_extracted"] += 1
			sfx_requested.emit("order_done", hero.pos)

func _step_cart(dt: float) -> void:
	if cart == null or cart.captured or cart.escaped: return
	if cart.stalled_t > 0.0:
		cart.stalled_t = maxf(0.0, cart.stalled_t - dt)
		cart.moving = false
		return
	var lus_near := _count_side_near(cart.pos, 48.0, "lus")
	var rom_fighting := false
	for rsq in rom_squads:
		if rsq.alerted and not rsq.routed and rsq.alive_count() > 0 and rsq.centroid().distance_to(cart.pos) < 95.0:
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
		var sp := 84.0 if sq.side == "lus" else 56.0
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
		# Panicking individuals break formation & follow navigable mountain path to exit!
		if f.panicking:
			f.target = null
			var exit_pt := roman_exit if f.side == "rom" else _nearest_exit_for(f.pos)
			if f.flee_path.is_empty():
				f.flee_path = nav.find_path(f.pos, exit_pt)
				f.flee_i = 0
			while f.flee_i < f.flee_path.size() and f.pos.distance_to(f.flee_path[f.flee_i]) < 24.0:
				f.flee_i += 1
			f.goal = f.flee_path[f.flee_i] if f.flee_i < f.flee_path.size() else exit_pt
			f.has_goal = true
			f.running = true
			f.retreating = true
			if (f.side == "lus" and _inside_any_exit(f.pos)) or f.pos.distance_to(exit_pt) < 34.0 or f.flee_i >= f.flee_path.size():
				f.extracted = true
				if f.side == "lus": stats["lus_extracted"] += 1
			continue
		if sq.order == "retreat":
			f.target = null
			var ex_pt := sq.goal_anchor
			if f.flee_path.is_empty():
				f.flee_path = nav.find_path(f.pos, ex_pt)
				f.flee_i = 0
			while f.flee_i < f.flee_path.size() and f.pos.distance_to(f.flee_path[f.flee_i]) < 24.0:
				f.flee_i += 1
			f.goal = f.flee_path[f.flee_i] if f.flee_i < f.flee_path.size() else ex_pt
			f.has_goal = true
			f.running = true
			f.retreating = true
			continue
		f.retreating = false

		var ranged := (f.role == "fundeiro" or (f.role == "velite" and f.ammo > 0))
		var search_r := (225.0 if f.on_high_ground else 200.0) if ranged else engage_r
		var foe := f.target
		var keep := foe != null and foe.alive and not foe.extracted and not foe.panicking and f.pos.distance_to(foe.pos) <= search_r * 1.15
		if not keep or ((tick_count + f.id) & 7) == 0:
			foe = _pick_duel_target(f, search_r, sq.target_squad)
			if foe != f.target:
				if f.target != null: f.target.attackers_count = maxi(0, f.target.attackers_count - 1)
				f.target = foe
				if foe != null: foe.attackers_count += 1

		if foe != null and sq.order != "move":
			var d := f.pos.distance_to(foe.pos)
			if ranged:
				var ideal_r := (190.0 if f.on_high_ground else 165.0) if f.role == "fundeiro" else 115.0
				if d > ideal_r:
					f.goal = foe.pos; f.has_goal = true; f.running = false
				elif d < 52.0:
					f.goal = nav.project_passable(f.pos + (f.pos - foe.pos).normalized() * 44.0, f.pos)
					f.has_goal = true; f.running = true
				else:
					f.has_goal = false
			else:
				var ideal_d := 34.0 if f.weapon == WeaponKind.SPEAR else 23.0
				var dir_from_foe := (f.pos - foe.pos).normalized() if d > 0.5 else Vector2.RIGHT
				var lat := Vector2(-dir_from_foe.y, dir_from_foe.x) * f.strafe_sign * 7.5
				# Wavering fighters hesitate & edge slightly back!
				if f.wavering:
					ideal_d += 6.0
				if d > ideal_d + 4.0:
					f.goal = foe.pos + dir_from_foe * ideal_d + lat
					f.has_goal = true
					f.running = (d > 58.0 or sq.order == "attack") and not f.wavering
				elif d < ideal_d - 4.0:
					f.goal = f.pos + dir_from_foe * 12.0 + lat
					f.has_goal = true; f.running = false
				else:
					f.has_goal = false
		else:
			f.goal = slots[k]
			var dist_slot := f.pos.distance_to(f.goal)
			f.has_goal = dist_slot > 5.0
			f.running = dist_slot > 42.0 or sq.order == "attack"

func _pick_duel_target(f: Fighter, max_r: float, pref_sq: Squad) -> Fighter:
	var best: Fighter = null
	var best_score := 1e9
	for o in fighters:
		if o.side == f.side or not o.alive or o.extracted: continue
		if f.side == "rom" and o.concealed and f.pos.distance_to(o.pos) > 58.0: continue
		var d := f.pos.distance_to(o.pos)
		if d > max_r: continue
		var score := d
		if o.panicking: score += 65.0
		var load := o.attackers_count - (1 if f.target == o else 0)
		if load >= 1: score += float(load) * 46.0
		if load >= 2: score += 120.0
		if pref_sq != null and o.group == pref_sq: score -= 24.0
		if o == f.target: score -= 10.0
		if score < best_score:
			best_score = score; best = o
	return best

func _step_fighters(dt: float) -> void:
	for i in fighters.size():
		var f := fighters[i]
		if not f.alive:
			if f.death_t > 0.0:
				f.death_t = maxf(0.0, f.death_t - dt)
				f.knock_off = f.knock_off.lerp(Vector2.ZERO, 1.0 - exp(-dt * 10.0))
			continue
		if f.extracted: continue
		if f.is_hero and control_mode == ControlMode.MODE_B_HYBRID:
			continue

		f.cooldown_t = maxf(0.0, f.cooldown_t - dt)
		f.strike_anim_t = maxf(0.0, f.strike_anim_t - dt)
		f.hit_flash_t = maxf(0.0, f.hit_flash_t - dt)
		f.hit_recoil_t = maxf(0.0, f.hit_recoil_t - dt)
		f.block_recoil_t = maxf(0.0, f.block_recoil_t - dt)
		f.parry_flash_t = maxf(0.0, f.parry_flash_t - dt)
		f.stagger_t = maxf(0.0, f.stagger_t - dt)
		f.detour_cd = maxf(0.0, f.detour_cd - dt)
		f.order_ack_t = maxf(0.0, f.order_ack_t - dt)
		if f.ambush_grace_t > 0.0:
			f.ambush_grace_t = maxf(0.0, f.ambush_grace_t - dt)
			if f.ambush_grace_t <= 0.0 and not f.concealed:
				f.ambush_ready = false
		f.lunge_off = f.lunge_off.lerp(Vector2.ZERO, 1.0 - exp(-dt * 16.0))
		f.knock_off = f.knock_off.lerp(Vector2.ZERO, 1.0 - exp(-dt * 11.0))

		# Wounded subtle blood drops while moving
		if f.wounded and f.vel.length_squared() > 140.0:
			f.bleed_t += dt
			if f.bleed_t >= 1.4:
				f.bleed_t = 0.0
				fx_requested.emit({"kind": "bleed_drop", "pos": f.pos, "dir": Vector2.ZERO, "scale": 0.6})

		if f.windup_t > 0.0:
			if f.stagger_t > 0.0 or f.panicking:
				f.windup_t = 0.0
			else:
				f.windup_t -= dt
				if f.windup_t <= 0.0:
					_resolve_ai_strike(f)

		var seek := Vector2.ZERO
		if f.has_goal and f.stagger_t <= 0.0 and f.windup_t <= 0.0:
			var to := f.goal - f.pos
			if to.length_squared() > 16.0:
				var sp := _fighter_speed(f) * map.speed_factor_at(f.pos)
				if f.in_ford and f.role == "legionario":
					sp *= 0.68
				seek = to.normalized() * sp

		var sep := _separation_vec(f, i)
		var desired := seek + sep
		var max_sp := _fighter_speed(f) * 1.28
		if desired.length() > max_sp:
			desired = desired.normalized() * max_sp
		f.vel = f.vel.lerp(desired, 1.0 - exp(-dt * 12.0))

		var np := _slide_passable(f.pos, f.pos + f.vel * dt)
		var moved := f.pos.distance_to(np)
		f.pos = np
		if moved > 0.08:
			var cadence := 11.5 if f.panicking else (8.4 if f.running else 6.0)
			f.anim_t += dt * cadence
			if (f.panicking or f.retreating or f.in_ford):
				f.foot_dust_t += dt
				if f.foot_dust_t >= (0.20 if f.panicking else 0.34):
					f.foot_dust_t = 0.0
					fx_requested.emit({"kind": "splash" if f.in_ford else "dust", "pos": f.pos, "dir": -f.vel.normalized(), "scale": 0.68 if f.panicking else 0.55})

		if f.panicking and f.vel.length_squared() > 25.0:
			f.heading = atan2(f.vel.y, f.vel.x)
		elif f.target != null and f.target.alive and f.pos.distance_squared_to(f.target.pos) < 160.0 * 160.0:
			var tv := f.target.pos - f.pos
			f.heading = lerp_angle(f.heading, atan2(tv.y, tv.x), 1.0 - exp(-dt * 10.0))
		elif f.vel.length_squared() > 25.0:
			f.heading = lerp_angle(f.heading, atan2(f.vel.y, f.vel.x), 1.0 - exp(-dt * 8.0))
		elif f.group != null:
			f.heading = lerp_angle(f.heading, f.group.heading, 1.0 - exp(-dt * 6.0))
		f.facing_left = cos(f.heading) < 0.0

		if f.target != null and f.target.alive and not f.target.extracted and not f.panicking and f.stagger_t <= 0.0 and f.windup_t <= 0.0 and f.cooldown_t <= 0.0:
			_try_start_ai_attack(f)

	# Hard positional depenetration pass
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
				var push := (diff / d) * ((HARD_MIN_DIST - d) * 0.52)
				if not (a.is_hero and control_mode == ControlMode.MODE_B_HYBRID):
					a.pos = _slide_passable(a.pos, a.pos - push)
				if not (b.is_hero and control_mode == ControlMode.MODE_B_HYBRID):
					b.pos = _slide_passable(b.pos, b.pos + push)

func _try_start_ai_attack(f: Fighter) -> void:
	var t := f.target
	var d := f.pos.distance_to(t.pos)
	var is_ranged := (f.role == "fundeiro" or (f.role == "velite" and f.ammo > 0))
	if is_ranged:
		var max_r := (225.0 if f.on_high_ground else 185.0) if f.role == "fundeiro" else 130.0
		if d <= max_r and d >= 34.0:
			f.ammo -= 1
			f.cooldown_t = (1.60 if f.role == "fundeiro" else 1.95) * (1.28 if f.wavering else 1.0) * rng.randf_range(0.88, 1.15)
			f.strike_anim_t = 0.24
			var lead := t.pos + t.vel * 0.18 + Vector2(rng.randf_range(-8.0, 8.0), rng.randf_range(-8.0, 8.0))
			var dir := (lead - f.pos).normalized()
			f.strike_dir = dir
			var is_amb := f.ambush_ready
			f.ambush_ready = false
			var p := Projectile.new()
			p.from = f.pos
			p.pos = f.pos + dir * 6.0
			p.vel = dir * ((285.0 if f.on_high_ground else 255.0) if f.role == "fundeiro" else 290.0)
			p.side = f.side
			p.kind = "sling" if f.role == "fundeiro" else "javelin"
			p.dmg = (26.0 if f.on_high_ground else 22.0) if f.role == "fundeiro" else 24.0
			if is_amb: p.dmg *= 1.35
			p.high_ground = f.on_high_ground
			p.ambush_shot = is_amb
			p.max_t = clampf(d / p.vel.length() + 0.18, 0.25, 1.05)
			p.arc_h = 24.0 if f.role == "fundeiro" else 14.0
			p.attacker = f
			projectiles.append(p)
			sfx_requested.emit("sling", f.pos)
		return

	var reach := 40.0 if f.weapon == WeaponKind.SPEAR else 29.0
	if d <= reach:
		f.windup_max = WINDUP_S * (1.22 if f.wavering else 1.0)
		f.windup_t = f.windup_max
		f.windup_target = t
		f.windup_dir = (t.pos - f.pos).normalized() if d > 0.5 else Vector2(cos(f.heading), sin(f.heading))
		f.heading = atan2(f.windup_dir.y, f.windup_dir.x)
		f.facing_left = f.windup_dir.x < 0.0

func _resolve_ai_strike(f: Fighter) -> void:
	var t := f.windup_target
	f.windup_target = null
	f.strike_anim_t = 0.24
	f.strike_dir = f.windup_dir
	f.cooldown_t = (0.92 if f.side == "lus" else 1.12) * (1.25 if f.wavering else 1.0) * rng.randf_range(0.85, 1.15)
	f.lunge_off = f.windup_dir * (8.5 if f.weapon == WeaponKind.SPEAR else 6.8)
	if t == null or not t.alive or t.extracted: return
	var reach := 44.0 if f.weapon == WeaponKind.SPEAR else 33.0
	if f.pos.distance_to(t.pos) > reach: return
	if t.dodge_t > 0.0:
		return

	var dir := (t.pos - f.pos).normalized()
	var dmg := rng.randf_range(18.0, 26.0) if f.side == "lus" else rng.randf_range(13.0, 20.0)
	if f.role == "espadeiro": dmg *= 1.12    # Falcata heavy cleave bite
	if f.role == "lanceiro": dmg *= 1.08     # Spear piercing power
	if f.is_officer: dmg *= 1.25
	if f.is_hero: dmg *= 1.45
	if f.on_high_ground and not t.on_high_ground: dmg *= 1.15
	var is_ambush := f.ambush_ready
	if is_ambush:
		dmg *= 1.40
		f.ambush_ready = false
		stats["ambush_strikes"] += 1

	# Viriato active directional Caetra block & PERFECT PARRY
	if t.is_hero and t.blocking:
		var block_dot := t.aim_dir.dot(-dir)
		if block_dot > 0.25:
			if t.block_hold_t <= PARRY_WINDOW_S:
				stats["hero_parries"] += 1
				t.stamina = minf(100.0, t.stamina + 20.0)
				t.parry_flash_t = 0.28
				f.stagger_t = 1.50
				f.knock_off -= dir * 18.0
				f.hit_dir = -dir
				f.hit_recoil_t = 0.26
				f.pos = _slide_passable(f.pos, f.pos - dir * 10.0)
				_shock_morale(f, 16.0)
				fx_requested.emit({"kind": "parry", "pos": (f.pos + t.pos) * 0.5, "dir": t.aim_dir, "scale": 1.55})
				sfx_requested.emit("rally", t.pos)
				return
			else:
				t.stamina = maxf(0.0, t.stamina - 8.0)
				t.knock_off += dir * 4.5
				t.block_recoil_t = 0.20
				fx_requested.emit({"kind": "shield_block", "pos": (f.pos + t.pos) * 0.5, "dir": dir, "scale": 1.15})
				sfx_requested.emit("shield_block", t.pos)
				_damage_fighter(t, dmg * 0.14, f, dir)
				return

	var t_fwd := Vector2(cos(t.heading), sin(t.heading))
	var dot := t_fwd.dot(-dir)
	var mid := (f.pos + t.pos) * 0.5
	if dot < 0.25 or is_ambush:
		dmg *= 1.38
		t.knock_off += dir * 10.0
		t.stagger_t = maxf(t.stagger_t, 0.28)
		_shock_morale(t, 18.0 if is_ambush else 12.0)
		fx_requested.emit({"kind": "flank_crit", "pos": mid, "dir": dir, "scale": 1.08})
		sfx_requested.emit("crit_cleave", mid)
	elif dot > 0.45 and t.role in ["legionario", "lanceiro", "espadeiro"] and t.stagger_t <= 0.0 and not t.panicking and f.weapon != WeaponKind.SPEAR and rng.randf() < 0.40:
		dmg *= 0.40
		t.knock_off += dir * 3.5
		t.block_recoil_t = 0.18
		fx_requested.emit({"kind": "shield_block", "pos": mid, "dir": dir, "scale": 0.92})
		sfx_requested.emit("shield_block", mid)
	else:
		t.knock_off += dir * (8.5 if f.weapon == WeaponKind.SPEAR else 6.0)
		if f.weapon == WeaponKind.SPEAR:
			t.pos = _slide_passable(t.pos, t.pos + dir * 4.0)
		fx_requested.emit({"kind": "thrust" if f.weapon == WeaponKind.SPEAR else "slash", "pos": mid, "dir": dir, "scale": 1.0})
		sfx_requested.emit("clash", mid)

	_damage_fighter(t, dmg, f, dir)

func _damage_fighter(t: Fighter, dmg: float, attacker: Fighter, dir: Vector2) -> void:
	if not t.alive or t.extracted: return
	t.hp -= dmg
	t.hit_flash_t = 0.14
	t.hit_recoil_t = 0.20
	t.hit_dir = dir
	if t.hp < t.max_hp * 0.42:
		t.wounded = true
	_shock_morale(t, dmg * 0.18)
	if t.hp <= 0.0:
		t.alive = false
		t.death_t = 0.30
		t.death_dir = dir
		t.knock_off = dir * 14.0
		t.pos = _slide_passable(t.pos, t.pos + dir * 7.0)
		if attacker != null:
			attacker.kills += 1
			if attacker.is_hero:
				stats["hero_kills"] += 1
		if t.group != null:
			t.group.morale = maxf(0.0, t.group.morale - 15.0)
			for m in t.group.alive_members():
				m.morale = maxf(0.0, m.morale - 9.0)
		fx_requested.emit({"kind": "kill", "pos": t.pos, "dir": dir, "scale": 1.4 if (t.is_officer or t.is_hero) else 1.05})
		sfx_requested.emit("kill_drop", t.pos)
		if t.side == "lus":
			stats["lus_dead"] += 1
			if t.is_hero and control_mode == ControlMode.MODE_B_HYBRID:
				control_mode = ControlMode.MODE_A_TACTICAL
		else:
			stats["rom_dead"] += 1
			if t.is_officer:
				for rsq in rom_squads:
					if not rsq.routed:
						rsq.morale = maxf(0.0, rsq.morale - 32.0)
						for m in rsq.alive_members():
							m.morale = maxf(0.0, m.morale - 22.0)
							_evaluate_fighter_composure(m)
				fx_requested.emit({"kind": "morale_break", "pos": t.pos, "dir": Vector2.UP, "scale": 1.55})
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
					f.block_recoil_t = 0.18
					fx_requested.emit({"kind": "shield_block", "pos": p.pos, "dir": dir, "scale": 1.15})
					sfx_requested.emit("shield_block", p.pos)
				else:
					if p.attacker != null and p.attacker.is_hero:
						stats["hero_throws_hit"] += 1
					if p.ambush_shot:
						stats["ambush_strikes"] += 1
						_shock_morale(f, 16.0)
					f.knock_off += dir * 11.0
					f.stagger_t = maxf(f.stagger_t, 0.36)
					fx_requested.emit({"kind": "flank_crit" if p.kind == "javelin" else "slash", "pos": p.pos, "dir": dir, "scale": 1.12})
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
		if not rsq.routed:
			for m in rsq.alive_members():
				if not m.panicking: rom_n += 1
	stats["lus_alive"] = lus_n
	stats["rom_alive"] = rom_n

	var rom_broken := int(stats.get("rom_dead", 0)) + int(stats.get("rom_routed", 0))
	var extract_win := allow_extract_victory and lus_n == 0 and int(stats.get("lus_extracted", 0)) > 0 and (
		(cart != null and cart.captured) or (cart == null and rom_broken >= 4)
	)
	if rom_n == 0 or (cart != null and cart.captured and rom_n <= 4) or extract_win:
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
			var c := i % 2
			var r := i / 2
			local = Vector2(16.0 - float(r) * 32.0, (float(c) - 0.5) * 36.0)
		else:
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
	if f.panicking: base *= 1.62
	elif f.retreating: base *= 1.54
	elif f.running: base *= 1.48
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
		if f.side == side and f.alive and not f.extracted and not f.panicking and f.pos.distance_squared_to(p) <= r2:
			n += 1
	return n

func _nearest_visible_lus_fighter(p: Vector2, max_d: float) -> Fighter:
	var best: Fighter = null; var bd2 := max_d * max_d
	for f in fighters:
		if f.side != "lus" or not f.alive or f.extracted: continue
		var d2 := p.distance_squared_to(f.pos)
		if f.concealed and d2 > 58.0 * 58.0: continue
		if d2 < bd2: bd2 = d2; best = f
	return best

func _nearest_roman_squad(p: Vector2, max_d: float) -> Squad:
	var best: Squad = null; var bd := max_d
	for rsq in rom_squads:
		if rsq.routed or rsq.alive_count() == 0: continue
		var d := rsq.centroid().distance_to(p)
		if d < bd: bd = d; best = rsq
	return best
