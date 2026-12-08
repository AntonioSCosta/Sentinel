extends SceneTree
## M4.2C diagnosis. Reads the authored clips with the pose layer switched off, so
## the locomotion posture is the animation's own and not a procedural target.
## Also reports the effective clip playback rate per state: clip_rate must only
## affect the strike.

const Demo := preload("res://character_integration/character_demo_m42.tscn")
const STEP := 1.0 / 60.0
const BONES := ["Spine2", "LeftArm", "LeftForeArm", "LeftHand", "RightArm", "RightForeArm",
	"RightHand", "LeftFoot", "RightFoot", "LeftUpLeg", "RightUpLeg", "Head"]

var demo: Node
var rig: Skeleton3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	demo = Demo.instantiate()
	root.add_child(demo)
	demo.set_physics_process(false)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_2
	key.pressed = true
	demo._unhandled_input(key)
	var visual = demo.visual
	if visual == null:
		printerr("no lusitanian visual")
		quit(1)
		return
	rig = visual.actor.skeleton
	var player: AnimationPlayer = visual.actor.player
	print("clip library: ", player.get_animation_list())
	# Hide the equipment and disable the pose layer: this is the raw clip.
	demo._equipment_visible = false
	for slot: String in demo.soldier.mounted:
		demo.soldier.show_slot(slot, false)
	if visual.stance != null:
		visual.stance.combat_mode = false
	visual.pose = null
	for state: StringName in [&"guard", &"walk", &"run"]:
		_measure(visual, player, state)
	quit()


func _measure(visual, player: AnimationPlayer, state: StringName) -> void:
	visual.set_state(state)
	for index in 40:
		visual.step(STEP)
	var length := player.current_animation_length
	var start := player.current_animation_position
	for index in 30:
		visual.step(STEP)
	var speed := (player.current_animation_position - start) / (30.0 * STEP)
	if speed < 0.0:
		speed += length
		speed /= (30.0 * STEP)
	print("== %s | clip %s | length %.3f s | playback %.3f x" % [state, player.current_animation, length, speed])
	var count := 8
	var span := int(round(length / STEP / count))
	for sample in count:
		for index in span:
			visual.step(STEP)
		_row(player, sample, length)


func _row(player: AnimationPlayer, sample: int, length: float) -> void:
	var parts := PackedStringArray()
	parts.append("t=%.2f" % player.current_animation_position)
	for side: String in ["Left", "Right"]:
		var shoulder := _world(rig.find_bone("mixamorig_" + side + "Arm")).origin
		var elbow := _world(rig.find_bone("mixamorig_" + side + "ForeArm")).origin
		var hand := _world(rig.find_bone("mixamorig_" + side + "Hand")).origin
		var upper := (elbow - shoulder).normalized()
		var fore := (hand - elbow).normalized()
		var drop := rad_to_deg(acos(clampf(upper.dot(Vector3.DOWN), -1.0, 1.0)))
		var flex := 180.0 - rad_to_deg(acos(clampf(upper.dot(fore), -1.0, 1.0)))
		var chest := _chest_origin()
		var hand_rel := chest.affine_inverse() * hand
		parts.append("%s drop %.0f flex %.0f hand(%.2f %.2f %.2f)" % [side, drop, flex, hand_rel.x, hand_rel.y, hand_rel.z])
	var hips := _world(rig.find_bone("mixamorig_Hips")).origin
	var lf := _world(rig.find_bone("mixamorig_LeftFoot")).origin
	var rf := _world(rig.find_bone("mixamorig_RightFoot")).origin
	parts.append("stride %.3f hips_y %.3f" % [(lf - rf).z, hips.y])
	print("  ", " | ".join(parts))


func _chest_origin() -> Transform3D:
	return _world(rig.find_bone("mixamorig_Spine2"))


func _world(index: int) -> Transform3D:
	return rig.global_transform * rig.get_bone_global_pose(index)
