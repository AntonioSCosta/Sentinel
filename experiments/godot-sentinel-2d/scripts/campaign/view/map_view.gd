class_name MapView
extends Node2D
## Atlas of the Montes Hermínios (Astra's regional art). View-only layer over the simulation. The terrain is painted
## once per world into CHUNK-sized SubViewports (off-screen chunks are not drawn); the landmarks of known places are a
## separate light layer redrawn only when a place is discovered or a village burns; everything on top (sites, Romans
## at their last report, traces, cues, the company) is drawn each frame from the state.
const Motion = preload("res://scripts/hybrid/warrior_motion.gd")
const March = preload("res://scripts/campaign/view/march_presentation.gd")
const CIVIL := 100     ## _actor: a row of VauArt.CIVIL_ROW from here on, one of VauArt.ROLE_ROW below
const TRAVELLERS = preload("res://assets/region/travellers.png")
var _weary := false
var feedback: Node2D
const Relief = preload("regional_landscape.gd")
const LIGHT = preload("regional_light.gdshader")
signal clicked(world_km: Vector2, button: int)

const CELL := 28.0
var cell_px := CELL
const R2H_GROUND := "res://assets/region/r2h_ground.jpg"
const CHUNK := Vector2i(40, 26)   ## cells per terrain chunk (1120x728 px): the V2 valley's size
const POSTURE := {
	"colabora": Color("8c3b30"), "receosa": Color("a2703a"), "neutra": Color("a89f86"), "amiga": Color("7fa35a"),
	"comprometida": Color("d6b85a"),
}
const ROMAN := Color("c8463a")
const GOLD := Color("e3c167")
const DIM_INK := Color("9a917a")

var state: Dictionary
var ctx: SimContext
var strings: Strings
var selected := ""
var quarry := {}           ## R6A.1: the column being looked at: {at, road, spots}, all of it guesswork (Waylay)
var _font: Font
var _blink := 0.0


var atlas := false
var names_visible := true
var preview := 0
var _time := 0.0
var _night := 0.0
var _relief := Relief.new()   # the "sites" layer: landmarks of known places
var _chunks: Array[SubViewport] = []
var _region: Region = null
var _extent := Vector2.ZERO
var _grade := ShaderMaterial.new()
var _fog: ImageTexture
var _explored := ""
var _march := {}
var step_seconds := 0.12   ## real seconds between two simulation ticks at the current speed (GameRoot sets it)


func _ready() -> void:
	_font = ThemeDB.fallback_font
	atlas = "--atlas" in OS.get_cmdline_user_args()
	_grade.shader = LIGHT
	_relief.cell_px = cell_px
	_relief.layer = "sites"
	_relief.material = _grade
	_relief.z_index = -1
	add_child(_relief)
	if cell_px > CELL:
		feedback = preload("valley_feedback.gd").new()
		add_child(feedback)


## Paints the terrain of a world into chunks, once. Each chunk is a SubViewport rendered a single time and shown by a
## Sprite2D whose offset places it in regional pixels (the light shader reads that position as the world position).
func _build_chunks(r: Region) -> void:
	for v in _chunks:
		v.queue_free()
	for c in get_children():
		if c is Sprite2D and c.has_meta("chunk"):
			c.queue_free()
	_chunks.clear()
	_region = r
	_extent = Vector2(r.width, r.height) * cell_px
	_grade.set_shader_parameter("extent", _extent)
	if r.width == 280 and r.height == 256 and ResourceLoader.exists(R2H_GROUND) and "--ground" in OS.get_cmdline_user_args():
		# R2-H: one painted ground drawn from the same elevation and layout as region.json (tools/build_region_r2h.py)
		var ground := Sprite2D.new()
		ground.texture = load(R2H_GROUND)
		ground.centered = false
		ground.scale = _extent / ground.texture.get_size()
		ground.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		ground.material = _grade
		ground.z_index = -2
		ground.set_meta("chunk", true)
		add_child(ground)
		return
	for cy in ceili(float(r.height) / CHUNK.y):
		for cx in ceili(float(r.width) / CHUNK.x):
			var cells := Rect2i(Vector2i(cx, cy) * CHUNK, CHUNK)
			cells.size = cells.size.min(Vector2i(r.width, r.height) - cells.position)
			var rect := Rect2(Vector2(cells.position) * cell_px, Vector2(cells.size) * cell_px)
			var view := SubViewport.new()
			view.disable_3d = true
			view.size = Vector2i(rect.size)
			view.render_target_update_mode = SubViewport.UPDATE_ONCE
			var paint := Relief.new()
			paint.cell_px = cell_px
			paint.region = r
			paint.bounds = rect
			paint.position = -rect.position
			view.add_child(paint)
			add_child(view)
			_chunks.append(view)
			var sprite := Sprite2D.new()
			sprite.texture = view.get_texture()
			sprite.centered = false
			sprite.offset = rect.position
			sprite.material = _grade
			sprite.z_index = -2
			sprite.set_meta("chunk", true)
			add_child(sprite)


