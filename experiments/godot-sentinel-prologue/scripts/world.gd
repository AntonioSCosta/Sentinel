class_name World
extends Node2D
signal said(who: Person, key: String)     ## somebody speaks up on their own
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
const DITCH := 22.0           ## half its width: 2.2 m to a man's 1.7 m of 34 pixels, dug about half as deep (docs/history.md)
const CLOSE := 38.0           ## who the player can speak to stops for him at this distance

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
var _wanted := {}             ## who has something to say to the player now
var _hailed := {}
var player := Vector2.INF     ## where the player is, for those who look up as he passes
var _loose := {}               ## index of a prop that comes and goes -> what it put on the map


func build(p_story: Story) -> void:
	story = p_story
	for c in get_children():
		remove_child(c)
		c.queue_free()
	people.clear(); walls.clear(); lines.clear(); fords.clear(); fires.clear(); _glow.clear(); trail.clear(); _grid = null; _tall.clear(); _hailed.clear()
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
		for i in 5 + int(c[2] > 38): stand(c[3] if c.size() > 3 and i % 3 else ("scrub" if i % 2 == 0 else "heather"), Vector2(c[0], c[1]) + Vector2.from_angle(i * 1.3 + c[0]) * c[2] * (0.35 + 0.11 * i))
	for s in map.get("scatter", []): _scatter(s)
	for s in map.get("smoke", []): _smoke(Vector2(s[0], s[1]))
	refresh()
	_make_grid()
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
	if map.has("ditch"):
		m.set_shader_parameter("relief", _relief(map.ditch))
		m.set_shader_parameter("dug", true)
		m.set_shader_parameter("half_width", DITCH)
	quad.material = m
	add_child(quad)


## How far each place is from the middle of the ditch, more than 0 on the inside, and how far the digging has got there: each
## stretch runs out towards its ends. What stops people is cut from the same lines. As they are drawn, the inside is on the left.
func _relief(stretches: Array) -> ImageTexture:
	var img := Image.create(int(size.x / 4.0), int(size.y / 4.0), false, Image.FORMAT_RGF)
	img.fill(Color(99, 0, 0))
	var far := DITCH + 50.0
	for line in stretches:
		var pts := PackedVector2Array(line.map(func(q): return Vector2(q[0], q[1])))
		var total := 0.0
		for i in pts.size() - 1: total += pts[i].distance_to(pts[i + 1])
		var run := 0.0
		for i in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var along := a.distance_to(b)
			var inward := (b - a).normalized().orthogonal()
			for y in range(maxi(0, int((minf(a.y, b.y) - far) / 4.0)), mini(img.get_height(), int((maxf(a.y, b.y) + far) / 4.0))):
				for x in range(maxi(0, int((minf(a.x, b.x) - far) / 4.0)), mini(img.get_width(), int((maxf(a.x, b.x) + far) / 4.0))):
					var at := Vector2(x * 4 + 2, y * 4 + 2)
					var q := Geometry2D.get_closest_point_to_segment(at, a, b)
					var d := q.distance_to(at)
					if d > far or d >= absf(img.get_pixel(x, y).r): continue
					img.set_pixel(x, y, Color(d if (at - q).dot(inward) >= 0.0 else -d, _dug(run + a.distance_to(q), total) * clampf((far - 8.0 - d) / 8.0, 0.0, 1.0), 0))     # fades to nothing before the edge
			var parts := maxi(1, int(along / 45.0)) if i == 0 or i == pts.size() - 2 else 1
			for k in parts: lines.append([a.lerp(b, float(k) / parts), a.lerp(b, float(k + 1) / parts), DITCH * (0.35 + 0.65 * _dug(run + along * (k + 0.5) / parts, total)) - 3.0])
			run += along
	return ImageTexture.create_from_image(img)


static func _dug(at: float, total: float) -> float:
	return smoothstep(-10.0, 120.0, minf(at, total - at))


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
	if id in TREES: sp.set_meta("tree", true)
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


