class_name TacticalHud2D
extends CanvasLayer
## Dark-retro parchment & bronze tactical HUD for SENTINEL: EAGLES' ROAD.
## Restrained layout inspired by Bad North, Battle Brothers & Manor Lords so the Iberian map stays the star.

signal play_clicked()
signal quit_clicked()
signal start_ambush_clicked()
signal prep_toggled(anchor_id: String)
signal preset_clicked(preset_ids: Array)
signal group_card_clicked(group_id: int, additive: bool)
signal select_all_clicked()
signal hold_clicked()
signal withdraw_clicked()
signal cancel_clicked()
signal toggle_gait_clicked()
signal cycle_formation_clicked()
signal spring_ambush_clicked()
signal pause_toggled()
signal speed_cycled()
signal end_raid_clicked()
signal replay_clicked(new_seed: bool)
signal resume_clicked()

var font_title: Font
var font_body: Font
var font_bold: Font
var bundle_tex: Texture2D

var _root: Control
var _marquee_layer: _MarqueeOverlay
var _top_bar: PanelContainer
var _prep_panel: PanelContainer
var _bottom_box: VBoxContainer
var _toast_panel: PanelContainer
var _toast_lbl: Label
var _perf_lbl: Label
var _help_panel: PanelContainer
var _pause_panel: PanelContainer
var _menu_panel: ColorRect
var _end_panel: ColorRect

# Dynamic widgets updated per tick
var _phase_lbl: Label
var _pause_btn: Button
var _speed_btn: Button
var _supply_icons: Array[TextureRect] = []
var _supply_lbl: Label
var _lus_lbl: Label
var _rom_lbl: Label
var _ambush_btn: Button
var _end_raid_btn: Button

var _budget_lbl: Label
var _prep_btns := {}          # anchor_id -> Button
var _prep_hint_lbl: Label

var _group_cards := {}        # group_id -> {panel, title, meta, status, bar}
var _gait_btn: Button
var _form_btn: Button

var _end_title: Label
var _end_icons: Array[TextureRect] = []
var _end_stats: Label
var _end_story: Label

var _toast_t := 0.0
var _show_perf := false
var _last_hud_t := 0.0
var _card_style_sel: StyleBoxFlat
var _card_style_norm: StyleBoxFlat

class _MarqueeOverlay extends Control:
	var active := false
	var rect := Rect2()
	func _draw() -> void:
		if not active: return
		draw_rect(rect, Color(0.95, 0.82, 0.40, 0.14), true)
		draw_rect(rect, Color(0.96, 0.86, 0.46, 0.90), false, 1.5)

func setup(map: EaglesRoadMap) -> void:
	layer = 10
	font_title = _load_font("res://assets/fonts/cinzel-latin-700-normal.woff2")
	font_body = _load_font("res://assets/fonts/eb-garamond-latin-400-normal.woff2")
	font_bold = _load_font("res://assets/fonts/eb-garamond-latin-600-normal.woff2")
	bundle_tex = load("res://assets/sprites/props/supply_bundle.png")

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_marquee_layer = _MarqueeOverlay.new()
	_marquee_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_marquee_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_marquee_layer)

	_card_style_sel = _panel_style(Color(0.15, 0.13, 0.09, 0.94), Color(0.95, 0.80, 0.38, 0.96), 8, 5)
	_card_style_norm = _panel_style(Color(0.08, 0.075, 0.065, 0.86), Color(0.36, 0.31, 0.22, 0.78), 8, 5)
	_build_top_bar()
	_build_prep_drawer(map)
	_build_bottom_dock()
	_build_toast_and_perf()
	_build_help_modal()
	_build_pause_modal()
	_build_end_screen()
	_build_main_menu()

func _load_font(path: String) -> Font:
	if ResourceLoader.exists(path):
		return load(path)
	return ThemeDB.fallback_font

# ─────────────────────────── Style Helpers ───────────────────────────

func _panel_style(bg := Color(0.08, 0.075, 0.065, 0.88), border := Color(0.45, 0.37, 0.24, 0.85), pad_x := 10, pad_y := 7) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb

func _style_btn(b: Button, accent := false, danger := false) -> void:
	b.add_theme_font_override("font", font_bold)
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_color_override("font_color", Color(0.95, 0.90, 0.78))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.96, 0.86))
	b.add_theme_color_override("font_disabled_color", Color(0.50, 0.47, 0.42))
	var bg := Color(0.24, 0.19, 0.10, 0.94) if accent else (Color(0.28, 0.11, 0.10, 0.94) if danger else Color(0.13, 0.12, 0.10, 0.92))
	var brd := Color(0.76, 0.62, 0.32, 0.95) if accent else (Color(0.74, 0.30, 0.26, 0.90) if danger else Color(0.42, 0.35, 0.24, 0.85))
	b.add_theme_stylebox_override("normal", _panel_style(bg, brd, 9, 4))
	b.add_theme_stylebox_override("hover", _panel_style(bg.lightened(0.12), brd.lightened(0.15), 9, 4))
	b.add_theme_stylebox_override("pressed", _panel_style(bg.darkened(0.12), brd, 9, 4))
	b.add_theme_stylebox_override("disabled", _panel_style(Color(0.09, 0.085, 0.08, 0.65), Color(0.25, 0.22, 0.18, 0.55), 9, 4))

func _make_lbl(txt: String, sz := 14, col := Color(0.92, 0.88, 0.78), title := false, bold := false) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_override("font", font_title if title else (font_bold if bold else font_body))
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	return l

# ─────────────────────────── 1. Top Tactical Bar ───────────────────────────

func _build_top_bar() -> void:
	_top_bar = PanelContainer.new()
	_top_bar.add_theme_stylebox_override("panel", _panel_style(Color(0.075, 0.07, 0.06, 0.88), Color(0.46, 0.38, 0.25, 0.85), 14, 6))
	_top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_bar.offset_left = 12
	_top_bar.offset_right = -12
	_top_bar.offset_top = 10
	_top_bar.offset_bottom = 52
	_root.add_child(_top_bar)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	_top_bar.add_child(hb)

	_phase_lbl = _make_lbl("PREPARATION", 15, Color(0.96, 0.82, 0.42), true)
	hb.add_child(_phase_lbl)

	_pause_btn = Button.new(); _pause_btn.text = "Pause (Space)"; _style_btn(_pause_btn)
	_pause_btn.pressed.connect(func() -> void: pause_toggled.emit())
	hb.add_child(_pause_btn)

	_speed_btn = Button.new(); _speed_btn.text = "1.0x"; _style_btn(_speed_btn)
	_speed_btn.pressed.connect(func() -> void: speed_cycled.emit())
	hb.add_child(_speed_btn)

	var sp1 := Control.new(); sp1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(sp1)

	# Visual Provisions Counter (6 pixel-art bundle icons!)
	var prov_box := HBoxContainer.new()
	prov_box.add_theme_constant_override("separation", 5)
	hb.add_child(prov_box)
	prov_box.add_child(_make_lbl("PROVISIONS", 13, Color(0.84, 0.76, 0.56), true))
	_supply_icons.clear()
	for i in 6:
		var tr := TextureRect.new()
		tr.texture = bundle_tex
		tr.custom_minimum_size = Vector2(22, 20)
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.modulate = Color(0.35, 0.32, 0.28, 0.45)
		prov_box.add_child(tr)
		_supply_icons.append(tr)
	_supply_lbl = _make_lbl("0/6", 15, Color(0.98, 0.84, 0.38), false, true)
	prov_box.add_child(_supply_lbl)

	var sep := VSeparator.new(); hb.add_child(sep)
	_lus_lbl = _make_lbl("Lusitanians: 25/25", 14, Color(0.62, 0.90, 0.64), false, true)
	hb.add_child(_lus_lbl)
	_rom_lbl = _make_lbl("Romans: 50/50", 14, Color(0.94, 0.56, 0.48), false, true)
	hb.add_child(_rom_lbl)

	var sp2 := Control.new(); sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(sp2)

	_ambush_btn = Button.new(); _ambush_btn.text = "Spring Ambush (B)"; _style_btn(_ambush_btn, true)
	_ambush_btn.pressed.connect(func() -> void: spring_ambush_clicked.emit())
	hb.add_child(_ambush_btn)

	_end_raid_btn = Button.new(); _end_raid_btn.text = "End Raid"; _style_btn(_end_raid_btn)
	_end_raid_btn.pressed.connect(func() -> void: end_raid_clicked.emit())
	hb.add_child(_end_raid_btn)

	var help_btn := Button.new(); help_btn.text = "Controls (F1)"; _style_btn(help_btn)
	help_btn.pressed.connect(func() -> void: toggle_help())
	hb.add_child(help_btn)

