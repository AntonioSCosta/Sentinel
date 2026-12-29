class_name World
extends Node2D
## A map of the prologue: the ground, what stands on it, who is there, and where one can walk. It shows the story and moves
## people about; it decides nothing. Positions are world pixels, the camera shows them three times larger.

const SKIES := {   # grade 0 day 1 rain 2 night; old muted light; tint of the figures; what falls; snow on the ground
	"dawn": {"sky": 0, "ruin": true, "tint": Color(0.95, 0.90, 0.88), "over": Color(0.80, 0.77, 0.90)},
	"day": {"sky": 0, "ruin": true, "tint": Color(0.97, 0.97, 0.95), "over": Color(0.95, 0.95, 0.97)},
	"overcast": {"sky": 0, "ruin": true, "tint": Color(0.88, 0.91, 0.94), "over": Color(0.76, 0.81, 0.90)},
	"summer": {"sky": 0, "ruin": false, "tint": Color.WHITE, "over": Color(1.0, 0.98, 0.93)},
	"evening": {"sky": 2, "ruin": false, "tint": Color(0.78, 0.76, 0.84), "over": Color(1.18, 1.02, 0.92)},
	"night": {"sky": 2, "ruin": false, "tint": Color(0.69, 0.78, 0.90), "over": Color.WHITE},
	"rain": {"sky": 1, "ruin": false, "tint": Color(0.83, 0.89, 0.93), "over": Color(0.92, 0.95, 1.0), "falls": "rain"},
	"nightrain": {"sky": 2, "ruin": false, "tint": Color(0.69, 0.78, 0.90), "over": Color(0.94, 0.97, 1.0), "falls": "rain"},
	"snow": {"sky": 0, "ruin": true, "tint": Color(0.93, 0.95, 1.0), "over": Color(0.93, 0.96, 1.0), "falls": "snow", "white": 1.0},
	"snownight": {"sky": 2, "ruin": false, "tint": Color(0.72, 0.80, 0.92), "over": Color(1.05, 1.0, 0.98), "falls": "snow", "white": 0.8}}
const LOW := ["heather", "reed", "basket", "jar", "ford", "logs", "scrub", "v_bench_a", "v_bench_b"]     ## one walks over or round them
const TREES := ["oak", "holm", "pine", "poplar", "fir"]
const BODY := 6.0

var story: Story
var map := {}
var size := Vector2.ZERO
var sky := {}
var people := {}              ## id -> Person
var walls: Array = []         ## [centre, radii]
var lines: Array = []         ## [a, b, half width]: water and ditches
var fords: Array = []
var fires: Array[Vector2] = []
var depth: Node2D
var grade: ShaderMaterial
var trail: PackedVector2Array = []     ## where the player has been, for those who follow
var _glow: Array[Sprite2D] = []
var _feet: Dictionary
var _grid: AStarGrid2D
var _tall: Array[Sprite2D] = []
var _loose := {}               ## index of a prop that comes and goes -> what it put on the map


func build(p_story: Story) -> void:
	story = p_story
	for c in get_children():
		remove_child(c)
		c.queue_free()
	people.clear(); walls.clear(); lines.clear(); fords.clear(); fires.clear(); _glow.clear(); trail.clear(); _grid = null; _tall.clear()
	map = story.maps[story.beat().map]
	size = Vector2(map.size[0], map.size[1])
	sky = SKIES[story.beat().sky]
	_feet = JSON.parse_string(FileAccess.get_file_as_string("res://assets/feet.json"))
	grade = ShaderMaterial.new()
	grade.shader = load("res://assets/grade.gdshader")
	grade.set_shader_parameter("sky", sky.sky)
	grade.set_shader_parameter("ruin_grade", sky.ruin)
	var over := CanvasModulate.new()
	over.color = sky.over
	add_child(over)
	_ground()
	depth = Node2D.new()
	depth.y_sort_enabled = true
	add_child(depth)
	_loose.clear()
	for p in map.props:
		if p.size() < 4: stand(p[0], Vector2(p[1], p[2]))
	for c in map.get("cover", []):
		for i in 5: stand("scrub" if i % 2 == 0 else "heather", Vector2(c[0], c[1]) + Vector2.from_angle(i * 1.3 + c[0]) * c[2] * (0.35 + 0.12 * i))
	for s in map.get("scatter", []): _scatter(s)
	refresh()
	cast(true)


