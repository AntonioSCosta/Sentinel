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
var cam: Camera3D                 # presentation: for screen-space label decluttering
## Level of detail (set by Quality): animation update rate by camera distance (every frame / every 3rd / every 6th /
## frozen) and the distance up to which soldiers cast shadows.
var lod := {"anim_full_m": 60.0, "anim_mid_m": 130.0, "anim_far_m": 220.0, "troop_shadow_m": 70.0}
var _lod_frame := 0
var _n_vis := 0
var _n_anim := 0
var _n_shadow := 0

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
	for loop in ["Idle", "Sword_Idle", "Idle_Shield", "Walk", "Jog_Fwd", "Sprint", "Crouch_Idle", "Crouch_Fwd"]:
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
		ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL   # advanced by _animate() with distance LOD
		root.scale = Vector3.ONE * FIG
		root.visible = false
		if variant == "presentation": (root.get_node("Skel/Body") as MeshInstance3D).material_override = _side_mat(g["side"], false)
		men.append({"node": root, "ap": ap, "x": 0.0, "y": 0.0, "yaw": 0.0, "v": 0.0, "h": NAN, "gait": "idle", "phase": hash2(i, 9), "pace": (0.9 + hash2(i, 13) * 0.2) if g["side"] == "lusitanos" else 1.0, "clip": "", "alive": true, "lying": false, "acc": 0.0, "body": root.get_node("Skel/Body"), "shadow": true, "dead_t": 0.0, "act": "", "act_t": 0.0, "front": false})
		stats["men"] += 1
	var gd := {"id": g["id"], "side": g["side"], "role": g["role"], "men": men, "x": 0.0, "y": 0.0, "facing": 0.0, "face": 0.0, "vel": 0.0, "march": false, "alive": men.size(), "shown": false, "init": false, "corpses": [], "sel": false, "name": g.get("name", g["id"]), "men0": men.size()}
	groups.append(gd); by_id[g["id"]] = gd

## A new battle (restart): every man stands again, nothing is shown until the simulator reveals it.
func reset() -> void:
	for g in groups:
		g["init"] = false; g["shown"] = false; g["alive"] = (g["men"] as Array).size(); g["sel"] = false
		for m in g["men"]:
			m["alive"] = true; m["lying"] = false; m["clip"] = ""; m["dead_t"] = 0.0; m["act"] = ""; m["act_t"] = 0.0; (m["node"] as Node3D).visible = false
			(m["body"] as MeshInstance3D).material_override = _side_mat(g["side"], false) if variant == "presentation" else _troop_material()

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

const SIDE_COLOR := {"lusitanos": Color("#f2dc9a"), "romanos": Color("#e0503e")}
var _side_mats := {}
## Presentation: one shader material per side and selection state (rim colour, see shaders/troop.gdshader).
func _side_mat(side: String, sel: bool) -> ShaderMaterial:
	var k := "%s/%s" % [side, sel]
	if not _side_mats.has(k):
		var m := ShaderMaterial.new(); m.shader = load("res://shaders/troop.gdshader")
		m.set_shader_parameter("side_color", SIDE_COLOR.get(side, Color.WHITE)); m.set_shader_parameter("sel", 1.0 if sel else 0.0)
		_side_mats[k] = m
	return _side_mats[k]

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
	Perf.begin("troops")
	_lod_frame += 1; _n_vis = 0; _n_anim = 0; _n_shadow = 0
	_apply_states(states, dt)
	if variant == "presentation": _update_feet(); _declutter_labels()
	Perf.count("men_visible", _n_vis); Perf.count("men_animated", _n_anim); Perf.count("troop_shadows", _n_shadow)
	Perf.end("troops")

func _apply_states(states: Dictionary, dt: float) -> void:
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
		var is_sel: bool = String(g["id"]) == selected or selected_ids.has(g["id"])
		if variant == "presentation" and is_sel != g["sel"]:
			g["sel"] = is_sel
			for m in g["men"]: (m["body"] as MeshInstance3D).material_override = _side_mat(g["side"], is_sel)
		g["hidden"] = (flags & 1) != 0; g["engaged"] = (flags & 2) != 0
		g["march"] = g["vel"] > (0.3 if g["march"] else 0.7)
		var alive_n := mini(men_n, (g["men"] as Array).size())
		if alive_n < int(g["alive"]):   # casualties
			var foe_c = _nearest_enemy(g, groups) if variant == "presentation" else null
			for k in range(int(g["alive"]) - 1, alive_n - 1, -1):
				if foe_c != null:   # presentation: the man closest to the enemy falls; the man of the last slot steps up into the gap
					var j := _closest_to(g["men"], k + 1, Vector2(foe_c["x"], foe_c["y"]))
					var tmp: Dictionary = g["men"][j]; g["men"][j] = g["men"][k]; g["men"][k] = tmp
				var m: Dictionary = g["men"][k]; m["alive"] = false; m["clip"] = "Death01"; m["dead_t"] = 0.0; (m["ap"] as AnimationPlayer).play("Death01", 0.12)
			if foe_c != null and alive_n > 0:   # a neighbour of the fallen flinches
				var near: Dictionary = g["men"][_closest_to(g["men"], alive_n, Vector2(foe_c["x"], foe_c["y"]))]
				near["act"] = "Hit_Chest" if hash2(alive_n, 31) < 0.5 else "Hit_Head"; near["act_t"] = 0.45
		g["alive"] = alive_n
		for m in g["men"]:
			(m["node"] as Node3D).visible = visible_g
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

