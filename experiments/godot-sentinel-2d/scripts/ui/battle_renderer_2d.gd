class_name BattleRenderer2D
extends Node2D
## Tactical world renderer: V2 combat feedback (Antigravity) on the "O Vau" sprite art (Astra).
## - Soldiers, carts and the fallen are Sprite2D nodes in the map renderer's y-sorted layer (section 2).
## - Combat juice, sight cones, pens, caches, burning roundhouses, badges and floaters are drawn procedurally
##   from BattleSim2D.fx_events and sim state on overlay layers (sections 1 and 4).
## Pure presentation: nothing here is read back by the simulation.

var sim: BattleSim2D
var map: EaglesRoadMap
var planner: G4Planner2D

var label_font: Font
var depth_parent: Node2D            # the map renderer's y-sorted layer
var scenery: MapRenderer2D
var sprite_px := 32                 # 24 or 32: height of a soldier sprite
var _actors := {}
var _carts := {}
var _fallen_layer: Node2D

# Live interaction state driven by Main
var preview_layouts: Array[Dictionary] = []
var preview_active := false
var hovered_anchor_id := ""
var hovered_rom_group: BattleSim2D.Group2D = null
var hovered_cart: BattleSim2D.SupplyCart = null
var hovered_cache: BattleSim2D.SupplyCache = null
var hovered_pen: BattleSim2D.PrisonerPen = null

# Transient feedback, procedural FX & persistent battlefield scars
var _pulse_pos := Vector2.ZERO
var _pulse_valid := true
var _pulse_t := 0.0
var _pulse_text := ""
var _floaters: Array[Dictionary] = []
var _active_fx: Array[Dictionary] = []      # {kind, pos, dir, scale, t, dur}
var _ground_scars: Array[Dictionary] = []   # {pos, col, r}
var _clock := 0.0

var _ground_node: _DrawProxy
var _pip_node: _DrawProxy
var _fx_node: _DrawProxy

class _DrawProxy extends Node2D:
	var owner_cb: Callable
	func _draw() -> void:
		if owner_cb.is_valid():
			owner_cb.call(self)

func setup(p_sim: BattleSim2D, p_map: EaglesRoadMap, p_planner: G4Planner2D, p_scenery: MapRenderer2D) -> void:
	sim = p_sim
	map = p_map
	planner = p_planner
	scenery = p_scenery
	depth_parent = p_scenery.depth
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_fallen_layer = Node2D.new()
	_fallen_layer.name = "FallenLayer"
	_fallen_layer.z_index = -3
	add_child(_fallen_layer)
	if ResourceLoader.exists("res://assets/fonts/eb-garamond-latin-600-normal.woff2"):
		label_font = load("res://assets/fonts/eb-garamond-latin-600-normal.woff2")
	else:
		label_font = ThemeDB.fallback_font

	_ground_node = _make_proxy("GroundOverlay", -1, _draw_ground_overlay)
	_pip_node = _make_proxy("PipLayer", 13, _draw_pips)
	_fx_node = _make_proxy("FxOverlay", 14, _draw_fx_overlay)

func _make_proxy(n: String, z: int, cb: Callable) -> _DrawProxy:
	var p := _DrawProxy.new()
	p.name = n
	p.z_index = z
	p.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	p.owner_cb = cb
	add_child(p)
	return p

func clear_battlefield_fx() -> void:
	_floaters.clear()
	_active_fx.clear()
	_ground_scars.clear()
	_pulse_t = 0.0

func flash_click(world_pos: Vector2, valid: bool, reason := "") -> void:
	_pulse_pos = world_pos
	_pulse_valid = valid
	_pulse_t = 0.75 if valid else 1.25
	_pulse_text = reason

