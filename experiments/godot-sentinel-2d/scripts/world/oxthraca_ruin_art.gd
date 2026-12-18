extends RefCounted
## Original O3 texture set. All objects use the game's world axes and y-sort.
## Walls are projected from the authored line, not rotated frontal images:
## this preserves a vertical silhouette, true curved courses and navigable breaches.
const ROOT := "res://assets/locations/oxthraca/"
const STRUCTURES := {
	"ruin_hut": ["hut_a", "hut_b"],
	"ruin_footing": ["footing", "footing_b", "cistern"],
	"ruin_rafters": ["rafters", "roofless"],
	"ruin_store": ["grain_store", "granary"],
	"ruin_forge": ["workshop"],
	"ruin_tower": ["tower"],
	"ruin_bath": ["steam_bath"],
	"ruin_hearth": ["council_house"],
	"ruin_altar": ["rock_altar"],
}
const WIDTHS := {
	"ruin_hut": 49.0, "ruin_footing": 49.0, "ruin_rafters": 51.0,
	"ruin_store": 72.0, "ruin_forge": 72.0, "ruin_tower": 54.0,
	"ruin_bath": 85.0, "ruin_hearth": 93.0, "ruin_altar": 92.0
}
static var _cache: Dictionary = {}
static var _variant_index: Dictionary = {}
static var _variant_atlas: Texture2D
static var _cliff_atlas: Texture2D

static func _load_variant_index() -> void:
	if _variant_atlas != null:
		return
	_variant_atlas = load(ROOT + "unique_ruins.png")
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/scenarios/oxthraca-unique-models.json"))
	for entry: Dictionary in manifest.get("models", []):
		_variant_index[str(entry.id)] = entry.region

static func tex(id: String) -> Texture2D:
	if not _cache.has(id):
		if id.begins_with("cliff_"):
			if _cliff_atlas == null:
				_cliff_atlas = load(ROOT + "cliff_outcrops.png")
			var index := clampi(int(id.trim_prefix("cliff_"))-1,0,7)
			var cliff := AtlasTexture.new()
			cliff.atlas = _cliff_atlas
			cliff.region = Rect2((index % 4) * 120, floori(index / 4.0) * 112, 120, 112)
			cliff.filter_clip = true
			_cache[id] = cliff
		elif id.begins_with("unique_"):
			_load_variant_index()
			if not _variant_index.has(id):
				push_error("Missing O3 model: " + id)
				return tex("footing")
			var r: Array = _variant_index[id]
			var variant := AtlasTexture.new()
			variant.atlas = _variant_atlas
			variant.region = Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
			variant.filter_clip = true
			_cache[id] = variant
		else:
			_cache[id] = load(ROOT + id + ".png")
	return _cache[id]

static func height_at(p: Vector2, width: float) -> float:
	var erosion := sin(p.x * 0.038 + p.y * 0.051) * 0.42 + sin(p.x * 0.091 - p.y * 0.067) * 0.29
	return maxf(2.5, width * (1.45 + erosion) + 1.8)

## Organic cross-section and crown. The height is a deterministic function of
## world coordinates, so the end of one segment follows the next.
static func width_at(p: Vector2, width: float) -> float:
	return width * (0.62 + 0.11 * sin(p.x*.11 + p.y*.052) + 0.09 * cos(p.y*.16-p.x*.06))

## Local polygon points plus matching world-space texture samples, contiguous across adjacent segments.
static func draw_wall(c: CanvasItem, p: Dictionary, shade: float) -> void:
	var pos: Vector2 = p.pos
	var length: float = p.length
	var width: float = p.wall_width
	var along := Vector2.from_angle(float(p.rot))
	var normal := along.orthogonal()
	if normal.y < 0:
		normal = -normal
	var span := minf(0.94, length / 58.0)
	var u := shade * (1.0 - span)
	var dark := Color(0.84 + shade * 0.08, 0.85 + shade * 0.08, 0.82 + shade * 0.08)
	var cap := Color(1.0, 0.99, 0.94)
	var front_base := PackedVector2Array()
	var front_top := PackedVector2Array()
	var back_base := PackedVector2Array()
	var back_top := PackedVector2Array()
	var divisions := maxi(2, ceili(length / 5.5))
	for i in divisions + 1:
		var t := float(i) / float(divisions)
		var center := along * ((t-0.5)*length)
		var wp := pos + center
		var off := normal * width_at(wp,width)
		var height := height_at(wp,width)
		# Broken stones in the crest change the outline within each segment, not just at joints.
		var notch := sin(wp.x*.43 + wp.y*.21) * 1.65 + cos(wp.y*.54 - wp.x*.34)*1.3
		var lift := Vector2.UP * maxf(2.0,height+notch)
		front_base.append(center+off)
		back_base.append(center-off)
		front_top.append(center+off+lift)
		back_top.append(center-off+lift+Vector2.UP*sin(wp.x*.25)*1.2)
	# End caps are narrow and help the broken courses read from near-vertical angles.
	var k := divisions if along.y > 0 else 0
	if absf(along.y) > 0.025:
		quad(c,[back_base[k],front_base[k],front_top[k],back_top[k]],"wall_face",0.30,0.15,dark.darkened(0.08))
	for i in divisions:
		var tu := u + span*float(i)/float(divisions)
		var ts := span/float(divisions)
		if absf(along.x) > 0.025:
			quad(c,[front_base[i],front_base[i+1],front_top[i+1],front_top[i]],"wall_face",tu,ts,dark)
		quad(c,[front_top[i],front_top[i+1],back_top[i+1],back_top[i]],"wall_cap",tu,ts,cap)

static func quad(c: CanvasItem, points: Array, texture: String, u: float, span: float, color: Color) -> void:
	var poly := PackedVector2Array(points)
	# Tangent/height crossings on short or nearly edge-on segments must not produce an invalid polygon.
	if Geometry2D.triangulate_polygon(poly).is_empty():
		return
	c.draw_polygon(poly, PackedColorArray([color]),
		PackedVector2Array([Vector2(u,1),Vector2(u+span,1),Vector2(u+span,0),Vector2(u,0)]), tex(texture))
