extends "res://scripts/vau.gd"
## Interactive O Vau: Godot is ONLY the presentation. The JavaScript simulator (bridge/server.mjs, child process) is
## authoritative for movement, combat, damage, visibility and the clock. Godot sends commands, receives snapshots of what
## the band may see, interpolates them for display and shows the result. Look: the presentation variant.
##
## Mouse: left click = select band (Shift adds/removes), left drag = box select, right click = move (hidden bands sneak) or
## attack a visible Roman, right drag = grab and pan the ground, middle drag = rotate/tilt, wheel = zoom to cursor.
## Keys: Enter = start, Space = ambush signal, H = hold, R = retreat (leave the field), P = pause, 1/2/3 = speed x1/x2/x4,
## Tab = next band, Ctrl+A = all bands, Esc = clear selection, Home = overview, WASD = pan, F5 = restart, F1 = help.
## F2 = cycle graphics quality (low/medium/high), F3 = performance overlay.
## CLI (after --): seed=N q=low|medium|high perf=1 perflog=file.csv perfrun=DIR autotest=1 demo=DIR node=... server=... sim_root=...

const DT_SIM := 0.1
const EVENT_EN := {"sinal": "Signal!", "corneta": "Roman horn", "carga": "Charge", "salva": "Missile volley", "baixas": "Casualties",
	"quebrou": "A group broke", "revelado": "Band revealed", "descoberto": "Band discovered", "avistado": "Band sighted", "flanco": "Flank attack",
	"apoio": "Romans support", "persegue": "Pursuit", "foge": "Fleeing", "exposto": "Band exposed", "saiu": "Left the field"}

var bridge: BridgeClient
var rt := {}
var seed_value := 1
var phase := "connecting"          # connecting | ready | running | over | error
var snaps: Array = []              # last snapshots, oldest first
var render_tick := 0.0
var sim_speed := 1.0
var sim_paused := true
var names := {}                    # id -> display name (from the game's catalogue, via the bridge)
var sides := {}                    # id -> side
var sel: Array = []
var _box_from = null
var _rdrag = null
var _feed_lines: Array = []
var ui := {}
var result := {}
var acks := {}
var _t_wall := 0.0
var _autotest := {}
var perf: Perf
var quality := "medium"
var _st_cache := {}
var _st_frame := -1
var _snap_step := 1.0               # ticks between consecutive snapshots (EMA): the interpolation delay follows it
var _pause_hold_ms := 0             # local pause prediction: ignore in-flight snapshots' paused flag until then
var marks: Array = []               # order feedback: {id, group, kind, to, target, state, t0, t_ack}
var _marks_mesh: ImmediateMesh
var _mv := PackedVector3Array()
var _mc := PackedColorArray()
var _effect_ms: Array[float] = []   # command -> first snapshot showing the order, ms

func _ready() -> void:
	args = parse_args()
	if args.has("bench") or args.has("shots") or args.has("replay"):   # the replay viewer / benchmark lives in main.tscn
		get_tree().change_scene_to_file.call_deferred("res://scenes/main.tscn"); return
	variant = args.get("variant", "presentation")
	seed_value = int(args.get("seed", "1"))
	data = VauData.new()
	_build_environment()
	land = Landscape.new(data); land.variant = variant; add_child(land); land.build()
	_build_roundhouse()
	troops = TroopsLayer.new(data, land); troops.variant = variant; add_child(troops); troops.build_assets()
	rig = CameraRig.new(Callable(land, "height_at"), float(data.m["terrain"]["w"]), float(data.m["terrain"]["h"]))
	cam = Camera3D.new(); cam.fov = CameraRig.FOV; cam.near = 0.3; cam.far = 1600.0; cam.current = true; add_child(cam)
	rig.focus(float(data.m["def"]["ford"][0]) - 26.0, float(data.m["def"]["ford"][1]) - 10.0, 118.0); rig.yaw = 0.4; rig.pitch = 0.82
	_build_ui()
	bridge = BridgeClient.new(); add_child(bridge)
	perf = Perf.new(); add_child(perf); perf.bridge = bridge; perf.extra = _perf_extra
	if args.has("perf"): perf.toggle()
	if args.has("perflog"): perf.open_log(args["perflog"])
	_set_quality(Quality.normalize(args.get("q", "medium")))
	_apply_ablation(String(args.get("abl", "")))
	bridge.message.connect(_on_message); bridge.failed.connect(_on_failed)
	_connect()
	if args.has("autotest"): _run_autotest()
	elif args.has("perfrun"): _run_perf()
	elif args.has("demo"): _run_demo()

func _set_quality(q: String) -> void:
	quality = q
	Quality.apply(q, get_viewport(), sun, env, land, troops)

func _perf_extra() -> Dictionary:
	var lag := 0.0
	if not snaps.is_empty(): lag = (float(_latest()["tick"]) - render_tick) * DT_SIM / maxf(sim_speed, 0.01) * 1000.0
	return {"quality": quality, "render_delay_ms": lag, "cmd_effect_ms": Perf._mean(_effect_ms), "cmd_effect_max_ms": Perf._pct(_effect_ms, 1.0)}

func _connect() -> void:
	phase = "connecting"; snaps.clear(); result = {}; _feed_lines.clear(); sel.clear(); marks.clear(); acks.clear()
	if troops != null: troops.reset()   # the previous battle's dead must not stay dead
	ui["result"].visible = false; ui["error"].visible = false
	rt = BridgeClient.resolve_runtime(args)
	bridge.start(rt)

# ───────────────────────── bridge messages ─────────────────────────
func _on_message(m: Dictionary) -> void:
	match m["type"]:
		"hello":
			bridge.send({"type": "start", "seed": seed_value, "paused": true, "speed": 1})
		"started":
			phase = "ready"
			var c := rig.target(); troops.prewarm(c)   # compile troop shaders now, not at the first Roman sighting
			_prewarm_marks(c)
		"snapshot":
			for r in m.get("roster", []):
				names[r["id"]] = r.get("name", r["id"]); sides[r["id"]] = r["side"]
				troops.add_group(r)
			if Time.get_ticks_msec() > _pause_hold_ms: sim_paused = m["paused"]
			sim_speed = float(m["speed"])
			if not snaps.is_empty(): _snap_step = lerpf(_snap_step, clampf(float(m["tick"]) - float(_latest()["tick"]), 1.0, 40.0), 0.2)
			snaps.append(m); _st_frame = -1
			_check_effects(m)
			if snaps.size() > 6: snaps.pop_front()
			if render_tick < float(m["tick"]) - 3.0 or snaps.size() == 1: render_tick = maxf(float(m["tick"]) - 1.0, 0.0)
			for e in m.get("events", []): _feed_event(e)
		"result":
			result = m; phase = "over"; _show_result()
		"ack":
			acks[int(m["id"])] = m
			for mk in marks:
				if mk["id"] == int(m["id"]): mk["state"] = "ok" if m["ok"] else "refused"; mk["t_ack"] = Time.get_ticks_msec()
			if not m["ok"]: _feed("[color=#e8a07a]Order refused: %s[/color]" % str(m.get("reason")))
		"error":
			_feed("[color=#e8a07a]Simulation: %s[/color]" % str(m.get("message")))

