class_name Match
extends Node3D
## One ambush in the gorge. Places the Lusitanian bands (the player moves them freely, then starts), marches the
## Roman column with its cart down the road, runs Roman perception and reactions, combat, the boulder trap, cargo and
## the end of the raid. Dynamic content only: the world (terrain, vegetation) is built once by main.gd, so a restart
## is instant.

signal ended(stats: Dictionary)
signal hitstop(sec: float)   # a blow lands: the player view freezes for a moment
signal shook(strength: float, at: Vector3)

const SIGHT := 38.0
const SCOUT_SIGHT := 52.0
const HIDDEN_FACTOR := 0.2
const NOISE_RADIUS := 22.0
const COLUMN_SPEED := 1.5
const CART_GUARD_RADIUS := 5.0   # a living Roman this close to the cart stops any looting
const LOOT_TIME := 2.5           # seconds of work for one bundle

var valley: Valley
var terrain: Terrain
var nav: NavGrid
var troops: Troops
var sfx: Sfx
var seed_v := 1
var rng := RandomNumberGenerator.new()
var phase := "place"            # place | battle | end
var time := 0.0
var agents: Array[Agent] = []
var lus: Array[Squad] = []
var rom: Array[Squad] = []
var boulders: Array[Boulder] = []
var cart: Cart
var loose_bundles: Array[Node3D] = []
var signal_used := false
var officer_dead := false
var horn_played := false
var stats := {}
var _ai_t := 0.0
var _chain := []                 # [time, squad] pending alerts relayed by the horn
var _march: AudioStreamPlayer3D
var _loot := {}                  # squad -> seconds

func _init(p_valley: Valley, p_terrain: Terrain, p_nav: NavGrid, p_troops: Troops, p_sfx: Sfx) -> void:
	valley = p_valley; terrain = p_terrain; nav = p_nav; troops = p_troops; sfx = p_sfx
	name = "Match"

# ─────────── setup ───────────

func start_new(p_seed: int) -> void:
	for c in get_children(): c.queue_free()
	agents.clear(); lus.clear(); rom.clear(); boulders.clear(); loose_bundles.clear(); _chain.clear(); _loot.clear()
	seed_v = p_seed; rng.seed = p_seed
	phase = "place"; time = 0.0; signal_used = false; officer_dead = false; horn_played = false
	stats = {"secured": 0, "men_out": 0, "lus_dead": 0, "rom_dead": 0, "rom_escaped": 0, "cart_escaped": false, "lus_total": 0, "rom_total": 0}
	nav.compute_reach([Vector2(10.0, valley.road_z(10.0)), Vector2(Valley.GORGE_X, valley.road_z(Valley.GORGE_X)), Vector2(200.0, valley.road_z(200.0))])
	if "--navdump" in OS.get_cmdline_user_args(): nav.save_debug(OS.get_user_data_dir().path_join("navgrid.png"))
	_spawn_boulders()
	_spawn_band()
	_spawn_column()
	_march = AudioStreamPlayer3D.new(); _march.stream = sfx.looped("march"); _march.unit_size = 12.0; _march.max_distance = 150.0
	_march.volume_db = -3.0
	add_child(_march)

func _spawn_boulders() -> void:
	for i in Valley.LOOSE.size():
		var b := Boulder.new()
		add_child(b)
		b.setup(self, valley.loose_position(i) + Vector3(0, -0.2, 0), 1.7 + 0.15 * i, 0.9 * i + 0.4)
		boulders.append(b)

func _agent(side: String, role: String, outfit: String, at: Vector2, sq: Squad) -> Agent:
	var a := Agent.new()
	add_child(a)
	a.setup(self, side, role, troops.make_man(outfit, rng.randi()))
	a.squad = sq; a.index = sq.members.size(); sq.members.append(a)
	a.position = Vector3(at.x, terrain.height_at(at.x, at.y), at.y)
	agents.append(a)
	return a

func _spawn_band() -> void:
	var g := Valley.GORGE_X
	var defs := [
		["Lobos", 1, Vector2(g - 8.0, valley.stream_z(g - 8.0) + 13.0), ["warrior", "warrior", "warrior", "warrior", "warrior", "warrior"], true],
		["Ursos", 2, Vector2(g + 4.0, valley.foot(g + 4.0) - 30.0), ["warrior", "warrior", "warrior", "warrior", "warrior", "warrior"], false],
		["Fundibulários", 3, Vector2(g + 14.0, valley.stream_z(g + 14.0) + 22.0), ["slinger", "slinger", "slinger", "slinger", "slinger"], false],
	]
	for d in defs:
		var sq := Squad.new(); sq.name = d[0]; sq.side = "lus"; sq.key = d[1]; sq.speed = 1.6
		sq.leader = _valid_spot(d[2]); sq.heading = PI   # facing the road (south)
		var roles: Array = d[3]
		if d[4]: roles = ["viriato"] + roles
		for r in roles:
			var outfit: String = {"warrior": ["lanceiro", "espadeiro", "guerreiro"][rng.randi() % 3], "viriato": "chefe", "slinger": "fundeiro"}[r]
			_agent("lus", r, outfit, sq.leader, sq)
		for a in sq.members: a.position = _ground(sq.slot(a.index)); a.yaw = PI
		sq.start_count = sq.members.size()
		lus.append(sq)
	stats["lus_total"] = agents.size()