func add_floater(world_pos: Vector2, text: String, col := Color(0.96, 0.88, 0.56)) -> void:
	if text.is_empty(): return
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

	# Consume typed FX stream from BattleSim2D (keeps simulation cleanly decoupled from visuals!)
	if sim != null and not sim.fx_events.is_empty():
		for ev: Dictionary in sim.fx_events:
			var kind := str(ev["kind"])
			var dur := 0.28
			match kind:
				"rally_wave", "morale_break", "prisoner_freed": dur = 0.75
				"disengage", "trap_trigger", "order_complete": dur = 0.58
				"charge_impact", "flank_crit": dur = 0.36
				"kill":
					dur = 0.42
					_ground_scars.append({"pos": ev["pos"], "col": Color(0.36, 0.08, 0.07, 0.45), "r": 5.5})
					if _ground_scars.size() > 64:
						_ground_scars.remove_at(0)
				"building_hit": dur = 0.55
			_active_fx.append({
				"kind": kind,
				"pos": ev["pos"],
				"dir": ev.get("dir", Vector2.RIGHT),
				"scale": float(ev.get("scale", 1.0)),
				"t": 0.0,
				"dur": dur,
			})
			if _active_fx.size() > 42:
				_active_fx.remove_at(0)
		sim.fx_events.clear()

	var keep_fx: Array[Dictionary] = []
	for fx in _active_fx:
		fx["t"] = float(fx["t"]) + dt
		if float(fx["t"]) < float(fx["dur"]):
			keep_fx.append(fx)
	_active_fx = keep_fx

	var alive_f: Array[Dictionary] = []
	for f in _floaters:
		f["t"] = float(f["t"]) + dt
		if float(f["t"]) < float(f["dur"]):
			alive_f.append(f)
	_floaters = alive_f

	_ground_node.queue_redraw()
	_sync_actors(dt)
	_pip_node.queue_redraw()
	_fx_node.queue_redraw()

# ─────────────────────────── 1. Ground Tactical Overlay ───────────────────────────

