class_name HybridHud
extends CanvasLayer
## Minimal, non-intrusive HUD for SENTINEL's Hybrid Combat Experiment.
## Covers < 7% of the screen so Astra's O Vau artwork remains the centerpiece.
## Supports launching and live-switching between:
##   Mode A — Pure Tactical Command
##   Mode B — Direct Control of Viriato + Tactical Command

signal mode_chosen(mode: int)
signal mode_switched(mode: int)
signal pause_toggled()
signal sky_cycled()
signal squad_clicked(key: int)
signal quick_order_clicked(kind: String)
signal replay_requested(mode: int)
signal quit_requested()

const C_BG := Color(0.08, 0.07, 0.06, 0.84)
const C_BG_SEL := Color(0.18, 0.14, 0.08, 0.92)
const C_BORDER := Color(0.66, 0.54, 0.34, 0.72)
const C_GOLD := Color(0.95, 0.82, 0.44, 1.0)
const C_TEXT := Color(0.93, 0.89, 0.80, 1.0)
const C_MUTED := Color(0.68, 0.64, 0.56, 1.0)
const C_LUS := Color(0.56, 0.82, 0.48, 1.0)
const C_ROM := Color(0.88, 0.36, 0.30, 1.0)

var _top_bar: PanelContainer
var _btn_mode_a: Button
var _btn_mode_b: Button
var _lbl_counts: Label
var _btn_pause: Button
var _btn_sky: Button
var _btn_help: Button

var _pause_banner: PanelContainer
var _bottom_dock: VBoxContainer
var _hero_panel: PanelContainer
var _hp_fill: ColorRect
var _sta_fill: ColorRect
var _lbl_weapon: Label
var _lbl_ammo: Label
var _lbl_hero_hp: Label
var _squad_btns: Dictionary = {}   # key (0..3) -> Button
var _hint_lbl: Label

var _vignette: ColorRect
var _start_overlay: Control
var _help_overlay: Control
var _end_overlay: Control
var _end_title: Label
var _end_body: Label
var _btn_switch_end: Button
var _btn_replay_end: Button

var _cur_mode := HybridSim.ControlMode.MODE_B_HYBRID

func _ready() -> void:
	layer = 10
	_build_vignette()
	_build_top_bar()
	_build_pause_banner()
	_build_bottom_dock()
	_build_start_overlay()
	_build_help_overlay()
	_build_end_overlay()
	set_in_game_visible(false)

func _style_panel(bg := C_BG, border := C_BORDER, bw := 1, rad := 4) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(rad)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	return sb

func _style_btn(btn: Button, active := false) -> void:
	var n := _style_panel(C_BG_SEL if active else Color(0.11, 0.10, 0.08, 0.88), C_GOLD if active else C_BORDER, 2 if active else 1, 4)
	var h := _style_panel(Color(0.22, 0.18, 0.11, 0.94), C_GOLD, 1, 4)
	var p := _style_panel(Color(0.28, 0.22, 0.12, 0.96), C_GOLD, 2, 4)
	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("pressed", p)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", C_GOLD if active else C_TEXT)
	btn.add_theme_color_override("font_hover_color", C_GOLD)
	btn.add_theme_color_override("font_pressed_color", C_GOLD)
	btn.add_theme_font_size_override("font_size", 12)
	btn.focus_mode = Control.FOCUS_NONE

func _build_vignette() -> void:
	_vignette = ColorRect.new()
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.color = Color(0.55, 0.04, 0.04, 0.0)
	add_child(_vignette)

