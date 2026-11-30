class_name Fighter
extends CharacterBody3D
## One fighter: Sentinel CC0 body + equipment, retargeted clips, procedural torso, two-bone arm IK for the sword
## and shield hands, a Warband-style attack/block state machine and swept weapon collision against hurtbox areas.
## Everything combat-related runs in _physics_process (60 Hz). Input arrives as an `intent` Dictionary,
## so the same fighter is driven by the player, the AI or a test script.

signal strike_resolved(attacker: Fighter, defender: Fighter, result: Dictionary)
signal died(f: Fighter)

enum S { FREE, WINDUP, STRIKE, RECOVER, BLOCK, STAGGER, DEAD }

const WALK_SPEED := 1.7
const RUN_SPEED := 3.8
const ACCEL := 16.0
const TURN_RATE := 14.0
const T_WINDUP := 0.28          # minimum draw time; holding the button charges the blow further
const T_STRIKE := 0.20
const T_RECOVER := 0.34
const HOLD_MAX := 1.0           # seconds of charge that give the full bonus
const CHARGE_BONUS := 0.6       # +60 % damage at full charge (the Three.js game uses x1.6 as well)
const PARRY_WINDOW := 0.18      # a guard raised (or turned) this recently deflects and staggers the attacker
const STAGGER_HIT := 0.40
const STAGGER_BLOCKED := 0.45
const BASE_DAMAGE := 26.0
const ZONE_MULT := {&"head": 1.5, &"torso": 1.0, &"legs": 0.7}
const LAYER_HURT := 2
const LAYER_SHIELD := 4
const SWEEP_SAMPLES := 6
const NATURAL := {"Walk": 1.35, "Jog_Fwd": 3.3}
const GUARD_ARM := {&"hand": Vector3(0.3, 1.1, 0.3), &"blade": Vector3(0.1, 0.55, 0.83), &"pole": Vector3(0.6, -1.0, 0.0)}
const BODY_TEXTURES := {&"lus": "res://assets/chars/body_lusitano.jpg", &"lus_b": "res://assets/chars/body_lusitano_b.jpg", &"rom": "res://assets/chars/body_roman_red.jpg"}

var team: StringName = &"lus"
var max_hp := 100.0
var hp := 100.0
var state: int = S.FREE
var state_t := 0.0
var yaw := 0.0                  # aim yaw (radians, forward = +Z at 0)
var attack_dir: StringName = &"right"
var block_dir: StringName = &"up"
var block_t := 0.0              # seconds since the guard was raised or its direction changed
var charge := 0.0
var intent: Dictionary = {}
var intent_source: Callable
var foe: Fighter
var has_shield := true
var stats := {"swings": 0, "hits": 0, "blocked": 0, "parried": 0, "damage_taken": 0.0}
var log_events: Array = []
var sweep_samples := SWEEP_SAMPLES

var model: Node3D
var skeleton: Skeleton3D
var anim: AnimationPlayer
var body_pose: BodyPose
var ik: TwoBoneIK3D
var targets := {}
var sword: Node3D
var shield: Node3D
var shield_area: Area3D
var hurt_areas: Array[Area3D] = []
var _legs_yaw := 0.0
var _clip := ""
var _hit_done := false
var _prev_p := 0.0
var _buffer := 0.0              # attack pressed during recovery: remembered for a moment
var _sword_hand := GUARD_ARM.duplicate()
var _shield_hand := {&"hand": Vector3(-0.38, 1.0, 0.12), &"face": Vector3(-0.9, 0.0, 0.45)}
var _body := Moves.zero_pose()
var _flinch := 0.0
var _query_shape := CapsuleShape3D.new()
var _bob := 0.0

func setup(p_team: StringName, p_foe: Fighter = null) -> void:
	team = p_team
	foe = p_foe
	has_shield = true
	_build_collision()
	_build_visual()

# ───────────────────────── construction ─────────────────────────
func _build_collision() -> void:
	collision_layer = 1
	collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new(); cap.radius = 0.3; cap.height = 1.8
	cs.shape = cap; cs.position = Vector3(0, 0.9, 0)
	add_child(cs)
	# hurtboxes: separate areas for head, torso and legs (hit zones)
	var specs := [[&"head", Vector3(0, 1.6, 0.0), 0.14, 0.0], [&"torso", Vector3(0, 1.2, 0), 0.25, 0.7], [&"legs", Vector3(0, 0.5, 0), 0.2, 0.95]]
	for sp in specs:
		var a := Area3D.new()
		a.collision_layer = LAYER_HURT; a.collision_mask = 0; a.monitoring = false; a.monitorable = true
		a.set_meta("fighter", self); a.set_meta("zone", sp[0])
		var c := CollisionShape3D.new()
		if sp[3] == 0.0:
			var s := SphereShape3D.new(); s.radius = sp[2]; c.shape = s
		else:
			var k := CapsuleShape3D.new(); k.radius = sp[2]; k.height = sp[3]; c.shape = k
		a.position = sp[1]
		a.add_child(c); add_child(a); hurt_areas.append(a)
	_query_shape.radius = 0.055
	_query_shape.height = Swing.BLADE + 0.11

