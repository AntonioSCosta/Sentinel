class_name GameRoot
extends Node
## SENTINEL: Eagles' Road — Open World V0.3. One game: the regional map (the campaign) and, when contact freezes an
## encounter, the real tactical battle fought by the company's own warriors. The two never share state: the world
## freezes a canonical `sentinel.encounter.request` v1, the battle returns a canonical `sentinel.encounter.result` v1,
## and `Encounters.apply` changes the world once (docs/CONTRACT.md).
##
## Options after `--`:  --seed=N · --lang=pt-PT · --continue (load the autosave) · --test-adapter (the labelled stand-in
## instead of the real battle, for automated runs only).

const SAVE_PATH := "user://sentinel_campaign.save"
const AUTOSAVE_PATH := "user://sentinel_campaign_auto.save"

var ctx: SimContext
var strings: Strings
var state: Dictionary
var selected := ""
var map: MapView
var hud: Hud
var world: Node2D
var hud_layer: CanvasLayer
var battle: TacticalMain = null
var use_real_battle := true
var test_provider: TacticalProvider
var _acc := 0.0
var _saved_pending := ""         # encounter id whose freeze was already autosaved
var _applied_note := ""
var _tour: ShotTour
var save_path := SAVE_PATH
var autosave_path := AUTOSAVE_PATH


func _ready() -> void:
	ctx = SimContext.load_from()
	strings = Strings.new()
	test_provider = TestTacticalAdapter.new(ctx.rules)
	world = Node2D.new()
	world.name = "World"
	add_child(world)
	map = MapView.new()
	map.position = Vector2(16, 40)
	world.add_child(map)
	hud_layer = CanvasLayer.new()
	add_child(hud_layer)
	hud = Hud.new()
	hud_layer.add_child(hud)
	map.clicked.connect(_on_map_clicked)
	hud.command.connect(_on_command)
	var args := _args()
	use_real_battle = not args.has("test-adapter")
	hud.real_battle = use_real_battle
	var started := false
	if args.has("continue"):
		var r := SaveGame.read(autosave_path)
		if r.ok:
			_start(r.state)
			started = true
	if not started:
		_start(WorldGen.new_campaign(int(args.get("seed", int(Time.get_unix_time_from_system()) % 1000000)), ctx))
	if args.has("lang"):
		strings.locale = args.lang
	if args.has("shots"):
		_tour = ShotTour.new()
		_tour.run(self, args.shots)


func _args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		out[kv[0]] = kv[1] if kv.size() > 1 else ""
	return out


func _start(s: Dictionary) -> void:
	state = s
	for n in [map, hud]:
		n.state = state
		n.ctx = ctx
		n.strings = strings
	_acc = 0.0
	_saved_pending = ""


func _process(delta: float) -> void:
	if battle != null:
		return
	map.selected = selected
	hud.selected = selected
	if not hud.paused and state.encounter.pending == null and state.over == null:
		var speeds: Array = ctx.rules.speeds_hours_per_second
		_acc += delta * float(speeds[hud.speed]) / float(ctx.rules.tick_hours)
		var n := mini(int(_acc), 64)
		_acc -= n
		if n > 0:
			WorldSim.step(state, ctx, n)
	# the frozen request is on disk before anybody fights it: a crash in the battle resumes at the card
	if state.encounter.pending != null and _saved_pending != str(state.encounter.pending.encounter_id):
		_saved_pending = str(state.encounter.pending.encounter_id)
		SaveGame.write(autosave_path, state)
	hud.refresh(delta)


func _unhandled_key_input(event: InputEvent) -> void:
	if battle != null or not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_SPACE: hud.paused = not hud.paused
		KEY_1, KEY_2, KEY_3:
			hud.speed = event.keycode - KEY_0
			hud.paused = false
		KEY_R: _on_command("rest", [])
		KEY_A: _on_command("ambush", [])
		KEY_TAB: hud.toggle_roster()
		KEY_F5: _on_command("save", [])
		KEY_F9: _on_command("load", [])
		KEY_L: strings.next_locale()
		_: return
	get_viewport().set_input_as_handled()


func _on_map_clicked(km: Vector2, button: int) -> void:
	if battle != null:
		return
	if button == MOUSE_BUTTON_RIGHT:
		_on_command("halt", [])
		return
	if button != MOUSE_BUTTON_LEFT:
		return
	for id in state.intel.known:
		var k: Dictionary = state.intel.known[id]
		if float(state.hours) - float(k.h) < 1.0 and km.distance_to(Vector2(k.pos[0], k.pos[1])) < 0.8:
			_report(Commands.follow(state, ctx, id))
			return
	selected = ""
	for id in ctx.region.sites:
		if km.distance_to(ctx.region.site_pos(id)) < 0.9:
			selected = id
			km = ctx.region.site_pos(id)
	_report(Commands.move_to(state, ctx, km))


