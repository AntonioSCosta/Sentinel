class_name TacticalHud2D
extends CanvasLayer
## Dark-retro parchment & bronze tactical HUD (V2).
## Features: 3-Scenario Main Menu Selector, Live Objective Tracker, Scenario-Dynamic G4 Drawer,
## Morale/Fatigue Squad Cards, Disengage (E) & Carnyx Rally (B), and P4 Campaign Rewards + Named Roster Aftermath.

signal scenario_play_clicked(scenario_id: String)
signal quit_clicked()
signal start_ambush_clicked()
signal prep_toggled(anchor_id: String)
signal preset_clicked(preset_ids: Array)
signal group_card_clicked(group_id: int, additive: bool)
signal select_all_clicked()
signal hold_clicked()
signal disengage_clicked()
signal withdraw_clicked()
signal cancel_clicked()
signal toggle_gait_clicked()
signal cycle_formation_clicked()
signal spring_ambush_clicked()
signal pause_toggled()
signal speed_cycled()
signal end_raid_clicked()
signal replay_clicked(new_seed: bool)
signal next_scenario_clicked()
signal resume_clicked()
signal campaign_return_clicked()
signal campaign_abandon_clicked()

var font_title: Font
var font_body: Font
var font_bold: Font
var bundle_tex: Texture2D

var _root: Control
var _marquee_layer: _MarqueeOverlay
var _top_bar: PanelContainer
var _obj_panel: PanelContainer
var _obj_title: Label
var _obj_body: Label
var _prep_panel: PanelContainer
var _prep_preset_row: HBoxContainer
var _prep_list_box: VBoxContainer
var _bottom_box: VBoxContainer
var _toast_panel: PanelContainer
var _toast_lbl: Label
var _perf_lbl: Label
var _help_panel: PanelContainer
var _pause_panel: PanelContainer
var _menu_panel: ColorRect
var _pause_std_btns: Array[Button] = []
var _pause_abandon: Button
var _end_std_btns: Array[Button] = []
var _end_ret: Button
var _end_panel: ColorRect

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
var _prep_btns := {}

var _group_cards := {}
var _gait_btn: Button
var _form_btn: Button
var _disengage_btn: Button

var _end_title: Label
var _end_icons: Array[TextureRect] = []
var _end_rewards: Label
var _end_story: Label
var _end_roster: Label

var _selected_menu_scenario := "convoy_ambush"
var _menu_sc_btns := {}
var _menu_brief_lbl: Label

var _toast_t := 0.0
var _show_perf := false
var _last_hud_t := 0.0
var _card_style_sel: StyleBoxFlat
var _card_style_norm: StyleBoxFlat
var _card_style_warn: StyleBoxFlat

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
	_card_style_warn = _panel_style(Color(0.20, 0.09, 0.08, 0.92), Color(0.90, 0.38, 0.30, 0.92), 8, 5)

	_build_top_bar()
	_build_objective_panel()
	_build_prep_drawer()
	_build_bottom_dock()
	_build_toast_and_perf()
	_build_help_modal()
	_build_pause_modal()
	_build_end_screen()
	_build_main_menu(map)

func _load_font(path: String) -> Font:
	if ResourceLoader.exists(path):
		return load(path)
	return ThemeDB.fallback_font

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

# ─────────────────────────── 1. Top Bar & Live Objective Tracker ───────────────────────────