## What the story has put there or taken away since: the props with a condition, and the crossings.
func refresh() -> void:
	for i in map.props.size():
		var p: Array = map.props[i]
		if p.size() < 4 or story.holds(p[3]) == _loose.has(i): continue
		_grid = null
		if _loose.has(i):
			for n in _loose[i].nodes: n.queue_free()
			for w in _loose[i].walls: walls.erase(w)
			fires.erase(Vector2(p[1], p[2]))
			_loose.erase(i)
		else:
			var had := walls.size()
			var nodes := stand(p[0], Vector2(p[1], p[2]))
			_loose[i] = {"nodes": nodes, "walls": walls.slice(had)}
	var had_fords := fords.size()
	fords.clear()
	for f in map.get("fords", []):
		if not f.has("when") or story.holds(f.when): fords.append([Vector2(f.at[0], f.at[1]), float(f.r)])
	if fords.size() != had_fords: _grid = null


# ─────────────────────────── what stands there ───────────────────────────

func _ground() -> void:
	var img := Image.create(int(size.x / 4.0), int(size.y / 4.0), false, Image.FORMAT_RGB8)
	for p in map.paths: _stroke(img, p[0], p[1], Color(1, 0, 0))
	for y in map.yards: _dab(img, Vector2(y[0], y[1]), y[2], Color(1, 0, 0))
	for y in map.soot: _dab(img, Vector2(y[0], y[1]), y[2], Color(0, 1, 0))
	for w in map.water:
		_stroke(img, w[0], w[1], Color(0, 0, 1))
		_line(w[0], w[1] - 4.0)
	var quad := Polygon2D.new()
	quad.polygon = PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)])
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/ground.gdshader")
	m.set_shader_parameter("mask", ImageTexture.create_from_image(img))
	m.set_shader_parameter("meadow", load("res://assets/meadow.png"))
	m.set_shader_parameter("size", size)
	m.set_shader_parameter("sky", sky.sky)
	m.set_shader_parameter("ruin", sky.ruin)
	m.set_shader_parameter("snow", sky.get("white", 0.0))
	quad.material = m
	add_child(quad)
	for d in map.get("ditch", []):
		_line(d, 9.0)
		var pts := PackedVector2Array(d.map(func(q): return Vector2(q[0], q[1])))
		for k in [[Color("6f5a3c"), 30.0, Vector2(0, -3)], [Color("8a724d"), 22.0, Vector2(0, -5)], [Color("2c241b"), 14.0, Vector2.ZERO], [Color("1a1613"), 8.0, Vector2(0, -2)]]:
			var l := Line2D.new()
			l.points = pts
			l.position = k[2]
			l.width = k[1]
			l.default_color = k[0]
			l.joint_mode = Line2D.LINE_JOINT_ROUND
			l.material = grade
			add_child(l)


func _line(pts: Array, half: float) -> void:
	for i in pts.size() - 1: lines.append([Vector2(pts[i][0], pts[i][1]), Vector2(pts[i + 1][0], pts[i + 1][1]), half])


func _stroke(img: Image, pts: Array, r: float, col: Color) -> void:
	for i in pts.size() - 1:
		var a := Vector2(pts[i][0], pts[i][1])
		var b := Vector2(pts[i + 1][0], pts[i + 1][1])
		for k in int(a.distance_to(b) / 6.0) + 1: _dab(img, a.move_toward(b, k * 6.0), r * 1.5, col)


## A soft round of the mask, strongest in the middle.
func _dab(img: Image, at: Vector2, r: float, col: Color) -> void:
	for y in range(maxi(0, int((at.y - r) / 4.0)), mini(img.get_height(), int((at.y + r) / 4.0) + 1)):
		for x in range(maxi(0, int((at.x - r) / 4.0)), mini(img.get_width(), int((at.x + r) / 4.0) + 1)):
			var k := clampf(1.5 - 1.5 * Vector2(x * 4 + 2, y * 4 + 2).distance_to(at) / r, 0.0, 1.0)
			var was := img.get_pixel(x, y)
			img.set_pixel(x, y, Color(maxf(was.r, col.r * k), maxf(was.g, col.g * k), maxf(was.b, col.b * k)))


func stand(id: String, at: Vector2) -> Array:
	var made := []
	if id in ["carroca", "estandarte"]:
		var p := Person.new()
		p.dress(id, 0, 1.0)
		p.position = at
		p.modulate = sky.tint
		p.set_process(false)
		depth.add_child(p)
		walls.append([at + Vector2(0, -3), Vector2(26, 9) if id == "carroca" else Vector2(4, 4)])
		return [p]
	var tex: Texture2D = load("res://assets/%s.png" % id)
	var w := float(tex.get_width())
	var foot := float(_feet.get(id, 4))
	var flat := id == "ford"
	if not flat:
		var shade := Sprite2D.new()
		shade.texture = preload("res://assets/shadow.png")
		shade.position = at + Vector2(w * 0.06, 1)
		shade.scale = Vector2(w * 1.1 / 128.0, minf(w * 0.5, 60.0) / 64.0)
		shade.modulate.a = 0.5
		add_child(shade)
		move_child(shade, depth.get_index())
		made.append(shade)
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.material = grade
	sp.position = at
	if not flat: sp.offset.y = foot - tex.get_height() * 0.5
	if flat:
		add_child(sp)
		move_child(sp, depth.get_index())
	else: depth.add_child(sp)
	if tex.get_height() > 60: _tall.append(sp)
	made.append(sp)
	if flat:
		return made
	if id == "fire":
		fires.append(at)
		made.append(light(at + Vector2(0, -6), 2.6))
		walls.append([at, Vector2(12, 6)])
	elif id in TREES: walls.append([at, Vector2(11, 6)])
	elif not id in LOW: walls.append([at, Vector2(w * 0.46, maxf(5.0, foot * 0.85))])
	return made


