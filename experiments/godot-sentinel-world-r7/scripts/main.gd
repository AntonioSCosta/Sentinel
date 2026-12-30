extends Node2D
## R7-B.1 Expanded World Integration Foundation — Interactive Map Controller.
## Consumes WorldDefinition, WorldBlueprintLoader, WorldNavigator, AmbientWorldSim,
## BattlefieldGeographyBridge, and R9AWorldContract cleanly separated from visual rendering.

const SPEEDS := [0.0, 1.0, 2.5, 6.0]   ## world hours per real second (Pause, 1x, 2x, 4x)
const TICK_HOURS := 0.25
const MOODS := ["auto", "day", "dusk", "night", "rain"]

@onready var camera: WorldCamera = $WorldCamera
@onready var map_canvas: MapCanvas = $MapCanvas
@onready var hud_layer: CanvasLayer = $HUD

var world: WorldDefinition
var navigator: WorldNavigator
var ambient: AmbientWorldSim
var r9a_contract: R9AWorldContract
var strings: Dictionary = {}
var lang := "en"

var hours := 8.0
var speed_idx := 1
var mood_idx := 0
var _accum_hours := 0.0
var company_pos := Vector2.ZERO
var company_facing_left := false
var company_path: Array[Vector2] = []
var company_sight_km := 4.5
var rations := 28.0
var fatigue := 0.0
var site_intel := {}
var open_paths := {}
var explored := PackedByteArray()
var selected_site := ""
var log_lines: Array[String] = []

# HUD controls (Iron & Earth historical aesthetic)
var _lbl_title: Label
var _lbl_clock: Label
var _lbl_discovered: Label
var _lbl_route: Label
var _lbl_log: Label
var _speed_buttons: Array[Button] = []
var _btn_center: Button
var _btn_mood: Button
var _btn_fog: Button
var _btn_lang: Button
var _site_panel: PanelContainer
var _site_title: Label
var _site_meta: Label
var _site_details: Label
var _site_battle: Label
var _site_route: Label
var _btn_march: Button
var _btn_close: Button


func _ready() -> void:
	_load_strings()
	if not camera.zoom_changed.is_connected(_on_camera_zoom_changed):
		camera.zoom_changed.connect(_on_camera_zoom_changed)
	init_world(WorldBlueprintLoader.DEFAULT_BLUEPRINT, 147)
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


func init_world(blueprint_path: String = WorldBlueprintLoader.DEFAULT_BLUEPRINT, seed_value: int = 147) -> void:
	world = WorldBlueprintLoader.load_from_paths(blueprint_path, WorldBlueprintLoader.DEFAULT_SETTLEMENTS, WorldBlueprintLoader.DEFAULT_EXPLORATION, seed_value)
	navigator = WorldNavigator.new(world)
	ambient = AmbientWorldSim.new(world, navigator, seed_value)
	r9a_contract = R9AWorldContract.new(world, navigator)

	hours = 8.5
	rations = 28.0
	fatigue = 0.0
	company_pos = world.company_start_km
	company_facing_left = false
	company_path.clear()
	open_paths.clear()
	site_intel.clear()
	for s in world.all_sites:
		site_intel[str(s.id)] = str(s.get("default_intel", "unknown"))
	explored = PackedByteArray()
	explored.resize(world.width * world.height)
	explored.fill(0)
	_update_discovery()

	map_canvas.lang = lang
	map_canvas.weather_mood = MOODS[mood_idx]
	map_canvas.setup(world)
	_sync_canvas()
	camera.set_world_bounds(Rect2(Vector2.ZERO, map_canvas.world_size_px()))
	camera.focus_world_point(map_canvas.km_to_px(company_pos), 1.0)
	map_canvas.camera_zoom = camera.zoom.x


func _on_camera_zoom_changed(new_zoom: float) -> void:
	if map_canvas != null:
		map_canvas.camera_zoom = new_zoom
		map_canvas.queue_redraw()


