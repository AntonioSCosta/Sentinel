extends Node2D
## Presentation only. Positions come from the company's reports. A village rumour or a stale
## sighting never supplies a live awareness radius, torch or direction of movement.
const GOLD := Color("f5cf77")
const MOSS := Color("b9e5ad")
const ALERT := Color("ff996b")
const INK := Color("181712")
var atlas: MapView
var previous := {}
var notices: Array = []
var last_status := ""
var t := 0.0
var font: Font
var _voices: Array[AudioStreamPlayer] = []
var _voice := 0


func _ready() -> void:
	atlas = get_parent() as MapView
	font = ThemeDB.fallback_font
	for i in 4:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_voices.append(player)


func sound(key: String, pitch := 1.0, volume := -11.0) -> void:
	var voice := _voices[_voice]
	_voice = (_voice + 1) % _voices.size()
	voice.stream = load("res://assets/audio/%s.wav" % key)
	voice.volume_db = volume
	voice.pitch_scale = pitch
	voice.play()


func reset() -> void:
	previous.clear()
	notices.clear()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or atlas.state.is_empty():
		return
	t += delta
	notices = notices.filter(func(n): return t - n.start < 3.2)
	var s := atlas.state
	var c: Dictionary = s.company
	var snapshot := {"Warriors": c.warriors.size(), "Silver": int(c.silver), "Food": int(c.food),
		"Wounded": Interactions._wounded(s, atlas.ctx), "Fallen": c.fallen.size(), "Vigilance": int(s.rome.attention), "Away": Company.mending(s).size()}
	if not previous.is_empty():
		var changes := PackedStringArray()
		var costs := PackedStringArray()
		var moved: int = snapshot.Away - int(previous.Away)     # men left in a village or taken back: neither lost nor healed
		if moved * (int(snapshot.Warriors) - int(previous.Warriors)) >= 0:
			moved = 0
		if moved != 0:
			changes.append(tr("%d stay in the village" if moved > 0 else "%d back in the company") % absi(moved))
		for key in snapshot:
			var diff := int(snapshot[key]) - int(previous[key])
			if diff == 0 or key == "Away" or (moved != 0 and key in ["Warriors", "Wounded"]) or (key == "Warriors" and diff < 0 and snapshot.Fallen > previous.Fallen):
				continue
			if key == "Wounded" and diff < 0:
				if snapshot.Fallen == previous.Fallen:
					changes.append(tr("+%d Recovered") % -diff)
			elif key in ["Wounded", "Fallen", "Vigilance"]:
				if diff > 0:
					costs.append("+%d %s" % [diff, tr(key)])
			elif diff < 0:
				costs.append("−%d %s" % [-diff, tr(key)])
			else:
				changes.append("+%d %s" % [diff, tr(key)])
		if not changes.is_empty():
			_note("   ·   ".join(changes), GOLD)
		if not costs.is_empty():
			_note("   ·   ".join(costs), ALERT)
		if snapshot.Silver > previous.Silver:
			sound("loot", 1.1)
		elif snapshot.Wounded < previous.Wounded and moved == 0:
			sound("order_done", 1.2)
	previous = snapshot
	queue_redraw()


func _note(message: String, color: Color) -> void:
	notices.push_front({"label": message, "color": color, "start": t, "pos": atlas.to_px(Vision.company_pos(atlas.state))})
	if notices.size() > 4:
		notices.pop_back()


func _draw() -> void:
	if atlas.state.is_empty() or not atlas._relief.region:
		return
	var s := atlas.state
	var ctx := atlas.ctx
	var pos := Vision.company_pos(s)
	var waiting: bool = s.company.stance == "ambush"
	var at := atlas._between("player", atlas.to_px(pos))
	_aftermath()
	if atlas._night > 0.05:
		for id in atlas._relief.known:
			if not atlas._relief.damage.has(id) and ctx.region.sites[id].kind in ["castro", "village", "fort", "depot"]:
				_torch(atlas._relief.site_center(id) + Vector2(10, 5))
		if s.company.stance == "rest":
			_torch(at + Vector2(24, 8))
	var exposed := false
	for id in s.intel.known:
		var k: Dictionary = s.intel.known[id]
		if k.h != s.hours or k.how != "seen":
			continue
		var p := Rome.party(s, id)
		if p.is_empty() or not p.active:
			continue
		var reported := Vector2(k.pos[0], k.pos[1])
		var centre := atlas._between(id, atlas.to_px(reported))
		if atlas._night > 0.05:
			_torch(centre + Vector2(10,-16))
		if Outlaws.is_band(p) or not Rome._watching(s, p):
			continue
		var seen := Vision.sees_company(s, ctx, reported, Rome.sight(s, ctx, p))
		exposed = exposed or seen
		var radius := Vision.detection_reach(s, ctx, reported, Rome.sight(s, ctx, p))
		if waiting or pos.distance_to(reported) < radius + 1.8:
			_circle(centre, radius * atlas.cell_px, ALERT, seen)
			var label := tr("Escort") if p.kind == "convoy" else tr("Patrol")
			if p.goal.get("guard", false):
				label = tr("Guard")
			_badge(centre + Vector2(0, 29), (tr("Spotted") if seen else label) + "  %.1f km" % radius, ALERT, 13)
	if s.encounter.pending == null:
		var kind := ctx.region.kind_at(Region.cell_of(pos))
		var status := ""
		var tone := MOSS
		if waiting:
			_circle(atlas.to_px(pos), float(ctx.rules.company.ambush_road_km) * atlas.cell_px, GOLD, true)
			status = "Hidden in woods" if kind == "forest" else "Hidden in high ground"
		if exposed or s.hours - float(s.company.get("exposed_at", -20)) < 0.5:
			status = "Spotted"
			tone = ALERT
		elif not waiting and kind in ["road", "bridge", "ford"]:
			status = "Exposed on road" if kind == "road" else "Exposed at crossing"
			tone = GOLD
		elif not waiting and kind in ["forest", "mountain", "hills"] and ctx.region.near_road(pos, ctx.rules.company.ambush_road_km):
			status = "Cover   [A] Ambush"
		if not waiting and Interactions._wounded(s, ctx) > 0 and not exposed:
			status = "Wounded   ·   Rest at Vau or Ribeira"
			tone = ALERT
			if s.company.stance == "rest" and Company.settlement_here(s, ctx, pos).get("kind") == "village":
				status = "Tending wounds" if s.company.food >= 1 else "Food needed"
		last_status = status
		if status != "":
			_badge(at + Vector2(0, 48), tr(status), tone, 15)
	for i in notices.size():
		var note: Dictionary = notices[i]
		var age := t - float(note.start)
		var color: Color = note.color
		color.a = 1.0 - smoothstep(2.4, 3.2, age)
		var offset := Vector2(-72 if atlas.selected != "" else 0, -70 - i*27 - 20*minf(1, age))
		_badge(note.pos + offset / atlas.scale.x, note.label, color, 17)


