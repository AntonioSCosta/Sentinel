class_name SiteActions
extends PanelContainer
## Contextual place panel (V0.6): everything about the selected place sits beside it on the map, not in a sidebar.
## Name, what the sources say of it (attested, disputed, legendary or fictional), the people and their chief, what
## we have heard about it, and the actions. The actions and whether they are open come from `Interactions.available`
## (the rules), so before arrival they show as a preview, disabled with the reason on hover. This node only draws; every
## button emits `command` ("act", [site, action]; "sell"/"give", [site]).

signal command(name: String, args: Array)

const INK := Color("ddd3b8")
const DIM := Color("9a917a")
const GOLD := Color("e3c167")
const RED := Color("c8463a")
const WIDTH := 404.0
const LABEL := 72.0      ## the name of a group of actions, at its left
## R5D: what can be done here, by what it is about. Actions not listed go with the last.
const GROUPS := [["people", ["recruit", "help", "council", "ask"]], ["stores", ["market", "trade", "sell", "give", "provisions", "smith"]],
	["care", ["rest", "shelter", "treat", "leave_wounded", "our_men"]], ["place", ["enter"]]]
const QUIET := ["no_wounded", "scene_later"]   ## reasons that say nothing worth a dimmed button
const GAP := 22.0        ## px between the site and the panel
const OFFSCREEN := 120.0 ## px a site may be outside the view before its panel hides

var site := ""
var _key := ""
var _info := false
var _box: VBoxContainer
var _left := false
var _strings: Strings


func _ready() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.077, 0.072, 0.052, 0.97)
	sb.border_color = Color("806341")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(7)
	add_theme_stylebox_override("panel", sb)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 3)
	add_child(_box)
	visible = false


## Rebuilds when the place or what is known of it changed; then sits beside `anchor` (screen px), kept inside `limit`.
## Hidden with no place, or when the place is panned well out of view.
func show_for(state: Dictionary, ctx: SimContext, strings: Strings, id: String, anchor: Vector2, limit: Rect2) -> void:
	visible = id != "" and ctx.region.sites.has(id) and limit.grow(OFFSCREEN).has_point(anchor)
	if not visible:
		site = ""
		return
	if site != id:
		_info = false
		_left = false
	var actions := Interactions.available(state, ctx, id)
	var key := _content_key(state, ctx, strings, id, actions)
	if key != _key or id != site:
		site = id
		_key = key
		_strings = strings
		_build(state, ctx, actions)
		reset_size()
	# Stay on the current side near the flip threshold while the camera settles.
	var offset := 44.0 if ctx.scenario == "micro04" else GAP
	var room := limit.end.x - anchor.x - size.x - offset
	if room < 0 or room > 24:
		_left = room < 0
	var at := place_beside(anchor, size, limit)
	if _left:
		at.x = maxf(limit.position.x, anchor.x - offset - size.x)
	elif ctx.scenario == "micro04":
		at.x = anchor.x + offset
	position = at.round()


## Where a panel of `panel_size` goes beside `anchor`: to the right, flipped left at the edge, clamped inside `limit`.
static func place_beside(anchor: Vector2, panel_size: Vector2, limit: Rect2) -> Vector2:
	var at := anchor + Vector2(GAP, -panel_size.y * 0.5)
	if at.x + panel_size.x > limit.end.x:
		at.x = anchor.x - GAP - panel_size.x
	return Vector2(clampf(at.x, limit.position.x, maxf(limit.position.x, limit.end.x - panel_size.x)),
		clampf(at.y, limit.position.y, maxf(limit.position.y, limit.end.y - panel_size.y)))


