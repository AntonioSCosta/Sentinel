class_name Match
extends Node3D
## One ambush in the gorge. Places the Lusitanian bands (the player moves them freely, then starts), marches the
## Roman column with its cart down the road, runs Roman perception and reactions, combat, the boulder trap, cargo and
## the end of the raid. Dynamic content only: the world (terrain, vegetation) is built once by main.gd, so a restart
## is instant.

signal ended(stats: Dictionary)
signal hitstop(sec: float)   # a blow lands: the player view freezes for a moment
signal shook(strength: float, at: Vector3)
signal combat_events_emitted(events: Array[CombatEvent])

const SIGHT := 38.0
const SCOUT_SIGHT := 52.0
const HIDDEN_FACTOR := 0.2
const NOISE_RADIUS := 22.0
const COLUMN_SPEED := 1.5
const CART_GUARD_RADIUS := 5.0   # a living Roman this close to the cart stops any looting
const LOOT_TIME := 2.5           # seconds of work for one bundle
const COMBAT_MODE_LEGACY_CP4 := &"legacy_cp4"
const COMBAT_MODE_CORE_CP5 := &"core_cp5"

var valley: Valley
var terrain: Terrain
var nav: NavGrid
var troops: Troops
## TRIBOLA PLAYGROUND V2: (side, role, outfit, tunic) -> Node3D body; unset = Troops. The rng draws stay the same.
var make_body := Callable()
## EXPERIMENTAL (feature/lusitanian-heavy-v15-integration), off by default: the ambush's "guerreiro" warriors become
## Lusitanian Heavy V1.5 (outfit CombatProfiles.LH_OUTFIT, for body and combat profile alike). No rng draw changes.
var lusitanian_heavy := false
const VISUAL_RNG_SALT := 0x51F15EED
const SPATIAL_CELL_SIZE := 4.0

var sfx: Sfx
var seed_v := 1
var rng := RandomNumberGenerator.new()        # gameplay simulation RNG only (no audio/cosmetic draws)
var visual_rng := RandomNumberGenerator.new() # seeded cosmetic/audio RNG decoupled from gameplay rng
var spatial_grid := SpatialGrid.new(SPATIAL_CELL_SIZE)
var _unit_grid := SpatialGrid.new(SPATIAL_CELL_SIZE)
var combat_mode: StringName = COMBAT_MODE_LEGACY_CP4
var combat_difficulty: int = 1
var active_scenario: ScenarioConfig = null
var _groups_by_id: Dictionary = {}    # ScenarioConfig group id -> Squad
var combat_weapons: Dictionary = CombatProfiles.default_weapons()
var combat_timings: CombatTimingTable = CombatTimingTable.load_default()
var combat_director := EngagementDirector.new()
var combat_ai := CombatAI.new()
var presentation_bridge := PresentationBridge.new()
var _core_units_cache: Array[CombatUnit] = []
var combat_events: Array[CombatEvent] = []
var record_combat_events := false
var combat_event_log: Array[Dictionary] = []
var _next_sim_id := 1
var _step_index := 0
var _in_step := false
var phase := "place"            # place | battle | end
var time := 0.0
var agents: Array[Agent] = []
var lus: Array[Squad] = []
var rom: Array[Squad] = []
var boulders: Array[Boulder] = []
var javelins: Array[Javelin] = []     # Viriato's legacy javelins in flight or stuck in the ground
var _missiles: Array[Dictionary] = [] # legacy AI sling stones and javelins stepped strictly inside _step()
var _core_projectiles: Array[Dictionary] = [] # core_cp5 ballistic swept projectiles resolved via CombatResolver
var _agents_by_id: Dictionary = {}    # sim_id -> Agent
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
	_seed_rngs(seed_v)
	name = "Match"

func _seed_rngs(p_seed: int) -> void:
	seed_v = p_seed
	rng.seed = p_seed
	visual_rng.seed = p_seed ^ VISUAL_RNG_SALT

func _clear_missiles() -> void:
	for rec: Dictionary in _missiles:
		var node: Variant = rec.get("node")
		if node != null and is_instance_valid(node):
			(node as Node).queue_free()
	_missiles.clear()
	for rec: Dictionary in _core_projectiles:
		var node: Variant = rec.get("node")
		if node != null and is_instance_valid(node):
			(node as Node).queue_free()
	_core_projectiles.clear()

func agent_by_id(sim_id: int) -> Agent:
	var raw: Variant = _agents_by_id.get(sim_id)
	if raw != null and is_instance_valid(raw):
		return raw as Agent
	return null

# ─────────── setup ───────────

func _reset_dynamic_state(p_seed: int) -> void:
	diag = {}; _dg = {}; _dsq = {}; _diag_k = 0
	_clear_missiles()
	for c in get_children():
		remove_child(c)
		c.queue_free()
	agents.clear(); _agents_by_id.clear(); _groups_by_id.clear(); lus.clear(); rom.clear(); boulders.clear(); javelins.clear(); loose_bundles.clear(); _chain.clear(); _loot.clear()
	cart = null
	_los_cache.clear()
	spatial_grid.clear()
	_unit_grid.clear()
	combat_events.clear()
	_pending_locomotion_events.clear()
	combat_event_log.clear()
	combat_director.reset()
	combat_ai.reset()
	presentation_bridge.reset()
	_core_units_cache.clear()
	_next_sim_id = 1
	_step_index = 0
	_in_step = false
	_ai_t = 0.0
	_acc = 0.0
	_seed_rngs(p_seed)
	phase = "place"; time = 0.0; signal_used = false; officer_dead = false; horn_played = false
	stats = {"secured": 0, "men_out": 0, "lus_dead": 0, "rom_dead": 0, "rom_escaped": 0, "cart_escaped": false, "lus_total": 0, "rom_total": 0, "outcome": ScenarioConfig.OUTCOME_NONE, "outcome_reason": "", "scenario_id": ""}

func start_new(p_seed: int) -> void:
	active_scenario = null
	_reset_dynamic_state(p_seed)
	nav.compute_reach([Vector2(10.0, valley.road_z(10.0)), Vector2(Valley.GORGE_X, valley.road_z(Valley.GORGE_X)), Vector2(200.0, valley.road_z(200.0))])
	if "--navdump" in OS.get_cmdline_user_args(): nav.save_debug(OS.get_user_data_dir().path_join("navgrid.png"))
	_spawn_boulders()
	_spawn_band()
	_spawn_column()
	sync_spatial_grid()
	_spawn_march_audio()

