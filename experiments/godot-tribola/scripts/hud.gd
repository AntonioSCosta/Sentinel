class_name Hud
extends CanvasLayer
## T2.0 interface, in three zones so nothing has to be read twice:
##  - the SELECTED BAND: three cards bottom-left, the chosen one larger and gold;
##  - the AVAILABLE ORDERS: one strip above the cards, listing only what that band can do right now;
##  - the CURRENT OBJECTIVE: one line top-centre.
## Everything technical (controls, speed) hides behind H. Text over the scenery sits on a soft dark plate.
## What a thing in the scene is, and why an order on it would or would not work, appears at the cursor and over the
## thing itself (boulders, cart) instead of in a permanent list.

var font: FontFile
var title_font: FontFile
var clock: Label
var objective: Label
var objective_plate: PanelContainer
var cards := {}              # Squad -> card dict (panel, name, count, state, bar fill)
var card_row: HBoxContainer
var orders: Label
var orders_plate: PanelContainer
var hint: Label              # a transient piece of advice, only while there is something to say
var hint_plate: PanelContainer
var help: Label
var help_plate: PanelContainer
var end_panel: PanelContainer
var end_text: Label
var tags := {}               # Squad -> Label: the band's key and name over its men, constant size on screen
var prep_tags := {}          # Squad -> Label at the end of its prepared-order line ("2 · on signal")
var boulder_tags := {}       # Boulder -> {box, title, bar, fill}
var cart_tag: VBoxContainer
var cart_state: Label
var cart_reason: Label
var tip_plate: PanelContainer
var tip_title: Label
var tip_reason: Label
var overlay: Control         # holds the tags, under the panels
var hero_box: Control        # third person: Viriato's health, stamina and the blow being charged
var hero_hp: ColorRect
var hero_st: ColorRect
var hero_ch: ColorRect
var hero_dot: ColorRect
var hero_label: Label
var hero_jav: Label

const GOLD := Color(1.0, 0.86, 0.42)
const PAPER := Color(0.93, 0.89, 0.8)
const OK := Color(0.66, 0.95, 0.58)
const BUSY := Color(1.0, 0.66, 0.5)

func _init() -> void:
	font = load("res://assets/fonts/eb-garamond-latin-400-normal.woff2")
	title_font = load("res://assets/fonts/cinzel-latin-700-normal.woff2")

func _plate(alpha := 0.5, pad := Vector2(14, 6)) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.06, 0.05, 0.04, alpha); sb.set_corner_radius_all(5)
	sb.content_margin_left = pad.x; sb.content_margin_right = pad.x; sb.content_margin_top = pad.y; sb.content_margin_bottom = pad.y
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

