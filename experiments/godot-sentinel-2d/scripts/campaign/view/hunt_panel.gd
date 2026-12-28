class_name HuntPanel
extends Pane
## R6A: the hunt, from the ground the company stands on: what the signs say, who goes, what it may bring in and what it costs.
## Everything shown is worked out by `Hunting` with the numbers the hunt itself uses; nothing is spent until "Send them out".

signal command(name: String, args: Array)

const W := 940.0
const DIRS := ["e", "se", "s", "sw", "w", "nw", "n", "ne"]

var state: Dictionary
var ctx: SimContext
var strings: Strings
var kind := ""          # what they are sent after
var picked: Array = []  # the men chosen, ids
var _for := ""          # what the choice above was made for: another ground or animal starts it again


func rebuild() -> void:
	clear()
	head(strings.t("ui.hunt.title"), strings.t("ui.close"))
	var c: Dictionary = state.company
	if not Hunting.away(state).is_empty():
		_out(c.hunt)
		reset_size()
		return
	var here := Hunting.ground_of(ctx, Vision.company_pos(state))
	var signs: Dictionary = state.intel.get("game", {}).get(Hunting.key(here), {})
	_default(signs, here)
	if c.has("hunted_last"):
		var l: Dictionary = c.hunted_last
		text(box, strings.t("ui.hunt.last") + " " + strings.chronicle(ctx, {"h": l.h, "code": "hunt_" + str(l.outcome), "args": {"game": l.kind, "n": l.killed, "food": Hunting.rations(float(l.food)), "men": l.men}}), DIM, 14, W)
	var cols := row(box, 24)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 430
	left.add_theme_constant_override("separation", 6)
	cols.add_child(left)
	text(left, strings.t("ui.hunt.signs"), GOLD, 16)
	for k in ctx.rules.hunting.species:
		var sp: Dictionary = ctx.rules.hunting.species[k]
		var lv: String = signs.get(k, "none")
		var b := button(left, "%s  ·  %s" % [strings.t("game." + k), strings.t("ui.hunt.level." + lv)], func(): kind = k; picked = []; _for = ""; rebuild(), lv != "none")
		b.name = "Game_" + k
		b.toggle_mode = true
		b.button_pressed = kind == k
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.icon = GameArt.icon(k)
		if lv != "none":
			var best: Array = sp.skill.keys()
			best.sort_custom(func(x, y): return float(sp.skill[x]) > float(sp.skill[y]))
			text(left, strings.t("ui.hunt.about", {"hours": sp.hours, "food": sp.food, "weapon": strings.t("class." + str(best[0])), "risk": strings.t("ui.hunt.risk." + ("high" if float(sp.hurt) > 0.0 else "none"))}), DIM, 13, 420)
	_elsewhere(left, here)
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = W - 454.0
	right.add_theme_constant_override("separation", 6)
	cols.add_child(right)
	text(right, strings.t("ui.hunt.who", {"n": picked.size(), "most": ctx.rules.hunting.most}), GOLD, 16)
	var list := scroller(right, Vector2(W - 454.0, 330), 3)
	for w in Hunting.hunters(state, ctx, kind if kind != "" else "deer"):
		var what := Company.weapon_class(w, ctx.rules, state)
		var line := "%s  ·  %s" % [w.name, strings.t("class." + what) if what != "" else strings.t("ui.hunt.unarmed")]
		if Hunting._tracker(w): line += "  ·  " + strings.t("ui.hunt.tracks")
		if float(w.health) < 100.0: line += "  ·  " + strings.t("ui.hunt.health", {"n": roundi(float(w.health))})
		var on: bool = picked.has(w.id)
		var b := button(list, line, func():
			if picked.has(w.id): picked.erase(w.id)
			else: picked.append(w.id)
			rebuild(), true)
		b.name = "Man_" + str(w.id)
		b.toggle_mode = true
		b.button_pressed = on
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(HSeparator.new())
	var why := Hunting.why_not(state, ctx, kind, picked) if kind != "" else "no_game"
	if kind != "" and not picked.is_empty():
		var o := Hunting.outlook(state, ctx, kind, picked)
		var need := Company.food_per_day(state, ctx, ctx.region.kind_at(Region.cell_of(Vision.company_pos(state))))
		text(box, strings.t("ui.hunt.odds." + str(o.odds)) + " " + strings.t("ui.hunt.yield", {"most": "%.1f" % o.most, "mean": "%.1f" % o.mean, "need": "%.1f" % need}), INK, 15, W)
		if o.risk != "none": text(box, strings.t("ui.hunt.danger"), Color("ffad7b"), 14, W)
	text(box, strings.t("ui.hunt.stay"), DIM, 14, W)
	var last := row(box)
	var go := button(last, strings.t("ui.hunt.go", {"hours": ctx.rules.hunting.species[kind].hours}) if kind != "" else strings.t("ui.hunt.go.none"), func(): command.emit("go_hunt", [kind, picked.duplicate()]), why == "", "", 16)
	go.name = "GoHunt"
	if why != "": text(last, strings.t("err." + why), Color("ffad7b"), 14)
	reset_size()