func _draw_ground_overlay(c: CanvasItem) -> void:
	if sim == null or map == null: return
	var pulse := 0.5 + 0.5 * sin(_clock * 4.2)

	# 0) V0.4 (P4): no permanent ground discs; blood and scars are not drawn as circles under the fighters

	# 1) Extraction zones
	for ex: Dictionary in map.exits:
		var r: Rect2 = ex["rect"]
		var has_boost := planner.withdrawal_speed_at(ex["center"]) > 1.1
		var fill := Color(0.32, 0.74, 0.44, 0.14 if has_boost else 0.09)
		var edge := Color(0.55, 0.88, 0.52, 0.65 if has_boost else 0.40)
		c.draw_rect(r, fill, true)
		_draw_dashed_rect(c, r, edge, 6.0, 1.2)

	# 2) Scenario-specific G4 Preparation Anchors
	for anc: Dictionary in planner.anchors:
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
			var d_sz := 4.5 if (active or hovered) else 3.2
			c.draw_colored_polygon(PackedVector2Array([
				pos + Vector2(0, -d_sz), pos + Vector2(d_sz, 0),
				pos + Vector2(0, d_sz), pos + Vector2(-d_sz, 0)
			]), Color(base_col.r, base_col.g, base_col.b, 0.92 if active else 0.65))
		else:
			var cleared := float(planner.triggered.get(aid + "_cleared", 0.0)) >= 1.0
			if not cleared:
				_draw_dashed_circle(c, pos, rad * 0.78, Color(base_col.r, base_col.g, base_col.b, 0.24), 22, 1.0)
		if kind == "withdrawalMark" and (active or (sim.mode == "prep" and hovered)):
			var lend: Vector2 = anc.get("lane_end", pos)
			_draw_dashed_line(c, pos, lend, Color(0.55, 0.92, 0.58, 0.72 if active else 0.42), 5.0, 1.6)
			_draw_arrow_head(c, lend, (lend - pos).angle(), 6.0, Color(0.55, 0.92, 0.58, 0.85))

	# 3) Roman directional stealth sight-cones (builds tense guerrilla stalking feel!)
	if sim.mode == "battle":
		for rg in sim.rom_groups:
			if not rg.spawned or rg.alerted or rg.routed or rg.alive_count() == 0: continue
			var rc := rg.centroid()
			var rlen := (BattleSim2D.VELITE_SIGHT_BASE if rg.is_scout else BattleSim2D.ROMAN_SIGHT_BASE) * 0.52
			var cone := PackedVector2Array([rc])
			for k in 7:
				var a := rg.heading + lerpf(-0.55, 0.55, float(k) / 6.0)
				cone.append(rc + Vector2(cos(a), sin(a)) * rlen)
			c.draw_colored_polygon(cone, Color(0.92, 0.34, 0.26, 0.09))

	# 4) Road approach hint during PREP for Convoy Ambush
	if sim.mode == "prep" and sim.scenario_id == "convoy_ambush":
		for wi in range(2, map.road_waypoints.size() - 2, 4):
			var a := map.road_waypoints[wi]
			var b := map.road_waypoints[wi + 1]
			_draw_arrow_head(c, a.lerp(b, 0.5), (b - a).angle(), 4.2, Color(0.86, 0.42, 0.34, 0.36 + 0.14 * pulse))

	# 5) Outpost Raid Prisoner Pen & Arms Caches ground markers
	for pen in sim.prisoner_pens:
		var pr := Rect2(pen.pos - Vector2(18, 12), Vector2(36, 24))
		var pcol := Color(0.42, 0.88, 0.52, 0.72) if pen.freed else Color(0.96, 0.76, 0.34, 0.88)
		c.draw_rect(pr, Color(0.14, 0.10, 0.06, 0.55), true)
		c.draw_rect(pr, pcol, false, 1.6 if pen == hovered_pen else 1.2)
		# Timber corner posts
		for cp: Vector2 in [pr.position, Vector2(pr.end.x, pr.position.y), pr.end, Vector2(pr.position.x, pr.end.y)]:
			c.draw_circle(cp, 2.2, Color(0.55, 0.38, 0.22, 0.95))

	for ca in sim.caches:
		if ca.bundles <= 0: continue
		var ccol := Color(0.98, 0.80, 0.34, 0.92 if ca == hovered_cache else 0.62)
		_draw_ellipse_ring(c, ca.pos, 15.0, 8.0, ccol, 1.4)

	# 6) Active Lusitanian group order paths & selection ovals
	for g in sim.lus_groups:
		if g.alive_count() == 0: continue
		var sel := g.selected
		var col := Color(0.95, 0.82, 0.42, 0.82 if sel else 0.28)
		if g.phase == "retreat": col = Color(0.48, 0.88, 0.56, 0.88 if sel else 0.40)
		elif g.phase == "attack": col = Color(0.92, 0.40, 0.32, 0.85 if sel else 0.32)
		elif g.phase == "loot": col = Color(0.96, 0.78, 0.28, 0.92 if sel else 0.45)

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
		elif g.phase == "loot":
			_draw_dashed_line(c, g.centroid(), g.destination, col, 4.0, 1.5)

		if sel and g.order_queue.queue_count() > 0:
			var qprev := g.destination if g.has_destination else g.centroid()
			for qord: Dictionary in g.order_queue.queued_orders():
				var qp: Vector2 = qord["target_pos"]
				_draw_dashed_line(c, qprev, qp, Color(0.84, 0.78, 0.54, 0.45), 3.5, 1.0)
				c.draw_circle(qp, 2.5, Color(0.95, 0.86, 0.54, 0.7))
				qprev = qp

		if sel:   # V0.4 (P4): a thin bar at the feet, not a ring under each soldier
			for s in g.alive_members():
				_foot_bar(c, s.pos, Color(0.96, 0.84, 0.44, 0.88))

	# 7) Officer highlight rings (so players can spot & decapitate Roman Centurions!)
	for rg in sim.rom_groups:
		if not rg.spawned or rg.routed: continue
		for s in rg.alive_members():
			if s.is_officer:   # a small mark over the head (P4: no ring at the feet)
				var top := s.pos + Vector2(0, -22.0 * float(sprite_px) / 32.0)
				c.draw_colored_polygon(PackedVector2Array([top + Vector2(-3, -4), top + Vector2(3, -4), top]), Color(0.98, 0.72, 0.24, 0.9))

	# 8) Hovered Roman target or cart highlight
	if hovered_rom_group != null and hovered_rom_group.alive_count() > 0:
		for s in hovered_rom_group.alive_members():
			_foot_bar(c, s.pos, Color(0.92, 0.34, 0.28, 0.78))
	if hovered_cart != null and not hovered_cart.escaped:
		_draw_ellipse_ring(c, hovered_cart.pos + Vector2(0, 2.0), 22.0, 9.5, Color(0.98, 0.82, 0.32, 0.88), 1.5)

	# 9) Live formation & orientation preview during right-drag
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

	# 10) Click feedback pulse
	if _pulse_t > 0.0:
		var a := clampf(_pulse_t / 0.75, 0.0, 1.0)
		if _pulse_valid:
			var r := lerpf(11.0, 3.0, a)
			_draw_ellipse_ring(c, _pulse_pos, r, r * 0.55, Color(0.96, 0.86, 0.48, a * 0.9), 1.4)
		else:
			_draw_x_mark(c, _pulse_pos, 7.0, Color(0.95, 0.30, 0.26, a), 2.0)


# ─────────────────────────── 2. Soldiers, carts and the fallen (sprites in the shared depth layer) ───────────────────────────
# Every soldier and cart is a Sprite2D of the "O Vau" pack placed in the same y-sorted layer as the scenery, so trees,
# huts and cliff walls pass in front of and behind them. Pure presentation: nothing here is read back by the simulation.