static func _closest_to(men: Array, n: int, p: Vector2) -> int:
	var best := 0; var bd := 1e18
	for j in n:
		var dd := Vector2(men[j]["x"], men[j]["y"]).distance_squared_to(p)
		if dd < bd: bd = dd; best = j
	return best

## Presentation melee (view only; the simulation decides who fights and who dies). Each side keeps its identity at the
## contact line: Romans hold a close-order block (1.25 m files) whose front rank stops at the line; Lusitanians spread
## into a loose, staggered line (1.75 m) that presses and pulls back. Front ranks stand ~1.3 m apart (sword distance),
## rear ranks wait behind. Men never stand closer than 1 m to an enemy man.
func _melee_slots(slots: Array, g: Dictionary, foe: Dictionary) -> Array:
	var out := []
	var clk := Time.get_ticks_msec() / 1000.0
	var to := Vector2(foe["x"] - g["x"], foe["y"] - g["y"]); var dist := to.length(); var dir := to / maxf(dist, 0.01); var side := Vector2(-dir.y, dir.x)
	var n := slots.size()
	var roman: bool = g["side"] == "romanos"
	var files := mini(n, ceili(sqrt(n * 2.0)) + 1) if roman else mini(n, maxi(3, ceili(n * 0.7)))
	var gap := 1.25 if roman else 1.75
	var back := 1.35 if roman else 1.6
	var contact := maxf(0.0, dist * 0.5 - 0.65)                     # this side's front rank, measured from the group centre
	var men: Array = g["men"]
	for i in n:
		var row := i / files; var file := i % files
		var in_row := mini(files, n - row * files)
		var lat := (file - (in_row - 1) / 2.0) * gap
		var depth := -row * back
		if not roman:
			lat += (0.5 * gap if row % 2 == 1 else 0.0) + (hash2(i, 21) - 0.5) * 0.6
			depth += (hash2(i, 22) - 0.5) * 0.5 + (sin(clk * 1.7 + hash2(i, 23) * 6.28) * 0.35 if row == 0 else 0.0)   # press and pull back
		var p := Vector2(g["x"], g["y"]) + dir * (contact + depth) + side * lat
		for fm in foe["men"]:
			if not fm["node"].visible or not fm["alive"]: continue
			var dv := p - Vector2(fm["x"], fm["y"]); var dl := dv.length()
			if dl < 1.0 and dl > 1e-3: p += dv / dl * (1.0 - dl)
		men[i]["front"] = row == 0
		out.append(p)
	return out

## Melee clip of one man: front-rank men alternate attacks, parries and guard (short actions with their own timer);
## rear ranks wait in guard. Hit reactions (set on casualties) play once.
func _melee_clip(m: Dictionary, i: int, roman: bool, dt: float) -> String:
	m["act_t"] = float(m["act_t"]) - dt
	if m["act_t"] > 0.0 and m["act"] != "": return m["act"]
	if not m["front"]:
		m["act"] = ""; return "Idle_Shield" if roman else "Sword_Idle"
	var r := hash2(i * 7.0 + floorf(Time.get_ticks_msec() / 700.0), 41)
	var pick: String
	if roman: pick = "Sword_Regular_A" if r < 0.3 else ("Sword_Regular_B" if r < 0.5 else ("Sword_Block" if r < 0.75 else "Idle_Shield"))
	else: pick = "Sword_Attack" if r < 0.3 else ("Sword_Regular_A" if r < 0.55 else ("Sword_Regular_B" if r < 0.7 else ("Sword_Block" if r < 0.82 else "Sword_Idle")))
	var len := lib.get_animation(pick).length if lib.has_animation(pick) else 0.6
	m["act"] = pick; m["act_t"] = clampf(len, 0.5, 1.6) * (0.9 + float(m["phase"]) * 0.25)
	return pick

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
			m["dead_t"] += dt
			if m["dead_t"] < 3.0: _animate(m, i, dt)   # play the fall, then the body stays still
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
		elif engaged and foe != null and variant == "presentation" and m["v"] < 1.6:
			clip = _melee_clip(m, i, roman, dt)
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
			var prev: String = m["clip"]
			m["clip"] = clip
			if NATURAL.has(prev) and NATURAL.has(clip) and variant == "presentation":
				# gait change: keep the stride phase (same foot forward) and blend longer, so walk <-> run does not pop
				var u := ap.current_animation_position / maxf(ap.current_animation_length, 0.01)
				ap.play(clip, 0.35); ap.seek(u * lib.get_animation(clip).length, true)
			elif clip in ["Sword_Regular_A", "Sword_Regular_B", "Sword_Attack", "Sword_Block", "Hit_Chest", "Hit_Head"] and variant == "presentation":
				ap.play(clip, 0.12)   # actions start from their beginning
			else:
				ap.play(clip, 0.25); ap.seek(float(m["phase"]) * (0.12 if roman else 1.7), true)
		ap.speed_scale = rate
		_animate(m, i, dt)

