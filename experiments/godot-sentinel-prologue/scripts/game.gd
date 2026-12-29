class_name Prologue
extends Node
## Runs the prologue: title, cards, walking, speaking, being hunted, the end. What may happen is decided by Story, where one can
## walk by World, what soldiers and frightened people do by Danger; this node takes the keys, moves Viriato, shows the words
## and keeps the save.
## Arguments after `--`:  --lang=xx   --save=PATH   --data=DIR/

const ZOOM := 3.0
const SPEED := 64.0
const RUN := 104.0
const REACH := 32.0
const LOST_AFTER := 20.0       ## seconds without getting on before the edge of the screen points the way
const SHOWN := 7.0             ## how long the objective stays on the screen
const INK := Color("e9e0cc")
const DIM := Color("a89f8b")
const RUST := Color("c9834a")
const LOOPS := ["wind", "rain", "fire", "stream", "crowd", "crickets", "dread"]
const ONCE := ["horn", "alarm", "step", "clash", "shield", "sling", "thud", "thunder"]
const KEYS := {"left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT], "up": [KEY_W, KEY_UP], "down": [KEY_S, KEY_DOWN], "use": [KEY_E, KEY_ENTER, KEY_SPACE], "run": [KEY_SHIFT], "strike": [KEY_F, KEY_J], "menu": [KEY_ESCAPE]}

var story: Story
var world: World
var danger: Danger
var me: Person
var mode := "title"            ## title card say choose walk menu fell end missing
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
var _told := 0.0               ## seconds the objective has been there
var _since := 0.0              ## seconds in this mode
var _near := {}
var _held := 0.0               ## seconds the key has been down on something that takes time
var _blow := 0.0               ## until he can strike again
var _shake := 0.0
var _barks: Array = []         ## words over people's heads: {who, l: Label, left, far}
var _thunder := 9.0
var _flash := 0.0
var _taught := false           ## the key to strike was shown

var _cam: Camera2D
var _marks: Node2D
var _sky: Control
var _over: Control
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
	world.said.connect(func(who, key): bark(who, story.t("bark." + key)))
	danger = Danger.new()
	add_child(danger)
	_cam = Camera2D.new()
	_cam.zoom = Vector2.ONE * ZOOM
	add_child(_cam)
	_marks = Node2D.new()
	_marks.z_index = 20
	_marks.draw.connect(_draw_marks)
	add_child(_marks)
	_ui()
	for s in LOOPS + ONCE:
		var p := AudioStreamPlayer.new()
		p.stream = load("res://assets/%s.wav" % s)
		if s in LOOPS:
			p.stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			p.stream.loop_end = int(p.stream.get_length() * p.stream.mix_rate)
			p.volume_db = -60.0
			p.autoplay = true
		else: p.volume_db = {"step": -24.0, "clash": -13.0, "shield": -13.0, "sling": -12.0, "thud": -11.0, "thunder": -10.0}.get(s, -9.0)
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
	_over = Control.new()
	_over.set_anchors_preset(Control.PRESET_FULL_RECT)
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_over)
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
	_card.visible = m in ["card", "fell"]
	_menu.offset_left = 110 if m == "end" else 300      # the last page has two columns
	_menu.offset_right = -_menu.offset_left
	_menu.visible = m in ["title", "menu", "end", "missing"]
	_objective.visible = m in ["walk", "choose"] and _dark_to < 0.5
	_prompt.visible = m == "walk"
	_over.visible = m in ["walk", "say", "choose"]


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
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
		_page(_menu, [[story.t("ui.end.title"), 44, INK, 1]])
		_roster()
		_page_note(story.t("ui.end.fiction"))
		_page_note(story.t("ui.end.prototype"))
		_button(_menu, story.t("ui.restart"), start)
		_button(_menu, story.t("ui.quit"), _quit).grab_focus()
		_to("end"))


