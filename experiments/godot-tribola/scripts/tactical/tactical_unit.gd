class_name TacticalUnit
extends Node3D
## Provisional character unit for Tactical Command Lab V1.
## Handles terrain-grounded locomotion, anti-overlap steering, idle/walk/run animation,
## and selection ring display. No combat rules, weapon damage, or combat animations.

class TroopsVisualAdapter extends TacticalTypes.CharacterVisualAdapter:
	var troops: Troops

	func _init(p_troops: Troops) -> void:
		troops = p_troops

	func spawn_visual(archetype_id: String, variant: int) -> Node3D:
		return troops.make_man(archetype_id, variant)

	func apply_locomotion(_visual_root: Node3D, _speed: float, _crouch: bool, _dt: float) -> void:
		pass

const WALK_SPEED := 2.05
const RUN_SPEED := 3.75
const HERO_WALK_SPEED := 3.1
const HERO_RUN_SPEED := 5.0

var unit_id := 0
var index_in_group := 0
var archetype := "guerreiro"
var is_hero := false
var active := true

var terrain: Terrain
var nav: TacticalNavigation
var group: GroupState

var goal := Vector2.ZERO
var has_goal := false
var hold_mode := true
var hold_heading := PI
var running := false
var yaw := PI
var speed_now := 0.0
var _vel := Vector2.ZERO
var _stuck_t := 0.0

var body_root: Node3D
var body_mesh: MeshInstance3D
var ap: AnimationPlayer
var kit := {}
var _clip := ""
var _shield_rest := Transform3D.IDENTITY
var _shield_lift := 0.0
var ring: MeshInstance3D
var _ring_mat: StandardMaterial3D

func setup(p_id: int, p_idx: int, p_arch: String, p_variant: int, p_visual: TacticalTypes.CharacterVisualAdapter, p_terrain: Terrain, p_nav: TacticalNavigation, p_troops: Troops, p_hero := false) -> void:
	unit_id = p_id
	index_in_group = p_idx
	archetype = p_arch
	is_hero = p_hero
	terrain = p_terrain
	nav = p_nav

	body_root = p_visual.spawn_visual(archetype, p_variant)
	add_child(body_root)
	ap = body_root.get_node("Anim") as AnimationPlayer
	body_mesh = body_root.get_node("Skel/Body") as MeshInstance3D
	if p_troops != null and p_troops.side_material.has("lus"):
		body_mesh.material_override = p_troops.side_material["lus"]
	kit = body_root.get_meta("kit", {})
	if kit.has("shield"):
		_shield_rest = (kit["shield"] as Node3D).transform
	# Show standard peaceful carry kit (pole/sword + shield); no combat throwing/attacks.
	var show_pole := kit.has("pole") and not is_hero
	for k in ["pole", "sword", "javelin"]:
		if kit.has(k):
			(kit[k] as Node3D).visible = (k == "pole" and show_pole) or (k == "sword" and not show_pole)

	ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.44 if is_hero else 0.38
	tm.outer_radius = 0.58 if is_hero else 0.50
	tm.rings = 22
	tm.ring_segments = 6
	ring.mesh = tm
	ring.scale = Vector3(1.0, 0.12, 1.0)
	ring.position.y = 0.08
	ring.visible = false
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.no_depth_test = true
	_ring_mat.render_priority = 2
	_ring_mat.albedo_color = Color(0.55, 0.88, 0.55, 0.85) if is_hero else Color(1.0, 0.86, 0.42, 0.88)
	ring.material_override = _ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)

	_play("Idle", 0.0)
	if ap != null:
		ap.seek(fmod(float(p_id) * 0.47, 2.0))

func p2() -> Vector2:
	return Vector2(position.x, position.z)

func place_at(p: Vector2, p_yaw := PI) -> void:
	yaw = p_yaw
	hold_heading = p_yaw
	rotation.y = yaw
	position = Vector3(p.x, terrain.height_at(p.x, p.y), p.y)

func set_tactical_goal(p_goal: Vector2, p_heading: float, p_run: bool, p_hold: bool) -> void:
	goal = p_goal
	has_goal = true
	hold_heading = p_heading
	running = p_run
	hold_mode = p_hold

func set_ring_state(vis: bool, hovered := false) -> void:
	if ring == null:
		return
	ring.visible = vis
	if not vis:
		return
	if is_hero:
		_ring_mat.albedo_color = Color(0.56, 0.90, 0.54, 0.85)
	elif hovered and (group == null or not group.selected):
		_ring_mat.albedo_color = Color(0.95, 0.90, 0.72, 0.42)
	else:
		_ring_mat.albedo_color = Color(1.0, 0.86, 0.42, 0.88)