func _process(delta: float) -> void:
	if not is_visible_in_tree() or state.is_empty():
		return
	_time += delta
	_blink = fmod(_time, 1.0)
	var damage := {}
	for s in state.settlements:
		if s.situation in ["burnt", "punished"]:
			damage[s.id]=true
	var known := {}
	for id in ctx.region.sites:
		if Exploration.knows(state, id):
			known[id] = true
	if _region != ctx.region:
		reset_march()
		_build_chunks(ctx.region)
	if _relief.region != ctx.region or _relief.damage != damage or _relief.known != known:
		_relief.region = ctx.region
		_relief.damage = damage
		_relief.known = known
		_relief.stream = _relief.shared().stream
		_relief.queue_redraw()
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
	_grade.set_shader_parameter("sight",Vision.company_sight(state,ctx)*cell_px)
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
			KEY_B: names_visible = not names_visible
			_: return
		get_viewport().set_input_as_handled()
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		var km := to_local(event.position) / cell_px
		if km.x >= 0 and km.y >= 0 and km.x < ctx.region.width and km.y < ctx.region.height:
			clicked.emit(km, event.button_index)
			get_viewport().set_input_as_handled()


func to_px(km: Vector2) -> Vector2:
	return km * cell_px


func _draw() -> void:
	if state.is_empty() or not _relief.region:
		return
	_draw_water()
	_draw_paths()
	_draw_routes()
	if cell_px == CELL or scale.x >= 0.9:
		_draw_traces()
		if not feedback:
			_draw_marks()
		_draw_cues()
	_draw_game()
	_draw_sites()
	if War.on(state):
		_draw_war()
	_draw_warbands()
	if not quarry.is_empty():
		_draw_quarry()
	_draw_parties()
	_draw_company()
	if state.weather.id=="rain":
		for i in 235:
			var p := Vector2(fposmod(i*373-_time*74,_extent.x),fposmod(i*71+_time*285,_extent.y))
			draw_line(p,p+Vector2(-2,8),Color(0.8,0.87,1,0.26))
	draw_rect(Rect2(Vector2.ZERO, _extent), Color("897249"), false, 2.0)


func _draw_water() -> void:
	var n := _relief.stream.size()
	if n == 0:
		return
	for i in mini(140, n / 4):
		var u := fmod(i*97+_time*(3.4 if feedback else 9.0), n)
		var k := int(u)
		var p := _relief.stream[k].lerp(_relief.stream[mini(n-1,k+1)], u-k)+Vector2(sin(i*72.4)*7,cos(i*31.1)*5)
		if ctx.region.kind_at(Region.cell_of(p/cell_px))=="river":
			if feedback:
				var flow := (_relief.stream[mini(n-1,k+1)] - _relief.stream[k]).normalized()
				draw_line(p, p+flow*(5+i%6), Color(0.65,0.96,0.89,0.22+0.12*sin(_time*2+i)), 1.6, true)
			draw_line(p,p+Vector2(2+i%4,0),Color(0.78,1,1,(0.18+0.15*sin(_time*2+i))*(1.0-_night*0.75)))


