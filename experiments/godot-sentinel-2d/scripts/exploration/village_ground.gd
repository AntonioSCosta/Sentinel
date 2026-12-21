class_name VillageGround
extends Node2D
## The worn and worked ground of a village (V0.10a): paths, trodden yards, soot and ploughed fields over the meadow the
## MapRenderer2D paints. A coarse mask (one texel per 4 px) is splatted once from the plan; assets/vau/canvas_env_village_ground.gdshader
## breaks its edges into the pack's pixels. Nothing here blocks or slows anyone.

const CELL := 4.0
const PAD := 176.0                 ## the ground outside the map that the camera can show, as in MapRenderer2D.MARGIN
const CROP_CELL := Vector2(16, 18)
enum Crop { GREEN, STUBBLE, BURNT, GRASS }

var _w := 0
var _h := 0
var _mat: ShaderMaterial
var _worn := PackedByteArray()     ## RGB: trodden earth, soot, ploughed soil


func build(plan: Dictionary, look: Dictionary, sky: int, depth: Node2D, grade: Material) -> void:
	var size := Vector2(VillageLayout.W, VillageLayout.H) * VillageLayout.T
	_w = ceili((size.x + PAD * 2.0) / CELL)
	_h = ceili((size.y + PAD * 2.0) / CELL)
	_worn.resize(_w * _h * 3)
	var salt := 0
	for way in plan.paths:
		salt += 1
		_wear(way.points, float(way.width), salt)
	for i in 9:                    # the square: overlapping treading, no drawn circle
		var a := TAU * float(i) / 9.0
		_dab(plan.plaza + Vector2(cos(a) * (30.0 + 18.0 * _h01(i, 1)), 4.0 + sin(a) * (17.0 + 12.0 * _h01(i, 2))), 24.0 + 12.0 * _h01(i, 3), 0, 0.9)
	_dab(plan.plaza + Vector2(0, 2), 17.0, 1, 0.8)
	for i in 7:                    # the smithy floor, black with charcoal towards the hearth
		_dab(plan.forge.at + Vector2(-54.0 + 18.0 * i, 8.0 + 8.0 * _h01(i, 4)), 21.0, 0, 1.0)
		_dab(plan.forge.at + Vector2(-60.0 + 12.0 * i, 14.0 + 8.0 * _h01(i, 5)), 17.0, 1, 0.9 - 0.08 * i)
	for i in 6:
		_dab(plan.granary.at + Vector2(-44.0 + 18.0 * i, 24.0 + 6.0 * _h01(i, 6)), 17.0, 0, 0.8)
		_dab(plan.chief.at + Vector2(-30.0 + 12.0 * i, 36.0), 17.0, 0, 0.75)
	for h in plan.houses:
		_dab(h.px + Vector2(0, 28), 25.0, 0, 0.75)
		if h.burnt:
			for i in 5:
				_dab(h.px + Vector2(-44.0 + 22.0 * i, 14.0 + 16.0 * _h01(i, 7)), 24.0, 1, 1.0)
	if look.mood == "punished":
		for i in 6:
			_dab(plan.granary.at + Vector2(-55.0 + 22.0 * i, 10.0 + 16.0 * _h01(i, 8)), 24.0, 1, 1.0)
	var pen := Rect2(plan.pen.position * VillageLayout.T, plan.pen.size * VillageLayout.T)
	for i in 10:                   # hooves churn the pen most by the trough and the rail
		_dab(pen.position + pen.size * Vector2(0.15 + 0.7 * _h01(i, 9), 0.25 + 0.55 * _h01(i, 10)), 15.0 + 9.0 * _h01(i, 11), 0, 0.7)
	for f: Rect2i in plan.fields + plan.far_fields:
		_plough(Rect2(f.position * VillageLayout.T, f.size * VillageLayout.T))
		_crops(f, look, depth, grade)

	var tex := ImageTexture.create_from_image(Image.create_from_data(_w, _h, false, Image.FORMAT_RGB8, _worn))
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://assets/vau/canvas_env_village_ground.gdshader")
	_mat.set_shader_parameter("worn", tex)
	_mat.set_shader_parameter("extent", Vector4(-PAD, -PAD, _w * CELL, _h * CELL))
	_mat.set_shader_parameter("sky", sky)
	_mat.set_shader_parameter("burnt", 1.0 if look.mood == "punished" else 0.0)
	var quad := Polygon2D.new()
	quad.polygon = PackedVector2Array([Vector2(-PAD, -PAD), Vector2(_w * CELL - PAD, -PAD), Vector2(_w * CELL - PAD, _h * CELL - PAD), Vector2(-PAD, _h * CELL - PAD)])
	quad.material = _mat
	add_child(quad)
	move_child(quad, 0)


## Keeps the cloud shadows in step with the renderer's.
func set_time(t: float) -> void:
	_mat.set_shader_parameter("time", t)


## How trodden the ground is at p, 0..1.
func worn_at(p: Vector2) -> float:
	return _at(p, 0)


static func _h01(a: int, b: int) -> float:
	return VillageLayout.hash01(a, b, 911)


