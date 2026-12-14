class_name HybridRenderer
extends Node2D
## SENTINEL Hybrid Combat V2 Renderer — Minimalist, Diegetic, Serious.
## Renders Viriato, 32 soldiers, ox-cart, traps & interactive props inside Astra's MapRenderer2D.depth (Y-sorted).
## V2 upgrades:
##   - Procedural expressive animations layered on Astra's 32px sprites (coiled ready stance, wind-up coil,
##     strike follow-through, directional hit recoil, shield-block brace, stagger tremble, panic flight,
##     and physical death-fall collapse).
##   - Crisp silent-text diegetic order confirmations (move chevron + ghost line, attack crossed blades,
##     defend facing bracket, retreat double-chevron, follow tether, formation ghost slots, interact pulse).
##   - Dropped Roman shields on panic, boulder avalanche rubble, ambush shadow tint, water splashes, and zero prose!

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

var _nodes := {}
var _cart_root: Node2D = null
var _cart_sp: Sprite2D = null
var _ox_sp: Sprite2D = null
var _obj_nodes := {}

var _fx: Array[Dictionary] = []
var _scars: Array[Dictionary] = []
var _dropped_shields: Array[Dictionary] = []
var _order_fx: Array[Dictionary] = []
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

	# 1. Interactive guerrilla props (Astra O Vau sprites)
	for o in sim.objects:
		var root := Node2D.new()
		root.position = o.pos
		var entry := {"root": root, "sprites": [], "glow": null, "kind": o.kind}
		if o.kind == "log_trap":
			root.add_child(_make_shadow(Vector2(0, 4), 2.1))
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
		elif o.kind == "rock_trap":
			root.add_child(_make_shadow(Vector2(0, 4), 2.0))
			for pair in [["granite", Vector2(0, -3), 0.72], ["rock", Vector2(-13, 3), 0.68], ["rock", Vector2(13, 2), 0.62]]:
				var rk := Sprite2D.new()
				rk.texture = VauArt.tex(pair[0])
				rk.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				rk.position = pair[1]
				rk.scale = Vector2(float(pair[2]), float(pair[2]))
				root.add_child(rk)
				entry["sprites"].append(rk)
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
			gl.scale = Vector2(1.75, 1.75)
			gl.modulate = Color(1.0, 0.56, 0.18, 0.72)
			gl.visible = o.used
			root.add_child(gl)
			entry["glow"] = gl
		elif o.kind == "withdrawal":
			root.add_child(_make_shadow(Vector2(0, 3), 1.4))
			for pair in [["rock", Vector2(0, 1), 0.52], ["rock", Vector2(-9, 4), 0.38], ["reed", Vector2(11, 0), 0.95]]:
				var sp := Sprite2D.new()
				sp.texture = VauArt.tex(pair[0])
				sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				sp.position = pair[1]
				sp.scale = Vector2(float(pair[2]), float(pair[2]))
				root.add_child(sp)
				entry["sprites"].append(sp)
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

	# 3. All 33 fighters
	for f in sim.fighters:
		var root := Node2D.new()
		root.position = f.pos
		var sh := _make_shadow(Vector2(0, 1), 1.25 if f.is_hero or f.is_officer else 1.0)
		root.add_child(sh)
		var visual_role := "centuriao" if f.is_officer else f.role
		var look := 0 if f.is_hero else VauArt.look_of(f.id)
		var sp := VauArt.make_person(visual_role, look, 32)
		var base_sc := 1.08 if f.is_hero else (1.05 if f.is_officer else 1.0)
		sp.scale = Vector2(base_sc, base_sc)
		root.add_child(sp)
		_depth.add_child(root)
		_nodes[f.id] = {"root": root, "sp": sp, "sh": sh, "base_sc": base_sc}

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
	_dropped_shields.clear()
	_order_fx.clear()

func _make_shadow(off: Vector2, sc: float) -> Sprite2D:
	var sh := Sprite2D.new()
	sh.texture = SHADOW_TEX
	sh.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sh.position = off
	sh.scale = Vector2(sc, sc)
	sh.modulate = Color(1, 1, 1, 0.78)
	return sh

func set_preview(p: Array[Dictionary]) -> void:
	_preview = p

func set_box(active: bool, rect: Rect2) -> void:
	_box_active = active
	_box_rect = rect

## Structured diegetic order confirmation (move, attack, defend, retreat, follow, form, interact).
func add_order_event(ev: Dictionary) -> void:
	var e := ev.duplicate(true)
	var kind := str(e.get("kind", "move"))
	e["t"] = 0.0
	e["dur"] = 0.85 if kind == "form" else (0.78 if kind in ["move", "defend", "attack", "retreat"] else 0.65)
	_order_fx.append(e)

func add_order_pulse(pos: Vector2, kind: String) -> void:
	add_order_event({"kind": kind, "pos": pos, "heading": 0.0, "origins": []})