func _build_top_bar() -> void:
	var wrap := CenterContainer.new()
	wrap.set_anchors_preset(Control.PRESET_TOP_WIDE)
	wrap.offset_top = 8
	wrap.offset_bottom = 44
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wrap)

	_top_bar = PanelContainer.new()
	_top_bar.add_theme_stylebox_override("panel", _style_panel(C_BG, C_BORDER, 1, 5))
	wrap.add_child(_top_bar)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	_top_bar.add_child(hb)

	_btn_mode_a = Button.new()
	_btn_mode_a.text = "Mode A · Tactical"
	_btn_mode_a.pressed.connect(func(): mode_switched.emit(HybridSim.ControlMode.MODE_A_TACTICAL))
	hb.add_child(_btn_mode_a)

	_btn_mode_b = Button.new()
	_btn_mode_b.text = "Mode B · Direct + Tactical"
	_btn_mode_b.pressed.connect(func(): mode_switched.emit(HybridSim.ControlMode.MODE_B_HYBRID))
	hb.add_child(_btn_mode_b)

	var sep := VSeparator.new()
	hb.add_child(sep)

	_lbl_counts = Label.new()
	_lbl_counts.text = "Lus 13  ·  Rom 20"
	_lbl_counts.add_theme_color_override("font_color", C_TEXT)
	_lbl_counts.add_theme_font_size_override("font_size", 13)
	hb.add_child(_lbl_counts)

	var sep2 := VSeparator.new()
	hb.add_child(sep2)

	_btn_pause = Button.new()
	_btn_pause.text = "[Space] Pause"
	_style_btn(_btn_pause)
	_btn_pause.pressed.connect(func(): pause_toggled.emit())
	hb.add_child(_btn_pause)

	_btn_sky = Button.new()
	_btn_sky.text = "Day [N]"
	_style_btn(_btn_sky)
	_btn_sky.pressed.connect(func(): sky_cycled.emit())
	hb.add_child(_btn_sky)

	_btn_help = Button.new()
	_btn_help.text = "[F1] Controls"
	_style_btn(_btn_help)
	_btn_help.pressed.connect(func(): toggle_help())
	hb.add_child(_btn_help)

func _build_pause_banner() -> void:
	var wrap := CenterContainer.new()
	wrap.set_anchors_preset(Control.PRESET_TOP_WIDE)
	wrap.offset_top = 48
	wrap.offset_bottom = 76
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wrap)

	_pause_banner = PanelContainer.new()
	_pause_banner.add_theme_stylebox_override("panel", _style_panel(Color(0.16, 0.12, 0.06, 0.90), C_GOLD, 1, 4))
	_pause_banner.visible = false
	wrap.add_child(_pause_banner)

	var l := Label.new()
	l.text = "TACTICAL PAUSE  —  Left-drag select squads · Right-drag position & orientation · Space to resume"
	l.add_theme_color_override("font_color", C_GOLD)
	l.add_theme_font_size_override("font_size", 12)
	_pause_banner.add_child(l)

