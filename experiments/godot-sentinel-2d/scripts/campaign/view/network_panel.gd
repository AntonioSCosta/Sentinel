class_name NetworkPanel
extends Pane
## R5D: the villages and what the company has in them, in one window: on the left each known community, on the right the one
## chosen, our men there and, when Viriato stands in it, the men marching with him, so that posting guards, leaving the
## wounded, taking men back and feeding them are the same gesture: choose the men, read what it means, give the order.
## The rules are Garrison's and Commands'; this reads the state and only emits `command`. Of men far away it shows the last
## the company heard (`word`), never how they really are.

signal command(name: String, args: Array)

const CARD_W := 300.0
const SIDE_W := 466.0
const TINT := {"holds": Pane.GREEN, "even": Pane.GOLD, "slows": Color("f0a35e"), "hides": Pane.RED}
const THREATS := ["submitted", "siege", "raid", "target", "reprisal", "levy", "offer"]

var state: Dictionary
var ctx: SimContext
var strings: Strings
var site := ""
var pick := {}     # ids chosen, on either side


## The communities the company knows, in the order of the map's data.
static func known(state: Dictionary) -> Array:
	return state.settlements.map(func(s): return s.id).filter(func(id): return Exploration.knows(state, id))


func rebuild() -> void:
	clear()
	var ids := known(state)
	if not ids.has(site):
		site = str(Company.settlement_here(state, ctx, Vision.company_pos(state)).get("id", ids[0] if not ids.is_empty() else ""))
	var there := {}
	for w in state.company.warriors + Garrison.men_at(state, site):
		there[w.id] = true
	for id in pick.keys():
		if not there.has(id):
			pick.erase(id)
	head(strings.t("ui.nav.villages"), strings.t("ui.close"))
	_network()
	var sides := row(box, 18)
	var cards := scroller(sides, Vector2(CARD_W, 664), 8)
	for id in ids:
		_card(cards, Settlements.by_id(state, id))
	var page := VBoxContainer.new()
	page.custom_minimum_size.x = SIDE_W * 2.0 + 18.0
	page.add_theme_constant_override("separation", 6)
	sides.add_child(page)
	if site != "":
		_page(page, Settlements.by_id(state, site))
	reset_size()


## R9-A: where everybody stands, in one line, worst news first. Names while they fit, numbers when there are many.
func _network() -> void:
	if not Resistance.on(state):
		return
	var by := {}
	for s in state.settlements:
		if Exploration.knows(state, s.id):
			var st := Resistance.stance(state, s)
			by[st] = by.get(st, []) + [strings.name_of(ctx, s.id)]
	var line := row(box, 18)
	line.name = "Network"
	for st in ["lost", "pressed", "supports", "friendly", "neutral", "wary"]:
		if by.has(st):
			text(line, strings.t("ui.res.net." + st, {"list": ", ".join(by[st]) if by[st].size() <= 4 else str(by[st].size())}),
				{"lost": RED, "pressed": RED, "supports": GREEN, "friendly": GREEN}.get(st, DIM), 14)


func _here(id: String) -> bool:
	return Vision.company_pos(state).distance_to(ctx.region.site_pos(id)) <= 1.0


# --- each village in a few lines ------------------------------------------------------------------------------------------

