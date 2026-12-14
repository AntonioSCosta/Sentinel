class_name MapRenderer2D
extends Node2D
## Draws Eagles' Road with the "O Vau" art pack. Every drawn obstacle is read from the simulation's own tile data
## (EaglesRoadMap): the river is the water mask, the cliff walls are the CLIFF_FACE bands, the huts are the blocked
## 3x3 footprints, the ford and the bridge are the FORD and BRIDGE tiles. Nothing here decides where a soldier can walk.
##
## Layers (bottom to top): ground (-10) · preparation props (-2) · depth (0, y-sorted: props AND the soldiers, added by
## BattleRenderer2D) · weather (20).

const SHADOW := preload("res://assets/vau/shadow.png")
const LIGHT := preload("res://assets/vau/light.png")
const GRADE := preload("res://assets/vau/grade.gdshader")
const AtmosphereFx := preload("res://scripts/world/atmosphere_fx.gd")

const TILE := EaglesRoadMap.TILE
const MARGIN := 176.0
const BANK := 14.0                  # width of the river's bank strips, drawn outside the water mask

const TREE_KINDS := {"tree_cork_oak": ["oak", "holm", "copper"], "tree_pine": ["pine", "fir", "pine"]}

## Preparation markers composed from the same pack: [texture, offset, scale]
const PREP_PIECES := {
	"obstruction": [["logs", Vector2(-11, 3), 0.9], ["logs", Vector2(10, 4), 0.9], ["fence", Vector2(-19, -1), 1.0],
		["fence", Vector2(0, -3), 1.0], ["fence", Vector2(19, -1), 1.0]],
	"screen": [["scrub", Vector2(-15, 3), 0.9], ["heather", Vector2(0, -1), 0.9], ["scrub", Vector2(15, 2), 0.9],
		["scrub", Vector2(1, 9), 0.7]],
	"falseTrail": [["basket", Vector2(-7, 2), 1.0], ["jar", Vector2(7, 3), 1.0], ["jar", Vector2(0, -5), 1.0]],
	"slingPosition": [["granite", Vector2(0, 0), 0.55], ["rock", Vector2(-15, 4), 0.6], ["rock", Vector2(14, 3), 0.5]],
	"withdrawalMark": [["rock", Vector2(0, 2), 0.5], ["rock", Vector2(-9, 5), 0.4], ["rock", Vector2(9, 5), 0.4],
		["reed", Vector2(-13, 0), 1.0], ["reed", Vector2(13, 1), 1.0]],
}

class _Painter extends Node2D:
	var cb: Callable
	func _draw() -> void:
		if cb.is_valid():
			cb.call(self)

var map: EaglesRoadMap
var sky := VauArt.SKY_DAY
var depth: Node2D                   # y-sorted: scenery sprites and, via BattleRenderer2D, the soldiers
var ground: _Painter
var prep_layer: Node2D
var fx: Node2D
var grade := ShaderMaterial.new()

var _t := 0.0
var _canopies: Array = []           # [Sprite2D, Rect2]
var _wind: Array = []               # [Sprite2D, phase, amplitude]
var _glows: Array = []              # Sprite2D with additive blend
var _prep_nodes := {}
var _fade_clock := 0.0
var _river: Array = []              # per row: [centre x, width] of the smoothed water mask
var _has_water := false             # imported maps may have no river at all
var _ford_rect := Rect2()
var _bridge_rect := Rect2()
var _faces: Array[Dictionary] = []  # cliff wall segments {x, y, w, h}
var _stairs: Array[Rect2] = []
var _trail_runs: Array[PackedVector2Array] = []
var _rng := RandomNumberGenerator.new()
var _house_pos: Array[Vector2] = []
var ruin_layer: _Painter
var _ruin_walls: Array = []
var _ruin_footings: Array = []
var _ruin_hearths: Array = []

func setup(p_map: EaglesRoadMap) -> void:
	map = p_map
	_rng.seed = 147
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	grade.shader = GRADE
	grade.set_shader_parameter("sky", sky)

	ground = _Painter.new()
	ground.name = "Ground"
	ground.z_index = -10
	ground.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	ground.material = grade
	ground.cb = _paint_ground
	add_child(ground)

	prep_layer = Node2D.new()
	prep_layer.name = "PrepLayer"
	prep_layer.z_index = -2
	add_child(prep_layer)

	# Provisional ruin masonry is drawn above the ground and below props and soldiers. Astra replaces it later.
	ruin_layer = _Painter.new()
	ruin_layer.name = "RuinMasonry"
	ruin_layer.z_index = -1
	ruin_layer.cb = _paint_ruins
	add_child(ruin_layer)

	depth = Node2D.new()
	depth.name = "Depth"
	depth.y_sort_enabled = true
	add_child(depth)

	_scan_terrain()
	_build_scenery()

	fx = AtmosphereFx.new()
	fx.name = "Weather"
	fx.z_index = 20
	fx.map_renderer = self
	add_child(fx)
	set_sky(sky)

