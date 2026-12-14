class_name Hud
extends Control
## PROVISIONAL contextual interface. Reads the state, never changes it: every button emits `command` and main.gd runs
## it through Commands. Panels appear only when they matter: the place you stand at, the encounter waiting for you,
## the company when you open it.

signal command(name: String, args: Array)

const BG := Color(0.07, 0.075, 0.065, 0.92)
const INK := Color("ddd3b8")
const DIM := Color("9a917a")
const GOLD := Color("e3c167")
const RED := Color("c8463a")

var state: Dictionary
var ctx: SimContext
var strings: Strings
var speed := 2
var paused := "--atlas" in OS.get_cmdline_user_args()
var selected := ""
var real_battle := false   # true: "Fight" opens the real tactical battle; false: the labelled test adapter

var _top: Label
var _help: Label
var _company: Label
var _chronicle: Label
var _toast: Label
var _toast_left := 0.0
var _side: VBoxContainer
var _side_key := ""
var _roster: PanelContainer
var _roster_box: VBoxContainer
var _roster_rev := -1
var _card: PanelContainer
var _card_id := ""


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top = _label(Vector2(16, 12), 15, INK)
	_company = _label(Vector2(1152, 12), 14, INK)
	_chronicle = _label(Vector2(16, 796), 13, DIM)
	_toast = _label(Vector2(16, 772), 14, GOLD)
	var tag := _label(Vector2(1152, 866), 13, GOLD)
	tag.name = "AtlasKeys"
	_help = _label(Vector2(1152, 776), 12, DIM)
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_help.size.x = 432
	var side_panel := _panel(Rect2(1152, 100, 432, 0))
	_side = VBoxContainer.new()
	side_panel.add_child(_side)
	_roster = _panel(Rect2(40, 70, 1060, 690))
	var scroll := ScrollContainer.new()
	_roster.add_child(scroll)
	_roster_box = VBoxContainer.new()
	_roster_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_roster_box)
	_roster.visible = false
	_card = _panel(Rect2(330, 220, 560, 0))
	_card.visible = false


func _label(at: Vector2, size_px: int, col: Color) -> Label:
	var l := Label.new()
	l.position = at
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func _panel(r: Rect2) -> PanelContainer:
	var p := PanelContainer.new()
	p.position = r.position
	p.size = r.size
	var sb := StyleBoxFlat.new()
	sb.bg_color = BG
	sb.border_color = Color("4a4434")
	sb.set_border_width_all(1)
	sb.set_content_margin_all(12)
	p.add_theme_stylebox_override("panel", sb)
	add_child(p)
	return p


func _button(parent: Control, text: String, cmd: String, args: Array = [], enabled: bool = true) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = not enabled
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func(): command.emit(cmd, args))
	parent.add_child(b)
	return b


func _text(parent: Control, text: String, col: Color = INK, size_px: int = 13) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 400
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", col)
	parent.add_child(l)
	return l


func toast(text: String) -> void:
	_toast.text = text
	_toast_left = 4.0


func toggle_roster() -> void:
	_roster.visible = not _roster.visible
	_roster_rev = -1


## Rebuilds what changed. Cheap labels every frame, panels with buttons only when their content key changes.
func refresh(delta: float) -> void:
	if state.is_empty():
		return
	_toast_left -= delta
	_toast.visible = _toast_left > 0.0
	get_node("AtlasKeys").text = strings.t("ui.atlas_keys")
	_draw_top()
	_draw_chronicle()
	_refresh_side()
	_refresh_card()
	if _roster.visible and _roster_rev != int(state.revision):
		_rebuild_roster()


func _draw_top() -> void:
	var day := Clock.day_of(state.hours)
	var dt := Clock.date(ctx, day)
	var speeds: PackedStringArray = strings.t("ui.speed_names").split("|")
	var when := strings.t("ui.day", {"day": dt.day_of_month, "month": strings.t("month." + dt.month), "year": dt.year,
		"hour": "%02d" % int(Clock.hour_of(state.hours))})
	var sky := strings.t("ui.weather." + str(state.weather.id))
	if Clock.is_night(ctx, state.hours):
		sky += " · " + strings.t("ui.night")
	var pace := strings.t("ui.paused") if paused or state.encounter.pending != null else speeds[speed]
	_top.text = "%s   ·   %s   ·   %s" % [when, sky, pace]
	_help.text = strings.t("ui.help")
	var c: Dictionary = state.company
	var kind := ctx.region.kind_at(Region.cell_of(Vision.company_pos(state)))
	var per_day := Company.food_per_day(state, ctx, kind)
	_company.text = "%s — %s\n%s · %s\n%s · %s · %s" % [strings.t("ui.company"), strings.t("ui.stance." + str(c.stance)),
		strings.t("ui.men", {"fit": Company.fit_count(state, ctx), "all": c.warriors.size()}),
		strings.t("ui.food", {"food": int(c.food), "days": int(float(c.food) / maxf(per_day, 0.1))}),
		strings.t("ui.silver", {"n": c.silver}), strings.t("ui.fame", {"n": int(c.fame)}),
		strings.t("ui.rome", {"band": strings.t("band." + Rome.band(ctx, float(state.rome.attention)))})]
	_company.add_theme_color_override("font_color", RED if float(c.food) < per_day * 2.0 else INK)


