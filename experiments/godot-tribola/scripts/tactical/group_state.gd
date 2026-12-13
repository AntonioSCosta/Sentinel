class_name GroupState
extends RefCounted
## Pure tactical state for a single Lusitanian warrior group (5 fighters).
## Tracks identity, fighters, leader/anchor, orientation, gait, formation, and order queue.

var id := 0
var key := 1                       # 1..3 quick selection key
var name := ""
var role_tag := "Warriors"
var members: Array = []            # Array of TacticalUnit (or test mock dicts/objects)
var start_count := 5

var leader_pos := Vector2.ZERO
var destination := Vector2.ZERO
var has_destination := false
var heading := PI                  # current facing in radians (0 = +Z)
var target_heading := PI           # commanded facing on arrival
var explicit_heading := false

var phase := TacticalTypes.GroupPhase.IDLE_HOLD
var formation := TacticalTypes.FormationType.LINE
var selected := false
var gait_run := false
var speed_walk := 1.75
var speed_run := 3.25
var speed_retreat := 3.65

var path := PackedVector2Array()
var path_index := 0
var crumbs := PackedVector2Array()
var corridor_width := 8.0
var reorg_timer := 0.0
var follow_offset_idx := 0         # assigned escort sector around Viriato

var order_queue := OrderQueue.new()
var combat_adapter: TacticalTypes.CombatAdapter = null

func active_members() -> Array:
	var out: Array = []
	for m in members:
		if m is Object:
			if m.get("active") != false:
				out.append(m)
		elif m is Dictionary:
			if m.get("active", true):
				out.append(m)
	return out

func count() -> int:
	return active_members().size()

func member_pos(m) -> Vector2:
	if m is Object and m.has_method("p2"):
		return m.p2()
	if m is Dictionary:
		return m.get("pos", Vector2.ZERO)
	return Vector2.ZERO

func centroid() -> Vector2:
	var al := active_members()
	if al.is_empty():
		return leader_pos
	var sum := Vector2.ZERO
	for m in al:
		sum += member_pos(m)
	return sum / float(al.size())

func set_path(p: PackedVector2Array) -> void:
	path = p
	path_index = 0
	crumbs = PackedVector2Array([leader_pos])

func record_crumb(pos: Vector2) -> void:
	if crumbs.is_empty() or crumbs[crumbs.size() - 1].distance_to(pos) >= 1.0:
		crumbs.append(pos)
		if crumbs.size() > 64:
			crumbs = crumbs.slice(crumbs.size() - 64)

func crumb_behind(steps: int) -> Vector2:
	if crumbs.is_empty():
		return leader_pos
	return crumbs[maxi(crumbs.size() - 1 - steps, 0)]

func current_speed() -> float:
	if phase == TacticalTypes.GroupPhase.RETREATING:
		return speed_retreat
	var cur := order_queue.current()
	var run := gait_run or bool(cur.get("run", false))
	return speed_run if run else speed_walk

func is_running() -> bool:
	if phase == TacticalTypes.GroupPhase.IDLE_HOLD or phase == TacticalTypes.GroupPhase.REORGANIZING:
		return false
	if phase == TacticalTypes.GroupPhase.RETREATING:
		return true
	var cur := order_queue.current()
	return gait_run or bool(cur.get("run", false))

func status_label() -> String:
	var base := TacticalTypes.phase_name(phase)
	if phase == TacticalTypes.GroupPhase.IDLE_HOLD and order_queue.has_active():
		base = order_queue.summary_text()
	elif order_queue.queue_count() > 0:
		base += " (+%d)" % order_queue.queue_count()
	return base

func can_accept_order(order_type: int) -> bool:
	if combat_adapter != null:
		return combat_adapter.can_accept_order(id, order_type)
	return count() > 0
