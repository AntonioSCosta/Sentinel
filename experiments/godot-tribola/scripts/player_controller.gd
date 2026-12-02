class_name PlayerController
extends AgentController
## T2V: the player drives Viriato directly. It is a swap of the Agent's controller (the AIController is put back when
## the player returns to the tactical camera), so the squad, combat and match code are untouched.
##
## The combat is a small port of the browser game's model (src/combat.js: wind-up, strike, recovery, charge up to ×1.6,
## shield block by angle, a parry window, stamina that only the shield spends, a guard break when it runs out) and of
## its clip windows (src/rig.js: each swing is a time window of a UAL sword clip), with the blade sweep reduced to a
## reach-and-arc test (src/swing.js uses a capsule sweep; the Godot lab's intent dictionary is the same idea as the
## fields below). Not a definitive combat system: one swing, one guard, no combos.
##
## Input is written into the public fields by ThirdPerson (or by a bot) and read by `think`.

enum S { FREE, WINDUP, STRIKE, RECOVER, STAGGER }

# tuning
const WALK := 2.6                 # m/s (the tactical Viriato walks at 1.6: too slow to steer)
const RUN := 5.2
const REACH := 2.15               # m from Viriato to the foe's centre
const ARC_COS := 0.34             # ±70° in front
const HOLD_MAX := 1.0             # s of charge beyond the wind-up
const POWER_MIN := 0.8            # a tap hits for ×0.8, a full charge ×1.6
const POWER_MAX := 1.6
const STAGGER_HIT := 0.38
const STAGGER_BREAK := 0.7
const BLOCK_COS := 0.26           # ±75° in front
const PARRY_WINDOW := 0.28        # a guard raised this recently turns the blow back on the attacker
const STAMINA_MAX := 100.0
const BLOCK_COST := 16.0
const REGEN := 22.0
const REGEN_DELAY := 0.8
const HERO_TAKEN := 0.5           # damage taken from Roman swords (he is the hero: about ten blows unguarded)
const ASSIST_RANGE := 3.6         # a swing turns toward the nearest foe within this, inside ±70° of the aim
# clip windows, seconds into the clip: [wind-up ends, strike ends, recovery ends]
const CLIPS := {
	"Sword_Regular_A": [0.16, 0.30, 0.43],
	"Sword_Regular_B": [0.19, 0.31, 0.53],
	"Sword_Attack": [0.36, 0.56, 0.84],
}

# input (world space; written by ThirdPerson or a bot)
var move := Vector2.ZERO          # unit direction on the ground, or zero
var run := false
var attack_down := false
var block_down := false
var aim_yaw := 0.0                # the camera's heading: where a swing or the shield points

# state
var agent: Agent
var state := S.FREE
var stamina := STAMINA_MAX
var charge := 0.0                 # 0..1 while a swing is held
var block_t := 0.0                # seconds the shield has been up
var stagger_t := 0.0
var _regen_wait := 0.0
var _clip := ""
var _flip := false
var _hit := {}
var _power := 1.0
var _saved := {}
var kick := 0.0                   # camera punch to hand to ThirdPerson (0..1), read and cleared each frame
var flash := 0.0                  # hurt flash for the screen edge (0..1), decays in main
var stats := {"hits": 0, "kills": 0, "blocks": 0, "parries": 0, "damage_taken": 0.0, "guard_breaks": 0, "swings": 0, "full_charges": 0}

func attach(a: Agent) -> void:
	agent = a
	_saved = {"walk": a.walk_speed, "run": a.run_speed, "controller": a.controller}
	a.walk_speed = WALK; a.run_speed = RUN
	a.controller = self
	a.has_goal = false
	a.target = null

func detach() -> void:
	if agent == null: return
	agent.walk_speed = _saved["walk"]; agent.run_speed = _saved["run"]
	agent.controller = _saved["controller"]
	agent.face_override = NAN; agent.blocking = false; agent.release_anim()
	agent.has_goal = false
	agent = null

func hp_frac() -> float:
	return clampf(agent.hp / agent.max_hp, 0.0, 1.0) if agent != null else 0.0

func think(a: Agent, dt: float) -> void:
	a.crouch = false
	a.windup = 0.0   # the swing is run here, not by Agent.attack
	_regen_wait -= dt
	if stamina < STAMINA_MAX and _regen_wait <= 0.0 and not a.blocking:
		stamina = minf(STAMINA_MAX, stamina + REGEN * dt)
	match state:
		S.FREE: _free(a, dt)
		S.WINDUP: _windup(a, dt)
		S.STRIKE: _strike(a, dt)
		S.RECOVER: _recover(a, dt)
		S.STAGGER: _stagger(a, dt)

