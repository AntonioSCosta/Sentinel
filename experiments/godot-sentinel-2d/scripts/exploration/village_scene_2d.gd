class_name VillageScene2D
extends Node2D
## A Lusitanian village you walk into from the campaign map (V0.10a). It is a view of the campaign, not a second
## simulation: the settlement record is read every time something is said or priced, and every deal is the campaign's own
## command (Commands.recruit / buy_food / give_food / buy_arms through Interactions), so the map, the save and the next raid
## see exactly what happened here. The scene stores nothing. Entering and leaving cost no time; no command here spends hours.
##
## The plan is VillageLayout, the mood VillageLook, the people VillageFolk, the words data/campaign/strings.json `vil.*`.
## Buildings are the v_* pictures of assets/vau (tools/village_art), one model per state; paths and fields are VillageGround.
## Reuses MapRenderer2D, EaglesRoadMap, ScenarioMapLoader, ExplorationAvatar2D and TacticalCamera2D unchanged.

signal returned
## A command changed the campaign (the owner may autosave).
signal acted

const SPOT_RADIUS := 44.0
const BUY_N := 5
const GIVE_N := 5
## Names for the two who have none in the campaign (the chief's is the settlement's own), picked by the village's id.
const KEEPERS := ["Tongeta", "Doquiro", "Vicano", "Lobeso"]
const SMITHS := ["Maelo", "Pisiro", "Talabo", "Cloutio"]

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
var _night := false
var _smoke: _Smoke
var _chips: _Chips
var _yard: Dictionary = {}         ## yard piece -> where one stands (the first of its kind)
var _nav: AStarGrid2D
var _ground: VillageGround
var _feet: Dictionary = {}         ## model id -> px from the picture's lower edge up to the middle of its footprint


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
				for j in 9:       # a loose handful of the pack's pixels, thinning as it climbs
					var at := p + Vector2(VillageLayout.hash01(j, k, i) - 0.5, VillageLayout.hash01(j, k, i + 50) - 0.5) * (5.0 + u * 13.0)
					draw_rect(Rect2(at.round(), Vector2(2, 2) if j % 3 != 0 else Vector2(3, 2)), Color(0.80, 0.78, 0.74, 0.26 * (1.0 - u)))


## Sparks off the anvil and splinters off the block, for the instant after a blow: the reason a hammer reads as a hammer.
class _Chips extends Node2D:
	var live: Array = []            ## [origin, age, spark, salt]
	var _down := {}
	func watch(folk: Array[VillageFolk], dt: float) -> void:
		for i in range(live.size() - 1, -1, -1):
			live[i][1] += dt
			if live[i][1] > 0.32:
				live.remove_at(i)
		for f in folk:
			if not f.role in ["ferreiro", "lenhador"]:
				continue
			if f.striking() and not _down.get(f, false):
				live.append([f.pos + Vector2(-16.0 if f.facing_left else 16.0, -12.0), 0.0, f.role == "ferreiro", int(f.clock * 7.0)])
			_down[f] = f.striking()
		queue_redraw()
	func _draw() -> void:
		for c in live:
			for j in 6:
				var u: float = c[1] / 0.32
				var v := Vector2((VillageLayout.hash01(j, c[3], 1) - 0.5) * 26.0, -6.0 - 13.0 * VillageLayout.hash01(j, c[3], 2))
				var at: Vector2 = c[0] + v * u + Vector2(0.0, 18.0 * u * u)
				draw_rect(Rect2(at.round(), Vector2(1, 1) if j % 2 else Vector2(2, 1)), Color(1.0, 0.78 - 0.35 * u, 0.32, 1.0 - u * 0.7) if c[2] else Color(0.86, 0.68, 0.42, 1.0 - u * 0.6))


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
	renderer.open_country = true
	add_child(renderer)
	renderer.setup(map)
	renderer.landscape.road = PackedVector2Array()   # the scene draws its own worn ways (VillageGround)
	renderer.landscape.trails = []
	var weather := str(state.weather.id)
	_night = Clock.is_night(ctx, state.hours)
	renderer.set_sky(VauArt.SKY_NIGHT if _night else (VauArt.SKY_RAIN if weather in ["rain", "fog"] else VauArt.SKY_DAY))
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
	cam.view_margin = 128.0         # the country goes on past the edge of the plan
	cam.terrain_apron = 128
	cam.set_zoom_limits(0.8, 2.8)
	cam.frame(plan.spawn, 1.9)
	hud = VillageHud.new()
	add_child(hud)
	hud.chosen.connect(choose)
	hud.dismissed.connect(close_dialogue)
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
		f.held = talking != "" and f.speaks == talking
		f.update(dt, avatar.position)
	_chips.watch(folk, dt)
	renderer.update_visuals(dt, [avatar.position])
	_ground.set_time(renderer.get_time())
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
		elif talking != "" and key in [KEY_W, KEY_S]:
			hud.move(-1 if key == KEY_W else 1)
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


