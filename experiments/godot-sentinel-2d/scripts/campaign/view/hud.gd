class_name Hud
extends Control
## PROVISIONAL contextual interface. Reads the state, never changes it: every button emits `command` and main.gd runs
## it through Commands. Panels appear only when they matter: the selected place (beside it on the map, SiteActions),
## the encounter waiting for you, the company when you open it.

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
var _field_row: HBoxContainer
var _toast: Label
var _toast_left := 0.0
var _field_key := ""
var _roster: CompanyPanel
var _window_key := ""   # what the open window was built from
var _strip: ResultStrip
var _spoils: SpoilsPanel
var _shade: ColorRect      # under an open window: the map, the campaign line and the field orders wait
var _was_paused := true    # what time was doing when the window opened
var _snap := {}   # taken while an encounter is pending; compared with the state once it closes
var _card: PanelContainer
var _card_id := ""
var _acts: SiteActions
var war: WarStrip
var advancing := false     ## the game runs on until something worth a decision happens
var dev := false           ## --dev: development choices stay visible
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
	_toast = _label(Vector2(8, 46), 14, GOLD)
	var back := StyleBoxFlat.new()   # it sits on the map: a few sentences need the same dark ground as the panels
	back.bg_color = Color(0.06, 0.055, 0.045, 0.86)
	back.set_content_margin_all(8)
	_toast.add_theme_stylebox_override("normal", back)
	_help = _label(Vector2(0, 0), 12, INK)
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var help_panel := _panel(Rect2(1152, 700, 432, 0))
	help_panel.name = "Help"
	help_panel.visible = false
	var help_row := Pane.row(help_panel)
	_help.reparent(help_row)
	_help.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	help_row.add_child(Pane.cross(toggle_help, ""))
	help_panel.resized.connect(func() -> void: help_panel.position.y = 846 - help_panel.size.y)
	var field := _panel(Rect2(1300, 852, 0, 0))
	field.get_theme_stylebox("panel").set_content_margin_all(4)
	_field_row = HBoxContainer.new()
	field.add_child(_field_row)
	field.resized.connect(func() -> void: field.position = Vector2(1592, 892) - field.size)
	_strip = ResultStrip.new()
	_strip.position = Vector2(16, 40)
	add_child(_strip)
	_card = _panel(Rect2(520, 220, 560, 0))
	_card.visible = false
	_acts = SiteActions.new()
	_acts.command.connect(func(n, a): command.emit(n, a))
	add_child(_acts)
	war = WarStrip.new()
	war.command.connect(func(n, a): command.emit(n, a))
	add_child(war)
	_shade = ColorRect.new()
	_shade.color = Color(0.03, 0.028, 0.02, 0.55)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.visible = false
	add_child(_shade)
	_roster = CompanyPanel.new()
	_spoils = SpoilsPanel.new()
	for w: Pane in [_roster, _spoils]:
		w.connect("command", func(n, a): command.emit(n, a))
		w.closed.connect(close_window)
		w.resized.connect(func(): w.position = Vector2(roundf(800.0 - w.size.x * 0.5), maxf(8.0, minf(roundf(478.0 - w.size.y * 0.5), 850.0 - w.size.y))))   # between the campaign line and the field orders
		w.visible = false
		add_child(w)
	_toast.move_to_front()   # what an order answered is read over the window that gave it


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
	var room := 420.0 if War.on(state) else 640.0   # the campaign line sits in the middle
	var wide := _toast.get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x > room
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wide else TextServer.AUTOWRAP_OFF
	_toast.custom_minimum_size.x = room if wide else 0.0
	_toast_left = maxf(4.0, text.length() * 0.055)   # a camp takes a few sentences: long enough to read them


## A new or loaded campaign starts without the last one's news on screen.
func start_over() -> void:
	_strip.visible = false
	_show_window(null)
	_toast_left = 0.0
	_snap = {}


func toggle_roster() -> void:
	if _roster.visible:
		close_window()
	else:
		open_window(_roster)