# ─────────────────────────── 2. Preparation Drawer (PREP Phase Only) ───────────────────────────

func _build_prep_drawer(map: EaglesRoadMap) -> void:
	_prep_panel = PanelContainer.new()
	_prep_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.075, 0.07, 0.06, 0.91), Color(0.56, 0.46, 0.28, 0.90), 12, 10))
	_prep_panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_prep_panel.offset_left = -318
	_prep_panel.offset_right = -12
	_prep_panel.offset_top = 62
	_prep_panel.offset_bottom = -16
	_root.add_child(_prep_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_prep_panel.add_child(vb)

	vb.add_child(_make_lbl("AMBUSH PREPARATION", 15, Color(0.96, 0.84, 0.46), true))
	_budget_lbl = _make_lbl("Budget: 5 / 5 pts  ·  Slots: 0 / 3", 14, Color(0.86, 0.82, 0.72), false, true)
	vb.add_child(_budget_lbl)

	# Quick strategy presets
	var pre_hb := HBoxContainer.new()
	pre_hb.add_theme_constant_override("separation", 4)
	vb.add_child(pre_hb)
	var presets := [
		{"name": "Gorge Hammer", "ids": ["obstruction_defile", "sling_perch_north"]},
		{"name": "Ghost Pincer", "ids": ["false_trail", "screen_north", "withdrawal_north"]},
		{"name": "Ford Trap", "ids": ["obstruction_ford", "withdrawal_south"]},
	]
	for pr: Dictionary in presets:
		var pb := Button.new()
		pb.text = str(pr["name"])
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_btn(pb)
		pb.add_theme_font_size_override("font_size", 12)
		var ids: Array = pr["ids"]
		pb.pressed.connect(func() -> void: preset_clicked.emit(ids))
		pre_hb.add_child(pb)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(sc)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	sc.add_child(list)

	_prep_btns.clear()
	for anc: Dictionary in map.prep_anchors:
		var aid := str(anc["id"])
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.text = "[%dpt] %s" % [int(anc["cost"]), anc["name"]]
		btn.tooltip_text = str(anc["desc"])
		_style_btn(btn)
		btn.add_theme_font_size_override("font_size", 13)
		btn.pressed.connect(func() -> void: prep_toggled.emit(aid))
		list.add_child(btn)
		var dl := _make_lbl("  " + str(anc["desc"]), 12, Color(0.72, 0.69, 0.62))
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(dl)
		_prep_btns[aid] = btn

	_prep_hint_lbl = _make_lbl("Tip: Select squads (1–5) and right-click to reposition before the convoy enters.", 12, Color(0.78, 0.74, 0.62))
	_prep_hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_prep_hint_lbl)

	var go_btn := Button.new()
	go_btn.text = "BEGIN AMBUSH  (Enter)"
	go_btn.custom_minimum_size = Vector2(0, 38)
	_style_btn(go_btn, true)
	go_btn.add_theme_font_override("font", font_title)
	go_btn.add_theme_font_size_override("font_size", 15)
	go_btn.pressed.connect(func() -> void: start_ambush_clicked.emit())
	vb.add_child(go_btn)

# ─────────────────────────── 3. Bottom Squad Dock & Order Strip ───────────────────────────

