extends Node3D

const PIECES := ["falcata", "gladius", "pilum", "spear", "caetra", "scutum", "montefortino"]
const LODS := {"caetra": "caetra_lod1", "scutum": "scutum_lod1", "montefortino": "montefortino_lod1"}

var soldiers: Array = []
var lus: TribolaSoldier
var roman: TribolaSoldier
var camera: Camera3D
var cam_close := Vector3(-1.80, 1.45, 3.55)
var cam_tactical := Vector3(2.55, 2.05, 6.10)
var cam_target_close := Vector3(0.0, 1.03, 0.0)
var cam_target_tactical := Vector3(0.0, 0.98, 0.0)
var cam_goal := Vector3.ZERO
var target_goal := Vector3.ZERO
var weapon_button: Button
var anim_button: Button
var camera_button: Button
var status: Label
var fails: Array[String] = []
var checks := 0
var capture_mode := false


func _ready() -> void:
	_make_world()
	lus = TribolaSoldier.new()
	lus.kind = "lusitano"
	add_child(lus)
	lus.position = Vector3(-0.86, 0.0, 0.0)
	roman = TribolaSoldier.new()
	roman.kind = "roman"
	add_child(roman)
	roman.position = Vector3(0.86, 0.0, 0.0)
	soldiers = [lus, roman]
	await lus.setup()
	await roman.setup()
	await _make_ui()
	var args := OS.get_cmdline_user_args()
	if "--capture" in args:
		capture_mode = true
		await _capture()
		return
	if "--selftest" in args:
		await _selftest()
		return
	set_camera("close", true)
	set_weapon("sword")
	set_anim("idle")


func _make_world() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.10, 0.15, 0.23)
	sm.sky_horizon_color = Color(0.64, 0.60, 0.52)
	sm.ground_bottom_color = Color(0.10, 0.085, 0.065)
	sm.ground_horizon_color = Color(0.44, 0.38, 0.30)
	sm.sun_angle_max = 24.0
	sky.sky_material = sm
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 1.20
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = 1.05
	we.environment = e
	add_child(we)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-42, -32, 0)
	key.light_color = Color(1.0, 0.91, 0.80)
	key.light_energy = 1.85
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 18.0
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-12, 105, 0)
	fill.light_color = Color(0.70, 0.80, 1.0)
	fill.light_energy = 0.42
	add_child(fill)
	var front_fill := DirectionalLight3D.new()
	front_fill.rotation_degrees = Vector3(-3, -12, 0)
	front_fill.light_color = Color(1.0, 0.90, 0.76)
	front_fill.light_energy = 0.78
	add_child(front_fill)
	var low_fill := DirectionalLight3D.new()
	low_fill.rotation_degrees = Vector3(30, -15, 0)
	low_fill.light_color = Color(1.0, 0.82, 0.62)
	low_fill.light_energy = 0.30
	low_fill.shadow_enabled = false
	add_child(low_fill)

	var floor := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(26, 26)
	floor.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.235, 0.190, 0.145)
	fm.roughness = 1.0
	fm.uv1_scale = Vector3(12, 12, 1)
	floor.material_override = fm
	floor.position.y = -0.01
	add_child(floor)

	camera = Camera3D.new()
	camera.fov = 33.0
	camera.current = true
	add_child(camera)
	camera.position = cam_close
	camera.look_at(cam_target_close)
	cam_goal = cam_close
	target_goal = cam_target_close


func _make_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -470
	panel.offset_right = 470
	panel.offset_top = -176
	panel.offset_bottom = -16
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.050, 0.043, 0.90)
	style.border_color = Color(0.55, 0.43, 0.24, 0.85)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	panel.add_child(vb)
	var top := HBoxContainer.new()
	vb.add_child(top)
	var title := Label.new()
	title.text = "TRIBOLA · KIT MILITAR"
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0.94, 0.84, 0.63))
	top.add_child(title)
	var sub := Label.new()
	sub.text = "   Lusitano · Romano — primeira geração"
	sub.add_theme_font_size_override("font_size", 13)
	sub.add_theme_color_override("font_color", Color(0.75, 0.68, 0.55))
	sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(sub)
	var sep := HSeparator.new()
	vb.add_child(sep)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vb.add_child(row)
	weapon_button = Button.new()
	weapon_button.custom_minimum_size = Vector2(0, 36)
	weapon_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	weapon_button.pressed.connect(_toggle_weapon)
	row.add_child(weapon_button)
	anim_button = Button.new()
	anim_button.custom_minimum_size = Vector2(0, 36)
	anim_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	anim_button.pressed.connect(_cycle_anim)
	row.add_child(anim_button)
	camera_button = Button.new()
	camera_button.custom_minimum_size = Vector2(0, 36)
	camera_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	camera_button.pressed.connect(_toggle_camera)
	row.add_child(camera_button)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_font_size_override("font_size", 12)
	status.add_theme_color_override("font_color", Color(0.78, 0.72, 0.61))
	vb.add_child(status)
	var hint := Label.new()
	hint.text = "1 arma por mão · escudo no braço esquerdo · elmo só no romano   |   atalhos: 1 arma · 2 animação · 3 câmara"
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(0.60, 0.56, 0.49))
	vb.add_child(hint)
	_update_ui()


