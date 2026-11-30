extends "res://scripts/vau.gd"
## Interactive O Vau: Godot is ONLY the presentation. The JavaScript simulator (bridge/server.mjs, child process) is
## authoritative for movement, combat, damage, visibility and the clock. Godot sends commands, receives snapshots of what
## the band may see, interpolates them for display and shows the result. Look: the presentation variant.
##
## Mouse: left click = select band (Shift adds/removes), left drag = box select, right click = move (hidden bands sneak) or
## attack a visible Roman, right drag = grab and pan the ground, middle drag = rotate/tilt, wheel = zoom to cursor.
## Keys: Enter = start, Space = ambush signal, H = hold, R = retreat (leave the field), P = pause, 1/2/3 = speed x1/x2/x4,
## Tab = next band, Ctrl+A = all bands, Esc = clear selection, Home = overview, WASD = pan, F5 = restart, F1 = help.
## CLI (after --): seed=N autotest=1 bench=1 node=... server=... sim_root=...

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
	bridge.message.connect(_on_message); bridge.failed.connect(_on_failed)
	_connect()
	if args.has("autotest"): _run_autotest()
	elif args.has("demo"): _run_demo()

func _connect() -> void:
	phase = "connecting"; snaps.clear(); result = {}; _feed_lines.clear(); sel.clear()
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
		"snapshot":
			for r in m.get("roster", []):
				names[r["id"]] = r.get("name", r["id"]); sides[r["id"]] = r["side"]
				troops.add_group(r)
			sim_paused = m["paused"]; sim_speed = float(m["speed"])
			snaps.append(m)
			if snaps.size() > 6: snaps.pop_front()
			if render_tick < float(m["tick"]) - 3.0 or snaps.size() == 1: render_tick = maxf(float(m["tick"]) - 1.0, 0.0)
			for e in m.get("events", []): _feed_event(e)
		"result":
			result = m; phase = "over"; _show_result()
		"ack":
			acks[int(m["id"])] = m
			if not m["ok"]: _feed("[color=#e8a07a]Order refused: %s[/color]" % str(m.get("reason")))
		"error":
			_feed("[color=#e8a07a]Simulation: %s[/color]" % str(m.get("message")))

func _on_failed(reason: String) -> void:
	phase = "error"
	ui["error_text"].text = "The simulation stopped.\n%s\n\nPress F5 to restart it." % reason
	ui["error"].visible = true

func _latest() -> Dictionary:
	return snaps[-1] if snaps.size() > 0 else {}

## Interpolated authoritative states at render_tick: id -> [x, y, facing, men, state, flags, order].
func _states() -> Dictionary:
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
		if not sim_paused and phase == "running": render_tick += dt / DT_SIM * sim_speed
		render_tick = clampf(render_tick, latest - 2.0, latest)
	troops.cam_dist = rig.dist; troops.cam_pos = rig.position()
	troops.selected_ids = sel
	troops.apply_states(_states(), dt if not sim_paused else 0.0)
	_place_camera()
	_update_ui()