func set_sky(value: int) -> void:
	sky = clampi(value, 0, 2)
	grade.set_shader_parameter("sky", sky)
	for g in _glows:
		var gl: Sprite2D = g[0]
		var on_day: float = [0.17, 0.43, 0.98][sky]
		gl.set_meta("base", on_day)
	if fx != null:
		fx.queue_redraw()

func get_time() -> float:
	return _t

# ───────────────────────────── terrain scan (simulation data -> drawable shapes) ─────────────────────────────

func _scan_terrain() -> void:
	_has_water = false
	var rows := EaglesRoadMap.H_TILES
	var raw_c: Array[float] = []
	var raw_w: Array[float] = []
	for ty in rows:
		var lo := 999
		var hi := -1
		for tx in EaglesRoadMap.W_TILES:
			var tk := map.tile_kind(tx, ty)
			if tk == EaglesRoadMap.TileKind.WATER or tk == EaglesRoadMap.TileKind.FORD or tk == EaglesRoadMap.TileKind.BRIDGE:
				_has_water = true
				lo = mini(lo, tx)
				hi = maxi(hi, tx)
		if hi < 0:
			raw_c.append(raw_c[raw_c.size() - 1] if not raw_c.is_empty() else 0.0)
			raw_w.append(0.0)
		else:
			raw_c.append((float(lo + hi + 1) * 0.5) * TILE)
			raw_w.append(float(hi - lo + 1) * TILE)
	_river.clear()
	# raw_c/raw_w describe each row's blocked water interval. The drawn water is the part shared by the row and its
	# two neighbours, shrunk by a pixel, so the polygon between rows lies inside the blocked tiles everywhere.
	for ty in rows:
		var lo := -1e9
		var hi := 1e9
		for k in range(-1, 2):
			var j := clampi(ty + k, 0, rows - 1)
			lo = maxf(lo, raw_c[j] - raw_w[j] * 0.5)
			hi = minf(hi, raw_c[j] + raw_w[j] * 0.5)
		if hi - lo < 6.0:
			lo = raw_c[ty] - raw_w[ty] * 0.5
			hi = raw_c[ty] + raw_w[ty] * 0.5
		_river.append([(lo + hi) * 0.5, maxf(hi - lo - 2.0, 4.0)])

	var ford_min := Vector2(1e9, 1e9)
	var ford_max := Vector2(-1e9, -1e9)
	var br_min := Vector2(1e9, 1e9)
	var br_max := Vector2(-1e9, -1e9)
	for ty in rows:
		for tx in EaglesRoadMap.W_TILES:
			var tk := map.tile_kind(tx, ty)
			var p := Vector2(tx * TILE, ty * TILE)
			if tk == EaglesRoadMap.TileKind.FORD:
				ford_min = ford_min.min(p)
				ford_max = ford_max.max(p + Vector2(TILE, TILE))
			elif tk == EaglesRoadMap.TileKind.BRIDGE:
				br_min = br_min.min(p)
				br_max = br_max.max(p + Vector2(TILE, TILE))
			elif tk == EaglesRoadMap.TileKind.STAIRS:
				_stairs.append(Rect2(p, Vector2(TILE, TILE)))
	if ford_max.x > ford_min.x:
		_ford_rect = Rect2(ford_min, ford_max - ford_min)
	if br_max.x > br_min.x:
		_bridge_rect = Rect2(br_min, br_max - br_min)

	# Cliff walls: every vertical run of CLIFF_FACE tiles is a band; neighbouring columns with the same band form one wall.
	_faces.clear()
	var open_walls := {}            # "lo:hi" -> index into _faces being extended
	for tx in EaglesRoadMap.W_TILES + 1:
		var bands: Array[Vector2i] = []
		if tx < EaglesRoadMap.W_TILES:
			bands = _face_bands(tx)
		var still := {}
		for band in bands:
			var key := "%d:%d" % [band.x, band.y]
			if open_walls.has(key):
				var f: Dictionary = _faces[open_walls[key]]
				f["w"] = (tx * TILE) - int(f["x"]) + TILE
				still[key] = open_walls[key]
			else:
				_faces.append({"x": tx * TILE, "y": band.x * TILE, "w": TILE, "h": (band.y - band.x + 1) * TILE})
				still[key] = _faces.size() - 1
		open_walls = still

	# Goat trails: authored polylines from an imported scenario, or the built-in heuristic for the Eagles' Road map.
	_trail_runs.clear()
	if not map.trail_waypoints.is_empty():
		for run in map.trail_waypoints:
			_trail_runs.append(run)
	else:
		var north := PackedVector2Array()
		var south := PackedVector2Array()
		for ttx in EaglesRoadMap.W_TILES:
			for tty in EaglesRoadMap.H_TILES:
				if map.tile_kind(ttx, tty) == EaglesRoadMap.TileKind.GOAT_TRAIL:
					var c := map.tile_to_world(ttx, tty)
					if tty < 20:
						north.append(c)
					else:
						south.append(c)
		_trail_runs.append(north)
		_trail_runs.append(south)

