extends SceneTree
## Headless automated checks for the Sentinel combat lab (experiments/godot-tribola/scripts/combat_lab*.gd).
##
## Usage, from the Godot project root (experiments/godot-tribola), after `godot --headless --path . --import`:
##
##   godot --headless --path . -s res://scripts/combat_lab_test.gd
##
## Builds the one-on-one duel, drives the fixed simulation and checks the ported combat rules: spawn, AI behaviour,
## reach, damage, blocking, recovery, death, separation and the sword-vs-spear transition.

const STEP := 1.0 / 60.0

var lab: CombatLab
var fails := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	lab = (load("res://scenes/combat_lab.tscn") as PackedScene).instantiate()
	root.add_child(lab)
	lab.set_process(false)
	_run_checks()
	lab.free()
	lab = (load("res://scenes/combat_lab.tscn") as PackedScene).instantiate()
	root.add_child(lab)
	lab.set_process(false)
	_check_playable_input()
	lab.free()
	quit(1 if fails > 0 else 0)

func _step(n: int) -> void:
	for i in range(n): lab.sim_step(STEP)

func _fail(msg: String) -> void:
	fails += 1
	print("FAIL: ", msg)

func _ok(msg: String) -> void:
	print("PASS: ", msg)

func _check_spawn() -> void:
	if lab.player_agent == null or lab.foe_agent == null:
		_fail("spawn: the duel did not produce two combatants")
		return
	if not lab.player_agent.alive or not lab.foe_agent.alive:
		_fail("spawn: a combatant is not alive")
		return
	_ok("spawn: two combatants alive")

func _check_ai_attacks() -> void:
	lab.player_agent.position = lab._ground(Vector2(0.0, lab.valley.road_z(0.0) + 14.0))
	lab.player_agent.yaw = PI / 2.0
	lab.player_agent.blocking = false
	lab.pc.state = PlayerController.S.FREE
	lab.pc.stamina = 100.0
	lab.foe_agent.position = lab._ground(Vector2(1.5, lab.valley.road_z(1.5) + 14.0))
	lab.foe_agent.yaw = -PI / 2.0
	lab.foe_agent.windup = 0.0
	lab.foe_agent.cooldown = 0.0
	lab.foe_agent.disorder = 0.0
	lab.foe_agent.squad.alerted = true
	lab.foe_agent.hit_base = 0.9
	var hp0 := lab.player_agent.hp
	_step(120)
	if lab.player_agent.hp >= hp0:
		_fail("ai: the legionary never landed a blow on the player in two seconds")
		return
	_ok("ai: the legionary attacked and struck the player")

func _check_player_blows() -> void:
	_prepare_swing(1.5)
	var hp := lab.foe_agent.hp
	var hits := int(lab.pc.stats["hits"])
	var swings := int(lab.pc.stats["swings"])
	_step(1)
	lab.pc.attack_down = false
	for i in range(90):
		if lab.pc.state == PlayerController.S.STRIKE: break
		_step(1)
	if lab.pc.state != PlayerController.S.STRIKE:
		_fail("player: the blow never entered STRIKE")
		return
	_step(1)
	if lab.foe_agent.hp >= hp:
		_fail("player: the sword did no damage in reach")
	else:
		_ok("player: the sword hit and did damage in reach")
	var hp_after_hit := lab.foe_agent.hp
	# Stop animation playback to prove that recovery depends on fixed steps alone.
	lab.player_agent.ap.stop()
	_step(90)
	if lab.pc.state == PlayerController.S.FREE and lab.pc._wind_t == 0.0:
		_ok("recovery: STRIKE and RECOVER completed without animation playback")
	else:
		_fail("recovery: the swing failed to return to FREE")
	if int(lab.pc.stats["hits"]) == hits + 1 and int(lab.pc.stats["swings"]) == swings + 1 and lab.foe_agent.hp == hp_after_hit:
		_ok("damage: exactly one hit through the full strike window")
	else:
		_fail("damage: the same attack registered multiple hits or swings")

func _prepare_swing(distance: float) -> void:
	lab.player_agent.position = lab._ground(Vector2(0.0, lab.valley.road_z(0.0) + 14.0))
	lab.player_agent.yaw = PI / 2.0
	lab.player_agent.blocking = false
	lab.player_agent.push = Vector2.ZERO
	lab.foe_agent.position = lab._ground(Vector2(distance, lab.player_agent.position.z))
	lab.foe_agent.yaw = -PI / 2.0
	lab.foe_agent.windup = 0.0
	lab.foe_agent.has_goal = false
	lab.foe_agent.push = Vector2.ZERO
	lab.foe_agent.disorder = 10.0
	lab.foe_agent.hp = lab.foe_agent.max_hp
	lab.pc.state = PlayerController.S.FREE
	lab.pc.stamina = 100.0
	lab.pc.exhausted = false
	lab.pc._gap_t = 0.0
	lab.pc.aim_yaw = PI / 2.0
	lab.pc.attack_down = true
	lab.pc.block_down = false

func _check_player_miss() -> void:
	_prepare_swing(3.5)
	var hp := lab.foe_agent.hp
	var hits := int(lab.pc.stats["hits"])
	_step(1)
	lab.pc.attack_down = false
	var began := lab.pc.state == PlayerController.S.WINDUP
	_step(90)
	if began and lab.pc.state == PlayerController.S.FREE and lab.foe_agent.hp == hp and int(lab.pc.stats["hits"]) == hits:
		_ok("player: a completed swing missed outside the reach")
	else:
		_fail("player: outside-reach check did not produce a clean miss")

