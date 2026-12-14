## Viriato V1 equipment sockets: each item's transform in model space at the T-pose rest (glTF axes: +Z forward, left
## +X, metres). The fists are Viriato's own (grip_30fps.py on viriato_v1_grip.glb: the handle line through each closed
## Grip_ morph, axis along Z); the falcata and caetra holds are the Lusitanian Heavy ones (lusitanian_heavy/godot/
## sockets.gd: same kit models, same fist convention), the javelin and the caetra rim holds are new.
## The rest sockets of the carried kit (caetra on the back, scabbard at the hip) come from build_kit.py, measured
## against the body: see viriato_kit_sockets.json.

const GRIP_LEFT := Vector3(0.7684, 1.3663, -0.0358)
const GRIP_RIGHT := Vector3(-0.762, 1.3671, -0.0384)
## LUS-EQ-005 (build_kit.py): origin at the balance point, point +Z; the left hand holds a spare LEFT_JAV_LOW below it
## so the right hand can take that javelin at its own balance point without the hands meeting.
const JAV_DIAG := 25.0
const LEFT_JAV_LOW := 0.12
## Caetra rim holds: the fist closed on the rim at RIM_R from the centre, the board hanging on the palm side.
const RIM_R := 0.272


## Falcata (sockets.gd): grip at its origin, blade +Z on the thumb side, edge and hook +Y on the knuckles' side.
static func falcata(grip := GRIP_RIGHT) -> Transform3D:
	return Transform3D(Basis(Vector3(0, 1, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1)), grip)


## Caetra punch grip (sockets.gd): handle along its X at z = -0.06, face +Z; handle -> fist axis, face -> forearm.
static func caetra(grip := GRIP_LEFT) -> Transform3D:
	var b := Basis(Vector3(0, 0, 1), Vector3(0, -1, 0), Vector3(1, 0, 0))
	return Transform3D(b, grip - b * Vector3(0, 0, -0.06))


## Caetra carried at the flank (sockets.gd caetra_carry_v14): the board on the back of the hand, tilted -25° about
## the handle so the knuckles, not the wrist, lie against it.
static func caetra_carry(grip := GRIP_LEFT) -> Transform3D:
	var b := Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)) * Basis(Vector3.RIGHT, deg_to_rad(-25.0))
	return Transform3D(b, grip - b * Vector3(0, 0, -0.06))


## Javelin in either fist: the shaft through the fist's handle line, the point leaving the thumb side tilted JAV_DIAG
## toward the fingers (sockets.gd spear_diag; the fingers point -X on the right hand, +X on the left). [along]: where
## on the shaft the fist is, from the balance point (m, + toward the point).
static func javelin(side: String, along := 0.0) -> Transform3D:
	var grip := GRIP_RIGHT if side == "Right" else GRIP_LEFT
	var b := Basis(Vector3.UP, deg_to_rad(-JAV_DIAG if side == "Right" else JAV_DIAG))
	return Transform3D(b, grip - b * Vector3(0, 0, along))


## Caetra held by its rim: the fist's handle line along the rim's tangent at angle [theta] (radians, in the board's
## XY plane), the board hanging on the palm side (-Y at the T-pose), its face along +X (left fist) or -X (right).
static func caetra_rim(side: String, theta: float) -> Transform3D:
	var grip := GRIP_RIGHT if side == "Right" else GRIP_LEFT
	var t := Vector3(-sin(theta), cos(theta), 0.0)
	var u := Vector3(cos(theta), sin(theta), 0.0)
	var src := Basis(t, -u, Vector3(0, 0, 1))  # columns: tangent, inward, face
	var dst := Basis(Vector3(0, 0, 1), Vector3(0, -1, 0), Vector3(1, 0, 0)) if side == "Left" else Basis(Vector3(0, 0, -1), Vector3(0, -1, 0), Vector3(-1, 0, 0))
	var b := dst * src.inverse()
	return Transform3D(b, grip - b * (u * RIM_R))
