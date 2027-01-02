class_name JournalPanel
extends Pane
## R5D: everything the company has seen, done and been told, newest first, a heading to a day. The same chronicle the corner
## of the map shows three lines of. What stops "wait for news" is in gold.

var state: Dictionary
var ctx: SimContext
var strings: Strings


func rebuild() -> void:
	clear()
	head(strings.t("ui.nav.journal"), strings.t("ui.close"))
	var list := scroller(box, Vector2(980, 640), 3)
	var open := Resistance.heard(state)     # R9-A: what is still to be answered, or done
	if not open.is_empty():
		text(list, strings.t("ui.res.journal"), GOLD, 17)
	for a in open:
		text(list, strings.t("ui.res.journal." + str(a.state), {"id": strings.name_of(ctx, a.from), "ask": strings.t("ask.name." + str(a.kind)), "left": NetworkPanel.left(state, strings, a)}),
			Color("e9cf8f") if a.state == "promised" else INK, 15, 950)
	var entries: Array = state.chronicle.duplicate()
	entries.reverse()
	var day := -1
	for e in entries:
		var d := Clock.day_of(e.h)
		if d != day:
			day = d
			var dt := Clock.date(ctx, d)
			text(list, strings.t("ui.co.date", {"day": dt.day_of_month, "month": strings.t("month." + dt.month)}), GOLD, 17)
		text(list, "%02dh   %s" % [int(Clock.hour_of(e.h)), strings.chronicle(ctx, e)], Color("e9cf8f") if e.code in GameRoot.NEWS else INK, 15, 950)
	reset_size()
