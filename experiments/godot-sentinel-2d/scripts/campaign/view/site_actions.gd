class_name SiteActions
extends PanelContainer
## Contextual action panel: a compact row of icon buttons beside the selected site on the map,
## not a sidebar. The actions and whether they are open come from `Interactions.available` (the rules); this node only
## draws them: a small drawn icon and a short English label, the reason on hover, the place's story only when asked
## ("?"). The `command` signal ("act", [site, action]) stays.

signal command(name: String, args: Array)

const INK := Color("ddd3b8")
const DIM := Color("9a917a")
const GOLD := Color("e3c167")

var site := ""
var _key := ""
var _info := false
var _row: HBoxContainer
var _note: Label


func _ready() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.077, 0.072, 0.052, 0.97)
	sb.border_color = Color("806341")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(5)
	add_theme_stylebox_override("panel", sb)
	var box := VBoxContainer.new()
	add_child(box)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	box.add_child(_row)
	_note = Label.new()
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size.x = 300
	_note.add_theme_font_size_override("font_size", 11)
	_note.add_theme_color_override("font_color", DIM)
	box.add_child(_note)
	visible = false


## Rebuilds when the site, the state or the language changed; then sits beside `anchor` (screen px), kept on screen.
func show_for(state: Dictionary, ctx: SimContext, strings: Strings, id: String, anchor: Vector2, limit: Rect2) -> void:
	var actions := Interactions.available(state, ctx, id) if id != "" else []
	visible = not actions.is_empty()
	if not visible:
		site = ""
		return
	var key := "%s|%d|%s|%d|%s|%s" % [id, int(state.revision), strings.locale, int(Clock.hour_of(state.hours)), _info,
		state.encounter.pending != null]
	if key != _key or id != site:
		if id != site:
			_info = false
		site = id
		_key = key
		_build(actions, state, ctx, strings)
	reset_size()
	var at := anchor + Vector2(22, -size.y * 0.5)
	if at.x + size.x > limit.end.x:
		at.x = anchor.x - 22 - size.x   # flip to the left of the site near the sidebar
	position = Vector2(clampf(at.x, limit.position.x, limit.end.x - size.x), clampf(at.y, limit.position.y, limit.end.y - size.y))


func _style_button(button: Button) -> void:
	for key in ["normal","disabled","hover","pressed","hover_pressed"]:
		var panel := StyleBoxFlat.new()
		panel.bg_color = Color("28241a") if key == "normal" else (Color("181813") if key == "disabled" else Color("50391e"))
		panel.set_corner_radius_all(2)
		panel.set_content_margin_all(6)
		button.add_theme_stylebox_override(key,panel)
		button.add_theme_color_override("font_" + key + "_color", Color("918570") if key == "disabled" else Color("f6dd9c"))
	button.add_theme_color_override("font_color", INK)

func _build(actions: Array, state: Dictionary, ctx: SimContext, strings: Strings) -> void:
	for ch in _row.get_children():
		ch.queue_free()
	for a in actions:
		var b := Button.new()
		b.text = strings.t("act." + str(a.id))
		b.icon = ActionIcons.texture(str(a.icon))
		b.disabled = not a.enabled
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 12)
		b.tooltip_text = _tip(a, state, ctx, strings)
		var act: String = a.id
		b.pressed.connect(func(): command.emit("act", [site, act]))
		_style_button(b)
		_row.add_child(b)
	var q := Button.new()
	q.text = "?"
	q.focus_mode = Control.FOCUS_NONE
	q.toggle_mode = true
	q.button_pressed = _info
	q.pressed.connect(_toggle_info)
	_style_button(q)
	_row.add_child(q)
	_note.visible = _info
	if _info:
		var lines := PackedStringArray()
		if strings.has("place." + site) and strings.t("place." + site) != "":
			lines.append(strings.t("place." + site))
		elif strings.has("role." + site):
			lines.append(strings.t("role." + site))
		var era := str(Locations.spec(ctx, site).get("era", ""))
		if era != "":
			lines.append(strings.t("era." + era))
		_note.text = "\n".join(lines)


func _toggle_info() -> void:
	_info = not _info
	_key = ""


func _tip(a: Dictionary, state: Dictionary, ctx: SimContext, strings: Strings) -> String:
	var args := {}
	match str(a.id):
		"treat":
			args = {"silver": ctx.rules.services.treat_silver}
		"ask":
			args = {"silver": ctx.rules.services.ask_silver}
		"smith":
			args = {"item": strings.t("item." + Interactions.smith_item(state, ctx, site)),
				"silver": Interactions.smith_price(state, ctx, site)}
	var tip := strings.t("act.tip." + str(a.id), args)
	return tip if a.enabled else "%s — %s" % [tip, strings.t("why." + str(a.why))]
