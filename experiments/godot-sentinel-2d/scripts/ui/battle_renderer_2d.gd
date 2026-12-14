class_name BattleRenderer2D
extends Node2D
## Crisp pixel-art tactical world renderer for Eagles' Road:
## - Ground overlay (extraction refuges, G4 prep anchors, dashed order paths, live formation previews, selection ovals)
## - Fallen warriors layer (z=0)
## - Y-sorted living soldiers (75 actors), animated ox-carts, and dropped supply bundles (z=2, batched draw!)
## - Projectiles (sling stones & javelins), clean compact group badges, cart loot bars, and floating callouts (z=12)

var sim: BattleSim2D
var map: EaglesRoadMap
var planner: G4Planner2D

var unit_tex := {}
var cart_tex: Texture2D
var bundle_tex: Texture2D
var label_font: Font

# Live interaction state driven by Main
var preview_layouts: Array[Dictionary] = []
var preview_active := false
var hovered_anchor_id := ""
var hovered_rom_group: BattleSim2D.Group2D = null
var hovered_cart: BattleSim2D.SupplyCart = null

# Transient world feedback & floating callouts
var _pulse_pos := Vector2.ZERO
var _pulse_valid := true
var _pulse_t := 0.0
var _pulse_text := ""
var _floaters: Array[Dictionary] = []      # {pos, text, col, t, dur}
var _clock := 0.0

var _ground_node: _DrawProxy
var _corpse_node: _DrawProxy
var _actor_node: _DrawProxy
var _fx_node: _DrawProxy

class _DrawProxy extends Node2D:
	var owner_cb: Callable
	func _draw() -> void:
		if owner_cb.is_valid():
			owner_cb.call(self)

func setup(p_sim: BattleSim2D, p_map: EaglesRoadMap, p_planner: G4Planner2D) -> void:
	sim = p_sim
	map = p_map
	planner = p_planner
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for role in ["viriato", "espadeiro", "lanceiro", "fundeiro", "legionario", "velite"]:
		unit_tex[role] = load("res://assets/sprites/units/%s.png" % role)
	cart_tex = load("res://assets/sprites/units/ox_cart.png")
	bundle_tex = load("res://assets/sprites/props/supply_bundle.png")
	if ResourceLoader.exists("res://assets/fonts/eb-garamond-latin-600-normal.woff2"):
		label_font = load("res://assets/fonts/eb-garamond-latin-600-normal.woff2")
	else:
		label_font = ThemeDB.fallback_font

	_ground_node = _make_proxy("GroundOverlay", -1, _draw_ground_overlay)
	_corpse_node = _make_proxy("FallenLayer", 0, _draw_corpses)
	_actor_node = _make_proxy("ActorLayer", 2, _draw_actors)
	_fx_node = _make_proxy("FxOverlay", 14, _draw_fx_overlay)

func _make_proxy(n: String, z: int, cb: Callable) -> _DrawProxy:
	var p := _DrawProxy.new()
	p.name = n
	p.z_index = z
	p.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	p.owner_cb = cb
	add_child(p)
	return p

func flash_click(world_pos: Vector2, valid: bool, reason := "") -> void:
	_pulse_pos = world_pos
	_pulse_valid = valid
	_pulse_t = 0.75 if valid else 1.25
	_pulse_text = reason

func add_floater(world_pos: Vector2, text: String, col := Color(0.96, 0.88, 0.56)) -> void:
	if text.is_empty(): return
	# Deduplicate identical nearby callouts so the battlefield stays crisp and unobstructed
	for f in _floaters:
		if str(f["text"]) == text and (f["pos"] as Vector2).distance_to(world_pos) < 56.0:
			f["t"] = 0.0
			return
	_floaters.append({"pos": world_pos, "text": text, "col": col, "t": 0.0, "dur": 1.85})
	if _floaters.size() > 4:
		_floaters.remove_at(0)