func _on_failed(reason: String) -> void:
	phase = "error"
	ui["error_title"].text = "THE SIMULATION STOPPED"
	ui["error_text"].text = "%s\n\nPress F5 to restart it." % reason
	ui["error"].visible = true

func _latest() -> Dictionary:
	return snaps[-1] if snaps.size() > 0 else {}

## Interpolated authoritative states at render_tick: id -> [x, y, facing, men, state, flags, order].
func _states() -> Dictionary:
	var f := Engine.get_process_frames()
	if f != _st_frame:   # computed once per frame (UI, picking and troops all read it)
		Perf.begin("states"); _st_cache = _compute_states(); _st_frame = f; Perf.end("states")
	return _st_cache

func _compute_states() -> Dictionary:
	var out := {}
	if snaps.is_empty(): return out
	var b: Dictionary = snaps[-1]; var a: Dictionary = b
	for i in range(snaps.size() - 1, -1, -1):
		if float(snaps[i]["tick"]) <= render_tick: a = snaps[i]; break
	for i in range(snaps.size()):
		if float(snaps[i]["tick"]) >= render_tick: b = snaps[i]; break
	var span := float(b["tick"]) - float(a["tick"])
	var u := 0.0 if span <= 0.0 else clampf((render_tick - float(a["tick"])) / span, 0.0, 1.0)
	var prev := {}
	for g in a["groups"]: prev[g[0]] = g
	for g in b["groups"]:   # visibility follows the newer snapshot: a group the band lost is hidden at once
		var p = prev.get(g[0], g)
		out[g[0]] = [lerpf(p[1], g[1], u), lerpf(p[2], g[2], u), lerp_angle(p[3], g[3], u), int(g[4]), String(g[5]), int(g[6]), int(g[7])]
	return out

# ───────────────────────── frame ─────────────────────────
func _process(dt: float) -> void:
	_t_wall += dt
	rig.update(dt, _keys_move)
	if not snaps.is_empty():
		var latest := float(_latest()["tick"])
		# smooth presentation clock: advance at the simulation rate and steer gently towards one snapshot interval behind
		# the newest snapshot (needed to interpolate, never extrapolate); hard reset only if far off
		if not sim_paused and phase == "running": render_tick += dt / DT_SIM * sim_speed
		var target := latest - (_snap_step * 1.1 if not sim_paused else 0.0)
		var err := target - render_tick
		if absf(err) > maxf(4.0, _snap_step * 3.0): render_tick = target
		else: render_tick += err * minf(1.0, dt * 2.5)
		render_tick = minf(render_tick, latest)
	troops.cam_dist = rig.dist; troops.cam_pos = rig.position(); troops.cam = cam
	troops.selected_ids = sel
	_st_frame = -1   # render_tick moved: recompute
	troops.apply_states(_states(), dt if not sim_paused else 0.0)
	Perf.begin("camera"); _place_camera(); Perf.end("camera")
	Perf.begin("marks"); _draw_marks(); Perf.end("marks")
	Perf.begin("ui"); _update_ui(); Perf.end("ui")

# ───────────────────────── commands ─────────────────────────
func _order(group: String, cmd: Dictionary) -> int:
	var id := bridge.send({"type": "order", "group": group, "cmd": cmd})
	var kind: String = {"mover": "move", "atacar": "attack", "retirar": "retreat", "manter": "hold"}.get(String(cmd["type"]), "move")
	var to = null
	if cmd.has("path"): to = Vector2(cmd["path"][-1]["x"], cmd["path"][-1]["y"])
	elif cmd.has("x"): to = Vector2(cmd["x"], cmd["y"])
	marks = marks.filter(func(mk): return mk["group"] != group)   # a new order replaces the group's previous mark
	marks.append({"id": id, "group": group, "kind": kind, "to": to, "target": cmd.get("target", ""), "state": "pending", "t0": Time.get_ticks_msec(), "t_ack": 0, "code": {"move": 0, "attack": 3, "retreat": 4, "hold": -1}[kind], "seen": false})
	return id

## Command -> effect latency: the first snapshot whose order field shows the new order (move = march/sneak, attack, retreat).
func _check_effects(m: Dictionary) -> void:
	for mk in marks:
		if mk["seen"] or mk["state"] == "refused": continue
		for g in m["groups"]:
			if g[0] != mk["group"]: continue
			var o := int(g[7])
			if (mk["kind"] == "move" and (o == 1 or o == 2)) or (mk["code"] > 0 and o == mk["code"]) or mk["kind"] == "hold":
				mk["seen"] = true; _effect_ms.append(Time.get_ticks_msec() - int(mk["t0"]))
				if _effect_ms.size() > 50: _effect_ms.pop_front()

## Order feedback drawn on the ground the same frame the order is given: a ribbon from the band to its destination (or
## to the attacked band), dashed and pale while the simulator has not answered, solid gold (move) / red (attack) once
## accepted, a short red cross if refused. Fades out after 2.5 s; follows the bands while it is shown.
func _draw_marks() -> void:
	if _marks_mesh == null:
		_marks_mesh = ImmediateMesh.new()
		var mi := MeshInstance3D.new(); mi.mesh = _marks_mesh; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new(); mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.vertex_color_use_as_albedo = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; mat.no_depth_test = true; mat.cull_mode = BaseMaterial3D.CULL_DISABLED; mat.render_priority = 1
		mi.material_override = mat; add_child(mi)
	_marks_mesh.clear_surfaces()
	var now := Time.get_ticks_msec(); var st := _states()
	marks = marks.filter(func(mk): return now - int(mk["t0"]) < 3200)
	if marks.is_empty(): return
	var w := 0.16 + rig.dist * 0.0035
	_mv.clear(); _mc.clear()
	for mk in marks:
		if not st.has(mk["group"]): continue
		var from := Vector2(st[mk["group"]][0], st[mk["group"]][1])
		var to = mk["to"]
		if mk["kind"] == "attack" and st.has(mk["target"]): to = Vector2(st[mk["target"]][0], st[mk["target"]][1])
		if to == null: continue
		var age := (now - int(mk["t_ack"] if mk["t_ack"] > 0 else mk["t0"])) / 1000.0
		var col: Color
		match mk["state"]:
			"pending": col = Color(0.95, 0.9, 0.75, 0.55)
			"refused": col = Color(0.9, 0.2, 0.15, clampf(1.0 - age, 0.0, 1.0))
			_: col = (Color(0.9, 0.25, 0.18) if mk["kind"] == "attack" else Color(1.0, 0.82, 0.3)); col.a = 0.9 * clampf(1.0 - (age - 1.2) / 1.3, 0.0, 1.0)
		if col.a <= 0.01: continue
		var dashed: bool = mk["state"] == "pending"
		_ribbon(from, to, w, col, dashed)
		_cross(to, w * 4.0, w, col, mk["state"] == "refused")
	if _mv.is_empty(): return   # an ImmediateMesh surface needs at least one vertex
	_marks_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in _mv.size():
		_marks_mesh.surface_set_color(_mc[i]); _marks_mesh.surface_add_vertex(_mv[i])
	_marks_mesh.surface_end()

