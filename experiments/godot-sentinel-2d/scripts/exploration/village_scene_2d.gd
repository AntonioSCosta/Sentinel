class_name VillageScene2D
extends Node2D
## A Lusitanian village you walk into from the campaign map (V0.10a). It is a view of the campaign, not a second
## simulation: the settlement record is read every time something is said or priced, and every deal is the campaign's own
## command (Commands.recruit / buy_food / give_food / buy_arms through Interactions), so the map, the save and the next raid
## see exactly what happened here. The scene stores nothing. Entering and leaving cost no time; no command here spends hours.
##
## The plan is VillageLayout, the mood VillageLook, the people VillageFolk, the words data/campaign/strings.json `vil.*`.
## Reuses MapRenderer2D, EaglesRoadMap, ScenarioMapLoader, ExplorationAvatar2D and TacticalCamera2D unchanged.

signal returned
## A command changed the campaign (the owner may autosave).
signal acted

const SPOT_RADIUS := 44.0
const BUY_N := 5
const GIVE_N := 5

var state: Dictionary
var ctx: SimContext
var strings: Strings
var settlement_id := ""

var look: Dictionary = {}
var plan: Dictionary = {}
var map: EaglesRoadMap
var renderer: MapRenderer2D
var avatar: ExplorationAvatar2D
var cam: TacticalCamera2D
var hud: VillageHud
var folk: Array[VillageFolk] = []
var talking := ""               ## "" | "chief" | "keeper" | "smith"
var line := ""
var last_reply := {}
var ended := false
var use_scripted_input := false
var scripted_input := Vector2.ZERO

var _prompt := ""
var _chief_name := ""
var _smoke: _Smoke
var _plots: _Plots


class _Smoke extends Node2D:
	var points: Array[Vector2] = []
	var t := 0.0
	func _process(delta: float) -> void:
		t += delta
		queue_redraw()
	func _draw() -> void:
		for i in points.size():
			for k in 5:
				var u := fposmod(t * 0.16 + float(k) * 0.2 + float(i) * 0.37, 1.0)
				var p := points[i] + Vector2(sin(t * 0.7 + float(i + k)) * 4.0 + u * 9.0, -u * 46.0)
				draw_circle(p, 2.5 + u * 5.5, Color(0.80, 0.78, 0.74, 0.30 * (1.0 - u)))


class _Plots extends Node2D:
	var rects: Array[Rect2] = []
	var planted := 1.0
	func _draw() -> void:
		for r in rects:
			draw_rect(r, Color(0.35, 0.27, 0.18, 0.9) if planted > 0.0 else Color(0.17, 0.14, 0.11, 0.85))
			var rows := int(r.size.y / 8.0)
			for i in rows:
				var y := r.position.y + 4.0 + float(i) * 8.0
				var worked := float(i) / float(maxi(1, rows - 1)) < planted
				draw_line(Vector2(r.position.x + 2.0, y), Vector2(r.end.x - 2.0, y),
					Color(0.36, 0.5, 0.22, 0.95) if worked else Color(0.22, 0.17, 0.12, 0.9), 2.0)


func _ready() -> void:
	var s := Settlements.by_id(state, settlement_id)
	look = VillageLook.of(ctx, s)
	plan = VillageLayout.build(s, look)
	_chief_name = str(Settlements.identity(ctx, s).chief.name)
	map = EaglesRoadMap.new()
	var report := ScenarioMapLoader.apply(map, plan.scenario)
	if not bool(report.get("ok", false)):
		push_error("village %s: %s" % [settlement_id, str(report.get("errors", []))])
		return
	renderer = MapRenderer2D.new()
	renderer.name = "MapRenderer2D"
	renderer.hearth_at = plan.plaza
	add_child(renderer)
	renderer.setup(map)
	var weather := str(state.weather.id)
	renderer.set_sky(VauArt.SKY_NIGHT if Clock.is_night(ctx, state.hours) else (VauArt.SKY_RAIN if weather in ["rain", "fog"] else VauArt.SKY_DAY))
	_dress()
	avatar = ExplorationAvatar2D.new()
	avatar.name = "Viriato"
	add_child(avatar)
	avatar.setup(map, renderer.depth, renderer.ground)
	avatar.position = plan.spawn
	avatar.sprite.modulate = VauArt.SKY_TINT[renderer.sky]
	avatar.sync_visual()
	cam = TacticalCamera2D.new()
	cam.name = "FollowCamera"
	add_child(cam)
	cam.world_size = Vector2(map.width_px, map.height_px)
	cam.terrain_apron = map.ground_padding
	cam.set_zoom_limits(0.8, 2.8)
	cam.frame(plan.spawn, 1.9)
	hud = VillageHud.new()
	add_child(hud)
	hud.show_title(strings.name_of(ctx, settlement_id), strings.t("vil.hint"))
	_update_prompt()