func _spawn_column() -> void:
	var head := 6.0 + rng.randf_range(-6.0, 8.0)
	var orders := [["P", "C", "S", "V"], ["V", "P", "S", "C"], ["P", "S", "C", "V"]]
	var layout: Array = orders[rng.randi() % orders.size()]
	var x := head
	# scouts ahead of everything
	var sc := _roman_squad("Batedores", x + 30.0, ["velite", "velite"], "velite")
	sc.scouts = true
	for k in layout:
		match k:
			"P": _roman_squad("Primeira", x, ["officer"] + _n("legionary", 8), "legionario"); x -= 13.0
			"S": _roman_squad("Segunda", x, _n("legionary", 8), "legionario"); x -= 12.0
			"V": _roman_squad("Vélites", x, _n("velite", 6), "velite"); x -= 10.0
			"C":
				cart = Cart.new(); add_child(cart); cart.setup(self, x); cart.speed = COLUMN_SPEED
				var esc := _roman_squad("Escolta", x - 5.0, _n("legionary", 3), "legionario")
				esc.escort = true; cart.escort = esc
				x -= 14.0
	stats["rom_total"] = agents.size() - int(stats["lus_total"])

static func _n(role: String, k: int) -> Array:
	var out := []
	for i in k: out.append(role)
	return out

func _roman_squad(nm: String, x: float, roles: Array, outfit: String) -> Squad:
	var sq := Squad.new(); sq.name = nm; sq.side = "rom"; sq.column = true; sq.speed = COLUMN_SPEED; sq.order = "march"
	sq.leader = Vector2(x, valley.road_z(x))
	sq.heading = atan2(2.0, valley.road_z(x + 2.0) - valley.road_z(x))
	for r in roles:
		var o: String = "centuriao" if r == "officer" else outfit
		var a := _agent("rom", r, o, sq.leader, sq)
		a.position = _ground(sq.slot(a.index)); a.yaw = sq.heading
	sq.start_count = sq.members.size()
	sq.set_path(_road_path(x))
	rom.append(sq)
	return sq

