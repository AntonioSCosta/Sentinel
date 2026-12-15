extends RefCounted
## Oxthraca dressing only. Keep the renderer as the single owner of depth,
## weather and occlusion. No loading, discovery or navigation changes.
const ATLAS = preload("res://assets/oxthraca/courses.png")
const JARS := {Vector2i(27,19):16, Vector2i(19,27):17, Vector2i(35,30):18}
const HUTS := {Vector2i(23,19):0, Vector2i(38,17):2, Vector2i(31,13):1, Vector2i(31,27):3}
const SLOPES := [90,-90,20,-20,-40,40]
var view: Node2D
var rng := RandomNumberGenerator.new()

func piece(i:int, pos:Vector2, low := false, factor := 1.0) -> Sprite2D:
	var sp := Sprite2D.new()
	sp.texture = ATLAS
	sp.hframes = 8
	sp.vframes = 4
	sp.frame = i
	sp.position = pos.round()
	sp.offset = Vector2(0,-22)
	sp.scale = Vector2.ONE * factor
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sp.material = view.grade
	if low:
		view.ground.add_child(sp)
	else:
		view.depth.add_child(sp)
		# Only fade if a figure passes behind this prop.
		var size := Vector2(38,32) * factor
		if i <= 6 or i in [14,15,20,21]:
			view._canopies.append([sp, Rect2(sp.position - Vector2(size.x/2,size.y),size)])
	return sp

func setup(renderer: Node2D):
	view = renderer
	rng.seed = 3187
	# Existing routes. Grass encroaches unevenly from each verge.
	var runs := [view.map.road_waypoints]
	runs.append_array(view.map.trail_waypoints)
	for path in runs:
		for j in range(1,path.size()):
			var a: Vector2 = path[j-1]
			var b: Vector2 = path[j]
			var normal := a.direction_to(b).orthogonal()
			for k in range(0,int(a.distance_to(b)),13):
				var u := a.move_toward(b,k)
				var side := 1 if rng.randi()%2 else -1
				var distance := rng.randf_range(10,18) if path == runs[0] else rng.randf_range(6,11)
				var q := u + side * distance * normal
				piece(24+rng.randi_range(0,7),q,true,rng.randf_range(.44,.9)).modulate.a = .77
				if rng.randf()<.17:
					view._prop("heather" if rng.randf()<.4 else "scrub",q+side*normal*6,rng.randf_range(.22,.42),"shrub")
	for ex in view.map.exits:
		var step := piece(22,ex.center,true)
		step.rotation = 0 if ex.center.y < 100 else PI/2
	# The cairn abuts the authored outcrop. The split in the rock remains open.
	piece(19,Vector2(598,222))
	piece(21,Vector2(752,103))
	piece(21,Vector2(824,92),false,.82).flip_h = true
	for p in [Vector2(242,481),Vector2(276,517),Vector2(252,527)]:
		piece(20,p,false,rng.randf_range(.76,1.0))
		piece(25,p,true)
	# Earlier courtyard traffic, now fragmented by vegetation.
	for verge in [[Vector2(374,329),Vector2(409,369),Vector2(449,375)],
			[Vector2(585,299),Vector2(573,327),Vector2(526,337)],
			[Vector2(637,421),Vector2(605,370),Vector2(530,349)],
			[Vector2(338,429),Vector2(368,440),Vector2(397,416)],
			[Vector2(514,230),Vector2(490,272),Vector2(501,333)]]:
		for i in [0,1]:
			for k in range(0,10,2):
				var at: Vector2 = verge[i].lerp(verge[i+1],k*.1)
				piece(26 if k%4 else 29,at+Vector2(rng.randf_range(-4,4),0),true,.55).modulate.a = .44
	for j in 35:
		var q := Vector2(rng.randf_range(265,720),rng.randf_range(208,462))
		if view.landscape.site_allowed(q):
			piece(25 if j%2 else 29,q,true)
			if j%4==0:
				view._prop("heather",q,.46,"shrub")

func place(p: Dictionary) -> bool:
	var pos: Vector2 = p.pos
	var tile: Vector2i = p.tile
	var idx := -1
	match str(p.kind):
		"ruin_hut": idx = HUTS.get(tile,1)
		"ruin_footing":
			idx = 4 + int(tile.x % 2)
			view._ruin_footings.append(pos)
		"ruin_wall":
			idx = 8 + maxi(0,SLOPES.find(roundi(p.rot*100)))
			view._ruin_walls.append(pos)
		"ruin_gate": idx = 14 + int(absf(p.rot)>1)
		"ruin_tower": idx = 6
		"ruin_hearth":
			idx = 7
			view._ruin_hearths.append(pos)
		"jar":
			if not JARS.has(tile):
				view._prop("jar",pos,.54)
				return true
			idx = JARS[tile]
		_: return false
	for j in 3:
		piece(24+rng.randi_range(0,7),pos+Vector2(rng.randf_range(-10,10),rng.randf_range(-5,7)),true)
	if idx < 7 or idx in [14,15]:
		for side in [-1,1]:
			var q := pos + Vector2(19*side,rng.randf_range(-5,6))
			piece(23,q,true,.78)
			view._prop("heather" if side<0 else "scrub",q,rng.randf_range(.27,.47),"shrub")
	piece(idx,pos,idx in [7,16,17])
	return true
