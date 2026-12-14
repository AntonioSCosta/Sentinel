class_name SimContext
extends RefCounted
## Read-only inputs of the simulation: tuning (world_rules.json), the JS campaign rules (campaign_rules.json) and the
## region. Passed to every system instead of globals, so tests can build their own.

var rules: Dictionary
var campaign: Dictionary
var region: Region


func _init(p_rules: Dictionary, p_campaign: Dictionary, p_region: Region) -> void:
	rules = p_rules
	campaign = p_campaign
	region = p_region


## Loads the three data files from `dir` (res://data by default).
static func load_from(dir: String = "res://data/campaign") -> SimContext:
	var r := _json(dir + "/world_rules.json")
	var c := _json(dir + "/campaign_rules.json")
	var g := _json(dir + "/region.json")
	return SimContext.new(r, c, Region.new(g, r.terrain))


static func _json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	var data: Variant = JSON.parse_string(text)
	assert(data is Dictionary, "cannot read " + path)
	return data