## Animation and shadow level of detail by camera distance. Near men are posed every frame, mid-distance men every 3rd
## frame and far men every 6th (with the accumulated time, so they keep their pace); beyond the far distance they freeze.
func _animate(m: Dictionary, i: int, dt: float) -> void:
	var node: Node3D = m["node"]; var ap: AnimationPlayer = m["ap"]
	var dc := cam_pos.distance_to(node.position)
	_n_vis += 1
	var every := 1 if dc < float(lod["anim_full_m"]) else (3 if dc < float(lod["anim_mid_m"]) else (6 if dc < float(lod["anim_far_m"]) else 0))
	m["acc"] += dt
	if dt == 0.0 or (every > 0 and (_lod_frame + i) % every == 0):
		ap.advance(m["acc"]); m["acc"] = 0.0; _n_anim += 1
	var sh := dc < float(lod["troop_shadow_m"])
	if sh != m["shadow"]:
		m["shadow"] = sh; (m["body"] as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if sh: _n_shadow += 1


## Compiles every troop shader variant up front (side x selection, skinned, with shadows) by showing one man per variant
## for a few frames at `at`, so the first Roman sighting does not stall on a shader compile.
func prewarm(at: Vector3) -> void:
	if variant != "presentation": return
	var outfit: String = (d.m["variants"] as Dictionary).keys()[0]
	var tmp := []
	var k := 0
	for side in SIDE_COLOR:
		for sel in [false, true]:
			var root := _make_man("prewarm_%d" % k, outfit, 0); add_child(root)
			(root.get_node("Skel/Body") as MeshInstance3D).material_override = _side_mat(side, sel)
			root.position = at + Vector3(k * 0.8, 0, 0); root.scale = Vector3.ONE * 0.01; tmp.append(root); k += 1
	_update_feet()
	for i in 4: await get_tree().process_frame
	for r in tmp: r.queue_free()

# ───────────── presentation: tactical readability ─────────────
## Small side-coloured footprints under every standing man, fading in with camera distance (from ~45 m): at tactical zoom
## each band reads as a coloured patch with its real shape and frontage, instead of a large ring around it.
var feet: MultiMeshInstance3D
func _update_feet() -> void:
	if feet == null:
		var q := QuadMesh.new(); q.size = Vector2(1, 1); q.orientation = PlaneMesh.FACE_Y
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.mesh = q; mm.instance_count = 160
		var sh := Shader.new(); sh.code = "shader_type spatial; render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled; void fragment(){ float r = length(UV - 0.5) * 2.0; float a = 1.0 - smoothstep(0.55, 1.0, r); ALBEDO = COLOR.rgb; ALPHA = a * COLOR.a; }"
		var mat := ShaderMaterial.new(); mat.shader = sh
		feet = MultiMeshInstance3D.new(); feet.multimesh = mm; feet.material_override = mat; feet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; feet.name = "Footprints"
		feet.custom_aabb = AABB(Vector3(-100, -50, -100), Vector3(500, 200, 500)); add_child(feet)
	var k := clampf((cam_dist - 45.0) / 55.0, 0.0, 1.0)
	var mm := feet.multimesh
	var r := 0.55 + cam_dist * 0.0045
	var n := 0
	for g in groups:
		if not g["shown"]: continue
		var c: Color = SIDE_COLOR[g["side"]]
		var a := k
		if g["sel"]: c = Color("#ffd257"); a = maxf(k, 0.75)   # the selection: a small gold footprint under each man, at any distance
		if a <= 0.01: continue
		c.a = a * (0.5 if g.get("hidden", false) else 0.85)
		for m in g["men"]:
			if not m["alive"] or n >= mm.instance_count: continue
			var nd: Node3D = m["node"]
			mm.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3(r, 1, r)), nd.position + Vector3(0, 0.12, 0))); mm.set_instance_color(n, c); n += 1
	mm.visible_instance_count = n

