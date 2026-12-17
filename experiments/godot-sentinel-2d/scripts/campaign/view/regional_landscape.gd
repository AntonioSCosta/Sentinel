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
var cell_px := CELL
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
	if cell_px > CELL:
		return region.site_pos(id) * cell_px - Vector2(0, 49)
	return region.site_pos(id) * cell_px + OFFSETS.get(id, Vector2.ZERO)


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
	var size := Vector2(region.width, region.height) * cell_px
	draw_texture_rect(_tex("meadow"), Rect2(Vector2.ZERO, size), true)
	var cells := _cells()
	for y in range(cells.position.y, cells.end.y):
		for x in range(cells.position.x, cells.end.x):
			var c := Vector2i(x,y)
			var p := (Vector2(c)+Vector2(0.5,0.5))*cell_px
			var kind := region.kind_at(c)
			rng.seed = _seed(c, 14703)
			if kind in ["mountain","forest","hills"]:
				_stamp("shadow", p, 78,Color(1,1,1,0.18 if kind == "hills" else 0.37))
			if cell_px > CELL:
				# Keep the atlas' original prop density. Soften forest edges across cell boundaries.
				for iy in 4:
					for ix in 4:
						var q := p + (Vector2(ix, iy) - Vector2(1.5, 1.5)) * CELL + _jitter(9)
						var edge := region.kind_at(Region.cell_of((q + _jitter(29)) / cell_px))
						var biome := edge if edge in ["forest", "hills", "plain"] else kind
						if kind in WAY or kind in WATER:
							biome = "plain"
						_scatter(q, biome)
			elif kind not in WAY and kind not in WATER:
				_scatter(p,kind)
	placements.sort_custom(func(a,b): return a[1].y < b[1].y)
	for item in placements:
		_prop.callv(item)
	_foothills(cells)
	var sh := shared()
	var near := bounds.grow(MARGIN * cell_px)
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
	var a := Vector2i((bounds.position / cell_px).floor()) - Vector2i(MARGIN, MARGIN)
	var b := Vector2i((bounds.end / cell_px).ceil()) + Vector2i(MARGIN, MARGIN)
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


func _scatter(p: Vector2, kind: String) -> void:
	# Quiet patches separate denser groves. Small details follow shared outcrops.
	var patch := sin(p.x*0.036 + cos(p.y*0.065)) + cos(0.049*p.y + p.x*0.021)
	if rng.randf() < (0.15 if kind == "mountain" and not shared().height.is_empty() else 0.37 + 0.24 * patch):
		var q := p + _jitter(8)
		for j in rng.randi_range(1,4):
			_stamp(["scrub","heather","rock","scrub"][rng.randi()%4],q+_jitter(8),rng.randf_range(5,15))
	var flip := rng.randf() < 0.4
	match kind:
		"mountain":
			if shared().height.is_empty():
				if rng.randf() < 0.34:   # the authored worlds keep their scattered stamps
					var tall := rng.randf() < 0.43
					placements.append(["peak" if tall else "ridge",p+_jitter(7)-Vector2(0,12),rng.randf_range(58,104),Color("bccae9").lerp(Color.WHITE,rng.randf()),flip])
			else:
				_range_stamp(p, flip)
		"hills":
			if rng.randf() < 0.34:
				placements.append(["hill" if rng.randf()<0.78 else "granite",p+_jitter(6),rng.randf_range(30,61),Color.WHITE,flip])
			elif rng.randf() < 0.65:
				placements.append(["pine",p+_jitter(8),rng.randf_range(18,29)])
		"forest":
			for j in rng.randi_range(2,4):
				var t: String = ["oak","holm","copper","oak","holm","oak","holm"][rng.randi()%7]
				if p.x > region.width*cell_px*0.705 or p.y > region.height*cell_px*0.8:   # pines south and east
					t = ["pine","fir","oak","poplar"][rng.randi()%4]
				var q := p + _jitter(13)
				placements.append([t,q-Vector2(0,5),rng.randf_range(21,40),Color.WHITE.darkened(rng.randf()*0.22),rng.randf()<0.4])
		"plain":
			if rng.randf() < 0.11 + 0.11 * patch:
				var q := p + _jitter(8)
				for j in rng.randi_range(1,3):
					var t: String = ["oak","holm","pine","granite","copper"][rng.randi()%5]
					placements.append([t,q+_jitter(11),rng.randf_range(14,32),Color.WHITE,flip])