## Draws one order-mark triangle and one ping at `c` while the field loads, so their materials are compiled before the
## first order (a cold driver cache otherwise stalls that frame).
func _prewarm_marks(c: Vector3) -> void:
	_draw_marks()
	_marks_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in [c, c + Vector3(0.01, 0, 0), c + Vector3(0, 0, 0.01)]: _marks_mesh.surface_set_color(Color(1, 1, 1, 0.01)); _marks_mesh.surface_add_vertex(v)
	_marks_mesh.surface_end()
	_ping(Vector2(c.x, c.z))

func _ribbon(a: Vector2, b: Vector2, w: float, col: Color, dashed: bool) -> void:
	var len := a.distance_to(b)
	if len < 0.5: return
	var dir := (b - a) / len; var side := Vector2(-dir.y, dir.x) * w
	var step := 2.0; var n := ceili(len / step)
	for i in n:
		if dashed and i % 2 == 1: continue
		var p0 := a + dir * (i * step); var p1 := a + dir * minf((i + 1) * step, len)
		var c0 := col; c0.a *= clampf(i * step / 6.0, 0.15, 1.0)   # fades in from the band so it never hides the men
		_quad(p0 - side, p0 + side, p1 + side, p1 - side, c0)

func _cross(p: Vector2, r: float, w: float, col: Color, x_shape: bool) -> void:
	var dirs := [Vector2(1, 1).normalized(), Vector2(1, -1).normalized()] if x_shape else [Vector2(1, 0), Vector2(0, 1)]
	for d in dirs:
		var sd := Vector2(-d.y, d.x) * w
		_quad(p - d * r - sd, p - d * r + sd, p + d * r + sd, p + d * r - sd, col)

func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color) -> void:
	for q in [a, b, c, a, c, d]:
		_mc.append(col); _mv.append(Vector3(q.x, land.height_at(q.x, q.y) + 0.25, q.y))

func _own_states() -> Dictionary:
	var out := {}
	var st := _states()
	for id in st:
		if sides.get(id) == "lusitanos" and (int(st[id][5]) & 4) == 0 and int(st[id][3]) > 0 and String(st[id][4]) == "ativo": out[id] = st[id]
	return out

func _group_at(p: Vector2, side: String) -> String:
	var best := ""; var bd := 1e9; var st := _states()
	for id in st:
		if sides.get(id) != side or (int(st[id][5]) & 4) != 0 or int(st[id][3]) <= 0: continue
		var d := Vector2(st[id][0], st[id][1]).distance_to(p)
		if d < 1.6 * sqrt(maxf(1.0, float(st[id][3]))) / 2.0 + 3.0 and d < bd: bd = d; best = id
	return best

func _command_move(target: Vector2, retreat_point := false) -> void:
	var own := _own_states(); var ids := sel.filter(func(i): return own.has(i))
	if ids.is_empty(): return
	var c := Vector2.ZERO
	for i in ids: c += Vector2(own[i][0], own[i][1])
	c /= ids.size()
	var far := 0.0
	for i in ids: far = maxf(far, Vector2(own[i][0], own[i][1]).distance_to(c))
	var k := 30.0 / far if far > 30.0 else 1.0   # keep the bands' layout, at most 30 m from the centre
	for i in ids:
		var p := target + (Vector2(own[i][0], own[i][1]) - c) * k
		if retreat_point: _order(i, {"type": "retirar", "x": p.x, "y": p.y})
		else: _order(i, {"type": "mover", "path": [{"x": p.x, "y": p.y}], "pace": "furtivo" if (int(own[i][5]) & 1) != 0 and not bool(_latest().get("signal", false)) else "marcha"})
	_ping(target)

func _command_all(cmd: Dictionary) -> void:
	for i in sel: _order(i, cmd)

func _toggle_pause() -> void:
	if phase == "ready": phase = "running"; bridge.send({"type": "resume"}); sim_paused = false; _pause_hold_ms = Time.get_ticks_msec() + 300; return
	if phase != "running": return
	bridge.send({"type": "resume" if sim_paused else "pause"})
	sim_paused = not sim_paused; _pause_hold_ms = Time.get_ticks_msec() + 300   # shown at once; the simulator confirms

func _set_speed(v: float) -> void:
	bridge.send({"type": "speed", "value": v})

func _input(ev: InputEvent) -> void:
	var vp := get_viewport().get_visible_rect().size
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed: rig.zoom(-120.0, mb.position.x, mb.position.y, vp.x, vp.y)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed: rig.zoom(120.0, mb.position.x, mb.position.y, vp.x, vp.y)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed: _box_from = mb.position
			elif _box_from != null:
				if (mb.position - _box_from).length() > 6.0: _select_box(_box_from, mb.position, mb.shift_pressed)
				else: _click_select(mb.position, mb.shift_pressed)
				_box_from = null; ui["box"].visible = false
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed: _rdrag = {"from": mb.position, "moved": false}; rig.grab_start(mb.position.x, mb.position.y, vp.x, vp.y)
			elif _rdrag != null:
				rig.grab_end()
				if not _rdrag["moved"]: _right_click(mb.position, mb.shift_pressed)
				_rdrag = null
	elif ev is InputEventMouseMotion:
		var mm := ev as InputEventMouseMotion
		if _rdrag != null and (mm.position - _rdrag["from"]).length() > 6.0:
			_rdrag["moved"] = true; rig.grab_move(mm.position.x, mm.position.y, vp.x, vp.y)
		elif mm.button_mask & MOUSE_BUTTON_MASK_MIDDLE: rig.yaw -= mm.relative.x * 0.006; rig.pitch = clampf(rig.pitch + mm.relative.y * 0.004, CameraRig.MIN_PITCH, CameraRig.MAX_PITCH)
		if _box_from != null and (mm.position - _box_from).length() > 6.0:
			var r := Rect2(_box_from, mm.position - _box_from).abs(); ui["box"].position = r.position; ui["box"].size = r.size; ui["box"].visible = true
	elif ev is InputEventKey and (ev as InputEventKey).pressed and not (ev as InputEventKey).echo:
		var k := ev as InputEventKey
		match k.keycode:
			KEY_ENTER, KEY_KP_ENTER:
				if phase == "ready": _toggle_pause()
			KEY_SPACE: bridge.send({"type": "signal"})
			KEY_H: _command_all({"type": "manter"})
			KEY_R: _command_all({"type": "retirar"})
			KEY_P: _toggle_pause()
			KEY_1: _set_speed(1)
			KEY_2: _set_speed(2)
			KEY_3: _set_speed(4)
			KEY_TAB:
				var ids := _own_states().keys(); ids.sort()
				if not ids.is_empty(): sel = [ids[(ids.find(sel[0]) + 1) % ids.size() if not sel.is_empty() and ids.has(sel[0]) else 0]]
			KEY_A:
				if k.ctrl_pressed: sel = _own_states().keys()
			KEY_ESCAPE: sel = []
			KEY_HOME: rig.focus(float(data.m["def"]["ford"][0]) - 26.0, float(data.m["def"]["ford"][1]) - 10.0, 118.0)
			KEY_F5: _connect()
			KEY_F1: ui["help"].visible = not ui["help"].visible
			KEY_F2: _set_quality(Quality.next(quality))
			KEY_F3: perf.toggle()
	_keys_move = Vector2(float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A) and not Input.is_key_pressed(KEY_CTRL)), float(Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_S)))

