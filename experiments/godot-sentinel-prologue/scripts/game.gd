class_name Prologue
extends Node
## Runs the prologue: title, cards, walking, speaking, being hunted, the end. What happens is decided by Story, where one can
## walk by World; this node takes the keys, moves Viriato, shows the words and keeps the save.
## Arguments after `--`:  --lang=xx   --save=PATH   --data=DIR/

const ZOOM := 3.0
const SPEED := 64.0
const RUN := 104.0
const REACH := 32.0
const LOST_AFTER := 25.0       ## seconds without getting on before the edge of the screen points the way
const INK := Color("e9e0cc")
const DIM := Color("a89f8b")
const RUST := Color("c9834a")
const KEYS := {"left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT], "up": [KEY_W, KEY_UP], "down": [KEY_S, KEY_DOWN], "use": [KEY_E, KEY_ENTER, KEY_SPACE], "run": [KEY_SHIFT], "menu": [KEY_ESCAPE]}

var story: Story
var world: World
var watch: Watch
var me: Person
var mode := "title"            ## title card say choose walk menu caught end missing
var caught_times := 0
var save_path := "user://prologue.json"
var data_dir := Story.DIR
var lang := ""

var _ids: Array = []           ## dialogues still to be spoken
var _lines: Array = []
var _line := 0
var _speaking := ""
var _then: Array = []          ## effects once the talking is over
var _snapshot := {}            ## the story as this beat began
var _safe := Vector2.ZERO
var _built := ""
var _dark := 1.0               ## 1 black, 0 clear
var _dark_to := 0.0
var _after_dark := Callable()
var _idle := 0.0
var _since := 0.0              ## seconds in this mode
var _covers: Array = []
var _near := {}

var _cam: Camera2D
var _marks: Node2D
var _sky: Control
var _shade: TextureRect
var _black: ColorRect
var _objective: Label
var _prompt: Label
var _state: Label
var _talk: PanelContainer
var _who: Label
var _text: Label
var _options: VBoxContainer
var _card: VBoxContainer
var _menu: VBoxContainer
var _sounds := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="): lang = a.get_slice("=", 1)
		if a.begins_with("--save="): save_path = a.substr(7)
		if a.begins_with("--data="): data_dir = a.substr(7)
	if lang == "": lang = OS.get_locale_language()
	for k in KEYS:
		if not InputMap.has_action(k): InputMap.add_action(k)
		for code in KEYS[k]:
			var e := InputEventKey.new()
			e.physical_keycode = code
			InputMap.action_add_event(k, e)
	world = World.new()
	add_child(world)
	watch = Watch.new()
	add_child(watch)
	_cam = Camera2D.new()
	_cam.zoom = Vector2.ONE * ZOOM
	add_child(_cam)
	_marks = Node2D.new()
	_marks.z_index = 20
	_marks.draw.connect(_draw_marks)
	add_child(_marks)
	_ui()
	for s in ["wind", "rain", "fire", "stream", "horn", "alarm"]:
		var p := AudioStreamPlayer.new()
		p.stream = load("res://assets/%s.wav" % s)
		if s not in ["horn", "alarm"]:
			p.stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			p.stream.loop_end = int(p.stream.get_length() * p.stream.mix_rate)
			p.volume_db = -60.0
			p.autoplay = true
		else: p.volume_db = -9.0
		add_child(p)
		_sounds[s] = p
	story = Story.new(data_dir, lang)
	if not story.problems.is_empty(): _missing()
	else: _title()


# ─────────────────────────── the screens ───────────────────────────

func _ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var theme := Theme.new()
	theme.default_font = load("res://assets/eb-garamond-latin-400-normal.woff2")
	theme.default_font_size = 30
	theme.set_color("font_color", "Label", INK)
	var root := Control.new()
	root.theme = theme
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	_sky = Control.new()
	_sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sky.draw.connect(_draw_sky)
	root.add_child(_sky)
	_shade = TextureRect.new()
	var g := GradientTexture2D.new()
	g.gradient = Gradient.new()
	g.gradient.offsets = PackedFloat32Array([0.4, 1.0])
	g.gradient.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0.02, 0.02, 0.03, 0.85)])
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.1, 0.5)
	g.width = 320; g.height = 180
	_shade.texture = g
	_shade.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_shade)
	_objective = _label(root, 26, INK)
	_objective.position = Vector2(48, 36)
	_state = _label(root, 24, RUST)
	_state.position = Vector2(48, 74)
	_prompt = _label(root, 28, INK)
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt.offset_left = -500; _prompt.offset_right = 500; _prompt.offset_top = -100; _prompt.offset_bottom = -50
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_black = ColorRect.new()
	_black.color = Color("0b0b0c")
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_black)
	_talk = PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.055, 0.052, 0.05, 0.93)
	box.border_color = Color("5b5142")
	box.border_width_top = 2
	box.set_content_margin_all(28)
	box.content_margin_left = 44; box.content_margin_right = 44
	_talk.add_theme_stylebox_override("panel", box)
	_talk.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_talk.offset_left = 220; _talk.offset_right = -220; _talk.offset_top = -190; _talk.offset_bottom = -40
	_talk.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(_talk)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	_talk.add_child(col)
	_who = _label(col, 24, RUST)
	_text = _label(col, 31, INK)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_options = VBoxContainer.new()
	_options.add_theme_constant_override("separation", 6)
	col.add_child(_options)
	_card = _centre(root)
	_menu = _centre(root)


