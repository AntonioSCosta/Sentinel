class_name CombatLab extends Node3D
## The Sentinel combat lab: a one-on-one duel that runs on the game's own simulation (LabSim, a Match reduced to the
## duel) with a directly controlled combatant (the PlayerController) against an individual AI soldier, plus the visual
## layer (camera, telegraph, feedback) and the combat event log the Codex animation system consumes.
##
## Phase 2 of the combat prototype series: the first playable Godot duel, built on the systems ported from the
## JavaScript prototype (prototype/combat-system-v1). No second combat engine: the lab only wires player input, AI
## input and combat events onto the existing Agent / PlayerController / AIController / Match code.

signal duelStarted
signal duelEnded(winner: Agent)

const STEP := 1.0 / 60.0

var sim: LabSim
var player_agent: Agent
var foe_agent: Agent
var pc: PlayerController
var ai: AIController
var cam: Camera3D
var valley: Valley
var terrain: Terrain
var troops: Troops
var duel_state := "ready"     # ready | playing | over
var duel_winner: Agent
var _ready_done := false
var _cam_yaw := 0.0
var _prev_state := -1
var _prev_player_alive := true
var _prev_foe_alive := true
var _prev_foe_hp := 0.0
var _prev_player_hp := 0.0
var _prev_blocks := 0
var _prev_parries := 0
var _prev_guard_breaks := 0

func _ready() -> void:
	valley = Valley.new()
	terrain = Terrain.new(valley); add_child(terrain); terrain.build()
	var atmosphere := Atmosphere.new(); add_child(atmosphere); atmosphere.build(valley)
	var sfx := Sfx.new(); add_child(sfx)
	troops = Troops.new()
	var nav := NavGrid.new(valley, terrain, [])
	sim = LabSim.new(valley, terrain, nav, troops, sfx)
	add_child(sim)
	_register_lab_input()
	_spawn_duel()
	var cam := Camera3D.new(); cam.name = "LabCam"; add_child(cam); self.cam = cam
	self.cam.current = true
	_ready_done = true
	sim.duelStarted.connect(_on_duel_started)
	sim.duelEnded.connect(_on_duel_ended)

func _register_lab_input() -> void:
	for a in ["combat_lab_attack", "combat_lab_block", "combat_lab_run", "combat_lab_move_forward", "combat_lab_move_back", "combat_lab_move_left", "combat_lab_move_right"]:
		if not InputMap.has_action(a): InputMap.add_action(a)
	var attack := InputEventMouseButton.new(); attack.button_index = MOUSE_BUTTON_LEFT; attack.pressed = true; attack.device = -1
	InputMap.action_add_event("combat_lab_attack", attack)
	var block := InputEventMouseButton.new(); block.button_index = MOUSE_BUTTON_RIGHT; block.pressed = true; block.device = -1
	InputMap.action_add_event("combat_lab_block", block)
	var run := InputEventKey.new(); run.keycode = KEY_SHIFT; run.pressed = true; run.device = -1
	InputMap.action_add_event("combat_lab_run", run)

func _spawn_duel() -> void:
	sim.start_duel()
	var rng := RandomNumberGenerator.new()
	var player_body := troops.make_man("lanceiro", rng.randi())
	var player := Agent.new(); sim.add_child(player)
	player.setup(sim, "lus", "warrior", player_body)
	var psq := Squad.new(); psq.name = "Lobos"; psq.side = "lus"; psq.key = 1; psq.order = "hold"; psq.speed = 1.6
	player.squad = psq; psq.members.append(player)
	player.position = _ground(Vector2(0.0, valley.road_z(0.0) + 14.0)); player.yaw = PI / 2.0
	player.max_hp = 100.0; player.hp = 100.0; player.alive = true; player.gone = false
	player.windup = 0.0; player.cooldown = 0.0; player.disorder = 0.0; player.blocking = false
	pc = PlayerController.new(); player.controller = pc; pc.attach(player)
	sim.agents.clear(); sim.agents.append(player)
	player_agent = player
	var foe_body := troops.make_man("legionario", rng.randi())
	var foe := Agent.new(); sim.add_child(foe)
	foe.setup(sim, "rom", "legionary", foe_body)
	var rsq := Squad.new(); rsq.name = "Legion"; rsq.side = "rom"; rsq.key = 2; rsq.order = "attack"; rsq.speed = 1.6; rsq.alerted = true; rsq.discovered = true; rsq.hidden = false
	foe.squad = rsq; rsq.members.append(foe)
	foe.position = _ground(Vector2(1.5, valley.road_z(1.5) + 14.0)); foe.yaw = -PI / 2.0
	foe.max_hp = 105.0; foe.hp = 105.0; foe.alive = true; foe.gone = false
	foe.windup = 0.0; foe.cooldown = 0.0; foe.disorder = 0.0; foe.blocking = false
	ai = AIController.new(); foe.controller = ai
	sim.agents.append(foe)
	foe_agent = foe
	duel_state = "playing"