## The smith can be dealt with at any hour; the hearth burns by day.
func _forge_open() -> bool:
	return _has_smith() and look.mood != "punished"


func _hot_forge() -> bool:
	return _forge_open() and not _night


## Stands a village picture with the middle of its footprint at `at`. `sort` moves the line it is sorted by up the screen,
## so that people can stand in front of a hearth or an anvil that belongs to the picture.
func _stand(id: String, at: Vector2, sort := 0.0) -> Sprite2D:
	var tex := VauArt.tex(id)
	var w := float(tex.get_width())
	var foot := float(_feet.get(id, 4))
	var sp := renderer._sprite(renderer.depth, id, at - Vector2(0, sort))
	sp.material = renderer.grade
	sp.offset.y = foot + sort - float(tex.get_height()) * 0.5
	var shade := renderer._sprite(renderer.ground, "shadow", at + Vector2(w * 0.09, 1.0))
	shade.scale = Vector2(w * 1.12 / 128.0, minf(w * 0.55, 62.0) / 64.0)
	shade.modulate.a = 0.62
	var tall := float(tex.get_height())
	if tall > 60.0:   # fades like the ruins do when the company walks behind it
		renderer._ruin_occluders.append([sp, Rect2(sp.position - Vector2(w * 0.5, tall - foot - sort), Vector2(w, tall - foot - sort))])
	return sp


func _dress() -> void:
	var tint: Color = VauArt.SKY_TINT[renderer.sky]
	var punished: bool = look.mood == "punished"
	var at_ease: bool = look.mood in ["calm", "resistance"]     # things are left outdoors only where nobody expects trouble
	var smoke_at: Array[Vector2] = []
	_feet = (load("res://assets/vau/village.json") as JSON).data
	_ground = VillageGround.new()
	_ground.name = "VillageGround"
	renderer.ground.add_child(_ground)
	_ground.build(plan, look, renderer.sky, renderer.depth, renderer.grade)

	var ca: Vector2 = plan.chief.at
	_stand("v_chief", ca)
	smoke_at.append(ca + Vector2(6.0, -92.0))
	var ga: Vector2 = plan.granary.at
	_stand("v_granary_" + ("burnt" if punished else ["low", "half", "full"][int(look.stock)]), ga)
	var fa: Vector2 = plan.forge.at
	_stand("v_forge_" + ("burnt" if punished else ("lit" if _hot_forge() else "cold")), fa, 14.0)
	if _hot_forge():
		renderer._glow(fa + Vector2(-27.0, -10.0), 0.55, -1)
		smoke_at.append(fa + Vector2(-20.0, -76.0))

	# the square: a fire people gather at, cold where they would rather not be seen gathering
	if at_ease or look.mood == "scarce":
		renderer._prop("fire", plan.plaza, 1.0)
		renderer._glow(plan.plaza - Vector2(0, 8), 1.1, 0)
	else:
		_stand("v_hearth_cold", plan.plaza)
	_stand("v_bench_a", plan.plaza + Vector2(-46.0, -8.0))
	_stand("v_bench_b", plan.plaza + Vector2(38.0, 20.0))
	if look.standard:
		var flag := VauArt.make_person("estandarte", 0, 32)
		flag.position = plan.plaza + Vector2(66.0, -6.0)
		flag.modulate = tint
		renderer.depth.add_child(flag)
	if look.mood == "resistance":
		_stand("v_spears", ca + Vector2(78.0, 34.0))

	for c in plan.country:
		if c.kind == "stand":
			_stand(c.id, c.at)
		else:
			renderer._prop(c.id, c.at, c.k, c.kind)

	# each house keeps its own yard: what stands by the door is what that household does
	var yard := 0
	for h in plan.houses:
		if h.burnt:
			_stand("v_hut_burnt", h.px)
			continue
		var model: int = h.model
		_stand(["v_hut_a", "v_hut_b", "v_hut_c"][model], h.px)
		smoke_at.append(h.px + Vector2(2.0, [-74.0, -52.0, -70.0][model]))
		renderer._prop("logs", h.px + Vector2([-60.0, 62.0, 56.0][model], 8.0), 0.8)
		if not punished:
			var piece: String = ["v_chopping", "v_rack", "v_quern"][yard % 3]
			if at_ease or piece != "v_rack":
				var py: Vector2 = h.px + Vector2([56.0, 24.0, -44.0][model], [30.0, 46.0, 44.0][model])
				_stand(piece, py)
				if not _yard.has(piece):
					_yard[piece] = py
		yard += 1
	_pen(punished)
	_smoke = _Smoke.new()
	_smoke.z_index = 15
	_smoke.modulate = tint
	for p in smoke_at.slice(0, int(look.smoke) + 2):
		_smoke.points.append(p)
	add_child(_smoke)
	_chips = _Chips.new()
	_chips.z_index = 14
	add_child(_chips)
	_lay_ways()
	_people(tint)


