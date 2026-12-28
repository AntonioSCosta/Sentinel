class_name HybridHud
extends CanvasLayer
## SENTINEL Hybrid Combat — Multi-Scenario Austere Icon-First HUD.
## Supports dynamic squad counts (3 squads on O Vau, 5 squads on Mountain Pass) and a clean
## scenario selector (O Vau | Mountain Pass) alongside Mode A | Mode B. Low-text, English-first.

signal scenario_chosen(scenario_id: String)
signal mode_chosen(mode: int)
signal mode_switched(mode: int)
signal pause_toggled()
signal sky_cycled()
signal squad_clicked(key: int)
signal quick_order_clicked(kind: String)
signal replay_requested(mode: int)
signal scenario_switch_requested()
signal quit_requested()
signal trap_selected(kind: String)
signal trap_removed()
signal trap_markers_toggled(enabled: bool)
signal raid_priority_chosen(id: String)

const C_BG := Color(0.06, 0.065, 0.07, 0.86)
const C_BG_SEL := Color(0.14, 0.13, 0.11, 0.94)
const C_BORDER := Color(0.36, 0.35, 0.31, 0.80)
const C_ACCENT := Color(0.80, 0.72, 0.52, 1.0)
const C_BONE := Color(0.86, 0.83, 0.76, 1.0)
const C_MUTED := Color(0.56, 0.55, 0.50, 1.0)
const C_LUS := Color(0.54, 0.72, 0.48, 1.0)
const C_ROM := Color(0.82, 0.28, 0.24, 1.0)

class _HeroGlyph extends Control:
	var weapon := HybridSim.WeaponKind.FALCATA
	var ammo := 5
	var concealed := false
	var on_high := false

	func _draw() -> void:
		var col := C_BONE
		if weapon == HybridSim.WeaponKind.FALCATA:
			var pts := PackedVector2Array([
				Vector2(4, 15), Vector2(9, 12), Vector2(16, 8), Vector2(22, 4), Vector2(24, 6), Vector2(17, 11), Vector2(9, 15)
			])
			draw_colored_polygon(pts, col)
			draw_line(Vector2(2, 17), Vector2(7, 13), C_ACCENT, 2.2)
		else:
			draw_line(Vector2(3, 16), Vector2(20, 5), Color(0.58, 0.44, 0.28), 2.0)
			draw_colored_polygon(PackedVector2Array([Vector2(18, 4), Vector2(26, 2), Vector2(21, 9)]), col)

		var x0 := 34.0
		for i in 8:
			var active := i < ammo
			var tc := C_BONE if active else Color(0.24, 0.24, 0.22, 0.55)
			draw_line(Vector2(x0 + float(i) * 5.0, 15), Vector2(x0 + float(i) * 5.0 + 2.0, 4), tc, 1.8 if active else 1.1)

		if concealed:
			draw_circle(Vector2(82, 9.5), 4.0, Color(0.42, 0.62, 0.68, 0.92))
			draw_arc(Vector2(82, 9.5), 6.2, 0.0, TAU, 12, Color(0.52, 0.72, 0.78, 0.65), 1.1)
		elif on_high:
			draw_colored_polygon(PackedVector2Array([Vector2(82, 4), Vector2(87, 13), Vector2(77, 13)]), C_ACCENT)

var _top_bar: PanelContainer
var _btn_map: Button
var _btn_mode_a: Button
var _btn_mode_b: Button
var _lbl_lus: Label
var _lbl_rom: Label
var _lbl_cart_mark: Label
var _lbl_mission: Label
var _btn_pause: Button
var _btn_sky: Button
var _btn_help: Button

var _pause_badge: PanelContainer
var _pause_label: Label
var _prep_panel: PanelContainer
var _raid_panel: PanelContainer   ## V0.9b raid plan: shown only while a raid is paused
var _raid_intel: Label
var _raid_choices: VBoxContainer
var _prep_status: Label
var _prep_slot: Label
var _prep_stakes: Button
var _prep_fire: Button
var _prep_remove: Button
var _prep_cancel: Button
var _btn_traps: Button
var _btn_horn: Button
var _btn_ambush: Button
var _bottom_dock: VBoxContainer
var _hp_fill: ColorRect
var _sta_fill: ColorRect
var _hero_glyph: _HeroGlyph
var _squad_row: HBoxContainer
var _squad_btns: Dictionary = {}
var _campaign := false
var _dev_only: Array[Control] = []   ## R2: modes A and B, the light study; hidden from the campaign without --dev
var _btn_begin: Button
var _help_body: Label
var _btn_replay: Button
var _btn_quit: Button
var _squad_morale_bars: Dictionary = {}
var _built_squad_count := -1
var _built_squad_keys: Array = []
var _hero_name_label: Label

var _start_overlay: Control
var _start_title: Label
var _start_sub: Label
var _btn_sc_ovau: Button
var _btn_sc_pass: Button
var _btn_sc_equites: Button
var _btn_sc_camp: Button
var _btn_sc_camp_raid: Button
var _btn_stealth: Button
var _btn_people: Button
var _btn_places := {}     ## R5B: scenario id -> button of the free list
var _btn_retreat: Button
var _btn_sc_raid: Button
var _btn_sc_hold: Button
var _scenarios_container: VBoxContainer
var _help_overlay: Control
var _end_overlay: Control
var _end_title: Label
var _end_body: Label
var _btn_scenarios_end: Button
var _btn_switch_end: Button

var _cur_mode := HybridSim.ControlMode.MODE_B_HYBRID
var _cur_scenario := "o-vau"

const COMBAT_THEME := preload("res://assets/ui/hybrid_combat_theme.tres")
var _order_row: HBoxContainer

func _ready() -> void:
	layer = 10
	_build_top_bar()
	_build_pause_badge()
	_build_preparation_panel()
	_build_raid_panel()
	_build_bottom_dock()
	_build_start_overlay()
	_build_help_overlay()
	_build_end_overlay()
	# CanvasLayer is not a Control; each root inherits the same Theme.
	# Dynamically rebuilt squad buttons inherit it from their container.
	for child in get_children():
		if child is Control:
			child.theme = COMBAT_THEME
	set_in_game_visible(false)

func _style_btn(btn: Button, active := false) -> void:
	var variation := &"SelectedButton" if active else &"Button"
	if btn.theme_type_variation != variation:
		btn.theme_type_variation = variation
	btn.focus_mode = Control.FOCUS_NONE

