class_name LabHud
extends CanvasLayer
## The lab's screens: choosing a battle, forming up, the battle, and the roll of everybody afterwards. It only shows things and
## says which button was pressed; LabMain does what they mean.

signal chosen(id: String, men: int)
signal pressed(action: String)
signal band_pressed(key: int)

const TITLE := preload("res://assets/fonts/cinzel-latin-700-normal.woff2")
const BODY := preload("res://assets/fonts/eb-garamond-latin-600-normal.woff2")
const PALE := Color("e9e2cc")
const FAINT := Color("b3ab92")
const FORMS := [["form:0", "Line"], ["form:1", "Compact"], ["form:2", "Loose"]]
const WIDTH := [["narrower", "Narrower (-)"], ["wider", "Wider (+)"]]
const FORMING := [["order:line", "One line"], ["order:deep", "Deep"], ["order:reserve", "With a reserve"], ["order:horns", "Horns"]]
const TURNS := [["turn_left", "Turn left (Q)"], ["turn_right", "Turn right (E)"], ["reset", "As they were"]]
const ORDERS := [["attack", "Attack nearest (C)"], ["hold", "Hold (V)"], ["follow", "Follow Viriato (Z)"], ["retreat", "Retreat (R)"]]
const MODE := [["viriato", "Play as Viriato (B)"], ["pause", "Pause (Space)"], ["leave", "End battle"]]
const HELP := {
	"forming": "Drag with the right button to draw the line you want: it faces the enemy, hold Ctrl for the other way. Click or drag a box to choose bands, a double click takes all of a kind, Shift adds, Ctrl+A takes everybody.",
	"battle": "Right click: go there, or attack the enemy under the pointer. Right drag: draw a line. 1-9 choose a band, Ctrl+A all. WASD and the wheel move the view.",
	"viriato": "WASD moves Viriato, Shift runs, left button strikes, right button blocks, F throws, Ctrl dodges. The bands still take 1-9, C, V, Z and R. B gives the view back.",
}
const FATES := {"standing": "Standing", "dead": "Dead", "fled": "Fled", "withdrew": "Withdrew"}
const HORSES := {"": "", "kept": "Horse kept", "killed": "Horse killed", "loose": "Horse ran loose"}
const KINDS := {"viriato": "Viriato", "espadeiro": "Swordsman", "lanceiro": "Spearman", "fundeiro": "Slinger", "ginete": "Lusitanian horseman", "legionario": "Legionary", "velite": "Veles", "equites": "Roman horseman"}

var scenarios: Array = []
var _id := ""
var _root: Control
var _menu: Control
var _about: VBoxContainer
var _play: Control
var _count: Label
var _say: Label
var _say_t := 0.0
var _help: Label
var _cards: HFlowContainer
var _bar: HFlowContainer
var _roll: Control
var _bands: Array = []
var _phase := ""


func setup(list: Array) -> void:
	scenarios = list
	if _id == "": _id = list[0].id
	if _root != null: _root.queue_free()
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = _theme()
	add_child(_root)
	_build_menu()
	_build_play()
	_roll = null


func _theme() -> Theme:
	var t := Theme.new()
	t.default_font = BODY
	t.default_font_size = 18
	for state: Array in [["normal", "262a24"], ["hover", "3a4034"], ["pressed", "6b5a2c"], ["hover_pressed", "7a6834"], ["disabled", "1c1f1b"]]:
		var box := _box(Color(state[1], 0.94), 10, 5)
		box.border_color = Color("7d7656")
		box.set_border_width_all(1)
		t.set_stylebox(state[0], "Button", box)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_stylebox("panel", "PanelContainer", _box(Color(0.07, 0.08, 0.07, 0.93), 22, 16))
	t.set_stylebox("panel", "Tree", _box(Color(0.05, 0.06, 0.05, 0.9), 6, 6))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]: t.set_color(c, "Button", PALE)
	t.set_color("font_color", "Label", PALE)
	t.set_color("font_color", "Tree", PALE)
	t.set_font("title_button_font", "Tree", BODY)
	t.set_constant("h_separation", "HFlowContainer", 6)
	t.set_constant("v_separation", "HFlowContainer", 6)
	return t


static func _box(c: Color, x: int, y: int) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = c
	b.content_margin_left = x
	b.content_margin_right = x
	b.content_margin_top = y
	b.content_margin_bottom = y
	b.set_corner_radius_all(3)
	return b


