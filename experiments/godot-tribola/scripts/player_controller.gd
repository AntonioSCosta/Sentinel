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

enum S { FREE, WINDUP, STRIKE, RECOVER, STAGGER, THROW }

# tuning
const WALK := 3.2                 # m/s (the tactical Viriato walks at 1.6: too slow to steer; run is 5.2)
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
# wind (T2.2). High: nothing changes. Low (below LOW): the gap between blows grows with the shortage. Exhausted (it hit
# zero, until EXHAUST_RECOVER): no running and no charged blows; walking, plain blows and the shield stay available.
const RUN_COST := 8.0             # per second at a run
const SWING_COST := 7.0
const CHARGE_COST := 12.0         # per second while a blow is held
const THROW_COST := 8.0
const USE_DELAY := 0.5            # s after spending before the wind comes back
const LOW := 35.0
const LOW_GAP := 0.4              # s of extra wait before the next blow, at zero wind
const EXHAUST_RECOVER := 30.0
const EXHAUST_WAIT := 1.0         # s of nothing at all after the wind hits zero
const JAVELINS := 2
const THROW_RELEASE := 0.5        # s into the throw clip when the javelin leaves the hand
const THROW_END := 0.9
const HERO_TAKEN := 0.5           # damage taken from Roman swords (he is the hero: about ten blows unguarded)
const ASSIST_RANGE := 3.6         # a swing turns toward the nearest foe within this, inside ±70° of the aim
# clip windows, seconds into the clip: [wind-up ends, strike ends, recovery ends]
const CLIPS := {
	"Sword_Regular_A": [0.16, 0.30, 0.43],
	"Sword_Regular_B": [0.19, 0.31, 0.53],
	"Sword_Attack": [0.36, 0.56, 0.84],
}

const BUFFER_WINDOW_S := 0.15     # bounded attack/action input buffer (prevents dropped taps and stale triggers)

# input (world space; written by ThirdPerson or a bot)
var move := Vector2.ZERO          # unit direction on the ground, or zero
var run := false
var attack_down := false
var block_down := false
var bash_pressed := false
var swap_pressed := false
var throw_pressed := false
var aim_yaw := 0.0                # the camera's heading: where a swing or the shield points

# state
var agent: Agent
var state := S.FREE
var stamina := STAMINA_MAX
var stamina_max := STAMINA_MAX
var exhausted := false
var jav := JAVELINS               # javelins left (two a match)
var aiming := false               # a javelin in hand, aiming (Q)
var aim_point := Vector3.ZERO     # where the aim ray lands (ThirdPerson writes it every frame while aiming)
var _gap_t := 0.0
var _throw_clock := 0.0
var _released := false
var charge := 0.0                 # 0..1 while a swing is held
var block_t := 0.0                # seconds the shield has been up
var stagger_t := 0.0
var _regen_wait := 0.0
var _clip := ""
var _flip := false
var _hit := {}
var _power := 1.0
var _saved := {}
var _prev_attack_down := false
var _buf_action: int = FighterIntent.Action.NONE
var _buf_t := 0.0
var kick := 0.0                   # camera punch to hand to ThirdPerson (0..1), read and cleared each frame
var flash := 0.0                  # hurt flash for the screen edge (0..1), decays in main
var _wind_t := 0.0                # the swing's clock: the clip position, driven by the wind-up / strike / recover windows
var _wind_rate := 1.0             # how fast the swing clock runs (the animation speed the clip started at)
var stats := {"hits": 0, "kills": 0, "blocks": 0, "parries": 0, "damage_taken": 0.0, "guard_breaks": 0, "swings": 0, "full_charges": 0, "javelins": 0, "exhausted": 0}

func _is_core(a: Agent) -> bool:
	return a != null and a.match_ref != null and a.match_ref.combat_mode == Match.COMBAT_MODE_CORE_CP5 and a.combat != null