## Smoke through a thatched roof.
func _smoke(at: Vector2) -> void:
	var s := CPUParticles2D.new()
	s.position = at
	s.texture = preload("res://assets/shadow.png")
	s.amount = 12
	s.lifetime = 5.0
	s.preprocess = 5.0
	s.direction = Vector2(0.3, -1)
	s.spread = 12.0
	s.gravity = Vector2(3, -3)
	s.initial_velocity_min = 7.0; s.initial_velocity_max = 12.0
	s.scale_amount_min = 0.10; s.scale_amount_max = 0.2
	var grow := Curve.new()
	grow.max_value = 3.0
	grow.add_point(Vector2(0, 0.6)); grow.add_point(Vector2(1, 3.0))
	s.scale_amount_curve = grow
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	g.colors = PackedColorArray([Color(9, 9, 9, 0), Color(9, 9, 9, 0.22), Color(9, 9, 9, 0)])    # the soft round is nearly black
	s.color_ramp = g
	s.z_index = 6
	add_child(s)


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
	if sky.sky == 2: for c in map.get("cover", []): if crown.grow(c[2] * 0.4).has_point(Vector2(c[0], c[1])): return true      # at night one has to see where to hide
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
	for a in story.actors.get(here, []):
		if at.distance_to(Vector2(a.at[0], a.at[1])) < r: return false
		for q in a.get("do", []): if at.distance_to(Vector2(q[0], q[1])) < r * 0.8: return false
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


## Marks what cannot be walked on, thing by thing: far quicker than asking about every cell.
func _make_grid() -> void:
	_grid = AStarGrid2D.new()
	_grid.region = Rect2i(0, 0, int(size.x / 8.0) + 1, int(size.y / 8.0) + 1)
	_grid.cell_size = Vector2(8, 8)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	var last := _grid.region.size - Vector2i.ONE
	_grid.fill_solid_region(Rect2i(0, 0, _grid.region.size.x, 5))
	_grid.fill_solid_region(Rect2i(0, last.y - 1, _grid.region.size.x, 2))
	_grid.fill_solid_region(Rect2i(0, 0, 2, _grid.region.size.y))
	_grid.fill_solid_region(Rect2i(last.x - 1, 0, 2, _grid.region.size.y))
	for w in walls:
		var r: Vector2 = w[1] + Vector2(BODY, BODY * 0.7)
		_mark(Rect2(w[0] - r, r * 2.0), func(p): return ((p - w[0]) / r).length_squared() < 0.98)
	for l in lines:
		var gap: float = l[2] + BODY
		_mark(Rect2(l[0], Vector2.ZERO).expand(l[1]).grow(gap), func(p): return Geometry2D.get_closest_point_to_segment(p, l[0], l[1]).distance_to(p) < gap - 0.4 and not fords.any(func(f): return p.distance_to(f[0]) < f[1] - 8.0))     # not along the very edge of a crossing, where a step to the side is into the water


func _mark(area: Rect2, inside: Callable) -> void:
	for y in range(maxi(0, int(area.position.y / 8.0)), mini(_grid.region.size.y, int(area.end.y / 8.0) + 1)):
		for x in range(maxi(0, int(area.position.x / 8.0)), mini(_grid.region.size.x, int(area.end.x / 8.0) + 1)):
			if inside.call(Vector2(x, y) * 8.0): _grid.set_point_solid(Vector2i(x, y))


func solid(p: Vector2) -> bool:
	if _grid == null: _make_grid()
	var c := Vector2i((p / 8.0).round())
	return not _grid.region.has_point(c) or _grid.is_point_solid(c)


## One step of somebody who is not the player: straight on, or along what is in the way.
func glide(from: Vector2, to: Vector2) -> Vector2:
	if not solid(to) or solid(from): return to
	var by := to - from
	var slow := maxf(absf(by.x), absf(by.y))
	for q in [from + Vector2(signf(by.x) * slow, 0), from + Vector2(0, signf(by.y) * slow)] if absf(by.x) > absf(by.y) else [from + Vector2(0, signf(by.y) * slow), from + Vector2(signf(by.x) * slow, 0)]:
		if not solid(q): return q
	return from


