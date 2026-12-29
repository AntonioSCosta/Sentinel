extends Node2D
## R7-A Navigable World Prototype controller.
## Connects WorldPrototypeData, WorldPathfinder, WorldCamera, MapCanvas, and minimal historical HUD.

const SPEEDS := [0.0, 1.0, 2.5, 6.0]   ## world hours per real second (Pause, 1x, 2x, 4x)
const TICK_HOURS := 0.25

@onready var camera: WorldCamera = $WorldCamera
@onready var map_canvas: MapCanvas = $MapCanvas
@onready var hud_layer: CanvasLayer = $HUD

var world: WorldPrototypeData
var pathfinder: WorldPathfinder
var strings: Dictionary = {}
var lang := "en"

var hours := 8.0
var speed_idx := 1
var _accum_hours := 0.0
var company_pos := Vector2.ZERO
var company_path: Array[Vector2] = []
var company_sight_km := 4.5
var rations := 28.0
var site_intel := {}
var open_paths := {}
var explored := PackedByteArray()
var selected_site := ""
var log_lines: Array[String] = []

# HUD controls (built programmatically for clean headless/windowed portability)
var _lbl_title: Label
var _lbl_clock: Label
var _lbl_discovered: Label
var _lbl_route: Label
var _lbl_log: Label
var _speed_buttons: Array[Button] = []
var _btn_lang: Button
var _site_panel: PanelContainer
var _site_title: Label
var _site_meta: Label
var _site_route: Label
var _btn_march: Button


func _ready() -> void:
	_load_strings()
	init_world(147)
	_build_hud()
	_refresh_hud()


func _load_strings() -> void:
	var txt := FileAccess.get_file_as_string("res://data/strings.json")
	var parsed: Variant = JSON.parse_string(txt)
	if parsed is Dictionary:
		strings = parsed


func tr_key(key: String) -> String:
	var table: Dictionary = strings.get(lang, strings.get("en", {}))
	return str(table.get(key, key))


func init_world(seed_value: int = 147) -> void:
	world = WorldPrototypeData.build(seed_value)
	pathfinder = WorldPathfinder.new(world)
	hours = 8.0
	rations = 28.0
	company_pos = world.company_start
	company_path.clear()
	open_paths.clear()
	site_intel.clear()
	for s in world.sites:
		site_intel[s.id] = str(s.get("default_intel", "unknown"))
	explored = PackedByteArray()
	explored.resize(world.width * world.height)
	explored.fill(0)
	_update_discovery()

	map_canvas.setup(world)
	_sync_canvas()
	camera.set_world_bounds(Rect2(Vector2.ZERO, map_canvas.world_size_px()))
	camera.focus_world_point(map_canvas.km_to_px(company_pos), 1.05)


func _sync_canvas() -> void:
	map_canvas.company_pos = company_pos
	map_canvas.company_sight_km = company_sight_km
	map_canvas.active_path = company_path
	map_canvas.site_intel = site_intel
	map_canvas.open_paths = open_paths
	map_canvas.explored = explored
	map_canvas.selected_site_id = selected_site
	map_canvas.mark_fog_dirty()


func _process(delta: float) -> void:
	if world == null:
		return
	var rate := float(SPEEDS[speed_idx])
	if rate > 0.0 and not company_path.is_empty():
		_accum_hours += delta * rate
		while _accum_hours >= TICK_HOURS and not company_path.is_empty():
			_accum_hours -= TICK_HOURS
			step_hours(TICK_HOURS)
		_refresh_hud()


func step_hours(dt: float) -> void:
	hours += dt
	rations = maxf(0.0, rations - (dt / 24.0) * 1.0)
	if not company_path.is_empty():
		var c := WorldPathfinder.cell_of(company_pos)
		var k := world.kind_for(c, open_paths)
		var spd := float(WorldPrototypeData.TERRAIN_RULES[k].speed) * WorldPathfinder.BASE_SPEED_KMH * WorldPathfinder.TRAVEL_PACE
		var budget := spd * dt
		while budget > 0.0 and not company_path.is_empty():
			var nxt: Vector2 = company_path[0]
			var d := company_pos.distance_to(nxt)
			if d <= budget:
				company_pos = nxt
				company_path.remove_at(0)
				budget -= d
			else:
				company_pos += (nxt - company_pos) / d * budget
				budget = 0.0
		_update_discovery()
	_sync_canvas()
	_refresh_hud()


func command_march_to(dest_km: Vector2) -> bool:
	var p := pathfinder.find_path(company_pos, dest_km, "lus", open_paths)
	if p.is_empty():
		return false
	company_path = p
	if speed_idx == 0:
		speed_idx = 1
	_sync_canvas()
	_refresh_hud()
	return true


