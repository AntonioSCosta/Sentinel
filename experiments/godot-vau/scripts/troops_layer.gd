class_name TroopsLayer
extends Node3D
## The 101 soldiers of the replay: the baked outfit variants exported from troops.js (skinned meshes with their kit),
## the UAL clips retargeted by bone name, and a port of the view-only formation logic of view-vau.js
## (formation slots, smoothed facing, per-man pace, gait hysteresis, animation rate matched to ground speed).
## The simulation is NOT reproduced here: groups move exactly as recorded in replay.json.

const FIG := 1.15
const NATURAL := {"Walk": 1.35, "Crouch_Fwd": 1.1, "Jog_Fwd": 3.3, "Sprint": 5.6}
const MAX_CORPSES := 60

var d: VauData
var land: Landscape
var skel_proto: Array = []        # bone dictionaries from the manifest
var meshes := {}                  # "outfit/i" -> ArrayMesh
var lib: AnimationLibrary
var skin: Skin
var groups: Array = []            # one dict per replay group
var frame_i := -1
var cam_pos := Vector3.ZERO
var cam_dist := 100.0
var variant := "faithful"         # "faithful" (same look as Three.js) | "presentation"
var stats := {"men": 0, "skinned_tris": 0}
var selected := ""                # group id with the selection ring (presentation variant, replay)
var selected_ids: Array = []      # live client: every selected group
var rings := {}
var ring_mesh: ArrayMesh

func _init(p_d: VauData, p_land: Landscape) -> void:
	d = p_d; land = p_land

static func hash2(a: float, b: float) -> float:
	var s := sin(a * 127.1 + b * 311.7) * 43758.5453
	return s - floor(s)

func build_assets() -> void:
	skel_proto = d.m["skeleton"]
	skin = Skin.new()
	for i in skel_proto.size():
		var w: Array = skel_proto[i]["world"]
		var t := Transform3D(Basis(Vector3(w[0], w[1], w[2]), Vector3(w[4], w[5], w[6]), Vector3(w[8], w[9], w[10])), Vector3(w[12], w[13], w[14]))
		skin.add_bind(i, t.affine_inverse())
	for outfit in d.m["variants"]:
		var arr: Array = d.m["variants"][outfit]
		for i in arr.size():
			meshes["%s/%d" % [outfit, i]] = _skinned_mesh(arr[i])
	var template := _make_man("rom_proto", "legionario", 0)
	lib = Retarget.build_library([load("res://assets/chars/anim_ual1.glb"), load("res://assets/chars/anim_ual2.glb")], template.get_node("Skel") as Skeleton3D, template)
	template.free()
	for loop in ["Idle", "Sword_Idle", "Walk", "Jog_Fwd", "Sprint", "Crouch_Idle", "Crouch_Fwd"]:
		lib.get_animation(loop).loop_mode = Animation.LOOP_LINEAR
	ring_mesh = _annulus(0.86, 1.0, 48)

## Replay mode: every group of the recorded battle exists from the start.
func build() -> void:
	build_assets()
	for g in d.replay["groups"]: add_group(g)

var by_id := {}
## Creates the visuals of one group (roster entry {id, side, role, men, men_list:[[outfit, tunic]]}). Live mode calls this
## the first time the bridge reveals a group, so enemies the band has never seen do not even exist on the client.
func add_group(g: Dictionary) -> void:
	if by_id.has(g["id"]): return
	var rm := MeshInstance3D.new(); rm.mesh = ring_mesh; rm.name = "Ring_" + String(g["id"])
	var rmat := StandardMaterial3D.new(); rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; rmat.no_depth_test = true; rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	rmat.albedo_color = Color("#efe0b0") if g["side"] == "lusitanos" else Color("#d8483c")
	rm.material_override = rmat; rm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; rm.visible = false; add_child(rm); rings[g["id"]] = rm
	var men := []
	for i in int(g["men"]):
		var ol: Array = g["men_list"][i]
		var root := _make_man("%s_%d" % [g["id"], i], ol[0], int(ol[1]))
		add_child(root)
		var ap := AnimationPlayer.new(); ap.name = "Anim"; root.add_child(ap)
		ap.root_node = NodePath("..")
		ap.add_animation_library("", lib)
		root.scale = Vector3.ONE * FIG
		root.visible = false
		men.append({"node": root, "ap": ap, "x": 0.0, "y": 0.0, "yaw": 0.0, "v": 0.0, "h": NAN, "gait": "idle", "phase": hash2(i, 9), "pace": (0.9 + hash2(i, 13) * 0.2) if g["side"] == "lusitanos" else 1.0, "clip": "", "alive": true, "lying": false})
		stats["men"] += 1
	var gd := {"id": g["id"], "side": g["side"], "role": g["role"], "men": men, "x": 0.0, "y": 0.0, "facing": 0.0, "face": 0.0, "vel": 0.0, "march": false, "alive": men.size(), "shown": false, "init": false, "corpses": []}
	groups.append(gd); by_id[g["id"]] = gd