func _road_path(from_x: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	var x := from_x + 3.0
	while x < Valley.W + 26.0:
		p.append(Vector2(x, valley.road_z(x))); x += 3.0
	return p

func _ground(p: Vector2) -> Vector3:
	return Vector3(p.x, terrain.height_at(p.x, p.y), p.y)

## Nearest walkable point that keeps away from the road (deployment).
func _valid_spot(p: Vector2) -> Vector2:
	for r in range(0, 30):
		for k in 12:
			var q := p + Vector2.from_angle(k * TAU / 12.0) * r * 1.5
			if nav.reachable(q.x, q.y) and absf(q.y - valley.road_z(q.x)) > 6.0 and valley.water_mask(q.x, q.y) < 0.1 and on_field(q):
				return q
	return p

# ─────────── queries used by agents ───────────

func on_field(p: Vector2) -> bool:
	return p.x > -6.0 and p.x < Valley.W + 6.0 and p.y > -6.0 and p.y < Valley.H + 6.0

func downslope(p: Vector2) -> Vector2:
	var n := terrain.normal_at(p.x, p.y)
	var d := Vector2(n.x, n.z)
	return d.normalized() if d.length() > 0.01 else Vector2(0, 1)

func separation(a: Agent) -> Vector2:
	var push := Vector2.ZERO
	var p := a.p2()
	for o in agents:
		if o == a or not o.alive or o.gone: continue
		var d := p - o.p2()
		var l := d.length()
		var r := 0.85 if o.side == a.side else 1.2   # foes keep a sword's length: the duel stays readable
		if l < r and l > 0.001: push += d / l * (r - l)
	return push

func nearest_enemy(a: Agent, radius: float, prefer: Squad = null) -> Agent:
	var best: Agent = null
	var bd := radius
	var p := a.p2()
	for o in agents:
		if o.side == a.side or not o.alive or o.gone: continue
		if a.side == "rom" and o.squad.hidden: continue
		var d := p.distance_to(o.p2())
		if prefer != null and o.squad == prefer: d *= 0.6
		if d < bd: bd = d; best = o
	return best

func road_blocked(x: float) -> bool:
	for b in boulders:
		if b.state != "rest": continue
		var bp := Vector2(b.global_position.x, b.global_position.z)
		if absf(bp.x - x) < 3.2 and absf(bp.y - valley.road_z(bp.x)) < 3.4: return true
	return false

# ─────────── player commands ───────────

## The band that can work a boulder best: the nearest living warrior band that is not withdrawing (slingers cannot
## move a block). Used when the selected band cannot, so the click still does something sensible.
func lever_squad(b: Boulder, prefer: Squad = null) -> Squad:
	if prefer != null and prefer.count() > 0 and prefer.order != "retreat" and not prefer.worker().ranged: return prefer
	var best: Squad = null
	var bd := INF
	for sq in lus:
		if sq.count() == 0 or sq.order == "retreat" or sq.worker().ranged: continue
		var d := sq.centroid().distance_to(b.stand_point())
		if d < bd: bd = d; best = sq
	return best

## Seconds a band needs to walk to the boulder's lever point.
func walk_time(sq: Squad, to: Vector2) -> float:
	var path := nav.find_path(sq.centroid(), to)
	var d := 0.0
	var prev := sq.centroid()
	for q in path:
		d += prev.distance_to(q); prev = q
	return d / maxf(sq.speed, 0.5)

## What a boulder says about itself, and why a click on it would or would not work right now: [title, reason, colour key].
func boulder_status(b: Boulder, sq: Squad) -> Array:
	match b.state:
		"rolling": return ["Pedra a rolar", "", "busy"]
		"rest": return ["Pedra caída", "fica na estrada: os romanos têm de a contornar", "done"]
		"prying": return ["A soltar a pedra", "", "ok"]
	if phase == "place":
		return ["Pedra solta", "quando a coluna chegar, um bando de guerreiros pode soltá-la sobre a estrada", "busy"]
	if phase != "battle": return ["Pedra solta", "", "busy"]
	if sq == null or sq.count() == 0: return ["Pedra solta", "escolhe um bando (1–3)", "busy"]
	if sq.order == "retreat": return ["Pedra solta", "este bando está em retirada", "busy"]
	var lev := lever_squad(b, sq)
	if lev == null: return ["Pedra solta", "só guerreiros a podem soltar, e não há nenhum bando livre", "busy"]
	var t := int(round(walk_time(lev, b.stand_point()) + Boulder.PRY_TIME))
	if lev != sq:
		return ["Pedra solta", "fundibulários não a movem; clica para propor aos %s (~%d s) e confirma" % [lev.name, t], "ok"]
	return ["Pedra solta", "botão direito: os %s vão soltá-la (~%d s)" % [lev.name, t], "ok"]


func order_move(sq: Squad, to: Vector2, run: bool) -> void:
	if sq.order == "retreat" or sq.count() == 0: return
	_cancel_task(sq)
	sq.leader = sq.centroid()
	sq.set_path(nav.find_path(sq.leader, to), run)
	sq.order = "move"
	if run: _reveal(sq)

func order_attack(sq: Squad, enemy: Squad) -> void:
	if sq.order == "retreat" or sq.count() == 0: return
	_cancel_task(sq)
	sq.order = "attack"; sq.target_squad = enemy; sq.running = true
	_reveal(sq)
	sfx.play("shout", _ground(sq.centroid()), -4.0)

func order_pry(sq: Squad, b: Boulder) -> void:
	if sq.order == "retreat" or sq.count() == 0 or b.state != "perched": return
	var w := sq.worker()
	if w == null or w.ranged: return
	_cancel_task(sq)
	sq.target_obj = b; sq.order = "pry"
	sq.leader = sq.centroid()
	sq.set_path(nav.find_path(sq.leader, b.stand_point()), false)

func order_take(sq: Squad, c: Cart) -> void:
	if sq.order == "retreat" or sq.count() == 0 or c == null or c.gone: return
	_cancel_task(sq)
	sq.target_obj = c; sq.order = "take"
	sq.leader = sq.centroid()
	sq.set_path(nav.find_path(sq.leader, c.p2()), true)
	_reveal(sq)

func order_retreat(sq: Squad) -> void:
	if sq.count() == 0: return
	_cancel_task(sq)
	var c := sq.centroid()
	var exits := [Vector2(-14.0, c.y), Vector2(Valley.W + 14.0, c.y), Vector2(c.x, -14.0), Vector2(c.x, Valley.H + 14.0)]
	var best: Vector2 = exits[0]
	var best_path := PackedVector2Array([exits[0]])
	var bd := INF
	for e: Vector2 in exits:
		# the length of the walk that really gets there (a cliff between the band and an edge rules that edge out)
		var p := nav.find_path(c, e)
		var d := 0.0
		var prev := c
		var ok := true
		for q in p:
			if not nav._clear_line(prev, q): ok = false
			d += prev.distance_to(q); prev = q
		if not ok: d += 1000.0
		# avoid running into the column: penalise exits close to living Romans
		for r in rom:
			if r.count() > 0 and r.centroid().distance_to(e.lerp(c, 0.5)) < 40.0: d += 60.0
		if d < bd: bd = d; best = e; best_path = p
	sq.exit_point = best
	sq.leader = c
	sq.set_path(best_path, true)
	sq.order = "retreat"

func _cancel_task(sq: Squad) -> void:
	if sq.order == "pry" and sq.target_obj is Boulder: (sq.target_obj as Boulder).cancel_pry()
	sq.target_obj = null
	_loot.erase(sq)

func _reveal(sq: Squad) -> void:
	sq.discovered = true; sq.hidden = false

## The ambush signal: every band attacks; Romans caught unawares near the band are thrown into disorder.
func give_signal() -> void:
	if signal_used or phase != "battle": return
	signal_used = true
	var c := Vector3.ZERO
	var n := 0
	for sq in lus:
		if sq.count() == 0 or sq.order == "retreat": continue
		c += _ground(sq.centroid()); n += 1
		var foe := _nearest_roman_squad(sq.centroid())
		if foe != null and sq.order != "take": order_attack(sq, foe)
	if n > 0: c /= n
	sfx.play("signal", c + Vector3(0, 6, 0), 4.0, 0.0)
	sfx.play("shout", c, 2.0)
	for r in rom:
		if r.alerted or r.count() == 0: continue
		var near := false
		for a in r.alive_members():
			for l in lus:
				if l.count() > 0 and a.p2().distance_to(l.centroid()) < 75.0: near = true
		_alert(r, Vector2(c.x, c.z), false)
		if near:
			for a in r.alive_members(): a.disorder = 5.0

func _nearest_roman_squad(p: Vector2) -> Squad:
	var best: Squad = null
	var bd := INF
	for r in rom:
		if r.count() == 0 or r.routed: continue
		var d := r.centroid().distance_to(p)
		if d < bd: bd = d; best = r
	return best

## Instant redeployment during the placement phase.
func place_squad(sq: Squad, at: Vector2) -> void:
	if phase != "place": return
	sq.leader = _valid_spot(at)
	for a in sq.members:
		var s := sq.slot(a.index)
		if not nav.passable(s.x, s.y): s = sq.leader
		a.position = _ground(s)

func begin_battle() -> void:
	if phase == "place": phase = "battle"; _march.play()

# ─────────── combat ───────────

func strike(a: Agent, t: Agent) -> void:
	stats["sw_" + a.side] = int(stats.get("sw_" + a.side, 0)) + 1
	if not t.alive or t.gone: return
	if a.ranged:
		_throw_stone(a, t); return
	if a.p2().distance_to(t.p2()) > 2.2:
		stats["far_" + a.side] = int(stats.get("far_" + a.side, 0)) + 1
		return
	if t.controller is PlayerController:
		# Viriato under the player's hands: no dice. The blow lands unless he guards it or has stepped out of reach
		# (the distance gate above is the dodge); the controller decides block, parry, damage and stagger.
		(t.controller as PlayerController).receive(a, rng.randf_range(a.melee.x, a.melee.y))
		_reveal(t.squad)
		return
	var chance := a.hit_base
	var to_att := (a.p2() - t.p2()).normalized()
	var facing := Vector2(sin(t.yaw), cos(t.yaw))
	var dot := facing.dot(to_att)
	if dot < -0.3: chance += 0.22
	elif dot < 0.4: chance += 0.1
	elif t.shield: chance -= 0.15
	if t.disorder > 0.0: chance += 0.3
	var dmg := rng.randf_range(a.melee.x, a.melee.y)
	if t.side == "rom" and not t.squad.alerted:
		chance += 0.35; dmg *= 1.4
		_alert(t.squad, a.p2(), true)
		for m in t.squad.alive_members(): m.disorder = maxf(m.disorder, 2.5)
	if rng.randf() < chance:
		stats["hit_" + a.side] = int(stats.get("hit_" + a.side, 0)) + 1
		t.hurt(dmg, a.p2())
		sfx.play("thud", t.position + Vector3(0, 1.2, 0), -4.0)
		if rng.randf() < 0.5: sfx.play("clash%d" % (rng.randi() % 3 + 1), t.position + Vector3(0, 1.3, 0), -8.0)
	else:
		sfx.play("clash%d" % (rng.randi() % 3 + 1), t.position + Vector3(0, 1.3, 0), -3.0)
		if t.shield and t.windup <= 0.0: t.oneshot("Sword_Block", 0.4)
	if t.side == "lus" and t.squad.hidden: _reveal(t.squad)

## The player's blow on a Roman (from PlayerController): surprise bonus and alarm as for any ambush strike, damage,
## a stagger and a knock back that grow with the charge, and the sound of it.
func player_hit(a: Agent, t: Agent, dmg: float, power: float) -> void:
	stats["hit_lus"] = int(stats.get("hit_lus", 0)) + 1
	if t.side == "rom" and not t.squad.alerted:
		dmg *= 1.4
		_alert(t.squad, a.p2(), true)
		for m in t.squad.alive_members(): m.disorder = maxf(m.disorder, 2.5)
	t.hurt(dmg, a.p2())
	var away := (t.p2() - a.p2()).normalized()
	if t.alive:
		t.disorder = maxf(t.disorder, 0.35 + 0.35 * power)   # staggered
		t.windup = 0.0
		t.cooldown = maxf(t.cooldown, 0.7)
	t.push += away * (2.0 + 2.2 * power)
	var at := t.position + Vector3(0, 1.2, 0)
	sfx.play("thud", at, 0.0)
	sfx.play("clash%d" % (rng.randi() % 3 + 1), at, -4.0)
	shake(0.18 + 0.25 * (power - 0.8), t.position)
	hitstop.emit(0.045 + 0.035 * (power - 0.8))

func _throw_stone(a: Agent, t: Agent) -> void:
	var from := a.position + Vector3(0, 1.7, 0)
	var to := t.position + Vector3(0, 1.1, 0)
	var d := from.distance_to(to)
	var javelin := a.kit.has("javelin")
	var stone: Node3D
	if javelin:
		stone = troops.piece_node("pilum")   # the velite's javelin (the kit's pilum stands in)
		a.release_javelin()
	else:
		var sphere := MeshInstance3D.new()
		var sm := SphereMesh.new(); sm.radius = 0.06; sm.height = 0.12; sphere.mesh = sm
		var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.5, 0.48, 0.44); sphere.material_override = mat
		stone = sphere
	add_child(stone)
	stone.position = from
	sfx.play("sling", from, -6.0)
	var dur := clampf(d / 26.0, 0.25, 1.4)
	var tw := create_tween()
	var arc := func(u: float) -> Vector3: return from.lerp(to, u) + Vector3(0, sin(u * PI) * d * 0.12, 0)
	tw.tween_method(func(u: float):
		stone.position = arc.call(u)
		if javelin:
			var ahead: Vector3 = arc.call(minf(u + 0.05, 1.0)) - stone.position
			if ahead.length() > 0.001: stone.look_at(stone.position + ahead, Vector3.UP, true)
		, 0.0, 1.0, dur)
	tw.tween_callback(func():
		stone.queue_free()
		if not t.alive or t.gone: return
		var chance := 0.62 - d / 90.0 + (0.2 if t.disorder > 0.0 else 0.0)
		if rng.randf() < chance:
			var dmg := rng.randf_range(24.0, 34.0)
			if t.controller is PlayerController:
				(t.controller as PlayerController).receive(a, dmg)   # the shield answers a javelin too
				return
			var facing := Vector2(sin(t.yaw), cos(t.yaw))
			if t.shield and facing.dot((a.p2() - t.p2()).normalized()) > 0.3: dmg *= 0.4
			t.hurt(dmg, a.p2())
			sfx.play("stone_hit", to, -4.0)
			if t.side == "rom" and not t.squad.alerted: _alert(t.squad, a.p2(), true)
		)
	if a.squad.hidden: _reveal(a.squad)