func _update_discovery() -> void:
	var c_cell := WorldPathfinder.cell_of(company_pos)
	var sight := company_sight_km + float(WorldPrototypeData.TERRAIN_RULES[world.kind_at(c_cell)].sight)
	sight = maxf(2.5, sight)
	var changed := false
	for y in range(maxi(0, floori(company_pos.y - sight)), mini(world.height, ceili(company_pos.y + sight) + 1)):
		for x in range(maxi(0, floori(company_pos.x - sight)), mini(world.width, ceili(company_pos.x + sight) + 1)):
			if company_pos.distance_to(Vector2(x + 0.5, y + 0.5)) <= sight:
				var i := y * world.width + x
				if explored[i] == 0:
					explored[i] = 1
					changed = true

	for s in world.sites:
		if str(site_intel.get(s.id, "unknown")) != "known":
			if company_pos.distance_to(world.site_pos(s.id)) <= sight:
				site_intel[s.id] = "known"
				log_lines.append(tr_key("log_discovered") % str(s.name))
				changed = true

	for hc: Vector2i in world.hidden_paths:
		var hp: Dictionary = world.hidden_paths[hc]
		if not open_paths.has(hp.id) and company_pos.distance_to(Vector2(hc) + Vector2(0.5, 0.5)) <= 2.4:
			open_paths[hp.id] = true
			log_lines.append(tr_key("log_path_found") % str(hp.id))
			changed = true

	if log_lines.size() > 4:
		log_lines = log_lines.slice(log_lines.size() - 4)
	if changed:
		map_canvas.mark_fog_dirty()


func _unhandled_input(event: InputEvent) -> void:
	if world == null:
		return
	if event is InputEventMouseMotion:
		var world_px := get_global_mouse_position()
		var km := map_canvas.px_to_km(world_px)
		if world.in_bounds(WorldPathfinder.cell_of(km)):
			map_canvas.hover_preview = pathfinder.preview_route(company_pos, km, open_paths)
			_update_route_label(km)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var world_px := get_global_mouse_position()
			var km := map_canvas.px_to_km(world_px)
			var hit := _site_at_km(km)
			if hit != "":
				select_site(hit)
			elif world.in_bounds(WorldPathfinder.cell_of(km)):
				selected_site = ""
				_site_panel.visible = false
				command_march_to(km)
	elif event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		match ke.keycode:
			KEY_SPACE:
				set_speed(0 if speed_idx > 0 else 1)
			KEY_1:
				set_speed(1)
			KEY_2:
				set_speed(2)
			KEY_3:
				set_speed(3)
			KEY_C:
				camera.focus_world_point(map_canvas.km_to_px(company_pos))


func _site_at_km(km: Vector2) -> String:
	var best := ""
	var best_d := 1.15
	for s in world.sites:
		if str(site_intel.get(s.id, "unknown")) == "unknown" and map_canvas.show_fog:
			continue
		var d := km.distance_to(world.site_pos(s.id))
		if d < best_d:
			best_d = d
			best = s.id
	return best


func select_site(id: String) -> void:
	if not world.sites_by_id.has(id):
		return
	selected_site = id
	var s: Dictionary = world.sites_by_id[id]
	var prev := pathfinder.preview_route(company_pos, world.site_pos(id), open_paths)
	_site_title.text = str(s.name)
	var intel_lbl := tr_key("status_" + str(site_intel.get(id, "unknown")))
	var hist_lbl := tr_key("hist_" + str(s.get("historical", "fictional")))
	_site_meta.text = "%s · %s · %s" % [str(s.archetype).capitalize(), intel_lbl, hist_lbl]
	if prev.reachable:
		_site_route.text = tr_key("route_preview") % [float(prev.distance_km), float(prev.hours), float(prev.rations)]
	else:
		_site_route.text = tr_key("route_unreachable")
	_site_panel.visible = true
	_sync_canvas()


func set_speed(idx: int) -> void:
	speed_idx = clampi(idx, 0, SPEEDS.size() - 1)
	_refresh_hud()


func toggle_language() -> void:
	lang = "pt-PT" if lang == "en" else "en"
	_refresh_hud()
	if selected_site != "":
		select_site(selected_site)


func _update_route_label(km: Vector2) -> void:
	if _lbl_route == null:
		return
	var k := world.kind_for(WorldPathfinder.cell_of(km), open_paths)
	var t_name := tr_key("terrain_" + k)
	var p: Dictionary = map_canvas.hover_preview
	if p.get("reachable", false):
		var txt := "%s · %s" % [t_name, tr_key("route_preview") % [float(p.distance_km), float(p.hours), float(p.rations)]]
		if not (p.crossings as Array).is_empty():
			txt += " · " + (tr_key("crossing_note") % ", ".join(p.crossings))
		_lbl_route.text = txt
	else:
		_lbl_route.text = "%s · %s" % [t_name, tr_key("route_unreachable")]