## Persistent marks of closed encounters: a cairn where warriors fell, a crossed mark for other fights.
func _draw_marks() -> void:
	var fell := {}
	for f in state.company.fallen:
		fell[f.encounter] = int(fell.get(f.encounter, 0)) + 1
	for id in state.encounter.receipts:
		var rc: Dictionary = state.encounter.receipts[id]
		if not rc.has("at") or rc.outcome in ["withdrawn", "settled"]:
			continue
		var p := to_px(Vector2(rc.at[0], rc.at[1]))
		if fell.has(id):
			for i in mini(int(fell[id]), 4):
				draw_circle(p + Vector2(0, 4 - i * 4), 4.0 - i * 0.6, Color("9d978a"))
		else:
			draw_line(p + Vector2(-5, -5), p + Vector2(5, 5), Color("7a2a22"), 2.0)
			draw_line(p + Vector2(-5, 5), p + Vector2(5, -5), Color("7a2a22"), 2.0)


func _tag(p: Vector2, label: String, tint: Color, dot := Color.TRANSPARENT) -> void:
	var font_size := 17 if cell_px > CELL and scale.x < 0.9 else 13
	var w := ceilf(_font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x)
	var pad := 12 if dot.a else 0
	var x := clampf(roundf(p.x-w*0.5+pad*0.5),6+pad,_extent.x-w-6)
	var y := clampf(roundf(p.y),15,_extent.y-6)
	draw_rect(Rect2(x-5-pad,y-font_size-1,w+10+pad,font_size+5),Color(0.06,0.055,0.044,0.8*tint.a))
	if pad:
		draw_circle(Vector2(x-6,y-5),4,dot)
	draw_string(_font,Vector2(x,y),label,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,tint)


var _hearts := {}     # where each ground's sign stands: the land does not change

## R6A: what the company has read of the game, one small animal to a ground, fainter the longer ago it was read.
func _draw_game() -> void:
	if not Hunting.on(ctx):
		return
	for key in state.intel.get("game", {}):
		var row: Dictionary = state.intel.game[key]
		for kind in ["boar", "deer", "hare"]:
			if row.get(kind, "none") == "plenty" or kind == "deer" and row.get(kind, "none") == "some":
				var g := Hunting._ground(key)
				if not _hearts.has(key + kind):
					_hearts[key + kind] = Hunting.heart(ctx, g, kind)
				var heart: Vector2 = _hearts[key + kind]
				if heart == Vector2.INF:
					break
				var p := to_px(heart) + Vector2(cell_px * 0.28, -cell_px * 0.28)
				var age := (float(state.hours) - float(row.h)) / 24.0
				var a := clampf(0.95 - age * 0.05, 0.45, 0.95)
				draw_texture(GameArt.token(kind), (p - Vector2(18, 18)).round(), Color(1, 1, 1, a))
				break


func _draw_sites() -> void:
	for id in ctx.region.sites:
		var site: Dictionary = ctx.region.sites[id]
		var p := _relief.site_center(id)
		var dot := Color.TRANSPARENT
		var status := Exploration.status(state, id)
		if status == "unknown":
			continue   # nobody has told the band of it yet
		if status == "rumoured":   # heard of, never seen: a question mark where people say it is, no state
			draw_circle(p, 10.0, Color(0.06, 0.055, 0.044, 0.7))
			draw_string(_font, p + Vector2(-4, 6), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(GOLD, 0.85))
			if names_visible or id == selected:
				_tag(p + Vector2(0, 30), strings.name_of(ctx, id), Color(1, 0.94, 0.8, 0.6) if id != selected else GOLD)
			continue
		var light := p+Vector2(0,10)
		if site.kind=="refuge":
			light += Vector2(-4 if id=="lapa" else 4,3)
		if _night > 0 and site.kind in ["castro","village","fort","depot"] and not _relief.damage.has(id):
			var f := 0.8+0.15*sin(_time*5+p.x)
			draw_texture_rect(VauArt.tex("light"),Rect2(light-Vector2(16,16),Vector2(32,32)),false,Color(1,1,1,.62*f*_night))
			draw_circle(light,1.7,Color(1,0.74,0.25,_night))
		match site.kind:
			"village", "castro":
				var s := Settlements.by_id(state,id)
				dot = POSTURE.get(s.posture, Color.WHITE)
				_draw_settlement(s,p)
			"fort":
				_draw_fort(id,p)
		if _searched(id):
			# the band has taken what was there: a small tick by the place, never a ring a figure could stand in (P4)
			draw_polyline(PackedVector2Array([p+Vector2(14,-16), p+Vector2(17,-12), p+Vector2(23,-21)]), Color(DIM_INK, 0.85), 1.5)
		if names_visible or id==selected:
			_tag(p+Vector2(0,-38 if cell_px > CELL else (40 if site.kind in ["castro","fort"] else 33)),strings.name_of(ctx,id),GOLD if id==selected else Color("fff0cb"),dot)