## Validates and starts a parameterized ScenarioConfig on this Match instance.
## Returns false without mutating live Match state if validation fails.
func start_scenario(config: ScenarioConfig, p_seed: int = -1) -> bool:
	if config == null:
		push_error("Match.start_scenario: config is null")
		return false
	var errs := config.validate()
	if not errs.is_empty():
		push_error("Match.start_scenario('%s') invalid: %s" % [config.id, "; ".join(errs)])
		return false
	var resolved_seed := p_seed if p_seed >= 0 else config.default_seed
	active_scenario = config.duplicate(true) as ScenarioConfig
	combat_mode = StringName(active_scenario.combat_mode)
	combat_difficulty = active_scenario.difficulty
	_reset_dynamic_state(resolved_seed)
	stats["scenario_id"] = active_scenario.id
	if nav != null:
		nav.compute_reach([active_scenario.anchor])
	if active_scenario.spawn_boulders:
		_spawn_boulders()
	var lus_count := 0
	var rom_count := 0
	var next_lus_key := 1
	for g: Dictionary in active_scenario.groups:
		var sq := Squad.new()
		var gid := String(g.get("id", ""))
		sq.name = String(g.get("name", gid))
		sq.side = String(g.get("side", "lus"))
		if sq.side == "lus":
			sq.key = int(g.get("key", next_lus_key))
			next_lus_key += 1
		sq.order = String(g.get("order", "attack" if active_scenario.start_phase == "battle" else "hold"))
		sq.alerted = bool(g.get("alerted", active_scenario.mode == "skirmish"))
		sq.hidden = bool(g.get("hidden", false))
		sq.discovered = not sq.hidden
		sq.column = String(g.get("formation", "line")) == "column" or bool(g.get("column", false))
		sq.speed = 1.6 if sq.side == "lus" else 1.4
		sq.leader = _nearest_passable(active_scenario.group_world_position(g), 6.0)
		sq.heading = deg_to_rad(float(g.get("heading_deg", 0.0 if sq.side == "lus" else 180.0)))
		var fwd := CombatFSM.forward_of(sq.heading)
		var right := Vector2(fwd.y, -fwd.x)
		var units := ScenarioConfig.expand_group_units(g)
		var formation := String(g.get("formation", "line"))
		for ui in units.size():
			var ud: Dictionary = units[ui]
			var arch := String(ud.get("archetype", "espadeiro"))
			var mapped := ScenarioConfig.archetype_to_tribola(arch)
			var role_s := String(ud.get("role", mapped["role"]))
			var outfit_s := String(ud.get("outfit", mapped["outfit"]))
			var spawn_pos := sq.leader
			if ud.has("position"):
				var wp := ScenarioConfig._parse_vec2(ud["position"], sq.leader)
				spawn_pos = active_scenario.anchor + wp if active_scenario.relative_positions else wp
			elif ud.has("offset"):
				var off := ScenarioConfig._parse_vec2(ud["offset"], Vector2.ZERO)
				spawn_pos = sq.leader + right * off.x + fwd * off.y
			elif formation == "line":
				var local_off := CombatLocomotion.centered_slot_offset(ui, 3, 1.9, 1.9)
				spawn_pos = sq.leader + right * local_off.x + fwd * local_off.y
			else:
				spawn_pos = sq.slot(ui)
			spawn_pos = clamp_to_arena(_nearest_passable(spawn_pos, 4.0))
			var a := _agent(sq.side, role_s, outfit_s, spawn_pos, sq)
			var unit_yaw := deg_to_rad(float(ud.get("heading_deg", rad_to_deg(sq.heading))))
			a.yaw = unit_yaw
			a.rotation.y = unit_yaw
			if a.combat != null:
				var pw := String(ud.get("primary_weapon", ""))
				var sw := String(ud.get("secondary_weapon", ""))
				if not pw.is_empty():
					a.combat.profile.primary_weapon_id = StringName(pw)
				if not sw.is_empty():
					a.combat.profile.secondary_weapon_id = StringName(sw)
				if not pw.is_empty() or not sw.is_empty():
					a.combat.state.configure(a.sim_id, StringName(sq.side), a.combat.profile, combat_weapons)
					if a.combat.state.ammo <= 0 and not a.combat.state.secondary_weapon_id.is_empty():
						var sec_w: WeaponProfile = combat_weapons.get(a.combat.state.secondary_weapon_id) as WeaponProfile
						if sec_w != null and sec_w.is_ranged:
							a.combat.state.ammo = sec_w.ammo_default
					a.ammo = a.combat.state.ammo
					var act_w: WeaponProfile = combat_weapons.get(a.combat.state.active_weapon_id) as WeaponProfile
					a.ranged = act_w != null and act_w.is_ranged
					a.wield_for_weapon(a.combat.state.active_weapon_id)
				a.sync_combat_to_core()
			if sq.side == "lus":
				lus_count += 1
			else:
				rom_count += 1
		sq.start_count = sq.members.size()
		_groups_by_id[gid] = sq
		if sq.side == "lus":
			lus.append(sq)
		else:
			rom.append(sq)
	for g: Dictionary in active_scenario.groups:
		var gid := String(g.get("id", ""))
		var tg := String(g.get("target_group", ""))
		if not tg.is_empty() and _groups_by_id.has(gid) and _groups_by_id.has(tg):
			(_groups_by_id[gid] as Squad).target_squad = _groups_by_id[tg] as Squad
	stats["lus_total"] = lus_count
	stats["rom_total"] = rom_count
	phase = active_scenario.start_phase
	sync_spatial_grid()
	_spawn_march_audio()
	return true

func _nearest_passable(p: Vector2, max_r: float) -> Vector2:
	if nav == null or (nav.passable(p.x, p.y) and valley.water_mask(p.x, p.y) < 0.1 and on_field(p)):
		return p
	var r := 0.8
	while r <= max_r:
		for k in 8:
			var q := p + Vector2.from_angle(float(k) * TAU / 8.0) * r
			if nav.passable(q.x, q.y) and valley.water_mask(q.x, q.y) < 0.1 and on_field(q):
				return q
		r += 0.8
	return p

func _spawn_march_audio() -> void:
	_march = AudioStreamPlayer3D.new(); _march.stream = sfx.looped("march"); _march.unit_size = 12.0; _march.max_distance = 150.0
	_march.volume_db = -80.0 if active_scenario != null else -3.0
	add_child(_march)

func _spawn_boulders() -> void:
	for i in Valley.LOOSE.size():
		var b := Boulder.new()
		add_child(b)
		b.setup(self, valley.loose_position(i) + Vector3(0, -0.2, 0), 1.7 + 0.15 * i, 0.9 * i + 0.4)
		boulders.append(b)

var _pending_locomotion_events: Array[CombatEvent] = []

func register_agent(a: Agent) -> void:
	if a.sim_id < 0:
		a.sim_id = _next_sim_id
		_next_sim_id += 1
	_agents_by_id[a.sim_id] = a

func clamp_to_arena(p: Vector2) -> Vector2:
	if active_scenario != null and active_scenario.arena_radius_m > 0.0:
		var delta := p - active_scenario.anchor
		var r := active_scenario.arena_radius_m
		if delta.length_squared() > r * r:
			return active_scenario.anchor + delta.normalized() * r
	return p

func is_near_arena_edge(p: Vector2) -> bool:
	if active_scenario != null and active_scenario.arena_radius_m > 0.0:
		return p.distance_to(active_scenario.anchor) >= maxf(0.0, active_scenario.arena_radius_m - 2.2)
	return false

func allow_scrub_limit() -> bool:
	if active_scenario != null:
		return active_scenario.allow_scrub_limit
	return true

## Symmetric visibility predicate consumed by CombatAI (no omniscient reads across cover or terrain crests).
const LOS_REFRESH_STEPS := 6
var _los_cache := {}   # observer_id * 65536 + target_id -> [step traced, clear]