## The pen: mended rails of three makes, a trough and a rick. After Rome it stands open, half its rails gone.
func _pen(punished: bool) -> void:
	var r := Rect2(plan.pen.position * VillageLayout.T, plan.pen.size * VillageLayout.T).grow(-8.0)
	var k := 0
	for y: float in [r.position.y, r.end.y]:
		for i in 3:
			k += 1
			if punished and k % 3 != 0:
				continue
			_stand(["v_fence_a", "v_fence_b", "v_fence_c"][(k * 2 + i) % 3], Vector2(r.position.x + 24.0 + 48.0 * float(i), y + VillageLayout.hash01(k, 3, 5) * 5.0))
	for x: float in [r.position.x, r.end.x]:
		for i in 4:
			k += 1
			if punished and k % 2 == 0:
				continue
			_stand("v_fence_side", Vector2(x + VillageLayout.hash01(k, 4, 5) * 4.0, r.position.y + 11.0 + 20.0 * float(i)))
	if not punished:
		_stand("v_trough", r.position + Vector2(38.0, 60.0))
		if look.stock == 2:
			_stand("v_haystack", r.position + Vector2(r.size.x + 34.0, 40.0))


## Who is out of doors and what they are doing, most telling first; the village's size and mood say how far down the list
## it goes (VillageLook.folk). By day each trade stands where its tools are. After dark the fields, the forge and the yards
## are left, a few sit by the fire and someone keeps watch.
func _people(tint: Color) -> void:
	var seed := absi(settlement_id.hash())
	var spots: Dictionary = plan.spots
	var mood_now: String = look.mood
	var gone: bool = mood_now == "punished"
	var shy: bool = look.keeps_distance
	var live: Array = plan.houses.filter(func(h): return not h.burnt)
	var doors: Array = live.map(func(h): return h.front)
	if doors.is_empty():
		doors = [spots.chief]
	var door := func(i: int) -> Vector2:                     # beside a door, never in it
		return _open(doors[i % doors.size()] + Vector2(24.0 if i % 2 == 0 else -24.0, 4.0))
	var stand := func(role: String, lk: int, at: Vector2, act: String, left := false, more := {}) -> Dictionary:
		var d := {"role": role, "look": lk, "at": at, "act": act, "left": left}
		d.merge(more)
		return d
	var fire: Vector2 = plan.plaza
	var seats := [fire + Vector2(-52.0, -3.0), fire + Vector2(46.0, 24.0), fire + Vector2(-36.0, -4.0), fire + Vector2(30.0, 25.0)]
	var pen_at := Vector2(plan.pen.position * VillageLayout.T)
	var flock: Vector2 = pen_at + Vector2(-66.0, 86.0)
	var store: Vector2 = spots.granary
	var furrow := func(i: int, u: float, v: float) -> Vector2:
		var f: Rect2i = plan.fields[i]
		return Vector2(f.position * VillageLayout.T) + Vector2(f.size * VillageLayout.T) * Vector2(u, v)
	var carry := func(role: String, lk: int, a: Vector2, b: Vector2) -> Dictionary:
		return stand.call(role, lk, a, "carry", false, {"to": b, "bare": "mulher" if role == "portadora" else "homem"})

	var cast := [stand.call("chefe", seed % 4, spots.chief + Vector2(26.0, -2.0), "stand", true, {"speaks": "chief"}),
		stand.call("sentado" if _night else "homem", 2, store + Vector2(-20.0, -4.0), "rest" if _night else "stand", false, {"speaks": "keeper"})]
	if _forge_open():
		cast.append(stand.call("ferreiro", (seed + 2) % 4, plan.forge.at + Vector2(3.0, 24.0), "craft", false, {"speaks": "smith"}) if not _night \
			else stand.call("sentado", 3, plan.forge.at + Vector2(30.0, 26.0), "rest", true, {"speaks": "smith"}))
	var trades := []
	if _night:
		if not shy:
			trades = [stand.call("sentado", 0, seats[0], "rest"), stand.call("sentado", 1, seats[1], "rest", true),
				stand.call("lanceiro", seed % 4, Vector2(36.5 * VillageLayout.T + 34.0, (VillageLayout.H - 8.0) * VillageLayout.T), "beat", false,
					{"to": Vector2(36.5 * VillageLayout.T - 36.0, (VillageLayout.H - 9.0) * VillageLayout.T)}),
				stand.call("sentado", 2, seats[2], "rest")]
		if mood_now == "scarce":                            # nobody guards an empty store
			trades.remove_at(2)
	elif gone:
		var ruin: Vector2 = plan.houses[0].front
		trades = [stand.call("sentado", 1, ruin + Vector2(-34.0, 8.0), "rest"),
			carry.call("carregador", 1, plan.forge.at + Vector2(52.0, 34.0), door.call(0)), stand.call("anciao", 1, fire + Vector2(-30.0, 14.0), "stand")]
	else:
		var hungry := mood_now == "scarce"
		trades = [stand.call("lavrador", 0, furrow.call(0, 0.42, 0.62), "till")]
		if hungry:
			trades.append_array([stand.call("mulher", 2, store + Vector2(-58.0, 8.0), "stand"), stand.call("anciao", 0, store + Vector2(-76.0, 2.0), "stand"),
				stand.call("sentado", 2, seats[0], "rest")])
		if _yard.has("v_quern"):
			trades.append(stand.call("moleira", 3, _yard.v_quern + Vector2(-17.0, 3.0), "craft"))
		if not hungry:
			trades.append(carry.call("portadora", 0, store + Vector2(40.0, 10.0), door.call(0)))
			if not shy:
				trades.append(stand.call("sentado", 0, seats[0], "rest"))
		if int(look.oxen) > 0:
			trades.append(stand.call("pastor", seed % 4, flock + Vector2(30.0, -10.0), "beat", true, {"to": flock + Vector2(-26.0, 22.0)}))
		if _yard.has("v_chopping"):
			trades.append(stand.call("lenhador", 1, _yard.v_chopping + Vector2(-13.0, 4.0), "craft"))
			trades.append(carry.call("carregador", 3, _yard.v_chopping + Vector2(34.0, 10.0), door.call(2)))
		if not shy and not hungry:
			trades.append(stand.call("sentado", 1, seats[1], "rest", true))
		trades.append(stand.call("lavrador", 1, furrow.call(2, 0.75, 0.45), "till", true))
		trades.append(carry.call("portadora", 2, pen_at + Vector2(-20.0, 30.0), spots.chief + Vector2(-34.0, 8.0)))
		if _yard.has("v_rack"):
			trades.append(stand.call("mulher", 1, _yard.v_rack + Vector2(-9.0, 5.0), "craft"))
		trades.append(stand.call("lavrador", 3, furrow.call(1, 0.3, 0.55), "till"))
		trades.append(stand.call("homem", 3, store + Vector2(66.0, 16.0), "stand", true))
		trades.append(stand.call("mulher", 3, store + Vector2(46.0, 18.0), "stand"))
	cast.append_array(trades.slice(0, maxi(1, (7 if _night else int(look.folk)) - cast.size())))
	for i in 0 if _night else int(look.waiting):
		cast.append(stand.call("lanceiro", (seed + i) % 4, plan.chief.at + Vector2(64.0 + float(i) * 25.0, 56.0 + float(i % 2) * 9.0), "stand", i == 2))
	var out_to_meet := 0
	for i in cast.size():
		var c: Dictionary = cast[i]
		var f := _add(c, 0.4 + float(i) * 1.37, tint)
		if c.has("speaks"):
			f.speaks = c.speaks
			continue
		f.home = _open(_nearest(doors, f.post) + Vector2(0.0, 2.0))
		if shy and c.role != "lanceiro":
			f.manner = "shy"
		elif look.greets:
			f.manner = "greet"
			f.steps_out = out_to_meet < 2 and c.act in ["carry", "stand"]
			out_to_meet += int(f.steps_out)
		if c.has("to"):
			var to := _open(c.to)
			f.legs = [_route(f.post, to), _route(to, f.post)]
			f.bare = c.get("bare", "")
	for i in int(look.oxen):
		_add({"role": "boi", "look": (seed + i) % 4, "at": pen_at + Vector2(58.0 + float(i) * 32.0, [34.0, 66.0, 44.0][i % 3]), "act": "stand", "left": i == 1}, 0.0, tint)
	for i in [0, 2, 5, 6][int(look.oxen)]:
		var a := TAU * float(i) / 6.0 + 0.5 * VillageLayout.hash01(i, 1, 31)
		var at: Vector2 = (pen_at + Vector2(40.0 + 17.0 * float(i), 82.0 - 11.0 * float(i % 3))) if _night or shy else flock + Vector2(cos(a) * 44.0, sin(a) * 24.0)
		_add({"role": "ovelha", "look": [0, 1, 2, 0, 3, 1][i], "at": at, "act": "stand" if _night else "graze", "left": i % 2 == 0}, float(i) * 1.9, tint)


