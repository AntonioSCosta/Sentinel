extends Node2D
## Static regional relief. Drawn once per map / change of settlement damage.
## All positions are in regional pixels. Random offsets are local to the painter.
const CELL := 28.0
const WATER := ["river", "bridge", "ford"]
const WAY := ["road", "track", "bridge", "ford"]
const LANDMARKS := {
	"ribeira":"farm", "vau":"farm", "souto":"farm", "penedo":"castro",
	"fort_alta":"marching_camp", "fort_aquae":"garrison", "mata_escura":"shelter",
	"penhas":"high_refuge", "lapa":"grotto", "depot":"market",
	"oxthraca":"oxthraca", "anta":"dolmen", "cabeco":"sanctuary", "castra_hiberna":"marching_camp",
	"erisana":"hillfort", "mons_veneris":"high_refuge", "cova_loba":"grotto"
}
## Site-specific readings precede the general type. Unknown sites stay unpainted.
const BY_KIND := {"village": "farm", "castro": "castro", "fort": "camp", "depot": "market", "refuge": "shelter",
	"cave": "cave", "ruin": "castro", "sacred": "granite", "abandoned": "abandoned"}
const KIND_TINT := {"ruin": Color("d0cfc5"), "abandoned": Color("c9c5b9"), "sacred": Color("e4dfce")}
const OFFSETS := {
	"ribeira":Vector2(12, 4), "vau":Vector2(-14, -5), "depot":Vector2(18, -6),
	"souto":Vector2(4, -4), "penedo":Vector2(0, -6), "fort_aquae":Vector2(0, -7)
}
var region: Region
var damage := {}
var known := {}   # sites the band knows: only those get a landmark, so the painting never gives away a place
var rng := RandomNumberGenerator.new()
var pieces := {}
var stream := PackedVector2Array()   # points along the rivers' centre lines, for the moving glints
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
				if p.x > region.width*CELL*0.705 or p.y > region.height*CELL*0.8:   # pines south and east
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
		if region.sites[id].kind != "village" or not known.has(id):
			continue
		var p := site_center(id)
		for d in [Vector2(-48,-14),Vector2(-35,14),Vector2(41,-9),Vector2(18,23)]:
			var q: Vector2 = p+d
			if region.kind_at(Region.cell_of(q/CELL)) == "plain":
				_prop("vine" if d.y < 0 else "wheat",q,43,Color.WHITE,d.x>0)


## Water cells as a graph: orthogonal links, and diagonal ones only where the river steps corner to corner.
func _water_graph() -> Dictionary:
	var graph := {}
	for y in region.height:
		for x in region.width:
			var c := Vector2i(x,y)
			if region.kind_at(c) not in WATER:
				continue
			graph[c] = []
			for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN,Vector2i(1,1),Vector2i(-1,1),Vector2i(1,-1),Vector2i(-1,-1)]:
				var e: Vector2i = c+d
				if e.x < 0 or e.y < 0 or e.x >= region.width or e.y >= region.height or region.kind_at(e) not in WATER:
					continue   # off the map reads as river; a river leaving the map just ends there
				if d.x != 0 and d.y != 0 and (region.kind_at(c+Vector2i(d.x,0)) in WATER or region.kind_at(c+Vector2i(0,d.y)) in WATER):
					continue
				graph[c].append(c+d)
	return graph


# Every river (the valley's, the western one, the great river, the eastern one) as ribbons along the water network.
func _river() -> void:
	stream.clear()
	var graph := _water_graph()
	var used := {}
	for start in graph:
		if graph[start].size()==2:
			continue
		var lone := true
		for other in graph[start]:
			lone = false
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
				_water(path)
		if lone or graph[start].size() != 1:
			_pool((Vector2(start)+Vector2(0.5,0.5))*CELL)
	for j in int(stream.size()/3):   # reeds, stones and poplars on the banks
		var c := stream[rng.randi()%stream.size()]
		var side := Vector2(rng.randf_range(-1,1),rng.randf_range(-1,1)).normalized()
		var p := c+side*rng.randf_range(15,20)
		if region.kind_at(Region.cell_of(p/CELL)) in WATER:
			continue
		_stamp(["reed","rock","rock","scrub","granite","heather"][rng.randi()%6],p,rng.randf_range(5,15))
		if j%8==0:
			_prop("poplar",p+side*8-Vector2(0,7),rng.randf_range(12,21))