func _content_key(state: Dictionary, ctx: SimContext, strings: Strings, id: String, actions: Array) -> String:
	# Presentation data only. Ordinary commands and repeated sightings must not destroy hovered buttons.
	var parts := [id, strings.locale, _info, actions, _at(state, ctx, id)]
	var s := Settlements.by_id(state, id)
	if War.on(state) and id in War.IDS:     # a camp has no chief to speak for it
		parts.append([War.status(state, id), War.options(state, ctx, id), Resistance.answers(state, ctx, id), state.war.levy, WarStrip.resolve_text(state, ctx, strings, id)])
	if not s.is_empty():
		parts.append([s.posture, s.situation, int(s.food), s.volunteers, s.families, roundi(float(s.trust)), roundi(float(s.fear)),
			s.raid.get("kind") if s.raid != null else null])
		parts.append([Interactions._wounded(state, ctx), Garrison.men_at(state, id).map(func(w): return [w.id, Garrison.is_guard(w), w.get("word", {})]), float(state.company.food) >= 1.0,
			CompanyWords.camp(state, ctx, strings, ctx.region.site_pos(id), true) if _matters(state, ctx) else ""])
		if Settlements.profile(ctx, id).has("smith"):
			parts.append([Interactions.smith_item(state, ctx, id), Interactions.smith_price(state, ctx, id)])
		if Trade.on(state, ctx):
			parts.append(Trade.shut(state, ctx, id))
	var f: Dictionary = state.intel.get("forts", {}).get(id, {})
	if not f.is_empty():
		parts.append([f.garrison, f.food_days, int(float(state.hours) - float(f.h))])
	if _info or ctx.scenario != "micro04":
		for r in state.intel.get("rumours", []):
			if id in [r.args.get("from", ""), r.args.get("about", "")]:
				parts.append([r.kind, r.args])
	return str(parts)


func _at(state: Dictionary, ctx: SimContext, id: String) -> bool:
	return Vision.company_pos(state).distance_to(ctx.region.site_pos(id)) <= 1.0


func _build(state: Dictionary, ctx: SimContext, actions: Array) -> void:
	for ch in _box.get_children():
		_box.remove_child(ch)
		ch.queue_free()
	var spec: Dictionary = ctx.region.sites[site]
	var history: Dictionary = spec.get("history", {})
	var title := _text("%s — %s" % [_strings.name_of(ctx, site), _strings.t("kind." + str(spec.kind))], GOLD, 15)
	var top := Pane.row(_box, 4)
	title.reparent(top)
	title.custom_minimum_size.x -= 34
	top.add_child(Pane.cross(func(): command.emit("select", [""]), _strings.t("ui.close")))
	if not history.is_empty() and (_info or ctx.scenario != "micro04"):
		_text(_strings.t("history." + str(history.category)), DIM, 12)
	if War.on(state) and site in War.IDS:
		_chief(state, ctx)
		if _at(state, ctx, site):
			_actions(state, ctx, actions)
		elif not Garrison.men_at(state, site).is_empty():
			_actions(state, ctx, [])
	else:
		_actions(state, ctx, actions)
	if not Exploration.knows(state, site):
		_text(_strings.t("ui.rumoured"), DIM)
	else:
		var at_it := _at(state, ctx, site)
		match str(spec.kind):
			"village", "castro":
				_settlement(state, ctx, Settlements.by_id(state, site), at_it)
			"fort":
				_fort(state, ctx)
			_:
				_text(_strings.t("ui.here") if at_it else _strings.t("ui.far"), DIM)
	if _info or ctx.scenario != "micro04":
		_heard(state, ctx)
	if _info:
		_story(ctx, history)


## R2: in the campaign the chief speaks first and the answers to him come before everything else.
func _chief(state: Dictionary, ctx: SimContext) -> void:
	_text(Settlements.identity_of(ctx, site).chief.name + ": " + word(state, ctx, _strings, site), INK, 14)
	var tip := WarStrip.resolve_text(state, ctx, _strings, site)
	if tip != "":
		var hold := _text(tip.split("\n")[0], GOLD, 13)
		hold.tooltip_text = tip
		hold.mouse_filter = Control.MOUSE_FILTER_STOP
	for o in choices(state, ctx, site):
		var b := _button(_box, _strings.option(ctx, o), "act", [site, o.id], o.enabled)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.tooltip_text = option_tip(_strings, ctx, site, o)


