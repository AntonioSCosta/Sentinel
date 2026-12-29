class_name CompanyPanel
extends Pane
## The company's own screen (R4): who the men are, what they carry, what they can become, what is in the stores and who is
## gone. It reads the state and only emits `command`; the rules decide. A list on the left that sorts and filters, the
## man chosen on the right. Numbers for how he fights come from Company.fighting, the same ones the battle uses.

signal command(name: String, args: Array)

## Campaign archetype → sprite role on the O Vau sheet (the battle fields scouts as spearmen too).
const ROLE := {"chefe": "viriato", "espadeiro": "espadeiro", "lanceiro": "lanceiro", "fundeiro": "fundeiro",
	"batedor": "lanceiro"}
const FILTERS := ["all", "veterans", "recruits", "wounded", "waver"]
const SORTS := ["band", "rank", "health", "loyalty", "name"]
const LIST_W := 740.0
const MAN_W := 680.0
const TALL := 520.0

var state: Dictionary
var ctx: SimContext
var strings: Strings
var tab := "men"        # men | away | stores | gone
var filter := "all"
var sort := "band"
var who := ""           # the man on the right
var _order: Array = []  # ids as listed, for the up and down keys
var _scroll := 0


func _init() -> void:
	super()
	custom_minimum_size.y = 800.0   # the same window on every tab


func rebuild() -> void:
	var list := find_child("List", true, false) as ScrollContainer
	if list != null:
		_scroll = list.scroll_vertical
	clear()
	var c: Dictionary = state.company
	var top := head(strings.t("ui.roster") + "  ·  " + strings.t("ui.men", {"fit": Company.fit_count(state, ctx), "all": c.warriors.size()}), strings.t("ui.close"))
	var count := {"men": c.warriors.size(), "away": Company.mending(state).size(), "stores": Company.spare_items(state, ctx).size(), "gone": c.fallen.size() + c.get("deserted", []).size()}
	for id in ["men", "away", "stores", "gone"]:
		var b := button(top, "%s %d" % [strings.t("ui.co.tab." + id), count[id]], func(): tab = id; rebuild())
		b.toggle_mode = true
		b.button_pressed = tab == id
		top.move_child(b, top.get_child_count() - 2)
	match tab:
		"away": _away()
		"stores": _stores()
		"gone": _gone()
		_: _men()
	reset_size()


## Up and down the list.
func step(by: int) -> void:
	if tab == "men" and not _order.is_empty():
		who = _order[clampi(_order.find(who) + by, 0, _order.size() - 1)]
		rebuild()


# --- the men ----------------------------------------------------------------------------------------------------------

func _men() -> void:
	text(box, CompanyWords.condition(state, ctx, strings), INK, 16, LIST_W + MAN_W + 16.0)
	var orders := row(box, 10)
	for id in ["night_camp", "short_rations"]:
		var said := CompanyWords.order(state, ctx, strings, id)
		_everybody(orders, said[0], said[1], func(): command.emit("order", [id, not state.company.get(id, false)]), true)
	var why := Commands.train_why(state, ctx)
	var t: Dictionary = ctx.rules.training
	var teacher := Company.teacher(state, ctx)
	var xp := int(t.xp) + (int(t.teacher_xp) if not teacher.is_empty() else 0)
	_everybody(orders, strings.t("ui.co.drill.cost", {"hours": t.hours, "food": t.food}), strings.t("ui.co.drill.why", {"n": Company.pupils(state, ctx).size(), "xp": xp, "hours": t.hours, "food": t.food,
		"who": strings.t("ui.co.drill.by", {"name": teacher.name}) if not teacher.is_empty() else strings.t("ui.co.drill.alone")})
		if why == "" else strings.t("err." + why), func(): command.emit("train", ["", ""]), why == "")
	var bar := row(box)
	for f in FILTERS:
		var n: int = state.company.warriors.filter(_shown.bind(f)).size()
		var b := button(bar, "%s %d" % [strings.t("ui.co.filter." + f), n], func(): filter = f; rebuild(), true, "", 15)
		b.toggle_mode = true
		b.button_pressed = filter == f
	text(bar, strings.t("ui.co.sort"), DIM, 15)
	var by := OptionButton.new()
	by.focus_mode = Control.FOCUS_NONE
	raise_(by, 15)
	for s in SORTS:
		by.add_item(strings.t("ui.co.sort." + s))
	by.selected = SORTS.find(sort)
	by.item_selected.connect(func(i): sort = SORTS[i]; rebuild())
	bar.add_child(by)
	var sides := row(box, 16)
	var list := scroller(sides, Vector2(LIST_W, TALL), 2)
	list.get_parent().name = "List"
	var men: Array = state.company.warriors.filter(_shown.bind(filter))
	men.sort_custom(_before)
	_order = men.map(func(w): return w.id)
	if not _order.has(who):
		who = _order[0] if not _order.is_empty() else ""
	if sort == "band":
		for g in range(1, int(ctx.rules.company.max_groups) + 1):
			_band(list, g)
			for w in men.filter(func(m): return int(m.group) == g):
				list.add_child(_line(w))
	else:
		for w in men:
			list.add_child(_line(w))
	if men.is_empty():
		text(list, strings.t("ui.co.nobody"), DIM, 16)
	(list.get_parent() as ScrollContainer).set_deferred("scroll_vertical", _scroll)
	var sheet := scroller(sides, Vector2(MAN_W, TALL), 5)
	if who != "":
		_sheet(sheet, Company.warrior(state, who))


