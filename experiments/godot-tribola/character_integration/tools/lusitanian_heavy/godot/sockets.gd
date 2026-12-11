## Lusitanian Heavy equipment sockets (Roman Light V1.1 pattern): each item's transform in model space at the T-pose
## rest, its grip on the procedural fist's handle line printed by build_velite_grip_curl.py. Shared by validate.gd
## and cook_v11.gd so both place the kit identically.

const GRIP_LEFT := Vector3(0.8069, 1.3667, -0.0352)
const GRIP_RIGHT := Vector3(-0.8121, 1.3607, -0.0641)


## Falcata: grip at its origin, blade +Z, pommel hook (+Y) over the fingers, which wrap under the handle.
## flip: blade on the little-finger side (reverse grip) instead of the thumb side.
static func falcata(grip := GRIP_RIGHT, flip := false) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI) if flip else Basis(Vector3.FORWARD, PI), grip)


## Spear: grip at its origin, head +Z.
static func spear(grip := GRIP_RIGHT) -> Transform3D:
	return Transform3D(Basis(), grip)


## Caetra: handle along its X at z = -0.06, face +Z; handle -> fist axis (Z), face -> along the forearm (+X).
static func caetra(grip := GRIP_LEFT) -> Transform3D:
	var b := Basis(Vector3(0, 0, 1), Vector3(0, -1, 0), Vector3(1, 0, 0))
	return Transform3D(b, grip - b * Vector3(0, 0, -0.06))
