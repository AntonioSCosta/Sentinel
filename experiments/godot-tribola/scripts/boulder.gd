class_name Boulder
extends RigidBody3D
## The T1 trap: a loose granite block perched on a ledge above the road. A warrior band pries it loose (it takes a
## couple of seconds and makes noise); it then rolls down the slope under real physics, kills or throws whoever it
## meets — Roman or Lusitanian — and comes to rest as an obstacle that blocks the road and the cart.

signal released(b)

const PRY_TIME := 2.2

var match_ref: Match
var state := "perched"         # perched | prying | rolling | rest
var pry_t := 0.0
var radius := 1.3
var _still := 0.0
var _hit := {}
var _roll: AudioStreamPlayer3D
var _origin: Transform3D
var _last_y_speed := 0.0
var hint_level := 0            # 0 nothing, 1 the pulsing ring, 2 ring and the line it will roll along (set by the player UI)
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _trail: MeshInstance3D
var _trail_mat: StandardMaterial3D
var _clock := 0.0

func setup(p_match: Match, at: Vector3, scale_k: float, yaw: float) -> void:
	match_ref = p_match
	radius = 0.85 * scale_k
	mass = 2600.0
	freeze = true
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	continuous_cd = true
	linear_damp = 0.15; angular_damp = 0.4
	var pm := PhysicsMaterial.new(); pm.friction = 0.7; pm.bounce = 0.12; physics_material_override = pm
	var cs := CollisionShape3D.new(); var sh := SphereShape3D.new(); sh.radius = radius; cs.shape = sh
	cs.position.y = radius
	add_child(cs)
	var model: Node3D = (load("res://assets/env/models/granite_boulder.glb") as PackedScene).instantiate()
	for n in model.find_children("*", "MeshInstance3D", true, false):
		if String(n.name).ends_with("LOD1"): (n as Node3D).visible = false
	model.scale = Vector3.ONE * scale_k
	model.position.y = -0.1 * scale_k
	add_child(model)
	position = at
	rotation.y = yaw
	_origin = transform
	_build_marker()
	_roll = AudioStreamPlayer3D.new(); _roll.stream = match_ref.sfx.looped("boulder_roll"); _roll.unit_size = 14.0
	_roll.max_distance = 140.0; _roll.volume_db = -80.0
	add_child(_roll)

func centre() -> Vector3:
	return global_transform * Vector3(0, radius, 0) if state != "rolling" else global_position + Vector3(0, radius, 0)

var _stand = null

## Where the prying warrior stands: the nearest walkable ground beside or above the block (the ledge may be cut off
## from the valley floor by the cliff, so the lever is worked from the closest reachable point within a few metres).
func stand_point() -> Vector2:
	if _stand != null: return _stand
	var p := Vector2(global_position.x, global_position.z)
	var best := p - match_ref.downslope(p) * (radius + 0.6)
	var bd := INF
	for r in range(2, 40):
		for k in 24:
			var q := p + Vector2.from_angle(k * TAU / 24.0) * (radius + r * 0.5)
			if not match_ref.nav.reachable(q.x, q.y): continue
			var above := match_ref.terrain.height_at(q.x, q.y) >= global_position.y - 1.5
			var d := p.distance_to(q) + (0.0 if above else 3.0)
			if d < bd: bd = d; best = q
		if bd < INF and r > 4: break
	_stand = best
	return best

func begin_pry() -> void:
	if state != "perched": return
	state = "prying"; pry_t = PRY_TIME
	match_ref.sfx.play("lever", global_position, -2.0)

func cancel_pry() -> void:
	if state == "prying": state = "perched"

func tick(dt: float) -> void:
	if state == "prying":
		pry_t -= dt
		if pry_t <= 0.0: release()

func release() -> void:
	if state == "rolling" or state == "rest": return
	state = "rolling"
	freeze = false
	var p := Vector2(global_position.x, global_position.z)
	var down := match_ref.downslope(p)
	apply_central_impulse(Vector3(down.x, 0.25, down.y) * mass * 2.2)
	apply_torque_impulse(Vector3(down.y, 0, -down.x) * mass * 3.0)
	_roll.play()
	match_ref.sfx.play("boulder_impact", global_position, -4.0)
	released.emit(self)