## One order to everybody; what it costs and brings, or why it cannot be given, is on the button itself.
func _everybody(line: Control, label: String, said: String, on_press: Callable, open: bool) -> void:
	button(line, label, on_press, open, said).custom_minimum_size.x = 210


func _shown(w: Dictionary, f: String) -> bool:
	match f:
		"veterans": return Company.rank(ctx, w).id == ctx.rules.xp.ranks[-1].id
		"recruits": return Company.rank(ctx, w).id == ctx.rules.xp.ranks[0].id
		"wounded": return not Company.is_fit(ctx, w)
		"waver": return w.archetype != "chefe" and (float(w.morale) < 30.0 or Company.bond(ctx, w) == "wavering")
	return true


func _before(a: Dictionary, b: Dictionary) -> bool:
	var ka: Variant
	var kb: Variant
	match sort:
		"rank": ka = -int(a.xp); kb = -int(b.xp)
		"health": ka = float(a.health); kb = float(b.health)
		"loyalty": ka = float(a.loyalty) + (1000.0 if a.archetype == "chefe" else 0.0); kb = float(b.loyalty) + (1000.0 if b.archetype == "chefe" else 0.0)
		"name": ka = str(a.name); kb = str(b.name)
		_: ka = int(a.group) * 100000 - int(a.xp); kb = int(b.group) * 100000 - int(b.xp)
	return str(a.id) < str(b.id) if ka == kb else ka < kb


## A band's name and what fighting together has made of it. Dropping a man on it moves him there.
func _band(list: Control, g: int) -> void:
	var men: Array = state.company.warriors.filter(func(w): return int(w.group) == g)
	var fit := men.filter(func(w): return Company.is_fit(ctx, w))
	var leader := Company.field_leader(state.company.warriors.filter(func(w): return Company.is_fit(ctx, w)))
	var profile := Company.group_profile(fit.filter(func(w): return w.id != leader.get("id", "")), ctx.rules, state)
	var line := row(list, 12)
	line.mouse_filter = Control.MOUSE_FILTER_STOP
	text(line, "%d · %s  %d/%d" % [g, tr(Company.group_name(g)), fit.size(), men.size()], GOLD, 16)
	var said := strings.t("ui.co.no_band") if int(profile.count) == 0 else strings.t("ui.co.band_profile", {"specialty": strings.t("ui.co.spec." + profile.specialty),
		"tier": strings.t("ui.co.tier." + str(profile.tier)), "service": "%.1f" % float(profile.service), "veterans": profile.veterans})
	text(line, said, DIM, 14).tooltip_text = strings.t("ui.co.band_tip")
	line.set_drag_forwarding(Callable(), _can_drop, func(_at, data): command.emit("group", [data.wid, g]))


func _can_drop(_at: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has("wid")


## A man's line takes a man (into that band) or a piece of kit (into his hands).
func _can_drop_on_man(_at: Vector2, data: Variant, w: Dictionary) -> bool:
	return data is Dictionary and (data.has("wid") or data.has("item") and data.from != w.id)


func _drop_on_man(_at: Vector2, data: Variant, w: Dictionary) -> void:
	if data.has("wid"):
		command.emit("group", [data.wid, int(w.group)])
	else:
		command.emit("equip", [w.id, data.item])


## One man on one line: face, name, rank, trade, arms, and what is out of the ordinary today.
func _line(w: Dictionary) -> Control:
	var fit := Company.is_fit(ctx, w)
	var b := Button.new()
	b.name = "Man_" + str(w.id)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(LIST_W - 14.0, 40)
	for st in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.27, 0.21, 0.12) if w.id == who else Color(0.13, 0.125, 0.1) if st == "normal" else Color(0.19, 0.17, 0.12)
		sb.border_color = GOLD if w.id == who else (Color("a8503f") if not fit else Color(0.13, 0.125, 0.1))
		sb.border_width_left = 3
		b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(func(): who = w.id; rebuild())
	b.set_drag_forwarding(func(_at): return _drag(w), _can_drop_on_man.bind(w), _drop_on_man.bind(w))
	var r := HBoxContainer.new()
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.offset_left = 6
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(r)
	var pic := TextureRect.new()
	pic.texture = portrait(w, 24)
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pic.custom_minimum_size = Vector2(48, 38)
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.modulate = Color.WHITE if fit else Color(1, 0.6, 0.55)
	r.add_child(pic)
	var cell := func(what: String, col: Color, size_px: int, wide: float) -> void:
		var l := text(r, what, col, size_px)
		l.custom_minimum_size.x = wide
		l.clip_text = true
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cell.call(w.name, INK if fit else RED, 17, 118)
	cell.call(pips(ctx, w), GOLD, 15, 48)
	cell.call(strings.t("path." + str(w.path)) if str(w.path) != "" else strings.t("arch." + str(w.archetype)), GOLD if str(w.path) != "" else DIM, 15, 92)
	cell.call(arms(state, strings, w), INK, 14, 170)
	cell.call(_out_of_the_ordinary(w), RED if not fit else GOLD, 14, 110)
	for ch in r.get_children():
		ch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


