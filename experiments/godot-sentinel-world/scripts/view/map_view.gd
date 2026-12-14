class_name MapView
extends Node2D
## PROVISIONAL presentation of the region: flat retro tiles drawn with _draw, no art assets. It only reads the state;
## everything it shows comes from the simulation (fog from intel, Romans at their last known position, villages as
## they are now, a mark wherever an encounter was closed). Astra's final art replaces this node, not the simulation.

signal clicked(world_km: Vector2, button: int)

const CELL := 28.0
const TERRAIN := {
	"plain": Color("2e3527"), "road": Color("6e5c3f"), "track": Color("4d4431"), "forest": Color("1d2c1e"),
	"hills": Color("3d3d2e"), "mountain": Color("55534e"), "river": Color("1f3b4d"), "ford": Color("33596b"),
	"bridge": Color("6e5c3f"), "refuge": Color("2e3527"),
}
const POSTURE := {
	"colabora": Color("8c3b30"), "receosa": Color("a2703a"), "neutra": Color("a89f86"), "amiga": Color("7fa35a"),
	"comprometida": Color("d6b85a"),
}
const ROMAN := Color("c8463a")
const GOLD := Color("e3c167")

var state: Dictionary
var ctx: SimContext
var strings: Strings
var selected := ""
var _font: Font
var _blink := 0.0


func _ready() -> void:
	_font = ThemeDB.fallback_font


func _process(delta: float) -> void:
	_blink = fmod(_blink + delta, 1.0)
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		var km := to_local(event.position) / CELL
		if km.x >= 0 and km.y >= 0 and km.x < ctx.region.width and km.y < ctx.region.height:
			clicked.emit(km, event.button_index)
			get_viewport().set_input_as_handled()


func to_px(km: Vector2) -> Vector2:
	return km * CELL


func _draw() -> void:
	if state.is_empty():
		return
	_draw_terrain()
	_draw_marks()
	_draw_sites()
	_draw_parties()
	_draw_company()
	if Clock.is_night(ctx, state.hours):
		draw_rect(Rect2(Vector2.ZERO, Vector2(ctx.region.width, ctx.region.height) * CELL), Color(0.02, 0.03, 0.09, 0.38))
	draw_rect(Rect2(Vector2.ZERO, Vector2(ctx.region.width, ctx.region.height) * CELL), Color("5a5340"), false, 2.0)


func _draw_terrain() -> void:
	var explored: String = state.intel.explored
	var cp := Vision.company_pos(state)
	var sight := Vision.company_sight(state, ctx)
	for y in ctx.region.height:
		for x in ctx.region.width:
			var c := Vector2i(x, y)
			var kind := ctx.region.kind_at(c)
			var r := Rect2(Vector2(x, y) * CELL, Vector2(CELL, CELL))
			var col: Color = TERRAIN[kind]
			# Light texture from the cell's own coordinates: stable, no randomness.
			col = col.lightened(float((x * 7 + y * 13) % 5) * 0.012)
			draw_rect(r, col)
			_glyph(kind, r)
			var lit := cp.distance_to(Vector2(x + 0.5, y + 0.5)) <= sight
			if explored[y * ctx.region.width + x] == "0":
				draw_rect(r, Color(0.03, 0.035, 0.03, 0.78))
			elif not lit:
				draw_rect(r, Color(0.03, 0.035, 0.03, 0.3))


func _glyph(kind: String, r: Rect2) -> void:
	var c := r.get_center()
	match kind:
		"forest":
			for o in [Vector2(-6, 3), Vector2(5, -4), Vector2(3, 7)]:
				draw_circle(c + o, 4.5, Color("142114"))
		"mountain":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-10, 8), c + Vector2(0, -9), c + Vector2(10, 8)]), Color("6b6862"))
			draw_colored_polygon(PackedVector2Array([c + Vector2(-3, -4), c + Vector2(0, -9), c + Vector2(3, -4)]), Color("b9b4a6"))
		"hills":
			draw_arc(c + Vector2(0, 6), 8.0, PI, TAU, 8, Color("4f4d3a"), 2.0)
		"river":
			draw_line(c + Vector2(-9, -2), c + Vector2(9, 2), Color("2d5468"), 2.0)
		"ford":
			for o in [-6, 0, 6]:
				draw_circle(c + Vector2(o, 0), 2.0, Color("8a8a76"))
		"bridge":
			draw_rect(Rect2(c - Vector2(11, 4), Vector2(22, 8)), Color("8a7050"))
		"road":
			draw_rect(Rect2(c - Vector2(3, 3), Vector2(6, 6)), Color("806b49"))


## Persistent marks of closed encounters: a cairn where warriors fell, a crossed mark for other fights.
func _draw_marks() -> void:
	var fell := {}
	for f in state.company.fallen:
		fell[f.encounter] = int(fell.get(f.encounter, 0)) + 1
	for id in state.encounter.receipts:
		var rc: Dictionary = state.encounter.receipts[id]
		if not rc.has("at") or rc.outcome == "withdrawn":
			continue
		var p := to_px(Vector2(rc.at[0], rc.at[1]))
		if fell.has(id):
			for i in mini(int(fell[id]), 4):
				draw_circle(p + Vector2(0, 4 - i * 4), 4.0 - i * 0.6, Color("9d978a"))
		else:
			draw_line(p + Vector2(-5, -5), p + Vector2(5, 5), Color("7a2a22"), 2.0)
			draw_line(p + Vector2(-5, 5), p + Vector2(5, -5), Color("7a2a22"), 2.0)


