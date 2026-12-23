class_name CompanyPanel
extends PanelContainer
## PROVISIONAL company management view (P3): the band as cards in group columns, with the modular O Vau sprites. It
## reads the state and only emits `command` ("group", "equip", "roster"); the HUD forwards it like any other button.
## V0.10b.1: it opens with the company's condition in a few sentences and its two standing orders. A warrior's card says
## only what is out of the ordinary (hurt, losing heart, unarmed); his numbers are in its tooltip. Drag a card onto another column (or press its group button) to regroup.
## Above `COMPACT_FROM` warriors the cards shrink to one line so dozens still fit without scrolling forever.

signal command(name: String, args: Array)

const COMPACT_FROM := 24
const INK := Color("ddd3b8")
const DIM := Color("9a917a")
const GOLD := Color("e3c167")
const RED := Color("c8463a")
## Campaign archetype → sprite role on the O Vau sheet (the battle fields scouts as spearmen too).
const ROLE := {"chefe": "viriato", "espadeiro": "espadeiro", "lanceiro": "lanceiro", "fundeiro": "fundeiro",
	"batedor": "lanceiro"}

var state: Dictionary
var ctx: SimContext
var strings: Strings
var filter := "all"   # all | wounded | recruits
var _box: VBoxContainer


func _init() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.075, 0.065, 0.95)
	sb.border_color = Color("4a4434")
	sb.set_border_width_all(1)
	sb.set_content_margin_all(12)
	add_theme_stylebox_override("panel", sb)
	_box = VBoxContainer.new()
	add_child(_box)


## Rebuilds every card from the state (called when the state's revision changes while the panel is open).
func rebuild() -> void:
	for ch in _box.get_children():
		ch.queue_free()
	var c: Dictionary = state.company
	var compact: bool = c.warriors.size() > COMPACT_FROM
	var head := HBoxContainer.new()
	_box.add_child(head)
	_label(head, strings.t("ui.roster") + "  ·  " + strings.t("ui.men", {"fit": Company.fit_count(state, ctx), "all": c.warriors.size()}), GOLD, 18)
	for f in ["all", "wounded", "recruits"]:
		var b := Button.new()
		b.text = strings.t("ui.co.filter." + f)
		b.toggle_mode = true
		b.button_pressed = filter == f
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func(): filter = f; rebuild())
		head.add_child(b)
	var close := Button.new()
	close.text = strings.t("ui.close")
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(func(): command.emit("roster", []))
	head.add_child(close)
	var words := _label(_box, CompanyWords.condition(state, ctx, strings), INK, 15)
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.custom_minimum_size.x = 1030
	for id in ["night_camp", "short_rations"]:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		_box.add_child(line)
		var said := CompanyWords.order(state, ctx, strings, id)
		var o := Button.new()
		o.text = said[0]
		o.custom_minimum_size.x = 210
		o.add_theme_font_size_override("font_size", 14)
		var raised := StyleBoxFlat.new()   # it can be pressed: say so
		raised.bg_color = Color(0.25, 0.2, 0.12)
		raised.set_content_margin_all(5)
		o.add_theme_stylebox_override("normal", raised)
		o.focus_mode = Control.FOCUS_NONE
		o.pressed.connect(func(): command.emit("order", [id, not state.company.get(id, false)]))
		line.add_child(o)
		_label(line, said[1], DIM, 13)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1036, 540)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_box.add_child(scroll)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 8)
	scroll.add_child(cols)
	var groups := int(ctx.rules.company.max_groups)
	var spare := Company.spare_items(state, ctx)
	for n in range(1, groups + 1):
		cols.add_child(_column(n, groups, compact, spare))
	if not c.fallen.is_empty():
		var names := PackedStringArray()
		for f in c.fallen:
			names.append("%s (%s)" % [f.name, strings.name_of(ctx, str(f.origin))])
		var l := _label(_box, strings.t("ui.fallen", {"names": ", ".join(names)}), DIM, 12)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 1030