func add_fx(ev: Dictionary) -> void:
	var kind := str(ev.get("kind", "slash"))
	if kind == "shield_drop":
		_dropped_shields.append({
			"pos": ev.get("pos", Vector2.ZERO),
			"dir": ev.get("dir", Vector2.RIGHT),
			"side": str(ev.get("side", "rom")),
		})
		if _dropped_shields.size() > 28:
			_dropped_shields.pop_front()
		return
	if kind == "bleed_drop":
		_scars.append({"pos": ev.get("pos", Vector2.ZERO), "kind": "blood", "r": 2.6})
		if _scars.size() > 95: _scars.pop_front()
		return

	var dur := 0.28
	if kind in ["hero_slash", "hero_heavy", "hero_spear"]: dur = 0.25
	elif kind in ["parry", "rally_wave", "morale_break"]: dur = 0.56
	elif kind in ["trap_trigger", "rock_avalanche"]: dur = 0.75
	elif kind == "kill": dur = 0.48
	elif kind in ["dust", "splash"]: dur = 0.36
	var e := ev.duplicate()
	e["t"] = 0.0
	e["dur"] = dur
	_fx.append(e)

	if kind in ["kill", "flank_crit", "trap_trigger", "rock_avalanche"]:
		_scars.append({
			"pos": ev.get("pos", Vector2.ZERO),
			"kind": "rubble" if kind == "rock_avalanche" else ("crater" if kind == "trap_trigger" else "blood"),
			"r": 16.0 if kind == "rock_avalanche" else (13.0 if kind == "trap_trigger" else (7.0 if kind == "kill" else 4.2)),
		})
		if _scars.size() > 95:
			_scars.pop_front()