## A spear or pilum let fall at a soldier's feet when he draws his sword: it stays on the ground.
func drop_weapon(a: Agent, held: Node3D) -> void:
	held.visible = false
	var name_: String = held.name
	var w := troops.piece_node(name_)
	add_child(w)
	var p := a.p2() + Vector2.from_angle(randf() * TAU) * 0.5
	var yaw := randf() * TAU
	w.position = Vector3(p.x, terrain.height_at(p.x, p.y) + 0.03, p.y)
	w.basis = Basis(Vector3.UP, yaw)
	w.translate_object_local(Vector3(0, 0, -1.0))   # the grip is the origin: centre the shaft on the spot

func drop_bundle(a: Agent) -> void:
	a.set_carrying(false)
	var b := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(0.5, 0.35, 0.35); b.mesh = bm
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.62, 0.52, 0.36); b.material_override = mat
	add_child(b)
	b.position = a.position + Vector3(0, 0.18, 0)
	loose_bundles.append(b)

func on_death(a: Agent) -> void:
	sfx.play("death", a.position + Vector3(0, 1.0, 0), -2.0)
	if a.side == "lus": stats["lus_dead"] += 1
	else:
		stats["rom_dead"] += 1
		if a.role == "officer": officer_dead = true

func on_leave(a: Agent) -> void:
	if a.side == "lus":
		stats["men_out"] += 1
		if a.carrying: stats["secured"] += 1
	else:
		stats["rom_escaped"] += 1

