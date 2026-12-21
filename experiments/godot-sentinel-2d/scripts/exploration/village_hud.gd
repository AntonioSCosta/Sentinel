class_name VillageHud
extends CanvasLayer
## The village's whole interface (V0.10a): the place's name for a few seconds, one line saying how to leave, a prompt
## beside whatever the company stands next to, and, while someone is speaking, one panel with what they say and at most
## four things to answer. Nothing else is ever on screen: no stat bars, no minimap, no lists.

const INK := Color(0.90, 0.86, 0.75)
const DIM := Color(0.70, 0.67, 0.59)
const OFF := Color(0.52, 0.50, 0.45)
const OUTLINE := Color(0.07, 0.06, 0.05, 0.92)

var title: Label
var hint: Label
var prompt: Label
var panel: PanelContainer
var speaker: Label
var said: Label
var options: VBoxContainer
var _t := 0.0


func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	title = _label(root, "", 30, INK)
	title.position = Vector2(28, 20)
	hint = _label(root, "", 13, Color(0.68, 0.66, 0.59, 0.9))
	hint.position = Vector2(30, 62)
	prompt = _label(root, "", 17, INK)
	prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	prompt.offset_left = -420
	prompt.offset_right = 420
	prompt.offset_top = -92
	prompt.offset_bottom = -62
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.visible = false
	panel = PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	panel.offset_left = -360
	panel.offset_right = 360
	panel.offset_top = -250
	panel.offset_bottom = -34
	panel.visible = false
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.052, 0.045, 0.9)
	style.border_color = Color(0.42, 0.39, 0.32, 0.55)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	panel.add_theme_stylebox_override("panel", style)
	root.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 9)
	margin.add_child(box)
	speaker = _label(box, "", 14, Color(0.88, 0.83, 0.69))
	said = _label(box, "", 16, INK)
	said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	said.custom_minimum_size = Vector2(676, 0)
	options = VBoxContainer.new()
	options.add_theme_constant_override("separation", 4)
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


## `opts`: [{label, enabled}]. Choosing is by number key; the panel never lists more than four.
func show_dialogue(who: String, text: String, opts: Array) -> void:
	speaker.text = who.to_upper()
	said.text = text
	for c in options.get_children():
		options.remove_child(c)
		c.queue_free()
	for i in opts.size():
		var l := _label(options, "%d   %s" % [i + 1, opts[i].label], 15, INK if opts[i].enabled else OFF)
		l.name = "Option%d" % (i + 1)
	panel.visible = true
	prompt.visible = false


func close_dialogue() -> void:
	panel.visible = false


func _label(parent: Node, text: String, size: int, colour: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	l.add_theme_constant_override("outline_size", maxi(4, size / 3))
	l.add_theme_color_override("font_outline_color", OUTLINE)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l