## Vertical runs of CLIFF_FACE tiles in a column, as (first row, last row).
func _face_bands(tx: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var lo := -1
	for ty in EaglesRoadMap.H_TILES + 1:
		var face := ty < EaglesRoadMap.H_TILES and map.tile_kind(tx, ty) == EaglesRoadMap.TileKind.CLIFF_FACE
		if face and lo < 0:
			lo = ty
		elif not face and lo >= 0:
			out.append(Vector2i(lo, ty - 1))
			lo = -1
	return out

# ───────────────────────────── ground ─────────────────────────────

func _paint_ground(c: CanvasItem) -> void:
	var meadow := VauArt.tex("meadow")
	var full := Rect2(-MARGIN, -MARGIN, EaglesRoadMap.W_PX + MARGIN * 2.0, EaglesRoadMap.H_PX + MARGIN * 2.0)
	c.draw_texture_rect(meadow, full, true)

	# High ground (tier 2) is a little brighter and warmer than the valley floor.
	for ty in EaglesRoadMap.H_TILES:
		var run_start := -1
		for tx in EaglesRoadMap.W_TILES + 1:
			var high := tx < EaglesRoadMap.W_TILES and map.elev[map.idx(tx, ty)] == 2
			if high and run_start < 0:
				run_start = tx
			elif not high and run_start >= 0:
				c.draw_rect(Rect2(run_start * TILE, ty * TILE, (tx - run_start) * TILE, TILE), Color(1.0, 0.95, 0.62, 0.11), true)
				# soft ends where the high ground runs out sideways (a gentle slope, not a wall)
				for k in 4:
					var a := 0.11 * (1.0 - float(k + 1) / 5.0)
					if run_start > 0:
						c.draw_rect(Rect2(run_start * TILE - float(k + 1) * 4.0, ty * TILE, 4.0, TILE), Color(1.0, 0.95, 0.62, a), true)
					if tx < EaglesRoadMap.W_TILES:
						c.draw_rect(Rect2(tx * TILE + float(k) * 4.0, ty * TILE, 4.0, TILE), Color(1.0, 0.95, 0.62, a), true)
				run_start = -1
	# The strip beyond the map edge continues the nearest row/column tier.
	c.draw_rect(Rect2(-MARGIN, -MARGIN, full.size.x, MARGIN + 144.0), Color(1.0, 0.95, 0.62, 0.11), true)

	for run in _trail_runs:
		if run.size() > 1:
			_ribbon(c, run, VauArt.tex("trail"), 17.0, false)
	_ribbon(c, map.road_waypoints, VauArt.tex("road"), 46.0, false, 13.0)
	if _has_water:
		_paint_river(c)
	if _ford_rect.size.x > 0.0:
		var ford := VauArt.tex("ford")
		var dst := _ford_rect.grow_individual(2.0, 0.0, 2.0, 0.0)
		var src := Rect2(Vector2((ford.get_width() - dst.size.x) * 0.5, (ford.get_height() - dst.size.y) * 0.5), dst.size)
		c.draw_texture_rect_region(ford, dst, src)
	if _bridge_rect.size.x > 0.0:
		_paint_bridge(c)
	for r in _stairs:
		_paint_stairs(c, r)

## Textured ribbon along a polyline. `width` is the visible width; `edge` > 0 keeps the texture's ragged edges
## (the middle of the texture is repeated, so any width keeps 1:1 pixels).
func _ribbon(c: CanvasItem, pts: PackedVector2Array, tex: Texture2D, width: float, vertical: bool, edge := 0.0) -> void:
	var th := float(tex.get_height())
	var tw := float(tex.get_width())
	var dist := 0.0
	for i in range(1, pts.size()):
		var a := pts[i - 1]
		var b := pts[i]
		var seg := a.distance_to(b)
		if seg < 0.01:
			continue
		var dir := (b - a) / seg
		var nrm := Vector2(-dir.y, dir.x)
		var u0 := dist / tw
		var u1 := (dist + seg) / tw
		dist += seg
		if edge <= 0.0:
			var v0 := 0.5 - width / th * 0.5
			var v1 := 0.5 + width / th * 0.5
			_quad(c, a - nrm * width * 0.5, b - nrm * width * 0.5, b + nrm * width * 0.5, a + nrm * width * 0.5,
				Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1), tex)
		else:
			# three bands: ragged edge, repeated middle, ragged edge
			var inner := width - edge * 2.0
			var m0 := 0.5 - inner / th * 0.5
			var m1 := 0.5 + inner / th * 0.5
			var e := edge / th
			var h := width * 0.5
			_quad(c, a - nrm * h, b - nrm * h, b - nrm * (h - edge), a - nrm * (h - edge),
				Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, e), Vector2(u0, e), tex)
			_quad(c, a - nrm * (h - edge), b - nrm * (h - edge), b + nrm * (h - edge), a + nrm * (h - edge),
				Vector2(u0, m0), Vector2(u1, m0), Vector2(u1, m1), Vector2(u0, m1), tex)
			_quad(c, a + nrm * (h - edge), b + nrm * (h - edge), b + nrm * h, a + nrm * h,
				Vector2(u0, 1.0 - e), Vector2(u1, 1.0 - e), Vector2(u1, 1.0), Vector2(u0, 1.0), tex)

