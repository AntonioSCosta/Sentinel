class_name TacticalPresentation
extends CanvasLayer
## Tactical presentation layer: grounded 3D formation previews, destination markers,
## orientation arrows, dashed paths, inaccessible-terrain indicators, and an
## understated Mount & Blade / Total War / Manor Lords / Bad North inspired HUD.

const GOLD := Color(0.98, 0.84, 0.42)
const PAPER := Color(0.93, 0.89, 0.80)
const MUTED := Color(0.76, 0.72, 0.64)
const SAGE := Color(0.58, 0.88, 0.56)
const AMBER := Color(0.96, 0.64, 0.32)
const CRIMSON := Color(0.92, 0.30, 0.24)
const UMBER_BG := Color(0.06, 0.05, 0.04)

class MarqueeDraw extends Control:
	var active := false
	var rect := Rect2()

	func _draw() -> void:
		if not active:
			return
		var r := rect.abs()
		draw_rect(r, Color(1.0, 0.86, 0.42, 0.12), true)
		draw_rect(r, Color(1.0, 0.86, 0.42, 0.85), false, 1.5)

var lab: Node
var terrain: Terrain
var cam: Camera3D
var font: FontFile
var title_font: FontFile

var overlay: Control
var marquee_view: MarqueeDraw

var top_plate: PanelContainer
var mode_label: Label
var sel_label: Label
var toast_plate: PanelContainer
var toast_label: Label
var _toast_t := 0.0

var clock_label: Label
var help_btn: Button
var help_plate: PanelContainer

var card_row: HBoxContainer
var cmd_bar: HBoxContainer
var cards := {}           # GroupState -> dict
var cmd_buttons := {}     # String -> Button

var third_bar: PanelContainer
var third_label: Label
var third_reticle: ColorRect

var tip_plate: PanelContainer
var tip_title: Label
var tip_sub: Label

var group_tags := {}      # GroupState -> Label
var dest_tags := {}       # GroupState -> Label
var hero_tag: Label

var _mesh_gold: MeshInstance3D
var _mesh_sage: MeshInstance3D
var _mesh_amber: MeshInstance3D
var _mesh_red: MeshInstance3D
var _mesh_muted: MeshInstance3D
var _world_root: Node3D
var paused := false

func setup(p_lab: Node, p_world_parent: Node3D, p_terrain: Terrain, p_cam: Camera3D) -> void:
	lab = p_lab
	terrain = p_terrain
	cam = p_cam
	font = load("res://assets/fonts/eb-garamond-latin-400-normal.woff2") as FontFile
	title_font = load("res://assets/fonts/cinzel-latin-700-normal.woff2") as FontFile

	_world_root = Node3D.new()
	_world_root.name = "TacticalOverlays"
	p_world_parent.add_child(_world_root)
	_mesh_gold = _make_world_mesh("OverlayGold", Color(1.0, 0.86, 0.42, 0.86), 3)
	_mesh_sage = _make_world_mesh("OverlaySage", Color(0.58, 0.88, 0.56, 0.82), 3)
	_mesh_amber = _make_world_mesh("OverlayAmber", Color(0.96, 0.62, 0.30, 0.86), 3)
	_mesh_red = _make_world_mesh("OverlayRed", Color(0.92, 0.30, 0.24, 0.90), 4)
	_mesh_muted = _make_world_mesh("OverlayMuted", Color(0.86, 0.82, 0.72, 0.45), 2)

	_build_ui()