## Real elevation of the world (8 bit, 0..2400 m) read once, plus how far each cell stands above or below the mean
## of its 5x5 surroundings: positive on ridges and crests, negative in valleys and passes. Empty when the world has none.
func _relief_maps() -> Dictionary:
	var out := {"height": PackedByteArray(), "ridge": PackedFloat32Array()}
	if region.width < 280 or not ResourceLoader.exists("res://assets/region/r2h_height.png"):
		return out
	var img: Image = (load("res://assets/region/r2h_height.png") as Texture2D).get_image()
	var w := region.width
	var h := region.height
	if img.get_width() != w or img.get_height() != h:
		return out
	img.convert(Image.FORMAT_L8)
	var data := img.get_data()
	var ridge := PackedFloat32Array()
	ridge.resize(w * h)
	for y in h:
		for x in w:
			var sum := 0
			var n := 0
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var xx := x + dx
					var yy := y + dy
					if xx >= 0 and yy >= 0 and xx < w and yy < h:
						sum += data[yy * w + xx]
						n += 1
			ridge[y * w + x] = float(data[y * w + x]) - float(sum) / n
	out.height = data
	out.ridge = ridge
	return out


## Mountains follow the real relief: peaks on the crests, ridges on the shoulders, open ground in valleys and passes.
func _range_stamp(p: Vector2, flip: bool) -> void:
	var sh := shared()
	var c := Vector2i((p / cell_px).floor())
	var i := c.y * region.width + c.x
	var e: float = float(sh.height[i]) / 255.0
	var r: float = sh.ridge[i]
	var tint := Color("bccae9").lerp(Color.WHITE, rng.randf() * 0.6)
	var lift := Vector2(0, -10)
	if r > 3.0:
		if rng.randf() < 0.85:
			placements.append(["peak" if r > 7.0 or rng.randf() < 0.4 else "ridge", p + _jitter(3) + lift, 64.0 + 62.0 * e + minf(r, 10.0) * 2.0, tint, flip])
	elif r > -1.5:
		if rng.randf() < 0.3:
			placements.append(["ridge", p + _jitter(5) + lift, rng.randf_range(46, 66), tint, flip])
		elif rng.randf() < 0.3:
			placements.append(["granite" if rng.randf() < 0.5 else "hill", p + _jitter(6), rng.randf_range(28, 44), Color.WHITE, flip])
	elif rng.randf() < 0.18:   # valley floor and pass: open, with a little scrub
		placements.append(["pine" if rng.randf() < 0.6 else "heather", p + _jitter(8), rng.randf_range(16, 26)])


func _foothills(cells: Rect2i) -> void:
	var local := RandomNumberGenerator.new()
	for y in range(cells.position.y, cells.end.y):
		for x in range(cells.position.x, cells.end.x):
			var kind := region.kind_at(Vector2i(x,y))
			if kind not in ["mountain","hills"]:
				continue
			local.seed = _seed(Vector2i(x,y), 934)
			var p := Vector2(x+0.5,y+0.5)*cell_px
			if kind == "mountain" and not shared().height.is_empty():
				continue   # R2-H: the relief maps place the rocks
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
			if region.kind_at(Region.cell_of(q/cell_px)) == "plain":
				_prop("vine" if d.y < 0 else "wheat",q,43,Color.WHITE,d.x>0)


var _thin_cache := {}