func _pick(pos: Vector2):
	var vp := get_viewport().get_visible_rect().size
	return rig.pick(pos.x, pos.y, vp.x, vp.y)

func _click_select(pos: Vector2, add: bool) -> void:
	var p = _pick(pos)
	if p == null: return
	var id := _group_at(p, "lusitanos")
	if id == "":
		if not add: sel = []
	elif add:
		_toggle_sel(id)
	else:
		sel = [id]

func _toggle_sel(id: String) -> void:
	if sel.has(id): sel.erase(id)
	else: sel.append(id)

func _card_pressed(b: Button) -> void:
	var id: String = b.get_meta("id")
	if Input.is_key_pressed(KEY_SHIFT): _toggle_sel(id)
	else: sel = [id]

func _select_box(a: Vector2, b: Vector2, add: bool) -> void:
	var r := Rect2(a, b - a).abs(); var picked := []
	var own := _own_states()
	for id in own:
		var w := Vector3(own[id][0], land.height_at(own[id][0], own[id][1]) + 1.0, own[id][1])
		if not cam.is_position_behind(w) and r.has_point(cam.unproject_position(w)): picked.append(id)
	if add:
		for i in picked:
			if not sel.has(i): sel.append(i)
	else:
		sel = picked

func _right_click(pos: Vector2, shift: bool) -> void:
	var p = _pick(pos)
	if p == null or sel.is_empty(): return
	var foe := _group_at(p, "romanos")
	if foe != "": _command_all({"type": "atacar", "target": foe}); _ping(p); return
	_command_move(p, shift)

# ───────────────────────── UI ─────────────────────────
const UI_INK := Color("#efe6cf")
const UI_DIM := Color("#b9ab8a")
const UI_GOLD := Color("#e8c46a")

static func _box(bg: Color, border: Color, bw := 1, radius := 3) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new(); sb.bg_color = bg; sb.border_color = border; sb.set_border_width_all(bw); sb.set_corner_radius_all(radius)
	sb.content_margin_left = 10; sb.content_margin_right = 10; sb.content_margin_top = 5; sb.content_margin_bottom = 6
	return sb

func _font(file: String) -> Font:
	var path := "res://assets/fonts/" + file
	return load(path) if ResourceLoader.exists(path) else ThemeDB.fallback_font