func on_cart_escaped(_c: Cart) -> void:
	stats["cart_escaped"] = true

func on_boulder_hit(_b: Boulder, a: Agent) -> void:
	if a.side == "rom" and not a.squad.alerted: _alert(a.squad, a.p2(), true)

func on_boulder_rest(b: Boulder) -> void:
	nav.block_circle(b.global_position.x, b.global_position.z, b.radius + 0.3)

func shake(k: float, at: Vector3) -> void:
	shook.emit(k, at)

# ─────────── Roman perception and reactions ───────────

func _alert(sq: Squad, threat: Vector2, horn: bool) -> void:
	if sq.alerted: return
	sq.alerted = true; sq.calm_t = 0.0
	if horn and not horn_played:
		horn_played = true
		sfx.play("horn_roman", _ground(sq.centroid()) + Vector3(0, 3, 0), 4.0, 0.0)
		for r in rom:
			if r != sq and not r.alerted: _chain.append([time + 1.2 + rng.randf() * 0.8, r, threat])

func _sees(r: Agent, l: Agent) -> bool:
	var d := r.p2().distance_to(l.p2())
	var s := (SCOUT_SIGHT if r.squad.scouts else SIGHT) * (HIDDEN_FACTOR if l.squad.hidden else 1.0)
	if d > s: return false
	var a := r.position + Vector3(0, 1.6, 0)
	var b := l.position + Vector3(0, 1.0 if l.crouch else 1.5, 0)
	for k in range(1, 8):
		var p := a.lerp(b, k / 8.0)
		if terrain.height_at(p.x, p.z) > p.y: return false
	return true