## R2: what the campaign has changed on the ground: our pennant over sworn places, Rome's over those that submitted,
## stakes in the ford Vau closed, covered grain pits, Penedo's men on the march and where Vetilius is going.
func _draw_war() -> void:
	var w: Dictionary = state.war
	for id in War.IDS:
		var p := _relief.site_center(id)
		if w.pacts.has(id) or w.submitted.has(id):
			var ours: bool = w.pacts.has(id)
			var pole := p + Vector2(27, 12)
			draw_line(pole, pole + Vector2(0, -44), Color("2c1f16"), 3.0)
			draw_colored_polygon(PackedVector2Array([pole + Vector2(1, -44), pole + Vector2(22, -39 + sin(_time * 4.0 + p.x) * 2.0), pole + Vector2(1, -30)])
				if ours else PackedVector2Array([pole + Vector2(-9, -42), pole + Vector2(10, -42), pole + Vector2(10, -20), pole + Vector2(-9, -20)]),
				GOLD if ours else ROMAN)
		if w.hidden.has(id):
			for i in 3:
				var pit := p + Vector2(-34 + i * 11, 25 + (i % 2) * 5)
				draw_circle(pit, 5.0, Color("3a2c1c"))
				draw_line(pit + Vector2(-4, -2), pit + Vector2(4, 1), Color("a58a52"), 2.0)
	if w.pacts.has("vau"):
		for y in ctx.region.height:
			for x in ctx.region.width:
				if ctx.region.kind_at(Vector2i(x, y)) == "ford":
					for i in 7:
						var foot := to_px(Vector2(x + 0.5, y + 0.16 + i * 0.11)) + Vector2(sin(i * 9.0) * 5.0, 0)
						draw_line(foot, foot + Vector2(5, -15), Color("2c1f16"), 4.0)
						draw_line(foot, foot + Vector2(5, -15), Color("a5794a"), 2.0)
	if w.came and w.target != "":
		var v: Dictionary = state.intel.known.get("praetor", {})
		if not v.is_empty() and float(state.hours) - float(v.h) < 24.0:
			draw_dashed_line(to_px(Vector2(v.pos[0], v.pos[1])), _relief.site_center(w.target), Color(ROMAN, 0.75), 2.5, 9.0)


## R9-A: allied warbands that are not at home: their men, how many can fight, and whose they are.
func _draw_warbands() -> void:
	for b in Warbands.all(state):
		if b.task == "" and b.path.is_empty():
			continue
		var step := _march_sample(b.id, to_px(Warbands.at(b)), true)
		for q in [[2, Vector2(-11, 4)], [1, Vector2(11, 5)], [2, Vector2(0, 11)]]:
			_actor(q[0], step.pos + q[1], 0.6, 1.0, step.moving, false, step.left, step.phase)
		_tag(step.pos + Vector2(0, 34), "%s %d" % [strings.name_of(ctx, b.home), Warbands.fit(b)], Color("d9e8b8"))     # below them: a village has its name above


func _draw_settlement(s: Dictionary,p: Vector2) -> void:
	if s.situation=="burnt":
		for i in 4:
			var t := fmod(_time*0.55+i*0.25,1.0)
			draw_circle(p+Vector2(8*t,-12-25*t),2+4*t,Color(0.32,0.3,0.28,1-t))
	if s.raid != null:
		var pennant := p + Vector2(-24, -6)
		draw_line(pennant,pennant+Vector2(0,-22),Color("3c2820"),2)
		draw_colored_polygon(PackedVector2Array([pennant+Vector2(0,-22),pennant+Vector2(13,-18+_blink),pennant+Vector2(0,-14)]),ROMAN)
	if int(s.volunteers)>0:
		draw_circle(p+Vector2(22,-18),5.0,Color("403026"))
		draw_circle(p+Vector2(22,-18),3.5,GOLD)
	_draw_our_men(s, p + Vector2(-36, 8))