## Everybody by name: who is in the hills with him three years on, and what they are now; and who is not, and what became of them.
func _roster() -> void:
	var sides := HBoxContainer.new()
	sides.add_theme_constant_override("separation", 60)
	sides.alignment = BoxContainer.ALIGNMENT_CENTER
	_menu.add_child(sides)
	var here := story.with()
	var gone := story.survivors().filter(func(id): return id not in here and story.fate(id) != "") + ["arantonius"]
	for side in [["ui.end.with", here], ["ui.end.gone", gone]]:
		var col := VBoxContainer.new()
		col.custom_minimum_size.x = 660
		col.add_theme_constant_override("separation", 3)
		sides.add_child(col)
		_label(col, 26, RUST).text = story.t(side[0])
		var rows: Array = side[1].map(func(id): return [story.t("name." + id), epitaph(id)])
		if side[0] == "ui.end.with":
			if rows.is_empty(): rows.append(["", story.t("ui.end.nobody")])
			if int(story.v.get("others", 0)) > 0 or story.v.has("strangers_free"): rows.append([story.t("ui.end.strangers"), story.t("ui.end.strangers.text")])
			rows.append(["", story.t("ui.end.vow." + story.v.get("vow", "live"))])
		for r in rows:
			var l := _label(col, 23, INK if side[0] == "ui.end.with" else Color("b9b0a0"))
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.text = (r[0] + ".  " if r[0] != "" else "") + r[1]


## What became of somebody, in one line.
func epitaph(id: String) -> String:
	var f := story.fate(id)
	if f == "with": return story.t("later." + id) + (" " + story.t("later.scar") if story.v.has("scar." + id) and id != "apano" else "")
	if id == "arantonius": return story.t("end.arantonius")
	if f == "dead": return story.t("end.dead.night" if story.v.has("night." + id) else ("end.dead" if story.v.has("saw." + id) else "end.left"))
	if story.v.has("took." + id): return story.t("end.took")
	if f == "fled": return story.t("end.fled")
	return story.t("end.taken.seen" if story.v.has("camp_seen") else "end.taken")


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
	_told = 0.0
	var look := "%s %s" % [b.map, b.sky]
	var card: String = b.get("card", "") if resumed == Vector2.INF else ""
	if look == _built and card == "":
		world.refresh()
		world.cast()
		_dress()
		danger.post(world, story, me)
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
		world.follow(0.0, me.position)
		_clear_barks()
		danger.ease_off = 0
		danger.post(world, story, me)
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
		p.face(me.position)
		me.face(p.position)
	if x.has("bark"):
		var by: Person = world.people.get(x.get("by", x.get("actor", "")), me)
		bark(by, story.t("bark." + x.bark), 4.0)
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
			"fell":
				if _since > 0.7: _get_up()
			"walk":
				if not _near.is_empty() and not _near.has("hold"): use(_near)
	elif mode == "walk" and not e.is_echo() and (e.is_action_pressed("strike") or e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT): strike()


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
	_shake = maxf(0.0, _shake - dt)
	_cam.offset = Vector2(sin(_since * 61.0), cos(_since * 47.0)) * 5.0 * _shake
	_listen(dt)
	var hurt := 1.0 - float(story.hp("viriato")) / 3.0
	_shade.modulate = _shade.modulate.lerp(Color(1.0 + 4.0 * hurt, 1.0, 1.0, minf(1.0, 0.65 + 0.35 * danger.alarm() + 0.2 * hurt)), minf(1.0, dt * 4.0))
	_told += dt
	_objective.modulate.a = clampf(SHOWN - _told, 0.0, 1.0) if _idle < LOST_AFTER or danger.on() else 1.0
	_say_barks(dt)
	_talk.offset_top = _talk.offset_bottom - maxf(150.0, _talk.get_combined_minimum_size().y)     # wrapped text makes the box grow but never shrink
	_marks.queue_redraw()
	_sky.queue_redraw()


func hidden() -> bool:
	if Input.is_action_pressed("run"): return false
	if story.v.has("smothered") and story.v.b == "torches": return true
	return world.covered(me.position)


## Holding somebody up is slow, and so is being hurt.
func pace() -> float:
	var k := 1.0
	for id in story.with():
		if not world.people.has(id): continue
		k *= float(story.people[id].get("pace", 1.0)) if not story.people[id].has("pace_if") or story.holds(story.people[id].pace_if) else 1.0
		if story.hp(id) == 1: k *= 0.93
	return maxf(0.72, k)