func _ready() -> void:
	overlay = Control.new(); overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	cart_tag = VBoxContainer.new(); cart_tag.add_theme_constant_override("separation", -2)
	cart_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cart_state = _label("", 15, Color(0.97, 0.92, 0.8), title_font)
	cart_reason = _label("", 15, Color(0.95, 0.9, 0.8))
	cart_state.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; cart_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cart_tag.add_child(cart_state); cart_tag.add_child(cart_reason)
	cart_tag.visible = false
	overlay.add_child(cart_tag)

	# clock: small, top-left, no title
	clock = _label("", 17, Color(0.92, 0.88, 0.8)); clock.modulate.a = 0.8
	clock.position = Vector2(24, 14); add_child(clock)

	# current objective: top-centre
	objective_plate = _plate(0.5, Vector2(18, 6))
	objective = _label("", 21, GOLD, title_font)
	objective.add_theme_constant_override("outline_size", 0)
	objective_plate.add_child(objective)
	objective_plate.anchor_left = 0.5; objective_plate.anchor_right = 0.5
	objective_plate.grow_horizontal = Control.GROW_DIRECTION_BOTH
	objective_plate.offset_top = 14
	add_child(objective_plate)

	# the three bands as cards, bottom-left
	card_row = HBoxContainer.new(); card_row.add_theme_constant_override("separation", 8)
	card_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_row.anchor_top = 1.0; card_row.anchor_bottom = 1.0; card_row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	card_row.offset_left = 22; card_row.offset_bottom = -20
	add_child(card_row)

	# available orders, above the cards
	orders_plate = _plate(0.5, Vector2(12, 5))
	orders = _label("", 17, Color(0.95, 0.92, 0.84))
	orders.add_theme_constant_override("outline_size", 0)
	orders_plate.add_child(orders)
	orders_plate.anchor_top = 1.0; orders_plate.anchor_bottom = 1.0; orders_plate.grow_vertical = Control.GROW_DIRECTION_BEGIN
	orders_plate.offset_left = 22; orders_plate.offset_bottom = -104
	add_child(orders_plate)

	# transient advice, under the objective
	hint_plate = _plate(0.55, Vector2(16, 6))
	hint = _label("", 19, Color(0.97, 0.93, 0.83))
	hint.add_theme_constant_override("outline_size", 0)
	hint_plate.add_child(hint)
	hint_plate.anchor_left = 0.5; hint_plate.anchor_right = 0.5
	hint_plate.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hint_plate.offset_top = 62   # under the objective: what just happened to the last order
	hint_plate.visible = false
	add_child(hint_plate)

	# the cursor tip
	tip_plate = _plate(0.72, Vector2(12, 7))
	var tv := VBoxContainer.new(); tv.add_theme_constant_override("separation", -1)
	tip_title = _label("", 18, GOLD, title_font); tip_title.add_theme_constant_override("outline_size", 0)
	tip_reason = _label("", 17, PAPER); tip_reason.add_theme_constant_override("outline_size", 0)
	tv.add_child(tip_title); tv.add_child(tip_reason)
	tip_plate.add_child(tv)
	tip_plate.visible = false
	add_child(tip_plate)

	# help: only on H
	help_plate = _plate(0.78, Vector2(18, 12))
	help = _label("1–3 select a squad · right click: move, attack, release a rock, take the load · X: walk / run · Shift: run this order\nCtrl + right click: prepare an order for the signal · G: carry it out now · Space: signal · R: withdraw the squad\nMouse: drag = camera · right drag = rotate · wheel = zoom · Q/E rotate · Z/C tilt · T: speed · P: pause\nV: Viriato · F2 quality · F3 performance · H hides this help", 16, Color(0.9, 0.86, 0.78))
	help.add_theme_constant_override("outline_size", 0)
	help_plate.add_child(help)
	help_plate.anchor_left = 1.0; help_plate.anchor_right = 1.0; help_plate.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	help_plate.offset_top = 16; help_plate.offset_right = -22
	help_plate.visible = false
	add_child(help_plate)

	_build_hero()
	end_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.08, 0.07, 0.05, 0.86); sb.set_corner_radius_all(6)
	sb.content_margin_left = 34; sb.content_margin_right = 34; sb.content_margin_top = 24; sb.content_margin_bottom = 24
	end_panel.add_theme_stylebox_override("panel", sb)
	end_panel.anchor_left = 0.5; end_panel.anchor_right = 0.5; end_panel.anchor_top = 0.5; end_panel.anchor_bottom = 0.5
	end_panel.offset_left = -300; end_panel.offset_right = 300; end_panel.offset_top = -170; end_panel.offset_bottom = 170
	end_text = _label("", 21, Color(0.95, 0.9, 0.8))
	end_panel.add_child(end_text)
	end_panel.visible = false
	add_child(end_panel)

## Third-person readout, bottom-centre: one bar for his health, a thinner one under it for the shield's stamina, a
## gold line over them that fills while a blow is charged, and a point where he looks.
func _build_hero() -> void:
	hero_box = Control.new(); hero_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	hero_box.visible = false
	add_child(hero_box)
	var bar := func(y: float, h: float, col: Color) -> ColorRect:
		var back := ColorRect.new(); back.color = Color(0, 0, 0, 0.45); back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		back.anchor_left = 1.0; back.anchor_right = 1.0; back.anchor_top = 1.0; back.anchor_bottom = 1.0
		back.offset_left = -300; back.offset_right = -40; back.offset_top = y; back.offset_bottom = y + h
		hero_box.add_child(back)
		var fill := ColorRect.new(); fill.color = col; fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fill.set_anchors_preset(Control.PRESET_FULL_RECT); fill.anchor_right = 1.0
		back.add_child(fill)
		return fill
	hero_ch = bar.call(-62.0, 4.0, GOLD)
	hero_hp = bar.call(-52.0, 10.0, Color(0.86, 0.34, 0.27))
	hero_st = bar.call(-39.0, 5.0, Color(0.84, 0.82, 0.74))
	hero_label = _label("Viriato", 16, PAPER); hero_label.add_theme_constant_override("outline_size", 4)
	hero_label.anchor_left = 1.0; hero_label.anchor_right = 1.0; hero_label.anchor_top = 1.0; hero_label.anchor_bottom = 1.0
	hero_label.offset_left = -300; hero_label.offset_top = -92; hero_label.offset_bottom = -68
	hero_box.add_child(hero_label)
	hero_jav = _label("", 14, Color(0.84, 0.82, 0.74)); hero_jav.add_theme_constant_override("outline_size", 3)
	hero_jav.anchor_left = 1.0; hero_jav.anchor_right = 1.0; hero_jav.anchor_top = 1.0; hero_jav.anchor_bottom = 1.0
	hero_jav.offset_left = -300; hero_jav.offset_top = -34; hero_jav.offset_bottom = -12
	hero_box.add_child(hero_jav)
	hero_dot = ColorRect.new(); hero_dot.color = Color(1, 0.92, 0.6, 0.55); hero_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero_dot.set_anchors_preset(Control.PRESET_CENTER); hero_dot.custom_minimum_size = Vector2(4, 4)
	hero_dot.offset_left = -2; hero_dot.offset_right = 2; hero_dot.offset_top = -2; hero_dot.offset_bottom = 2
	hero_box.add_child(hero_dot)