## The battle HUD: a thin status strip (top centre), quiet event feed (top right), one card per band (bottom left) and
## centred result/error panels. Typography and colours of the game (Cinzel titles, EB Garamond text); no debug data —
## frame times live in the F3 overlay.
func _build_ui() -> void:
	var layer := CanvasLayer.new(); add_child(layer)
	var theme := Theme.new(); theme.default_font = _font("eb-garamond-latin-400-normal.woff2"); theme.default_font_size = 17
	theme.set_color("font_color", "Label", UI_INK); theme.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.6))
	var root := Control.new(); root.set_anchors_preset(Control.PRESET_FULL_RECT); root.mouse_filter = Control.MOUSE_FILTER_IGNORE; root.theme = theme; layer.add_child(root)
	ui["title_font"] = _font("cinzel-latin-700-normal.woff2"); ui["bold_font"] = _font("eb-garamond-latin-600-normal.woff2")
	var vg := ColorRect.new(); vg.set_anchors_preset(Control.PRESET_FULL_RECT); vg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new(); sh.code = "shader_type canvas_item; void fragment(){ vec2 p = UV - 0.5; float v = smoothstep(0.35, 0.95, length(p * vec2(1.0, 1.15))); COLOR = vec4(0.05, 0.04, 0.02, v * 0.38); }"
	var sm := ShaderMaterial.new(); sm.shader = sh; vg.material = sm; root.add_child(vg)
	# status strip
	var strip := PanelContainer.new(); strip.add_theme_stylebox_override("panel", _box(Color(0.07, 0.06, 0.045, 0.72), Color(0.6, 0.5, 0.3, 0.45)))
	strip.anchor_left = 0.5; strip.anchor_right = 0.5; strip.offset_top = 10; strip.grow_horizontal = Control.GROW_DIRECTION_BOTH; strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 18); strip.add_child(hb)
	var title := Label.new(); title.text = "O VAU"; title.add_theme_font_override("font", ui["title_font"]); title.add_theme_font_size_override("font_size", 16); title.add_theme_color_override("font_color", UI_GOLD); hb.add_child(title)
	for k in ["status", "clock", "signal", "speed"]:
		var l := Label.new(); l.add_theme_font_size_override("font_size", 16); hb.add_child(l); ui[k] = l
	root.add_child(strip); ui["strip"] = strip
	# band cards
	var cards := HBoxContainer.new(); cards.anchor_top = 1.0; cards.anchor_bottom = 1.0; cards.offset_top = -86; cards.offset_left = 16; cards.add_theme_constant_override("separation", 6); root.add_child(cards); ui["cards"] = cards
	ui["card_box"] = _box(Color(0.07, 0.06, 0.045, 0.74), Color(0.55, 0.46, 0.3, 0.5)); ui["card_box_sel"] = _box(Color(0.14, 0.11, 0.06, 0.86), UI_GOLD, 2)
	ui["card_box_hover"] = _box(Color(0.11, 0.09, 0.06, 0.8), Color(0.75, 0.63, 0.4, 0.7))
	# event feed
	feed = RichTextLabel.new(); feed.bbcode_enabled = true; feed.fit_content = true; feed.scroll_active = false; feed.custom_minimum_size = Vector2(300, 0)
	feed.anchor_left = 1.0; feed.anchor_right = 1.0; feed.offset_left = -318; feed.offset_right = -16; feed.offset_top = 14; feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	feed.add_theme_font_override("normal_font", theme.default_font); feed.add_theme_font_override("bold_font", ui["bold_font"]); feed.add_theme_font_size_override("normal_font_size", 16); feed.add_theme_font_size_override("bold_font_size", 16)
	feed.add_theme_color_override("default_color", UI_INK); feed.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7)); root.add_child(feed)
	var box := ColorRect.new(); box.color = Color(0.96, 0.9, 0.75, 0.12); box.visible = false; box.mouse_filter = Control.MOUSE_FILTER_IGNORE; root.add_child(box); ui["box"] = box
	# controls: a one-line hint; F1 opens the full list
	var hint := Label.new(); hint.text = "F1  controls"; hint.add_theme_font_size_override("font_size", 14); hint.add_theme_color_override("font_color", UI_DIM)
	hint.anchor_left = 1.0; hint.anchor_right = 1.0; hint.anchor_top = 1.0; hint.anchor_bottom = 1.0; hint.offset_left = -120; hint.offset_top = -34; root.add_child(hint)
	var help := PanelContainer.new(); help.add_theme_stylebox_override("panel", _box(Color(0.07, 0.06, 0.045, 0.86), Color(0.6, 0.5, 0.3, 0.5)))
	help.anchor_left = 1.0; help.anchor_right = 1.0; help.anchor_top = 1.0; help.anchor_bottom = 1.0; help.offset_left = -420; help.offset_top = -330; help.offset_right = -16; help.offset_bottom = -44; help.visible = false; help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hl := Label.new(); hl.add_theme_font_size_override("font_size", 15)
	hl.text = "Enter  start the battle\nSpace  ambush signal\nLeft click  select a band  ·  Shift  add  ·  drag  box\nRight click  move (hidden bands sneak) / attack a Roman\nShift + right click  fall back to a point\nH  hold   ·   R  leave the field\nP  pause   ·   1 2 3  speed\nTab  next band   ·   Ctrl+A  all bands\nWheel  zoom   ·   right drag  pan   ·   middle drag  rotate\nF2  graphics quality   ·   F3  performance   ·   F5  restart"
	help.add_child(hl); root.add_child(help); ui["help"] = help
	for k in ["result", "error"]:
		var panel := PanelContainer.new(); panel.anchor_left = 0.5; panel.anchor_right = 0.5; panel.anchor_top = 0.5; panel.anchor_bottom = 0.5
		panel.offset_left = -280; panel.offset_right = 280; panel.offset_top = -150; panel.offset_bottom = 150; panel.visible = false
		var pb := _box(Color(0.08, 0.065, 0.045, 0.9), Color(0.7, 0.58, 0.35, 0.7), 1, 4); pb.set_content_margin_all(22); panel.add_theme_stylebox_override("panel", pb)
		var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 10); panel.add_child(v)
		var t := Label.new(); t.add_theme_font_override("font", ui["title_font"]); t.add_theme_font_size_override("font_size", 24); t.add_theme_color_override("font_color", UI_GOLD); t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; v.add_child(t)
		var l := Label.new(); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.add_theme_font_size_override("font_size", 17); v.add_child(l)
		root.add_child(panel); ui[k] = panel; ui[k + "_text"] = l; ui[k + "_title"] = t

func _feed(line: String) -> void:
	var t := float(_latest().get("t", 0.0))
	_feed_lines.append("[color=#b9ab8a][font_size=13]%d:%02d[/font_size][/color]   %s" % [int(t) / 60, int(t) % 60, line])
	if _feed_lines.size() > 5: _feed_lines.pop_front()
	feed.text = "\n".join(_feed_lines)

func _feed_event(e: Dictionary) -> void:
	if not EVENT_EN.has(e["type"]): return
	var who: String = names.get(e.get("group"), "") if e.get("group") != null else ""
	_feed("%s%s" % [EVENT_EN[e["type"]], (" · " + who) if who != "" else ""])

func _ping(p: Vector2) -> void:
	var mi := MeshInstance3D.new(); var tm := TorusMesh.new(); tm.inner_radius = 0.9; tm.outer_radius = 1.1; mi.mesh = tm
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_color = Color(1.0, 0.85, 0.4, 0.8); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = m; add_child(mi); mi.global_position = Vector3(p.x, land.height_at(p.x, p.y) + 0.3, p.y)
	var tw := create_tween(); tw.tween_property(mi, "scale", Vector3(2.2, 1, 2.2), 0.6); tw.parallel().tween_property(m, "albedo_color:a", 0.0, 0.6); tw.tween_callback(mi.queue_free)

static func _set_text(l: Label, t: String) -> bool:
	if l.text == t: return false
	l.text = t; return true   # only on change: avoids a relayout every frame

func _update_ui() -> void:
	var l := _latest(); var t := int(l.get("t", 0.0))
	var status: String = {"connecting": "Preparing the field…", "ready": "Ready — press Enter", "running": ("Paused" if sim_paused else "Battle"), "over": "Battle over", "error": "Simulation stopped"}[phase]
	_set_text(ui["status"], status); _set_text(ui["clock"], "%d:%02d" % [t / 60, t % 60])
	if _set_text(ui["signal"], "Signal given" if l.get("signal", false) else "Signal not given"): (ui["signal"] as Label).add_theme_color_override("font_color", Color("#e8a07a") if l.get("signal", false) else UI_DIM)
	_set_text(ui["speed"], "×%s" % str(sim_speed).trim_suffix(".0")); (ui["speed"] as Label).visible = phase == "running"
	var cards: HBoxContainer = ui["cards"]; var st := _states(); var ids := []
	for id in sides:
		if sides[id] == "lusitanos": ids.append(id)
	ids.sort()
	while cards.get_child_count() < ids.size():
		var b := Button.new(); b.focus_mode = Control.FOCUS_NONE; b.custom_minimum_size = Vector2(132, 66); b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 15); b.add_theme_color_override("font_color", UI_INK); b.add_theme_color_override("font_hover_color", UI_INK)
		b.add_theme_stylebox_override("hover", ui["card_box_hover"]); b.add_theme_stylebox_override("pressed", ui["card_box_sel"])
		cards.add_child(b); b.pressed.connect(_card_pressed.bind(b))
	for i in ids.size():
		var b: Button = cards.get_child(i); var id: String = ids[i]; b.set_meta("id", id)
		var s = st.get(id)
		var men := int(s[3]) if s != null else 0
		var state: String = "gone" if s == null or (int(s[5]) & 4) != 0 else ("hidden" if (int(s[5]) & 1) != 0 else ("fighting" if (int(s[5]) & 2) != 0 else {"ativo": "ready", "debandada": "routed", "destruido": "destroyed"}.get(String(s[4]), String(s[4]))))
		var total: int = troops.by_id[id]["men0"] if troops.by_id.has(id) else men
		var txt := "%s\n%s%s  %s" % [String(names.get(id, id)).to_upper(), "●".repeat(men), "○".repeat(maxi(0, total - men)), state]
		var key := "%s|%s|%s" % [txt, sel.has(id), state]
		if b.get_meta("key", "") == key: continue   # unchanged: no restyle, no relayout
		b.set_meta("key", key); b.text = txt
		b.add_theme_stylebox_override("normal", ui["card_box_sel"] if sel.has(id) else ui["card_box"])
		b.modulate = Color(1, 1, 1, 0.55) if state in ["gone", "destroyed"] else ({"fighting": Color(1.0, 0.86, 0.82), "routed": Color(1.0, 0.8, 0.6)}.get(state, Color.WHITE))
	var strip: Control = ui["strip"]; var x := (get_viewport().get_visible_rect().size.x - strip.size.x) / 2.0
	if absf(strip.position.x - x) > 0.5: strip.position.x = x