func _quad(c: CanvasItem, p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2,
		u0: Vector2, u1: Vector2, u2: Vector2, u3: Vector2, tex: Texture2D) -> void:
	c.draw_polygon(PackedVector2Array([p0, p1, p2, p3]), PackedColorArray([Color.WHITE]),
		PackedVector2Array([u0, u1, u2, u3]), tex)

func _paint_river(c: CanvasItem) -> void:
	var tex := VauArt.tex("river")
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	var bank_u := BANK / tw
	for ty in range(0, EaglesRoadMap.H_TILES):
		var info: Array = _river[ty]
		var cx: float = info[0]
		var w: float = info[1]
		var next: Array = _river[mini(ty + 1, EaglesRoadMap.H_TILES - 1)]
		var cx2: float = next[0]
		var w2: float = next[1]
		var y0 := float(ty) * TILE
		var y1 := y0 + TILE
		if ty == 0:
			y0 -= MARGIN
		if ty == EaglesRoadMap.H_TILES - 1:
			y1 += MARGIN
			cx2 = cx
			w2 = w
		var v0 := y0 / th
		var v1 := y1 / th
		var l0 := cx - w * 0.5
		var r0 := cx + w * 0.5
		var l1 := cx2 - w2 * 0.5
		var r1 := cx2 + w2 * 0.5
		# bank strips (ragged edge texture), water (middle of the texture), bank strips
		_river_quad(c, tex, Vector2(l0 - BANK, y0), Vector2(l0, y0), Vector2(l1, y1), Vector2(l1 - BANK, y1),
			0.0, bank_u, v0, v1)
		var half_u := minf(w, w2) * 0.5 / tw
		_river_quad(c, tex, Vector2(l0, y0), Vector2(r0, y0), Vector2(r1, y1), Vector2(l1, y1),
			0.5 - half_u, 0.5 + half_u, v0, v1)
		_river_quad(c, tex, Vector2(r0, y0), Vector2(r0 + BANK, y0), Vector2(r1 + BANK, y1), Vector2(r1, y1),
			1.0 - bank_u, 1.0, v0, v1)

func _river_quad(c: CanvasItem, tex: Texture2D, p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2,
		ua: float, ub: float, v0: float, v1: float) -> void:
	_quad(c, p0, p1, p2, p3, Vector2(ua, v0), Vector2(ub, v0), Vector2(ub, v1), Vector2(ua, v1), tex)

