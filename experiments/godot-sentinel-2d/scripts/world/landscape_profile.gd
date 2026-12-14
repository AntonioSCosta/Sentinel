extends Resource
## Art-only profile. Names are relative to assets/vau, without the PNG suffix.
## A new family member needs a transparent background and a bottom-centre pivot.
@export var seed_value: int = 147
@export_range(0, 320) var patch_count: int = 145
@export var bank_interval := Vector2i(16, 35)
@export var bank_stones := PackedStringArray(["rock", "granite"])
@export var rushes := PackedStringArray(["reed"])
@export var low_scrub := PackedStringArray(["heather", "scrub"])
@export var cliff_short := PackedStringArray(["bluff"])
@export var cliff_wide := PackedStringArray(["cliff"])
@export var border_trees := PackedStringArray(["oak", "holm", "pine", "fir", "copper", "poplar"])


func errors() -> PackedStringArray:
	var issues := PackedStringArray()
	if bank_interval.x < 4 or bank_interval.y < bank_interval.x:
		issues.append("bank_interval requires 4 <= min <= max")
	for family in [
		"bank_stones", "rushes", "low_scrub", "cliff_short", "cliff_wide", "border_trees"
	]:
		if get(family).is_empty():
			issues.append("Empty landscape family: " + family)
		for id in get(family):
			if not ResourceLoader.exists("res://assets/vau/%s.png" % id):
				issues.append("Missing texture in %s: %s" % [family, id])
	return issues