## R5D: our men in the village: a shield and how many stand guard, a cross and how many are mending (green when, by the last
## the company heard, somebody there can march again).
func _draw_our_men(s: Dictionary, at: Vector2) -> void:
	var men := Garrison.men_at(state, s.id)
	if men.is_empty():
		return
	var on := men.filter(Garrison.is_guard).size()
	var hurt := men.size() - on
	var ready := men.any(func(w): return not Garrison.is_guard(w) and Company.is_fit(ctx, w.get("word", w)))
	var wide := (34.0 if on > 0 else 0.0) + (34.0 if hurt > 0 else 0.0)
	draw_rect(Rect2(at - Vector2(wide, 11), Vector2(wide, 21)), Color(0.06, 0.055, 0.044, 0.85))
	var x := at.x - wide + 10.0
	if on > 0:
		var tint := ROMAN if s.raid != null else GOLD
		draw_colored_polygon(PackedVector2Array([Vector2(x - 5, at.y - 6), Vector2(x + 5, at.y - 6), Vector2(x + 5, at.y + 1), Vector2(x, at.y + 7), Vector2(x - 5, at.y + 1)]), tint)
		draw_string(_font, Vector2(x + 9, at.y + 5), str(on), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, tint)
		x += 34.0
	if hurt > 0:
		var tint := Color("a7cf86") if ready else Color("e8dcc0")
		draw_rect(Rect2(x - 2, at.y - 6, 4, 12), tint)
		draw_rect(Rect2(x - 6, at.y - 2, 12, 4), tint)
		draw_string(_font, Vector2(x + 9, at.y + 5), str(hurt), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, tint)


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
		if k.kind == "praetor" and k.goal == "camp":
			var icon := RomanCampArt.tex("command")
			draw_texture_rect(icon, Rect2(at - Vector2(24, 34), Vector2(48, 38)), false, Color(1,1,1,a))
			var camp_read := Hud.supply_text(strings, k) if strings != null else ""
			_tag(at + Vector2(32,-19), tr("Camp") + " · " + str(k.men) + ("" if fresh else " ?") + ("" if camp_read == "" else " · " + camp_read), Color(1,0.85,0.8,a))
			continue
		var motion := _march_sample(id, at, fresh)
		at = motion.pos
		var moving: bool = motion.moving
		var left: bool = motion.left
		var phase: float = motion.phase
		var direction := -1.0 if left else 1.0
		if moving and feedback and k.how == "seen":
			_dust(at, motion.back)
		if k.kind=="convoy":
			_actor(8,at+Vector2(-12*direction,6),0.63,a,moving,false,left,phase)
			_actor(7,at+Vector2(7*direction,6),0.59,a,moving,false,left,phase)
			_actor(4,at+Vector2(-7*direction,12),0.48,a,moving,false,left,phase)
			if k.get("loaded", false):
				draw_texture_rect(VauArt.tex("basket"),Rect2(at+Vector2(-12*direction-6,-16),Vector2(12,12)),false,Color(1,1,1,a))
		elif k.kind == "bandit":     # R6A: men of this land, in what they have
			var worn := Color(0.86, 0.70, 0.52, a)
			_actor(2,at+Vector2(-9*direction,0),0.56,a,moving,false,left,phase,worn)
			_actor(1,at+Vector2(5*direction,7),0.57,a,moving,false,left,phase,worn)
			_actor(3,at+Vector2(13*direction,-2),0.54,a,moving,false,left,phase,worn)
		elif k.kind == "merchant":     # R6B: an ox with baskets, the merchant with his staff, a porter with a sack. Nobody armed
			_actor(7,at+Vector2(-9*direction,0),0.59,a,moving,false,left,phase)
			for x in [-15, -4]:
				draw_texture_rect(VauArt.tex("basket"),Rect2(at+Vector2(x*direction-5,-17),Vector2(11,11)),false,Color(1,1,1,a))
			_actor(CIVIL + VauArt.CIVIL_ROW.anciao,at+Vector2(13*direction,5),0.62,a,moving,false,left,phase)
			_actor(CIVIL + VauArt.CIVIL_ROW.carregador,at+Vector2(-3*direction,11),0.60,a,moving,false,left,phase)
		elif k.kind == "travellers":
			for i in 3:
				var src := Rect2((2*(i%2)+((int(_time*4)+i)%2 if moving else 0))*14,0,14,22)
				var size := Vector2(10,16) if i == 1 else Vector2(13,20)
				draw_texture_rect_region(TRAVELLERS,Rect2((at+Vector2(-16+i*13, i*3)-size*.5).round(),size),src,Color(1,1,1,a))
		elif k.kind == "patrol":
			_actor(5,at+Vector2(-7*direction,1),0.58,a,moving,false,left,phase)
			_actor(4,at+Vector2(7*direction,8),0.59,a,moving,false,left,phase)
		else:
			_actor(4,at+Vector2(-15*direction,3),0.52,a,moving,false,left,phase)
			_actor(9,at+Vector2(-4*direction,0),0.68,a,false,false,left,phase)
			_actor(4,at+Vector2(9*direction,6),0.57,a,moving,false,left,phase)
			_actor(6 if k.kind=="praetor" else 4,at+Vector2(-6*direction,10),0.67,a,moving,false,left,phase)
		if k.get("loaded", false) and k.has("dir"):     # which way the carts were going
			var way := Vector2(k.dir[0], k.dir[1])
			var tip := at + way * 40.0
			draw_colored_polygon(PackedVector2Array([tip + way * 10, tip + way.orthogonal() * 7, tip - way.orthogonal() * 7]), Color(1, 0.85, 0.8, a))
		# a party on our trail: its count blinks red (P4: no ring around the figures)
		var hunting: bool = k.goal in ["investigate", "pursue", "hunt"] and age < 0.01
		var read := Hud.supply_text(strings, k) if strings != null and k.kind == "praetor" else ""
		_tag(at+Vector2(22,-18),str(k.men)+("" if fresh else " ?")+("" if read == "" else " · " + read),Color(ROMAN, 0.6 + 0.4 * _blink) if hunting else Color(1,0.85,0.8,a))


