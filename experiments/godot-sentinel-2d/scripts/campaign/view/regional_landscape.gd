extends Node2D
## Static regional relief. Drawn once per map / change of settlement damage.
## All positions are in regional pixels. Random offsets are local to the painter.
const CELL := 28.0
const WATER := ["river", "bridge", "ford"]
const WAY := ["road", "track", "bridge", "ford"]
const LANDMARKS := {
	"ribeira":"farm", "vau":"farm", "souto":"farm", "penedo":"castro",
	"fort_alta":"camp", "fort_aquae":"fort", "mata_escura":"shelter",
	"penhas":"cave", "lapa":"cave", "depot":"market"
}
const OFFSETS := {
	"ribeira":Vector2(12, 4), "vau":Vector2(-14, -5), "depot":Vector2(18, -6),
	"souto":Vector2(4, -4), "penedo":Vector2(0, -6), "fort_aquae":Vector2(0, -7)
}
var region: Region
var damage := {}
var rng := RandomNumberGenerator.new()
var pieces := {}
var stream := PackedVector2Array() # one centre and visible half-width per scanline
var placements := []


func site_center(id: String) -> Vector2:
	return region.site_pos(id) * CELL + OFFSETS.get(id, Vector2.ZERO)


func _tex(key: String) -> Texture2D:
	if not pieces.has(key):
		var path := "res://assets/region/%s.png" % key
		pieces[key] = load(path) if ResourceLoader.exists(path) else VauArt.tex(key)
	return pieces[key]


func _stamp(key: String, p: Vector2, width: float, tint := Color.WHITE, flip := false) -> void:
	var t := _tex(key)
	var size := (t.get_size() * width / t.get_width()).round()
	var rect := Rect2((p - size * 0.5).round(), size)
	if flip:
		rect.size.x *= -1
	draw_texture_rect(t, rect, false, tint)


func _prop(key: String, p: Vector2, w: float, tint := Color.WHITE, flip := false) -> void:
	var h := w * _tex(key).get_height() / _tex(key).get_width()
	_stamp("shadow", p + Vector2(0.08*w, 0.31*h), w * 1.24, Color(1,1,1,0.8))
	_stamp(key, p, w, tint, flip)


func _jitter(r: float) -> Vector2:
	return Vector2(rng.randf_range(-r,r),rng.randf_range(-r,r))


func _draw() -> void:
	if not region:
		return
	rng.seed = 14703
	placements.clear()
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	var size := Vector2(region.width, region.height) * CELL
	draw_texture_rect(_tex("meadow"), Rect2(Vector2.ZERO, size), true)
	for y in region.height:
		for x in region.width:
			var c := Vector2i(x,y)
			var p := (Vector2(c)+Vector2(0.5,0.5))*CELL
			var kind := region.kind_at(c)
			if kind in ["mountain","forest","hills"]:
				_stamp("shadow", p, 78,Color(1,1,1,0.18 if kind == "hills" else 0.37))
			if kind not in WAY and kind not in WATER:
				_scatter(p,kind)
	placements.sort_custom(func(a,b): return a[1].y < b[1].y)
	for item in placements:
		_prop.callv(item)
	_foothills()
	_farmland()
	_river()
	_paths()
	_crossings()
	_settlements()