func _add(c: Dictionary, phase: float, tint: Color) -> VillageFolk:
	var f := VillageFolk.new()
	f.setup(map, renderer.depth, renderer.ground, c.role, c.look, _open(c.at), c.act, phase, 32)
	f.route = _route
	f.face(c.left)
	f.tint(tint)
	folk.append(f)
	return f


static func _nearest(points: Array, to: Vector2) -> Vector2:
	var best: Vector2 = points[0]
	for p: Vector2 in points:
		if p.distance_squared_to(to) < best.distance_squared_to(to):
			best = p
	return best


## Where people walk: open ground, by the worn ways when there is one, round the fire, the crops and what stands in the yards.
func _lay_ways() -> void:
	_nav = AStarGrid2D.new()
	_nav.region = Rect2i(0, 0, VillageLayout.W, VillageLayout.H)
	_nav.cell_size = Vector2.ONE * VillageLayout.T
	_nav.offset = Vector2.ONE * VillageLayout.T * 0.5
	_nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_nav.update()
	for ty in VillageLayout.H:
		for tx in VillageLayout.W:
			var t := Vector2i(tx, ty)
			_nav.set_point_solid(t, not map.passable_tile(tx, ty))
			_nav.set_point_weight_scale(t, 1.0 if _ground.worn_at(VillageLayout.tile_px(t)) > 0.4 else 2.4)
	for f: Rect2i in plan.fields:
		_nav.fill_weight_scale_region(f, 6.0)
	for p: Vector2 in _yard.values() + [plan.plaza, plan.plaza + Vector2(-46.0, -8.0), plan.plaza + Vector2(38.0, 20.0)] + plan.spots.values():
		_nav.fill_weight_scale_region(Rect2i(map.world_to_tile(p) - Vector2i(1, 1), Vector2i(3, 3)), 12.0)


