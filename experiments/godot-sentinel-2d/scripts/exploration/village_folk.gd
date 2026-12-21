class_name VillageFolk
extends RefCounted
## One person (or animal) in a village scene: a sprite, a shadow, something to do and a manner towards strangers.
##
## What they do (`act`) never depends on where the company is:
##   stand   waits, shifting weight           craft  works on the spot: anvil, quern, axe, drying line
##   till    hoes along a furrow, a few strokes and a step       rest   sits by the fire, warming hands, talking
##   carry   takes a load from one door to another, sets it down, walks back for the next
##   beat    walks slowly between two posts (shepherd, watchman)    graze  crops the grass and wanders a little
##
## How they take a visitor (`manner`) interrupts that, briefly, and hands it back:
##   open    looks up once when the company comes by, then goes on
##   greet   the same; the few with `steps_out` come a few paces forward, once in the whole visit, and go back to work
##   shy     goes indoors when the company nears and comes out when it has gone
## Nobody ever follows the company: a greeting picks its spot once and walks there. Deterministic: no random draws, the phase is given.

const SPEED := 24.0
const WALK_FPS := 6.0
const NOTICE := 62.0               ## looks up at this distance
const FORGET := 230.0              ## the company is gone at this distance...
const FORGET_AFTER := 20.0         ## ...for this long: the next time it is a new meeting
const RETREAT_AT := 105.0
const RETREAT_OFF := 170.0
const GREET_AT := 120.0
const GREET_STOP := 46.0           ## never closer than this
const GREET_PACES := 34.0          ## never further than this from the work left behind

var map: EaglesRoadMap
var sprite: Sprite2D
var shadow: Sprite2D
var pos := Vector2.ZERO
var post := Vector2.ZERO           ## where the work is
var home := Vector2.ZERO           ## the door the shy go to
var act := "stand"
var manner := "open"
var steps_out := false
var role := "homem"
var speaks := ""                   ## "chief" | "keeper" | "smith": the ones the company can talk to
var held := false                  ## being spoken to
var legs: Array = []               ## carry: [out, back]; beat: [there, back]; each an Array of Vector2
var bare := ""                     ## carry: the role drawn with empty hands
var route := Callable()            ## (from, to) -> Array of Vector2 over open ground
var state := "busy"                ## "busy" | "look" | "greet" | "wave" | "back" | "hide" | "inside" | "return"
var facing_left := false
var moving := false
var pace := 1.0                    ## no two people walk or work in step
var clock := 0.0

var _loaded := "homem"
var _look := 0
var _own_left := false             ## which way the work faces
var _met := false
var _greeted := false
var _left_at := Vector2.ZERO
var _step_to := Vector2.ZERO
var _away := 0.0
var _t := 0.0
var _anim := 0.0
var _way: Array = []
var _leg := 0
var _wait := 0.0
var _stooping := false


func setup(p_map: EaglesRoadMap, depth: Node2D, ground: Node2D, p_role: String, look: int, p_pos: Vector2, p_act: String, phase: float, px := 24) -> void:
	map = p_map
	role = p_role
	_loaded = p_role
	_look = look
	pos = p_pos
	post = p_pos
	home = p_pos
	act = p_act
	_wait = 1.0 + fposmod(phase * 3.1, 4.0)
	clock = phase * 2.7
	pace = 0.86 + 0.07 * float(int(phase * 10.0 + float(look) * 3.0) % 5)
	shadow = Sprite2D.new()
	shadow.texture = VauArt.tex("shadow")
	shadow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	shadow.scale = Vector2(0.17, 0.08) if not role in ["boi", "ovelha"] else (Vector2(0.3, 0.12) if role == "boi" else Vector2(0.19, 0.08))
	shadow.modulate = Color(0.07, 0.06, 0.05, 0.4)
	ground.add_child(shadow)
	sprite = VauArt.make_person(role, look, px)
	depth.add_child(sprite)
	sync()


func tint(c: Color) -> void:
	sprite.modulate = c