func _label(on: Node, px: int, colour: Color, title := false) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", colour)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("outline_size", 6)
	if title: l.add_theme_font_override("font", load("res://assets/cinzel-latin-700-normal.woff2"))
	on.add_child(l)
	return l


func _centre(on: Node) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 300; v.offset_right = -300
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 16)
	v.visible = false
	on.add_child(v)
	return v


func _page(on: VBoxContainer, rows: Array) -> void:
	for c in on.get_children():
		on.remove_child(c)
		c.queue_free()
	for r in rows:
		if r[0] == "": continue
		var l := _label(on, r[1], r[2], r.size() > 3)
		l.text = r[0]
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _button(on: Container, text: String, act: Callable, wide := false) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT if wide else HORIZONTAL_ALIGNMENT_CENTER
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wide else TextServer.AUTOWRAP_OFF
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL if wide else Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 28)
	for s in ["normal", "hover", "pressed", "focus"]:
		var f := StyleBoxFlat.new()
		f.set_content_margin_all(8)
		f.content_margin_left = 18; f.content_margin_right = 18
		f.bg_color = Color(0.32, 0.25, 0.17, 0.55) if s != "normal" else Color(0, 0, 0, 0)
		if s == "focus":
			f.border_color = RUST
			f.border_width_left = 3
		b.add_theme_stylebox_override(s, f)
	b.add_theme_color_override("font_color", INK)
	b.pressed.connect(act)
	on.add_child(b)
	return b


func _to(m: String) -> void:
	mode = m
	_since = 0.0
	_talk.visible = m in ["say", "choose"]
	_card.visible = m in ["card", "caught"]
	_menu.visible = m in ["title", "menu", "end", "missing"]
	_objective.visible = m in ["walk", "say", "choose"] and _dark_to < 0.5
	_prompt.visible = m == "walk"


func _title() -> void:
	_dark = 1.0; _dark_to = 1.0
	_page(_menu, [[story.t("title"), 84, INK, 1], [story.t("title.sub"), 42, RUST, 1], [story.t("title.note"), 28, DIM], [" ", 20, DIM]])
	var saved := _saved()
	var first: Button
	if not saved.is_empty(): first = _button(_menu, story.t("ui.continue"), _resume.bind(saved))
	elif FileAccess.file_exists(save_path): _page_note(story.t("ui.load_failed"))
	var begin := _button(_menu, story.t("ui.begin" if saved.is_empty() else "ui.restart"), start)
	_button(_menu, story.t("ui.quit"), _quit)
	_page_note(story.t("ui.keys"))
	_to("title")
	(first if first else begin).grab_focus()