func _water(path: PackedVector2Array) -> void:
	for pass_index in 2:   # round the cell-to-cell steps
		var smooth := PackedVector2Array([path[0]])
		for i in range(1,path.size()):
			smooth.append(path[i-1].lerp(path[i],0.25))
			smooth.append(path[i-1].lerp(path[i],0.75))
		smooth.append(path[-1])
		path=smooth
	var t := _tex("river")
	var dist := 0.0
	var left := Vector2.ZERO
	var right := Vector2.ZERO
	for i in path.size():
		var p := path[i]
		var v := (path[mini(path.size()-1,i+1)]-path[maxi(0,i-1)]).normalized()
		var n := v.orthogonal()*(17.0+sin(p.x*0.067+p.y*0.05)*2.4)
		if i>0:
			var v0 := dist/256.0
			dist += p.distance_to(path[i-1])
			stream.append(p)
			draw_primitive(PackedVector2Array([left,p+n,p-n,right]),PackedColorArray([Color.WHITE]),
				PackedVector2Array([Vector2(0,v0),Vector2(0,dist/256.0),Vector2(1,dist/256.0),Vector2(1,v0)]),t)
		left=p+n
		right=p-n
	_pool(path[0])
	_pool(path[-1])


## A round patch of water where channels meet or end, so ribbons join without seams.
func _pool(c: Vector2) -> void:
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in 14:
		var q := c+Vector2.from_angle(TAU*i/14.0)*18.0
		pts.append(q)
		uvs.append(Vector2(0.5+0.5*cos(TAU*i/14.0), fposmod(q.y/256.0,1.0)))
	draw_colored_polygon(pts,Color.WHITE,uvs,_tex("river"))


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
	var done := {}
	for b in bridges:   # one bridge per group of bridge cells, its deck along the road it carries
		if done.has(b):
			continue
		var group := [b]
		var k := 0
		while k < group.size():
			for o in bridges:
				if not done.has(o) and not group.has(o) and o.distance_to(group[k]) <= CELL*1.5:
					group.append(o)
			k += 1
		var center := Vector2.ZERO
		var road := Vector2.ZERO
		for g in group:
			done[g] = true
			center += g
			var c := Region.cell_of(g/CELL)
			for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
				if region.kind_at(c+d) in ["road","track"]:
					road += Vector2(d) if d.x+d.y > 0 else -Vector2(d)
		center /= group.size()
		draw_set_transform(center,road.angle() if road != Vector2.ZERO else -0.47)
		_prop("bridge",Vector2.ZERO,66)
		draw_set_transform(Vector2.ZERO)


func _settlements() -> void:
	for id in region.sites:
		if not known.has(id):
			continue
		var key: String = LANDMARKS.get(id, BY_KIND.get(region.sites[id].kind, "rock"))
		var p := site_center(id)
		if damage.has(id):
			_prop("burned", p, 60)
			continue
		var tint: Color = KIND_TINT.get(region.sites[id].kind, Color.WHITE)
		if id == "souto":
			_prop("hut",p+Vector2(26,-4),33,tint)
		if id == "ribeira":
			_prop("market",p+Vector2(34,7),41,tint)
		_prop(key,p,minf(_tex(key).get_width(), 60.0),tint,id in ["souto","penhas"])
		if id == "berroes":
			# Keep the granite markers separate from the offering place at Cabeço.
			_prop("granite", p + Vector2(17, 7), 15, tint)
			_prop("granite", p + Vector2(-13, 9), 12, tint)
