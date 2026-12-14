class_name HybridRenderer
extends Node2D
## Renders SENTINEL's Hybrid Combat experiment directly inside Astra's MapRenderer2D (O Vau pack).
## Design discipline:
##   - Zero floating text pills, zero damage numbers, zero clutter over Astra's pixel art.
##   - Soldiers, Viriato, ox-drawn cart, and interactive props live inside `map_renderer.depth` (shared Y-sort!).
##   - Diegetic combat readability: curved Falcata arcs, long Spear thrust streaks, raised Caetra shield glow
##     (gold during the timed Perfect Parry window), tiny steel glint on enemy strike wind-up, sparks, dust & scars.

const SHADOW_TEX := preload("res://assets/vau/shadow.png")
const LIGHT_TEX := preload("res://assets/vau/light.png")

class _Layer extends Node2D:
	var cb: Callable
	func _draw() -> void:
		if cb.is_valid():
			cb.call(self)

var sim: HybridSim
var map_renderer: MapRenderer2D
var _depth: Node2D
var _under: _Layer
var _over: _Layer

# Fighter sprite pool: fighter_id -> {root, sp, sh}
var _nodes := {}
var _cart_root: Node2D = null
var _cart_sp: Sprite2D = null
var _ox_sp: Sprite2D = null
var _obj_nodes := {}     # obj.id -> {root, sprites, glow}

var _fx: Array[Dictionary] = []
var _scars: Array[Dictionary] = []
var _pulses: Array[Dictionary] = []
var _preview: Array[Dictionary] = []
var _box_rect := Rect2()
var _box_active := false
var show_interact_prompt := false
var _font: Font = ThemeDB.fallback_font
var _t := 0.0

func setup(p_sim: HybridSim, p_map_renderer: MapRenderer2D) -> void:
	sim = p_sim
	map_renderer = p_map_renderer
	_depth = map_renderer.depth
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	_under = _Layer.new()
	_under.name = "HybridUnder"
	_under.z_index = -1
	_under.cb = _draw_under
	add_child(_under)

	_over = _Layer.new()
	_over.name = "HybridOver"
	_over.z_index = 14
	_over.cb = _draw_over
	add_child(_over)

	rebuild_world_nodes()