func _build_bottom_dock() -> void:
	_bottom_box = VBoxContainer.new()
	_bottom_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_bottom_box.offset_left = 12
	_bottom_box.offset_right = 880
	_bottom_box.offset_top = -126
	_bottom_box.offset_bottom = -12
	_bottom_box.add_theme_constant_override("separation", 6)
	_bottom_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_bottom_box)

	# Compact order bar
	var ord_row := HBoxContainer.new()
	ord_row.add_theme_constant_override("separation", 6)
	_bottom_box.add_child(ord_row)

	var all_b := Button.new(); all_b.text = "All (6)"; _style_btn(all_b)
	all_b.pressed.connect(func() -> void: select_all_clicked.emit()); ord_row.add_child(all_b)

	var hold_b := Button.new(); hold_b.text = "Hold (H)"; _style_btn(hold_b)
	hold_b.pressed.connect(func() -> void: hold_clicked.emit()); ord_row.add_child(hold_b)

	var ret_b := Button.new(); ret_b.text = "Withdraw (R)"; _style_btn(ret_b, true)
	ret_b.pressed.connect(func() -> void: withdraw_clicked.emit()); ord_row.add_child(ret_b)

	var can_b := Button.new(); can_b.text = "Cancel (X)"; _style_btn(can_b)
	can_b.pressed.connect(func() -> void: cancel_clicked.emit()); ord_row.add_child(can_b)

	_gait_btn = Button.new(); _gait_btn.text = "Gait: Walk (G)"; _style_btn(_gait_btn)
	_gait_btn.pressed.connect(func() -> void: toggle_gait_clicked.emit()); ord_row.add_child(_gait_btn)

	_form_btn = Button.new(); _form_btn.text = "Form: Line (Tab)"; _style_btn(_form_btn)
	_form_btn.pressed.connect(func() -> void: cycle_formation_clicked.emit()); ord_row.add_child(_form_btn)

	# 5 Lusitanian squad cards
	var cards_row := HBoxContainer.new()
	cards_row.add_theme_constant_override("separation", 8)
	_bottom_box.add_child(cards_row)
	_group_cards.clear()
	for i in 5:
		var gid := i + 1
		var pc := PanelContainer.new()
		pc.custom_minimum_size = Vector2(160, 74)
		pc.add_theme_stylebox_override("panel", _panel_style(Color(0.08, 0.075, 0.065, 0.88), Color(0.40, 0.34, 0.24, 0.80), 8, 5))
		pc.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				group_card_clicked.emit(gid, Input.is_key_pressed(KEY_SHIFT))
		)
		cards_row.add_child(pc)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 2)
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pc.add_child(cv)

		var top_h := HBoxContainer.new(); top_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_child(top_h)
		var t_lbl := _make_lbl("%d · Squad" % gid, 14, Color(0.95, 0.90, 0.78), false, true)
		t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_h.add_child(t_lbl)
		var cnt_lbl := _make_lbl("5/5", 13, Color(0.70, 0.90, 0.68), false, true)
		cnt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_h.add_child(cnt_lbl)

		var role_lbl := _make_lbl("Warriors", 12, Color(0.74, 0.70, 0.62))
		role_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_child(role_lbl)

		var st_lbl := _make_lbl("Hidden", 12, Color(0.60, 0.88, 0.64), false, true)
		st_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_child(st_lbl)

		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 5)
		bar.max_value = 100.0
		bar.value = 100.0
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var fill_sb := StyleBoxFlat.new(); fill_sb.bg_color = Color(0.46, 0.78, 0.44); fill_sb.set_corner_radius_all(2)
		var bg_sb := StyleBoxFlat.new(); bg_sb.bg_color = Color(0.16, 0.14, 0.12); bg_sb.set_corner_radius_all(2)
		bar.add_theme_stylebox_override("fill", fill_sb)
		bar.add_theme_stylebox_override("background", bg_sb)
		cv.add_child(bar)

		_group_cards[gid] = {"panel": pc, "title": t_lbl, "cnt": cnt_lbl, "role": role_lbl, "status": st_lbl, "bar": bar}

# ─────────────────────────── 4. Toast, Perf, Help, Pause, Menu, Aftermath ───────────────────────────

func _build_toast_and_perf() -> void:
	_toast_panel = PanelContainer.new()
	_toast_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.10, 0.08, 0.06, 0.90), Color(0.72, 0.58, 0.30, 0.90), 16, 6))
	_toast_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_panel.offset_left = -260
	_toast_panel.offset_right = 260
	_toast_panel.offset_top = 60
	_toast_panel.offset_bottom = 94
	_toast_panel.visible = false
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_toast_panel)

	_toast_lbl = _make_lbl("", 14, Color(0.98, 0.90, 0.62), false, true)
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_panel.add_child(_toast_lbl)

	_perf_lbl = _make_lbl("", 12, Color(0.84, 0.92, 0.74))
	_perf_lbl.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_perf_lbl.offset_left = -250
	_perf_lbl.offset_right = -14
	_perf_lbl.offset_top = -34
	_perf_lbl.offset_bottom = -10
	_perf_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_perf_lbl.visible = false
	_root.add_child(_perf_lbl)