## The road it will probably take, and the places to wait for it, numbered as in its panel.
func _draw_quarry() -> void:
	var prev := to_px(Vector2(quarry.at[0], quarry.at[1]))
	for i in quarry.road.size():
		var q := to_px(Vector2(quarry.road[i][0], quarry.road[i][1]))
		draw_line(prev, q, Color("181712", 0.7), 9.0, true)
		draw_dashed_line(prev, q, Color(ROMAN.lightened(0.45), 1.0 - 0.6 * i / quarry.road.size()), 5.0, 16.0)
		if i % 3 == 2:
			var way := (q - prev).normalized()
			draw_colored_polygon(PackedVector2Array([q + way * 11, q - way * 7 + way.orthogonal() * 9, q - way * 7 - way.orthogonal() * 9]), Color(ROMAN.lightened(0.45), 1.0 - 0.6 * i / quarry.road.size()))
		prev = q
	for i in quarry.spots.size():
		var at := to_px(quarry.spots[i].at)
		draw_circle(at, 21.0, Color("181712"))
		draw_arc(at, 21.0, 0, TAU, 40, GOLD, 3.0, true)
		draw_string(_font, at + Vector2(-20, 9), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 40, 25, GOLD)


func _draw_company() -> void:
	var c: Dictionary = state.company
	var at := to_px(Vision.company_pos(state))
	var motion := _march_sample("player", at, true)
	at = motion.pos
	var moving: bool = motion.moving
	var left: bool = motion.left
	var phase: float = motion.phase
	if feedback:
		_weary = int(c.fatigue) >= 70 or Interactions._wounded(state, ctx) > 0
		if moving:
			_dust(at, motion.back)
	var prev := at
	for i in c.path.size():
		var q := to_px(Vector2(c.path[i][0], c.path[i][1]))
		draw_dashed_line(prev, q, Color(GOLD, 0.55), 1.5, 5.0)
		prev = q
	if cell_px > CELL:
		# A dark backing for the existing gold pennant, including under dense tree cover.
		draw_texture_rect(_relief._tex("shadow"), Rect2(at-Vector2(42,32), Vector2(84,58)), false)
		draw_arc(at + Vector2(0, 2), 28, 0.3, PI-0.3, 24, Color("201909"), 5.0, true)
		draw_arc(at + Vector2(0, 2), 28, 0.3, PI-0.3, 24, GOLD, 2.0, true)
	var a := 0.51 if c.stance=="ambush" else 1.0
	_actor(2,at+Vector2(-23,9) if _weary else at+Vector2(-16,4),0.72,a,moving,_weary,left,phase)
	_actor(1,at+Vector2(16,6),0.69,a,moving,false,left,phase)
	_actor(0,at+Vector2(0,13),0.96,a,moving,_weary,left,phase)
	draw_line(at+Vector2(-4,-10),at+Vector2(-4,-36),Color("543728"),2)
	draw_colored_polygon(PackedVector2Array([at+Vector2(-3,-36),at+Vector2(13,-32+sin(_time*5)),at+Vector2(-3,-27)]),Color(GOLD,a))
	if c.stance=="rest" or Company.camped(state, ctx):
		draw_texture_rect(VauArt.tex("fire"),Rect2(at+Vector2(17,1),Vector2(15,15)),false)