func light(at: Vector2, k: float, on: Node = null) -> Sprite2D:
	var g := Sprite2D.new()
	g.texture = preload("res://assets/light.png")
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	g.material = add
	g.position = at
	g.scale = Vector2(k, k * 0.8)
	g.modulate.a = 0.75 if sky.sky == 2 else 0.3
	g.z_index = 5
	(self if on == null else on).add_child(g)
	_glow.append(g)
	return g


## Trees and stones strewn by a seed, clear of the ways, the people and everything that can be used.
func _scatter(s: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(s.seed)
	var put: Array[Vector2] = []
	for i in int(s.n) * 6:
		if put.size() >= int(s.n): break
		var at := Vector2(rng.randf_range(s.rect[0], s.rect[0] + s.rect[2]), rng.randf_range(s.rect[1], s.rect[1] + s.rect[3])).round()
		var id: String = s.ids[rng.randi() % s.ids.size()]
		if put.any(func(q): return q.distance_to(at) < float(s.gap)) or not _clear(at, 40.0 if id in TREES else 30.0) or (id in TREES and _hides(id, at)): continue
		put.append(at)
		stand(id, at)


## Would a tree here stand in front of somebody, or of something that can be used?
func _hides(id: String, at: Vector2) -> bool:
	var px: Vector2 = load("res://assets/%s.png" % id).get_size()
	var crown := Rect2(at.x - px.x * 0.45, at.y - px.y, px.x * 0.9, px.y)
	var here: String = story.beat().map
	for x in story.things: if x.map == here and x.has("at") and crown.has_point(Vector2(x.at[0], x.at[1])): return true
	for a in story.actors.get(here, []): if crown.has_point(Vector2(a.at[0], a.at[1])): return true
	for b in story.beats.values(): if b.map == here and b.has("at") and crown.has_point(Vector2(b.at[0], b.at[1])): return true
	return false


## Trees and roofs in front of the player let them be seen.
func see_through(at: Vector2, dt: float) -> void:
	for sp in _tall:
		var px: Vector2 = sp.texture.get_size()
		var behind: bool = at.y < sp.position.y and at.y > sp.position.y - px.y + 26.0 and absf(at.x - sp.position.x) < px.x * 0.42
		sp.modulate.a = move_toward(sp.modulate.a, 0.38 if behind else 1.0, dt * 3.0)


func _clear(at: Vector2, r: float) -> bool:
	var here: String = story.beat().map
	for w in walls: if (at - w[0]).length() < w[1].x + r * 0.7: return false
	for l in lines: if Geometry2D.get_closest_point_to_segment(at, l[0], l[1]).distance_to(at) < l[2] + r: return false
	for p in map.paths: 
		for i in p[0].size() - 1:
			if Geometry2D.get_closest_point_to_segment(at, Vector2(p[0][i][0], p[0][i][1]), Vector2(p[0][i + 1][0], p[0][i + 1][1])).distance_to(at) < p[1] + r * 0.5: return false
	for y in map.yards: if at.distance_to(Vector2(y[0], y[1])) < y[2] + 6.0: return false
	for x in story.things: if x.map == here and x.has("at") and at.distance_to(Vector2(x.at[0], x.at[1])) < r + 14.0: return false
	for a in story.actors.get(here, []): if at.distance_to(Vector2(a.at[0], a.at[1])) < r: return false
	for b in story.beats.values(): if b.map == here and b.has("at") and at.distance_to(Vector2(b.at[0], b.at[1])) < r + 10.0: return false
	for f in map.get("fords", []): if at.distance_to(Vector2(f.at[0], f.at[1])) < r + float(f.r): return false
	return true


# ─────────────────────────── walking ───────────────────────────

## Where a body going to `to` comes to rest: pushed out of what stands there, kept out of water and ditches.
func settle(to: Vector2) -> Vector2:
	var p := to
	for round in 3:
		for w in walls:
			var r: Vector2 = w[1] + Vector2(BODY, BODY * 0.7)
			var d: Vector2 = (p - w[0]) / r
			if d.length_squared() < 1.0: p = w[0] + (d.normalized() if d != Vector2.ZERO else Vector2.DOWN) * r
		if not fords.any(func(f): return p.distance_to(f[0]) < f[1]):
			for l in lines:
				var q := Geometry2D.get_closest_point_to_segment(p, l[0], l[1])
				var gap: float = l[2] + BODY
				if p.distance_to(q) < gap: p = q + (q.direction_to(p) if p != q else (l[1] - l[0]).normalized().orthogonal()) * gap
	return p.clamp(Vector2(14, 34), size - Vector2(14, 10))


func open(p: Vector2) -> bool:
	return settle(p).distance_to(p) < 0.5


## A way on foot, for the tests and the scripted player. Empty when there is none.
func way(from: Vector2, to: Vector2, near := 20.0) -> PackedVector2Array:
	if _grid == null:
		_grid = AStarGrid2D.new()
		_grid.region = Rect2i(0, 0, int(size.x / 8.0), int(size.y / 8.0))
		_grid.cell_size = Vector2(8, 8)
		_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		_grid.update()
		for y in _grid.region.size.y:
			for x in _grid.region.size.x:
				if not open(Vector2(x, y) * 8.0): _grid.set_point_solid(Vector2i(x, y))
	var a := _cell(from, 40.0)
	var b := _cell(to, near)
	if a.x < 0 or b.x < 0: return PackedVector2Array()
	return _grid.get_point_path(a, b)


## The open cell closest to a place, no farther than `near`; (-1, -1) when there is none.
func _cell(at: Vector2, near: float) -> Vector2i:
	var best := Vector2i(-1, -1)
	var d := near
	var r := int(near / 8.0) + 1
	var c := Vector2i((at / 8.0).round())
	for y in range(c.y - r, c.y + r + 1):
		for x in range(c.x - r, c.x + r + 1):
			var q := Vector2i(x, y)
			if not _grid.region.has_point(q) or _grid.is_point_solid(q) or (Vector2(q) * 8.0).distance_to(at) >= d: continue
			best = q
			d = (Vector2(q) * 8.0).distance_to(at)
	return best


# ─────────────────────────── who is there ───────────────────────────

## Puts the people of this moment on the map. Those already here walk to their new place; `fresh`: everybody starts in it.
func cast(fresh := false) -> void:
	var now := story.cast()
	for id in people.keys():
		if not is_instance_valid(people[id]): people.erase(id)
		elif not now.has(id):
			people[id].queue_free()
			people.erase(id)
	for id in now:
		var a: Dictionary = now[id]
		var at := Vector2(a.at[0], a.at[1])
		var follows: bool = a.get("follow", false)
		if not people.has(id):
			if a.get("vanish", false) and fresh and not a.get("run", false): continue
			var p := Person.new()
			p.id = id
			var looks: Dictionary = a if a.has("role") else story.people[id]
			p.dress(looks.role, int(looks.look), float(a.get("scale", looks.get("scale", 1.0))))
			p.modulate = sky.tint
			p.position = Vector2(a["from"][0], a["from"][1]) if a.has("from") else at
			p.running = a.get("run", false)
			p.leaving = a.get("vanish", false)
			if p.leaving: p.position = _first_row(id)
			depth.add_child(p)
			people[id] = p
			if not follows and p.position != at: p.goal = at
		var who: Person = people[id]
		if who.row == a: continue
		if not who.row.is_empty() and not follows:
			if a.get("place", false): who.position = at     # he was swept there while nobody looked
			else: who.goal = at
			who.running = a.get("run", false)
			who.leaving = a.get("vanish", false)
		if follows: who.goal = Vector2.INF
		who.row = a


func _first_row(id: String) -> Vector2:
	for a in story.actors[story.beat().map]: if a.id == id: return Vector2(a.at[0], a.at[1])
	return Vector2.ZERO


## Those who follow, in their order, along the player's own steps.
func follow(dt: float, at: Vector2) -> void:
	if trail.is_empty() or trail[-1].distance_to(at) > 4.0: trail.append(at)
	if trail.size() > 200: trail = trail.slice(50)
	var n := 0
	for id in people:
		if not is_instance_valid(people[id]): continue     # gone from the field
		var p: Person = people[id]
		if not p.row.get("follow", false): continue
		n += 1
		var want: Vector2 = trail[maxi(0, trail.size() - 1 - n * 5)]
		if p.position == Vector2.ZERO: p.position = want
		if p.position.distance_to(want) > 3.0 and p.position.distance_to(at) > 13.0: p.shift(p.position.move_toward(want, 130.0 * dt))


func _process(_dt: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for i in _glow.size():
		if is_instance_valid(_glow[i]): _glow[i].scale.x = _glow[i].scale.y * 1.25 * (1.0 + 0.05 * sin(t * 9.0 + i) + 0.03 * sin(t * 23.0 + i * 2.0))