## Can one walk straight from one place to the other?
func clear(from: Vector2, to: Vector2) -> bool:
	var n := int(from.distance_to(to) / 5.0) + 1
	for i in range(1, n + 1): if solid(from.lerp(to, float(i) / n)): return false
	return true


## Does something that stands there keep one from seeing the other? Trunks, rock and walls do; water, ditches and low plants do not.
func blocked(from: Vector2, to: Vector2) -> bool:
	for w in walls:
		if absf(w[0].x - from.x) > 320.0: continue
		var q := Geometry2D.get_closest_point_to_segment(w[0], from, to)
		if ((q - w[0]) / (w[1] * 0.9)).length_squared() < 1.0 and q.distance_to(from) > 4.0 and q.distance_to(to) > 4.0: return true
	return false


## In a thicket?
func covered(at: Vector2) -> bool:
	return map.get("cover", []).any(func(c): return at.distance_to(Vector2(c[0], c[1])) < float(c[2]))


## The nearest place one can stand.
func open_near(at: Vector2) -> Vector2:
	if not solid(at): return at
	var c := _cell(at, 60.0)
	return at if c.x < 0 else Vector2(c) * 8.0


## Sends somebody walking, round whatever stands between.
func send(p: Person, to: Vector2, run := false) -> void:
	p.goal = to
	p.running = run
	p.route = way(p.position, to, 40.0)
	if p.route.size() > 1: p.route[p.route.size() - 1] = to


## A way on foot. Empty when there is none.
func way(from: Vector2, to: Vector2, near := 20.0) -> PackedVector2Array:
	if _grid == null: _make_grid()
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
		var at := Vector2(a.at[0], a.at[1]) if a.has("at") else Vector2.ZERO
		var follows: bool = a.get("follow", false)
		if not people.has(id):
			if a.get("vanish", false) and fresh: continue
			var p := Person.new()
			p.id = id
			var looks: Dictionary = a if a.has("role") else story.people[id]
			p.dress(looks.role, int(looks.look), float(a.get("scale", looks.get("scale", 1.0))))
			p.modulate = sky.tint
			p.position = Vector2(a["from"][0], a["from"][1]) if a.has("from") else at
			p.leaving = a.get("vanish", false)
			depth.add_child(p)
			people[id] = p
			if not follows and p.position != at: send(p, at, a.get("run", false))
		var who: Person = people[id]
		if who.row == a: continue
		if not who.row.is_empty():
			who.up()
			who.act = -1
			if a.has("role"): who.dress(a.role, int(a.look), who.scale.x)
			if follows: who.halt()
			elif a.get("place", false):
				who.halt()
				who.position = at     # they were swept there while nobody looked
			else: send(who, at, a.get("run", false))
			who.leaving = a.get("vanish", false)
		who.row = a
	_wanted.clear()
	for x in story.open_things(): if x.has("actor"): _wanted[x.actor] = 1


## Those who follow, in their order, along the player's own steps, two abreast. `dt` 0 only sets them down.
func follow(dt: float, at: Vector2) -> void:
	if trail.is_empty() or trail[-1].distance_to(at) > 4.0: trail.append(at)
	if trail.size() > 260: trail = trail.slice(60)
	var line := followers()
	var nook := []      # he has stopped in a thicket: they come in with him
	if trail.size() > 1 and trail[-1].distance_to(at) < 4.0:
		for c in map.get("cover", []): if at.distance_to(Vector2(c[0], c[1])) < float(c[2]): nook = c
	for n in line.size():
		var p := line[n]
		var k := maxi(0, trail.size() - 5 - (n / 2) * 6)
		var want: Vector2 = trail[k]
		var ahead: Vector2 = trail[mini(k + 3, trail.size() - 1)] - want
		var side := want + ahead.normalized().orthogonal() * (8.0 if n % 2 == 0 else -8.0)
		if not solid(side): want = side
		if not nook.is_empty() and p.position.distance_to(at) < 130.0:
			var in_it := Vector2(nook[0], nook[1]) + Vector2.from_angle(n * 2.4) * (float(nook[2]) - 6.0) * sqrt((n + 1.0) / (line.size() + 1.0))
			if not solid(in_it): want = in_it
		if p.position == Vector2.ZERO:
			p.position = settle(at + Vector2.from_angle(n * 2.4) * (18.0 + 4.0 * n))
			continue
		if p.busy or p.goal != Vector2.INF or dt == 0.0: continue
		var gap := p.position.distance_to(want)
		if gap > 60.0 and not clear(p.position, want): send(p, want, true)
		elif gap > 5.0 and (p.position.distance_to(at) > 15.0 or not nook.is_empty()):
			p.shift(glide(p.position, p.position.move_toward(want, minf(150.0, 40.0 + gap * 4.0) * dt)))
	for i in line.size():     # nobody stands in anybody
		for j in i:
			var by := line[i].position - line[j].position
			if by.length() < 11.0 and not line[i].busy: line[i].position = glide(line[i].position, line[i].position + (by.normalized() if by != Vector2.ZERO else Vector2.RIGHT) * 26.0 * dt)