func core_can_see(observer_id: int, target_id: int) -> bool:
	var obs := agent_by_id(observer_id)
	var tgt := agent_by_id(target_id)
	if obs == null or tgt == null or not obs.alive or not tgt.alive or obs.gone or tgt.gone:
		return false
	if obs.side == "rom" and tgt.squad != null and tgt.squad.hidden:
		return false
	if obs.side == "rom" and allow_scrub_limit() and absf(tgt.position.z - valley.road_z(tgt.position.x)) > (38.0 if tgt == obs.target else 34.0):
		return false
	# shortcut: the terrain trace is reused for LOS_REFRESH_STEPS simulation steps per pair (0.1 s), so the AI sees or
	# loses a foe up to 0.1 s late. It was ~60 % of the step cost at 30 men (O(n^2) traces at 60 Hz); upgrade by tracing
	# only the foes the AI is about to choose between.
	var key := observer_id * 65536 + target_id
	var hit: Variant = _los_cache.get(key)
	if hit != null and _step_index - int(hit[0]) < LOS_REFRESH_STEPS:
		return bool(hit[1])
	var a3 := obs.position + Vector3(0.0, 1.6, 0.0)
	var b3 := tgt.position + Vector3(0.0, 1.0 if tgt.crouch else 1.5, 0.0)
	var clear := true
	for k in range(1, 7):
		var q := a3.lerp(b3, float(k) / 7.0)
		if terrain.height_at(q.x, q.z) > q.y:
			clear = false
			break
	_los_cache[key] = [_step_index, clear]
	return clear

func sync_spatial_grid() -> void:
	spatial_grid.clear()
	for a in agents:
		register_agent(a)
		if a.alive and not a.gone:
			spatial_grid.insert(a.sim_id, a.p2(), a)

func _ensure_spatial_grid() -> void:
	if _in_step:
		return
	var expected := 0
	var stale := false
	for a in agents:
		if a.sim_id < 0:
			register_agent(a)
			stale = true
		if a.alive and not a.gone:
			expected += 1
			if not spatial_grid.has_id(a.sim_id) or spatial_grid.position_of(a.sim_id).distance_squared_to(a.p2()) > 0.0001:
				stale = true
		elif spatial_grid.has_id(a.sim_id):
			stale = true
	if stale or spatial_grid.size() != expected:
		sync_spatial_grid()

func _agent(side: String, role: String, outfit: String, at: Vector2, sq: Squad) -> Agent:
	var a := Agent.new()
	add_child(a)
	register_agent(a)
	var tunic := visual_rng.randi()
	if lusitanian_heavy and side == "lus" and outfit == "guerreiro":
		outfit = CombatProfiles.LH_OUTFIT
	a.setup(self, side, role, make_body.call(side, role, outfit, tunic) if make_body.is_valid() else troops.make_man(outfit, tunic), outfit)
	a.squad = sq; a.index = sq.members.size(); sq.members.append(a)
	a.position = Vector3(at.x, terrain.height_at(at.x, at.y), at.y)
	agents.append(a)
	spatial_grid.insert(a.sim_id, at, a)
	return a