func _make_world_mesh(nm: String, col: Color, prio: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = prio
	mat.albedo_color = col
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world_root.add_child(mi)
	return mi

func _plate(alpha := 0.54, pad := Vector2(12, 6), border := Color(1, 1, 1, 0.08)) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(UMBER_BG.r, UMBER_BG.g, UMBER_BG.b, alpha)
	sb.set_corner_radius_all(4)
	if border.a > 0.0:
		sb.border_color = border
		sb.set_border_width_all(1)
	sb.content_margin_left = pad.x
	sb.content_margin_right = pad.x
	sb.content_margin_top = pad.y
	sb.content_margin_bottom = pad.y
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

func _label(t: String, size: int, col: Color, f: FontFile = null, outline := 4) -> Label:
	var l := Label.new()
	l.text = t
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if f != null or font != null:
		l.add_theme_font_override("font", f if f != null else font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_constant_override("outline_size", outline)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	return l

func _cmd_btn(id: String, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 28)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.08, 0.07, 0.055, 0.68)
	normal.border_color = Color(0.75, 0.68, 0.52, 0.25)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(4)
	normal.content_margin_left = 10; normal.content_margin_right = 10
	normal.content_margin_top = 3; normal.content_margin_bottom = 3
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.15, 0.125, 0.09, 0.85)
	hover.border_color = GOLD
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	if font != null:
		b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_color_override("font_color", PAPER)
	b.add_theme_color_override("font_hover_color", GOLD)
	b.pressed.connect(cb)
	cmd_buttons[id] = b
	return b