func _build_bottom_dock() -> void:
	_bottom_dock = VBoxContainer.new()
	_bottom_dock.anchor_left = 0.0
	_bottom_dock.anchor_right = 0.0
	_bottom_dock.anchor_top = 1.0
	_bottom_dock.anchor_bottom = 1.0
	_bottom_dock.offset_left = 12
	_bottom_dock.offset_top = -138
	_bottom_dock.offset_right = 620
	_bottom_dock.offset_bottom = -8
	_bottom_dock.add_theme_constant_override("separation", 5)
	add_child(_bottom_dock)

	# Row 1: Viriato compact direct-combat strip
	_hero_panel = PanelContainer.new()
	_hero_panel.add_theme_stylebox_override("panel", _style_panel(C_BG, C_BORDER, 1, 4))
	_bottom_dock.add_child(_hero_panel)

	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 10)
	_hero_panel.add_child(hrow)

	var vname := Label.new()
	vname.text = "VIRIATO"
	vname.add_theme_color_override("font_color", C_GOLD)
	vname.add_theme_font_size_override("font_size", 12)
	hrow.add_child(vname)

	# HP + Stamina stacked slim bars
	var bars := VBoxContainer.new()
	bars.custom_minimum_size = Vector2(138, 18)
	bars.add_theme_constant_override("separation", 3)
	hrow.add_child(bars)

	var hp_bg := ColorRect.new()
	hp_bg.custom_minimum_size = Vector2(138, 8)
	hp_bg.color = Color(0.18, 0.14, 0.12, 0.9)
	bars.add_child(hp_bg)
	_hp_fill = ColorRect.new()
	_hp_fill.size = Vector2(138, 8)
	_hp_fill.color = Color(0.42, 0.78, 0.36)
	hp_bg.add_child(_hp_fill)

	var sta_bg := ColorRect.new()
	sta_bg.custom_minimum_size = Vector2(138, 5)
	sta_bg.color = Color(0.16, 0.15, 0.12, 0.9)
	bars.add_child(sta_bg)
	_sta_fill = ColorRect.new()
	_sta_fill.size = Vector2(138, 5)
	_sta_fill.color = Color(0.88, 0.74, 0.34)
	sta_bg.add_child(_sta_fill)

	_lbl_hero_hp = Label.new()
	_lbl_hero_hp.text = "165"
	_lbl_hero_hp.add_theme_color_override("font_color", C_TEXT)
	_lbl_hero_hp.add_theme_font_size_override("font_size", 11)
	hrow.add_child(_lbl_hero_hp)

	_lbl_weapon = Label.new()
	_lbl_weapon.text = "[Q] Falcata"
	_lbl_weapon.add_theme_color_override("font_color", C_GOLD)
	_lbl_weapon.add_theme_font_size_override("font_size", 12)
	hrow.add_child(_lbl_weapon)

	_lbl_ammo = Label.new()
	_lbl_ammo.text = "[F] Javelins: 5"
	_lbl_ammo.add_theme_color_override("font_color", C_TEXT)
	_lbl_ammo.add_theme_font_size_override("font_size", 12)
	hrow.add_child(_lbl_ammo)

	# Row 2: 3 Squad buttons (+ All)
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 6)
	_bottom_dock.add_child(srow)

	for k in [1, 2, 3]:
		var b := Button.new()
		b.custom_minimum_size = Vector2(142, 30)
		_style_btn(b, k == 1)
		b.pressed.connect(func(): squad_clicked.emit(k))
		srow.add_child(b)
		_squad_btns[k] = b

	var b_all := Button.new()
	b_all.text = "[4] All"
	b_all.custom_minimum_size = Vector2(62, 30)
	_style_btn(b_all, false)
	b_all.pressed.connect(func(): squad_clicked.emit(4))
	srow.add_child(b_all)

	# Row 3: Quick tactical command strip
	var orow := HBoxContainer.new()
	orow.add_theme_constant_override("separation", 5)
	_bottom_dock.add_child(orow)

	for pair in [["[Z] Follow", "follow"], ["[X] Defend", "defend"], ["[C] Attack", "attack"], ["[V] Retreat", "retreat"], ["[Tab] Form", "form"]]:
		var ob := Button.new()
		ob.text = pair[0]
		_style_btn(ob, false)
		ob.add_theme_font_size_override("font_size", 11)
		var kind_s: String = pair[1]
		ob.pressed.connect(func(): quick_order_clicked.emit(kind_s))
		orow.add_child(ob)

	var hint_bg := PanelContainer.new()
	hint_bg.add_theme_stylebox_override("panel", _style_panel(Color(0.06, 0.05, 0.04, 0.76), Color(0.45, 0.38, 0.24, 0.45), 1, 3))
	_bottom_dock.add_child(hint_bg)
	_hint_lbl = Label.new()
	_hint_lbl.text = "WASD Move · Shift Sprint · Ctrl Dodge · LMB Strike · RMB Block/Parry · Q Weapon · F Javelin · E Interact · M Switch Mode"
	_hint_lbl.add_theme_color_override("font_color", C_TEXT)
	_hint_lbl.add_theme_font_size_override("font_size", 11)
	hint_bg.add_child(_hint_lbl)

