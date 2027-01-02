class_name Hud
extends Control
## PROVISIONAL contextual interface. Reads the state, never changes it: every button emits `command` and main.gd runs
## it through Commands. Panels appear only when they matter: the selected place (beside it on the map, SiteActions),
## the encounter waiting for you, the company when you open it.

signal command(name: String, args: Array)

## R5D: the windows, always in the same corner, with the key that opens each.
const NAV := [["roster", "Tab"], ["stores", "I"], ["villages", "V"], ["journal", "J"]]
## How long the news stays over the map, in hours of the campaign.
const NEWS_H := 12.0
const TONE := {"bad": Color("ff9a80"), "warn": Color("f3cf7a"), "good": Color("b9e5ad")}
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
var _clock: HBoxContainer      # pause, speeds and "wait for news", beside the date
var _status: HBoxContainer     # the company in a few numbers, right of the top bar; what is behind each is in its tooltip
var _chips := {}
var _alerts: VBoxContainer     # what needs the player now, under the date
var _alerts_key := ""
var _nav: HBoxContainer
var _chronicle: Label
var _field_row: HBoxContainer
var _toast: Label
var _toast_left := 0.0
var _field_key := ""
var _roster: CompanyPanel
var _villages: NetworkPanel
var _journal: JournalPanel
var _hunt: HuntPanel       # R6A
var _meet: MeetPanel
var _trade: TradePanel
var _window_key := ""   # what the open window was built from
var _strip: ResultStrip
var _spoils: SpoilsPanel
var _shade: ColorRect      # under an open window: the map, the campaign line and the field orders wait
var _was_paused := true    # what time was doing when the window opened
var _snap := {}   # taken while an encounter is pending; compared with the state once it closes
var _card: PanelContainer
var _card_id := ""
var _acts: SiteActions
var convoy: ConvoyPanel    ## R6A.1: the loaded column the player is looking at, and where it can be waited for
var quarry := ""           ## its id; "" for none
var on_screen := func(_km: Vector2) -> Vector2: return Vector2(-1, -1)   ## where a place on the map is on the screen; set by the game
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
	_clock = Pane.row(self, 3)
	_clock.position = Vector2(372, 5)
	_status = Pane.row(self, 4)
	_status.resized.connect(func() -> void: _status.position = Vector2(1592 - _status.size.x, 5))
	_alerts = VBoxContainer.new()
	_alerts.add_theme_constant_override("separation", 3)
	_alerts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_alerts)
	var chron := _panel(Rect2(8, 820, 0, 0))
	chron.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	chron.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: command.emit("journal", []))
	chron.name = "News"
	chron.get_theme_stylebox("panel").set_content_margin_all(6)
	_chronicle = Label.new()
	_chronicle.add_theme_font_size_override("font_size", 13)
	_chronicle.add_theme_color_override("font_color", Color("b8ae94"))
	_chronicle.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_chronicle.custom_minimum_size.x = 540.0
	chron.add_child(_chronicle)
	chron.resized.connect(func() -> void: chron.position.y = 892 - chron.size.y)
	_toast = _label(Vector2(8, 46), 15, GOLD)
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
	var field := _panel(Rect2(700, 852, 0, 0))
	field.name = "Orders"
	field.get_theme_stylebox("panel").set_content_margin_all(5)
	_field_row = Pane.row(field, 6)
	field.resized.connect(func() -> void: field.position = Vector2(maxf(566.0, roundf(785.0 - field.size.x * 0.5)), 892.0 - field.size.y))
	_strip = ResultStrip.new()
	_strip.position = Vector2(16, 40)
	add_child(_strip)
	_card = _panel(Rect2(520, 220, 560, 0))
	_card.visible = false
	_acts = SiteActions.new()
	_acts.command.connect(func(n, a): command.emit(n, a))
	add_child(_acts)
	convoy = ConvoyPanel.new()
	convoy.command.connect(func(n, a): command.emit(n, a))
	add_child(convoy)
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
	_villages = NetworkPanel.new()
	_journal = JournalPanel.new()
	_hunt = HuntPanel.new()
	_meet = MeetPanel.new()
	_trade = TradePanel.new()
	for w: Pane in _windows():
		if w.has_signal("command"):
			w.connect("command", func(n, a): command.emit(n, a))
		w.closed.connect(close_window)
		w.resized.connect(func(): w.position = Vector2(roundf(800.0 - w.size.x * 0.5), maxf(8.0, minf(roundf(478.0 - w.size.y * 0.5), 850.0 - w.size.y))))   # between the campaign line and the field orders
		w.visible = false
		add_child(w)
	var nav := _panel(Rect2(1100, 852, 0, 0))     # over the shade: from one window straight to another
	nav.name = "Nav"
	nav.get_theme_stylebox("panel").set_content_margin_all(5)
	_nav = Pane.row(nav, 6)
	nav.resized.connect(func() -> void: nav.position = Vector2(1592, 892) - nav.size)
	_toast.move_to_front()   # what an order answered is read over the window that gave it
	for c in get_children():     # the project draws its pixel art unfiltered; letters scaled to 1280x720 need the filter to stay letters
		if c is CanvasItem: c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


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