func _scatter(p: Vector2, kind: String) -> void:
	# Quiet patches separate denser groves. Small details follow shared outcrops.
	var patch := sin(p.x*0.036 + cos(p.y*0.065)) + cos(0.049*p.y + p.x*0.021)
	if rng.randf() < 0.37 + 0.24 * patch:
		var q := p + _jitter(8)
		for j in rng.randi_range(1,4):
			_stamp(["scrub","heather","rock","scrub"][rng.randi()%4],q+_jitter(8),rng.randf_range(5,15))
	var flip := rng.randf() < 0.4
	match kind:
		"mountain":
			if rng.randf() < 0.34:
				var tall := rng.randf() < 0.43
				placements.append(["peak" if tall else "ridge",p+_jitter(7)-Vector2(0,12),rng.randf_range(58,104),Color("bccae9").lerp(Color.WHITE,rng.randf()),flip])
		"hills":
			if rng.randf() < 0.34:
				placements.append(["hill" if rng.randf()<0.78 else "granite",p+_jitter(6),rng.randf_range(30,61),Color.WHITE,flip])
			elif rng.randf() < 0.65:
				placements.append(["pine",p+_jitter(8),rng.randf_range(18,29)])
		"forest":
			for j in rng.randi_range(2,4):
				var t: String = ["oak","holm","copper","oak","holm","oak","holm"][rng.randi()%7]
				if p.x > 790 or p.y > 580:
					t = ["pine","fir","oak","poplar"][rng.randi()%4]
				var q := p + _jitter(13)
				placements.append([t,q-Vector2(0,5),rng.randf_range(21,40),Color.WHITE.darkened(rng.randf()*0.22),rng.randf()<0.4])
		"plain":
			if rng.randf() < 0.11 + 0.11 * patch:
				var q := p + _jitter(8)
				for j in rng.randi_range(1,3):
					var t: String = ["oak","holm","pine","granite","copper"][rng.randi()%5]
					placements.append([t,q+_jitter(11),rng.randf_range(14,32),Color.WHITE,flip])


func _foothills() -> void:
	var local := RandomNumberGenerator.new()
	local.seed = 934
	for y in region.height:
		for x in region.width:
			var kind := region.kind_at(Vector2i(x,y))
			if kind not in ["mountain","hills"]:
				continue
			var p := Vector2(x+0.5,y+0.5)*CELL
			if kind == "mountain" and local.randf() < 0.52:
				_prop("granite",p+Vector2(3,8),local.randf_range(14,32),Color("cbccd5"))
			if local.randf() < 0.29:
				for i in local.randi_range(1,3):
					var d := Vector2(local.randf_range(-10,10),local.randf_range(-6,6))
					_stamp("heather" if i==0 else "fir",p+d,local.randf_range(10,21))


func _farmland() -> void:
	for id in region.sites:
		if region.sites[id].kind != "village":
			continue
		var p := site_center(id)
		for d in [Vector2(-48,-14),Vector2(-35,14),Vector2(41,-9),Vector2(18,23)]:
			var q: Vector2 = p+d
			if region.kind_at(Region.cell_of(q/CELL)) == "plain":
				_prop("vine" if d.y < 0 else "wheat",q,43,Color.WHITE,d.x>0)


func _river() -> void:
	stream.clear()
	var banks := PackedVector2Array()
	for y in region.height:
		var cols := []
		for x in region.width:
			if region.kind_at(Vector2i(x,y)) in WATER:
				cols.append(x)
		if cols.is_empty():
			return
		banks.append(Vector2((cols.front()+cols.back()+1.0)*CELL*0.5,13+6*(cols.size()-1)))
	for y in int(region.height*CELL):
		var row := clampf(y/CELL-0.5,0,banks.size()-1)
		var i := floori(row)
		var b := banks[i].lerp(banks[mini(i+1,banks.size()-1)],smoothstep(0,1,row-i))
		b.x += sin(y*0.067)*2.8+sin(y*0.165)*1.1
		b.y += 1.9*sin(y*0.111)+1.2*cos(y*0.29)
		stream.append(b)
		var span := roundf(b.y*2.66)
		draw_texture_rect_region(_tex("river"),Rect2(roundf(b.x-span/2),y,span,1),Rect2(0,(y*2)%256,144,2))
	for j in int(stream.size()/3):
		var y := rng.randi()%stream.size()
		var b := stream[y]
		var side := -1 if rng.randf()<0.5 else 1
		var p := Vector2(b.x+side*(b.y+rng.randf_range(-3,4)),y)
		var t: String = ["reed","rock","rock","scrub","granite","heather"][rng.randi()%6]
		_stamp(t,p,rng.randf_range(5,15))
		if j%8==0:
			_prop("poplar",p+Vector2(side*8,-7),rng.randf_range(12,21))


