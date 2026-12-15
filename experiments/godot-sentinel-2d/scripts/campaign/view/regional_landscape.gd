extends Node2D
## Static regional relief (Astra's regional art), in two layers so a discovery never repaints the terrain:
##   layer "base":  the terrain of one chunk (`bounds`, regional px): relief, scatter, rivers, roads, crossings.
##                  Painted once per world into a SubViewport by MapView. Every random draw is seeded by its cell (or
##                  by its index along a river or road), and cells up to MARGIN around the chunk are painted too, so
##                  neighbouring chunks agree at the seam.
##   layer "sites": farmland and landmarks of the places the band knows, over the whole world; cheap, redrawn when
##                  a place is discovered or a village burns.
## All positions are in regional pixels.
const CELL := 28.0
const WATER := ["river", "bridge", "ford"]
const WAY := ["road", "track", "bridge", "ford"]
const CORRIDORS := ["river", "bridge", "ford", "road", "track"]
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
const MARGIN := 4   # cells painted around a chunk so props that straddle its edge match the neighbour's
static var _shared := {}   # Region instance id -> rivers, roads, pools and bank props, traced once per world
var layer := "base"
var bounds := Rect2()
var region: Region
var damage := {}
var known := {}   # sites the band knows: only those get a landmark, so the painting never gives away a place
var rng := RandomNumberGenerator.new()
var pieces := {}
var stream := PackedVector2Array()   # points along the rivers' centre lines, for the moving glints (MapView sets it)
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
	if layer == "sites":
		_farmland()
		_settlements()
		return
	placements.clear()
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	var size := Vector2(region.width, region.height) * CELL
	draw_texture_rect(_tex("meadow"), Rect2(Vector2.ZERO, size), true)
	var cells := _cells()
	for y in range(cells.position.y, cells.end.y):
		for x in range(cells.position.x, cells.end.x):
			var c := Vector2i(x,y)
			var p := (Vector2(c)+Vector2(0.5,0.5))*CELL
			var kind := region.kind_at(c)
			rng.seed = _seed(c, 14703)
			if kind not in WAY and kind not in WATER:
				_scatter(p,kind,c)
	placements.sort_custom(func(a,b): return a[1].y < b[1].y)
	for item in placements:
		_prop.callv(item)
	_foothills(cells)
	var sh := shared()
	var near := bounds.grow(MARGIN * CELL)
	for path in sh.rivers:
		_water(path, near)
	for c in sh.pools:
		if near.has_point(c):
			_pool(c)
	for b in sh.banks:
		if near.has_point(b[1]):
			if b[0] == "poplar":
				_prop("poplar", b[1], b[2])
			else:
				_stamp(b[0], b[1], b[2])
	for i in sh.roads.size():
		_ribbon(sh.roads[i][0], sh.roads[i][1], i, near)
	_crossings(cells)


## Cells this chunk paints: its own and MARGIN around them, clipped to the world.
func _cells() -> Rect2i:
	var a := Vector2i((bounds.position / CELL).floor()) - Vector2i(MARGIN, MARGIN)
	var b := Vector2i((bounds.end / CELL).ceil()) + Vector2i(MARGIN, MARGIN)
	a = a.clamp(Vector2i.ZERO, Vector2i(region.width, region.height))
	b = b.clamp(Vector2i.ZERO, Vector2i(region.width, region.height))
	return Rect2i(a, b - a)


static func _seed(c: Vector2i, salt: int) -> int:
	return (c.x * 73856093) ^ (c.y * 19349663) ^ salt


## Rivers, pools, roads and bank props of this painter's world, traced once and shared by every chunk.
func shared() -> Dictionary:
	var key := region.get_instance_id()
	if not _shared.has(key):
		_shared.clear()   # one world at a time
		_shared[key] = _trace()
	return _shared[key]