func tick(dt: float) -> void:
	_clock += dt
	if _pulse_t > 0.0:
		_pulse_t = maxf(0.0, _pulse_t - dt)
	var alive_f: Array[Dictionary] = []
	for f in _floaters:
		f["t"] = float(f["t"]) + dt
		if float(f["t"]) < float(f["dur"]):
			alive_f.append(f)
	_floaters = alive_f
	_ground_node.queue_redraw()
	_corpse_node.queue_redraw()
	_actor_node.queue_redraw()
	_fx_node.queue_redraw()

# ─────────────────────────── 1. Ground Tactical Overlay ───────────────────────────

func _draw_ground_overlay(c: CanvasItem) -> void:
	if sim == null or map == null: return
	var pulse := 0.5 + 0.5 * sin(_clock * 4.2)

	# 1) Extraction zones (subtle verdant-gold sanctuary markers)
	for ex: Dictionary in map.exits:
		var r: Rect2 = ex["rect"]
		var has_boost := planner.withdrawal_speed_at(ex["center"]) > 1.1
		var fill := Color(0.32, 0.74, 0.44, 0.14 if has_boost else 0.09)
		var edge := Color(0.55, 0.88, 0.52, 0.65 if has_boost else 0.40)
		c.draw_rect(r, fill, true)
		_draw_dashed_rect(c, r, edge, 6.0, 1.2)

	# 2) G4 Preparation Anchors (full interactive rings during PREP, subtle active rings during battle)
	for anc: Dictionary in map.prep_anchors:
		var aid := str(anc["id"])
		var active := planner.is_selected(aid)
		var hovered := aid == hovered_anchor_id
		if sim.mode != "prep" and not active:
			continue
		var pos: Vector2 = anc["pos"]
		var rad := float(anc["radius"])
		var kind := str(anc["kind"])
		var base_col := _prep_color(kind)
		if sim.mode == "prep":
			var a_fill := 0.16 if active else (0.10 if hovered else 0.04)
			var a_ring := 0.90 if active else (0.78 if hovered else 0.36)
			c.draw_circle(pos, rad * 0.55 if not active else rad * 0.82, Color(base_col.r, base_col.g, base_col.b, a_fill))
			_draw_dashed_circle(c, pos, rad * (0.82 if active else 0.55), Color(base_col.r, base_col.g, base_col.b, a_ring), 24, 1.3 if (active or hovered) else 1.0)
			# Small crisp anchor diamond
			var d_sz := 4.5 if (active or hovered) else 3.2
			c.draw_colored_polygon(PackedVector2Array([
				pos + Vector2(0, -d_sz), pos + Vector2(d_sz, 0),
				pos + Vector2(0, d_sz), pos + Vector2(-d_sz, 0)
			]), Color(base_col.r, base_col.g, base_col.b, 0.92 if active else 0.65))
		else:
			# In battle: subtle understated active aura
			var cleared := float(planner.triggered.get(aid + "_cleared", 0.0)) >= 1.0
			if not cleared:
				_draw_dashed_circle(c, pos, rad * 0.78, Color(base_col.r, base_col.g, base_col.b, 0.24), 22, 1.0)
		# Marked escape lane arrow for withdrawalMark
		if kind == "withdrawalMark" and (active or (sim.mode == "prep" and hovered)):
			var lend: Vector2 = anc.get("lane_end", pos)
			_draw_dashed_line(c, pos, lend, Color(0.55, 0.92, 0.58, 0.72 if active else 0.42), 5.0, 1.6)
			_draw_arrow_head(c, lend, (lend - pos).angle(), 6.0, Color(0.55, 0.92, 0.58, 0.85))

	# 3) Roman convoy road approach hint during PREP (subtle amber arrows along Eagles' Road)
	if sim.mode == "prep":
		for wi in range(2, map.road_waypoints.size() - 2, 4):
			var a := map.road_waypoints[wi]
			var b := map.road_waypoints[wi + 1]
			var ang := (b - a).angle()
			_draw_arrow_head(c, a.lerp(b, 0.5), ang, 4.2, Color(0.86, 0.42, 0.34, 0.36 + 0.14 * pulse))

	# 4) Active Lusitanian group order paths & destination markers
	for g in sim.lus_groups:
		if g.alive_count() == 0: continue
		var sel := g.selected
		var col := Color(0.95, 0.82, 0.42, 0.82 if sel else 0.28)
		if g.phase == "retreat":
			col = Color(0.48, 0.88, 0.56, 0.88 if sel else 0.40)
		elif g.phase == "attack":
			col = Color(0.92, 0.40, 0.32, 0.85 if sel else 0.32)
		elif g.phase == "loot":
			col = Color(0.96, 0.78, 0.28, 0.92 if sel else 0.45)

		if g.phase in ["move", "retreat"] and g.path_i < g.path.size():
			var prev := g.centroid()
			for pi in range(g.path_i, g.path.size()):
				_draw_dashed_line(c, prev, g.path[pi], col, 4.5, 1.4 if sel else 1.0)
				prev = g.path[pi]
			if g.has_destination:
				_draw_ellipse_ring(c, g.destination, 9.0, 5.2, col, 1.3)
				_draw_arrow_head(c, g.destination + Vector2(cos(g.target_heading), sin(g.target_heading)) * 12.0, g.target_heading, 4.5, col)
		elif g.phase == "attack" and g.target_group != null and g.target_group.alive_count() > 0:
			_draw_dashed_line(c, g.centroid(), g.target_group.centroid(), col, 4.5, 1.3 if sel else 0.9)
		elif g.phase == "loot" and g.target_cart != null and not g.target_cart.escaped:
			_draw_dashed_line(c, g.centroid(), g.target_cart.pos, col, 4.0, 1.5)

		# Queued orders
		if sel and g.order_queue.queue_count() > 0:
			var qprev := g.destination if g.has_destination else g.centroid()
			for qord: Dictionary in g.order_queue.queued_orders():
				var qp: Vector2 = qord["target_pos"]
				_draw_dashed_line(c, qprev, qp, Color(0.84, 0.78, 0.54, 0.45), 3.5, 1.0)
				c.draw_circle(qp, 2.5, Color(0.95, 0.86, 0.54, 0.7))
				qprev = qp

		# Grounded selection ovals under each standing member
		if sel:
			for s in g.alive_members():
				_draw_ellipse_ring(c, s.pos + Vector2(0, 1.5), 7.2, 3.6, Color(0.96, 0.84, 0.44, 0.85), 1.2)
		elif g.hidden:
			# Subtle forest-stealth ring so player immediately reads hidden groups
			_draw_ellipse_ring(c, g.centroid() + Vector2(0, 2.0), 16.0, 8.5, Color(0.46, 0.84, 0.56, 0.25), 1.0)

	# 5) Hovered Roman target or cart highlight
	if hovered_rom_group != null and hovered_rom_group.alive_count() > 0:
		for s in hovered_rom_group.alive_members():
			_draw_ellipse_ring(c, s.pos + Vector2(0, 1.5), 7.2, 3.6, Color(0.92, 0.34, 0.28, 0.78), 1.1)
	if hovered_cart != null and not hovered_cart.escaped:
		_draw_ellipse_ring(c, hovered_cart.pos + Vector2(0, 2.0), 22.0, 9.5, Color(0.98, 0.82, 0.32, 0.88), 1.5)

	# 6) Live formation & orientation preview during right-drag
	if preview_active and not preview_layouts.is_empty():
		for lay: Dictionary in preview_layouts:
			var ok := bool(lay["valid"])
			var col := Color(0.96, 0.84, 0.42, 0.90) if ok else Color(0.92, 0.30, 0.26, 0.90)
			var anchor: Vector2 = lay["anchor"]
			var h := float(lay["heading"])
			var slots: PackedVector2Array = lay["slots"]
			if ok:
				for sp: Vector2 in slots:
					c.draw_circle(sp, 3.2, Color(col.r, col.g, col.b, 0.26))
					_draw_ellipse_ring(c, sp, 4.4, 2.4, col, 1.1)
				var tip := anchor + Vector2(cos(h), sin(h)) * 18.0
				c.draw_line(anchor, tip, col, 1.6)
				_draw_arrow_head(c, tip, h, 5.2, col)
			else:
				_draw_x_mark(c, anchor, 6.5, col, 1.8)

	# 7) Click feedback pulse (valid ripple or inaccessible red X)
	if _pulse_t > 0.0:
		var a := clampf(_pulse_t / 0.75, 0.0, 1.0)
		if _pulse_valid:
			var r := lerpf(11.0, 3.0, a)
			_draw_ellipse_ring(c, _pulse_pos, r, r * 0.55, Color(0.96, 0.86, 0.48, a * 0.9), 1.4)
		else:
			_draw_x_mark(c, _pulse_pos, 7.0, Color(0.95, 0.30, 0.26, a), 2.0)