func _cover(p: Vector2) -> float:
	return maxf(maxf(valley.forest(p.x, p.y), valley.heath(p.x, p.y) * 0.9), valley.rock(p.x, p.y) * 0.8)

func _ai_tick() -> void:
	# Lusitanian concealment
	for sq in lus:
		var quiet := sq.order in ["hold", "move", "pry", "follow"] and not sq.running
		sq.hidden = not sq.discovered and quiet and _cover(sq.centroid()) >= 0.3
	# perception
	for r in agents:
		if r.side != "rom" or not r.alive or r.gone: continue
		for l in agents:
			if l.side != "lus" or not l.alive or l.gone: continue
			var noisy := (l.squad.order == "pry" and l == l.squad.worker() and l.squad.target_obj != null and (l.squad.target_obj as Boulder).state == "prying") or l.running
			if _sees(r, l) or (noisy and r.p2().distance_to(l.p2()) < NOISE_RADIUS):
				_reveal(l.squad)
				_alert(r.squad, l.p2(), true)
	# relayed alarms
	for i in range(_chain.size() - 1, -1, -1):
		if time >= _chain[i][0]:
			var sq: Squad = _chain[i][1]
			if not sq.alerted: sq.alerted = true; sq.calm_t = 0.0
			_chain.remove_at(i)
	_detours()
	# Roman squads decide
	for sq in rom:
		if sq.routed or sq.count() == 0: continue
		if sq.losses() >= 0.55 or (officer_dead and sq.losses() >= 0.3):
			_rout(sq); continue
		if sq.escort and cart != null:
			if not cart.oxen_alive() or cart.blocked: sq.alerted = true
		if not sq.alerted:
			if sq.order != "march": sq.order = "march"
			continue
		var foe := _visible_foe(sq, 50.0)
		if sq.escort and cart != null and not cart.gone:
			var near := _foe_near(cart.p2(), 12.0)
			if near != null: sq.order = "attack"; sq.target_squad = near.squad
			else: _guard(sq)
			continue
		if sq.scouts:
			var lead := _nearest_roman_squad(sq.centroid() - Vector2(20, 0))
			if lead != null and lead != sq and sq.order != "move":
				sq.leader = sq.centroid(); sq.set_path(nav.find_path(sq.leader, lead.leader - Vector2(4, 0)), true); sq.order = "move"
			continue
		if foe != null:
			sq.order = "attack"; sq.target_squad = foe.squad; sq.calm_t = 0.0
		else:
			if sq.order == "attack" or sq.order == "march":
				sq.order = "hold"; sq.leader = sq.centroid()
			sq.calm_t += 0.25
			if sq.calm_t > 22.0 and (cart == null or not cart.blocked):
				sq.alerted = false; sq.calm_t = 0.0
				sq.leader = sq.centroid(); sq.set_path(_road_path(sq.leader.x)); sq.order = "march"

