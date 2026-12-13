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
var _wheels: Array[Node3D] = []
var _roll := 0.0              # wheel angle (rad)
var ox_fallback := ""         # why the procedural ox is used instead of the draft ox V1 ("" = the V1 is in use)
var _model: Node3D
var _yoke: Node3D
var _necks: Array = []        # [Skeleton3D, bone] per V1 ox: the yoke rides on their necks

## The draft ox V1 (Meshy model, rigged and animated in Blender by character_integration/tools/draft_ox/): private,
## so it is not in Git; without it the procedural ox of the logistics pack is used and the reason is reported.
const OX_V1 := "res://character_integration/local/sentinel-assets/draft_ox_v1/runtime/draft_ox_v1.glb"
const OX_V1_WALK_SPEED := 1.3     # m/s the V1 walk was authored at: played at speed / this, its planted hooves hold
const OX_V1_LOD_M := 45.0         # LOD0 (16 k triangles) to LOD1 (4 k)
## The logistics pack hitch (assets/logistics/manifest.json): the yoke's coupling ring sits on the drawbar tip.
const YOKE_AT := Vector3(0, 0.897, 2.975)
const WHEEL_R := 0.462
## How far the yoke follows the necks (head carriage in the walk, the idle's sniff) up or down from its rest.
const YOKE_RIDE_M := 0.05   # more lifts the coupling ring off the drawbar tip
## Each ox under its bow of the yoke (x = ±0.52), its neck just in front of the withers under the beam (the V1 ox's
## crest at 0.50 m ahead of its centre), which keeps its rump 0.38 m clear of the cart bed (front at z 1.01).
const OX_AT := {"v1": Vector3(0.52, 0, 2.475), "legacy": Vector3(0.52, 0, 2.325)}
## Two of one model, told apart cheaply: girth and coat (art-director review), and a step offset. The size is kept
## out of the height so both crests stay under the level yoke; the coat is paler, not darker (dark went black in shade).
const OX_LOOK := [{"scale": Vector3(1, 1, 1), "tint": Color(1, 1, 1), "phase": 0.0},
	{"scale": Vector3(0.96, 1, 0.97), "tint": Color(0.92, 0.86, 0.80), "phase": 0.14}]
## The Meshy normal map carries hair-scale relief that reads as scratches next to the stylised cart and soldiers.
const OX_V1_NORMAL := 0.45
const OX_V1_LOD_MARGIN_M := 3.0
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
	for n in _model.find_children("wheel_*", "Node3D", true, false):
		_wheels.append(n)
	var yoke := (load("res://assets/logistics/yoke.glb") as PackedScene).instantiate() as Node3D
	for n in yoke.find_children("*", "MeshInstance3D", true, false):
		if String(n.name).ends_with("LOD1"): (n as Node3D).visible = false
	yoke.position = YOKE_AT
	add_child(yoke)
	_yoke = yoke
	var ox_scene: PackedScene = _ox_scene()
	var kind := "v1" if ox_fallback == "" else "legacy"
	for i in 2:
		var ox := ox_scene.instantiate() as Node3D
		var look: Dictionary = OX_LOOK[i]
		_dress_ox(ox, kind, look)
		ox.position = OX_AT[kind] * Vector3(-1.0 if i == 0 else 1.0, 1, 1)
		add_child(ox)
		_oxen.append(ox)
		var ap := ox.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap:
			for an in ["Walk", "Idle"]:
				if ap.has_animation(an): ap.get_animation(an).loop_mode = Animation.LOOP_LINEAR
			ap.play("Idle")
			ap.seek(float(look["phase"]) * 3.0, true)   # the two do not breathe and swish in step
		var sk := _skeleton(ox)
		if kind == "v1" and sk != null and sk.find_bone("neck2") >= 0:
			_necks.append([sk, sk.find_bone("neck2")])
	_creak = AudioStreamPlayer3D.new(); _creak.stream = match_ref.sfx.looped("cart"); _creak.unit_size = 9.0
	_creak.max_distance = 90.0; _creak.volume_db = -4.0
	add_child(_creak)
	_place()

## The draft ox V1 when its private file is present, else the logistics pack's procedural ox, reported (never silent).
func _ox_scene() -> PackedScene:
	if ResourceLoader.exists(OX_V1):
		var sc := load(OX_V1) as PackedScene
		if sc != null:
			return sc
		ox_fallback = "draft ox V1 present but failed to load"
	else:
		ox_fallback = "draft ox V1 not found (private asset, %s)" % OX_V1
	push_warning("Cart: %s: using the procedural ox" % ox_fallback)
	set_meta("fallback", {"profile": "draft_ox_v1", "reason": ox_fallback})
	return load("res://assets/logistics/ox.glb")