static func arms(state: Dictionary, strings: Strings, w: Dictionary) -> String:
	var out := PackedStringArray()
	for slot in ["weapon", "shield", "armor"]:
		var it := Company.item(state, str(w.equipment[slot]))
		if not it.is_empty():
			out.append(strings.t("item." + str(it.kind)))
	return ", ".join(out)


func _drag(w: Dictionary) -> Dictionary:
	var pv := TextureRect.new()
	pv.texture = portrait(w, 32)
	pv.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_drag_preview(pv)
	return {"wid": w.id}


## What sets this man apart today: "" when he is well, armed and in good heart.
func _out_of_the_ordinary(w: Dictionary) -> String:
	var out := PackedStringArray()
	if w.get("called", false) and not Company.is_fit(ctx, w):
		out.append(strings.t("man.called"))
	elif not Company.is_fit(ctx, w):
		out.append(strings.t("man.wounded"))
	elif float(w.health) < 80.0:
		out.append(strings.t("man.sore"))
	if w.archetype != "chefe" and (float(w.morale) < 30.0 or Company.bond(ctx, w) == "wavering"):
		out.append(strings.t("man.waver"))
	if str(w.equipment.weapon) == "":
		out.append(strings.t("man.unarmed"))
	return " · ".join(out)


# --- the man chosen ---------------------------------------------------------------------------------------------------

func _sheet(at: Control, w: Dictionary) -> void:
	var fit := Company.is_fit(ctx, w)
	var top := row(at, 12)
	var pic := TextureRect.new()
	pic.texture = portrait(w, 32)
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pic.custom_minimum_size = Vector2(72, 60)
	top.add_child(pic)
	var id := VBoxContainer.new()
	id.add_theme_constant_override("separation", 1)
	top.add_child(id)
	text(id, "%s  %s %s" % [w.name, pips(ctx, w), strings.t("rank." + str(Company.rank(ctx, w).id))], GOLD, 19)
	if w.archetype == "chefe":
		text(id, strings.t("arch.chefe") + " · " + strings.t("trait." + str(w.trait)), INK, 16)
	else:
		text(id, strings.t("ui.co.who", {"trade": strings.t("arch." + str(w.archetype)), "id": strings.name_of(ctx, str(w.origin)), "trait": strings.t("trait." + str(w.trait))}), INK, 16)
		var since := maxi(0, Clock.day_of(state.hours) - int(w.get("joined_day", 0)))
		text(id, CompanyWords._count(strings, "ui.co.since", since, {"date": _date(int(w.get("joined_day", 0)))}), DIM, 14)
	var next := _next_rank(w)
	text(at, strings.t("ui.hp", {"n": int(w.health)}) + "  ·  " + strings.t("ui.morale", {"n": int(w.morale)})
		+ ("" if w.archetype == "chefe" else "  ·  " + strings.t("bond." + Company.bond(ctx, w), {"n": int(w.loyalty)}))
		+ "  ·  " + strings.t("ui.co.xp", {"n": int(w.xp)}) + next, INK if fit else RED, 14)
	if not fit:
		var line := row(at)
		text(line, strings.t("ui.co.cannot", {"n": ceili(float(ctx.rules.health.wounded_below) - float(w.health))}), RED, 15)
		var on: bool = w.get("called", false)
		var able := on or float(w.health) >= float(ctx.rules.health.call_above)
		button(line, strings.t("ui.co.call.off" if on else "ui.co.call.on"), func(): command.emit("call_up", [w.id, not on]), able,
			strings.t("ui.co.call.tip") if able else strings.t("err.too_hurt"), 13)
	_kit(at, w)
	_skills(at, w)
	if w.archetype != "chefe":
		_path(at, w)
	var bands := row(at)
	text(bands, strings.t("ui.co.band"), GOLD, 16)
	for g in range(1, int(ctx.rules.company.max_groups) + 1):
		var b := button(bands, Company.group_name(g), func(): command.emit("group", [w.id, g]), int(w.group) != g, strings.t("ui.co.band_tip"), 15)
		b.toggle_mode = true
		b.button_pressed = int(w.group) == g
	_record(at, w)


