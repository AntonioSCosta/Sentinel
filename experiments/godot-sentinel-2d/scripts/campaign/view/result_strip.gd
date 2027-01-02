class_name ResultStrip
extends PanelContainer
## PROVISIONAL "what changed" ribbon (P4). When an encounter closes, one row of short chips says what the band won or
## lost: loot, food and silver, warriors who fell or rose in rank, villages saved, volunteers, reputation, Rome's mood,
## fresh rumours. No report screen, no modal: it fades after `SHOW_SECONDS` and a click dismisses it.
## The data comes from a snapshot taken while the encounter was pending, compared with the state after it closed,
## plus the receipt's consequences. Nothing here touches the simulation.

const SHOW_SECONDS := 10.0
const GOOD := Color("e3c167")
const BAD := Color("c8463a")
const INK := Color("ddd3b8")
## What the after-battle report already says in its own words.
const IN_REPORT := ["ui.res.food", "ui.res.silver", "ui.res.items", "ui.res.xp", "ui.res.wounded", "ui.res.fell", "ui.res.promoted", "ui.res.fame",
	"outcome.vitoria", "outcome.derrota", "outcome.retirada", "outcome.escapou", "outcome.tempo"]
const POSTURES := ["colabora", "receosa", "neutra", "amiga", "comprometida"]   # worst to best (campaign_rules order)

var _row: HFlowContainer
var _left := 0.0
var _chips: Array = []
var _locale := ""


func _init() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.075, 0.065, 0.9)
	sb.border_color = Color("6a5f40")
	sb.set_border_width_all(1)
	sb.set_content_margin_all(8)
	add_theme_stylebox_override("panel", sb)
	_row = HFlowContainer.new()   # wraps instead of running off the screen after a rich fight
	_row.custom_minimum_size.x = 1100
	_row.add_theme_constant_override("h_separation", 12)
	var line := HBoxContainer.new()
	add_child(line)
	line.add_child(_row)
	line.add_child(Pane.cross(func(): visible = false, ""))
	visible = false
	gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: visible = false)


## What the strip compares against later. Take it while the encounter is pending (time is stopped then).
static func snapshot(state: Dictionary) -> Dictionary:
	var c: Dictionary = state.company
	var ranks := {}
	for w in c.warriors:
		ranks[w.id] = int(w.xp)
	var vol := 0
	var postures := {}
	for s in state.settlements:
		vol += int(s.volunteers)
		postures[s.id] = s.posture
	return {"encounter_id": state.encounter.pending.encounter_id if state.encounter.pending != null else "",
		"food": float(c.food), "silver": int(c.silver), "fame": float(c.fame), "items": c.items.map(func(it): return it.id),
		"xp": ranks, "volunteers": vol, "postures": postures, "attention": float(state.rome.attention),
		"rumours": state.intel.get("next_rumour", 0), "paths": state.intel.get("paths", {}).size()}