func _spawn_band() -> void:
	var g := Valley.GORGE_X
	var defs := [
		["Wolves", 1, Vector2(g - 8.0, valley.stream_z(g - 8.0) + 13.0), ["warrior", "warrior", "warrior", "warrior", "warrior", "warrior"], true],
		["Bears", 2, Vector2(g + 4.0, valley.foot(g + 4.0) - 30.0), ["warrior", "warrior", "warrior", "warrior", "warrior", "warrior"], false],
		["Slingers", 3, Vector2(g + 14.0, valley.stream_z(g + 14.0) + 22.0), ["slinger", "slinger", "slinger", "slinger", "slinger"], false],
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
	var sc := _roman_squad("Scouts", x + 30.0, ["velite", "velite"], "velite")
	sc.scouts = true
	for k in layout:
		match k:
			"P": _roman_squad("First Cohort", x, ["officer"] + _n("legionary", 8), "legionario"); x -= 13.0
			"S": _roman_squad("Second Cohort", x, _n("legionary", 8), "legionario"); x -= 12.0
			"V": _roman_squad("Velites", x, _n("velite", 6), "velite"); x -= 10.0
			"C":
				cart = Cart.new(); add_child(cart); cart.setup(self, x); cart.speed = COLUMN_SPEED
				var esc := _roman_squad("Escort", x - 5.0, _n("legionary", 3), "legionario")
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
	_ensure_spatial_grid()
	var push := Vector2.ZERO
	var p := a.p2()
	for raw: Variant in spatial_grid.query_radius(p, 1.2, a.sim_id):
		var o := raw as Agent
		if o == a or not o.alive or o.gone: continue
		var d := p - o.p2()
		var l := d.length()
		var r := 0.85 if o.side == a.side else 1.2   # foes keep a sword's length: the duel stays readable
		# bodies nearly on top of each other push apart hard (the soft push let men stand inside one another)
		if l < r and l > 0.001: push += d / l * ((r - l) + maxf(0.0, 0.6 - l) * 3.0)
	return push

func nearest_enemy(a: Agent, radius: float, prefer: Squad = null) -> Agent:
	_ensure_spatial_grid()
	var best: Agent = null
	var bd := radius
	var p := a.p2()
	var search_r := radius / 0.6 if prefer != null else radius
	for raw: Variant in spatial_grid.query_radius(p, search_r, a.sim_id):
		var o := raw as Agent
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

## Prepared orders (T2.1a): what a band will do on the signal, or when the player fires it (G on the map, 1-3 as
## Viriato). Attack a Roman unit, move to a point, work a boulder, take the load, or stay hidden. One per band; a new
## one replaces it.
func prepare(sq: Squad, kind: String, target = null, run := false) -> void:
	sq.prepared = {"kind": kind, "target": target, "run": run}

func prepared_text(sq: Squad) -> String:
	if sq.prepared.is_empty(): return ""
	var t = sq.prepared["target"]
	match sq.prepared["kind"]:
		"attack": return ("attack %s" % (t as Squad).name if t != null else "attack") + (" (run)" if sq.prepared["run"] else " (walk)")
		"move": return "run there" if sq.prepared["run"] else "walk there"
		"pry": return "release the rock"
		"take": return "take the load"
		"stay": return "stay hidden"
	return ""

## Where a prepared order points (for the line and the tag on the map), or INF.
func prepared_point(sq: Squad) -> Vector3:
	if sq.prepared.is_empty(): return Vector3.INF
	var t = sq.prepared["target"]
	match sq.prepared["kind"]:
		"attack": return _ground((t as Squad).centroid()) if t != null and (t as Squad).count() > 0 else Vector3.INF
		"move": return _ground(t)
		"pry": return (t as Boulder).global_position if t != null and (t as Boulder).state == "perched" else Vector3.INF
		"take": return cart.position if cart != null and not cart.gone else Vector3.INF
	return Vector3.INF

## Carry out a band's prepared order now; false if it had none. A target that is gone falls back to the sensible thing
## (the nearest Roman unit; a boulder already fallen is dropped).
func execute_prepared(sq: Squad) -> bool:
	if sq.prepared.is_empty() or sq.count() == 0: return false
	var p: Dictionary = sq.prepared
	sq.prepared = {}
	var t = p["target"]
	match p["kind"]:
		"attack":
			var foe: Squad = t if t != null and (t as Squad).count() > 0 and not (t as Squad).routed else _nearest_roman_squad(sq.centroid())
			if foe != null: order_attack(sq, foe, bool(p["run"]))
		"move": order_move(sq, t, p["run"])
		"pry":
			if t != null and (t as Boulder).state == "perched": order_pry(sq, t)
		"take":
			if cart != null and not cart.gone: order_take(sq, cart)
		"stay": pass
	return true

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
		"rolling": return ["Rolling rock", "", "busy"]
		"rest": return ["Fallen rock", "it stays on the road: the Romans have to go round it", "done"]
		"prying": return ["Prying the rock", "", "ok"]
	if phase == "place":
		return ["Loose rock", "when the column arrives, a band of warriors can release it onto the road", "busy"]
	if phase != "battle": return ["Loose rock", "", "busy"]
	if sq == null or sq.count() == 0: return ["Loose rock", "pick a squad (1–3)", "busy"]
	if sq.order == "retreat": return ["Loose rock", "this squad is withdrawing", "busy"]
	var lev := lever_squad(b, sq)
	if lev == null: return ["Loose rock", "only warriors can release it, and no squad is free", "busy"]
	var t := int(round(walk_time(lev, b.stand_point()) + Boulder.PRY_TIME))
	if lev != sq:
		return ["Loose rock", "slingers cannot move it; click to propose it to %s (~%d s) and confirm" % [lev.name, t], "ok"]
	return ["Loose rock", "right click: %s will release it (~%d s)" % [lev.name, t], "ok"]


func order_move(sq: Squad, to: Vector2, run: bool) -> void:
	if sq.order == "retreat" or sq.count() == 0: return
	run = run and not sq.winded
	_cancel_task(sq)
	sq.leader = sq.centroid()
	sq.set_path(nav.find_path(sq.leader, to), run)
	sq.order = "move"
	if run: _reveal(sq)

## `run`: the approach is at a run (a band charges the last stretch whatever its gait, see `_breath`).
func order_attack(sq: Squad, enemy: Squad, run := true) -> void:
	if sq.order == "retreat" or sq.count() == 0: return
	_cancel_task(sq)
	sq.order = "attack"; sq.target_squad = enemy; sq.running = run and not sq.winded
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
		if execute_prepared(sq): continue   # a band with a prepared order does that, not the default charge
		var foe := _nearest_roman_squad(sq.centroid())
		if foe != null and sq.order != "take" and sq.order != "follow": order_attack(sq, foe)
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
		a.position = _ground(sq.walk_slot(a.index, nav))

func begin_battle() -> void:
	if phase == "place": phase = "battle"; _march.play()

# ─────────── combat ───────────

func strike(a: Agent, t: Agent) -> void:
	if combat_mode == COMBAT_MODE_CORE_CP5:
		stats["legacy_path_guarded"] = int(stats.get("legacy_path_guarded", 0)) + 1
		return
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
		Fx.burst(self, t.position + Vector3(0, 1.2, 0), Fx.DUST, 7, 2.4, 0.16)
		sfx.play("thud", t.position + Vector3(0, 1.2, 0), -4.0)
		if visual_rng.randf() < 0.5: sfx.play("clash%d" % (visual_rng.randi() % 3 + 1), t.position + Vector3(0, 1.3, 0), -8.0)
	else:
		sfx.play("clash%d" % (visual_rng.randi() % 3 + 1), t.position + Vector3(0, 1.3, 0), -3.0)
		if t.shield and t.windup <= 0.0: t.oneshot("Shield_OneShot", 0.4)   # (Sword_Block throws the shield arm out to the side)
	if t.side == "lus" and t.squad.hidden: _reveal(t.squad)

## The player's blow on a Roman (from PlayerController): surprise bonus and alarm as for any ambush strike, damage,
## a stagger and a knock back that grow with the charge, and the sound of it.
func player_hit(a: Agent, t: Agent, dmg: float, power: float) -> void:
	if combat_mode == COMBAT_MODE_CORE_CP5:
		stats["legacy_path_guarded"] = int(stats.get("legacy_path_guarded", 0)) + 1
		return
	if not signal_used and phase == "battle": give_signal()   # Viriato's first blow is the signal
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
	sfx.play("clash%d" % (visual_rng.randi() % 3 + 1), at, -4.0)
	shake(0.18 + 0.25 * (power - 0.8), t.position)
	hitstop.emit(0.045 + 0.035 * (power - 0.8))

## Viriato's javelin leaves his hand along `vel` (see Javelin.launch_velocity). Throwing is noise: it shows where he is.
func throw_javelin(a: Agent, from: Vector3, vel: Vector3) -> void:
	if combat_mode == COMBAT_MODE_CORE_CP5:
		stats["legacy_path_guarded"] = int(stats.get("legacy_path_guarded", 0)) + 1
		return
	var j := Javelin.new()
	var model := troops.piece_node("pilum")
	j.add_child(model)
	add_child(j)
	j.match_ref = self; j.thrower = a; j.vel = vel
	j.position = from
	javelins.append(j)
	stats["jav_thrown"] = int(stats.get("jav_thrown", 0)) + 1
	sfx.play("sling", from, -2.0)
	if a.squad.hidden: _reveal(a.squad)

## A javelin meets a Roman. A shield turned toward the thrower takes half of it.
func javelin_hit(a: Agent, t: Agent, at: Vector3) -> void:
	if combat_mode == COMBAT_MODE_CORE_CP5:
		stats["legacy_path_guarded"] = int(stats.get("legacy_path_guarded", 0)) + 1
		return
	var dmg := rng.randf_range(38.0, 52.0)
	var facing := Vector2(sin(t.yaw), cos(t.yaw))
	var from2 := Vector2(a.position.x, a.position.z) if a != null else t.p2()
	var shielded: bool = t.shield and facing.dot((from2 - t.p2()).normalized()) > 0.3
	if shielded: dmg *= 0.5
	stats["jav_hits"] = int(stats.get("jav_hits", 0)) + 1
	Fx.burst(self, at, Fx.SPARK if shielded else Fx.BLOOD_DARK, 12, 3.2, 0.14)
	sfx.play("stone_hit" if not shielded else "clash1", at, 0.0)
	shake(0.3, t.position)
	t.hurt(dmg, from2)
	if t.alive and not t.squad.alerted: _alert(t.squad, from2, true)

func _missile_arc(from: Vector3, to: Vector3, arc_h: float, u: float) -> Vector3:
	return from.lerp(to, u) + Vector3(0.0, sin(u * PI) * arc_h, 0.0)

func _throw_stone(a: Agent, t: Agent) -> void:
	var from := a.position + Vector3(0, 1.7, 0)
	var to := t.position + Vector3(0, 1.1, 0)
	var d := from.distance_to(to)
	var is_javelin := a.kit.has("javelin")
	var stone: Node3D
	if is_javelin:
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
	_missiles.append({
		"node": stone,
		"attacker": a,
		"attacker_pos": a.p2(),
		"target": t,
		"from": from,
		"to": to,
		"distance": d,
		"arc_h": d * 0.12,
		"elapsed": 0.0,
		"duration": dur,
		"is_javelin": is_javelin,
	})
	if a.squad.hidden: _reveal(a.squad)

## Advances AI stones and velite javelins strictly inside the fixed simulation step (never via frame-bound Tweens).
func _step_missiles(dt: float) -> void:
	var keep: Array[Dictionary] = []
	for rec: Dictionary in _missiles:
		var elapsed: float = float(rec["elapsed"]) + dt
		var dur: float = maxf(float(rec["duration"]), 0.001)
		var u := clampf(elapsed / dur, 0.0, 1.0)
		var node: Variant = rec.get("node")
		var from: Vector3 = rec["from"] as Vector3
		var to: Vector3 = rec["to"] as Vector3
		var arc_h: float = float(rec["arc_h"])
		if node != null and is_instance_valid(node):
			var n3 := node as Node3D
			n3.position = _missile_arc(from, to, arc_h, u)
			if bool(rec["is_javelin"]):
				var ahead := _missile_arc(from, to, arc_h, minf(u + 0.05, 1.0)) - n3.position
				if ahead.length_squared() > 0.000001:
					n3.look_at(n3.position + ahead, Vector3.UP, true)
		if elapsed < dur:
			rec["elapsed"] = elapsed
			keep.append(rec)
			continue
		if node != null and is_instance_valid(node):
			(node as Node).queue_free()
		var t: Variant = rec.get("target")
		if t == null or not is_instance_valid(t):
			continue
		var tgt := t as Agent
		if not tgt.alive or tgt.gone:
			continue
		var a: Variant = rec.get("attacker")
		var att: Agent = a as Agent if (a != null and is_instance_valid(a)) else null
		var att_pos: Vector2 = att.p2() if att != null else (rec["attacker_pos"] as Vector2)
		var d: float = float(rec["distance"])
		var chance := 0.62 - d / 90.0 + (0.2 if tgt.disorder > 0.0 else 0.0)
		if rng.randf() < chance:
			var dmg := rng.randf_range(24.0, 34.0)
			if tgt.controller is PlayerController:
				if att != null:
					(tgt.controller as PlayerController).receive(att, dmg)   # the shield answers a javelin too
				continue
			var facing := Vector2(sin(tgt.yaw), cos(tgt.yaw))
			var dir_to := att_pos - tgt.p2()
			if tgt.shield and dir_to.length_squared() > 1e-8 and facing.dot(dir_to.normalized()) > 0.3:
				dmg *= 0.4
			tgt.hurt(dmg, att_pos)
			sfx.play("stone_hit", to, -4.0)
			if tgt.side == "rom" and not tgt.squad.alerted: _alert(tgt.squad, att_pos, true)
	_missiles = keep

## A spear or pilum let fall at a soldier's feet when he draws his sword: it stays on the ground.
func drop_weapon(a: Agent, held: Node3D) -> void:
	held.visible = false
	var name_: String = held.name
	var w := troops.piece_node(name_)
	add_child(w)
	var p := a.p2() + Vector2.from_angle(visual_rng.randf() * TAU) * 0.5
	var yaw := visual_rng.randf() * TAU
	w.position = Vector3(p.x, terrain.height_at(p.x, p.y) + 0.03, p.y)
	w.basis = Basis(Vector3.UP, yaw)
	w.translate_object_local(Vector3(0, 0, -1.0))   # the grip is the origin: centre the shaft on the spot

func drop_bundle(a: Agent) -> void:
	a.set_carrying(false)
	var b := Props.bundle()
	add_child(b)
	b.position = a.position + Vector3(0, 0.18, 0)
	loose_bundles.append(b)

func on_death(a: Agent) -> void:
	if a.sim_id >= 0:
		spatial_grid.remove(a.sim_id)
		combat_ai.clear_unit(a.sim_id)
	sfx.play("death", a.position + Vector3(0, 1.0, 0), -2.0)
	if a.side == "lus": stats["lus_dead"] += 1
	else:
		stats["rom_dead"] += 1
		if a.role == "officer": officer_dead = true

func on_leave(a: Agent) -> void:
	if a.sim_id >= 0:
		spatial_grid.remove(a.sim_id)
		combat_ai.clear_unit(a.sim_id)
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
	if not stats.has("first_alert"): stats["first_alert"] = snappedf(time, 0.1)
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
	if active_scenario != null and active_scenario.mode == "skirmish":
		_detours()
		for sq in rom:
			if sq.count() == 0 or sq.routed:
				continue
			if active_scenario.allow_routing and (sq.losses() >= 0.55 or (officer_dead and sq.losses() >= 0.3)):
				_rout(sq)
				continue
			if sq.order == "attack" and (sq.target_squad == null or sq.target_squad.count() == 0):
				var best_l: Squad = null
				var bd := INF
				for lsq in lus:
					if lsq.count() == 0:
						continue
					var d := sq.centroid().distance_to(lsq.centroid())
					if d < bd:
						bd = d
						best_l = lsq
				sq.target_squad = best_l
		return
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
		if foe != null and not _can_reach(sq, foe.squad): foe = null   # seen up on the cliff: not worth the long way round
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
			sq.order = "attack"; sq.target_squad = foe.squad; sq.calm_t = 0.0; sq.lost_t = 0.0
		elif sq.order == "attack" and sq.lost_t < 3.0 and sq.target_squad != null and sq.target_squad.count() > 0:
			sq.lost_t += 0.25   # out of sight for a moment (a crest, a tree): keep at it for three seconds
		else:
			# a marching column that halts keeps its head where it is (the leader jumping to the middle of the column
			# sent the front half walking back through the rear: a whole unit about-turning at once)
			# an attack that ends closes up in a block where the men stand (re-forming the column turned half of them round)
			if sq.order == "attack": sq.order = "hold"; sq.leader = sq.centroid(); sq.column = false
			elif sq.order == "march":
				# Alerted by a noise or a horn but nobody in sight: there is nothing to stop for, so the column keeps
				# its pace. (Freezing here put the whole column dead still where the noise reached it, right under the
				# rock, which read as foreknowledge.)
				pass
			sq.calm_t += 0.25
			if sq.calm_t > 22.0 and (cart == null or not cart.blocked):
				sq.alerted = false; sq.calm_t = 0.0
				if sq.order != "march":   # a column already marching keeps its head (re-seating it would turn the front half round)
					sq.leader = sq.centroid(); sq.set_path(_road_path(sq.leader.x)); sq.order = "march"; sq.column = true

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

## Whether a Roman unit can get at a band by a sensible path (at most 1.8 times the straight line, or 25 m more): a band
## seen on the cliff top above the road is not chased round by the long way, which sent whole units up the slope and
## back down again as they lost and found it. Checked every two seconds per pair.
func _can_reach(sq: Squad, target: Squad) -> bool:
	var rec: Array = sq.reach.get(target, [-99.0, true])
	if time - float(rec[0]) < 2.0: return rec[1]
	var a := sq.centroid(); var b := target.centroid()
	var path := nav.find_path(a, b)
	var d := 0.0
	var prev := a
	for q in path:
		d += prev.distance_to(q); prev = q
	var straight := a.distance_to(b)
	var ok := path.size() > 0 and prev.distance_to(b) < 6.0 and d <= maxf(straight * 1.8, straight + 25.0)
	sq.reach[target] = [time, ok]
	return ok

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
	sync_spatial_grid()
	_in_step = true
	if diag_on:
		_diag_k += 1
		if _diag_k % 6 == 0: _diag_sample()
	_ai_t += dt
	if _ai_t >= 0.25:
		_ai_t = 0.0
		_ai_tick()
	for sq in lus:
		sq.update(dt, nav)
		_breath(sq, dt)
	for sq in rom:
		if sq.escort and sq.order == "march" and cart != null and not cart.gone:
			sq.leader = Vector2(cart.station - 5.0, valley.road_z(cart.station - 5.0))
			sq.heading = atan2(2.0, valley.road_z(cart.station - 3.0) - valley.road_z(cart.station - 5.0))
		else:
			sq.update(dt, nav)
		if sq.order == "march" and sq.leader.x > Valley.W + 12.0:
			for a in sq.alive_members(): a.leave()
	if combat_mode == COMBAT_MODE_CORE_CP5:
		_refresh_combat_director()
	for a in agents: a.tick(dt)
	_step_combat_core(dt)
	for b in boulders: b.tick(dt)
	for j in javelins: j.step(dt)
	javelins = javelins.filter(func(j: Javelin) -> bool: return not j.done)
	_step_missiles(dt)
	if cart != null: cart.tick(dt)
	_tasks(dt)
	_in_step = false
	_step_index += 1
	_update_march_sound()
	_check_end()

func _refresh_combat_director() -> void:
	_core_units_cache.clear()
	for a in agents:
		if a.combat == null:
			continue
		a.sync_combat_to_core()
		if a.alive and not a.gone:
			_core_units_cache.append(a.combat)
	_core_units_cache.sort_custom(func(x: CombatUnit, y: CombatUnit) -> bool:
		return x.state.entity_id < y.state.entity_id
	)
	combat_director.refresh(_core_units_cache, combat_ai.current_targets(), combat_weapons, combat_difficulty)

func _step_combat_core(dt: float) -> void:
	combat_events.clear()
	if combat_mode != COMBAT_MODE_CORE_CP5:
		_pending_locomotion_events.clear()
		for a in agents:
			a.sync_combat_to_core()
		return
	if not _pending_locomotion_events.is_empty():
		for lev: CombatEvent in _pending_locomotion_events:
			combat_events.append(lev)
		_pending_locomotion_events.clear()
	var active_units: Array[CombatUnit] = []
	_unit_grid.clear()
	for a in agents:
		if a.combat == null:
			continue
		a.sync_combat_to_core()
		if a.alive and not a.gone:
			active_units.append(a.combat)
			_unit_grid.insert(a.sim_id, a.p2(), a.combat)
	if not active_units.is_empty():
		CombatResolver.resolve_step(active_units, combat_weapons, combat_timings, dt, _step_index, time, combat_events, _unit_grid)
	for i in combat_events.size():
		if combat_events[i].type == CombatEvent.Type.PROJECTILE_RELEASED:
			_spawn_core_projectile(combat_events[i])
	_step_core_projectiles(dt)
	for i in combat_events.size():
		var ev := combat_events[i]
		ev.seq = i
		if ev.type == CombatEvent.Type.HIT_LANDED or ev.type == CombatEvent.Type.GUARD_BROKEN:
			var def_a := agent_by_id(ev.defender_id)
			var att_a := agent_by_id(ev.attacker_id)
			if def_a != null:
				def_a.core_death_from = att_a.p2() if att_a != null else (ev.position - ev.direction)
				def_a.core_death_knock = clampf(ev.knockback.length() * 0.45, 0.35, 1.8)
		var att_ctrl := agent_by_id(ev.attacker_id)
		if att_ctrl != null and att_ctrl.controller is PlayerController:
			(att_ctrl.controller as PlayerController).record_core_event(ev, att_ctrl.sim_id)
		var def_ctrl := agent_by_id(ev.defender_id)
		if def_ctrl != null and def_ctrl != att_ctrl and def_ctrl.controller is PlayerController:
			(def_ctrl.controller as PlayerController).record_core_event(ev, def_ctrl.sim_id)
	for a in agents:
		if a.combat != null:
			a.apply_combat_from_core()
			if a.controller is PlayerController:
				(a.controller as PlayerController)._sync_from_core(a)
	if not combat_events.is_empty():
		presentation_bridge.consume_events(self, combat_events)
		if record_combat_events:
			for ev: CombatEvent in combat_events:
				combat_event_log.append(ev.to_dict())
		combat_events_emitted.emit(combat_events)
	presentation_bridge.sync_agents(self, dt)

func _spawn_core_projectile(ev: CombatEvent) -> void:
	var att := agent_by_id(ev.attacker_id)
	if att == null or att.combat == null:
		return
	var weapon: WeaponProfile = combat_weapons.get(ev.weapon_id) as WeaponProfile
	if weapon == null:
		return
	var fwd2 := ev.direction.normalized() if ev.direction.length_squared() > 1e-8 else CombatFSM.forward_of(att.combat.state.yaw)
	var from := att.position + Vector3(0.0, 1.55, 0.0) + Vector3(fwd2.x, 0.0, fwd2.y) * 0.45
	var spd := maxf(weapon.projectile_speed, 8.0)
	var grav := Javelin.GRAVITY
	var vel3 := Vector3(fwd2.x * spd, 1.6, fwd2.y * spd)
	if att.controller is PlayerController:
		var pc_aim := (att.controller as PlayerController).aim_point
		if pc_aim.distance_squared_to(from) > 0.25:
			var to_aim := pc_aim - from
			var horiz := Vector2(to_aim.x, to_aim.z).length()
			var flight_t := clampf(horiz / spd, 0.05, 2.5)
			vel3 = Vector3(to_aim.x / flight_t, (to_aim.y + 0.5 * grav * flight_t * flight_t) / flight_t, to_aim.z / flight_t)
	elif att.combat.intent.target_id >= 0:
		var tgt := agent_by_id(att.combat.intent.target_id)
		if tgt != null and tgt.alive and not tgt.gone:
			var aim_p := tgt.position + Vector3(0.0, 1.18, 0.0)
			var horiz_d := att.p2().distance_to(tgt.p2())
			var flight_t := clampf(horiz_d / spd, 0.05, 2.5)
			var lead2 := tgt.vel * minf(flight_t * 0.35, 0.35)
			aim_p.x += lead2.x
			aim_p.z += lead2.y
			var to_t := aim_p - from
			vel3 = Vector3(to_t.x / flight_t, (to_t.y + 0.5 * grav * flight_t * flight_t) / flight_t, to_t.z / flight_t)
	var node: Node3D
	var is_jav := weapon.id == &"hasta_velitaris"
	if is_jav:
		node = troops.piece_node("pilum")
	else:
		var sphere := MeshInstance3D.new()
		var sm := SphereMesh.new(); sm.radius = 0.06; sm.height = 0.12; sphere.mesh = sm
		var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.5, 0.48, 0.44); sphere.material_override = mat
		node = sphere
	add_child(node)
	node.position = from
	_core_projectiles.append({
		"node": node,
		"attacker_id": att.sim_id,
		"attacker_side": att.combat.state.side,
		"weapon_id": weapon.id,
		"attack_id": ev.attack_id,
		"origin": att.p2(),
		"pos": from,
		"vel": vel3,
		"gravity": grav,
		"hit_radius": 0.52,
		"age": 0.0,
		"max_age": 3.5,
		"is_javelin": is_jav,
		"power": ev.power if ev.power > 0.0 else 1.0,
	})
	if att.squad != null and att.squad.hidden:
		_reveal(att.squad)