func _page_note(text: String) -> void:
	var l := _label(_menu, 24, DIM)
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _missing() -> void:
	_dark = 1.0; _dark_to = 1.0
	var what := "\n".join(story.problems.slice(0, 6))
	var text: String = story.words.get("ui.missing", "Some files of the prologue are missing. Get a complete copy and try again.\n\n{what}")
	_page(_menu, [["SENTINEL", 60, INK, 1], [text.replace("{what}", what), 28, INK]])
	_button(_menu, story.words.get("ui.quit", "Quit"), _quit).grab_focus()
	_to("missing")


func _pause() -> void:
	_page(_menu, [[" ", 10, DIM]])
	var b := _button(_menu, story.t("ui.resume"), _unpause)
	_button(_menu, story.t("ui.restart_beat"), go_back)
	_button(_menu, story.t("ui.restart"), start)
	_button(_menu, story.t("ui.quit"), _quit)
	_page_note(story.t("ui.keys"))
	_dark = 0.72; _dark_to = 0.72
	_to("menu")
	b.grab_focus()


func _unpause() -> void:
	_dark_to = 0.0
	_to("walk")


func _quit() -> void:
	get_tree().quit()


func _end() -> void:
	var f := FileAccess.open(save_path.get_basename() + "_outcome.json", FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(story.outcome(), " "))
	_fade(1.0, func():
		var kept := []
		for k in [["council", "voice"], ["lead", "vow"], ["newcomer", "door"]]:
			if story.v.has(k[1]): kept.append([story.t("%s.choice.%s" % [k[0], story.v[k[1]]]), 29, INK])
		_page(_menu, [[story.t("ui.end.title"), 48, INK, 1], [" ", 6, DIM], [story.t("ui.end.kept"), 26, RUST]] + kept + [[" ", 6, DIM], [story.t("ui.end.fiction"), 24, DIM], [story.t("ui.end.prototype"), 24, DIM]])
		_button(_menu, story.t("ui.restart"), start)
		_button(_menu, story.t("ui.quit"), _quit).grab_focus()
		_to("end"))


# ─────────────────────────── the save ───────────────────────────

func _saved() -> Dictionary:
	if not FileAccess.file_exists(save_path): return {}
	var j := JSON.new()                       # parse() reports a broken file by its result, without an engine error
	if j.parse(FileAccess.get_file_as_string(save_path)) != OK or not j.data is Dictionary: return {}
	var d: Dictionary = j.data
	var at: Variant = d.get("at")
	if not (at is Array and at.size() == 2 and at.all(func(n): return n is float)): return {}
	var probe := Story.new(data_dir, lang)
	return d if probe.from_save(d.get("beat")) and probe.from_save(d.get("now")) else {}


func _keep() -> void:
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify({"now": story.to_save(), "beat": _snapshot, "at": [me.position.x, me.position.y]}))
	else: push_warning("The prologue could not be saved to " + save_path)


func start() -> void:
	story = Story.new(data_dir, lang)
	_built = ""
	_enter()


func _resume(saved: Dictionary) -> void:
	story.from_save(saved.now)
	if story.over():
		start()
		return
	_snapshot = saved.beat
	_built = ""
	_enter(Vector2(saved.at[0], saved.at[1]))


## Back to where this beat began, whatever was done since.
func go_back() -> void:
	story.from_save(_snapshot)
	_built = ""
	_enter()


# ─────────────────────────── getting on ───────────────────────────

func _fade(to: float, then: Callable) -> void:
	mode = "fade"
	_talk.visible = false; _prompt.visible = false; _objective.visible = to < 0.5
	_dark_to = to
	_after_dark = then