func _sync_canvas() -> void:
	map_canvas.lang = lang
	map_canvas.hours = hours
	map_canvas.weather_mood = MOODS[mood_idx]
	map_canvas.company_pos = company_pos
	map_canvas.company_moving = not company_path.is_empty()
	map_canvas.company_facing_left = company_facing_left
	map_canvas.company_sight_km = _current_sight_km()
	map_canvas.active_path = company_path
	map_canvas.site_intel = site_intel
	map_canvas.open_paths = open_paths
	map_canvas.explored = explored
	map_canvas.ambient_entities = ambient.entities if ambient != null else []
	map_canvas.selected_site_id = selected_site
	if camera != null:
		map_canvas.camera_zoom = camera.zoom.x
	map_canvas.mark_fog_dirty()


func _current_sight_km() -> float:
	if world == null:
		return company_sight_km
	var c := world.km_to_cell(company_pos)
	var bonus := float(WorldDefinition.TERRAIN_RULES[world.kind_at(c)].sight)
	for p in world.pois:
		if company_pos.distance_to(world.site_pos_km(p.id)) <= 1.2:
			bonus += float(p.get("effects", {}).get("sight_bonus_km", 0.0))
	return maxf(2.5, company_sight_km + bonus)


func _process(delta: float) -> void:
	if world == null:
		return
	var rate := float(SPEEDS[speed_idx])
	if rate > 0.0:
		_accum_hours += delta * rate
		while _accum_hours >= TICK_HOURS:
			_accum_hours -= TICK_HOURS
			step_hours(TICK_HOURS)


func step_hours(dt: float) -> void:
	hours += dt
	rations = maxf(0.0, rations - (dt / 24.0) * 1.0)
	if ambient != null:
		ambient.step(dt)
	if not company_path.is_empty():
		var prev_x := company_pos.x
		var c := world.km_to_cell(company_pos)
		var k := world.kind_for(c, open_paths)
		var rule: Dictionary = WorldDefinition.TERRAIN_RULES[k]
		var fat_slow := 1.0 - 0.35 * clampf(fatigue / 100.0, 0.0, 1.0)
		var spd := float(rule.speed) * WorldNavigator.BASE_SPEED_KMH * WorldNavigator.TRAVEL_PACE * fat_slow
		fatigue = clampf(fatigue + float(rule.fatigue) * dt, 0.0, 100.0)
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
		if absf(company_pos.x - prev_x) > 0.005:
			company_facing_left = company_pos.x < prev_x
		_update_discovery()
	else:
		fatigue = maxf(0.0, fatigue - 3.0 * dt)
	_sync_canvas()
	_refresh_hud()


func command_march_to(dest_km: Vector2) -> bool:
	var p := navigator.find_path(company_pos, dest_km, "lus", open_paths)
	if p.is_empty():
		return false
	company_path = p
	if speed_idx == 0:
		speed_idx = 1
	_sync_canvas()
	_refresh_hud()
	return true


func _update_discovery() -> void:
	var sight := _current_sight_km()
	var changed := false
	for y in range(maxi(0, floori(company_pos.y - sight)), mini(world.height, ceili(company_pos.y + sight) + 1)):
		for x in range(maxi(0, floori(company_pos.x - sight)), mini(world.width, ceili(company_pos.x + sight) + 1)):
			if company_pos.distance_to(world.cell_center_km(Vector2i(x, y))) <= sight:
				var i := y * world.width + x
				if explored[i] == 0:
					explored[i] = 1
					changed = true

	for s in world.all_sites:
		var sid := str(s.id)
		if str(site_intel.get(sid, "unknown")) != "known":
			var reach := minf(sight, float(s.get("discover_radius_km", sight)))
			if company_pos.distance_to(world.site_pos_km(sid)) <= maxf(reach, sight * 0.85):
				site_intel[sid] = "known"
				log_lines.append(tr_key("log_discovered") % world.localized_name(s, lang))
				var unlocks := str(s.get("effects", {}).get("unlocks_hidden_path", ""))
				if unlocks != "" and not open_paths.has(unlocks):
					open_paths[unlocks] = true
					log_lines.append(tr_key("log_path_found") % unlocks)
				changed = true

	for hc: Vector2i in world.hidden_cells:
		var hp: Dictionary = world.hidden_cells[hc]
		if not open_paths.has(hp.id) and company_pos.distance_to(world.cell_center_km(hc)) <= 2.2:
			open_paths[hp.id] = true
			log_lines.append(tr_key("log_path_found") % str(hp.id))
			changed = true

	if log_lines.size() > 3:
		log_lines = log_lines.slice(log_lines.size() - 3)
	if changed:
		map_canvas.mark_fog_dirty()