func rebuild_world_nodes() -> void:
	_clear_depth_nodes()
	if sim == null or _depth == null: return

	# 1. Interactive battlefield props (Astra O Vau sprites!)
	for o in sim.objects:
		var root := Node2D.new()
		root.position = o.pos
		var entry := {"root": root, "sprites": [], "glow": null, "kind": o.kind}
		if o.kind == "log_trap":
			var sh := _make_shadow(Vector2(0, 4), 2.1)
			root.add_child(sh)
			for off in [Vector2(-12, 2), Vector2(12, 3), Vector2(0, -3)]:
				var lg := Sprite2D.new()
				lg.texture = VauArt.tex("logs")
				lg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				lg.position = off
				lg.scale = Vector2(0.92, 0.92)
				root.add_child(lg)
				entry["sprites"].append(lg)
			var fnc := Sprite2D.new()
			fnc.texture = VauArt.tex("fence")
			fnc.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			fnc.position = Vector2(0, 7)
			root.add_child(fnc)
			entry["sprites"].append(fnc)
		elif o.kind == "javelins":
			root.add_child(_make_shadow(Vector2(0, 3), 1.35))
			var bsk := Sprite2D.new()
			bsk.texture = VauArt.tex("basket")
			bsk.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			bsk.position = Vector2(-5, 0)
			root.add_child(bsk)
			entry["sprites"].append(bsk)
			var jr := Sprite2D.new()
			jr.texture = VauArt.tex("jar")
			jr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			jr.position = Vector2(6, 2)
			root.add_child(jr)
			entry["sprites"].append(jr)
		elif o.kind == "brazier":
			root.add_child(_make_shadow(Vector2(0, 4), 1.5))
			var rk := Sprite2D.new()
			rk.texture = VauArt.tex("rock")
			rk.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			rk.scale = Vector2(0.65, 0.65)
			rk.position = Vector2(0, 3)
			root.add_child(rk)
			entry["sprites"].append(rk)
			var fire := Sprite2D.new()
			fire.texture = VauArt.tex("fire")
			fire.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			fire.position = Vector2(0, -6)
			fire.visible = o.used
			root.add_child(fire)
			entry["sprites"].append(fire)
			var gl := Sprite2D.new()
			gl.texture = LIGHT_TEX
			var mat := CanvasItemMaterial.new()
			mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			gl.material = mat
			gl.position = Vector2(0, -8)
			gl.scale = Vector2(1.4, 1.4)
			gl.modulate = Color(1.0, 0.68, 0.25, 0.65)
			gl.visible = o.used
			root.add_child(gl)
			entry["glow"] = gl
		_depth.add_child(root)
		_obj_nodes[o.id] = entry

	# 2. Ox-drawn Roman Supply Cart
	if sim.cart != null:
		_cart_root = Node2D.new()
		_cart_root.position = sim.cart.pos
		_cart_root.add_child(_make_shadow(Vector2(-10, 4), 2.3))
		_cart_root.add_child(_make_shadow(Vector2(18, 4), 1.5))
		_cart_sp = VauArt.make_person("carroca", 0, 32)
		_cart_sp.position = Vector2(-10, 0)
		_cart_root.add_child(_cart_sp)
		_ox_sp = VauArt.make_person("boi", 0, 32)
		_ox_sp.position = Vector2(18, 1)
		_cart_root.add_child(_ox_sp)
		_depth.add_child(_cart_root)

	# 3. All 33 fighters (Viriato + 12 Lusitanians + 20 Romans) in crisp 32px Astra sprites!
	for f in sim.fighters:
		var root := Node2D.new()
		root.position = f.pos
		var sh := _make_shadow(Vector2(0, 1), 1.25 if f.is_hero or f.is_officer else 1.0)
		root.add_child(sh)
		var visual_role := "centuriao" if f.is_officer else f.role
		var look := 0 if f.is_hero else VauArt.look_of(f.id)
		var sp := VauArt.make_person(visual_role, look, 32)
		if f.is_hero:
			sp.scale = Vector2(1.08, 1.08)
		elif f.is_officer:
			sp.scale = Vector2(1.05, 1.05)
		root.add_child(sp)
		_depth.add_child(root)
		_nodes[f.id] = {"root": root, "sp": sp, "sh": sh}

func _clear_depth_nodes() -> void:
	for k in _nodes:
		var r: Node2D = _nodes[k]["root"]
		if is_instance_valid(r): r.queue_free()
	_nodes.clear()
	for k in _obj_nodes:
		var r: Node2D = _obj_nodes[k]["root"]
		if is_instance_valid(r): r.queue_free()
	_obj_nodes.clear()
	if is_instance_valid(_cart_root):
		_cart_root.queue_free()
	_cart_root = null
	_cart_sp = null
	_ox_sp = null
	_fx.clear()
	_scars.clear()
	_pulses.clear()

func _make_shadow(off: Vector2, sc: float) -> Sprite2D:
	var sh := Sprite2D.new()
	sh.texture = SHADOW_TEX
	sh.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sh.position = off
	sh.scale = Vector2(sc, sc)
	sh.modulate = Color(1, 1, 1, 0.72)
	return sh

func set_preview(p: Array[Dictionary]) -> void:
	_preview = p

func set_box(active: bool, rect: Rect2) -> void:
	_box_active = active
	_box_rect = rect

func add_order_pulse(pos: Vector2, kind: String) -> void:
	_pulses.append({"pos": pos, "kind": kind, "t": 0.0, "dur": 0.55})