## Opens the beat the story is in. `resumed`: where the player stood when it was saved.
func _enter(resumed := Vector2.INF) -> void:
	var b := story.beat()
	if resumed == Vector2.INF: _snapshot = story.to_save()
	_idle = 0.0
	_objective.text = story.t(b.objective)
	var look := "%s %s" % [b.map, b.sky]
	var card: String = b.get("card", "") if resumed == Vector2.INF else ""
	if look == _built and card == "":
		world.refresh()
		world.cast()
		_dress()
		_keep()
		_open(b, resumed)
		return
	_fade(1.0, func():
		var was := me.position if is_instance_valid(me) else Vector2(b.get("at", [100, 100])[0], b.get("at", [100, 100])[1])
		var other_map := not _built.begins_with(b.map + " ")
		_built = look
		world.build(story)
		me = Person.new()
		me.id = "viriato"
		_dress()
		me.modulate = world.sky.tint
		world.depth.add_child(me)
		me.position = world.settle(resumed if resumed != Vector2.INF else (Vector2(b.at[0], b.at[1]) if b.has("at") else (_first_place(b.map) if other_map else was)))
		_safe = me.position
		_covers = world.map.get("cover", [])
		watch.ease_off = 0
		watch.post(world, story)
		_cam.limit_left = 0; _cam.limit_top = 0
		_cam.limit_right = int(world.size.x); _cam.limit_bottom = int(world.size.y)
		_cam.position = me.position
		_cam.reset_smoothing()
		_keep()
		if card == "": _open(b, resumed)
		else:
			var k := "card.%s." % card
			_page(_card, [[story.t(k + "title"), 50, INK, 1], [story.t(k + "when"), 27, RUST], [story.t(k + "text"), 33, INK], [" ", 8, DIM], [story.t("ui.card"), 22, DIM]])
			_to("card"))


## A shepherd's cloak, until he takes down the falcata.
func _dress() -> void:
	if story.v.has("armed"): me.dress("viriato", 0)
	else: me.dress(story.people.viriato.role, int(story.people.viriato.look))


## Where a map is first come upon, for a beat that names no place and is gone back to.
func _first_place(map: String) -> Vector2:
	for b in story.beats.values(): if b.map == map and b.has("at"): return Vector2(b.at[0], b.at[1])
	return world.size * 0.5


func _open(b: Dictionary, resumed: Vector2) -> void:
	if resumed == Vector2.INF and b.has("sound"): _sounds[b.sound].play()
	if resumed == Vector2.INF and b.has("say"): _speak([b.say], [])
	else:
		_dark_to = 0.0
		_to("walk")


func use(x: Dictionary) -> void:
	if x.has("actor") and world.people.has(x.actor):
		var p: Person = world.people[x.actor]
		p.left = me.position.x < p.position.x
		me.left = p.position.x < me.position.x
	if x.has("say"): _speak([x.say], x.get("do", []))
	else:
		story.apply(x.get("do", []))
		_changed()


func _speak(ids: Array, then: Array) -> void:
	_ids = ids.duplicate()
	_then = then
	_next_dialogue()


func _next_dialogue() -> void:
	if _ids.is_empty():
		_dark_to = 0.0
		story.apply(_then)
		_then = []
		_to("walk")
		_changed()
		return
	_speaking = _ids.pop_front()
	_lines = story.lines(_speaking)
	_line = -1
	_next_line()


func _next_line() -> void:
	_line += 1
	if _line < _lines.size():
		_to("say")
		_show_line(_lines[_line][0], _lines[_line][1])
	elif story.choices(_speaking).is_empty(): _next_dialogue()
	else:
		_to("choose")
		var first: Button
		for c in story.choices(_speaking):
			var b := _button(_options, story.t("%s.choice.%s" % [_speaking, c.id]), choose.bind(c), true)
			if not first: first = b
		_options.visible = true
		first.grab_focus()


func _show_line(who: String, text: String) -> void:
	for c in _options.get_children():
		_options.remove_child(c)
		c.queue_free()
	_options.visible = false
	_who.visible = who != ""
	_who.text = story.t("name." + who)
	_text.visible = true
	_text.text = text
	_text.add_theme_color_override("font_color", INK if who != "" else Color("c8c0b0"))


func choose(c: Dictionary) -> void:
	if mode != "choose" or _since < 0.25: return
	story.apply(c.do)
	_ids = c.get("then", []) + _ids
	_show_line("", "")
	_next_dialogue()


## Something was done: the world follows, and the story goes on if this was what it waited for.
func _changed() -> void:
	_idle = 0.0
	_safe = me.position
	if story.over():
		_keep()
		_end()
	elif story.advance(): _enter()
	else:
		world.refresh()
		world.cast()
		_keep()