func _draw_chronicle() -> void:
	var lines := PackedStringArray()
	var entries: Array = state.chronicle
	for i in range(maxi(0, entries.size() - 4), entries.size()):
		var e: Dictionary = entries[i]
		lines.append("%s  %s" % ["%02dh" % int(Clock.hour_of(e.h)), strings.chronicle(ctx, e)])
	_chronicle.text = "\n".join(lines)


## The side panel shows the place you stand at, else the selected one; with no place, what you can do in the field.
func _refresh_side() -> void:
	var here := Company.settlement_here(state, ctx, Vision.company_pos(state))
	var focus: String = here.get("id", "")
	if focus == "" and selected != "":
		focus = selected
	var key := "%s|%d|%s|%s" % [focus, int(state.revision), state.company.stance, strings.locale]
	if focus != "":
		var s := Settlements.by_id(state, focus)
		if not s.is_empty():
			key += "|%d|%d|%s" % [int(s.food), int(s.volunteers), s.raid != null]
		else:
			key += "|%s" % str(state.intel.get("forts", {}).get(focus, {}).get("h", -1))
	if key == _side_key:
		return
	_side_key = key
	for ch in _side.get_children():
		ch.queue_free()
	if focus == "":
		_field_actions()
		return
	var site: Dictionary = ctx.region.sites[focus]
	_text(_side, "%s — %s" % [strings.name_of(ctx, focus), strings.t("kind." + str(site.kind))], GOLD, 16)
	var at_it: bool = not here.is_empty() and here.id == focus or Vision.company_pos(state).distance_to(ctx.region.site_pos(focus)) <= 1.0
	match site.kind:
		"village", "castro":
			_settlement_panel(Settlements.by_id(state, focus), at_it)
		"fort":
			_fort_panel(focus)
		_:
			_text(_side, strings.t("ui.here") if at_it else strings.t("ui.far"), DIM)
	_field_actions()


func _settlement_panel(s: Dictionary, at_it: bool) -> void:
	_text(_side, "%s · %s" % [strings.t("posture." + str(s.posture)), strings.t("ui.situation." + str(s.situation))])
	_text(_side, strings.t("ui.families", {"n": s.families, "food": int(s.food)}), DIM)
	if int(s.volunteers) > 0:
		_text(_side, strings.t("ui.volunteers", {"n": s.volunteers}), GOLD)
	if s.raid != null:
		_text(_side, strings.t("ui.raid", {"kind": strings.t("raid." + str(s.raid.kind))}), RED)
	if not at_it:
		_text(_side, strings.t("ui.far"), DIM)
		return
	var price := Settlements.food_price(ctx, s, state.company)
	var row := HBoxContainer.new()
	_side.add_child(row)
	_button(row, strings.t("ui.recruit"), "recruit", [s.id])
	_button(row, strings.t("ui.buy", {"price": "%.1f" % (price * 5.0) if price >= 0.0 else "—"}), "buy", [s.id], price >= 0.0)
	var row2 := HBoxContainer.new()
	_side.add_child(row2)
	_button(row2, strings.t("ui.sell"), "sell", [s.id], price >= 0.0)
	_button(row2, strings.t("ui.give"), "give", [s.id])


func _fort_panel(id: String) -> void:
	var known: Dictionary = state.intel.get("forts", {}).get(id, {})
	if not known.is_empty():
		_text(_side, strings.t("ui.garrison", {"men": known.garrison, "days": known.food_days,
			"ago": int(float(state.hours) - float(known.h))}), DIM)
	var near := Vision.company_pos(state).distance_to(ctx.region.site_pos(id)) <= float(ctx.rules.company.scout_km)
	_button(_side, strings.t("ui.scout"), "scout", [id], near)