## Which way the work faces.
func face(left: bool) -> void:
	_own_left = left
	facing_left = left
	sync()


func update(dt: float, player: Vector2) -> void:
	var d := pos.distance_to(player)
	clock += dt * pace
	moving = false
	_away = _away + dt if d > FORGET else 0.0
	if _away > FORGET_AFTER:
		_met = false
	match state:
		"busy":
			if held:
				_turn_to(player)
			elif manner == "shy" and d < RETREAT_AT:
				_go(home)
				state = "hide"
			elif manner == "greet" and steps_out and not _greeted and d < GREET_AT:
				_greeted = true
				_met = true
				_stooping = false
				_left_at = pos
				_step_to = pos.move_toward(player, clampf(d - GREET_STOP, 0.0, GREET_PACES))
				state = "greet"
			elif not _met and d < NOTICE and not act in ["graze", "beat"]:
				_met = true
				if _way.is_empty() or act != "carry":      # someone with a load on the way somewhere walks on
					_t = 1.3 + fposmod(clock, 0.9)
					state = "look"
				else:
					_work(dt)
			else:
				_work(dt)
		"look":
			_turn_to(player)
			_t -= dt
			if _t <= 0.0 and not held:
				_resume()
		"greet":
			if d <= GREET_STOP or not _walk_to(_step_to, dt, SPEED * pace):
				_t = 2.4
				state = "wave"
		"wave":
			_turn_to(player)
			_t -= dt
			if _t <= 0.0:
				state = "back"
		"back":
			if not _walk_to(_left_at, dt, SPEED * pace):
				_resume()
		"hide":
			if not _follow(dt, SPEED * 1.5 * pace):
				_t = 0.0
				state = "inside"
		"inside":                        # out of sight behind the door until the company has been gone a while
			sprite.modulate.a = move_toward(sprite.modulate.a, 0.0, dt * 3.0)
			_t = _t + dt if d > RETREAT_OFF else 0.0
			if _t > 3.0 + fposmod(clock, 3.0):
				_go(post)
				state = "return"
		"return":
			sprite.modulate.a = move_toward(sprite.modulate.a, 1.0, dt * 3.0)
			if manner == "shy" and d < RETREAT_AT:
				_go(home)
				state = "hide"
			elif not _follow(dt, SPEED * pace):
				sprite.modulate.a = 1.0
				_leg = 0
				_wear(_loaded)
				_resume()
	if state == "hide":
		sprite.modulate.a = move_toward(sprite.modulate.a, 1.0, dt * 3.0)
	if not moving:
		_anim = 0.0
	shadow.modulate.a = 0.4 * sprite.modulate.a
	sync()


# ─────────────────────────── the work ───────────────────────────

func _work(dt: float) -> void:
	match act:
		"till":                          # some strokes, a step along the furrow, and back again from its end
			_wait -= dt
			if _wait <= 0.0:
				if _way.is_empty():
					_leg += 1
					var along := [0.0, 13.0, 27.0, 40.0, 27.0, 13.0][_leg % 6] as float
					_way = [post + Vector2(-along if _own_left else along, 0.0)]
				if not _follow(dt, SPEED * 0.6):
					_wait = 6.5
		"graze":
			_wait -= dt
			if _wait <= 0.0:
				if _way.is_empty():
					_leg += 1
					_way = [post + Vector2(VillageLayout.hash01(_leg, _look, 21) - 0.5, (VillageLayout.hash01(_leg, _look, 22) - 0.5) * 0.6) * 34.0]
				if not _follow(dt, SPEED * 0.4):
					_wait = 6.0 + 7.0 * VillageLayout.hash01(_leg, _look, 23)
		"beat", "carry":
			if _wait > 0.0:
				_wait -= dt
				# the load changes hands half way through the pause
				if act == "carry" and _wait < 1.6 and _wait + dt >= 1.6:
					_wear(bare if _leg % 2 == 1 else _loaded)
				_stooping = act == "carry" and _wait < 2.6 and _wait > 0.7
			else:
				_stooping = false
				if _way.is_empty():
					_way = (legs[_leg % 2] as Array).duplicate()
				if not _follow(dt, SPEED * pace * (0.7 if act == "beat" else 1.0)):
					_leg += 1
					_wait = (7.0 if act == "beat" else 4.0) + float((_leg * 7) % 4)
					if act == "beat":
						facing_left = _own_left


