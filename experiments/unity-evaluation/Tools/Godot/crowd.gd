extends Node3D

const COUNTS := [1, 10, 25, 50, 100, 200]
const STATES := ["idle", "walk", "run", "combat"]
const BODY := preload("res://Roman.glb")
const SHIELD := preload("res://Scutum.glb")
const SWORD := preload("res://Gladius.glb")
const LIBRARY := preload("res://heavy_v2s_m22_anims.res")
const TRACKS := {"idle": "Idle", "walk": "walking_2_inplace", "run": "Running", "guard": "Combat_Stance",
	"attack": "Triple_Combo_Attack_inplace"}

var roster: Node3D
var displayed: Array[Node3D] = []
var players: Array[AnimationPlayer] = []
var starts: Array[Vector3] = []
var motion := 0
var elapsed := 0.0
var ready_to_measure := false
var output: String
var viewport_rid: RID
var clips := AnimationLibrary.new()

func _ready() -> void:
	var requested := OS.get_cmdline_user_args()
	if requested.size() != 1:
		printerr("Expected an absolute result directory.")
		get_tree().quit(2)
		return
	output = requested[0]
	DirAccess.make_dir_recursive_absolute(output)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	viewport_rid = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport_rid, true)
	arena()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if get_window().size != Vector2i(1600, 900):
		printerr("Expected 1600x900 client resolution.")
		get_tree().quit(3)
		return
	var setup := FileAccess.open(output.path_join("setup.txt"), FileAccess.WRITE)
	setup.store_string("engine=%s\ngpu=%s\nresolution=1600x900\nvsync=0\nvariant=paired\nshadow_distance=32\n" % [
		Engine.get_version_info()["string"], RenderingServer.get_video_adapter_name()])
	setup.close()
	await measure()

func arena() -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(72, 72)
	ground.mesh = plane
	var soil := StandardMaterial3D.new()
	soil.albedo_color = Color(0.39, 0.32, 0.25)
	soil.roughness = 0.96
	ground.material_override = soil
	add_child(ground)

	var environment := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color(0.54, 0.66, 0.74)
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color(0.46, 0.49, 0.45)
	settings.ambient_light_energy = 0.7
	environment.environment = settings
	add_child(environment)

	var sunlight := DirectionalLight3D.new()
	sunlight.rotation_degrees = Vector3(-43, 141, 0)
	sunlight.light_color = Color(1.0, 0.91, 0.78)
	sunlight.light_energy = 1.3
	sunlight.shadow_enabled = true
	sunlight.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sunlight.directional_shadow_max_distance = 32
	add_child(sunlight)

	var view := Camera3D.new()
	view.position = Vector3(0, 19.5, -23.5)
	view.fov = 52
	view.near = 0.06
	view.far = 125
	add_child(view)
	view.look_at(Vector3(0, 0.7, 2))

func _mount(skeleton: Skeleton3D, bone: String, mesh: PackedScene, offset: Vector3,
		angles: Vector3, factor: float, convert: bool) -> void:
	var socket := BoneAttachment3D.new()
	socket.bone_name = bone
	skeleton.add_child(socket)
	var piece := mesh.instantiate() as Node3D
	var rotation := Basis.from_euler(angles * PI / 180.0)
	if convert:
		rotation = rotation * Basis(Vector3.RIGHT, PI / 2.0)
	piece.transform = Transform3D(rotation.scaled(Vector3.ONE * factor), offset)
	socket.add_child(piece)