func _build_top_bar() -> void:
	_top_bar = PanelContainer.new()
	_top_bar.add_theme_stylebox_override("panel", _panel_style(Color(0.075, 0.07, 0.06, 0.88), Color(0.46, 0.38, 0.25, 0.85), 14, 6))
	_top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_bar.offset_left = 12; _top_bar.offset_right = -12
	_top_bar.offset_top = 10; _top_bar.offset_bottom = 52
	_root.add_child(_top_bar)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	_top_bar.add_child(hb)

	_phase_lbl = _make_lbl("PREPARATION", 15, Color(0.96, 0.82, 0.42), true)
	hb.add_child(_phase_lbl)

	_pause_btn = Button.new(); _pause_btn.text = "Pause (Space)"; _style_btn(_pause_btn)
	_pause_btn.pressed.connect(func() -> void: pause_toggled.emit()); hb.add_child(_pause_btn)

	_speed_btn = Button.new(); _speed_btn.text = "1.0x"; _style_btn(_speed_btn)
	_speed_btn.pressed.connect(func() -> void: speed_cycled.emit()); hb.add_child(_speed_btn)

	var sp1 := Control.new(); sp1.size_flags_horizontal = Control.SIZE_EXPAND_FILL; hb.add_child(sp1)

	var prov_box := HBoxContainer.new()
	prov_box.add_theme_constant_override("separation", 4)
	hb.add_child(prov_box)
	prov_box.add_child(_make_lbl("SPOILS", 12, Color(0.84, 0.76, 0.56), true))
	_supply_icons.clear()
	for _i in 6:
		var tr := TextureRect.new()
		tr.texture = bundle_tex
		tr.custom_minimum_size = Vector2(20, 18)
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.modulate = Color(0.35, 0.32, 0.28, 0.45)
		prov_box.add_child(tr)
		_supply_icons.append(tr)
	_supply_lbl = _make_lbl("0/6", 14, Color(0.98, 0.84, 0.38), false, true)
	prov_box.add_child(_supply_lbl)

	hb.add_child(VSeparator.new())
	_lus_lbl = _make_lbl("Lusitanians: 25/25", 14, Color(0.62, 0.90, 0.64), false, true); hb.add_child(_lus_lbl)
	_rom_lbl = _make_lbl("Romans: 50/50", 14, Color(0.94, 0.56, 0.48), false, true); hb.add_child(_rom_lbl)

	var sp2 := Control.new(); sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL; hb.add_child(sp2)

	_ambush_btn = Button.new(); _ambush_btn.text = "Spring Ambush (B)"; _style_btn(_ambush_btn, true)
	_ambush_btn.pressed.connect(func() -> void: spring_ambush_clicked.emit()); hb.add_child(_ambush_btn)

	_end_raid_btn = Button.new(); _end_raid_btn.text = "End Battle"; _style_btn(_end_raid_btn)
	_end_raid_btn.pressed.connect(func() -> void: end_raid_clicked.emit()); hb.add_child(_end_raid_btn)

	var help_btn := Button.new(); help_btn.text = "Controls (F1)"; _style_btn(help_btn)
	help_btn.pressed.connect(func() -> void: toggle_help()); hb.add_child(help_btn)

func _build_objective_panel() -> void:
	_obj_panel = PanelContainer.new()
	_obj_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.07, 0.068, 0.058, 0.82), Color(0.45, 0.38, 0.24, 0.75), 10, 6))
	_obj_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_obj_panel.offset_left = 12; _obj_panel.offset_right = 310
	_obj_panel.offset_top = 60; _obj_panel.offset_bottom = 148
	_obj_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_obj_panel)

	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 2)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_obj_panel.add_child(vb)
	_obj_title = _make_lbl("EAGLES' ROAD", 13, Color(0.96, 0.84, 0.44), true)
	_obj_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_obj_title)
	_obj_body = _make_lbl("", 13, Color(0.88, 0.85, 0.76))
	_obj_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_obj_body)

# ─────────────────────────── 2. Dynamic Per-Scenario Preparation Drawer ───────────────────────────

func _build_prep_drawer() -> void:
	_prep_panel = PanelContainer.new()
	_prep_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.075, 0.07, 0.06, 0.91), Color(0.56, 0.46, 0.28, 0.90), 12, 10))
	_prep_panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_prep_panel.offset_left = -318; _prep_panel.offset_right = -12
	_prep_panel.offset_top = 62; _prep_panel.offset_bottom = -16
	_root.add_child(_prep_panel)

	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 6)
	_prep_panel.add_child(vb)

	vb.add_child(_make_lbl("TACTICAL PREPARATION", 15, Color(0.96, 0.84, 0.46), true))
	_budget_lbl = _make_lbl("Budget: 5 / 5 pts  ·  Slots: 0 / 3", 14, Color(0.86, 0.82, 0.72), false, true)
	vb.add_child(_budget_lbl)

	_prep_preset_row = HBoxContainer.new()
	_prep_preset_row.add_theme_constant_override("separation", 4)
	vb.add_child(_prep_preset_row)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(sc)

	_prep_list_box = VBoxContainer.new()
	_prep_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_prep_list_box.add_theme_constant_override("separation", 4)
	sc.add_child(_prep_list_box)

	var hint := _make_lbl("Tip: Select squads (1–5) & right-click to reposition. Tab switches Shield Wall / Wedge / Skirmish.", 12, Color(0.78, 0.74, 0.62))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(hint)

	var go_btn := Button.new()
	go_btn.text = "BEGIN BATTLE  (Enter)"
	go_btn.custom_minimum_size = Vector2(0, 38)
	_style_btn(go_btn, true)
	go_btn.add_theme_font_override("font", font_title)
	go_btn.add_theme_font_size_override("font_size", 15)
	go_btn.pressed.connect(func() -> void: start_ambush_clicked.emit())
	vb.add_child(go_btn)