func _resume() -> void:
	state = "busy"
	if _way.is_empty():
		facing_left = _own_left


## Puts on the look with or without the load.
func _wear(r: String) -> void:
	if r != "" and r != role:
		role = r
		sprite.set_meta("row", int(VauArt.CIVIL_ROW[r]) * 4 + (_look & 3))


# ─────────────────────────── moving ───────────────────────────

func _go(to: Vector2) -> void:
	_stooping = false
	_way = route.call(pos, to) if route.is_valid() else [to]


## One step along the way. False when there is nowhere left to go.
func _follow(dt: float, speed: float) -> bool:
	while not _way.is_empty() and pos.distance_to(_way[0]) <= 1.5:
		_way.pop_front()
	if _way.is_empty():
		return false
	if not _walk_to(_way[0], dt, speed):
		_way.clear()
		return false
	return true


func _walk_to(target: Vector2, dt: float, speed: float) -> bool:
	var gap := pos.distance_to(target)
	if gap <= 1.5:
		return false
	var step := (target - pos) / gap * minf(speed * dt, gap)
	if not map.passable(pos + step):
		return false
	pos += step
	moving = true
	if absf(target.x - pos.x) > 4.0 and absf(step.x) > step.length() * 0.3:   # going up or down the screen, keep the old profile
		facing_left = step.x < 0.0
	_anim += dt * speed / SPEED
	return true


func _turn_to(p: Vector2) -> void:
	if absf(p.x - pos.x) > 3.0:
		facing_left = p.x < pos.x


# ─────────────────────────── the picture ───────────────────────────

func sync() -> void:
	VauArt.set_frame(sprite, _frame())
	sprite.flip_h = facing_left
	sprite.position = pos
	shadow.position = pos + Vector2(0.0, 1.0)


## True on the instant a blow lands (hammer, axe): the scene strikes sparks or chips from it.
func striking() -> bool:
	return act == "craft" and state == "busy" and not held and not moving and _frame() == 10


func _frame() -> int:
	if role == "boi":
		return VauArt.FRAME_IDLE
	if moving:
		return int(_anim * WALK_FPS) % 8
	var idle := VauArt.FRAME_IDLE_B if VauArt.CIVIL_ROW.has(role) and fposmod(clock, 9.0) > 5.5 else VauArt.FRAME_IDLE
	if state == "wave":
		return (9 if fposmod(clock, 0.7) < 0.35 else 10) if role in ["homem", "mulher"] else idle
	if state != "busy" or held:
		return VauArt.FRAME_IDLE
	if _stooping:
		return 9 if _wait > 2.2 or _wait < 1.1 else 10
	match act:
		"craft":
			return _stroke()
		"till":
			return _stroke() if _wait > 0.8 else VauArt.FRAME_IDLE
		"graze":
			return (9 if fposmod(clock, 0.9) < 0.45 else 10) if fposmod(clock, 11.0) < 8.0 else idle
		"rest":
			var t := fposmod(clock, 13.0)
			return 9 if t < 4.0 else (10 if t > 6.0 and t < 7.6 else (VauArt.FRAME_IDLE_B if t > 10.0 else VauArt.FRAME_IDLE))
		"beat":
			return 9 if role == "pastor" and _wait < 5.0 else idle
	return idle


## A few strokes and a rest: hammer, hoe or axe up, down, and now and then a breath. The quern turns quicker.
func _stroke() -> int:
	var beat := {"moleira": 0.85, "lenhador": 1.9, "mulher": 2.4}.get(role, 1.3) as float
	if fposmod(clock, beat * 5.5) > beat * 4.0:
		return VauArt.FRAME_IDLE
	return 9 if fposmod(clock, beat) < beat * 0.58 else 10