func _refresh_hud() -> void:
	if _lbl_title == null:
		return
	_lbl_title.text = tr_key("title")
	var day := int(floor(hours / 24.0)) + 1
	var hr := int(floor(fmod(hours, 24.0)))
	_lbl_clock.text = (tr_key("day_hour") % [day, hr]) + ("  |  %.1f rations" % rations)
	var known_n := 0
	for id in site_intel:
		if site_intel[id] == "known":
			known_n += 1
	_lbl_discovered.text = tr_key("discovered_count") % [known_n, world.sites.size()]
	var keys := ["speed_pause", "speed_1x", "speed_2x", "speed_4x"]
	for i in _speed_buttons.size():
		_speed_buttons[i].text = tr_key(keys[i])
		_speed_buttons[i].button_pressed = (i == speed_idx)
	_btn_lang.text = tr_key("lang")
	_btn_march.text = tr_key("march_here")
	_lbl_log.text = "\n".join(log_lines)


func _build_hud() -> void:
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.09, 0.085, 0.075, 0.90)
	panel_style.border_color = Color("5a513e")
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(4)
	panel_style.set_content_margin_all(8)

	# Top bar
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", panel_style)
	top.anchor_left = 0.0
	top.anchor_right = 1.0
	top.offset_left = 12
	top.offset_right = -12
	top.offset_top = 10
	top.offset_bottom = 52
	hud_layer.add_child(top)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 14)
	top.add_child(hbox)

	_lbl_title = Label.new()
	_lbl_title.add_theme_color_override("font_color", Color("e4d9be"))
	hbox.add_child(_lbl_title)

	_lbl_clock = Label.new()
	_lbl_clock.add_theme_color_override("font_color", Color("d8b764"))
	hbox.add_child(_lbl_clock)

	_lbl_discovered = Label.new()
	_lbl_discovered.add_theme_color_override("font_color", Color("b5aa92"))
	hbox.add_child(_lbl_discovered)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(spacer)

	_speed_buttons.clear()
	for i in 4:
		var b := Button.new()
		b.toggle_mode = true
		b.pressed.connect(set_speed.bind(i))
		hbox.add_child(b)
		_speed_buttons.append(b)

	var btn_center := Button.new()
	btn_center.text = tr_key("center")
	btn_center.pressed.connect(func(): camera.focus_world_point(map_canvas.km_to_px(company_pos)))
	hbox.add_child(btn_center)

	_btn_lang = Button.new()
	_btn_lang.pressed.connect(toggle_language)
	hbox.add_child(_btn_lang)

	# Bottom route & log strip
	var bot := PanelContainer.new()
	bot.add_theme_stylebox_override("panel", panel_style)
	bot.anchor_left = 0.0
	bot.anchor_right = 1.0
	bot.anchor_top = 1.0
	bot.anchor_bottom = 1.0
	bot.offset_left = 12
	bot.offset_right = -12
	bot.offset_top = -54
	bot.offset_bottom = -10
	hud_layer.add_child(bot)

	var bhbox := HBoxContainer.new()
	bot.add_child(bhbox)

	_lbl_route = Label.new()
	_lbl_route.add_theme_color_override("font_color", Color("dfd4b8"))
	_lbl_route.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bhbox.add_child(_lbl_route)

	_lbl_log = Label.new()
	_lbl_log.add_theme_color_override("font_color", Color("c9ad68"))
	_lbl_log.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bhbox.add_child(_lbl_log)

	# Contextual site card
	_site_panel = PanelContainer.new()
	_site_panel.add_theme_stylebox_override("panel", panel_style)
	_site_panel.anchor_left = 1.0
	_site_panel.anchor_right = 1.0
	_site_panel.offset_left = -360
	_site_panel.offset_right = -14
	_site_panel.offset_top = 64
	_site_panel.offset_bottom = 196
	_site_panel.visible = false
	hud_layer.add_child(_site_panel)

	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 6)
	_site_panel.add_child(sv)

	_site_title = Label.new()
	_site_title.add_theme_color_override("font_color", Color("e9d8a6"))
	sv.add_child(_site_title)

	_site_meta = Label.new()
	_site_meta.add_theme_color_override("font_color", Color("b8ae96"))
	_site_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sv.add_child(_site_meta)

	_site_route = Label.new()
	_site_route.add_theme_color_override("font_color", Color("d5ccb6"))
	sv.add_child(_site_route)

	var srow := HBoxContainer.new()
	sv.add_child(srow)
	_btn_march = Button.new()
	_btn_march.pressed.connect(func():
		if selected_site != "":
			command_march_to(world.site_pos(selected_site))
	)
	srow.add_child(_btn_march)
	var btn_close := Button.new()
	btn_close.text = tr_key("close")
	btn_close.pressed.connect(func():
		selected_site = ""
		_site_panel.visible = false
		_sync_canvas()
	)
	srow.add_child(btn_close)
