extends RefCounted

const ROOT := "res://character_integration/"
const DATA := ROOT + "data/"
const LOCAL := ROOT + "local/"

var equipment: Dictionary
var profiles: Dictionary
var models: Dictionary
var attachment_profiles: Dictionary
var _scenes: Dictionary = {}


func _init() -> void:
	equipment = read_object(DATA + "equipment-manifest.json").get("assets", {})
	var unit_data := read_object(DATA + "unit-profiles.json")
	for profile: Dictionary in unit_data.get("profiles", []):
		profiles[profile["id"]] = profile
	var demo := read_object(DATA + "presentation.json")
	models = demo.get("models", {})
	attachment_profiles = demo.get("attachment_profiles", {})
	# A private handoff can supply measured sockets for a rig.
	var handoff := read_object(LOCAL + "attachment-profiles.json")
	attachment_profiles.merge(handoff.get("profiles", {}), true)


static func read_object(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var value = JSON.parse_string(FileAccess.get_file_as_string(path))
	return value if value is Dictionary else {}


func profile_for(side: String, role: String, outfit: String) -> Dictionary:
	for profile: Dictionary in profiles.values():
		var binding: Dictionary = profile["tribola_binding"]
		if binding["side"] == side and binding["role"] == role and outfit in binding["outfits"]:
			return profile
	return {}


func scene(path: String) -> PackedScene:
	if not _scenes.has(path) and ResourceLoader.exists(path, "PackedScene"):
		var resource := load(path) as PackedScene
		if resource != null:
			_scenes[path] = resource
	return _scenes.get(path)


func piece(id: String, component := "") -> PackedScene:
	var record: Dictionary = equipment.get(id, {})
	if not component.is_empty():
		record = record.get(component, {})
	var path: String = record.get("glb", "")
	return scene(LOCAL + path) if not path.is_empty() else null