func reset_march() -> void:
	_march.clear()


func _between(id: String, p: Vector2) -> Vector2:
	if not _march.has(id):
		return p
	return _march[id].position_at(p, _time, cell_px * 1.35)


# Track direction and gait from the actual displayed displacement, even at slow speeds.
func _march_sample(id: String, p: Vector2, fresh: bool) -> Dictionary:
	if not _march.has(id):
		_march[id] = March.new()
	return _march[id].sample(p, _time, step_seconds, cell_px * 1.35, fresh)


func _actor(role: int,p: Vector2,s: float,a: float,moving: bool,weary := false,left := false,phase := 0.0,tint := Color.TRANSPARENT) -> void:
	var frame := (int(phase)+role)%8 if moving else VauArt.FRAME_IDLE
	var src := Rect2(Vector2(frame*72,role*4*56),Vector2(72,56))
	var dst := Rect2((-Vector2(36,53)*s).round(),(Vector2(72,56)*s).round())
	var sheet := VauArt.sheet(32)
	if role in [0,2,4]:
		var id := "viriato" if role == 0 else ("lanceiro" if role == 2 else "legionario")
		var clip := "walk" if moving else "ready"
		var col := (int(phase) + role) % 8 if moving else (2 if weary else int(_time / .35 + role) % 4)
		src.position = Vector2(col * 72, Motion.TABLE.clips[clip].row * 56)
		sheet = Motion.SHEETS[id]
	if role >= CIVIL:
		src.position.y = (role - CIVIL) * 4 * 56
		sheet = VauArt.tex("civil32")
	# The art faces right by default. Mirror around the feet, not the map origin.
	draw_set_transform(p.round(), 0.0, Vector2(-1.0 if left else 1.0, 1.0))
	draw_texture_rect_region(sheet,dst,src,Color(.84,.80,.74,a) if weary else (tint if tint.a > 0.0 else Color(1,1,1,a)))
	draw_set_transform(Vector2.ZERO)


## Hidden ways the band has found: a dotted track over the mountain or river cells they cross.
func _draw_paths() -> void:
	for c in ctx.region.hidden:
		var h: Dictionary = ctx.region.hidden[c]
		if not state.intel.paths.has(h.id):
			continue
		var ctr := (Vector2(c) + Vector2(0.5, 0.5)) * cell_px
		for o in [-8.0, 0.0, 8.0]:
			draw_circle(ctr + Vector2(o, o * 0.4), 2.2, Color("d9c38a"))


## Patrol rounds the band knows of (from rumours or a camp's ashes): a faint red dashed loop.
func _draw_routes() -> void:
	for pid in state.intel.routes:
		var p := Rome.party(state, pid)
		if p.is_empty() or not ctx.region.routes.has(p.get("route", "")):
			continue
		var pts: Array = ctx.region.routes[p.route]
		for i in pts.size():
			var a := (Vector2(pts[i][0], pts[i][1]) + Vector2(0.5, 0.5)) * cell_px
			var b := (Vector2(pts[(i + 1) % pts.size()][0], pts[(i + 1) % pts.size()][1]) + Vector2(0.5, 0.5)) * cell_px
			draw_dashed_line(a, b, Color(ROMAN, 0.35), 1.5, 7.0)