# ─────────────────────────── 2. Fallen Warriors (z=0) ───────────────────────────

func _draw_corpses(c: CanvasItem) -> void:
	if sim == null: return
	for s in sim.units:
		if s.alive or s.extracted: continue
		var tex: Texture2D = unit_tex.get(s.role)
		if tex == null: continue
		var src := Rect2(4 * 20, 0, 20, 24)
		var dst := Rect2(s.pos.x - 10.0, s.pos.y - 21.0, 20.0, 24.0)
		if s.facing_left:
			dst = Rect2(s.pos.x + 10.0, s.pos.y - 21.0, -20.0, 24.0)
		c.draw_texture_rect_region(tex, dst, src, Color(0.84, 0.80, 0.78, 0.90))

# ─────────────────────────── 3. Y-Sorted Living Actors (z=2) ───────────────────────────

func _draw_actors(c: CanvasItem) -> void:
	if sim == null: return
	# Collect drawable entries {y, kind, obj} and sort by ground Y
	var draw_list: Array[Dictionary] = []
	for s in sim.units:
		if not s.alive or s.extracted: continue
		draw_list.append({"y": s.pos.y, "kind": 0, "obj": s})
	for cart in sim.carts:
		if cart.escaped: continue
		draw_list.append({"y": cart.pos.y, "kind": 1, "obj": cart})
	for bp: Vector2 in sim.dropped_bundles:
		draw_list.append({"y": bp.y, "kind": 2, "obj": bp})

	draw_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["y"]) < float(b["y"]))

	for item: Dictionary in draw_list:
		var k := int(item["kind"])
		if k == 0:
			_draw_soldier(c, item["obj"])
		elif k == 1:
			_draw_cart(c, item["obj"])
		else:
			var bp: Vector2 = item["obj"]
			if bundle_tex != null:
				c.draw_texture(bundle_tex, bp - Vector2(7, 9))

	# Batch all damaged HP pips in one clean pass after sprites so draw_rect never splits sprite batches
	for s in sim.units:
		if not s.alive or s.extracted or s.hp >= s.max_hp * 0.98: continue
		var frac := clampf(s.hp / maxf(s.max_hp, 1.0), 0.0, 1.0)
		var bw := 10.0
		var bp := Vector2(s.pos.x - bw * 0.5, s.pos.y - 23.0)
		c.draw_rect(Rect2(bp, Vector2(bw, 2.0)), Color(0.08, 0.07, 0.06, 0.85), true)
		var hp_col := Color(0.38, 0.82, 0.44) if s.side == "lus" else Color(0.86, 0.30, 0.24)
		c.draw_rect(Rect2(bp, Vector2(bw * frac, 2.0)), hp_col, true)