## Attacking or taking a squad whose straight line to its target crosses rock (a band on the cliff top above the
## road, for one) walks the nav path instead: the leader follows find_path and the men keep their slots until they
## have a clear line. Without this, men on the plateau pushed against the cliff edge and never came down.
func _detours() -> void:
	for sq in lus + rom:
		var goal := Vector2.INF
		if sq.order == "attack" and sq.target_squad != null and sq.target_squad.count() > 0: goal = sq.target_squad.centroid()
		elif sq.order == "take" and sq.target_obj is Cart: goal = (sq.target_obj as Cart).p2()
		if goal == Vector2.INF or sq.count() == 0:
			sq.detour = false; continue
		var c := sq.centroid()
		sq.detour_t -= 0.25
		var blocked := c.distance_to(goal) > 6.0 and not nav._clear_line(c, goal)
		var stale := sq.path_i >= sq.path.size() or (sq.path[sq.path.size() - 1].distance_to(goal) > 8.0 and sq.detour_t <= 0.0)
		if blocked and (not sq.detour or stale):
			if not sq.detour or sq.leader.distance_to(c) > 5.0: sq.leader = c
			sq.set_path(nav.find_path(sq.leader, goal), true)
			sq.detour_t = 3.0
		sq.detour = blocked

## Romans keep to the road: they chase what they see, but not beyond 32 m into the scrub.
func _visible_foe(sq: Squad, radius: float) -> Agent:
	var best: Agent = null
	var bd := radius
	for r in sq.alive_members():
		for l in agents:
			if l.side != "lus" or not l.alive or l.gone or l.squad.hidden: continue
			if absf(l.position.z - valley.road_z(l.position.x)) > 32.0: continue
			var d := r.p2().distance_to(l.p2())
			if d < bd and _sees(r, l): bd = d; best = l
	return best

func _foe_near(p: Vector2, radius: float) -> Agent:
	var best: Agent = null
	var bd := radius
	for l in agents:
		if l.side != "lus" or not l.alive or l.gone or l.squad.hidden: continue
		var d := p.distance_to(l.p2())
		if d < bd: bd = d; best = l
	return best

func _guard(sq: Squad) -> void:
	sq.order = "guard"
	var back := Vector2(sin(cart.rotation.y), cos(cart.rotation.y))
	sq.leader = cart.p2() - back * 2.5
	sq.column = false

func _rout(sq: Squad) -> void:
	sq.routed = true
	var c := sq.centroid()
	var west := c.x < Valley.W * 0.45
	var dest := Vector2(-14.0 if west else Valley.W + 14.0, valley.road_z(-14.0 if west else Valley.W + 14.0))
	sq.exit_point = dest
	sq.leader = c
	sq.set_path(nav.find_path(c, dest), true)
	sq.order = "retreat"
	sfx.play("horn_roman", _ground(c) + Vector3(0, 3, 0), -6.0, 0.15)

# ─────────── frame ───────────

## The simulation runs in fixed steps of 1/60 s whatever the frame time: the same seed and the same orders give the
## same Roman perception, fights and result in a window at 60 fps, in a recording at 30 fps and headless at ×3
## (T2.0 gave different detections in those, because every step took the frame's own dt).
const STEP := 1.0 / 60.0
var _acc := 0.0

func _process(dt: float) -> void:
	if phase == "place":
		for sq in lus: sq.hidden = _cover(sq.centroid()) >= 0.3
		return
	if phase == "end": return
	_acc = minf(_acc + dt, STEP * 24.0)
	while _acc >= STEP and phase == "battle":
		_acc -= STEP
		_step(STEP)

func _step(dt: float) -> void:
	time += dt
	_ai_t += dt
	if _ai_t >= 0.25:
		_ai_t = 0.0
		_ai_tick()
	for sq in lus: sq.update(dt, nav)
	for sq in rom:
		if sq.escort and sq.order == "march" and cart != null and not cart.gone:
			sq.leader = Vector2(cart.station - 5.0, valley.road_z(cart.station - 5.0))
			sq.heading = atan2(2.0, valley.road_z(cart.station - 3.0) - valley.road_z(cart.station - 5.0))
		else:
			sq.update(dt, nav)
		if sq.order == "march" and sq.leader.x > Valley.W + 12.0:
			for a in sq.alive_members(): a.leave()
	for a in agents: a.tick(dt)
	for b in boulders: b.tick(dt)
	if cart != null: cart.tick(dt)
	_tasks(dt)
	_update_march_sound()
	_check_end()