## Traces the band has read, fading as they age: ruts, a camp's ashes, deserters' footprints, burnt thatch.
func _draw_traces() -> void:
	var keep := float(ctx.rules.traces.days) * 24.0
	for t in state.traces:
		if not t.read:
			continue
		var p := to_px(Vector2(t.pos[0], t.pos[1]))
		var a := clampf(1.0 - (float(state.hours) - float(t.h)) / keep, 0.2, 0.9)
		match t.kind:
			"ruts":
				draw_line(p + Vector2(-7, -3), p + Vector2(7, -1), Color(Color("8a6a3a"), a), 2.0)
				draw_line(p + Vector2(-7, 3), p + Vector2(7, 5), Color(Color("8a6a3a"), a), 2.0)
			"campfire":
				draw_circle(p, 3.5, Color(Color("4a4440"), a))
				draw_circle(p, 1.6, Color(Color("d0662d"), a))
			"deserters":
				for i in 3:
					draw_circle(p + Vector2(-6 + i * 6, (i % 2) * 4 - 2), 1.6, Color(Color("c9bfa6"), a))
			"raid":
				for i in 3:
					draw_circle(p + Vector2(-4 + i * 4, -i * 3), 2.5 + i * 0.6, Color(0.45, 0.45, 0.45, a * 0.6))


func _searched(id: String) -> bool:
	return not Locations.spec(ctx, id).is_empty() and Locations.left(state, ctx, id).is_empty()


## What the land shows (Atmosphere cues), provisional marks: drifting smoke, black roofs, pale fields, a file of people,
## torches combing the hills, dark ground where men fell, an empty road, a column bowed with weariness, a hidden fire.
func _draw_cues() -> void:
	_weary = false
	for c in Atmosphere.cues(state, ctx):
		var p := to_px(Vector2(c.pos[0], c.pos[1]))
		var a := clampf(float(c.intensity), 0.2, 1.0)
		if ctx.region.sites.has(c.ref) and not _relief.known.has(c.ref):
			continue
		match str(c.kind):
			"smoke":
				for i in 4:
					var rise := fmod(_blink * 14.0 + i * 6.0, 24.0)
					draw_circle(p + Vector2(sin(i * 1.7) * 4.0 + rise * 0.3, -14.0 - rise), 3.5 + rise * 0.2, Color(0.55, 0.53, 0.5, maxf(0.35, a) * (0.85 - rise / 40.0)))
			"burned":
				continue # Site art already includes the broken roof and charred posts.
			"abandoned_fields":
				for i in 3:
					draw_line(p + Vector2(-9, -4 + i * 4), p + Vector2(9, -6 + i * 4), Color(Color("b5a66a"), 0.75 * a), 1.5)
			"refugees":
				for i in 3:
					var src := Rect2((2*(i%2)+(int(_time*4)+i)%2)*14,0,14,22)
					var size := Vector2(10,16) if i == 1 else Vector2(13,20)
					var at := p + Vector2(-16+i*13, i*3) - size * .5
					draw_texture_rect_region(TRAVELLERS,Rect2(at.round(),size),src)
			"search_patrol":
				continue # Latest reported goal already colours the party count.
			"battle_trace":
				draw_texture_rect(VauArt.tex("rock"),Rect2(p+Vector2(-12,1),Vector2(15,9)),false,Color(.69,.53,.42,a))
			"missing_travellers":
				draw_dashed_line(p + Vector2(-12, 0), p + Vector2(12, 0), Color(DIM_INK, 0.5 * a), 1.0, 3.0)
			"exhausted_company":
				_weary = true
			"guerrilla_camp":
				draw_texture_rect(VauArt.tex("fire"),Rect2(p+Vector2(10,-2),Vector2(10,10)),false)


func _dust(p: Vector2, back: Vector2) -> void:
	if state.weather.id == "rain" or back.is_zero_approx():
		return
	if ctx.region.kind_at(Region.cell_of(p / cell_px)) != "road":
		return
	for i in 9:
		var age := fmod(_time * 1.7 + i / 9.0, 1)
		var trail := p + back * (8 + 34*age) + Vector2(0, sin(i*24.0)*6 - age*6)
		draw_circle(trail, 2+age*5, Color(0.95, 0.78, 0.49, 0.36*(1-age)*(1-_night*0.85)))