# Follow each edge of the actual four-connected road network exactly once.
func _paths() -> void:
	var graph := {}
	for y in region.height:
		for x in region.width:
			var c := Vector2i(x,y)
			if region.kind_at(c) not in WAY:
				continue
			graph[c] = []
			for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
				if region.kind_at(c+d) in WAY:
					graph[c].append(c+d)
	var used := {}
	for start in graph:
		if graph[start].size()==2:
			continue
		for other in graph[start]:
			var a: Vector2i = start
			var b: Vector2i = other
			var path := PackedVector2Array([(Vector2(a)+Vector2(0.5,0.5))*CELL])
			while not used.has([a,b]):
				used[[a,b]]=true
				used[[b,a]]=true
				path.append((Vector2(b)+Vector2(0.5,0.5))*CELL)
				if graph[b].size()!=2:
					break
				var next: Vector2i = graph[b][1] if graph[b][0]==a else graph[b][0]
				a=b
				b=next
			if path.size()>1:
				_ribbon(path,region.kind_at(other)=="track" or region.kind_at(start)=="track")


func _ribbon(path: PackedVector2Array, trail: bool) -> void:
	# Relax bends within the original cells, then round the spline.
	var anchors := path.duplicate()
	for j in 4:
		var old := path.duplicate()
		for i in range(1,path.size()-1):
			var avg := (old[i-1]+old[i+1])*0.5
			path[i] = anchors[i]+(old[i].lerp(avg,0.65)-anchors[i]).limit_length(11)
	for pass_index in 3:
		var smooth := PackedVector2Array([path[0]])
		for i in range(1,path.size()):
			smooth.append(path[i-1].lerp(path[i],0.26))
			smooth.append(path[i-1].lerp(path[i],0.74))
		smooth.append(path[-1])
		path=smooth
	for i in range(1,path.size()-1):
		var dir := (path[i+1]-path[i-1]).normalized()
		var wave := sin(i*0.17)*2.1 + sin(i*0.37)*0.95
		path[i] += dir.orthogonal()*wave
	var t := _tex("trail" if trail else "road")
	var dist := 0.0
	var left := Vector2.ZERO
	var right := Vector2.ZERO
	for i in path.size():
		var p := path[i]
		var v := (path[mini(path.size()-1,i+1)]-path[maxi(0,i-1)]).normalized()
		var n := v.orthogonal() * ((4.8 if trail else 9.0)+sin(0.08*dist)*1.02)
		if i%2==1 and region.kind_at(Region.cell_of(p/CELL)) not in WATER:
			var sign_x := -1 if rng.randf()<0.5 else 1
			var edge := p+n*sign_x*rng.randf_range(1.14,1.9)
			_stamp("scrub" if rng.randf()<0.62 else "rock",edge,rng.randf_range(3,7))
		if i>0:
			var u := dist/84.0
			dist += p.distance_to(path[i-1])
			var uv := PackedVector2Array([Vector2(u,0),Vector2(dist/84.0,0),Vector2(dist/84.0,1),Vector2(u,1)])
			draw_primitive(PackedVector2Array([left,p+n,p-n,right]),PackedColorArray([Color("ddc7a6") if trail else Color("f6e1bf")]),uv,t)
		left=p+n
		right=p-n


func _crossings() -> void:
	var bridges := PackedVector2Array()
	for y in region.height:
		for x in region.width:
			var kind := region.kind_at(Vector2i(x,y))
			var p := Vector2(x+0.5,y+0.5)*CELL
			if kind=="ford":
				_stamp("ford",p,45)
				for i in 7:
					var d := Vector2(i*5-15,sin(i*2.7)*3)
					_stamp("rock",p+d,6+i%3)
					draw_line(p+d+Vector2(-3,2),p+d+Vector2(2,2),Color("acd5bf"))
			elif kind=="bridge":
				bridges.append(p)
	if not bridges.is_empty():
		var center := Vector2.ZERO
		for b in bridges:
			center += b
		draw_set_transform(center/bridges.size(),-0.47)
		_prop("bridge",Vector2.ZERO,66)
		draw_set_transform(Vector2.ZERO)


func _settlements() -> void:
	for id in region.sites:
		var key: String = LANDMARKS[id]
		var p := site_center(id)
		var tint := Color("605459") if damage.has(id) else Color.WHITE
		if id == "souto":
			_prop("hut",p+Vector2(26,-4),33,tint)
		if id == "ribeira":
			_prop("market",p+Vector2(34,7),41,tint)
		_prop(key,p,_tex(key).get_width(),tint,id in ["souto","penhas"])