func _card(at: Control, s: Dictionary) -> void:
	var b := Button.new()
	b.name = "Village_" + str(s.id)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(CARD_W - 14.0, 0)
	for st in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.27, 0.21, 0.12) if s.id == site else (Color(0.13, 0.125, 0.1) if st == "normal" else Color(0.19, 0.17, 0.12))
		sb.border_color = GOLD if s.id == site else Color("4a3d28")
		sb.border_width_left = 3
		b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(func(): site = s.id; pick.clear(); rebuild())
	at.add_child(b)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 9)
	b.add_child(m)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	m.add_child(col)
	var wide := CARD_W - 40.0
	text(col, strings.name_of(ctx, s.id) + ("  ·  " + strings.t("ui.net.here") if _here(s.id) else ""), GOLD, 17)
	text(col, standing(state, strings, s), INK, 14, wide)
	var threat := _threat(s)
	text(col, strings.t("ui.net.threat." + threat) if threat != "" else strings.t("ui.net.quiet"), RED if threat != "" else DIM, 14, wide)
	text(col, ours(state, ctx, strings, s), GREEN if not Garrison.men_at(state, s.id).is_empty() else DIM, 14, wide)
	var a := Resistance.ask_of(state, s.id)
	if a.get("heard", false):
		text(col, strings.t("ui.res.card." + str(a.state), {"ask": strings.t("ask.name." + str(a.kind))}), GOLD, 14, wide)
	for c in col.get_children():
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.custom_minimum_size.y = 0
	m.minimum_size_changed.connect(func(): b.custom_minimum_size.y = m.get_combined_minimum_size().y)
	b.custom_minimum_size.y = m.get_combined_minimum_size().y


static func standing(state: Dictionary, strings: Strings, s: Dictionary) -> String:
	var out := strings.t("posture." + str(s.posture))
	if s.situation != "free":
		out += " · " + strings.t("ui.situation." + str(s.situation))
	if War.sworn(state, s.id):
		out += " · " + strings.t("ui.net.sworn")
	return out


## What hangs over it, as far as anybody has told us: a key of `ui.net.threat.*`, or "".
func _threat(s: Dictionary) -> String:
	if War.on(state) and s.id in War.IDS:
		var st := War.status(state, s.id)
		return st if st in THREATS else ""
	return "raid" if s.raid != null else ""


static func ours(state: Dictionary, ctx: SimContext, strings: Strings, s: Dictionary) -> String:
	var men := Garrison.men_at(state, s.id)
	if men.is_empty():
		return strings.t("ui.net.none")
	var out := PackedStringArray()
	var on := Garrison.guards(state, s.id).size()
	if on > 0:
		out.append(CompanyWords._count(strings, "ui.net.guards", on))
	var ready := men.filter(func(w): return not Garrison.is_guard(w) and Company.is_fit(ctx, w.get("word", w))).size()
	if ready > 0:
		out.append(CompanyWords._count(strings, "ui.net.ready", ready))
	if men.size() - on - ready > 0:
		out.append(CompanyWords._count(strings, "ui.net.mending", men.size() - on - ready))
	return ", ".join(out)


# --- the village chosen ---------------------------------------------------------------------------------------------------