func _circle(at: Vector2, radius: float, color: Color, strong: bool) -> void:
	var pulse := 0.5 + 0.5 * sin(t*3)
	draw_circle(at, radius, Color(color, 0.055 if strong else 0.027))
	draw_arc(at, radius, 0, TAU, 128, Color(INK, 0.60), 3.4, true)
	var segments := maxi(16, int(radius * 0.28))
	for i in segments:
		var a := i*TAU/segments
		draw_arc(at, radius, a, a + TAU/segments*(0.89 if strong else 0.55), 6,
			Color(color, 0.84 + pulse*0.15 if strong else 0.68), 2.0, true)
	if strong:
		draw_arc(at, radius-4, 0, TAU, 128, Color(color, 0.28), 1.0, true)


func _badge(p: Vector2, label: String, color: Color, px: int) -> void:
	# Pixel-sized captions, anchored to the terrain even during continuous zoom.
	var width := ceilf(font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
	var screen := atlas.to_global(p)
	if not GameRoot.VIEW.grow(40).has_point(screen):
		return
	screen.x = clampf(screen.x, width/2+12, 1588-width/2)
	screen.y = clampf(screen.y, 56, 878)
	draw_set_transform(atlas.to_local(screen.round()), 0, Vector2.ONE/atlas.scale.x)
	var box := Rect2(-width/2-8, -px*0.5-4, width+16, px+8)
	draw_rect(box, Color(INK, 0.92*color.a))
	draw_line(box.position, Vector2(box.position.x, box.end.y), color, 2)
	draw_string(font, Vector2(-width/2, px*0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
	draw_set_transform(Vector2.ZERO)


func _torch(p: Vector2) -> void:
	var flicker := 0.84 + 0.12*sin(t*8 + p.x) + 0.04*cos(t*19)
	var size := Vector2.ONE * (54 * flicker)
	draw_texture_rect(VauArt.tex("light"), Rect2(p - size/2, size), false, Color(1,0.68,0.32,atlas._night))
	draw_circle(p, 2.1, Color(1,0.83,0.45,atlas._night * flicker))


func _aftermath() -> void:
	var s := atlas.state
	for rc in s.encounter.receipts.values():
		if float(rc.get("expires", 0)) <= float(s.hours):
			continue
		var at := atlas.to_px(Vector2(rc.debris_at[0], rc.debris_at[1]))
		draw_texture_rect(atlas._relief._tex("shadow"), Rect2(at-Vector2(29,12), Vector2(58,26)), false)
		if rc.wreck == "cart":
			draw_texture_rect(VauArt.tex("basket"), Rect2(at-Vector2(17,12), Vector2(18,16)), false)
			var wheel := at + Vector2(9,-2)
			draw_arc(wheel, 9, 0, TAU, 18, INK, 4)
			draw_arc(wheel, 9, 0, TAU, 18, Color("b08858"), 2)
			for i in 3:
				var spoke := Vector2.from_angle(i*PI/3)*8
				draw_line(wheel-spoke, wheel+spoke, Color("926438"), 2)
		else:
			draw_texture_rect(VauArt.tex("rock"), Rect2(at-Vector2(11,7), Vector2(22,16)), false)
		if atlas.scale.x >= 0.84:
			_badge(at+Vector2(0, -28), tr("Broken cart") if rc.wreck == "cart" else tr("Battle site"), GOLD, 13)
		if rc.has("guard") and s.hours < rc.guard_until:
			var unit := Rome.party(s, rc.guard)
			if unit.get("goal", {}).get("guard", false):
				var crossing := atlas.to_px(Vector2(rc.crossing[0], rc.crossing[1]))
				_badge(crossing + Vector2(0,-47), tr("Crossing watch"), ALERT, 13)
