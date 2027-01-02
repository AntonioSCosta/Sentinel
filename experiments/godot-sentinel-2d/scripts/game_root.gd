class_name GameRoot
extends Node
## SENTINEL: Eagles' Road — Open World V0.3. One game: the regional map (the campaign) and, when contact freezes an
## encounter, the real tactical battle fought by the company's own warriors. The two never share state: the world
## freezes a canonical `sentinel.encounter.request` v1, the battle returns a canonical `sentinel.encounter.result` v1,
## and `Encounters.apply` changes the world once (docs/CONTRACT.md).
##
## Options after `--`:  --seed=N · --lang=pt-PT (else the language last chosen) · --dev (previous engine, modes A and B) · --continue (load the autosave) · --test-adapter (the labelled stand-in
## instead of the real battle, for automated runs only).

const SAVE_PATH := "user://sentinel_campaign.save"
const AUTOSAVE_PATH := "user://sentinel_campaign_auto.save"

@export var micro := false
var _zoom_target := 0.94
var _pivot := Vector2.ZERO
var _pan_velocity := Vector2.ZERO
var ctx: SimContext
var strings: Strings
var state: Dictionary
var selected := ""
var _stood_at := ""   # the selected place the company has stood at (view only; closes the place panel on leaving)
var map: MapView
var hud: Hud
var world: Node2D
var hud_layer: CanvasLayer
var battle: Node2D = null       # TacticalMain (default engine) or HybridMain (experimental, chosen on the card)
var place: Node2D = null        # a playable local scene (Oxthraca) while the band walks it; the campaign waits (V0.7)
var _place_before := {}         # the company before the visit, for the result ribbon
var _fade: ColorRect             # a short fade from black whenever the view changes (map, ruins, battle)
var use_real_battle := true
var test_provider: TacticalProvider
var _acc := 0.0
var _waited := 0.0   # hours gone by in this "wait for news"
var _saved_pending := ""         # encounter id whose freeze was already autosaved
var _applied_note := ""
var _tour: ShotTour
var save_path := SAVE_PATH
var autosave_path := AUTOSAVE_PATH


