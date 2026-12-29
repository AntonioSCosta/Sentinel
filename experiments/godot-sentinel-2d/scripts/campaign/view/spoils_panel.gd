class_name SpoilsPanel
extends Pane
## R4: after a battle, what it cost and what it brought, and the one decision it leaves: who gets the spoils. The report is
## company.report; the division is Spoils' own plan, with its own forecast (Spoils.outcome), so what the player reads is
## what will happen. Closing it leaves the spoils undivided, and the men waiting.

signal command(name: String, args: Array)

const W := 900.0
const REPORT_ALONE := 620.0    # tallest report on the 900-line screen, by itself
const REPORT_BESIDE := 550.0   # and over a division, less the lines that one takes
const LINE := 31.0

var state: Dictionary
var ctx: SimContext
var strings: Strings
var extra: Array = []   # chips of the result ribbon this report does not say itself (villages, Rome, rumours)
var plan := {"men": {}, "village": {}}
var _pot := ""          # the pot the plan was made for


func rebuild() -> void:
	clear()
	var r: Dictionary = state.company.get("report", {})
	var p := Spoils.pot(state)
	var title := strings.t("ui.sp.title") if r.is_empty() else strings.t("ui.sp.head", {"type": strings.t("type." + str(r.type)), "outcome": strings.t("outcome." + str(r.outcome))})
	head(title, strings.t("ui.close"))
	if not r.is_empty():
		var at := Pane.scroller(box, Vector2(W + 14.0, 0.0))
		_report(at, r)
		var arms := {}
		for it in Spoils.left(state, ctx)["items"]:
			arms[it.kind] = true
		_cap.call_deferred(at, REPORT_BESIDE - LINE * (2 + arms.size()) if Spoils.due(state, ctx) else REPORT_ALONE)
	if Spoils.due(state, ctx):
		if _pot != str(p.encounters):
			_pot = str(p.encounters)
			plan = {"men": {}, "village": {}}
		_division()
	reset_size()


## The report takes the height it needs, up to `most`; a longer one scrolls, so the buttons stay on the screen.
func _cap(at: VBoxContainer, most: float) -> void:
	if not is_instance_valid(at):
		return   # rebuilt meanwhile
	(at.get_parent() as Control).custom_minimum_size.y = minf(at.get_combined_minimum_size().y, most)
	reset_size()


func _report(at: VBoxContainer, r: Dictionary) -> void:
	var cols := row(at, 28)
	var cost := VBoxContainer.new()
	cost.custom_minimum_size.x = (W - 28.0) * 0.5
	cols.add_child(cost)
	text(cost, strings.t("ui.sp.cost"), GOLD, 15)
	if r.dead.is_empty() and r.hurt.is_empty():
		text(cost, strings.t("ui.sp.unhurt"), INK, 14)
	for d in r.dead:
		text(cost, strings.t("ui.sp.dead", {"name": d.name, "rank": strings.t("rank." + str(d.rank)), "n": d.battles}), RED, 14, (W - 28.0) * 0.5)
	if not r.hurt.is_empty():
		text(cost, strings.t("ui.sp.hurt", {"names": ", ".join(r.hurt.map(func(h): return "%s (%d)" % [h.name, h.health]))}), Color("ffad7b"), 14, (W - 28.0) * 0.5)
	if r.has("works"):     # R5E
		text(cost, strings.t("ui.sp.works", {"names": ", ".join(r.works.map(func(w): return "%d × %s" % [int(w.n), strings.t("ui.works." + str(w.kind))]))}), DIM, 13, (W - 28.0) * 0.5)
	if not r.lost.is_empty():
		text(cost, strings.t("ui.sp.lost", {"names": kinds(strings, r.lost)}), RED, 13, (W - 28.0) * 0.5)
	var won := VBoxContainer.new()
	won.custom_minimum_size.x = (W - 28.0) * 0.5
	cols.add_child(won)
	text(won, strings.t("ui.sp.brought"), GOLD, 15)
	var got := PackedStringArray()
	if roundi(r.food) > 0: got.append(strings.t("ui.res.food", {"n": "+%d" % roundi(r.food)}))
	if int(r.silver) > 0: got.append(strings.t("ui.res.silver", {"n": "+%d" % int(r.silver)}))
	if not r["items"].is_empty(): got.append(kinds(strings, r["items"]))
	text(won, strings.t("ui.sp.nothing") if got.is_empty() else ", ".join(got), INK, 14, (W - 28.0) * 0.5)
	if int(r.romans) > 0:
		text(won, strings.t("ui.sp.bandits" if str(r["with"]).begins_with("bandits") else "ui.sp.romans", {"n": r.romans, "fame": Pane.signed(float(r.fame))}), INK, 14)
	if not r.field:
		text(won, strings.t("ui.sp.no_field"), DIM, 13, (W - 28.0) * 0.5)
	for chip in extra:
		text(won, ResultStrip.words(chip, strings, ctx), GOLD if chip.good else RED, 13)
	if not r.xp.is_empty():
		text(at, strings.t("ui.sp.learnt"), GOLD, 15)
		var line := PackedStringArray()
		for x in r.xp:
			var one := "%s +%d" % [x.name, x.xp]
			if int(x.kills) > 0: one += " " + strings.t("ui.sp.kills", {"n": x.kills})
			if x.rank != "": one += " " + strings.t("ui.sp.rose", {"rank": strings.t("rank." + str(x.rank))})
			line.append(one)
		text(at, "  ·  ".join(line), INK, 13, W)