func _build_top_bar() -> void:
	var wrap := CenterContainer.new()
	wrap.set_anchors_preset(Control.PRESET_TOP_WIDE)
	wrap.offset_top = 8
	wrap.offset_bottom = 40
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wrap)

	_top_bar = PanelContainer.new()
	wrap.add_child(_top_bar)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 7)
	_top_bar.add_child(hb)

	_btn_map = Button.new()
	_btn_map.text = "O Vau"
	_style_btn(_btn_map, false)
	_btn_map.pressed.connect(func(): scenario_switch_requested.emit())
	hb.add_child(_btn_map)

	hb.add_child(VSeparator.new())

	_btn_mode_a = Button.new()
	_btn_mode_a.text = "A · Tactical"
	_btn_mode_a.pressed.connect(func(): mode_switched.emit(HybridSim.ControlMode.MODE_A_TACTICAL))
	hb.add_child(_btn_mode_a)

	_btn_mode_b = Button.new()
	_btn_mode_b.text = "B · Hybrid"
	_btn_mode_b.pressed.connect(func(): mode_switched.emit(HybridSim.ControlMode.MODE_B_HYBRID))
	hb.add_child(_btn_mode_b)
	_dev_only.append_array([_btn_mode_a, _btn_mode_b])

	hb.add_child(VSeparator.new())

	_lbl_lus = Label.new()
	_lbl_lus.text = "13"
	_lbl_lus.add_theme_color_override("font_color", C_LUS)
	_lbl_lus.add_theme_font_size_override("font_size", 13)
	hb.add_child(_lbl_lus)

	var slash := Label.new()
	slash.text = "·"
	slash.add_theme_color_override("font_color", C_MUTED)
	hb.add_child(slash)

	_lbl_rom = Label.new()
	_lbl_rom.text = "20"
	_lbl_rom.add_theme_color_override("font_color", C_ROM)
	_lbl_rom.add_theme_font_size_override("font_size", 13)
	hb.add_child(_lbl_rom)

	_lbl_cart_mark = Label.new()
	_lbl_cart_mark.text = "◆"
	_lbl_cart_mark.visible = false
	_lbl_cart_mark.add_theme_color_override("font_color", C_ACCENT)
	hb.add_child(_lbl_cart_mark)
	_lbl_mission = Label.new()
	_lbl_mission.visible = false
	_lbl_mission.add_theme_color_override("font_color", C_ACCENT)
	_lbl_mission.add_theme_font_size_override("font_size", 13)
	hb.add_child(_lbl_mission)
	hb.add_child(VSeparator.new())

	_btn_pause = Button.new()
	_btn_pause.text = "❚❚"
	_style_btn(_btn_pause)
	_btn_pause.pressed.connect(func(): pause_toggled.emit())
	hb.add_child(_btn_pause)

	_btn_sky = Button.new()
	_btn_sky.text = "Mist"
	_style_btn(_btn_sky)
	_btn_sky.pressed.connect(func(): sky_cycled.emit())
	hb.add_child(_btn_sky)

	_btn_traps = Button.new()
	_btn_traps.text = "Traps"
	_btn_traps.tooltip_text = "Show trap routes and defensive stake footprints"
	_btn_traps.toggle_mode = true
	_style_btn(_btn_traps)
	_btn_traps.toggled.connect(func(enabled: bool):
		_style_btn(_btn_traps, enabled)
		trap_markers_toggled.emit(enabled))
	hb.add_child(_btn_traps)

	_btn_help = Button.new()
	_btn_help.text = "?"
	_style_btn(_btn_help)
	_btn_help.pressed.connect(func(): toggle_help())
	hb.add_child(_btn_help)

func _build_pause_badge() -> void:
	var wrap := CenterContainer.new()
	wrap.set_anchors_preset(Control.PRESET_TOP_WIDE)
	wrap.offset_top = 44
	wrap.offset_bottom = 68
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wrap)

	_pause_badge = PanelContainer.new()
	_pause_badge.visible = false
	wrap.add_child(_pause_badge)

	_pause_label = Label.new()
	_pause_label.text = "PAUSED"
	_pause_label.add_theme_color_override("font_color", C_ACCENT)
	_pause_label.add_theme_font_size_override("font_size", 11)
	_pause_badge.add_child(_pause_label)

func _build_preparation_panel() -> void:
	_prep_panel = PanelContainer.new()
	_prep_panel.position = Vector2(12, 79)
	_prep_panel.custom_minimum_size.x = 236
	add_child(_prep_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 7)
	_prep_panel.add_child(col)
	var title := Label.new()
	title.text = "AMBUSH PREPARATION"
	title.add_theme_color_override("font_color", C_ACCENT)
	title.add_theme_font_size_override("font_size", 15)
	col.add_child(title)
	_prep_slot = Label.new()
	_prep_slot.add_theme_color_override("font_color", C_BONE)
	_prep_slot.add_theme_font_size_override("font_size", 12)
	col.add_child(_prep_slot)
	_prep_stakes = Button.new()
	_prep_stakes.text = "Defensive stakes   [P]\nPassive · slows both sides"
	_prep_stakes.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_prep_stakes.icon = VauArt.tex("fence")
	_prep_stakes.add_theme_constant_override("icon_max_width", 30)
	_prep_stakes.custom_minimum_size = Vector2(218, 48)
	_style_btn(_prep_stakes)
	_prep_stakes.add_theme_font_size_override("font_size", 13)
	_prep_stakes.pressed.connect(func(): trap_selected.emit("stakes"))
	col.add_child(_prep_stakes)
	_prep_fire = Button.new()
	_prep_fire.text = "Burning straw ball   [B]\nRolling fire · burning trail"
	_prep_fire.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_prep_fire.icon = preload("res://scripts/hybrid/trap_visual.gd").straw_icon()
	_prep_fire.add_theme_constant_override("icon_max_width", 30)
	_prep_fire.custom_minimum_size = Vector2(218, 48)
	_style_btn(_prep_fire)
	_prep_fire.add_theme_font_size_override("font_size", 13)
	_prep_fire.pressed.connect(func(): trap_selected.emit("fire_roll"))
	col.add_child(_prep_fire)
	_prep_status = Label.new()
	_prep_status.custom_minimum_size = Vector2(218, 54)
	_prep_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prep_status.add_theme_font_size_override("font_size", 12)
	_prep_status.add_theme_color_override("font_color", C_BONE)
	col.add_child(_prep_status)
	var row := HBoxContainer.new()
	col.add_child(row)
	_prep_cancel = Button.new()
	_prep_cancel.text = "Cancel"
	_prep_cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_btn(_prep_cancel)
	_prep_cancel.pressed.connect(func(): trap_selected.emit(""))
	row.add_child(_prep_cancel)
	_prep_remove = Button.new()
	_prep_remove.text = "Remove placed"
	_prep_remove.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_btn(_prep_remove)
	_prep_remove.pressed.connect(func(): trap_removed.emit())
	row.add_child(_prep_remove)
	var begin := Button.new()
	begin.text = "START BATTLE  [SPACE]"
	begin.custom_minimum_size.y = 34
	_style_btn(begin, true)
	begin.pressed.connect(func(): pause_toggled.emit())
	col.add_child(begin)
	_prep_panel.hide()