func _update_ui() -> void:
	if weapon_button == null:
		return
	var lus_name := "falcata" if lus.weapon_mode == "sword" else "lança"
	var rom_name := "gladius" if roman.weapon_mode == "sword" else "pilum"
	weapon_button.text = "Arma: %s / %s" % [lus_name, rom_name]
	anim_button.text = "Animação: %s" % {"idle": "Idle", "walk": "Walk", "attack": "Sword_Attack"}.get(lus.anim_mode, lus.anim_mode)
	camera_button.text = "Câmara: próxima" if cam_goal == cam_close else "Câmara: tática"
	status.text = "Lusitano: %s + caetra\nRomano: %s + scutum + montefortino" % [lus_name, rom_name]


func _toggle_weapon() -> void:
	var mode := "polearm" if lus.weapon_mode == "sword" else "sword"
	set_weapon(mode)


func _cycle_anim() -> void:
	match lus.anim_mode:
		"idle":
			set_anim("walk")
		"walk":
			set_anim("attack")
		_:
			set_anim("idle")


func _toggle_camera() -> void:
	set_camera("tactical" if cam_goal == cam_close else "close", false)


func set_weapon(mode: String) -> void:
	for s in soldiers:
		s.set_weapon(mode)
	_update_ui()


func set_anim(mode: String) -> void:
	for s in soldiers:
		s.set_anim(mode)
	_update_ui()


func set_camera(which: String, immediate: bool) -> void:
	if which == "tactical":
		cam_goal = cam_tactical
		target_goal = cam_target_tactical
	else:
		cam_goal = cam_close
		target_goal = cam_target_close
	if immediate:
		camera.position = cam_goal
		camera.look_at(target_goal)
	_update_ui()


func _process(dt: float) -> void:
	if camera:
		var k := 1.0 - exp(-9.0 * dt)
		camera.position = camera.position.lerp(cam_goal, k)
		camera.look_at(target_goal)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1:
				_toggle_weapon()
			KEY_2:
				_cycle_anim()
			KEY_3:
				_toggle_camera()


func _capture() -> void:
	var dir := DirAccess.open("res://")
	if dir and not dir.dir_exists("renders"):
		dir.make_dir("renders")
	set_camera("close", true)
	set_weapon("sword")
	set_anim("idle")
	await get_tree().create_timer(0.45).timeout
	await _save("demo_close_idle.png")
	set_weapon("polearm")
	set_anim("walk")
	await get_tree().create_timer(0.65).timeout
	await _save("demo_close_walk_polearm.png")
	set_weapon("sword")
	for s in soldiers:
		s.hold_attack(0.34)
	_update_ui()
	await get_tree().create_timer(0.18).timeout
	await _save("demo_close_attack.png")
	set_anim("idle")
	set_camera("tactical", true)
	await get_tree().create_timer(0.45).timeout
	await _save("demo_tactical_idle.png")
	set_weapon("polearm")
	await get_tree().create_timer(0.25).timeout
	await _save("demo_tactical_polearm.png")
	print("CAPTURE DONE")
	get_tree().quit(0)


