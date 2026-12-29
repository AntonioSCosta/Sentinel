class_name VillageHud
extends CanvasLayer
## The village's whole interface (V0.10a): the place's name for a few seconds, one line saying how to leave, a prompt
## beside whatever the company stands next to, and, while someone is speaking, one panel: who they are, what they say and
## at most four answers. Nothing else is ever on screen: no stat bars, no portraits, no minimap, no lists.
##
## The answers are real buttons, so arrows, Enter, the mouse and the number keys all work. The cross (or Escape) ends the talk.

## An answer was picked (0-based).
signal chosen(index: int)
## The player closed the conversation without an answer.
signal dismissed
## The player wants to go: the button does what the key does.
signal leaving

const TITLE := preload("res://assets/fonts/cinzel-latin-700-normal.woff2")
const BODY := preload("res://assets/fonts/eb-garamond-latin-400-normal.woff2")
const BOLD := preload("res://assets/fonts/eb-garamond-latin-600-normal.woff2")
const INK := Color(0.93, 0.88, 0.77)
const BRONZE := Color(0.84, 0.69, 0.43)
const DIM := Color(0.68, 0.63, 0.53)
const OFF := Color(0.55, 0.51, 0.44)
const OUTLINE := Color(0.07, 0.06, 0.05, 0.92)
const WIDTH := 640.0
const BOTTOM := 44.0

var way_out: Button
var title: Label
var hint: Label
var prompt: Label
var panel: PanelContainer
var speaker: Label
var role: Label
var said: Label
var options: VBoxContainer
var _t := 0.0
var _picked := 0


func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	title = _label(root, TITLE, 32, INK, true)
	title.position = Vector2(30, 18)
	hint = _label(root, BODY, 18, Color(0.84, 0.81, 0.72), true)
	hint.position = Vector2(32, 62)
	way_out = Pane.button(root, "", leaving.emit, true, "", 16)
	way_out.name = "Leave"
	way_out.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	way_out.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	way_out.offset_right = -24
	way_out.offset_top = 20
	prompt = _label(root, BOLD, 21, INK, true)
	prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	prompt.offset_left = -420
	prompt.offset_right = 420
	prompt.offset_top = -96
	prompt.offset_bottom = -62
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.visible = false
	panel = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	panel.offset_bottom = -BOTTOM
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.custom_minimum_size.x = WIDTH
	panel.visible = false
	var hide_ := StyleBoxTexture.new()
	hide_.texture = preload("res://assets/vau/v_panel.png")
	hide_.set_texture_margin_all(12.0)
	hide_.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	hide_.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	hide_.content_margin_left = 26
	hide_.content_margin_right = 26
	hide_.content_margin_top = 17
	hide_.content_margin_bottom = 17
	panel.add_theme_stylebox_override("panel", hide_)
	panel.minimum_size_changed.connect(panel.reset_size)   # shrinks back for a shorter speech
	root.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	panel.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	box.add_child(head)
	speaker = _label(head, TITLE, 22, BRONZE)
	role = _label(head, BODY, 18, DIM)
	role.size_flags_vertical = Control.SIZE_SHRINK_END
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(gap)
	head.add_child(Pane.cross(func(): dismissed.emit(), ""))
	box.add_child(_rule(5, 11))
	said = _label(box, BODY, 22, INK)
	said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	said.custom_minimum_size.x = WIDTH - 52.0          # the panel measures its height from the wrapped text
	said.add_theme_constant_override("line_spacing", 1)
	box.add_child(_gap(12))
	options = VBoxContainer.new()
	options.add_theme_constant_override("separation", 1)
	box.add_child(options)


func _process(delta: float) -> void:
	_t += delta
	if _t > 6.0:
		var fade := clampf(1.0 - (_t - 6.0) / 1.6, 0.0, 1.0)
		title.modulate.a = fade
		hint.modulate.a = fade


func show_title(name_text: String, hint_text: String) -> void:
	title.text = name_text
	hint.text = hint_text
	title.modulate.a = 1.0
	hint.modulate.a = 1.0
	_t = 0.0


func set_prompt(text: String) -> void:
	prompt.text = text
	prompt.visible = text != "" and not panel.visible


## `opts`: [{label, note, enabled}]. A refused answer stays readable, with its reason at the end of the line.
func show_dialogue(who: String, what: String, text: String, opts: Array) -> void:
	if not panel.visible:
		_picked = maxi(0, opts.find_custom(func(o): return o.enabled))
	speaker.text = who
	role.text = what
	said.text = text
	for c in options.get_children():
		options.remove_child(c)
		c.queue_free()
	for i in opts.size():
		options.add_child(_answer(i, opts[i]))
	panel.visible = true
	prompt.visible = false
	move(0)


## Moves the choice up or down the answers.
func move(by: int) -> void:
	if options.get_child_count() > 0:
		(options.get_child(clampi(_picked + by, 0, options.get_child_count() - 1)) as Button).grab_focus()


## The answer that is lit.
func picked() -> int:
	return _picked


func close_dialogue() -> void:
	panel.visible = false


func _answer(i: int, o: Dictionary) -> Button:
	var b := Button.new()
	b.name = "Option%d" % (i + 1)
	b.custom_minimum_size.y = 31
	var bare := StyleBoxEmpty.new()
	var lit := StyleBoxFlat.new()                       # the choice: a bronze mark and a little more light
	lit.bg_color = Color(0.84, 0.69, 0.43, 0.11)
	lit.border_color = BRONZE
	lit.border_width_left = 2
	for st in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(st, bare)
	b.add_theme_stylebox_override("focus", lit)
	var line := HBoxContainer.new()
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 12
	line.offset_right = -10
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 11)
	b.add_child(line)
	var number := _label(line, BOLD, 18, BRONZE if o.enabled else OFF)
	number.text = str(i + 1)
	var label := _label(line, BODY, 20, INK if o.enabled else OFF)
	label.text = o.label
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var note := _label(line, BODY, 18, OFF)
	note.text = o.get("note", "")
	b.focus_entered.connect(func():
		_picked = i
		if o.enabled:
			label.add_theme_color_override("font_color", Color(1.0, 0.96, 0.86)))
	b.focus_exited.connect(func(): label.add_theme_color_override("font_color", INK if o.enabled else OFF))
	b.mouse_entered.connect(b.grab_focus)
	b.pressed.connect(func(): chosen.emit(i))
	return b


func _rule(above: int, below: int) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_top", above)
	m.add_theme_constant_override("margin_bottom", below)
	var r := ColorRect.new()
	r.color = Color(0.84, 0.69, 0.43, 0.28)
	r.custom_minimum_size.y = 1
	m.add_child(r)
	return m


func _gap(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	return c


## `over_world`: outlined, to be read against grass.
func _label(parent: Node, font: Font, size: int, colour: Color, over_world := false) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if over_world:
		l.add_theme_constant_override("outline_size", 6)
		l.add_theme_color_override("font_outline_color", OUTLINE)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l
