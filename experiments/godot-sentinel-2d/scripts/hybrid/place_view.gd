class_name PlaceView
extends Node2D
## R5B: what the player sees of the place fought over (HybridSim.place). For a village: its people running, held or safe, the
## houses that burn, the sacks. For a Roman camp: the commander's yard, the stores and the fire in them. The buildings
## themselves are VillageDress or the camp's props; this node only follows the rules' state and never changes it.

var sim: HybridSim
var renderer: MapRenderer2D
var dress: VillageDress = null
var _seen: RefCounted = null
var _people: Array[Sprite2D] = []
var _whole: Array = []             ## [texture, offset] of each house as it stood
var _burnt := {}
var _t := 0.0
var _font: Font = ThemeDB.fallback_font

const GOLD := Color(0.95, 0.83, 0.48, 0.9)
const GREEN := Color(0.62, 0.86, 0.62, 0.9)
const RED := Color(0.95, 0.42, 0.30, 0.95)


func setup(p_sim: HybridSim, p_renderer: MapRenderer2D, plan := {}, look := {}) -> void:
	sim = p_sim
	renderer = p_renderer
	name = "PlaceView"
	z_index = 13
	if not plan.is_empty():
		dress = VillageDress.new()
		dress.name = "VillageDress"
		add_child(dress)
		dress.build(renderer, plan, look, false)
		for sp in dress.huts:
			_whole.append([sp.texture, sp.offset])


func _process(dt: float) -> void:
	_t += dt
	if sim == null or sim.place == null:
		return
	if sim.place != _seen:
		_restart()
	if sim.place is VillageWatch:
		_sync_village(sim.place)
	queue_redraw()


## A new fight on the same ground (the briefing, a replay): the people and the houses as they were.
func _restart() -> void:
	_seen = sim.place
	for sp in _people: sp.queue_free()
	_people.clear()
	for i in _burnt:
		dress.huts[i].texture = _whole[i][0]
		dress.huts[i].offset = _whole[i][1]
		dress.smoke.points.append(dress.chimneys[i])
	_burnt.clear()
	if sim.place is VillageWatch:
		for p in sim.place.people:
			var sp := VauArt.make_person(["mulher", "homem", "mulher", "anciao", "portadora", "lavrador"][int(p.look) % 6], int(p.look) % 4, 32)
			sp.modulate = VauArt.SKY_TINT[renderer.sky]
			renderer.depth.add_child(sp)
			_people.append(sp)


func _sync_village(v: VillageWatch) -> void:
	for i in v.people.size():
		var p: Dictionary = v.people[i]
		var sp := _people[i]
		sp.visible = not p.state in ["home", "out", "gone"]
		sp.position = p.pos
		sp.flip_h = p.left
		var walking: bool = p.state in ["run", "taken"] and not sim.ended
		VauArt.set_frame(sp, int(_t * 9.0 + p.look) % 8 if walking else VauArt.FRAME_IDLE)
	for i in v.houses.size():
		if v.houses[i].burnt and not v.houses[i].before and not _burnt.has(i):
			_burnt[i] = true
			dress.burn(i)


func _draw() -> void:
	if sim == null or sim.place == null: return
	if sim.place is VillageWatch: _draw_village(sim.place)
	else: _draw_fort(sim.place)


func _draw_village(v: VillageWatch) -> void:
	_ring(v.refuge, float(v.t.refuge_r), GOLD, tr("REFUGE") if not v.evacuating else tr("EMPTY THE VILLAGE"), 0.0)
	if v.evacuating:
		_mark(v._way_out(), GREEN, tr("WAY OUT"))
	if v.kind != "punish" and not v.stores.gone and v.stores.by < 0:
		_ring(v.stores.pos, float(v.t.work_r), RED if v.stores.share > 0.0 else GOLD, tr("GRANARY"), v.stores.share)
	for h in v.houses:
		if h.fire > 0.0 and not h.burnt:
			_flames(h.pos + Vector2(0, -30), h.fire, 5)
			_ring(h.pos, 34.0, RED, "", h.fire)
		elif h.burnt and not h.before:
			_flames(h.pos + Vector2(0, -8), 0.45, 3)
	for p in v.people:
		if p.state == "taken":
			draw_circle(p.pos + Vector2(0, -44), 2.6, RED)
	if v.stores.by >= 0 and not v.stores.gone:
		for sq in sim.rom_squads:
			if sq.id != v.stores.by: continue
			for m in sq.alive_members():
				draw_rect(Rect2(m.pos + Vector2(-6, -36), Vector2(12, 8)), Color(0.78, 0.66, 0.42))
			_label(sq.centroid() + Vector2(0, -56), RED, tr("THE GRAIN"))


func _draw_fort(w: FortWatch) -> void:
	_ring(sim.mission_zone, sim.mission_radius, GREEN if w.court_taken else (RED if sim.mission_rom_in_zone > 0 else GOLD),
		tr("COMMANDER'S YARD"), 1.0 if w.court_taken else sim.mission_hold_progress / maxf(0.1, sim.mission_hold_s))
	if w.food > 0:
		_ring(w.stores, w.stores_r, GREEN if w.progress >= 1.0 else GOLD, tr("STORES"), w.progress)
		if w.progress > 0.0:
			for q in [Vector2(-22, -8), Vector2(8, -14), Vector2(26, 6), Vector2(-6, 10)]:
				_flames(w.stores + q, w.progress, 4)
	for f in sim.fighters:
		if w.load.has(f.id) and f.alive and not f.extracted:
			draw_rect(Rect2(f.pos + Vector2(3, -34), Vector2(9, 7)), Color(0.78, 0.66, 0.42))


func _ring(at: Vector2, r: float, col: Color, text: String, part: float) -> void:
	draw_arc(at, r, 0, TAU, 48, Color(0, 0, 0, 0.35), 3.0)
	draw_arc(at, r, 0, TAU, 48, Color(col, 0.7), 1.2)
	if part > 0.0:
		draw_arc(at, r + 4.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(part, 0.0, 1.0), 48, col, 2.6)
	if text != "":
		_label(at + Vector2(0, -r - 6.0), col, text)


func _label(at: Vector2, col: Color, text: String) -> void:
	var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_string_outline(_font, at - Vector2(w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 4, Color(0, 0, 0, 0.6))
	draw_string(_font, at - Vector2(w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)


func _mark(at: Vector2, col: Color, text: String) -> void:
	_ring(at, 24.0 + 2.0 * sin(_t * 4.0), col, text, 0.0)


## Smouldering, then burning: loose handfuls of flame, no light of their own.
func _flames(at: Vector2, heat: float, n: int) -> void:
	for i in n * 3:
		var u := fposmod(_t * (0.9 + 0.07 * float(i % 5)) + float(i) * 0.37, 1.0)
		var x := (VillageLayout.hash01(i, 3, 9) - 0.5) * (16.0 + 34.0 * heat)
		var p := at + Vector2(x + sin(_t * 5.0 + i) * 2.0, -u * (12.0 + 30.0 * heat))
		var s := (1.0 - u) * (2.0 + 5.0 * heat)
		draw_rect(Rect2((p - Vector2(s, s) * 0.5).round(), Vector2(s, s)), Color(1.0, 0.78 - 0.45 * u, 0.22, (0.35 + 0.55 * heat) * (1.0 - u * 0.6)))