## The last battle's report and, while there is something to divide, the division.
func toggle_spoils() -> void:
	if _spoils.visible:
		close_window()
	else:
		open_window(_spoils)


## The window over the map, or null.
func window() -> Pane:
	return _roster if _roster.visible else (_spoils if _spoils.visible else null)


## One window at a time, and time holds while it is read.
func open_window(w: Pane) -> void:
	if window() == null:
		_was_paused = paused
	_show_window(w)
	paused = true
	_rebuild_window()


## Puts the window away and lets time go on as it was. Nothing in it is decided by closing it.
func close_window() -> void:
	if window() != null:
		_show_window(null)
		paused = _was_paused


func _show_window(w: Pane) -> void:
	if get_viewport().gui_is_dragging():
		get_viewport().gui_cancel_drag()   # what was in the hand stays where it was
	_roster.visible = w == _roster
	_spoils.visible = w == _spoils
	_shade.visible = w != null
	if w != null:
		_strip.visible = false


## Escape: closes what is on top, one thing at a time. False when nothing was open. A waiting encounter is not a window.
func close_top() -> bool:
	if get_viewport().gui_is_dragging():
		get_viewport().gui_cancel_drag()
	elif window() != null:
		close_window()
	elif war.reading():
		war.put_away()
	elif (get_node("Help") as Control).visible:
		toggle_help()
	elif _strip.visible:
		_strip.visible = false
	elif _acts.visible:
		command.emit("select", [""])
	else:
		return false
	return true


## Rebuilds what changed. Cheap labels every frame, panels with buttons only when their content key changes.
func refresh(delta: float) -> void:
	if state.is_empty():
		return
	_toast_left -= delta
	_toast.visible = _toast_left > 0.0
	_toast.size = _toast.custom_minimum_size   # shrinks back to the text; its height is only known once it is on screen
	_toast.position = Vector2(8, 46) if window() == null else Vector2(480, 856)
	if window() != null and not paused:
		_show_window(null)   # letting time run puts the window away
	_draw_top()
	_draw_chronicle()
	_refresh_field()
	# one panel at a time: the encounter card and the company panel take the place panel's room
	var open_place := "" if state.encounter.pending != null or window() != null else selected
	_acts.show_for(state, ctx, strings, "" if war.reading() else open_place, site_anchor, Rect2(8, 110, 1584, 694) if War.on(state) else Rect2(8, 44, 1584, 760))
	war.refresh(state, ctx, strings)
	_refresh_card()
	_refresh_strip(delta)
	if window() != null and _window_key != str(state.revision) + strings.locale:
		_rebuild_window()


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
	if ctx.scenario == "micro04":
		when = when.replace(":00", ":%02d" % int(fmod(state.hours, 1.0) * 60))
		if paused and state.encounter.pending == null:
			pace += "   [%s]" % strings.t("ui.key_space")
	_top.text = "%s   ·   %s   ·   %s" % [when, sky, pace]
	_help.text = strings.t("ui.help") + "\n" + strings.t("ui.atlas_keys")
	_company.text = status_line()


## One line, right of the top bar. Food and fatigue turn amber, then red, as they become a danger (P5: hunger and
## exhaustion are what make men desert); everything else stays quiet.
func status_line() -> String:
	var c: Dictionary = state.company
	var kind := ctx.region.kind_at(Region.cell_of(Vision.company_pos(state)))
	var days := int(float(c.food) / maxf(Company.food_per_day(state, ctx, kind), 0.1))
	var stance := strings.t("ui.stance.camped" if Company.camped(state, ctx) else "ui.stance." + str(c.stance))
	if ctx.scenario == "micro04":
		var remaining := float(c.busy_until) - float(state.hours)
		if remaining > 0:
			stance = strings.t("ui.stance.regroup", {"n": ceili(remaining * 60)}) if remaining < 1.0 else strings.t("ui.stance.busy", {"n": ceili(remaining)})
		elif c.stance == "march" and c.path.is_empty() and c.target == null:
			stance = strings.t("ui.stance.idle")
	var parts := PackedStringArray([stance,
		strings.t("ui.men", {"fit": Company.fit_count(state, ctx), "all": c.warriors.size()}),
		_warn(strings.t("ui.food", {"food": int(c.food), "days": days}), days <= 2, days <= 5)])
	if ctx.rules.has("valley"):
		var hurt := Interactions._wounded(state, ctx)
		if hurt:
			parts.append("[color=#ffad7b]" + strings.t("ui.wounded_march", {"n": hurt, "p": roundi(100 * (1.0 - ctx.rules.company.wounded_speed_factor))}) + "[/color]")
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


