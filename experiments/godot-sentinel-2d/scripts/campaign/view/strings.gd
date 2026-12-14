class_name Strings
extends RefCounted
## Player-facing text, English first with pt-PT, from data/strings.json. The simulation only stores codes and ids;
## this turns them into words. A missing key shows as the key itself so gaps are visible, never silent.

var locale := "en"
var _all: Dictionary


func _init(path: String = "res://data/campaign/strings.json") -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	_all = data.locales
	locale = data.default


## Switches between the available locales in order.
func next_locale() -> void:
	var keys := _all.keys()
	locale = keys[(keys.find(locale) + 1) % keys.size()]


func t(key: String, args: Dictionary = {}) -> String:
	var s: String = _all[locale].get(key, key)
	return s.format(args) if not args.is_empty() else s


## Display name of a site id or a Roman party id ("patrol_2" → "Patrol 2").
func name_of(ctx: SimContext, id: String) -> String:
	if _all[locale].has("site." + id):
		return t("site." + id)
	if ctx.region.sites.has(id):
		return str(ctx.region.sites[id].get("name", id))
	var parts := id.split("_")
	if parts.size() == 2 and _all[locale].has("party." + parts[0]):
		return t("party." + parts[0], {"n": parts[1]})
	if id == "praetor":
		return t("party.praetor")
	return id


## One chronicle entry as a sentence.
func chronicle(ctx: SimContext, e: Dictionary) -> String:
	var args := {}
	for k in e.args:
		var v: Variant = e.args[k]
		match k:
			"id", "by", "with", "to", "called_by", "origin":
				args[k] = name_of(ctx, str(v)) if e.code != "posture" or k != "to" else t("posture." + str(v))
			"type":
				args[k] = t("type." + str(v))
			"outcome":
				args[k] = t("outcome." + str(v))
			"kind":
				args[k] = t("raid." + str(v)) if e.code in ["raid_start", "raid_done", "threat"] else str(v)
			"rank":
				args[k] = t("rank." + str(v))
			_:
				args[k] = str(v)
	if e.code == "rome_band":
		args["to"] = t("band." + str(e.args.to))
	return t("chr." + str(e.code), args)
