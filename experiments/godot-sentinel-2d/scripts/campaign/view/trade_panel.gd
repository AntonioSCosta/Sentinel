class_name TradePanel
extends Pane
## R6B: buying and selling with the village or the merchant beside the company. The player sets how many of each good change
## hands, sees at once what it does to the silver, the load and the food, and agrees to all of it together. The rules, the
## prices and every refusal are Trade's; nothing is decided here.

signal command(name: String, args: Array)

const W := 954.0
const COLS := [190.0, 118.0, 72.0, 238.0, 72.0, 118.0]
const GROUPS := {"food": ["food"], "material": ["material"], "arms": ["weapon", "shield", "armor"]}

var state: Dictionary
var ctx: SimContext
var strings: Strings
var who := ""
var lines := {}      ## good -> how many we take (above 0) or hand over (below 0)


## Opens on `at`, or on the first within reach.
func open_on(at := "") -> void:
	var near := Trade.partners(state, ctx)
	who = at if at in near else (near[0] if not near.is_empty() else "")
	lines = {}


func rebuild() -> void:
	clear()
	var near := Trade.partners(state, ctx)
	if not who in near:
		open_on()
	head(strings.t("ui.trade.title", {"id": strings.name_of(ctx, who)}) if who != "" else strings.t("ui.trade"), strings.t("ui.close"))
	if who == "":
		text(box, strings.t("ui.trade.nobody"), INK, 15, 560)
		reset_size()
		return
	if near.size() > 1:
		var tabs := row(box)
		for id in near:
			var b := button(tabs, strings.name_of(ctx, id), func(): _turn(id), true, "", 15)
			b.name = "With_" + id
			b.toggle_mode = true
			b.set_pressed_no_signal(id == who)
	var d := Trade.partner(state, ctx, who)
	var shut := Trade.shut(state, ctx, who)
	if shut != "":
		text(box, strings.t("err." + shut), RED, 15, 560)
		reset_size()
		return
	text(box, strings.t("ui.trade.silver", {"n": state.company.silver, "they": d.silver}), INK, 16)
	var top := row(box, 10)
	for i in COLS.size():
		var l := text(top, strings.t("ui.trade.col.%d" % i), DIM, 14)
		l.custom_minimum_size.x = COLS[i]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_CENTER
	var shown := Trade.goods(ctx).filter(func(g): return Trade.stock(d, g) > 0 or Trade.ours(state, ctx, g) > 0)
	var list := scroller(box, Vector2(W, minf(430.0, 30.0 * (shown.size() + 3))), 2)
	for group in GROUPS:
		var its: Array = shown.filter(func(g): return Trade.category(ctx, g) in GROUPS[group])
		if its.is_empty():
			continue
		text(list, strings.t("ui.trade.group." + group), GOLD, 15)
		for good in its:
			_line(list, d, good)
	_sum()
	reset_size()


func _line(list: Control, d: Dictionary, good: String) -> void:
	var r := row(list, 10)
	r.name = "Row_" + good
	var theirs := Trade.stock(d, good)
	var our := Trade.ours(state, ctx, good)
	var n := int(lines.get(good, 0))
	var id := row(r, 6)
	id.custom_minimum_size.x = COLS[0]
	var pic := TextureRect.new()
	pic.texture = GoodsLook.icon(good)
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.custom_minimum_size = Vector2(22, 20)
	id.add_child(pic)
	hint(text(id, GoodsLook.name_of(strings, good), INK, 16), GoodsLook.tip(strings, ctx, good) + "\n" + strings.t("ui.trade.weighs", {"n": snappedf(Trade.weight(ctx, good), 0.1)}))
	var much := Trade.supply(ctx, d, good)
	_cell(r, 1, str(theirs - maxi(n, 0) + maxi(-n, 0)) + ("" if much == "usual" or theirs == 0 else "  " + strings.t("ui.trade." + much)), GREEN if much == "plenty" else INK)
	_cell(r, 2, _coin(Trade.buy_price(state, ctx, d, good)) if theirs > 0 else "–", INK)
	var mid := row(r, 4)
	mid.custom_minimum_size.x = COLS[3]
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	var least := -mini(our, Trade.wants(ctx, d, good))
	for step in [-5, -1]:
		_step(mid, good, step, n > least, _why_not_sell(d, good, our, n, least))
	var what := text(mid, "0" if n == 0 else strings.t("ui.trade.buy" if n > 0 else "ui.trade.give", {"n": absi(n)}), DIM if n == 0 else (GOLD if n > 0 else GREEN), 15)
	what.name = "N_" + good
	what.custom_minimum_size.x = 88
	what.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for step in [1, 5]:
		_step(mid, good, step, n < theirs, strings.t("err.no_stock"))
	_cell(r, 4, _coin(Trade.sell_price(ctx, d, good)) if our > 0 else "–", INK)
	_cell(r, 5, str(our + n), INK)


