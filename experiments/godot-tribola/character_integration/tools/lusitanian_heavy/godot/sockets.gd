## Lusitanian Heavy equipment sockets (Roman Light V1.1 pattern): each item's transform in model space at the T-pose
## rest, its grip on the procedural fist's handle line printed by build_velite_grip_curl.py. Shared by validate.gd
## and cook_v11.gd so both place the kit identically.

const GRIP_LEFT := Vector3(0.8069, 1.3667, -0.0352)
const GRIP_RIGHT := Vector3(-0.8121, 1.3607, -0.0641)
# V1's forearm bone lengths (m). A rig with shorter arms (V1.5, reshape_v15.py: the arm scaled about the shoulder ball)
# has its fist, and so its grip, at the same fraction of the way out from that ball.
const FOREARM_V1 := {"Left": 0.2385006, "Right": 0.2414169}


## The grip point of `side`'s fist on this skeleton (model space, T-pose rest): GRIP_LEFT/GRIP_RIGHT scaled about the
## shoulder ball by the forearm's length against V1's. V1 to V1.4 give the constants back (ratio 1).
static func grip_for(skel: Skeleton3D, side: String) -> Vector3:
	var a := skel.get_bone_global_rest(skel.find_bone("mixamorig_" + side + "Arm")).origin
	var k := skel.get_bone_rest(skel.find_bone("mixamorig_" + side + "ForeArm")).origin.length() / float(FOREARM_V1[side])
	return a + k * ((GRIP_LEFT if side == "Left" else GRIP_RIGHT) - a)


## Falcata: grip at its origin, blade +Z on the thumb side, edge and pommel hook (+Y, the blade lies in its YZ plane)
## on the knuckles' side, along the forearm (-X at the T-pose): a hammer grip, so with the thumb up the edge leads the
## cut and the flat faces sideways. (V1 had the edge on the palm side, -Y: the blade showed its flat to the opponent and
## curved sideways out of the cut, V1.1 review.) flip: blade on the little-finger side (reverse grip).
static func falcata(grip := GRIP_RIGHT, flip := false) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI) if flip else Basis(Vector3(0, 1, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1)), grip)


## Spear: grip at its origin, head +Z.
static func spear(grip := GRIP_RIGHT) -> Transform3D:
	return Transform3D(Basis(), grip)


## Spear in the V1.2 underhand grip: the shaft crosses the palm diagonally, as a fist closes on a pole (from the heel of
## the hand to the root of the index finger), so the head leaves the thumb side tilted SPEAR_DIAG degrees toward the
## fingers (-X at the T-pose, palm down) instead of square to the forearm. The grip point stays the fist's handle line.
const SPEAR_DIAG := 25.0
static func spear_diag(grip := GRIP_RIGHT) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -deg_to_rad(SPEAR_DIAG)), grip)


## Spear in the V1.4 overhand grip (the high guard and the overhead thrust): the same diagonal line through the fist as
## spear_diag, turned end for end (180° about the back of the hand's axis), so the head leaves the little-finger side:
## with the hand by the ear and the knuckles up, the point runs forward and down past the thumb's opposite side, as in the
## overarm grip of Greek vase painting and of reenactors' over-the-shield thrusts.
static func spear_over(grip := GRIP_RIGHT) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI - deg_to_rad(SPEAR_DIAG)), grip)


## V1.2 helmet (build_helmet.gd): built in model space at the T-pose rest, so its socket on the Head bone is the identity
## model transform. HELMET_CENTER: the skull centre its shape is measured from (model space, m), shared with validate.gd.
const HELMET_CENTER := Vector3(-0.0025, 1.66, -0.016)
static func helmet() -> Transform3D:
	return Transform3D()


## V1's falcata socket (edge and hook on the palm side, -Y at the T-pose), kept to render V1 and the first V1.1 review
## as they were (validate.gd --kit-sockets v1).
static func falcata_v1(grip := GRIP_RIGHT) -> Transform3D:
	return Transform3D(Basis(Vector3.FORWARD, PI), grip)


## Caetra: handle along its X at z = -0.06, face +Z; handle -> fist axis (Z), face -> along the forearm (+X).
static func caetra(grip := GRIP_LEFT) -> Transform3D:
	var b := Basis(Vector3(0, 0, 1), Vector3(0, -1, 0), Vector3(1, 0, 0))
	return Transform3D(b, grip - b * Vector3(0, 0, -0.06))


## Caetra carried at rest: the same handle in the same fist, the board turned 90° about the handle so the face lies on
## the back of the hand (+Y at the T-pose) instead of along the forearm. With the arm hanging the board then hangs at the
## flank, face out, and the wrist stays straight; the punch grip (caetra) needs the wrist bent 77-92° for the same board.
static func caetra_carry(grip := GRIP_LEFT) -> Transform3D:
	var b := Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0))
	return Transform3D(b, grip - b * Vector3(0, 0, -0.06))


## V1.4 carry: the same fist on the same handle, the board turned CARRY_TILT about the handle so the knuckles, not the
## wrist, lie against its back (with caetra_carry the wrist joint sat 1.5 cm behind the back face and its skin came
## through the board: validate.gd shield-arm check).
const CARRY_TILT := -25.0
static func caetra_carry_v14(grip := GRIP_LEFT) -> Transform3D:
	var b := Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)) * Basis(Vector3.RIGHT, deg_to_rad(CARRY_TILT))
	return Transform3D(b, grip - b * Vector3(0, 0, -0.06))
