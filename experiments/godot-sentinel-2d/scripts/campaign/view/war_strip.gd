class_name WarStrip
extends Control
## R2: what the campaign is about, always on the map and never in the way. One line under the top bar: how long until
## Vetilius (or the rains), what the band has become, and the three communities with how each stands. Hovering a name says
## whether it would hold today and why; clicking it selects the place. The same node shows the opening and the ending.

signal command(name: String, args: Array)

const INK := Color("ddd3b8")
const DIM := Color("9a917a")
const GOLD := Color("e3c167")
const RED := Color("d9604f")
const TINT := {"submitted": Color("c8463a"), "siege": Color("ff8a68"), "raid": Color("ff8a68"), "target": Color("ff8a68"),
	"reprisal": Color("f0a35e"), "levy": Color("f0a35e"), "offer": Color("f0a35e"), "ready": Color("e3c167"), "pact": Color("a7cf86"), "ask": Color("b8ae94")}

var _bar: PanelContainer
var _row: HBoxContainer
var _card: PanelContainer
var _key := ""
var _shown := ""       # the page on the card: "", "intro" or an ending id
var _page_id := ""
var _closed := ""      # the last page the player put away


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar = _panel(6)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 16)
	_bar.add_child(_row)
	_bar.resized.connect(func() -> void: _bar.position = Vector2(roundf(800.0 - _bar.size.x * 0.5), 44))
	_card = _panel(26)
	_card.resized.connect(func() -> void: _card.position = (Vector2(1600, 900) * 0.5 - _card.size * 0.5).round())
	_card.visible = false


## Whether a page covers the map.
func reading() -> bool:
	return _card.visible


func put_away() -> void:
	if _card.visible:
		_close(_page_id)


func reset() -> void:
	_closed = ""
	_key = ""


func refresh(state: Dictionary, ctx: SimContext, strings: Strings) -> void:
	visible = War.on(state)
	if not visible:
		return
	var page := ""
	if state.war.ending != null:
		page = str(state.war.ending.id)
	elif int(state.ticks) == 0:
		page = "intro"
	if page != _closed and page + strings.locale != _shown:
		_shown = page + strings.locale
		_page_id = page
		_card.visible = page != ""
		if page != "":
			_page(state, ctx, strings, page)
	var key := str([strings.locale, Clock.day_of(state.hours), War.IDS.map(func(id): return War.status(state, id)), War.stage(state),
		state.war.came, state.war.failures, state.war.hungry, state.intel.get("forts", {}), state.revision])
	if key == _key:
		return
	_key = key
	for ch in _row.get_children():
		_row.remove_child(ch)
		ch.queue_free()
	var w: Dictionary = state.war
	var d := Clock.day_of(state.hours)
	var left := maxi(0, (int(w.end) if w.came else int(w.arrive)) - d)
	var when := strings.t("war.strip.here" if w.came else ("war.strip.day" if left <= 1 else "war.strip.days"), {"n": left})
	_label(when, RED if w.came or left <= 4 else GOLD, _vetilius_tip(state, ctx, strings))
	_label(strings.t("war.stage." + War.STAGES[War.stage(state)]), DIM, strings.t("war.stage.tip"))
	for id in War.IDS:
		var st := War.status(state, id)
		var b := Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.text = "%s · %s" % [strings.name_of(ctx, id), strings.t("war.state." + st)]
		b.add_theme_font_size_override("font_size", 14)
		b.add_theme_color_override("font_color", TINT[st])
		b.add_theme_color_override("font_hover_color", Color("fff0cb"))
		b.tooltip_text = resolve_text(state, ctx, strings, id)
		b.pressed.connect(func(): command.emit("select", [id]))
		_row.add_child(b)
	_bar.reset_size()


## "If he came today, Vau would waver" and the reasons, or "" where the question is already settled.
static func resolve_text(state: Dictionary, ctx: SimContext, strings: Strings, id: String) -> String:
	if state.war.submitted.has(id):
		return ""
	var r := War.resolve_of(state, ctx, id)
	var gap := int(r.score) - int(r.need)
	var lines := PackedStringArray([strings.t("war.hold." + ("no" if gap < -8 else ("maybe" if gap < 0 else "yes")), {"name": strings.name_of(ctx, id)})])
	for p in r.parts:
		lines.append("%s %s" % [("+" if int(p[1]) >= 0 else "−") + str(absi(int(p[1]))), strings.t("war.part." + str(p[0]))])
	return "\n".join(lines)


func _vetilius_tip(state: Dictionary, ctx: SimContext, strings: Strings) -> String:
	if state.war.came:
		return strings.t("war.strip.tip_here", {"n": state.war.failures, "max": int(ctx.rules.war.failures_end),
			"hungry": state.war.hungry, "days": int(ctx.rules.war.hungry_days)})
	var known: Dictionary = state.intel.get("forts", {}).get("fort_alta", {})
	var stock := strings.t("war.strip.tip_nostock")
	if not known.is_empty():
		stock = strings.t("war.strip.tip_stock", {"men": known.garrison, "days": known.food_days, "ago": int(float(state.hours) - float(known.h))})
	return strings.t("war.strip.tip_before") + "\n" + stock


func _page(state: Dictionary, ctx: SimContext, strings: Strings, page: String) -> void:
	for ch in _card.get_children():
		_card.remove_child(ch)
		ch.queue_free()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	_card.add_child(box)
	var head := "war.intro." if page == "intro" else "war.end.%s." % page
	var good: bool = page == "intro" or state.war.ending.kind != "defeat"
	_text(box, strings.t(head + "title"), GOLD if good else RED, 28)
	_text(box, strings.t(head + "body"), INK, 17)
	if page == "intro":
		_text(box, strings.t("war.intro.hint"), GOLD, 16)
	else:
		var e: Dictionary = state.war.ending
		var names := func(ids: Array) -> String: return strings.t("war.end.none") if ids.is_empty() else ", ".join(ids.map(func(i): return strings.name_of(ctx, i)))
		_text(box, "\n".join([strings.t("war.end.sworn", {"list": names.call(e.pacts)}), strings.t("war.end.lost_to", {"list": names.call(e.submitted)}),
			strings.t("war.end.refused", {"n": e.refused}), strings.t("war.end.men", {"men": e.men, "fallen": e.fallen})]), DIM, 15)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	if page == "intro":
		_button(row, strings.t("war.intro.go"), _close.bind(page))
		_button(row, strings.t("ui.lang"), func(): command.emit("lang", []))
	else:
		_button(row, strings.t("war.end.again"), func(): command.emit("new_campaign", []))
		_button(row, strings.t("war.end.look"), _close.bind(page))
	_card.reset_size()


func _close(page: String) -> void:
	_closed = page
	_shown = ""
	_card.visible = false


func _panel(margin: int) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.066, 0.05, 0.97)
	sb.border_color = Color("5c4c32")
	sb.set_border_width_all(1)
	sb.set_content_margin_all(margin)
	p.add_theme_stylebox_override("panel", sb)
	add_child(p)
	return p


func _label(text: String, col: Color, tip: String) -> void:
	var l := Label.new()
	l.text = text
	l.tooltip_text = tip
	l.mouse_filter = Control.MOUSE_FILTER_STOP
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", col)
	_row.add_child(l)


func _text(box: VBoxContainer, text: String, col: Color, px: int) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 620
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	box.add_child(l)


func _button(row: HBoxContainer, text: String, run: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 16)
	b.pressed.connect(run)
	row.add_child(b)