func _walk(dt: float) -> void:
	_idle += dt
	_blow = maxf(0.0, _blow - dt)
	if _blow < 0.35 and me.pose == "strike": me.pose = ""
	var dir := Input.get_vector("left", "right", "up", "down")
	var speed := (RUN if Input.is_action_pressed("run") else SPEED) * pace()
	if dir != Vector2.ZERO:
		var was := int(me._step / 4.0)
		me.shift(world.settle(me.position + dir * speed * dt))
		_face = dir.normalized()
		if int(me._step / 4.0) != was:
			_sounds.step.pitch_scale = 0.9 + 0.2 * float(hash(int(me._step)) % 10) / 10.0
			_sounds.step.play()
	me.limp = story.hp("viriato") < 3
	world.player = me.position
	world.follow(dt, me.position)
	world.see_through(me.position, dt)
	_state.text = ""
	if danger.on():
		danger.step(dt, hidden())
		_hear()
		if mode != "walk": return
		if hidden(): _state.text = story.t("hidden" if danger.sweep() or danger.gait(me) == 0 else "hidden.moving")
		if story.advance(): return _enter()
	for x in story.open_things():
		if x.get("auto", false) and me.position.distance_to(place(x)) < reach(x): return use(x)
	_near = nearest()
	_hold(dt, dir)
	_prompt.text = "" if _near.is_empty() else story.t("ui.hold" if _near.has("hold") else "ui.next") + "   " + what(_near)
	if _near.is_empty() and danger.on() and not _taught and _foe_near():
		_prompt.text = story.t("ui.strike") + "   " + story.t("do.strike")


func what(x: Dictionary) -> String:
	return story.t("do." + x.get("label", x.id)).replace("{who}", story.called(x.get("who", "")))


func _foe_near() -> bool:
	return danger.men.any(func(m): return m.mode != "down" and m.p.position.distance_to(me.position) < 34.0)


## Things that take time are done with the key held down, and dropped by walking off.
func _hold(dt: float, dir: Vector2) -> void:
	if _near.is_empty() or not _near.has("hold") or dir != Vector2.ZERO or not Input.is_action_pressed("use") or _since < 0.2:
		if me.pose == "talk": me.pose = ""
		_held = 0.0
		return
	_held += dt
	me.pose = "talk"
	if _held >= takes(_near):
		_held = 0.0
		me.pose = ""
		use(_near)


func takes(x: Dictionary) -> float:
	return float(x.hold) * (0.45 if x.has("knife") and story.v.has("knife") else 1.0)


var _face := Vector2.RIGHT


func strike() -> void:
	if _blow > 0.0 or not danger.on(): return
	_blow = 0.75
	me.pose = "strike"
	var got := danger.strike(_face)
	if got == "": return
	_taught = true
	_shake = 0.12
	_sounds["shield" if got == "shield" else "thud"].play()


## What the soldiers and the frightened did in this step, made to be seen and heard.
func _hear() -> void:
	var all := danger.heard
	danger.heard = []
	for h in all:
		var who: Person = h[1]
		match h[0]:
			"call": bark(who, story.t("bark.%s.%s" % ["call" if h[2] == "free" else "held", who.id]), 2.6, true)
			"search": bark(who, _one_of("search"), 2.0)
			"lead": bark(me, _one_of("lead"), 1.8)
			"seen": bark(who, _one_of("roman"), 1.6); _sounds.shield.play()
			"wary": bark(who, _one_of("wary"), 1.8)
			"calm": bark(who, _one_of("calm"), 1.8)
			"held": if who.position.distance_to(me.position) < 260.0: bark(who, _one_of("grabbed"), 1.6)
			"hurt": bark(who, _one_of("hurt"), 1.8); _sounds.thud.play()
			"struck": _shake = 0.4; _sounds.thud.play()
			"clash": if who.position.distance_to(me.position) < 300.0 and not _sounds.clash.playing: _sounds.clash.play()
			"stone": _sounds.sling.play()
			"joined":
				bark(who, story.t("bark.joined"), 3.0)
				world.refresh()
				world.cast()
				_keep()
			"soldier_down", "down": if who.position.distance_to(me.position) < 300.0: _sounds.thud.play()
			"taken", "dead":
				_sounds.thud.play()
				story.v["saw." + who.id] = 1
				var near: Person = me
				for p in world.followers(): if near == me or p.position.distance_to(me.position) < near.position.distance_to(me.position): near = p
				bark(near, story.t("bark.lost_%s" % h[0]).replace("{who}", story.called(who.id)), 3.5)
				world.refresh()
				world.cast()
				_keep()
			"fell":
				_fell()
				return


func _one_of(kind: String) -> String:
	var n := 0
	while story.words.has("bark.%s.%d" % [kind, n]): n += 1
	return story.t("bark.%s.%d" % [kind, int(danger.clock * 10.0) % n])