const STRIKE_TOTAL := 0.28           # BattleSim2D sets atk_anim_t to 0.26-0.28 at the moment a blow lands

func set_sprite_size(px: int) -> void:
	sprite_px = 32 if px >= 32 else 24
	for key in _actors:
		var a: Dictionary = _actors[key]
		VauArt.apply_size(a["sp"], sprite_px)
		_place_shadow(a["shadow"], 1.0)
		if a.has("corpse"):
			VauArt.apply_size(a["corpse"], sprite_px)
	for key in _carts:
		var c: Dictionary = _carts[key]
		VauArt.apply_size(c["sp"], 32)

func _place_shadow(shadow: Sprite2D, role_k: float) -> void:
	var k := float(sprite_px) / 32.0
	shadow.scale = Vector2(0.255, 0.16) * k * role_k
	shadow.position = Vector2(3, 0) * k

func _make_actor(s: BattleSim2D.Soldier) -> Dictionary:
	var root := Node2D.new()
	depth_parent.add_child(root)
	var shadow := Sprite2D.new()
	shadow.texture = VauArt.tex("shadow")
	shadow.modulate.a = 0.84
	shadow.visible = false   # V0.4 (P4): no permanent shadow disc under soldiers; kept as a node so nothing else changes
	root.add_child(shadow)
	_place_shadow(shadow, 1.0)
	var sp := VauArt.make_person(_art_role(s), VauArt.look_of_soldier(s), sprite_px)
	root.add_child(sp)
	var bundle := Sprite2D.new()
	bundle.texture = VauArt.tex("basket")
	bundle.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	bundle.scale = Vector2(0.8, 0.8)
	bundle.visible = false
	root.add_child(bundle)
	return {"s": s, "root": root, "sp": sp, "shadow": shadow, "bundle": bundle}

func _ensure_corpse(a: Dictionary, s: BattleSim2D.Soldier) -> void:
	if a.has("corpse"):
		return
	var sp := VauArt.make_person(_art_role(s), VauArt.look_of_soldier(s), sprite_px)
	VauArt.set_frame(sp, VauArt.FRAME_FALLEN)
	sp.position = (s.pos + s.knock_off).round()
	sp.flip_h = s.facing_left
	sp.modulate = VauArt.SKY_TINT[_sky()] * Color(0.86, 0.82, 0.8)
	_fallen_layer.add_child(sp)
	a["corpse"] = sp

## Officers wear the centurion's crest; everyone else the sheet row of their role.
func _art_role(s: BattleSim2D.Soldier) -> String:
	if s.is_officer and s.side == "rom":
		return "centuriao"
	return s.role if VauArt.ROLE_ROW.has(s.role) else "espadeiro"

func _sky() -> int:
	return scenery.sky if scenery != null else 0

func _sync_actors(dt: float) -> void:
	var tint: Color = VauArt.SKY_TINT[_sky()]
	var seen := {}
	for s in sim.units:
		var key := s.get_instance_id()
		if not _actors.has(key):
			_actors[key] = _make_actor(s)
		seen[key] = true
		var a: Dictionary = _actors[key]
		var root: Node2D = a["root"]
		if not s.alive or s.extracted:
			root.visible = false
			if not s.alive and not s.extracted:
				_ensure_corpse(a, s)
			continue
		root.visible = true
		# V2 combat feel: lunge on a blow, knock-back on a hit, a shake while staggered
		var wp := s.pos + s.lunge_off + s.knock_off
		if s.stagger_t > 0.0:
			wp.x += sin(_clock * 58.0 + float(s.id)) * 1.4
		root.position = wp.round()
		var sp: Sprite2D = a["sp"]
		var col := VauArt.FRAME_IDLE
		if s.atk_anim_t > 0.0:
			var e := STRIKE_TOTAL - s.atk_anim_t
			col = VauArt.FRAME_STRIKE if (e > 0.05 and e < 0.2) else VauArt.FRAME_WIND
		elif s.vel.length_squared() > 12.0:
			col = int(s.anim_t * 1.5) % 8
		VauArt.set_frame(sp, col)
		sp.flip_h = s.facing_left
		sp.position.y = -1.0 if col in [1, 5] else 0.0
		var mod := tint
		if s.hit_flash_t > 0.0:
			mod = Color(1.0, 0.62, 0.56)
		elif s.group.hidden:
			mod = tint * Color(0.84, 0.94, 0.86, 0.72)
		elif s.disorder_t > 0.0 or s.stagger_t > 0.0:
			mod = tint * Color(1.0, 0.86, 0.72)
		sp.modulate = mod
		var bundle: Sprite2D = a["bundle"]
		bundle.visible = s.carrying
		if s.carrying:
			var k := float(sprite_px) / 32.0
			bundle.position = Vector2((-9.0 if not s.facing_left else 9.0) * k, -float(sprite_px) * 0.5)
			bundle.modulate = tint
	for key in _actors.keys():
		if not seen.has(key):
			var a2: Dictionary = _actors[key]
			(a2["root"] as Node).queue_free()
			if a2.has("corpse"):
				(a2["corpse"] as Node).queue_free()
			_actors.erase(key)
	_sync_carts(tint)