func _process(delta: float) -> void:
	advance(minf(delta, 0.05))


## One deterministic step (tests call this directly).
func advance(dt: float) -> void:
	if ended or avatar == null:
		return
	if talking == "":
		avatar.step(dt, scripted_input if use_scripted_input else _read_input(), false)
	cam.follow(avatar.position)
	cam.step(dt, Vector2.ZERO, false)
	for f in folk:
		f.update(dt, avatar.position)
	renderer.update_visuals(dt, [avatar.position])
	_update_prompt()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			cam.zoom_by(1.12)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam.zoom_by(1.0 / 1.12)
	elif event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).keycode
		if key in [KEY_E, KEY_SPACE, KEY_ENTER]:
			try_interact()
		elif key == KEY_ESCAPE:
			close_dialogue()
		elif key >= KEY_1 and key <= KEY_4:
			choose(key - KEY_1)
		else:
			return
		get_viewport().set_input_as_handled()


func _read_input() -> Vector2:
	var v := Vector2.ZERO
	v.x += (1.0 if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT) else 0.0) - (1.0 if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT) else 0.0)
	v.y += (1.0 if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN) else 0.0) - (1.0 if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP) else 0.0)
	return v.limit_length(1.0)


func set_scripted_input(direction: Vector2) -> void:
	use_scripted_input = true
	scripted_input = direction.limit_length(1.0)


# ─────────────────────────── the people and the buildings ───────────────────────────

func _has_smith() -> bool:
	return Settlements.profile(ctx, settlement_id).has("smith")


func _hot_forge() -> bool:
	return _has_smith() and look.mood != "punished"