func attach(a: Agent) -> void:
	agent = a
	_saved = {"walk": a.walk_speed, "run": a.run_speed, "controller": a.controller}
	if _is_core(a):
		a.walk_speed = a.combat.profile.walk_speed
		a.run_speed = a.combat.profile.run_speed
		_sync_from_core(a)
	else:
		a.walk_speed = WALK; a.run_speed = RUN
	a.controller = self
	a.has_goal = false
	a.target = null
	_prev_attack_down = false
	_buf_action = FighterIntent.Action.NONE
	_buf_t = 0.0
	bash_pressed = false
	swap_pressed = false
	throw_pressed = false

func detach() -> void:
	if agent == null: return
	var was_core := _is_core(agent)
	agent.walk_speed = _saved["walk"]; agent.run_speed = _saved["run"]
	agent.controller = _saved["controller"]
	agent.face_override = NAN
	if was_core:
		agent.combat.intent.reset()
	else:
		agent.blocking = false; agent.release_anim()
		if aiming and agent.alive: agent._wield("sword")
	agent.has_goal = false
	aiming = false
	_prev_attack_down = false
	_buf_action = FighterIntent.Action.NONE
	_buf_t = 0.0
	agent = null

## Wind spent (running, blows, a throw). At zero Viriato is exhausted until he has got some back.
func _spend(x: float) -> void:
	stamina = maxf(0.0, stamina - x)
	_regen_wait = maxf(_regen_wait, USE_DELAY)
	if stamina <= 0.0 and not exhausted:
		exhausted = true
		_regen_wait = EXHAUST_WAIT
		stats["exhausted"] += 1

## 0 high, 1 low, 2 exhausted: what the HUD shows.
func tier() -> int:
	return 2 if exhausted else (1 if stamina < LOW else 0)

## Q: take a javelin in hand and aim, or put it away (back to sword and shield).
func toggle_aim(a: Agent) -> void:
	if _is_core(a):
		var st := a.combat.state
		if st.secondary_weapon_id.is_empty():
			return
		var sec_w: WeaponProfile = a.match_ref.combat_weapons.get(st.secondary_weapon_id) as WeaponProfile
		if sec_w != null and sec_w.is_ranged and st.ammo <= 0:
			return
		swap_pressed = true
		return
	if aiming: aiming = false; a._wield("sword"); return
	if state != S.FREE or jav <= 0 or not a.kit.has("javelin"): return
	aiming = true; a.blocking = false
	a._wield("javelin")

## Aiming: walking pace, facing the aim; left button throws, right button puts the javelin away.
func _aim(a: Agent) -> void:
	a.blocking = false
	if block_down:
		aiming = false; a._wield("sword"); return
	_steer(a, 0.5, false)
	if attack_down and _gap_t <= 0.0:
		state = S.THROW; _throw_clock = 0.0; _released = false
		a.has_goal = false
		a.hold_anim("OverhandThrow", 1.2)
		a.ap.speed_scale = 1.0

func _throw(a: Agent, dt: float) -> void:
	_throw_clock += dt
	a.has_goal = false
	a.face_override = aim_yaw
	if not _released and _throw_clock >= THROW_RELEASE:
		_released = true
		var from := a.position + Vector3(0, 1.65, 0) + Vector3(sin(aim_yaw), 0.0, cos(aim_yaw)) * 0.4
		var v := Javelin.launch_velocity(from, aim_point)
		if v.length() < 1.0: v = Vector3(sin(aim_yaw), 0.12, cos(aim_yaw)) * Javelin.SPEED
		a.match_ref.throw_javelin(a, from, v)
		jav -= 1; stats["javelins"] += 1
		_spend(THROW_COST)
		aiming = false
		a.release_javelin()
		kick = maxf(kick, 0.25)
	if _throw_clock >= THROW_END:
		state = S.FREE
		a.release_anim()
		a.face_override = NAN
		_gap_t = 0.25

func hp_frac() -> float:
	return clampf(agent.hp / agent.max_hp, 0.0, 1.0) if agent != null else 0.0