func _paint_bridge(c: CanvasItem) -> void:
	var tex := VauArt.tex("bridge")
	var span := _bridge_rect.grow_individual(10.0, 0.0, 10.0, 0.0)
	var h := float(tex.get_height())
	var dst := Rect2(span.position.x, span.get_center().y - h * 0.5, span.size.x, h)
	var src := Rect2(0, 0, minf(span.size.x, float(tex.get_width())), h)
	c.draw_texture_rect_region(tex, dst, src)

func _paint_stairs(c: CanvasItem, r: Rect2) -> void:
	# granite steps cut into the slope: lit tread, shaded riser, dark side walls
	var tread := [Color("b9b3a2"), Color("aaa493")]
	var riser := Color("7d786b")
	var dark := Color("56524a")
	for i in 4:
		var y := r.position.y + float(i) * 4.0
		c.draw_rect(Rect2(r.position.x + 1.0, y, r.size.x - 2.0, 3.0), tread[i % 2], true)
		c.draw_rect(Rect2(r.position.x + 1.0, y + 3.0, r.size.x - 2.0, 1.0), riser, true)
	c.draw_rect(Rect2(r.position.x, r.position.y, 1.0, r.size.y), dark, true)
	c.draw_rect(Rect2(r.end.x - 1.0, r.position.y, 1.0, r.size.y), dark, true)

# ───────────────────────────── scenery ─────────────────────────────

func _sprite(parent: Node, id: String, p: Vector2, k := 1.0) -> Sprite2D:
	var sp := Sprite2D.new()
	sp.texture = VauArt.tex(id)
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sp.position = p
	sp.scale = Vector2.ONE * k
	parent.add_child(sp)
	return sp

## A standing prop: sprite in the depth layer (origin = base), soft shadow on the ground.
func _prop(id: String, p: Vector2, k: float, kind := "") -> Sprite2D:
	var tex := VauArt.tex(id)
	var w := float(tex.get_width()) * k
	var h := float(tex.get_height()) * k
	var tree := kind == "tree"
	var shadow := _sprite(ground, "shadow", p + Vector2(w * 0.13, -h * 0.075))
	shadow.scale = Vector2(w * (1.64 if tree else 1.24) / 128.0, w * 0.51 / 64.0)
	shadow.modulate.a = 0.77 if tree else 0.6
	var sp := _sprite(depth, id, p, k)
	sp.material = grade
	sp.offset.y = -float(tex.get_height()) * 0.5
	if kind in ["tree", "shrub", "rock"]:
		sp.flip_h = _rng.randf() < 0.5
	if tree or kind == "shrub":
		sp.modulate = Color.WHITE.darkened(_rng.randf_range(0.0, 0.14))
		_wind.append([sp, _rng.randf() * 6.0, 0.015 if tree else 0.042])
	if tree:
		_canopies.append([sp, Rect2(p - Vector2(w * 0.44, h * 0.91), Vector2(w * 0.88, h * 0.91))])
	return sp