func _field_actions() -> void:
	var row := HBoxContainer.new()
	_side.add_child(row)
	_button(row, strings.t("ui.rest"), "rest")
	_button(row, strings.t("ui.ambush"), "ambush")
	_button(row, strings.t("ui.halt"), "halt")
	_button(row, strings.t("ui.roster"), "roster")


func _refresh_card() -> void:
	var req: Variant = state.encounter.pending
	_card.visible = req != null
	if req == null:
		_card_id = ""
		return
	var key: String = req.encounter_id + strings.locale
	if key == _card_id:
		return
	_card_id = key
	for ch in _card.get_children():
		ch.queue_free()
	var box := VBoxContainer.new()
	_card.add_child(box)
	var them: Dictionary = req.sides[1]
	_text(box, strings.t("type." + str(req.encounter_type)), GOLD, 20)
	_text(box, strings.t("ui.enc.initiative." + str(req.initiative)), INK, 15)
	_text(box, strings.t("ui.enc.vs", {"ours": req.sides[0].at_start, "theirs": them.at_start,
		"party": strings.name_of(ctx, str(them.source.id))}))
	_text(box, strings.t("ui.enc.where", {"terrain": strings.t("terrain." + str(req.site.terrain)),
		"weather": strings.t("ui.weather." + str(req.weather.id)),
		"time": strings.t("time.night" if req.world_time.night else "time.day")}), DIM)
	if them.cargo != null:
		_text(box, strings.t("ui.enc.cargo", {"food": them.cargo.get("food", 0), "silver": them.cargo.get("silver", 0)}), DIM)
	if real_battle:
		_text(box, strings.t("ui.enc.real"), DIM, 12)
	else:
		_text(box, strings.t("ui.enc.adapter"), RED, 12)
	var row := HBoxContainer.new()
	box.add_child(row)
	_button(row, strings.t("ui.enc.fight_real" if real_battle else "ui.enc.fight"), "fight")
	var can_go: bool = req.conditions.withdrawal_allowed
	_button(row, strings.t("ui.enc.withdraw") if can_go else strings.t("ui.enc.no_withdraw"), "withdraw", [], can_go)


func _rebuild_roster() -> void:
	_roster_rev = int(state.revision)
	for ch in _roster_box.get_children():
		ch.queue_free()
	_text(_roster_box, strings.t("ui.roster"), GOLD, 18)
	var spare := Company.spare_items(state, ctx)
	for w in state.company.warriors:
		var row := HBoxContainer.new()
		_roster_box.add_child(row)
		var kit := PackedStringArray()
		for slot in w.equipment:
			var it := Company.item(state, w.equipment[slot])
			if not it.is_empty():
				kit.append(strings.t("item." + str(it.kind)))
		var hurt := "" if Company.is_fit(ctx, w) else " · " + strings.t("ui.wounded")
		var from := "" if str(w.origin) == "" else " · " + strings.name_of(ctx, str(w.origin))
		var l := _text(row, "%s — %s, %s · %s · %s · %s%s\n   %s%s" % [w.name, strings.t("arch." + str(w.archetype)),
			strings.t("rank." + Company.rank(ctx, w).id), strings.t("trait." + str(w.trait)),
			strings.t("ui.hp", {"n": int(w.health)}), strings.t("ui.morale", {"n": int(w.morale)}), hurt,
			", ".join(kit), from],
			INK if Company.is_fit(ctx, w) else RED, 13)
		l.custom_minimum_size.x = 640
		_button(row, strings.t("ui.group", {"n": w.group}), "group", [w.id, int(w.group) % int(ctx.rules.company.max_groups) + 1])
		if not spare.is_empty():
			var mb := MenuButton.new()
			mb.text = strings.t("ui.equip")
			for i in spare.size():
				mb.get_popup().add_item(strings.t("item." + str(spare[i].kind)), i)
			var ids := spare.map(func(it): return it.id)
			mb.get_popup().id_pressed.connect(func(i): command.emit("equip", [w.id, ids[i]]))
			row.add_child(mb)
	if not state.company.fallen.is_empty():
		var names := PackedStringArray()
		for f in state.company.fallen:
			names.append("%s (%s)" % [f.name, strings.name_of(ctx, str(f.origin))])
		_text(_roster_box, strings.t("ui.fallen", {"names": ", ".join(names)}), DIM, 13)
	_button(_roster_box, strings.t("ui.close"), "roster")