func _sync_from_core(a: Agent) -> void:
	var st := a.combat.state
	var prof := a.combat.profile
	stamina = st.stamina
	stamina_max = prof.stamina_max
	exhausted = st.exhausted
	jav = st.ammo
	block_t = st.block_t
	var active_w: WeaponProfile = a.match_ref.combat_weapons.get(st.active_weapon_id) as WeaponProfile
	aiming = active_w != null and active_w.is_ranged
	var hold_w: WeaponProfile = a.match_ref.combat_weapons.get(st.attack_weapon_id) as WeaponProfile
	charge = clampf(st.hold_t / hold_w.hold_max_s, 0.0, 1.0) if (st.phase == CombatState.Phase.WINDUP and hold_w != null and hold_w.hold_max_s > 0.0) else 0.0
	match st.phase:
		CombatState.Phase.WINDUP: state = S.WINDUP
		CombatState.Phase.STRIKE: state = S.STRIKE
		CombatState.Phase.RECOVER: state = S.RECOVER
		CombatState.Phase.STAGGER: state = S.STAGGER
		CombatState.Phase.THROW: state = S.THROW
		_: state = S.FREE

func _think_core(a: Agent, dt: float) -> void:
	_sync_from_core(a)
	a.crouch = false
	a.windup = 0.0
	a.has_goal = false
	var st := a.combat.state
	var intent := a.combat.intent
	intent.reset()

	var attack_edge := attack_down and not _prev_attack_down
	_prev_attack_down = attack_down
	if _buf_t > 0.0:
		_buf_t = maxf(0.0, _buf_t - dt)
		if _buf_t <= 0.0:
			_buf_action = FighterIntent.Action.NONE
	if swap_pressed:
		_buf_action = FighterIntent.Action.SWAP_WEAPON
		_buf_t = BUFFER_WINDOW_S
		swap_pressed = false
	elif bash_pressed:
		_buf_action = FighterIntent.Action.BASH
		_buf_t = BUFFER_WINDOW_S
		bash_pressed = false
	elif throw_pressed:
		_buf_action = FighterIntent.Action.THROW
		_buf_t = BUFFER_WINDOW_S
		throw_pressed = false
	elif attack_edge:
		_buf_action = FighterIntent.Action.PRIMARY
		_buf_t = BUFFER_WINDOW_S

	var wants_cancel_aim := aiming and block_down and st.phase == CombatState.Phase.READY and not st.secondary_weapon_id.is_empty()
	if wants_cancel_aim:
		intent.action = FighterIntent.Action.SWAP_WEAPON
		_buf_action = FighterIntent.Action.NONE
		_buf_t = 0.0
	elif _buf_action != FighterIntent.Action.NONE and (st.phase == CombatState.Phase.READY or st.phase == CombatState.Phase.GUARD):
		var blocked_by_guard := block_down and _buf_action in [FighterIntent.Action.PRIMARY, FighterIntent.Action.THROW]
		if not blocked_by_guard and (_buf_action == FighterIntent.Action.SWAP_WEAPON or st.attack_gap_t <= 0.0):
			intent.action = _buf_action
			_buf_action = FighterIntent.Action.NONE
			_buf_t = 0.0
	intent.attack_hold = attack_down
	intent.guard = block_down and not wants_cancel_aim

	if move.length_squared() > 0.01:
		intent.move_dir = move.normalized()
	else:
		intent.move_dir = Vector2.ZERO
	intent.gait = FighterIntent.Gait.RUN if (run and not intent.guard and not st.exhausted) else FighterIntent.Gait.WALK

	var desired_yaw := aim_yaw
	if not intent.guard and not aiming and intent.action == FighterIntent.Action.NONE \
			and st.phase == CombatState.Phase.READY and intent.move_dir.length_squared() > 0.01:
		desired_yaw = atan2(intent.move_dir.x, intent.move_dir.y)
	intent.has_aim = true
	intent.aim_yaw = CombatLocomotion.turn_yaw(a.yaw, desired_yaw, st.phase, dt)

	if st.phase in [CombatState.Phase.WINDUP, CombatState.Phase.THROW] and a.squad != null and a.squad.hidden:
		a.match_ref._reveal(a.squad)