## Moving, or guarding; a click starts a swing.
func _free(a: Agent, dt: float) -> void:
	var guarding := block_down and stamina > 4.0
	if guarding and not a.blocking: block_t = 0.0
	a.blocking = guarding
	if guarding: block_t += dt
	if attack_down and not guarding:
		_begin_swing(a); return
	_steer(a, 1.0, guarding)

## Walk or run toward `move`; guarding slows and keeps the shield toward the aim.
func _steer(a: Agent, speed_k: float, guarding: bool) -> void:
	if move.length() > 0.1:
		a.set_goal(a.p2() + move.normalized() * 8.0, run and not guarding and speed_k >= 1.0)
		if speed_k < 1.0: a.running = false
	else:
		a.has_goal = false
		a.running = false
	a.face_override = aim_yaw if (guarding or speed_k < 1.0) else NAN

func _begin_swing(a: Agent) -> void:
	_assist(a)
	_flip = not _flip
	_clip = "Sword_Regular_A" if _flip else "Sword_Regular_B"
	_hit.clear(); charge = 0.0
	stats["swings"] += 1
	state = S.WINDUP
	a.blocking = false
	a.hold_anim(_clip, 4.0)
	a.ap.speed_scale = 1.1
	a.match_ref._reveal(a.squad)
	a.has_goal = false

func _windup(a: Agent, dt: float) -> void:
	var w: Array = CLIPS[_clip]
	var pos := a.ap.current_animation_position
	_steer_slow(a)
	if pos < float(w[0]) - 0.01:
		return
	# the blade is back: hold to charge, release to strike
	if attack_down and charge < 1.0 and not block_down:
		a.ap.speed_scale = 0.0
		charge = minf(1.0, charge + dt / HOLD_MAX)
		return
	_power = POWER_MIN + (POWER_MAX - POWER_MIN) * charge
	if charge >= 1.0:
		stats["full_charges"] += 1
		if a.ap.has_animation("Sword_Attack"):     # the overhead for a full charge
			_clip = "Sword_Attack"
			a.hold_anim(_clip, 4.0)
			a.ap.seek(float(CLIPS[_clip][0]), true)
	a.ap.speed_scale = 1.35
	a.push += Vector2(sin(a.yaw), cos(a.yaw)) * (1.4 + 1.4 * charge)   # his weight goes into the blow: half a step
	state = S.STRIKE
	a.match_ref.sfx.play("clash1", a.position + Vector3(0, 1.3, 0), -16.0)   # the air through the blade

func _steer_slow(a: Agent) -> void:
	# a little footwork while winding up, aimed where the swing goes
	if move.length() > 0.1: a.set_goal(a.p2() + move.normalized() * 8.0, false)
	else: a.has_goal = false
	a.running = false
	a.face_override = aim_yaw if _assisted == INF else _assisted
	a.walk_speed = WALK * 0.55

func _strike(a: Agent, dt: float) -> void:
	var w: Array = CLIPS[_clip]
	_steer_slow(a)
	var m := a.match_ref
	var c := a.p2()
	var fwd := Vector2(sin(a.yaw), cos(a.yaw))
	var reach := REACH + 0.25 * charge
	for t in m.agents:
		if t.side != "rom" or not t.alive or t.gone or _hit.has(t): continue
		var to := t.p2() - c
		var d := to.length()
		if d > reach or d < 0.01 or fwd.dot(to / d) < ARC_COS: continue
		_hit[t] = true
		var dmg := m.rng.randf_range(a.melee.x, a.melee.y) * _power
		m.player_hit(a, t, dmg, _power)
		Fx.burst(m, t.position + Vector3(0, 1.25, 0) - Vector3(to.x, 0, to.y) / d * 0.25, Fx.BLOOD_DARK if t.alive else Fx.DUST, 10 + int(8.0 * charge), 3.4, 0.2)
		kick = maxf(kick, 0.3 + 0.5 * charge)
		stats["hits"] += 1
		if not t.alive: stats["kills"] += 1
	if a.ap.current_animation_position >= float(w[1]):
		state = S.RECOVER
		a.ap.speed_scale = 1.0

func _recover(a: Agent, _dt: float) -> void:
	var w: Array = CLIPS[_clip]
	_steer_slow(a)
	# the shield can be raised out of the recovery (cuts it short, as in the browser game)
	if block_down and stamina > 4.0 and a.ap.current_animation_position > float(w[1]) + 0.05:
		_end_swing(a); return
	if a.ap.current_animation_position >= float(w[2]) - 0.02 or not a.ap.is_playing():
		_end_swing(a)

