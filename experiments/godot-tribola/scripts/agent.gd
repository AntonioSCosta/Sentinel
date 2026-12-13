class_name Agent
extends Node3D
## One soldier: body, locomotion over the terrain, animation, strikes and death. What it wants comes from its
## `controller` (AIController in T1; a PlayerController for Viriato later).

const ROLE := {
	# hp, walk m/s, run m/s, melee damage range, base hit chance, ranged, shield
	"warrior": [110.0, 1.6, 3.6, Vector2(30, 42), 0.55, false, true],
	"viriato": [230.0, 1.6, 3.8, Vector2(45, 60), 0.65, false, true],
	"slinger": [70.0, 1.7, 3.8, Vector2(14, 22), 0.40, true, false],
	"legionary": [105.0, 1.3, 3.0, Vector2(24, 34), 0.5, false, true],
	"officer": [150.0, 1.3, 3.0, Vector2(30, 42), 0.58, false, true],
	"velite": [80.0, 1.4, 3.4, Vector2(18, 28), 0.45, true, true],
}

var match_ref: Match
var side := "lus"
var role := "warrior"
var outfit := ""
var squad: Squad
var sim_id := -1
var index := 0
var controller: AgentController
var combat: CombatUnit
var hp := 100.0
var max_hp := 100.0
var alive := true
var gone := false
var walk_speed := 1.5
var run_speed := 3.4
var melee := Vector2(28, 40)
var hit_base := 0.5
var ranged := false
var shield := false
var goal := Vector2.ZERO
var has_goal := false
var running := false
var target: Agent = null
var windup := 0.0
var cooldown := 0.0
var disorder := 0.0
var carrying := false
var ammo := 999
var _stuck := 0.0
var crouch := false
var yaw := 0.0
var speed_now := 0.0
var ap: AnimationPlayer
var _clip := ""
var _oneshot := 0.0
var _sack: Node3D
var ring: MeshInstance3D
var body_mesh: MeshInstance3D
var kit := {}                 # "pole" / "sword" / "javelin" / "shield" / "helmet" -> Node3D on the bones
var wield := ""               # which hand weapon shows: pole, sword, javelin or nothing
var face_override := NAN      # a PlayerController aims the body (camera direction while striking or guarding)
var blocking := false         # shield up (player): the idle becomes the guard pose
var push := Vector2.ZERO      # knockback, m/s, fading
var slow_t := 0.0             # seconds spent wanting to go somewhere far while hardly moving (pushes do not reset it)
var _tele: MeshInstance3D     # a red mark over a man winding up a blow on Viriato (player's hands only)
var _tele_len := 0.0
var _throw_t := -1.0          # javelin left the hand: shows again when this runs out
var _death_knock_t := 0.0
var _death_knock_dur := 0.0
var _death_knock_from := Vector2.ZERO
var _death_knock_to := Vector2.ZERO
var vel := Vector2.ZERO
var core_hit_flash := 0.0
var core_death_from := Vector2.ZERO
var core_death_knock := 0.0