# ───────────────────────── commands ─────────────────────────
func _order(group: String, cmd: Dictionary) -> int:
	return bridge.send({"type": "order", "group": group, "cmd": cmd})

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
	if phase == "ready": phase = "running"; bridge.send({"type": "resume"}); return
	if phase != "running": return
	bridge.send({"type": "resume" if sim_paused else "pause"})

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
func _build_ui() -> void:
	var layer := CanvasLayer.new(); add_child(layer)
	var top := Label.new(); top.position = Vector2(14, 10); top.add_theme_font_size_override("font_size", 15)
	top.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8)); layer.add_child(top); ui["top"] = top
	var cards := HBoxContainer.new(); cards.anchor_top = 1.0; cards.anchor_bottom = 1.0; cards.offset_top = -64; cards.offset_left = 14; cards.add_theme_constant_override("separation", 6); layer.add_child(cards); ui["cards"] = cards
	feed = RichTextLabel.new(); feed.bbcode_enabled = true; feed.fit_content = true; feed.scroll_active = false; feed.custom_minimum_size = Vector2(320, 0)
	feed.anchor_left = 1.0; feed.anchor_right = 1.0; feed.offset_left = -334; feed.offset_right = -14; feed.offset_top = 12; feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	feed.add_theme_font_size_override("normal_font_size", 14); feed.add_theme_color_override("default_color", Color("#efe6cf")); layer.add_child(feed)
	var box := ColorRect.new(); box.color = Color(0.96, 0.9, 0.75, 0.15); box.visible = false; box.mouse_filter = Control.MOUSE_FILTER_IGNORE; layer.add_child(box); ui["box"] = box
	var help := Label.new(); help.position = Vector2(14, 40); help.add_theme_font_size_override("font_size", 13); help.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	help.text = "Enter start · Space ambush signal · LMB select (Shift add, drag box) · RMB move / attack (drag = pan) · H hold · R retreat · P pause · 1/2/3 speed · Tab / Ctrl+A bands · wheel zoom · middle drag rotate · F5 restart · F1 help"
	layer.add_child(help); ui["help"] = help
	for k in ["result", "error"]:
		var panel := PanelContainer.new(); panel.anchor_left = 0.5; panel.anchor_right = 0.5; panel.anchor_top = 0.5; panel.anchor_bottom = 0.5
		panel.offset_left = -260; panel.offset_right = 260; panel.offset_top = -130; panel.offset_bottom = 130; panel.visible = false
		var l := Label.new(); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.add_theme_font_size_override("font_size", 16)
		panel.add_child(l); layer.add_child(panel); ui[k] = panel; ui[k + "_text"] = l
	var vg := ColorRect.new(); vg.set_anchors_preset(Control.PRESET_FULL_RECT); vg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new(); sh.code = "shader_type canvas_item; void fragment(){ vec2 p = UV - 0.5; float v = smoothstep(0.35, 0.95, length(p * vec2(1.0, 1.15))); COLOR = vec4(0.05, 0.04, 0.02, v * 0.38); }"
	var sm := ShaderMaterial.new(); sm.shader = sh; vg.material = sm; layer.add_child(vg); layer.move_child(vg, 0)

func _feed(line: String) -> void:
	var t := float(_latest().get("t", 0.0))
	_feed_lines.append("[color=#d8c9a0][font_size=12]%d:%02d[/font_size][/color]  %s" % [int(t) / 60, int(t) % 60, line])
	if _feed_lines.size() > 6: _feed_lines.pop_front()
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

func _update_ui() -> void:
	var l := _latest()
	var status: String = {"connecting": "Starting the simulation…", "ready": "Ready — press Enter to start", "running": ("PAUSED" if sim_paused else "x%d" % int(sim_speed)), "over": "Battle over", "error": "Simulation stopped"}[phase]
	ui["top"].text = "O Vau — %s   t %s   %s   seed %d   %d fps" % [status, "%d:%02d" % [int(l.get("t", 0.0)) / 60, int(l.get("t", 0.0)) % 60], "signal given" if l.get("signal", false) else "no signal yet", seed_value, Engine.get_frames_per_second()]
	var cards: HBoxContainer = ui["cards"]; var st := _states(); var ids := []
	for id in sides:
		if sides[id] == "lusitanos": ids.append(id)
	ids.sort()
	while cards.get_child_count() < ids.size():
		var b := Button.new(); b.focus_mode = Control.FOCUS_NONE; b.custom_minimum_size = Vector2(118, 50); cards.add_child(b)
		b.pressed.connect(_card_pressed.bind(b))
	for i in ids.size():
		var b: Button = cards.get_child(i); var id: String = ids[i]; b.set_meta("id", id)
		var s = st.get(id)
		var men := int(s[3]) if s != null else 0
		var state: String = "gone" if s == null or (int(s[5]) & 4) != 0 else ("hidden" if (int(s[5]) & 1) != 0 else ("fighting" if (int(s[5]) & 2) != 0 else {"ativo": "ready", "debandada": "routed", "destruido": "destroyed"}.get(String(s[4]), String(s[4]))))
		b.text = "%s %s\n%s" % [names.get(id, id), "●".repeat(men), state]
		b.modulate = Color(1.0, 0.86, 0.45) if sel.has(id) else Color.WHITE

func _show_result() -> void:
	var r: Dictionary = result.get("report", {})
	var lus: Dictionary = r.get("lusitanians", {}); var rom: Dictionary = r.get("romans", {})
	ui["result_text"].text = "%s\n\n%s\n\nYour losses: %s / %s   ·   Romans killed: %s / %s\nDuration %d s\n\nF5: new battle (same seed)" % [result.get("title", result.get("outcome")), result.get("text", ""), int(lus.get("dead", 0)), int(lus.get("start", 0)), int(rom.get("dead", 0)), int(rom.get("start", 0)), int(float(r.get("duration", _latest().get("t", 0.0))))]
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