func _page(at: Control, s: Dictionary) -> void:
	var here := _here(s.id)
	var top := row(at, 10)
	text(top, "%s — %s" % [strings.name_of(ctx, s.id), strings.t("kind." + str(ctx.region.sites[s.id].kind))], GOLD, 19)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(gap)
	button(top, strings.t("ui.net.map"), func(): command.emit("show", [s.id]))
	if not here:
		button(top, strings.t("ui.net.march"), func(): command.emit("march_to", [s.id]), state.encounter.pending == null, strings.t("ui.net.march.tip"))
	var wide := SIDE_W * 2.0 + 10.0
	text(at, "%s  ·  %s" % [standing(state, strings, s), strings.t("ui.village.relation", {"trust": roundi(float(s.trust)), "fear": roundi(float(s.fear))})], INK, 15, wide)
	var threat := _threat(s)
	text(at, (strings.t("ui.net.threat." + threat) if threat != "" else strings.t("ui.net.quiet.long")) + "  " + CompanyWords._count(strings, "ui.net.militia", Garrison.militia(ctx, s)), RED if threat != "" else DIM, 15, wide)
	var weighs := Resistance.pressure(state, ctx, s).filter(func(p): return strings.has("ui.res.pressure." + str(p))).map(func(p): return strings.t("ui.res.pressure." + str(p))) if Resistance.on(state) else []
	var stores := strings.t("ui.families", {"n": s.families, "food": int(s.food)})
	var feeds := Garrison.food_days(state, ctx, s)
	if not Garrison.men_at(state, s.id).is_empty():
		stores += "  ·  " + (strings.t("ui.net.unfed") if feeds < 1 else strings.t("ui.net.feeds.long") if feeds > 30 else CompanyWords._count(strings, "ui.net.feeds", feeds))
	text(at, stores + ("" if weighs.is_empty() else "  ·  " + ", ".join(weighs)), RED if feeds < 1 else DIM, 15, wide)
	var news: Array = state.chronicle.filter(func(e): return str(e.args.get("id", "")) == str(s.id) and e.code != "visit")
	var used := _between(at, s, wide)
	for e in news.slice(-1 if used > 60.0 else -2):
		var dt := Clock.date(ctx, Clock.day_of(e.h))
		text(at, "%s   %s" % [strings.t("ui.co.date", {"day": dt.day_of_month, "month": strings.t("month." + dt.month)}), strings.chronicle(ctx, e)], DIM, 14, wide)
	var both := row(at, 18)
	var with_us: Array = state.company.warriors.filter(func(w): return w.archetype != "chefe") if here else []
	var there := Garrison.men_at(state, s.id)
	with_us.sort_custom(func(a, b): return a.id < b.id if int(a.xp) == int(b.xp) else int(a.xp) > int(b.xp))
	there.sort_custom(func(a, b): return a.id < b.id if Garrison.is_guard(a) == Garrison.is_guard(b) else Garrison.is_guard(a))
	_side(both, "with", strings.t("ui.net.with", {"n": state.company.warriors.size()}), with_us, s, here, used)
	_side(both, "there", strings.t("ui.net.there", {"id": strings.name_of(ctx, s.id), "n": there.size()}), there, s, here, used)
	_orders(at, s, here)


## R9-A: what lies between them and us: what they ask, what they owe us and would do for it, and their men in arms. Returns
## the height it takes, which the lists of men give up.
func _between(at: Control, s: Dictionary, wide: float) -> float:
	var used := 0.0
	var a := Resistance.ask_of(state, s.id)
	if a.get("heard", false):
		text(at, "%s: %s  %s" % [Settlements.identity(ctx, s).chief.name, SiteActions.asked(strings, a), strings.t("ask.how." + str(a.kind))], INK, 15, wide)
		var line := row(at, 10)
		line.name = "Ask"
		text(line, "%s, %s" % [strings.t("ui.res.promised" if a.state == "promised" else "ui.res.asks"), left(state, strings, a)], GOLD, 15).size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for o in Resistance.answers(state, ctx, s.id):
			_option(line, s.id, o)
		used += 74.0
	var b := Warbands.of(state, s.id)
	if not b.is_empty():
		text(at, strings.t("ui.res.band", {"leader": b.leader, "fit": Warbands.fit(b), "hurt": b.hurt, "fallen": b.fallen, "doing": band_doing(ctx, strings, b)})
			+ (" " + strings.t("ui.res.band.called", {"n": maxi(0, int(b.men) - int(b.base)), "days": maxi(0, int(b.term) - Clock.day_of(state.hours))}) if b.has("term") else ""), INK, 15, wide)
		used += 26.0
	if Resistance.on(state) and Warbands.willing(state, s) and Resistance.stance(state, s) != "lost":
		var line := row(at, 8)
		line.name = "Favours"
		var n := Resistance.owed(state, s.id)
		hint(text(line, strings.t("ui.res.owed" + (".none" if n == 0 else ".one" if n == 1 else ""), {"n": n}), DIM, 15), strings.t("ui.res.owed.tip")).size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for o in Resistance.favours(state, ctx, s.id):
			_option(line, s.id, o)
		used += 34.0
	return used


func _option(at: Control, id: String, o: Dictionary) -> void:
	button(at, strings.option(ctx, o), func(): command.emit("act", [id, o.id]), o.enabled, SiteActions.option_tip(strings, ctx, id, o)).name = str(o.id)