func _ground(p: Vector2) -> Vector3:
	return Vector3(p.x, terrain.height_at(p.x, p.y), p.y)

func _process(dt: float) -> void:
	if not _ready_done: return
	if sim.phase == "end":
		_end_duel(foe_agent)
		return
	if duel_state != "playing": return
	var pc := self.pc
	pc.move = _move_vec()
	pc.run = Input.is_action_pressed("combat_lab_run")
	pc.attack_down = Input.is_action_pressed("combat_lab_attack") and pc.state == PlayerController.S.FREE
	pc.block_down = Input.is_action_pressed("combat_lab_block") and pc.state == PlayerController.S.FREE
	pc.aim_yaw = _cam_yaw
	sim._process(dt)
	_collect_events()
	_check_duel_end()
	if cam != null and player_agent != null and player_agent.alive:
		var p := player_agent.position
		var f := Vector3(sin(player_agent.yaw), 0.0, cos(player_agent.yaw))
		var dist := 3.4
		cam.global_position = p + (-f) * dist + Vector3(sin(_cam_yaw), 0.0, cos(_cam_yaw)) * 0.6
		cam.look_at(p + Vector3(sin(_cam_yaw), 0.0, cos(_cam_yaw)) * 1.8, Vector3.UP)

## Test-only entry: step the simulation directly (the headless checks do not go through the input path).
func sim_step(dt: float) -> void:
	sim._process(dt)

func _move_vec() -> Vector2:
	var mv := Vector2.ZERO
	if Input.is_action_pressed("combat_lab_move_forward"): mv.y += 1.0
	if Input.is_action_pressed("combat_lab_move_back"): mv.y -= 1.0
	if Input.is_action_pressed("combat_lab_move_left"): mv.x -= 1.0
	if Input.is_action_pressed("combat_lab_move_right"): mv.x += 1.0
	if mv.length() < 0.1: return Vector2.ZERO
	return mv.normalized()

func _on_duel_started() -> void:
	duel_state = "playing"

func _on_duel_ended(w: Agent) -> void:
	_end_duel(w)

func _end_duel(w: Agent) -> void:
	if duel_state == "over": return
	duel_state = "over"
	duel_winner = w

func _check_duel_end() -> void:
	if player_agent == null or foe_agent == null: return
	if not player_agent.alive: _end_duel(foe_agent)
	elif not foe_agent.alive: _end_duel(player_agent)

func _collect_events() -> void:
	if player_agent == null or foe_agent == null: return
	if not player_agent.alive and _prev_player_alive:
		_log_event("death", foe_agent, player_agent)
	if not foe_agent.alive and _prev_foe_alive:
		_log_event("death", player_agent, foe_agent)
	_prev_player_alive = player_agent.alive
	_prev_foe_alive = foe_agent.alive
	if foe_agent.hp < _prev_foe_hp:
		_log_event("hit", player_agent, foe_agent, _prev_foe_hp - foe_agent.hp, "hit")
	if player_agent.hp < _prev_player_hp:
		_log_event("hit", foe_agent, player_agent, _prev_player_hp - player_agent.hp, "hit")
	_prev_foe_hp = foe_agent.hp
	_prev_player_hp = player_agent.hp
	if pc != null:
		if int(pc.stats.get("blocks", 0)) > _prev_blocks:
			_log_event("block", player_agent, foe_agent, 0.0, "blocked")
		if int(pc.stats.get("parries", 0)) > _prev_parries:
			_log_event("block", player_agent, foe_agent, 0.0, "parried")
		if int(pc.stats.get("guard_breaks", 0)) > _prev_guard_breaks:
			_log_event("block", player_agent, foe_agent, 0.0, "guard_broken")
		_prev_blocks = int(pc.stats.get("blocks", 0))
		_prev_parries = int(pc.stats.get("parries", 0))
		_prev_guard_breaks = int(pc.stats.get("guard_breaks", 0))
	if pc.state != _prev_state:
		if pc.state == PlayerController.S.WINDUP:
			_log_event("attackStart", player_agent, foe_agent, 0.0, "windup")
		elif pc.state == PlayerController.S.RECOVER:
			_log_event("recovery", player_agent, foe_agent)
		_prev_state = pc.state

func _log_event(kind: String, attacker: Agent, defender: Agent, damage: float = 0.0, result: String = "") -> void:
	var ev := {"type": kind, "attacker": attacker, "defender": defender, "damage": damage, "result": result, "dir": Vector2.ZERO, "power": 1.0, "time": sim.time}
	sim.events.append(ev)