func _column(n: int, groups: int, compact: bool, spare: Array) -> Control:
	var men: Array = state.company.warriors.filter(func(w): return int(w.group) == n)
	var col := PanelContainer.new()
	col.custom_minimum_size.x = (1036.0 - 8.0 * (groups - 1)) / groups
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.11, 0.09, 0.9)
	sb.set_content_margin_all(6)
	col.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	col.add_child(v)
	var fit := men.filter(func(w): return Company.is_fit(ctx, w)).size()
	var morale := 0.0
	for w in men:
		morale += float(w.morale)
	_label(v, strings.t("ui.co.named_group", {"n": n, "name": Company.group_name(n), "fit": fit, "all": men.size(),
		"morale": int(morale / maxf(1.0, men.size()))}), GOLD, 14)
	var all_fit: Array = state.company.warriors.filter(func(w): return Company.is_fit(ctx, w))
	var leader := Company.field_leader(all_fit)
	var deployed := men.filter(func(w): return Company.is_fit(ctx, w) and w.id != leader.get("id", ""))
	var profile := Company.group_profile(deployed, ctx.rules)
	var summary := strings.t("ui.co.band_profile", {
		"specialty": strings.t("ui.co.spec." + profile.specialty),
		"tier": strings.t("ui.co.tier." + str(profile.tier)),
		"service": "%.1f" % float(profile.service),
		"veterans": profile.veterans})
	var profile_label := _label(v, summary if profile.count > 0 else strings.t("ui.co.no_band"), DIM, 11)
	profile_label.tooltip_text = strings.t("ui.co.band_tip")
	# Dropping a card anywhere on the column (cards included) moves the warrior here.
	var can_drop := func(_at, data): return data is Dictionary and data.has("wid")
	var drop := func(_at, data): command.emit("group", [data.wid, n])
	col.set_drag_forwarding(Callable(), can_drop, drop)
	for w in men:
		if filter == "wounded" and Company.is_fit(ctx, w):
			continue
		if filter == "recruits" and Company.rank(ctx, w).id != "recruta":
			continue
		var card := _compact_card(w, groups) if compact else _card(w, groups, spare)
		card.set_drag_forwarding(func(_at): return _drag(w), can_drop, drop)
		v.add_child(card)
	return col


func _drag(w: Dictionary) -> Dictionary:
	var pv := TextureRect.new()
	pv.texture = portrait(w, 32)
	set_drag_preview(pv)
	return {"wid": w.id}


func _card(w: Dictionary, groups: int, spare: Array) -> Control:
	var fit := Company.is_fit(ctx, w)
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.15, 0.12) if fit else Color(0.24, 0.11, 0.09)
	sb.border_color = GOLD if w.archetype == "chefe" else Color("4a4434")
	sb.set_border_width_all(1)
	sb.set_content_margin_all(4)
	card.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	card.add_child(row)
	var pic := TextureRect.new()
	pic.texture = portrait(w, 32)
	pic.custom_minimum_size = Vector2(72, 56)
	pic.modulate = Color.WHITE if fit else Color(1, 0.6, 0.55)
	pic.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(pic)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 1)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	var rk := Company.rank(ctx, w)
	_label(info, "%s  %s" % [w.name, _pips(rk.id)], INK, 13)
	_label(info, "%s · %s" % [strings.t("arch." + str(w.archetype)), strings.t("trait." + str(w.trait))], DIM if fit else RED, 10)
	var odd := _out_of_the_ordinary(w)
	if odd != "":
		_label(info, odd, RED if not fit else GOLD, 11)
	card.tooltip_text = _numbers(w)
	var kit := HBoxContainer.new()
	info.add_child(kit)
	for slot in ["weapon", "shield", "armor"]:
		var it := Company.item(state, str(w.equipment[slot]))
		if not it.is_empty():
			_chip(kit, strings.t("item." + str(it.kind)), ctx.rules.items[it.kind].get("roman", false))
	var tools := VBoxContainer.new()
	row.add_child(tools)
	_small_button(tools, "G%d" % int(w.group), "group", [w.id, int(w.group) % groups + 1])
	if not spare.is_empty():
		var mb := MenuButton.new()
		mb.text = "+"
		mb.tooltip_text = strings.t("ui.equip")
		for i in spare.size():
			mb.get_popup().add_item(strings.t("item." + str(spare[i].kind)), i)
		var ids := spare.map(func(it): return it.id)
		mb.get_popup().id_pressed.connect(func(i): command.emit("equip", [w.id, ids[i]]))
		tools.add_child(mb)
	return card