func _build_help_modal() -> void:
	_help_panel = PanelContainer.new()
	_help_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.07, 0.065, 0.055, 0.95), Color(0.68, 0.55, 0.30, 0.92), 20, 16))
	_help_panel.set_anchors_preset(Control.PRESET_CENTER)
	_help_panel.offset_left = -280; _help_panel.offset_right = 280
	_help_panel.offset_top = -225; _help_panel.offset_bottom = 225
	_help_panel.visible = false
	_root.add_child(_help_panel)

	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 8)
	_help_panel.add_child(vb)
	vb.add_child(_make_lbl("TACTICAL CONTROLS — EAGLES' ROAD", 18, Color(0.96, 0.84, 0.44), true))
	var txt := (
		"OBJECTIVE: Raid the two Roman ox-drawn supply carts (6 provision loads)\n"
		+ "and withdraw carrying warriors to the North Refuge or South Escape Trail.\n\n"
		+ "• Left-Click / Drag Box: Select one or multiple Lusitanian groups (Shift adds)\n"
		+ "• 1–5 / 6 / Esc: Select group 1–5 / Select all / Deselect or Pause\n"
		+ "• Right-Click: Move to ground, Attack Roman section, or Raid Supply Cart\n"
		+ "• Right-Drag: Set formation facing with live slot preview\n"
		+ "• Ctrl + Right-Click: Queue movement waypoints\n"
		+ "• B: Spring Ambush Signal (surprise shock against unalerted Romans)\n"
		+ "• H / R / X: Hold Position / Withdraw to Refuge / Cancel Orders\n"
		+ "• G / Tab: Toggle Walk–Run / Cycle Formation (Line, Wedge, Column)\n"
		+ "• Space / WASD / Wheel / Middle-Drag: Pause / Pan / Zoom · F3: Perf Stats"
	)
	var bl := _make_lbl(txt, 14, Color(0.90, 0.86, 0.76))
	bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(bl)
	var cb := Button.new(); cb.text = "Close (F1)"; _style_btn(cb, true)
	cb.pressed.connect(func() -> void: _help_panel.visible = false)
	vb.add_child(cb)

func _build_pause_modal() -> void:
	_pause_panel = PanelContainer.new()
	_pause_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.07, 0.065, 0.055, 0.95), Color(0.68, 0.55, 0.30, 0.92), 24, 18))
	_pause_panel.set_anchors_preset(Control.PRESET_CENTER)
	_pause_panel.offset_left = -165; _pause_panel.offset_right = 165
	_pause_panel.offset_top = -125; _pause_panel.offset_bottom = 125
	_pause_panel.visible = false
	_root.add_child(_pause_panel)

	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 10)
	_pause_panel.add_child(vb)
	var tl := _make_lbl("PAUSED", 20, Color(0.96, 0.84, 0.44), true)
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(tl)

	var b1 := Button.new(); b1.text = "Resume"; _style_btn(b1, true)
	b1.pressed.connect(func() -> void: _pause_panel.visible = false; resume_clicked.emit()); vb.add_child(b1)
	var b2 := Button.new(); b2.text = "Restart Ambush"; _style_btn(b2)
	b2.pressed.connect(func() -> void: _pause_panel.visible = false; replay_clicked.emit(false)); vb.add_child(b2)
	var b3 := Button.new(); b3.text = "Main Menu"; _style_btn(b3)
	b3.pressed.connect(func() -> void: _pause_panel.visible = false; show_menu(true)); vb.add_child(b3)
	var b4 := Button.new(); b4.text = "Quit"; _style_btn(b4, false, true)
	b4.pressed.connect(func() -> void: quit_clicked.emit()); vb.add_child(b4)

