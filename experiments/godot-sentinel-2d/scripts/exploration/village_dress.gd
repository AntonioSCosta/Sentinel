class_name VillageDress
extends Node2D
## What stands in a village: the ground with its worn ways, the buildings in the state the village is in, the yards, the pen
## and the smoke. The village one visits (VillageScene2D) and the battle fought there (R5B, VillageBattleView) are dressed by
## the same code from the same plan and look, so it is the same place.
## Buildings are the v_* pictures of assets/vau (tools/village_art), one model per state; paths and fields are VillageGround.

var renderer: MapRenderer2D
var ground: VillageGround
var smoke: Smoke
var yard: Dictionary = {}          ## yard piece -> where one stands (the first of its kind)
var huts: Array[Sprite2D] = []     ## one per house of the plan, in its order
var chimneys: Array[Vector2] = []  ## the smoke of each house (Vector2.INF when it has none)
var _feet: Dictionary = {}         ## model id -> px from the picture's lower edge up to the middle of its footprint


class Smoke extends Node2D:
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


## Stands a village picture with the middle of its footprint at `at`. `sort` moves the line it is sorted by up the screen,
## so that people can stand in front of a hearth or an anvil that belongs to the picture.
func stand(id: String, at: Vector2, sort := 0.0) -> Sprite2D:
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


func build(p_renderer: MapRenderer2D, plan: Dictionary, look: Dictionary, hot_forge: bool) -> void:
	renderer = p_renderer
	var tint: Color = VauArt.SKY_TINT[renderer.sky]
	var punished: bool = look.mood == "punished"
	var at_ease: bool = look.mood in ["calm", "resistance"]     # things are left outdoors only where nobody expects trouble
	var smoke_at: Array[Vector2] = []
	_feet = (load("res://assets/vau/village.json") as JSON).data
	ground = VillageGround.new()
	ground.name = "VillageGround"
	renderer.ground.add_child(ground)
	ground.build(plan, look, renderer.sky, renderer.depth, renderer.grade)

	var ca: Vector2 = plan.chief.at
	stand("v_chief", ca)
	smoke_at.append(ca + Vector2(6.0, -92.0))
	var ga: Vector2 = plan.granary.at
	stand("v_granary_" + ("burnt" if punished else ["low", "half", "full"][int(look.stock)]), ga)
	var fa: Vector2 = plan.forge.at
	stand("v_forge_" + ("burnt" if punished else ("lit" if hot_forge else "cold")), fa, 14.0)
	if hot_forge:
		renderer._glow(fa + Vector2(-27.0, -10.0), 0.55, -1)
		smoke_at.append(fa + Vector2(-20.0, -76.0))

	# the square: a fire people gather at, cold where they would rather not be seen gathering
	if at_ease or look.mood == "scarce":
		renderer._prop("fire", plan.plaza, 1.0)
		renderer._glow(plan.plaza - Vector2(0, 8), 1.1, 0)
	else:
		stand("v_hearth_cold", plan.plaza)
	stand("v_bench_a", plan.plaza + Vector2(-46.0, -8.0))
	stand("v_bench_b", plan.plaza + Vector2(38.0, 20.0))
	if look.standard:
		var flag := VauArt.make_person("estandarte", 0, 32)
		flag.position = plan.plaza + Vector2(66.0, -6.0)
		flag.modulate = tint
		renderer.depth.add_child(flag)
	if look.mood == "resistance":
		stand("v_spears", ca + Vector2(78.0, 34.0))

	for c in plan.country:
		if c.kind == "stand":
			stand(c.id, c.at)
		else:
			renderer._prop(c.id, c.at, c.k, c.kind)

	# each house keeps its own yard: what stands by the door is what that household does
	var n := 0
	for h in plan.houses:
		if h.burnt:
			huts.append(stand("v_hut_burnt", h.px))
			chimneys.append(Vector2.INF)
			continue
		var model: int = h.model
		huts.append(stand(["v_hut_a", "v_hut_b", "v_hut_c"][model], h.px))
		chimneys.append(h.px + Vector2(2.0, [-74.0, -52.0, -70.0][model]))
		smoke_at.append(chimneys[-1])
		renderer._prop("logs", h.px + Vector2([-60.0, 62.0, 56.0][model], 8.0), 0.8)
		if not punished:
			var piece: String = ["v_chopping", "v_rack", "v_quern"][n % 3]
			if at_ease or piece != "v_rack":
				var py: Vector2 = h.px + Vector2([56.0, 24.0, -44.0][model], [30.0, 46.0, 44.0][model])
				stand(piece, py)
				if not yard.has(piece):
					yard[piece] = py
		n += 1
	_pen(plan, look, punished)
	smoke = Smoke.new()
	smoke.z_index = 15
	smoke.modulate = tint
	for p in smoke_at.slice(0, int(look.smoke) + 2):
		smoke.points.append(p)
	add_child(smoke)


## The pen: mended rails of three makes, a trough and a rick. After Rome it stands open, half its rails gone.
func _pen(plan: Dictionary, look: Dictionary, punished: bool) -> void:
	var r := Rect2(plan.pen.position * VillageLayout.T, plan.pen.size * VillageLayout.T).grow(-8.0)
	var k := 0
	for y: float in [r.position.y, r.end.y]:
		for i in 3:
			k += 1
			if punished and k % 3 != 0:
				continue
			stand(["v_fence_a", "v_fence_b", "v_fence_c"][(k * 2 + i) % 3], Vector2(r.position.x + 24.0 + 48.0 * float(i), y + VillageLayout.hash01(k, 3, 5) * 5.0))
	for x: float in [r.position.x, r.end.x]:
		for i in 4:
			k += 1
			if punished and k % 2 == 0:
				continue
			stand("v_fence_side", Vector2(x + VillageLayout.hash01(k, 4, 5) * 4.0, r.position.y + 11.0 + 20.0 * float(i)))
	if not punished:
		stand("v_trough", r.position + Vector2(38.0, 60.0))
		if look.stock == 2:
			stand("v_haystack", r.position + Vector2(r.size.x + 34.0, 40.0))


## A house Rome has just burnt: the same walls without their roof, and no more smoke from its hearth.
func burn(i: int) -> void:
	var tex := VauArt.tex("v_hut_burnt")
	huts[i].texture = tex
	huts[i].offset.y = float(_feet.get("v_hut_burnt", 4)) - float(tex.get_height()) * 0.5
	smoke.points.erase(chimneys[i])