func _annulus(r0: float, r1: float, n: int) -> ArrayMesh:
	var v := PackedVector3Array(); var idx := PackedInt32Array()
	for i in n + 1:
		var a := TAU * i / n
		v.append(Vector3(cos(a) * r0, 0, sin(a) * r0)); v.append(Vector3(cos(a) * r1, 0, sin(a) * r1))
	for i in n:
		var k := i * 2
		idx.append_array([k, k + 1, k + 2, k + 1, k + 3, k + 2])
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX); arrays[Mesh.ARRAY_VERTEX] = v; arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays); return m

func _skinned_mesh(e: Dictionary) -> ArrayMesh:
	var mesh := d.geo_mesh({"verts": e["verts"], "pos": e["pos"], "nor": e["nor"], "col": e["col"], "idx": e["idx"]})
	var arrays := mesh.surface_get_arrays(0)
	var n := int(e["verts"])
	var bi := d.u16(e["bones"]); var wf := d.f32(e["weights"])
	arrays[Mesh.ARRAY_BONES] = bi; arrays[Mesh.ARRAY_WEIGHTS] = wf
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	out.custom_aabb = AABB(Vector3(-1.5, -0.2, -1.5), Vector3(3, 2.6, 3))
	stats["skinned_tris"] += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return out

func _make_man(nm: String, outfit: String, tunic: int) -> Node3D:
	var root := Node3D.new(); root.name = nm
	var sk := Skeleton3D.new(); sk.name = "Skel"; root.add_child(sk)
	for b in skel_proto:
		sk.add_bone(b["name"])
	for i in skel_proto.size():
		var b: Dictionary = skel_proto[i]
		sk.set_bone_parent(i, int(b["parent"]))
		var q: Array = b["q"]; var t: Array = b["t"]; var s: Array = b["s"]
		sk.set_bone_rest(i, Transform3D(Basis(Quaternion(q[0], q[1], q[2], q[3])).scaled(Vector3(s[0], s[1], s[2])), Vector3(t[0], t[1], t[2])))
	sk.reset_bone_poses()
	var mi := MeshInstance3D.new(); mi.name = "Body"
	var key := "%s/%d" % [outfit, tunic % (d.m["variants"][outfit] as Array).size()]
	mi.mesh = meshes[key]; mi.skin = skin
	mi.material_override = _troop_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	sk.add_child(mi)
	mi.skeleton = NodePath("..")
	return root

var _mat: StandardMaterial3D
func _troop_material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new(); _mat.vertex_color_use_as_albedo = true; _mat.roughness = 0.88; _mat.metallic = 0.0
	return _mat

# ───────────── replay playback ─────────────
func _frame(t: float) -> Array:
	var fr: Array = d.replay["frames"]; var dt: float = float(d.replay["dt"])
	var i := clampi(int(floor(t / dt)), 0, fr.size() - 2); var u := clampf((t - fr[i][0]) / dt, 0.0, 1.0)
	return [fr[i], fr[i + 1], u]

## Advances the view to replay time `t`. dt > 0: normal frame (smoothing with dt). snap: warm up from t = 0 to t.
func apply(t: float, dt: float, snap: bool) -> void:
	if snap:
		var step := 0.2
		var tt := 0.0
		while tt < t - 1e-6:
			_apply_once(tt, step); tt += step
		_apply_once(t, 0.0)
		return
	_apply_once(t, dt)

func _apply_once(t: float, dt: float) -> void:
	var f := _frame(t); var a: Array = f[0]; var b: Array = f[1]; var u: float = f[2]
	var vis := int(a[1]); var names: Array = d.replay["states"]
	var states := {}
	for gi in groups.size():
		var ga: Array = a[2 + gi]; var gb: Array = b[2 + gi]
		if groups[gi]["side"] == "lusitanos" or (vis & (1 << gi)) != 0:
			states[groups[gi]["id"]] = [lerpf(ga[0], gb[0], u), lerpf(ga[1], gb[1], u), lerp_angle(ga[2], gb[2], u), int(ga[3]), names[int(ga[4])], int(ga[5]), int(ga[6])]
	apply_states(states, dt)