func _physics_process(dt: float) -> void:
	if state != "rolling": return
	var v := linear_velocity.length()
	_roll.volume_db = linear_to_db(clampf(v / 9.0, 0.001, 1.0)) + 2.0
	_roll.pitch_scale = clampf(0.7 + v / 14.0, 0.7, 1.4)
	if _last_y_speed < -4.0 and linear_velocity.y > -1.0:
		match_ref.sfx.play("boulder_impact", global_position, clampf(-14.0 + absf(_last_y_speed) * 1.2, -14.0, 3.0))
		match_ref.shake(clampf(absf(_last_y_speed) / 12.0, 0.0, 0.6), global_position)
	_last_y_speed = linear_velocity.y
	if v > 2.2:
		var c := Vector2(global_position.x, global_position.z)
		for a in match_ref.agents:
			if not a.alive or a.gone or _hit.has(a): continue
			var d := a.p2().distance_to(c)
			if d < radius + 0.55 and absf(a.position.y - global_position.y) < radius + 1.8:
				_hit[a] = true
				a.die(c, clampf(v * 0.6, 1.0, 5.0))
				match_ref.sfx.play("thud", a.position, 0.0)
				match_ref.on_boulder_hit(self, a)
	if v < 0.5:
		_still += dt
		if _still > 1.2: _come_to_rest()
	else:
		_still = 0.0
	if global_position.y < -20.0: _come_to_rest()

func _come_to_rest() -> void:
	state = "rest"
	freeze = true
	_roll.stop()
	match_ref.on_boulder_rest(self)

# ─────────── affordance: what tells the player this block can be used ───────────

## A pulsing gold ring on the ground around the block (seen through heather and grass) and, on demand, the line it
## would roll along. Both are world objects, so they sit where the player is looking, not in a menu.
func _build_marker() -> void:
	_ring = MeshInstance3D.new()
	var tm := TorusMesh.new(); tm.inner_radius = radius + 0.55; tm.outer_radius = radius + 0.80; tm.rings = 36; tm.ring_segments = 6
	_ring.mesh = tm; _ring.scale = Vector3(1, 0.1, 1); _ring.position.y = 0.55
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; _ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.no_depth_test = true; _ring_mat.albedo_color = Color(1.0, 0.82, 0.32, 0.6); _ring_mat.render_priority = 3
	_ring.material_override = _ring_mat; _ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.top_level = true
	add_child(_ring)
	_trail = MeshInstance3D.new()
	_trail_mat = StandardMaterial3D.new()
	_trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; _trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_trail_mat.no_depth_test = true; _trail_mat.albedo_color = Color(1.0, 0.72, 0.28, 0.55); _trail_mat.render_priority = 2
	_trail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_trail.material_override = _trail_mat; _trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail.top_level = true; _trail.visible = false
	add_child(_trail)

## The route the block takes when it goes: down the steepest slope from where it sits, as dashes laid on the ground.
func _build_trail() -> void:
	var im := ImmediateMesh.new()
	var p := Vector2(global_position.x, global_position.z)
	var dash := true
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 34:
		var d := match_ref.downslope(p)
		var q := p + d * 1.4
		if not match_ref.on_field(q) or match_ref.valley.water_mask(q.x, q.y) > 0.05: break   # it stops at the stream
		if dash:
			var side := Vector2(-d.y, d.x) * 0.16
			var y0 := match_ref.terrain.height_at(p.x, p.y) + 0.2
			var y1 := match_ref.terrain.height_at(q.x, q.y) + 0.2
			var a := Vector3(p.x - side.x, y0, p.y - side.y); var b := Vector3(p.x + side.x, y0, p.y + side.y)
			var c := Vector3(q.x + side.x, y1, q.y + side.y); var e := Vector3(q.x - side.x, y1, q.y - side.y)
			for v in [a, b, c, a, c, e]: im.surface_add_vertex(v)
		dash = not dash
		p = q
	im.surface_end()
	_trail.mesh = im
	_trail.global_transform = Transform3D.IDENTITY

func _process(dt: float) -> void:
	_clock += dt
	var live := state == "perched" or state == "prying"
	_ring.visible = live and hint_level > 0
	if _ring.visible:
		_ring.global_position = Vector3(global_position.x, global_position.y + 0.3, global_position.z)
		var pulse := 0.5 + 0.5 * sin(_clock * 3.2)
		var k := 1.0 + 0.05 * pulse
		if state == "prying": k = lerpf(1.0, 0.75, 1.0 - pry_t / PRY_TIME)
		_ring.scale = Vector3(k, 0.1, k)
		_ring_mat.albedo_color.a = (0.35 + 0.4 * pulse) if state == "perched" else 0.85
	var want_trail := (live and hint_level > 1) or state == "rolling"
	if want_trail and _trail.mesh == null: _build_trail()
	_trail.visible = want_trail and _trail.mesh != null
	if state == "rolling": _trail_mat.albedo_color.a = 0.25
	else: _trail_mat.albedo_color.a = 0.55

## 0..1 how far the lever work has got (for the bar above the block).
func pry_progress() -> float:
	return 0.0 if state != "prying" else 1.0 - pry_t / PRY_TIME