## "gladius ×2, pilum"
static func kinds(strings: Strings, list: Array) -> String:
	var count := {}
	for k in list:
		count[k] = int(count.get(k, 0)) + 1
	return ", ".join(count.keys().map(func(k): return strings.t("item." + str(k)) + ("" if count[k] == 1 else " ×%d" % count[k])))


func _division() -> void:
	box.add_child(HSeparator.new())
	var p := Spoils.pot(state)
	var l := Spoils.left(state, ctx)
	var here := Spoils.village_here(state, ctx)
	plan["to"] = here.get("id", "")
	if here.is_empty():
		plan.village = {}
	text(box, strings.t("ui.sp.divide"), GOLD, 16)
	var wait := maxi(0, int(p.day) + int(ctx.rules.spoils.wait_days) - Clock.day_of(state.hours))
	text(box, strings.t("ui.sp.about", {"n": Spoils.men(state).size()}) + " " + CompanyWords._count(strings, "ui.sp.wait", wait), INK, 13, W)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 26)
	grid.add_theme_constant_override("v_separation", 4)
	box.add_child(grid)
	text(grid, "", DIM, 13).custom_minimum_size.x = 210
	text(grid, strings.t("ui.sp.to_men"), GOLD, 14).custom_minimum_size.x = 190
	text(grid, strings.name_of(ctx, here.id) if not here.is_empty() else strings.t("ui.sp.no_village"), GOLD if not here.is_empty() else DIM, 14).custom_minimum_size.x = 190
	text(grid, strings.t("ui.sp.to_stores"), GOLD, 14).custom_minimum_size.x = 190
	for k in ["silver", "food"]:
		if int(l[k]) > 0:
			text(grid, strings.t("ui.sp." + k, {"n": l[k]}), INK, 14)
			_shares(grid, k, int(l[k]), not here.is_empty())
	var count := {}
	for it in l["items"]:
		count[it.kind] = int(count.get(it.kind, 0)) + 1
	for kind in count:   # arms of a kind are alike: shared out by number
		text(grid, "%s: %d" % [strings.t("item." + str(kind)), count[kind]], INK, 14).tooltip_text = CompanyPanel.item_tip(strings, ctx, kind)
		_shares(grid, kind, count[kind], not here.is_empty())
	_forecast(here)
	var foot := row(box)
	button(foot, strings.t("ui.sp.fair"), func():
		plan = Spoils.fair(state, ctx)
		plan["village"] = {}
		rebuild(), true, strings.t("ui.sp.fair.tip"))
	button(foot, strings.t("ui.sp.none"), func():
		plan = {"men": {}, "village": {}}
		rebuild())
	button(foot, strings.t("ui.sp.confirm"), func(): command.emit("divide", [plan.duplicate(true)]), Spoils.why(state, ctx, plan) == "")
	button(foot, strings.t("ui.sp.later"), func(): closed.emit(), true, strings.t("ui.sp.later.tip"))


## What this division would do, in the rules' own numbers.
func _forecast(here: Dictionary) -> void:
	var o := Spoils.outcome(state, ctx, plan)
	var men := strings.t("ui.sp.men_get", {"given": roundi(o.given), "expected": maxi(1, roundi(o.expected))})
	men += " " + strings.t("ui.sp.men_feel", {"loyalty": Pane.signed(o.loyalty), "morale": Pane.signed(o.morale)})
	text(box, men, GREEN if o.loyalty >= 1.0 else (RED if o.loyalty <= -1.0 else INK), 14, W)
	if not here.is_empty() and (float(o.trust) > 0.0):
		text(box, strings.t("ui.sp.village_feel", {"id": strings.name_of(ctx, here.id), "trust": Pane.signed(o.trust), "fear": Pane.signed(o.fear)}), GREEN, 14, W)


## How much of `what` (silver, food or a kind of arms) this plan gives to `who`.
func _given(who: String, what: String) -> int:
	if what in ["silver", "food"]:
		return int(plan[who].get(what, 0))
	return plan[who].get("items", []).filter(func(id): return Company.item(state, id).kind == what).size()


## Gives `who` that much of it, out of what the other part leaves.
func _share(what: String, who: String, n: int) -> void:
	var other := "village" if who == "men" else "men"
	if what in ["silver", "food"]:
		plan[who][what] = clampi(n, 0, int(Spoils.left(state, ctx)[what]) - _given(other, what))
	else:
		var mine: Array = plan[who].get("items", []).filter(func(id): return Company.item(state, id).kind != what)
		var free: Array = Spoils.left(state, ctx)["items"].filter(func(it): return it.kind == what and not plan[other].get("items", []).has(it.id))
		plan[who]["items"] = mine + free.slice(0, maxi(0, n)).map(func(it): return it.id)
	rebuild()


## One line of the division: the men's part, the village's, and what stays.
func _shares(grid: Control, what: String, most: int, village: bool) -> void:
	var step := maxi(1, most / 10)
	var stay := most - _given("men", what) - _given("village", what)
	for who in ["men", "village"]:
		var r := row(grid, 4)
		var n := _given(who, what)
		var open: bool = who == "men" or village
		button(r, "−", _share.bind(what, who, n - step), open and n > 0)
		text(r, str(n), INK if open else DIM, 14).custom_minimum_size.x = 26
		button(r, "+", _share.bind(what, who, n + step), open and stay > 0)
		button(r, strings.t("ui.sp.all"), _share.bind(what, who, most), open and stay > 0)
	text(grid, str(stay), INK, 14)