## Shows the authoritative state of every group the player may see: states[id] = [x, y, facing, men, state, flags, order].
## Groups absent from `states` are hidden (fog of war). dt = seconds of presentation time since the previous call.
func apply_states(states: Dictionary, dt: float) -> void:
	for g in groups:
		var st = states.get(g["id"])
		var visible_g: bool = st != null and (int(st[5]) & 4) == 0
		var x: float = st[0] if st != null else g["x"]; var y: float = st[1] if st != null else g["y"]
		var facing: float = st[2] if st != null else g["facing"]
		var men_n: int = int(st[3]) if st != null else int(g["alive"]); var flags: int = int(st[5]) if st != null else 0
		var routed: bool = st != null and String(st[4]) == "debandada"
		if dt > 0.0 and st != null:
			g["vel"] = g["vel"] * 0.7 + Vector2(x - g["x"], y - g["y"]).length() / dt * 0.3
		if not g["init"] and st != null:
			g["init"] = true; g["x"] = x; g["y"] = y; g["face"] = facing
			for m in g["men"]:
				m["x"] = x + (hash2(m["phase"] * 10, 1) - 0.5) * 3; m["y"] = y + (hash2(m["phase"] * 10, 2) - 0.5) * 3
		if g["shown"] != visible_g and visible_g:
			for m in g["men"]: m["x"] = x; m["y"] = y; m["v"] = 0.0; m["h"] = NAN   # came back into view: no sliding
			g["face"] = facing
		g["shown"] = visible_g; g["x"] = x; g["y"] = y; g["facing"] = facing
		g["march"] = g["vel"] > (0.3 if g["march"] else 0.7)
		var alive_n := mini(men_n, (g["men"] as Array).size())
		if alive_n < int(g["alive"]):   # casualties: the last men fall where they stand
			for k in range(alive_n, int(g["alive"])):
				var m: Dictionary = g["men"][k]; m["alive"] = false; m["clip"] = "Death01"; (m["ap"] as AnimationPlayer).play("Death01", 0.05)
		g["alive"] = alive_n
		for m in g["men"]:
			(m["node"] as Node3D).visible = visible_g
			if not visible_g: (m["ap"] as AnimationPlayer).active = false
		var ring: MeshInstance3D = rings[g["id"]]
		ring.visible = visible_g and alive_n > 0 and variant == "faithful"
		if variant == "presentation": _update_marker(g, visible_g and alive_n > 0, x, y, alive_n)
		if ring.visible:
			var r := 1.6 * sqrt(maxf(1.0, float(alive_n))) / 2.0 * 1.15 + 0.9
			ring.position = Vector3(x, land.height_at(x, y) + 0.15, y); ring.scale = Vector3.ONE * r
			var k := clampf((cam_dist - 12.0) / 50.0, 0.25, 1.0)
			var op := 0.45 if ((flags & 1) != 0 and g["side"] == "lusitanos") else (0.35 if routed else 0.9)
			var c: Color = (ring.material_override as StandardMaterial3D).albedo_color; c.a = op * k
			(ring.material_override as StandardMaterial3D).albedo_color = c
		if not visible_g: continue
		if dt > 0.0: g["face"] = g["face"] + _ang(facing, g["face"]) * minf(1.0, dt * (8.0 if (flags & 2) else (2.0 if g["side"] == "romanos" else 3.2)))
		_update_men(g, dt, flags, int(st[6]), routed, groups)

static func _ang(a: float, b: float) -> float:
	return atan2(sin(a - b), cos(a - b))

func _slots(n: int, g: Dictionary, flags: int) -> Array:
	var out := []
	var loose: bool = g["side"] == "lusitanos"
	var rough := (flags & 16) != 0
	var f: float = g["face"]; var fx := cos(f); var fy := sin(f); var sx := -fy; var sy := fx
	var marching: bool = g["march"] and (flags & 2) == 0
	var files := maxi(2, ceili(sqrt(n))) if loose else (3 if rough else (2 if marching else ceili(sqrt(n * 2.0))))
	var hidden := (flags & 1) != 0
	var gap := (1.3 if hidden else 1.9) if loose else (1.9 if rough else 1.3)
	var back := 1.7 if loose else 1.45
	var clk := Time.get_ticks_msec() / 1000.0
	for i in n:
		var row := i / files; var file := i % files
		var lat := (file - (mini(files, n - row * files) - 1) / 2.0) * gap
		var bk := row * back - (ceili(float(n) / files) - 1) * back / 2.0
		var j := 0.45 if loose else (0.6 if rough else 0.08)
		var w := 0.55 if loose else 0.0; var ph := hash2(i, 11) * 6.283
		var wl := w * sin(clk * 0.43 + ph); var wb := w * sin(clk * 0.31 + ph * 1.7)
		out.append(Vector2(g["x"] + sx * (lat + wl) - fx * (bk - wb) + (hash2(i, 5) - 0.5) * j * 2, g["y"] + sy * (lat + wl) - fy * (bk - wb) + (hash2(i, 6) - 0.5) * j * 2))
	return out