static func band_doing(ctx: SimContext, strings: Strings, b: Dictionary) -> String:
	if b.task == "":
		return strings.t("ui.res.band.home" if Warbands.at_home(ctx, b) else "ui.res.band.back")
	return strings.t("ui.res.band." + str(b.task), {"id": strings.name_of(ctx, b.target)})


## How long a request still stands, in words.
static func left(state: Dictionary, strings: Strings, a: Dictionary) -> String:
	return CompanyWords._count(strings, "ui.res.left", maxi(0, int(a.until) - Clock.day_of(state.hours)))


## One of the two lists. Men are chosen with a click, or carried to the other side.
func _side(at: Control, which: String, title: String, men: Array, s: Dictionary, here: bool, less := 0.0) -> void:
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = SIDE_W
	at.add_child(col)
	var top := row(col)
	text(top, title, GOLD, 16)
	if here:
		var hurt := men.filter(func(w): return not Company.is_fit(ctx, w))
		var up := men.filter(func(w): return Company.is_fit(ctx, w))
		var sets := [["ui.net.pick.hurt", hurt]] if which == "with" else [["ui.net.pick.up", up], ["ui.net.pick.all", men]]
		for x in sets:
			if not x[1].is_empty():
				button(top, strings.t(x[0], {"n": x[1].size()}), func(): _choose(x[1]), true, "", 13)
	var list := scroller(col, Vector2(SIDE_W, 326.0 - less), 2)
	list.get_parent().name = "Side_" + which
	(list.get_parent() as Control).set_drag_forwarding(Callable(), func(_at, d): return _takes(d, which), func(_at, d): _carried(d, s))
	for w in men:
		list.add_child(_man(w, which, s, here))
	if men.is_empty():
		var why := "ui.net.away" if which == "with" and not here else ("ui.net.nobody.with" if which == "with" else "ui.net.nobody")
		text(list, strings.t(why, {"id": strings.name_of(ctx, s.id)}), DIM, 15, SIDE_W - 20.0)


## Chooses `men`, or lets them go if they were all chosen. One side at a time: an order is about the men of one list.
func _choose(men: Array) -> void:
	var on := men.any(func(w): return not pick.has(w.id))
	for id in pick.keys():
		if Garrison.man(state, id).is_empty() == men[0].has("at"):
			pick.erase(id)
	for w in men:
		if on: pick[w.id] = true
		else: pick.erase(w.id)
	rebuild()


func _man(w: Dictionary, which: String, s: Dictionary, here: bool) -> Button:
	var word: Dictionary = w.get("word", w) if which == "there" else w
	var fit := Company.is_fit(ctx, word)
	var on := pick.has(w.id)
	var b := Button.new()
	b.name = "Man_" + str(w.id)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(SIDE_W - 14.0, 29)
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.36, 0.27, 0.13) if on else (Color(0.19, 0.17, 0.12) if st == "hover" else Color(0.13, 0.125, 0.1))
		sb.border_color = GOLD if on else (Color("a8503f") if not fit else Color("4a3d28"))
		sb.border_width_left = 3
		b.add_theme_stylebox_override(st, sb)
	b.disabled = not here
	b.tooltip_text = _tip(w, which)
	b.pressed.connect(func(): _choose([w]))
	if here:
		b.set_drag_forwarding(func(_at): return _carry(w), func(_at, d): return _takes(d, which), func(_at, d): _carried(d, s))
	var r := HBoxContainer.new()
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.offset_left = 9
	b.add_child(r)
	for c in [[w.name, INK if fit else RED, 15, 106], [CompanyPanel.pips(ctx, w), GOLD, 13, 42], [strings.t("arch." + str(w.archetype)), DIM, 14, 86],
			[str(roundi(float(word.health))), INK if fit else RED, 15, 30], [_state(w, which), GOLD if Garrison.is_guard(w) else (GREEN if fit else DIM), 13, 158]]:
		var l := text(r, c[0], c[1], c[2])
		l.custom_minimum_size.x = c[3]
		l.clip_text = true
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