## What sets this man apart today: "" when he is well, armed and in good heart.
func _out_of_the_ordinary(w: Dictionary) -> String:
	var out := PackedStringArray()
	if not Company.is_fit(ctx, w):
		out.append(strings.t("man.wounded"))
	elif float(w.health) < 80.0:
		out.append(strings.t("man.sore"))
	if float(w.morale) < 30.0:
		out.append(strings.t("man.waver"))
	if str(w.equipment.weapon) == "":
		out.append(strings.t("man.unarmed"))
	return " · ".join(out)


func _numbers(w: Dictionary) -> String:
	return " · ".join([strings.t("ui.hp", {"n": int(w.health)}), strings.t("ui.morale", {"n": int(w.morale)}), strings.t("ui.co.xp", {"n": int(w.xp)})])


## One line per warrior for big bands: small sprite, name, rank, and what is out of the ordinary.
func _compact_card(w: Dictionary, groups: int) -> Control:
	var fit := Company.is_fit(ctx, w)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	var pic := TextureRect.new()
	pic.texture = portrait(w, 24)
	pic.custom_minimum_size = Vector2(54, 42)
	pic.modulate = Color.WHITE if fit else Color(1, 0.6, 0.55)
	pic.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(pic)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 1)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	_label(info, "%s %s" % [w.name, _pips(Company.rank(ctx, w).id)], INK if fit else RED, 11)
	_label(info, _out_of_the_ordinary(w), RED if not fit else GOLD, 10)
	row.tooltip_text = _numbers(w)
	_small_button(row, "G%d" % int(w.group), "group", [w.id, int(w.group) % groups + 1])
	return row


## The warrior's idle frame on the O Vau people sheet; the look follows the warrior's id, as in battle.
func portrait(w: Dictionary, px: int) -> AtlasTexture:
	var at := AtlasTexture.new()
	at.atlas = VauArt.sheet(px)
	var cell := VauArt.cell(px)
	var look := VauArt.look_of(str(w.id).substr(1).to_int())
	var row := int(VauArt.ROLE_ROW[ROLE.get(w.archetype, "lanceiro")]) * 4 + look
	at.region = Rect2(VauArt.FRAME_IDLE * cell.x, row * cell.y, cell.x, cell.y)
	return at


func _pips(rank_id: String) -> String:
	var ranks: Array = ctx.rules.xp.ranks
	var i := ranks.map(func(r): return r.id).find(rank_id)
	return "◆".repeat(i + 1) + "◇".repeat(ranks.size() - i - 1)


func _chip(parent: Control, text: String, roman: bool) -> void:
	var l := _label(parent, text, GOLD if roman else INK, 9)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.25, 0.2, 0.12) if roman else Color(0.2, 0.19, 0.15)
	sb.set_content_margin_all(2)
	l.add_theme_stylebox_override("normal", sb)


func _small_button(parent: Control, text: String, cmd: String, args: Array) -> void:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 10)
	b.tooltip_text = strings.t("ui.group", {"n": args[1]}) + "\n" + strings.t("ui.co.hint")
	b.pressed.connect(func(): command.emit(cmd, args))
	parent.add_child(b)


func _label(parent: Control, text: String, col: Color, size_px: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(l)
	return l