func _build_end_screen() -> void:
	_end_panel = ColorRect.new()
	_end_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_panel.color = Color(0.04, 0.035, 0.03, 0.72)
	_end_panel.visible = false
	_root.add_child(_end_panel)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _panel_style(Color(0.08, 0.075, 0.065, 0.96), Color(0.74, 0.60, 0.32, 0.95), 28, 22))
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.offset_left = -290; card.offset_right = 290
	card.offset_top = -220; card.offset_bottom = 220
	_end_panel.add_child(card)

	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	_end_title = _make_lbl("VICTORY ON EAGLES' ROAD", 24, Color(0.96, 0.84, 0.44), true)
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_end_title)

	var ico_row := HBoxContainer.new()
	ico_row.alignment = BoxContainer.ALIGNMENT_CENTER
	ico_row.add_theme_constant_override("separation", 10)
	vb.add_child(ico_row)
	_end_icons.clear()
	for i in 6:
		var tr := TextureRect.new()
		tr.texture = bundle_tex
		tr.custom_minimum_size = Vector2(36, 30)
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ico_row.add_child(tr)
		_end_icons.append(tr)

	_end_stats = _make_lbl("", 15, Color(0.90, 0.86, 0.78), false, true)
	_end_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_end_stats)

	_end_story = _make_lbl("", 15, Color(0.84, 0.78, 0.66))
	_end_story.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_end_story)

	var br := HBoxContainer.new()
	br.alignment = BoxContainer.ALIGNMENT_CENTER
	br.add_theme_constant_override("separation", 12)
	vb.add_child(br)
	var r1 := Button.new(); r1.text = "Replay (Same Seed)"; _style_btn(r1, true)
	r1.pressed.connect(func() -> void: _end_panel.visible = false; replay_clicked.emit(false)); br.add_child(r1)
	var r2 := Button.new(); r2.text = "New Seed"; _style_btn(r2)
	r2.pressed.connect(func() -> void: _end_panel.visible = false; replay_clicked.emit(true)); br.add_child(r2)
	var r3 := Button.new(); r3.text = "Main Menu"; _style_btn(r3)
	r3.pressed.connect(func() -> void: _end_panel.visible = false; show_menu(true)); br.add_child(r3)

func _build_main_menu() -> void:
	_menu_panel = ColorRect.new()
	_menu_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_panel.color = Color(0.04, 0.035, 0.03, 0.52)
	_root.add_child(_menu_panel)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _panel_style(Color(0.075, 0.07, 0.06, 0.94), Color(0.74, 0.60, 0.32, 0.95), 34, 28))
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.offset_left = -280; card.offset_right = 280
	card.offset_top = -175; card.offset_bottom = 175
	_menu_panel.add_child(card)

	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var t1 := _make_lbl("SENTINEL", 30, Color(0.96, 0.84, 0.44), true)
	t1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t1)
	var t2 := _make_lbl("EAGLES' ROAD  ·  147 BC", 16, Color(0.84, 0.78, 0.64), true)
	t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t2)

	var desc := _make_lbl(
		"Command Viriato and 25 Lusitanian mountain fighters against a 50-man Roman supply convoy.\n"
		+ "Prepare traps, strike from the cork oaks, seize the provisions, and vanish into the Serra.",
		15, Color(0.86, 0.82, 0.72)
	)
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(desc)

	var sp := Control.new(); sp.custom_minimum_size = Vector2(0, 6); vb.add_child(sp)

	var play_b := Button.new()
	play_b.text = "ENTER EAGLES' ROAD"
	play_b.custom_minimum_size = Vector2(0, 44)
	_style_btn(play_b, true)
	play_b.add_theme_font_override("font", font_title)
	play_b.add_theme_font_size_override("font_size", 16)
	play_b.pressed.connect(func() -> void: show_menu(false); play_clicked.emit())
	vb.add_child(play_b)

	var quit_b := Button.new(); quit_b.text = "Quit"; _style_btn(quit_b)
	quit_b.pressed.connect(func() -> void: quit_clicked.emit())
	vb.add_child(quit_b)

# ─────────────────────────── Public API ───────────────────────────

func show_menu(on: bool) -> void:
	_menu_panel.visible = on
	_top_bar.visible = not on
	_bottom_box.visible = not on
	if on:
		_prep_panel.visible = false
		_end_panel.visible = false
		_pause_panel.visible = false