func _tasks(dt: float) -> void:
	for sq in lus:
		if sq.order == "pry" and sq.target_obj is Boulder:
			var b: Boulder = sq.target_obj
			var w := sq.worker()
			if w == null: b.cancel_pry(); continue
			if b.state == "perched" and w.p2().distance_to(b.stand_point()) < 1.6: b.begin_pry()
			elif b.state == "rolling" or b.state == "rest":
				sq.order = "hold"; sq.leader = sq.centroid(); sq.target_obj = null
		elif sq.order == "take" and sq.target_obj is Cart:
			var c: Cart = sq.target_obj
			var guarded := romans_near(c.p2(), CART_GUARD_RADIUS) > 0
			var worker: Agent = null
			for a in sq.alive_members():
				if not a.carrying and a.p2().distance_to(c.p2()) < 2.8: worker = a; break
			if c.moving and worker != null:
				c.hurt_oxen(dt * 60.0)   # cut the traces and kill the oxen to stop it
			if worker != null and not c.moving and not guarded and c.bundles > 0:
				_loot[sq] = float(_loot.get(sq, 0.0)) + dt
				if _loot[sq] >= LOOT_TIME:
					_loot[sq] = 0.0
					if c.take_bundle():
						worker.set_carrying(true)
						sfx.play("thud", worker.position, -10.0)
			if c.bundles <= 0 or c.gone:
				var free := false
				for a in sq.alive_members():
					if not a.carrying: free = true
				if not free or c.gone:
					sq.order = "hold"; sq.leader = sq.centroid(); sq.target_obj = null
	# loose bundles are picked up by any free Lusitanian walking over them
	for i in range(loose_bundles.size() - 1, -1, -1):
		var bp := Vector2(loose_bundles[i].position.x, loose_bundles[i].position.z)
		for a in agents:
			if a.side == "lus" and a.alive and not a.gone and not a.carrying and a.p2().distance_to(bp) < 1.3:
				a.set_carrying(true); loose_bundles[i].queue_free(); loose_bundles.remove_at(i); break

## Why the cart's load can or cannot be taken right now: [short state, reason, colour key]. Read by the HUD over the
## cart and by the hint line.
func cart_status() -> Array:
	if cart == null or cart.gone: return []
	if cart.bundles <= 0: return ["vazia", "já não há carga", "done"]
	var guards := romans_near(cart.p2(), CART_GUARD_RADIUS)
	var loading := 0.0
	for sq in _loot: loading = maxf(loading, float(_loot[sq]) / LOOT_TIME)
	if cart.moving:
		return ["%d fardos · em marcha" % cart.bundles, "para a travar: mata os bois ou bloqueia a estrada com uma pedra", "busy"]
	if guards > 0:
		return ["%d fardos · guardada" % cart.bundles, "%d romano%s a menos de %d m — afasta-os ou abate-os primeiro" % [guards, "" if guards == 1 else "s", int(CART_GUARD_RADIUS)], "busy"]
	if loading > 0.0:
		return ["%d fardos · a carregar" % cart.bundles, "fardo às costas em %d%%" % int(loading * 100.0), "ok"]
	return ["%d fardos · livre" % cart.bundles, "botão direito sobre a carroça para levar a carga", "ok"]

## Living Romans on the field within `r` metres of `p`.
func romans_near(p: Vector2, r: float) -> int:
	var n := 0
	for a in agents:
		if a.side == "rom" and a.alive and not a.gone and a.p2().distance_to(p) < r: n += 1
	return n

func _update_march_sound() -> void:
	var c := Vector2.ZERO
	var n := 0
	for sq in rom:
		if sq.order == "march" and sq.count() > 0: c += sq.centroid(); n += 1
	if n == 0:
		_march.volume_db = -80.0
		return
	c /= n
	_march.position = _ground(c) + Vector3(0, 1, 0)
	_march.volume_db = -3.0

func lus_on_field() -> int:
	var n := 0
	for a in agents:
		if a.side == "lus" and a.alive and not a.gone: n += 1
	return n

func rom_on_field() -> int:
	var n := 0
	for a in agents:
		if a.side == "rom" and a.alive and not a.gone: n += 1
	return n

func _check_end() -> void:
	if lus_on_field() == 0:
		phase = "end"
		_march.stop()
		stats["time"] = time
		stats["cart_bundles_left"] = cart.bundles if cart != null else 0
		ended.emit(stats)