var danger: ColorRect

## The screen edge reddens when Viriato is struck and pulses while his life is low (0..1).
func set_danger(v: float) -> void:
	if danger == null:
		if v <= 0.01: return
		danger = ColorRect.new(); danger.mouse_filter = Control.MOUSE_FILTER_IGNORE
		danger.set_anchors_preset(Control.PRESET_FULL_RECT)
		var sh := Shader.new()
		sh.code = "shader_type canvas_item;\nuniform float strength = 0.0;\nvoid fragment() {\n\tvec2 q = (UV - 0.5) * vec2(1.0, 0.8);\n\tfloat v = smoothstep(0.3, 0.72, length(q));\n\tCOLOR = vec4(0.5, 0.04, 0.02, v * strength);\n}"
		var sm := ShaderMaterial.new(); sm.shader = sh
		danger.material = sm
		overlay.add_child(danger); overlay.move_child(danger, 0)
	danger.visible = v > 0.01
	(danger.material as ShaderMaterial).set_shader_parameter("strength", clampf(v, 0.0, 0.85))

## `tier`: 0 wind high, 1 low, 2 exhausted. `jav`: javelins left; `aiming`: one is in his hand.
func set_hero(on: bool, hp: float, stamina: float, charge: float, guarding: bool, tier := 0, jav := 0, aiming := false) -> void:
	hero_box.visible = on
	if not on: return
	hero_hp.anchor_right = clampf(hp, 0.0, 1.0)
	hero_st.anchor_right = clampf(stamina, 0.0, 1.0)
	hero_ch.anchor_right = clampf(charge, 0.0, 1.0)
	hero_st.color = [Color(0.95, 0.9, 0.7) if guarding else Color(0.84, 0.82, 0.74), Color(0.93, 0.72, 0.3), Color(0.86, 0.34, 0.27)][tier]
	hero_label.text = "Viriato" if tier < 2 else "Viriato · out of breath"
	hero_jav.text = ("Javelin ready  ·  %d" % jav) if aiming else ("Javelins  %d" % jav)
	hero_jav.modulate.a = 1.0 if aiming else (0.55 if jav > 0 else 0.3)
	hero_dot.color = Color(1, 0.8, 0.3, 0.95) if aiming else Color(1, 0.92, 0.6, 0.9 if guarding else 0.55)
	var ds := 5.0 if aiming else 2.0
	hero_dot.offset_left = -ds; hero_dot.offset_right = ds; hero_dot.offset_top = -ds; hero_dot.offset_bottom = ds

func _label(t: String, size: int, col: Color, f: FontFile = null) -> Label:
	var l := Label.new(); l.text = t
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", f if f != null else font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.65))
	return l

func toggle_help() -> void:
	help_plate.visible = not help_plate.visible

