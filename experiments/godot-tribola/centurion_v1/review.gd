extends Node3D
## Standalone presentation of the candidate. No Match, UnitFactory or autoload.
const CLIPS := ["RC_Stand","RC_Idle", "RC_Walk", "RC_Jog"]
var model: Node3D
var player: AnimationPlayer
var material_cache := {}
var cam := Camera3D.new()
var lod := 0
var yaw := 0.0
var zoom := 2.37
var focus_y := 1.03
var clip := 0
var companions: Array[Node3D] = []
var help := Label.new()
var status := Label.new()
var paused := false
var spinning := false
var compare := false
var pt := OS.get_locale_language() == "pt"
var interface := CanvasLayer.new()
var pieces := {"Insignia":true, "Sagum":true, "Montefortino":true}

func lamp(pos: Vector3, color: Color, power: float, shadow := false) -> void:
	var l := DirectionalLight3D.new()
	add_child(l)
	l.position = pos
	l.look_at(Vector3.ZERO)
	l.light_color = color
	l.light_energy = power
	l.shadow_enabled = shadow
	l.directional_shadow_max_distance = 12.0
	l.shadow_bias = .012
	l.shadow_normal_bias = .45

func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("1a1918")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("dad9ec")
	env.ambient_light_energy = .37
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	lamp(Vector3(-3,4,4),Color("ffead5"),1.06,true)
	lamp(Vector3(3,1,2),Color("bccfe8"),.43)
	lamp(Vector3(2,3,-4),Color("ffdeab"),1.16)
	add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.current = true
	# A matte infinity backdrop fades to charcoal. Keep lighting on the model independent.
	var backdrop := MeshInstance3D.new()
	var screen := QuadMesh.new()
	screen.size = Vector2(2,2)
	backdrop.mesh = screen
	backdrop.extra_cull_margin = 100
	backdrop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var matte := ShaderMaterial.new()
	matte.shader = Shader.new()
	matte.shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform float footline = 0.94;