## V0.9b raid plan. Opens when a raid starts (paused) and on every pause during it: the player picks or changes the
## priority among the objectives the band knows about. Temporary, so the in-game dock gains no permanent button.
func _build_raid_panel() -> void:
	_raid_panel = PanelContainer.new()
	_raid_panel.position = Vector2(12, 79)
	_raid_panel.custom_minimum_size.x = 268
	add_child(_raid_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	_raid_panel.add_child(col)
	var title := Label.new()
	title.text = "RAID PLAN"
	title.add_theme_color_override("font_color", C_ACCENT)
	title.add_theme_font_size_override("font_size", 15)
	col.add_child(title)
	_raid_intel = Label.new()
	_raid_intel.custom_minimum_size = Vector2(250, 0)
	_raid_intel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_raid_intel.add_theme_font_size_override("font_size", 12)
	_raid_intel.add_theme_color_override("font_color", C_BONE)
	col.add_child(_raid_intel)
	_raid_choices = VBoxContainer.new()
	col.add_child(_raid_choices)
	var begin := Button.new()
	begin.text = "GO  [SPACE]"
	begin.custom_minimum_size.y = 34
	_style_btn(begin, true)
	begin.pressed.connect(func(): pause_toggled.emit())
	col.add_child(begin)
	_raid_panel.hide()

## Shows what the band knows of the camp (never hidden objectives or unseen Romans) and one button per known objective.
func set_raid_plan_ui(raid: RaidWatch) -> void:
	_pause_label.text = "RAID PLAN  ·  Choose a priority, then go"
	var seen := raid.sim.rom_squads.filter(func(q): return q.members.any(func(m): return m.alive and m.lus_seen)).size()
	_raid_intel.text = tr("Watch groups in sight: %d. The rest of the garrison is unknown.\nCamp: %s.\nObjectives found so far are listed; others may be discovered inside. Withdraw (V) at any time: one objective is enough.") % [
		seen, tr(RaidWatch.ALERT_NAMES[raid.known_alert()] if raid.known_alert() >= 0 else "no alarm heard")]
	for ch in _raid_choices.get_children():
		_raid_choices.remove_child(ch)   # free the names now, so the rebuilt buttons keep "Priority_<id>"
		ch.queue_free()
	for o in raid.known_objectives():
		var b := Button.new()
		b.name = "Priority_" + str(o.id)
		b.text = "%s%s  ·  %s" % ["★ " if raid.priority == o.id else "", tr(str(o.label)), raid.progress_text(str(o.id))]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(250, 30)
		_style_btn(b, raid.priority == o.id)
		b.add_theme_font_size_override("font_size", 12)
		var id := str(o.id)
		b.pressed.connect(func(): raid_priority_chosen.emit(id))
		_raid_choices.add_child(b)
	_raid_panel.show()

func raid_priority_button(id: String) -> Button:
	return _raid_choices.get_node_or_null("Priority_" + id) as Button

func pointer_over_battle_ui(p: Vector2) -> bool:
	return (_raid_panel.visible and _raid_panel.get_global_rect().has_point(p)) or (_prep_panel.visible and _prep_panel.get_global_rect().has_point(p)) or (_top_bar.visible and _top_bar.get_global_rect().has_point(p)) or (_bottom_dock.visible and _bottom_dock.get_global_rect().has_point(p))

func _build_bottom_dock() -> void:
	_bottom_dock = VBoxContainer.new()
	_bottom_dock.anchor_left = 0.0
	_bottom_dock.anchor_right = 0.0
	_bottom_dock.anchor_top = 1.0
	_bottom_dock.anchor_bottom = 1.0
	_bottom_dock.offset_left = 12
	_bottom_dock.offset_top = -104
	_bottom_dock.offset_right = 700
	_bottom_dock.offset_bottom = -10
	_bottom_dock.add_theme_constant_override("separation", 5)
	add_child(_bottom_dock)

	var hero_p := PanelContainer.new()
	hero_p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_bottom_dock.add_child(hero_p)

	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 10)
	hero_p.add_child(hrow)

	var vlbl := Label.new()
	_hero_name_label = vlbl
	vlbl.text = "VIRIATO"
	vlbl.add_theme_color_override("font_color", C_BONE)
	vlbl.add_theme_font_size_override("font_size", 11)
	hrow.add_child(vlbl)

	var bars := VBoxContainer.new()
	bars.custom_minimum_size = Vector2(142, 16)
	bars.add_theme_constant_override("separation", 3)
	hrow.add_child(bars)

	var hp_bg := ColorRect.new()
	hp_bg.custom_minimum_size = Vector2(142, 7)
	hp_bg.color = Color(0.14, 0.12, 0.11, 0.92)
	bars.add_child(hp_bg)
	_hp_fill = ColorRect.new()
	_hp_fill.size = Vector2(142, 7)
	_hp_fill.color = C_LUS
	hp_bg.add_child(_hp_fill)

	var sta_bg := ColorRect.new()
	sta_bg.custom_minimum_size = Vector2(142, 4)
	sta_bg.color = Color(0.13, 0.13, 0.12, 0.92)
	bars.add_child(sta_bg)
	_sta_fill = ColorRect.new()
	_sta_fill.size = Vector2(142, 4)
	_sta_fill.color = C_ACCENT
	sta_bg.add_child(_sta_fill)

	_hero_glyph = _HeroGlyph.new()
	_hero_glyph.custom_minimum_size = Vector2(92, 18)
	hrow.add_child(_hero_glyph)

	_btn_horn = Button.new()
	_btn_horn.text = "H Horn"
	_btn_horn.custom_minimum_size = Vector2(114, 22)
	_btn_horn.tooltip_text = "Inspire nearby allies: restores morale and stamina, not health. 22-second cooldown."
	_style_btn(_btn_horn)
	_btn_horn.pressed.connect(func(): quick_order_clicked.emit("horn"))
	hrow.add_child(_btn_horn)

	_squad_row = HBoxContainer.new()
	_squad_row.add_theme_constant_override("separation", 5)
	_bottom_dock.add_child(_squad_row)

	var orow := HBoxContainer.new()
	_order_row = orow
	orow.add_theme_constant_override("separation", 4)
	_bottom_dock.add_child(orow)

	for pair in [["Z Follow", "follow"], ["X Hold", "defend"], ["C Attack", "attack"], ["V Retreat", "retreat"], ["Tab Form", "form"], ["G Ambush", "ambush"]]:
		var ob := Button.new()
		ob.text = pair[0]
		_style_btn(ob, false)
		ob.add_theme_font_size_override("font_size", 10)
		var kind_s: String = pair[1]
		if kind_s == "attack":
			ob.tooltip_text = "Attack the nearest enemy to the selected squads. Press C over the battlefield to target an area."
		if kind_s == "ambush":
			_btn_ambush = ob
			ob.tooltip_text = "Hold at the current position. No pursuit or missiles; melee self-defense only. Move/Hold can reposition; Attack, Follow or Retreat release the stance."
			ob.disabled = true
		if kind_s == "retreat":
			_btn_retreat = ob
		ob.pressed.connect(func(): quick_order_clicked.emit(kind_s))
		orow.add_child(ob)
	# Raid-only, contextual: hidden in every other encounter.
	_btn_stealth = Button.new()
	_btn_stealth.text = "T Stealth"
	_btn_stealth.tooltip_text = "Sneak: 55% speed, half the distance at which Romans notice you, strike back only when attacked. Fighting breaks it. Applies to the selected bands and Viriato's own."
	_style_btn(_btn_stealth, false)
	_btn_stealth.add_theme_font_size_override("font_size", 10)
	_btn_stealth.visible = false
	_btn_stealth.pressed.connect(func(): quick_order_clicked.emit("stealth"))
	orow.add_child(_btn_stealth)
	# R5B: only while a village's people are in danger.
	_btn_people = Button.new()
	_btn_people.tooltip_text = "Tell the village to leave by the road farthest from the Romans, or to stay in the chief's yard behind your men."
	_style_btn(_btn_people, false)
	_btn_people.add_theme_font_size_override("font_size", 10)
	_btn_people.visible = false
	_btn_people.pressed.connect(func(): quick_order_clicked.emit("people"))
	orow.add_child(_btn_people)