## R2-H rivers come from a 1 km raster and are often two or three cells wide; the ribbon needs one centre line.
## Zhang-Suen thinning of the plain river cells (crossings stay as anchors). Painting only: the simulation keeps the grid.
func _wet() -> Dictionary:
	if not _thin_cache.is_empty():
		return _thin_cache
	var wet := {}
	for y in region.height:
		for x in region.width:
			var c := Vector2i(x, y)
			if region.kind_at(c) in WATER:
				wet[c] = true
	if region.width < 280:
		_thin_cache = wet   # the authored V0.6 worlds already draw one cell wide
		return wet
	var ring := [Vector2i(0,-1), Vector2i(1,-1), Vector2i(1,0), Vector2i(1,1), Vector2i(0,1), Vector2i(-1,1), Vector2i(-1,0), Vector2i(-1,-1)]
	var changed := true
	while changed:
		changed = false
		for step in 2:
			var drop := []
			for c: Vector2i in wet:
				if region.kind_at(c) != "river":
					continue
				var p := []
				for d: Vector2i in ring:
					p.append(1 if wet.has(c + d) else 0)
				var n := 0
				for v: int in p:
					n += v
				if n < 2 or n > 6:
					continue
				var t := 0
				for i in 8:
					if p[i] == 0 and p[(i + 1) % 8] == 1:
						t += 1
				if t != 1:
					continue
				var ok: bool = (p[0] * p[2] * p[4] == 0 and p[2] * p[4] * p[6] == 0) if step == 0 else (p[0] * p[2] * p[6] == 0 and p[0] * p[4] * p[6] == 0)
				if ok:
					drop.append(c)
			for c in drop:
				wet.erase(c)
			changed = changed or not drop.is_empty()
	_thin_cache = wet
	return wet


## Water cells as a graph: orthogonal links, and diagonal ones only where the river steps corner to corner.
func _water_graph() -> Dictionary:
	var graph := {}
	var wet := _wet()
	for c: Vector2i in wet:
		graph[c] = []
		for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN,Vector2i(1,1),Vector2i(-1,1),Vector2i(1,-1),Vector2i(-1,-1)]:
			var e: Vector2i = c+d
			if not wet.has(e):
				continue
			if d.x != 0 and d.y != 0 and (wet.has(c+Vector2i(d.x,0)) or wet.has(c+Vector2i(0,d.y))):
				continue
			graph[c].append(c+d)
	return graph


# Every river as a smoothed centre line along the water network, the pools where channels meet or end, the props on
# the banks, and every road and track as a smoothed line. Traced once per world (no drawing here).
func _trace() -> Dictionary:
	var out := {"rivers": [], "pools": [], "banks": [], "roads": [], "stream": PackedVector2Array(), "height": PackedByteArray(), "ridge": PackedFloat32Array()}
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
			var path := PackedVector2Array([(Vector2(a)+Vector2(0.5,0.5))*cell_px])
			var pins := [region.kind_at(a) != "river"]   # bridges and fords stay exactly where the simulation has them
			while not used.has([a,b]):
				used[[a,b]]=true
				used[[b,a]]=true
				path.append((Vector2(b)+Vector2(0.5,0.5))*cell_px)
				pins.append(region.kind_at(b) != "river")
				if graph[b].size()!=2:
					break
				var next: Vector2i = graph[b][1] if graph[b][0]==a else graph[b][0]
				a=b
				b=next
			if path.size()>1:
				if cell_px > CELL:
					for end in [0, -1]:
						if path[end].y < cell_px:
							path[end].y = -cell_px
						elif path[end].y > (region.height-1)*cell_px:
							path[end].y = (region.height+1)*cell_px
				if region.width >= 280:   # the 1 km raster steps like a staircase: relax the line first, crossings pinned
					for relax in 4:
						var soft := path.duplicate()
						for i in range(1, path.size() - 1):
							if not pins[i]:
								soft[i] = (path[i-1] + path[i] * 2.0 + path[i+1]) * 0.25
						path = soft
				for pass_index in (4 if cell_px > CELL else 2):   # round the cell-to-cell steps
					var smooth := PackedVector2Array([path[0]])
					for i in range(1,path.size()):
						smooth.append(path[i-1].lerp(path[i],0.25))
						smooth.append(path[i-1].lerp(path[i],0.75))
					smooth.append(path[-1])
					path=smooth
				if cell_px > CELL:
					for i in path.size():
						var y := path[i].y
						var bend := sin(y / 53.0) * 21 + sin(y / 23.0) * 6
						path[i].x += bend * _away_from_crossings(path[i])
				out.rivers.append(path)
				out.stream.append_array(path.slice(1))
				out.pools.append(path[0])
				out.pools.append(path[-1])
		if lone or graph[start].size() != 1:
			out.pools.append((Vector2(start)+Vector2(0.5,0.5))*cell_px)
	var glints: PackedVector2Array = out.stream
	rng.seed = 14703
	for j in (glints.size() if cell_px > CELL else int(glints.size()/3)):   # reeds, stones and poplars on the banks
		var c := glints[rng.randi()%glints.size()]
		var side := Vector2(rng.randf_range(-1,1),rng.randf_range(-1,1)).normalized()
		var p := c+side*rng.randf_range(15,20)
		if cell_px > CELL:
			var tangent := glints[mini(j+1, glints.size()-1)] - glints[maxi(j-1, 0)]
			side = tangent.normalized().orthogonal() * (-1 if rng.randf() < 0.5 else 1)
			p = glints[j] + side * rng.randf_range(19, 34)
			if _away_from_crossings(p) < 0.3:
				continue
		elif region.kind_at(Region.cell_of(p/cell_px)) in WATER:
			continue
		out.banks.append([["reed","rock","rock","scrub","granite","heather"][rng.randi()%6],p,rng.randf_range(5,15)])
		if j%8==0:
			out.banks.append(["poplar",p+side*8-Vector2(0,7),rng.randf_range(12,21)])
	out.roads = _road_lines()
	var maps := _relief_maps()
	out.height = maps.height
	out.ridge = maps.ridge
	return out


