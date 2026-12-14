class_name OrderQueue2D
extends RefCounted
## Reused OrderQueue contract from Tactical Command Lab V1 (commit 2337e0d), extended for 2D ambush orders.

enum OrderType {
	HOLD,
	MOVE,
	ATTACK,
	LOOT,
	RETREAT,
}

var _next_id := 1
var _current: Dictionary = {}
var _queue: Array[Dictionary] = []

static func type_label(t: int) -> String:
	match t:
		OrderType.HOLD: return "Hold"
		OrderType.MOVE: return "Move"
		OrderType.ATTACK: return "Attack"
		OrderType.LOOT: return "Raid Cart"
		OrderType.RETREAT: return "Withdraw"
	return "Hold"

func make_order(type: int, target_pos := Vector2.ZERO, target_heading := NAN, run := false, target_id := -1, label := "") -> Dictionary:
	var oid := _next_id
	_next_id += 1
	return {
		"id": oid,
		"type": type,
		"target_pos": target_pos,
		"target_heading": target_heading,
		"run": run,
		"target_id": target_id,
		"label": label if label != "" else type_label(type),
	}

func issue_immediate(order: Dictionary) -> void:
	_queue.clear()
	_current = order.duplicate(true)

func enqueue(order: Dictionary) -> void:
	if _current.is_empty() or int(_current.get("type", OrderType.HOLD)) == OrderType.HOLD:
		_current = order.duplicate(true)
	else:
		_queue.append(order.duplicate(true))

func advance() -> Dictionary:
	if _queue.is_empty():
		_current = {}
		return {}
	_current = _queue.pop_front()
	return _current.duplicate(true)

func cancel_all() -> void:
	_current = {}
	_queue.clear()

func has_active() -> bool:
	return not _current.is_empty()

func current() -> Dictionary:
	return _current

func queued() -> Array[Dictionary]:
	return _queue

func queue_count() -> int:
	return _queue.size()

func summary_text() -> String:
	if _current.is_empty():
		return "Holding"
	var base := str(_current.get("label", type_label(int(_current.get("type", 0)))))
	if _queue.size() > 0:
		return "%s (+%d)" % [base, _queue.size()]
	return base