func _draw_soldier(c: CanvasItem, s: BattleSim2D.Soldier) -> void:
	var tex: Texture2D = unit_tex.get(s.role)
	if tex == null: return
	var frame := 0
	if s.atk_anim_t > 0.0:
		frame = 3
	elif s.vel.length_squared() > 12.0:
		frame = 1 if (int(floor(s.anim_t)) % 2 == 0) else 2

	var src := Rect2(frame * 20, 0, 20, 24)
	var dst := Rect2(s.pos.x - 10.0, s.pos.y - 21.0, 20.0, 24.0)
	if s.facing_left:
		dst = Rect2(s.pos.x + 10.0, s.pos.y - 21.0, -20.0, 24.0)

	var mod := Color.WHITE
	if s.hit_flash_t > 0.0:
		mod = Color(1.65, 1.35, 1.25, 1.0)
	elif s.group.hidden:
		mod = Color(0.84, 0.94, 0.86, 0.72)
	elif s.disorder_t > 0.0:
		mod = Color(1.0, 0.86, 0.72, 1.0)
	c.draw_texture_rect_region(tex, dst, src, mod)

	# Carried supply bundle visibly slung on the warrior's back!
	if s.carrying and bundle_tex != null:
		var bx := s.pos.x + (3.0 if s.facing_left else -11.0)
		var by := s.pos.y - 16.0
		c.draw_texture_rect(bundle_tex, Rect2(bx, by, 10.0, 9.0), false)

