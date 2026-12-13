class_name OrderQueue
extends RefCounted
## Manages the active tactical order and FIFO queued orders for one group.
## Pure data/logic: independent of scene tree, input, and rendering.

var _next_id := 1
var _current: Dictionary = {}
var _queue: Array[Dictionary] = []

func make_order(type: int, target_pos := Vector2.ZERO, target_heading := NAN, run := false, formation := TacticalTypes.FormationType.LINE, label := "") -> Dictionary:
	var oid := _next_id
	_next_id += 1
	return {
		"id": oid,
		"type": type,
		"target_pos": target_pos,
		"target_heading": target_heading,
		"run": run,
		"formation": formation,
		"label": label if label != "" else TacticalTypes.order_name(type),
	}

## Replaces current and all queued orders immediately.
func issue_immediate(order: Dictionary) -> void:
	_queue.clear()
	_current = order.duplicate(true)

## Appends an order to execute after the active one completes (or becomes active immediately if idle).
func enqueue(order: Dictionary) -> void:
	if _current.is_empty() or int(_current.get("type", TacticalTypes.OrderType.HOLD)) == TacticalTypes.OrderType.HOLD:
		_current = order.duplicate(true)
	else:
		_queue.append(order.duplicate(true))

## Advances to the next queued order, returning it (empty dict if none).
func advance() -> Dictionary:
	if _queue.is_empty():
		_current = {}
		return {}
	_current = _queue.pop_front()
	return _current.duplicate(true)

## Cancels both the current active order and all queued orders.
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
	var base: String = str(_current.get("label", TacticalTypes.order_name(int(_current.get("type", 0)))))
	if _queue.size() > 0:
		return "%s (+%d)" % [base, _queue.size()]
	return base