## Updates HUD/telemetry counters strictly from authoritative CombatEvent records in core_cp5.
func record_core_event(ev: CombatEvent, entity_id: int) -> void:
	if ev.attacker_id == entity_id:
		match ev.type:
			CombatEvent.Type.ATTACK_PREP:
				if ev.weapon_id != &"hasta_velitaris" and ev.weapon_id != &"sling":
					stats["swings"] = int(stats["swings"]) + 1
			CombatEvent.Type.ATTACK_ACTIVE:
				var w: WeaponProfile = agent.match_ref.combat_weapons.get(ev.weapon_id) as WeaponProfile if agent != null and agent.match_ref != null else null
				if w != null and w.hold_max_s > 0.0 and ev.power >= w.charge_max_mult - 0.01:
					stats["full_charges"] = int(stats["full_charges"]) + 1
			CombatEvent.Type.HIT_LANDED:
				stats["hits"] = int(stats["hits"]) + 1
			CombatEvent.Type.DIED:
				stats["kills"] = int(stats["kills"]) + 1
			CombatEvent.Type.PROJECTILE_RELEASED:
				stats["javelins"] = int(stats["javelins"]) + 1
			CombatEvent.Type.EXHAUSTED:
				stats["exhausted"] = int(stats["exhausted"]) + 1
	if ev.defender_id == entity_id:
		match ev.type:
			CombatEvent.Type.BLOCKED:
				stats["blocks"] = int(stats["blocks"]) + 1
			CombatEvent.Type.PARRIED:
				stats["blocks"] = int(stats["blocks"]) + 1
				stats["parries"] = int(stats["parries"]) + 1
			CombatEvent.Type.GUARD_BROKEN:
				stats["guard_breaks"] = int(stats["guard_breaks"]) + 1
				stats["damage_taken"] = float(stats["damage_taken"]) + ev.damage
			CombatEvent.Type.HIT_LANDED:
				stats["damage_taken"] = float(stats["damage_taken"]) + ev.damage

func think(a: Agent, dt: float) -> void:
	if _is_core(a):
		_think_core(a, dt)
		return
	a.crouch = false
	a.windup = 0.0   # the swing is run here, not by Agent.attack
	_regen_wait -= dt
	_gap_t -= dt
	if a.running and a.speed_now > 3.0 and not a.blocking:
		_spend(RUN_COST * dt)
	elif stamina < STAMINA_MAX and _regen_wait <= 0.0 and not a.blocking:
		stamina = minf(STAMINA_MAX, stamina + REGEN * (1.4 if state == S.FREE and a.speed_now < 0.3 else 1.0) * dt)
	if exhausted and stamina >= EXHAUST_RECOVER: exhausted = false
	match state:
		S.FREE: _free(a, dt)
		S.WINDUP: _windup(a, dt)
		S.STRIKE: _strike(a, dt)
		S.RECOVER: _recover(a, dt)
		S.STAGGER: _stagger(a, dt)
		S.THROW: _throw(a, dt)

## Moving, or guarding; a click starts a swing.
func _free(a: Agent, dt: float) -> void:
	if aiming: _aim(a); return
	var guarding := block_down and stamina > 4.0
	if guarding and not a.blocking: block_t = 0.0
	a.blocking = guarding
	if guarding: block_t += dt
	if attack_down and not guarding and _gap_t <= 0.0:
		_begin_swing(a); return
	_steer(a, 1.0, guarding)

## Walk or run toward `move`; guarding slows and keeps the shield toward the aim.
func _steer(a: Agent, speed_k: float, guarding: bool) -> void:
	if move.length() > 0.1:
		a.set_goal(a.p2() + move.normalized() * 8.0, run and not guarding and speed_k >= 1.0 and not exhausted)
		if speed_k < 1.0: a.running = false
	else:
		a.has_goal = false
		a.running = false
	a.face_override = aim_yaw if (guarding or speed_k < 1.0) else NAN

func _begin_swing(a: Agent) -> void:
	_assist(a)
	if not exhausted: _spend(SWING_COST)
	_flip = not _flip
	_hit.clear(); charge = 0.0
	stats["swings"] += 1
	state = S.WINDUP
	a.blocking = false
	_clip = "Sword_Regular_A" if _flip else "Sword_Regular_B"
	a.hold_anim(_clip, 4.0)
	a.ap.speed_scale = 1.1
	_wind_t = 0.0
	_wind_rate = 1.1
	a.match_ref._reveal(a.squad)
	a.has_goal = false