func _build_scenery() -> void:
	# 1) everything the simulation knows about
	for p: Dictionary in map.props:
		var kind: String = p["kind"]
		var pos: Vector2 = p["pos"]
		var tile: Vector2i = p["tile"]
		var h := map._hash(tile.x, tile.y, 5)
		if TREE_KINDS.has(kind):
			var ids: Array = TREE_KINDS[kind]
			_prop(ids[int(h * 3.0) % 3], pos + Vector2(0, 6), 0.52 + h * 0.2, "tree")
		elif kind == "bush_heather":
			_prop("heather" if h < 0.55 else "scrub", pos + Vector2(0, 4), 0.62 + h * 0.3, "shrub")
		elif kind == "boulder_granite":
			_prop("granite", pos + Vector2(0, 6), 0.46 + h * 0.1, "rock")
		elif kind == "roundhouse":
			var hut := _prop("hut", pos + Vector2(0, 22), 0.66)
			_house_pos.append(pos + Vector2(0, 8))
			hut.set_meta("house", true)
		elif kind == "ruin_hut":
			# The two least-damaged houses. Desaturated, no hearth light, stones fallen at the base.
			var hut := _prop("hut", pos + Vector2(0, 22), 0.56)
			hut.modulate = Color(0.64, 0.62, 0.57)
			for i in 2:
				var hut_angle := h * 3.0 + float(i) * 2.4
				_prop("bluff", pos + Vector2(cos(hut_angle) * 22.0, sin(hut_angle) * 11.0 + 15.0), 0.16, "rock").modulate = Color(0.78, 0.76, 0.69)
		elif kind == "ruin_footing":
			# A broken ring of masonry: the footprint of a roundhouse, not a standing hut.
			_ruin_footings.append([pos, 18.0 + h * 4.0, h])
			var floor_shadow := _sprite(ground, "shadow", pos + Vector2(0, 8))
			floor_shadow.scale = Vector2(0.24, 0.12)
			floor_shadow.modulate = Color(0.2, 0.18, 0.15, 0.65)
			for i in 3:
				var rubble_angle := h * 4.0 + float(i) * 2.1
				_prop("granite", pos + Vector2(cos(rubble_angle) * 13.0, sin(rubble_angle) * 8.0 + 10.0), 0.18, "rock").modulate = Color(0.7, 0.68, 0.62)
		elif kind == "ruin_wall":
			# A collapsed wall line, drawn as broken masonry rather than natural boulders.
			_ruin_walls.append([pos + Vector2(0, 7), float(p.get("rot", 0.0)), 34.0, h])
		elif kind == "ruin_gate":
			# Two standing gate posts with a fallen lintel between them.
			var gate_rot := float(p.get("rot", 0.0))
			var gate_dir := Vector2(cos(gate_rot), sin(gate_rot))
			for side in [-1.0, 1.0]:
				var post := _prop("bluff", pos + gate_dir * (side * 13.0) + Vector2(0, 10.0), 0.22, "rock")
				post.rotation = gate_rot
				post.modulate = Color(0.72, 0.7, 0.64)
			var lintel := _prop("logs", pos + Vector2(0, 9.0), 0.34, "")
			lintel.rotation = gate_rot + 0.12
			lintel.modulate = Color(0.58, 0.55, 0.48)
		elif kind == "ruin_tower":
			_prop("bluff", pos + Vector2(0, 14), 0.52, "rock")
			for i in 3:
				var tower_angle := TAU * float(i) / 3.0 + 0.4
				_prop("granite", pos + Vector2(cos(tower_angle) * 17.0, sin(tower_angle) * 10.0 + 11.0), 0.3, "rock")
		elif kind == "ruin_hearth":
			_ruin_hearths.append([pos + Vector2(0, 6), 12.0])
	# 2) cliff walls
	for f: Dictionary in _faces:
		_build_wall(f)
	# 3) river banks: reeds and stones that sit on the passable bank tiles, never in the water
	for ty in (range(1, EaglesRoadMap.H_TILES - 1, 2) if _has_water else []):
		var info: Array = _river[ty]
		var cx: float = info[0]
		var w: float = info[1]
		var wy := float(ty) * TILE + 8.0
		if _on_road_or_bridge(Vector2(cx, wy)):
			continue
		for side in [-1.0, 1.0]:
			var bx: float = cx + side * (w * 0.5 + BANK + _rng.randf_range(2.0, 16.0))
			if not map.passable(Vector2(bx, wy)):
				continue
			var pick := _rng.randi_range(0, 3)
			_prop(["reed", "rock", "granite", "scrub"][pick], Vector2(bx, wy), _rng.randf_range(0.3, 0.55), "shrub" if pick in [0, 3] else "rock")
	# 4) the border of the valley: a wall of trees outside the playable area
	for i in 90:
		var side := i % 4
		var q := Vector2.ZERO
		match side:
			0: q = Vector2(_rng.randf_range(-150.0, EaglesRoadMap.W_PX + 150.0), _rng.randf_range(-130.0, -6.0))
			1: q = Vector2(_rng.randf_range(-150.0, EaglesRoadMap.W_PX + 150.0), _rng.randf_range(EaglesRoadMap.H_PX + 8.0, EaglesRoadMap.H_PX + 150.0))
			2: q = Vector2(_rng.randf_range(-150.0, -6.0), _rng.randf_range(-130.0, EaglesRoadMap.H_PX + 150.0))
			_: q = Vector2(_rng.randf_range(EaglesRoadMap.W_PX + 6.0, EaglesRoadMap.W_PX + 150.0), _rng.randf_range(-130.0, EaglesRoadMap.H_PX + 150.0))
		var trees := ["oak", "holm", "pine", "fir", "copper", "poplar"]
		_prop(trees[_rng.randi_range(0, 5)], q, _rng.randf_range(0.6, 1.0), "tree")
	# 5) small ground clutter on open meadow (never on road, water, stairs or blocked tiles)
	var placed := 0
	var tries := 0
	while placed < 150 and tries < 1500:
		tries += 1
		var q := Vector2(_rng.randf_range(20.0, EaglesRoadMap.W_PX - 20.0), _rng.randf_range(20.0, EaglesRoadMap.H_PX - 20.0))
		var t := map.world_to_tile(q)
		var tk := map.tile_kind(t.x, t.y)
		if not (tk in [EaglesRoadMap.TileKind.GRASS, EaglesRoadMap.TileKind.MEADOW, EaglesRoadMap.TileKind.HIGH_GRASS, EaglesRoadMap.TileKind.HEATHER]):
			continue
		if not map.passable(q):
			continue
		placed += 1
		var pick2 := placed % 3
		_prop(["heather", "rock", "scrub"][pick2], q, _rng.randf_range(0.22, 0.42), "shrub" if pick2 != 1 else "rock")
	# 6) hearths
	for i in _house_pos.size():
		var hp := _house_pos[i]
		_glow(hp + Vector2(10, -2), 0.48, -1)
	var hamlet := Vector2(54.5 * TILE, 5.5 * TILE)
	var fire := _prop("fire", hamlet, 1.0)
	fire.set_meta("fire", true)
	_glow(hamlet - Vector2(0, 8), 1.23, 0)

