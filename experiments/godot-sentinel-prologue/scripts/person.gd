class_name Person
extends Node2D
## One figure of the sheets civil32 and people32: 12 columns (0-7 walk, 8 stands), four looks to a role, 72x56 cells with the
## feet 3 px above the bottom, drawn facing right.

const CELL := Vector2(72, 56)
const CIVIL := ["homem", "mulher", "anciao", "ferreiro", "lavrador", "chefe", "portadora", "carregador", "moleira", "lenhador", "sentado", "pastor", "ovelha"]
const ARMED := ["viriato", "espadeiro", "lanceiro", "fundeiro", "legionario", "velite", "centuriao", "boi", "carroca", "estandarte"]
const WALK := 46.0
const RUN := 92.0

var id := ""
var row: Dictionary = {}      ## the line of the story that put them here
var goal := Vector2.INF
var running := false
var leaving := false          ## gone from the field once there
var left := false
var _row := 0
var _sheet: Texture2D
var _step := 0.0
var _moved := 0.0
var _t := 0.0


func dress(role: String, look: int, size := 1.0) -> void:
	var armed := role in ARMED
	_sheet = load("res://assets/people32.png" if armed else "res://assets/civil32.png")
	_row = (ARMED if armed else CIVIL).find(role) * 4 + look
	scale = Vector2.ONE * size
	_t = float(hash(id) % 100) * 0.1
	queue_redraw()


## Moved from outside (the player, a follower): the feet keep up with the ground covered.
func shift(to: Vector2) -> void:
	var by := to - position
	if absf(by.x) > 0.05: left = by.x < 0.0
	_moved += by.length()
	_step += by.length() / 7.0
	position = to


func _process(dt: float) -> void:
	_t += dt
	if goal != Vector2.INF:
		var by := (goal - position).limit_length((RUN if running else WALK) * dt)
		shift(position + by)
		if position.distance_to(goal) < 1.0:
			goal = Vector2.INF
			if leaving: queue_free()
		elif leaving: modulate.a = clampf(position.distance_to(goal) / 50.0, 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	draw_texture_rect(preload("res://assets/shadow.png"), Rect2(-13, -5, 26, 9), false, Color(1, 1, 1, 0.55))
	var col := int(_step) % 8 if _moved > 0.01 else (11 if int(_t / 2.6) % 3 == 2 and _sheet.resource_path.ends_with("civil32.png") else 8)
	_moved = 0.0
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(-1.0 if left else 1.0, 1.0))
	draw_texture_rect_region(_sheet, Rect2(-36, -53, 72, 56), Rect2(Vector2(col, _row) * CELL, CELL))