static func _seg_point_dist_sq_2d(a: Vector2, b: Vector2, p: Vector2) -> Dictionary:
	var ab := b - a
	var ab_sq := ab.length_squared()
	var t := 0.0
	if ab_sq > 1e-10:
		t = clampf((p - a).dot(ab) / ab_sq, 0.0, 1.0)
	var closest := a + ab * t
	return {"t": t, "dist_sq": p.distance_squared_to(closest)}

func _step_core_projectiles(dt: float) -> void:
	if _core_projectiles.is_empty():
		return
	var keep: Array[Dictionary] = []
	for rec: Dictionary in _core_projectiles:
		var age: float = float(rec["age"]) + dt
		var prev: Vector3 = rec["pos"] as Vector3
		var vel3: Vector3 = rec["vel"] as Vector3
		vel3.y -= float(rec["gravity"]) * dt
		var next := prev + vel3 * dt
		var prev2 := Vector2(prev.x, prev.z)
		var next2 := Vector2(next.x, next.z)
		var mid2 := (prev2 + next2) * 0.5
		var hit_r: float = float(rec["hit_radius"])
		var search_r := prev2.distance_to(next2) * 0.5 + hit_r + 0.5
		var att_id: int = int(rec["attacker_id"])
		var att_side: StringName = rec["attacker_side"] as StringName
		var hit_agent: Agent = null
		var best_t := 2.0
		var hit_y := next.y
		for raw: Variant in spatial_grid.query_radius(mid2, search_r, att_id):
			var cand := raw as Agent
			if cand == null or not cand.alive or cand.gone or cand.combat == null:
				continue
			if cand.combat.state.side == att_side:
				continue
			var seg := _seg_point_dist_sq_2d(prev2, next2, cand.p2())
			if float(seg["dist_sq"]) > hit_r * hit_r:
				continue
			var t_hit: float = float(seg["t"])
			var py := lerpf(prev.y, next.y, t_hit)
			var base_y := cand.position.y
			var top_y := base_y + (1.35 if cand.crouch else 1.90)
			if py < base_y - 0.1 or py > top_y:
				continue
			if t_hit < best_t or (is_equal_approx(t_hit, best_t) and (hit_agent == null or cand.sim_id < hit_agent.sim_id)):
				best_t = t_hit
				hit_agent = cand
				hit_y = py
		var node: Variant = rec.get("node")
		if hit_agent != null:
			var weapon: WeaponProfile = combat_weapons.get(rec["weapon_id"]) as WeaponProfile
			var att := agent_by_id(att_id)
			var att_state: CombatState
			var att_prof: UnitCombatProfile
			if att != null and att.combat != null:
				att_state = att.combat.state
				att_prof = att.combat.profile
			else:
				att_prof = CombatProfiles.default_units().get(&"velite") as UnitCombatProfile
				att_state = CombatState.new()
				att_state.entity_id = att_id
				att_state.side = att_side
				att_state.position = rec["origin"] as Vector2
				att_state.attack_id = int(rec["attack_id"])
			var saved_pos := att_state.position
			att_state.position = rec["origin"] as Vector2
			var head_hit := (hit_y - hit_agent.position.y) >= (1.15 if hit_agent.crouch else 1.58)
			if weapon != null:
				CombatResolver.resolve_hit(att_state, att_prof, hit_agent.combat.state, hit_agent.combat.profile,
					weapon, _step_index, time, combat_events, true, head_hit, float(rec["power"]), false)
				if not hit_agent.combat.state.alive:
					_unit_grid.remove(hit_agent.sim_id)
			att_state.position = saved_pos
			if node != null and is_instance_valid(node):
				(node as Node).queue_free()
			continue
		var ground_y := terrain.height_at(next.x, next.z)
		if next.y <= ground_y + 0.04 or age >= float(rec["max_age"]) or not on_field(next2):
			if node != null and is_instance_valid(node):
				(node as Node).queue_free()
			continue
		rec["pos"] = next
		rec["vel"] = vel3
		rec["age"] = age
		if node != null and is_instance_valid(node):
			var n3 := node as Node3D
			if bool(rec["is_javelin"]) and vel3.length_squared() > 0.04:
				n3.look_at_from_position(next, next + vel3, Vector3.UP, true)
			else:
				n3.position = next
		keep.append(rec)
	_core_projectiles = keep