## Open ground from a to b, with the grid's corners pulled straight where the run is clear and stays off the grass.
func _route(a: Vector2, b: Vector2) -> Array:
	var raw := Array(_nav.get_point_path(map.world_to_tile(a), map.world_to_tile(b)))
	if raw.is_empty():
		return [b] if _clear(a, b) else []
	raw.append(b)
	var out := []
	var at := a
	var i := 0
	while i < raw.size():
		var j := i
		while j + 1 < raw.size() and j - i < 4 and _clear(at, raw[j + 1]):
			j += 1
		at = raw[j]
		out.append(at)
		i = j + 1
	return out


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
		if pair[0] == "smith" and not _forge_open():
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
		"chief" when War.on(state) and settlement_id in War.IDS:
			line = SiteActions.word(state, ctx, strings, settlement_id)
		"chief":
			var variant := (absi(settlement_id.hash()) + day) % 2
			line = strings.t("vil.chief.%s.%d" % [m, variant]) + " " + strings.t("vil.want." + str(Settlements.profile(ctx, settlement_id).get("needs", "food")))
		"keeper":
			line = strings.t("vil.keeper." + m)
		"smith":
			line = strings.t("vil.smith." + ("night" if _night and m in ["calm", "resistance"] else m))
	_show()


func who_name(who: String) -> String:
	match who:
		"chief": return _chief_name
		"keeper": return KEEPERS[absi(settlement_id.hash()) % KEEPERS.size()]
	return SMITHS[absi(settlement_id.hash()) / 4 % SMITHS.size()]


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
			for o in War.options(state, ctx, settlement_id).slice(0, 3):
				out.append({"id": o.id, "label": strings.t("act." + str(o.id), o.args), "enabled": o.enabled, "why": o.why})
			if acts.has("leave_wounded") and out.size() < 3:
				out.append({"id": "leave_wounded", "label": strings.t("vil.opt.wounded"), "enabled": acts.leave_wounded.enabled, "why": acts.leave_wounded.why})
			if out.size() < 3:
				out.append({"id": "recruit", "label": strings.t("vil.opt.recruit"), "enabled": a.enabled, "why": a.why})
		"keeper":
			var price := Settlements.food_price(ctx, s, state.company)
			var n := maxi(1, mini(BUY_N, mini(floori(Settlements.spare_food(s)), floori(float(state.company.silver) / maxf(price, 0.01)))))
			var cost := ceili(float(n) * price) if price >= 0.0 else 0
			var trade: Dictionary = acts.get("trade", {"enabled": false, "why": "refuses"})
			out.append({"id": "buy", "label": _measures("vil.opt.buy", n if trade.enabled else 0, cost), "enabled": trade.enabled, "why": trade.why})
			var has_food := floori(float(state.company.food)) >= 1
			out.append({"id": "give", "label": _measures("vil.opt.give", mini(GIVE_N, floori(float(state.company.food)))), "enabled": has_food, "why": "no_food"})
		"smith":
			var kind := Interactions.smith_item(state, ctx, settlement_id)
			var a: Dictionary = acts.get("smith", {"enabled": false, "why": "refuses"})
			out.append({"id": "forge", "label": strings.t("vil.opt.forge", {"item": strings.t("item." + kind), "cost": Interactions.smith_price(state, ctx, settlement_id)}),
				"enabled": a.enabled, "why": a.why})
	out.append({"id": "leave", "label": strings.t("vil.opt.leave"), "enabled": true, "why": ""})
	return out