func _spawn(amount: int, state: int) -> void:
	ready_to_measure = false
	if is_instance_valid(roster):
		roster.free()
	roster = Node3D.new()
	add_child(roster)
	displayed.clear()
	starts.clear()
	players.clear()
	elapsed = 0.0
	motion = state
	var columns := mini(16, ceili(sqrt(amount * 1.33)))
	var rows := ceili(float(amount) / columns)
	for index in amount:
		var actor := BODY.instantiate() as Node3D
		roster.add_child(actor)
		var rig := actor.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var anim := actor.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		if clips.get_animation_list().is_empty():
			for logical: String in TRACKS:
				var take: Animation = anim.get_animation(TRACKS[logical]) if logical == "walk" else LIBRARY.get_animation(TRACKS[logical])
				var clip := take.duplicate() as Animation
				if logical == "attack":
					clip.length = 1.31
					clip.loop_mode = Animation.LOOP_NONE
				else:
					clip.loop_mode = Animation.LOOP_LINEAR
				clips.add_animation(logical, clip)
		anim.add_animation_library("paired", clips)
		var gait: String = "guard" if motion == 3 else STATES[motion]
		anim.play("paired/" + gait)
		anim.seek(fposmod(index * 0.618034, 1.0) * clips.get_animation(gait).length, true)
		for skin: MeshInstance3D in actor.find_children("*", "MeshInstance3D", true, false):
			for shape: String in ["Grip_Left", "Grip_Right"]:
				var id := skin.find_blend_shape_by_name(shape)
				if id >= 0:
					skin.set_blend_shape_value(id, 1.0)
		_mount(rig, "mixamorig_LeftHand", SHIELD, Vector3(0.0276, 0.0456, 0.0275), Vector3(3.6, 49.0, 168.6), 0.95, false)
		_mount(rig, "mixamorig_RightHand", SWORD, Vector3(-0.02372309, 0.07070489, 0.0273626), Vector3(-55.4, 37.7, 82.6), 1.0, true)
		var row := floori(float(index) / columns)
		var width := mini(columns, amount - row * columns)
		starts.append(Vector3(((index % columns) - (width - 1) * 0.5) * 1.65, 0,
			(row - (rows - 1) * 0.5) * 1.65))
		displayed.append(actor)
		players.append(anim)
	ready_to_measure = true
	_process(0.0)

func _process(delta: float) -> void:
	if not ready_to_measure:
		return
	var previous := elapsed
	elapsed += delta
	for i in displayed.size():
		var offset := 0.0
		var heading := 155.0
		if motion == 1 or motion == 2:
			var speed := 0.97 if motion == 1 else 4.62
			var phase := fposmod(elapsed * speed, 19.6)
			offset = 4.9 - absf(phase - 9.8)
			heading = 0.0 if phase < 9.8 else 180.0
		displayed[i].position = starts[i] + Vector3(0, 0, offset)
		displayed[i].rotation_degrees.y = -heading
		if motion == 3:
			var a := previous + i * 0.043
			var b := elapsed + i * 0.043
			if floori(a / 2.6) < floori(b / 2.6):
				players[i].play("paired/attack", 0.10)
				players[i].queue("paired/guard")

func measure() -> void:
	var summary := FileAccess.open(output.path_join("summary.csv"), FileAccess.WRITE)
	summary.store_line("count,state,frames,fps,p50_ms,p95_ms,p99_ms,crowd_ready_ms")
	for amount: int in COUNTS:
		for state in STATES.size():
			var started := Time.get_ticks_usec()
			_spawn(amount, state)
			await RenderingServer.frame_post_draw
			var ready := (Time.get_ticks_usec() - started) / 1000.0
			await get_tree().create_timer(5.0).timeout
			var values: Array[float] = []
			var samples: Array[String] = ["frame_ms,render_cpu_ms,gpu_ms,draw_calls,primitives,video_allocator_bytes"]
			await RenderingServer.frame_post_draw
			var last := Time.get_ticks_usec()
			var end := last + 15000000
			while last < end:
				await RenderingServer.frame_post_draw
				var stamp := Time.get_ticks_usec()
				var frame := (stamp - last) / 1000.0
				last = stamp
				values.append(frame)
				var cpu := RenderingServer.get_frame_setup_time_cpu() + RenderingServer.viewport_get_measured_render_time_cpu(viewport_rid)
				var gpu := RenderingServer.viewport_get_measured_render_time_gpu(viewport_rid)
				samples.append("%f,%s,%s,%d,%d,%d" % [frame, _positive(cpu), _positive(gpu),
					Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
					Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
					Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)])
			var raw := FileAccess.open(output.path_join("%d-%s.csv" % [amount, STATES[state]]), FileAccess.WRITE)
			raw.store_string("\n".join(samples) + "\n")
			raw.close()
			var fps := values.size() * 1000.0 / float(values.reduce(func(a: float, b: float) -> float: return a + b, 0.0))
			values.sort()
			summary.store_line("%d,%s,%d,%f,%f,%f,%f,%f" % [amount, STATES[state], values.size(), fps,
				_pct(values, 0.5), _pct(values, 0.95), _pct(values, 0.99), ready])
			summary.flush()
	summary.close()
	var marker := FileAccess.open(output.path_join("complete.txt"), FileAccess.WRITE)
	marker.store_line("24 scenarios")
	marker.close()
	get_tree().quit()

func _positive(value: float) -> String:
	return str(value) if value > 0 else ""

func _pct(values: Array[float], percentile: float) -> float:
	return values[maxi(0, ceili(values.size() * percentile) - 1)]