func _end_swing(a: Agent) -> void:
	state = S.FREE
	a.walk_speed = WALK
	a.release_anim()
	_assisted = INF

func _stagger(a: Agent, dt: float) -> void:
	stagger_t -= dt
	a.has_goal = false
	a.blocking = false
	if stagger_t <= 0.0:
		state = S.FREE
		a.release_anim()

var _assisted := INF

## The swing turns toward the nearest Roman inside ±70° of the aim, so a click lands where the player means it to.
func _assist(a: Agent) -> void:
	_assisted = INF
	var aim := Vector2(sin(aim_yaw), cos(aim_yaw))
	var best: Agent = null
	var bd := ASSIST_RANGE
	for t in a.match_ref.agents:
		if t.side != "rom" or not t.alive or t.gone: continue
		var to := t.p2() - a.p2()
		var d := to.length()
		if d < bd and d > 0.01 and aim.dot(to / d) > ARC_COS:
			bd = d; best = t
	if best != null:
		var to2 := best.p2() - a.p2()
		_assisted = atan2(to2.x, to2.y)
	else:
		_assisted = aim_yaw
	a.yaw = lerp_angle(a.yaw, _assisted, 0.7)

## A Roman blow lands on Viriato (called from Match.strike). Shield up and facing it: blocked, or parried when the
## shield went up just before. Otherwise damage, a stagger that breaks off whatever he was doing, and a knock back.
func receive(att: Agent, raw: float) -> void:
	var a := agent
	if a == null or not a.alive: return
	var m := a.match_ref
	var to_att := (att.p2() - a.p2()).normalized()
	var facing := Vector2(sin(a.yaw), cos(a.yaw))
	var front := facing.dot(to_att) > BLOCK_COS
	var dmg := raw * HERO_TAKEN
	if a.blocking and front and state == S.FREE:
		stats["blocks"] += 1
		var parry := block_t < PARRY_WINDOW
		stamina -= BLOCK_COST * (0.35 if parry else 1.0)
		_regen_wait = REGEN_DELAY
		m.sfx.play("clash%d" % (m.rng.randi() % 3 + 1), a.position + Vector3(0, 1.3, 0), 0.0)
		m.shake(0.35 if parry else 0.2, a.position)
		var shield_at := a.position + Vector3(0, 1.2, 0) + Vector3(to_att.x, 0, to_att.y) * 0.5
		if parry:
			Fx.burst(m, shield_at, Fx.PARRY, 34, 6.5, 0.16, 0.45)
			m.sfx.play("clash%d" % (m.rng.randi() % 3 + 1), shield_at, 4.0, 0.0)   # the ring of a blow turned back
			kick = maxf(kick, 0.7)
		else:
			Fx.burst(m, shield_at, Fx.SPARK, 16, 4.5, 0.12)
			kick = maxf(kick, 0.25)
		a.push += -to_att * (1.2 if parry else 0.8)
		if parry:
			stats["parries"] += 1
			att.windup = 0.0; att.cooldown = maxf(att.cooldown, 1.2)
			att.disorder = maxf(att.disorder, 0.9)   # staggered by the turned blow
			att.push += to_att * 2.0
			a.oneshot("Sword_Block", 0.3)
			m.hitstop.emit(0.06)
		if stamina <= 0.0:
			# guard break: the shield arm gives way, half the blow comes through
			stats["guard_breaks"] += 1
			stamina = 0.0
			_regen_wait = 1.6
			state = S.STAGGER; stagger_t = STAGGER_BREAK; a.blocking = false
			a.hp -= dmg * 0.5; stats["damage_taken"] += dmg * 0.5
			a.oneshot("Hit_Knockback" if a.ap.has_animation("Hit_Knockback") else "Hit_Chest", STAGGER_BREAK)
			if a.hp <= 0.0: a.die(att.p2())
		return
	stats["damage_taken"] += dmg
	Fx.burst(m, a.position + Vector3(0, 1.25, 0) + Vector3(to_att.x, 0, to_att.y) * 0.2, Fx.BLOOD_DARK, 12, 3.0, 0.2)
	flash = 1.0
	kick = maxf(kick, 0.45)
	m.sfx.play("thud", a.position + Vector3(0, 1.2, 0), 0.0)
	m.shake(0.5, a.position)
	m.hitstop.emit(0.05)
	a.hp -= dmg
	a.push += -to_att * 2.2
	if a.hp <= 0.0:
		a.die(att.p2()); return
	state = S.STAGGER; stagger_t = STAGGER_HIT
	a.blocking = false; a.walk_speed = WALK
	a.oneshot("Hit_Chest" if m.rng.randf() < 0.6 else "Hit_Head", STAGGER_HIT)