func add_fx(ev: Dictionary) -> void:
	var kind := str(ev.get("kind", "slash"))
	var dur := 0.28
	if kind in ["hero_slash", "hero_heavy", "hero_spear"]: dur = 0.24
	elif kind in ["parry", "rally_wave", "morale_break"]: dur = 0.52
	elif kind == "trap_trigger": dur = 0.65
	elif kind == "kill": dur = 0.45
	elif kind == "dust": dur = 0.36
	var e := ev.duplicate()
	e["t"] = 0.0
	e["dur"] = dur
	_fx.append(e)

	if kind in ["kill", "flank_crit", "trap_trigger"]:
		_scars.append({
			"pos": ev.get("pos", Vector2.ZERO),
			"kind": "blood" if kind != "trap_trigger" else "crater",
			"r": 12.0 if kind == "trap_trigger" else (6.5 if kind == "kill" else 4.2),
		})
		if _scars.size() > 70:
			_scars.pop_front()

func step_visuals(dt: float) -> void:
	_t += dt
	if sim == null: return
	var sky_tint: Color = VauArt.SKY_TINT[map_renderer.sky] if map_renderer != null else Color.WHITE

	# Sync interactive objects
	for o in sim.objects:
		if not _obj_nodes.has(o.id): continue
		var entry: Dictionary = _obj_nodes[o.id]
		if o.kind == "log_trap":
			entry["root"].modulate = Color(0.65, 0.62, 0.58, 0.55) if o.used else sky_tint
			if o.used and o.active_t > 0.0:
				var u := 1.0 - o.active_t / 2.0
				entry["root"].position = o.pos + Vector2(0, minf(u * 4.0, 1.0) * 34.0)
		elif o.kind == "javelins":
			entry["root"].visible = not o.used
		elif o.kind == "brazier":
			var sprs: Array = entry["sprites"]
			if sprs.size() >= 2:
				var fire: Sprite2D = sprs[1]
				fire.visible = o.used
				if o.used:
					fire.scale = Vector2(1.0 + sin(_t * 14.0) * 0.08, 1.0 + cos(_t * 17.0) * 0.1)
			var gl: Sprite2D = entry["glow"]
			if gl != null:
				gl.visible = o.used
				if o.used:
					gl.modulate.a = 0.55 + sin(_t * 11.0) * 0.12

	# Sync Supply Cart
	if sim.cart != null and is_instance_valid(_cart_root):
		_cart_root.position = sim.cart.pos
		var flip_cart := cos(sim.cart.heading) < 0.0
		var dir_s := -1.0 if flip_cart else 1.0
		_cart_sp.flip_h = flip_cart
		_ox_sp.flip_h = flip_cart
		_cart_sp.position.x = -11.0 * dir_s
		_ox_sp.position.x = 18.0 * dir_s
		var cframe := int(sim.cart.anim_t) % 8 if sim.cart.moving else VauArt.FRAME_IDLE
		VauArt.set_frame(_cart_sp, cframe)
		VauArt.set_frame(_ox_sp, cframe)
		_cart_sp.modulate = sky_tint
		_ox_sp.modulate = sky_tint

	# Sync all 33 fighters with crisp animations, wind-up frames & hit reactions
	for f in sim.fighters:
		if not _nodes.has(f.id): continue
		var d: Dictionary = _nodes[f.id]
		var root: Node2D = d["root"]
		var sp: Sprite2D = d["sp"]
		var sh: Sprite2D = d["sh"]

		if f.extracted:
			root.visible = false
			continue
		root.visible = true
		root.position = f.pos + f.lunge_off + f.knock_off
		sp.flip_h = f.facing_left

		if not f.alive:
			VauArt.set_frame(sp, VauArt.FRAME_FALLEN)
			sp.modulate = sky_tint * Color(0.84, 0.80, 0.78, 0.88)
			sh.visible = false
			root.z_index = -1
			continue

		sh.visible = true
		root.z_index = 0
		if f.strike_anim_t > 0.0:
			VauArt.set_frame(sp, VauArt.FRAME_STRIKE)
		elif f.windup_t > 0.0:
			VauArt.set_frame(sp, VauArt.FRAME_WIND)
		elif f.vel.length_squared() > 28.0:
			VauArt.set_frame(sp, int(f.anim_t) % 8)
		else:
			VauArt.set_frame(sp, VauArt.FRAME_IDLE)

		# Crisp visual feedback: hit flash, stagger, wounded tint, dodge ghosting
		var tint := sky_tint
		if f.hit_flash_t > 0.0:
			tint = Color(1.45, 0.65, 0.55, 1.0)
		elif f.stagger_t > 0.0:
			tint = sky_tint * Color(1.22, 1.12, 0.72, 1.0)
			sp.position.x = sin(_t * 48.0) * 1.4
		else:
			sp.position.x = 0.0
		if f.dodge_t > 0.0:
			tint.a = 0.68
		sp.modulate = tint

	# Step transient FX & pulses
	var keep_fx: Array[Dictionary] = []
	for e in _fx:
		e["t"] = float(e["t"]) + dt
		if float(e["t"]) < float(e["dur"]):
			keep_fx.append(e)
	_fx = keep_fx

	var keep_p: Array[Dictionary] = []
	for p in _pulses:
		p["t"] = float(p["t"]) + dt
		if float(p["t"]) < float(p["dur"]):
			keep_p.append(p)
	_pulses = keep_p

	_under.queue_redraw()
	_over.queue_redraw()