func step_visuals(dt: float) -> void:
	_t += dt
	if sim == null: return
	var sky_tint: Color = VauArt.SKY_TINT[map_renderer.sky] if map_renderer != null else Color.WHITE

	# 1. Sync interactive objects (including animated tumbling logs & falling boulders!)
	for o in sim.objects:
		if not _obj_nodes.has(o.id): continue
		var entry: Dictionary = _obj_nodes[o.id]
		if o.kind in ["log_trap", "rock_trap"]:
			entry["root"].modulate = Color(0.60, 0.58, 0.56, 0.68) if o.used else sky_tint
			if o.used and o.active_t > 0.0:
				var u := clampf((1.0 - o.active_t / 2.0) * 3.8, 0.0, 1.0)
				entry["root"].position = o.pos.lerp(o.impact_pos, u)
		elif o.kind == "javelins":
			entry["root"].visible = not o.used
		elif o.kind == "brazier":
			var sprs: Array = entry["sprites"]
			if sprs.size() >= 2:
				var fire: Sprite2D = sprs[1]
				fire.visible = o.used
				if o.used:
					fire.scale = Vector2(1.0 + sin(_t * 15.0) * 0.1, 1.0 + cos(_t * 18.0) * 0.12)
			var gl: Sprite2D = entry["glow"]
			if gl != null:
				gl.visible = o.used
				if o.used:
					gl.modulate.a = 0.62 + sin(_t * 12.0) * 0.14

	# 2. Sync Supply Cart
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

	# 3. Sync all 33 fighters with expressive procedural animation states!
	for f in sim.fighters:
		if not _nodes.has(f.id): continue
		var d: Dictionary = _nodes[f.id]
		var root: Node2D = d["root"]
		var sp: Sprite2D = d["sp"]
		var sh: Sprite2D = d["sh"]
		var bsc: float = float(d["base_sc"])

		if f.extracted:
			root.visible = false
			continue
		root.visible = true
		root.position = f.pos + f.lunge_off + f.knock_off
		sp.flip_h = f.facing_left
		var face_sgn := -1.0 if f.facing_left else 1.0

		# Physical Death Collapse (0.30s tumble before settling into FRAME_FALLEN!)
		if not f.alive:
			if f.death_t > 0.0:
				var u := 1.0 - clampf(f.death_t / 0.30, 0.0, 1.0)
				VauArt.set_frame(sp, VauArt.FRAME_FALLEN if u > 0.52 else VauArt.FRAME_WIND)
				var fall_sgn := -1.0 if f.death_dir.x < 0.0 else 1.0
				sp.rotation = fall_sgn * (0.65 * (1.0 - u) if u <= 0.52 else 0.0)
				sp.position = Vector2(0.0, -sin(u * PI) * 5.0)
				sp.scale = Vector2(bsc * (1.0 + u * 0.08), bsc * (1.0 - u * 0.14))
				sp.skew = fall_sgn * 0.25 * (1.0 - u)
				sp.modulate = Color(1.15, 0.52, 0.48, 0.95).lerp(sky_tint * Color(0.74, 0.70, 0.68, 0.88), u)
				sh.visible = true
				sh.modulate.a = 0.6 * (1.0 - u)
			else:
				VauArt.set_frame(sp, VauArt.FRAME_FALLEN)
				sp.rotation = 0.0
				sp.skew = 0.0
				sp.position = Vector2.ZERO
				sp.scale = Vector2(bsc, bsc)
				sp.modulate = sky_tint * Color(0.74, 0.70, 0.68, 0.86)
				sh.visible = false
			root.z_index = -1
			continue

		sh.visible = true
		sh.modulate.a = 0.78
		root.z_index = 0
		sp.rotation = 0.0

		# Base sprite frame selection
		var moving := f.vel.length_squared() > 24.0
		if f.strike_anim_t > 0.0:
			VauArt.set_frame(sp, VauArt.FRAME_STRIKE)
		elif f.windup_t > 0.0:
			VauArt.set_frame(sp, VauArt.FRAME_WIND)
		elif moving:
			VauArt.set_frame(sp, int(f.anim_t) % 8)
		else:
			VauArt.set_frame(sp, VauArt.FRAME_IDLE)

		# Procedural expressive posture transforms (lean, squash/stretch, recoil, panic bob!)
		var sx := bsc
		var sy := bsc
		var sk := 0.0
		var ox := 0.0
		var oy := 0.0

		if f.panicking:
			# Frantic hunched flight!
			sk = face_sgn * 0.22
			sy *= 0.93
			oy = -absf(sin(f.anim_t * 1.9)) * 2.6
			ox = sin(_t * 36.0 + float(f.id)) * 0.9
		elif f.retreating and moving:
			# Disciplined fast withdrawal crouch
			sk = face_sgn * 0.13
			sy *= 0.95
			oy = -absf(sin(f.anim_t * 1.4)) * 1.5
		elif f.strike_anim_t > 0.0:
			# Visceral follow-through (Spear lunges long; Falcata snaps aggressively!)
			var su := clampf(f.strike_anim_t / 0.24, 0.0, 1.0)
			var is_sp := (f.weapon == HybridSim.WeaponKind.SPEAR)
			sk = face_sgn * (0.20 if is_sp else 0.24) * su
			sx *= 1.0 + (0.14 if is_sp else 0.08) * su
			sy *= 1.0 - 0.06 * su
		elif f.windup_t > 0.0:
			# Coiled anticipation before strike lands!
			var wu := 1.0 - clampf(f.windup_t / maxf(f.windup_max, 0.05), 0.0, 1.0)
			sk = -face_sgn * (0.18 * wu)
			sx *= 1.0 + 0.06 * wu
			sy *= 1.0 - 0.08 * wu
		elif f.blocking or f.block_recoil_t > 0.0:
			# Low planted Caetra / Scutum brace stance
			var br := clampf(f.block_recoil_t / 0.20, 0.0, 1.0)
			sk = face_sgn * (0.08 - 0.24 * br)
			sx *= 1.06
			sy *= 0.91
		elif f.hit_recoil_t > 0.0:
			# Sharp directional blow recoil!
			var hu := clampf(f.hit_recoil_t / 0.20, 0.0, 1.0)
			var hsgn := 1.0 if f.hit_dir.x >= 0.0 else -1.0
			sk = hsgn * 0.28 * hu
			sy *= 1.0 - 0.09 * hu
			sx *= 1.0 + 0.07 * hu
		elif f.stagger_t > 0.0:
			# Staggered / dizzy off-balance
			ox = sin(_t * 46.0 + float(f.id)) * 1.8
			sk = sin(_t * 24.0 + float(f.id)) * 0.14
			sy *= 0.94
		elif f.in_combat:
			# Aggressive coiled wolf ready stance!
			var breath := sin(_t * 5.6 + float(f.id) * 1.3)
			sk = face_sgn * (0.07 + 0.02 * breath)
			sy *= 0.96 + 0.022 * breath
			sx *= 1.02 - 0.012 * breath
			if f.wavering:
				ox = sin(_t * 32.0 + float(f.id)) * 0.85
				sk -= face_sgn * 0.06
		elif f.wounded:
			sy *= 0.95
			sk = face_sgn * 0.05

		if f.parry_flash_t > 0.0:
			var pu := clampf(f.parry_flash_t / 0.28, 0.0, 1.0)
			sy *= 1.0 + 0.08 * pu
			sk = -face_sgn * 0.10 * pu

		sp.scale = Vector2(sx, sy)
		sp.skew = sk
		sp.position = Vector2(ox, oy)

		# Expressive tinting (hit flash, ambush shadow cloak, parry glint, stagger pallor)
		var tint := sky_tint
		if f.hit_flash_t > 0.0:
			tint = Color(1.45, 0.58, 0.50, 1.0)
		elif f.parry_flash_t > 0.0:
			tint = Color(1.30, 1.24, 1.02, 1.0)
		elif f.concealed:
			tint = sky_tint * Color(0.56, 0.62, 0.66, 0.86)
		elif f.stagger_t > 0.0:
			tint = sky_tint * Color(1.12, 1.02, 0.74, 1.0)
		elif f.panicking:
			tint = sky_tint * Color(0.92, 0.86, 0.82, 0.95)
		if f.dodge_t > 0.0:
			tint.a = 0.62
		sp.modulate = tint

	# Step transient FX & diegetic order confirmations
	var keep_fx: Array[Dictionary] = []
	for e in _fx:
		e["t"] = float(e["t"]) + dt
		if float(e["t"]) < float(e["dur"]):
			keep_fx.append(e)
	_fx = keep_fx

	var keep_o: Array[Dictionary] = []
	for o in _order_fx:
		o["t"] = float(o["t"]) + dt
		if float(o["t"]) < float(o["dur"]):
			keep_o.append(o)
	_order_fx = keep_o

	_under.queue_redraw()
	_over.queue_redraw()

# ─────────────────────────── Grounded Under-Layer (Scars, Dropped Shields, Order Glyphs) ───────────────────────────