func _dress() -> void:
	var tint: Color = VauArt.SKY_TINT[renderer.sky]
	var punished: bool = look.mood == "punished"
	var smoke_at: Array[Vector2] = []
	# chief's house: the largest roundhouse, flanked by two standing stones
	var ca: Vector2 = plan.chief.anchor
	renderer._prop("hut", ca, 1.04)
	for side in [-1.0, 1.0]:
		renderer._prop("granite", ca + Vector2(side * 38.0, 2.0), 0.34, "rock")
	smoke_at.append(ca + Vector2(2.0, -44.0))
	# granary, with as many baskets at the door as the village has laid by
	var ga: Vector2 = plan.granary.anchor
	var granary := renderer._ruin_sprite("grain_store", ga, 76.0, 0.45)
	if punished:
		granary.modulate *= Color(0.55, 0.5, 0.46)
		renderer._ruin_sprite("debris", ga + Vector2(-20.0, 8.0), 20.0, 0.3, false, true)
	for i in int(look.stock) * 3:
		renderer._prop("basket" if i % 3 != 2 else "jar", ga + Vector2(-34.0 + float(i) * 9.0, 12.0 + float(i % 2) * 5.0), 0.6)
	# forge: lit and smoking when a smith works it
	var fa: Vector2 = plan.forge.anchor
	var forge := renderer._ruin_sprite("workshop", fa, 76.0, 0.5)
	renderer._prop("granite", fa + Vector2(42.0, 4.0), 0.2, "rock")
	renderer._prop("logs", fa + Vector2(-40.0, 6.0), 0.4)
	if _hot_forge():
		renderer._glow(fa + Vector2(-6.0, -14.0), 0.7, -1)
		smoke_at.append(fa + Vector2(10.0, -38.0))
	else:
		forge.modulate *= Color(0.62, 0.6, 0.57)
	# the square: seats of split logs around the hearth the renderer lights
	for i in 6:
		var a := TAU * float(i) / 6.0 + 0.3
		renderer._prop("logs", plan.plaza + Vector2(cos(a) * 44.0, sin(a) * 30.0 + 6.0), 0.5).rotation = a + PI * 0.5
	if look.standard:
		var flag := VauArt.make_person("estandarte", 0, 32)
		flag.position = plan.plaza + Vector2(66.0, -6.0)
		flag.modulate = tint
		renderer.depth.add_child(flag)
	# houses: living ones smoke; burnt ones are black, roofless and silent
	for h in plan.houses:
		if h.burnt:
			var ruin := renderer._prop("hut", h.px + Vector2(0.0, 22.0), 0.56)
			ruin.modulate = Color(0.26, 0.23, 0.21)
			ruin.scale.y *= 0.82
			for i in 3:
				renderer._prop("logs", h.px + Vector2(-14.0 + float(i) * 13.0, 18.0 + float(i % 2) * 5.0), 0.34).rotation = 0.5 * float(i + 1)
		else:
			smoke_at.append(h.px + Vector2(4.0, -30.0))
	# fields: worked rows in green, bare or burnt ones dark
	_plots = _Plots.new()
	_plots.planted = float(look.planted)
	for f in plan.fields:
		_plots.rects.append(Rect2(Vector2(f.position * VillageLayout.T), Vector2(f.size * VillageLayout.T)))
	renderer.ground.add_child(_plots)
	# the pen: a fence round the beasts that are left
	var pen: Rect2i = plan.pen
	var px := Rect2(Vector2(pen.position * VillageLayout.T), Vector2(pen.size * VillageLayout.T)).grow(-8.0)
	var x := px.position.x
	while x <= px.end.x:
		renderer._prop("fence", Vector2(x, px.position.y), 0.6)
		renderer._prop("fence", Vector2(x, px.end.y), 0.6)
		x += 15.0
	var y := px.position.y + 12.0
	while y < px.end.y:
		renderer._prop("fence", Vector2(px.position.x, y), 0.6)
		renderer._prop("fence", Vector2(px.end.x, y), 0.6)
		y += 12.0
	_smoke = _Smoke.new()
	_smoke.z_index = 15
	for p in smoke_at.slice(0, int(look.smoke) + 2):
		_smoke.points.append(p)
	add_child(_smoke)
	_people(px, tint)


func _people(pen: Rect2, tint: Color) -> void:
	var seed := absi(settlement_id.hash())
	var spots: Dictionary = plan.spots
	var add := func(role: String, lk: int, at: Vector2, habit: String, route: Array, phase: float, px: int) -> VillageFolk:
		var f := VillageFolk.new()
		f.setup(map, renderer.depth, renderer.ground, role, lk, _open(at), habit, route, phase, px)
		f.tint(tint)
		folk.append(f)
		return f
	add.call("espadeiro", seed % 4, spots.chief + Vector2(26.0, -10.0), "idle", [], 0.0, 32)
	add.call("fundeiro", (seed + 1) % 4, spots.granary + Vector2(24.0, -12.0), "idle", [], 0.0, 32)
	if _hot_forge():
		add.call("fundeiro", (seed + 2) % 4, spots.forge + Vector2(-22.0, -12.0), "idle", [], 0.0, 32)
	for i in int(look.waiting):
		add.call("lanceiro", (seed + i) % 4, spots.chief + Vector2(-40.0 + float(i) * 36.0, 22.0), "idle", [], 0.0, 32)
	var live: Array = plan.houses.filter(func(h): return not h.burnt)
	var ring := func(i: int) -> Vector2:
		var a := TAU * float(i) / 8.0
		return plan.plaza + Vector2(cos(a) * 58.0, sin(a) * 44.0)
	var works := [spots.granary + Vector2(-10.0, 6.0), spots.forge + Vector2(10.0, 6.0), spots.chief + Vector2(-8.0, 8.0),
		Vector2(plan.fields[0].position * VillageLayout.T) + Vector2(80.0, 130.0)]
	for i in int(look.folk):
		var front: Vector2 = live[i % live.size()].front if not live.is_empty() else plan.plaza + Vector2(0.0, 60.0)
		var route := []
		for w: Vector2 in [front, ring.call(i * 3), works[i % works.size()], ring.call(i * 3 + 4)]:
			if _clear(route[-1] if not route.is_empty() else front, w):
				route.append(w)
		while route.size() > 2 and not _clear(route[-1], route[0]):
			route.pop_back()   # a cycle: the way back to the first stop must be open too
		var habit := "work"
		match str(look.mood):
			"scarce":
				habit = "work" if i % 2 == 0 else "idle"
			"fearful", "punished":
				habit = "retreat"
			"resistance":
				habit = "greet"
		var start: Vector2 = front
		if habit == "idle":
			start = spots.granary + Vector2(-26.0 + float(i) * 11.0, 16.0)
		add.call("fundeiro", (seed + i * 3) % 4, start, habit, route, float(i) * 1.3, 24)
	for i in int(look.oxen):
		add.call("boi", (seed + i) % 4, pen.position + Vector2(24.0 + float(i) * 30.0, 22.0 + float(i % 2) * 12.0), "idle", [], 0.0, 32)


