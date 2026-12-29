class_name GameArt
extends RefCounted
## R6A: the animals, drawn here from a few letters a row (no picture files): a hare, a red deer and a boar, seen from the side.

const INKS := {"b": Color("8a5a34"), "d": Color("5f3c22"), "l": Color("c79a68"), "w": Color("e9dcc0"), "k": Color("2a1d14"), "g": Color("574a40"), "h": Color("80705f")}
const ROWS := {
	"hare": ["..........l..l..", "..........l.ll..", "..........llb...", ".........bbbb...", "...bbbb..bkbbb..", "..bbbbbbbbbbb...", ".wbbbbbbbbbb....", ".wbbbbbbbbl.....", "..bbbb.bbl......", "..dd...d.d......", ".ddd...dd.d.....", "................"],
	"deer": ["..........d.d.d.d", "..........dd..dd.", "...........d.dd..", "...........bbb...", "...........bkbb..", "...........bbbb..", "..........bbb....", "..bbbbbbbbbbb....", ".wbbbbbbbbbbb....", ".wbbbbbbbbbb.....", "..bbblllllbb.....", "..bb.....b.b.....", "..d.d....d.d.....", "..d.d....d.d.....", "..k.k....k.k....."],
	"boar": ["....g.g.g.......", "...ggggggggg....", "..gghhhhhhgggg..", ".ggghhhhhhggkgg.", "gggghhhhhhgggggg", "g.ggggggggggggwg", "..ggggggggggg.w.", "..ggggggggg.....", "..gg.gg.gg......", "..kk.kk.kk......"],
}
static var _made := {}


static func icon(kind: String, px := 2) -> ImageTexture:
	var key := kind + str(px)
	if not _made.has(key):
		var rows: Array = ROWS[kind]
		var img := Image.create(17, 15, false, Image.FORMAT_RGBA8)
		for y in rows.size():
			for x in str(rows[y]).length():
				if rows[y][x] != ".": img.set_pixel(x, 15 - rows.size() + y, INKS[rows[y][x]])
		img.resize(17 * px, 15 * px, Image.INTERPOLATE_NEAREST)
		_made[key] = ImageTexture.create_from_image(img)
	return _made[key]


## The animal on a pale disc, for the map: one picture, so that twenty of them cost twenty drawings and not sixty.
static func token(kind: String) -> ImageTexture:
	if not _made.has("o" + kind):
		var img := Image.create(36, 36, false, Image.FORMAT_RGBA8)
		for y in 36:
			for x in 36:
				var d := Vector2(x + 0.5, y + 0.5).distance_to(Vector2(18, 18))
				var c := Color(0.83, 0.74, 0.55, 0.92).lerp(Color(0.20, 0.14, 0.08), clampf(d - 15.2, 0.0, 1.0))
				c.a *= clampf(17.5 - d, 0.0, 1.0)
				img.set_pixel(x, y, c)
		var beast := icon(kind).get_image()
		beast.resize(26, 23, Image.INTERPOLATE_LANCZOS)
		img.blend_rect(beast, Rect2i(0, 0, 26, 23), Vector2i(5, 6))
		_made["o" + kind] = ImageTexture.create_from_image(img)
	return _made["o" + kind]