func rebuild_prep_drawer(scenario: Dictionary, planner: G4Planner2D) -> void:
	for ch in _prep_preset_row.get_children(): ch.queue_free()
	for ch in _prep_list_box.get_children(): ch.queue_free()
	_prep_btns.clear()

	for pr: Dictionary in scenario.get("presets", []):
		var pb := Button.new()
		pb.text = str(pr["name"])
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_btn(pb)
		pb.add_theme_font_size_override("font_size", 12)
		var ids: Array = pr["ids"]
		pb.pressed.connect(func() -> void: preset_clicked.emit(ids))
		_prep_preset_row.add_child(pb)

	for anc: Dictionary in planner.anchors:
		var aid := str(anc["id"])
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.text = "[%dpt] %s" % [int(anc["cost"]), anc["name"]]
		btn.tooltip_text = str(anc["desc"])
		_style_btn(btn)
		btn.add_theme_font_size_override("font_size", 13)
		btn.pressed.connect(func() -> void: prep_toggled.emit(aid))
		_prep_list_box.add_child(btn)
		var dl := _make_lbl("  " + str(anc["desc"]), 12, Color(0.72, 0.69, 0.62))
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_prep_list_box.add_child(dl)
		_prep_btns[aid] = btn

# ─────────────────────────── 3. Bottom Dock (Squad Cards with Morale & Fatigue + Disengage) ───────────────────────────

func _build_bottom_dock() -> void:
	_bottom_box = VBoxContainer.new()
	_bottom_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_bottom_box.offset_left = 12; _bottom_box.offset_right = 920
	_bottom_box.offset_top = -138; _bottom_box.offset_bottom = -12
	_bottom_box.add_theme_constant_override("separation", 6)
	_bottom_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_bottom_box)

	var ord_row := HBoxContainer.new()
	ord_row.add_theme_constant_override("separation", 6)
	_bottom_box.add_child(ord_row)

	var all_b := Button.new(); all_b.text = "All (6)"; _style_btn(all_b)
	all_b.pressed.connect(func() -> void: select_all_clicked.emit()); ord_row.add_child(all_b)

	var hold_b := Button.new(); hold_b.text = "Hold (H)"; _style_btn(hold_b)
	hold_b.pressed.connect(func() -> void: hold_clicked.emit()); ord_row.add_child(hold_b)

	_disengage_btn = Button.new(); _disengage_btn.text = "Disengage (E)"; _style_btn(_disengage_btn)
	_disengage_btn.tooltip_text = "Break melee lock cleanly with a dust cloud & sprint burst!"
	_disengage_btn.pressed.connect(func() -> void: disengage_clicked.emit()); ord_row.add_child(_disengage_btn)

	var ret_b := Button.new(); ret_b.text = "Withdraw (R)"; _style_btn(ret_b, true)
	ret_b.pressed.connect(func() -> void: withdraw_clicked.emit()); ord_row.add_child(ret_b)

	var can_b := Button.new(); can_b.text = "Cancel (X)"; _style_btn(can_b)
	can_b.pressed.connect(func() -> void: cancel_clicked.emit()); ord_row.add_child(can_b)

	_gait_btn = Button.new(); _gait_btn.text = "Gait: Walk (G)"; _style_btn(_gait_btn)
	_gait_btn.pressed.connect(func() -> void: toggle_gait_clicked.emit()); ord_row.add_child(_gait_btn)

	_form_btn = Button.new(); _form_btn.text = "Form: Shield Wall (Tab)"; _style_btn(_form_btn)
	_form_btn.pressed.connect(func() -> void: cycle_formation_clicked.emit()); ord_row.add_child(_form_btn)

	var cards_row := HBoxContainer.new()
	cards_row.add_theme_constant_override("separation", 8)
	_bottom_box.add_child(cards_row)
	_group_cards.clear()
	for i in 5:
		var gid := i + 1
		var pc := PanelContainer.new()
		pc.custom_minimum_size = Vector2(168, 86)
		pc.add_theme_stylebox_override("panel", _card_style_norm)
		pc.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				group_card_clicked.emit(gid, Input.is_key_pressed(KEY_SHIFT))
		)
		cards_row.add_child(pc)

		var cv := VBoxContainer.new(); cv.add_theme_constant_override("separation", 2)
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE; pc.add_child(cv)

		var top_h := HBoxContainer.new(); top_h.mouse_filter = Control.MOUSE_FILTER_IGNORE; cv.add_child(top_h)
		var t_lbl := _make_lbl("%d · Squad" % gid, 14, Color(0.95, 0.90, 0.78), false, true)
		t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE; top_h.add_child(t_lbl)
		var cnt_lbl := _make_lbl("5/5", 13, Color(0.70, 0.90, 0.68), false, true)
		cnt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE; top_h.add_child(cnt_lbl)

		var role_lbl := _make_lbl("Warriors", 11, Color(0.74, 0.70, 0.62))
		role_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE; cv.add_child(role_lbl)

		var st_lbl := _make_lbl("Hidden", 12, Color(0.60, 0.88, 0.64), false, true)
		st_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE; cv.add_child(st_lbl)

		var mf_lbl := _make_lbl("Steady · Fresh", 11, Color(0.78, 0.82, 0.74))
		mf_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE; cv.add_child(mf_lbl)

		var bar := ProgressBar.new()
		bar.show_percentage = false; bar.custom_minimum_size = Vector2(0, 4)
		bar.max_value = 100.0; bar.value = 100.0; bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var fill_sb := StyleBoxFlat.new(); fill_sb.bg_color = Color(0.46, 0.78, 0.44); fill_sb.set_corner_radius_all(2)
		var bg_sb := StyleBoxFlat.new(); bg_sb.bg_color = Color(0.16, 0.14, 0.12); bg_sb.set_corner_radius_all(2)
		bar.add_theme_stylebox_override("fill", fill_sb); bar.add_theme_stylebox_override("background", bg_sb)
		cv.add_child(bar)

		_group_cards[gid] = {"panel": pc, "title": t_lbl, "cnt": cnt_lbl, "role": role_lbl, "status": st_lbl, "mf": mf_lbl, "bar": bar}