func _skeleton(n: Node) -> Skeleton3D:
	var found := n.find_children("*", "Skeleton3D", true, false)
	return found[0] as Skeleton3D if not found.is_empty() else null


func _dress_ox(ox: Node3D, kind: String, look: Dictionary) -> void:
	for n in ox.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var lod1 := String(mi.name).ends_with("LOD1")
		if kind == "legacy":
			mi.visible = not lod1
			continue
		# both LODs of the V1, switched by distance
		mi.visibility_range_begin = OX_V1_LOD_M if lod1 else 0.0
		mi.visibility_range_end = 0.0 if lod1 else OX_V1_LOD_M
		# hysteresis: no flicker between the LODs at the threshold
		mi.visibility_range_begin_margin = OX_V1_LOD_MARGIN_M if lod1 else 0.0
		mi.visibility_range_end_margin = 0.0 if lod1 else OX_V1_LOD_MARGIN_M
		for si in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(si)
			if m is StandardMaterial3D:
				var d := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
				d.albedo_color = look["tint"]
				d.normal_scale = OX_V1_NORMAL
				mi.set_surface_override_material(si, d)
	ox.scale = look["scale"]


func p2() -> Vector2:
	return Vector2(position.x, position.z)

func oxen_alive() -> bool:
	return ox_hp > 0.0

func hurt_oxen(dmg: float) -> void:
	if ox_hp <= 0.0: return
	ox_hp -= dmg
	if ox_hp <= 0.0:
		for ox in _oxen:
			# each falls onto its outer side (a +z roll would throw it onto the drawbar), lifted by half its width so
			# the flank, not the spine, meets the ground
			var side := signf(ox.position.x)
			var tw := create_tween().set_parallel()
			tw.tween_property(ox, "rotation:z", -1.40 * side, 0.7).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			tw.tween_property(ox, "position:y", 0.30, 0.7).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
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
		_roll += speed * dt / WHEEL_R
		for w in _wheels:
			w.rotation.x = _roll
		_place()
	for i in _oxen.size():
		var ap := _oxen[i].find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap and oxen_alive():
			var an := "Walk" if moving else "Idle"
			if ap.current_animation != an and ap.has_animation(an):
				ap.play(an, 0.3)
				if an == "Walk":
					ap.seek(float(OX_LOOK[i]["phase"]) * ap.current_animation_length, true)
			# the V1 walk was authored at the convoy's speed: its hooves stay planted at x speed / authored speed
			ap.speed_scale = speed / OX_V1_WALK_SPEED if an == "Walk" and ox_fallback == "" else 1.0
	_ride_yoke()
	_creak.volume_db = -4.0 if moving else -80.0
	if moving and not _creak.playing: _creak.play()
	if station > Valley.W + 14.0:
		gone = true; visible = false
		match_ref.on_cart_escaped(self)

## The yoke rests on the two necks: it rises and dips with their mean neck height (the neck2 joint, under the beam).
func _ride_yoke() -> void:
	if _necks.is_empty() or not oxen_alive():
		return
	var dy := 0.0
	for nb in _necks:
		var sk: Skeleton3D = nb[0]
		var b: int = nb[1]
		dy += (sk.get_bone_global_pose(b).origin.y - sk.get_bone_global_rest(b).origin.y) * (sk.global_basis.get_scale().y / global_basis.get_scale().y)
	_yoke.position.y = YOKE_AT.y + clampf(dy / _necks.size(), -YOKE_RIDE_M, YOKE_RIDE_M)


func _place() -> void:
	var v := match_ref.valley
	var z := v.road_z(station)
	var ahead := v.road_z(station + 2.0)
	position = Vector3(station, match_ref.terrain.height_at(station, z), z)
	rotation.y = atan2(2.0, ahead - z)
	# pitch with the road, from the axle to where the oxen stand, and roll from wheel to wheel
	var fwd := Vector3(sin(rotation.y), 0, cos(rotation.y))
	var right := Vector3(fwd.z, 0, -fwd.x)
	var t := match_ref.terrain
	var front := position + fwd * 2.5
	var lw := position - right * 0.63
	var rw := position + right * 0.63
	rotation.x = -atan2(t.height_at(front.x, front.z) - position.y, 2.5)
	rotation.z = atan2(t.height_at(rw.x, rw.z) - t.height_at(lw.x, lw.z), 1.26)
	if oxen_alive():
		for ox in _oxen:
			ox.rotation.z = -rotation.z   # the cart rolls on its wheels; the oxen stand upright
