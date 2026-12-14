class_name MapView
extends Node2D
## Atlas of the Montes Hermínios. View-only layer over the V0.3 simulation.
const Relief = preload("regional_landscape.gd")
const LIGHT = preload("regional_light.gdshader")
signal clicked(world_km: Vector2, button: int)

const CELL := 28.0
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


var atlas := false
var names_visible := true
var preview := 0
var _time := 0.0
var _night := 0.0
var _relief := Relief.new()
var _cache := SubViewport.new()
var _grade := ShaderMaterial.new()
var _fog: ImageTexture
var _explored := ""
var _last := {}
var _motion := {}
var _from := {}


func _ready() -> void:
	_font = ThemeDB.fallback_font
	atlas = "--atlas" in OS.get_cmdline_user_args()
	_cache.disable_3d = true
	_cache.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_cache)
	_cache.add_child(_relief)
	_grade.shader = LIGHT
	var paper := Sprite2D.new()
	paper.texture = _cache.get_texture()
	paper.centered = false
	paper.material = _grade
	paper.z_index = -1
	add_child(paper)


func _process(delta: float) -> void:
	if not is_visible_in_tree() or state.is_empty():
		return
	_time += delta
	_blink = fmod(_time, 1.0)
	var damage := {}
	for s in state.settlements:
		if s.situation=="burnt":
			damage[s.id]=true
	if _relief.region != ctx.region or _relief.damage != damage:
		_relief.region = ctx.region
		_relief.damage = damage
		_cache.size = Vector2i(ctx.region.width,ctx.region.height)*int(CELL)
		_cache.render_target_update_mode = SubViewport.UPDATE_ONCE
		_relief.queue_redraw()
		_grade.set_shader_parameter("extent",Vector2(_cache.size))
	if _explored != state.intel.explored:
		_explored = state.intel.explored
		var bytes := _explored.to_ascii_buffer()
		for i in bytes.size():
			bytes[i] = 255 if bytes[i]==49 else 0
		var mask := Image.create_from_data(ctx.region.width, ctx.region.height, false, Image.FORMAT_R8, bytes)
		if _fog:
			_fog.update(mask)
		else:
			_fog = ImageTexture.create_from_image(mask)
			_grade.set_shader_parameter("knowledge",_fog)
	var h := Clock.hour_of(state.hours)
	if preview:
		h = [0.0,12.0,19.5,23.0][preview]
	_night = 1.0-smoothstep(4.5,7.8,h)+smoothstep(18.6,21.5,h)
	_grade.set_shader_parameter("dusk",_night)
	_grade.set_shader_parameter("amber",0.9*(1.0-smoothstep(0.0,2.4,minf(absf(h-6.7),absf(h-19.3)))))
	_grade.set_shader_parameter("company",to_px(Vision.company_pos(state)))
	_grade.set_shader_parameter("sight",Vision.company_sight(state,ctx)*CELL)
	_grade.set_shader_parameter("atlas",atlas)
	_grade.set_shader_parameter("mist",0.42 if state.weather.id=="fog" else (0.13 if state.weather.id=="rain" else 0.0))
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or state.is_empty():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_M: atlas = not atlas
			KEY_N: preview = (preview+1)%4
			KEY_V: names_visible = not names_visible
			_: return
		get_viewport().set_input_as_handled()
	if event is InputEventMouseButton and event.pressed:
		var km := to_local(event.position) / CELL
		if km.x >= 0 and km.y >= 0 and km.x < ctx.region.width and km.y < ctx.region.height:
			clicked.emit(km, event.button_index)
			get_viewport().set_input_as_handled()


func to_px(km: Vector2) -> Vector2:
	return km * CELL


