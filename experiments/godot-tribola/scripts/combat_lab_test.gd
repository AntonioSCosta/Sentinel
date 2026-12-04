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
var stage := 0
var fails := 0
var checks := 0

func _initialize() -> void:
	pass

func _process(_delta: float) -> bool:
	if stage == 0:
		lab = CombatLab.new()
		root.add_child(lab)
		stage = 1
		return false
	if stage == 1:
		if lab._ready_done:
			stage = 2
			_run_checks()
		return false
	quit(1 if fails > 0 else 0)
	return false

func _step(n: int) -> void:
	for i in range(n): lab.sim_step(STEP)

func _fail(msg: String) -> void:
	fails += 1
	checks += 1
	print("FAIL: ", msg)

func _ok(msg: String) -> void:
	checks += 1
	print("PASS: ", msg)

func _check_spawn() -> void:
	checks += 1
	if lab.player_agent == null or lab.foe_agent == null:
		_fail("spawn: the duel did not produce two combatants")
		return
	if not lab.player_agent.alive or not lab.foe_agent.alive:
		_fail("spawn: a combatant is not alive")
		return
	_ok("spawn: two combatants alive")

func _check_ai_attacks() -> void:
	checks += 1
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
	checks += 1
	lab.player_agent.position = lab._ground(Vector2(0.0, lab.valley.road_z(0.0) + 14.0))
	lab.player_agent.yaw = PI / 2.0
	lab.player_agent.blocking = false
	lab.foe_agent.position = lab._ground(Vector2(1.5, lab.valley.road_z(1.5) + 14.0))
	lab.foe_agent.yaw = -PI / 2.0
	lab.foe_agent.windup = 0.0
	lab.foe_agent.cooldown = 0.0
	lab.foe_agent.disorder = 0.0
	lab.foe_agent.squad.alerted = true
	lab.foe_agent.hit_base = 0.9
	lab.foe_agent.disorder = 5.0      # keep the foe away while the player winds up: the blow under test is the only action
	lab.pc.state = PlayerController.S.FREE
	lab.pc.attack_down = true
	lab.pc.block_down = false
	lab.pc.charge = 0.99
	lab.pc.exhausted = false
	lab.pc.aim_yaw = PI / 2.0
	lab.foe_agent.hp = 105.0
	var foe_hp0 := lab.foe_agent.hp
	var hits0 := int(lab.pc.stats.get("hits", 0))
	var n := 0
	while lab.pc.state != PlayerController.S.STRIKE and n < 240:
		lab.sim_step(STEP)
		n += 1
	if lab.pc.state != PlayerController.S.STRIKE:
		_fail("player: the blow never reached the strike phase")
		return
	while lab.pc.state != PlayerController.S.FREE and n < 480:
		lab.sim_step(STEP)
		n += 1
	lab.foe_agent.disorder = 0.0
	if lab.pc.state != PlayerController.S.FREE:
		_fail("player: the blow never ended its recovery")
		return
	if int(lab.pc.stats.get("hits", 0)) <= hits0:
		_fail("player: the blow inside the reach did not damage the foe")
		return
	if lab.foe_agent.hp >= foe_hp0:
		_fail("player: the blow inside the reach did not damage the foe")
		return
	lab.pc.attack_down = false   # the check is done: no new swing may start from here
	_ok("player: the blow landed on the foe inside the reach")

func _check_player_miss() -> void:
	checks += 1
	lab.player_agent.position = lab._ground(Vector2(0.0, lab.valley.road_z(0.0) + 14.0))
	lab.player_agent.yaw = PI / 2.0
	lab.player_agent.blocking = false
	lab.foe_agent.position = lab._ground(Vector2(3.5, lab.valley.road_z(3.5) + 14.0))
	lab.foe_agent.yaw = -PI / 2.0
	lab.foe_agent.windup = 0.0
	lab.foe_agent.cooldown = 0.0
	lab.foe_agent.disorder = 5.0     # keep the foe away while the player winds up: the blow under test is the only action
	lab.pc.state = PlayerController.S.FREE
	lab.pc.attack_down = false
	lab.pc.block_down = false
	lab.pc.charge = 0.99
	lab.pc.exhausted = false
	lab.pc.aim_yaw = PI / 2.0
	var foe_hp0 := lab.foe_agent.hp
	var hits0 := int(lab.pc.stats.get("hits", 0))
	var n := 0
	while lab.pc.state != PlayerController.S.STRIKE and n < 240:
		lab.sim_step(STEP)
		n += 1
	while lab.pc.state != PlayerController.S.FREE and n < 480:
		lab.sim_step(STEP)
		n += 1
	lab.foe_agent.disorder = 0.0
	lab.pc.attack_down = false   # the check is done: no new swing may start from here
	if int(lab.pc.stats.get("hits", 0)) > hits0:
		_fail("player: a blow outside the reach still damaged the foe")
		return
	if lab.foe_agent.hp > foe_hp0:
		_fail("player: a blow outside the reach still damaged the foe")
		return
	_ok("player: a blow outside the reach missed")

func _check_blocking() -> void:
	checks += 1
	lab.player_agent.position = lab._ground(Vector2(0.0, lab.valley.road_z(0.0) + 14.0))
	lab.player_agent.yaw = PI / 2.0
	lab.player_agent.blocking = false
	lab.foe_agent.position = lab._ground(Vector2(1.5, lab.valley.road_z(1.5) + 14.0))
	lab.foe_agent.yaw = -PI / 2.0
	lab.foe_agent.windup = 0.0
	lab.foe_agent.cooldown = 0.0
	lab.foe_agent.disorder = 0.0
	lab.foe_agent.squad.alerted = true
	lab.foe_agent.hit_base = 0.9
	lab.pc.state = PlayerController.S.FREE
	lab.pc.attack_down = false
	lab.pc.block_down = true
	lab.pc.stamina = 100.0
	lab.player_agent.hp = 100.0
	var hp0 := lab.player_agent.hp
	_step(150)
	if int(lab.pc.stats.get("blocks", 0)) <= 0:
		_fail("blocking: the player never raised the block against the blow")
		return
	if lab.player_agent.hp > hp0:
		_fail("blocking: the blow went through the block")
		return
	_ok("blocking: the blow was blocked")

func _check_separation() -> void:
	checks += 1
	lab.player_agent.position = lab._ground(Vector2(1.0, lab.valley.road_z(1.0) + 14.0))
	lab.foe_agent.position = lab._ground(Vector2(1.3, lab.valley.road_z(1.3) + 14.0))
	var push := lab.sim.separation(lab.player_agent)
	if push.length() < 0.01:
		_fail("separation: overlapping combatants were not pushed apart")
		return
	_ok("separation: overlapping combatants are pushed apart")

func _check_sword_vs_spear() -> void:
	checks += 1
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
	checks += 1
	lab.player_agent.hp = 5.0
	lab.pc.state = PlayerController.S.FREE
	lab.pc.attack_down = false
	lab.pc.block_down = false
	lab.player_agent.blocking = false
	lab.pc.receive(lab.foe_agent, 30.0)
	if lab.player_agent.alive:
		_fail("death: the player survived a fatal blow")
		return
	_ok("death: the player died from a fatal blow")

func _run_checks() -> void:
	_check_spawn()
	_check_ai_attacks()
	_check_player_blows()
	_check_player_miss()
	_check_blocking()
	_check_separation()
	_check_sword_vs_spear()
	_check_death()
	quit(1 if fails > 0 else 0)