# ─────────────────────────── keys and time ───────────────────────────

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("menu"):
		if mode == "walk": _pause()
		elif mode == "menu": _unpause()
	elif e.is_action_pressed("use") and not e.is_echo() and _since > 0.18:
		match mode:
			"say": _next_line()
			"card":
				if _since > 0.7: _open(story.beat(), Vector2.INF)
			"caught":
				if _since > 0.7: _let_go()
			"walk":
				if not _near.is_empty(): use(_near)


## Keys 1 to 3 answer as well.
func _input(e: InputEvent) -> void:
	if mode == "choose" and e is InputEventKey and e.pressed and not e.echo:
		var n: int = e.physical_keycode - KEY_1
		var c := story.choices(_speaking)
		if n >= 0 and n < c.size():
			choose(c[n])
			get_viewport().set_input_as_handled()
	if mode in ["title", "menu", "end", "choose", "missing"] and e.is_action_pressed("use") and not e.is_echo() and _since > 0.25:
		var b := get_viewport().gui_get_focus_owner() as Button
		if b:
			get_viewport().set_input_as_handled()
			b.pressed.emit()


func _process(dt: float) -> void:
	_since += dt
	_dark = move_toward(_dark, _dark_to, dt * 2.4)
	_black.color.a = _dark
	if mode == "fade" and is_equal_approx(_dark, _dark_to) and _after_dark.is_valid():
		var act := _after_dark
		_after_dark = Callable()
		act.call()
	if not is_instance_valid(me): return
	if mode == "walk": _walk(minf(dt, 0.05))
	_cam.position = _cam.position.lerp(me.position, minf(1.0, dt * 6.0))
	_listen(dt)
	_shade.modulate.a = lerpf(_shade.modulate.a, 0.7 + 0.3 * watch.alarm(), minf(1.0, dt * 4.0))
	_talk.offset_top = _talk.offset_bottom - maxf(150.0, _talk.get_combined_minimum_size().y)     # wrapped text makes the box grow but never shrink
	_marks.queue_redraw()
	_sky.queue_redraw()


func hidden() -> bool:
	return not Input.is_action_pressed("run") and _covers.any(func(c): return me.position.distance_to(Vector2(c[0], c[1])) < float(c[2]))


func _walk(dt: float) -> void:
	_idle += dt
	var dir := Input.get_vector("left", "right", "up", "down")
	var pace := RUN if Input.is_action_pressed("run") else SPEED
	if story.v.has("with_cumelius"): pace *= 0.9
	if dir != Vector2.ZERO: me.shift(world.settle(me.position + dir * pace * dt))
	world.follow(dt, me.position)
	world.see_through(me.position, dt)
	if not watch.men.is_empty():
		if watch.step(dt, world, me.position, hidden()):
			caught_times += 1
			_page(_card, [[story.t("caught"), 40, INK], [story.t("caught.sub"), 30, DIM], [" ", 8, DIM], [story.t("ui.again"), 24, RUST]])
			_fade(1.0, _to.bind("caught"))
			return
		_state.text = story.t("seen") if watch.alarm() >= 1.0 else (story.t("hidden") if hidden() else "")
	else: _state.text = ""
	_near = nearest()
	_prompt.text = "" if _near.is_empty() else "%s   %s" % [story.t("ui.next"), story.t("do." + _near.id)]


## Taken, and slipping away: back where something was last done, with everything done still done.
func _let_go() -> void:
	me.position = _safe
	world.trail.clear()
	_cam.position = me.position
	watch.ease_off += 1
	watch.back_to_rounds()
	_dark_to = 0.0
	_to("walk")


func place(x: Dictionary) -> Vector2:
	if x.has("actor"): return world.people[x.actor].position if world.people.has(x.actor) else Vector2.INF
	return Vector2(x.at[0], x.at[1])


func reach(x: Dictionary) -> float:
	return float(x.get("r", REACH))


func nearest() -> Dictionary:
	var best := {}
	var d := INF
	for x in story.open_things():
		var q := me.position.distance_to(place(x))
		if q < reach(x) and q < d:
			d = q
			best = x
	return best