func _rebuild_squad_row(squads: Array[HybridSim.Squad]) -> void:
	for ch in _squad_row.get_children():
		ch.queue_free()
	_squad_btns.clear()
	_squad_morale_bars.clear()
	_built_squad_count = squads.size()
	_built_squad_keys = squads.map(func(q): return q.key)
	_squad_row.visible = not squads.is_empty()   # V3.1: a company of one (the hero alone) has no squads to order
	_order_row.visible = not squads.is_empty()

	var card_w := 106.0 if squads.size() >= 5 else 120.0
	for sq in squads:
		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 1)
		var b := Button.new()
		b.custom_minimum_size = Vector2(card_w, 26)
		_style_btn(b, sq.selected)
		var k := sq.key
		b.pressed.connect(func(): squad_clicked.emit(k))
		vbox.add_child(b)
		var mbg := ColorRect.new()
		mbg.custom_minimum_size = Vector2(card_w, 2)
		mbg.color = Color(0.14, 0.14, 0.13, 0.85)
		vbox.add_child(mbg)
		var mfill := ColorRect.new()
		mfill.size = Vector2(card_w, 2)
		mfill.color = C_ACCENT
		mbg.add_child(mfill)
		_squad_row.add_child(vbox)
		_squad_btns[k] = b
		_squad_morale_bars[k] = mfill

	var b_all := Button.new()
	b_all.text = "All"
	b_all.custom_minimum_size = Vector2(46, 28)
	_style_btn(b_all, false)
	b_all.pressed.connect(func(): squad_clicked.emit(-1))
	_squad_row.add_child(b_all)