func _away_from_crossings(p: Vector2) -> float:
	var cell := Region.cell_of(p / cell_px)
	if region.kind_at(cell) in ["bridge", "ford"]:
		return smoothstep(0.0, cell_px * 0.5, p.distance_to((Vector2(cell) + Vector2.ONE * 0.5) * cell_px))
	return 1.0


func _water(path: PackedVector2Array, near: Rect2) -> void:
	var t := _tex("river")
	var dist := 0.0
	var left := Vector2.ZERO
	var right := Vector2.ZERO
	for i in path.size():
		var p := path[i]
		var v := (path[mini(path.size()-1,i+1)]-path[maxi(0,i-1)]).normalized()
		var w := 17.0 + sin(p.x*0.067+p.y*0.05)*2.4
		if cell_px > CELL:
			w += (5 + 4 * sin(dist * 0.024)) * _away_from_crossings(p)
		if region.width >= 280:   # narrow reaches and slow, wide ones along the same river
			w = 12.0 + 9.0 * (0.5 + 0.5 * sin(dist * 0.0042 + path[0].x * 0.013)) + sin(p.x*0.067+p.y*0.05) * 1.6
		var n := v.orthogonal()*w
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
		var q := c+Vector2.from_angle(TAU*i/14.0)*18.0
		pts.append(q)
		uvs.append(Vector2(0.5+0.5*cos(TAU*i/14.0), fposmod(q.y/256.0,1.0)))
	draw_colored_polygon(pts,Color.WHITE,uvs,_tex("river"))


# Follow each edge of the actual four-connected road network exactly once; [smoothed line, is a track].
func _road_lines() -> Array:
	var lines := []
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
			var path := PackedVector2Array([(Vector2(a)+Vector2(0.5,0.5))*cell_px])
			var pins := [region.kind_at(a) != "river"]   # bridges and fords stay exactly where the simulation has them
			while not used.has([a,b]):
				used[[a,b]]=true
				used[[b,a]]=true
				path.append((Vector2(b)+Vector2(0.5,0.5))*cell_px)
				pins.append(region.kind_at(b) != "river")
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
		if cell_px > CELL:
			var t := minf(1, mini(i, path.size()-1-i) / 5.0)
			wave += t * _away_from_crossings(path[i]) * (sin(i*0.26)*7 + sin(i*0.14)*6)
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
		if inside and i%2==1 and region.kind_at(Region.cell_of(p/cell_px)) not in WATER:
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
			var p := Vector2(x+0.5,y+0.5)*cell_px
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
				if not done.has(o) and not group.has(o) and o.distance_to(group[k]) <= cell_px*1.5:
					group.append(o)
			k += 1
		var center := Vector2.ZERO
		var road := Vector2.ZERO
		for g in group:
			done[g] = true
			center += g
			var c := Region.cell_of(g/cell_px)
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
		_prop(key,p,(88.0 if cell_px > CELL else minf(_tex(key).get_width(), 60.0)),tint,id in ["souto","penhas"])
		if id == "berroes":
			# Keep the granite markers separate from the offering place at Cabeço.
			_prop("granite", p + Vector2(17, 7), 15, tint)
			_prop("granite", p + Vector2(-13, 9), 12, tint)