func is_menu_open() -> bool:
	return _menu_panel.visible or _pause_panel.visible or _end_panel.visible

func toggle_pause_modal() -> void:
	if _menu_panel.visible or _end_panel.visible: return
	_pause_panel.visible = not _pause_panel.visible

func toggle_help() -> void:
	_help_panel.visible = not _help_panel.visible

func toggle_perf() -> void:
	_show_perf = not _show_perf
	_perf_lbl.visible = _show_perf

func set_marquee(active: bool, r: Rect2) -> void:
	_marquee_layer.active = active
	_marquee_layer.rect = r
	_marquee_layer.queue_redraw()

func show_toast(msg: String, dur := 3.4) -> void:
	if msg.is_empty(): return
	_toast_lbl.text = msg
	_toast_panel.visible = true
	_toast_t = dur

func show_end_screen(stats: Dictionary) -> void:
	_end_panel.visible = true
	_prep_panel.visible = false
	var verdict := str(stats.get("verdict", "RAID ENDED"))
	_end_title.text = verdict
	var sup := int(stats.get("supplies_secured", 0))
	if verdict.contains("VICTORY"):
		_end_title.add_theme_color_override("font_color", Color(0.98, 0.84, 0.38))
	elif verdict.contains("DEFEAT"):
		_end_title.add_theme_color_override("font_color", Color(0.92, 0.38, 0.32))
	else:
		_end_title.add_theme_color_override("font_color", Color(0.84, 0.86, 0.72))

	for i in _end_icons.size():
		_end_icons[i].modulate = Color.WHITE if i < sup else Color(0.32, 0.30, 0.28, 0.35)

	var vir := "Alive" if bool(stats.get("viriato_alive", true)) else "Fallen"
	_end_stats.text = (
		"Provisions Secured: %d / 6   ·   Warriors Extracted: %d / 25   ·   Fallen: %d\n"
		+ "Viriato: %s   ·   Romans Slain: %d   ·   Routed: %d   ·   Traps Triggered: %d   ·   %.1fs"
	) % [
		sup, int(stats.get("lus_extracted", 0)), int(stats.get("lus_dead", 0)),
		vir, int(stats.get("rom_dead", 0)), int(stats.get("rom_routed", 0)),
		int(stats.get("traps_triggered", 0)), float(stats.get("duration_s", 0.0)),
	]
	_end_story.text = str(stats.get("consequence", ""))

func is_pointer_over_ui(pos: Vector2) -> bool:
	if _menu_panel.visible or _pause_panel.visible or _end_panel.visible or _help_panel.visible:
		return true
	if _top_bar.visible and _top_bar.get_global_rect().has_point(pos):
		return true
	if _prep_panel.visible and _prep_panel.get_global_rect().has_point(pos):
		return true
	if _bottom_box.visible and _bottom_box.get_global_rect().has_point(pos):
		return true
	return false