# ─────────────────────────── 4. Toast, Help, Pause, P4 Aftermath & 3-Scenario Menu ───────────────────────────

func _build_toast_and_perf() -> void:
	_toast_panel = PanelContainer.new()
	_toast_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.10, 0.08, 0.06, 0.90), Color(0.72, 0.58, 0.30, 0.90), 16, 6))
	_toast_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_panel.offset_left = -280; _toast_panel.offset_right = 280
	_toast_panel.offset_top = 60; _toast_panel.offset_bottom = 94
	_toast_panel.visible = false; _toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_toast_panel)

	_toast_lbl = _make_lbl("", 14, Color(0.98, 0.90, 0.62), false, true)
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_panel.add_child(_toast_lbl)

	_perf_lbl = _make_lbl("", 12, Color(0.84, 0.92, 0.74))
	_perf_lbl.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_perf_lbl.offset_left = -260; _perf_lbl.offset_right = -14
	_perf_lbl.offset_top = -34; _perf_lbl.offset_bottom = -10
	_perf_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_perf_lbl.visible = false
	_root.add_child(_perf_lbl)

func _build_help_modal() -> void:
	_help_panel = PanelContainer.new()
	_help_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.07, 0.065, 0.055, 0.95), Color(0.68, 0.55, 0.30, 0.92), 20, 16))
	_help_panel.set_anchors_preset(Control.PRESET_CENTER)
	_help_panel.offset_left = -310; _help_panel.offset_right = 310
	_help_panel.offset_top = -245; _help_panel.offset_bottom = 245
	_help_panel.visible = false
	_root.add_child(_help_panel)

	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 8)
	_help_panel.add_child(vb)
	vb.add_child(_make_lbl("TACTICAL CONTROLS & V2 MECHANICS", 18, Color(0.96, 0.84, 0.44), true))
	var txt := (
		"• Left-Click / Drag Box / 1–5 / 6: Select one, multiple, or all squads\n"
		+ "• Right-Click: Move, Attack Roman, Raid Cart/Cache, Free Captives, or Withdraw\n"
		+ "• Right-Drag / Ctrl+Right-Click: Live formation facing preview / Waypoint queue\n"
		+ "• Tab (Formations): Shield Wall (holds passes), Wedge Charge (breaks shields),\n"
		+ "  Loose Skirmish (fast, low fatigue, dodges ranged fire)\n"
		+ "• B: Spring Ambush Signal → later sounds Viriato's Carnyx Rally (+Morale/+Stamina)\n"
		+ "• E: Disengage — breaks melee glue cleanly with a dust cloud & sprint burst!\n"
		+ "• H / R / X / G: Hold / Withdraw / Cancel / Walk–Run · Space: Tactical Pause\n"
		+ "• Slaying a Roman Centurion (gold ring) or flanking shatters enemy morale!"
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
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; vb.add_child(tl)

	var b1 := Button.new(); b1.text = "Resume"; _style_btn(b1, true)
	b1.pressed.connect(func() -> void: _pause_panel.visible = false; resume_clicked.emit()); vb.add_child(b1)
	var b2 := Button.new(); b2.text = "Restart Encounter"; _style_btn(b2); _pause_std_btns.append(b2)
	b2.pressed.connect(func() -> void: _pause_panel.visible = false; replay_clicked.emit(false)); vb.add_child(b2)
	var b3 := Button.new(); b3.text = "Select Scenario"; _style_btn(b3); _pause_std_btns.append(b3)
	b3.pressed.connect(func() -> void: _pause_panel.visible = false; show_menu(true)); vb.add_child(b3)
	var b4 := Button.new(); b4.text = "Quit"; _style_btn(b4, false, true)
	b4.pressed.connect(func() -> void: quit_clicked.emit()); vb.add_child(b4); _pause_std_btns.append(b4)
	_pause_abandon = Button.new(); _pause_abandon.text = "Break off the fight (withdraw)"; _style_btn(_pause_abandon, false, true)
	_pause_abandon.pressed.connect(func() -> void: _pause_panel.visible = false; campaign_abandon_clicked.emit())
	_pause_abandon.visible = false
	vb.add_child(_pause_abandon)

func _build_end_screen() -> void:
	_end_panel = ColorRect.new()
	_end_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_panel.color = Color(0.04, 0.035, 0.03, 0.78)
	_end_panel.visible = false
	_root.add_child(_end_panel)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _panel_style(Color(0.075, 0.07, 0.06, 0.97), Color(0.74, 0.60, 0.32, 0.95), 26, 20))
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.offset_left = -380; card.offset_right = 380
	card.offset_top = -295; card.offset_bottom = 295
	_end_panel.add_child(card)

	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	_end_title = _make_lbl("VICTORY", 23, Color(0.96, 0.84, 0.44), true)
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_end_title)

	var ico_row := HBoxContainer.new()
	ico_row.alignment = BoxContainer.ALIGNMENT_CENTER
	ico_row.add_theme_constant_override("separation", 8)
	vb.add_child(ico_row)
	_end_icons.clear()
	for _i in 6:
		var tr := TextureRect.new()
		tr.texture = bundle_tex; tr.custom_minimum_size = Vector2(30, 26)
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ico_row.add_child(tr); _end_icons.append(tr)

	_end_story = _make_lbl("", 14, Color(0.86, 0.80, 0.68))
	_end_story.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_end_story)

	_end_rewards = _make_lbl("", 14, Color(0.94, 0.88, 0.74), false, true)
	_end_rewards.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_end_rewards)

	vb.add_child(_make_lbl("WARBAND LEDGER (EXPERIENCE & CONSEQUENCES)", 13, Color(0.86, 0.76, 0.52), true))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(sc)
	_end_roster = _make_lbl("", 13, Color(0.84, 0.82, 0.74))
	_end_roster.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_end_roster)

	var br := HBoxContainer.new()
	br.alignment = BoxContainer.ALIGNMENT_CENTER
	br.add_theme_constant_override("separation", 10)
	vb.add_child(br)
	_end_ret = Button.new(); _end_ret.text = "Return to the campaign"; _style_btn(_end_ret, true)
	_end_ret.pressed.connect(func() -> void: _end_panel.visible = false; campaign_return_clicked.emit())
	_end_ret.visible = false
	br.add_child(_end_ret)
	var r1 := Button.new(); r1.text = "Replay (Same Seed)"; _style_btn(r1, true); _end_std_btns.append(r1)
	r1.pressed.connect(func() -> void: _end_panel.visible = false; replay_clicked.emit(false)); br.add_child(r1)
	var r2 := Button.new(); r2.text = "New Seed"; _style_btn(r2); _end_std_btns.append(r2)
	r2.pressed.connect(func() -> void: _end_panel.visible = false; replay_clicked.emit(true)); br.add_child(r2)
	var r3 := Button.new(); r3.text = "Next Encounter"; _style_btn(r3, true); _end_std_btns.append(r3)
	r3.pressed.connect(func() -> void: _end_panel.visible = false; next_scenario_clicked.emit()); br.add_child(r3)
	var r4 := Button.new(); r4.text = "Scenarios Menu"; _style_btn(r4); _end_std_btns.append(r4)
	r4.pressed.connect(func() -> void: _end_panel.visible = false; show_menu(true)); br.add_child(r4)