# A continuous forest edge can cross a chunk seam. Evaluate each cell from
# its world neighbours, using a local RNG, so the two painters agree.
func _scatter(p:Vector2, kind:String, c:Vector2i) -> void:
	var woodland := 0.0
	var stone := 0.0
	var coast := Vector2.ZERO
	for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN,Vector2i(1,1),Vector2i(-1,1),Vector2i(-1,-1),Vector2i(1,-1)]:
		var other := region.kind_at(c+d)
		var weight := 1.0 if d.x*d.y==0 else .6
		if other == "forest":
			woodland += weight
		if other == "hills" or other == "mountain":
			stone += weight
		if other in WATER or other in WAY:
			coast -= Vector2(d)*weight
	var edge := woodland / 6.4
	var upland := stone / 6.4
	var swell := sin(p.x*.024+sin(p.y*.039)*1.5) + cos(p.y*.03+p.x*.018)
	var fold := sin(p.y*.019+p.x*.012+sin(p.x*.025)*1.6)
	var patch := .5 + .27*swell + .18*fold
	var displacement := Vector2(17*sin(p.y*.034+fold)+7*cos(p.x*.03), 16*cos(p.x*.033-swell*.5))
	var centre := p+displacement+coast.limit_length(1)*7
	var wood := kind=="forest"
	var hill := kind=="hills"
	var high := kind=="mountain"
	var density := clampf((.43 if wood else -.04)+edge*.44+(patch-.45)*.55,0,1.15)
	# Faint outliers break the straight line at the last full stand.
	if wood or edge>.02 or high or hill:
		var strength := density*.45 if not (high or hill) else .12+upland*.22
		_stamp("shadow",centre, rng.randf_range(70,102),Color(1,1,1,strength))
	if patch > rng.randf()*.95:
		var q := p+_jitter(11)
		for j in rng.randi_range(1,3):
			_stamp(["scrub","heather","rock","scrub"][rng.randi()%4],q+_jitter(8),rng.randf_range(5,15))
	if high or hill:
		# Vary the height along linked spurs and leave lower saddles between.
		var crest := .5+.5*cos(p.y*.047+p.x*.029+fold*2)
		if high and rng.randf()<.2+crest*.40:
			var tall := crest>.64 and upland>.36
			var w := lerpf(56,102,crest)*(.8+.24*upland)
			placements.append(["peak" if tall else "ridge",centre+_jitter(5)-Vector2(0,14),w,
				Color("b0bfd5").lerp(Color("f1e2c6"),crest),fold<0])
		elif hill and rng.randf()<.24+crest*.39:
			placements.append(["hill" if upland>.22 else "granite",centre+_jitter(8),
				lerpf(25,63,crest),Color("cbc6ac").lerp(Color.WHITE,crest),fold<0])
		elif rng.randf()<.46:
			placements.append(["pine",p+_jitter(9),rng.randf_range(16,28)])
		if density<.21:
			return
	elif not wood and upland>.17 and rng.randf()<upland*.95:
		placements.append(["granite" if fold<0 else "hill",centre,rng.randf_range(18,37),Color("d9cea9"),fold<0])
	var count := int(density * 3.9 + rng.randf())
	if wood:
		count = maxi(count,1)
	elif edge<.02 and not high and not hill:
		count = rng.randi_range(1,3) if patch>.49 and rng.randf()<.24 else 0
	var pine := .4*fold+.21*swell + .43*float(p.y/region.height/CELL) + .38*float(p.x/region.width/CELL)
	for j in count:
		var q := (p+_jitter(9)) if j==0 and wood else centre+_jitter(19)
		if region.kind_at(Region.cell_of(q/CELL)) in CORRIDORS:
			continue
		var id: String = ["holm","oak","copper","holm","oak","holm"][rng.randi()%6]
		if pine+rng.randf()*.42>.95:
			id = ["pine","fir","oak","pine"][rng.randi()%4]
		var width := rng.randf_range(15,26)+clampf(density,0,1)*14
		var tint := Color("bdcbd3").lerp(Color("fff0cb"),clampf(.55+.35*fold,0,1))
		placements.append([id,q-Vector2(0,6),width,tint.darkened(rng.randf()*.12),rng.randf()<.5])