func _build_start_overlay() -> void:
	_start_overlay = ColorRect.new()
	_start_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_start_overlay.color = Color(0.03, 0.035, 0.04, 0.62)
	add_child(_start_overlay)

	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_start_overlay.add_child(cc)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(560, 0)
	cc.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	_start_title = Label.new()
	_start_title.text = "SENTINEL"
	_start_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_start_title.add_theme_color_override("font_color", C_BONE)
	_start_title.add_theme_font_size_override("font_size", 20)
	vb.add_child(_start_title)

	# Scenario selector; optional variants do not alter original encounters.
	_scenarios_container = VBoxContainer.new()
	vb.add_child(_scenarios_container)
	var sc_row := HBoxContainer.new()
	sc_row.add_theme_constant_override("separation", 10)
	sc_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_scenarios_container.add_child(sc_row)

	_btn_sc_ovau = Button.new()
	_btn_sc_ovau.custom_minimum_size = Vector2(252, 42)
	_btn_sc_ovau.text = "O Vau  ·  13 vs 20"
	_style_btn(_btn_sc_ovau, true)
	_btn_sc_ovau.pressed.connect(func(): set_selected_scenario("o-vau"); scenario_chosen.emit("o-vau"))
	sc_row.add_child(_btn_sc_ovau)

	_btn_sc_pass = Button.new()
	_btn_sc_pass.custom_minimum_size = Vector2(252, 42)
	_btn_sc_pass.text = "Mountain Pass  ·  24 vs 24"
	_style_btn(_btn_sc_pass, false)
	_btn_sc_pass.pressed.connect(func(): set_selected_scenario("mountain-pass"); scenario_chosen.emit("mountain-pass"))
	sc_row.add_child(_btn_sc_pass)

	_btn_sc_equites = Button.new()
	_btn_sc_equites.custom_minimum_size = Vector2(252, 42)
	_btn_sc_equites.text = "O Vau — Equites  ·  13 vs 24"
	_style_btn(_btn_sc_equites, false)
	_btn_sc_equites.pressed.connect(func(): set_selected_scenario("o-vau-equites"); scenario_chosen.emit("o-vau-equites"))
	var assault_row := HBoxContainer.new()
	assault_row.alignment = BoxContainer.ALIGNMENT_CENTER
	assault_row.add_theme_constant_override("separation", 10)
	_scenarios_container.add_child(assault_row)
	assault_row.add_child(_btn_sc_equites)
	_btn_sc_camp = Button.new()
	_btn_sc_camp.custom_minimum_size = Vector2(252, 42)
	_btn_sc_camp.text = "Roman Camp — Assault"
	_style_btn(_btn_sc_camp, false)
	_btn_sc_camp.pressed.connect(func(): set_selected_scenario("roman-camp"); scenario_chosen.emit("roman-camp"))
	assault_row.add_child(_btn_sc_camp)
	_btn_sc_camp_raid = Button.new()
	_btn_sc_camp_raid.custom_minimum_size = Vector2(252, 42)
	_btn_sc_camp_raid.text = "Roman Camp — Night Raid"
	_style_btn(_btn_sc_camp_raid, false)
	_btn_sc_camp_raid.pressed.connect(func(): set_selected_scenario("roman-camp-raid"); scenario_chosen.emit("roman-camp-raid"))
	assault_row.add_child(_btn_sc_camp_raid)

	var mission_row := HBoxContainer.new()
	mission_row.alignment = BoxContainer.ALIGNMENT_CENTER
	mission_row.add_theme_constant_override("separation", 10)
	_scenarios_container.add_child(mission_row)
	_btn_sc_raid = Button.new()
	_btn_sc_raid.custom_minimum_size = Vector2(252, 42)
	_btn_sc_raid.text = "O Vau — Supply Raid"
	_style_btn(_btn_sc_raid, false)
	_btn_sc_raid.pressed.connect(func(): set_selected_scenario("o-vau-raid"); scenario_chosen.emit("o-vau-raid"))
	mission_row.add_child(_btn_sc_raid)
	_btn_sc_hold = Button.new()
	_btn_sc_hold.custom_minimum_size = Vector2(252, 42)
	_btn_sc_hold.text = "Mountain Pass — Hold the Neck"
	_style_btn(_btn_sc_hold, false)
	_btn_sc_hold.pressed.connect(func(): set_selected_scenario("mountain-hold"); scenario_chosen.emit("mountain-hold"))
	mission_row.add_child(_btn_sc_hold)
	var place_row := HBoxContainer.new()
	place_row.alignment = BoxContainer.ALIGNMENT_CENTER
	place_row.add_theme_constant_override("separation", 10)
	_scenarios_container.add_child(place_row)
	for pair in [["village", "Village — Defence  ·  17 vs 16"], ["roman-fort", "Marching Camp — Assault  ·  13 vs 20"]]:
		var id: String = pair[0]
		var b := Button.new()
		b.custom_minimum_size = Vector2(252, 42)
		b.text = pair[1]
		_style_btn(b, false)
		b.pressed.connect(func(): set_selected_scenario(id); scenario_chosen.emit(id))
		place_row.add_child(b)
		_btn_places[id] = b

	_start_sub = Label.new()
	_start_sub.text = "O Vau Gorge  ·  [M] Switch Mode"
	_start_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_start_sub.add_theme_color_override("font_color", C_MUTED)
	_start_sub.add_theme_font_size_override("font_size", 11)
	vb.add_child(_start_sub)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(row)

	var btn_a := Button.new()
	btn_a.custom_minimum_size = Vector2(252, 68)
	btn_a.text = "MODE A\nTactical Command"
	_style_btn(btn_a, false)
	btn_a.add_theme_font_size_override("font_size", 13)
	btn_a.pressed.connect(func():
		_start_overlay.visible = false
		mode_chosen.emit(HybridSim.ControlMode.MODE_A_TACTICAL))
	row.add_child(btn_a)
	_dev_only.append(btn_a)

	var btn_b := Button.new()
	btn_b.custom_minimum_size = Vector2(252, 68)
	btn_b.text = "MODE B\nDirect Control + Tactical"
	_style_btn(btn_b, true)
	btn_b.add_theme_font_size_override("font_size", 13)
	btn_b.pressed.connect(func():
		_start_overlay.visible = false
		mode_chosen.emit(HybridSim.ControlMode.MODE_B_HYBRID))
	row.add_child(btn_b)
	_btn_begin = btn_b

func set_selected_scenario(sc_id: String) -> void:
	_cur_scenario = sc_id
	var titles := {"o-vau": "O Vau", "mountain-pass": "Mountain Pass", "o-vau-equites": "O Vau — Equites", "o-vau-raid": "Supply Raid", "mountain-hold": "Hold the Neck", "roman-camp": "Roman Camp — Assault", "roman-camp-raid": "Roman Camp — Night Raid", "village": "Village — Defence", "roman-fort": "Marching Camp — Assault"}
	var descriptions := {
		"o-vau": "O Vau Gorge  ·  [M] Switch Mode",
		"mountain-pass": "Mountain Pass Ambush  ·  [M] Switch Mode",
		"o-vau-equites": "Mounted flanks — hold spear lines, use rough ground or stakes",
		"o-vau-raid": "Seize the cart and withdraw Viriato + four companions within 180s",
		"mountain-hold": "Hold the marked neck with 5 warriors for 40 uncontested seconds",
		"roman-camp": "Breach the gates, hold the command courtyard and defeat the garrison",
		"roman-camp-raid": "Slip past the sentries at night, scout the praetor's tent and withdraw",
		"village": "Keep the raiders off the houses and the people, or get the people out",
		"roman-fort": "Take the commander's yard and break the garrison, or fire the stores and get away",
	}
	for id in _btn_places: _style_btn(_btn_places[id], sc_id == id)
	_style_btn(_btn_sc_ovau, sc_id == "o-vau")
	_style_btn(_btn_sc_pass, sc_id == "mountain-pass")
	_style_btn(_btn_sc_equites, sc_id == "o-vau-equites")
	_style_btn(_btn_sc_camp, sc_id == "roman-camp")
	_style_btn(_btn_sc_camp_raid, sc_id == "roman-camp-raid")
	_style_btn(_btn_sc_raid, sc_id == "o-vau-raid")
	_style_btn(_btn_sc_hold, sc_id == "mountain-hold")
	_btn_map.text = str(titles.get(sc_id, "O Vau"))
	_start_sub.text = str(descriptions.get(sc_id, descriptions["o-vau"]))