func _windows() -> Array:
	return [_roster, _villages, _journal, _spoils, _hunt, _meet, _trade]


func toggle_roster() -> void:
	_toggle(_roster)


## The last battle's report and, while there is something to divide, the division.
func toggle_spoils() -> void:
	_toggle(_spoils)


## R6A: the hunt, and a word with travellers.
func toggle_hunt() -> void:
	_toggle(_hunt)


func toggle_meet() -> void:
	_toggle(_meet)


## R6B: the market of the village here, or the merchant beside us.
func open_market(who := "") -> void:
	_trade.state = state
	_trade.ctx = ctx
	_trade.open_on(who)
	open_window(_trade)


## After a deal: the same window, with nothing on the table.
func dealt() -> void:
	_trade.lines = {}
	_rebuild_window()


func _toggle(w: Pane) -> void:
	if w.visible:
		close_window()
	else:
		open_window(w)


## R5D: the navigation. A window already open closes; the company's window opens on its men, or on another of its pages.
func navigate(to: String, args := []) -> void:
	match to:
		"roster", "stores":
			var tab: String = "stores" if to == "stores" else (args[0] if not args.is_empty() else "men")
			if _roster.visible and (_roster.tab == tab or to == "roster" and args.is_empty() and _roster.tab != "stores"):
				close_window()
				return
			_roster.tab = tab
			open_window(_roster)
		"villages":
			if _villages.visible and args.is_empty():
				close_window()
				return
			_villages.site = args[0] if not args.is_empty() else selected
			_villages.pick.clear()
			open_window(_villages)
		"journal":
			_toggle(_journal)


## The window over the map, or null.
func window() -> Pane:
	for w: Pane in _windows():
		if w.visible:
			return w
	return null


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
	for p: Pane in _windows():
		p.visible = w == p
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
	elif convoy.visible:
		command.emit("quarry", [""])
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
	_toast.position = Vector2(roundf(785.0 - _toast.get_combined_minimum_size().x * 0.5), (842.0 if window() == null else 892.0) - _toast.get_combined_minimum_size().y)
	if window() != null and not paused:
		_show_window(null)   # letting time run puts the window away
	_draw_top()
	_draw_chronicle()
	_refresh_field()
	_refresh_nav()
	_refresh_alerts()
	# one panel at a time: the encounter card and the company panel take the place panel's room
	var open_place := "" if state.encounter.pending != null or window() != null else selected
	_acts.show_for(state, ctx, strings, "" if war.reading() else open_place, site_anchor, _room())
	convoy.show_for(state, ctx, strings, "" if state.encounter.pending != null or window() != null or not paused else quarry, on_screen, _room())
	if not convoy.visible:
		quarry = ""
	war.refresh(state, ctx, strings)
	_refresh_card()
	_refresh_strip(delta)
	if window() != null and _window_key != str(state.revision) + strings.locale:
		_rebuild_window()