static func option_tip(strings: Strings, ctx: SimContext, id: String, o: Dictionary) -> String:
	var own := "act.tip.%s.%s" % [o.id, id]
	var text := strings.t(own, o.args) if strings.has(own) else strings.option(ctx, o, "act.tip.")
	if o.args.has("cost"):     # R9-A: a favour
		text += "\n" + (strings.t("ui.res.lean", {"trust": -int(o.args.trust)}) if int(o.args.trust) < 0 else strings.t("ui.res.cost", o.args))
	return text if o.enabled else text + "\n" + strings.t("why." + str(o.why))


## What the chief says about how things stand: his own words where he has them, else what anyone would say.
static func word(state: Dictionary, ctx: SimContext, strings: Strings, id: String) -> String:
	var st := War.status(state, id)
	if _asks(state, id):
		return asked(strings, Resistance.ask_of(state, id))
	var args := {}
	if st == "levy":
		var n := maxi(1, int(state.war.levy.day) - Clock.day_of(state.hours))
		args = {"days": strings.t("war.days.one" if n == 1 else "war.days", {"n": n}), "silver": state.war.levy.silver}
	var own := "war.word.%s.%s" % [id, st]
	return strings.t(own if strings.has(own) else "war.word." + st, args)


## R9-A: the chief speaks of what the village needs, unless Rome is at the door.
static func _asks(state: Dictionary, id: String) -> bool:
	var a := Resistance.ask_of(state, id)
	return a.get("heard", false) and a.state == "offered" and (not War.on(state) or War.status(state, id) in ["ask", "ready", "pact"])


## Everything that can be answered or ordered here, beginning with what the chief is speaking of.
static func choices(state: Dictionary, ctx: SimContext, id: String) -> Array:
	var asks := Resistance.answers(state, ctx, id)
	return asks + War.options(state, ctx, id) if _asks(state, id) else War.options(state, ctx, id) + asks


## A request in the words of whoever makes it.
static func asked(strings: Strings, a: Dictionary) -> String:
	var key := "ask.word." + str(a.kind)
	return strings.t(key + ".one" if int(a.n) == 1 and strings.has(key + ".one") else key, a)


## The place's actions, a line or two to each group; what cannot be done now is dimmed and says why on hover. Then "?" for its
## story. Leaving is the cross at the top.
func _actions(state: Dictionary, ctx: SimContext, actions: Array) -> void:
	var s := Settlements.by_id(state, site)
	var here := _at(state, ctx, site)
	var by := {}
	for a in actions:
		if a.id != "leave" and not a.why in QUIET:
			by[a.id] = a
	if not s.is_empty() and here:
		var price := Settlements.food_price(ctx, s, state.company)
		by["sell"] = {"id": "sell", "icon": "grain", "enabled": price >= 0.0 and float(state.company.food) >= 1.0, "why": "refuses" if price < 0.0 else "no_food"}
		by["give"] = {"id": "give", "icon": "hand", "enabled": float(state.company.food) >= 1.0, "why": "no_food"}
	if not s.is_empty() and Trade.on(state, ctx):     # R6B: one market instead of three buttons
		for id in ["trade", "sell", "smith"]:
			by.erase(id)
		var shut := Trade.shut(state, ctx, site) if here else "too_far"
		by["market"] = {"id": "market", "icon": "grain", "enabled": shut == "" and state.encounter.pending == null, "why": shut}
	if not s.is_empty() and (here or not Garrison.men_at(state, site).is_empty()):
		by["our_men"] = {"id": "our_men", "icon": "spear", "enabled": true, "why": ""}
	var placed := []
	for g in GROUPS:
		placed.append_array(g[1])
	for g in GROUPS:
		var ids: Array = g[1].duplicate()
		if g[0] == "place":
			ids.append_array(by.keys().filter(func(id): return not placed.has(id)))
		var row: HBoxContainer = null
		var used := 0.0
		for id in ids + (["?"] if g[0] == "place" else []):   # lay out rows synchronously: a FlowContainer reports one row until its deferred sort
			if id != "?" and not by.has(id):
				continue
			if row == null:
				row = HBoxContainer.new()
				_box.add_child(row)
				_group_name(row, _strings.t("ui.group." + str(g[0])))
			var b := _info_button(row) if id == "?" else _action_button(row, by[id], state, ctx)
			var width := b.get_combined_minimum_size().x
			if used > 0.0 and used + width > WIDTH - LABEL:
				row = HBoxContainer.new()
				_box.add_child(row)
				_group_name(row, "")
				b.reparent(row, false)
				used = 0.0
			used += width + row.get_theme_constant("separation")


