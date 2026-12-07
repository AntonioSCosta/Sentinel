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

var sim: LabSim
var player_agent: Agent
var foe_agent: Agent
var pc: PlayerController
var view: ThirdPerson
var _status: Label
var cam: Camera3D
var valley: Valley
var terrain: Terrain
var troops: Troops
var duel_state := "ready"     # ready | playing | over
var duel_winner: Agent
var _ready_done := false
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
	# Match also runs as a standalone node. The lab owns its tick here.
	sim.set_process(false)
	sim.step_finished.connect(_collect_events)
	sim.duelStarted.connect(_on_duel_started)
	sim.duelEnded.connect(_on_duel_ended)
	cam = Camera3D.new()
	add_child(cam)
	cam.current = true
	_spawn_duel()
	view = ThirdPerson.new(terrain)
	view.enter(player_agent, cam, pc)
	view.place(1.0, cam)
	_build_hud()
	_ready_done = true

func _build_hud() -> void:
	var hud := CanvasLayer.new()
	add_child(hud)
	var panel := PanelContainer.new()
	panel.position = Vector2(24, 24)
	hud.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["top", "bottom", "left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	panel.add_child(margin)
	_status = Label.new()
	margin.add_child(_status)
	_update_hud()

func _update_hud() -> void:
	var outcome := ""
	if duel_state == "over":
		outcome = "\n%s  ·  R Rematch" % ("Victory" if duel_winner == player_agent else "Defeat")
	_status.text = "SENTINEL  /  Combat Lab V1\nLusitanian %d/%d HP   ·   Wind %d%%   ·   Legionary %d/%d HP%s\nWASD Move  ·  Shift Run  ·  Mouse Aim  ·  LMB Strike  ·  RMB Guard  ·  Esc Quit" % [
		ceili(maxf(0.0, player_agent.hp)), int(player_agent.max_hp), ceili(pc.stamina),
		ceili(maxf(0.0, foe_agent.hp)), int(foe_agent.max_hp), outcome
	]

func _spawn_duel() -> void:
	sim.start_duel()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var player_body := troops.make_man("lanceiro", rng.randi())
	var player := Agent.new(); sim.add_child(player)
	player.setup(sim, "lus", "warrior", player_body)
	var psq := Squad.new(); psq.name = "Lobos"; psq.side = "lus"; psq.key = 1; psq.order = "hold"; psq.speed = 1.6
	player.squad = psq; psq.members.append(player)
	player.position = _ground(Vector2(0.0, valley.road_z(0.0) + 14.0)); player.yaw = PI / 2.0
	player.max_hp = 100.0; player.hp = 100.0; player.alive = true; player.gone = false
	player.windup = 0.0; player.cooldown = 0.0; player.disorder = 0.0; player.blocking = false
	player.draw_sword()
	pc = PlayerController.new()
	sim.agents.clear(); sim.agents.append(player)
	player_agent = player
	var foe_body := troops.make_man("legionario", rng.randi())
	var foe := Agent.new(); sim.add_child(foe)
	foe.setup(sim, "rom", "legionary", foe_body)
	var rsq := Squad.new(); rsq.name = "Legion"; rsq.side = "rom"; rsq.key = 2; rsq.order = "attack"; rsq.speed = 1.6; rsq.alerted = true; rsq.discovered = true; rsq.hidden = false
	foe.squad = rsq; rsq.members.append(foe)
	foe.position = _ground(Vector2(3.2, valley.road_z(0.0) + 14.0)); foe.yaw = -PI / 2.0
	foe.max_hp = 105.0; foe.hp = 105.0; foe.alive = true; foe.gone = false
	foe.windup = 0.0; foe.cooldown = 0.0; foe.disorder = 0.0; foe.blocking = false
	sim.agents.append(foe)
	foe_agent = foe
	_prev_player_hp = player.hp
	_prev_foe_hp = foe.hp

func _ground(p: Vector2) -> Vector3:
	return Vector3(p.x, terrain.height_at(p.x, p.y), p.y)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			var home := String(ProjectSettings.get_setting("application/run/main_scene", ""))
			if home != "" and home != scene_file_path:
				get_tree().change_scene_to_file(home)   # opened from the Game Shell: back to Tribola
			else:
				get_tree().quit()
			return
		if event.keycode == KEY_R and duel_state == "over":
			get_tree().reload_current_scene()
			return
	if duel_state == "playing":
		view.input(event)

func _process(dt: float) -> void:
	if not _ready_done or duel_state != "playing":
		return
	view.update(dt, cam, Input.is_physical_key_pressed(KEY_W), Input.is_physical_key_pressed(KEY_S),
		Input.is_physical_key_pressed(KEY_A), Input.is_physical_key_pressed(KEY_D), Input.is_physical_key_pressed(KEY_SHIFT))
	sim_step(dt)
	_update_hud()

## Both the playable scene and the headless checks use Match's fixed-step accumulator.
func sim_step(dt: float) -> void:
	sim.advance(dt)

func _on_duel_started() -> void:
	duel_state = "playing"

func _on_duel_ended(w: Agent) -> void:
	_end_duel(w)

func _end_duel(w: Agent) -> void:
	if duel_state == "over": return
	duel_state = "over"
	duel_winner = w
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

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