func _draw_cart(c: CanvasItem, cart: BattleSim2D.SupplyCart) -> void:
	if cart_tex == null: return
	var frame := 3
	if cart.bundles >= 3:
		frame = 0 if (not cart.moving or int(floor(cart.anim_t)) % 2 == 0) else 1
	elif cart.bundles >= 1:
		frame = 2
	var src := Rect2(frame * 48, 0, 48, 28)
	var flip := cos(cart.heading) < 0.0
	var dst := Rect2(cart.pos.x - 24.0, cart.pos.y - 23.0, 48.0, 28.0)
	if flip:
		dst = Rect2(cart.pos.x + 24.0, cart.pos.y - 23.0, -48.0, 28.0)
	c.draw_texture_rect_region(cart_tex, dst, src)

# ─────────────────────────── 4. Projectiles, Badges & Callouts (z=14) ───────────────────────────

func _draw_fx_overlay(c: CanvasItem) -> void:
	if sim == null or label_font == null: return

	# 1) Flying sling stones & Roman javelins
	for p in sim.projectiles:
		if p.done: continue
		if p.kind == "sling":
			# Pale granite stone + faint arc streak
			var prev := p.from.lerp(p.to, maxf(0.0, (p.t - 0.04) / maxf(p.dur, 0.01)))
			prev.y -= sin(clampf((p.t - 0.04) / maxf(p.dur, 0.01), 0.0, 1.0) * PI) * 26.0
			c.draw_line(prev, p.pos, Color(0.86, 0.84, 0.78, 0.55), 1.1)
			c.draw_circle(p.pos, 1.8, Color(0.92, 0.90, 0.82, 0.96))
		else:
			var dir := (p.to - p.from).normalized()
			c.draw_line(p.pos - dir * 5.0, p.pos + dir * 4.0, Color(0.54, 0.36, 0.22, 0.95), 1.3)
			c.draw_line(p.pos + dir * 2.5, p.pos + dir * 5.5, Color(0.88, 0.90, 0.94, 0.98), 1.3)

	# 2) Extraction zone labels
	for ex: Dictionary in map.exits:
		var r: Rect2 = ex["rect"]
		var lbl := "REFUGE" if str(ex["id"]).contains("north") else "ESCAPE TRAIL"
		_draw_pill(c, Vector2(r.position.x + r.size.x * 0.5, r.position.y + 8.0), lbl, Color(0.11, 0.17, 0.12, 0.78), Color(0.76, 0.94, 0.74), 8)

	# 3) Prep anchor miniature tags during PREP (offset below anchor so unit badges above never collide)
	if sim.mode == "prep":
		for anc: Dictionary in map.prep_anchors:
			var aid := str(anc["id"])
			var active := planner.is_selected(aid)
			var hovered := aid == hovered_anchor_id
			if active or hovered:
				var col := _prep_color(str(anc["kind"]))
				var txt := "%s (%dpt)" % [anc["name"], int(anc["cost"])]
				_draw_pill(c, anc["pos"] + Vector2(0, 18), txt, Color(0.08, 0.07, 0.06, 0.88), col, 8)

	# 4) Compact Supply Cart cargo indicators & active loot bar
	for cart in sim.carts:
		if cart.escaped: continue
		var tag_pos := cart.pos + Vector2(0, -28)
		var txt := "%d/3" % cart.bundles
		if cart.stalled_t > 0.1:
			txt += " STALLED"
		elif cart.bundles == 0:
			txt = "EMPTY"
		var bg := Color(0.16, 0.11, 0.08, 0.84)
		var fg := Color(0.98, 0.84, 0.40) if cart.bundles > 0 else Color(0.68, 0.64, 0.58)
		_draw_pill(c, tag_pos, txt, bg, fg, 8)

		# Loot progress bar if any Lusitanian group is currently looting this cart
		for g in sim.lus_groups:
			if g.loot_progress > 0.05 and g.centroid().distance_to(cart.pos) < 34.0:
				var frac := clampf(g.loot_progress / BattleSim2D.CART_LOOT_TIME, 0.0, 1.0)
				var bar_r := Rect2(cart.pos.x - 16, cart.pos.y - 36, 32, 3.5)
				c.draw_rect(bar_r, Color(0.07, 0.06, 0.05, 0.90), true)
				c.draw_rect(Rect2(bar_r.position, Vector2(bar_r.size.x * frac, bar_r.size.y)), Color(0.98, 0.82, 0.30), true)
				break

	# 5) Clean Bad-North style group badges above Lusitanian squads
	for g in sim.lus_groups:
		var n := g.alive_count()
		if n == 0: continue
		var gp := g.centroid() + Vector2(0, -27)
		var tag := "%d · %s" % [g.key, g.name]
		var cc := g.carrying_count()
		if cc > 0:
			tag += " [+%d]" % cc
		elif g.hidden:
			tag += " · HIDDEN"
		var bg := Color(0.16, 0.13, 0.08, 0.90) if g.selected else Color(0.09, 0.10, 0.09, 0.72)
		var fg := Color(0.98, 0.88, 0.52) if g.selected else (Color(0.62, 0.90, 0.66) if g.hidden else Color(0.86, 0.82, 0.74))
		_draw_pill(c, gp, tag, bg, fg, 8)

	# 6) Subtle Roman section alert/rout pips (only when hovered, alerted-shocked, or routed)
	for rg in sim.rom_groups:
		if rg.alive_count() == 0: continue
		if rg == hovered_rom_group or rg.routed or rg.phase == "lure":
			var rp := rg.centroid() + Vector2(0, -26)
			var txt := "%s (%d)" % [rg.name, rg.alive_count()]
			if rg.routed: txt = "ROUTING!"
			elif rg.phase == "lure": txt = "LURED"
			var fg := Color(0.96, 0.66, 0.36) if rg.phase == "lure" else Color(0.96, 0.50, 0.44)
			_draw_pill(c, rp, txt, Color(0.16, 0.08, 0.08, 0.82), fg, 8)

	# 7) Invalid order reason tooltip near X
	if _pulse_t > 0.0 and not _pulse_valid and not _pulse_text.is_empty():
		_draw_pill(c, _pulse_pos + Vector2(0, -14), _pulse_text, Color(0.22, 0.07, 0.07, 0.92), Color(0.98, 0.74, 0.70), 8)

	# 8) Floating combat / loot / trap callouts (compact 1-2 word tags stacked cleanly above battle)
	for fi in _floaters.size():
		var f: Dictionary = _floaters[fi]
		var u := clampf(float(f["t"]) / float(f["dur"]), 0.0, 1.0)
		var pos: Vector2 = f["pos"] + Vector2(0, -34.0 - float(fi % 3) * 14.0 - u * 18.0)
		var col: Color = f["col"]
		var a := 1.0 - pow(u, 2.2)
		_draw_pill(c, pos, str(f["text"]), Color(0.08, 0.07, 0.06, 0.78 * a), Color(col.r, col.g, col.b, a), 8)