uniform float span = 3.0;
void vertex() { POSITION = vec4(VERTEX.xy, 0.00001, 1.0); }
void fragment() {
	vec2 p = (SCREEN_UV - vec2(.5,.46)) * vec2(VIEWPORT_SIZE.x/VIEWPORT_SIZE.y, 1.);
	float falloff = exp(-4.3*dot(p,p));
	float grain = fract(52.982 * fract(dot(FRAGCOORD.xy,vec2(.06711,.005837))));
	vec3 base = mix(vec3(.012,.011,.010),vec3(.058,.041,.028),falloff);
	float floor_line = smoothstep(footline-.15,footline+.06,SCREEN_UV.y);
	base += vec3(.034,.024,.016) * floor_line;
	vec2 d = vec2((SCREEN_UV.x-.5)*span, (SCREEN_UV.y-footline)*span*9.);
	base *= 1.-.6*exp(-dot(d,d)*6.);
	ALBEDO = base*(.976+.048*grain);
}
"""
	backdrop.material_override = matte
	backdrop.name = "Backdrop"
	add_child(backdrop)
	add_child(interface)
	interface.add_child(help)
	interface.add_child(status)
	for label in [status,help]:
		label.add_theme_font_size_override("font_size",15)
		label.add_theme_color_override("font_color",Color("debc84"))
	status.position = Vector2(24,22)
	help.position = Vector2(24,56)
	help.text = "Drag  ·  Rotate      Wheel  ·  Zoom      F / S / B  ·  Views\nSpace  ·  Motion     P  ·  Pause     T  ·  Turntable\n1 / 2 / 3  ·  LOD      C  ·  Compare     H  ·  Hide\nM  ·  Mantle      G  ·  Helmet      V  ·  Feathers"
	if pt:
		help.text = "Arrastar  ·  Rodar      Roda  ·  Zoom      F / S / B  ·  Vistas\nEspaço  ·  Animação     P  ·  Pausa     T  ·  Rotação\n1 / 2 / 3  ·  LOD      C  ·  Comparar     H  ·  Ocultar\nM  ·  Manto      G  ·  Capacete      V  ·  Penas"
	load_level(0)
	view()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--reel="): reel.call_deferred(arg.trim_prefix("--reel="))
		if arg.begins_with("--capture="): capture.call_deferred(arg.trim_prefix("--capture="))

func load_level(level: int) -> void:
	var phase := player.current_animation_position if player != null else 0.
	if model != null: model.free()
	lod = level
	model = load("res://centurion_v1/models/Centurion_LOD%d.glb" % lod).instantiate()
	add_child(model)
	# Godot 4.7 can import COLOR_0 on a skinned mesh with albedo modulation disabled.
	for mesh in model.find_children("*","MeshInstance3D",true,false):
		if mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR] == null: continue
		# The three exports share the same six materials. Avoid extra copies while switching.
		var template: StandardMaterial3D = mesh.mesh.surface_get_material(0)
		var key := template.resource_name
		if not material_cache.has(key):
			var m: StandardMaterial3D = template.duplicate()
			m.vertex_color_use_as_albedo = true
			m.vertex_color_is_srgb = false
			material_cache[key] = m
		mesh.material_override = material_cache[key]
	player = model.find_child("AnimationPlayer",true,false)
	for c in CLIPS:
		player.get_animation(c).loop_mode = Animation.LOOP_LINEAR
	motion()
	player.seek(phase,true)
	apply_pieces()
	view()

func apply_pieces() -> void:
	for key in pieces:
		model.find_child(key,true,false).visible = pieces[key]
	model.find_child("Insignia",true,false).visible = pieces.Insignia and pieces.Montefortino
	model.find_child("Fibula",true,false).visible = pieces.Sagum

func motion() -> void:
	player.play(CLIPS[clip],0. if paused else .15)
	player.speed_scale = 0. if paused else 1.
	if paused: player.advance(0.)
	for a in companions:
		var ap := a.get_node("Anim") as AnimationPlayer
		ap.play(["Idle","Idle","Walk","Jog_Fwd"][clip],0. if paused else .15)
		ap.speed_scale = player.speed_scale
		if paused: ap.advance(0.)
	status.text = "CENTVRIO    /    147 BCE      ·      LOD %d      ·      %s" % [lod,CLIPS[clip].trim_prefix("RC_")]

	if pt: status.text = "CENTURIÃO    /    147 a.C.      ·      LOD %d      ·      %s" % [lod,["Em posição","Repouso","Marcha","Corrida"][clip]]
	if compare:
		status.text += "     •     " + ("Legionário e vélite de Tribola (versões antigas)" if pt else "Tribola legionary and velite (legacy)")

func comparison_zoom() -> float:
	var size := get_viewport().get_visible_rect().size
	return maxf(2.62, 3.93 * size.y / size.x)

func lineup() -> void:
	compare = not compare
	if compare and companions.is_empty():
		var troops := preload("res://scripts/troops.gd").new()
		troops.set_xray(false)
		for profile in ["legionario","velite"]:
			var other := troops.make_man(profile,0)
			add_child(other)
			other.position.x = -1.12 if companions.is_empty() else 1.12
			companions.append(other)
	for other in companions: other.visible = compare
	zoom = comparison_zoom() if compare else 2.37
	focus_y = 1.03
	motion()
	view()

func view() -> void:
	model.rotation.y = yaw
	for other in companions: other.rotation.y = yaw
	cam.size = zoom
	var mat := $Backdrop.material_override as ShaderMaterial
	mat.set_shader_parameter("footline",.5+(focus_y+.012)/zoom)
	mat.set_shader_parameter("span",zoom*get_viewport().get_visible_rect().size.aspect())
	cam.position = Vector3(0,focus_y + .19,5)
	cam.look_at(Vector3(0,focus_y,0))

func _process(dt: float) -> void:
	if spinning:
		yaw += dt*.6
		view()

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
		yaw += e.relative.x*.012
		focus_y = clampf(focus_y+e.relative.y*.002,0,2)
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: zoom = maxf(.38,zoom*.87)
		if e.button_index == MOUSE_BUTTON_WHEEL_DOWN: zoom = minf(4.5,zoom/.87)
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_SPACE: clip = (clip+1)%4; motion()
			KEY_P: paused = not paused; motion()
			KEY_T: spinning = not spinning
			KEY_C: lineup()
			KEY_H: interface.visible = not interface.visible
			KEY_1,KEY_2,KEY_3: load_level(e.keycode-KEY_1)
			KEY_F,KEY_S,KEY_B:
				yaw = {KEY_F:0.,KEY_S:PI/2,KEY_B:PI}[e.keycode]
				zoom = comparison_zoom() if compare else 2.37
				focus_y = 1.03
				spinning = false
			KEY_V,KEY_G,KEY_M:
				var key: String = {KEY_V:"Insignia",KEY_G:"Montefortino",KEY_M:"Sagum"}[e.keycode]
				pieces[key] = not pieces[key]
				apply_pieces()
	view()

## Fixed 24 fps. Each frame is drawn in Godot from the actual skinned meshes.
func reel(path: String) -> void:
	interface.visible = false
	player.speed_scale = 0
	for frame in 240:
		if frame == 0:
			zoom = .98
			focus_y = 1.68
		if frame == 48:
			zoom = 2.37
			focus_y = 1.03
		if frame == 144: player.play("RC_Walk",0)
		if frame == 208: player.play("RC_Jog",0)
		if frame < 48:
			yaw = -.75+.95*float(frame)/48
		elif frame < 144:
			yaw = .20+TAU*float(frame-48)/96
		else:
			yaw = -.38-1.11*float(frame-144)/96
		var time := frame if frame<144 else (frame-144 if frame<208 else frame-208)
		player.seek(fmod(float(time)/24.,player.current_animation_length),true)
		view()
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(path.path_join("%04d.jpg"%frame),.97)
	get_tree().quit()

func capture(path: String) -> void:
	interface.visible = false
	paused = true
	player.speed_scale = 0
	for key in ["turnaround","front","side","rear","bust","lineup","idle","walk","jog","lod1","lod2","bare"]:
		var copies := []
		if key == "turnaround":
			for i in [-1,1]:
				var copy := model.duplicate() as Node3D
				add_child(copy)
				copy.position.x = .99*i
				copy.rotation.y = 0 if i == -1 else PI
				var anim := copy.find_child("AnimationPlayer",true,false) as AnimationPlayer
				anim.play("RC_Stand")
				anim.speed_scale = 0
				anim.seek(.43,true)
				copies.append(copy)
		if key == "lineup" or key == "idle": lineup()
		yaw = {"turnaround":PI/2,"front":0.,"side":PI/2,"rear":PI,"bust":-.46,"lineup":0.}.get(key,-.51)
		if key == "bust":
			zoom = .92
			focus_y = 1.68
		if key in ["idle","walk","jog","lod1","lod2","bare"]:
			clip = ["idle","walk","jog"].find(key)+1
			if key == "lod1": load_level(1)
			if key == "lod2": load_level(2)
			if key == "bare":
				load_level(0)
				pieces.Sagum = false
				pieces.Montefortino = false
				apply_pieces()
			player.play(CLIPS[clip],0.)
			player.advance(0)
		player.seek(.43,true)
		view()
		for i in 3: await RenderingServer.frame_post_draw
		var frame := get_viewport().get_texture().get_image()
		frame.save_png(path.path_join(key+".png"))
		frame.save_jpg(path.path_join(key+".jpg"),.96)
		for copy in copies: copy.free()
	get_tree().quit()
