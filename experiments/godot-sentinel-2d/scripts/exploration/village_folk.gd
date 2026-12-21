class_name VillageFolk
extends RefCounted
## One person (or animal) in a village scene: a sprite from the Vau sheets (villagers from civil32), a shadow, a post and a habit.
## Habits are the whole of the village's body language, chosen from VillageLook, never shown as numbers:
##   work    walks a short route between its house, the square and a workplace, pausing at each stop
##   idle    stands, and turns to face the company when it comes close
##   craft   stands at a trade and works at it, and puts the tool down to look when the company comes close
##   retreat keeps its distance: goes to its own doorway when the company nears and stays until it leaves
##   greet   comes out to meet the company and stops a few paces away
## Deterministic: no random draws after construction, the phase is given.

const SPEED := 24.0
const WALK_FPS := 6.0
const CRAFT_STOP := 58.0           ## a craftsman looks up from the work at this distance
const NEAR := 120.0
const RETREAT_AT := 105.0
const RETREAT_OFF := 170.0
const GREET_AT := 170.0
const GREET_STOP := 44.0

var map: EaglesRoadMap
var sprite: Sprite2D
var shadow: Sprite2D
var pos := Vector2.ZERO
var home := Vector2.ZERO
var route: Array = []
var habit := "idle"
var role := "homem"
var facing_left := false
var moving := false
var wait := 0.0
var leg := 0
var anim := 0.0
var retreating := false
var pace := 1.0                    ## no two people walk or work in step
var clock := 0.0
var watching := false


func setup(p_map: EaglesRoadMap, depth: Node2D, ground: Node2D, p_role: String, look: int, p_pos: Vector2, p_habit: String,
		p_route: Array, phase: float, px := 24) -> void:
	map = p_map
	role = p_role
	pos = p_pos
	home = p_pos
	habit = p_habit
	route = p_route
	wait = phase
	clock = phase * 2.7
	pace = 0.86 + 0.07 * float(int(phase * 10.0 + float(look) * 3.0) % 5)
	shadow = Sprite2D.new()
	shadow.texture = VauArt.tex("shadow")
	shadow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	shadow.scale = Vector2(0.17, 0.08) if role != "boi" else Vector2(0.3, 0.12)
	shadow.modulate = Color(0.07, 0.06, 0.05, 0.4)
	ground.add_child(shadow)
	sprite = VauArt.make_person(role, look, px)
	depth.add_child(sprite)
	sync()


func tint(c: Color) -> void:
	sprite.modulate = c


func update(dt: float, player: Vector2) -> void:
	var d := pos.distance_to(player)
	clock += dt * pace
	watching = d < CRAFT_STOP
	var target := Vector2.INF
	var speed := SPEED * pace
	match habit:
		"retreat":
			if d < RETREAT_AT:
				retreating = true
			elif d > RETREAT_OFF:
				retreating = false
			if retreating:
				target = home
				speed = SPEED * 1.5 * pace
			else:
				target = _next_stop(dt)
		"greet":
			if d < GREET_AT and d > GREET_STOP:
				target = player
			elif d <= GREET_STOP:
				target = Vector2.INF
			else:
				target = _next_stop(dt)
		"work":
			target = _next_stop(dt)
		_:
			target = Vector2.INF
	moving = false
	if target != Vector2.INF and pos.distance_to(target) > 1.5:
		var step := (target - pos).normalized() * speed * dt
		if step.length() > pos.distance_to(target):
			step = target - pos
		if map.passable(pos + step):
			pos += step
			moving = true
			if absf(step.x) > 0.01:
				facing_left = step.x < 0.0
			anim += dt * speed / SPEED
	elif (habit == "craft" and watching) or habit == "idle" or d < NEAR or habit in ["greet", "retreat"]:
		if d < NEAR and absf(player.x - pos.x) > 2.0:
			facing_left = player.x < pos.x
	if not moving:
		anim = 0.0
	sync()


## The next waypoint of the route: stand at a stop for a while, then go to the following one.
func _next_stop(dt: float) -> Vector2:
	if route.is_empty():
		return Vector2.INF
	var goal: Vector2 = route[leg % route.size()]
	if pos.distance_to(goal) <= 1.5:
		wait -= dt
		if wait <= 0.0:
			leg += 1
			wait = 2.5 + float((leg * 7) % 4)
		return Vector2.INF
	return goal


func sync() -> void:
	var col := VauArt.FRAME_IDLE
	if moving and role != "boi":
		col = int(anim * WALK_FPS) % 8
	elif habit == "craft" and not watching:
		col = _work_frame()
	elif VauArt.CIVIL_ROW.has(role) and fposmod(clock, 9.0) > 5.5:
		col = VauArt.FRAME_IDLE_B
	VauArt.set_frame(sprite, col)
	sprite.flip_h = facing_left
	sprite.position = pos
	shadow.position = pos + Vector2(0.0, 1.0)


## A few strokes and a rest: hammer or hoe up, down, and now and then a breath. Baskets are only shifted on the arm.
func _work_frame() -> int:
	var t := fposmod(clock, 7.0)
	if t > 5.2:
		return VauArt.FRAME_IDLE
	var beat := fposmod(t, 1.3)
	return 9 if beat < 0.75 else 10
