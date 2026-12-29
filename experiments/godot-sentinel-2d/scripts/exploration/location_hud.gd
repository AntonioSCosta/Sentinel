class_name LocationHud
extends CanvasLayer
## Quiet, text-only HUD for a location scene: title, controls, discovery count, context prompt, a short note card and
## the end card. No minimap, no quest log and no floating markers. English only.

const INK := Color(0.90, 0.86, 0.75)
const DIM := Color(0.70, 0.67, 0.59)
const OUTLINE := Color(0.07, 0.06, 0.05, 0.92)

var title: Label
var subtitle: Label
var title_note: Label
var hint: Label
var counter: Label
var prompt: Label
var note_panel: PanelContainer
var note_title: Label
var note_text: Label
var end_layer: Control
var end_title: Label
var end_lines: Label

var _title_time := 0.0
var _note_time := 0.0


func _ready() -> void:
	layer = 10
	_build()


func _process(delta: float) -> void:
	if title != null and title.visible:
		_title_time += delta
		if _title_time > 5.0:
			var fade := clampf(1.0 - (_title_time - 5.0) / 1.6, 0.0, 1.0)
			for l: Label in [title, subtitle, title_note]:
				l.modulate.a = fade
			if fade <= 0.0:
				for l: Label in [title, subtitle, title_note]:
					l.visible = false
	elif hint != null and hint.visible:     # the keys are read once, then the place is left alone
		hint.modulate.a = move_toward(hint.modulate.a, 0.0, delta / 1.6)
	if note_panel != null and note_panel.visible:
		_note_time -= delta
		if _note_time <= 0.0:
			note_panel.visible = false


func show_title(main: String, sub: String, note: String) -> void:
	title.text = main
	subtitle.text = sub
	title_note.text = note
	for l: Label in [title, subtitle, title_note]:
		l.visible = true
		l.modulate.a = 1.0
	_title_time = 0.0


func set_discoveries(found: int, total: int) -> void:
	counter.text = tr("DISCOVERIES  %d / %d") % [found, total]


func set_prompt(text: String) -> void:
	prompt.text = text
	prompt.visible = not text.is_empty()


func show_note(label_text: String, body: String, already_read: bool) -> void:
	note_title.text = tr(label_text).to_upper() + (tr("   · READ BEFORE") if already_read else "")
	note_text.text = body
	note_panel.visible = true
	_note_time = 7.0


func show_end(heading: String, exit_line: String, found_this_visit: int, found_total: int, total: int) -> void:
	note_panel.visible = false
	prompt.visible = false
	hint.visible = false
	counter.visible = false
	for l: Label in [title, subtitle, title_note]:
		l.visible = false
	end_title.text = heading
	end_lines.text = tr("%s\n\nDiscoveries this visit: %d\nRead in the ruins: %d of %d\n\nThe visit is closed.") % [
		exit_line, found_this_visit, found_total, total]
	end_layer.visible = true


func set_ui_visible(value: bool) -> void:
	visible = value


func _build() -> void:
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	title = _label(root, "OXTHRACA", 32, INK)
	title.position = Vector2(28, 20)
	subtitle = _label(root, "", 15, DIM)
	subtitle.position = Vector2(30, 60)
	title_note = _label(root, "", 12, Color(0.62, 0.60, 0.53))
	title_note.position = Vector2(30, 82)

	hint = _label(root, "WASD / arrows: move   Shift: run   Wheel: zoom   E: interact   Esc: close", 12,
		Color(0.68, 0.66, 0.59, 0.9))
	hint.position = Vector2(30, 108)

	counter = _label(root, "", 13, Color(0.80, 0.77, 0.66))
	counter.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	counter.offset_left = -300
	counter.offset_top = 26
	counter.offset_right = -30
	counter.offset_bottom = 50
	counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	prompt = _label(root, "", 16, INK)
	prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	prompt.offset_left = -420
	prompt.offset_top = -154
	prompt.offset_right = 420
	prompt.offset_bottom = -126
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.visible = false

	note_panel = PanelContainer.new()
	note_panel.name = "Note"
	note_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	note_panel.offset_left = -340
	note_panel.offset_top = -118
	note_panel.offset_right = 340
	note_panel.offset_bottom = -20
	note_panel.visible = false
	note_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.052, 0.045, 0.88)
	style.border_color = Color(0.42, 0.39, 0.32, 0.55)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	note_panel.add_theme_stylebox_override("panel", style)
	root.add_child(note_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	note_panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	margin.add_child(box)
	note_title = _label(box, "", 13, Color(0.88, 0.83, 0.69))
	note_text = _label(box, "", 13, DIM)
	note_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note_text.custom_minimum_size = Vector2(644, 0)

	end_layer = Control.new()
	end_layer.name = "EndCard"
	end_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	end_layer.visible = false
	end_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(end_layer)
	var shade := ColorRect.new()
	shade.color = Color(0.035, 0.035, 0.032, 0.80)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	end_layer.add_child(shade)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	end_layer.add_child(centre)
	var end_box := VBoxContainer.new()
	end_box.add_theme_constant_override("separation", 14)
	centre.add_child(end_box)
	end_title = _label(end_box, "", 30, INK)
	end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_lines = _label(end_box, "", 14, DIM)
	end_lines.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_lines.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	end_lines.custom_minimum_size = Vector2(660, 0)

	set_discoveries(0, 0)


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