## The nearest open ground to p (p itself when it is open): a keeper never stands inside a wall.
func _open(p: Vector2) -> Vector2:
	if map.passable(p):
		return p
	for r in range(4, 80, 4):
		for k in 8:
			var q := p + Vector2.from_angle(TAU * float(k) / 8.0) * float(r)
			if map.passable(q):
				return q
	return p


## A straight run is clear when every 4 px of it is ground the company could walk.
func _clear(a: Vector2, b: Vector2) -> bool:
	var n := ceili(a.distance_to(b) / 4.0)
	for i in range(1, n + 1):
		if not map.passable(a.lerp(b, float(i) / float(maxi(n, 1)))):
			return false
	return true


# ─────────────────────────── interaction ───────────────────────────

## The place the company stands at ("chief", "keeper", "smith"), or "".
func spot_here() -> String:
	if avatar == null:
		return ""
	var best := ""
	var best_d := SPOT_RADIUS
	for pair in [["chief", plan.spots.chief], ["keeper", plan.spots.granary], ["smith", plan.spots.forge]]:
		if pair[0] == "smith" and not _hot_forge():
			continue
		var d := avatar.position.distance_to(pair[1])
		if d <= best_d:
			best_d = d
			best = pair[0]
	return best


func exit_here() -> Dictionary:
	if avatar == null:
		return {}
	for e: Dictionary in map.exits:
		if (e.rect as Rect2).has_point(avatar.position):
			return e
	return {}


func try_interact() -> void:
	if ended:
		return
	if talking != "":
		close_dialogue()
		return
	var who := spot_here()
	if who != "":
		talk(who)
	elif not exit_here().is_empty():
		leave()


func leave() -> void:
	ended = true
	close_dialogue()
	returned.emit()


func close_dialogue() -> void:
	talking = ""
	if hud != null:
		hud.close_dialogue()
	_update_prompt()


func _s() -> Dictionary:
	return Settlements.by_id(state, settlement_id)


## What the village is going through right now, as the campaign sees it (the look is fixed when you arrive).
func mood() -> String:
	return str(VillageLook.of(ctx, _s()).mood)


func talk(who: String) -> void:
	talking = who
	var m := mood()
	var day := Clock.day_of(state.hours)
	match who:
		"chief":
			var variant := (absi(settlement_id.hash()) + day) % 2
			line = strings.t("vil.chief.%s.%d" % [m, variant]) + " " + strings.t("vil.want." + str(Settlements.profile(ctx, settlement_id).get("needs", "food")))
		"keeper":
			line = strings.t("vil.keeper." + m)
		"smith":
			line = strings.t("vil.smith." + m)
	_show()