func _build_help_overlay() -> void:
	_help_overlay = ColorRect.new()
	_help_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_help_overlay.color = Color(0.03, 0.035, 0.04, 0.72)
	_help_overlay.visible = false
	add_child(_help_overlay)

	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_help_overlay.add_child(cc)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(580, 0)
	cc.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)

	var title := Label.new()
	title.text = "CONTROLS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", C_ACCENT)
	title.add_theme_font_size_override("font_size", 15)
	vb.add_child(title)

	var body := Label.new()
	_help_body = body
	body.text = """MODE B — Direct Control (Viriato) + Tactical
  WASD / Arrows      Move   |   Shift   Sprint   |   Ctrl   Dodge
  LMB                Strike (Falcata 3-hit / Spear thrust)
  RMB                Caetra Block  (timed = Perfect Parry)
  Q / F / E          Swap Weapon / Javelin / Interact (Traps, Exits, Cart)
  H                  War Horn (inspire nearby allies)
  1-5 / ` (All)      Select Squads
  Z / X / C / V      Follow / Hold / Attack / Retreat
  G                  Ambush hold / release selected squads
  T                  Night raid: stealth on / off (selected bands + Viriato)
  Tab / Space        Formation / Tactical Pause (free RTS mouse)

MODE A — Pure Tactical
  WASD / MMB / Wheel Camera   |   LMB Drag   Select (0-5 / All)
  RMB Click / Drag   Move, Hold & Orient (or Attack enemy)
  E / V / Tab        Squad Trap Interact / Retreat / Formation
  G                  Ambush hold / release selected squads

PREPARATION (optional, before combat)
  P / B              Select stakes / burning straw ball
  Left click         Confirm green placement preview (one choice)
  Right click        Cancel placement
  Space              Begin combat; E triggers a trap when nearby
SHARED
  M   Switch Mode A <-> B   |   N   Mist / Rain / Night   |   F1   Close"""
	body.add_theme_color_override("font_color", C_BONE)
	body.add_theme_font_size_override("font_size", 12)
	vb.add_child(body)

	var close := Button.new()
	close.text = "Close [F1]"
	_style_btn(close, true)
	close.pressed.connect(func(): _help_overlay.visible = false)
	vb.add_child(close)

func _build_end_overlay() -> void:
	_end_overlay = ColorRect.new()
	_end_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_overlay.color = Color(0.03, 0.035, 0.04, 0.72)
	_end_overlay.visible = false
	add_child(_end_overlay)

	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_overlay.add_child(cc)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(480, 0)
	cc.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	_end_title = Label.new()
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_title.add_theme_font_size_override("font_size", 22)
	vb.add_child(_end_title)

	_end_body = Label.new()
	_end_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_body.add_theme_color_override("font_color", C_BONE)
	_end_body.add_theme_font_size_override("font_size", 12)
	vb.add_child(_end_body)

	var brow := HBoxContainer.new()
	brow.alignment = BoxContainer.ALIGNMENT_CENTER
	brow.add_theme_constant_override("separation", 8)
	vb.add_child(brow)

	_btn_switch_end = Button.new()
	_style_btn(_btn_switch_end, true)
	_btn_switch_end.pressed.connect(func():
		_end_overlay.visible = false
		var other := HybridSim.ControlMode.MODE_A_TACTICAL if _cur_mode == HybridSim.ControlMode.MODE_B_HYBRID else HybridSim.ControlMode.MODE_B_HYBRID
		replay_requested.emit(other))
	brow.add_child(_btn_switch_end)

	var br := Button.new()
	_btn_replay = br
	br.text = "Replay"
	_style_btn(br, false)
	br.pressed.connect(func():
		_end_overlay.visible = false
		replay_requested.emit(_cur_mode))
	brow.add_child(br)

	var bm := Button.new()
	_btn_scenarios_end = bm
	bm.text = "Scenarios"
	_style_btn(bm, false)
	bm.pressed.connect(func():
		_end_overlay.visible = false
		scenario_switch_requested.emit())
	brow.add_child(bm)

	var bq := Button.new()
	_btn_quit = bq
	bq.text = "Quit"
	_style_btn(bq, false)
	bq.pressed.connect(func(): quit_requested.emit())
	brow.add_child(bq)

## Campaign battle: the chosen ground and real head counts on the picker, no replay (a result is final), "Quit" returns to the map.
func set_campaign(lus_n: int, rom_n: int, ground: String, briefing := "", dev := true) -> void:
	_campaign = true
	_start_title.text = tr(ground).to_upper()
	_start_sub.text = tr("%d Lusitanians  ·  %d Romans") % [lus_n, rom_n] if rom_n > 0 else tr("%d Lusitanians") % lus_n     # a camp's garrison is not known from outside
	if not dev:
		_dev_only.append(_btn_sky)
		for c in _dev_only:
			c.visible = false
		_btn_begin.text = "To battle"
		_help_body.text = HELP_PLAY
	if not briefing.is_empty(): _start_sub.text += "\n" + briefing
	_scenarios_container.visible = false   # the campaign chose the ground; no other map from here
	_btn_map.visible = false
	_btn_replay.visible = false
	_btn_scenarios_end.visible = false
	_btn_switch_end.visible = false
	_btn_quit.text = "Return to the map"

const HELP_PLAY := """  WASD / Arrows      Move   |   Shift   Sprint   |   Ctrl   Dodge
  LMB                Strike (Falcata 3-hit / Spear thrust)
  RMB                Caetra Block  (timed = Perfect Parry)
  Q / F / E          Swap Weapon / Javelin / Interact (Traps, Exits, Cart)
  H                  War Horn (inspire nearby allies)
  1-5 / ` (All)      Select Squads
  Z / X / C / V      Follow / Hold / Attack / Retreat
  G                  Ambush hold / release selected squads
  T                  Night raid: stealth on / off (selected bands + Viriato)
  N                  Village: send the people out / keep them here
  Tab / Space        Formation / Tactical Pause (free RTS mouse)

  Men beside Viriato strike harder and guard better. Alone among many he dies.
  Striking tires him: he gets his breath back only while he does not strike.

PREPARATION (optional, before combat)
  P / B              Select stakes / burning straw ball
  Left click         Confirm green placement preview (one choice)
  Right click        Cancel placement
  Space              Begin combat; E triggers a trap when nearby
  F1                 Close"""