## Where the place panel may stand: clear of the campaign line, the alerts and the bars.
func _room() -> Rect2:
	var top := 110.0 if War.on(state) else 44.0
	var left := 8.0 if _alerts.get_child_count() == 0 else 316.0
	return Rect2(left, top, 1592.0 - left, 804.0 - top)


func _draw_top() -> void:
	var day := Clock.day_of(state.hours)
	var dt := Clock.date(ctx, day)
	var when := strings.t("ui.day", {"day": dt.day_of_month, "month": strings.t("month." + dt.month), "year": dt.year,
		"hour": "%02d" % int(Clock.hour_of(state.hours))})
	var sky := strings.t("ui.weather." + str(state.weather.id))
	if Clock.is_night(ctx, state.hours):
		sky += " · " + strings.t("ui.night")
	if ctx.scenario == "micro04":
		when = when.replace(":00", ":%02d" % int(fmod(state.hours, 1.0) * 60))
	_top.text = "%s   ·   %s" % [when, sky]
	_help.text = strings.t("ui.help") + "\n" + strings.t("ui.atlas_keys")
	_draw_clock()
	_draw_status()


## Pause, the four speeds and "wait for news" where the time is told, each with its key. The one in force is lit.
func _draw_clock() -> void:
	var held: bool = paused or state.encounter.pending != null
	if _clock.get_meta("locale", "") != strings.locale:
		_clock.set_meta("locale", strings.locale)
		for ch in _clock.get_children():
			_clock.remove_child(ch)
			ch.queue_free()
		var names: PackedStringArray = strings.t("ui.speed_names").split("|")
		Pane.button(_clock, "", func(): command.emit("pause", []), true, strings.t("ui.clock.pause.tip"), 14).custom_minimum_size.x = 92
		for i in range(1, names.size()):
			Pane.button(_clock, str(i), func(): command.emit("speed", [i]), true, "%s [%d]" % [names[i].capitalize(), i], 14)
		if ctx.rules.has("war"):
			Pane.button(_clock, strings.t("ui.advance"), func(): command.emit("advance", []), true, strings.t("ui.clock.wait.tip"), 14)
	(_clock.get_child(0) as Button).text = strings.t("ui.clock.go" if held else "ui.clock.pause")
	for i in _clock.get_child_count():
		var on: bool = held if i == 0 else (not held and (advancing if i == 5 else not advancing and speed == i))
		_tint(_clock.get_child(i), GOLD if on else INK)
		(_clock.get_child(i) as Button).disabled = state.encounter.pending != null or state.over != null