func _build_visual() -> void:
	model = Node3D.new(); model.name = "Model"; add_child(model)
	var body: Node3D = (load("res://assets/chars/body.glb") as PackedScene).instantiate()
	model.add_child(body)
	skeleton = body.find_children("*", "Skeleton3D", true, false)[0]
	# skin
	var tex_key: StringName = &"rom" if team == &"rom" else &"lus"
	for mi in skeleton.find_children("*", "MeshInstance3D", false, false):
		if (mi as MeshInstance3D).name == "SuperHero_Male":
			var m := ((mi as MeshInstance3D).get_active_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
			m.albedo_texture = load(BODY_TEXTURES[tex_key])
			(mi as MeshInstance3D).set_surface_override_material(0, m)
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# animation: UAL clips re-keyed onto this skeleton
	anim = AnimationPlayer.new(); anim.name = "Anim"; model.add_child(anim)
	anim.root_node = anim.get_path_to(model)
	anim.add_animation_library("", Retarget.build_library([load("res://assets/chars/anim_ual1.glb"), load("res://assets/chars/anim_ual2.glb")], skeleton, model))
	for loop in ["Idle", "Sword_Idle", "Walk", "Jog_Fwd", "Sprint"]:
		anim.get_animation(loop).loop_mode = Animation.LOOP_LINEAR
	# targets live in the aim frame (they do not turn with the legs)
	var tg := Node3D.new(); tg.name = "Targets"; add_child(tg)
	for n in ["HandR", "PoleR", "HandL", "PoleL"]:
		var t := Node3D.new(); t.name = n; tg.add_child(t); targets[n] = t
	# modifiers: torso offsets first, then arm IK
	body_pose = BodyPose.new(); body_pose.name = "BodyPose"; skeleton.add_child(body_pose)
	ik = TwoBoneIK3D.new(); ik.name = "ArmIK"; skeleton.add_child(ik)
	ik.set_setting_count(2)
	for i in 2:
		var side := "r" if i == 0 else "l"
		ik.set_root_bone_name(i, "upperarm_" + side); ik.set_middle_bone_name(i, "lowerarm_" + side); ik.set_end_bone_name(i, "hand_" + side)
		ik.set_target_node(i, ik.get_path_to(targets["HandR" if i == 0 else "HandL"]))
		ik.set_pole_node(i, ik.get_path_to(targets["PoleR" if i == 0 else "PoleL"]))
	# equipment
	sword = Equipment.sword(team == &"lus")
	sword.top_level = true; add_child(sword)
	shield = Equipment.scutum() if team == &"rom" else Equipment.caetra()
	shield.top_level = true; add_child(shield)
	shield_area = Area3D.new(); shield_area.collision_layer = LAYER_SHIELD; shield_area.collision_mask = 0; shield_area.monitoring = false
	shield_area.set_meta("fighter", self)
	var sc := CollisionShape3D.new(); var bx := BoxShape3D.new()
	bx.size = Vector3(0.66, 1.1, 0.12) if team == &"rom" else Vector3(0.56, 0.56, 0.12)
	sc.shape = bx; shield_area.add_child(sc); shield.add_child(shield_area)
	var head_att := BoneAttachment3D.new(); head_att.bone_name = "Head"; skeleton.add_child(head_att)
	var gear: Node3D = Equipment.montefortino() if team == &"rom" else Equipment.headband()
	gear.position = Vector3(0, 0.07, 0.0)
	head_att.add_child(gear)
	_set_clip("Sword_Idle", 0.0)

# ───────────────────────── state machine ─────────────────────────
func _physics_process(dt: float) -> void:
	if state == S.DEAD:
		return
	if intent_source.is_valid():
		intent = intent_source.call(self, dt)
	_update_state(dt)
	_move(dt)
	_update_pose(dt)
	_update_anim(dt)

func _i(key: StringName, d: Variant) -> Variant:
	return intent[key] if intent.has(key) else d

func _set_state(s: int) -> void:
	state = s
	state_t = 0.0

func _update_state(dt: float) -> void:
	state_t += dt
	_flinch = maxf(0.0, _flinch - dt)
	_buffer = maxf(0.0, _buffer - dt)
	var atk: bool = _i(&"attack", false)
	var blk: bool = _i(&"block", false)
	if atk and state in [S.RECOVER, S.STAGGER, S.STRIKE]:
		_buffer = 0.18
	match state:
		S.FREE, S.BLOCK:
			if atk or _buffer > 0.0:
				attack_dir = _i(&"attack_dir", attack_dir)
				charge = 0.0; _buffer = 0.0
				_set_state(S.WINDUP)
				stats["swings"] += 1
			elif blk:
				var d: StringName = _i(&"block_dir", block_dir)
				if state != S.BLOCK or d != block_dir:
					block_dir = d; block_t = 0.0
				if state != S.BLOCK:
					_set_state(S.BLOCK)
				block_t += dt
			elif state == S.BLOCK:
				_set_state(S.FREE)
		S.WINDUP:
			charge = state_t
			if not atk and state_t >= T_WINDUP:
				_set_state(S.STRIKE); _hit_done = false; _prev_p = 0.0
			elif blk and not atk and state_t < T_WINDUP:
				pass
		S.STRIKE:
			var p := clampf(state_t / T_STRIKE, 0.0, 1.0)
			if not _hit_done:
				_sweep(_prev_p, p)
			_prev_p = p
			if state_t >= T_STRIKE and state == S.STRIKE:
				_set_state(S.RECOVER)
		S.RECOVER:
			if state_t >= T_RECOVER:
				_set_state(S.FREE)
		S.STAGGER:
			if state_t >= _stagger_len:
				_set_state(S.FREE)

var _stagger_len := STAGGER_HIT

func stagger(len_s: float, clip: String) -> void:
	_stagger_len = len_s
	_flinch = 0.3
	_set_state(S.STAGGER)
	_set_clip(clip, 0.05, true)

# ───────────────────────── movement ─────────────────────────
func _move(dt: float) -> void:
	var m: Vector2 = _i(&"move", Vector2.ZERO)   # x = right, y = forward (aim frame)
	var run: bool = _i(&"run", false)
	var can_move := state in [S.FREE, S.BLOCK, S.WINDUP, S.RECOVER]
	var speed := RUN_SPEED if run else WALK_SPEED
	if state == S.BLOCK or state == S.WINDUP:
		speed = minf(speed, WALK_SPEED * 0.8)
	elif state == S.RECOVER:
		speed *= 0.6
	var wish := Vector3.ZERO
	if can_move and m.length() > 0.01:
		var fwd := Vector3(sin(yaw), 0, cos(yaw)); var left := Vector3(cos(yaw), 0, -sin(yaw))
		wish = (fwd * m.y - left * m.x).normalized() * speed * minf(m.length(), 1.0)
	var vh := Vector3(velocity.x, 0, velocity.z).move_toward(wish, ACCEL * dt)
	velocity = Vector3(vh.x, velocity.y - 18.0 * dt if not is_on_floor() else 0.0, vh.z)
	move_and_slide()
	rotation.y = yaw
	# legs: turn toward the travel direction (strafe/back-pedal), chest twisted back to the aim
	var target_off := 0.0
	if wish.length() > 0.3 and can_move:
		var lm := Vector2(m.x, m.y)
		target_off = atan2(lm.x, absf(lm.y)) if absf(lm.y) > 0.01 else signf(lm.x) * 1.2
		target_off = clampf(target_off, -1.2, 1.2)
	_legs_yaw = lerp_angle(_legs_yaw, -target_off, clampf(10.0 * dt, 0.0, 1.0))
	model.rotation.y = _legs_yaw

func face_toward(point: Vector3, dt: float) -> void:
	var d := point - global_position
	var want := atan2(d.x, d.z)
	yaw = lerp_angle(yaw, want, clampf(TURN_RATE * dt, 0.0, 1.0))

# ───────────────────────── pose and weapons ─────────────────────────
func _update_pose(dt: float) -> void:
	var body := Moves.zero_pose()
	var arm: Dictionary = GUARD_ARM
	var sh_hand: Dictionary = {&"hand": Vector3(-0.38, 1.0, 0.12), &"face": Vector3(-0.9, 0.0, 0.45)}
	var T := {&"windup": T_WINDUP, &"strike": T_STRIKE, &"recovery": T_RECOVER}
	match state:
		S.WINDUP:
			var ap := Moves.attack_pose(attack_dir, &"windup", state_t, T); body = ap[&"body"]; arm = ap[&"arm"]
		S.STRIKE:
			var ap2 := Moves.attack_pose(attack_dir, &"strike", state_t, T); body = ap2[&"body"]; arm = ap2[&"arm"]
		S.RECOVER:
			var ap3 := Moves.attack_pose(attack_dir, &"recovery", state_t, T); body = ap3[&"body"]; arm = _blend_arm(ap3[&"arm"], GUARD_ARM, 1.0 - float((ap3[&"arm"] as Dictionary)[&"w"]))
		S.BLOCK:
			var bp := Moves.block_pose(block_dir, block_t)
			body = bp[&"body"]; arm = bp[&"arm"]
			var g: Dictionary = Moves.SHIELD_GUARD[block_dir]
			var k := Moves.ease_out(clampf(block_t / Moves.BLOCK_IN, 0.0, 1.0))
			sh_hand = {&"hand": (Moves.SHIELD_REST[&"hand"] as Vector3).lerp(g[&"hand"], k), &"face": (Moves.SHIELD_REST[&"face"] as Vector3).lerp(g[&"face"], k).normalized()}
		S.STAGGER:
			arm = GUARD_ARM
	if _flinch > 0.0:
		var f := _flinch / 0.3
		body = Moves.mix(body, {&"pelvis": Vector3(-10, 0, 0), &"spine": Vector3(-22, 0, 0), &"neck": Vector3(-10, 0, 0)}, f * 0.8)
	_body = body
	_sword_hand = arm
	_shield_hand = sh_hand
	body_pose.pose = body
	body_pose.twist = rad_to_deg(-_legs_yaw)
	# arm targets (aim frame)
	var h: Vector3 = arm[&"hand"]
	_bob += dt * velocity.length() * 2.2
	var bob := Vector3(0, sin(_bob) * 0.012 * minf(velocity.length(), 2.0), 0)
	(targets["HandR"] as Node3D).position = Swing.to_node(h) + bob
	(targets["PoleR"] as Node3D).position = Swing.to_node(h + (arm[&"pole"] as Vector3) * 0.5)
	(targets["HandL"] as Node3D).position = Swing.to_node(sh_hand[&"hand"] as Vector3) + bob
	(targets["PoleL"] as Node3D).position = Swing.to_node((sh_hand[&"hand"] as Vector3) + Vector3(-0.2, -0.6, -0.2))
	# sword: hand at the target, blade along the authored direction
	var bd := Swing.to_node((arm[&"blade"] as Vector3).normalized())
	var wb := global_transform.basis * bd
	var hand_w := global_transform * Swing.to_node(h)
	sword.global_transform = Transform3D(_basis_y(wb), hand_w)
	# shield: carried at the left hand, face along the authored normal
	var fn := global_transform.basis * Swing.to_node((sh_hand[&"face"] as Vector3).normalized())
	var sh_w := global_transform * Swing.to_node(sh_hand[&"hand"] as Vector3)
	shield.global_transform = Transform3D(_basis_z(fn), sh_w + fn * 0.1)
	shield_area.monitorable = state == S.BLOCK

func _blend_arm(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	return {&"hand": (a[&"hand"] as Vector3).lerp(b[&"hand"], k), &"blade": (a[&"blade"] as Vector3).lerp(b[&"blade"], k).normalized(), &"pole": (a[&"pole"] as Vector3).lerp(b[&"pole"], k), &"w": 1.0}

static func _basis_y(y_axis: Vector3) -> Basis:
	var y := y_axis.normalized()
	var x := y.cross(Vector3.UP)
	if x.length() < 0.01: x = Vector3.RIGHT
	x = x.normalized()
	return Basis(x, y, x.cross(y).normalized())

static func _basis_z(z_axis: Vector3) -> Basis:
	var z := z_axis.normalized()
	var x := Vector3.UP.cross(z)
	if x.length() < 0.01: x = Vector3.RIGHT
	x = x.normalized()
	return Basis(x, z.cross(x).normalized(), z)

# ───────────────────────── animation ─────────────────────────
func _set_clip(name: String, blend: float, restart := false) -> void:
	if _clip == name and not restart:
		return
	_clip = name
	anim.play(name, blend)

func _update_anim(_dt: float) -> void:
	if state == S.STAGGER:
		return
	var sp := Vector3(velocity.x, 0, velocity.z).length()
	var m: Vector2 = _i(&"move", Vector2.ZERO)
	if sp > 0.25:
		var clip := "Walk" if sp < 2.6 else "Jog_Fwd"
		_set_clip(clip, 0.18)
		var back := m.y < -0.01 and absf(m.x) < 0.9 * absf(m.y)
		anim.speed_scale = clampf(sp / float(NATURAL[clip]), 0.5, 1.6) * (-1.0 if back else 1.0)
	else:
		_set_clip("Sword_Idle", 0.2)
		anim.speed_scale = 1.0

# ───────────────────────── weapon collision ─────────────────────────
## Sweeps the blade from arc progress p0 to p1 and resolves the first contact: shield (if guarding) or body zone.
func _sweep(p0: float, p1: float) -> void:
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _query_shape
	q.collision_mask = LAYER_HURT | LAYER_SHIELD
	q.collide_with_areas = true
	q.collide_with_bodies = false
	for i in range(1, sweep_samples + 1):
		var p := lerpf(p0, p1, float(i) / sweep_samples)
		var seg := Swing.blade_segment(attack_dir, p)
		var a := global_transform * Swing.to_node(seg[0])
		var b := global_transform * Swing.to_node(seg[1])
		var mid := (a + b) * 0.5
		var along := (b - a).normalized()
		q.transform = Transform3D(_basis_y(along), mid)
		var res := space.intersect_shape(q, 16)
		var shield_hit: Fighter = null
		var body_hit: Fighter = null
		var zone: StringName = &"torso"
		for r in res:
			var col: Object = r["collider"]
			if not col.has_meta("fighter"):
				continue
			var f: Fighter = col.get_meta("fighter")
			if f == self or f.team == team or f.state == S.DEAD:
				continue
			if col.has_meta("zone"):
				var z: StringName = col.get_meta("zone")
				if body_hit == null or ZONE_MULT[z] > ZONE_MULT[zone]:
					body_hit = f; zone = z
			else:
				shield_hit = f
		if shield_hit != null:
			_hit_done = true
			_resolve(shield_hit, &"shield", p, a)
			return
		if body_hit != null:
			_hit_done = true
			_resolve(body_hit, zone, p, a)
			return

func _resolve(defender: Fighter, zone: StringName, p: float, at: Vector3) -> void:
	var result := {"zone": zone, "p": p, "at": at, "dir": attack_dir, "blocked": false, "parry": false, "damage": 0.0}
	var charge_mult := 1.0 + CHARGE_BONUS * clampf((charge - T_WINDUP) / (HOLD_MAX - T_WINDUP), 0.0, 1.0)
	var to_att := (global_position - defender.global_position); to_att.y = 0
	var facing := Vector3(sin(defender.yaw), 0, cos(defender.yaw)).dot(to_att.normalized())
	if defender.state == S.BLOCK and defender.block_dir == attack_dir and facing > 0.2:
		result["blocked"] = true
		result["parry"] = defender.block_t <= PARRY_WINDOW
		defender.stats["blocked"] += 1
		stats["swings"] = stats["swings"]
		stagger(STAGGER_BLOCKED * (1.6 if result["parry"] else 1.0), "Hit_Chest")
		if result["parry"]:
			defender.stats["parried"] += 1
	else:
		var zm: float = ZONE_MULT.get(zone, 0.8)   # a wrong-direction shield contact counts as a torso blow
		var dmg := BASE_DAMAGE * charge_mult * zm * Swing.glance(p)
		result["damage"] = dmg
		defender.take_hit(dmg, self, zone)
		stats["hits"] += 1
	log_events.append(result)
	strike_resolved.emit(self, defender, result)

func take_hit(dmg: float, from: Fighter, zone: StringName) -> void:
	hp = maxf(0.0, hp - dmg)
	stats["damage_taken"] += dmg
	if hp <= 0.0:
		die()
		return
	var away := global_position - from.global_position; away.y = 0
	velocity += away.normalized() * (1.5 + dmg * 0.04)
	stagger(STAGGER_HIT * (1.4 if dmg > 40.0 else 1.0), "Hit_Knockback" if dmg > 40.0 else ("Hit_Head" if zone == &"head" else "Hit_Chest"))

func die() -> void:
	_set_state(S.DEAD)
	collision_layer = 0
	for a in hurt_areas: a.monitorable = false
	shield_area.monitorable = false
	ik.active = false
	body_pose.active = false
	sword.visible = false; shield.visible = false
	_set_clip("Death01", 0.05, true)
	anim.speed_scale = 1.0
	model.rotation.y = 0.0
	died.emit(self)

func attack_progress() -> float:
	return clampf(state_t / T_STRIKE, 0.0, 1.0) if state == S.STRIKE else 0.0