func setup(p_match: Match, p_side: String, p_role: String, body: Node3D, p_outfit: String = "") -> void:
	match_ref = p_match; side = p_side; role = p_role; outfit = p_outfit
	match_ref.register_agent(self)
	var r: Array = ROLE[role]
	hp = r[0]; max_hp = r[0]; walk_speed = r[1]; run_speed = r[2]; melee = r[3]; hit_base = r[4]; ranged = r[5]; shield = r[6]
	combat = CombatUnit.new(sim_id, StringName(side), CombatProfiles.for_tribola(role, outfit), match_ref.combat_weapons)
	if match_ref.combat_mode == Match.COMBAT_MODE_CORE_CP5:
		hp = combat.profile.max_hp
		max_hp = combat.profile.max_hp
		walk_speed = combat.profile.walk_speed
		run_speed = combat.profile.run_speed
		shield = combat.profile.has_shield
		var primary_w: WeaponProfile = match_ref.combat_weapons.get(combat.state.active_weapon_id) as WeaponProfile
		ranged = primary_w != null and primary_w.is_ranged
		if combat.state.ammo <= 0 and not combat.state.secondary_weapon_id.is_empty():
			var sec_w: WeaponProfile = match_ref.combat_weapons.get(combat.state.secondary_weapon_id) as WeaponProfile
			if sec_w != null and sec_w.is_ranged:
				combat.state.ammo = sec_w.ammo_default
		ammo = combat.state.ammo
	combat.sync_from_body(p2(), yaw, speed_now, hp, alive, disorder)
	vel = Vector2.ZERO
	core_hit_flash = 0.0
	core_death_from = Vector2.ZERO
	core_death_knock = 0.0
	add_child(body)
	# The exported figures face +Z (toes ahead of the heels, left hand on +X), which is the agent's forward: yaw =
	# atan2(dx, dz) turns +Z onto the direction of travel. No extra turn of the body (T1 had a half turn here and the
	# soldiers walked backwards).
	ap = body.get_node("Anim") as AnimationPlayer
	body_mesh = body.get_node("Skel/Body") as MeshInstance3D
	var tr: Troops = match_ref.troops
	if tr.side_material.has(side): body_mesh.material_override = tr.side_material[side]
	kit = body.get_meta("kit", {})
	if kit.has("shield"): _shield_rest = (kit["shield"] as Node3D).transform
	if match_ref.combat_mode == Match.COMBAT_MODE_LEGACY_CP4:
		if role == "velite": ammo = 3        # three javelins, then the sword
		elif role == "slinger": ammo = 24
	if match_ref.combat_mode == Match.COMBAT_MODE_CORE_CP5:
		wield_for_weapon(combat.state.active_weapon_id)
	else:
		_wield("pole" if kit.has("pole") else ("javelin" if kit.has("javelin") and ranged else ("" if ranged else "sword")))
	controller = AIController.new()
	ring = MeshInstance3D.new()
	var tm := TorusMesh.new(); tm.inner_radius = 0.40; tm.outer_radius = 0.52; tm.rings = 20; tm.ring_segments = 6
	ring.mesh = tm; ring.scale = Vector3(1, 0.12, 1); ring.position.y = 0.08; ring.visible = false
	var rm := StandardMaterial3D.new(); rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color(1.0, 0.85, 0.35, 0.85) if side == "lus" else Color(0.9, 0.3, 0.25, 0.85)
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; rm.no_depth_test = true   # over grass and heath
	rm.render_priority = 1
	ring.material_override = rm; ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	_play("Idle", 0.0)
	ap.seek(match_ref.visual_rng.randf() * 2.0)

## Maps a CP5 WeaponProfile id onto the visible hand slot without dropping the polearm.
func wield_for_weapon(weapon_id: StringName) -> void:
	match weapon_id:
		&"spear", &"spear_lh":  # spear_lh: the experimental Lusitanian Heavy spear (2.20 m), same hand slot
			_wield("pole" if kit.has("pole") else ("sword" if kit.has("sword") else ""))
		&"hasta_velitaris":
			_wield("javelin" if kit.has("javelin") else ("sword" if kit.has("sword") else ""))
		&"sling":
			_wield("")
		_:
			_wield("sword" if kit.has("sword") else "")

func sync_combat_to_core() -> void:
	if combat == null:
		return
	var synced_disorder := maxf(combat.state.disorder_t, disorder) if match_ref != null and match_ref.combat_mode == Match.COMBAT_MODE_CORE_CP5 else disorder
	combat.sync_from_body(p2(), yaw, speed_now, hp, alive, synced_disorder)