func _unhandled_input(event: InputEvent) -> void:
	if world == null:
		return
	if event is InputEventMouseMotion:
		var km := map_canvas.px_to_km(get_global_mouse_position())
		if world.in_bounds(world.km_to_cell(km)):
			map_canvas.hover_preview = navigator.preview_route(company_pos, km, "lus", open_paths)
			_update_route_label(km)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var km := map_canvas.px_to_km(get_global_mouse_position())
			var hit := _site_at_km(km)
			if hit != "":
				select_site(hit)
			elif world.in_bounds(world.km_to_cell(km)):
				selected_site = ""
				_site_panel.visible = false
				command_march_to(km)
	elif event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		match ke.keycode:
			KEY_SPACE: set_speed(0 if speed_idx > 0 else 1)
			KEY_1: set_speed(1)
			KEY_2: set_speed(2)
			KEY_3: set_speed(3)
			KEY_C: camera.focus_world_point(map_canvas.km_to_px(company_pos))
			KEY_M: cycle_mood()
			KEY_F: toggle_fog()


func _site_at_km(km: Vector2) -> String:
	var best := ""
	var best_d := 1.15
	for s in world.all_sites:
		var sid := str(s.id)
		if str(site_intel.get(sid, "unknown")) == "unknown" and map_canvas.show_fog:
			continue
		var d := km.distance_to(world.site_pos_km(sid))
		if d < best_d:
			best_d = d
			best = sid
	return best


func select_site(id: String) -> void:
	if not world.all_sites_by_id.has(id):
		return
	selected_site = id
	var s: Dictionary = world.all_sites_by_id[id]
	var pos := world.site_pos_km(id)
	var prev := navigator.preview_route(company_pos, pos, "lus", open_paths)
	_site_title.text = world.localized_name(s, lang)
	var intel_lbl := tr_key("status_" + str(site_intel.get(id, "unknown")))
	var hist_cat := str(s.get("historical", {}).get("category", "fictional"))
	var hist_lbl := tr_key("hist_" + hist_cat)
	var sub_id := str(s.get("subregion", ""))
	var sub_name := world.localized_name(world.subregions_by_id[sub_id], lang) if world.subregions_by_id.has(sub_id) else ""
	_site_meta.text = "%s · %s · %s" % [sub_name, intel_lbl, hist_lbl]

	var cat := str(s.get("site_category", ""))
	var enc_type := "campo-aberto"
	if cat == "settlement":
		enc_type = "defesa-aldeia"
		var pop: Dictionary = s.get("population", {})
		var fam := int(pop.get("families", 30))
		var yth := floori(float(fam) * float(pop.get("youth_rate", 0.5)))
		var mkt: Dictionary = s.get("market", {})
		var makes_str := ", ".join((mkt.get("makes", {}) as Dictionary).keys())
		var wants_str := ", ".join((mkt.get("wants", {}) as Dictionary).keys())
		_site_details.text = (tr_key("card_population") % [fam, yth, int(s.get("fortification_tier", 0))]) \
			+ "\n" + (tr_key("card_market") % [int(mkt.get("purse", 0)), makes_str, wants_str]) \
			+ "\n" + str(s.get("summary", {}).get(lang, s.get("summary", {}).get("en", "")))
	elif cat == "roman":
		enc_type = "assalto-forte" if str(s.kind) == "fort" else "campo-aberto"
		_site_details.text = tr_key("card_roman") % [int(s.get("garrison_base", 0)), int(s.get("food_base", 0))]
	else:
		_site_details.text = tr_key("card_purpose") % str(s.get("gameplay_purpose", ""))

	var bg := BattlefieldGeographyBridge.build_battle_geography(world, pos, enc_type, id, open_paths)
	_site_battle.text = tr_key("card_battle") % [str(bg.battlefield.id), str(bg.resolved_family)]

	if prev.reachable:
		_site_route.text = tr_key("route_preview") % [float(prev.distance_km), float(prev.hours), float(prev.rations), float(prev.fatigue)]
	else:
		_site_route.text = tr_key("route_unreachable")
	_site_panel.visible = true
	_sync_canvas()