func _gait(m: Dictionary, sneak: bool) -> String:
	var s: float = m["v"]; var g: String = m["gait"]
	if g == "idle": return "walk" if s > 0.38 else "idle"
	if g == "walk": return "idle" if s < 0.16 else ("jog" if s > (9.0 if sneak else 2.5) else "walk")
	if g == "jog": return "walk" if s < 2.1 else ("sprint" if s > 4.1 else "jog")
	return "jog" if s < 3.5 else "sprint"

func _nearest_enemy(g: Dictionary, all: Array):
	var best = null; var bd := 1e9
	for o in all:
		if o["side"] == g["side"] or not o["shown"] or o["alive"] <= 0: continue
		var dd := Vector2(o["x"] - g["x"], o["y"] - g["y"]).length()
		if dd < bd: bd = dd; best = o
	return best if bd < 14.0 else null

## Presentation melee: the front rank closes to sword distance from the nearest enemy man, men face him, stagger and lunge
## a little instead of keeping the column/block slots; never closer than 1 m to an enemy man.
func _melee_slots(slots: Array, g: Dictionary, foe: Dictionary) -> Array:
	var out := []
	var clk := Time.get_ticks_msec() / 1000.0
	var to := Vector2(foe["x"] - g["x"], foe["y"] - g["y"]); var dist := to.length(); var dir := to / maxf(dist, 0.01); var side := Vector2(-dir.y, dir.x)
	var n := slots.size(); var files := maxi(2, ceili(n / 2.0))
	for i in n:
		var row := i / files; var file := i % files
		var lat := (file - (mini(files, n - row * files) - 1) / 2.0) * 1.55 + (hash2(i, 21) - 0.5) * 0.5
		var depth := -0.9 - row * 1.5 + (hash2(i, 22) - 0.5) * 0.4
		var reach := maxf(0.0, dist * 0.5 - 1.05)                       # meet the enemy around the contact line
		var lunge := sin(clk * 2.2 + hash2(i, 23) * 6.28) * 0.3 * (1.0 - row * 0.5)
		var p := Vector2(g["x"], g["y"]) + dir * (reach + depth + lunge) + side * lat
		for fm in foe["men"]:
			if not fm["node"].visible: continue
			var dv := p - Vector2(fm["x"], fm["y"]); var dl := dv.length()
			if dl < 1.1 and dl > 1e-3: p += dv / dl * (1.1 - dl)
		out.append(p)
	return out