func set_in_game_visible(v: bool) -> void:
	_top_bar.visible = v
	_bottom_dock.visible = v
	if not v:
		_prep_panel.hide()
		_raid_panel.hide()

func show_start_picker() -> void:
	_start_overlay.visible = true
	_end_overlay.visible = false
	set_in_game_visible(false)

func hide_start_picker() -> void:
	_start_overlay.visible = false
	set_in_game_visible(true)

func is_overlay_open() -> bool:
	return _start_overlay.visible or _help_overlay.visible or _end_overlay.visible

func toggle_help() -> void:
	if _start_overlay.visible: return
	_help_overlay.visible = not _help_overlay.visible

func close_help() -> void:
	_help_overlay.visible = false

func set_paused_ui(paused: bool) -> void:
	_pause_label.text = "PAUSED"
	_pause_badge.visible = paused
	_prep_panel.hide()
	_raid_panel.hide()
	_btn_pause.text = "▶" if paused else "❚❚"
	_style_btn(_btn_pause, paused)

func set_preparation_ui(status: String, selected := "", placed := "") -> void:
	_pause_label.text = "PREPARATION  ·  Select a trap and click the terrain"
	_prep_panel.show()
	_prep_status.text = status
	_prep_slot.text = "0 / 1 prepared" if placed == "" else "1 / 1  ·  " + tr(placed)
	_style_btn(_prep_stakes, selected == "stakes")
	_style_btn(_prep_fire, selected == "fire_roll")
	_prep_cancel.disabled = selected == ""
	_prep_remove.disabled = placed == ""

func set_sky_name(nm: String) -> void:
	_btn_sky.text = nm

func show_end_screen(res: Dictionary, mode: int) -> void:
	_cur_mode = mode
	var win := str(res.get("verdict", "")) == "VICTORY"
	var withdrew := str(res.get("verdict", "")) == "WITHDRAWAL" or (int(res.get("lus_extracted", 0)) > 0 and not res.has("mission_outcome"))
	_end_title.text = "VICTORY" if win else ("WITHDRAWN" if withdrew else "DEFEAT")
	_end_title.add_theme_color_override("font_color", C_ACCENT if win else (C_BONE if withdrew else C_ROM))
	_btn_switch_end.visible = not _campaign
	_btn_switch_end.text = "Try Mode A" if mode == HybridSim.ControlMode.MODE_B_HYBRID else "Try Mode B"
	_end_body.text = "" if _campaign else "%s  ·  %s  ·  %.1fs\n" % [str(res.get("encounter_id", _cur_scenario)), str(res.get("mode", "")), float(res.get("duration_s", 0.0))]
	_end_body.text += tr("Lusitanians %d standing / %d withdrawn   ·   Romans %d fallen / %d panicked\n%s %d kills · %d parries · %d javelins · %d ambush strikes") % [
		int(res.get("lus_alive", 0)),
		int(res.get("lus_extracted", 0)),
		int(res.get("rom_dead", 0)),
		int(res.get("rom_panicked", 0)),
		str(res.get("hero_name", "Viriato")),
		int(res.get("hero_kills", 0)),
		int(res.get("hero_parries", 0)),
		int(res.get("hero_throws_hit", 0)),
		int(res.get("ambush_strikes", 0)),
	]
	if res.has("mission_outcome"):
		_end_body.text += "\n" + tr(str(res["mission_outcome"]))
	var raid: Dictionary = res.get("raid", {})
	if raid.has("outcome"):   # V0.9b: what the raid actually gained, as the campaign will count it
		var pr: Dictionary = raid.get("prisoners", {})
		var items: Array = raid.get("equipment_recovered", [])
		var found := {}   # consolidation: only what the raiders found is told (the result itself holds everything)
		for o in raid.get("objectives", []):
			if o.get("known", true): found[str(o.get("kind"))] = true
		var parts := [tr("Raid: ") + tr({"complete": "COMPLETE SUCCESS", "partial": "PARTIAL SUCCESS", "none": "NO OBJECTIVE MET", "defeat": "DEFEAT"}.get(str(raid.outcome), str(raid.outcome)))]
		if found.has("stores"): parts.append(tr("rations burnt %d") % int(raid.get("provisions_destroyed", 0)))
		if found.has("prisoners"): parts.append(tr("captives out %d/%d") % [int(pr.get("evacuated", 0)), int(pr.get("held", 0))])
		if found.has("arms"): parts.append(tr("arms out %d%s") % [items.size(), (" (" + ", ".join(items) + ")") if not items.is_empty() else ""])
		_end_body.text += "\n" + "  ·  ".join(parts)
	var village: Dictionary = res.get("village", {})     # R5B: what the campaign will count
	if not village.is_empty():
		var lines := []
		if village.raid == "punish":
			lines = [tr("houses burnt %d of %d") % [int(village.houses.burnt), int(village.houses.total)], tr("people taken %d of %d") % [int(village.people.taken), int(village.people.total)]]
		else:
			lines = [tr("grain lost %d%%") % roundi(float(village.harm.stores) * 100.0)]
		if int(village.militia.total) > 0: lines.append(tr("village men fallen %d of %d") % [int(village.militia.dead), int(village.militia.total)])
		_end_body.text += "\n" + "  ·  ".join(lines)
	var fort: Dictionary = res.get("fort", {})
	if not fort.is_empty() and int(fort.food) > 0:
		_end_body.text += "\n" + tr("rations carried off %d  ·  burnt %d") % [int(fort.taken), int(fort.burnt)]
	_end_overlay.visible = true