func set_speed(idx: int) -> void:
	speed_idx = clampi(idx, 0, SPEEDS.size() - 1)
	_refresh_hud()


func cycle_mood() -> void:
	mood_idx = (mood_idx + 1) % MOODS.size()
	_sync_canvas()
	_refresh_hud()


func set_weather_mood(mood: String) -> void:
	var idx := MOODS.find(mood)
	if idx >= 0:
		mood_idx = idx
		_sync_canvas()
		_refresh_hud()


func toggle_fog() -> void:
	map_canvas.show_fog = not map_canvas.show_fog
	_sync_canvas()
	_refresh_hud()


func toggle_language() -> void:
	lang = "pt-PT" if lang == "en" else "en"
	_sync_canvas()
	_refresh_hud()
	if selected_site != "":
		select_site(selected_site)


func _update_route_label(km: Vector2) -> void:
	if _lbl_route == null:
		return
	var k := world.kind_for(world.km_to_cell(km), open_paths)
	var t_name := tr_key("terrain_" + k)
	var p: Dictionary = map_canvas.hover_preview
	if p.get("reachable", false):
		var txt := "%s  ·  %s" % [t_name, tr_key("route_preview") % [float(p.distance_km), float(p.hours), float(p.rations), float(p.fatigue)]]
		if not (p.crossings as Array).is_empty():
			txt += "  ·  " + (tr_key("crossing_note") % ", ".join(p.crossings))
		if int(p.roman_road_cells) > 0:
			txt += "  ·  " + (tr_key("road_risk_note") % int(p.roman_road_cells))
		_lbl_route.text = txt
	else:
		_lbl_route.text = "%s  ·  %s" % [t_name, tr_key("route_unreachable")]


func _refresh_hud() -> void:
	if _lbl_title == null:
		return
	_lbl_title.text = tr_key("title")
	var day := int(floor(hours / 24.0)) + 1
	var hr := int(floor(fmod(hours, 24.0)))
	_lbl_clock.text = (tr_key("day_hour") % [day, hr]) + "   ·   " + (tr_key("rations_fmt") % [rations, roundi(fatigue)])
	var known_n := 0
	for id in site_intel:
		if site_intel[id] == "known":
			known_n += 1
	_lbl_discovered.text = tr_key("discovered_count") % [known_n, world.all_sites.size()]
	var keys := ["speed_pause", "speed_1x", "speed_2x", "speed_4x"]
	for i in _speed_buttons.size():
		_speed_buttons[i].text = tr_key(keys[i])
		_speed_buttons[i].button_pressed = (i == speed_idx)
	_btn_center.text = tr_key("center")
	_btn_mood.text = tr_key("mood_" + MOODS[mood_idx])
	_btn_fog.text = tr_key("fog_toggle") if map_canvas.show_fog else tr_key("atlas_toggle")
	_btn_lang.text = tr_key("lang")
	_btn_march.text = tr_key("march_here")
	_btn_close.text = tr_key("close")
	if _lbl_route.text == "":
		_lbl_route.text = tr_key("route_idle_hint")
	_lbl_log.text = "  ·  ".join(log_lines)


