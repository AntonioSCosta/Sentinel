extends Node2D
## Entry point of the open-world V1. Owns the campaign state and the clock speed, turns input into Commands, and hands
## pending encounters to a TacticalProvider. The only provider in this build is the labelled TestTacticalAdapter: the
## real battle is Antigravity's, plugged in behind the same interface.

const SAVE_PATH := "user://sentinel_world.save"

var ctx: SimContext
var strings: Strings
var provider: TacticalProvider
var state: Dictionary
var selected := ""
var _acc := 0.0
var map: MapView
var hud: Hud
var _tour: ShotTour   # held so its coroutine is not freed mid-await


func _ready() -> void:
	ctx = SimContext.load_from()
	strings = Strings.new()
	provider = TestTacticalAdapter.new(ctx.rules)
	map = MapView.new()
	map.position = Vector2(16, 40)
	add_child(map)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new()
	layer.add_child(hud)
	map.clicked.connect(_on_map_clicked)
	hud.command.connect(_on_command)
	var args := _args()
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


func _process(delta: float) -> void:
	map.selected = selected
	hud.selected = selected
	if not hud.paused and state.encounter.pending == null and state.over == null:
		var speeds: Array = ctx.rules.speeds_hours_per_second
		_acc += delta * float(speeds[hud.speed]) / float(ctx.rules.tick_hours)
		var n := mini(int(_acc), 64)
		_acc -= n
		if n > 0:
			WorldSim.step(state, ctx, n)
	hud.refresh(delta)


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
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
		"fight": _fight()
		"withdraw": _report(Encounters.withdraw(state, ctx))
		"save":
			hud.toast(strings.t("ui.saved") if SaveGame.write(SAVE_PATH, state) else strings.t("ui.load_failed", {"why": "write"}))
		"load":
			var r := SaveGame.read(SAVE_PATH)
			if r.ok:
				_start(r.state)
				hud.toast(strings.t("ui.loaded"))
			else:
				hud.toast(strings.t("ui.load_failed", {"why": r.why}))


func _fight() -> void:
	var req: Dictionary = state.encounter.pending
	var out := Commands.fight(state, ctx, provider)
	if not out.ok:
		_report(out)
		return
	var dead := 0
	var hurt := 0
	for w in out.result.warriors:
		dead += 1 if w.status == "dead" else 0
		hurt += 1 if w.status == "wounded" else 0
	hud.toast(strings.t("ui.enc.result", {"type": strings.t("type." + str(req.encounter_type)),
		"outcome": strings.t("outcome." + str(out.result.outcome)), "dead": dead, "wounded": hurt}))


func _report(r: Dictionary, ok_text: String = "") -> void:
	if not r.ok:
		hud.toast(strings.t("err." + str(r.why)))
	elif ok_text != "":
		hud.toast(ok_text)