func _foothills(cells: Rect2i) -> void:
	var local := RandomNumberGenerator.new()
	for y in range(cells.position.y, cells.end.y):
		for x in range(cells.position.x, cells.end.x):
			var kind := region.kind_at(Vector2i(x,y))
			if kind not in ["mountain","hills"]:
				continue
			local.seed = _seed(Vector2i(x,y), 934)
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


# Every river as a smoothed centre line along the water network, the pools where channels meet or end, the props on
# the banks, and every road and track as a smoothed line. Traced once per world (no drawing here).
func _trace() -> Dictionary:
	var out := {"rivers": [], "pools": [], "banks": [], "roads": [], "stream": PackedVector2Array()}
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
				# Ease the watercourse only between junctions, within each cell.
				var knots := path.duplicate()
				# Bow long runs between junctions. Leave crossing anchors fixed.
				for k in range(1,knots.size()-1):
					var c := knots[k]
					if region.kind_at(Region.cell_of(c/CELL)) == "river":
						var normal := (knots[k+1]-knots[k-1]).normalized().orthogonal()
						path[k] += normal*(7*sin(c.x*.024+c.y*.032)+3*cos(c.y*.055-c.x*.06))
				for n in 4:
					var prev := path.duplicate()
					for k in range(1,path.size()-1):
						if region.kind_at(Region.cell_of(knots[k]/CELL)) != "river":
							continue
						var bend := prev[k].lerp((prev[k-1]+prev[k+1])*.5,.76)
						path[k] = knots[k]+(bend-knots[k]).limit_length(10)
				for pass_index in 2:   # round the cell-to-cell steps
					var smooth := PackedVector2Array([path[0]])
					for i in range(1,path.size()):
						smooth.append(path[i-1].lerp(path[i],0.25))
						smooth.append(path[i-1].lerp(path[i],0.75))
					smooth.append(path[-1])
					path=smooth
				out.rivers.append(path)
				out.stream.append_array(path.slice(1))
				out.pools.append(path[0])
				out.pools.append(path[-1])
		if lone or graph[start].size() != 1:
			out.pools.append((Vector2(start)+Vector2(0.5,0.5))*CELL)
	var unique_pools := {}
	for p in out.pools:
		unique_pools[p] = true
	out.pools = unique_pools.keys()
	var glints: PackedVector2Array = out.stream
	rng.seed = 14703
	for j in int(glints.size()*.8):   # reeds, stones and poplars on the banks
		var c := glints[rng.randi()%glints.size()]
		var side := Vector2(rng.randf_range(-1,1),rng.randf_range(-1,1)).normalized()
		var p := c+side*rng.randf_range(15,26)
		if region.kind_at(Region.cell_of(p/CELL)) in CORRIDORS:
			continue
		out.banks.append([["reed","rock","rock","scrub","granite","heather"][rng.randi()%6],p,rng.randf_range(5,15)])
		if j%6==0:
			out.banks.append(["poplar",p+side*8-Vector2(0,7),rng.randf_range(12,21)])
	out.roads = _road_lines()
	return out


