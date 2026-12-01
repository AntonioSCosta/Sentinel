class_name Boulder
extends RigidBody3D
## The T1 trap: a loose granite block perched on a ledge above the road. A warrior band pries it loose (it takes a
## couple of seconds and makes noise); it then rolls down the slope under real physics, kills or throws whoever it
## meets — Roman or Lusitanian — and comes to rest as an obstacle that blocks the road and the cart.

signal released(b)

var match_ref: Match
var state := "perched"         # perched | prying | rolling | rest
var pry_t := 0.0
var radius := 1.3
var _still := 0.0
var _hit := {}
var _roll: AudioStreamPlayer3D
var _origin: Transform3D
var _last_y_speed := 0.0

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
	state = "prying"; pry_t = 2.2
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