func _draw_under(c: Node2D) -> void:
	if sim == null: return

	# 1. Subtle ground scars (blood pools, craters, boulder rubble)
	for sc in _scars:
		var p: Vector2 = sc["pos"]
		var r: float = float(sc["r"])
		var k := str(sc["kind"])
		if k == "rubble":
			_draw_ellipse(c, p + Vector2(0, 2), r, r * 0.52, Color(0.14, 0.14, 0.13, 0.55))
			for j in 5:
				var a := float(j) * 1.25 + 0.4
				_draw_ellipse(c, p + Vector2(cos(a) * r * 0.65, sin(a) * r * 0.35), 4.2, 2.8, Color(0.32, 0.31, 0.29, 0.85))
		else:
			var col := Color(0.22, 0.03, 0.03, 0.42) if k == "blood" else Color(0.14, 0.11, 0.08, 0.48)
			_draw_ellipse(c, p + Vector2(0, 2), r, r * 0.52, col)

	# 2. Dropped shields where panicking Romans lost their nerve!
	for ds in _dropped_shields:
		var p: Vector2 = ds["pos"] + Vector2(0, 3)
		var sc_col := Color(0.48, 0.14, 0.12, 0.88) if ds["side"] == "rom" else Color(0.34, 0.32, 0.24, 0.85)
		_draw_ellipse(c, p, 5.2, 3.0, Color(0.06, 0.05, 0.04, 0.45))
		_draw_ellipse(c, p + Vector2(0, -1), 4.6, 2.5, sc_col)
		_draw_ring(c, p + Vector2(0, -1), 4.6, 2.5, Color(0.68, 0.58, 0.38, 0.78), 0.9)

	# 3. Subtle ambush grove shadow rims & interactive object ground rings (austere, never glowing neon!)
	for o in sim.objects:
		if o.used and o.kind != "withdrawal": continue
		var pulse := 0.22 + sin(_t * 2.6) * 0.06
		var col := Color(0.76, 0.68, 0.52, pulse)
		if o.kind in ["log_trap", "rock_trap"]: col = Color(0.84, 0.48, 0.24, pulse + 0.06)
		elif o.kind == "withdrawal": col = Color(0.66, 0.74, 0.78, pulse + 0.04)
		_draw_ring(c, o.pos + Vector2(0, 3), 17.0, 9.0, col, 1.2)
		if o.kind == "withdrawal":
			# Pale iron double-chevron pointing west into the mountain trail
			var wp := o.pos + Vector2(-4, 2)
			for s in 2:
				var x0 := wp.x - float(s) * 6.0
				c.draw_polyline(PackedVector2Array([Vector2(x0 + 4, wp.y - 4), Vector2(x0, wp.y), Vector2(x0 + 4, wp.y + 4)]), Color(0.76, 0.82, 0.84, 0.55), 1.4)

	# 4. Supply Cart subtle iron-gold contour
	if sim.cart != null and not sim.cart.captured and not sim.cart.escaped:
		_draw_ring(c, sim.cart.pos + Vector2(0, 4), 28.0, 14.0, Color(0.78, 0.64, 0.36, 0.26), 1.3)

	# 5. Fighter grounded diegetic rings (concealment shadow, wavering fracture, order ack pulse, selection)
	var show_hero_sel := sim.control_mode == HybridSim.ControlMode.MODE_A_TACTICAL
	for f in sim.fighters:
		if not f.alive or f.extracted: continue
		var fp := f.pos + Vector2(0, 2)
		if f.concealed:
			_draw_ring(c, fp, 11.5, 5.8, Color(0.32, 0.42, 0.46, 0.42), 1.1)
		if f.wavering and not f.panicking:
			# Nervous fractured ash-amber arcs at feet (signals shaky morale without text!)
			var flick := 0.38 + 0.25 * sin(_t * 12.0 + float(f.id))
			var wc := Color(0.86, 0.58, 0.28, flick)
			c.draw_arc(fp, 11.0, 0.3, 1.3, 6, wc, 1.3)
			c.draw_arc(fp, 11.0, PI + 0.3, PI + 1.3, 6, wc, 1.3)
		if f.order_ack_t > 0.0:
			var au := 1.0 - clampf(f.order_ack_t / 0.48, 0.0, 1.0)
			var ar := lerpf(9.0, 19.0, au)
			_draw_ring(c, fp, ar, ar * 0.52, Color(0.86, 0.82, 0.70, (1.0 - au) * 0.78), 1.6)

	var check_squads: Array[HybridSim.Squad] = []
	if show_hero_sel and sim.hero_squad != null:
		check_squads.append(sim.hero_squad)
	for sq in sim.lus_squads:
		check_squads.append(sq)

	for sq in check_squads:
		if not sq.selected or sq.alive_count() == 0: continue
		for m in sq.alive_members():
			var col := Color(0.86, 0.78, 0.52, 0.62) if m.is_hero else Color(0.68, 0.76, 0.64, 0.54)
			_draw_ring(c, m.pos + Vector2(0, 2), 11.5, 5.8, col, 1.3)
		if sq.order in ["move", "defend", "retreat"] and sq.centroid().distance_to(sq.goal_anchor) > 22.0:
			var ocol := Color(0.66, 0.74, 0.80, 0.38) if sq.order == "retreat" else Color(0.78, 0.72, 0.54, 0.40)
			c.draw_dashed_line(sq.centroid(), sq.goal_anchor, ocol, 1.2, 6.0)
			_draw_ring(c, sq.goal_anchor + Vector2(0, 2), 12.0, 6.0, ocol, 1.2)
		elif sq.order == "attack" and sq.target_squad != null and sq.target_squad.alive_count() > 0:
			var tc := sq.target_squad.centroid()
			c.draw_dashed_line(sq.centroid(), tc, Color(0.78, 0.24, 0.20, 0.44), 1.3, 6.0)
			_draw_ring(c, tc + Vector2(0, 2), 17.0, 8.5, Color(0.78, 0.24, 0.20, 0.48), 1.4)

	# 6. Viriato's austere grounded ring & subtle weapon aim crescent in Mode B
	if sim.hero != null and sim.hero.alive and not sim.hero.extracted:
		var h := sim.hero
		var hp_pos := h.pos + Vector2(0, 2)
		var ring_col := Color(0.86, 0.78, 0.54, 0.76) if sim.control_mode == HybridSim.ControlMode.MODE_B_HYBRID else Color(0.82, 0.74, 0.50, 0.40)
		_draw_ring(c, hp_pos, 13.0, 6.6, ring_col, 1.6)
		if sim.control_mode == HybridSim.ControlMode.MODE_B_HYBRID:
			var ang := atan2(h.aim_dir.y, h.aim_dir.x)
			var r_reach := 22.0 if h.weapon == HybridSim.WeaponKind.SPEAR else 17.5
			var arc_col := Color(0.86, 0.80, 0.66, 0.42) if h.weapon == HybridSim.WeaponKind.FALCATA else Color(0.76, 0.84, 0.88, 0.48)
			c.draw_arc(hp_pos, r_reach, ang - 0.48, ang + 0.48, 12, arc_col, 1.5)
			var tip := hp_pos + h.aim_dir * (r_reach + 4.5)
			var perp := Vector2(-h.aim_dir.y, h.aim_dir.x)
			c.draw_colored_polygon(PackedVector2Array([tip, tip - h.aim_dir * 4.5 + perp * 2.6, tip - h.aim_dir * 4.5 - perp * 2.6]), arc_col)

	# 7. (Active order confirmations & live formation previews now render on _over with dark underlay so they stay crystal-clear even over dark forest shadows!)

