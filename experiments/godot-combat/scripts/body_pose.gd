class_name BodyPose
extends SkeletonModifier3D
## Procedural torso layer on top of the animation clip: pelvis/spine/neck offsets in degrees
## [pitch, yaw, roll] about the fighter's own axes (the same BODY data as moves.js).
## `spine` is shared over spine_01..03. Runs after the AnimationPlayer, before the arm IK.

var pose := {&"pelvis": Vector3.ZERO, &"spine": Vector3.ZERO, &"neck": Vector3.ZERO}
var twist := 0.0  # extra yaw (deg) shared over the spine: the chest keeps facing the foe while the legs strafe

func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	_apply(sk, "pelvis", pose[&"pelvis"], 1.0)
	var sp: Vector3 = pose[&"spine"] + Vector3(0, twist, 0)
	for b in ["spine_01", "spine_02", "spine_03"]:
		_apply(sk, b, sp, 1.0 / 3.0)
	_apply(sk, "neck_01", pose[&"neck"], 1.0)

func _apply(sk: Skeleton3D, bone: String, deg: Vector3, share: float) -> void:
	var i := sk.find_bone(bone)
	if i < 0 or deg == Vector3.ZERO:
		return
	# fighter axes -> bone-local: bone rest orientation is unknown, so rotate in the skeleton's frame:
	# pitch about +X (lean forward positive), yaw about +Y, roll about +Z, applied to the pose in object space.
	var q := Quaternion.from_euler(Vector3(deg_to_rad(deg.x), deg_to_rad(deg.y), deg_to_rad(deg.z)) * share)
	var parent := sk.get_bone_parent(i)
	var parent_global := sk.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
	var g := sk.get_bone_global_pose(i)
	var rotated := Transform3D(Basis(q) * g.basis, g.origin)
	var local := parent_global.affine_inverse() * rotated
	sk.set_bone_pose_rotation(i, local.basis.get_rotation_quaternion())