## The men are out: who, for how long yet, and the horn.
func _out(h: Dictionary) -> void:
	var names := PackedStringArray(h.ids.map(func(id): return str(Company.warrior(state, id).get("name", ""))))
	text(box, strings.t("ui.hunt.out", {"names": ", ".join(names), "game": strings.t("game." + str(h.kind)), "n": maxi(1, ceili(float(h.until) - float(state.hours)))}), INK, 15, W)
	text(box, strings.t("ui.hunt.stay"), DIM, 14, W)
	button(row(box), strings.t("ui.hunt.call"), func(): command.emit("end_hunt", []), true, strings.t("ui.hunt.call.tip"), 16).name = "CallBack"


## A new ground, or a new animal: the likeliest quarry and the best four, or half the company when it is small.
func _default(signs: Dictionary, here: Vector2i) -> void:
	if kind == "" or signs.get(kind, "none") == "none":
		kind = ""
		var best := 0.0
		for k in ctx.rules.hunting.species:
			if signs.get(k, "none") == "none": continue
			var men := Hunting.hunters(state, ctx, k).slice(0, 4).map(func(w): return w.id)
			var worth := float(Hunting.outlook(state, ctx, k, men).mean)
			if worth > best:
				best = worth
				kind = k
	var now := Hunting.key(here) + kind
	if _for != now:
		_for = now
		picked = Hunting.hunters(state, ctx, kind).slice(0, clampi(Company.fit_count(state, ctx) / 2, 1, 4)).map(func(w): return w.id) if kind != "" else []
	picked = picked.filter(func(id): return not Company.warrior(state, id).is_empty() and Company.is_fit(ctx, Company.warrior(state, id)))


## The best of what has been read of other grounds, as it was then, with the way there.
func _elsewhere(left: VBoxContainer, here: Vector2i) -> void:
	var seen: Dictionary = state.intel.get("game", {})
	var rows := []
	for key in seen:
		var g := Hunting._ground(key)
		if g == here: continue
		for k in ["deer", "boar"]:
			if seen[key].get(k, "none") in ["some", "plenty"]:
				var to := Hunting.heart(ctx, g, k)
				if to != Vector2.INF:
					rows.append({"g": g, "k": k, "lv": seen[key][k], "h": seen[key].h, "to": to, "km": to.distance_to(Vision.company_pos(state))})
	if rows.is_empty(): return
	rows.sort_custom(func(a, b): return a.km < b.km if a.lv == b.lv else a.lv == "plenty")
	text(left, strings.t("ui.hunt.elsewhere"), GOLD, 15)
	for r in rows.slice(0, 3):
		var line := row(left, 8)
		var dir: String = DIRS[posmod(roundi((r.to - Vision.company_pos(state)).angle() / (PI / 4.0)), 8)]
		var days := int((float(state.hours) - float(r.h)) / 24.0)
		text(line, strings.t("ui.hunt.ground", {"dir": strings.t("dir." + dir), "km": maxi(1, roundi(r.km)), "game": strings.t("game." + r.k), "level": strings.t("ui.hunt.level." + r.lv)}) + ("" if days < 1 else " " + strings.t("ui.hunt.ago", {"n": days})), INK, 13, 330)
		button(line, strings.t("ui.hunt.march"), func(): command.emit("march_ground", [r.to]), Hunting.away(state).is_empty(), "", 13)
