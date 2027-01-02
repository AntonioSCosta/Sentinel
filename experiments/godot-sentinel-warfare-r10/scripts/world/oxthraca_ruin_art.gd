extends RefCounted
## Stand-in: no ruins are ever drawn in the lab.
const STRUCTURES := {}
const WIDTHS := {}
static func tex(_id: String) -> Texture2D: return RomanCampArt.ATLAS
static func draw_wall(_c: CanvasItem, _p: Dictionary, _h: float) -> void: pass
static func height_at(_p: Vector2, _w: float) -> float: return 0.0