## The company in a few numbers. Food and fatigue turn amber, then red, as they become a danger (P5: hunger and exhaustion
## are what make men desert); what is well stays quiet.
func _draw_status() -> void:
	var c: Dictionary = state.company
	var fit := Company.fit_count(state, ctx)
	var hurt: int = c.warriors.size() - fit
	var days := CampaignAlerts.food_days(state, ctx)
	var tired := int(c.get("fatigue", 0.0))
	var away := Company.mending(state).size()
	_chip("men", strings.t("ui.top.men", {"all": c.warriors.size(), "fit": fit}), INK, strings.t("ui.top.men.tip", {"all": c.warriors.size(), "fit": fit, "away": away, "fame": int(c.fame)}), ["roster", ["men"]])
	_chip("hurt", strings.t("ui.top.hurt", {"n": hurt}) if hurt > 0 else "", TONE.bad, strings.t("ui.top.hurt.tip", {"p": roundi(100 * (1.0 - float(ctx.rules.company.wounded_speed_factor)))}), ["roster", ["men"]])
	_chip("away", strings.t("ui.top.away", {"n": away}) if away > 0 else "", INK, strings.t("ui.top.away.tip"), ["roster", ["away"]])
	_chip("food", strings.t("ui.food", {"food": int(c.food), "days": days}), TONE.bad if days <= 2 else (TONE.warn if days <= 5 else INK),
		strings.t("ui.top.food.tip", {"need": "%.1f" % Company.food_per_day(state, ctx, ctx.region.kind_at(Region.cell_of(Vision.company_pos(state))))}), ["roster", ["stores"]])
	_chip("tired", strings.t("ui.fatigue", {"n": tired}) if tired >= 30 else "", TONE.bad if tired >= 70 else TONE.warn, strings.t("ui.top.tired.tip"), [])
	_chip("load", strings.t("ui.load") if Company.load_factor(state, ctx) < 1.0 else "", TONE.warn, strings.t("ui.top.load.tip"), ["roster", ["stores"]])
	_chip("silver", strings.t("ui.silver", {"n": c.silver}), INK, strings.t("ui.top.silver.tip"), ["roster", ["stores"]])
	_chip("rome", strings.t("ui.rome", {"band": strings.t("band." + Rome.band(ctx, float(state.rome.attention)))}), INK, strings.t("ui.top.rome.tip"), [])


## One number of the status line; "" hides it. Kept between frames, so its tooltip can be read while time runs.
func _chip(id: String, what: String, col: Color, tip: String, go: Array) -> void:
	if not _chips.has(id):
		_chips[id] = Pane.button(_status, "", (func(): command.emit(go[0], go[1])) if not go.is_empty() else Callable(), true, "", 14)
	var b: Button = _chips[id]
	b.visible = what != ""
	b.text = what
	b.tooltip_text = tip
	_tint(b, col)


## Only when it changes: every override makes the button work out its theme again.
func _tint(b: Button, col: Color) -> void:
	if b.get_theme_color("font_color") != col:
		b.add_theme_color_override("font_color", col)


## What the company is doing, for the bar of its orders.
func doing() -> String:
	var c: Dictionary = state.company
	if not Hunting.away(state).is_empty():
		return strings.t("ui.stance.hunt", {"n": maxi(1, ceili(float(c.hunt.until) - float(state.hours)))})
	if c.has("waylay"):
		var left := maxf(0.0, float(c.waylay.eta) - float(state.hours))
		return strings.t("ui.way.lying" if c.stance == "ambush" else "ui.way.going", {"eta": ConvoyPanel.hours(strings, left)})
	if ctx.scenario == "micro04":
		var remaining := float(c.busy_until) - float(state.hours)
		if remaining > 0:
			return strings.t("ui.stance.regroup", {"n": ceili(remaining * 60)}) if remaining < 1.0 else strings.t("ui.stance.busy", {"n": ceili(remaining)})
		if c.stance == "march" and c.path.is_empty() and c.target == null:
			return strings.t("ui.stance.idle")
	return strings.t("ui.stance.camped" if Company.camped(state, ctx) else "ui.stance." + str(c.stance))


func toggle_help() -> void:
	var h: Control = get_node("Help")
	h.visible = not h.visible


func _draw_chronicle() -> void:
	var lines := PackedStringArray()
	var entries: Array = state.chronicle
	for i in range(maxi(0, entries.size() - 3), entries.size()):
		var e: Dictionary = entries[i]
		if float(state.hours) - float(e.h) > NEWS_H:     # what is old is in the journal
			continue
		lines.append("%s  %s" % ["%02dh" % int(Clock.hour_of(e.h)), strings.chronicle(ctx, e)])
	_chronicle.text = "\n".join(lines)
	(_chronicle.get_parent() as Control).visible = not lines.is_empty()
	(_chronicle.get_parent() as Control).set_deferred("size", Vector2.ZERO)
	(_chronicle.get_parent() as Control).tooltip_text = strings.t("ui.nav.journal.tip")