func apply_combat_from_core() -> void:
	if combat == null:
		return
	var st := combat.state
	blocking = st.blocking
	ammo = st.ammo
	disorder = st.disorder_t
	var active_w: WeaponProfile = match_ref.combat_weapons.get(st.active_weapon_id) as WeaponProfile
	ranged = active_w != null and active_w.is_ranged
	push += st.consume_impulse()
	if not st.alive and alive:
		hp = 0.0
		die(core_death_from, core_death_knock)
	elif alive:
		hp = st.hp
		yaw = st.yaw
		rotation.y = yaw

func p2() -> Vector2:
	return Vector2(position.x, position.z)

func set_goal(g: Vector2, run := false) -> void:
	goal = g; has_goal = true; running = run

func tick(dt: float) -> void:
	if gone: return
	if not alive:
		if _death_knock_dur > 0.0:
			_death_knock_t = minf(_death_knock_dur, _death_knock_t + dt)
			var u := _death_knock_t / _death_knock_dur
			var q := _death_knock_from.lerp(_death_knock_to, u)
			position = Vector3(q.x, match_ref.terrain.height_at(q.x, q.y), q.y)
			if _death_knock_t >= _death_knock_dur:
				_death_knock_dur = 0.0
		return
	var is_core := match_ref.combat_mode == Match.COMBAT_MODE_CORE_CP5 and combat != null
	if not is_core:
		disorder = maxf(0.0, disorder - dt)
		cooldown -= dt
	if _throw_t > 0.0:
		_throw_t -= dt
		if _throw_t <= 0.0:
			if is_core:
				wield_for_weapon(combat.state.active_weapon_id)
			else:
				_wield("javelin" if ranged and ammo > 0 else "sword")
	_oneshot -= dt
	if not is_core and _tele != null and _tele.visible:
		if windup <= 0.0 or disorder > 0.0: _tele.visible = false
		else:
			var k := 1.0 - windup / maxf(_tele_len, 0.01)
			_tele.scale = Vector3.ONE * (0.55 + 0.65 * k)
			(_tele.material_override as StandardMaterial3D).albedo_color.a = 0.45 + 0.55 * k
	if not is_core and windup > 0.0:
		windup -= dt
		if windup <= 0.0 and target != null: match_ref.strike(self, target)
	controller.think(self, dt)
	if is_core:
		_locomote_core(dt)
	else:
		_locomote(dt)
	_animate(dt)

func _locomote_core(dt: float) -> void:
	var p := p2()
	var st := combat.state
	var prof := combat.profile
	var intent := combat.intent
	var move_dir := intent.move_dir
	var ml_sq := move_dir.length_squared()
	var unit_dir := move_dir / sqrt(ml_sq) if ml_sq > 1e-8 else Vector2.ZERO
	var uphill := 0.0
	if ml_sq > 1e-8:
		var h0 := match_ref.terrain.height_at(p.x, p.y)
		var sample := p + unit_dir * 0.5
		uphill = maxf(0.0, (match_ref.terrain.height_at(sample.x, sample.y) - h0) / 0.5)
	var in_water := match_ref.valley.water_mask(p.x, p.y) >= 0.1
	var target_speed := CombatLocomotion.move_speed(prof, st, unit_dir, intent.gait, uphill, in_water, carrying)
	if match_ref.nav != null:
		target_speed *= clampf(match_ref.nav.speed_factor(p.x, p.y), 0.55, 1.0)
	var target_vel := unit_dir * target_speed
	var accel := CombatLocomotion.ACCEL_PLAYER if (controller is PlayerController) else CombatLocomotion.ACCEL_AI
	vel = CombatLocomotion.steer(vel, target_vel, accel, dt)
	running = intent.gait == FighterIntent.Gait.RUN and target_speed > prof.walk_speed + CombatLocomotion.SPRINT_SPEED_MARGIN
	crouch = intent.gait == FighterIntent.Gait.CROUCH and not running
	var v := vel + CombatLocomotion.symmetric_separation(sim_id, st.side, p, match_ref.spatial_grid) * 1.55
	if push.length_squared() > 0.0004:
		v += push
		push *= exp(-dt * 7.0)
	else:
		push = Vector2.ZERO
	var np := p + v * dt
	if match_ref.nav != null and not match_ref.nav.passable(np.x, np.y) and match_ref.nav.passable(p.x, p.y):
		if match_ref.nav.passable(np.x, p.y) and absf(np.x - p.x) > 0.0005:
			np = Vector2(np.x, p.y)
		elif match_ref.nav.passable(p.x, np.y) and absf(np.y - p.y) > 0.0005:
			np = Vector2(p.x, np.y)
		elif _stuck < 2.0:
			np = p
	np = match_ref.clamp_to_arena(np)
	_stuck = _stuck + dt if ml_sq > 0.01 and np.distance_to(p) < 0.01 else 0.0
	speed_now = (np - p).length() / maxf(dt, 0.001)
	slow_t = slow_t + dt if ml_sq > 0.01 and speed_now < 0.25 and st.phase == CombatState.Phase.READY else 0.0
	var sprint_rate := CombatLocomotion.sprint_stamina_cost(prof, st, intent.gait, speed_now)
	if sprint_rate > 0.0:
		CombatFSM.spend_stamina(st, prof, sprint_rate * dt, match_ref._step_index, match_ref.time, match_ref._pending_locomotion_events)
	position = Vector3(np.x, match_ref.terrain.height_at(np.x, np.y), np.y)
	if sim_id >= 0:
		match_ref.spatial_grid.update(sim_id, np)
	if (controller is PlayerController) or (controller is AIController):
		var face := intent.aim_yaw if intent.has_aim else (atan2(vel.x, vel.y) if vel.length_squared() > 0.06 else yaw)
		yaw = CombatLocomotion.turn_yaw(yaw, face, st.phase, dt)
		rotation.y = yaw