func tick(dt: float, all_positions: Array, my_idx: int) -> void:
	if not active:
		return
	var p := p2()
	var desired_v := Vector2.ZERO
	if has_goal:
		var steer_goal := goal
		if not is_hero and p.distance_to(goal) > 2.4 and not nav.clear_line(p, goal):
			var detour := nav.find_path_checked(p, goal)
			if not detour.is_empty():
				steer_goal = detour[0]
		var d := steer_goal - p
		var dist := d.length()
		var stop_r := 0.22 if hold_mode else 0.30
		if dist > stop_r:
			var max_sp := (HERO_RUN_SPEED if running else HERO_WALK_SPEED) if is_hero else (RUN_SPEED if running else WALK_SPEED)
			max_sp *= nav.speed_factor(p)
			if not is_hero and p.distance_to(goal) > 2.4:
				max_sp *= 1.28   # catch up cleanly with group formation or column
			var arrive_k := clampf(dist / 0.8, 0.25, 1.0)
			desired_v = (d / dist) * minf(max_sp * arrive_k, dist / maxf(dt, 0.001))

	if not is_hero:
		desired_v += FormationController.separation_force(p, goal if has_goal else p, all_positions, my_idx) * 1.45

	# Smooth velocity blend avoids twitchy reversals
	var accel := 12.0 if desired_v.length_squared() > 0.01 else 14.0
	_vel = _vel.lerp(desired_v, 1.0 - exp(-dt * accel))
	if _vel.length() < 0.04 and desired_v.length() < 0.04:
		_vel = Vector2.ZERO

	var np := p + _vel * dt
	# Keep inside passable terrain, sliding cleanly along obstacles/cliffs
	if not nav.passable(np):
		if nav.passable(p):
			var slid := false
			for cand in [Vector2(np.x, p.y), Vector2(p.x, np.y)]:
				if nav.passable(cand) and cand.distance_to(p) > 0.001:
					np = cand
					slid = true
					break
			if not slid and _vel.length() > 0.05:
				var dir := _vel.normalized()
				for ang in [0.65, -0.65, 1.2, -1.2]:
					var try_p := p + dir.rotated(ang) * (_vel.length() * dt)
					if nav.passable(try_p):
						np = try_p
						slid = true
						break
			if not slid:
				np = p
		else:
			# If ever nudged onto an impassable cell, pull back toward valid ground
			np = p.lerp(nav.project_passable(p, p), clampf(dt * 8.0, 0.0, 1.0))

	speed_now = (np - p).length() / maxf(dt, 0.001)
	if has_goal and goal.distance_to(p) > 1.2 and speed_now < 0.15:
		_stuck_t += dt
		if _stuck_t > 0.75:
			var nudge := nav.project_passable(p.lerp(goal, 0.2), p)
			if nudge.distance_to(p) > 0.05:
				np = p.move_toward(nudge, maxf(WALK_SPEED * dt, 0.04))
				speed_now = (np - p).length() / maxf(dt, 0.001)
	else:
		_stuck_t = 0.0

	position = Vector3(np.x, terrain.height_at(np.x, np.y), np.y)

	var target_face := yaw
	if speed_now > 0.35:
		target_face = atan2((np - p).x, (np - p).y)
	elif hold_mode:
		# Subtle per-fighter angle variation (+/- 3.5 deg) keeps squads natural
		target_face = hold_heading + sin(float(unit_id) * 1.9) * 0.06
	yaw = lerp_angle(yaw, target_face, 1.0 - exp(-dt * 8.5))
	rotation.y = yaw

	_animate(dt)

func _animate(dt: float) -> void:
	if ap == null:
		return
	var clip := "Idle"
	if speed_now > 2.45:
		clip = "Sprint" if speed_now > 3.6 else "Jog_Fwd"
	elif speed_now > 0.25:
		clip = "Walk"
	elif kit.has("shield") and not is_hero and hold_mode:
		clip = "Idle_Shield"
	_play(clip, 0.22)
	_lift_shield(clip in ["Jog_Fwd", "Sprint"], dt)
	if clip in ["Walk", "Jog_Fwd", "Sprint"]:
		var ref_sp: float = float({"Walk": 1.5, "Jog_Fwd": 3.0, "Sprint": 4.3}[clip])
		ap.speed_scale = clampf(speed_now / ref_sp, 0.65, 1.5)
	else:
		ap.speed_scale = 1.0

func _lift_shield(is_run_clip: bool, dt: float) -> void:
	if not kit.has("shield"):
		return
	_shield_lift = move_toward(_shield_lift, 1.0 if is_run_clip else 0.0, dt * 6.0)
	var n := kit["shield"] as Node3D
	n.transform = Transform3D(_shield_rest.basis, _shield_rest.origin + _shield_rest.basis * Vector3(0.0, 0.17 * _shield_lift, 0.0))

func _play(clip: String, blend: float) -> void:
	if clip == _clip or not ap.has_animation(clip):
		return
	_clip = clip
	ap.play(clip, blend)