# ─────────────────────────── Drawing Primitives ───────────────────────────

func _prep_color(kind: String) -> Color:
	match kind:
		"obstruction": return Color(0.94, 0.60, 0.32)
		"screen": return Color(0.46, 0.84, 0.52)
		"falseTrail": return Color(0.94, 0.80, 0.36)
		"slingPosition": return Color(0.72, 0.82, 0.92)
		"withdrawalMark": return Color(0.56, 0.92, 0.68)
	return Color(0.90, 0.82, 0.56)

func _draw_pill(c: CanvasItem, center: Vector2, text: String, bg: Color, fg: Color, size: int) -> void:
	var sz := label_font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, size)
	var pad := Vector2(4.5, 1.5)
	var rect := Rect2(center.x - sz.x * 0.5 - pad.x, center.y - sz.y * 0.5 - pad.y, sz.x + pad.x * 2.0, sz.y + pad.y * 2.0)
	c.draw_rect(rect, bg, true)
	c.draw_rect(rect, Color(fg.r, fg.g, fg.b, bg.a * 0.55), false, 0.75)
	c.draw_string(label_font, Vector2(center.x - sz.x * 0.5, center.y + sz.y * 0.32), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, fg)

static func _draw_ellipse_ring(c: CanvasItem, center: Vector2, rx: float, ry: float, col: Color, width: float) -> void:
	var pts := PackedVector2Array()
	for i in 19:
		var a := float(i) / 18.0 * TAU
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	c.draw_polyline(pts, col, width)