func _make_card(sq: Squad) -> Dictionary:
	var panel := PanelContainer.new(); panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 1)
	var top := HBoxContainer.new(); top.add_theme_constant_override("separation", 8)
	var key := _label(str(sq.key), 20, GOLD, title_font); key.add_theme_constant_override("outline_size", 0)
	var nm := _label(sq.name, 19, PAPER); nm.add_theme_constant_override("outline_size", 0)
	var cnt := _label("", 18, PAPER); cnt.add_theme_constant_override("outline_size", 0)
	cnt.size_flags_horizontal = Control.SIZE_EXPAND_FILL; cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var gait := _label("", 13, Color(0.78, 0.74, 0.62)); gait.add_theme_constant_override("outline_size", 0)
	top.add_child(key); top.add_child(nm); top.add_child(gait); top.add_child(cnt)
	var bar := ColorRect.new(); bar.custom_minimum_size = Vector2(0, 4); bar.color = Color(1, 1, 1, 0.12); bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := ColorRect.new(); fill.color = GOLD; fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.set_anchors_preset(Control.PRESET_FULL_RECT); fill.anchor_right = 1.0
	bar.add_child(fill)
	var wind := ColorRect.new(); wind.custom_minimum_size = Vector2(0, 2); wind.color = Color(1, 1, 1, 0.08); wind.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var wfill := ColorRect.new(); wfill.color = Color(0.62, 0.74, 0.8); wfill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wfill.set_anchors_preset(Control.PRESET_FULL_RECT); wfill.anchor_right = 1.0
	wind.add_child(wfill)
	var st := _label("", 16, Color(0.86, 0.82, 0.74)); st.add_theme_constant_override("outline_size", 0)
	v.add_child(top); v.add_child(bar); v.add_child(wind); v.add_child(st)
	panel.add_child(v)
	card_row.add_child(panel)
	return {"panel": panel, "key": key, "name": nm, "count": cnt, "state": st, "fill": fill, "gait": gait, "wind": wfill}

func _style_card(c: Dictionary, selected: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.085, 0.06, 0.72) if selected else Color(0.05, 0.045, 0.04, 0.42)
	sb.set_corner_radius_all(5)
	sb.border_color = GOLD if selected else Color(1, 1, 1, 0.0)
	sb.set_border_width_all(2 if selected else 0)
	sb.content_margin_left = 12; sb.content_margin_right = 12; sb.content_margin_top = 6 if selected else 4; sb.content_margin_bottom = 6 if selected else 4
	(c["panel"] as PanelContainer).add_theme_stylebox_override("panel", sb)
	(c["panel"] as PanelContainer).custom_minimum_size = Vector2(190 if selected else 150, 0)
	(c["panel"] as PanelContainer).modulate.a = 1.0 if selected else 0.8

func refresh(m: Match, selected: Squad, speed: float, paused: bool) -> void:
	orders_plate.offset_bottom = -(card_row.size.y + 30.0)   # the strip sits on the cards, however tall they grow
	var t := int(m.time)
	clock.text = "%d:%02d%s%s" % [t / 60, t % 60, "" if speed == 1.0 else "  ×%d" % int(speed), "  · paused" if paused else ""]
	for sq in m.lus:
		if not cards.has(sq): cards[sq] = _make_card(sq)
		var c: Dictionary = cards[sq]
		var is_sel := sq == selected
		_style_card(c, is_sel)
		var carry := 0
		for a in sq.alive_members():
			if a.carrying: carry += 1
		var n := sq.count()
		(c["count"] as Label).text = "%d/%d" % [n, sq.start_count]
		(c["fill"] as ColorRect).anchor_right = float(n) / maxf(sq.start_count, 1)
		var state := "out of the field" if n == 0 and sq.order == "retreat" else ("lost" if n == 0 else _state(sq))
		if carry > 0: state += " · %d carrying the load" % carry
		if not sq.prepared.is_empty(): state += "\non signal: " + m.prepared_text(sq)
		if n > 0 and sq.winded: state += " · out of breath"
		(c["state"] as Label).text = state
		var gl := c["gait"] as Label
		gl.text = "" if n == 0 else ("RUN" if sq.gait_run else "WALK")
		gl.add_theme_color_override("font_color", Color(0.95, 0.78, 0.4) if sq.gait_run and not sq.winded else Color(0.78, 0.74, 0.62))
		var wf := c["wind"] as ColorRect
		wf.anchor_right = clampf(sq.breath / 100.0, 0.0, 1.0)
		wf.color = Color(0.9, 0.5, 0.35) if sq.winded else Color(0.62, 0.74, 0.8)
		(c["name"] as Label).add_theme_color_override("font_color", GOLD if is_sel else PAPER)
		(c["state"] as Label).visible = is_sel or n == 0 or sq.order != "hold" or not sq.prepared.is_empty()

