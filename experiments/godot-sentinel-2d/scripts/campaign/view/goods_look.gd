class_name GoodsLook
extends RefCounted
## R6B: how a good is named and pictured, apart from the rules (data/campaign/looks.json). Artwork (R6C) goes into `icon`, one
## id at a time; until then, or if the file is missing, the good has a drawn sign.

const PATH := "res://data/campaign/looks.json"

static var _rows := {}


static func row(good: String) -> Dictionary:
	if _rows.is_empty():
		_rows = JSON.parse_string(FileAccess.get_file_as_string(PATH)).goods
	return _rows.get(good, {})


static func icon(good: String) -> Texture2D:
	var path := str(row(good).get("icon", ""))
	return load(path) if path != "" and ResourceLoader.exists(path) else ActionIcons.texture(str(row(good).get("mark", "")))


static func name_of(strings: Strings, good: String) -> String:
	return strings.t("item." + good)


static func tip(strings: Strings, ctx: SimContext, good: String) -> String:
	return CompanyPanel.item_tip(strings, ctx, good) if ctx.rules.items.has(good) else strings.t("item.%s.tip" % good)