func _show_result() -> void:
	var r: Dictionary = result.get("report", {})
	var lus: Dictionary = r.get("lusitanians", {}); var rom: Dictionary = r.get("romans", {})
	ui["result_title"].text = String(result.get("title", result.get("outcome"))).to_upper()
	ui["result_text"].text = "%s\n\nYour losses  %s / %s      Romans fallen  %s / %s\nDuration  %d:%02d\n\nF5  fight again (same seed)" % [result.get("text", ""), int(lus.get("dead", 0)), int(lus.get("start", 0)), int(rom.get("dead", 0)), int(rom.get("start", 0)), int(float(r.get("duration", _latest().get("t", 0.0)))) / 60, int(float(r.get("duration", _latest().get("t", 0.0)))) % 60]
	ui["result"].visible = true
	_feed("[b]%s[/b]" % result.get("title", ""))

# ───────────────────────── automated end-to-end check ─────────────────────────
## autotest=1: plays a full battle through the real bridge (signal, attack, x32 speed), checks the result, fog of war and
## process cleanup, then kills the simulator to check failure handling. Exit code 0 = passed.
func _run_autotest() -> void:
	var checks := []
	var t0 := Time.get_ticks_msec()
	while phase != "ready" and Time.get_ticks_msec() - t0 < 15000: await get_tree().process_frame
	checks.append(["bridge handshake and battle start", phase == "ready", "%d ms" % (Time.get_ticks_msec() - t0)])
	var leaked := 0
	sel = _own_states().keys()
	_toggle_pause(); _set_speed(8)
	var signalled := false; var attacked := 0; var t1 := Time.get_ticks_msec()
	while phase == "running" and Time.get_ticks_msec() - t1 < 240000:
		await get_tree().process_frame
		var l := _latest()
		for g in l.get("groups", []):
			if sides.get(g[0]) == "romanos" and not (l["visible"] as Array).has(g[0]): leaked += 1
		var foes := []
		for g in l.get("groups", []):
			if sides.get(g[0]) == "romanos" and (int(g[6]) & 4) == 0 and String(g[5]) == "ativo": foes.append(g[0])
		if not signalled and foes.size() > 0: bridge.send({"type": "signal"}); signalled = true; _set_speed(32)
		if signalled and foes.size() > 0 and attacked < 6 and Engine.get_process_frames() % 30 == 0:
			sel = _own_states().keys(); _command_all({"type": "atacar", "target": foes[0]}); attacked += 1
	checks.append(["the battle reaches a result through the bridge", phase == "over" and result.has("outcome"), "%s at t=%s" % [result.get("outcome", "-"), str(_latest().get("t"))]])
	checks.append(["no hidden Roman group ever reached the client", leaked == 0, "%d leaks" % leaked])
	checks.append(["orders were acknowledged by the simulator", acks.size() > 0, "%d acks" % acks.size()])
	var old_pid := bridge.pid
	_connect()
	var t2 := Time.get_ticks_msec()
	while phase != "ready" and Time.get_ticks_msec() - t2 < 15000: await get_tree().process_frame
	checks.append(["restart: the previous simulator process is gone and a new one answers", not OS.is_process_running(old_pid) and phase == "ready", "old pid %d" % old_pid])
	OS.kill(bridge.pid)
	var t3 := Time.get_ticks_msec()
	while phase != "error" and Time.get_ticks_msec() - t3 < 8000: await get_tree().process_frame
	checks.append(["a crashed simulator is detected and reported", phase == "error", "%d ms" % (Time.get_ticks_msec() - t3)])
	_connect()
	var t4 := Time.get_ticks_msec()
	while phase != "ready" and Time.get_ticks_msec() - t4 < 15000: await get_tree().process_frame
	var pid_live := bridge.pid
	bridge.stop()
	checks.append(["clean shutdown stops the simulator process", not OS.is_process_running(pid_live), "pid %d" % pid_live])
	var failed := 0
	for c in checks:
		print(("ok   " if c[1] else "FAIL ") + c[0] + " — " + str(c[2]))
		if not c[1]: failed += 1
	print("%d checks, %d failed" % [checks.size(), failed])
	get_tree().quit(1 if failed else 0)


# ───────────────────────── scripted demonstration (screenshots) ─────────────────────────
## demo=DIR: plays an interactive battle with scripted player input (the same commands a player would give) and saves
## screenshots of each stage. Used for the visual evidence; needs a display (xvfb).
func _shot(dir: String, name: String) -> void:
	for i in 3: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, name])
	print("shot ", name, " t=", _latest().get("t"))

func _wait_sim(seconds: float) -> void:
	var t0 := float(_latest().get("t", 0.0))
	var w0 := Time.get_ticks_msec()
	while float(_latest().get("t", 0.0)) < t0 + seconds and phase == "running" and Time.get_ticks_msec() - w0 < 120000: await get_tree().process_frame

func _focus_on(ids: Array, dist: float, yaw := 0.7, pitch := 0.55) -> void:
	var st := _states(); var c := Vector2.ZERO; var n := 0
	for i in ids:
		if st.has(i): c += Vector2(st[i][0], st[i][1]); n += 1
	if n == 0: return
	c /= n; rig.focus(c.x, c.y, dist); rig.yaw = yaw; rig.pitch = pitch

