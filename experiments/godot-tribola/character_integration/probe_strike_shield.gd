extends SceneTree
## The caetra's pose through the falcata strike, in chest space, so any build's
## strike line can be compared or reproduced. Runs unchanged on M4.2, M4.2B,
## M4.2C and M4.2D: it reads only the pivot, the hand and the chest.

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
	visual.set_state(&"guard")
	for step in 90:
		visual.step(STEP)
	visual.request_strike()
	for frame in 60:
		visual.step(STEP)
		var item: Transform3D = pose.world("LeftHand") * pose.shield.transform
		var chest: Transform3D = pose.world("Spine2")
		var offset: Vector3 = chest.basis.inverse() * (item.origin - chest.origin)
		var normal: Vector3 = (chest.basis.inverse() * (item.basis.orthonormalized() * Vector3.BACK)).normalized()
		var blade: Transform3D = pose.world("RightHand") * pose.sword.transform
		var socket: Transform3D = pose.shield.transform
		print("STRIKE frame=", frame,
			" offset=", [snappedf(offset.x, 0.001), snappedf(offset.y, 0.001), snappedf(offset.z, 0.001)],
			" nose=", [snappedf(normal.x, 0.01), snappedf(normal.y, 0.01), snappedf(normal.z, 0.01)],
			" shield_y=", snappedf(item.origin.y, 0.01), " blade_tip_y=", snappedf(blade.origin.y + (blade.basis.y * pose._shaft_extent.y).y, 0.01),
			" socket_ok=", socket.basis.determinant() > 0.9)
	if visual.has_method("socket_report"):
		pass
	quit()