## What he is doing and until when, in three words.
func _state(w: Dictionary, which: String) -> String:
	if which == "with":
		return "" if Company.is_fit(ctx, w) else strings.t("man.wounded")
	return away_state(state, ctx, strings, w)


static func away_state(state: Dictionary, ctx: SimContext, strings: Strings, w: Dictionary) -> String:
	if Garrison.is_guard(w):
		return strings.t("ui.net.man.guard" if Company.is_fit(ctx, w.get("word", w)) else "ui.net.man.guard_hurt")
	if Company.is_fit(ctx, w.get("word", w)):
		return strings.t("ui.net.man.ready")
	var at := Garrison.fit_at(ctx, w)
	if at <= float(state.hours):
		return strings.t("ui.net.man.due")
	var d := Clock.date(ctx, Clock.day_of(at))
	return strings.t("ui.net.man.on", {"date": strings.t("ui.co.date", {"day": d.day_of_month, "month": strings.t("month." + d.month)})})


func _tip(w: Dictionary, which: String) -> String:
	var out := PackedStringArray(["%s · %s" % [strings.t("rank." + str(Company.rank(ctx, w).id)), strings.t("ui.co.xp", {"n": int(w.xp)})],
		CompanyPanel.arms(state, strings, w), strings.t("ui.co.record.sum", {"battles": w.service.battles, "won": w.service.won, "kills": w.service.kills, "wounds": w.service.wounds})])
	if which == "there" and not _here(site):
		out.append(heard(state, strings, w))
	return "\n".join(out)


## How old the news of him is.
static func heard(state: Dictionary, strings: Strings, w: Dictionary) -> String:
	return CompanyWords._count(strings, "ui.net.heard", int((float(state.hours) - float(w.get("word", {"h": state.hours}).h)) / 24.0))


func _carry(w: Dictionary) -> Dictionary:
	var pv := Label.new()
	pv.text = w.name
	pv.add_theme_font_size_override("font_size", 17)
	pv.add_theme_color_override("font_color", Color("fff0cb"))
	set_drag_preview(pv)
	return {"wid": w.id, "side": "there" if w.has("at") else "with"}


func _takes(d: Variant, which: String) -> bool:
	return d is Dictionary and d.has("side") and d.side != which


## Carried across: a man who can stand goes on guard (or comes back), a hurt one stays to mend.
func _carried(d: Dictionary, s: Dictionary) -> void:
	if d.side == "there":
		command.emit("take_back", [s.id, [d.wid]])
	elif Company.is_fit(ctx, Company.warrior(state, d.wid)):
		command.emit("station", [s.id, [d.wid]])
	else:
		command.emit("leave_men", [s.id, [d.wid]])