func _water(path: PackedVector2Array, near: Rect2) -> void:
	var t := _tex("river")
	var dist := 0.0
	var left := Vector2.ZERO
	var right := Vector2.ZERO
	for i in path.size():
		var p := path[i]
		var v := (path[mini(path.size()-1,i+1)]-path[maxi(0,i-1)]).normalized()
		var n := v.orthogonal()*(16.8+sin(p.x*.042+p.y*.052)*2.6+cos(p.y*.017-p.x*.025)*1.45)
		if near.has_point(p) and i%2==1:
			for side in [-1,1]:
				var verge: Vector2 = p+n*side
				_stamp("shadow",verge,36,Color(1,1,1,.4))
				_stamp("scrub",verge+Vector2(1,3),9+4*sin(p.x*.055+p.y*.12),Color("acad79"))
		if i>0:
			var v0 := dist/256.0
			dist += p.distance_to(path[i-1])
			if near.has_point(p):
				draw_primitive(PackedVector2Array([left,p+n,p-n,right]),PackedColorArray([Color.WHITE]),
					PackedVector2Array([Vector2(0,v0),Vector2(0,dist/256.0),Vector2(1,dist/256.0),Vector2(1,v0)]),t)
		left=p+n
		right=p-n


## A round patch of water where channels meet or end, so ribbons join without seams.
func _pool(c: Vector2) -> void:
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in 14:
		var q := c+Vector2.from_angle(TAU*i/14.0)*(16.0+1.6*sin(i*1.35+c.x*.2))
		pts.append(q)
		uvs.append(Vector2(0.5+0.28*cos(TAU*i/14.0), q.y/256.0))
	draw_colored_polygon(pts,Color.WHITE,uvs,_tex("river"))


# Follow each edge, including adjacent diagonal cells on the same road, exactly once; [smoothed line, is a track].
func _road_lines() -> Array:
	var lines := []
	var graph := {}
	for y in region.height:
		for x in region.width:
			var c := Vector2i(x,y)
			if region.kind_at(c) not in WAY:
				continue
			graph[c] = []
			for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN,Vector2i(-1,1),Vector2i(1,-1),Vector2i(-1,-1),Vector2i(1,1)]:
				if d.x*d.y != 0:
					var adjacent := [region.kind_at(c+Vector2i(d.x,0)),region.kind_at(c+Vector2i(0,d.y))]
					if adjacent[0] in CORRIDORS or adjacent[1] in CORRIDORS:
						continue
					if region.kind_at(c+d) != region.kind_at(c):
						continue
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
				lines.append([_smooth_road(path), region.kind_at(other)=="track" or region.kind_at(start)=="track"])
	return lines


func _smooth_road(path: PackedVector2Array) -> PackedVector2Array:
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
	return path


func _ribbon(path: PackedVector2Array, trail: bool, index: int, near: Rect2) -> void:
	var t := _tex("trail" if trail else "road")
	var dist := 0.0
	var left := Vector2.ZERO
	var right := Vector2.ZERO
	for i in path.size():
		var p := path[i]
		var v := (path[mini(path.size()-1,i+1)]-path[maxi(0,i-1)]).normalized()
		var n := v.orthogonal() * ((4.8 if trail else 9.0)+sin(0.08*dist)*1.02)
		var inside := near.has_point(p)
		if inside and i%2==1 and region.kind_at(Region.cell_of(p/CELL)) not in WATER:
			rng.seed = _seed(Vector2i(index, i), 5711)
			var sign_x := -1 if rng.randf()<0.5 else 1
			var edge := p+n*sign_x*rng.randf_range(1.14,1.9)
			_stamp("scrub" if rng.randf()<0.62 else "rock",edge,rng.randf_range(3,7))
		if i>0:
			var u := dist/84.0
			dist += p.distance_to(path[i-1])
			if inside:
				var uv := PackedVector2Array([Vector2(u,0),Vector2(dist/84.0,0),Vector2(dist/84.0,1),Vector2(u,1)])
				draw_primitive(PackedVector2Array([left,p+n,p-n,right]),PackedColorArray([Color("ddc7a6") if trail else Color("f6e1bf")]),uv,t)
		left=p+n
		right=p-n


func _crossings(cells: Rect2i) -> void:
	var bridges := PackedVector2Array()
	for y in range(cells.position.y, cells.end.y):
		for x in range(cells.position.x, cells.end.x):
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