func _next_rank(w: Dictionary) -> String:
	for r in ctx.rules.xp.ranks:
		if int(r.xp) > int(w.xp):
			return " " + strings.t("ui.co.next", {"n": r.xp, "rank": strings.t("rank." + str(r.id))})
	return ""


## R5A: what he carries, one box to a slot, and what lies in the stores under it. Kit is dragged from the stores to a box or to
## a man in the list, from a box back to the stores, or from one man to another, who hands over what he had. The buttons do the same.
func _kit(at: Control, w: Dictionary) -> void:
	text(at, strings.t("ui.co.kit"), GOLD, 16)
	var slots := row(at, 10)
	for slot in ["weapon", "shield", "armor"]:
		var it := Company.item(state, str(w.equipment[slot]))
		var held := PanelContainer.new()
		held.name = "Slot_" + slot
		held.custom_minimum_size = Vector2((MAN_W - 40.0) / 3.0, 0)
		held.set_meta("slot", slot)
		held.set_meta("man", w.id)
		held.add_theme_stylebox_override("panel", _slot_look(slot, w.id))
		slots.add_child(held)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 3)
		col.mouse_filter = Control.MOUSE_FILTER_PASS
		held.add_child(col)
		text(col, strings.t("slot." + slot), DIM, 14)
		text(col, strings.t("item." + str(it.kind)) if not it.is_empty() else strings.t("slot.empty"), INK if not it.is_empty() else DIM, 18)
		if not it.is_empty():
			held.tooltip_text = item_tip(strings, ctx, it.kind)
		held.set_drag_forwarding(func(_at): return _drag_item(it, w.id) if not it.is_empty() else null,
			func(_at, data): return _fits(data, slot, w.id), func(_at, data): command.emit("equip", [w.id, data.item]))
		var others := _choices(w, slot)
		var mb := MenuButton.new()
		mb.name = "Change_" + slot
		mb.text = strings.t("ui.co.change")
		mb.flat = false
		mb.disabled = others.is_empty()
		mb.tooltip_text = strings.t("ui.co.change.none") if others.is_empty() else ""
		raise_(mb, 14)
		for i in others.size():
			mb.get_popup().add_item(others[i].text, i)
			mb.get_popup().set_item_tooltip(i, item_tip(strings, ctx, others[i].kind))
		mb.get_popup().id_pressed.connect(func(i): command.emit("equip", [w.id, others[i].id]))
		var acts := row(col, 6)
		acts.add_child(mb)
		button(acts, strings.t("ui.co.take_off"), func(): command.emit("unequip", [w.id, slot]), not it.is_empty(), "", 14)
	_shelf(at)


## The stores as something to drag from, and to drop on what a man should put away: one piece of each kind, with how many there are.
func _shelf(at: Control) -> void:
	var shelf := PanelContainer.new()
	shelf.name = "Shelf"
	shelf.add_theme_stylebox_override("panel", _slot_look("", ""))
	shelf.set_meta("slot", "")
	shelf.set_drag_forwarding(Callable(), func(_at, data): return data is Dictionary and str(data.get("from", "")) != "",
		func(_at, data): command.emit("unequip", [data.from, data.slot]))
	at.add_child(shelf)
	var flow := HFlowContainer.new()
	flow.custom_minimum_size.x = MAN_W - 40.0
	flow.mouse_filter = Control.MOUSE_FILTER_PASS
	shelf.add_child(flow)
	var kinds := {}
	for it in Company.spare_items(state, ctx, ""):
		kinds.get_or_add(it.kind, []).append(it)
	text(flow, strings.t("ui.co.shelf" if not kinds.is_empty() else "ui.co.shelf.empty") + "  ", DIM, 14)
	for kind in kinds:
		var piece := button(flow, strings.t("item." + str(kind)) + (" ×%d" % kinds[kind].size() if kinds[kind].size() > 1 else ""), Callable(), true, item_tip(strings, ctx, kind), 15)
		piece.name = "Piece_" + str(kind)
		piece.mouse_default_cursor_shape = Control.CURSOR_DRAG
		piece.set_drag_forwarding(func(_at): return _drag_item(kinds[kind][0], ""), func(_at, data): return data is Dictionary and str(data.get("from", "")) != "",
			func(_at, data): command.emit("unequip", [data.from, data.slot]))


