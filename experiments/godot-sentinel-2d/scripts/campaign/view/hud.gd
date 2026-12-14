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
var _company: RichTextLabel
var _chronicle: Label
var _side_panel: PanelContainer
var _field_row: HBoxContainer
var _toast: Label
var _toast_left := 0.0
var _side: VBoxContainer
var _side_key := ""
var _roster: CompanyPanel
var _roster_rev := -1
var _strip: ResultStrip
var _snap := {}   # taken while an encounter is pending; compared with the state once it closes
var _card: PanelContainer
var _card_id := ""
var _acts: SiteActions
var site_anchor := Vector2(-1, -1)   ## screen position of the selected site, set by the game each frame


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# V0.4: the map fills the window under one thin top bar; panels float over it only while they matter.
	var cover := ColorRect.new()
	cover.color = Color("12130f")
	cover.size = Vector2(1600, 40)
	add_child(cover)
	_top = _label(Vector2(16, 12), 15, INK)
	_company = RichTextLabel.new()
	_company.bbcode_enabled = true
	_company.fit_content = true
	_company.scroll_active = false
	_company.autowrap_mode = TextServer.AUTOWRAP_OFF
	_company.position = Vector2(600, 11)
	_company.size = Vector2(984, 24)
	_company.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_company.add_theme_font_size_override("normal_font_size", 14)
	_company.add_theme_color_override("default_color", INK)
	_company.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_company)
	var chron := _panel(Rect2(8, 820, 0, 0))
	chron.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chron.get_theme_stylebox("panel").set_content_margin_all(6)
	_chronicle = Label.new()
	_chronicle.add_theme_font_size_override("font_size", 12)
	_chronicle.add_theme_color_override("font_color", DIM)
	chron.add_child(_chronicle)
	chron.resized.connect(func() -> void: chron.position.y = 892 - chron.size.y)
	_toast = _label(Vector2(16, 48), 14, GOLD)
	_help = _label(Vector2(0, 0), 12, INK)
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var help_panel := _panel(Rect2(1152, 700, 432, 0))
	help_panel.name = "Help"
	help_panel.visible = false
	_help.reparent(help_panel)
	help_panel.resized.connect(func() -> void: help_panel.position.y = 846 - help_panel.size.y)
	_side_panel = _panel(Rect2(1152, 52, 432, 0))
	_side = VBoxContainer.new()
	_side_panel.add_child(_side)
	var field := _panel(Rect2(1300, 852, 0, 0))
	field.get_theme_stylebox("panel").set_content_margin_all(4)
	_field_row = HBoxContainer.new()
	field.add_child(_field_row)
	field.resized.connect(func() -> void: field.position = Vector2(1592, 892) - field.size)
	_roster = CompanyPanel.new()
	_roster.position = Vector2(40, 60)
	_roster.command.connect(func(n, a): command.emit(n, a))
	add_child(_roster)
	_roster.visible = false
	_strip = ResultStrip.new()
	_strip.position = Vector2(16, 40)
	add_child(_strip)
	_card = _panel(Rect2(520, 220, 560, 0))
	_card.visible = false
	_acts = SiteActions.new()
	_acts.command.connect(func(n, a): command.emit(n, a))
	add_child(_acts)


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
	_strip.visible = false   # the company panel covers the same band of screen
	_roster_rev = -1


## Rebuilds what changed. Cheap labels every frame, panels with buttons only when their content key changes.
func refresh(delta: float) -> void:
	if state.is_empty():
		return
	_toast_left -= delta
	_toast.visible = _toast_left > 0.0
	_draw_top()
	_draw_chronicle()
	_refresh_side()
	_acts.show_for(state, ctx, strings, selected if site_anchor.x >= 0.0 else "", site_anchor, Rect2(8, 44, 1584, 760))
	_refresh_card()
	_refresh_strip(delta)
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
	_help.text = strings.t("ui.help") + "\n" + strings.t("ui.atlas_keys")
	_company.text = status_line()