func _update_men(g: Dictionary, dt: float, flags: int, order: int, routed: bool, all: Array) -> void:
	var alive: int = g["alive"]
	var slots := _slots(alive, g, flags)
	var foe = null
	if variant == "presentation" and (flags & 2) != 0:
		foe = _nearest_enemy(g, all)
		if foe != null:
			slots = _melee_slots(slots, g, foe)
	var roman: bool = g["side"] == "romanos"
	var hidden := (flags & 1) != 0; var engaged := (flags & 2) != 0
	for i in (g["men"] as Array).size():
		var m: Dictionary = g["men"][i]
		var node: Node3D = m["node"]
		if i >= alive:
			if not m["lying"]:
				m["lying"] = true
			node.position = Vector3(m["x"], land.height_at(m["x"], m["y"]), m["y"])
			continue
		var tp: Vector2 = slots[i]; var dx: float = tp.x - m["x"]; var dy: float = tp.y - m["y"]; var dd := sqrt(dx * dx + dy * dy)
		var gain := 6.0 if roman else 3.4 + hash2(i, 15) * 2.4
		var top := (9.0 if routed else 6.5) * float(m["pace"])
		var sp: float = dd if dd > 12.0 else minf(dd, top * dt + dd * minf(1.0, dt * gain))
		if dd > 1e-3:
			m["x"] += dx / dd * sp; m["y"] += dy / dd * sp
		if dt > 0.0: m["v"] += (sp / dt - m["v"]) * minf(1.0, dt * 6.0)
		var want: float = g["face"]
		if m["v"] > 0.45 and dd > 0.15: want = atan2(dy, dx)
		if foe != null and m["v"] < 1.2:
			var best := 1e9
			for fm in foe["men"]:
				if not fm["node"].visible: continue
				var ddx: float = fm["x"] - m["x"]; var ddy: float = fm["y"] - m["y"]; var dl := ddx * ddx + ddy * ddy
				if dl < best: best = dl; want = atan2(ddy, ddx)
		m["yaw"] += _ang(want, m["yaw"]) * minf(1.0, dt * 8.0) if dt > 0.0 else _ang(want, m["yaw"])
		var gh := land.height_at(m["x"], m["y"])
		m["h"] = gh if (is_nan(m["h"]) or dt == 0.0) else m["h"] + (gh - m["h"]) * minf(1.0, dt * 16.0)
		node.position = Vector3(m["x"], m["h"], m["y"]); node.rotation.y = PI / 2.0 - m["yaw"]
		# clip choice, as clipOf() in view-vau.js
		var clip := ""; var rate := 1.0
		if routed: clip = "Sprint"
		elif engaged:
			clip = ("Sword_Regular_B" if (i & 1) else "Sword_Regular_A") if roman else ("Sword_Attack" if i % 3 == 0 else ("Sword_Regular_B" if (i & 1) else "Sword_Regular_A"))
			rate = 0.9 + float(m["phase"]) * 0.2
		else:
			m["gait"] = _gait(m, order == 2)
			if m["gait"] != "idle":
				var lus_hidden: bool = (not roman) and hidden
				clip = "Crouch_Fwd" if lus_hidden else ("Walk" if m["gait"] == "walk" else ("Jog_Fwd" if m["gait"] == "jog" else "Sprint"))
				rate = clampf(float(m["v"]) / float(NATURAL[clip]), 0.5, 1.5) * float(m["pace"])
			else:
				clip = ("Crouch_Idle" if hidden else "Idle") if not roman else ("Sword_Idle" if (flags & 8) else "Idle")
		var ap: AnimationPlayer = m["ap"]
		if m["clip"] != clip:
			m["clip"] = clip; ap.play(clip, 0.25); ap.seek(float(m["phase"]) * (0.12 if roman else 1.7), true)
		ap.speed_scale = rate
		# animation level of detail: far-away men are frozen
		var far := cam_pos.distance_to(node.position) > 170.0
		ap.active = not far or dt == 0.0


# ───────────── presentation: unobtrusive group markers ─────────────
var markers := {}
func _marker(g: Dictionary) -> Node3D:
	if markers.has(g["id"]): return markers[g["id"]]
	var n := Node3D.new(); n.name = "Marker_" + String(g["id"])
	var col := Color("#efe0b0") if g["side"] == "lusitanos" else Color("#d8483c")
	var mat := StandardMaterial3D.new(); mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.albedo_color = col; mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var pole := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 0.025; cm.bottom_radius = 0.025; cm.height = 3.0; pole.mesh = cm; pole.position.y = 1.5; pole.material_override = mat; n.add_child(pole)
	var flag := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = Vector2(1.1, 0.6); flag.mesh = q; flag.position = Vector3(0.55, 2.7, 0); flag.material_override = mat; n.add_child(flag)
	var ring := MeshInstance3D.new(); ring.mesh = _annulus(0.97, 1.0, 64); ring.name = "SelRing"
	var rm := StandardMaterial3D.new(); rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; rm.albedo_color = Color(1.0, 0.81, 0.29, 0.85); rm.cull_mode = BaseMaterial3D.CULL_DISABLED
	ring.material_override = rm; n.add_child(ring)
	for c in n.get_children(): (c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n); markers[g["id"]] = n
	return n

func _update_marker(g: Dictionary, show: bool, x: float, y: float, n_alive: int) -> void:
	var mk := _marker(g)
	mk.visible = show
	if not show: return
	var h := land.height_at(x, y)
	var far := clampf((cam_dist - 40.0) / 60.0, 0.0, 1.0)          # banners only appear when zoomed out; up close you see the men
	var sc := clampf(cam_dist * 0.011, 0.7, 2.6)
	mk.position = Vector3(x, h, y); mk.scale = Vector3.ONE * sc
	for c in mk.get_children():
		if c.name == "SelRing": continue
		(c as Node3D).visible = far > 0.02
	var ring: MeshInstance3D = mk.get_node("SelRing")
	ring.visible = String(g["id"]) == selected or selected_ids.has(g["id"])
	if ring.visible:
		var r := (1.6 * sqrt(maxf(1.0, float(n_alive))) / 2.0 * 1.15 + 0.9) / sc
		ring.scale = Vector3(r, 1, r); ring.position.y = 0.12 / sc
