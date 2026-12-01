class_name Cart
extends Node3D
## The Roman supply cart: two oxen and three bundles, rolling along the road with the column. It stops when its
## escort halts, when a fallen boulder blocks the road ahead or when the oxen are killed. A stopped cart with no
## Roman beside it can be stripped of its bundles.

var match_ref: Match
var station := 0.0            # x along the road
var speed := 1.3
var bundles := 3
var ox_hp := 160.0
var moving := false
var blocked := false
var escort: Squad
var gone := false
var _oxen: Array[Node3D] = []
var _model: Node3D
var _creak: AudioStreamPlayer3D
var _loads: Array[Node3D] = []

func setup(p_match: Match, x: float) -> void:
	match_ref = p_match
	station = x
	_model = (load("res://assets/logistics/cart.glb") as PackedScene).instantiate()
	for n in _model.find_children("*", "MeshInstance3D", true, false):
		var nm := String(n.name)
		if nm.ends_with("_L1") or nm.ends_with("LOD1"): (n as Node3D).visible = false
		elif nm.begins_with("cargo_"): _loads.append(n)
	add_child(_model)
	var ox_scene: PackedScene = load("res://assets/logistics/ox.glb")
	for side in [-0.55, 0.55]:
		var ox := ox_scene.instantiate() as Node3D
		for n in ox.find_children("*", "MeshInstance3D", true, false):
			if String(n.name).ends_with("LOD1"): (n as Node3D).visible = false
		ox.position = Vector3(side, 0, 4.4)
		add_child(ox)
		_oxen.append(ox)
		var ap := ox.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap:
			for an in ["Walk", "Idle"]:
				if ap.has_animation(an): ap.get_animation(an).loop_mode = Animation.LOOP_LINEAR
			ap.play("Idle")
	_creak = AudioStreamPlayer3D.new(); _creak.stream = match_ref.sfx.looped("cart"); _creak.unit_size = 9.0
	_creak.max_distance = 90.0; _creak.volume_db = -4.0
	add_child(_creak)
	_place()

func p2() -> Vector2:
	return Vector2(position.x, position.z)

func oxen_alive() -> bool:
	return ox_hp > 0.0

func hurt_oxen(dmg: float) -> void:
	if ox_hp <= 0.0: return
	ox_hp -= dmg
	if ox_hp <= 0.0:
		for ox in _oxen:
			var tw := create_tween(); tw.tween_property(ox, "rotation:z", 1.45 * signf(ox.position.x), 0.6)
			var ap := ox.find_child("AnimationPlayer", true, false) as AnimationPlayer
			if ap: ap.stop()
		match_ref.sfx.play("death", position + Vector3(0, 1, 4), 2.0)

func take_bundle() -> bool:
	if bundles <= 0: return false
	bundles -= 1
	for i in _loads.size():
		_loads[i].visible = i < bundles * _loads.size() / 3
	return true

func tick(dt: float) -> void:
	if gone: return
	var want := escort != null and escort.order == "march" and not escort.routed and oxen_alive()
	blocked = match_ref.road_blocked(station + 5.5)
	moving = want and not blocked
	if moving:
		station += speed * dt
		_place()
	for ox in _oxen:
		var ap := ox.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap and oxen_alive():
			var an := "Walk" if moving else "Idle"
			if ap.current_animation != an and ap.has_animation(an): ap.play(an, 0.3)
	_creak.volume_db = -4.0 if moving else -80.0
	if moving and not _creak.playing: _creak.play()
	if station > Valley.W + 14.0:
		gone = true; visible = false
		match_ref.on_cart_escaped(self)

func _place() -> void:
	var v := match_ref.valley
	var z := v.road_z(station)
	var ahead := v.road_z(station + 2.0)
	position = Vector3(station, match_ref.terrain.height_at(station, z), z)
	rotation.y = atan2(2.0, ahead - z)
