class_name RomanCampArt
extends RefCounted
## Original transparent marching-camp sprites. A shared atlas avoids per-prop texture loads.
const ATLAS := preload("res://assets/locations/roman_camp/camp_props.png")
static var regions := {}
static var textures := {}

static func tex(id: String) -> Texture2D:
	if textures.has(id):
		return textures[id]
	if regions.is_empty():
		regions = JSON.parse_string(FileAccess.get_file_as_string("res://data/scenarios/roman-camp-art.json"))
	var a: Array = regions[id]
	var t := AtlasTexture.new()
	t.atlas = ATLAS
	t.region = Rect2(a[0], a[1], a[2], a[3])
	t.filter_clip = true
	textures[id] = t
	return t