func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		get_window().content_scale_size = Vector2i(1600, 900)
	micro = micro and not _args().has("r2h")
	ctx = SimContext.micro_valley() if micro else SimContext.load_from()
	if micro:
		save_path = "user://micro04.save"
		autosave_path = "user://micro04_auto.save"
	strings = Strings.new()
	strings.set_locale(str(_args().get("lang", Strings.saved_locale())))
	test_provider = TestTacticalAdapter.new(ctx.rules)
	world = Node2D.new()
	world.name = "World"
	add_child(world)
	map = MapView.new()
	map.position = VIEW.position
	map.scale = Vector2(0.75, 0.75)
	if micro:
		get_window().title = "Sentinel: Eagles’ Road"
		map.cell_px = 112.0
		map.scale = Vector2.ONE * _zoom_target
	world.add_child(map)
	hud_layer = CanvasLayer.new()
	add_child(hud_layer)
	hud = Hud.new()
	hud_layer.add_child(hud)
	var veil := CanvasLayer.new()
	veil.layer = 100
	add_child(veil)
	_fade = ColorRect.new()
	_fade.color = Color(0.035, 0.028, 0.02, 0.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.add_child(_fade)
	map.clicked.connect(_on_map_clicked)
	hud.command.connect(_on_command)
	var args := _args()
	if micro and DisplayServer.get_name() != "headless":
		var window := get_window()
		var available := DisplayServer.screen_get_usable_rect(window.current_screen)
		if window.size.y + 48 > available.size.y or window.size.x > available.size.x:
			var ratio := minf(available.size.x / 1600.0, (available.size.y - 48) / 900.0)
			window.size = Vector2i(Vector2(1600, 900) * ratio)
			window.move_to_center()
	use_real_battle = not args.has("test-adapter")
	hud.real_battle = use_real_battle
	hud.dev = args.has("dev")
	hud.on_screen = func(km: Vector2) -> Vector2: return map.to_global(map.to_px(km))
	var started := false
	if args.has("continue"):
		var r := SaveGame.read(autosave_path, ctx)
		if r.ok:
			_start(r.state)
			started = true
	if not started:
		_start(WorldGen.new_campaign(int(args.get("seed", int(Time.get_unix_time_from_system()) % 1000000)), ctx))
	if args.has("shots"):
		_tour = ShotTour.new()
		if args.get("tour", "") == "v3":
			_tour.run_v3(self, args.shots)
		else:
			_tour.run(self, args.shots)


func _args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		out[kv[0]] = kv[1] if kv.size() > 1 else ""
	return out


func _start(s: Dictionary) -> void:
	state = s
	map.reset_march()
	if micro:
		map.feedback.reset()
		hud.paused = true
		hud.advancing = false
		if hud.war != null:
			hud.war.reset()
		_follow = true
		map.position = VIEW.get_center() - map.to_px(Vision.company_pos(state)) * map.scale.x
		_clamp_map()
		selected = "vau" if state.ticks == 0 else ""
		_stood_at = selected
	hud.start_over()
	for n in [map, hud]:
		n.state = state
		n.ctx = ctx
		n.strings = strings
	_acc = 0.0
	_saved_pending = ""
	# a visit frozen in a save resumes in its scene: only an exit closes it
	var pv: Variant = state.locations.pending
	if pv != null and place == null and use_real_battle and Locations.scene_of(ctx, str(pv.location.id)) != "":
		_open_place.call_deferred(pv)


func _process(delta: float) -> void:
	if _away():
		return
	if not hud.paused and state.over == null:
		hud.war.put_away()   # letting time run is an answer to the opening page
	if not hud.paused and state.encounter.pending == null and state.over == null:
		var speeds: Array = ctx.rules.speeds_hours_per_second
		var pace := float(speeds[-1] if hud.advancing else speeds[hud.speed])
		_waited = _waited + delta * pace if hud.advancing else 0.0
		if _waited > float(ctx.rules.get("valley", {}).get("wait_hours", INF)):   # a long quiet goes by faster; any news still stops it
			pace *= float(ctx.rules.valley.wait_mult)
		_acc += delta * pace / float(ctx.rules.tick_hours)
		map.step_seconds = clampf(float(ctx.rules.tick_hours) / pace, 0.05, 4.0 if micro else 0.6)
		var n := mini(int(_acc), 64)
		_acc -= n
		if n > 0:
			var from_h := float(state.hours)
			var hunted: float = state.company.get("hunted_last", {}).get("h", -1.0)
			WorldSim.step(state, ctx, n)
			if micro:
				_living(hunted)
				_waylaid(from_h)
			if hud.advancing and _news(from_h):
				hud.advancing = false
				hud.paused = true
	if hud.advancing and (state.encounter.pending != null or state.over != null):
		hud.advancing = false
	# the frozen request is on disk before anybody fights it: a crash in the battle resumes at the card
	if state.encounter.pending != null and _saved_pending != str(state.encounter.pending.encounter_id):
		_saved_pending = str(state.encounter.pending.encounter_id)
		if micro:
			map.feedback.sound("horn" if state.encounter.pending.initiative == "prepared" else "order_done", 0.91, -8.0)
		SaveGame.write(autosave_path, state, ctx)
	_camera(delta)
	if selected != "":
		var kept := keep_selection(Vision.company_pos(state), state.company.path, ctx.region.site_pos(selected), selected,
			_stood_at)
		selected = kept[0]
		_stood_at = kept[1]
	map.selected = selected
	hud.selected = selected
	if micro and selected != "":
		var reach := float(ctx.rules.company.scout_km) if ctx.region.sites[selected].kind == "fort" else 1.0
		if Vision.company_pos(state).distance_to(ctx.region.site_pos(selected)) > reach and not (War.on(state) and selected in War.IDS):
			hud.selected = ""
	hud.site_anchor = map.to_global(map.to_px(ctx.region.site_pos(selected))) if selected != "" else Vector2(-1, -1)
	hud.refresh(delta)
	map.quarry = {"road": hud.convoy.read.road, "spots": hud.convoy.spots, "at": hud.convoy.read.known.pos} if hud.convoy.visible else {}


## R6A: hunters who have just come in are heard, and travellers we were walking up to are met.
func _living(hunted: float) -> void:
	var l: Dictionary = state.company.get("hunted_last", {})
	if float(l.get("h", -1.0)) != hunted:
		hud.toast(strings.chronicle(ctx, {"h": l.h, "code": "hunt_" + str(l.outcome), "args": {"game": l.kind, "n": l.killed, "food": Hunting.rations(float(l.food)), "men": l.men}})
			+ "".join(l.hurt.map(func(x): return " " + strings.t("chr.hunter_hurt", {"name": x.name}))))
		map.feedback.sound("loot" if int(l.killed) > 0 else "invalid", 1.0)
	var to: Variant = state.company.target
	if to != null and str(to.get("party", "")).begins_with("travellers") and Outlaws.beside(state, ctx).get("id", "") == to.party:
		Commands.halt(state)
		hud.toggle_meet()
	elif to != null and str(to.get("party", "")).begins_with("merchant") and to.party in Trade.partners(state, ctx):     # R6B
		_on_command("market", [to.party])


## R6A.1: what became of an ambush laid for a column is said out loud, and time holds when it came to nothing.
func _waylaid(since_h: float) -> void:
	for e in Chronicle.since(state, since_h):
		if str(e.code).begins_with("waylay_"):
			hud.toast(strings.chronicle(ctx, e))
			map.feedback.sound("trap_snap" if e.code == "waylay_ready" else "invalid", 0.95)
			if e.code != "waylay_ready":
				hud.paused = true
				hud.advancing = false


## What ends "wait for news": events that ask for a decision or change what the band can do. Everything else goes by.
const NEWS := ["war_levy", "war_target", "war_demand", "war_arrived", "war_hurried", "war_refused", "war_submitted", "war_pact_broken", "war_offer", "war_offer_taken",
	"war_unprotected", "war_levy_thin", "war_host_called", "war_host_joined", "muster_home", "ask_heard", "ask_failed", "war_band_lost", "war_band_hungry", "war_band_home", "war_band_struck", "war_band_beaten", "war_band_held", "war_crossing", "war_hungry",
	"men_ready", "garrison_attacked", "garrison_held", "garrison_broken", "garrison_hid", "guards_starving", "guards_unwelcome", "threat", "convoy_left", "overrun", "spotted", "food_low", "men_wavering", "spoils_wait", "deserted", "volunteer", "scouted",
	"hunt_good", "hunt_partial", "hunt_escaped", "hunt_none", "cut_timber", "cut_straw", "merchant_robbed", "merchant_stripped", "bandits_stole", "travellers_told",
	"waylay_passed", "waylay_nobody", "waylay_seen", "waylay_blocked"]


func _news(since_h: float) -> bool:
	if Chronicle.since(state, since_h).any(func(e): return e.code in NEWS):
		return true
	var c: Dictionary = state.company   # arrived, or the work is done
	return c.stance == "march" and c.path.is_empty() and c.target == null and float(c.busy_until) <= float(state.hours)


## The place panel closes by itself once the company has stood at the selected place and marches away to somewhere
## else (V0.6). Marching towards it, or being at it, keeps it open; selecting another place replaces it (on click).
## Pure: returns [selection, place the company last stood at]; the view keeps both, the simulation never sees them.
static func keep_selection(pos: Vector2, path: Array, site: Vector2, id: String, stood_at: String) -> Array:
	if id == "":
		return ["", ""]
	if pos.distance_to(site) <= 1.0:
		return [id, id]
	if stood_at != id:
		return [id, stood_at]
	if not path.is_empty() and Vector2(path[-1][0], path[-1][1]).distance_to(site) <= 1.0:
		return [id, stood_at]
	return ["", ""]


# --- camera (V3: the 80x52 world is larger than the window) -----------------------------------------------------------

## The map's window on screen: everything under the top bar (V0.4).
const VIEW := Rect2(0, 40, 1600, 860)
const ZOOM_MIN := 0.45   ## the closest "zoomed out" a small world needs; a larger world may zoom out until it fits
const ZOOM_MAX := 1.2
const LEAD_KM := 2.5     ## the camera looks this far ahead along the march
var _drag := false
var _follow := true   # the map keeps the company in view until the player pans


## Arrow keys pan; the camera follows the company until the player pans, C returns to it. While the company marches
## the camera leads a little along its path, so the ground ahead is in view.
func _camera(delta: float) -> void:
	var pan := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down") if hud.window() == null else Vector2.ZERO
	if micro:
		var z := lerpf(map.scale.x, _zoom_target, 1.0 - exp(-14.0 * delta))
		if absf(z - _zoom_target) < 0.0005:
			z = _zoom_target
		map.position = _pivot - map.to_local(_pivot) * z
		map.scale = Vector2.ONE * z
		_pan_velocity = _pan_velocity.lerp(pan, 1.0 - exp(-13.0 * delta))
		pan = _pan_velocity if _pan_velocity.length() > 0.01 else Vector2.ZERO
	if pan != Vector2.ZERO:
		map.position -= pan * 700.0 * delta
		_follow = false
	if _follow:
		var at := Vision.company_pos(state)
		var path: Array = state.company.path
		if micro:
			at = map._between("player", map.to_px(at)) / map.cell_px
		elif not path.is_empty():
			var ahead: Array = path[mini(path.size() - 1, 3)]
			at += (Vector2(ahead[0], ahead[1]) - at).limit_length(LEAD_KM)
		var want := VIEW.get_center() - map.to_px(at) * map.scale.x
		map.position = map.position.lerp(want, minf(1.0, delta * 2.2))
	_clamp_map()


## Brings a point of the map into view, if it is not already comfortably in it.
func _look_at(km: Vector2) -> void:
	if not VIEW.grow(-180).has_point(map.to_global(map.to_px(km))):
		map.position = VIEW.get_center() - map.to_px(km) * map.scale.x
		_follow = false
		_clamp_map()


## Zooming out stops where the whole world fits the window (never closer than ZOOM_MIN).
func _zoom_min() -> float:
	var world := Vector2(ctx.region.width, ctx.region.height) * map.cell_px
	if micro:
		return minf(VIEW.size.x / world.x, VIEW.size.y / world.y)
	return minf(ZOOM_MIN, minf(VIEW.size.x / world.x, VIEW.size.y / world.y))


## Zooms by `factor` around a screen point, within the limits.
func _zoom_at(screen: Vector2, factor: float) -> void:
	if micro:
		_pivot = screen
		_zoom_target = clampf(_zoom_target * factor, _zoom_min(), 2.1)
		if screen != VIEW.get_center():
			_follow = false
		return
	var before := map.to_local(screen)
	var z := clampf(map.scale.x * factor, _zoom_min(), ZOOM_MAX)
	map.scale = Vector2(z, z)
	map.position = screen - before * z
	_clamp_map()


func _clamp_map() -> void:
	var size := Vector2(ctx.region.width, ctx.region.height) * map.cell_px * map.scale.x
	for a in 2:   # a world smaller than the window (zoomed far out) sits in its middle
		if size[a] <= VIEW.size[a]:
			map.position[a] = VIEW.position[a] + (VIEW.size[a] - size[a]) * 0.5
		else:
			map.position[a] = clampf(map.position[a], VIEW.end[a] - size[a], VIEW.position[a])


## Wheel zooms around the cursor; middle button drags the map.
func _unhandled_input(event: InputEvent) -> void:
	if _away() or hud.window() != null:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_zoom_at(event.position, 1.1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.1)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE:
		_drag = event.pressed
		_follow = false
	elif event is InputEventMouseMotion and _drag:
		map.position += event.relative
		_clamp_map()


func _unhandled_key_input(event: InputEvent) -> void:
	if _away() or not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_SPACE: _on_command("pause", [])
		KEY_1, KEY_2, KEY_3, KEY_4: _on_command("speed", [event.keycode - KEY_0])
		KEY_R: _on_command("rest", [])
		KEY_T: _on_command("advance", [])
		KEY_L: _on_command("lang", [])
		KEY_A: _on_command("ambush", [])
		KEY_H: _on_command("halt", [])
		KEY_G: _on_command("hunt", [])
		KEY_TAB: _on_command("roster", [])
		KEY_I: _on_command("stores", [])
		KEY_V: _on_command("villages", [])
		KEY_J: _on_command("journal", [])
		KEY_ESCAPE:
			if not hud.close_top():
				return
		KEY_UP, KEY_DOWN:
			if hud.window() == null:
				return
			if hud.window() is CompanyPanel:
				(hud.window() as CompanyPanel).step(-1 if event.keycode == KEY_UP else 1)
		KEY_F5: _on_command("save", [])
		KEY_F9: _on_command("load", [])
		KEY_C:
			_pan_velocity = Vector2.ZERO
			_follow = true
		KEY_EQUAL, KEY_KP_ADD: _zoom_at(VIEW.get_center(), 1.25)
		KEY_MINUS, KEY_KP_SUBTRACT: _zoom_at(VIEW.get_center(), 1.0 / 1.25)
		KEY_F1: hud.toggle_help()
		_: return
	get_viewport().set_input_as_handled()


func _on_map_clicked(km: Vector2, button: int) -> void:
	if _away() or state.encounter.pending != null or hud.window() != null:
		return
	if micro and button == MOUSE_BUTTON_LEFT:
		map.feedback.sound("order", 1.2)
	if button == MOUSE_BUTTON_RIGHT:
		_on_command("halt", [])
		return
	if button != MOUSE_BUTTON_LEFT:
		return
	for i in hud.convoy.spots.size() if hud.convoy.visible else 0:
		if km.distance_to(hud.convoy.spots[i].at) < 0.5:
			_on_command("waylay", [hud.quarry, hud.convoy.spots[i].at])
			return
	hud.quarry = ""
	for id in state.intel.known:
		var k: Dictionary = state.intel.known[id]
		var marker := Vector2(k.pos[0], k.pos[1])
		if micro and float(state.hours) == float(k.h):
			marker = map._between(id, map.to_px(marker)) / map.cell_px
		if float(state.hours) - float(k.h) < (24.0 if k.get("loaded", false) else 1.0) and km.distance_to(marker) < (0.44 if micro else 0.8):
			if k.get("loaded", false):     # R6A.1: something to wait for, not only to run after
				_on_command("quarry", [id])
				return
			_on_command("follow", [id])
			return
	selected = ""
	for id in ctx.region.sites:
		if km.distance_to(ctx.region.site_pos(id)) < (0.72 if micro else 0.9):
			selected = id
			km = ctx.region.site_pos(id)
	if micro and selected != "" and Vision.company_pos(state).distance_to(km) <= 0.1:
		return
	var move := Commands.move_to(state, ctx, km)
	_report(move)
	if micro and move.ok:
		hud.paused = false


func _on_command(name: String, args: Array) -> void:
	if _away():
		return
	if micro and name not in ["ambush", "fight", "fight_hybrid", "fight_raid"]:
		map.feedback.sound("order", 1.28)
	match name:
		"advance":
			hud.advancing = not hud.advancing and state.over == null
			hud.paused = not hud.advancing
			if hud.advancing and state.company.stance == "march" and state.company.path.is_empty() and state.company.target == null \
					and float(state.company.busy_until) <= float(state.hours):
				Commands.rest(state)   # waiting with nothing to do is resting
		"lang":
			strings.set_locale(Strings.LOCALES[(Strings.LOCALES.find(strings.locale) + 1) % Strings.LOCALES.size()])
			Strings.save_locale(strings.locale)
		"pause":
			hud.paused = not hud.paused
			hud.advancing = false
		"speed":
			hud.speed = args[0]
			hud.paused = false
			hud.advancing = false
		"select":
			selected = args[0]
			_stood_at = ""
			if selected != "":
				_look_at(ctx.region.site_pos(selected))
		"show":
			hud.close_window()
			_on_command("select", args)
		"march_to":
			var order := Commands.move_to(state, ctx, ctx.region.site_pos(args[0]))
			_report(order)
			if order.ok:
				hud.close_window()
				selected = args[0]
				hud.paused = false
		"new_campaign":
			_start(WorldGen.new_campaign(int(Time.get_unix_time_from_system()) % 1000000, ctx))
		"rest":
			_report(Commands.rest(state), CompanyWords.camp(state, ctx, strings, Vision.company_pos(state)))
			if micro:
				hud.paused = false
		"halt": _report(Commands.halt(state))
		"ambush":
			var ambush := Commands.ambush(state, ctx)
			_report(ambush, strings.t("ui.scouted_ground") if War.scouted(state, ctx, Vision.company_pos(state)) else "")
			if micro:
				map.feedback.sound("trap_snap" if ambush.ok else "invalid")
				if ambush.ok:
					hud.paused = false
					selected = ""
		"quarry":     # R6A.1: look at a column: time holds, and the map shows where it can be waited for
			hud.quarry = args[0]
			if args[0] != "":
				hud.close_window()
				selected = ""
				hud.paused = true
				hud.advancing = false
				_look_at(Vector2(state.intel.known[args[0]].pos[0], state.intel.known[args[0]].pos[1]).lerp(Vision.company_pos(state), 0.5))
		"follow":
			var order := Commands.follow(state, ctx, args[0])
			_report(order)
			if micro and order.ok:
				hud.paused = false
				selected = ""
		"waylay":
			var order := Waylay.order(state, ctx, args[0], args[1])
			_report(order, strings.t("ui.way.set", {"who": strings.name_of(ctx, args[0])}))
			if order.ok:
				hud.quarry = ""
				hud.paused = false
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
		"give":
			var r := Commands.give_food(state, ctx, args[0], 5)
			_report(r, strings.t("ui.gave", {"n": r.get("given", 0), "id": strings.name_of(ctx, args[0])}))
		"station":
			var r := Commands.station(state, ctx, args[0], args[1])
			_report(r, strings.t("ui.posted", {"n": r.get("posted", 0), "id": strings.name_of(ctx, args[0])}))
		"leave_men":
			var r := Commands.leave_wounded(state, ctx, args[0], args[1])
			_report(r, strings.t("ui.left", {"n": r.get("left", 0), "id": strings.name_of(ctx, args[0])}))
		"take_back":
			var r := Commands.take_back(state, ctx, args[0], args[1])
			_report(r, strings.t("ui.back", {"n": r.get("back", 0), "id": strings.name_of(ctx, args[0])}))
		"group": _report(Commands.set_group(state, ctx, args[0], args[1]))
		"equip": _report(Commands.equip(state, ctx, args[0], args[1]))
		"unequip": _report(Commands.unequip(state, args[0], args[1]))
		"call_up": _report(Commands.call_up(state, ctx, args[0], args[1]))
		"train":
			var r := Commands.train(state, ctx, args[0], args[1])
			var t: Dictionary = ctx.rules.training
			_report(r, "" if not r.ok else (strings.t("ui.drilled", {"n": r.learnt.size(), "hours": t.hours}) if args[0] == "" else
				strings.t("ui.learnt", {"name": Company.warrior(state, args[0]).name, "path": strings.t("path." + str(args[1])), "hours": t.hours})))
		"make":
			var r := Commands.make(state, ctx, args[0], args[1])
			_report(r, "" if not r.ok else strings.t("ui.works.started", {"n": r.n, "what": strings.t("item." + str(args[0])), "hours": r.hours}))
		"cut":     # R6B
			var r := Commands.cut(state, ctx, args[0])
			_report(r, "" if not r.ok else strings.t("ui.works.started", {"n": r.n, "what": strings.t("item." + str(args[0])), "hours": r.hours}))
		"stop_work": _report(Commands.stop_work(state, ctx), strings.t("ui.works.stopped"))
		"market":
			if Trade.on(state, ctx):
				Commands.halt(state)
				hud.open_market(args[0] if not args.is_empty() else "")
		"deal":
			var r := Commands.deal(state, ctx, args[0], args[1])
			_report(r, "" if not r.ok else strings.t("ui.trade.done", {"cost": r.cost, "gain": r.gain, "id": strings.name_of(ctx, args[0])}))
			if r.ok:
				map.feedback.sound("loot", 1.0)
				hud.dealt()
				_autosave()
		"spoils": hud.toggle_spoils()
		"hunt":
			if Hunting.on(ctx):
				hud.toggle_hunt()
		"meet": hud.toggle_meet()
		"go_hunt":
			var r := Commands.hunt(state, ctx, args[0], args[1])
			_report(r, "" if not r.ok else strings.t("ui.hunt.sent", {"n": r.n, "hours": r.hours}))
			if r.ok:
				map.feedback.sound("order", 1.0)
				hud.close_window()
				hud.paused = false
		"end_hunt":
			_report(Commands.end_hunt(state, ctx), strings.t("chr.hunt_called"))
			map.feedback.sound("rally", 1.0)
			hud.close_window()
		"march_ground":
			var order := Commands.move_to(state, ctx, args[0])
			_report(order)
			if order.ok:
				hud.close_window()
				hud.paused = false
		"settle":
			var r := Commands.settle(state, ctx, args[0])
			_report(r, "" if not r.ok else strings.t("ui.band.%s.done" % args[0], {"n": r.n}))
			if r.ok:
				map.feedback.sound("rally" if args[0] == "join" else "order_done", 1.0)
				_autosave()
		"greet":
			var r := Commands.greet(state, ctx, args[0])
			_report(r, "" if not r.ok else (strings.t("ui.meet.told", {"id": strings.name_of(ctx, r.told)}) if r.told != "" else strings.t("ui.meet.nothing")))
			if r.ok:
				hud.close_window()
		"divide":
			var r := Commands.divide(state, ctx, args[0])
			if r.ok:
				map.feedback.sound("loot", 1.0)
				hud.close_window()
				_autosave()   # given once: a reload must not find it whole again
			_report(r, "" if not r.ok else strings.t("ui.divided", {"loyalty": Pane.signed(r.outcome.loyalty), "morale": Pane.signed(r.outcome.morale)})
				+ (" " + strings.t("ui.divided.village", {"id": strings.name_of(ctx, args[0].to), "trust": Pane.signed(r.outcome.trust)}) if float(r.outcome.trust) > 0.0 else ""))
		"order":
			_report(Commands.standing_order(state, args[0], args[1]))
		"roster", "stores", "villages", "journal": hud.navigate(name, args)
		# shortcut: local scenes are only a hook (no settlement names one yet); upgrade when Astra's maps exist —
		# open args[1] as a sub-scene with the campaign paused, the way fight() opens the battle.
		"enter": hud.toast(strings.t("ui.id.enter", {"id": strings.name_of(ctx, args[0])}) + " — " + str(args[1]))
		"act":
			if args[1] == "enter" and use_real_battle and Locations.scene_of(ctx, args[0]) != "":
				var v := Commands.visit(state, ctx, args[0])
				if v.ok:
					_open_place(v.request)
				else:
					_report(v)
				return
			var before := ResultStrip.snapshot(state)
			var felt := WarStrip.feelings(state) if War.on(state) else []
			var r := Interactions.run(state, ctx, args[0], args[1])
			if r.ok and r.get("scene", "") == "village":
				_open_village(args[0])
				return
			if micro and r.ok and (args[1] in ["rest", "help", "scout", "treat", "council"] or float(state.company.busy_until) > float(state.hours)):
				hud.paused = false
			var talk: bool = args[1].begins_with("war_") or args[1].begins_with("res_")
			if r.ok and talk:
				map.feedback.sound("rally" if args[1] in ["war_swear", "war_council"] else "order_done", 1.0)
				_autosave()
			if args[1] == "leave":
				selected = ""
			elif r.ok and r.has("visit_id"):
				before["visit_id"] = r.visit_id
				hud.show_result(before)   # what the place gave, on the same ribbon as a fight's spoils
				_autosave()
			else:
				var feedback := ""
				if r.ok and args[1] in ["provisions", "council"]:
					feedback = strings.t("ui.service." + str(args[1]))
				elif r.ok and args[1] in ["rest", "shelter"]:
					feedback = CompanyWords.camp(state, ctx, strings, Vision.company_pos(state))
				elif r.ok and args[1] == "res_promise":
					feedback = strings.t("ui.res.done.promise", {"id": strings.name_of(ctx, args[0])})
				elif r.ok and talk:
					feedback = WarStrip.changes(felt, state, ctx, strings)
				_report(r, feedback)
		"fight": fight()
		"fight_hybrid": fight(true)
		"fight_raid": fight(true, "raid")
		"withdraw": _report(Encounters.withdraw(state, ctx))
		"save":
			hud.toast(strings.t("ui.saved") if SaveGame.write(save_path, state, ctx) else strings.t("ui.load_failed", {"why": "write"}))
		"load":
			var r := SaveGame.read(save_path, ctx)
			if r.ok:
				_start(r.state)
				hud.toast(strings.t("ui.loaded"))
			else:
				hud.toast(strings.t("ui.load_failed", {"why": r.why}))


## "Fight" on the encounter card: the real battle (or, only with --test-adapter, the labelled stand-in).
## `hybrid`: the player chose the EXPERIMENTAL Hybrid Combat V2 engine on the card; the default engine stays the default.
func fight(hybrid := false, approach := "") -> void:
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
	if micro:
		map.feedback.sound("clash", 0.87, -9.0)
	_open_battle(req, hybrid or req.encounter_type == "assalto-acampamento", approach)


func _open_battle(req: Dictionary, hybrid := false, approach := "") -> void:
	var b   # untyped: both engines share the campaign surface (request, rules, the three signals)
	if hybrid:
		b = HybridMain.new()
	else:
		b = TacticalMain.new()
	b.name = "TacticalBattle"
	b.campaign_request = req.duplicate(true)
	if hybrid:
		b.dev = hud.dev
	if hybrid and approach != "":
		b.campaign_approach = approach   # V0.9b: "raid" — the player's choice on the card; the request is unchanged
	b.campaign_rules = ctx.rules
	b.encounter_finished.connect(_on_encounter_finished)
	b.encounter_failed.connect(_on_encounter_failed)
	b.returned.connect(_close_battle)
	world.visible = false
	hud_layer.visible = false
	battle = b
	add_child(b)
	_fade_in()


func _on_encounter_finished(result: Dictionary) -> void:
	if state.encounter.pending == null:
		return  # A committed receipt cannot be applied a second time.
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
	if micro:
		hud.paused = true
	_fade_in()
	if _applied_note != "":
		hud.toast(_applied_note)
		_applied_note = ""


## The new view comes up out of warm black (presentation only; the simulation never waits for it).
func _fade_in(seconds := 0.55) -> void:
	_fade.color.a = 1.0
	create_tween().tween_property(_fade, "color:a", 0.0, seconds).set_trans(Tween.TRANS_SINE)


## The campaign is away from the map: a battle or a local scene owns the screen and the input.
func _away() -> bool:
	return battle != null or place != null


## Opens the playable scene of the pending visit `req`. The scene gets its entry and the discoveries the save says were
## read, writes no file, and returns `sentinel.location.exit` v1; nothing else crosses (contracts/location_scene.v1.md).
func _open_place(req: Dictionary) -> void:
	var id := str(req.location.id)
	var packed := load(Locations.scene_of(ctx, id)) as PackedScene
	var scenario_path := str(Locations.spec(ctx, id).local_scene.scenario)
	var data := ScenarioMapLoader.load_file(scenario_path)
	if packed == null or data.is_empty():
		push_error("local scene of %s cannot load" % id)
		_report(Locations.leave(state, ctx))   # close the frozen visit with nothing taken; the world goes on
		return
	var p := packed.instantiate()
	p.scenario_path = scenario_path
	p.campaign_entry = LocationSceneAdapter.scene_entry(req, data)
	p.known_discoveries = LocationSceneAdapter.known(state, ctx, id)
	p.state_path = ""
	p.exit_path = ""
	p.max_hours = float(req.limits.max_hours)
	p.location_title = strings.name_of(ctx, id).to_upper()
	p.visit_finished.connect(_on_visit_finished)
	p.returned.connect(_close_place)
	_place_before = ResultStrip.snapshot(state)
	world.visible = false
	hud_layer.visible = false
	place = p
	add_child(p)
	_fade_in()


## V0.10a: walks into a village. The scene reads and changes the campaign state itself through the campaign's own commands
## (it holds no state of its own), so a deal is saved the moment it is struck; leaving costs no time and the map is as the
## company left it, with the new silver, food, men and trust.
func _open_village(id: String) -> void:
	var p := VillageScene2D.new()
	p.state = state
	p.ctx = ctx
	p.strings = strings
	p.settlement_id = id
	p.acted.connect(_autosave)
	p.returned.connect(_close_place)
	_place_before = {}
	world.visible = false
	hud_layer.visible = false
	place = p
	add_child(p)
	_fade_in()


func _on_visit_finished(scene_result: Dictionary) -> void:
	var req: Variant = state.locations.pending
	if req == null:
		return
	var out := Locations.apply(state, ctx, LocationSceneAdapter.to_result(req, ctx, scene_result))
	if out.ok:
		_place_before["visit_id"] = req.visit_id
		_autosave()
	else:
		push_error("visit result refused: %s" % out.why)
		_place_before = {}
		if state.locations.pending != null:
			Locations.leave(state, ctx)   # never leave the world frozen on a refused result
		_applied_note = strings.t("ui.enc.error", {"why": out.why})


func _close_place() -> void:
	if place == null:
		return
	place.queue_free()
	place = null
	world.visible = true
	hud_layer.visible = true
	_fade_in()
	if _place_before.has("visit_id"):
		hud.show_result(_place_before)   # what the place gave, on the same ribbon as a fight's spoils
	_place_before = {}
	if _applied_note != "":
		hud.toast(_applied_note)
		_applied_note = ""


func _note_result(req: Dictionary, result: Dictionary, _out: Dictionary) -> void:
	var dead := 0
	var hurt := 0
	for w in result.warriors:
		dead += 1 if w.status == "dead" else 0
		hurt += 1 if w.status == "wounded" else 0
	# Spoils, food, promotions and the rest are shown by the HUD's result strip (P4); the toast keeps the headline.
	_applied_note = strings.t("ui.enc.result", {"type": strings.t("type." + str(req.encounter_type)),
		"outcome": strings.t("outcome." + str(result.outcome)), "dead": dead, "wounded": hurt})
	if battle == null:
		hud.toast(_applied_note)
		_applied_note = ""


func _autosave() -> void:
	SaveGame.write(autosave_path, state, ctx)
	_saved_pending = ""


func _report(r: Dictionary, ok_text: String = "") -> void:
	if not r.ok:
		hud.toast(strings.t("err." + str(r.why)))
	elif ok_text != "":
		hud.toast(ok_text)