## Struck down. History says that he lived, so he does: somebody stops to pull him up, and pays for it.
func _fell() -> void:
	story.v.fell = int(story.v.get("fell", 0)) + 1
	me.pose = "lie"
	_shake = 0.5
	_sounds.thud.play()
	var line: Array = story.with().filter(func(id): return world.people.has(id)).map(func(id): return world.people[id])      # at the shelter nobody follows, and still somebody gets up
	line.sort_custom(func(a, b): return a.position.distance_to(me.position) < b.position.distance_to(me.position))
	var grown := line.filter(func(p): return not story.people[p.id].has("child"))
	var lost: String = "" if line.is_empty() else (line if grown.is_empty() else grown)[0].id
	if lost != "":
		story.take(lost)
		story.v["took." + lost] = 1
	_page(_card, [[story.t("fell"), 40, INK], [story.t("fell.lost" if lost != "" else "fell.alone").replace("{who}", story.t("name." + lost)), 30, DIM], [" ", 8, DIM], [story.t("ui.again"), 24, RUST]])
	_fade(1.0, _to.bind("fell"))


func _get_up() -> void:
	story.v["hp.viriato"] = 2
	me.position = _safe
	me.pose = ""
	world.trail.clear()
	_cam.position = me.position
	danger.back_off()
	if story.beat().get("by", "") == "danger": story.v.torches_gone = 1     # they have what they came for
	_dark_to = 0.0
	_to("walk")
	_changed()


# ─────────────────────────── words over heads ───────────────────────────

## Somebody says something in passing. `far`: heard from outside the picture too, at its edge, with the name.
func bark(who: Person, text: String, secs := 3.0, far := false) -> void:
	for b in _barks.duplicate(): if b.who == who: _drop(b)
	var l := _label(_over, 25, INK)
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.reset_size()
	_barks.append({"who": who, "l": l, "left": secs, "far": far, "text": text})


func _drop(b: Dictionary) -> void:
	b.l.queue_free()
	_barks.erase(b)


func _clear_barks() -> void:
	for b in _barks.duplicate(): _drop(b)


func _say_barks(dt: float) -> void:
	for b in _barks.duplicate():
		if mode == "walk": b.left -= dt
		if b.left <= 0.0 or not is_instance_valid(b.who):
			_drop(b)
			continue
		var at: Vector2 = (b.who.position + Vector2(0, -44.0 * b.who.scale.y) - _cam.get_screen_center_position()) * ZOOM + Vector2(800, 450)
		var box := Rect2(30, 120, 1540, 660)
		var out: bool = not box.has_point(at)
		b.l.visible = not out or b.far
		if out and b.far:
			b.l.text = "%s: %s" % [story.t("name." + b.who.id), b.text]
			at = at.clamp(box.position, box.end)
		else: b.l.text = b.text
		b.l.reset_size()
		b.l.position = Vector2(clampf(at.x - b.l.size.x * 0.5, 20.0, 1580.0 - b.l.size.x), at.y - b.l.size.y).round()
		b.l.modulate = Color(1, 1, 1, clampf(b.left * 2.0, 0.0, 1.0)) if not out else Color(RUST * 1.2, clampf(b.left * 2.0, 0.0, 1.0))
	for i in _barks.size():     # one above the other when they would cover each other
		for j in i:
			if _barks[i].l.visible and _barks[j].l.visible and _barks[i].l.get_rect().intersects(_barks[j].l.get_rect()): _barks[i].l.position.y = _barks[j].l.position.y - 30.0


func place(x: Dictionary) -> Vector2:
	if x.has("actor"): return world.people[x.actor].position if world.people.has(x.actor) else Vector2.INF
	return Vector2(x.at[0], x.at[1])


func reach(x: Dictionary) -> float:
	return float(x.get("r", REACH))


func nearest() -> Dictionary:
	var best := {}
	var d := INF
	for x in story.open_things():
		if x.get("auto", false) or x.has("actor") and world.people.has(x.actor) and world.people[x.actor].busy: continue     # in somebody's hands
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
	var many := 0
	for id in world.people: if is_instance_valid(world.people[id]) and world.people[id].position.distance_to(me.position) < 260.0: many += 1
	var storm: bool = world.sky.get("falls", "") == "rain"
	var alarm := danger.alarm() if danger.on() else 0.0
	var loud := {"wind": 0.32, "rain": 0.5 if storm else 0.0, "fire": 0.7 * clampf(1.0 - fire / 150.0, 0.0, 1.0), "stream": 0.4 * clampf(1.0 - stream / 170.0, 0.0, 1.0),
		"crowd": (0.5 if danger.sweep() and danger.on() else 0.16) * clampf(many / 12.0, 0.0, 1.0) if world.sky.get("falls", "") != "snow" else 0.0,
		"crickets": 0.22 if world.sky.sky == 2 and not storm and world.sky.get("falls", "") == "" else 0.0,
		"dread": 0.55 * alarm + (0.12 if story.v.b in ["knife", "ditch"] else 0.0)}
	_sounds.crowd.pitch_scale = 1.22 if danger.sweep() and danger.on() else 1.0
	for s in loud:
		var p: AudioStreamPlayer = _sounds[s]
		p.volume_db = linear_to_db(maxf(0.001, move_toward(db_to_linear(p.volume_db), 0.0 if quiet else loud[s], dt * 0.5)))
	_flash = maxf(0.0, _flash - dt)
	if storm and not quiet:
		_thunder -= dt
		if _thunder < 0.7 and _thunder + dt >= 0.7: _flash = 0.22       # the light comes before the sound
		if _thunder <= 0.0:
			_sounds.thunder.play()
			_thunder = 13.0 + float(hash(int(_since * 100.0)) % 12)