## The orders to the company, bottom middle: what it is doing, and what else it can be told to do where it stands. One that
## cannot be given is dimmed and says why.
func _refresh_field() -> void:
	var held: bool = state.encounter.pending != null or state.over != null
	var lie := Commands.ambush_why(state, ctx)
	var moving: bool = not state.company.path.is_empty() or state.company.target != null or state.company.stance != "march"
	var key := str([strings.locale, held, lie, moving, doing(), window() == null])
	if _field_key == key:
		return
	_field_key = key
	(_field_row.get_parent() as Control).visible = window() == null     # a window has the player; what it says of an order goes in this place
	for ch in _field_row.get_children():
		_field_row.remove_child(ch)
		ch.queue_free()
	Pane.text(_field_row, doing(), GOLD, 14).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_order("rest", " [R]", not held, "")
	_order("ambush", " [A]", lie == "", "" if lie == "" else strings.t("err." + lie))
	if Hunting.on(ctx):
		_order("hunt", " [G]", not held, "")
	_order("halt", " [H]", moving and not held, "" if moving else strings.t("ui.halt.still"))
	(_field_row.get_parent() as Control).set_deferred("size", Vector2.ZERO)   # shrink to the new buttons


## One order to the company; the one in force stays lit.
func _order(id: String, shortcut: String, on: bool, why_not: String) -> void:
	var b := Pane.button(_field_row, strings.t("ui." + id) + shortcut, func(): command.emit(id, []), on, strings.t("ui.%s.tip" % id) + ("" if why_not == "" else "\n" + why_not))
	b.name = "Order_" + id
	b.toggle_mode = true
	b.button_pressed = state.company.stance == id or id == "hunt" and not Hunting.away(state).is_empty()


## The windows, bottom right, then the help and the language.
func _refresh_nav() -> void:
	var open := ""
	match window():
		_roster: open = "stores" if _roster.tab == "stores" else "roster"
		_villages: open = "villages"
		_journal: open = "journal"
	if _nav.get_meta("key", "") == strings.locale + open:
		return
	_nav.set_meta("key", strings.locale + open)
	for ch in _nav.get_children():
		_nav.remove_child(ch)
		ch.queue_free()
	for n in NAV:
		var b := Pane.button(_nav, "%s [%s]" % [strings.t("ui.nav." + n[0]), n[1]], func(): command.emit(n[0], []), true, strings.t("ui.nav.%s.tip" % n[0]))
		b.name = "Nav_" + n[0]
		b.toggle_mode = true
		b.button_pressed = open == n[0]
	Pane.button(_nav, "?", toggle_help, true, strings.t("ui.nav.help.tip"))
	Pane.button(_nav, strings.t("ui.lang"), func(): command.emit("lang", []))
	(_nav.get_parent() as Control).set_deferred("size", Vector2.ZERO)