# ─────────────────────────── Grounded Under-Layer (Rings, Orders, Scars) ───────────────────────────

func _draw_under(c: Node2D) -> void:
	if sim == null: return

	# 1. Subtle ground scars
	for sc in _scars:
		var p: Vector2 = sc["pos"]
		var r: float = float(sc["r"])
		var col := Color(0.24, 0.05, 0.04, 0.34) if sc["kind"] == "blood" else Color(0.18, 0.14, 0.10, 0.42)
		_draw_ellipse(c, p + Vector2(0, 2), r, r * 0.52, col)

	# 2. Interactive object subtle ground glow (when unused, warm subtle rim so player spots them naturally)
	for o in sim.objects:
		if o.used: continue
		var pulse := 0.22 + sin(_t * 3.0) * 0.08
		var col := Color(0.95, 0.78, 0.36, pulse) if o.kind != "log_trap" else Color(0.95, 0.55, 0.25, pulse)
		_draw_ring(c, o.pos + Vector2(0, 3), 18.0, 9.5, col, 1.3)

	# 3. Supply Cart capture ring when contested/capturable
	if sim.cart != null and not sim.cart.captured and not sim.cart.escaped:
		_draw_ring(c, sim.cart.pos + Vector2(0, 4), 28.0, 14.0, Color(0.92, 0.76, 0.34, 0.26), 1.4)

	# 4. Selected Squad rings + subtle march vectors (ZERO text boxes!)
	var show_all := sim.control_mode == HybridSim.ControlMode.MODE_A_TACTICAL
	var check_squads: Array[HybridSim.Squad] = []
	if show_all and sim.hero_squad != null:
		check_squads.append(sim.hero_squad)
	for sq in sim.lus_squads:
		check_squads.append(sq)

	for sq in check_squads:
		if not sq.selected or sq.alive_count() == 0: continue
		for m in sq.alive_members():
			var col := Color(0.96, 0.80, 0.38, 0.65) if m.is_hero else Color(0.64, 0.86, 0.54, 0.58)
			_draw_ring(c, m.pos + Vector2(0, 2), 11.5, 5.8, col, 1.4)
		# Crisp destination ring & faint dotted vector while marching/defending
		if sq.order in ["move", "defend", "retreat"] and sq.centroid().distance_to(sq.goal_anchor) > 22.0:
			var ocol := Color(0.75, 0.84, 0.96, 0.42) if sq.order == "retreat" else Color(0.88, 0.80, 0.48, 0.44)
			c.draw_dashed_line(sq.centroid(), sq.goal_anchor, ocol, 1.3, 6.0)
			_draw_ring(c, sq.goal_anchor + Vector2(0, 2), 13.0, 6.5, ocol, 1.3)
		elif sq.order == "attack" and sq.target_squad != null and sq.target_squad.alive_count() > 0:
			var tc := sq.target_squad.centroid()
			c.draw_dashed_line(sq.centroid(), tc, Color(0.92, 0.34, 0.26, 0.46), 1.4, 6.0)
			_draw_ring(c, tc + Vector2(0, 2), 18.0, 9.0, Color(0.92, 0.34, 0.26, 0.52), 1.5)

	# 5. Viriato's Mode B grounded hero ring + subtle directional aim crescent + raised Caetra shield arc!
	if sim.hero != null and sim.hero.alive:
		var h := sim.hero
		var hp_pos := h.pos + Vector2(0, 2)
		var ring_col := Color(0.98, 0.84, 0.40, 0.82) if sim.control_mode == HybridSim.ControlMode.MODE_B_HYBRID else Color(0.96, 0.80, 0.38, 0.45)
		_draw_ring(c, hp_pos, 13.5, 6.8, ring_col, 1.7)
		if sim.control_mode == HybridSim.ControlMode.MODE_B_HYBRID:
			var ang := atan2(h.aim_dir.y, h.aim_dir.x)
			# Subtle directional weapon-reach crescent at feet
			var r_reach := 22.0 if h.weapon == HybridSim.WeaponKind.SPEAR else 17.5
			var arc_col := Color(0.96, 0.86, 0.56, 0.42) if h.weapon == HybridSim.WeaponKind.FALCATA else Color(0.76, 0.90, 0.98, 0.48)
			c.draw_arc(hp_pos, r_reach, ang - 0.52, ang + 0.52, 12, arc_col, 1.6)
			# Tiny directional pointer triangle
			var tip := hp_pos + h.aim_dir * (r_reach + 4.5)
			var perp := Vector2(-h.aim_dir.y, h.aim_dir.x)
			c.draw_colored_polygon(PackedVector2Array([tip, tip - h.aim_dir * 4.5 + perp * 2.8, tip - h.aim_dir * 4.5 - perp * 2.8]), arc_col)

	# 6. Order pulse rings
	for p in _pulses:
		var u := clampf(float(p["t"]) / float(p["dur"]), 0.0, 1.0)
		var r := lerpf(7.0, 28.0, u)
		var col := Color(0.92, 0.34, 0.26, 0.85 * (1.0 - u)) if p["kind"] == "attack" else (Color(0.68, 0.82, 0.98, 0.85 * (1.0 - u)) if p["kind"] == "retreat" else Color(0.96, 0.84, 0.44, 0.85 * (1.0 - u)))
		_draw_ring(c, p["pos"], r, r * 0.52, col, 1.8)

	# 7. Live spaced formation preview slots during Tactical Right-Drag
	for pr in _preview:
		var valid: bool = pr["valid"]
		var col := Color(0.92, 0.82, 0.46, 0.88) if valid else Color(0.92, 0.28, 0.24, 0.88)
		var slots: PackedVector2Array = pr["slots"]
		for s in slots:
			_draw_ellipse(c, s + Vector2(0, 2), 6.0, 3.2, Color(col.r, col.g, col.b, 0.28))
			_draw_ring(c, s + Vector2(0, 2), 6.0, 3.2, col, 1.3)
		var anc: Vector2 = pr["anchor"]
		var hd: float = float(pr["heading"])
		var fwd := Vector2(cos(hd), sin(hd))
		c.draw_line(anc, anc + fwd * 22.0, col, 1.8)