func sync(sim: BattleSim2D, planner: G4Planner2D, paused: bool, sim_speed: float, dt: float) -> void:
	if _toast_t > 0.0:
		_toast_t -= dt
		if _toast_t <= 0.0:
			_toast_panel.visible = false

	_last_hud_t += dt
	if _show_perf and _last_hud_t >= 0.15:
		var fps := Engine.get_frames_per_second()
		var ms := 1000.0 / maxf(float(fps), 1.0)
		var dc := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		_perf_lbl.text = "%d FPS (%.1f ms) · %d draw calls · 75 actors" % [fps, ms, dc]

	if _menu_panel.visible:
		return

	_prep_panel.visible = (sim.mode == "prep")
	if sim.mode == "prep":
		_phase_lbl.text = "PREPARATION"
		_phase_lbl.add_theme_color_override("font_color", Color(0.96, 0.82, 0.42))
	elif paused:
		_phase_lbl.text = "TACTICAL PAUSE"
		_phase_lbl.add_theme_color_override("font_color", Color(0.74, 0.86, 0.96))
	elif sim.mode == "ended":
		_phase_lbl.text = "AFTERMATH"
		_phase_lbl.add_theme_color_override("font_color", Color(0.86, 0.80, 0.68))
	else:
		_phase_lbl.text = "AMBUSH LIVE · %02d:%02d" % [int(sim.sim_time) / 60, int(sim.sim_time) % 60]
		_phase_lbl.add_theme_color_override("font_color", Color(0.96, 0.56, 0.42))

	_pause_btn.text = "Resume (Space)" if paused else "Pause (Space)"
	_speed_btn.text = "%.1fx" % sim_speed
	_ambush_btn.disabled = (sim.mode != "battle" or sim.signal_used)
	_end_raid_btn.disabled = (sim.mode != "battle")

	var sup := int(sim.stats.get("supplies_secured", 0))
	var carried := 0
	var lus_standing := 0
	for g in sim.lus_groups:
		lus_standing += g.alive_count()
		carried += g.carrying_count()
	var rom_standing := 0
	for rg in sim.rom_groups:
		rom_standing += rg.alive_count()

	for i in _supply_icons.size():
		if i < sup:
			_supply_icons[i].modulate = Color.WHITE
		elif i < sup + carried:
			_supply_icons[i].modulate = Color(0.98, 0.86, 0.42, 0.82)
		else:
			_supply_icons[i].modulate = Color(0.35, 0.32, 0.28, 0.40)
	_supply_lbl.text = "%d/6%s" % [sup, (" (+%d)" % carried) if carried > 0 else ""]
	_lus_lbl.text = "Lusitanians: %d/25" % (lus_standing + int(sim.stats.get("lus_extracted", 0)))
	_rom_lbl.text = "Romans: %d/50" % rom_standing

	# Preparation panel refresh
	if _prep_panel.visible:
		_budget_lbl.text = "Budget: %d / %d pts  ·  Slots: %d / %d" % [planner.remaining(), G4Planner2D.BUDGET, planner.count(), G4Planner2D.MAX_ITEMS]
		for aid in _prep_btns:
			var btn: Button = _prep_btns[aid]
			var anc := planner.find_anchor(str(aid))
			var sel := planner.is_selected(str(aid))
			btn.text = ("%s[%dpt] %s" % ["[OK] " if sel else "", int(anc["cost"]), anc["name"]])
			_style_btn(btn, sel)
			btn.add_theme_font_size_override("font_size", 13)

	# Squad cards refresh
	var any_run := false
	var first_form := Formation2D.FormationType.LINE
	var has_sel := false
	for g in sim.lus_groups:
		if not _group_cards.has(g.id): continue
		var d: Dictionary = _group_cards[g.id]
		var pc: PanelContainer = d["panel"]
		var want_sb := _card_style_sel if g.selected else _card_style_norm
		if pc.get_theme_stylebox("panel") != want_sb:
			pc.add_theme_stylebox_override("panel", want_sb)

		var alive := g.alive_count()
		var cc := g.carrying_count()
		d["title"].text = "%d · %s" % [g.key, g.name]
		d["cnt"].text = "%d/5%s" % [alive, (" +%d" % cc) if cc > 0 else ""]
		d["role"].text = g.role_label
		var st := g.status_text()
		if g.gait_run and alive > 0:
			st += " · RUN"
		d["status"].text = st
		if alive == 0:
			d["status"].add_theme_color_override("font_color", Color(0.60, 0.88, 0.64) if g.extracted_count() > 0 else Color(0.75, 0.38, 0.34))
		elif g.hidden:
			d["status"].add_theme_color_override("font_color", Color(0.58, 0.88, 0.64))
		elif g.phase == "attack":
			d["status"].add_theme_color_override("font_color", Color(0.94, 0.50, 0.40))
		elif g.phase == "loot":
			d["status"].add_theme_color_override("font_color", Color(0.98, 0.82, 0.34))
		else:
			d["status"].add_theme_color_override("font_color", Color(0.92, 0.86, 0.70))

		var hp_sum := 0.0
		var hp_max := 0.0
		for m in g.members:
			hp_max += m.max_hp
			if m.alive: hp_sum += m.hp
		d["bar"].value = (hp_sum / maxf(hp_max, 1.0)) * 100.0

		if g.selected:
			if not has_sel:
				has_sel = true
				first_form = g.formation
			if g.gait_run: any_run = true

	_gait_btn.text = "Gait: %s (G)" % ("Run" if any_run else "Walk")
	_form_btn.text = "Form: %s (Tab)" % Formation2D.formation_name(first_form)