func _draw_order_confirmation(c: Node2D, o: Dictionary) -> void:
	var u := clampf(float(o["t"]) / maxf(float(o["dur"]), 0.01), 0.0, 1.0)
	var a := (1.0 - u) * (1.0 - u * 0.25)
	var kind := str(o.get("kind", "move"))
	var pos: Vector2 = o.get("pos", Vector2.ZERO)
	var hd: float = float(o.get("heading", 0.0))
	var fwd := Vector2(cos(hd), sin(hd))
	var right := Vector2(-fwd.y, fwd.x)
	var origins: Array = o.get("origins", [])
	var sh := Color(0.04, 0.04, 0.05, a * 0.72)

	if kind == "move":
		var col := Color(0.94, 0.90, 0.76, a * 0.96)
		var r := lerpf(24.0, 8.0, u)
		_draw_ring(c, pos + Vector2(0, 3), r, r * 0.52, sh, 3.0)
		_draw_ring(c, pos + Vector2(0, 2), r, r * 0.52, col, 2.0)
		var tip := pos + fwd * (5.0 + u * 8.0)
		var chev := PackedVector2Array([tip - fwd * 7.0 + right * 6.5, tip, tip - fwd * 7.0 - right * 6.5])
		c.draw_polyline(chev, sh, 3.4)
		c.draw_polyline(chev, col, 2.2)
		for org in origins:
			c.draw_dashed_line(org, pos, Color(col.r, col.g, col.b, a * 0.62), 1.6, 5.0)
	elif kind == "defend":
		var col := Color(0.95, 0.82, 0.50, a * 0.98)
		var r := lerpf(10.0, 26.0, u)
		_draw_ring(c, pos + Vector2(0, 2), r, r * 0.52, Color(col.r, col.g, col.b, a * 0.65), 1.8)
		var pL := pos - right * 16.0
		var pR := pos + right * 16.0
		var brk := PackedVector2Array([pL - fwd * 6.0, pL, pR, pR - fwd * 6.0])
		c.draw_polyline(brk, sh, 4.0)
		c.draw_polyline(brk, col, 2.6)
		for k in [-1, 0, 1]:
			var bp := pos + right * (float(k) * 9.0)
			c.draw_line(bp, bp + fwd * 7.5, col, 2.0)
		for org in origins:
			c.draw_dashed_line(org, pos, Color(col.r, col.g, col.b, a * 0.58), 1.5, 5.0)
	elif kind == "attack":
		var col := Color(0.96, 0.28, 0.22, a * 0.98)
		var r := lerpf(30.0, 12.0, u)
		_draw_ring(c, pos + Vector2(0, 3), r, r * 0.54, sh, 3.4)
		_draw_ring(c, pos + Vector2(0, 2), r, r * 0.54, col, 2.2)
		var sz := 8.5 + (1.0 - u) * 3.0
		c.draw_line(pos + Vector2(-sz, -sz * 0.7), pos + Vector2(sz, sz * 0.7), sh, 3.6)
		c.draw_line(pos + Vector2(sz, -sz * 0.7), pos + Vector2(-sz, sz * 0.7), sh, 3.6)
		c.draw_line(pos + Vector2(-sz, -sz * 0.7), pos + Vector2(sz, sz * 0.7), col, 2.2)
		c.draw_line(pos + Vector2(sz, -sz * 0.7), pos + Vector2(-sz, sz * 0.7), col, 2.2)
		for org in origins:
			c.draw_dashed_line(org, pos, Color(col.r, col.g, col.b, a * 0.68), 1.7, 5.0)
	elif kind == "retreat":
		var col := Color(0.80, 0.88, 0.94, a * 0.96)
		var r := lerpf(9.0, 28.0, u)
		_draw_ring(c, pos + Vector2(0, 2), r, r * 0.52, col, 1.9)
		for s in 2:
			var tip := pos + Vector2(-float(s) * 8.0 - u * 5.0, 0.0)
			var pts := PackedVector2Array([tip + Vector2(6, -5.5), tip, tip + Vector2(6, 5.5)])
			c.draw_polyline(pts, sh, 3.4)
			c.draw_polyline(pts, col, 2.1)
		for org in origins:
			c.draw_dashed_line(org, pos, Color(col.r, col.g, col.b, a * 0.60), 1.5, 6.0)
	elif kind == "follow":
		var col := Color(0.94, 0.90, 0.78, a * 0.96)
		var r := lerpf(20.0, 8.0, u)
		_draw_ring(c, pos + Vector2(0, 2), r, r * 0.52, col, 2.0)
		for org in origins:
			var mid := (org as Vector2).lerp(pos, clampf(u * 1.4, 0.0, 1.0))
			c.draw_dashed_line(mid, pos, Color(col.r, col.g, col.b, a * 0.75), 1.8, 4.0)
	elif kind == "form":
		var col := Color(0.95, 0.86, 0.62, a * 0.96)
		var slots: PackedVector2Array = o.get("slots", PackedVector2Array())
		for s in slots:
			_draw_ellipse(c, s + Vector2(0, 2), 6.2, 3.2, Color(col.r, col.g, col.b, a * 0.32))
			_draw_ring(c, s + Vector2(0, 2), 6.2, 3.2, col, 1.7)
		_draw_ring(c, pos + Vector2(0, 2), lerpf(11.0, 30.0, u), lerpf(5.5, 15.0, u), Color(col.r, col.g, col.b, a * 0.58), 1.6)
	elif kind == "interact":
		var col := Color(0.96, 0.70, 0.32, a * 0.96)
		var r := lerpf(9.0, 32.0, u)
		_draw_ring(c, pos + Vector2(0, 2), r, r * 0.52, col, 2.2)