func _make_panel_style(pad_x: int = 12, pad_y: int = 7) -> StyleBox:
	var nine := WorldAssets.ui_panel_9patch()
	if nine != null:
		var st := StyleBoxTexture.new()
		st.texture = nine
		st.texture_margin_left = 10
		st.texture_margin_right = 10
		st.texture_margin_top = 10
		st.texture_margin_bottom = 10
		st.content_margin_left = pad_x
		st.content_margin_right = pad_x
		st.content_margin_top = pad_y
		st.content_margin_bottom = pad_y
		st.modulate_color = Color(0.92, 0.89, 0.82, 0.94)
		return st
	var fb := StyleBoxFlat.new()
	fb.bg_color = Color(0.075, 0.067, 0.054, 0.93)
	fb.border_color = Color("736143")
	fb.set_border_width_all(1)
	fb.set_corner_radius_all(3)
	fb.content_margin_left = pad_x
	fb.content_margin_right = pad_x
	fb.content_margin_top = pad_y
	fb.content_margin_bottom = pad_y
	return fb


func _style_button(btn: Button, accent: bool = false) -> void:
	var body_font := WorldAssets.font_body_bold()
	if body_font != null:
		btn.add_theme_font_override("font", body_font)
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_color_override("font_color", Color("efe4c9") if not accent else Color("f6e3aa"))
	btn.add_theme_color_override("font_hover_color", Color("fff4d4"))
	btn.add_theme_color_override("font_pressed_color", Color("f7df99"))
	btn.focus_mode = Control.FOCUS_NONE

	var n := StyleBoxFlat.new()
	n.bg_color = Color(0.125, 0.108, 0.084, 0.92) if not accent else Color(0.24, 0.19, 0.11, 0.96)
	n.border_color = Color("6b593c") if not accent else Color("a6884c")
	n.set_border_width_all(1)
	n.set_corner_radius_all(3)
	n.content_margin_left = 10
	n.content_margin_right = 10
	n.content_margin_top = 3
	n.content_margin_bottom = 3

	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = Color(0.18, 0.15, 0.11, 0.96)
	h.border_color = Color("9c8252")

	var p := n.duplicate() as StyleBoxFlat
	p.bg_color = Color(0.28, 0.22, 0.12, 0.98)
	p.border_color = Color("d8b96a")

	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("pressed", p)


func _style_label(lbl: Label, font: Font, size: int, color: Color) -> void:
	if font != null:
		lbl.add_theme_font_override("font", font)
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", color)


func _make_divider() -> ColorRect:
	var sep := ColorRect.new()
	sep.color = Color(0.55, 0.46, 0.30, 0.55)
	sep.custom_minimum_size = Vector2(1, 18)
	return sep