static func _draw_dashed_circle(c: CanvasItem, center: Vector2, r: float, col: Color, segs: int, width: float) -> void:
	for i in range(0, segs, 2):
		var a0 := float(i) / float(segs) * TAU
		var a1 := float(i + 1) / float(segs) * TAU
		c.draw_line(center + Vector2(cos(a0), sin(a0)) * r, center + Vector2(cos(a1), sin(a1)) * r, col, width)

static func _draw_dashed_line(c: CanvasItem, a: Vector2, b: Vector2, col: Color, dash: float, width: float) -> void:
	var d := a.distance_to(b)
	if d < 1.0: return
	var dir := (b - a) / d
	var t := 0.0
	while t < d:
		var t2 := minf(t + dash, d)
		c.draw_line(a + dir * t, a + dir * t2, col, width)
		t += dash * 1.8

static func _draw_dashed_rect(c: CanvasItem, r: Rect2, col: Color, dash: float, width: float) -> void:
	var p0 := r.position
	var p1 := Vector2(r.end.x, r.position.y)
	var p2 := r.end
	var p3 := Vector2(r.position.x, r.end.y)
	_draw_dashed_line(c, p0, p1, col, dash, width)
	_draw_dashed_line(c, p1, p2, col, dash, width)
	_draw_dashed_line(c, p2, p3, col, dash, width)
	_draw_dashed_line(c, p3, p0, col, dash, width)

static func _draw_arrow_head(c: CanvasItem, tip: Vector2, ang: float, sz: float, col: Color) -> void:
	var back := Vector2(-cos(ang), -sin(ang))
	var side := Vector2(-back.y, back.x)
	c.draw_colored_polygon(PackedVector2Array([
		tip,
		tip + back * sz + side * (sz * 0.58),
		tip + back * sz - side * (sz * 0.58),
	]), col)

static func _draw_x_mark(c: CanvasItem, p: Vector2, sz: float, col: Color, width: float) -> void:
	c.draw_line(p + Vector2(-sz, -sz), p + Vector2(sz, sz), col, width)
	c.draw_line(p + Vector2(sz, -sz), p + Vector2(-sz, sz), col, width)