func _build_main_menu(map: EaglesRoadMap) -> void:
	_menu_panel = ColorRect.new()
	_menu_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_panel.color = Color(0.04, 0.035, 0.03, 0.56)
	_root.add_child(_menu_panel)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _panel_style(Color(0.075, 0.07, 0.06, 0.95), Color(0.74, 0.60, 0.32, 0.95), 32, 24))
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.offset_left = -345; card.offset_right = 345
	card.offset_top = -225; card.offset_bottom = 225
	_menu_panel.add_child(card)

	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	var t1 := _make_lbl("SENTINEL", 30, Color(0.96, 0.84, 0.44), true)
	t1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; vb.add_child(t1)
	var t2 := _make_lbl("TACTICAL GAMEPLAY & GAME FEEL V2  ·  147 BC", 14, Color(0.84, 0.78, 0.64), true)
	t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; vb.add_child(t2)

	vb.add_child(_make_lbl("SELECT ENCOUNTER TYPE", 13, Color(0.88, 0.78, 0.54), true))
	var srow := HBoxContainer.new(); srow.add_theme_constant_override("separation", 8); vb.add_child(srow)
	_menu_sc_btns.clear()
	var sc_defs := [
		{"id": "convoy_ambush", "label": "1. Convoy Ambush\nEagles' Road"},
		{"id": "village_defense", "label": "2. Village Defense\nCastro da Serra"},
		{"id": "outpost_raid", "label": "3. Outpost Raid\nCastra Minora"},
	]
	for sd: Dictionary in sc_defs:
		var sid := str(sd["id"])
		var b := Button.new()
		b.text = str(sd["label"])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 56)
		b.pressed.connect(func() -> void: _select_menu_scenario(sid, map))
		srow.add_child(b)
		_menu_sc_btns[sid] = b

	_menu_brief_lbl = _make_lbl("", 14, Color(0.88, 0.84, 0.74))
	_menu_brief_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu_brief_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_menu_brief_lbl.custom_minimum_size = Vector2(0, 62)
	vb.add_child(_menu_brief_lbl)

	_select_menu_scenario("convoy_ambush", map)

	var play_b := Button.new()
	play_b.text = "LAUNCH ENCOUNTER"
	play_b.custom_minimum_size = Vector2(0, 44)
	_style_btn(play_b, true)
	play_b.add_theme_font_override("font", font_title)
	play_b.add_theme_font_size_override("font_size", 16)
	play_b.pressed.connect(func() -> void: show_menu(false); scenario_play_clicked.emit(_selected_menu_scenario))
	vb.add_child(play_b)

	var quit_b := Button.new(); quit_b.text = "Quit"; _style_btn(quit_b)
	quit_b.pressed.connect(func() -> void: quit_clicked.emit()); vb.add_child(quit_b)