func _sync_carts(tint: Color) -> void:
	var seen := {}
	for cart in sim.carts:
		var key := cart.get_instance_id()
		if not _carts.has(key):
			_carts[key] = _make_cart()
		seen[key] = true
		var c: Dictionary = _carts[key]
		var root: Node2D = c["root"]
		root.visible = not cart.escaped
		if cart.escaped:
			continue
		root.position = cart.pos.round()
		var flip := cos(cart.heading) < 0.0
		var sp: Sprite2D = c["sp"]
		sp.set_meta("row", VauArt.ROLE_ROW["carroca"] * 4 + clampi(3 - cart.bundles, 0, 3))
		VauArt.set_frame(sp, (int(cart.anim_t) % 2) if cart.moving else 0)
		sp.flip_h = flip
		sp.modulate = tint
		var sh: Sprite2D = c["shadow"]
		sh.scale = Vector2(0.43, 0.22)
		sh.position = Vector2(0, 2)
		# the yoke pole of the sprite points forward; the oxen walk ahead of it
		var fwd := -1.0 if flip else 1.0
		for i in 2:
			var ox: Sprite2D = c["ox"][i]
			ox.flip_h = flip
			ox.modulate = tint
			var bob := -1.0 if (cart.moving and int(cart.anim_t * 1.5 + float(i)) % 2 == 0) else 0.0
			ox.get_parent().position = Vector2(fwd * (43.0 + float(i) * 4.0), -9.0 + float(i) * 17.0)
			ox.position.y = bob
	for key in _carts.keys():
		if not seen.has(key):
			(_carts[key]["root"] as Node).queue_free()
			_carts.erase(key)

func _make_cart() -> Dictionary:
	var root := Node2D.new()
	depth_parent.add_child(root)
	var shadow := Sprite2D.new()
	shadow.texture = VauArt.tex("shadow")
	shadow.modulate.a = 0.7
	shadow.visible = false
	root.add_child(shadow)
	var sp := VauArt.make_person("carroca", 0, 32)
	root.add_child(sp)
	var oxen: Array = []
	for i in 2:
		var holder := Node2D.new()
		root.add_child(holder)
		var osh := Sprite2D.new()
		osh.texture = VauArt.tex("shadow")
		osh.scale = Vector2(0.43, 0.2)
		osh.modulate.a = 0.7
		osh.visible = false
		holder.add_child(osh)
		var ox := VauArt.make_person("boi", i, 32)
		holder.add_child(ox)
		oxen.append(ox)
	return {"root": root, "sp": sp, "shadow": shadow, "ox": oxen}

# Health pips of damaged soldiers and the loose loads on the ground (one pass, so sprite batches are never split)
func _draw_pips(c: CanvasItem) -> void:
	if sim == null: return
	for s in sim.units:
		if not s.alive or s.extracted or s.hp >= s.max_hp * 0.98: continue
		var p := s.pos + s.lunge_off + s.knock_off
		var frac := clampf(s.hp / maxf(s.max_hp, 1.0), 0.0, 1.0)
		var bw := 12.0 if s.is_officer else 10.0
		var bp := Vector2(p.x - bw * 0.5, p.y - float(sprite_px) - 2.0)
		c.draw_rect(Rect2(bp, Vector2(bw, 2.0)), Color(0.08, 0.07, 0.06, 0.85), true)
		var hp_col := Color(0.38, 0.82, 0.44) if s.side == "lus" else (Color(0.98, 0.72, 0.24) if s.is_officer else Color(0.86, 0.30, 0.24))
		c.draw_rect(Rect2(bp, Vector2(bw * frac, 2.0)), hp_col, true)
	var basket := VauArt.tex("basket")
	for ca in sim.caches:
		for bi in ca.bundles:
			c.draw_texture(basket, ca.pos + Vector2(-12.0 + float(bi) * 10.0, -12.0))
	for bd: Dictionary in sim.dropped_bundles:
		c.draw_texture(basket, (bd["pos"] as Vector2) - Vector2(11, 12))