## A band's wind (T2.2). Running drains it, walking gives a little back, standing still gives it back fast. At zero the band
## drops to a walk and stays there until it has some wind again. A band closing on its target charges the last stretch
## whatever its gait (it costs wind like any run). Bands following Viriato are paced by him, not by this.
const BREATH_DRAIN := 4.5
const BREATH_WALK := 3.0
const BREATH_REST := 6.0
const BREATH_RECOVER := 35.0
const CHARGE_RANGE := 14.0

func _breath(sq: Squad, dt: float) -> void:
	var al := sq.alive_members()
	if al.is_empty() or sq.order == "follow": return
	if sq.order == "hold": sq.running = false   # standing still is quiet again (a stale run kept bands from hiding)
	var spd := 0.0
	for a in al: spd += a.speed_now
	spd /= al.size()
	if sq.order == "attack" and not sq.winded and not sq.running and sq.target_squad != null and sq.target_squad.count() > 0 \
			and sq.centroid().distance_to(sq.target_squad.centroid()) < CHARGE_RANGE:
		sq.running = true
	var on_the_move: bool = spd > 2.2 or (sq.order in ["move", "retreat", "take", "pry"] and sq.path_i < sq.path.size() and spd > 0.5)
	if sq.running and on_the_move: sq.breath = maxf(0.0, sq.breath - BREATH_DRAIN * dt)
	elif spd > 0.3: sq.breath = minf(100.0, sq.breath + BREATH_WALK * dt)
	else: sq.breath = minf(100.0, sq.breath + BREATH_REST * dt)
	if not sq.winded and sq.breath <= 0.0:
		sq.winded = true; sq.running = false
	elif sq.winded and sq.breath >= BREATH_RECOVER:
		sq.winded = false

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
	if cart.bundles <= 0: return ["empty", "there is no load left", "done"]
	var guards := romans_near(cart.p2(), CART_GUARD_RADIUS)
	var loading := 0.0
	for sq in _loot: loading = maxf(loading, float(_loot[sq]) / LOOT_TIME)
	if cart.moving:
		return ["%d bundles · moving" % cart.bundles, "to stop it: kill the oxen or block the road with a rock", "busy"]
	if guards > 0:
		return ["%d bundles · guarded" % cart.bundles, "%d Roman%s within %d m — drive them off or cut them down first" % [guards, "" if guards == 1 else "s", int(CART_GUARD_RADIUS)], "busy"]
	if loading > 0.0:
		return ["%d bundles · loading" % cart.bundles, "bundle on the back in %d%%" % int(loading * 100.0), "ok"]
	return ["%d bundles · free" % cart.bundles, "right click the cart to take the load", "ok"]