func _windup(a: Agent, dt: float) -> void:
	var w: Array = CLIPS[_clip]
	_steer_slow(a)
	_wind_t = minf(float(w[0]), _wind_t + dt * _wind_rate)
	if _wind_t < float(w[0]):
		return
	# Hold at the ready pose. Only the simulation clock decides when the blade advances.
	if attack_down and charge < 1.0 and not block_down and not exhausted:
		if a.ap.speed_scale != 0.0:
			a.ap.speed_scale = 0.0
			a.ap.seek(_wind_t, true)
		charge = minf(1.0, charge + dt / HOLD_MAX)
		_spend(CHARGE_COST * dt)
		return
	_wind_rate = 1.35
	_power = POWER_MIN + (POWER_MAX - POWER_MIN) * charge
	if charge >= 1.0:
		stats["full_charges"] += 1
		if a.ap.has_animation("Sword_Attack"):     # the overhead for a full charge
			_clip = "Sword_Attack"
			a.hold_anim(_clip, 4.0)
			_wind_t = float(CLIPS[_clip][0])
			a.ap.seek(_wind_t, true)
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
	a.walk_speed = WALK * 0.7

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
	_wind_t = minf(float(w[1]), _wind_t + dt * _wind_rate)
	if _wind_t >= float(w[1]):
		state = S.RECOVER
		_wind_rate = 1.0
		a.ap.speed_scale = 1.0

func _recover(a: Agent, dt: float) -> void:
	var w: Array = CLIPS[_clip]
	_steer_slow(a)
	_wind_t += dt * _wind_rate
	# the shield can be raised out of the recovery (cuts it short, as in the browser game)
	if block_down and stamina > 4.0 and _wind_t > float(w[1]) + 0.05:
		_end_swing(a); return
	if _wind_t >= float(w[2]) - 0.02:
		_end_swing(a)

func _end_swing(a: Agent) -> void:
	state = S.FREE
	_wind_t = 0.0
	_gap_t = LOW_GAP * clampf(1.0 - stamina / LOW, 0.0, 1.0)   # low wind: the next blow waits a little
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
	if _is_core(a):
		a.match_ref.stats["legacy_path_guarded"] = int(a.match_ref.stats.get("legacy_path_guarded", 0)) + 1
		return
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
		m.sfx.play("clash%d" % (m.visual_rng.randi() % 3 + 1), a.position + Vector3(0, 1.3, 0), 0.0)
		m.shake(0.35 if parry else 0.2, a.position)
		var shield_at := a.position + Vector3(0, 1.2, 0) + Vector3(to_att.x, 0, to_att.y) * 0.5
		if parry:
			Fx.burst(m, shield_at, Fx.PARRY, 34, 6.5, 0.16, 0.45)
			m.sfx.play("clash%d" % (m.visual_rng.randi() % 3 + 1), shield_at, 4.0, 0.0)   # the ring of a blow turned back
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
			a.oneshot("Shield_OneShot", 0.3)   # the shield stays in front (Sword_Block flung the shield arm out)
			m.hitstop.emit(0.06)
		if stamina <= 0.0:
			# guard break: the shield arm gives way, half the blow comes through
			stats["guard_breaks"] += 1
			stamina = 0.0; exhausted = true
			_regen_wait = 1.6
			state = S.STAGGER; stagger_t = STAGGER_BREAK; a.blocking = false
			a.hp -= dmg * 0.5; stats["damage_taken"] += dmg * 0.5
			a.oneshot("Hit_Knockback" if a.ap.has_animation("Hit_Knockback") else "Hit_Chest", STAGGER_BREAK)
			if a.hp <= 0.0: a.die(att.p2())
		return
	stats["damage_taken"] += dmg
	if aiming or state == S.THROW: aiming = false; a._wield("sword")   # struck with a javelin in hand: it is not lost, the aim is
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
	a.oneshot("Hit_Chest" if m.visual_rng.randf() < 0.6 else "Hit_Head", STAGGER_HIT)