func _select_menu_scenario(sid: String, map: EaglesRoadMap) -> void:
	_selected_menu_scenario = sid
	for k in _menu_sc_btns:
		_style_btn(_menu_sc_btns[k], str(k) == sid)
	var sc := ScenarioConfig2D.get_scenario(sid, map)
	_menu_brief_lbl.text = "%s\n%s" % [str(sc["title"]), str(sc["briefing"])]

# ─────────────────────────── Public API ───────────────────────────

## Inside the campaign the scenario picker, replay and "next encounter" do not exist: a battle is one encounter of
## the world, and its end returns to the map.
func set_campaign_mode(on: bool) -> void:
	for b in _pause_std_btns:
		(b as Button).visible = not on
	for b in _end_std_btns:
		(b as Button).visible = not on
	_pause_abandon.visible = on
	_end_ret.visible = on

func show_menu(on: bool) -> void:
	_menu_panel.visible = on
	_top_bar.visible = not on
	_obj_panel.visible = not on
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

func hide_end_screen() -> void:
	_end_panel.visible = false
	_pause_panel.visible = false
	_last_hud_t = 1.0

func show_end_screen(res: Dictionary) -> void:
	_end_panel.visible = true
	_prep_panel.visible = false
	var verdict := str(res.get("verdict", "BATTLE ENDED"))
	_end_title.text = verdict
	var code := str(res.get("outcome_code", "partial"))
	if code in ["decisive_victory", "victory"]:
		_end_title.add_theme_color_override("font_color", Color(0.98, 0.84, 0.38))
	elif code == "defeat":
		_end_title.add_theme_color_override("font_color", Color(0.92, 0.38, 0.32))
	else:
		_end_title.add_theme_color_override("font_color", Color(0.84, 0.86, 0.72))

	var rw: Dictionary = res.get("rewards", {})
	var wp: Dictionary = rw.get("weapons_captured", {})
	var eq: Dictionary = rw.get("equipment_recovered", {})
	var rep: Dictionary = rw.get("reputation", {})
	var tel: Dictionary = res.get("tactical_telemetry", {})

	var lit_n := clampi(int(rw.get("provisions", 0)) + int(rw.get("prisoners_freed", 0)) + int(rw.get("buildings_saved", 0)), 0, 6)
	for i in _end_icons.size():
		_end_icons[i].modulate = Color.WHITE if i < lit_n else Color(0.32, 0.30, 0.28, 0.35)

	_end_story.text = str(res.get("consequence", ""))
	_end_rewards.text = (
		"Provisions: %d   ·   Weapons Captured: %d (%d gladii, %d scuta, %d pila)   ·   Mail/Helms: %d / %d\n"
		+ "Prisoners Freed: %d   ·   Villagers Saved: %d   ·   Clan Renown: %+d   ·   Roman Heat: +%d\n"
		+ "Survivors: %d/%d (%d Wounded, %d Fallen, %d Leveled Up)   ·   Flank Crits: %d   ·   Blocks: %d   ·   Routs: %d"
	) % [
		int(rw.get("provisions", 0)), int(wp.get("total", 0)), int(wp.get("gladii", 0)), int(wp.get("scuta", 0)), int(wp.get("pila", 0)),
		int(eq.get("iron_mail", 0)), int(eq.get("helmets", 0)),
		int(rw.get("prisoners_freed", 0)), int(rw.get("villagers_saved", 0)),
		int(rep.get("clan_renown", 0)), int(rep.get("roman_heat", 0)),
		int(res.get("lus_alive", 0)), int(res.get("lus_total", 25)), int(res.get("lus_wounded", 0)), int(res.get("lus_dead", 0)), int(rw.get("warriors_leveled", 0)),
		int(tel.get("flank_crits", 0)), int(tel.get("shield_blocks", 0)), int(tel.get("enemy_routs", 0)),
	]

	if res.has("campaign_text"):
		_end_rewards.text = str(res["campaign_text"])   # what the campaign will really apply, not the prototype's own tallies
	var lines: PackedStringArray = PackedStringArray()
	for w: Dictionary in res.get("roster_aftermath", []):
		var tag := str(w["status"]).to_upper()
		var lvl := "  [LVL UP -> %s!]" % str(w["veterancy"]) if bool(w.get("leveled_up", false)) else ""
		lines.append("• %-10s (%-6s · %-9s) — %-9s · %d kills · +%d XP%s" % [
			str(w["name"]), str(w["squad"]), str(w["role"]), tag, int(w["kills"]), int(w["xp_gained"]), lvl
		])
	_end_roster.text = "\n".join(lines)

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
		_perf_lbl.text = "%d FPS (%.1f ms) · %d draw calls" % [fps, ms, dc]

	if _menu_panel.visible:
		return

	# Throttle heavy FreeType label re-shaping to 10Hz for rock-solid 100+ FPS on GTX 1060
	if _last_hud_t < 0.10 and sim.mode == "battle":
		return
	_last_hud_t = 0.0

	_prep_panel.visible = (sim.mode == "prep")
	_obj_title.text = str(sim.scenario.get("title", "SENTINEL")).to_upper()
	_obj_body.text = "\n".join(sim.objective_summary_lines())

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
		_phase_lbl.text = "BATTLE LIVE · %02d:%02d" % [int(sim.sim_time) / 60, int(sim.sim_time) % 60]
		_phase_lbl.add_theme_color_override("font_color", Color(0.96, 0.56, 0.42))

	_pause_btn.text = "Resume (Space)" if paused else "Pause (Space)"
	_speed_btn.text = "%.1fx" % sim_speed
	if not sim.signal_used:
		_ambush_btn.text = "Ambush Signal (B)"
		_ambush_btn.disabled = (sim.mode != "battle")
	else:
		_ambush_btn.text = "Carnyx Rally (B)" if sim.rally_cd <= 0.1 else "Rally (%.0fs)" % sim.rally_cd
		_ambush_btn.disabled = (sim.mode != "battle" or sim.rally_cd > 0.1 or not bool(sim.stats.get("viriato_alive", true)))
	_end_raid_btn.disabled = (sim.mode != "battle")

	var sup := int(sim.stats.get("supplies_secured", 0)) + int(sim.stats.get("arms_secured", 0))
	var carried := 0
	var lus_standing := 0
	for g in sim.lus_groups:
		lus_standing += g.alive_count()
		carried += g.carrying_count()
	var rom_standing := 0
	for rg in sim.rom_groups:
		if rg.spawned: rom_standing += rg.alive_count()
		else: rom_standing += rg.start_count

	for i in _supply_icons.size():
		if i < sup: _supply_icons[i].modulate = Color.WHITE
		elif i < sup + carried: _supply_icons[i].modulate = Color(0.98, 0.86, 0.42, 0.82)
		else: _supply_icons[i].modulate = Color(0.35, 0.32, 0.28, 0.40)
	_supply_lbl.text = "%d%s" % [sup, (" (+%d)" % carried) if carried > 0 else ""]
	_lus_lbl.text = "Lusitanians: %d/%d" % [lus_standing + int(sim.stats.get("lus_extracted", 0)), int(sim.stats.get("lus_total", 25))]
	_rom_lbl.text = "Romans: %d/%d" % [rom_standing, int(sim.stats.get("rom_total", 50))]

	if _prep_panel.visible:
		_budget_lbl.text = "Budget: %d / %d pts  ·  Slots: %d / %d" % [planner.remaining(), G4Planner2D.BUDGET, planner.count(), G4Planner2D.MAX_ITEMS]
		for aid in _prep_btns:
			var btn: Button = _prep_btns[aid]
			var anc := planner.find_anchor(str(aid))
			if anc.is_empty(): continue
			var sel := planner.is_selected(str(aid))
			btn.text = ("%s[%dpt] %s" % ["[OK] " if sel else "", int(anc["cost"]), anc["name"]])
			_style_btn(btn, sel)
			btn.add_theme_font_size_override("font_size", 13)

	for cid in _group_cards:   # a campaign company may field fewer than five squads
		(_group_cards[cid]["panel"] as PanelContainer).visible = sim.lus_groups.any(func(lg): return lg.id == cid)
	var any_run := false
	var first_form := Formation2D.FormationType.LINE
	var has_sel := false
	var any_disengage_ok := false
	for g in sim.lus_groups:
		if not _group_cards.has(g.id): continue
		var d: Dictionary = _group_cards[g.id]
		var pc: PanelContainer = d["panel"]
		var want_sb := _card_style_sel if g.selected else (_card_style_warn if (g.morale < 38.0 or g.outnumbered) and g.alive_count() > 0 else _card_style_norm)
		if pc.get_theme_stylebox("panel") != want_sb:
			pc.add_theme_stylebox_override("panel", want_sb)

		var alive := g.alive_count()
		var cc := g.carrying_count()
		d["title"].text = "%d · %s" % [g.key, g.name]
		d["cnt"].text = "%d/%d%s" % [alive, g.start_count, (" +%d" % cc) if cc > 0 else ""]
		d["role"].text = "%s · %s" % [g.role_label, Formation2D.formation_name(g.formation)]
		var st := g.status_text()
		if g.gait_run and alive > 0: st += " · RUN"
		d["status"].text = st
		if alive == 0:
			d["status"].add_theme_color_override("font_color", Color(0.60, 0.88, 0.64) if g.extracted_count() > 0 else Color(0.75, 0.38, 0.34))
			d["mf"].text = "—"
		else:
			var mf := "%s · %s" % [g.morale_label(), g.fatigue_label()]
			if g.outnumbered: mf += " · OUTNUM!"
			d["mf"].text = mf
			d["mf"].add_theme_color_override("font_color", Color(0.96, 0.50, 0.40) if (g.morale < 42.0 or g.outnumbered or g.avg_stamina() < 28.0) else Color(0.76, 0.82, 0.72))
			if g.hidden: d["status"].add_theme_color_override("font_color", Color(0.58, 0.88, 0.64))
			elif g.phase == "attack": d["status"].add_theme_color_override("font_color", Color(0.94, 0.50, 0.40))
			elif g.phase == "loot": d["status"].add_theme_color_override("font_color", Color(0.98, 0.82, 0.34))
			else: d["status"].add_theme_color_override("font_color", Color(0.92, 0.86, 0.70))

		var hp_sum := 0.0; var hp_max := 0.0
		for m in g.members:
			hp_max += m.max_hp
			if m.alive: hp_sum += m.hp
		d["bar"].value = (hp_sum / maxf(hp_max, 1.0)) * 100.0

		if g.selected:
			if not has_sel:
				has_sel = true; first_form = g.formation
			if g.gait_run: any_run = true
			if g.disengage_cd <= 0.1 and alive > 0: any_disengage_ok = true

	_gait_btn.text = "Gait: %s (G)" % ("Run" if any_run else "Walk")
	_form_btn.text = "Form: %s (Tab)" % Formation2D.formation_name(first_form)
	_form_btn.tooltip_text = str(Formation2D.formation_mods(first_form)["short_desc"])
	_disengage_btn.disabled = (sim.mode != "battle" or not any_disengage_ok)