func _locomote(dt: float) -> void:
	var p := p2()
	var v := Vector2.ZERO
	if has_goal and windup <= 0.0:
		var d := goal - p
		var dist := d.length()
		if dist > 0.3:
			var nav := match_ref.nav
			var sp := (run_speed if running else walk_speed) * nav.speed_factor(p.x, p.y)
			if carrying: sp *= 0.7
			if disorder > 0.0: sp *= 0.5
			if crouch and not running: sp *= 0.65
			elif not running and dist > 3.0 and not (controller is PlayerController): sp *= 1.6   # catching up with its slot (not Viriato: his walk is his walk)
			v = d / dist * minf(sp, dist / maxf(dt, 0.001))
	v += match_ref.separation(self) * 1.6
	if push.length_squared() > 0.0004:
		v += push
		push *= exp(-dt * 7.0)
	else:
		push = Vector2.ZERO
	var np := p + v * dt
	# rock stops a step into it, never a step out of it (a man pushed onto a blocked cell walks off it freely)
	if not match_ref.nav.passable(np.x, np.y) and match_ref.nav.passable(p.x, p.y):
		# slide along the rock on whichever axis still moves the man; a push straight into it (no sideways part to
		# slide on) is not a slide: it waits out the two seconds below and then squeezes through (the old test took
		# "same row" for a free axis and held a man at a cliff edge for good)
		if match_ref.nav.passable(np.x, p.y) and absf(np.x - p.x) > 0.0005: np = Vector2(np.x, p.y)
		elif match_ref.nav.passable(p.x, np.y) and absf(np.y - p.y) > 0.0005: np = Vector2(p.x, np.y)
		elif _stuck < 2.0: np = p
	# a soldier wedged against rock for two seconds squeezes through (never stays stuck for good)
	_stuck = _stuck + dt if has_goal and np.distance_to(p) < 0.01 and goal.distance_to(p) > 1.0 else 0.0
	speed_now = (np - p).length() / maxf(dt, 0.001)
	slow_t = slow_t + dt if has_goal and speed_now < 0.25 and goal.distance_to(np) > 1.5 and windup <= 0.0 else 0.0
	position = Vector3(np.x, match_ref.terrain.height_at(np.x, np.y), np.y)
	if sim_id >= 0:
		match_ref.spatial_grid.update(sim_id, np)
	var face := yaw
	if target != null and target.alive and (windup > 0.0 or p.distance_to(target.p2()) < 3.0 or ranged):
		var t := target.p2() - p
		if t.length() > 0.01: face = atan2(t.x, t.y)
	elif speed_now > 0.25:
		face = atan2(v.x, v.y)
	if not is_nan(face_override): face = face_override
	yaw = lerp_angle(yaw, face, 1.0 - exp(-dt * 9.0))
	rotation.y = yaw