## Field orders, bottom right: rebuilt only when the language changes. The place itself is in SiteActions (V0.6).
func _refresh_field() -> void:
	var key := strings.locale + str(advancing) + str(Spoils.due(state, ctx))
	if _field_key == key:
		return
	_field_key = key
	for ch in _field_row.get_children():
		_field_row.remove_child(ch)
		ch.queue_free()
	_field_buttons()
	(_field_row.get_parent() as Control).set_deferred("size", Vector2.ZERO)   # shrink to the new buttons


## Field orders, bottom right: always there, a word each; "?" opens the keys.
func _field_buttons() -> void:
	if ctx.rules.has("war"):
		_button(_field_row, strings.t("ui.advance_on" if advancing else "ui.advance"), "advance")
	_button(_field_row, strings.t("ui.rest"), "rest")
	_button(_field_row, strings.t("ui.ambush"), "ambush")
	_button(_field_row, strings.t("ui.halt"), "halt")
	_button(_field_row, strings.t("ui.roster"), "roster")
	if Spoils.due(state, ctx):
		_button(_field_row, strings.t("ui.spoils"), "spoils").add_theme_color_override("font_color", GOLD)
	_button(_field_row, strings.t("ui.lang"), "lang")
	var q := _button(_field_row, "?", "")
	q.pressed.connect(toggle_help)