func _on_road_or_bridge(p: Vector2) -> bool:
	var t := map.world_to_tile(p)
	var tk := map.tile_kind(t.x, t.y)
	return tk in [EaglesRoadMap.TileKind.ROAD, EaglesRoadMap.TileKind.ROAD_COBBLE, EaglesRoadMap.TileKind.FORD,
		EaglesRoadMap.TileKind.BRIDGE, EaglesRoadMap.TileKind.GOAT_TRAIL]

## One wall segment of the CLIFF_FACE band. Only the rock face of the sprite is used (its grassy top is the passable
## CLIFF_TOP row); the sprite sorts at the top edge of the band so soldiers below it stand in front.
func _build_wall(f: Dictionary) -> void:
	var tex := VauArt.tex("cliff")
	var wall_h: float = f["h"]
	var x: float = f["x"]
	var seg_w: float = f["w"]
	var n := maxi(1, ceili(seg_w / 112.0))
	var piece := seg_w / float(n)
	var src_h := minf(wall_h, float(tex.get_height()))
	for i in n:
		var sp := Sprite2D.new()
		sp.texture = tex
		sp.centered = false
		sp.region_enabled = true
		var sw := minf(piece, float(tex.get_width()))
		# a few extra pixels of the grassy lip above the face; the sort origin stays at the top of the band
		var lip := 7.0
		sp.region_rect = Rect2((float(tex.get_width()) - sw) * 0.5, float(tex.get_height()) - src_h - lip, sw, src_h + lip)
		sp.offset = Vector2(0.0, -lip)
		sp.position = Vector2(x + piece * float(i), float(f["y"]) + 1.0)
		sp.flip_h = (i + int(x / TILE)) % 2 == 1
		sp.material = grade
		depth.add_child(sp)
		# the sorting origin is the sprite position (top of the band), so counter the 1 px nudge on the base shadow
	# face base shadow, on the ground
	var dark := _sprite(ground, "shadow", Vector2(x + seg_w * 0.5, float(f["y"]) + wall_h + 2.0))
	dark.scale = Vector2(seg_w / 128.0 * 1.1, 0.22)
	dark.modulate.a = 0.45

func _glow(p: Vector2, k: float, index: int) -> void:
	var sp := _sprite(fx if fx != null else self, "light", p, k)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	sp.material = mat
	sp.set_meta("index", index)
	_glows.append([sp, index])

# ───────────────────────────── preparations ─────────────────────────────

## Places or clears the scenery of the active G4 ambush preparations.
func sync_preparations(active_preps: Dictionary) -> void:
	for k in _prep_nodes.keys():
		if not active_preps.has(k):
			if is_instance_valid(_prep_nodes[k]):
				_prep_nodes[k].queue_free()
			_prep_nodes.erase(k)
	for anchor_id in active_preps:
		if _prep_nodes.has(anchor_id):
			continue
		var anc: Dictionary = active_preps[anchor_id]
		var root := Node2D.new()
		root.position = anc["pos"]
		var pieces: Array = PREP_PIECES.get(str(anc["kind"]), PREP_PIECES["obstruction"])
		for pc: Array in pieces:
			var id: String = pc[0]
			var off: Vector2 = pc[1]
			var sp := _sprite(root, id, off, float(pc[2]))
			sp.offset.y = -float(sp.texture.get_height()) * 0.5
		depth.add_child(root)
		_prep_nodes[anchor_id] = root