func followers() -> Array[Person]:
	var out: Array[Person] = []
	for id in people: if is_instance_valid(people[id]) and people[id].row.get("follow", false): out.append(people[id])
	return out


# ─────────────────────────── what they do all day ───────────────────────────

## A row with "do" is somebody's round: stops of [x, y, what, seconds, carrying as, facing]. They walk from one to the next, and
## stop for the player when he has come to speak to them.
func _live(dt: float) -> void:
	for id in people:
		if not is_instance_valid(people[id]): continue
		var p: Person = people[id]
		var close := player != Vector2.INF and p.position.distance_to(player) < CLOSE
		if close and p.row.has("hail") and not _hailed.has(id):
			_hailed[id] = 1
			said.emit(p, p.row.hail)
		var stops: Array = p.row.get("do", [])
		if stops.is_empty():
			if p.goal == Vector2.INF and p.act == -1:
				p.act = 0
				if p.row.get("sit", false): p.sit()
				elif p.row.get("lie", false): p.pose = "lie"
				elif p.row.has("pose"): p.pose = p.row.pose
				if p.row.has("face"): p.left = p.row.face == "l"
			continue
		if close and _wanted.has(id):
			if p.pose != "": p.pose = ""
			if p.goal != Vector2.INF and p.act_left < 0.0:
				p.halt()
				p.act = (p.act + stops.size() - 1) % stops.size()     # and takes the same way up again afterwards
				p.act_left = 1.0
			p.face(player)
			continue
		if p.goal != Vector2.INF: continue
		if p.act == -1 or (p.act_left >= 0.0 and p.act_left - dt < 0.0):
			p.act = (p.act + 1) % stops.size()
			p.act_left = -1.0
			p.pose = ""
			p.carry(stops[p.act][4] if stops[p.act].size() > 4 else "")
			send(p, Vector2(stops[p.act][0], stops[p.act][1]), p.row.get("run", false))
		elif p.act_left < 0.0:     # there
			var s: Array = stops[p.act]
			p.act_left = float(s[3])
			p.pose = s[2] if s[2] in ["work", "talk"] else ""
			if s[2] == "sit": p.sit()
			if s.size() > 5: p.left = s[5] == "l"
		else:
			p.act_left -= dt
			if p.pose == "" and stops[p.act][2] in ["work", "talk"]: p.pose = stops[p.act][2]


func _process(dt: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for i in _glow.size():
		if is_instance_valid(_glow[i]): _glow[i].scale.x = _glow[i].scale.y * 1.25 * (1.0 + 0.05 * sin(t * 9.0 + i) + 0.03 * sin(t * 23.0 + i * 2.0))
	var wind := 0.022 if sky.get("falls", "") == "rain" else 0.010
	for sp in _tall: if sp.has_meta("tree"): sp.skew = wind * (sin(t * 0.8 + sp.position.x * 0.01) + 0.4 * sin(t * 2.1 + sp.position.x * 0.03))
	if story: _live(minf(dt, 0.05))
