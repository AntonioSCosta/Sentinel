class_name RomanCampArt
extends RefCounted
## Stand-in: no camp is ever drawn in the lab.
const ATLAS: Texture2D = preload("res://assets/vau/rock.png")
static func tex(_id: String) -> Texture2D: return ATLAS