## One line, right of the top bar. Food and fatigue turn amber, then red, as they become a danger (P5: hunger and
## exhaustion are what make men desert); everything else stays quiet.
func status_line() -> String:
	var c: Dictionary = state.company
	var kind := ctx.region.kind_at(Region.cell_of(Vision.company_pos(state)))
	var days := int(float(c.food) / maxf(Company.food_per_day(state, ctx, kind), 0.1))
	var parts := PackedStringArray([strings.t("ui.stance." + str(c.stance)),
		strings.t("ui.men", {"fit": Company.fit_count(state, ctx), "all": c.warriors.size()}),
		_warn(strings.t("ui.food", {"food": int(c.food), "days": days}), days <= 2, days <= 5)])
	var tired := int(c.get("fatigue", 0.0))
	if tired >= 30:
		parts.append(_warn(strings.t("ui.fatigue", {"n": tired}), tired >= 70, true))
	if Company.load_factor(state, ctx) < 1.0:
		parts.append(_warn(strings.t("ui.load"), false, true))
	parts.append_array([strings.t("ui.silver", {"n": c.silver}), strings.t("ui.fame", {"n": int(c.fame)}),
		strings.t("ui.rome", {"band": strings.t("band." + Rome.band(ctx, float(state.rome.attention)))})])
	return "   ·   ".join(parts)


func _warn(text: String, danger: bool, caution: bool) -> String:
	if danger:
		return "[color=#%s]%s[/color]" % [RED.to_html(false), text]
	if caution:
		return "[color=#%s]%s[/color]" % [GOLD.to_html(false), text]
	return text


func toggle_help() -> void:
	var h: Control = get_node("Help")
	h.visible = not h.visible


func _draw_chronicle() -> void:
	var lines := PackedStringArray()
	var entries: Array = state.chronicle
	for i in range(maxi(0, entries.size() - 3), entries.size()):
		var e: Dictionary = entries[i]
		lines.append("%s  %s" % ["%02dh" % int(Clock.hour_of(e.h)), strings.chronicle(ctx, e)])
	_chronicle.text = "\n".join(lines)


## The side panel shows the place you stand at, else the selected one; with no place, what you can do in the field.
func _refresh_side() -> void:
	var here := Company.settlement_here(state, ctx, Vision.company_pos(state))
	var focus: String = here.get("id", "")
	if focus == "" and selected != "":
		focus = selected
	var key := "%s|%d|%s|%s|%d" % [focus, int(state.revision), state.company.stance, strings.locale,
		int(state.intel.get("next_rumour", 0))]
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
		_side.remove_child(ch)
		ch.queue_free()
	for ch in _field_row.get_children():
		_field_row.remove_child(ch)
		ch.queue_free()
	_field_buttons()
	(_field_row.get_parent() as Control).set_deferred("size", Vector2.ZERO)   # shrink to the new buttons
	_side_panel.visible = focus != ""
	_side_panel.set_deferred("size", Vector2(432, 0))
	if focus == "":
		return
	var site: Dictionary = ctx.region.sites[focus]
	_text(_side, "%s — %s" % [strings.name_of(ctx, focus), strings.t("kind." + str(site.kind))], GOLD, 16)
	if not Exploration.knows(state, focus):
		_text(_side, strings.t("ui.rumoured"), DIM)
		_field_actions()
		return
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
	_identity(s)
	_text(_side, "%s · %s" % [strings.t("posture." + str(s.posture)), strings.t("ui.situation." + str(s.situation))])
	_text(_side, strings.t("ui.families", {"n": s.families, "food": int(s.food)}), DIM)
	if int(s.volunteers) > 0:
		_text(_side, strings.t("ui.volunteers", {"n": s.volunteers}), GOLD)
	if s.raid != null:
		_text(_side, strings.t("ui.raid", {"kind": strings.t("raid." + str(s.raid.kind))}), RED)
	if not at_it:
		_text(_side, strings.t("ui.far"), DIM)
		return
	# V3: the actions live in the panel beside the site on the map (SiteActions); the less common trades stay here.
	var price := Settlements.food_price(ctx, s, state.company)
	var row := HBoxContainer.new()
	_side.add_child(row)
	_button(row, strings.t("ui.sell"), "sell", [s.id], price >= 0.0)
	_button(row, strings.t("ui.give"), "give", [s.id])