func _listen(dt: float) -> void:
	var fire := 1000.0
	for f in world.fires: fire = minf(fire, f.distance_to(me.position))
	var stream := 1000.0
	for w in world.map.water:
		for i in w[0].size() - 1:
			stream = minf(stream, Geometry2D.get_closest_point_to_segment(me.position, Vector2(w[0][i][0], w[0][i][1]), Vector2(w[0][i + 1][0], w[0][i + 1][1])).distance_to(me.position))
	var quiet := mode in ["title", "end"]
	var loud := {"wind": 0.32, "rain": 0.55 if world.sky.get("falls", "") == "rain" else 0.0, "fire": 0.7 * clampf(1.0 - fire / 150.0, 0.0, 1.0), "stream": 0.4 * clampf(1.0 - stream / 170.0, 0.0, 1.0)}
	for s in loud:
		var p: AudioStreamPlayer = _sounds[s]
		p.volume_db = linear_to_db(maxf(0.001, move_toward(db_to_linear(p.volume_db), 0.0 if quiet else loud[s], dt * 0.5)))


# ─────────────────────────── drawn over the world ───────────────────────────

func _draw_marks() -> void:
	if mode != "walk": return
	var t := Time.get_ticks_msec() / 1000.0
	var half := Vector2(1600, 900) / ZOOM * 0.5
	var centre := _cam.get_screen_center_position()
	for x in story.open_things():
		var at := place(x)
		if at == Vector2.INF: continue
		var up := at + Vector2(0, (-44.0 if x.has("actor") else -26.0) + sin(t * 2.0))
		var off := up - centre
		if absf(off.x) < half.x - 6 and absf(off.y) < half.y - 6: _mark(up, 3.0 if x == _near else 2.0, INK if x == _near else Color(INK, 0.6))
		elif _idle > LOST_AFTER:
			var k := minf((half.x - 12) / maxf(1.0, absf(off.x)), (half.y - 12) / maxf(1.0, absf(off.y)))
			_mark(centre + off * k, 3.0, Color(RUST, 0.6 + 0.3 * sin(t * 3.0)))
	for m in watch.men:
		if m.notice > 0.02 or m.lost > 0.0:
			var at: Vector2 = m.p.position + Vector2(-8, -42)
			_marks.draw_rect(Rect2(at, Vector2(16, 2)), Color(0, 0, 0, 0.6))
			_marks.draw_rect(Rect2(at, Vector2(16.0 * (1.0 if m.lost > 0.0 else m.notice), 2)), RUST)


func _mark(at: Vector2, r: float, col: Color) -> void:
	_marks.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -r - 1), at + Vector2(r + 1, 0), at + Vector2(0, r + 1), at + Vector2(-r - 1, 0)]), Color(0, 0, 0, col.a * 0.7))
	_marks.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)]), col)


func _draw_sky() -> void:
	var falls: String = world.sky.get("falls", "")
	if falls == "": return
	var t := Time.get_ticks_msec() / 1000.0
	var shift := -_cam.get_screen_center_position() * ZOOM
	for i in 260 if falls == "rain" else 170:
		var h := float(hash(i * 7919) % 10007) / 10007.0
		var k := float(hash(i * 104729) % 10007) / 10007.0
		if falls == "rain":
			var p := Vector2(fposmod(h * 1700.0 + shift.x - t * 190.0, 1700.0) - 50.0, fposmod(k * 1000.0 + shift.y + t * (900.0 + 500.0 * h), 1000.0) - 50.0)
			_sky.draw_line(p, p + Vector2(-5, 24 + 16 * h), Color(0.75, 0.83, 0.90, 0.16 + 0.14 * h), 2.0)
		else:
			var p := Vector2(fposmod(h * 1700.0 + shift.x + sin(t * 0.7 + i) * 26.0 - t * 18.0, 1700.0) - 50.0, fposmod(k * 1000.0 + shift.y + t * (44.0 + 50.0 * h), 1000.0) - 50.0)
			_sky.draw_rect(Rect2(p, Vector2.ONE * (3.0 if h < 0.7 else 5.0)), Color(0.93, 0.95, 1.0, 0.55))
