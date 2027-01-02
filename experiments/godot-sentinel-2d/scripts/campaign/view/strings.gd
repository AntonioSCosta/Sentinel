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


## The languages the game speaks. The choice is kept in user://settings.cfg; the battle's own texts, written in English
## in the code, go through Godot's translations (data/campaign/battle_pt.json).
const LOCALES := ["en", "pt-PT"]
const SETTINGS := "user://settings.cfg"


func set_locale(id: String) -> void:
	locale = id if id in LOCALES else "en"
	if TranslationServer.get_translation_object("pt_PT") == null:
		var tr_pt := Translation.new()
		tr_pt.locale = "pt_PT"
		var texts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/campaign/battle_pt.json"))
		for k in texts:
			tr_pt.add_message(k, texts[k])
		TranslationServer.add_translation(tr_pt)
	TranslationServer.set_locale("pt_PT" if locale == "pt-PT" else "en")


static func saved_locale() -> String:
	var f := ConfigFile.new()
	return str(f.get_value("game", "locale", "")) if f.load(SETTINGS) == OK else ""


static func save_locale(id: String) -> void:
	var f := ConfigFile.new()
	f.load(SETTINGS)
	f.set_value("game", "locale", id)
	f.save(SETTINGS)


## A key missing in the current locale falls back to English (new content ships in English first), then to the key.
func t(key: String, args: Dictionary = {}) -> String:
	var s: String = _all[locale].get(key, _all.get("en", {}).get(key, key))
	if args.is_empty():
		return s
	var shown := args.duplicate()
	for k in shown:   # numbers from the data files arrive as 25.0
		if shown[k] is float and shown[k] == floorf(shown[k]):
			shown[k] = int(shown[k])
	return s.format(shown)


func has(key: String) -> bool:
	return _all[locale].has(key) or _all.get("en", {}).has(key)


## Display name of a site id or a Roman party id ("patrol_2" → "Patrol 2").
func name_of(ctx: SimContext, id: String) -> String:
	if has("site." + id):
		return t("site." + id)
	if ctx.region.sites.has(id):
		return str(ctx.region.sites[id].get("name", id))
	var parts := id.split("_")
	if parts.size() == 2 and has("party." + parts[0]):
		return t("party." + parts[0], {"n": parts[1]})
	if id == "praetor":
		return t("party.praetor")
	return id


## A choice of the rules ({id, key, args}) as the words on its button, or on its tip with `prefix` "act.tip.".
func option(ctx: SimContext, o: Dictionary, prefix := "act.") -> String:
	var args: Dictionary = o.get("args", {}).duplicate()
	for k in args:
		if k in ["id", "from"]:
			args[k] = name_of(ctx, str(args[k]))
		elif k == "ask":
			args[k] = t("ask.name." + str(args[k]))
	return t(prefix + str(o.get("key", o.id)), args)


## One chronicle entry as a sentence.
func chronicle(ctx: SimContext, e: Dictionary) -> String:
	var args := {}
	var key := "chr." + str(e.code)
	if e.code == "deserted" and not e.args.get("took", []).is_empty():
		key += "_took"
	var paths: bool = e.code in ["path_found", "rumour_path"]
	for k in e.args:
		var v: Variant = e.args[k]
		match k:
			"id", "by", "with", "to", "called_by", "origin", "from", "about":
				if paths and k in ["id", "about"]:
					args[k] = t("path." + str(v))
				else:
					args[k] = name_of(ctx, str(v)) if e.code != "posture" or k != "to" else t("posture." + str(v))
			"how" when e.code in ["discovered", "heard_of", "path_found"]:   # "seen", "scout", "rumour", "secret:<settlement>" or "found:<place>"
				var how := str(v).split(":")
				key += "." + how[0]
				if how.size() > 1:
					args["from"] = name_of(ctx, how[1])
			"manifest":
				args[k] = t("manifest." + str(v))
			"raid":
				args[k] = t("raid." + str(v))
			"type":
				args[k] = t("type." + str(v))
			"outcome":
				args[k] = t("outcome." + str(v))
			"kind":
				args[k] = t("raid." + str(v)) if e.code in ["raid_start", "raid_done", "threat", "trace_raid"] else str(v)
			"stage":
				key += "." + str(v)
			"which":
				args[k] = t("war.where." + str(v))
			"game":
				args[k] = t("game.%s%s" % [v, ".one" if int(e.args.get("n", 2)) == 1 else ""])
			"ask":
				args[k] = t("ask.name." + str(v))
			"rank":
				args[k] = t("rank." + str(v))
			"item":
				args[k] = t("item." + str(v))
			"path":
				args[k] = t("path." + str(v))
			_:
				args[k] = v if v is float else str(v)   # t() writes 3.0 as 3
	if e.code == "rome_band":
		args["to"] = t("band." + str(e.args.to))
	if int(e.args.get("dead", 0)) > 0 and has(key + ".dead"):
		key += ".dead"
	elif int(e.args.get("n", 0)) == 1 and has(key + ".one"):
		key += ".one"
	return t(key, args)