func _run_demo() -> void:
	var dir: String = args["demo"]; DirAccess.make_dir_recursive_absolute(dir)
	while phase != "ready": await get_tree().process_frame
	for i in 10: await get_tree().process_frame
	sel = ["ursos", "linces"]
	await _shot(dir, "01-ready")
	_toggle_pause(); _set_speed(4)
	_order("ursos", {"type": "mover", "path": [{"x": 72.0, "y": 108.0}], "pace": "furtivo"}); _ping(Vector2(72, 108))
	await _wait_sim(3.0)
	_focus_on(["ursos", "linces"], 45.0, 0.6, 0.75)
	await _shot(dir, "02-sneak")
	var w0 := Time.get_ticks_msec()
	var foes := []
	while foes.is_empty() and phase == "running" and Time.get_ticks_msec() - w0 < 120000:
		await get_tree().process_frame
		foes = []
		for g in _latest().get("groups", []):
			if sides.get(g[0]) == "romanos" and (int(g[6]) & 4) == 0: foes.append(g[0])
	bridge.send({"type": "signal"})
	await _wait_sim(1.0)
	_focus_on(foes, 70.0, 0.5, 0.8)
	await _shot(dir, "03-signal")
	sel = _own_states().keys(); _command_all({"type": "atacar", "target": foes[0]})
	await _wait_sim(9.0)
	var engaged := []
	for id in _states():
		if (int(_states()[id][5]) & 2) != 0: engaged.append(id)
	_focus_on(engaged if not engaged.is_empty() else foes, 24.0, 0.8, 0.5)
	await _shot(dir, "04-melee")
	_focus_on(engaged if not engaged.is_empty() else foes, 75.0, 0.5, 0.75)
	await _shot(dir, "05-melee-wide")
	_set_speed(32)
	var w1 := Time.get_ticks_msec()
	while phase == "running" and Time.get_ticks_msec() - w1 < 300000:
		await get_tree().process_frame
		if Engine.get_process_frames() % 60 == 0:
			var f2 := []
			for g in _latest().get("groups", []):
				if sides.get(g[0]) == "romanos" and (int(g[6]) & 4) == 0 and String(g[5]) == "ativo": f2.append(g[0])
			if not f2.is_empty(): sel = _own_states().keys(); _command_all({"type": "atacar", "target": f2[0]})
	await _shot(dir, "06-result")
	bridge.stop()
	get_tree().quit()


# ───────────────────────── performance run (diagnostics) ─────────────────────────
## abl=a,b,...: switches one cost off to measure it (diagnostics only): shadows, troop_shadows, grass, veg, anim, troops,
## ground (plain material), post (glow/fog/tonemap off), ui.
func _apply_ablation(list: String) -> void:
	for a in list.split(",", false):
		match a:
			"shadows": sun.shadow_enabled = false
			"troop_shadows": troops.lod["troop_shadow_m"] = 0.0
			"grass": land.set_detail(land.lod_near, land.cull_scale, 0.0)
			"veg":
				for c in land.get_children(): if c is MultiMeshInstance3D: (c as Node3D).visible = false
			"anim": troops.lod["anim_full_m"] = 0.0; troops.lod["anim_mid_m"] = 0.0; troops.lod["anim_far_m"] = 0.0
			"anim_full", "legacy":   # legacy = the gate's starting point: every man posed every frame, every man casts a shadow
				troops.lod["anim_full_m"] = 9999.0; troops.lod["anim_mid_m"] = 9999.0; troops.lod["anim_far_m"] = 9999.0
				if a == "legacy": troops.lod["troop_shadow_m"] = 9999.0
			"troops": troops.visible = false
			"ground":
				var g := land.get_node_or_null("chao") as MeshInstance3D
				if g: var m := StandardMaterial3D.new(); m.albedo_color = Color("#7d8a55"); g.material_override = m
			"post": env.glow_enabled = false; env.fog_enabled = false; env.adjustment_enabled = false
			"ui":
				for c in get_children(): if c is CanvasLayer and c != perf: (c as CanvasLayer).visible = false

## The scripted battle of the performance run: fixed commands at fixed simulator ticks (the plan of the bridge tests), so
## every run, preset and renderer reaches the same authoritative states.
var _perf_dir := ""
const PERF_PLAN := [
	[150, {"type": "order", "group": "ursos", "cmd": {"type": "mover", "path": [{"x": 70, "y": 112}], "pace": "furtivo"}}],
	[194, {"type": "signal"}],
	[200, {"type": "order", "group": "lobos", "cmd": {"type": "atacar", "target": "exploradores"}}],
	[200, {"type": "order", "group": "javalis", "cmd": {"type": "atacar", "target": "exploradores"}}],
	[205, {"type": "order", "group": "corvos", "cmd": {"type": "atacar", "target": "batedores"}}],
]
## Segments: [name, start ("approach" = tick 40, "melee" = 20 ticks after the first tick with two bands engaged), camera
## focus ("ford" or the engaged groups), distance, yaw, pitch].
const PERF_SEGMENTS := [
	["approach-118m", "approach", "ford", 118.0, 0.4, 0.82],
	["melee-24m", "melee", "engaged", 24.0, 0.8, 0.5],
	["melee-75m", "melee", "engaged", 75.0, 0.5, 0.75],
	["melee-170m", "melee", "engaged", 170.0, 0.5, 0.9],
	["overview-240m", "melee", "ford", 240.0, 0.4, 1.0],
]

## perfrun=DIR [label=NAME] [seg=SECONDS] [vsync=0|1] [warm=1|0]: every segment starts from a fresh simulator process,
## replays PERF_PLAN with `step` (paused) up to its start tick, checks the authoritative state hash, then runs at x1 for
## `seg` seconds while measuring. vsync is off unless vsync=1 (vsync on measures the playing experience, off the capacity).
## warm=1 (default) first plays every segment for 3 s unrecorded so the measured pass is steady state; that warm-up pass is
## kept as "first_pass" in the file (cold shader and driver caches show there). Writes DIR/perf-NAME.json.
func _run_perf() -> void:
	set_process_input(false)   # a key press (e.g. 3 = speed x4) must not change a measured run
	var dir: String = args["perfrun"]
	if dir.is_relative_path() and not dir.begins_with("user://"): dir = OS.get_executable_path().get_base_dir().path_join(dir) if OS.has_feature("template") else ProjectSettings.globalize_path("res://").path_join(dir)
	DirAccess.make_dir_recursive_absolute(dir); _perf_dir = dir
	var seg_s := float(args.get("seg", "10"))
	var vs: bool = args.get("vsync", "0") == "1"
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vs else DisplayServer.VSYNC_DISABLED)
	var out := {"label": args.get("label", "run"), "quality": quality, "ablation": args.get("abl", ""), "vsync": vs, "seg_s": seg_s,
		"renderer": RenderingServer.get_video_adapter_name(), "rendering_method": RenderingServer.get_current_rendering_method(), "rendering_driver": RenderingServer.get_current_rendering_driver_name(),
		"driver_version": RenderingServer.get_video_adapter_api_version(), "cpu": OS.get_processor_name(), "threads": OS.get_processor_count(), "os": OS.get_name(),
		"resolution": str(get_viewport().get_visible_rect().size), "window_mode": DisplayServer.window_get_mode(), "headless": DisplayServer.get_name() == "headless", "segments": {}}
	var segs := PERF_SEGMENTS.filter(func(sd): return not args.has("only") or (args["only"] as String).split(",").has(sd[0]))   # only=name,name (diagnostics)
	if args.get("warm", "1") == "1":
		out["first_pass"] = {}
		for sd in segs: out["first_pass"][sd[0]] = await _perf_segment(sd, 3.0)
	for sd in segs: out["segments"][sd[0]] = await _perf_segment(sd, seg_s)
	var f := FileAccess.open("%s/perf-%s.json" % [dir, out["label"]], FileAccess.WRITE); f.store_string(JSON.stringify(out, "  ")); f.close()
	print("perfrun ", out["label"], " written")
	bridge.stop()
	get_tree().quit()