func _why_not_sell(_d: Dictionary, good: String, our: int, n: int, least: int) -> String:
	if our == 0 and Trade.category(ctx, good) in GROUPS.arms and state.company.items.any(func(it): return it.kind == good):
		return strings.t("err.not_spare")
	return strings.t("err.enough" if our > -least and n <= least else "err.none_left")


func _step(parent: Control, good: String, by: int, enabled: bool, why: String) -> void:
	var b := button(parent, ("+" if by > 0 else "−") + ("5" if absi(by) == 5 else ""), func(): _change(good, by), enabled, "" if enabled else why, 15)
	b.name = "%s_%s%d" % [good, "p" if by > 0 else "m", absi(by)]
	b.custom_minimum_size.x = 30


func _cell(r: Control, i: int, what: String, col: Color) -> void:
	var l := text(r, what, col, 15)
	l.custom_minimum_size.x = COLS[i]
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _coin(n: float) -> String:
	return "–" if n < 0.0 else str(snappedf(n, 0.1)).trim_suffix(".0")


## What it comes to, and the one button that does it.
func _sum() -> void:
	var q := Trade.quote(state, ctx, who, lines)
	var some := lines.values().any(func(n): return n != 0)
	var foot := row(box, 14)
	var say := VBoxContainer.new()
	say.custom_minimum_size.x = W - 250.0
	foot.add_child(say)
	text(say, strings.t("ui.trade.sum", {"cost": q.cost, "gain": q.gain, "left": q.silver}) if some else strings.t("ui.trade.none"), INK if some else DIM, 16).name = "Sum"
	var food := float(state.company.food) + int(lines.get(Trade.FOOD, 0))
	var need := maxf(0.1, Company.food_per_day(state, ctx, ctx.region.kind_at(Region.cell_of(Vision.company_pos(state)))))
	var pace := roundi(float(q.pace) * 100.0)
	text(say, strings.t("ui.trade.after", {"load": roundi(q.load), "cap": roundi(q.cap), "days": int(food / need)}) + ("  ·  " + strings.t("ui.trade.slow", {"n": 100 - pace}) if pace < 100 else ""), RED if pace < 100 else DIM, 14)
	if some and not q.ok:
		text(say, strings.t("err." + str(q.why)), RED, 14)
	button(foot, strings.t("ui.trade.clear"), func(): _clear(), some, "", 15).name = "Clear"
	button(foot, strings.t("ui.trade.agree"), func(): command.emit("deal", [who, lines.duplicate()]), q.ok, strings.t("err." + str(q.why)) if not q.ok and some else "", 17).name = "Agree"


func _change(good: String, by: int) -> void:
	var d := Trade.partner(state, ctx, who)
	lines[good] = clampi(int(lines.get(good, 0)) + by, -mini(Trade.ours(state, ctx, good), Trade.wants(ctx, d, good)), Trade.stock(d, good))
	rebuild()


func _clear() -> void:
	lines = {}
	rebuild()


func _turn(id: String) -> void:
	open_on(id)
	rebuild()