var _shield_rest := Transform3D.IDENTITY
var _shield_lift := 0.0
const SHIELD_RUN_LIFT := 0.17   # metres, in the model frame: the shield held still in the idle pose hangs at the thigh and the shin swings through it when running

func _animate(dt: float) -> void:
	if _oneshot > 0.0: return
	var clip := "Idle"
	var fighting := target != null and target.alive and p2().distance_to(target.p2()) < 4.0
	if speed_now > 2.6: clip = "Sprint" if speed_now > 3.3 else "Jog_Fwd"
	elif speed_now > 0.25: clip = "Crouch_Fwd" if crouch else "Walk"
	elif crouch: clip = "Crouch_Idle"
	elif fighting or blocking: clip = "Idle_Shield" if shield else "Sword_Idle"
	_play(clip, 0.25)
	_lift_shield(clip in ["Jog_Fwd", "Sprint"], dt)
	if clip in ["Walk", "Jog_Fwd", "Sprint", "Crouch_Fwd"]:
		ap.speed_scale = clampf(speed_now / {"Walk": 1.4, "Jog_Fwd": 3.0, "Sprint": 4.2, "Crouch_Fwd": 1.0}[clip], 0.6, 1.6)
	else:
		ap.speed_scale = 1.0

## Raises the shield while running (and lowers it again), so legs and shield do not share the same space.
func _lift_shield(running_now: bool, dt: float) -> void:
	if not kit.has("shield"): return
	_shield_lift = move_toward(_shield_lift, 1.0 if running_now else 0.0, dt * 6.0)
	var n := kit["shield"] as Node3D
	n.transform = Transform3D(_shield_rest.basis, _shield_rest.origin + _shield_rest.basis * Vector3(0, SHIELD_RUN_LIFT * _shield_lift, 0))

func _play(clip: String, blend: float) -> void:
	if clip == _clip or not ap.has_animation(clip): return
	_clip = clip
	ap.play(clip, blend)

func oneshot(clip: String, dur := -1.0) -> void:
	if not ap.has_animation(clip): return
	_clip = clip
	ap.speed_scale = 1.0
	ap.play(clip, 0.1)
	_oneshot = dur if dur > 0.0 else ap.get_animation(clip).length * 0.9

## A PlayerController drives the clip itself (attack windows, guard) until `release_anim`.
func hold_anim(clip: String, dur := 4.0) -> void:
	if not ap.has_animation(clip): return
	_clip = clip
	ap.speed_scale = 1.0
	ap.play(clip, 0.08)
	_oneshot = dur

func release_anim() -> void:
	_oneshot = 0.0
	_clip = ""

## The mark over his head: a downward wedge that grows and brightens as the blow comes, seen through the crowd.
func _telegraph(length: float) -> void:
	if _tele == null:
		_tele = MeshInstance3D.new()
		# a flat wedge pointing down, built as one triangle (a billboard keeps no flip or rotation of its own)
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for v in [Vector3(-0.15, 0.13, 0), Vector3(0.15, 0.13, 0), Vector3(0, -0.13, 0)]: st.add_vertex(v)
		_tele.mesh = st.commit()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.no_depth_test = true; mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED; mat.render_priority = 4
		mat.billboard_keep_scale = true   # else the growth below is ignored
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_color = Color(1.0, 0.28, 0.16, 0.5)
		_tele.material_override = mat; _tele.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tele.position.y = 2.35
		add_child(_tele)
	_tele_len = length
	_tele.visible = true
	_tele.scale = Vector3.ONE * 0.55