func _drag_item(it: Dictionary, from: String) -> Dictionary:
	var pv := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.27, 0.21, 0.12, 0.96)
	sb.border_color = GOLD
	sb.set_border_width_all(1)
	sb.set_content_margin_all(7)
	pv.add_theme_stylebox_override("panel", sb)
	text(pv, strings.t("item." + str(it.kind)), Color("fff0cb"), 17)
	set_drag_preview(pv)
	return {"item": it.id, "slot": str(ctx.rules.items[it.kind].slot), "from": from}


func _fits(data: Variant, slot: String, man: String) -> bool:
	return data is Dictionary and data.has("item") and data.slot == slot and data.from != man


## A box's look: gold where what is being dragged can go, faded where it cannot.
func _slot_look(slot: String, man: String) -> StyleBoxFlat:
	var data: Variant = get_viewport().gui_get_drag_data() if is_inside_tree() and get_viewport().gui_is_dragging() else null
	var carrying: bool = data is Dictionary and data.has("item")
	var open: bool = carrying and (_fits(data, slot, man) if slot != "" else data.from != "")
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.33, 0.26, 0.12) if open else Color(0.115, 0.108, 0.085, 0.45 if carrying else 1.0)
	sb.border_color = GOLD if open else Color("4a3d28")
	sb.set_border_width_all(2 if open else 1)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(8 if open else 9)
	return sb


func _notification(what: int) -> void:
	if what in [NOTIFICATION_DRAG_BEGIN, NOTIFICATION_DRAG_END] and is_visible_in_tree():
		for held in find_children("*", "PanelContainer", true, false).filter(func(c): return c.has_meta("slot")):
			held.add_theme_stylebox_override("panel", _slot_look(held.get_meta("slot"), held.get_meta("man", "")))


## What he could take in `slot`: one of each kind from the stores, then what the others carry, with the holder's name.
func _choices(w: Dictionary, slot: String) -> Array:
	var out := []
	var seen := {}
	for it in Company.spare_items(state, ctx, slot):
		seen[it.kind] = int(seen.get(it.kind, 0)) + 1
		if int(seen[it.kind]) == 1:
			out.append({"id": it.id, "kind": it.kind, "text": ""})
	for o in out:
		o.text = strings.t("ui.co.from_stores", {"item": strings.t("item." + str(o.kind)), "n": seen[o.kind]})
	for m in state.company.warriors:
		var it := Company.item(state, str(m.equipment[slot]))
		if m.id != w.id and not it.is_empty():
			out.append({"id": it.id, "kind": it.kind, "text": strings.t("ui.co.from_man", {"item": strings.t("item." + str(it.kind)), "name": m.name})})
	return out


## How he fights today against an ordinary man with the same health: only what differs.
func _skills(at: Control, w: Dictionary) -> void:
	if w.archetype == "chefe":
		text(at, strings.t("fight.chief"), INK, 15, MAN_W - 20.0)
	var f := Company.fighting(w, ctx.rules, state)
	var line := row(at, 12)
	var title := text(line, strings.t("ui.co.fights"), GOLD, 16)
	var said := 0
	for k in ["damage", "block", "pierce", "taken", "throw", "ambush", "speed", "stamina"]:
		var by := roundi((float(f[k]) if k in ["block", "pierce"] else float(f[k]) - 1.0) * 100.0)
		if by == 0 or (k == "throw" and not f["class"] in ["javelin", "sling"]):
			continue
		var good := by < 0 if k in ["taken", "stamina"] else by > 0
		text(line, "%s %s%%" % [strings.t("fight." + k), signed(by)], GREEN if good else RED, 15).tooltip_text = strings.t("fight.%s.tip" % k)
		said += 1
	if int(f.ammo) > 0:
		text(line, strings.t("fight.ammo", {"n": f.ammo}), GREEN, 15)
	elif said == 0 and w.archetype == "chefe":
		title.text = ""
	elif said == 0:
		text(line, strings.t("fight.plain"), INK, 15)
	if f.strange:
		text(at, strings.t("fight.strange"), RED, 15)
	elif f["class"] == "":
		text(at, strings.t("fight.unarmed"), RED, 15)


func _path(at: Control, w: Dictionary) -> void:
	var line := row(at)
	text(line, strings.t("ui.co.path"), GOLD, 16)
	if str(w.path) != "":
		var on := Company.path_active(w, ctx.rules, state)
		text(line, strings.t("path." + str(w.path)), INK, 16)
		text(at, strings.t("path.%s.why" % w.path) if on else strings.t("path.%s.idle" % w.path), DIM if on else RED, 15, MAN_W - 20.0)
		return
	var reasons := {}
	for p in ctx.rules.paths:
		if not ctx.rules.paths[p] is Dictionary:
			continue
		var why := Commands.train_why(state, ctx, w.id, p)
		var tip := strings.t("path.%s.why" % p) + "\n" + _effects(ctx.rules.paths[p].battle) + ("" if why == "" else "\n" + strings.t("err." + why))
		button(line, strings.t("path." + str(p)), func(): command.emit("train", [w.id, p]), why == "", tip, 15).name = "Path_" + str(p)
		reasons[why] = true
	var t: Dictionary = ctx.rules.training
	if reasons.size() == 1 and not reasons.has(""):
		text(at, strings.t("err." + str(reasons.keys()[0])), DIM, 15, MAN_W - 20.0)
	else:
		text(at, strings.t("ui.co.path.cost", {"hours": t.hours, "food": t.food}), DIM, 15, MAN_W - 20.0)