func who_name(who: String) -> String:
	match who:
		"chief": return _chief_name
		"keeper": return strings.t("vil.name.keeper")
	return strings.t("vil.name.smith")


## [{id, label, enabled, why}] for the person being spoken to; at most four.
func options(who: String) -> Array:
	var acts := {}
	for a in Interactions.available(state, ctx, settlement_id):
		acts[a.id] = a
	var s := _s()
	var out := []
	match who:
		"chief":
			var a: Dictionary = acts.get("recruit", {"enabled": false, "why": "no_recruits"})
			out.append({"id": "recruit", "label": strings.t("vil.opt.recruit"), "enabled": a.enabled, "why": a.why})
		"keeper":
			var price := Settlements.food_price(ctx, s, state.company)
			var n := maxi(1, mini(BUY_N, mini(floori(Settlements.spare_food(s)), floori(float(state.company.silver) / maxf(price, 0.01)))))
			var cost := ceili(float(n) * price) if price >= 0.0 else 0
			var trade: Dictionary = acts.get("trade", {"enabled": false, "why": "refuses"})
			out.append({"id": "buy", "label": strings.t("vil.opt.buy", {"n": n, "cost": cost}), "enabled": trade.enabled, "why": trade.why})
			var has_food := floori(float(state.company.food)) >= 1
			out.append({"id": "give", "label": strings.t("vil.opt.give", {"n": mini(GIVE_N, floori(float(state.company.food)))}), "enabled": has_food, "why": "no_food"})
		"smith":
			var kind := Interactions.smith_item(state, ctx, settlement_id)
			var a: Dictionary = acts.get("smith", {"enabled": false, "why": "refuses"})
			out.append({"id": "forge", "label": strings.t("vil.opt.forge", {"item": strings.t("item." + kind), "cost": Interactions.smith_price(state, ctx, settlement_id)}),
				"enabled": a.enabled, "why": a.why})
	return out


## Answers option number `i` (0-based) of the open dialogue. Returns the campaign command's result.
func choose(i: int) -> Dictionary:
	if talking == "":
		return {}
	var opts := options(talking)
	if i < 0 or i >= opts.size():
		return {}
	var o: Dictionary = opts[i]
	if not o.enabled:
		line = strings.t("why." + str(o.why))
		_show()
		return {"ok": false, "why": o.why}
	var r := {}
	var reply := ""
	match str(o.id):
		"recruit":
			r = Interactions.run(state, ctx, settlement_id, "recruit")
			reply = strings.t("vil.reply.recruit", {"n": r.get("joined", []).size()})
		"buy":
			r = Commands.buy_food(state, ctx, settlement_id, BUY_N)
			reply = strings.t("vil.reply.buy", {"n": r.get("bought", 0), "cost": r.get("cost", 0)})
		"give":
			r = Commands.give_food(state, ctx, settlement_id, GIVE_N)
			reply = strings.t("vil.reply.give", {"n": r.get("given", 0)})
		"forge":
			var kind := Interactions.smith_item(state, ctx, settlement_id)   # read before the deal moves the smith on
			r = Interactions.run(state, ctx, settlement_id, "smith")
			reply = strings.t("vil.reply.forge", {"item": strings.t("item." + kind), "cost": r.get("cost", 0)})
	last_reply = r
	if r.get("ok", false):
		line = reply
		acted.emit()
	else:
		line = strings.t("err." + str(r.get("why", "invalid")))
	_show()
	return r


func _show() -> void:
	var opts := options(talking)
	hud.show_dialogue(who_name(talking), line, opts.map(func(o): return {"label": o.label + ("" if o.enabled else "  (" + strings.t("why." + str(o.why)) + ")"), "enabled": o.enabled}))


func _update_prompt() -> void:
	if hud == null:
		return
	var text := ""
	var who := spot_here()
	if who != "" and talking == "":
		text = strings.t("vil.prompt." + who, {"name": _chief_name})
	elif talking == "" and not exit_here().is_empty():
		text = strings.t("vil.prompt.exit", {"exit": strings.t("vil.exit." + str(exit_here().id))})
	if text != _prompt:
		_prompt = text
		hud.set_prompt(text)
