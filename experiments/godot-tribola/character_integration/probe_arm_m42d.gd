extends SceneTree
## Left arm joints in guard and block, in metres relative to the chest, so the
## elbow can be judged by numbers instead of by eye.

const Demo := preload("res://character_integration/character_demo_m42.tscn")
const STEP := 1.0 / 60.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var demo: Node = Demo.instantiate()
	root.add_child(demo)
	demo.set_physics_process(false)
	for index in 5:
		await process_frame
	demo.select_character(1)
	await process_frame
	var visual = demo.visual
	var pose = visual.stance
	visual.stance.combat_mode = true
	if visual.has_method("reset_guard"):
		visual.reset_guard()
	for state in [&"guard", &"block"]:
		visual.set_state(state)
		for step in 120:
			visual.step(STEP)
		var chest: Transform3D = pose.world("Spine2")
		var shoulder: Vector3 = pose.world("LeftArm").origin
		var elbow: Vector3 = pose.world("LeftForeArm").origin
		var wrist: Vector3 = pose.world("LeftHand").origin
		# World heights, because a yawed and pitched chest makes chest-space
		# "above" a much weaker statement than it sounds.
		print("ARM ", state, " world_y shoulder=", snappedf(shoulder.y, 0.001),
			" elbow=", snappedf(elbow.y, 0.001), " wrist=", snappedf(wrist.y, 0.001),
			" elbow_minus_shoulder=", snappedf(elbow.y - shoulder.y, 0.001))
		print("ARM ", state,
			" shoulder=", _local(chest, shoulder),
			" elbow=", _local(chest, elbow),
			" wrist=", _local(chest, wrist),
			" block_amount=", snappedf(pose._block_amount, 0.01),
			" guard=", snappedf(pose._guard, 0.01))
	quit()


func _local(chest: Transform3D, point: Vector3) -> Array:
	var offset: Vector3 = chest.basis.inverse() * (point - chest.origin)
	return [snappedf(offset.x, 0.001), snappedf(offset.y, 0.001), snappedf(offset.z, 0.001)]