func _refresh_card() -> void:
	var req: Variant = state.encounter.pending
	if req == null:
		_card.visible = false
		_card_id = ""
		return
	var key: String = req.encounter_id + strings.locale
	if key != _card_id and window() != null:
		close_window()   # a new encounter interrupts: it closes the open window once
	_card.visible = window() == null   # reopened, the window covers the card instead of sharing the screen
	if key == _card_id:
		return
	_card_id = key
	for ch in _card.get_children():
		ch.queue_free()
	var box := VBoxContainer.new()
	_card.add_child(box)
	var them: Dictionary = req.sides[1]
	_text(box, strings.t("type." + str(req.encounter_type)), GOLD, 20)
	var fort: bool = req.encounter_type == "assalto-forte"
	if not fort and not req.site.get("village") is Dictionary:     # a place says it in its own lines
		_text(box, strings.t("ui.enc.initiative." + str(req.initiative)), INK, 15)
	_text(box, strings.t("ui.enc.fort.ours" if fort else "ui.enc.vs", {"ours": req.sides[0].at_start, "theirs": them.at_start,
		"party": strings.name_of(ctx, str(them.source.id))}))
	_text(box, strings.t("ui.enc.where", {"terrain": strings.t("terrain." + str(req.site.terrain)),
		"weather": strings.t("ui.weather." + str(req.weather.id)),
		"time": strings.t("time.night" if req.world_time.night else "time.day")}), DIM)
	if real_battle:
		_text(box, strings.t("ui.enc.ground", {"ground": strings.t("ground." + _ground(req))}), INK, 14)
		if _ground(req).begins_with("field"):
			_text(box, strings.t("ui.enc.land." + str(BattlefieldGenerator.spec_of(req).family)), DIM, 14)
	if them.cargo != null:
		_text(box, strings.t("ui.enc.cargo", {"food": them.cargo.get("food", 0), "silver": them.cargo.get("silver", 0)}), DIM)
	if real_battle:
		var mission := HybridCampaignAdapter.mission_for(req)
		if mission == "raid_extract":
			_text(box, strings.t("ui.enc.raid_objective", {"n": HybridCampaignAdapter.mission_requirement(req)}), GOLD, 14)
		elif mission == "hold_zone":
			_text(box, strings.t("ui.enc.hold_objective", {"n": HybridCampaignAdapter.mission_requirement(req)}), GOLD, 14)
		elif mission == "camp_assault":
			_text(box, strings.t("ui.enc.camp_objective", {"n": HybridCampaignAdapter.mission_requirement(req)}), GOLD, 14)
	for a in req.sides[0].get("allies", []):
		_text(box, strings.t("ui.enc.allies.warband" if a.id == "warband" else "ui.enc.allies", {"id": strings.name_of(ctx, a.id), "n": a.men}), GOLD, 14)
	if fort or req.site.get("village") is Dictionary:
		_place_lines(box, req)
	elif ctx.rules.has("valley") and real_battle:
		if req.initiative == "prepared":
			_text(box, strings.t("ui.enc.shock", {"n": ctx.rules.valley.shock}), GOLD, 16)
		if them.cargo != null:
			_text(box, strings.t("ui.enc.expect_guard"), INK, 14)
		elif req.encounter_type != "assalto-acampamento":
			_text(box, strings.t("ui.enc.break_patrol"), INK, 14)
	elif real_battle:
		_text(box, strings.t("ui.enc.real"), DIM, 12)
	else:
		_text(box, strings.t("ui.enc.adapter"), RED, 12)
	var row := HBoxContainer.new()
	box.add_child(row)
	if real_battle:
		# V0.7: Hybrid Combat V3 on the chosen ground; the previous engine stays as a labelled regression fallback.
		_button(row, strings.t("ui.enc.fight_real"), "fight_hybrid", [], HybridCampaignAdapter.ground_of(req) != "")
		if req.encounter_type != "assalto-acampamento" and dev:
			_button(row, strings.t("ui.enc.fight_legacy"), "fight")
		if req.encounter_type == "assalto-acampamento" and HybridCampaignAdapter.raid_possible(req):
			# V0.9b: the same praetor's camp, entered by night with the same company (no separate campaign).
			_text(box, strings.t("ui.enc.raid_hint"), INK, 13)
			var read := supply_text(strings, state.intel.known.get(str(req.sides[1].source.id), {}))
			if read != "":   # V0.9d: what the company can tell of the column's supplies, never the stores themselves
				_text(box, strings.t("ui.supply.line", {"what": read}), INK, 13)
			_button(row, strings.t("ui.enc.night_raid"), "fight_raid")
	else:
		_button(row, strings.t("ui.enc.fight"), "fight")
	var can_go: bool = req.conditions.withdrawal_allowed
	_button(row, strings.t("ui.enc.withdraw") if can_go else strings.t("ui.enc.no_withdraw"), "withdraw", [], can_go)