## Living Romans on the field within `r` metres of `p`.
func romans_near(p: Vector2, r: float) -> int:
	_ensure_spatial_grid()
	var n := 0
	for raw: Variant in spatial_grid.query_radius(p, r):
		var a := raw as Agent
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

func _eval_condition(cond: Dictionary) -> bool:
	var kind := String(cond.get("kind", ""))
	match kind:
		"eliminate_side":
			var ts := String(cond.get("target_side", ""))
			return (rom_on_field() == 0) if ts == "rom" else (lus_on_field() == 0)
		"eliminate_group":
			var gid := String(cond.get("group_id", ""))
			var sq: Squad = _groups_by_id.get(gid) as Squad
			return sq == null or sq.count() == 0
		"hero_dead":
			var hs := String(cond.get("side", "lus"))
			for a in agents:
				if a.side == hs and (a.role == "viriato" or a.role == "officer"):
					if a.alive and not a.gone:
						return false
			return true
		"survive_time":
			return time >= float(cond.get("seconds", 0.0))
	return false

func _finish_match(outcome: String, reason: String) -> void:
	phase = "end"
	if _march != null and is_instance_valid(_march):
		_march.stop()
	stats["time"] = time
	stats["lus_alive"] = lus_on_field()
	stats["rom_alive"] = rom_on_field()
	stats["outcome"] = outcome
	stats["outcome_reason"] = reason
	stats["cart_bundles_left"] = cart.bundles if cart != null else 0
	ended.emit(stats)