## Treads one path: overlapping steps whose width and line wander, thinning at the far end.
func _wear(points: Array, width: float, salt: int) -> void:
	var walked := 0.0
	for i in range(1, points.size()):
		var a: Vector2 = points[i - 1]
		var b: Vector2 = points[i]
		var n := maxi(1, ceili(a.distance_to(b) / 4.0))
		var side := (b - a).normalized().orthogonal()
		for k in n:
			walked += a.distance_to(b) / float(n)
			var slow := sin(walked * 0.031 + salt * 1.7) * 0.6 + sin(walked * 0.083 + salt) * 0.4
			var r := width * (1.0 + 0.26 * slow) * (0.86 + 0.28 * _h01(int(walked), salt))
			_dab(a.lerp(b, float(k) / float(n)) + side * (sin(walked * 0.047 + salt * 2.3) * width * 0.28), r, 0, 1.0)


## Presses a soft round mark into one channel of the mask.
func _dab(p: Vector2, r: float, channel: int, strength: float) -> void:
	var q := (p + Vector2(PAD, PAD)) / CELL
	var rc := r * 1.5 / CELL
	for y in range(maxi(0, floori(q.y - rc)), mini(_h, ceili(q.y + rc) + 1)):
		for x in range(maxi(0, floori(q.x - rc)), mini(_w, ceili(q.x + rc) + 1)):
			var d := Vector2(float(x) + 0.5 - q.x, (float(y) + 0.5 - q.y) * 1.15).length() / rc
			var v := int(255.0 * strength * clampf((1.0 - d) * 1.5, 0.0, 1.0))
			var at := (y * _w + x) * 3 + channel
			if v > _worn[at]:
				_worn[at] = v


## A hand-ploughed plot: its corners rounded and its sides bowed by the ox turning, never a rectangle.
func _plough(r: Rect2) -> void:
	var c := r.get_center()
	for y in _h:
		var wy := (float(y) + 0.5) * CELL - PAD
		if wy < r.position.y - 16.0 or wy > r.end.y + 16.0:
			continue
		for x in range(int((r.position.x - 20.0 + PAD) / CELL), int((r.end.x + 20.0 + PAD) / CELL)):
			var wx := (float(x) + 0.5) * CELL - PAD
			var u := absf(wx - c.x + sin(wy * 0.045 + c.x) * 9.0) / (r.size.x * 0.5)
			var v := absf(wy - c.y + sin(wx * 0.033 + c.y) * 7.0) / (r.size.y * 0.5)
			var d := pow(pow(u, 3.4) + pow(v, 3.4), 1.0 / 3.4)
			var at := (y * _w + x) * 3 + 2
			_worn[at] = maxi(_worn[at], int(255.0 * clampf((1.12 - d) * 4.0, 0.0, 1.0)))


func _at(p: Vector2, channel: int) -> float:
	var x := clampi(int((p.x + PAD) / CELL), 0, _w - 1)
	var y := clampi(int((p.y + PAD) / CELL), 0, _h - 1)
	return float(_worn[(y * _w + x) * 3 + channel]) / 255.0


## Standing barley in the worked part of a plot, stubble where nobody sowed, black stalks where Rome burnt it.
func _crops(f: Rect2i, look: Dictionary, depth: Node2D, grade: Material) -> void:
	var r := Rect2(f.position * VillageLayout.T, f.size * VillageLayout.T)
	var rows := int(r.size.y / 11.0)
	for j in rows + 1:
		var row := _Row.new()
		row.material = grade
		row.position = Vector2(0, r.position.y + 6.0 + float(j) * 11.0)
		var x := r.position.x - 6.0
		var i := 0
		while x < r.end.x + 8.0:
			var p := Vector2(x + (_h01(i, j + f.position.x) - 0.5) * 6.0, (_h01(i, j * 3 + f.position.y) - 0.5) * 4.0 + sin(x * 0.05 + float(j)) * 2.0)
			var world_p := row.position + p
			var kind := Crop.GREEN
			var gap := 0.12
			if look.mood == "punished":
				kind = Crop.BURNT
				gap = 0.55
			elif (r.end.x - x) / r.size.x > float(look.planted) + 0.12 * sin(float(j) * 1.9):
				kind = Crop.STUBBLE
				gap = 0.45
			if _at(world_p, 2) > 0.75 and _at(world_p, 0) < 0.3 and _h01(i * 7 + j, f.position.x * 5 + j) > gap:
				row.tufts.append([p, kind, int(_h01(i, j + 40) * 4.0) % 4])
			x += 7.0
			i += 1
		if not row.tufts.is_empty():
			depth.add_child(row)


## One furrow: sorted by its own line, so a person walks between the rows.
class _Row extends Node2D:
	const TEX := preload("res://assets/vau/v_crops.png")
	var tufts: Array = []          ## [offset, crop, variant]
	func _draw() -> void:
		for t in tufts:
			draw_texture_rect_region(TEX, Rect2((t[0] - Vector2(CROP_CELL.x * 0.5, CROP_CELL.y - 1.0)).round(), CROP_CELL),
				Rect2(Vector2(t[2], t[1]) * CROP_CELL, CROP_CELL))