func _group_name(row: Control, what: String) -> void:
	var l := Label.new()
	l.text = what
	l.custom_minimum_size.x = LABEL - 4.0
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", DIM)
	row.add_child(l)


func _info_button(row: Control) -> Button:
	var b := _button(row, "?", "", [], true)
	b.toggle_mode = true
	b.button_pressed = _info
	b.tooltip_text = _strings.t("ui.group.story")
	b.pressed.connect(_toggle_info)
	return b


func _action_button(row: Control, a: Dictionary, state: Dictionary, ctx: SimContext) -> Button:
	var own: bool = a.id in ["market", "sell", "give", "our_men"]     # not rules of the place: the company's own stores and men
	var n := Garrison.men_at(state, site).size()
	var b := _button(row, _strings.t("ui." + str(a.id) if own else "act." + str(a.id), {"n": n}), {"market": "market", "sell": "sell", "give": "give", "our_men": "villages"}.get(a.id, "act"),
		[site] if own else [site, str(a.id)], a.enabled)
	b.icon = ActionIcons.texture(str(a.icon))
	b.tooltip_text = _tip(a, state, ctx)
	return b


func _settlement(state: Dictionary, ctx: SimContext, s: Dictionary, at_it: bool) -> void:
	if s.is_empty():
		return
	if _info or ctx.scenario != "micro04":
		_identity(ctx, s)
	_text("%s  ·  %s" % [NetworkPanel.standing(state, _strings, s), _strings.t("ui.families", {"n": s.families, "food": int(s.food)})])
	_text(_strings.t("ui.village.relation", {"trust": roundi(float(s.trust)), "fear": roundi(float(s.fear))}), DIM, 13)
	if int(s.volunteers) > 0:
		_text(_strings.t("ui.volunteers", {"n": s.volunteers}), GOLD)
	if s.raid != null:
		_text(_strings.t("ui.raid", {"kind": _strings.t("raid." + str(s.raid.kind))}), RED)
	if not Garrison.men_at(state, s.id).is_empty():
		_text(NetworkPanel.ours(state, ctx, _strings, s), Pane.GREEN, 13)
	if at_it and _matters(state, ctx):
		_text(CompanyWords.camp(state, ctx, _strings, ctx.region.site_pos(s.id), true), GOLD, 13)
	if not at_it:
		_text(_strings.t("ui.far"), DIM)


## A bed is only worth a sentence to a company that is hurt, tired or short of food.
static func _matters(state: Dictionary, ctx: SimContext) -> bool:
	var c: Dictionary = state.company
	return float(c.get("fatigue", 0.0)) >= 30.0 or float(c.food) < 8.0 or Company.fit_count(state, ctx) < c.warriors.size()


## Who these people are: trade, chief, what the place is to the band, what it needs, who it gives.
func _identity(ctx: SimContext, s: Dictionary) -> void:
	var ident := Settlements.identity(ctx, s)
	var prof := Settlements.profile(ctx, s.id)
	_text("%s · %s" % [_strings.t("office." + str(ident.office)), _strings.t("ui.id.chief",
		{"name": ident.chief.name, "trait": _strings.t("chief_trait." + str(ident.chief.trait))})], INK, 13)
	_text(_strings.t("role." + str(s.id)), DIM, 13)
	var recruits := PackedStringArray()
	for a in prof.get("recruits", []):
		if not recruits.has(_strings.t("arch." + str(a))):
			recruits.append(_strings.t("arch." + str(a)))
	var notes := PackedStringArray([_strings.t("ui.id.needs", {"need": _strings.t("need." + str(prof.get("needs", "")))}),
		_strings.t("ui.id.recruits", {"list": ", ".join(recruits)})])
	var pm := float(prof.get("price_mult", 1.0))
	if pm < 1.0:
		notes.append(_strings.t("ui.id.cheap"))
	elif pm > 1.0:
		notes.append(_strings.t("ui.id.dear"))
	if prof.get("haven", false):
		notes.append(_strings.t("ui.id.haven"))
	_text(" · ".join(notes), GOLD, 13)