func _build_start_overlay() -> void:
	_start_overlay = ColorRect.new()
	_start_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_start_overlay.color = Color(0.05, 0.04, 0.03, 0.62)
	add_child(_start_overlay)

	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_start_overlay.add_child(cc)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(640, 0)
	card.add_theme_stylebox_override("panel", _style_panel(Color(0.09, 0.08, 0.06, 0.94), C_GOLD, 2, 6))
	cc.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var title := Label.new()
	title.text = "SENTINEL  —  HYBRID COMBAT EXPERIMENT"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", C_GOLD)
	title.add_theme_font_size_override("font_size", 20)
	vb.add_child(title)

	var sub := Label.new()
	sub.text = "O Vau Gorge  ·  Viriato + 12 Lusitanians vs 20 Romans & Supply Cart\nTest the exact same battle in both control modes (press [M] anytime to switch live):"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_color", C_TEXT)
	sub.add_theme_font_size_override("font_size", 13)
	vb.add_child(sub)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(row)

	var btn_a := Button.new()
	btn_a.custom_minimum_size = Vector2(285, 92)
	btn_a.text = "MODE A — Pure Tactical Command\n\nCommand Viriato & 3 squads from above\nClick/Drag select · Right-drag move & orient"
	_style_btn(btn_a, false)
	btn_a.add_theme_font_size_override("font_size", 13)
	btn_a.pressed.connect(func():
		_start_overlay.visible = false
		mode_chosen.emit(HybridSim.ControlMode.MODE_A_TACTICAL))
	row.add_child(btn_a)

	var btn_b := Button.new()
	btn_b.custom_minimum_size = Vector2(285, 92)
	btn_b.text = "MODE B — Direct Control + Tactical\n\nFight as Viriato (WASD · Falcata · Spear · Parry)\nLead squads live [1-4, Z/X/C/V] or in [Space] Pause"
	_style_btn(btn_b, true)
	btn_b.add_theme_font_size_override("font_size", 13)
	btn_b.pressed.connect(func():
		_start_overlay.visible = false
		mode_chosen.emit(HybridSim.ControlMode.MODE_B_HYBRID))
	row.add_child(btn_b)

	var foot := Label.new()
	foot.text = "Objective: Break the Roman escort or seize the Supply Cart · Trigger the Timber Trap or War Brazier along the gorge"
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	foot.add_theme_color_override("font_color", C_MUTED)
	foot.add_theme_font_size_override("font_size", 11)
	vb.add_child(foot)

func _build_help_overlay() -> void:
	_help_overlay = ColorRect.new()
	_help_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_help_overlay.color = Color(0.04, 0.04, 0.03, 0.68)
	_help_overlay.visible = false
	add_child(_help_overlay)

	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_help_overlay.add_child(cc)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(620, 0)
	card.add_theme_stylebox_override("panel", _style_panel(Color(0.09, 0.08, 0.06, 0.96), C_GOLD, 2, 6))
	cc.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)

	var title := Label.new()
	title.text = "CONTROLS  —  MODE A vs MODE B"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", C_GOLD)
	title.add_theme_font_size_override("font_size", 16)
	vb.add_child(title)

	var body := Label.new()
	body.text = """MODE B — Direct Control (Viriato) + Tactical Command
  WASD / Arrows      Move Viriato   |   Shift   Sprint   |   Ctrl   Dodge step
  Left Mouse         Strike (Falcata 3-hit combo  OR  Spear long thrust)
  Right Mouse        Hold Caetra Shield Block  (time right before impact = Perfect Parry!)
  Q                  Swap Falcata <-> Spear
  F                  Throw Javelin toward cursor
  E                  Interact (Timber Trap, Javelin Bundles, War Brazier, Supply Cart)
  1 / 2 / 3 / 4      Select Squads (Blades / Spears / Slingers / All)
  Z / X / C / V      Live Orders: Follow Viriato / Defend at cursor / Attack / Retreat
  Tab                Cycle Formation (Line / Wedge / Open Skirmish)
  Space              Tactical Pause (free mouse: drag-select & right-drag orient squads!)

MODE A — Pure Tactical Command
  WASD / Middle-Drag Pan camera   |   Mouse Wheel   Zoom
  Left Click / Drag  Select Viriato (0) or Squads (1-3, 4 = All)
  Right Click / Drag Move, Defend & Orient (shows live spaced formation slots)
  Right Click Enemy  Attack target squad   |   V / R   Retreat   |   Tab   Formation
  Space              Toggle Tactical Pause

SHARED
  M                  Switch live between Mode A and Mode B
  N                  Cycle Day / Rain / Night   |   F1   Close Controls"""
	body.add_theme_color_override("font_color", C_TEXT)
	body.add_theme_font_size_override("font_size", 12)
	vb.add_child(body)

	var close := Button.new()
	close.text = "Close [F1 / Esc]"
	_style_btn(close, true)
	close.pressed.connect(func(): _help_overlay.visible = false)
	vb.add_child(close)