## Who these people are (P2): trade, chief, what the place is to the band, what it needs, who it gives.
func _identity(s: Dictionary) -> void:
	var ident := Settlements.identity(ctx, s)
	var prof := Settlements.profile(ctx, s.id)
	_text(_side, "%s · %s" % [strings.t("office." + str(ident.office)), strings.t("ui.id.chief",
		{"name": ident.chief.name, "trait": strings.t("chief_trait." + str(ident.chief.trait))})], INK, 12)
	_text(_side, strings.t("role." + str(s.id)), DIM, 12)
	var recruits := PackedStringArray()
	for a in prof.get("recruits", []):
		if not recruits.has(strings.t("arch." + str(a))):
			recruits.append(strings.t("arch." + str(a)))
	var notes := PackedStringArray([strings.t("ui.id.needs", {"need": strings.t("need." + str(prof.get("needs", "")))}),
		strings.t("ui.id.recruits", {"list": ", ".join(recruits)})])
	var pm := float(prof.get("price_mult", 1.0))
	if pm < 1.0:
		notes.append(strings.t("ui.id.cheap"))
	elif pm > 1.0:
		notes.append(strings.t("ui.id.dear"))
	if prof.get("haven", false):
		notes.append(strings.t("ui.id.haven"))
	_text(_side, " · ".join(notes), GOLD, 12)


func _fort_panel(id: String) -> void:
	var known: Dictionary = state.intel.get("forts", {}).get(id, {})
	if not known.is_empty():
		_text(_side, strings.t("ui.garrison", {"men": known.garrison, "days": known.food_days,
			"ago": int(float(state.hours) - float(known.h))}), DIM)
	var weak := str(ctx.rules.get("fort_profiles", {}).get(id, {}).get("weak_point", ""))
	if weak != "":
		_text(_side, strings.t("ui.fort.weak." + weak), GOLD, 12)
	# Watching the fort (and, at the camp, breaking the prisoners' pen) is in the panel beside the site.


## What we have heard, under the place's own panel (V0.4: no permanent panel for it).
func _field_actions() -> void:
	var heard: Array = state.intel.get("rumours", [])
	if not heard.is_empty():
		_text(_side, strings.t("ui.rumours"), GOLD, 13)
		for r in heard.slice(maxi(0, heard.size() - 4)):
			_text(_side, "· " + strings.chronicle(ctx, {"code": "rumour_" + str(r.kind), "args": r.args}), DIM, 11)


## Field orders, bottom right: always there, a word each; "?" opens the keys.
func _field_buttons() -> void:
	_button(_field_row, strings.t("ui.rest"), "rest")
	_button(_field_row, strings.t("ui.ambush"), "ambush")
	_button(_field_row, strings.t("ui.halt"), "halt")
	_button(_field_row, strings.t("ui.roster"), "roster")
	var q := _button(_field_row, "?", "")
	q.pressed.connect(toggle_help)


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
	if real_battle:
		_button(row, strings.t("ui.enc.fight_hybrid"), "fight_hybrid")
	var can_go: bool = req.conditions.withdrawal_allowed
	_button(row, strings.t("ui.enc.withdraw") if can_go else strings.t("ui.enc.no_withdraw"), "withdraw", [], can_go)


func _rebuild_roster() -> void:
	_roster_rev = int(state.revision)
	_roster.state = state
	_roster.ctx = ctx
	_roster.strings = strings
	_roster.rebuild()


## V3: the same ribbon after a location visit (the game passes the snapshot it took before the visit).
func show_result(before: Dictionary) -> void:
	_strip.show_chips(ResultStrip.summarize(before, state, ctx), strings, ctx)


## P4: snapshot while an encounter waits, then a short ribbon of what changed once it is closed (fought or withdrawn).
func _refresh_strip(delta: float) -> void:
	var pending: Variant = state.encounter.pending
	if pending != null and _snap.get("encounter_id", "") != pending.encounter_id:
		_snap = ResultStrip.snapshot(state)
	elif pending == null and not _snap.is_empty():
		_strip.show_chips(ResultStrip.summarize(_snap, state, ctx), strings, ctx)
		_snap = {}
	_strip.relocalize(strings, ctx)
	_strip.tick(delta)