func _check_end() -> void:
	if active_scenario != null:
		var won := false
		var win_reason := ""
		for vc: Dictionary in active_scenario.victory_conditions:
			if _eval_condition(vc):
				won = true
				win_reason = String(vc.get("kind", "victory"))
				break
		var lost := false
		var loss_reason := ""
		for dc: Dictionary in active_scenario.defeat_conditions:
			if _eval_condition(dc):
				lost = true
				loss_reason = String(dc.get("kind", "defeat"))
				break
		if won and lost:
			_finish_match(ScenarioConfig.OUTCOME_DRAW, "mutual")
		elif won:
			_finish_match(ScenarioConfig.OUTCOME_VICTORY, win_reason)
		elif lost:
			_finish_match(ScenarioConfig.OUTCOME_DEFEAT, loss_reason)
		elif active_scenario.time_limit_s > 0.0 and time >= active_scenario.time_limit_s:
			_finish_match(ScenarioConfig.OUTCOME_TIMEOUT, "time_limit")
		return
	if lus_on_field() == 0:
		var legacy_out := ScenarioConfig.OUTCOME_VICTORY if int(stats.get("secured", 0)) > 0 else (ScenarioConfig.OUTCOME_RETREAT if int(stats.get("men_out", 0)) > 0 else ScenarioConfig.OUTCOME_DEFEAT)
		_finish_match(legacy_out, "lus_left_field")

# ─────────── behaviour diagnostics (--aidiag): what a playtester would call "strange" ───────────

var diag_on := false
var diag := {}
var _dg := {}      # agent -> last sample
var _dsq := {}     # squad -> [[time, order], ...]
var _diag_k := 0

func _dinc(k: String) -> void:
	diag[k] = int(diag.get(k, 0)) + 1

func _dev(kind: String, a: Agent) -> void:
	var ev: Array = diag.get("events", [])
	if ev.size() >= 120 or a == null: return
	ev.append([snappedf(time, 0.1), kind, a.side, a.squad.name, a.role, a.p2().round(), a.squad.order,
		a.target.squad.name if a.target != null else "-", snappedf(a.speed_now, 0.1)])
	diag["events"] = ev

## Every 0.1 s of game time, for every living soldier: abrupt reversals, standing still while wanting to go
## somewhere, switching between two living foes, "aimless" (alerted, nothing to do, far from his place, still),
## crowding (same side closer than 0.5 m), and squads whose order flips back within 4 s.
func _diag_sample() -> void:
	var dt := STEP * 6.0
	for a in agents:
		if not a.alive or a.gone: continue
		var sd := a.side + "_"
		var st: Dictionary = _dg.get(a, {"p": a.p2(), "v": Vector2.ZERO, "still": 0.0, "tgt": null, "idle": 0.0})
		var v: Vector2 = (a.p2() - (st["p"] as Vector2)) / dt
		var pv: Vector2 = st["v"]
		if v.length() > 0.8 and pv.length() > 0.8 and v.normalized().dot(pv.normalized()) < -0.5:
			_dinc(sd + "reversal"); _dev("reversal", a)
		var wants := a.has_goal and a.goal.distance_to(a.p2()) > 1.5 and a.windup <= 0.0 and a.disorder <= 0.0 and a.controller is AIController
		st["still"] = float(st["still"]) + dt if wants and v.length() < 0.15 else 0.0
		if float(st["still"]) >= 2.5 and float(st["still"]) < 2.5 + dt * 1.01: _dinc(sd + "stuck"); _dev("stuck", a)
		var pt = st["tgt"]
		if a.target != pt and a.target != null and pt != null and is_instance_valid(pt) and (pt as Agent).alive and not (pt as Agent).gone:
			_dinc(sd + "target_switch")
		var idle := a.squad.alerted and a.target == null and v.length() < 0.15 and a.p2().distance_to(a.squad.slot(a.index)) > 4.0 and a.controller is AIController
		st["idle"] = float(st["idle"]) + dt if idle else 0.0
		if float(st["idle"]) >= 5.0 and float(st["idle"]) < 5.0 + dt * 1.01: _dinc(sd + "aimless"); _dev("aimless", a)
		if v.length() > 0.25: diag[sd + "moving_samples"] = int(diag.get(sd + "moving_samples", 0)) + 1
		diag[sd + "samples"] = int(diag.get(sd + "samples", 0)) + 1
		st["p"] = a.p2(); st["v"] = v; st["tgt"] = a.target
		_dg[a] = st
	for i in agents.size():
		var a := agents[i]
		if not a.alive or a.gone: continue
		for j in range(i + 1, agents.size()):
			var b := agents[j]
			if b.side == a.side and b.alive and not b.gone and a.p2().distance_to(b.p2()) < 0.5: _dinc(a.side + "_crowd_pairs")
	for sq in lus + rom:
		var h: Array = _dsq.get(sq, [])
		if h.is_empty() or h[h.size() - 1][1] != sq.order:
			h.append([time, sq.order])
			if h.size() >= 3 and h[h.size() - 1][1] == h[h.size() - 3][1] and time - float(h[h.size() - 3][0]) < 4.0:
				_dinc(sq.side + "_order_flip")
				if sq.count() > 0: _dev("order_flip %s>%s" % [h[h.size() - 3][1], h[h.size() - 2][1]], sq.alive_members()[0])
		_dsq[sq] = h
