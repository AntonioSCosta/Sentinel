class_name SimContext
extends RefCounted
## Read-only inputs of the simulation: tuning (world_rules.json), the JS campaign rules (campaign_rules.json) and the
## region. Passed to every system instead of globals, so tests can build their own.

var scenario := "r2h"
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


## Isolate Two Crossings tuning and its saves from the full region.
static func micro_valley() -> SimContext:
	var dir := "res://data/campaign/"
	var g := _json(dir + "micro.json")
	var r := _json(dir + "world_rules.json")
	var c := _json(dir + "campaign_rules.json")
	r.patrols = g.patrols
	r.valley = g.valley
	r.war = g.war
	r.resistance = g.resistance     # R9-A
	r.battlefields = g.battlefields
	r.convoy.rebuild_days = 4
	r.convoy.escort_bonus = g.escort_bonus
	r.health.wounded_below = 75
	r.health.call_above = 40
	r.company.wounded_speed_factor = 0.72
	c.rome.attention_gain.cobradores = 24
	r.forts.merge(g.forts, true)
	r.logistics.merge(g.logistics, true)
	r.convoys = [r.convoys[0]]
	r.convoys[0].to = "fort_alta"
	r.convoys[0].silver = 40
	r.convoys[0].men = r.patrols[0].men
	r.praetor.home = "fort_alta"
	r.exploration.start_known = ["vau", "penedo", "ribeira"]
	r.exploration.start_rumoured = ["fort_alta", "depot", "oxthraca"]
	for profile in r.settlement_profiles.values():
		if profile is Dictionary:
			profile.erase("secret")
	r.speeds_hours_per_second = g.speeds_hours_per_second
	c.start.food = g.start_food
	r.hunting = g.hunting     # R6A
	r.outlaws = g.outlaws
	r.market = g.market     # R6B
	_lay_over(r, g.scale.rules)
	_lay_over(c, g.scale.campaign)
	var valley := SimContext.new(r, c, Region.new(g, r.terrain))
	valley.scenario = "micro04"
	return valley



## Puts `over` on top of `base`, dictionary by dictionary.
static func _lay_over(base: Dictionary, over: Dictionary) -> void:
	for k in over:
		if over[k] is Dictionary and base.get(k) is Dictionary:
			_lay_over(base[k], over[k])
		else:
			base[k] = over[k]