func _save(name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	var path := "res://renders/" + name
	img.save_png(path)
	print("SAVED ", ProjectSettings.globalize_path(path), " ", img.get_width(), "x", img.get_height())


func _check(ok: bool, msg: String) -> void:
	checks += 1
	if ok:
		print("PASS ", msg)
	else:
		print("FAIL ", msg)
		fails.append(msg)


func _tri_count(n: Node) -> int:
	var total := 0
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = mi.mesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(s)
			var idx = arr[Mesh.ARRAY_INDEX]
			total += (idx.size() / 3) if idx != null else (arr[Mesh.ARRAY_VERTEX].size() / 3)
	return total


func _node_aabb(n: Node) -> AABB:
	var box := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = mi.get_aabb()
		b = mi.global_transform * b
		if first:
			box = b
			first = false
		else:
			box = box.merge(b)
	return box


func _selftest() -> void:
	fails.clear()
	var mf := FileAccess.open("res://kit_manifest.json", FileAccess.READ)
	var manifest = JSON.parse_string(mf.get_as_text()) if mf else null
	_check(manifest != null, "manifesto legível")
	for name in PIECES:
		var path := "res://models/%s.glb" % name
		_check(ResourceLoader.exists(path), "peça presente: " + name)
		if ResourceLoader.exists(path):
			var inst = (load(path) as PackedScene).instantiate()
			add_child(inst)
			await get_tree().process_frame
			var tris: int = _tri_count(inst)
			print("INFO ", name, " tris=", tris)
			if manifest:
				_check(tris == int(manifest["pieces"][name]["triangles"]), "triângulos de %s = manifesto (%d)" % [name, tris])
			inst.queue_free()
			await get_tree().process_frame
	for base in LODS:
		var a = (load("res://models/%s.glb" % base) as PackedScene).instantiate()
		var b = (load("res://models/%s.glb" % LODS[base]) as PackedScene).instantiate()
		add_child(a); add_child(b)
		await get_tree().process_frame
		var sa: Vector3 = _node_aabb(a).size
		var sb: Vector3 = _node_aabb(b).size
		var rel: float = absf(sa.length() - sb.length()) / maxf(sa.length(), 0.001)
		_check(rel < 0.02, "silhueta LOD1 de %s (diferença %.3f%%)" % [base, rel * 100.0])
		a.queue_free(); b.queue_free()
		await get_tree().process_frame

	for s in soldiers:
		_check(s.player.has_animation("shield/Idle_Shield"), "clip Idle_Shield: " + s.kind)
		_check(s.player.has_animation("Walk"), "clip Walk: " + s.kind)
		_check(s.player.has_animation("Sword_Attack"), "clip Sword_Attack: " + s.kind)
		for clip in ["shield/Idle_Shield", "Walk", "Sword_Attack"]:
			s.player.play(clip)
			for t in [0.0, 0.25, 0.5, 0.75]:
				s.player.seek(t, true)
				await get_tree().process_frame
				await get_tree().process_frame
				var w: Node3D = s.weapon_node()
				_check(w != null, "%s tem arma visível em %s %.2fs" % [s.kind, clip, t])
				if w:
					var d: float = s.hand_world("hand_r").distance_to(w.global_transform.origin)
					_check(d < 0.02, "%s: punho segue mão direita em %s %.2fs (%.4f m)" % [s.kind, clip, t, d])
				var sd: float = s.shield_forward_dot()
				var facing: float = sd if clip != "Sword_Attack" else absf(sd)
				_check(facing > 0.75, "%s: face do escudo alinhada com o corpo em %s %.2fs (dot %.3f)" % [s.kind, clip, t, facing])
				if s.helmet.visible:
					var hd: float = s.hand_world("Head").distance_to(s.helmet.global_transform.origin)
					_check(hd < 0.10, "%s: elmo segue a cabeça em %s %.2fs (%.4f m)" % [s.kind, clip, t, hd])
		s.set_weapon("sword")
		var n_sword := 0
		for n in ["falcata", "gladius", "spear", "pilum"]:
			if s.vis[n].visible:
				n_sword += 1
		_check(n_sword == 1 and s.vis["falcata" if s.kind == "lusitano" else "gladius"].visible, "%s: uma espada na mão direita" % s.kind)
		s.set_weapon("polearm")
		var n_pole := 0
		for n in ["falcata", "gladius", "spear", "pilum"]:
			if s.vis[n].visible:
				n_pole += 1
		_check(n_pole == 1 and s.vis["spear" if s.kind == "lusitano" else "pilum"].visible, "%s: uma haste na mão direita" % s.kind)
		_check(s.helmet.visible == (s.kind == "roman"), "elmo só no romano: " + s.kind)
		_check(s.shield != null, "escudo presente: " + s.kind)
		s.set_weapon("sword")
		await get_tree().process_frame

	print("SELFTEST ", "PASS" if fails.is_empty() else "FAIL", " failures=", fails.size(), " checks=", checks)
	var f := FileAccess.open("res://renders/selftest.txt", FileAccess.WRITE)
	if f:
		f.store_line("SELFTEST " + ("PASS" if fails.is_empty() else "FAIL") + " failures=" + str(fails.size()) + " checks=" + str(checks))
		for x in fails:
			f.store_line("FAIL " + x)
		f.close()
	get_tree().quit(0 if fails.is_empty() else 1)
