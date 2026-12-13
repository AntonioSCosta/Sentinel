class_name UnitSelection
extends RefCounted
## Manages single, multi-group, box-marquee, and deselect state for tactical groups.

signal selection_changed(selected: Array)

var _selected: Array[GroupState] = []

func get_selected() -> Array[GroupState]:
	return _selected.duplicate()

func count() -> int:
	return _selected.size()

func is_selected(g: GroupState) -> bool:
	return g != null and g in _selected

func primary() -> GroupState:
	return _selected[0] if not _selected.is_empty() else null

func select_single(g: GroupState) -> void:
	if g == null or g.count() == 0:
		clear()
		return
	var same := _selected.size() == 1 and _selected[0] == g
	var next: Array[GroupState] = [g]
	_sync_flags(next)
	if not same:
		selection_changed.emit(get_selected())

func add(g: GroupState) -> void:
	if g == null or g.count() == 0 or g in _selected:
		return
	var next: Array[GroupState] = _selected.duplicate()
	next.append(g)
	_sync_flags(next)
	selection_changed.emit(get_selected())

func remove(g: GroupState) -> void:
	if g == null or not (g in _selected):
		return
	var next: Array[GroupState] = _selected.duplicate()
	next.erase(g)
	_sync_flags(next)
	selection_changed.emit(get_selected())

func toggle(g: GroupState) -> void:
	if g == null or g.count() == 0:
		return
	if is_selected(g):
		remove(g)
	else:
		add(g)

func select_multiple(groups: Array, additive := false) -> void:
	var next: Array[GroupState] = []
	if additive:
		next = _selected.duplicate()
	for g in groups:
		if g is GroupState and g.count() > 0 and not (g in next):
			next.append(g)
	_sync_flags(next)
	selection_changed.emit(get_selected())

func select_all(all_groups: Array) -> void:
	select_multiple(all_groups, false)

func clear() -> void:
	if _selected.is_empty():
		return
	var empty: Array[GroupState] = []
	_sync_flags(empty)
	selection_changed.emit(get_selected())

func _sync_flags(next: Array[GroupState]) -> void:
	for g in _selected:
		if is_instance_valid(g):
			g.selected = false
	_selected = next
	for g in _selected:
		g.selected = true

## Picks the nearest group whose living fighter is within `max_px` of `screen_pos`.
static func pick_group_at_screen(screen_pos: Vector2, groups: Array, cam: Camera3D, max_px := 36.0) -> GroupState:
	var best: GroupState = null
	var best_d := max_px
	for g: GroupState in groups:
		for m in g.active_members():
			var wp := Vector3(g.member_pos(m).x, 0.0, g.member_pos(m).y)
			if m is Node3D:
				wp = (m as Node3D).global_position + Vector3(0, 1.0, 0)
			if cam.is_position_behind(wp):
				continue
			var d := cam.unproject_position(wp).distance_to(screen_pos)
			if d < best_d:
				best_d = d
				best = g
	return best

## Picks all groups that have at least one active fighter inside screen `rect`.
static func pick_groups_in_rect(rect: Rect2, groups: Array, cam: Camera3D) -> Array[GroupState]:
	var found: Array[GroupState] = []
	var r := rect.abs()
	for g: GroupState in groups:
		for m in g.active_members():
			var wp := Vector3(g.member_pos(m).x, 0.0, g.member_pos(m).y)
			if m is Node3D:
				wp = (m as Node3D).global_position + Vector3(0, 0.9, 0)
			if cam.is_position_behind(wp):
				continue
			var sp := cam.unproject_position(wp)
			if r.has_point(sp):
				found.append(g)
				break
	return found

func total_fighters_selected() -> int:
	var n := 0
	for g in _selected:
		n += g.count()
	return n