## What needs the player now. A click goes to the place or the window where it can be dealt with.
func _refresh_alerts() -> void:
	var list := CampaignAlerts.now(state, ctx) if state.over == null and not war.reading() else []
	_alerts.position = Vector2(8, _strip.position.y + _strip.size.y + 6.0 if _strip.visible else 48.0)
	var key := strings.locale + str(list)
	if key == _alerts_key:
		return
	_alerts_key = key
	for ch in _alerts.get_children():
		_alerts.remove_child(ch)
		ch.queue_free()
	for a in list:
		var b := Pane.button(_alerts, CampaignAlerts.say(a, strings, ctx), (func(): command.emit(a.go[0], a.go[1])) if not a.go.is_empty() else Callable(), true, "", 14)
		b.name = "Alert_" + str(a.key).replace(".", "_")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size.x = 300.0
		b.add_theme_color_override("font_color", TONE[a.tone])
		var look := b.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
		look.bg_color = Color(0.06, 0.055, 0.045, 0.9)
		look.border_color = TONE[a.tone]
		look.border_width_left = 3
		b.add_theme_stylebox_override("normal", look)
	_alerts.reset_size()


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
	var band := Outlaws.is_band(them.source)
	_text(box, strings.t("ui.enc.fort.ours" if fort else ("ui.enc.vs.band" if band else "ui.enc.vs"), {"ours": req.sides[0].at_start, "theirs": them.at_start,
		"party": strings.name_of(ctx, str(them.source.id))}))
	_text(box, strings.t("ui.enc.where", {"terrain": strings.t("terrain." + str(req.site.terrain)),
		"weather": strings.t("ui.weather." + str(req.weather.id)),
		"time": strings.t("time.night" if req.world_time.night else "time.day")}), DIM)
	if real_battle:
		var ground := _text(box, strings.t("ui.enc.ground", {"ground": strings.t("ground." + _ground(req))}), INK, 14)
		if _ground(req).begins_with("field"):
			Pane.hint(ground, strings.t("ui.enc.land." + str(BattlefieldGenerator.spec_of(req).family)))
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
		_text(box, strings.t("ui.enc.allies.warband" if str(a.id).begins_with("warband") else "ui.enc.allies", {"id": strings.name_of(ctx, a.id), "home": strings.name_of(ctx, str(a.get("home", "penedo"))), "n": a.men}), GOLD, 14)
	if fort or req.site.get("village") is Dictionary:
		_place_lines(box, req)
	elif ctx.rules.has("valley") and real_battle:
		if req.initiative == "prepared":
			_text(box, strings.t("ui.enc.shock.band" if band else "ui.enc.shock", {"n": ctx.rules.valley.shock}), GOLD, 16)
		if band:
			_band_lines(box, req)
		elif them.cargo != null:
			_text(box, strings.t("ui.enc.expect_guard"), INK, 14)
	elif real_battle:
		_text(box, strings.t("ui.enc.real"), DIM, 12)
	else:
		_text(box, strings.t("ui.enc.adapter"), RED, 12)
	if real_battle:     # R5E: whether there is time to form up
		var terms := HybridCampaignAdapter.deployment_of(req)
		Pane.hint(_text(box, strings.t("ui.dep." + str(terms.mode)), {"full": GOLD, "limited": INK, "none": Color("ffad7b")}[terms.mode], 14), strings.t("ui.dep.why." + str(terms.why)))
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
	_button(row, strings.t("ui.enc.withdraw") if can_go else strings.t("ui.enc.no_withdraw"), "withdraw", [], can_go).tooltip_text = strings.t("ui.enc.withdraw.tip") if can_go else ""
	if band:     # R6A: they are not Rome: there is something to say to them
		var talk := HBoxContainer.new()
		box.add_child(talk)
		var offers := Outlaws.terms(state, ctx, Rome.party(state, str(them.source.id)))
		for how in offers:
			var o: Dictionary = offers[how]
			var b := _button(talk, strings.t("ui.band." + how, {"n": o.n}), "settle", [how], o.why == "")
			b.name = "Band_" + how
			b.tooltip_text = strings.t("ui.band.%s.tip" % how, {"n": o.n, "days": ctx.rules.outlaws.warn_days if how == "warn" else ctx.rules.outlaws.truce_days}) + ("" if o.why == "" else "\n" + strings.t("ui.band.why." + str(o.why), {"n": o.n, "fame": o.get("fame", 0)}))


## R6A: who they are, what they have been doing and what there is to win.
func _band_lines(box: VBoxContainer, req: Dictionary) -> void:
	var p := Rome.party(state, str(req.sides[1].source.id))
	if not p.robbed.is_empty():
		_text(box, strings.t("ui.band.robbed", {"names": ", ".join(p.robbed.map(func(id): return strings.name_of(ctx, id)))}), INK, 14)
	_text(box, strings.t("ui.enc.odds.band." + odds(state, ctx, req, int(int(p.men) / float(ctx.rules.outlaws.roman_worth)))), INK, 14)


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
	for w in state.company.warriors + Company.mending(state):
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
	for w in _windows():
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
