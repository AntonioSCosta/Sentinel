class_name LocationVisitState
extends RefCounted
## Persistent discovery state for one location. Standalone, it lives in its own file; inside a campaign the path is
## empty, nothing touches the disk and `remember` seeds what the campaign save says was already read (V0.7).
## The file holds only stable discovery ids, in the authored order, so a second visit shows what the first visit found.
## It never holds rewards, inventory,
## warrior health or world time: those belong to the campaign and to `sentinel.location.exit`.

const FORMAT := "sentinel.location.scene.state/1"

var location_id := ""
var path := "user://oxthraca/visit_state.json"
var order: Array[String] = []
var discovered: Array[String] = []
var visit_discovered: Array[String] = []
var visit_count := 0


## `discovery_ids` must be the authored order (find 0..n). Unknown ids in an old file are dropped.
func configure(p_location_id: String, discovery_ids: Array, p_path: String) -> void:
	location_id = p_location_id
	path = p_path
	order.clear()
	for id in discovery_ids:
		order.append(str(id))
	load_state()


func load_state() -> void:
	discovered.clear()
	visit_count = 0
	if path.is_empty() or not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var doc: Dictionary = parsed
	if str(doc.get("format", "")) != FORMAT or str(doc.get("location", "")) != location_id:
		return
	visit_count = maxi(0, int(doc.get("visit_count", 0)))
	for id in doc.get("discovered", []):
		_add_known(str(id))


## Starts a visit and records it. Returns the visit number (1 for the first arrival).
func begin_visit() -> int:
	visit_discovered.clear()
	visit_count += 1
	save()
	return visit_count


## Marks a discovery as read. Returns true only the first time: a second visit never counts it again.
func mark_discovered(id: String) -> bool:
	if not order.has(id) or discovered.has(id):
		return false
	discovered.append(id)
	visit_discovered.append(id)
	discovered.sort_custom(_by_authored_order)
	save()
	return true


func is_discovered(id: String) -> bool:
	return discovered.has(id)


func discovered_this_visit() -> Array:
	var out := []
	for id in visit_discovered:
		if order.has(id):
			out.append(id)
	return out


## Find indexes for the discoveries read this visit, in authored order. The campaign decides what, if anything,
## a find is worth; the scene only reports that the place was read.
func find_indexes(discoveries: Array) -> Array:
	var out := []
	for d: Dictionary in discoveries:
		if visit_discovered.has(str(d.get("id", ""))):
			out.append(int(d.get("find", -1)))
	out.sort()
	return out


func total_found() -> int:
	return discovered.size()


func state_document() -> Dictionary:
	return {
		"format": FORMAT,
		"location": location_id,
		"visit_count": visit_count,
		"discovered": discovered.duplicate(),
	}


## Marks ids as read before this visit (the campaign save is their source). They are never new in this visit.
func remember(ids: Array) -> void:
	for id in ids:
		_add_known(str(id))
	discovered.sort_custom(_by_authored_order)


func save() -> void:
	if path.is_empty():
		return
	var dir := path.get_base_dir()
	if not dir.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Cannot write location state: %s" % path)
		return
	file.store_string(JSON.stringify(state_document(), "\t"))
	file.close()


func state_bytes() -> String:
	return JSON.stringify(state_document(), "\t")


func _add_known(id: String) -> void:
	if order.has(id) and not discovered.has(id):
		discovered.append(id)


func _by_authored_order(a: String, b: String) -> bool:
	return order.find(a) < order.find(b)