## "guard +10% · pace −8%", from the rules themselves.
func _effects(battle: Dictionary) -> String:
	var out := PackedStringArray()
	for k in battle:
		out.append(strings.t("fight.ammo", {"n": "+%d" % int(battle[k])}) if k == "ammo" else
			"%s %s%%" % [strings.t("fight." + str(k)), signed((float(battle[k]) - (0.0 if k in ["block", "pierce"] else 1.0)) * 100.0)])
	return " · ".join(out)


func _record(at: Control, w: Dictionary) -> void:
	text(at, strings.t("ui.co.record"), GOLD, 16)
	var s: Dictionary = w.service
	text(at, strings.t("ui.co.record.sum", {"battles": s.battles, "won": s.won, "kills": s.kills, "wounds": s.wounds}) if int(s.battles) > 0 else strings.t("ui.co.record.none"), INK, 15)
	var log: Array = s.log.duplicate()
	log.reverse()
	for e in log.slice(0, 6):
		text(at, "%s  %s" % [_date(int(e.d)), log_line(strings, ctx, e)], DIM, 14)


static func log_line(strings: Strings, ctx: SimContext, e: Dictionary) -> String:
	var a := {}
	for k in e.a:
		a[k] = strings.name_of(ctx, str(e.a[k])) if k == "id" else (strings.t(str(k) + "." + str(e.a[k])) if k in ["type", "outcome", "rank", "path"] else e.a[k])
	return strings.t("log." + str(e.c) + (".kills" if e.c == "battle" and int(e.a.get("kills", 0)) > 0 else ""), a)


func _date(day: int) -> String:
	var d := Clock.date(ctx, day)
	return strings.t("ui.co.date", {"day": d.day_of_month, "month": strings.t("month." + d.month)})


# --- the men in the villages ------------------------------------------------------------------------------------------

## R5D: who is not marching, where he is, how he was when the company last heard, and what brings him back.
func _away() -> void:
	var wide := LIST_W + MAN_W + 16.0
	if Company.mending(state).is_empty():
		text(box, strings.t("ui.co.away.none"), DIM, 16, wide)
	var list := scroller(box, Vector2(wide, TALL + 110.0), 4)
	for guard in [false, true]:
		var men: Array = Company.mending(state).filter(func(w): return Garrison.is_guard(w) == guard)
		if men.is_empty():
			continue
		text(list, strings.t("ui.co.away.guards" if guard else "ui.co.away.mending", {"n": men.size()}), GOLD, 18)
		men.sort_custom(func(a, b): return [a.at, a.id] < [b.at, b.id])
		for w in men:
			var word: Dictionary = w.get("word", w)
			var fit := Company.is_fit(ctx, word)
			var r := row(list, 12)
			r.name = "Away_" + str(w.id)
			var pic := TextureRect.new()
			pic.texture = portrait(w, 24)
			pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			pic.custom_minimum_size = Vector2(48, 38)
			pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			r.add_child(pic)
			for x in [[w.name, INK, 120], [pips(ctx, w), GOLD, 50], [strings.t("arch." + str(w.archetype)), DIM, 100], [arms(state, strings, w), INK, 220],
					[strings.name_of(ctx, w.at), GOLD, 100], [strings.t("ui.hp", {"n": roundi(float(word.health))}), INK if fit else RED, 70],
					[NetworkPanel.away_state(state, ctx, strings, w), GREEN if fit else INK, 210], [NetworkPanel.heard(state, strings, w), DIM, 210]]:
				var l := text(r, x[0], x[1], 16)
				l.custom_minimum_size.x = x[2]
				l.clip_text = true
				l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			button(r, strings.t("ui.co.away.open", {"id": strings.name_of(ctx, w.at)}), func(): command.emit("villages", [w.at]), true, "", 15).size_flags_vertical = Control.SIZE_SHRINK_CENTER


# --- the stores and the gone ------------------------------------------------------------------------------------------

