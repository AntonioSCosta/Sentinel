class_name SpatialGrid
extends RefCounted
## Uniform 2D spatial hash grid for deterministic radius-bounded proximity queries on the ground plane (x, z).
## All query results are ordered stably by ascending integer entity id regardless of insertion or Dictionary order.

var cell_size: float = 4.0
var _cells: Dictionary = {}   # Vector2i -> Dictionary[int, Variant]
var _entries: Dictionary = {} # int -> Dictionary{"pos": Vector2, "cell": Vector2i, "item": Variant}


func _init(p_cell_size: float = 4.0) -> void:
	cell_size = maxf(p_cell_size, 0.25)


func cell_of(pos: Vector2) -> Vector2i:
	return Vector2i(floori(pos.x / cell_size), floori(pos.y / cell_size))


func clear() -> void:
	_cells.clear()
	_entries.clear()


func size() -> int:
	return _entries.size()


func cell_count() -> int:
	return _cells.size()


func has_id(id: int) -> bool:
	return _entries.has(id)


func position_of(id: int) -> Vector2:
	if not _entries.has(id):
		return Vector2.INF
	return (_entries[id] as Dictionary)["pos"] as Vector2


func insert(id: int, pos: Vector2, item: Variant = null) -> void:
	if _entries.has(id):
		update(id, pos, item)
		return
	var cell := cell_of(pos)
	if not _cells.has(cell):
		_cells[cell] = {}
	(_cells[cell] as Dictionary)[id] = item
	_entries[id] = {"pos": pos, "cell": cell, "item": item}


func update(id: int, pos: Vector2, item: Variant = null) -> bool:
	if not _entries.has(id):
		return false
	var rec: Dictionary = _entries[id] as Dictionary
	var old_cell: Vector2i = rec["cell"] as Vector2i
	var new_cell := cell_of(pos)
	var stored_item: Variant = rec["item"] if item == null else item
	if new_cell != old_cell:
		_detach(id, old_cell)
		if not _cells.has(new_cell):
			_cells[new_cell] = {}
		(_cells[new_cell] as Dictionary)[id] = stored_item
		rec["cell"] = new_cell
	elif item != null:
		(_cells[new_cell] as Dictionary)[id] = stored_item
	rec["pos"] = pos
	rec["item"] = stored_item
	return true


func remove(id: int) -> bool:
	if not _entries.has(id):
		return false
	var rec: Dictionary = _entries[id] as Dictionary
	_detach(id, rec["cell"] as Vector2i)
	_entries.erase(id)
	return true


func query_radius_ids(center: Vector2, radius: float, exclude_id: int = -1) -> PackedInt32Array:
	if radius < 0.0 or _entries.is_empty():
		return PackedInt32Array()
	var min_c := cell_of(Vector2(center.x - radius, center.y - radius))
	var max_c := cell_of(Vector2(center.x + radius, center.y + radius))
	var r_sq := radius * radius + 1e-9
	var ids: Array[int] = []
	var span_cells := (max_c.x - min_c.x + 1) * (max_c.y - min_c.y + 1)
	if span_cells > _entries.size():
		for key: Variant in _entries:
			var id := int(key)
			if id == exclude_id:
				continue
			var pos: Vector2 = (_entries[id] as Dictionary)["pos"] as Vector2
			if pos.distance_squared_to(center) <= r_sq:
				ids.append(id)
	else:
		for cz in range(min_c.y, max_c.y + 1):
			for cx in range(min_c.x, max_c.x + 1):
				var bucket: Variant = _cells.get(Vector2i(cx, cz))
				if bucket == null:
					continue
				for key: Variant in (bucket as Dictionary):
					var id := int(key)
					if id == exclude_id:
						continue
					var pos: Vector2 = (_entries[id] as Dictionary)["pos"] as Vector2
					if pos.distance_squared_to(center) <= r_sq:
						ids.append(id)
	ids.sort()
	var out := PackedInt32Array()
	out.resize(ids.size())
	for i in ids.size():
		out[i] = ids[i]
	return out


func query_radius(center: Vector2, radius: float, exclude_id: int = -1) -> Array:
	var ids := query_radius_ids(center, radius, exclude_id)
	var out: Array = []
	out.resize(ids.size())
	for i in ids.size():
		out[i] = (_entries[ids[i]] as Dictionary)["item"]
	return out


func _detach(id: int, cell: Vector2i) -> void:
	var bucket: Variant = _cells.get(cell)
	if bucket == null:
		return
	var dict := bucket as Dictionary
	dict.erase(id)
	if dict.is_empty():
		_cells.erase(cell)