func _fort(state: Dictionary, ctx: SimContext) -> void:
	var known: Dictionary = state.intel.get("forts", {}).get(site, {})
	if not known.is_empty():
		_text(_strings.t("ui.garrison", {"men": known.garrison, "days": known.food_days,
			"ago": int(float(state.hours) - float(known.h))}), DIM)
	var weak := str(ctx.rules.get("fort_profiles", {}).get(site, {}).get("weak_point", ""))
	if weak != "":
		_text(_strings.t("ui.fort.weak." + weak), GOLD, 13)


## Rumours heard here or about this place (the rest are in the chronicle as they arrive).
func _heard(state: Dictionary, ctx: SimContext) -> void:
	var here: Array = []
	for r in state.intel.get("rumours", []):
		if str(r.args.get("from", "")) == site or str(r.args.get("about", "")) == site:
			here.append(r)
	if here.is_empty():
		return
	_text(_strings.t("ui.rumours"), GOLD, 13)
	for r in here.slice(maxi(0, here.size() - 3)):
		_text("· " + _strings.chronicle(ctx, {"code": "rumour_" + str(r.kind), "args": r.args}), DIM, 12)


## "?": the place's tale, its era and what the sources say, only on request.
func _story(ctx: SimContext, history: Dictionary) -> void:
	if _strings.has("place." + site) and _strings.t("place." + site) != "":
		_text(_strings.t("place." + site), DIM, 12)
	var era := str(Locations.spec(ctx, site).get("era", ""))
	if era != "":
		_text(_strings.t("era." + era), DIM, 12)
	var basis := str(history.get("basis", ""))
	if basis != "" and basis != _strings.t("history." + str(history.get("category", ""))):
		_text(basis, DIM, 12)


func _toggle_info() -> void:
	_info = not _info
	_key = ""


func _text(text: String, col: Color = INK, size_px: int = 13) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = WIDTH
	l.size.x = WIDTH
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", col)
	_box.add_child(l)
	return l


func _button(parent: Control, text: String, cmd: String, args: Array, enabled: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = not enabled
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 13)
	if cmd != "":
		b.pressed.connect(func(): command.emit(cmd, args))
	for key in ["normal", "disabled", "hover", "pressed", "hover_pressed"]:
		var panel := StyleBoxFlat.new()
		panel.bg_color = Color("28241a") if key == "normal" else (Color("181813") if key == "disabled" else Color("50391e"))
		panel.set_corner_radius_all(2)
		panel.set_content_margin_all(6)
		b.add_theme_stylebox_override(key, panel)
		b.add_theme_color_override("font_" + key + "_color", Color("918570") if key == "disabled" else Color("f6dd9c"))
	b.add_theme_color_override("font_color", INK)
	parent.add_child(b)
	return b


func _tip(a: Dictionary, state: Dictionary, ctx: SimContext) -> String:
	var args := {}
	match str(a.id):
		"treat":
			args = {"silver": ctx.rules.services.treat_silver}
		"ask":
			args = {"silver": ctx.rules.services.ask_silver}
		"smith":
			args = {"item": _strings.t("item." + Interactions.smith_item(state, ctx, site)),
				"silver": Interactions.smith_price(state, ctx, site)}
	if a.id in ["sell", "give", "our_men"]:
		return _strings.t("ui.%s.tip" % a.id) if a.enabled else "%s — %s" % [_strings.t("ui.%s.tip" % a.id), _strings.t("why." + str(a.why))]
	var tip := _strings.t("act.tip." + str(a.id), args)
	if ctx.rules.has("valley") and a.id == "treat":
		tip = _strings.t("ui.treat_now", {"silver": args.silver, "food": Interactions._wounded(state, ctx)})
		if a.why == "no_meals":
			return tip + " · " + _strings.t("ui.no_meals")
	return tip if a.enabled else "%s — %s" % [tip, _strings.t("why." + str(a.why))]