func _build_end_overlay() -> void:
	_end_overlay = ColorRect.new()
	_end_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_overlay.color = Color(0.05, 0.04, 0.03, 0.68)
	_end_overlay.visible = false
	add_child(_end_overlay)

	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_overlay.add_child(cc)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(480, 0)
	card.add_theme_stylebox_override("panel", _style_panel(Color(0.09, 0.08, 0.06, 0.96), C_GOLD, 2, 6))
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
	_end_body.add_theme_color_override("font_color", C_TEXT)
	_end_body.add_theme_font_size_override("font_size", 13)
	vb.add_child(_end_body)

	var brow := HBoxContainer.new()
	brow.alignment = BoxContainer.ALIGNMENT_CENTER
	brow.add_theme_constant_override("separation", 10)
	vb.add_child(brow)

	_btn_switch_end = Button.new()
	_style_btn(_btn_switch_end, true)
	_btn_switch_end.pressed.connect(func():
		_end_overlay.visible = false
		var other := HybridSim.ControlMode.MODE_A_TACTICAL if _cur_mode == HybridSim.ControlMode.MODE_B_HYBRID else HybridSim.ControlMode.MODE_B_HYBRID
		replay_requested.emit(other))
	brow.add_child(_btn_switch_end)

	_btn_replay_end = Button.new()
	_btn_replay_end.text = "Replay Same Mode"
	_style_btn(_btn_replay_end, false)
	_btn_replay_end.pressed.connect(func():
		_end_overlay.visible = false
		replay_requested.emit(_cur_mode))
	brow.add_child(_btn_replay_end)

	var bq := Button.new()
	bq.text = "Quit"
	_style_btn(bq, false)
	bq.pressed.connect(func(): quit_requested.emit())
	brow.add_child(bq)

func set_in_game_visible(v: bool) -> void:
	_top_bar.visible = v
	_bottom_dock.visible = v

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
	_pause_banner.visible = paused
	_btn_pause.text = "[Space] Resume" if paused else "[Space] Pause"
	_style_btn(_btn_pause, paused)

func set_sky_name(nm: String) -> void:
	_btn_sky.text = "%s [N]" % nm

func show_end_screen(res: Dictionary, mode: int) -> void:
	_cur_mode = mode
	var win := str(res.get("verdict", "")) == "VICTORY"
	_end_title.text = "VICTORY" if win else "DEFEAT"
	_end_title.add_theme_color_override("font_color", C_GOLD if win else C_ROM)
	var other_name := "Mode A (Tactical)" if mode == HybridSim.ControlMode.MODE_B_HYBRID else "Mode B (Direct + Tactical)"
	_btn_switch_end.text = "Test %s" % other_name
	_end_body.text = "%s  ·  Duration: %.1fs\nLusitanians Standing: %d / 13   ·   Romans Fallen / Routed: %d / %d\nViriato Kills: %d   ·   Perfect Parries: %d   ·   Javelin Hits: %d\nSupply Cart: %s   ·   Timber Trap: %s   ·   War Brazier: %s" % [
		str(res.get("mode", "")),
		float(res.get("duration_s", 0.0)),
		int(res.get("lus_alive", 0)),
		int(res.get("rom_dead", 0)),
		int(res.get("rom_routed", 0)),
		int(res.get("hero_kills", 0)),
		int(res.get("hero_parries", 0)),
		int(res.get("hero_throws_hit", 0)),
		"Seized" if bool(res.get("cart_captured", false)) else "Not seized",
		"Sprung" if bool(res.get("trap_sprung", false)) else "Unused",
		"Lit" if bool(res.get("brazier_lit", false)) else "Unlit",
	]
	_end_overlay.visible = true