func _build_ui() -> void:
	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay)

	marquee_view = MarqueeDraw.new()
	marquee_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	marquee_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(marquee_view)

	# Top-left minimal clock
	clock_label = _label("Tribola · Tactical Lab", 15, Color(0.88, 0.84, 0.76, 0.78))
	clock_label.position = Vector2(20, 14)
	add_child(clock_label)

	# Top-center mode & selection bar
	top_plate = _plate(0.56, Vector2(18, 6), Color(0.95, 0.82, 0.45, 0.24))
	top_plate.anchor_left = 0.5; top_plate.anchor_right = 0.5
	top_plate.grow_horizontal = Control.GROW_DIRECTION_BOTH
	top_plate.offset_top = 12
	var tv := HBoxContainer.new(); tv.add_theme_constant_override("separation", 14); tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mode_label = _label("TACTICAL COMMAND", 16, GOLD, title_font, 0)
	var sep := _label("·", 16, MUTED, null, 0)
	sel_label = _label("Select groups (1–3 or drag)", 16, PAPER, null, 0)
	tv.add_child(mode_label); tv.add_child(sep); tv.add_child(sel_label)
	top_plate.add_child(tv)
	add_child(top_plate)

	# Transient feedback toast right beneath top bar
	toast_plate = _plate(0.66, Vector2(16, 5), Color(1, 1, 1, 0.14))
	toast_plate.anchor_left = 0.5; toast_plate.anchor_right = 0.5
	toast_plate.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast_plate.offset_top = 52
	toast_label = _label("", 16, PAPER, null, 0)
	toast_plate.add_child(toast_label)
	toast_plate.visible = false
	add_child(toast_plate)

	# Top-right Help button + help panel
	help_btn = _cmd_btn("help", "Controls (F1)", func(): toggle_help())
	help_btn.anchor_left = 1.0; help_btn.anchor_right = 1.0
	help_btn.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	help_btn.offset_top = 12; help_btn.offset_right = -18
	add_child(help_btn)

	help_plate = _plate(0.84, Vector2(18, 12), Color(0.95, 0.82, 0.45, 0.28))
	help_plate.anchor_left = 1.0; help_plate.anchor_right = 1.0
	help_plate.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	help_plate.offset_top = 48; help_plate.offset_right = -18
	var help_txt := _label(
		"Selection\n"
		+ "  Left click fighter / card or 1–3 : Select group\n"
		+ "  Shift + click / 1–3 or Left drag box : Multi-select\n"
		+ "  4 / Ctrl+A : Select all   ·   Click empty / 0 : Deselect\n\n"
		+ "Orders (Tactical)\n"
		+ "  Right click ground : Move   ·   Double right click : Run\n"
		+ "  Right drag ground : Move & define group orientation\n"
		+ "  Ctrl + Right click/drag : Queue waypoint\n"
		+ "  H : Hold position   ·   F : Follow Viriato\n"
		+ "  R + click : Withdraw to position (R twice: auto fallback)\n"
		+ "  X / Backspace : Cancel orders   ·   G : Walk/Run   ·   Tab : Formation\n\n"
		+ "Camera & Viriato\n"
		+ "  V : Toggle Tactical Camera / Viriato 3rd Person\n"
		+ "  WASD / Middle drag : Pan   ·   Wheel : Zoom   ·   Q/E, Z/C : Rotate/Tilt\n"
		+ "  In 3rd Person: Left click = Move to aim · Right click / F = Follow Viriato",
		15, PAPER, null, 0
	)
	help_plate.add_child(help_txt)
	help_plate.visible = false
	add_child(help_plate)

	# Bottom-left group cards
	card_row = HBoxContainer.new()
	card_row.add_theme_constant_override("separation", 8)
	card_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_row.anchor_top = 1.0; card_row.anchor_bottom = 1.0
	card_row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	card_row.offset_left = 20; card_row.offset_bottom = -18
	add_child(card_row)

	# Compact command strip above cards
	cmd_bar = HBoxContainer.new()
	cmd_bar.add_theme_constant_override("separation", 6)
	cmd_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cmd_bar.anchor_top = 1.0; cmd_bar.anchor_bottom = 1.0
	cmd_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	cmd_bar.offset_left = 20; cmd_bar.offset_bottom = -102
	cmd_bar.add_child(_cmd_btn("all", "All (4)", func(): lab.select_all()))
	cmd_bar.add_child(_cmd_btn("hold", "Hold (H)", func(): lab.cmd_hold(false)))
	cmd_bar.add_child(_cmd_btn("follow", "Follow (F)", func(): lab.cmd_follow_viriato(false)))
	cmd_bar.add_child(_cmd_btn("retreat", "Withdraw (R)", func(): lab.input_ctrl.retreat_targeting = not lab.input_ctrl.retreat_targeting))
	cmd_bar.add_child(_cmd_btn("cancel", "Cancel (X)", func(): lab.cmd_cancel()))
	cmd_bar.add_child(_cmd_btn("pace", "Walk/Run (G)", func(): lab.cmd_toggle_pace()))
	cmd_bar.add_child(_cmd_btn("form", "Formation (Tab)", func(): lab.cmd_cycle_formation()))
	cmd_bar.add_child(_cmd_btn("viriato", "Viriato (V)", func(): lab.toggle_camera_mode()))
	add_child(cmd_bar)

	# Third-person subtle strip + center dot
	third_bar = _plate(0.55, Vector2(14, 5), Color(0.58, 0.88, 0.56, 0.35))
	third_bar.anchor_top = 1.0; third_bar.anchor_bottom = 1.0
	third_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	third_bar.offset_left = 20; third_bar.offset_bottom = -102
	third_label = _label("WASD Move · LMB Move to Aim · RMB / F Follow Viriato · H Hold · R Withdraw · X Cancel · V Tactical View", 15, PAPER, null, 0)
	third_bar.add_child(third_label)
	third_bar.visible = false
	add_child(third_bar)

	third_reticle = ColorRect.new()
	third_reticle.color = Color(1.0, 0.9, 0.55, 0.72)
	third_reticle.set_anchors_preset(Control.PRESET_CENTER)
	third_reticle.offset_left = -2; third_reticle.offset_right = 2
	third_reticle.offset_top = -2; third_reticle.offset_bottom = 2
	third_reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	third_reticle.visible = false
	add_child(third_reticle)

	# Cursor tooltip (only for inaccessible terrain or active drag preview)
	tip_plate = _plate(0.76, Vector2(10, 5), Color(0.92, 0.30, 0.24, 0.55))
	var tip_v := VBoxContainer.new(); tip_v.add_theme_constant_override("separation", 0); tip_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_title = _label("", 15, GOLD, title_font, 0)
	tip_sub = _label("", 14, PAPER, null, 0)
	tip_v.add_child(tip_title); tip_v.add_child(tip_sub)
	tip_plate.add_child(tip_v)
	tip_plate.visible = false
	add_child(tip_plate)

	hero_tag = _label("Viriato", 14, SAGE, title_font, 4)
	overlay.add_child(hero_tag)