func _measures(key: String, n: int, cost := 0) -> String:
	return strings.t(key + (".none" if n < 1 else ".one" if n == 1 else ""), {"n": n, "cost": cost})


## Answers option number `i` (0-based) of the open dialogue. Returns the campaign command's result.
func choose(i: int) -> Dictionary:
	if talking == "":
		return {}
	var opts := options(talking)
	if i < 0 or i >= opts.size():
		return {}
	var o: Dictionary = opts[i]
	if not o.enabled:
		line = _refusal(str(o.why))
		_show()
		return {"ok": false, "why": o.why}
	var r := {}
	var reply := ""
	match str(o.id):
		"leave":
			close_dialogue()
			return {}
		"recruit":
			r = Interactions.run(state, ctx, settlement_id, "recruit")
			reply = strings.t("vil.reply.recruit", {"n": r.get("joined", []).size()})
		"leave_wounded":
			r = Interactions.run(state, ctx, settlement_id, "leave_wounded")
			reply = strings.t("vil.reply.wounded")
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
		_ when str(o.id).begins_with("war_"):
			var felt := WarStrip.feelings(state)
			r = Interactions.run(state, ctx, settlement_id, str(o.id))
			reply = SiteActions.word(state, ctx, strings, settlement_id) + "\n" + WarStrip.changes(felt, state, ctx, strings)
	last_reply = r
	if r.get("ok", false):
		line = reply
		acted.emit()
	else:
		line = strings.t("err." + str(r.get("why", "invalid")))
	_show()
	return r


## Why not, in the speaker's own words where we have them.
func _refusal(why: String) -> String:
	for key in ["vil.no.%s.%s" % [why, talking], "vil.no." + why]:
		if strings.has(key):
			return strings.t(key)
	return strings.t("why." + why)


func _show() -> void:
	hud.show_dialogue(who_name(talking), strings.t("vil.role." + talking), line, options(talking).map(func(o):
		return {"label": o.label, "note": "" if o.enabled else strings.t("why." + str(o.why)), "enabled": o.enabled}))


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