func sync(sim: HybridSim) -> void:
	if sim == null: return
	if _built_squad_count != sim.lus_squads.size() or _built_squad_keys != sim.lus_squads.map(func(q): return q.key):
		_rebuild_squad_row(sim.lus_squads)
	if sim.hero_squad != null:
		_hero_name_label.text = sim.hero_squad.name.to_upper()
	_cur_mode = sim.control_mode
	var is_b := (sim.control_mode == HybridSim.ControlMode.MODE_B_HYBRID)
	_style_btn(_btn_mode_a, not is_b)
	_style_btn(_btn_mode_b, is_b)

	var lus_a := 0
	for f in sim.fighters:
		if f.side == "lus" and f.alive and not f.extracted: lus_a += 1
	var rom_a := 0
	for rsq in sim.rom_squads:
		if not rsq.routed:
			for m in rsq.alive_members():
				if not m.panicking: rom_a += 1
	_lbl_lus.text = str(lus_a)
	_lbl_rom.text = str(rom_a)
	_lbl_cart_mark.visible = (sim.cart != null and sim.cart.captured)
	_lbl_mission.visible = not sim.mission_kind.is_empty()
	if _lbl_mission.visible:
		_lbl_mission.text = sim.mission_status_text()
	var raid := sim.raid
	_btn_stealth.visible = raid != null
	_btn_retreat.text = "V Withdraw" if raid != null else "V Retreat"
	_btn_people.visible = sim.place is VillageWatch and sim.place.kind == "punish"
	if _btn_people.visible:
		_btn_people.text = "N Keep the people here" if sim.place.evacuating else "N Send the people out"
		_style_btn(_btn_people, sim.place.evacuating)
	_lbl_mission.add_theme_color_override("font_color", C_ACCENT)
	if raid != null:
		var known := raid.known_alert()
		var alert_col: Array[Color] = [C_ACCENT, Color(0.95, 0.83, 0.38), Color(0.98, 0.62, 0.25), C_ROM, C_ROM]
		if known >= 0: _lbl_mission.add_theme_color_override("font_color", alert_col[known])
		var posture: Array = sim.selected_squads().filter(func(q: HybridSim.Squad): return q.alive_count() > 0)
		if sim.hero_squad != null: posture.append(sim.hero_squad)
		var sneaking := not posture.is_empty() and posture.all(func(q: HybridSim.Squad): return q.stealth)
		_btn_stealth.text = "T Sneaking" if sneaking else "T Stealth"
		_style_btn(_btn_stealth, sneaking)

	if sim.hero != null:
		var h := sim.hero
		var hp_f := clampf(h.hp / maxf(h.max_hp, 1.0), 0.0, 1.0)
		var st_f := clampf(h.stamina / 100.0, 0.0, 1.0)
		_hp_fill.size.x = 142.0 * hp_f
		_hp_fill.color = C_ROM if hp_f < 0.38 else C_LUS
		_sta_fill.size.x = 142.0 * st_f
		_hero_glyph.weapon = h.weapon
		_hero_glyph.ammo = h.ammo
		_hero_glyph.concealed = h.concealed
		_hero_glyph.on_high = h.on_high_ground
		_hero_glyph.queue_redraw()
		var horn_ready := sim.can_use_war_horn() and not _pause_badge.visible
		_btn_horn.disabled = not horn_ready
		if sim.war_horn_cd > 0.0:
			_btn_horn.text = tr("H Horn %ds") % ceili(sim.war_horn_cd)
		elif sim.horn_nearby_count() == 0:
			_btn_horn.text = "H Horn (alone)"
		else:
			_btn_horn.text = "H Horn READY"
		_style_btn(_btn_horn, horn_ready)

	var candidates := sim.selected_squads().filter(func(q: HybridSim.Squad): return q != sim.hero_squad and q.alive_count() > 0)
	var all_holding := not candidates.is_empty() and candidates.all(func(q: HybridSim.Squad): return q.ambush_hold)
	_btn_ambush.disabled = candidates.is_empty()
	_btn_ambush.text = "G Release" if all_holding else "G Ambush"
	_style_btn(_btn_ambush, all_holding)
	var form_g := ["═", "▸", "∷"]
	var ord_g := {"follow": "↩", "defend": "▣", "move": "→", "attack": "✕", "retreat": "«", "patrol": "·"}
	var card_w := 106.0 if sim.lus_squads.size() >= 5 else 120.0
	for k in _squad_btns:
		(_squad_btns[k] as Button).get_parent().visible = sim.lus_squads.any(func(q: HybridSim.Squad) -> bool: return q.key == k)
	for sq in sim.lus_squads:
		if not _squad_btns.has(sq.key): continue
		var btn: Button = _squad_btns[sq.key]
		var al := sq.alive_count()
		var fm: String = form_g[clampi(int(sq.formation), 0, 2)]
		var od: String = str(ord_g.get(sq.order, "·"))
		btn.text = "%d %s %d %s%s" % [sq.key, tr(sq.name), al, fm, "◌" if sq.stealth else ("◇" if sq.ambush_hold else od)]
		if sim.campaign and sq.training_tier > 0:
			btn.text += " " + ("I" if sq.training_tier == 1 else "II")
		var slowed := 0
		for member in sq.alive_members():
			if sim.stake_speed_factor(member.pos) < 1.0: slowed += 1
		btn.tooltip_text = tr("%s · %d standing\nOrder: %s · Morale: %d%%") % [tr(sq.name), al, tr(sq.order.capitalize()), roundi(sq.morale)]
		if sim.campaign:
			var tier: String = ["New band", "Drilled", "Seasoned"][clampi(sq.training_tier, 0, 2)]
			var role: String = {"mixed": "Mixed", "spears": "Spear wall", "raiders": "Raiders", "slingers": "Slingers"}.get(sq.specialty, "Mixed")
			btn.tooltip_text += "\n" + tr("%s · %s · %.1f/4 training · %d veterans") % [tr(role), tr(tier), sq.service_average, sq.veterans]
			if sq.specialty == "spears": btn.tooltip_text += "\n" + tr("Trained spears: defend in LINE for frontal protection.")
			elif sq.specialty == "raiders": btn.tooltip_text += "\n" + tr("Trained swords: attack in WEDGE for lower strike stamina.")
			elif sq.specialty == "slingers": btn.tooltip_text += "\n" + tr("Trained slingers: use high ground for lower throw stamina.")
		if sq.ambush_hold:
			btn.tooltip_text += "\n" + tr("Ambush hold · no pursuit or missiles")
		if sq.stealth:
			btn.tooltip_text += "\n" + tr("Sneaking · slower, harder to see, strikes back only when attacked")
		elif sim.raid != null:
			btn.tooltip_text += "\n" + tr("Upright · visible from twice as far; T to sneak")
		if slowed > 0:
			btn.tooltip_text += "\n" + tr("%d crossing defensive stakes (−35%% speed)") % slowed
		_style_btn(btn, sq.selected and al > 0)
		btn.disabled = (al == 0)
		var mf: ColorRect = _squad_morale_bars[sq.key]
		mf.size.x = card_w * clampf(sq.morale / 100.0, 0.0, 1.0)
		mf.color = C_ROM if sq.wavering else C_ACCENT