# ─────────────────────────── drawn over the world ───────────────────────────

func _draw_marks() -> void:
	if mode != "walk": return
	var t := Time.get_ticks_msec() / 1000.0
	var half := Vector2(1600, 900) / ZOOM * 0.5
	var centre := _cam.get_screen_center_position()
	for x in story.open_things():
		var at := place(x)
		if at == Vector2.INF or x.get("auto", false): continue
		var up := at + Vector2(0, (-44.0 if x.has("actor") else -26.0) + sin(t * 2.0))
		var off := up - centre
		if absf(off.x) < half.x - 6 and absf(off.y) < half.y - 6: _mark(up, 3.0 if x == _near else 2.0, INK if x == _near else Color(INK, 0.6))
		elif _idle > LOST_AFTER:
			var k := minf((half.x - 12) / maxf(1.0, absf(off.x)), (half.y - 12) / maxf(1.0, absf(off.y)))
			_mark(centre + off * k, 3.0, Color(RUST, 0.6 + 0.3 * sin(t * 3.0)))
	for m in danger.men:
		if m.mode in ["go", "rest"] and not danger.sweep() and m.p.position.distance_to(me.position) < 300.0:      # which way he looks
			var fan := PackedVector2Array([m.p.position])
			for i in 9: fan.append(m.p.position + m.face.rotated((i - 4) * Danger.HALF_CONE / 4.0) * Vector2(1.0, 0.8) * 58.0)
			var warm := RUST if m.looks or m.lost > 0.0 or m.seek > 0.0 else INK
			_marks.draw_polygon(fan, PackedColorArray([Color(warm, 0.26)] + range(9).map(func(_i): return Color(warm, 0.0))))
		if m.mode != "down" and not danger.sweep() and (m.notice > 0.02 or m.lost > 0.0):
			var at: Vector2 = m.p.position + Vector2(-8, -42)
			_marks.draw_rect(Rect2(at, Vector2(16, 2)), Color(0, 0, 0, 0.6))
			_marks.draw_rect(Rect2(at, Vector2(16.0 * (1.0 if m.lost > 0.0 else m.notice), 2)), RUST if m.lost > 0.0 or m.looks else DIM)
	for s in danger.shots: _marks.draw_line(s[0].lerp(s[1], 0.7 - s[2] * 4.0), s[0].lerp(s[1], 1.0 - s[2] * 4.0), Color(0.9, 0.88, 0.8, 0.8), 1.0)
	for p in world.followers() + [me]:      # only wounds are marked: one drop for each
		for i in story.whole(p.id) - story.hp(p.id): _marks.draw_circle(p.position + Vector2(-3.0 + i * 5.0, -41.0 * p.scale.y), 1.6, Color("a83a2a"))
	if _held > 0.0 and not _near.is_empty():
		var at := me.position + Vector2(0, -46)
		_marks.draw_arc(at, 6.0, 0.0, TAU, 24, Color(0, 0, 0, 0.6), 3.0)
		_marks.draw_arc(at, 6.0, -PI * 0.5, -PI * 0.5 + TAU * minf(1.0, _held / takes(_near)), 24, INK, 2.0)


func _mark(at: Vector2, r: float, col: Color) -> void:
	_marks.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -r - 1), at + Vector2(r + 1, 0), at + Vector2(0, r + 1), at + Vector2(-r - 1, 0)]), Color(0, 0, 0, col.a * 0.7))
	_marks.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)]), col)


func _draw_sky() -> void:
	if _flash > 0.0: _sky.draw_rect(Rect2(0, 0, 1600, 900), Color(0.8, 0.88, 1.0, 0.28 * _flash / 0.22 * (0.4 + 0.6 * absf(sin(_flash * 40.0)))))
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
