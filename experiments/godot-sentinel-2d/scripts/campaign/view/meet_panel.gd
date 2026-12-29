class_name MeetPanel
extends Pane
## R6A: a word with travellers on the road. One question or one gift, and they go on their way.

signal command(name: String, args: Array)

var state: Dictionary
var ctx: SimContext
var strings: Strings


func rebuild() -> void:
	clear()
	head(strings.t("ui.meet.title"), strings.t("ui.close"))
	var p := Outlaws.beside(state, ctx)
	if p.is_empty():
		text(box, strings.t("ui.meet.gone"), INK, 15, 560)
		reset_size()
		return
	text(box, strings.t("ui.meet.who", {"n": p.men, "from": strings.name_of(ctx, p.from), "to": strings.name_of(ctx, p.to)}), INK, 15, 560)
	var r := row(box)
	button(r, strings.t("ui.meet.ask"), func(): command.emit("greet", ["ask"]), true, strings.t("ui.meet.ask.tip"), 15).name = "Meet_ask"
	button(r, strings.t("ui.meet.give"), func(): command.emit("greet", ["give"]), float(state.company.food) >= 2.0, strings.t("ui.meet.give.tip"), 15).name = "Meet_give"
	reset_size()