## The chips for an encounter that has closed since `before` was taken: [{key, args, good}] (string keys, so tests
## can read them without a renderer). Empty if that encounter has no receipt yet.
## V3: a snapshot with "visit_id" (set after a location visit) reads that visit's receipt instead.
static func summarize(before: Dictionary, state: Dictionary, ctx: SimContext) -> Array:
	var c: Dictionary = state.company
	var out := []
	var rc: Variant = null
	if before.has("visit_id"):
		rc = state.get("locations", {}).get("receipts", {}).get(before.visit_id, null)
		if rc == null:
			return []
		var walked := not bool(rc.get("provider", {}).get("is_abstract", true))   # the player walked it (V0.7)
		out.append({"key": "ui.res.explored" if walked else "ui.res.searched", "args": {"id": rc.location}, "good": true})
	else:
		rc = state.encounter.receipts.get(before.get("encounter_id", ""), null)
		if rc == null:
			return []
		out.append({"key": "outcome." + str(rc.outcome), "args": {}, "good": rc.outcome == "vitoria"})
		var task: Dictionary = rc.get("mission", {})
		if str(task.get("kind", "")) == "camp_raid":   # consolidation: a raid reports its own graded outcome
			out.append({"key": "ui.res.camp_raid." + str(task.progress), "args": {}, "good": task.completed})
		elif not task.is_empty():
			var key := "ui.res.raid" if task.kind == "raid_extract" else ("ui.res.camp" if task.kind == "camp_assault" else "ui.res.hold")
			out.append({"key": key, "args": {"n": floori(float(task.progress)), "required": floori(float(task.required))}, "good": task.completed})
			if int(task.get("wounded", 0)) > 0:
				out.append({"key": "ui.res.wounded", "args": {"n": task.wounded}, "good": false})
			if int(task.get("xp_gained", 0)) > 0:
				out.append({"key": "ui.res.xp", "args": {"n": task.xp_gained}, "good": true})
	var food := int(round(float(c.food) - float(before.food)))
	if food != 0:
		out.append({"key": "ui.res.food", "args": {"n": "%+d" % food}, "good": food > 0})
	var silver := int(c.silver) - int(before.silver)
	if silver != 0:
		out.append({"key": "ui.res.silver", "args": {"n": "%+d" % silver}, "good": silver > 0})
	var kit := {}   # men who joined bring their own gear: that is not loot
	for w in c.warriors:
		if not before.xp.has(w.id):
			for slot in w.equipment:
				kit[w.equipment[slot]] = true
	var gained: Array = c.items.filter(func(it): return not before.items.has(it.id) and not kit.has(it.id)).map(func(it): return it.kind)
	if not gained.is_empty():
		out.append({"key": "ui.res.items", "args": {"kinds": gained}, "good": true})
	var fell: Array = rc.get("consequences", []).filter(func(k): return k.code == "warrior_fell").map(func(k): return k.name)
	if not fell.is_empty():
		out.append({"key": "ui.res.fell", "args": {"names": ", ".join(fell)}, "good": false})
	var grave: Array = c.warriors.filter(func(w): return before.xp.has(w.id) and Company.grave(ctx, w)).map(func(w): return w.name)
	if not grave.is_empty():
		out.append({"key": "ui.res.grave", "args": {"names": ", ".join(grave)}, "good": false})
	var risen := PackedStringArray()
	for w in c.warriors:
		if before.xp.has(w.id) and Company.rank(ctx, w).id != Company.rank(ctx, {"xp": before.xp[w.id]}).id:
			risen.append(w.name)
	if not risen.is_empty():
		out.append({"key": "ui.res.promoted", "args": {"names": ", ".join(risen)}, "good": true})
	for k in rc.get("consequences", []):
		if k.code == "settlement_saved":
			out.append({"key": "ui.res.saved", "args": {"id": k.id}, "good": true})
		elif k.code == "settlement_lost":
			out.append({"key": "ui.res.lost", "args": {"id": k.id}, "good": false})
		elif k.code == "fort_stores":     # R5B
			out.append({"key": "ui.res.fort_fell" if k.fell else "ui.res.fort_stands", "args": {"id": k.id, "n": k.garrison}, "good": k.fell})
			if int(k.taken) > 0: out.append({"key": "ui.res.fort_taken", "args": {"n": k.taken}, "good": true})
			if int(k.burnt) > 0: out.append({"key": "ui.res.fort_burnt", "args": {"n": k.burnt}, "good": true})
		elif k.code == "allies_fell":
			out.append({"key": "ui.res.allies.warband" if str(k.id).begins_with("warband") else "ui.res.allies", "args": {"id": k.id, "home": k.get("home", ""), "n": k.n}, "good": false})
		elif k.code == "tribute_recovered":
			out.append({"key": "ui.res.tribute", "args": {"id": k.id}, "good": true})
		elif k.code == "group_service":
			out.append({"key": "ui.res.group_service", "args": {"name": TranslationServer.translate(Company.group_name(int(k.group))), "n": k.n}, "good": true})
	var hit: Dictionary = rc.get("village", {})     # R5B: what the fight in the village cost it
	for part in [["food", "ui.res.village_food"], ["families", "ui.res.village_people"], ["fallen", "ui.res.village_fallen"]]:
		if int(hit.get(part[0], 0)) > 0:
			out.append({"key": part[1], "args": {"id": hit.id, "n": hit[part[0]]}, "good": false})
	var vol := 0
	for s in state.settlements:
		vol += int(s.volunteers)
		if before.postures.get(s.id, s.posture) != s.posture:
			out.append({"key": "ui.res.posture", "args": {"id": s.id, "to": s.posture},
				"good": POSTURES.find(s.posture) > POSTURES.find(before.postures[s.id])})
	if vol > int(before.volunteers):
		out.append({"key": "ui.res.volunteers", "args": {"n": vol - int(before.volunteers)}, "good": true})
	var fame := int(round(float(c.fame) - float(before.fame)))
	if fame != 0:
		out.append({"key": "ui.res.fame", "args": {"n": "%+d" % fame}, "good": fame > 0})
	var band_was := Rome.band(ctx, float(before.attention))
	var band_now := Rome.band(ctx, float(state.rome.attention))
	if band_now != band_was:
		out.append({"key": "ui.res.rome", "args": {"band": band_now},
			"good": float(state.rome.attention) < float(before.attention)})
	var joined: int = c.warriors.filter(func(w): return not before.xp.has(w.id)).size()
	if joined > 0:
		out.append({"key": "ui.res.joined", "args": {"n": joined}, "good": true})
	if state.intel.get("paths", {}).size() > int(before.get("paths", 0)):
		out.append({"key": "ui.res.path", "args": {}, "good": true})
	var news := int(state.intel.get("next_rumour", 0)) - int(before.rumours)
	if news > 0:
		out.append({"key": "ui.res.rumours" if news > 1 else "ui.res.rumours.one", "args": {"n": news}, "good": true})
	return out


## Shows the chips, translated. Ids become names, codes become words.
func show_chips(chips: Array, strings: Strings, ctx: SimContext, keep_time: bool = false) -> void:
	_chips = chips
	_locale = strings.locale
	for ch in _row.get_children():
		ch.queue_free()
	if chips.is_empty():
		return
	for chip in chips:
		var l := Label.new()
		l.text = words(chip, strings, ctx)
		l.add_theme_font_size_override("font_size", 14)
		l.add_theme_color_override("font_color", GOOD if chip.good else BAD)
		_row.add_child(l)
	visible = true
	if not keep_time:
		_left = SHOW_SECONDS
	reset_size()


## One chip in the player's language.
static func words(chip: Dictionary, strings: Strings, ctx: SimContext) -> String:
	var args := {}
	for k in chip.args:
		var v: Variant = chip.args[k]
		match k:
			"id", "home": args[k] = strings.name_of(ctx, str(v))
			"rank": args[k] = strings.t("rank." + str(v))
			"to": args[k] = strings.t("posture." + str(v))
			"band": args[k] = strings.t("band." + str(v))
			"kinds": args["names"] = SpoilsPanel.kinds(strings, v)
			_: args[k] = str(v)
	return strings.t(chip.key, args)


## Re-renders the visible chips if the player switched language while they were shown.
func relocalize(strings: Strings, ctx: SimContext) -> void:
	if visible and strings.locale != _locale:
		show_chips(_chips, strings, ctx, true)


func tick(delta: float) -> void:
	if visible:
		_left -= delta
		modulate.a = clampf(_left, 0.0, 1.0)
		if _left <= 0.0:
			visible = false