# ─────────────────────────── Over-Layer (Weapon Arcs, Parries, Telegraphs, Diegetic Icons) ───────────────────────────

func _draw_over(c: Node2D) -> void:
	if sim == null: return

	# 0. Active Silent-Text Diegetic Order Confirmations & Live Tactical Formation Preview (rendered above shadows/canopies!)
	for o in _order_fx:
		_draw_order_confirmation(c, o)
	for pr in _preview:
		var valid: bool = pr["valid"]
		var col := Color(0.94, 0.86, 0.62, 0.94) if valid else Color(0.92, 0.28, 0.24, 0.92)
		var slots: PackedVector2Array = pr["slots"]
		for s in slots:
			_draw_ellipse(c, s + Vector2(0, 2), 6.2, 3.2, Color(col.r, col.g, col.b, 0.30))
			_draw_ring(c, s + Vector2(0, 2), 6.2, 3.2, col, 1.7)
		var anc: Vector2 = pr["anchor"]
		var hd: float = float(pr["heading"])
		var fwd := Vector2(cos(hd), sin(hd))
		c.draw_line(anc, anc + fwd * 24.0, col, 2.1)

	# 1. Fighter combat cues: windup steel glint, stagger wobble, Caetra block/parry arc, micro-HP sliver
	for f in sim.fighters:
		if not f.alive or f.extracted: continue
		var base := f.pos + f.lunge_off + f.knock_off

		# Cold-steel telegraph glint during enemy strike wind-up
		if not f.is_hero and f.windup_t > 0.0:
			var prog := 1.0 - clampf(f.windup_t / maxf(f.windup_max, 0.05), 0.0, 1.0)
			var glint_pos := base + Vector2(-7.0 if f.facing_left else 7.0, -25.0)
			var g_r := lerpf(2.4, 5.8, prog)
			var g_col := Color(0.96, 0.92, 0.78, 0.60 + prog * 0.40) if f.side == "rom" else Color(0.84, 0.90, 0.86, 0.42)
			c.draw_line(glint_pos + Vector2(-g_r, 0), glint_pos + Vector2(g_r, 0), g_col, 1.5)
			c.draw_line(glint_pos + Vector2(0, -g_r), glint_pos + Vector2(0, g_r), g_col, 1.5)

		# Stagger broken-posture ticks above dizzy / parried fighters
		if f.stagger_t > 0.25:
			var st_p := base + Vector2(0, -33.0)
			for k in 2:
				var a := _t * 9.5 + float(k) * PI
				c.draw_circle(st_p + Vector2(cos(a) * 5.2, sin(a) * 2.1), 1.5, Color(0.94, 0.82, 0.44, 0.92))

		# Viriato's raised Caetra shield arc (sharp pale-gold parry timing flash vs solid iron-bronze hold)
		if f.is_hero and f.blocking:
			var ang := atan2(f.aim_dir.y, f.aim_dir.x)
			var is_parry_win := f.block_hold_t <= HybridSim.PARRY_WINDOW_S
			var sh_col := Color(0.98, 0.90, 0.56, 0.98) if is_parry_win else Color(0.74, 0.68, 0.56, 0.82)
			var sh_c := base + Vector2(0, -13.0)
			c.draw_arc(sh_c, 15.0, ang - 0.88, ang + 0.88, 14, sh_col, 3.4 if is_parry_win else 2.4)
			if is_parry_win:
				c.draw_arc(sh_c, 18.5, ang - 0.78, ang + 0.78, 12, Color(1.0, 0.98, 0.84, 0.58), 1.6)

		# Tiny 2px health sliver ONLY when damaged
		if f.hp < f.max_hp - 0.5:
			var bw := 18.0 if f.is_hero else (15.0 if f.is_officer else 12.0)
			var frac := clampf(f.hp / f.max_hp, 0.0, 1.0)
			var bp := base + Vector2(-bw * 0.5, -35.0 if f.is_hero else -31.0)
			c.draw_rect(Rect2(bp - Vector2(1, 1), Vector2(bw + 2, 4)), Color(0.05, 0.05, 0.05, 0.78))
			var col := Color(0.54, 0.74, 0.46) if f.side == "lus" else Color(0.82, 0.24, 0.20)
			if f.is_hero and frac < 0.38: col = Color(0.90, 0.24, 0.18)
			c.draw_rect(Rect2(bp, Vector2(bw * frac, 2.0)), col)

	# 2. Active Projectiles
	for p in sim.projectiles:
		var u := clampf(p.t / maxf(p.max_t, 0.05), 0.0, 1.0)
		var arc := sin(u * PI) * p.arc_h
		var pp := p.pos + Vector2(0, -12.0 - arc)
		var dir := p.vel.normalized()
		if p.kind == "javelin":
			c.draw_line(p.pos - dir * 6.0, p.pos + dir * 6.0, Color(0, 0, 0, 0.28), 1.4)
			c.draw_line(pp - dir * 10.0, pp + dir * 5.0, Color(0.50, 0.34, 0.20, 0.96), 2.0)
			c.draw_line(pp + dir * 4.0, pp + dir * 11.5, Color(0.92, 0.94, 0.98, 1.0), 2.3)
		else:
			c.draw_line(pp - dir * 7.5, pp, Color(0.84, 0.82, 0.76, 0.58), 1.2)
			c.draw_circle(pp, 2.0, Color(0.92, 0.90, 0.84, 0.95))

	# 3. Visceral Combat VFX (Falcata arcs, Spear thrusts, Perfect Parry, Sparks, Blood, Dust, Water Splash, Avalanche)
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
			var amb := bool(e.get("ambush", false))
			var r := (26.0 if heavy else 20.0) * sc
			var sweep := 1.34 if heavy else 1.04
			var col := Color(0.94, 0.26, 0.20, a * 0.96) if amb else (Color(0.98, 0.86, 0.52, a * 0.94) if heavy else Color(0.92, 0.93, 0.90, a * 0.88))
			var center := pos - dir * (r * 0.40) + Vector2(0, -13.0)
			c.draw_arc(center, r, ang - sweep * 0.6, ang + sweep * 0.6, 14, col, (4.0 if heavy else 2.6) * (0.4 + 0.6 * a))
			c.draw_arc(center, r * 0.82, ang - sweep * 0.45, ang + sweep * 0.45, 10, Color(1, 1, 1, a * 0.72), 1.3)
		elif kind in ["slash", "flank_crit"]:
			var crit := (kind == "flank_crit")
			var r := (13.0 if crit else 10.0) * sc
			var col := Color(0.92, 0.34, 0.24, a * 0.82) if crit else Color(0.88, 0.90, 0.88, a * 0.56)
			var center := pos - dir * (r * 0.35) + Vector2(0, -12.0)
			c.draw_arc(center, r, ang - 0.52, ang + 0.52, 8, col, (2.2 if crit else 1.5) * a + 0.5)
			for k in (4 if crit else 2):
				var sa := ang + (float(k) - (1.5 if crit else 0.5)) * 0.42
				var sd := Vector2(cos(sa), sin(sa))
				c.draw_line(pos + Vector2(0, -12) + sd * (u * 4.0), pos + Vector2(0, -12) + sd * (5.0 + u * 11.5), Color(0.76, 0.10, 0.08, a * 0.82), 1.5)
		elif kind in ["hero_spear", "thrust"]:
			var len_s := (40.0 if kind == "hero_spear" else 24.0) * sc
			var p0 := pos - dir * (len_s * 0.45) + Vector2(0, -13.0)
			var p1 := pos + dir * (len_s * 0.55) + Vector2(0, -13.0)
			c.draw_line(p0, p1, Color(0.95, 0.97, 1.0, a * 0.96), 3.2 * a + 0.8)
			c.draw_line(p0 + dir * 7.0, p1 + dir * 6.0, Color(0.94, 0.86, 0.62, a * 0.72), 1.5)
		elif kind == "parry":
			var r := lerpf(10.0, 42.0 * sc, u)
			var center := pos + Vector2(0, -12.0)
			c.draw_arc(center, r, 0.0, TAU, 24, Color(0.98, 0.92, 0.62, a * 0.96), 3.6 * a + 0.7)
			c.draw_arc(center, r * 0.72, 0.0, TAU, 18, Color(1.0, 1.0, 1.0, a * 0.75), 1.6)
			for k in 8:
				var sa := float(k) * TAU / 8.0 + 0.25
				var sd := Vector2(cos(sa), sin(sa))
				c.draw_line(center + sd * (r * 0.52), center + sd * (r * 1.18), Color(1.0, 0.98, 0.84, a), 1.8)
		elif kind == "shield_block":
			var center := pos + Vector2(0, -12.0)
			for k in 5:
				var sa := ang + PI + (float(k) - 2.0) * 0.42
				var sd := Vector2(cos(sa), sin(sa))
				c.draw_line(center + sd * (u * 5.0), center + sd * (5.0 + u * 16.0), Color(0.96, 0.88, 0.62, a), 1.8)
		elif kind == "kill":
			var center := pos + Vector2(0, -10.0)
			for k in 8:
				var sa := ang + (float(k) - 3.5) * 0.38
				var sd := Vector2(cos(sa), sin(sa))
				c.draw_line(center + sd * (u * 4.0), center + sd * (6.0 + u * 19.0 * sc), Color(0.68, 0.08, 0.07, a * 0.94), 2.1)
		elif kind == "dust":
			var center := pos + dir * (u * 12.0) + Vector2(0, 2.0)
			c.draw_circle(center, (3.8 + u * 6.8) * sc, Color(0.62, 0.58, 0.50, a * 0.34))
		elif kind == "splash":
			var center := pos + Vector2(0, 1.0)
			for k in 3:
				var sa := -PI * 0.5 + (float(k) - 1.0) * 0.75
				var sd := Vector2(cos(sa), sin(sa))
				c.draw_circle(center + sd * (3.0 + u * 10.0), 1.8 * a + 0.6, Color(0.76, 0.86, 0.92, a * 0.72))
		elif kind in ["rally_wave", "order_complete", "morale_break"]:
			var r := lerpf(12.0, 58.0 * sc, u)
			var col := Color(0.84, 0.22, 0.18, a * 0.86) if kind == "morale_break" else Color(0.92, 0.76, 0.42, a * 0.84)
			_draw_ring(c, pos, r, r * 0.54, col, 2.2)
		elif kind in ["trap_trigger", "rock_avalanche"]:
			var r := lerpf(14.0, 74.0, u)
			var col := Color(0.72, 0.70, 0.66, a * 0.88) if kind == "rock_avalanche" else Color(0.78, 0.62, 0.42, a * 0.86)
			_draw_ring(c, pos, r, r * 0.55, col, 2.8)
			for k in 7:
				var sa := float(k) * TAU / 7.0 + u * 2.2
				var sd := Vector2(cos(sa), sin(sa))
				c.draw_circle(pos + sd * (r * 0.62), 6.5 * a + 2.2, Color(0.56, 0.52, 0.46, a * 0.48))

	# 4. Ultra-minimal diegetic [E] + crisp icon ONLY when Viriato stands beside an interactable (ZERO prose sentences!)
	if show_interact_prompt and sim.control_mode == HybridSim.ControlMode.MODE_B_HYBRID and sim.hero != null and sim.hero.alive:
		var inter := sim.nearest_interactable_for_hero()
		if not inter.is_empty():
			var p: Vector2 = inter["pos"] + Vector2(0, -34.0)
			var rect := Rect2(p.x - 19.0, p.y - 10.0, 38.0, 18.0)
			c.draw_rect(rect, Color(0.06, 0.06, 0.07, 0.88))
			c.draw_rect(rect, Color(0.76, 0.68, 0.52, 0.86), false, 1.0)
			c.draw_string(_font, Vector2(rect.position.x + 5.0, rect.position.y + 13.0), "E", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.92, 0.88, 0.78))
			_draw_interact_glyph(c, str(inter["kind"]), Vector2(rect.position.x + 25.0, rect.position.y + 9.0))

	# 5. Box-selection rectangle
	if _box_active and _box_rect.size.length_squared() > 16.0:
		c.draw_rect(_box_rect, Color(0.80, 0.76, 0.64, 0.12))
		c.draw_rect(_box_rect, Color(0.84, 0.78, 0.64, 0.82), false, 1.2)