## Screen-space tags, placed every frame: each band's key and name a little above its men (fixed size on screen,
## faded while the band is hidden, gold when selected), the loose boulders with their lever bar, and over the cart
## its load. `hover` is what the cursor is on ("cart" / a Boulder / null): that thing shows its reason in full.
func place_tags(m: Match, cam: Camera3D, selected: Squad, show: bool, hover = null) -> void:
	for sq in m.lus:
		if not tags.has(sq):
			var l := _label("", 15, Color.WHITE, title_font)
			l.add_theme_constant_override("outline_size", 5)
			overlay.add_child(l); tags[sq] = l
		var l: Label = tags[sq]
		var n := sq.count()
		var at := Vector3.ZERO
		if n > 0:
			var c := sq.centroid()
			at = Vector3(c.x, m.terrain.height_at(c.x, c.y) + 2.6, c.y)
		l.visible = show and n > 0 and not cam.is_position_behind(at)
		if not l.visible: continue
		l.text = "%d %s" % [sq.key, sq.name]
		var col := GOLD if sq == selected else PAPER
		col.a = 0.6 if sq.hidden else 1.0
		l.add_theme_color_override("font_color", col)
		l.reset_size()
		l.position = cam.unproject_position(at) - Vector2(l.size.x * 0.5, l.size.y)
	for sq in m.lus:
		if not prep_tags.has(sq):
			var pl := _label("", 14, GOLD, title_font); pl.add_theme_constant_override("outline_size", 5)
			overlay.add_child(pl); prep_tags[sq] = pl
		var pt: Label = prep_tags[sq]
		var to := m.prepared_point(sq)
		pt.visible = show and to != Vector3.INF and sq.count() > 0 and not cam.is_position_behind(to + Vector3(0, 2.0, 0))
		if pt.visible:
			pt.text = "%d · on signal" % sq.key
			pt.reset_size()
			pt.position = cam.unproject_position(to + Vector3(0, 2.0, 0)) - Vector2(pt.size.x * 0.5, pt.size.y)
	for b in m.boulders:
		if not boulder_tags.has(b):
			var box := VBoxContainer.new(); box.mouse_filter = Control.MOUSE_FILTER_IGNORE; box.add_theme_constant_override("separation", 1)
			var title := _label("", 15, GOLD, title_font); title.add_theme_constant_override("outline_size", 5)
			title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			var bar := ColorRect.new(); bar.custom_minimum_size = Vector2(70, 5); bar.color = Color(0, 0, 0, 0.55); bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			var fill := ColorRect.new(); fill.color = GOLD; fill.mouse_filter = Control.MOUSE_FILTER_IGNORE; fill.set_anchors_preset(Control.PRESET_FULL_RECT)
			bar.add_child(fill)
			box.add_child(title); box.add_child(bar)
			overlay.add_child(box); boulder_tags[b] = {"box": box, "title": title, "bar": bar, "fill": fill}
		var bt: Dictionary = boulder_tags[b]
		var bat: Vector3 = b.global_position + Vector3(0, b.radius * 2.0 + 0.9, 0)
		var dist := cam.global_position.distance_to(bat)
		var live: bool = b.state == "perched" or b.state == "prying"
		var vis := show and live and dist < 120.0 and not cam.is_position_behind(bat)
		(bt["box"] as VBoxContainer).visible = vis
		if not vis: continue
		var prying: bool = b.state == "prying"
		(bt["title"] as Label).text = "Loose rock" if not prying else "Prying…"
		var emph: bool = (hover is Boulder and hover == b) or prying
		(bt["box"] as VBoxContainer).modulate.a = 1.0 if emph else clampf(1.15 - dist / 120.0, 0.45, 0.9)
		(bt["bar"] as ColorRect).visible = prying
		(bt["fill"] as ColorRect).anchor_right = b.pry_progress()
		(bt["box"] as VBoxContainer).reset_size()
		(bt["box"] as VBoxContainer).position = cam.unproject_position(bat) - Vector2((bt["box"] as VBoxContainer).size.x * 0.5, (bt["box"] as VBoxContainer).size.y)
	var st := m.cart_status()
	var cart_at := Vector3.ZERO
	if not st.is_empty(): cart_at = m.cart.position + Vector3(0, 3.4, 0)
	var taking := false
	for sq in m.lus:
		if sq.order == "take" and sq.count() > 0: taking = true
	var dist_c := cam.global_position.distance_to(cart_at)
	cart_tag.visible = show and m.phase == "battle" and not st.is_empty() and not cam.is_position_behind(cart_at) \
		and dist_c < (170.0 if (taking or str(hover) == "cart") else 70.0)
	if not cart_tag.visible: return
	cart_state.text = "Cart · " + st[0]
	var detail := taking or str(hover) == "cart"
	cart_reason.visible = detail
	cart_reason.text = st[1]
	var c2 := OK if st[2] == "ok" else (BUSY if st[2] == "busy" else Color(0.8, 0.78, 0.72))
	cart_reason.add_theme_color_override("font_color", c2)
	cart_tag.reset_size()
	cart_tag.position = cam.unproject_position(cart_at) - Vector2(cart_tag.size.x * 0.5, cart_tag.size.y)