func _on_command(name: String, args: Array) -> void:
	if battle != null:
		return
	match name:
		"rest": _report(Commands.rest(state))
		"halt": _report(Commands.halt(state))
		"ambush": _report(Commands.ambush(state, ctx))
		"scout": _report(Commands.scout(state, ctx, args[0]))
		"recruit":
			var r := Commands.recruit(state, ctx, args[0], 3)
			_report(r, strings.t("ui.joined", {"n": r.get("joined", []).size()}))
		"buy":
			var r := Commands.buy_food(state, ctx, args[0], 5)
			_report(r, strings.t("ui.bought", {"n": r.get("bought", 0), "cost": r.get("cost", 0)}))
		"sell":
			var r := Commands.sell_food(state, ctx, args[0], 5)
			_report(r, strings.t("ui.sold", {"gain": r.get("gain", 0)}))
		"give": _report(Commands.give_food(state, ctx, args[0], 5))
		"group": _report(Commands.set_group(state, ctx, args[0], args[1]))
		"equip": _report(Commands.equip(state, ctx, args[0], args[1]))
		"roster": hud.toggle_roster()
		"fight": fight()
		"withdraw": _report(Encounters.withdraw(state, ctx))
		"save":
			hud.toast(strings.t("ui.saved") if SaveGame.write(save_path, state) else strings.t("ui.load_failed", {"why": "write"}))
		"load":
			var r := SaveGame.read(save_path)
			if r.ok:
				_start(r.state)
				hud.toast(strings.t("ui.loaded"))
			else:
				hud.toast(strings.t("ui.load_failed", {"why": r.why}))


## "Fight" on the encounter card: the real battle (or, only with --test-adapter, the labelled stand-in).
func fight() -> void:
	var req: Variant = state.encounter.pending
	if req == null:
		_report({"ok": false, "why": "no_pending"})
		return
	if not use_real_battle:
		var out := Commands.fight(state, ctx, test_provider)
		if out.ok:
			_note_result(req, out.result, out)
			_autosave()
		else:
			_report(out)
		return
	_open_battle(req)


func _open_battle(req: Dictionary) -> void:
	var b := TacticalMain.new()
	b.name = "TacticalBattle"
	b.campaign_request = req.duplicate(true)
	b.campaign_rules = ctx.rules
	b.encounter_finished.connect(_on_encounter_finished)
	b.encounter_failed.connect(_on_encounter_failed)
	b.returned.connect(_close_battle)
	world.visible = false
	hud_layer.visible = false
	battle = b
	add_child(b)


func _on_encounter_finished(result: Dictionary) -> void:
	var req: Dictionary = state.encounter.pending
	var out := Encounters.apply(state, ctx, result)
	if out.ok:
		_note_result(req, result, out)
		_autosave()
	else:
		push_error("battle result refused: %s" % out.why)
		_applied_note = strings.t("ui.enc.error", {"why": out.why})


func _on_encounter_failed(reasons: Array) -> void:
	_applied_note = strings.t("ui.enc.error", {"why": ", ".join(reasons)})
	_close_battle()


func _close_battle() -> void:
	if battle == null:
		return
	battle.queue_free()
	battle = null
	world.visible = true
	hud_layer.visible = true
	if _applied_note != "":
		hud.toast(_applied_note)
		_applied_note = ""


func _note_result(req: Dictionary, result: Dictionary, out: Dictionary) -> void:
	var dead := 0
	var hurt := 0
	var xp := 0
	for w in result.warriors:
		dead += 1 if w.status == "dead" else 0
		hurt += 1 if w.status == "wounded" else 0
		xp += int(w.xp_gained)
	var spoils := {}
	for l in result.loot:
		spoils[l.kind] = int(spoils.get(l.kind, 0)) + 1
	var parts := []
	for k in spoils:
		parts.append("%d %s" % [spoils[k], k])
	for c in out.consequences:
		if c.code == "cargo_captured":
			parts.append(strings.t("ui.enc.cargo", {"food": c.food, "silver": c.silver}))
	_applied_note = "%s %s" % [strings.t("ui.enc.result", {"type": strings.t("type." + str(req.encounter_type)),
		"outcome": strings.t("outcome." + str(result.outcome)), "dead": dead, "wounded": hurt}),
		strings.t("ui.enc.spoils", {"spoils": ", ".join(parts) if not parts.is_empty() else "—", "xp": xp})]
	if battle == null:
		hud.toast(_applied_note)
		_applied_note = ""


func _autosave() -> void:
	SaveGame.write(autosave_path, state)
	_saved_pending = ""


func _report(r: Dictionary, ok_text: String = "") -> void:
	if not r.ok:
		hud.toast(strings.t("err." + str(r.why)))
	elif ok_text != "":
		hud.toast(ok_text)