func _draw_interact_glyph(c: Node2D, kind: String, p: Vector2) -> void:
	var col := Color(0.90, 0.84, 0.70, 0.95)
	if kind == "log_trap":
		c.draw_line(p + Vector2(-5, -3), p + Vector2(5, 3), col, 1.8)
		c.draw_line(p + Vector2(-5, 3), p + Vector2(5, -3), col, 1.8)
	elif kind == "rock_trap":
		c.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -5), p + Vector2(5, 3), p + Vector2(-5, 3)]), col)
	elif kind == "javelins":
		c.draw_line(p + Vector2(-5, 4), p + Vector2(5, -4), col, 1.6)
		c.draw_circle(p + Vector2(5, -4), 1.6, col)
	elif kind == "brazier":
		c.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -5), p + Vector2(4, 3), p + Vector2(0, 1), p + Vector2(-4, 3)]), Color(0.96, 0.58, 0.22))
	elif kind == "withdrawal":
		c.draw_polyline(PackedVector2Array([p + Vector2(3, -4), p + Vector2(-3, 0), p + Vector2(3, 4)]), Color(0.76, 0.84, 0.88), 1.7)
	else: # cart
		c.draw_rect(Rect2(p + Vector2(-5, -4), Vector2(10, 7)), col, false, 1.4)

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