## Begin a melee swing or a sling throw at `t` (resolved by Match.strike when the wind-up ends).
func attack(t: Agent) -> void:
	if match_ref != null and match_ref.combat_mode == Match.COMBAT_MODE_CORE_CP5:
		match_ref.stats["legacy_path_guarded"] = int(match_ref.stats.get("legacy_path_guarded", 0)) + 1
		return
	if windup > 0.0 or cooldown > 0.0 or disorder > 0.0: return
	target = t
	if ranged and ammo <= 0:
		ranged = false   # out of missiles: fights with the sword
	if ranged:
		ammo -= 1
		windup = 0.55; cooldown = match_ref.rng.randf_range(2.8, 3.6)
		oneshot("OverhandThrow", 0.9)
	else:
		if wield != "sword": draw_sword()
		windup = 0.42; cooldown = match_ref.rng.randf_range(1.0, 1.5)
		if t.controller is PlayerController and p2().distance_to(t.p2()) < 2.6:
			windup = 0.58   # a blow on Viriato is drawn back a little longer, and shows: time to guard or step out
			_telegraph(windup)
		oneshot(["Sword_Attack", "Sword_Regular_A", "Sword_Regular_B"][match_ref.visual_rng.randi() % 3], 0.85)

## Shows one hand weapon (the kit has one weapon visible per hand).
func _wield(mode: String) -> void:
	wield = mode
	for k in ["pole", "sword", "javelin"]:
		if kit.has(k): (kit[k] as Node3D).visible = k == mode

## Closing to sword's length: a spear or pilum is let fall where the man stands and the sword comes out. There is no
## spear or pilum attack clip, so polearms never strike with a sword clip.
func draw_sword() -> void:
	if wield == "pole" and kit.has("pole"):
		match_ref.drop_weapon(self, kit["pole"] as Node3D)
	_wield("sword" if kit.has("sword") else "")

## The javelin leaves the hand at the release of the throw (Match draws its flight).
func release_javelin() -> void:
	if wield == "javelin":
		_wield("")
		_throw_t = 0.9

func hurt(dmg: float, from: Vector2) -> void:
	if not alive: return
	hp -= dmg
	if hp <= 0.0:
		die(from)
	elif _oneshot <= 0.0 and windup <= 0.0:
		oneshot("Hit_Chest" if match_ref.visual_rng.randf() < 0.6 else "Hit_Head", 0.45)

func die(from := Vector2.ZERO, knock := 0.0) -> void:
	if not alive: return
	if _tele != null: _tele.visible = false
	alive = false; windup = 0.0; has_goal = false
	ring.visible = false
	body_mesh.material_override = match_ref.troops.material   # the fallen lose their silhouette through cover
	if carrying: match_ref.drop_bundle(self)
	ap.speed_scale = 1.0
	ap.play("Death01", 0.1)
	_clip = "Death01"
	if knock > 0.0:
		var delta := p2() - from
		var away := delta.normalized() if delta.length_squared() > 1e-8 else Vector2.ZERO
		_death_knock_from = p2()
		_death_knock_to = _death_knock_from + away * knock
		_death_knock_t = 0.0
		_death_knock_dur = 0.35
	match_ref.on_death(self)

## Leaves the field through a map edge (withdrawal or escape).
func leave() -> void:
	gone = true; visible = false
	match_ref.on_leave(self)

func set_carrying(on: bool) -> void:
	carrying = on
	if on and _sack == null:
		_sack = Props.bundle(Vector3(0.45, 0.35, 0.3))   # placeholder box until assets/props/bundle.glb exists
		_sack.position = Vector3(0, 1.25, -0.25)
		add_child(_sack)
	if _sack: _sack.visible = on