# ─────────────────────────── 4. Procedural Combat Juice, Projectiles & Badges (z=14) ───────────────────────────

func _draw_fx_overlay(c: CanvasItem) -> void:
	if sim == null or label_font == null: return

	# 1) Procedural Combat FX (slash arcs, shield sparks, flank crits, rally/rout waves, disengage clouds)
	for fx: Dictionary in _active_fx:
		var u := clampf(float(fx["t"]) / maxf(float(fx["dur"]), 0.01), 0.0, 1.0)
		var a := 1.0 - u
		var pos: Vector2 = fx["pos"]
		var dir: Vector2 = (fx["dir"] as Vector2).normalized()
		var sc := float(fx["scale"])
		var kind := str(fx["kind"])
		match kind:
			"slash":
				var ang := dir.angle()
				var pts := PackedVector2Array()
				for k in 6:
					var ta := ang + lerpf(-0.9, 0.9, float(k) / 5.0)
					pts.append(pos + Vector2(cos(ta), sin(ta)) * (7.5 + u * 3.0) * sc)
				c.draw_polyline(pts, Color(0.95, 0.94, 0.88, a * 0.88), 1.6)
			"thrust":
				c.draw_line(pos - dir * 5.0, pos + dir * (9.0 + u * 4.0), Color(0.94, 0.95, 0.98, a * 0.92), 1.8)
			"shield_block":
				# Crisp metallic golden-white spark burst (instant visual cue: frontal hit blocked!)
				for k in 6:
					var sa := dir.angle() + PI + (float(k) - 2.5) * 0.48
					var d0 := 2.0 + u * 3.0
					var d1 := (6.5 + u * 8.0) * sc
					c.draw_line(pos + Vector2(cos(sa), sin(sa)) * d0, pos + Vector2(cos(sa), sin(sa)) * d1, Color(1.0, 0.92, 0.52, a), 1.5)
				c.draw_circle(pos, 3.0 * a, Color(1.0, 0.98, 0.82, a * 0.9))
			"flank_crit", "charge_impact":
				var r := (6.0 + u * 16.0) * sc
				var col := Color(1.0, 0.72, 0.22, a * 0.92) if kind == "charge_impact" else Color(0.96, 0.28, 0.22, a * 0.92)
				_draw_ellipse_ring(c, pos, r, r * 0.62, col, 2.0 * a + 0.5)
				for k in 5:
					var sa := dir.angle() + (float(k) - 2.0) * 0.35
					c.draw_line(pos, pos + Vector2(cos(sa), sin(sa)) * (11.0 + u * 7.0) * sc, col, 1.8)
			"kill":
				for k in 4:
					var sa := dir.angle() + (float(k) - 1.5) * 0.55
					c.draw_circle(pos + Vector2(cos(sa), sin(sa)) * (4.0 + u * 10.0), 2.2 * a, Color(0.82, 0.16, 0.14, a))
			"rally_wave", "prisoner_freed":
				var r := (12.0 + u * 64.0) * sc
				var col := Color(0.98, 0.84, 0.36, a * 0.85) if kind == "rally_wave" else Color(0.44, 0.94, 0.54, a * 0.9)
				_draw_ellipse_ring(c, pos, r, r * 0.55, col, 2.2 * a + 0.6)
			"morale_break":
				var r := (10.0 + u * 52.0) * sc
				_draw_ellipse_ring(c, pos, r, r * 0.55, Color(0.94, 0.32, 0.26, a * 0.85), 2.0 * a + 0.5)
			"disengage", "trap_trigger":
				for k in 5:
					var off := Vector2(cos(float(k) * 1.25), sin(float(k) * 1.25) * 0.6) * (6.0 + u * 18.0) * sc
					c.draw_circle(pos + off, (5.5 + u * 4.0) * a, Color(0.76, 0.72, 0.64, a * 0.65))
			"order_complete":
				var r := (6.0 + u * 18.0) * sc
				_draw_ellipse_ring(c, pos, r, r * 0.55, Color(0.56, 0.94, 0.62, a * 0.85), 1.6)
			"building_hit":
				c.draw_circle(pos + Vector2(0, -u * 16.0), 5.0 * a, Color(0.98, 0.54, 0.18, a * 0.85))

	# 2) Burning roundhouses (Village Defense procedural flames & HP bar!)
	for b in sim.buildings:
		if b.destroyed:
			_draw_pill(c, b.pos + Vector2(0, -24), "BURNED", Color(0.18, 0.08, 0.06, 0.85), Color(0.86, 0.42, 0.32), 8)
			continue
		if b.burning_t > 0.1:
			for fi in 3:
				var fx := b.pos.x + (float(fi) - 1.0) * 7.0 + sin(_clock * 12.0 + float(fi)) * 2.0
				var fy := b.pos.y - 12.0 - fmod(_clock * 18.0 + float(fi) * 4.0, 12.0)
				c.draw_circle(Vector2(fx, fy), 3.6, Color(0.98, 0.58, 0.16, 0.85))
				c.draw_circle(Vector2(fx, fy - 4.0), 2.6, Color(0.28, 0.25, 0.22, 0.45))
		if b.hp < b.max_hp or b.burning_t > 0.1:
			var frac := clampf(b.hp / maxf(b.max_hp, 1.0), 0.0, 1.0)
			var br := Rect2(b.pos.x - 18, b.pos.y - 30, 36, 4)
			c.draw_rect(br, Color(0.08, 0.06, 0.05, 0.90), true)
			c.draw_rect(Rect2(br.position, Vector2(br.size.x * frac, br.size.y)), Color(0.96, 0.52, 0.20) if b.burning_t > 0.1 else Color(0.54, 0.86, 0.52), true)
			if b.burning_t > 0.1:
				_draw_pill(c, b.pos + Vector2(0, -38), "BURNING!", Color(0.28, 0.08, 0.05, 0.92), Color(1.0, 0.72, 0.34), 8)

	# 3) Outpost Raid Prisoner Pen & Cache badges
	for pen in sim.prisoner_pens:
		var lbl := "CAPTIVES FREED!" if pen.freed else "CAPTIVES (%d)" % pen.prisoners
		var fg := Color(0.56, 0.94, 0.62) if pen.freed else Color(0.98, 0.84, 0.38)
		_draw_pill(c, pen.pos + Vector2(0, -18), lbl, Color(0.10, 0.09, 0.06, 0.88), fg, 8)
		if pen.progress > 0.05 and not pen.freed:
			var frac := clampf(pen.progress / 1.55, 0.0, 1.0)
			c.draw_rect(Rect2(pen.pos.x - 16, pen.pos.y - 26, 32, 3.5), Color(0.07, 0.06, 0.05, 0.9), true)
			c.draw_rect(Rect2(pen.pos.x - 16, pen.pos.y - 26, 32 * frac, 3.5), Color(0.56, 0.94, 0.62), true)

	for ca in sim.caches:
		if ca.bundles <= 0: continue
		var clbl := "%s (%d)" % ["ARMS" if ca.kind == "weapons" else "SUPPLIES", ca.bundles]
		_draw_pill(c, ca.pos + Vector2(0, -16), clbl, Color(0.14, 0.10, 0.06, 0.86), Color(0.98, 0.84, 0.38), 8)

	# 4) Flying sling stones & javelins
	for p in sim.projectiles:
		if p.done: continue
		if p.kind == "sling":
			var prev := p.from.lerp(p.to, maxf(0.0, (p.t - 0.04) / maxf(p.dur, 0.01)))
			prev.y -= sin(clampf((p.t - 0.04) / maxf(p.dur, 0.01), 0.0, 1.0) * PI) * 26.0
			c.draw_line(prev, p.pos, Color(0.86, 0.84, 0.78, 0.55), 1.1)
			c.draw_circle(p.pos, 1.8, Color(0.92, 0.90, 0.82, 0.96))
		else:
			var dir := (p.to - p.from).normalized()
			c.draw_line(p.pos - dir * 5.0, p.pos + dir * 4.0, Color(0.54, 0.36, 0.22, 0.95), 1.3)
			c.draw_line(p.pos + dir * 2.5, p.pos + dir * 5.5, Color(0.88, 0.90, 0.94, 0.98), 1.3)

	# 5) Extraction zone labels
	for ex: Dictionary in map.exits:
		var r: Rect2 = ex["rect"]
		var lbl := "REFUGE" if str(ex["id"]).contains("north") else "ESCAPE TRAIL"
		_draw_pill(c, Vector2(r.position.x + r.size.x * 0.5, r.position.y + 8.0), lbl, Color(0.11, 0.17, 0.12, 0.78), Color(0.76, 0.94, 0.74), 8)

	# 6) Prep anchor miniature tags during PREP
	if sim.mode == "prep":
		for anc: Dictionary in planner.anchors:
			var aid := str(anc["id"])
			var active := planner.is_selected(aid)
			var hovered := aid == hovered_anchor_id
			if active or hovered:
				var col := _prep_color(str(anc["kind"]))
				var txt := "%s (%dpt)" % [anc["name"], int(anc["cost"])]
				_draw_pill(c, anc["pos"] + Vector2(0, 18), txt, Color(0.08, 0.07, 0.06, 0.88), col, 8)

	# 7) Clear Supply Cart tactical tags (RAIDABLE! vs GUARDED!)
	for cart in sim.carts:
		if cart.escaped: continue
		var tag_pos := cart.pos + Vector2(0, -28)
		var txt := sim.cart_status_text(cart)
		var fg := Color(0.98, 0.86, 0.36) if txt.contains("RAIDABLE") or txt.contains("STALLED") else (Color(0.94, 0.54, 0.44) if txt.contains("GUARDED") else Color(0.68, 0.64, 0.58))
		_draw_pill(c, tag_pos, txt, Color(0.14, 0.10, 0.07, 0.86), fg, 8)
		for g in sim.lus_groups:
			if g.loot_progress > 0.05 and g.centroid().distance_to(cart.pos) < 34.0:
				var frac := clampf(g.loot_progress / BattleSim2D.CART_LOOT_TIME, 0.0, 1.0)
				var bar_r := Rect2(cart.pos.x - 16, cart.pos.y - 37, 32, 3.5)
				c.draw_rect(bar_r, Color(0.07, 0.06, 0.05, 0.90), true)
				c.draw_rect(Rect2(bar_r.position, Vector2(bar_r.size.x * frac, bar_r.size.y)), Color(0.98, 0.82, 0.30), true)
				break

	# 8) Clean Lusitanian squad badges (Key, Name, Carrying, Hidden, Morale Alert)
	for g in sim.lus_groups:
		var n := g.alive_count()
		if n == 0: continue
		var gp := g.centroid() + Vector2(0, -27)
		var tag := "%d · %s" % [g.key, g.name]
		var cc := g.carrying_count()
		if cc > 0: tag += " [+%d]" % cc
		elif g.hidden: tag += " · HIDDEN"
		elif g.morale < 34.0: tag += " · !!"
		elif g.outnumbered: tag += " · !"
		var bg := Color(0.16, 0.13, 0.08, 0.90) if g.selected else Color(0.09, 0.10, 0.09, 0.72)
		var fg := Color(0.98, 0.88, 0.52) if g.selected else (Color(0.96, 0.48, 0.38) if g.morale < 34.0 else (Color(0.62, 0.90, 0.66) if g.hidden else Color(0.86, 0.82, 0.74)))
		_draw_pill(c, gp, tag, bg, fg, 8)

	# 9) Roman section state tags (hovered, routed, lured, braced shieldwall, or wavering!)
	for rg in sim.rom_groups:
		if not rg.spawned or rg.alive_count() == 0: continue
		if rg == hovered_rom_group or rg.routed or rg.phase == "lure" or rg.morale < 34.0 or rg.brace_t > 0.5:
			var rp := rg.centroid() + Vector2(0, -26)
			var txt := "%s (%d)" % [rg.name, rg.alive_count()]
			var fg := Color(0.96, 0.50, 0.44)
			if rg.routed: txt = "ROUTING!"; fg = Color(0.98, 0.44, 0.36)
			elif rg.phase == "lure": txt = "LURED"; fg = Color(0.96, 0.72, 0.34)
			elif rg.morale < 34.0: txt = "WAVERING!"; fg = Color(0.98, 0.68, 0.36)
			elif rg.brace_t > 0.5: txt = "SHIELDWALL"; fg = Color(0.88, 0.82, 0.66)
			_draw_pill(c, rp, txt, Color(0.16, 0.08, 0.08, 0.82), fg, 8)

	# 10) Invalid order reason tooltip & compact floaters
	if _pulse_t > 0.0 and not _pulse_valid and not _pulse_text.is_empty():
		_draw_pill(c, _pulse_pos + Vector2(0, -14), _pulse_text, Color(0.22, 0.07, 0.07, 0.92), Color(0.98, 0.74, 0.70), 8)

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

## Thin selection bar at a soldier's feet (the hybrid V2 convention): readable, never a disc.
func _foot_bar(c: CanvasItem, pos: Vector2, col: Color) -> void:
	var k := float(sprite_px) / 32.0
	c.draw_line(pos + Vector2(-6, 3) * k, pos + Vector2(6, 3) * k, col, 1.5)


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