func _draw_sites() -> void:
	for id in ctx.region.sites:
		var site: Dictionary = ctx.region.sites[id]
		var p := to_px(ctx.region.site_pos(id))
		var label := strings.name_of(ctx, id)
		match site.kind:
			"village", "castro":
				_draw_settlement(Settlements.by_id(state, id), p)
			"fort":
				_draw_fort(id, p)
			"depot":
				draw_rect(Rect2(p - Vector2(6, 6), Vector2(12, 12)), Color("5d2a24"))
			"refuge":
				draw_arc(p + Vector2(0, 5), 8.0, PI, TAU, 10, Color("a89f86"), 3.0)
		var col := Color("ddd3b8") if id != selected else GOLD
		var lx := clampf(p.x - 70.0, 0.0, ctx.region.width * CELL - 140.0)   # keep edge labels on the map
		draw_string(_font, Vector2(lx, p.y + 26), label, HORIZONTAL_ALIGNMENT_CENTER, 140, 12, col)
		if id == selected:
			draw_arc(p, 19.0, 0, TAU, 24, GOLD, 1.5)


func _draw_settlement(s: Dictionary, p: Vector2) -> void:
	var col: Color = POSTURE.get(s.posture, Color.WHITE)
	var burnt: bool = s.situation == "burnt"
	if burnt:
		col = Color("2a2522")
	var houses := 3 if s.kind == "village" else 5
	for i in houses:
		var a := TAU * i / houses
		var hp := p + Vector2(cos(a), sin(a)) * (7.0 if s.kind == "village" else 9.0)
		draw_circle(hp, 4.5, col.darkened(0.25))
		draw_circle(hp, 3.0, col)
	if s.kind == "castro":
		draw_arc(p, 15.0, 0, TAU, 24, Color("8a8169"), 2.5)
	if burnt:
		for i in 3:
			var off := Vector2(-5 + i * 5, -14 - fmod(_blink * 10.0 + i * 4.0, 10.0))
			draw_circle(p + off, 2.5, Color(0.5, 0.5, 0.5, 0.5))
		draw_circle(p, 2.5, Color("d0662d"))
	elif s.situation == "punished":
		draw_arc(p, 13.0, 0, TAU, 20, Color("8c3b30"), 2.0)
	if s.raid != null and _blink < 0.6:
		draw_arc(p, 17.0, 0, TAU, 24, ROMAN, 3.0)
	if int(s.volunteers) > 0:
		draw_circle(p + Vector2(12, -12), 4.0, GOLD)


func _draw_fort(id: String, p: Vector2) -> void:
	var r := Rect2(p - Vector2(11, 11), Vector2(22, 22))
	draw_rect(r, Color("4a2a26"))
	draw_rect(r, ROMAN, false, 2.0)
	for i in 4:
		draw_rect(Rect2(p + Vector2(-11 + i * 6, -15), Vector2(4, 4)), ROMAN)
	# Supply as last scouted (ten days of food = full bar); unknown until the company has watched the fort.
	var known: Dictionary = state.intel.get("forts", {}).get(id, {})
	if known.is_empty():
		return
	var frac := clampf(float(known.food_days) / 10.0, 0.0, 1.0)
	draw_rect(Rect2(p + Vector2(-11, 14), Vector2(22, 3)), Color("201a18"))
	draw_rect(Rect2(p + Vector2(-11, 14), Vector2(22 * frac, 3)), Color("b49a5a") if frac > 0.3 else ROMAN)


func _draw_parties() -> void:
	for id in state.intel.known:
		var k: Dictionary = state.intel.known[id]
		var p := Rome.party(state, id)
		if p.is_empty() or not p.active:
			continue
		var age := float(state.hours) - float(k.h)
		if age > 48.0:
			continue
		var at := to_px(Vector2(k.pos[0], k.pos[1]))
		var a := 1.0 if age < 0.01 else clampf(0.75 - age / 64.0, 0.25, 0.75)
		var col := Color(ROMAN, a)
		match k.kind:
			"convoy":
				draw_rect(Rect2(at - Vector2(8, 5), Vector2(16, 10)), Color(Color("8a6a3a"), a))
				draw_circle(at + Vector2(-5, 6), 2.5, col)
				draw_circle(at + Vector2(5, 6), 2.5, col)
			_:
				var s := 11.0 if k.kind == "praetor" else 8.0
				draw_colored_polygon(PackedVector2Array([at + Vector2(0, -s), at + Vector2(s, 0), at + Vector2(0, s), at + Vector2(-s, 0)]), col)
		draw_string(_font, at + Vector2(10, -6), str(k.men) + ("" if age < 0.01 else " ?"), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 0.85, 0.8, a))
		if k.goal in ["pursue", "hunt"] and age < 0.01:
			draw_arc(at, 13.0, 0, TAU, 16, Color(ROMAN, 0.6 + 0.4 * _blink), 1.5)


func _draw_company() -> void:
	var c: Dictionary = state.company
	var at := to_px(Vision.company_pos(state))
	var prev := at
	for i in c.path.size():
		var q := to_px(Vector2(c.path[i][0], c.path[i][1]))
		draw_dashed_line(prev, q, Color(GOLD, 0.55), 1.5, 5.0)
		prev = q
	draw_arc(at, Vision.company_sight(state, ctx) * CELL, 0, TAU, 48, Color(GOLD, 0.12), 1.0)
	# Banner: a pole and a pennant; ambush crouches it, rest plants it.
	draw_line(at + Vector2(0, 8), at + Vector2(0, -12), Color("d8cfb6"), 2.0)
	var flag := PackedVector2Array([at + Vector2(1, -12), at + Vector2(13, -8), at + Vector2(1, -4)])
	draw_colored_polygon(flag, GOLD if c.stance != "ambush" else Color(GOLD, 0.5))
	draw_circle(at + Vector2(0, 8), 4.0, Color("1a1510"))
	if c.stance == "rest":
		draw_circle(at + Vector2(-8, 6), 2.5, Color("d0662d"))