func _stores() -> void:
	var c: Dictionary = state.company
	var wide := LIST_W + MAN_W + 16.0
	var need := Company.food_per_day(state, ctx, ctx.region.kind_at(Region.cell_of(Vision.company_pos(state))))
	var line := row(box, 14)
	text(line, strings.t("ui.food", {"food": int(c.food), "days": int(float(c.food) / maxf(0.1, need))}) + "  ·  " + strings.t("ui.silver", {"n": c.silver})
		+ ("  ·  " + strings.t("cond.load") if Company.load_factor(state, ctx) < 1.0 else ""), INK, 15)
	if Spoils.due(state, ctx):
		button(line, strings.t("ui.spoils"), func(): command.emit("spoils", []))
	elif c.has("report"):
		button(line, strings.t("ui.sp.last"), func(): command.emit("spoils", []))
	_works()
	hint(text(box, strings.t("ui.co.stores.head"), GOLD, 17), strings.t("ui.co.stores.why"))
	var used := Company.equipped_ids(state)
	var list := scroller(box, Vector2(wide, TALL - 75.0), 6)     # the works stand above it
	for kind in ctx.rules.items:
		var all: Array = c.items.filter(func(it): return it.kind == kind)
		if all.is_empty():
			continue
		var spare: Array = all.filter(func(it): return not used.has(it.id))
		var r := row(list, 14)
		text(r, strings.t("item." + str(kind)), GOLD if ctx.rules.items[kind].get("roman", false) else INK, 17).custom_minimum_size.x = 150
		text(r, strings.t("ui.co.spare", {"n": spare.size(), "used": all.size() - spare.size()}), INK if not spare.is_empty() else DIM, 16).custom_minimum_size.x = 210
		var mb := MenuButton.new()
		mb.name = "Give_" + str(kind)
		mb.text = strings.t("ui.equip")
		mb.flat = false
		mb.disabled = spare.is_empty()
		raise_(mb, 15)
		var men := _suited(kind)
		for i in men.size():
			mb.get_popup().add_item(_suit_text(men[i], kind), i)
		mb.get_popup().id_pressed.connect(func(i): command.emit("equip", [men[i].id, spare[0].id]))
		r.add_child(mb)
		text(r, item_tip(strings, ctx, kind), DIM, 15)


## R5E, R6B: what is built here to be set down before a battle: the materials in hand and where they are cut, what each work
## takes, and why it cannot be built now. One press builds as many as are wanted.
func _works() -> void:
	var c: Dictionary = state.company
	var job := Works.job(state)
	hint(text(box, strings.t("ui.works"), GOLD, 17), strings.t("ui.works.why"))
	var about := row(box, 14)
	text(about, strings.t("ui.works.hands", {"n": Works.hands(state, ctx), "load": roundi(Company.carried(state, ctx)), "cap": roundi(Company.capacity(state, ctx))}), INK, 15)
	if not job.is_empty():
		var left := maxi(1, ceili(float(job.get("end", job.until)) - float(state.hours)))
		text(about, strings.t("ui.works.cutting" if job.what == "cut" else "ui.works.building", {"n": job.get("left", job.get("n", 0)), "what": strings.t("item." + str(job.get("good", job.get("kind", "")))), "hours": left}), GOLD, 15)
		button(about, strings.t("ui.works.stop"), func(): command.emit("stop_work", []), true, strings.t("ui.works.stop.tip." + str(job.what)), 14).name = "Stop_work"
	for good in ctx.rules.materials:
		if good == "about":
			continue
		var line := row(box, 14)
		_good(line, good)
		text(line, strings.t("ui.works.have", {"n": int(c.get("materials", {}).get(good, 0))}), INK, 16).custom_minimum_size.x = 120
		var why := Commands.cut_why(state, ctx, good)
		button(line, strings.t("ui.works.cut", {"hours": ctx.rules.materials[good].hours, "n": Works.cut_yield(state, ctx, good)}), func(): command.emit("cut", [good]), why == "", _err(why), 15).name = "Cut_" + good
		if why != "" and job.is_empty():
			text(line, _err(why), DIM, 15)
	for kind in ["stakes", "fire_roll"]:
		var it: Dictionary = ctx.rules.works[kind]
		var line := row(box, 14)
		_good(line, kind)
		text(line, strings.t("ui.works.have.of", {"n": int(c.get("works", {}).get(kind, 0)), "most": ctx.rules.works.most}), INK, 16).custom_minimum_size.x = 120
		var needs := PackedStringArray()
		for good in it.needs:
			needs.append("%d %s" % [int(it.needs[good]), strings.t("item." + str(good))])
		text(line, strings.t("ui.works.each", {"needs": ", ".join(needs), "crew": it.crew, "load": it.load}), DIM, 15).custom_minimum_size.x = 300
		for n in range(1, int(ctx.rules.works.most) + 1):
			var no := Commands.make_why(state, ctx, kind, n)
			button(line, strings.t("ui.works.make", {"n": n, "hours": Works.build_hours(state, ctx, kind, n)}), func(): command.emit("make", [kind, n]), no == "", _err(no), 15).name = "Make_%s_%d" % [kind, n]
		var why := Commands.make_why(state, ctx, kind)
		if why != "" and job.is_empty():
			text(line, _err(why), RED, 15)