func _draw() -> void:
	if state.is_empty() or not _relief.region:
		return
	_draw_water()
	_draw_marks()
	_draw_sites()
	_draw_parties()
	_draw_company()
	if state.weather.id=="rain":
		for i in 235:
			var p := Vector2(fposmod(i*373-_time*74,_cache.size.x),fposmod(i*71+_time*285,_cache.size.y))
			draw_line(p,p+Vector2(-2,8),Color(0.8,0.87,1,0.26))
	draw_rect(Rect2(Vector2.ZERO, Vector2(_cache.size)), Color("897249"), false, 2.0)


func _draw_water() -> void:
	for i in 54:
		var y := int(fmod(i*43+_time*9, _cache.size.y))
		if y >= _relief.stream.size():
			continue
		var p := Vector2(_relief.stream[y].x+sin(i*72.4)*7,y)
		if ctx.region.kind_at(Region.cell_of(p/CELL))=="river":
			draw_line(p,p+Vector2(2+i%4,0),Color(0.78,1,1,(0.18+0.15*sin(_time*2+i))*(1.0-_night*0.75)))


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


func _tag(p: Vector2, label: String, tint: Color, dot := Color.TRANSPARENT) -> void:
	var w := ceilf(_font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x)
	var pad := 12 if dot.a else 0
	var x := clampf(roundf(p.x-w*0.5+pad*0.5),6+pad,_cache.size.x-w-6)
	var y := clampf(roundf(p.y),15,_cache.size.y-6)
	draw_rect(Rect2(x-5-pad,y-14,w+10+pad,18),Color(0.06,0.055,0.044,0.8*tint.a))
	if pad:
		draw_circle(Vector2(x-6,y-5),4,dot)
	draw_string(_font,Vector2(x,y),label,HORIZONTAL_ALIGNMENT_LEFT,-1,13,tint)


func _draw_sites() -> void:
	for id in ctx.region.sites:
		var site: Dictionary = ctx.region.sites[id]
		var p := _relief.site_center(id)
		var dot := Color.TRANSPARENT
		var light := p+Vector2(0,10)
		if site.kind=="refuge":
			light += Vector2(-4 if id=="lapa" else 4,3)
		if _night>0:
			var f := 0.8+0.15*sin(_time*5+p.x)
			draw_texture_rect(VauArt.tex("light"),Rect2(light-Vector2(31,31),Vector2(62,62)),false,Color(1,1,1,f*_night))
			draw_circle(light,1.7,Color(1,0.74,0.25,_night))
		match site.kind:
			"village", "castro":
				var s := Settlements.by_id(state,id)
				dot = POSTURE.get(s.posture, Color.WHITE)
				_draw_settlement(s,p)
			"fort":
				_draw_fort(id,p)
		if names_visible or id==selected:
			_tag(p+Vector2(0,40 if site.kind in ["castro","fort"] else 33),strings.name_of(ctx,id),GOLD if id==selected else Color("fff0cb"),dot)
		if id == selected:
			draw_arc(to_px(ctx.region.site_pos(id)),25.0,0,TAU,48,GOLD,1.5)


func _draw_settlement(s: Dictionary,p: Vector2) -> void:
	if s.situation=="burnt":
		for i in 4:
			var t := fmod(_time*0.55+i*0.25,1.0)
			draw_circle(p+Vector2(8*t,-12-25*t),2+4*t,Color(0.32,0.3,0.28,1-t))
	elif s.situation=="punished":
		draw_arc(p,30.0,0,TAU,32,Color("8c3b30"),2.0)
	if s.raid != null and _blink < 0.6:
		draw_arc(p,34.0,0,TAU,36,ROMAN,3.0)
	if int(s.volunteers)>0:
		draw_circle(p+Vector2(22,-18),5.0,Color("403026"))
		draw_circle(p+Vector2(22,-18),3.5,GOLD)