func toggle_help() -> void:
	help_plate.visible = not help_plate.visible

func show_toast(text: String, tone := "info", secs := 2.8) -> void:
	toast_label.text = text
	var col := PAPER
	match tone:
		"ok": col = SAGE
		"warn": col = CRIMSON
		"info": col = GOLD
		"muted": col = MUTED
	toast_label.add_theme_color_override("font_color", col)
	toast_plate.visible = text != ""
	_toast_t = secs

func _ensure_card(g: GroupState) -> Dictionary:
	if cards.has(g):
		return cards[g]
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			lab.select_by_key(g.key, Input.is_key_pressed(KEY_SHIFT))
	)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 2); vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := HBoxContainer.new(); top.add_theme_constant_override("separation", 6); top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var key_lbl := _label(str(g.key), 18, GOLD, title_font, 0)
	var name_lbl := _label(g.name, 17, PAPER, null, 0)
	var gait_lbl := _label("WALK", 12, MUTED, null, 0)
	var cnt_lbl := _label("5/5", 16, PAPER, null, 0)
	cnt_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cnt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top.add_child(key_lbl); top.add_child(name_lbl); top.add_child(gait_lbl); top.add_child(cnt_lbl)

	var bar := ColorRect.new(); bar.custom_minimum_size = Vector2(0, 3); bar.color = Color(1, 1, 1, 0.12); bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := ColorRect.new(); fill.color = GOLD; fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.set_anchors_preset(Control.PRESET_FULL_RECT)
	bar.add_child(fill)

	var state_lbl := _label("Holding", 14, MUTED, null, 0)
	vb.add_child(top); vb.add_child(bar); vb.add_child(state_lbl)
	panel.add_child(vb)
	card_row.add_child(panel)
	var d := {"panel": panel, "name": name_lbl, "gait": gait_lbl, "count": cnt_lbl, "fill": fill, "state": state_lbl}
	cards[g] = d
	return d

func refresh(dt: float, groups: Array, selection: UnitSelection, input_ctrl: TacticalInput, viriato: TacticalUnit, sim_time: float) -> void:
	if _toast_t > 0.0:
		_toast_t -= dt
		if _toast_t <= 0.0:
			toast_plate.visible = false

	var third := input_ctrl.third_person_active
	cmd_bar.visible = not third
	third_bar.visible = third
	third_reticle.visible = third
	marquee_view.active = not third and input_ctrl.is_marquee_active()
	marquee_view.rect = input_ctrl.marquee_rect
	if marquee_view.active or marquee_view.visible:
		marquee_view.queue_redraw()

	var t := int(sim_time)
	clock_label.text = "Tribola · %d:%02d" % [t / 60, t % 60]
	mode_label.text = "VIRIATO · DIRECT CONTROL" if third else "TACTICAL COMMAND"
	mode_label.add_theme_color_override("font_color", SAGE if third else GOLD)

	var sel := selection.get_selected()
	if sel.is_empty():
		sel_label.text = "No group selected"
	else:
		var names := PackedStringArray()
		for g in sel:
			names.append(g.name)
		sel_label.text = "%s · %d fighters" % [", ".join(names), selection.total_fighters_selected()]

	# Update group cards
	for g: GroupState in groups:
		var c := _ensure_card(g)
		var is_sel: bool = g.selected
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.11, 0.095, 0.068, 0.78) if is_sel else Color(0.05, 0.045, 0.04, 0.50)
		sb.border_color = GOLD if is_sel else Color(1, 1, 1, 0.08)
		sb.set_border_width_all(2 if is_sel else 1)
		sb.set_corner_radius_all(5)
		sb.content_margin_left = 11; sb.content_margin_right = 11
		sb.content_margin_top = 6 if is_sel else 4; sb.content_margin_bottom = 6 if is_sel else 4
		var panel := c["panel"] as PanelContainer
		panel.add_theme_stylebox_override("panel", sb)
		panel.custom_minimum_size = Vector2(188 if is_sel else 160, 0)
		panel.modulate.a = 1.0 if is_sel else 0.84
		(c["name"] as Label).add_theme_color_override("font_color", GOLD if is_sel else PAPER)
		(c["count"] as Label).text = "%d/%d" % [g.count(), g.start_count]
		(c["fill"] as ColorRect).anchor_right = float(g.count()) / maxf(g.start_count, 1)
		var gl := c["gait"] as Label
		gl.text = "RUN" if g.gait_run else "WALK"
		gl.add_theme_color_override("font_color", AMBER if g.gait_run else MUTED)
		var sl := c["state"] as Label
		sl.text = g.status_label()
		var st_col := MUTED
		match g.phase:
			TacticalTypes.GroupPhase.MOVING, TacticalTypes.GroupPhase.REORGANIZING: st_col = GOLD
			TacticalTypes.GroupPhase.FOLLOWING: st_col = SAGE
			TacticalTypes.GroupPhase.RETREATING: st_col = AMBER
		sl.add_theme_color_override("font_color", st_col)

	# Keep command bar & third-person strip perched cleanly above cards
	var card_h := maxf(card_row.size.y, 76.0)
	cmd_bar.offset_bottom = -(card_h + 26.0)
	third_bar.offset_bottom = -(card_h + 26.0)

	# Highlight Withdraw button when targeting mode active
	if cmd_buttons.has("retreat"):
		var rb := cmd_buttons["retreat"] as Button
		rb.add_theme_color_override("font_color", AMBER if input_ctrl.retreat_targeting else PAPER)

	_update_screen_tags(groups, input_ctrl, viriato)
	_update_cursor_tip(input_ctrl, sel)
	_draw_world_overlays(groups, input_ctrl, viriato)