func _good(line: Control, good: String) -> void:
	var pic := TextureRect.new()
	pic.texture = GoodsLook.icon(good)
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.custom_minimum_size = Vector2(22, 22)
	line.add_child(pic)
	var l := text(line, GoodsLook.name_of(strings, good), INK, 17)
	l.custom_minimum_size.x = 120
	hint(l, GoodsLook.tip(strings, ctx, good))


func _err(why: String) -> String:
	return strings.t("err." + why) if why != "" else ""


## Everybody, those who know the weapon and have the worst one first.
func _suited(kind: String) -> Array:
	var it: Dictionary = ctx.rules.items[kind]
	var has := func(w: Dictionary) -> float:
		var held := Company.item(state, str(w.equipment[it.slot]))
		var knows: bool = not it.has("class") or it["class"] in ctx.rules.archetypes[w.archetype].trade
		return (0.0 if knows else 10.0) + (0.0 if held.is_empty() else float(ctx.rules.items[held.kind].power))
	var men: Array = state.company.warriors.duplicate()
	men.sort_custom(func(a, b): return a.id < b.id if has.call(a) == has.call(b) else has.call(a) < has.call(b))
	return men


func _suit_text(w: Dictionary, kind: String) -> String:
	var it: Dictionary = ctx.rules.items[kind]
	var held := Company.item(state, str(w.equipment[it.slot]))
	var out := "%s %s · %s" % [w.name, pips(ctx, w), strings.t("item." + str(held.kind)) if not held.is_empty() else strings.t("slot.empty")]
	return out if not it.has("class") or it["class"] in ctx.rules.archetypes[w.archetype].trade else out + " · " + strings.t("ui.co.untrained")


## What an item does, from its own data.
static func item_tip(strings: Strings, ctx: SimContext, kind: String) -> String:
	var it: Dictionary = ctx.rules.items[kind]
	var out := PackedStringArray([strings.t("item.%s.tip" % kind)])
	if it.has("speed"):
		out.append(strings.t("item.heavy", {"n": roundi((1.0 - float(it.speed)) * 100.0)}))
	return " ".join(out)


func _gone() -> void:
	var wide := LIST_W + MAN_W + 16.0
	var list := scroller(box, Vector2(wide, TALL + 150.0), 6)
	var fallen: Array = state.company.fallen.duplicate()
	var left: Array = state.company.get("deserted", []).duplicate()
	if fallen.is_empty() and left.is_empty():
		text(list, strings.t("ui.co.gone.none"), INK, 17)
	if not fallen.is_empty():
		text(list, strings.t("ui.co.gone.fallen", {"n": fallen.size()}), GOLD, 16)
	fallen.reverse()
	for f in fallen:
		var rank := strings.t("rank." + str(Company.rank(ctx, f).id))
		text(list, strings.t("ui.co.gone.dead", {"name": f.name, "rank": rank, "id": strings.name_of(ctx, str(f.origin)), "date": _date(int(f.day)),
			"days": maxi(0, int(f.day) - int(f.get("joined_day", f.day))), "battles": f.get("battles", 0), "kills": f.get("kills", 0)}), INK, 14, wide - 20.0)
	if not left.is_empty():
		text(list, strings.t("ui.co.gone.left", {"n": left.size()}), GOLD, 16)
	left.reverse()
	for f in left:
		text(list, strings.t("ui.co.gone.home" if f.took.is_empty() else "ui.co.gone.took", {"name": f.name, "id": strings.name_of(ctx, str(f.origin)), "date": _date(int(f.day)),
			"names": SpoilsPanel.kinds(strings, f.took)}), INK, 14, wide - 20.0)


## The warrior's idle frame on the O Vau people sheet; the look follows the warrior's id, as in battle.
func portrait(w: Dictionary, px: int) -> AtlasTexture:
	var at := AtlasTexture.new()
	at.atlas = VauArt.sheet(px)
	var cell := VauArt.cell(px)
	var look := VauArt.look_of(str(w.id).substr(1).to_int())
	var line := int(VauArt.ROLE_ROW[ROLE.get(w.archetype, "lanceiro")]) * 4 + look
	at.region = Rect2(VauArt.FRAME_IDLE * cell.x, line * cell.y, cell.x, cell.y)
	return at


## One mark to a rank, filled up to his.
static func pips(ctx: SimContext, w: Dictionary) -> String:
	var ranks: Array = ctx.rules.xp.ranks
	var i := ranks.map(func(r): return r.id).find(Company.rank(ctx, w).id)
	return "◆".repeat(i + 1) + "◇".repeat(ranks.size() - i - 1)
