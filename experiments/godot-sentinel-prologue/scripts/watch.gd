class_name Watch
extends Node2D
## The soldiers who look for those who got away. They walk their round; who stays in the open in front of them is noticed,
## then followed, and is caught by being reached. Nobody is fought: thickets, distance and the dark are all there is.

const CHASE := 86.0
const REACH := 13.0
const HALF_CONE := 0.95       ## radians to each side of where the soldier faces
const NEAR := 30.0            ## closer than this they notice from any side

var men: Array = []           ## {p: Person, g: data, leg, face: Vector2, notice 0..1, lost: seconds}
var grace := 0.0
var ease_off := 0             ## times caught in this stretch: each makes them a little slower to notice


func post(world: World, story: Story) -> void:
	men.clear()
	grace = 2.5
	for g in story.guards:
		if g.map != story.beat().map or not story.holds(g.when): continue
		var p := Person.new()
		p.id = g.id
		p.dress("legionario", men.size() % 4)
		p.modulate = world.sky.tint
		p.position = Vector2(g.path[0][0], g.path[0][1])
		world.depth.add_child(p)
		if g.get("torch", false): world.light(Vector2(6, -16), 1.7, p)
		men.append({"p": p, "g": g, "leg": 1, "face": Vector2.RIGHT, "notice": 0.0, "lost": 0.0})


func back_to_rounds() -> void:
	grace = 2.5
	for m in men:
		m.p.position = Vector2(m.g.path[0][0], m.g.path[0][1])
		m.leg = 1
		m.notice = 0.0


static func sees(from: Vector2, face: Vector2, sight: float, at: Vector2, hidden: bool) -> bool:
	var d := from.distance_to(at)
	if hidden: return d < REACH + 3.0
	return d < sight and (d < NEAR or absf(face.angle_to(at - from)) < HALF_CONE)


## One step of everybody. True when somebody has reached `at`.
func step(dt: float, world: World, at: Vector2, hidden: bool) -> bool:
	grace = maxf(0.0, grace - dt)
	for m in men:
		var p: Person = m.p
		var seen := grace <= 0.0 and sees(p.position, m.face, float(m.g.sight), at, hidden)
		var near := 1.0 - clampf(p.position.distance_to(at) / float(m.g.sight), 0.0, 1.0)
		if seen: m.notice = minf(1.0, m.notice + dt * (0.55 + 1.5 * near) / (1.0 + 0.35 * ease_off))
		else: m.notice = maxf(0.0, m.notice - dt * 0.45)
		if m.notice >= 1.0: m.lost = 1.6
		m.lost = maxf(0.0, m.lost - (0.0 if seen else dt))
		if m.lost > 0.0:
			m.face = p.position.direction_to(at)
			p.shift(world.settle(p.position.move_toward(at, CHASE * dt)))
			if p.position.distance_to(at) < REACH: return true
		elif m.notice > 0.3:
			m.face = p.position.direction_to(at)     # stops and looks
			p.left = m.face.x < 0.0
		else:
			var to := Vector2(m.g.path[m.leg][0], m.g.path[m.leg][1])
			m.face = p.position.direction_to(to)
			p.shift(p.position.move_toward(to, float(m.g.speed) * dt))
			if p.position.distance_to(to) < 1.0: m.leg = (m.leg + 1) % m.g.path.size()
	return false


func alarm() -> float:
	return men.reduce(func(a, m): return maxf(a, 1.0 if m.lost > 0.0 else m.notice * 0.8), 0.0)