## One dry-stone block. Rotation follows the wall; the light top edge makes the course readable.
func _ruin_stone(c: CanvasItem, p: Vector2, angle: float, w: float, h: float, tone: float) -> void:
	c.draw_set_transform(p + Vector2(0, 2.0), angle, Vector2.ONE)
	c.draw_rect(Rect2(-w * 0.5, -h * 0.5, w, h), Color(0.12, 0.11, 0.09, 0.4))
	c.draw_set_transform(p, angle, Vector2.ONE)
	var base := Color(0.48 + tone, 0.46 + tone, 0.4 + tone)
	c.draw_rect(Rect2(-w * 0.5, -h * 0.5, w, h), base)
	c.draw_line(Vector2(-w * 0.5 + 1, -h * 0.5), Vector2(w * 0.5 - 1, -h * 0.5), Color(0.7, 0.67, 0.58), 1.0)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## Provisional masonry: broken wall courses and footings drawn with stone blocks. No collision, no gameplay.
func _paint_ruins(c: CanvasItem) -> void:
	for ring in _ruin_footings:
		var ring_centre: Vector2 = ring[0]
		var ring_radius: float = ring[1]
		var phase: float = ring[2]
		for segment in [[-0.1, 1.3], [1.75, 3.25], [3.7, 5.1]]:
			var a0: float = float(segment[0]) + phase
			var a1: float = float(segment[1]) + phase
			for i in 5:
				var t := float(i) / 4.0
				var angle := lerpf(a0, a1, t)
				var p := ring_centre + Vector2(cos(angle) * ring_radius, sin(angle) * ring_radius * 0.62)
				_ruin_stone(c, p, angle + PI * 0.5, 8.0, 4.5, sin(float(i) * 2.7 + phase) * 0.035)
	for wall in _ruin_walls:
		var origin: Vector2 = wall[0]
		var rot: float = wall[1]
		var wall_length: float = wall[2]
		var seed: float = wall[3]
		var dir := Vector2(cos(rot), sin(rot))
		for i in 4:
			var mid := origin + dir * ((float(i) - 1.5) * 9.0 + (seed - 0.5) * 3.0)
			_ruin_stone(c, mid, rot, wall_length * 0.22, 5.0, sin(float(i) * 3.1 + seed) * 0.04)
	for hearth in _ruin_hearths:
		var hearth_centre: Vector2 = hearth[0]
		var hearth_radius: float = hearth[1]
		c.draw_set_transform(hearth_centre, 0.0, Vector2(1.0, 0.62))
		c.draw_circle(Vector2.ZERO, hearth_radius * 0.72, Color(0.14, 0.12, 0.1, 0.92))
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		for i in 9:
			if i == 4:
				continue
			var hearth_angle := TAU * float(i) / 9.0
			var hp := hearth_centre + Vector2(cos(hearth_angle) * hearth_radius, sin(hearth_angle) * hearth_radius * 0.62)
			_ruin_stone(c, hp, hearth_angle + PI * 0.5, 6.0, 4.0, 0.02)

# ───────────────────────────── per-frame ─────────────────────────────

## Wind, hearth flicker and the fade of tree crowns above soldiers standing beneath them.
func update_visuals(dt: float, unit_positions: Array) -> void:
	_t += dt
	grade.set_shader_parameter("time", _t)
	for item in _wind:
		var sp: Sprite2D = item[0]
		sp.skew = sin(_t * 1.7 + float(item[1])) * float(item[2]) * (2.1 if sky == VauArt.SKY_RAIN else 1.0)
	for g in _glows:
		var gl: Sprite2D = g[0]
		var base: float = [0.17, 0.43, 0.98][sky]
		gl.modulate.a = base + sin(_t * 12.0 + float(g[1])) * 0.05
	_fade_clock += dt
	var recompute := _fade_clock >= 0.066
	if recompute:
		_fade_clock = 0.0
	for pair in _canopies:
		var sp: Sprite2D = pair[0]
		if recompute:
			var rect: Rect2 = pair[1]
			var under := false
			for up in unit_positions:
				if rect.has_point(up):
					under = true
					break
			sp.set_meta("fade", 0.4 if under else 1.0)
		var goal: float = sp.get_meta("fade", 1.0)
		sp.modulate.a = move_toward(sp.modulate.a, goal, dt * 5.0)
	fx.queue_redraw()

func house_positions() -> Array[Vector2]:
	return _house_pos