func _check_blocking() -> void:
	_prepare_swing(1.5)
	lab.pc.attack_down = false
	lab.player_agent.hp = 100.0
	lab.player_agent.blocking = true
	lab.pc.block_t = 0.5
	var blocks := int(lab.pc.stats["blocks"])
	lab.pc.receive(lab.foe_agent, 30.0)
	var frontal := lab.player_agent.hp == 100.0 and int(lab.pc.stats["blocks"]) == blocks + 1
	var spent := lab.pc.stamina < 100.0
	lab.player_agent.yaw = -PI / 2.0
	lab.pc.receive(lab.foe_agent, 30.0)
	if frontal and is_equal_approx(lab.player_agent.hp, 100.0 - 30.0 * PlayerController.HERO_TAKEN) and int(lab.pc.stats["blocks"]) == blocks + 1:
		_ok("blocking: frontal guard blocked; the same blow from behind did damage")
	else:
		_fail("blocking: the guard did not distinguish front and rear")
	_step(140)
	if spent and is_equal_approx(lab.pc.stamina, 100.0):
		_ok("stamina: a frontal guard spent wind, which regenerated at rest")
	else:
		_fail("stamina: guard did not spend or regenerate wind")

func _check_charged_attack() -> void:
	_prepare_swing(1.5)
	_step(25)
	if lab.pc.state != PlayerController.S.WINDUP or lab.pc.charge <= 0.0 or lab.player_agent.ap.speed_scale != 0.0:
		_fail("charge: holding attack did not hold the ready pose")
		return
	_step(65)
	lab.pc.attack_down = false
	_step(20)
	if int(lab.pc.stats["full_charges"]) == 1 and lab.pc.state == PlayerController.S.FREE:
		_ok("charge: held attack reached full power and recovered")
	else:
		_fail("charge: full charge did not complete and recover")

func _check_separation() -> void:
	lab.player_agent.position = lab._ground(Vector2(1.0, lab.valley.road_z(1.0) + 14.0))
	lab.foe_agent.position = lab._ground(Vector2(1.3, lab.valley.road_z(1.3) + 14.0))
	var push := lab.sim.separation(lab.player_agent)
	if push.length() < 0.01:
		_fail("separation: overlapping combatants were not pushed apart")
		return
	_ok("separation: overlapping combatants are pushed apart")

func _check_sword_vs_spear() -> void:
	lab.player_agent.position = lab._ground(Vector2(0.0, lab.valley.road_z(0.0) + 14.0))
	lab.foe_agent.position = lab._ground(Vector2(1.5, lab.valley.road_z(1.5) + 14.0))
	lab.player_agent.yaw = PI / 2.0
	lab.foe_agent.yaw = -PI / 2.0
	lab.foe_agent.wield = "pole"
	lab.foe_agent.windup = 0.0
	lab.foe_agent.cooldown = 0.0
	lab.foe_agent.disorder = 0.0
	lab.foe_agent.squad.order = "attack"
	lab.foe_agent.squad.alerted = true
	_step(120)
	if lab.foe_agent.wield != "sword":
		_fail("sword-vs-spear: a polearm fighter never drew the sword in melee")
		return
	_ok("sword-vs-spear: the polearm drew the sword inside sword's length")

func _check_death() -> void:
	lab.player_agent.hp = 5.0
	lab.pc.state = PlayerController.S.FREE
	lab.pc.attack_down = false
	lab.pc.block_down = false
	lab.player_agent.blocking = false
	lab.pc.receive(lab.foe_agent, 30.0)
	_step(1)
	if lab.player_agent.alive or lab.duel_winner != lab.foe_agent or lab.duel_state != "over":
		_fail("death: the player survived a fatal blow")
		return
	_ok("death: the player died from a fatal blow")

func _run_checks() -> void:
	_check_spawn()
	_check_ai_attacks()
	_check_player_blows()
	_check_player_miss()
	_check_blocking()
	_check_charged_attack()
	_check_separation()
	_check_sword_vs_spear()
	_check_death()

func _check_playable_input() -> void:
	lab.foe_agent.disorder = 10.0
	var start := lab.player_agent.p2()
	var w := InputEventKey.new()
	w.physical_keycode = KEY_W
	w.keycode = KEY_W
	w.pressed = true
	Input.parse_input_event(w)
	Input.flush_buffered_events()
	for i in range(20):
		lab._process(STEP)
	w = w.duplicate()
	w.pressed = false
	Input.parse_input_event(w)
	Input.flush_buffered_events()
	if start.distance_to(lab.player_agent.p2()) > 0.2 and absf(lab.sim.time - STEP * 20) < 0.001:
		_ok("playable scene: W moved the player with one simulation tick per frame")
	else:
		_fail("playable scene: W movement or tick failed (distance %.3f, time %.3f)" % [start.distance_to(lab.player_agent.p2()), lab.sim.time])
	_prepare_swing(1.5)
	lab.pc.attack_down = false
	lab.foe_agent.hp = 1.0
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	lab._unhandled_input(click)
	lab._process(STEP)
	click.pressed = false
	lab._unhandled_input(click)
	for i in range(60):
		lab._process(STEP)
	if lab.duel_state == "over" and lab.duel_winner == lab.player_agent and not lab.foe_agent.alive:
		_ok("playable scene: left click killed the foe and awarded victory")
	else:
		_fail("playable scene: left click did not finish a winning duel")