# ─────────────────────────── Over-Layer (Weapon Arcs, Parries, Telegraphs, Projectiles) ───────────────────────────

func _draw_over(c: Node2D) -> void:
	if sim == null: return

	# 1. Diegetic combat cues on fighters: wounded 2px micro-bar, enemy windup glint, Viriato raised Caetra shield!
	for f in sim.fighters:
		if not f.alive or f.extracted: continue
		var base := f.pos + f.lunge_off + f.knock_off

		# Micro-telegraph steel glint during enemy strike wind-up (enables readable Perfect Parries!)
		if not f.is_hero and f.windup_t > 0.0:
			var prog := 1.0 - clampf(f.windup_t / HybridSim.WINDUP_S, 0.0, 1.0)
			var glint_pos := base + Vector2(-7.0 if f.facing_left else 7.0, -25.0)
			var g_r := lerpf(2.2, 5.2, prog)
			var g_col := Color(1.0, 0.94, 0.65, 0.55 + prog * 0.45) if f.side == "rom" else Color(0.85, 0.96, 0.80, 0.45)
			c.draw_line(glint_pos + Vector2(-g_r, 0), glint_pos + Vector2(g_r, 0), g_col, 1.4)
			c.draw_line(glint_pos + Vector2(0, -g_r), glint_pos + Vector2(0, g_r), g_col, 1.4)

		# Stagger star arc above parried/staggered enemies
		if f.stagger_t > 0.25:
			var st_p := base + Vector2(0, -32.0)
			for k in 2:
				var a := _t * 9.0 + float(k) * PI
				c.draw_circle(st_p + Vector2(cos(a) * 5.0, sin(a) * 2.0), 1.5, Color(1.0, 0.88, 0.36, 0.9))

		# Viriato's raised Caetra shield arc when blocking (bright gold during Perfect Parry window!)
		if f.is_hero and f.blocking:
			var ang := atan2(f.aim_dir.y, f.aim_dir.x)
			var is_parry_win := f.block_hold_t <= HybridSim.PARRY_WINDOW_S
			var sh_col := Color(1.0, 0.90, 0.42, 0.95) if is_parry_win else Color(0.78, 0.68, 0.48, 0.78)
			var sh_c := base + Vector2(0, -13.0)
			c.draw_arc(sh_c, 15.0, ang - 0.85, ang + 0.85, 14, sh_col, 3.2 if is_parry_win else 2.4)
			if is_parry_win:
				c.draw_arc(sh_c, 18.0, ang - 0.75, ang + 0.75, 12, Color(1.0, 0.96, 0.72, 0.48), 1.5)

		# Tiny 2px health sliver ONLY when damaged (never covers full-HP soldiers!)
		if f.hp < f.max_hp - 0.5:
			var bw := 18.0 if f.is_hero else (15.0 if f.is_officer else 12.0)
			var frac := clampf(f.hp / f.max_hp, 0.0, 1.0)
			var bp := base + Vector2(-bw * 0.5, -35.0 if f.is_hero else -31.0)
			c.draw_rect(Rect2(bp - Vector2(1, 1), Vector2(bw + 2, 4)), Color(0.06, 0.05, 0.04, 0.72))
			var col := Color(0.38, 0.84, 0.42) if f.side == "lus" else Color(0.88, 0.28, 0.24)
			if f.is_hero and frac < 0.38: col = Color(0.95, 0.34, 0.24)
			c.draw_rect(Rect2(bp, Vector2(bw * frac, 2.0)), col)

	# 2. Active Projectiles (aimed Javelins & Sling stones with crisp height arc)
	for p in sim.projectiles:
		var u := clampf(p.t / maxf(p.max_t, 0.05), 0.0, 1.0)
		var arc := sin(u * PI) * p.arc_h
		var pp := p.pos + Vector2(0, -12.0 - arc)
		var dir := p.vel.normalized()
		if p.kind == "javelin":
			# Ground shadow + wooden shaft + bright iron head
			c.draw_line(p.pos - dir * 6.0, p.pos + dir * 6.0, Color(0, 0, 0, 0.26), 1.4)
			c.draw_line(pp - dir * 10.0, pp + dir * 5.0, Color(0.54, 0.36, 0.18, 0.96), 2.0)
			c.draw_line(pp + dir * 4.0, pp + dir * 11.0, Color(0.92, 0.94, 0.98, 1.0), 2.2)
		else:
			c.draw_line(pp - dir * 7.0, pp, Color(0.92, 0.88, 0.78, 0.55), 1.2)
			c.draw_circle(pp, 2.0, Color(0.95, 0.92, 0.84, 0.95))

	# 3. Visceral Combat VFX (Falcata arcs, Spear thrusts, Perfect Parry rings, Sparks, Blood, Dust)
	for e in _fx:
		var u := clampf(float(e["t"]) / maxf(float(e["dur"]), 0.01), 0.0, 1.0)
		var a := 1.0 - u
		var pos: Vector2 = e.get("pos", Vector2.ZERO)
		var dir: Vector2 = e.get("dir", Vector2.RIGHT)
		var sc: float = float(e.get("scale", 1.0))
		var kind := str(e.get("kind", "slash"))
		var ang := atan2(dir.y, dir.x)

		if kind in ["hero_slash", "hero_heavy"]:
			var heavy := (kind == "hero_heavy")
			var r := (25.0 if heavy else 19.0) * sc
			var sweep := 1.32 if heavy else 1.02
			var col := Color(1.0, 0.86, 0.42, a * 0.94) if heavy else Color(0.96, 0.94, 0.86, a * 0.86)
			var center := pos - dir * (r * 0.40) + Vector2(0, -13.0)
			c.draw_arc(center, r, ang - sweep * 0.6, ang + sweep * 0.6, 14, col, (3.8 if heavy else 2.5) * (0.4 + 0.6 * a))
			c.draw_arc(center, r * 0.82, ang - sweep * 0.45, ang + sweep * 0.45, 10, Color(1, 1, 1, a * 0.68), 1.3)
		elif kind in ["slash", "flank_crit"]:
			# Sleek, subtle AI steel glint + crimson impact sparks (never obscures Astra sprites in melee!)
			var crit := (kind == "flank_crit")
			var r := (12.5 if crit else 10.0) * sc
			var col := Color(1.0, 0.82, 0.46, a * 0.78) if crit else Color(0.94, 0.92, 0.84, a * 0.56)
			var center := pos - dir * (r * 0.35) + Vector2(0, -12.0)
			c.draw_arc(center, r, ang - 0.52, ang + 0.52, 8, col, (2.2 if crit else 1.5) * a + 0.5)
			for k in (4 if crit else 2):
				var sa := ang + (float(k) - (1.5 if crit else 0.5)) * 0.42
				var sd := Vector2(cos(sa), sin(sa))
				c.draw_line(pos + Vector2(0, -12) + sd * (u * 4.0), pos + Vector2(0, -12) + sd * (5.0 + u * 11.0), Color(0.86, 0.16, 0.12, a * 0.78), 1.4)
		elif kind in ["hero_spear", "thrust"]:
			var len_s := (36.0 if kind == "hero_spear" else 22.0) * sc
			var p0 := pos - dir * (len_s * 0.45) + Vector2(0, -13.0)
			var p1 := pos + dir * (len_s * 0.55) + Vector2(0, -13.0)
			c.draw_line(p0, p1, Color(0.96, 0.97, 1.0, a * 0.95), 3.0 * a + 0.8)
			c.draw_line(p0 + dir * 6.0, p1 + dir * 5.0, Color(1.0, 0.90, 0.58, a * 0.72), 1.4)
		elif kind == "parry":
			var r := lerpf(10.0, 38.0 * sc, u)
			var center := pos + Vector2(0, -12.0)
			c.draw_arc(center, r, 0.0, TAU, 24, Color(1.0, 0.90, 0.40, a * 0.95), 3.2 * a + 0.6)
			for k in 8:
				var sa := float(k) * TAU / 8.0 + 0.25
				var sd := Vector2(cos(sa), sin(sa))
				c.draw_line(center + sd * (r * 0.55), center + sd * (r * 1.15), Color(1.0, 0.96, 0.72, a), 1.7)
		elif kind == "shield_block":
			var center := pos + Vector2(0, -12.0)
			for k in 5:
				var sa := ang + PI + (float(k) - 2.0) * 0.42
				var sd := Vector2(cos(sa), sin(sa))
				c.draw_line(center + sd * (u * 5.0), center + sd * (5.0 + u * 15.0), Color(1.0, 0.86, 0.45, a), 1.8)
		elif kind == "kill":
			var center := pos + Vector2(0, -10.0)
			for k in 7:
				var sa := ang + (float(k) - 3.0) * 0.42
				var sd := Vector2(cos(sa), sin(sa))
				c.draw_line(center + sd * (u * 4.0), center + sd * (6.0 + u * 18.0 * sc), Color(0.76, 0.12, 0.10, a * 0.92), 2.0)
		elif kind == "dust":
			var center := pos + dir * (u * 12.0) + Vector2(0, 2.0)
			c.draw_circle(center, (4.0 + u * 7.0) * sc, Color(0.76, 0.68, 0.54, a * 0.36))
		elif kind in ["rally_wave", "order_complete", "morale_break"]:
			var r := lerpf(12.0, 56.0 * sc, u)
			var col := Color(0.95, 0.32, 0.24, a * 0.8) if kind == "morale_break" else Color(1.0, 0.84, 0.38, a * 0.82)
			_draw_ring(c, pos, r, r * 0.54, col, 2.2)
		elif kind == "trap_trigger":
			var r := lerpf(12.0, 68.0, u)
			_draw_ring(c, pos, r, r * 0.55, Color(0.86, 0.68, 0.44, a * 0.85), 2.6)
			for k in 6:
				var sa := float(k) * TAU / 6.0 + u * 2.0
				var sd := Vector2(cos(sa), sin(sa))
				c.draw_circle(pos + sd * (r * 0.65), 6.0 * a + 2.0, Color(0.68, 0.56, 0.40, a * 0.45))

	# 4. ONLY contextual diegetic prompt: tiny [E] pill ONLY when Viriato stands right next to an interactable!
	if show_interact_prompt and sim.control_mode == HybridSim.ControlMode.MODE_B_HYBRID and sim.hero != null and sim.hero.alive:
		var inter := sim.nearest_interactable_for_hero()
		if not inter.is_empty():
			var txt := "[E] %s" % str(inter["label"])
			var p: Vector2 = inter["pos"] + Vector2(0, -34.0)
			var tw := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
			var rect := Rect2(p.x - tw * 0.5 - 6.0, p.y - 11.0, tw + 12.0, 15.0)
			c.draw_rect(rect, Color(0.08, 0.07, 0.05, 0.84))
			c.draw_rect(rect, Color(0.94, 0.78, 0.38, 0.85), false, 1.0)
			c.draw_string(_font, Vector2(rect.position.x + 6.0, rect.position.y + 11.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.98, 0.93, 0.78))

	# 5. Box-selection rectangle in Tactical Mode / Tactical Pause
	if _box_active and _box_rect.size.length_squared() > 16.0:
		c.draw_rect(_box_rect, Color(0.92, 0.82, 0.46, 0.14))
		c.draw_rect(_box_rect, Color(0.95, 0.84, 0.48, 0.85), false, 1.2)

func _draw_ellipse(c: Node2D, center: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 16:
		var a := float(i) * TAU / 16.0
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	c.draw_colored_polygon(pts, col)

func _draw_ring(c: Node2D, center: Vector2, rx: float, ry: float, col: Color, w: float) -> void:
	var pts := PackedVector2Array()
	for i in 21:
		var a := float(i) * TAU / 20.0
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	c.draw_polyline(pts, col, w)