func _update_screen_tags(groups: Array, input_ctrl: TacticalInput, viriato: TacticalUnit) -> void:
	var show_tags := not input_ctrl.third_person_active
	for g: GroupState in groups:
		if not group_tags.has(g):
			var l := _label("", 14, PAPER, title_font, 4)
			overlay.add_child(l)
			group_tags[g] = l
		var l := group_tags[g] as Label
		var c := g.centroid()
		var wp := Vector3(c.x, terrain.height_at(c.x, c.y) + 2.45, c.y)
		l.visible = show_tags and g.count() > 0 and not cam.is_position_behind(wp)
		if l.visible:
			l.text = "%d · %s (%d)" % [g.key, g.name, g.count()]
			var col := GOLD if g.selected else (PAPER if input_ctrl.hovered_group == g else Color(0.90, 0.86, 0.78, 0.72))
			l.add_theme_color_override("font_color", col)
			l.reset_size()
			l.position = cam.unproject_position(wp) - Vector2(l.size.x * 0.5, l.size.y)

		if not dest_tags.has(g):
			var dl := _label("", 13, GOLD, title_font, 4)
			overlay.add_child(dl)
			dest_tags[g] = dl
		var dt_lbl := dest_tags[g] as Label
		var show_dest := show_tags and g.has_destination and (g.phase == TacticalTypes.GroupPhase.MOVING or g.phase == TacticalTypes.GroupPhase.RETREATING or g.phase == TacticalTypes.GroupPhase.REORGANIZING)
		var dwp := Vector3(g.destination.x, terrain.height_at(g.destination.x, g.destination.y) + 1.15, g.destination.y)
		dt_lbl.visible = show_dest and not cam.is_position_behind(dwp)
		if dt_lbl.visible:
			dt_lbl.text = "%d · %s" % [g.key, "Withdraw" if g.phase == TacticalTypes.GroupPhase.RETREATING else ("Forming" if g.phase == TacticalTypes.GroupPhase.REORGANIZING else g.name)]
			dt_lbl.add_theme_color_override("font_color", AMBER if g.phase == TacticalTypes.GroupPhase.RETREATING else GOLD)
			dt_lbl.reset_size()
			dt_lbl.position = cam.unproject_position(dwp) - Vector2(dt_lbl.size.x * 0.5, dt_lbl.size.y)

	if viriato != null:
		var hp := viriato.position + Vector3(0, 2.35, 0)
		hero_tag.visible = show_tags and not cam.is_position_behind(hp)
		if hero_tag.visible:
			hero_tag.reset_size()
			hero_tag.position = cam.unproject_position(hp) - Vector2(hero_tag.size.x * 0.5, hero_tag.size.y)