## A band that has just been given an order: its card glows for a moment.
func flash_card(sq: Squad) -> void:
	if not cards.has(sq): return
	var panel := cards[sq]["panel"] as PanelContainer
	var tw := panel.create_tween()
	panel.modulate = Color(1.6, 1.4, 0.9, 1.0)
	tw.tween_property(panel, "modulate", Color(1, 1, 1, 1), 0.7)

## The tip next to the cursor, or nothing.
func show_tip(at: Vector2, title: String, reason: String, colour: String) -> void:
	if title == "":
		tip_plate.visible = false
		return
	tip_title.text = title
	tip_reason.text = reason
	tip_reason.visible = reason != ""
	tip_reason.add_theme_color_override("font_color", OK if colour == "ok" else (BUSY if colour == "busy" else PAPER))
	tip_plate.visible = true
	tip_plate.reset_size()
	var vp := get_viewport().get_visible_rect().size
	var s := tip_plate.size
	# never over the objective line at the top nor the cards at the bottom
	tip_plate.position = Vector2(clampf(at.x + 20.0, 8.0, vp.x - s.x - 8.0), clampf(at.y + 22.0, 104.0, vp.y - s.y - 130.0))

func set_objective(t: String) -> void:
	objective.text = t
	objective_plate.visible = t != ""

func set_orders(t: String) -> void:
	orders.text = t
	orders_plate.visible = t != ""

func set_hint(t: String) -> void:
	hint.text = t
	hint_plate.visible = t != ""

func _state(sq: Squad) -> String:
	match sq.order:
		"retreat": return "withdrawing"
		"attack": return "attacking"
		"pry": return "prying the rock"
		"take": return "taking the load"
		"move": return "hidden, moving" if sq.hidden else "moving"
		"follow": return "with Viriato"
	return "hidden" if sq.hidden else ("discovered" if sq.discovered else "in sight")

func show_end(s: Dictionary, seed_v: int) -> void:
	var t := int(s.get("time", 0.0))
	if String(s.get("scenario_id", "")) != "":
		var labels := {
			ScenarioConfig.OUTCOME_VICTORY: "Victory — Roman patrol defeated",
			ScenarioConfig.OUTCOME_DEFEAT: "Defeat — Lusitanian band defeated",
			ScenarioConfig.OUTCOME_DRAW: "Draw — mutual elimination",
			ScenarioConfig.OUTCOME_TIMEOUT: "Time limit reached",
			ScenarioConfig.OUTCOME_RETREAT: "Withdrawn",
		}
		var out_key := String(s.get("outcome", ""))
		var title: String = String(labels.get(out_key, "Skirmish ended"))
		var lus_alive := int(s.get("lus_alive", int(s["lus_total"]) - int(s["lus_dead"])))
		var rom_alive := int(s.get("rom_alive", int(s["rom_total"]) - int(s["rom_dead"])))
		end_text.text = "Skirmish (%s) — %s\n\nLusitanians standing: %d of %d (losses: %d)\nRomans standing: %d of %d (losses: %d)\nDuration: %d:%02d · seed %d\n\nEnter / F5: replay same seed · N: new seed" % [
			String(s.get("scenario_id", "")), title, lus_alive, int(s["lus_total"]), int(s["lus_dead"]),
			rom_alive, int(s["rom_total"]), int(s["rom_dead"]), t / 60, t % 60, seed_v]
		end_panel.visible = true
		return
	var verdict := "The load is yours." if s["secured"] > 0 else ("The band got away empty-handed." if s["men_out"] > 0 else "The band did not come back.")
	end_text.text = "Ambush over — %s\n\nBundles brought out: %d\nMen who got out: %d of %d\nLusitanian losses: %d\nRomans killed: %d of %d · fled or passed: %d\nCart %s\nDuration: %d:%02d · seed %d\n\nEnter: again · N: new seed" % [
		verdict, s["secured"], s["men_out"], s["lus_total"], s["lus_dead"], s["rom_dead"], s["rom_total"], s["rom_escaped"],
		"got through the gorge" if s["cart_escaped"] else "stayed in the gorge", t / 60, t % 60, seed_v]
	end_panel.visible = true
