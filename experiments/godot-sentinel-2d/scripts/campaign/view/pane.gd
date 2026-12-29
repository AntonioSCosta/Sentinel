class_name Pane
extends PanelContainer
## R4: what every window over the map has in common: one look, a title row, and one way out, the cross at the top right.
## Closing never decides anything: whatever a window offers is still there when it is opened again.

signal closed

const INK := Color("ddd3b8")
const DIM := Color("a89e86")
const GOLD := Color("e3c167")
const RED := Color("e0705f")
const GREEN := Color("a7cf86")

var box: VBoxContainer


func _init() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.075, 0.072, 0.058, 0.985)
	sb.border_color = Color("6b5636")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(16)
	add_theme_stylebox_override("panel", sb)
	box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	add_child(box)


## Empties the window for a rebuild. The old controls leave the tree at once, so sizes and searches never see them.
func clear() -> void:
	for ch in box.get_children():
		box.remove_child(ch)
		ch.queue_free()


## The title row: text on the left, whatever the caller adds, the cross on the right.
func head(title: String, tip: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	text(row, title, GOLD, 20)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	row.add_child(cross(func(): closed.emit(), tip))
	return row


static func cross(on_close: Callable, tip: String) -> Button:
	var b := Button.new()
	b.name = "Close"
	b.text = "×"
	b.flat = true
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(30, 30)
	b.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	b.add_theme_font_size_override("font_size", 24)
	b.add_theme_color_override("font_color", DIM)
	b.add_theme_color_override("font_hover_color", Color("fff0cb"))
	b.pressed.connect(on_close)
	return b


static func text(parent: Control, what: String, col: Color, size_px: int, width := 0.0) -> Label:
	var l := Label.new()
	l.text = what
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	if width > 0.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = width
	parent.add_child(l)
	return l


## A word that explains itself when pointed at.
static func hint(l: Label, tip: String) -> Label:
	l.tooltip_text = tip
	l.mouse_filter = Control.MOUSE_FILTER_STOP
	l.mouse_default_cursor_shape = Control.CURSOR_HELP
	l.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return l


static func button(parent: Control, what: String, on_press: Callable, enabled := true, tip := "", size_px := 14) -> Button:
	var b := Button.new()
	b.text = what
	b.disabled = not enabled
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	raise_(b, size_px)
	if on_press.is_valid():
		b.pressed.connect(on_press)
	parent.add_child(b)
	return b


## The look of something that can be pressed.
static func raise_(b: Button, size_px := 14) -> void:
	b.add_theme_font_size_override("font_size", size_px)
	var fill := {"normal": Color(0.2, 0.165, 0.1), "hover": Color(0.32, 0.25, 0.14), "pressed": Color(0.45, 0.34, 0.16),
		"hover_pressed": Color(0.45, 0.34, 0.16), "disabled": Color(0.12, 0.115, 0.095)}
	for st in fill:
		var sb := StyleBoxFlat.new()
		sb.bg_color = fill[st]
		sb.set_corner_radius_all(3)
		sb.content_margin_left = 9
		sb.content_margin_right = 9
		sb.content_margin_top = 3
		sb.content_margin_bottom = 4
		b.add_theme_stylebox_override(st, sb)


static func row(parent: Control, gap := 8) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", gap)
	parent.add_child(r)
	return r


## A list that scrolls inside `area`; returns the column to fill.
static func scroller(parent: Control, area: Vector2, gap := 4) -> VBoxContainer:
	var s := ScrollContainer.new()
	s.custom_minimum_size = area
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(s)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", gap)
	s.add_child(col)
	return col


static func signed(n: float) -> String:
	return ("+" if n > 0 else "−" if n < 0 else "") + str(absi(roundi(n)))