func sync(sim: HybridSim) -> void:
	if sim == null: return
	_cur_mode = sim.control_mode
	var is_b := (sim.control_mode == HybridSim.ControlMode.MODE_B_HYBRID)
	_style_btn(_btn_mode_a, not is_b)
	_style_btn(_btn_mode_b, is_b)

	var lus_a := 0
	for f in sim.fighters:
		if f.side == "lus" and f.alive and not f.extracted: lus_a += 1
	var rom_a := 0
	for rsq in sim.rom_squads:
		if not rsq.routed: rom_a += rsq.alive_count()
	_lbl_counts.text = "Lus %d/13   ·   Rom %d/20%s" % [lus_a, rom_a, "   ·   Cart Seized" if (sim.cart != null and sim.cart.captured) else ""]

	if sim.hero != null:
		var h := sim.hero
		var hp_f := clampf(h.hp / maxf(h.max_hp, 1.0), 0.0, 1.0)
		var st_f := clampf(h.stamina / 100.0, 0.0, 1.0)
		_hp_fill.size.x = 138.0 * hp_f
		_hp_fill.color = Color(0.88, 0.28, 0.22) if hp_f < 0.38 else Color(0.42, 0.78, 0.36)
		_sta_fill.size.x = 138.0 * st_f
		_lbl_hero_hp.text = "%d" % int(ceilf(maxf(h.hp, 0.0))) if h.alive else "FALLEN"
		_lbl_weapon.text = "[Q] Spear" if h.weapon == HybridSim.WeaponKind.SPEAR else "[Q] Falcata"
		_lbl_ammo.text = "[F] Javelins: %d" % h.ammo
		# Subtle crimson hurt vignette on hit / low HP in Mode B
		var vig_a := 0.0
		if is_b and h.alive:
			if h.hit_flash_t > 0.0: vig_a = 0.22
			elif hp_f < 0.35: vig_a = 0.08 + sin(sim.sim_time * 4.5) * 0.04
		_vignette.color.a = lerpf(_vignette.color.a, vig_a, 0.25)

	var form_short := ["LINE", "WDG", "OPEN"]
	var ord_short := {"follow": "FOL", "defend": "HOLD", "move": "MOV", "attack": "ATK", "retreat": "RET", "patrol": "PAT"}
	for sq in sim.lus_squads:
		if not _squad_btns.has(sq.key): continue
		var btn: Button = _squad_btns[sq.key]
		var al := sq.alive_count()
		var fm: String = form_short[clampi(int(sq.formation), 0, 2)]
		var od: String = str(ord_short.get(sq.order, sq.order.to_upper()))
		btn.text = "[%d] %s %d · %s · %s" % [sq.key, sq.name, al, fm, od]
		_style_btn(btn, sq.selected and al > 0)
		btn.disabled = (al == 0)

	_hint_lbl.text = "WASD Move · Shift Sprint · Ctrl Dodge · LMB Strike · RMB Block/Parry · Q Weapon · F Javelin · E Interact · M Switch Mode" if is_b else "WASD/MMB Pan · Wheel Zoom · LMB Drag Select · RMB Drag Move & Orient · V Retreat · Tab Form · M Switch Mode"