## What the choice means, then the orders. Nothing is hidden behind a dimmed button: the reason is written beside it.
func _orders(at: Control, s: Dictionary, here: bool) -> void:
	var guards := Garrison.guards(state, s.id)
	var limit := Garrison.limit(state, ctx, s)
	var with_us: Array = state.company.warriors.filter(func(w): return pick.has(w.id))
	var there := Garrison.men_at(state, s.id).filter(func(w): return pick.has(w.id))
	var post: Array = with_us.filter(func(w): return Company.is_fit(ctx, w)) + there.filter(func(w): return Company.is_fit(ctx, w) and not Garrison.is_guard(w))
	var hurt := with_us.filter(func(w): return not Company.is_fit(ctx, w))
	var all: int = state.company.warriors.size()
	var fit := Company.fit_count(state, ctx)
	var wide := SIDE_W * 2.0 + 10.0
	var posted := post.filter(func(w): return not w.has("at"))
	var chosen: Array = with_us + there
	var about := strings.t("ui.net.choose") if here else strings.t("ui.net.not_here", {"id": strings.name_of(ctx, s.id)})
	if chosen.size() == 1:
		about = chosen[0].name + ": " + "  ·  ".join(_tip(chosen[0], "there" if chosen[0].has("at") else "with").split("\n"))
	elif not chosen.is_empty():
		about = ", ".join(chosen.map(func(w): return w.name))
	var line_ := text(at, about, GOLD if chosen.is_empty() else INK, 15, wide)
	line_.autowrap_mode = TextServer.AUTOWRAP_OFF
	line_.clip_text = true
	line_.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var sum := strings.t("ui.net.sum.company", {"all": all, "fit": fit})
	if not with_us.is_empty():
		sum += " → " + strings.t("ui.net.sum.company.to", {"all": all - with_us.size(), "fit": fit - posted.size()})
	elif not there.is_empty():
		sum += " → " + strings.t("ui.net.sum.company.to", {"all": all + there.size(), "fit": fit + there.filter(func(w): return Company.is_fit(ctx, w)).size()})
	sum += "      " + strings.t("ui.net.sum.garrison", {"n": guards.size(), "max": limit})
	var standing := Garrison.fit_guards(state, ctx, s.id)
	if not with_us.is_empty() and not post.is_empty():
		standing += post
		sum += " → %d" % (guards.size() + post.size())
	elif not there.is_empty():
		standing = standing.filter(func(w): return not pick.has(w.id))
		var gone := there.filter(func(w): return Garrison.is_guard(w)).size()
		if gone > 0: sum += " → %d" % (guards.size() - gone)
	text(at, sum, INK, 15, wide)
	if limit == 0:
		text(at, strings.t("ui.net.no_welcome"), DIM, 15, wide)
	elif standing.is_empty():
		text(at, strings.t("ui.net.outlook.none"), DIM, 15, wide)
	else:
		var romans := int(ctx.rules.get("valley", {}).get("raid_men", {}).get("tribute", 12))
		var o := Garrison.outlook(state, ctx, s, standing, romans)
		text(at, strings.t("ui.net.outlook." + o, {"n": standing.size(), "romans": romans}), TINT[o], 15, wide)
	var line := row(at, 10)
	if not here:
		return
	var why := Garrison.why_not(state, ctx, s)
	if why == "" and guards.size() + post.size() > limit:
		why = "garrison_full"
	button(line, strings.t("ui.net.post", {"n": post.size()}), func(): _give("station", s.id, post), not post.is_empty() and why == "", strings.t("ui.net.post.tip"), 15).name = "Post"
	var nurse: bool = s.raid == null and Company._in_haven(state, ctx, ctx.region.site_pos(s.id))
	button(line, strings.t("ui.net.leave", {"n": hurt.size()}), func(): _give("leave_men", s.id, hurt), not hurt.is_empty() and nurse, strings.t("act.tip.leave_wounded"), 15).name = "Leave"
	button(line, strings.t("ui.net.back", {"n": there.size()}), func(): _give("take_back", s.id, there), not there.is_empty(), strings.t("ui.net.back.tip"), 15).name = "Back"
	button(line, strings.t("ui.give"), func(): command.emit("give", [s.id]), float(state.company.food) >= 1.0, strings.t("ui.net.give.tip"), 15).name = "Give"
	var said := ""
	if not post.is_empty() and why != "":
		said = strings.t("err." + why)
	elif not hurt.is_empty() and not nurse:
		said = strings.t("err.cannot_nurse")
	elif there.any(func(w): return not Company.is_fit(ctx, w)):
		said = strings.t("ui.net.early")
	if said != "":
		text(line, said, RED, 14, 440.0).size_flags_vertical = Control.SIZE_SHRINK_CENTER


## The order, about the men it is about: they are no longer chosen, the others still are.
func _give(order: String, id: String, men: Array) -> void:
	var ids := men.map(func(w): return w.id)
	for x in ids:
		pick.erase(x)
	command.emit(order, [id, ids])