func _await_tick(t: int) -> void:
	var w := Time.get_ticks_msec()
	while (snaps.is_empty() or int(_latest()["tick"]) < t) and Time.get_ticks_msec() - w < 20000: await get_tree().process_frame

func _step_to(t: int) -> void:
	var now := int(_latest().get("tick", 0))
	if t > now: bridge.send({"type": "step", "ticks": t - now}); await _await_tick(t)

func _engaged_count() -> int:
	var n := 0
	for g in _latest().get("groups", []):
		if (int(g[6]) & 2) != 0: n += 1
	return n

## One measured segment from a fresh battle (see _run_perf).
func _perf_segment(sd: Array, seconds: float) -> Dictionary:
	_connect()
	while phase != "ready": await get_tree().process_frame
	await _await_tick(0)
	var start := 40
	if sd[1] == "melee":
		for c in PERF_PLAN:
			await _step_to(int(c[0])); var m: Dictionary = (c[1] as Dictionary).duplicate(true); bridge.send(m)
		await _step_to(210)
		while _engaged_count() < 2 and int(_latest()["tick"]) < 3000: await _step_to(int(_latest()["tick"]) + 10)
		start = int(_latest()["tick"]) + 20
	await _step_to(start)
	var hid := bridge.send({"type": "hash"})
	var w := Time.get_ticks_msec()
	while not acks.has(hid) and Time.get_ticks_msec() - w < 5000: await get_tree().process_frame
	render_tick = float(_latest()["tick"]); _st_frame = -1
	sel = _own_states().keys()
	if sd[2] == "ford": rig.focus(float(data.m["def"]["ford"][0]) - 26.0, float(data.m["def"]["ford"][1]) - 10.0, sd[3])
	else:
		var ids := []
		for id in _states():
			if (int(_states()[id][5]) & 2) != 0: ids.append(id)
		_focus_on(ids, sd[3])
	rig.yaw = sd[4]; rig.pitch = sd[5]
	phase = "running"; sim_paused = true
	for i in 30: await get_tree().process_frame   # settle the camera while paused: the measured window starts at the start tick at any frame rate
	if args.has("perfshots") and seconds > 3.0:   # perfshots=1: a screenshot of the start state (still paused), next to the JSON
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s/%s-%s.jpg" % [_perf_dir, args.get("label", "run"), sd[0]], 0.85)
	phase = "running"; _set_speed(1); bridge.send({"type": "resume"}); sim_paused = false
	var r := await _measure(seconds)
	r["start_tick"] = start; r["state_hash"] = acks.get(hid, {}).get("hash", "")
	bridge.send({"type": "pause"})
	return r

func _measure(seconds: float) -> Dictionary:
	for i in 3: await get_tree().process_frame   # the resume reaches the simulator
	var frames: Array[float] = []; var secs := {}; var cnt := {"men_visible": 0, "men_animated": 0, "troop_shadows": 0}
	var calls := 0.0; var prims := 0.0; var gpu := 0.0; var cpur := 0.0; var n := 0
	var t0 := Time.get_ticks_usec(); var last := t0
	var tick0 := int(_latest()["tick"])
	Perf.hist.clear(); bridge.reset_samples(); _effect_ms.clear()
	var spikes := []
	while Time.get_ticks_usec() - t0 < int(seconds * 1e6):
		await get_tree().process_frame
		var now := Time.get_ticks_usec(); var ms := (now - last) / 1000.0; frames.append(ms); last = now; n += 1
		if ms > 33.4: spikes.append({"at_s": snappedf((now - t0) / 1e6, 0.01), "ms": snappedf(ms, 0.1), "tick": int(_latest()["tick"]), "men_visible": int(Perf.counters.get("men_visible", 0))})
		calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME); prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()); cpur += RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid())
		for k in cnt: cnt[k] += int(Perf.counters.get(k, 0))
	var wall := (Time.get_ticks_usec() - t0) / 1e6; var tick1 := int(_latest()["tick"])
	for k in Perf.hist: secs[k] = snappedf(Perf._mean(Perf.hist[k]) / 1000.0, 0.001)
	for k in cnt: cnt[k] = cnt[k] / maxi(n, 1)
	var b := bridge.stats()
	spikes.sort_custom(func(x, y): return x["ms"] > y["ms"])
	return {"frames": n, "fps": snappedf(n / wall, 0.1), "frame_ms": {"mean": snappedf(Perf._mean(frames), 0.01), "p50": snappedf(Perf._pct(frames, 0.5), 0.01), "p95": snappedf(Perf._pct(frames, 0.95), 0.01), "p99": snappedf(Perf._pct(frames, 0.99), 0.01), "max": snappedf(Perf._pct(frames, 1.0), 0.01)},
		"spikes_over_33ms": spikes.size(), "worst_spikes": spikes.slice(0, 5),
		"gdscript_ms": secs, "render_cpu_ms": snappedf(cpur / maxi(n, 1), 0.001), "render_gpu_ms": snappedf(gpu / maxi(n, 1), 0.001), "draw_calls": int(calls / maxi(n, 1)), "primitives": int(prims / maxi(n, 1)), "counters": cnt,
		"sim": {"tick_start": tick0, "tick_end": tick1, "ticks_per_s": snappedf((tick1 - tick0) / wall, 0.01), "speed": sim_speed},
		"bridge": {"snaps_s": b.get("snaps_s"), "bytes_s": b.get("bytes_s"), "bytes_per_msg": b.get("bytes_per_snap"), "parse_ms_s": b.get("parse_ms_s"), "rtt_pipe_ms": b.get("rtt_io"), "rtt_frame_ms": b.get("rtt_frame")}, "node": b.get("node", {}),
		"render_delay_ms": snappedf(float(_perf_extra()["render_delay_ms"]), 0.1)}