func _build_hud() -> void:
	var title_font := WorldAssets.font_title()
	var body_font := WorldAssets.font_body()
	var body_bold := WorldAssets.font_body_bold()

	var bar_style := _make_panel_style(14, 7)
	var card_style := _make_panel_style(16, 12)

	# Top Iron-and-Earth campaign bar
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", bar_style)
	top.anchor_left = 0.0
	top.anchor_right = 1.0
	top.offset_left = 14
	top.offset_right = -14
	top.offset_top = 10
	top.offset_bottom = 52
	hud_layer.add_child(top)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(hbox)

	_lbl_title = Label.new()
	_style_label(_lbl_title, title_font, 15, Color("f0e2be"))
	hbox.add_child(_lbl_title)

	hbox.add_child(_make_divider())

	_lbl_clock = Label.new()
	_style_label(_lbl_clock, body_bold, 15, Color("dfc06f"))
	hbox.add_child(_lbl_clock)

	hbox.add_child(_make_divider())

	_lbl_discovered = Label.new()
	_style_label(_lbl_discovered, body_font, 14, Color("c4b79b"))
	hbox.add_child(_lbl_discovered)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(spacer)

	_speed_buttons.clear()
	for i in 4:
		var b := Button.new()
		b.toggle_mode = true
		_style_button(b)
		b.pressed.connect(set_speed.bind(i))
		hbox.add_child(b)
		_speed_buttons.append(b)

	hbox.add_child(_make_divider())

	_btn_center = Button.new()
	_style_button(_btn_center)
	_btn_center.pressed.connect(func(): camera.focus_world_point(map_canvas.km_to_px(company_pos)))
	hbox.add_child(_btn_center)

	_btn_mood = Button.new()
	_style_button(_btn_mood)
	_btn_mood.pressed.connect(cycle_mood)
	hbox.add_child(_btn_mood)

	_btn_fog = Button.new()
	_style_button(_btn_fog)
	_btn_fog.pressed.connect(toggle_fog)
	hbox.add_child(_btn_fog)

	_btn_lang = Button.new()
	_style_button(_btn_lang)
	_btn_lang.pressed.connect(toggle_language)
	hbox.add_child(_btn_lang)

	# Bottom route & chronicle strip
	var bot := PanelContainer.new()
	bot.add_theme_stylebox_override("panel", bar_style)
	bot.anchor_left = 0.0
	bot.anchor_right = 1.0
	bot.anchor_top = 1.0
	bot.anchor_bottom = 1.0
	bot.offset_left = 14
	bot.offset_right = -14
	bot.offset_top = -48
	bot.offset_bottom = -10
	hud_layer.add_child(bot)

	var bhbox := HBoxContainer.new()
	bhbox.add_theme_constant_override("separation", 14)
	bot.add_child(bhbox)

	_lbl_route = Label.new()
	_style_label(_lbl_route, body_font, 14, Color("e6dac0"))
	_lbl_route.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bhbox.add_child(_lbl_route)

	_lbl_log = Label.new()
	_style_label(_lbl_log, body_bold, 14, Color("d4b56a"))
	_lbl_log.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bhbox.add_child(_lbl_log)

	# Contextual site card
	_site_panel = PanelContainer.new()
	_site_panel.add_theme_stylebox_override("panel", card_style)
	_site_panel.anchor_left = 1.0
	_site_panel.anchor_right = 1.0
	_site_panel.offset_left = -435
	_site_panel.offset_right = -14
	_site_panel.offset_top = 62
	_site_panel.offset_bottom = 305
	_site_panel.visible = false
	hud_layer.add_child(_site_panel)

	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 7)
	_site_panel.add_child(sv)

	_site_title = Label.new()
	_style_label(_site_title, title_font, 17, Color("f2dfaa"))
	sv.add_child(_site_title)

	var hrule := ColorRect.new()
	hrule.color = Color(0.62, 0.51, 0.31, 0.55)
	hrule.custom_minimum_size = Vector2(0, 1)
	sv.add_child(hrule)

	_site_meta = Label.new()
	_style_label(_site_meta, body_bold, 13, Color("bfb398"))
	_site_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sv.add_child(_site_meta)

	_site_details = Label.new()
	_style_label(_site_details, body_font, 14, Color("e2d7be"))
	_site_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sv.add_child(_site_details)

	_site_battle = Label.new()
	_style_label(_site_battle, body_font, 13, Color("aebf8f"))
	sv.add_child(_site_battle)

	_site_route = Label.new()
	_style_label(_site_route, body_bold, 14, Color("dfc06f"))
	sv.add_child(_site_route)

	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 10)
	sv.add_child(srow)

	_btn_march = Button.new()
	_style_button(_btn_march, true)
	_btn_march.pressed.connect(func():
		if selected_site != "":
			command_march_to(world.site_pos_km(selected_site))
	)
	srow.add_child(_btn_march)

	_btn_close = Button.new()
	_style_button(_btn_close)
	_btn_close.pressed.connect(func():
		selected_site = ""
		_site_panel.visible = false
		_sync_canvas()
	)
	srow.add_child(_btn_close)