func _button(text: String, call: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE      # space pauses; it does not press the last button again
	b.pressed.connect(call)
	return b


func _label(text: String, size := 18, colour := PALE, wrap := 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	if wrap > 0.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = wrap
	return l


func _centre(what: Control) -> Control:
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.add_child(what)
	_root.add_child(c)
	return c


# ─────────────────────────── Choosing a battle ───────────────────────────

func _build_menu() -> void:
	var panel := PanelContainer.new()
	var all := VBoxContainer.new()
	all.add_theme_constant_override("separation", 14)
	panel.add_child(all)
	var title := _label("SENTINEL: Warfare Lab", 34)
	title.add_theme_font_override("font", TITLE)
	all.add_child(title)
	all.add_child(_label("A prototype of large battles. Nothing here touches a campaign.", 18, FAINT))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 28)
	all.add_child(row)
	var list := VBoxContainer.new()
	list.custom_minimum_size.x = 280
	row.add_child(list)
	var group := ButtonGroup.new()
	for s in scenarios:
		var b := _button(s.title, func() -> void:
			_id = s.id
			_describe())
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = s.id == _id
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		list.add_child(b)
	_about = VBoxContainer.new()
	_about.custom_minimum_size = Vector2(560, 0)
	_about.add_theme_constant_override("separation", 12)
	row.add_child(_about)
	var tongues := HBoxContainer.new()
	all.add_child(tongues)
	for code in LabText.LANGUAGES: tongues.add_child(_button(LabText.LANGUAGES[code], func() -> void: pressed.emit("lang:" + code)))
	_menu = _centre(panel)
	_describe()


func _describe() -> void:
	for c in _about.get_children():
		_about.remove_child(c)
		c.queue_free()
	for s in scenarios:
		if s.id != _id: continue
		var title := _label(s.title, 26)
		title.add_theme_font_override("font", TITLE)
		_about.add_child(title)
		_about.add_child(_label(s.about, 20, PALE, 560))
		_about.add_child(_label("How many people, both sides together?", 18, FAINT))
		var sizes := HBoxContainer.new()
		_about.add_child(sizes)
		for n in s.men:
			var b := _button(str(int(n)), func() -> void: chosen.emit(s.id, int(n)))
			b.custom_minimum_size = Vector2(110, 52)
			b.add_theme_font_size_override("font_size", 24)
			sizes.add_child(b)


func menu() -> void:
	fresh()
	_menu.visible = true
	_play.visible = false


## Another battle: nothing of the last one stays on the screen.
func fresh() -> void:
	_phase = ""
	if _roll != null: _roll.queue_free()
	_roll = null


# ─────────────────────────── Forming up, and the battle ───────────────────────────

func _build_play() -> void:
	_play = Control.new()
	_play.set_anchors_preset(Control.PRESET_FULL_RECT)
	_play.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_play.visible = false
	_root.add_child(_play)
	var top := VBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.offset_left = 16
	top.offset_top = 10
	top.offset_right = -16
	_play.add_child(top)
	_count = _label("", 20)
	_count.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_help = _label("", 17, PALE)
	_say = _label("", 22, Color("ffc98a"))
	_say.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for l in [_count, _help]:
		l.add_theme_stylebox_override("normal", _box(Color(0.05, 0.06, 0.05, 0.78), 10, 3))
		l.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	for l in [_count, _help, _say]:
		l.add_theme_constant_override("outline_size", 5)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
		top.add_child(l)
	var low := VBoxContainer.new()
	low.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	low.grow_vertical = Control.GROW_DIRECTION_BEGIN
	low.mouse_filter = Control.MOUSE_FILTER_IGNORE
	low.offset_left = 16
	low.offset_right = -16
	low.offset_bottom = -12
	_play.add_child(low)
	_cards = HFlowContainer.new()
	_bar = HFlowContainer.new()
	for f in [_cards, _bar]:
		f.mouse_filter = Control.MOUSE_FILTER_IGNORE
		low.add_child(f)


## "forming" | "battle" | "viriato"
func play(phase: String, sim: HybridSim) -> void:
	if phase == _phase: return
	_phase = phase
	_menu.visible = false
	_play.visible = true
	_help.text = HELP[phase]
	for c in _bar.get_children(): c.queue_free()
	var rows: Array = FORMING + TURNS + FORMS + WIDTH if phase == "forming" else ORDERS + FORMS + WIDTH + MODE
	for a in rows: _bar.add_child(_button(a[1], func() -> void: pressed.emit(a[0])))
	if phase == "forming":
		var go := _button("Begin the battle (Enter)", func() -> void: pressed.emit("begin"))
		go.add_theme_stylebox_override("normal", _box(Color("7a5a22"), 16, 5))
		_bar.add_child(go)
		_bar.add_child(_button("Choose another battle", func() -> void: pressed.emit("leave")))
	for c in _cards.get_children(): c.queue_free()
	_bands.clear()
	for sq in sim.lus_squads:
		var b := _button("", func() -> void: band_pressed.emit(sq.key))
		b.toggle_mode = true
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.custom_minimum_size.x = 168
		b.add_theme_font_size_override("font_size", 15)
		_cards.add_child(b)
		_bands.append([sq, b])


func sync(sim: HybridSim, paused: bool) -> void:
	var men := {"lus": 0, "rom": 0}
	for f in sim.fighters:
		if f.alive and not f.extracted: men[f.side] += 1
	_count.text = tr("Ours %d   Romans %d   %d fps") % [men.lus, men.rom, Engine.get_frames_per_second()] + ("   " + tr("PAUSED") if paused and _phase != "forming" else "")
	for pair in _bands:
		var sq: HybridSim.Squad = pair[0]
		var b: Button = pair[1]
		var n := sq.alive_count()
		b.disabled = n == 0
		b.set_pressed_no_signal(sq.selected and n > 0)
		b.text = "%d  %s\n%d/%d  %s" % [sq.key, band_name(sq.name), n, sq.members.size(), tr("Gone") if n == 0 else tr("Forming up again") if sq.ride != "" else tr(HybridHud.doing(sq))]


## "Spears 2": the word is translated, the number is not.
func band_name(said: String) -> String:
	var at := said.rfind(" ")
	return tr(said) if at < 0 or not said.substr(at + 1).is_valid_int() else tr(said.left(at)) + said.substr(at)


func say(text: String) -> void:
	_say.text = text
	_say_t = 4.0


func _process(dt: float) -> void:
	_say_t -= dt
	if _say_t <= 0.0 and _say != null: _say.text = ""


# ─────────────────────────── Afterwards ───────────────────────────

## Every band, and under it every man of it: what became of him, whom he killed, and his horse.
func roll(sim: HybridSim) -> void:
	_play.visible = false
	var panel := PanelContainer.new()
	var all := VBoxContainer.new()
	all.add_theme_constant_override("separation", 10)
	panel.add_child(all)
	var title := _label({"VICTORY": "Victory", "DEFEAT": "Defeat"}.get(str(sim.stats.verdict), "The battle was broken off"), 34)
	title.add_theme_font_override("font", TITLE)
	all.add_child(title)
	if str(sim.stats.get("reason", "")) != "": all.add_child(_label(str(sim.stats.reason), 20, FAINT))
	var tree := Tree.new()
	tree.custom_minimum_size = Vector2(1020, 560)
	tree.columns = 6
	tree.hide_root = true
	tree.column_titles_visible = true
	tree.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var heads := ["Band and man", "Kind", "What became of him", "Kills", "Wounds", "Horse"]
	for i in heads.size():
		tree.set_column_title(i, tr(heads[i]))
		tree.set_column_title_alignment(i, HORIZONTAL_ALIGNMENT_LEFT)
		tree.set_column_expand_ratio(i, [3, 2, 2, 1, 1, 2][i])
	all.add_child(tree)
	var people := sim.roll()
	var root := tree.create_item()
	for sq: HybridSim.Squad in [sim.hero_squad] + sim.lus_squads + sim.rom_squads:
		var men := people.filter(func(p): return p.band == sq.id)
		var row := tree.create_item(root)
		var sum := func(fate: String) -> int: return men.filter(func(p): return p.fate == fate).size()
		row.set_text(0, "%s: %s (%d)" % [tr("Ours") if sq.side == "lus" else tr("Romans"), band_name(sq.name), men.size()])
		row.set_text(2, tr("%d standing, %d dead, %d fled") % [sum.call("standing") + sum.call("withdrew"), sum.call("dead"), sum.call("fled")])
		row.set_text(3, str(men.reduce(func(n, p): return n + p.kills, 0)))
		row.set_custom_color(0, Color("cfe0a4") if sq.side == "lus" else Color("f0a08c"))
		row.collapsed = true
		for p in men:
			var line := tree.create_item(row)
			line.set_text(0, tr("No. %d") % p.id + (" (%s)" % tr("centurion") if p.officer else ""))
			line.set_text(1, tr(KINDS[p.kind]))
			line.set_text(2, tr(FATES[p.fate]))
			line.set_text(3, str(p.kills))
			line.set_text(4, "%d%%" % roundi((1.0 - p.hp / p.max_hp) * 100.0))
			line.set_text(5, tr(HORSES[p.horse]))
	var row := HBoxContainer.new()
	all.add_child(row)
	row.add_child(_button("Fight it again", func() -> void: pressed.emit("again")))
	row.add_child(_button("Choose another battle", func() -> void: pressed.emit("menu")))
	_roll = _centre(panel)