func _update_cursor_tip(input_ctrl: TacticalInput, sel: Array) -> void:
	if paused or input_ctrl.third_person_active or sel.is_empty():
		tip_plate.visible = false
		return
	var vp := input_ctrl.cam.get_viewport().get_visible_rect().size
	var mp := input_ctrl.cam.get_viewport().get_mouse_position()
	if input_ctrl.preview_active:
		if input_ctrl.preview_locked:
			var p3 := Vector3(input_ctrl.preview_anchor.x, terrain.height_at(input_ctrl.preview_anchor.x, input_ctrl.preview_anchor.y), input_ctrl.preview_anchor.y)
			if not cam.is_position_behind(p3):
				mp = cam.unproject_position(p3)
		var bad_reason := ""
		var valid_count := 0
		for lay: Dictionary in input_ctrl.preview_layouts:
			if lay["valid"]:
				valid_count += 1
			elif bad_reason == "":
				bad_reason = str(lay["reason"])
		if valid_count == 0:
			_show_tip(mp, vp, "Inaccessible", bad_reason, CRIMSON)
		elif bad_reason != "":
			_show_tip(mp, vp, "Partial position", "%d/%d groups can reach (%s)" % [valid_count, input_ctrl.preview_layouts.size(), bad_reason], AMBER)
		else:
			var verb := "Withdraw" if input_ctrl.preview_is_retreat else "Orient & Move"
			_show_tip(mp, vp, verb, "%d group%s · drag to set facing" % [valid_count, "" if valid_count == 1 else "s"], GOLD)
		return
	if not input_ctrl.hover_validation.is_empty() and not bool(input_ctrl.hover_validation.get("valid", true)):
		_show_tip(mp, vp, "Inaccessible", str(input_ctrl.hover_validation.get("reason", "Blocked")), CRIMSON)
		return
	tip_plate.visible = false

func _show_tip(mp: Vector2, vp: Vector2, title: String, sub: String, col: Color) -> void:
	tip_title.text = title
	tip_title.add_theme_color_override("font_color", col)
	tip_sub.text = sub
	tip_sub.visible = sub != ""
	tip_plate.visible = true
	tip_plate.reset_size()
	var s := tip_plate.size
	tip_plate.position = Vector2(clampf(mp.x + 18.0, 10.0, vp.x - s.x - 10.0), clampf(mp.y + 18.0, 96.0, vp.y - s.y - 118.0))

# ─────────── 3D world overlays ───────────

func _begin(mi: MeshInstance3D) -> Array:
	(mi.mesh as ImmediateMesh).clear_surfaces()
	return []

func _end(mi: MeshInstance3D, verts: Array) -> void:
	if verts.is_empty():
		return
	var im := mi.mesh as ImmediateMesh
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for v: Vector3 in verts:
		im.surface_add_vertex(v)
	im.surface_end()