func _draw_fort(id: String, p: Vector2) -> void:
	# Supply as last scouted (ten days of food = full bar); unknown until the company has watched the fort.
	var known: Dictionary = state.intel.get("forts", {}).get(id, {})
	if known.is_empty():
		return
	var frac := clampf(float(known.food_days) / 10.0, 0.0, 1.0)
	draw_rect(Rect2(p + Vector2(-11, 21), Vector2(22, 3)), Color("201a18"))
	draw_rect(Rect2(p + Vector2(-11, 21), Vector2(22 * frac, 3)), Color("b49a5a") if frac > 0.3 else ROMAN)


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
		var fresh := age < 0.01
		var moving := _walking(id,at) and fresh
		if moving:
			at = _between(id,at)
		if k.kind=="convoy":
			_actor(8,at+Vector2(-12,6),0.63,a,moving)
			_actor(7,at+Vector2(7,6),0.59,a,moving)
			_actor(4,at+Vector2(-7,12),0.48,a,moving)
		else:
			_actor(9,at+Vector2(-4,0),0.68,a,false)
			_actor(4,at+Vector2(9,6),0.57,a,moving)
			_actor(6 if k.kind=="praetor" else 4,at+Vector2(-6,10),0.67,a,moving)
		_tag(at+Vector2(22,-18),str(k.men)+("" if fresh else " ?"),Color(1,0.85,0.8,a))
		if k.goal in ["pursue", "hunt"] and age < 0.01:
			draw_arc(at, 13.0, 0, TAU, 16, Color(ROMAN, 0.6 + 0.4 * _blink), 1.5)


func _draw_company() -> void:
	var c: Dictionary = state.company
	var at := to_px(Vision.company_pos(state))
	var moving := _walking("player",at)
	if moving:
		at = _between("player",at)
	var prev := at
	for i in c.path.size():
		var q := to_px(Vector2(c.path[i][0], c.path[i][1]))
		draw_dashed_line(prev, q, Color(GOLD, 0.55), 1.5, 5.0)
		prev = q
	draw_arc(at, Vision.company_sight(state, ctx) * CELL, 0, TAU, 48, Color(GOLD, 0.12), 1.0)
	var a := 0.63 if c.stance=="ambush" else 1.0
	draw_arc(at,22,0,TAU,48,Color("ebcc73a6"),1.5)
	_actor(2,at+Vector2(-16,4),0.72,a,moving)
	_actor(1,at+Vector2(16,6),0.69,a,moving)
	_actor(0,at+Vector2(0,13),0.96,a,moving)
	draw_line(at+Vector2(-4,-10),at+Vector2(-4,-36),Color("543728"),2)
	draw_colored_polygon(PackedVector2Array([at+Vector2(-3,-36),at+Vector2(13,-32+sin(_time*5)),at+Vector2(-3,-27)]),Color(GOLD,a))
	if c.stance=="rest":
		draw_texture_rect(VauArt.tex("fire"),Rect2(at+Vector2(17,1),Vector2(15,15)),false)


# Ease only between adjacent observations. Never extrapolate, read hidden
# coordinates, or interpolate across a long jump on load / reacquisition.
func _between(id: String,p: Vector2) -> Vector2:
	var weight := clampf((_time-float(_motion.get(id,-1)))/0.12,0,1)
	return Vector2(_from.get(id,p)).lerp(p,weight)


func _walking(id: String, p: Vector2) -> bool:
	if _last.has(id) and _last[id]!=p:
		var prev := _between(id,_last[id])
		_from[id] = prev if p.distance_to(prev)<CELL*1.35 else p
		_motion[id]=_time
	_last[id]=p
	return _time-float(_motion.get(id,-1))<0.18


func _actor(role: int,p: Vector2,s: float,a: float,moving: bool) -> void:
	var frame := (int(_time*10)+role)%8 if moving else VauArt.FRAME_IDLE
	var src := Rect2(Vector2(frame*72,role*4*56),Vector2(72,56))
	var dst := Rect2((p-Vector2(36,53)*s).round(),(Vector2(72,56)*s).round())
	draw_texture_rect(VauArt.tex("shadow"),Rect2(p-Vector2(13,5),Vector2(26,10)),false,Color(1,1,1,a))
	draw_texture_rect_region(VauArt.sheet(32),dst,src,Color(1,1,1,a))
