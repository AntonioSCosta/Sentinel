class_name ExplorationAvatar2D
extends Node2D
## Direct-control figure for a location scene. It reuses the existing O Vau character sheet, its walk frames and idle
## frame, and the map's own passability and speed rules. It has no combat, no inventory and no campaign state.
##
## The node position is the figure's feet. The sprite sorts with the scenery in MapRenderer2D.depth, and a soft shadow
## stays on the ground.

const WALK_FPS := 6.0
const RUN_SPEED := 126.0
const RUN_FPS := 10.0
const Motion = preload("res://scripts/hybrid/warrior_motion.gd")
const BODY_RADIUS := 4.0
const TURN_EPSILON := 0.08

var map: EaglesRoadMap
var sprite: Sprite2D
var shadow: Sprite2D
var speed := 62.0
var facing_left := false
var anim_time := 0.0
var moving := false
var running := false

var _depth: Node2D
var _ground: Node2D


func setup(p_map: EaglesRoadMap, depth_layer: Node2D, ground_layer: Node2D) -> void:
	map = p_map
	_depth = depth_layer
	_ground = ground_layer

	shadow = Sprite2D.new()
	shadow.name = "ViriatoShadow"
	shadow.texture = VauArt.tex("shadow")
	shadow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	shadow.scale = Vector2(0.19, 0.09)
	shadow.modulate = Color(0.07, 0.06, 0.05, 0.42)
	_ground.add_child(shadow)

	sprite = VauArt.make_person("viriato", 0, 32)
	sprite.name = "Viriato"
	sprite.modulate = VauArt.SKY_TINT[VauArt.SKY_RAIN]
	_depth.add_child(sprite)
	sync_visual()


## Moves the figure for one step. `input` is a direction in world axes, length 0..1.
func step(dt: float, input: Vector2, sprint := false) -> void:
	var dir := input.limit_length(1.0)
	var old := position
	var was_running := running
	if dir.length() > TURN_EPSILON and dt > 0.0:
		var velocity := dir.normalized() * (RUN_SPEED if sprint else speed) * map.speed_factor_at(position)
		# Substeps preserve solid walls and body clearance even during a sprint or long frame.
		var count := maxi(1, ceili(velocity.length() * dt / BODY_RADIUS))
		var motion := velocity * dt / float(count)
		for i in count:
			_move_axis(Vector2(motion.x, 0.0))
			_move_axis(Vector2(0.0, motion.y))
	var travelled := position - old
	moving = travelled.length_squared() > 0.0001
	running = moving and sprint
	if moving:
		if absf(travelled.x) > TURN_EPSILON * dt:
			facing_left = travelled.x < 0.0
		if was_running != running:
			anim_time = 0.0
		# Drive the stride clock by actual distance, not requested movement.
		anim_time += travelled.length() / (RUN_SPEED if running else speed)
	else:
		anim_time = 0.0
	sync_visual()


## Places the figure at a walkable point. Returns false (and keeps the old position) when the point is blocked.
func place_at(p: Vector2) -> bool:
	if not _can_stand(p):
		return false
	position = p
	moving = false
	running = false
	anim_time = 0.0
	sync_visual()
	return true


func sync_visual() -> void:
	if sprite == null:
		return
	var column := VauArt.FRAME_IDLE
	if running:
		# Use the existing dedicated eight-frame run clip, rather than a sped-up walk.
		Motion.pose(sprite, "viriato", 0, "run", int(anim_time * RUN_FPS) % 8)
	else:
		if sprite.texture != VauArt.sheet(32):
			sprite.frame = 0
			sprite.hframes = VauArt.COLUMNS
			sprite.vframes = 40
			VauArt.apply_size(sprite, 32)
		if moving:
			column = int(anim_time * WALK_FPS) % 8
		VauArt.set_frame(sprite, column)
	sprite.flip_h = facing_left
	sprite.position = position + Vector2(0.0, -1.0 if not running and column in [1, 5] else 0.0)
	if shadow != null:
		shadow.position = position + Vector2(0.0, 1.0)


func _move_axis(delta: Vector2) -> void:
	if is_zero_approx(delta.x) and is_zero_approx(delta.y):
		return
	# Full step first, then a shorter step so walls feel solid without stopping the slide along them.
	for fraction: float in [1.0, 0.5, 0.25]:
		var candidate := position + delta * fraction
		if _can_stand(candidate):
			position = candidate
			return


## The figure stands on a passable tile and has room for its body on all four sides.
func _can_stand(p: Vector2) -> bool:
	if map == null or not map.passable(p):
		return false
	for offset: Vector2 in [Vector2(BODY_RADIUS, 0.0), Vector2(-BODY_RADIUS, 0.0),
			Vector2(0.0, BODY_RADIUS), Vector2(0.0, -BODY_RADIUS)]:
		if not map.passable(p + offset):
			return false
	return true