## R5B: what the company knows of the place before it commits itself: never the garrison itself, only what was last seen of it.
func _place_lines(box: VBoxContainer, req: Dictionary) -> void:
	var men := int(req.sides[1].at_start)
	if req.encounter_type == "assalto-forte":
		var known: Dictionary = state.intel.get("forts", {}).get(req.site.fort.id, {})
		men = int(known.get("garrison", 0))
		if known.is_empty():
			_text(box, strings.t("ui.enc.fort.unknown"), Color("ffad7b"), 14)
		else:
			_text(box, strings.t("ui.enc.fort.known", {"men": known.garrison, "days": known.food_days, "ago": int(float(state.hours) - float(known.h))}), INK, 14)
		_text(box, strings.t("ui.enc.fort.side." + str(req.site.fort.side)), DIM, 14)
		if req.site.fort.night:
			_text(box, strings.t("ui.enc.fort.night"), DIM, 14)
		_text(box, strings.t("ui.enc.fort.storm"), GOLD, 14)
		_text(box, strings.t("ui.enc.fort.burn"), GOLD, 14)
	else:
		var v: Dictionary = req.site.village
		_text(box, strings.t("ui.enc.village." + str(v.raid), {"id": strings.name_of(ctx, v.id)}), GOLD, 14)
		_text(box, strings.t("ui.enc.village.warned" if v.warned else "ui.enc.village.late"), INK, 14)
		if int(v.militia) > 0:
			_text(box, strings.t("ui.enc.village.militia", {"n": v.militia}), INK, 14)
		_text(box, strings.t("ui.enc.village.leave"), DIM, 14)
	if men > 0:
		_text(box, strings.t("ui.enc.odds." + odds(state, ctx, req, men)), INK, 14)


## What Viriato makes of the odds: his men as they are (trade, kit, wounds, heart) against so many Romans. "good" | "even" | "bad".
static func odds(state: Dictionary, ctx: SimContext, req: Dictionary, men: int) -> String:
	var ours := 0.0
	for w in state.company.warriors:
		if req.sides[0].warriors.any(func(r): return r.id == w.id):
			ours += Company.power(state, ctx, w)
	for a in req.sides[0].get("allies", []):
		ours += int(a.men) * float(ctx.rules.test_adapter.ally_power)
	var ratio := ours / maxf(1.0, men * float(ctx.rules.test_adapter.roman_power.legionario))
	return "good" if ratio >= 1.1 else ("even" if ratio >= 0.7 else "bad")


## The battlefield the request names (absent in requests frozen before V0.6: O Vau).
static func _ground(req: Dictionary) -> String:
	var bf: Variant = req.get("battlefield")
	if bf != null and bf.id == "field":     # R5A: the kind of land, and whether a road runs through it
		var spec := BattlefieldGenerator.spec_of(req)
		return "field." + str(spec.family) + ("" if spec.road.is_empty() else ".road")
	return "o_vau" if bf == null else str(bf.id)


func _rebuild_window() -> void:
	_window_key = str(state.revision) + strings.locale
	for w in [_roster, _spoils]:
		w.state = state
		w.ctx = ctx
		w.strings = strings
	window().call("rebuild")


## V3: the same ribbon after a location visit (the game passes the snapshot it took before the visit).
func show_result(before: Dictionary) -> void:
	_strip.show_chips(ResultStrip.summarize(before, state, ctx), strings, ctx)


## P4: snapshot while an encounter waits, then a short ribbon of what changed once it is closed (fought or withdrawn).
func _refresh_strip(delta: float) -> void:
	var pending: Variant = state.encounter.pending
	if pending != null and _snap.get("encounter_id", "") != pending.encounter_id:
		_snap = ResultStrip.snapshot(state)
	elif pending == null and not _snap.is_empty():
		var chips := ResultStrip.summarize(_snap, state, ctx)
		_strip.show_chips(chips, strings, ctx)
		if ctx.rules.has("war") and str(state.company.get("report", {}).get("encounter", "")) == str(_snap.encounter_id):
			_spoils.extra = chips.filter(func(ch): return not ch.key in ResultStrip.IN_REPORT)
			open_window(_spoils)   # a battle was fought: its report, with the spoils still to divide
		_snap = {}
	_strip.position.y = 110.0 if War.on(state) else 40.0   # below the campaign line
	_strip.relocalize(strings, ctx)
	_strip.tick(delta)


## V0.9d: a column's supplies as the company knows them ("" when nothing is known), with "(estimate)" when inferred.
static func supply_text(strings: Strings, known: Dictionary) -> String:
	var r: Dictionary = known.get("supply", {})
	if r.is_empty():
		return ""
	return strings.t("ui.supply." + str(r.id)) + ("" if r.sure else " " + strings.t("ui.supply.estimate"))