func _add_quad(verts: Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	verts.append(a); verts.append(b); verts.append(c)
	verts.append(a); verts.append(c); verts.append(d)

func _seg(verts: Array, p0: Vector2, p1: Vector2, half_w: float, lift := 0.14) -> void:
	var d := p1 - p0
	if d.length_squared() < 0.0004:
		return
	var side := d.normalized().orthogonal() * half_w
	var y0 := terrain.height_at(p0.x, p0.y) + lift
	var y1 := terrain.height_at(p1.x, p1.y) + lift
	_add_quad(verts,
		Vector3(p0.x - side.x, y0, p0.y - side.y),
		Vector3(p0.x + side.x, y0, p0.y + side.y),
		Vector3(p1.x + side.x, y1, p1.y + side.y),
		Vector3(p1.x - side.x, y1, p1.y - side.y))

func _ring(verts: Array, c: Vector2, r_in: float, r_out: float, segs := 18, lift := 0.14) -> void:
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		var p0 := c + d0 * r_in; var p1 := c + d0 * r_out
		var p2 := c + d1 * r_out; var p3 := c + d1 * r_in
		_add_quad(verts,
			Vector3(p0.x, terrain.height_at(p0.x, p0.y) + lift, p0.y),
			Vector3(p1.x, terrain.height_at(p1.x, p1.y) + lift, p1.y),
			Vector3(p2.x, terrain.height_at(p2.x, p2.y) + lift, p2.y),
			Vector3(p3.x, terrain.height_at(p3.x, p3.y) + lift, p3.y))

func _arrow(verts: Array, origin: Vector2, heading: float, length := 2.4, shaft_w := 0.12, lift := 0.16) -> void:
	var fwd := Vector2(sin(heading), cos(heading))
	var right := Vector2(fwd.y, -fwd.x)
	var tip := origin + fwd * length
	var head_base := tip - fwd * 0.72
	_seg(verts, origin, head_base, shaft_w, lift)
	var l_wing := head_base - right * 0.48
	var r_wing := head_base + right * 0.48
	verts.append(Vector3(l_wing.x, terrain.height_at(l_wing.x, l_wing.y) + lift, l_wing.y))
	verts.append(Vector3(tip.x, terrain.height_at(tip.x, tip.y) + lift, tip.y))
	verts.append(Vector3(r_wing.x, terrain.height_at(r_wing.x, r_wing.y) + lift, r_wing.y))

func _chevron(verts: Array, origin: Vector2, heading: float, size := 1.15, lift := 0.15) -> void:
	var fwd := Vector2(sin(heading), cos(heading))
	var right := Vector2(fwd.y, -fwd.x)
	var tip := origin + fwd * size
	var lw := origin + fwd * (size * 0.35) - right * (size * 0.55)
	var rw := origin + fwd * (size * 0.35) + right * (size * 0.55)
	_seg(verts, lw, tip, 0.09, lift)
	_seg(verts, rw, tip, 0.09, lift)

func _cross(verts: Array, c: Vector2, r := 1.0, lift := 0.18) -> void:
	_seg(verts, c + Vector2(-r, -r), c + Vector2(r, r), 0.11, lift)
	_seg(verts, c + Vector2(-r, r), c + Vector2(r, -r), 0.11, lift)

func _dashed_polyline(verts: Array, pts: PackedVector2Array, half_w := 0.10) -> void:
	for k in pts.size() - 1:
		var a := pts[k]
		var b := pts[k + 1]
		var dist := a.distance_to(b)
		var n := int(clampf(dist / 1.1, 1.0, 140.0))
		for i in range(0, n, 2):
			var p0 := a.lerp(b, float(i) / float(n))
			var p1 := a.lerp(b, minf(float(i + 1) / float(n), 1.0))
			_seg(verts, p0, p1, half_w, 0.14)

func _draw_world_overlays(groups: Array, input_ctrl: TacticalInput, viriato: TacticalUnit) -> void:
	var im_gold := _begin(_mesh_gold)
	var im_sage := _begin(_mesh_sage)
	var im_amber := _begin(_mesh_amber)
	var im_red := _begin(_mesh_red)
	var im_muted := _begin(_mesh_muted)

	var third := input_ctrl.third_person_active

	# 1. Active paths, destinations, queued waypoints, and group orientation chevrons (tactical view only)
	if not third:
		for g: GroupState in groups:
			if g.count() == 0:
				continue
			var c := g.centroid()
			if g.selected:
				_chevron(im_gold, c + Vector2(sin(g.heading), cos(g.heading)) * 1.6, g.heading, 0.9, 0.14)

			if g.phase == TacticalTypes.GroupPhase.FOLLOWING and viriato != null:
				var im_f := im_sage if g.selected else im_muted
				_dashed_polyline(im_f, PackedVector2Array([c, viriato.p2()]), 0.08)

			if g.has_destination and (g.phase == TacticalTypes.GroupPhase.MOVING or g.phase == TacticalTypes.GroupPhase.REORGANIZING or g.phase == TacticalTypes.GroupPhase.RETREATING):
				var im_d := im_amber if g.phase == TacticalTypes.GroupPhase.RETREATING else (im_gold if g.selected else im_muted)
				var pts := PackedVector2Array([c])
				for i in range(g.path_index, g.path.size()):
					pts.append(g.path[i])
				if pts.size() >= 2:
					_dashed_polyline(im_d, pts, 0.10 if g.selected else 0.07)
				_ring(im_d, g.destination, 0.72, 0.94, 20, 0.15)
				_arrow(im_d, g.destination, g.target_heading, 2.1, 0.10, 0.16)

			# Queued waypoints
			var prev_pt := g.destination if g.has_destination else c
			for q_ord: Dictionary in g.order_queue.queued():
				var qt := int(q_ord.get("type", 0))
				if qt == TacticalTypes.OrderType.MOVE or qt == TacticalTypes.OrderType.RETREAT:
					var qp: Vector2 = q_ord.get("target_pos", prev_pt)
					var qh: float = q_ord.get("target_heading", NAN)
					var im_q := im_amber if qt == TacticalTypes.OrderType.RETREAT else im_muted
					_dashed_polyline(im_q, PackedVector2Array([prev_pt, qp]), 0.07)
					_ring(im_q, qp, 0.45, 0.62, 14, 0.14)
					if not is_nan(qh):
						_chevron(im_q, qp, qh, 0.95, 0.15)
					prev_pt = qp

	# 2. Live formation preview (right-drag or Withdraw targeting)
	if not third and input_ctrl.preview_active:
		for lay: Dictionary in input_ctrl.preview_layouts:
			var ok: bool = lay["valid"]
			var im_p := im_red if not ok else (im_amber if input_ctrl.preview_is_retreat else im_gold)
			var anc: Vector2 = lay["anchor"]
			var hd: float = lay["heading"]
			var slots: PackedVector2Array = lay["slots"]
			for s_pt in slots:
				_ring(im_p, s_pt, 0.30, 0.44, 14, 0.17)
			if ok:
				_arrow(im_p, anc, hd, 2.7, 0.13, 0.18)
				var g: GroupState = lay["group"]
				var path: PackedVector2Array = lay["path"]
				if not path.is_empty():
					var ppts := PackedVector2Array([g.centroid()])
					ppts.append_array(path)
					_dashed_polyline(im_p, ppts, 0.08)
			else:
				_ring(im_red, anc, 0.9, 1.15, 18, 0.18)
				_cross(im_red, anc, 0.85, 0.19)

	# 3. Inaccessible hover marker even before dragging
	elif not third and not input_ctrl.hover_validation.is_empty() and not bool(input_ctrl.hover_validation.get("valid", true)) and input_ctrl.hover_ground != null:
		var hp: Vector2 = input_ctrl.hover_ground
		_ring(im_red, hp, 0.65, 0.85, 16, 0.18)
		_cross(im_red, hp, 0.6, 0.19)

	# 4. 3rd-person Viriato aim marker
	if third:
		var aim = lab.third_person_aim_point()
		if aim != null:
			var chk: Dictionary = lab.tactical_nav.validate_destination(viriato.p2(), aim)
			var im_a := im_gold if chk["valid"] else im_red
			_ring(im_a, aim, 0.55, 0.72, 16, 0.16)
			if chk["valid"]:
				_chevron(im_a, aim, lab.viriato_yaw(), 0.9, 0.17)
			else:
				_cross(im_red, aim, 0.55, 0.18)

	# ImmediateMesh requires at least one vertex if empty? No, Godot warns on empty surface_begin/end only on some versions;
	# add zero-area degenerate guard if needed? Actually Godot 4 handles empty end(), or we check? Let's keep clean.
	_end(_mesh_gold, im_gold)
	_end(_mesh_sage, im_sage)
	_end(_mesh_amber, im_amber)
	_end(_mesh_red, im_red)
	_end(_mesh_muted, im_muted)
