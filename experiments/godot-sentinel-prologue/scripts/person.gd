class_name Person
extends Node2D
## One figure of the sheets civil32 and people32: 12 columns (0-7 walk, 8 stands, 9-10 work or strike, 11 looks round, or lies
## fallen in people32), four looks to a role, 72x56 cells with the feet 3 px above the bottom, drawn facing right.

const CELL := Vector2(72, 56)
const CIVIL := ["homem", "mulher", "anciao", "ferreiro", "lavrador", "chefe", "portadora", "carregador", "moleira", "lenhador", "sentado", "pastor", "ovelha"]
const ARMED := ["viriato", "espadeiro", "lanceiro", "fundeiro", "legionario", "velite", "centuriao", "boi", "carroca", "estandarte"]
const WOMEN := ["mulher", "portadora", "moleira"]
const WALK := 46.0
const RUN := 92.0

var id := ""
var row: Dictionary = {}      ## the line of the story that put them here
var goal := Vector2.INF
var route := PackedVector2Array()     ## the corners on the way to the goal
var running := false
var leaving := false          ## gone from the field once there
var left := false
var pose := ""                ## "" stands or walks, work, talk, lie, wind (about to strike), strike
var limp := false
var busy := false             ## fighting, or in somebody's hands: whoever moves the others leaves them be
var shaking := 0.0            ## seconds of being pulled about
var act := -1                 ## which of the row's stops they are at
var act_left := 0.0
var role := ""
var look := 0
var _own := ["", 0]           ## role and look when not sitting or carrying
var _row := 0
var _sheet: Texture2D
var _step := 0.0
var _moved := 0.0
var _t := 0.0


func dress(p_role: String, p_look: int, size := 1.0) -> void:
	_own = [p_role, p_look]
	_wear(p_role, p_look)
	scale = Vector2.ONE * size
	_t = float(hash(id) % 100) * 0.1


func _wear(p_role: String, p_look: int) -> void:
	role = p_role
	look = p_look
	var armed := role in ARMED
	_sheet = preload("res://assets/people32.png") if armed else preload("res://assets/civil32.png")
	_row = (ARMED if armed else CIVIL).find(role) * 4 + look
	queue_redraw()


## The same person with something else in hand; "" puts them back as they were.
func carry(p_role := "") -> void:
	if p_role == "": _wear(_own[0], _own[1])
	else: _wear(p_role, _own[1])


## Down on the ground, seated or kneeling: how the sheets show tired, hurt or taken people.
func sit() -> void:
	if _own[0] in WOMEN: carry("moleira")
	elif _own[0] in ARMED or _own[0] == "ovelha": pass
	elif int(_own[1]) >= 2: carry("sentado")
	else: carry("carregador" if _own[0] != "pastor" and _own[0] != "anciao" else _own[0])
	pose = "talk" if role == "carregador" else ""      # that one has no seated figure; bent over is the nearest


func up() -> void:
	carry()
	pose = ""


## Moved from outside (the player, a follower): the feet keep up with the ground covered.
func shift(to: Vector2) -> void:
	var by := to - position
	if absf(by.x) > 0.05: left = by.x < 0.0
	_moved += by.length()
	_step += by.length() / 7.0
	position = to


func face(at: Vector2) -> void:
	if absf(at.x - position.x) > 1.0: left = at.x < position.x


func halt() -> void:
	goal = Vector2.INF
	route.clear()


func _process(dt: float) -> void:
	_t += dt
	shaking = maxf(0.0, shaking - dt)
	if goal != Vector2.INF:
		while route.size() > 1 and position.distance_to(route[0]) < 6.0: route.remove_at(0)
		var to := route[0] if route.size() > 1 else goal
		shift(position + (to - position).limit_length((RUN if running else WALK) * dt))
		if position.distance_to(goal) < 1.0:
			halt()
			if leaving: queue_free()
		elif leaving: modulate.a = clampf(position.distance_to(goal) / 50.0, 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	draw_texture_rect(preload("res://assets/shadow.png"), Rect2(-13, -5, 26, 9), false, Color(1, 1, 1, 0.55))
	var armed := role in ARMED
	var col := 8
	if _moved > 0.01: col = int(_step) % 8
	elif pose == "wind": col = 9
	elif pose == "strike": col = 10
	elif pose == "work": col = 9 + int(_t / 0.55) % 2
	elif pose == "talk": col = [8, 9, 8, 10, 9, 8][int(_t / 0.9) % 6]
	elif int(_t / 2.6) % 3 == 2 and not armed: col = 11
	var way := Vector2(-1.0 if left else 1.0, 1.0)
	var at := Vector2.ZERO
	if limp and _moved > 0.01: at.y = [0, 0, 1, 2, 1, 0, 0, 0][int(_step) % 8]
	if shaking > 0.0: at.x = sin(_t * 46.0) * 1.2
	_moved = 0.0
	if pose == "lie":
		if armed: col = 11
		else:      # the sheets have nobody lying down in plain clothes: the standing figure, laid on its side
			draw_set_transform(Vector2(16.0 * way.x, 1.0), -PI * 0.5 * way.x, way)
			draw_texture_rect_region(_sheet, Rect2(-36, -53, 72, 56), Rect2(Vector2(8, _row) * CELL, CELL), Color(0.86, 0.86, 0.9))
			return
	draw_set_transform(at, 0.0, way)
	draw_texture_rect_region(_sheet, Rect2(-36, -53, 72, 56), Rect2(Vector2(col, _row) * CELL, CELL))
