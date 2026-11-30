extends Node3D
## Dev tool: renders the retargeted clips to PNG frames (run under xvfb with the OpenGL renderer).
## godot --rendering-driver opengl3 --path . res://scenes/preview.tscn -- out_dir clip1,clip2 t0,t1,t2 yaw

var body: Node3D
var skel: Skeleton3D
var ap := AnimationPlayer.new()

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0]
	var clips := (args[1] as String).split(",")
	var times := (args[2] as String).split(",")
	var yaw := float(args[3]) if args.size() > 3 else 0.0
	body = (load("res://assets/chars/body.glb") as PackedScene).instantiate()
	add_child(body)
	skel = body.find_children("*", "Skeleton3D", true, false)[0]
	add_child(ap)
	ap.root_node = ap.get_path_to(self)
	ap.add_animation_library("", Retarget.build_library([load("res://assets/chars/anim_ual1.glb"), load("res://assets/chars/anim_ual2.glb")], skel, self))
	var cam := Camera3D.new(); add_child(cam)
	cam.position = Vector3(sin(yaw) * 3.2, 1.2, cos(yaw) * 3.2); cam.look_at(Vector3(0, 1.0, 0)); cam.current = true
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-50, 30, 0); add_child(sun)
	var env := WorldEnvironment.new(); env.environment = Environment.new(); env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color(0.55, 0.6, 0.65)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color = Color(0.7, 0.7, 0.7); add_child(env)
	await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(out_dir)
	for c in clips:
		for t in times:
			ap.play(c); ap.seek(float(t), true); ap.pause()
			await get_tree().process_frame; await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out_dir, c, t])
	print("clips=", ap.get_animation_list())
	get_tree().quit()
