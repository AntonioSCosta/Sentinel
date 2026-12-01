class_name Hud
extends CanvasLayer
## Minimal interface: title and clock, the three bands, one contextual hint line, a help panel and the end panel.

var font: FontFile
var title_font: FontFile
var clock: Label
var cards: VBoxContainer
var hint: Label
var help: Label
var end_panel: PanelContainer
var end_text: Label
var tags := {}               # Squad -> Label: the band's key and name over its men, constant size on screen
var cart_tag: VBoxContainer
var cart_state: Label
var cart_reason: Label
var overlay: Control         # holds the tags, under the panels

func _init() -> void:
	font = load("res://assets/fonts/eb-garamond-latin-400-normal.woff2")
	title_font = load("res://assets/fonts/cinzel-latin-700-normal.woff2")

func _ready() -> void:
	overlay = Control.new(); overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	cart_tag = VBoxContainer.new(); cart_tag.add_theme_constant_override("separation", -2)
	cart_state = _label("", 15, Color(0.97, 0.92, 0.8), title_font)
	cart_reason = _label("", 15, Color(0.95, 0.9, 0.8))
	cart_state.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; cart_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cart_tag.add_child(cart_state); cart_tag.add_child(cart_reason)
	cart_tag.visible = false
	overlay.add_child(cart_tag)
	var title := _label("TRIBOLA", 28, Color(0.93, 0.86, 0.72), title_font)
	title.position = Vector2(26, 16); add_child(title)
	clock = _label("", 18, Color(0.92, 0.88, 0.8))
	clock.position = Vector2(28, 54); add_child(clock)
	cards = VBoxContainer.new()
	cards.anchor_top = 1.0; cards.anchor_bottom = 1.0
	cards.offset_left = 26; cards.offset_top = -150; cards.offset_bottom = -20
	cards.add_theme_constant_override("separation", 2)
	add_child(cards)
	hint = _label("", 20, Color(0.97, 0.93, 0.83))
	hint.anchor_left = 0.5; hint.anchor_right = 0.5; hint.anchor_top = 1.0; hint.anchor_bottom = 1.0
	hint.offset_left = -560; hint.offset_right = 560; hint.offset_top = -58
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(hint)
	help = _label("1–3 escolher bando · botão direito: mover (Shift a correr), atacar, soltar pedra, levar carga\nEspaço: sinal da emboscada · R: retirar o bando · T: velocidade · P: pausa\nRato: arrastar = câmara · botão direito arrastado = rodar · roda = zoom · Q/E rodar · Z/X inclinar · H ajuda", 16, Color(0.9, 0.86, 0.78))
	help.anchor_left = 1.0; help.anchor_right = 1.0; help.offset_left = -640; help.offset_top = 18; help.offset_right = -24
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(help)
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

func _label(t: String, size: int, col: Color, f: FontFile = null) -> Label:
	var l := Label.new(); l.text = t
	l.add_theme_font_override("font", f if f != null else font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.65))
	return l

func refresh(m: Match, selected: Squad, speed: float, paused: bool) -> void:
	var t := int(m.time)
	var phase: String = {"place": "preparação", "battle": "emboscada", "end": "fim"}[m.phase]
	clock.text = "%s · %d:%02d · ×%d%s" % [phase, t / 60, t % 60, int(speed), "  (pausa)" if paused else ""]
	while cards.get_child_count() < m.lus.size():
		cards.add_child(_label("", 19, Color.WHITE))
	for i in m.lus.size():
		var sq: Squad = m.lus[i]
		var l := cards.get_child(i) as Label
		var carry := 0
		for a in sq.alive_members():
			if a.carrying: carry += 1
		var state := "fora do campo" if sq.count() == 0 and sq.order == "retreat" else ("perdido" if sq.count() == 0 else _state(sq))
		l.text = "%d  %s   %d/%d · %s%s" % [sq.key, sq.name, sq.count(), sq.start_count, state, ("  · carga %d" % carry) if carry > 0 else ""]
		l.add_theme_color_override("font_color", Color(1.0, 0.86, 0.42) if sq == selected else Color(0.9, 0.86, 0.78))

## Screen-space tags, placed every frame: each band's key and name a little above its men (fixed size on screen,
## faded while the band is hidden, gold when selected), and over the cart its load and why it can or cannot be taken.
func place_tags(m: Match, cam: Camera3D, selected: Squad, show: bool) -> void:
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
		var col := Color(1.0, 0.86, 0.42) if sq == selected else Color(0.93, 0.89, 0.8)
		col.a = 0.6 if sq.hidden else 1.0
		l.add_theme_color_override("font_color", col)
		l.reset_size()
		l.position = cam.unproject_position(at) - Vector2(l.size.x * 0.5, l.size.y)
	var st := m.cart_status()
	var cart_at := Vector3.ZERO
	if not st.is_empty(): cart_at = m.cart.position + Vector3(0, 3.4, 0)
	cart_tag.visible = show and m.phase == "battle" and not st.is_empty() and not cam.is_position_behind(cart_at) 		and cam.global_position.distance_to(cart_at) < 170.0
	if not cart_tag.visible: return
	cart_state.text = "Carroça · " + st[0]
	cart_reason.text = st[1]
	var c2 := Color(0.62, 0.95, 0.55) if st[2] == "ok" else (Color(1.0, 0.62, 0.45) if st[2] == "busy" else Color(0.8, 0.78, 0.72))
	cart_reason.add_theme_color_override("font_color", c2)
	cart_tag.reset_size()
	cart_tag.position = cam.unproject_position(cart_at) - Vector2(cart_tag.size.x * 0.5, cart_tag.size.y)

func _state(sq: Squad) -> String:
	match sq.order:
		"retreat": return "em retirada"
		"attack": return "ao ataque"
		"pry": return "a soltar a pedra"
		"take": return "a levar a carga"
		"move": return "escondido, em marcha" if sq.hidden else "em marcha"
	return "escondido" if sq.hidden else ("descoberto" if sq.discovered else "à vista")

func show_end(s: Dictionary, seed_v: int) -> void:
	var t := int(s.get("time", 0.0))
	var verdict := "A carga é vossa." if s["secured"] > 0 else ("O bando escapou de mãos vazias." if s["men_out"] > 0 else "O bando não voltou.")
	end_text.text = "Emboscada terminada — %s\n\nFardos trazidos: %d\nHomens que saíram: %d de %d\nBaixas lusitanas: %d\nRomanos mortos: %d de %d · fugiram ou passaram: %d\nCarroça %s\nDuração: %d:%02d · semente %d\n\nEnter: repetir · N: nova semente" % [
		verdict, s["secured"], s["men_out"], s["lus_total"], s["lus_dead"], s["rom_dead"], s["rom_total"], s["rom_escaped"],
		"passou o desfiladeiro" if s["cart_escaped"] else "ficou no desfiladeiro", t / 60, t % 60, seed_v]
	end_panel.visible = true