# ───────────── presentation: unobtrusive group markers ─────────────
var markers := {}
static var label_font: Font
func _marker(g: Dictionary) -> Node3D:
	if markers.has(g["id"]): return markers[g["id"]]
	var n := Node3D.new(); n.name = "Marker_" + String(g["id"])
	var lab := Label3D.new(); lab.name = "Label"; lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED; lab.fixed_size = true; lab.pixel_size = 0.00045
	lab.no_depth_test = true; lab.font_size = 32; lab.outline_size = 14; lab.outline_modulate = Color(0.08, 0.06, 0.04, 0.9); lab.position.y = 3.0
	if label_font == null and ResourceLoader.exists("res://assets/fonts/cinzel-latin-700-normal.woff2"): label_font = load("res://assets/fonts/cinzel-latin-700-normal.woff2")
	if label_font != null: lab.font = label_font
	lab.render_priority = 2; n.add_child(lab)
	var ring := MeshInstance3D.new(); ring.mesh = _annulus(0.97, 1.0, 64); ring.name = "SelRing"
	var rm := StandardMaterial3D.new(); rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; rm.albedo_color = Color(1.0, 0.81, 0.29, 0.85); rm.cull_mode = BaseMaterial3D.CULL_DISABLED
	ring.material_override = rm; ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; n.add_child(ring)
	add_child(n); markers[g["id"]] = n
	return n

## Group label (name + one pip per man, hollow pips for the fallen), shown from tactical distance; the thin ring only
## marks the selection, close up.
func _update_marker(g: Dictionary, show: bool, x: float, y: float, n_alive: int) -> void:
	var mk := _marker(g)
	mk.visible = show
	if not show: return
	var h := land.height_at(x, y)
	mk.position = Vector3(x, h, y)
	var lab: Label3D = mk.get_node("Label")
	var a := clampf((cam_dist - 38.0) / 30.0, 0.0, 1.0)
	lab.visible = a > 0.01
	if lab.visible:
		var txt := "%s  %s%s" % [String(g["name"]).to_upper(), "●".repeat(n_alive), "○".repeat(maxi(0, int(g["men0"]) - n_alive))]
		if lab.text != txt: lab.text = txt
		var col: Color = Color("#ffe08a") if g["sel"] else (Color("#f4ecd8") if g["side"] == "lusitanos" else Color("#ffb4a6"))
		col.a = a * (0.65 if g.get("hidden", false) else 1.0)
		lab.modulate = col
		lab.outline_modulate = Color(0.42, 0.06, 0.03, 0.95 * a) if g.get("engaged", false) else Color(0.07, 0.05, 0.03, 0.9 * a)
	mk.get_node("SelRing").visible = false   # no rings: selection = gold footprints + gold label + card

## Labels never pile up: in priority order (selected, own, engaged), each label that would overlap one already placed on
## screen is lifted one line; after three lines it is hidden (its band is still marked by its footprints).
func _declutter_labels() -> void:
	if cam == null: return
	var placed: Array[Rect2] = []
	var order := groups.filter(func(g): return markers.has(g["id"]) and (markers[g["id"]] as Node3D).visible and (markers[g["id"]].get_node("Label") as Label3D).visible)
	order.sort_custom(func(a, b): return _label_rank(a) > _label_rank(b))
	var line_px := 32.0 * 0.00045 / (2.0 * tan(deg_to_rad(cam.fov) * 0.5)) * get_viewport().get_visible_rect().size.y * 1.15
	for g in order:
		var lab: Label3D = markers[g["id"]].get_node("Label")
		var wp: Vector3 = (markers[g["id"]] as Node3D).global_position + Vector3(0, lab.position.y, 0)
		if cam.is_position_behind(wp): continue
		var sp := cam.unproject_position(wp)
		var w := lab.text.length() * line_px * 0.62
		var lift := 0; var r := Rect2(sp.x - w / 2.0, sp.y - line_px / 2.0, w, line_px)
		while lift < 3 and placed.any(func(o): return o.intersects(r)):
			lift += 1; r.position.y -= line_px
		lab.visible = lift < 3
		lab.offset = Vector2(0, lift * 32.0 * 1.15)
		if lab.visible: placed.append(r)

static func _label_rank(g: Dictionary) -> int:
	return (4 if g["sel"] else 0) + (2 if g["side"] == "lusitanos" else 0) + (1 if g.get("engaged", false) else 0)
