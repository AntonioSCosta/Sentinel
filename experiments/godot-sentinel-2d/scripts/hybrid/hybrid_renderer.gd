class_name HybridRenderer
extends Node2D
## SENTINEL Hybrid Combat V2 Renderer — Clean, Raw, Natural.
## Warriors fight directly on Astra's O Vau terrain without token rings, dark discs, or permanent halos.
##   - Zero circular shadow sprites, zero permanent rings/arcs under soldiers, hero, cart, or props.
##   - Preserves Astra's natural environmental shadows (trees, cliffs, huts inside MapRenderer2D).
##   - Discreet selection foot-ticks shown ONLY in Mode A / Tactical Pause (or briefly on squad select in Mode B).
##   - Order confirmations are brief, thin, understated ground marks that fade cleanly.

const HORSE_TINT := Color(0.80, 0.90, 0.74)     # R10-A, temporary: tells a Lusitanian horseman from the Roman whose sheet he borrows
const Motion = preload("res://scripts/hybrid/warrior_motion.gd")
const WILD_TINT := Color(0.86, 0.70, 0.52)
const TrapVisual = preload("res://scripts/hybrid/trap_visual.gd")
const LIGHT_TEX := preload("res://assets/vau/light.png")
const DAMAGE_SHADER := preload("res://scripts/hybrid/damage_flash.gdshader")
const FIGURE_SCALE := 0.85      ## R5C: men stand 23 px apart in a press and their figures were 30 wide: sixty of them were one heap

var _calm := _own_material()      # shared by everybody who is not being struck

static func _own_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = DAMAGE_SHADER
	m.set_shader_parameter("flash_modifier", 0.0)
	return m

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
var _order_fx: Array[Dictionary] = []
var _preview: Array[Dictionary] = []
var trap_preview: Dictionary = {}
var _zone: Array = []            ## R5E: where the bands may stand, and where the works may
var show_trap_markers := false
var _box_rect := Rect2()
var _box_active := false
var show_interact_prompt := false
var is_paused_view := false
var between := 0.0               ## s: how far the clock on the wall is past the last step of the simulation
var _font: Font = ThemeDB.fallback_font
var _t := 0.0
var _view := Rect2()
var _particles: HybridCombatParticles
var _dash: Texture2D
var _capture_border: Line2D
var _capture_progress: Line2D
var _preview_lines: Array[Line2D] = []

func setup(p_sim: HybridSim, p_map_renderer: MapRenderer2D) -> void:
	sim = p_sim
	map_renderer = p_map_renderer
	_depth = map_renderer.depth
	_depth.y_sort_enabled = true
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
	_particles = HybridCombatParticles.new()
	_particles.name = "CombatParticlePool"
	add_child(_particles)
	_build_ground_lines()
	rebuild_world_nodes()

func rebuild_world_nodes() -> void:
	_clear_depth_nodes()
	if sim == null or _depth == null: return

	# 1. Interactive guerrilla props (pure Astra O Vau sprites — zero artificial shadow discs!)
	for o in sim.objects:
		if o.kind == "stakes":
			if o.used: continue
			var axis: Vector2 = o.effect.get("axis", Vector2.DOWN)
			var posts: Array[Node2D] = []
			for i in range(-4, 5):
				var post := _Layer.new()
				post.position = o.pos + axis * i * (HybridSim.STAKE_HALF_LENGTH / 4.0)
				post.cb = _draw_stake
				_depth.add_child(post)
				posts.append(post)
			_obj_nodes[o.id] = {"root": posts[4], "kind": o.kind, "posts": posts}
			continue
		if o.kind == "fire_roll":
			var visual := TrapVisual.new()
			visual.setup(o)
			_depth.add_child(visual)
			visual.sync(sim, VauArt.SKY_TINT[map_renderer.sky])
			_obj_nodes[o.id] = {"root": visual, "kind": o.kind}
			continue
		var root := Node2D.new()
		root.position = o.pos
		var entry := {"root": root, "sprites": [], "glow": null, "kind": o.kind}
		if o.kind == "javelins":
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
			gl.scale = Vector2(1.55, 1.55)
			gl.modulate = Color(1.0, 0.56, 0.20, 0.58)
			gl.visible = o.used
			root.add_child(gl)
			entry["glow"] = gl
		elif o.kind == "withdrawal":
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

	# 2. Ox-drawn Roman Supply Cart (no giant shadow blob!)
	if sim.cart != null:
		_cart_root = Node2D.new()
		_cart_root.position = sim.cart.pos
		_cart_sp = VauArt.make_person("carroca", 0, 32)
		_cart_sp.position = Vector2(-10, 0)
		_cart_root.add_child(_cart_sp)
		_ox_sp = VauArt.make_person("boi", 0, 32)
		_ox_sp.position = Vector2(18, 1)
		_cart_root.add_child(_ox_sp)
		_depth.add_child(_cart_root)

	# 3. All 33 fighters directly on natural terrain (ZERO circular shadow discs or dark halos!)
	for f in sim.fighters:
		var root := Node2D.new()
		root.position = f.pos
		root.scale = Vector2.ONE * FIGURE_SCALE
		var visual_role := "centuriao" if f.is_officer else f.role
		var look := 0 if f.is_hero else VauArt.look_of(f.id)
		var sp := VauArt.make_person(visual_role, look, 32)
		var base_sc := 1.08 if f.is_hero else (1.05 if f.is_officer else 1.0)
		sp.scale = Vector2(base_sc, base_sc)
		root.add_child(sp)
		_depth.add_child(root)
		sp.material = _own_material() if f.is_hero else _calm     # everybody else shares one, and so they are drawn together
		_nodes[f.id] = {"root": root, "sp": sp, "base_sc": base_sc,
			"role": "viriato" if f.is_hero else visual_role, "look": look, "ammo": f.ammo, "throwing": false, "settled": Color.TRANSPARENT}

## R10-A: his horse is gone, or he has fallen from it: from here on he is drawn as a man on foot.
func _set_afoot(d: Dictionary, f: HybridSim.Fighter) -> void:
	var kind := str(HybridSim.drill_of(f.role).horse.afoot)
	var sp := VauArt.make_person(kind, d.look, 32)
	sp.flip_h = d.sp.flip_h
	d.root.add_child(sp)
	d.sp.queue_free()
	d.sp = sp
	d.role = kind
	d["afoot"] = true

func _clear_depth_nodes() -> void:
	for k in _nodes:
		var r: Node2D = _nodes[k]["root"]
		if is_instance_valid(r): r.queue_free()
	_nodes.clear()
	for k in _obj_nodes:
		var entry: Dictionary = _obj_nodes[k]
		for r in entry.get("posts", [entry["root"]]):
			if is_instance_valid(r): r.queue_free()
	_obj_nodes.clear()
	if is_instance_valid(_cart_root):
		_cart_root.queue_free()
	_cart_root = null
	_cart_sp = null
	_ox_sp = null
	_fx.clear()
	_order_fx.clear()
	if is_instance_valid(_particles): _particles.clear()

func _build_ground_lines() -> void:
	var image := Image.create(12, 2, false, Image.FORMAT_RGBA8)
	image.fill(Color(1,1,1,0))
	image.fill_rect(Rect2i(0, 0, 7, 2), Color.WHITE)
	_dash = ImageTexture.create_from_image(image)
	_capture_border = _ground_line("CapturePerimeter", true, 1.8)
	_capture_progress = _ground_line("CaptureProgress", false, 2.8)
	_capture_border.visible = false
	_capture_progress.visible = false

func _ground_line(label: String, dashed: bool, width: float) -> Line2D:
	var line := Line2D.new()
	line.name = label
	line.width = width
	line.antialiased = true
	line.default_color = Color(0.95,0.83,0.49,0.85)
	if dashed:
		line.texture = _dash
		line.texture_mode = Line2D.LINE_TEXTURE_TILE
		line.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_under.add_child(line)
	return line

func _sync_capture_lines() -> void:
	var visible_zone := sim.mission_kind in ["hold_zone", "camp_assault"]
	_capture_border.visible = visible_zone
	_capture_progress.visible = visible_zone
	if not visible_zone: return
	var contested := sim.mission_rom_in_zone > 0
	var secured := sim.mission_hold_progress >= sim.mission_hold_s
	var color := Color(0.90,0.47,0.29,0.9) if contested else (Color(0.49,0.78,0.43,0.9) if secured else Color(0.91,0.80,0.52,0.84))
	_capture_border.default_color = color
	_capture_progress.default_color = color
	if _capture_border.points.is_empty():
		var perimeter := PackedVector2Array()
		for i in 65:
			perimeter.append(sim.mission_zone + Vector2.from_angle(i * TAU / 64.0) * sim.mission_radius)
		_capture_border.points = perimeter
	var progress := clampf(sim.mission_hold_progress / maxf(sim.mission_hold_s, 0.1),0.0,1.0)
	var pts := PackedVector2Array()
	if progress > 0.0:
		for i in 33:
			pts.append(sim.mission_zone + Vector2.from_angle(-PI*0.5 + float(i) / 32.0 * TAU * progress) * sim.mission_radius)
	_capture_progress.points = pts

func set_preview(p: Array[Dictionary]) -> void:
	_preview = p
	if not is_instance_valid(_under): return
	while _preview_lines.size() < p.size():
		_preview_lines.append(_ground_line("OrderRoute", true, 1.7))
	for i in _preview_lines.size():
		var line := _preview_lines[i]
		line.visible = i < p.size() and bool(p[i].valid)
		if not line.visible: continue
		var points := PackedVector2Array([p[i].origin])
		points.append_array(p[i].path)
		line.points = points
		line.default_color = Color(0.93,0.82,0.52,0.76)

func set_box(active: bool, rect: Rect2) -> void:
	_box_active = active
	_box_rect = rect

## Brief, discreet, visually elegant order confirmation (fades out in 0.48-0.60s).
func add_order_event(ev: Dictionary) -> void:
	var e := ev.duplicate(true)
	var kind := str(e.get("kind", "move"))
	e["t"] = 0.0
	e["dur"] = 0.62 if kind == "form" else 0.50
	_order_fx.append(e)

func add_order_pulse(pos: Vector2, kind: String) -> void:
	add_order_event({"kind": kind, "pos": pos, "heading": 0.0, "origins": []})

func add_fx(ev: Dictionary) -> void:
	var kind := str(ev.get("kind", "slash"))
	var pos: Vector2 = ev.get("pos", Vector2.ZERO)
	var dir: Vector2 = ev.get("dir", Vector2.RIGHT)
	if kind == "damage":
		var fid := int(ev.get("id", -1))
		if _nodes.has(fid):
			var d: Dictionary = _nodes[fid]
			var sprite: Sprite2D = d.sp
			if not _in_view(pos): return
			# R10-A: a man has a material of his own while he is being struck (and Viriato always).
			if not d.has("flash"): d["flash"] = sprite.material if sprite.material != _calm else _own_material()
			var material: ShaderMaterial = d.flash
			sprite.material = material
			if d.has("flash_tween") and d.flash_tween.is_valid():
				d.flash_tween.kill()
			material.set_shader_parameter("flash_modifier", 1.0)
			var tween := sprite.create_tween()
			tween.tween_property(material, "shader_parameter/flash_modifier", 0.0, 0.10)
			if fid != sim.hero.id: tween.tween_callback(func(): sprite.material = _calm)
			d["flash_tween"] = tween
		_particles.burst("impact", pos + Vector2(0,-12), dir)
		return
	if kind == "dust":
		_particles.burst("dust", pos + Vector2(0,2), dir)
		return
	if kind == "shield_block" or kind == "parry":
		_particles.burst("spark", pos + Vector2(0,-12), -dir)
		if kind == "shield_block": return
	if kind in ["kill","charge"]:
		# Actual damage has already emitted the impact. Charge uses the dust pool.
		if kind == "charge": _particles.burst("dust", pos, -dir)
		return
	# Ignore permanent ground blobs / giant radial rings — let animation, dust & sparks carry impacts!
	if kind in ["shield_drop", "bleed_drop", "morale_break", "rally_wave", "order_complete"]:
		return
	if not _in_view(pos): return
	var dur := 0.24
	if kind in ["hero_slash", "hero_heavy", "hero_spear"]: dur = 0.22
	elif kind == "parry": dur = 0.34
	elif kind in ["trap_trigger", "rock_avalanche"]: dur = 0.45
	elif kind == "horn_inspired": dur = 0.72
	elif kind == "kill": dur = 0.36
	elif kind in ["dust", "splash"]: dur = 0.30
	var e := ev.duplicate()
	e["t"] = 0.0
	e["dur"] = dur
	_fx.append(e)

## The part of the field on the screen, with room for a figure round it: nobody outside it costs anything to draw.
func _in_view(p: Vector2) -> bool:
	return _view.size == Vector2.ZERO or _view.has_point(p)

## Where a man is now, which is not where his last step left him: frames fall between steps, and in a crowd he waits for his turn.
## He goes on as he was going. Viriato in the player's hand never waits for a turn, and is drawn between his last two places, so
## that he neither runs past a stop nor swims into a rock.
func drawn_at(f: HybridSim.Fighter) -> Vector2:
	if not f.alive: return f.pos
	if f.is_hero and sim.control_mode == HybridSim.ControlMode.MODE_B_HYBRID: return sim.hero_from.lerp(f.pos, between / HybridSim.FIXED_DT)
	return f.pos + f.vel * (posmod(sim.tick_count - f.idx, sim.turns) * HybridSim.FIXED_DT + between)

func step_visuals(dt: float) -> void:
	_t += dt
	if sim == null: return
	_view = (get_viewport().get_canvas_transform().affine_inverse() * get_viewport_rect()).grow(70.0)
	_sync_capture_lines()
	var sky_tint: Color = VauArt.SKY_TINT[map_renderer.sky] if map_renderer != null else Color.WHITE

	# 1. Sync animated trap visuals and interactive props.
	for o in sim.objects:
		if not _obj_nodes.has(o.id): continue
		var entry: Dictionary = _obj_nodes[o.id]
		if o.kind == "fire_roll":
			entry["root"].sync(sim, sky_tint)
		elif o.kind == "stakes":
			for post in entry.posts: post.visible = not o.used
		elif o.kind == "javelins":
			entry["root"].visible = not o.used
		elif o.kind == "brazier":
			var sprs: Array = entry["sprites"]
			if sprs.size() >= 2:
				var fire: Sprite2D = sprs[1]
				fire.visible = o.used
				if o.used:
					fire.scale = Vector2(1.0 + sin(_t * 14.0) * 0.08, 1.0 + cos(_t * 17.0) * 0.10)
			var gl: Sprite2D = entry["glow"]
			if gl != null:
				gl.visible = o.used
				if o.used:
					gl.modulate.a = 0.50 + sin(_t * 11.0) * 0.10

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

	# 3. Sync all 33 fighters using authored frames where available
	for f in sim.fighters:
		if not _nodes.has(f.id): continue
		var d: Dictionary = _nodes[f.id]
		var root: Node2D = d["root"]
		var sp: Sprite2D = d["sp"]
		var bsc: float = float(d["base_sc"])

		if f.extracted or (f.side == "rom" and f.alive and not f.lus_seen) or not _view.has_point(f.pos):
			if root.visible: root.visible = false   # a raid, or a camp nobody scouted: only Romans a Lusitanian can actually see are drawn
			continue
		if not root.visible: root.visible = true
		if not f.alive:
			if d.settled == sky_tint: continue     # he lies where he fell
			if f.death_t <= 0.0: d.settled = sky_tint
		root.position = drawn_at(f)
		var action_offset := f.lunge_off + f.knock_off
		# Free movement uses real travel direction. Aim remains independent for
		# Viriato's attacks, throws, shields and dodges.
		var face_left := f.facing_left
		if f.alive and absf(f.vel.x) > 4.0 and not f.blocking and f.windup_t <= 0.0 and f.throw_windup_t <= 0.0 and f.strike_anim_t <= 0.0 and f.dodge_t <= 0.0:
			face_left = f.vel.x < 0.0
		sp.flip_h = face_left
		if f.role in HybridSim.HORSE and not d.has("afoot") and (not f.mounted or not f.alive): _set_afoot(d, f)
		if d.has("afoot"): sp = d.sp
		if f.role in HybridSim.HORSE and not d.has("afoot"):
			# Authored joint poses, driven by distance travelled (not a sliding sprite).
			var frame := VauArt.FRAME_IDLE
			var throw: int = 3 if sp.hframes >= 14 else 0      # a sheet with two more frames has its own throw
			if f.strike_anim_t > 0.0: frame = VauArt.FRAME_STRIKE + (throw if d.throwing else 0)
			elif f.windup_t > 0.0: frame = VauArt.FRAME_WIND
			elif f.throw_windup_t > 0.0: frame = VauArt.FRAME_WIND + throw
			elif f.vel.length_squared() > 24.0: frame = int(f.anim_t) % 8
			if f.throw_windup_t > 0.0: d.throwing = true
			elif f.strike_anim_t <= 0.0: d.throwing = false
			VauArt.set_frame(sp, frame)
			sp.rotation = 0.0
			sp.position = action_offset
			sp.scale = Vector2.ONE
			sp.modulate = sky_tint * (HORSE_TINT if VauArt.borrowed(f.role) else Color.WHITE)
			continue
		if Motion.SHEETS.has(d.role):
			Motion.sync(d, f, sim.sim_time, sky_tint * WILD_TINT if sim.wild and f.side == "rom" else sky_tint)     # R6A: the same clothes as ours, older and browner
			sp.position = action_offset
			continue
		var face_sgn := -1.0 if face_left else 1.0

		# Physical Death Collapse (0.30s tumble before settling cleanly on the ground)
		if not f.alive:
			if f.death_t > 0.0:
				var u := 1.0 - clampf(f.death_t / 0.30, 0.0, 1.0)
				VauArt.set_frame(sp, VauArt.FRAME_FALLEN if u > 0.52 else VauArt.FRAME_WIND)
				var fall_sgn := -1.0 if f.death_dir.x < 0.0 else 1.0
				sp.rotation = fall_sgn * (0.62 * (1.0 - u) if u <= 0.52 else 0.0)
				sp.position = action_offset + Vector2(0.0, -sin(u * PI) * 4.5)
				sp.scale = Vector2(bsc * (1.0 + u * 0.06), bsc * (1.0 - u * 0.12))
				sp.skew = fall_sgn * 0.22 * (1.0 - u)
				sp.modulate = Color(1.12, 0.58, 0.52, 0.95).lerp(sky_tint * Color(0.80, 0.76, 0.74, 0.88), u)
			else:
				VauArt.set_frame(sp, VauArt.FRAME_FALLEN)
				sp.rotation = 0.0
				sp.skew = 0.0
				sp.position = action_offset
				sp.scale = Vector2(bsc, bsc)
				sp.modulate = sky_tint * Color(0.80, 0.76, 0.74, 0.86)
			root.z_index = -1
			continue

		root.z_index = 0
		sp.rotation = 0.0

		var moving := f.vel.length_squared() > 24.0
		if f.strike_anim_t > 0.0:
			VauArt.set_frame(sp, VauArt.FRAME_STRIKE)
		elif f.windup_t > 0.0 or f.throw_windup_t > 0.0:
			VauArt.set_frame(sp, VauArt.FRAME_WIND)
		elif moving:
			VauArt.set_frame(sp, int(f.anim_t) % 8)
		else:
			VauArt.set_frame(sp, VauArt.FRAME_IDLE)

		var sx := bsc
		var sy := bsc
		var sk := 0.0
		var ox := 0.0
		var oy := 0.0

		if f.panicking:
			sk = face_sgn * 0.22
			sy *= 0.93
			oy = -absf(sin(f.anim_t * 1.9)) * 2.5
			ox = sin(_t * 36.0 + float(f.id)) * 0.85
		elif f.retreating and moving:
			sk = face_sgn * 0.12
			sy *= 0.95
			oy = -absf(sin(f.anim_t * 1.4)) * 1.4
		elif f.strike_anim_t > 0.0:
			var su := clampf(f.strike_anim_t / 0.24, 0.0, 1.0)
			var is_sp := (f.weapon == HybridSim.WeaponKind.SPEAR)
			sk = face_sgn * (0.19 if is_sp else 0.23) * su
			sx *= 1.0 + (0.13 if is_sp else 0.07) * su
			sy *= 1.0 - 0.06 * su
		elif f.throw_windup_t > 0.0:
			# Earlier javelin / sling throw anticipation coil (Astra Visual V0.5 frames 0..3!)
			var tu := 1.0 - clampf(f.throw_windup_t / maxf(f.throw_windup_max, 0.05), 0.0, 1.0)
			sk = -face_sgn * (0.20 * tu)
			sx *= 1.0 + 0.04 * tu
			sy *= 1.0 - 0.06 * tu
			oy = -1.2 * tu
		elif f.windup_t > 0.0:
			var wu := 1.0 - clampf(f.windup_t / maxf(f.windup_max, 0.05), 0.0, 1.0)
			sk = -face_sgn * (0.17 * wu)
			sx *= 1.0 + 0.05 * wu
			sy *= 1.0 - 0.07 * wu
		elif f.blocking or f.block_recoil_t > 0.0:
			var br := clampf(f.block_recoil_t / 0.20, 0.0, 1.0)
			sk = face_sgn * (0.08 - 0.22 * br)
			sx *= 1.05
			sy *= 0.92
		elif f.hit_recoil_t > 0.0:
			var hu := clampf(f.hit_recoil_t / 0.20, 0.0, 1.0)
			var hsgn := 1.0 if f.hit_dir.x >= 0.0 else -1.0
			sk = hsgn * 0.26 * hu
			sy *= 1.0 - 0.08 * hu
			sx *= 1.0 + 0.06 * hu
		elif f.stagger_t > 0.0:
			ox = sin(_t * 44.0 + float(f.id)) * 1.6
			sk = sin(_t * 22.0 + float(f.id)) * 0.13
			sy *= 0.94
		elif f.in_combat:
			var breath_hz := 3.6 if f.fatigue_tier == 2 else (4.5 if f.fatigue_tier == 1 else 5.4)
			var breath := sin(_t * breath_hz + float(f.id) * 1.3)
			sk = face_sgn * ((0.085 if f.fatigue_tier == 2 else 0.065) + 0.018 * breath)
			sy *= (0.94 if f.fatigue_tier == 2 else 0.965) + 0.020 * breath
			sx *= 1.018 - 0.010 * breath
			if f.wavering:
				ox = sin(_t * 30.0 + float(f.id)) * 0.8
				sk -= face_sgn * 0.055
		elif f.wounded or f.fatigue_tier == 2:
			sy *= 0.945
			sk = face_sgn * 0.06

		if f.parry_flash_t > 0.0:
			var pu := clampf(f.parry_flash_t / 0.28, 0.0, 1.0)
			sy *= 1.0 + 0.07 * pu
			sk = -face_sgn * 0.09 * pu

		sp.scale = Vector2(sx, sy)
		sp.skew = sk
		sp.position = action_offset + Vector2(ox, oy)

		var tint := sky_tint
		if f.parry_flash_t > 0.0:
			tint = Color(1.25, 1.20, 1.02, 1.0)
		elif f.concealed:
			tint = sky_tint * Color(0.68, 0.72, 0.74, 0.84)
		elif f.group != null and f.group.stealth:
			tint = sky_tint * Color(0.76, 0.80, 0.84, 0.90)
		elif f.stagger_t > 0.0:
			tint = sky_tint * Color(1.10, 1.02, 0.80, 1.0)
		if f.dodge_t > 0.0:
			tint.a = 0.64
		sp.modulate = tint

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

# ─────────────────────────── Ground Under-Layer (Discreet Selection Ticks Only When Needed) ───────────────────────────

## R5E: the ground the company may form up on, light, with a line round it, and the rest of the field darker. With a work in
## hand, the ground where works may stand.
func set_zone(dep: Deployment) -> void:
	_zone.clear()
	if dep == null: return
	var w := sim.map.width_tiles
	var h := sim.map.height_tiles
	for layer in 2:
		var image := Image.create(w, h, false, Image.FORMAT_RGBA8)
		var lines := PackedVector2Array()
		for y in h:
			for x in w:
				var open := _open(dep, layer, x, y)
				if not open: image.set_pixel(x, y, Color(0.03, 0.04, 0.05, 0.42))
				if x + 1 < w and open != _open(dep, layer, x + 1, y): lines.append_array([Vector2(x + 1, y) * 16.0, Vector2(x + 1, y + 1) * 16.0])
				if y + 1 < h and open != _open(dep, layer, x, y + 1): lines.append_array([Vector2(x, y + 1) * 16.0, Vector2(x + 1, y + 1) * 16.0])
		_zone.append({"shade": ImageTexture.create_from_image(image), "lines": lines, "size": Vector2(w, h) * 16.0})

func _open(dep: Deployment, layer: int, x: int, y: int) -> bool:
	var g := dep.ground[y * sim.map.width_tiles + x]
	return g == Deployment.MEN or layer == 1 and g == Deployment.WORKS

func _draw_zone(c: Node2D) -> void:
	var z: Dictionary = _zone[0 if trap_preview.is_empty() else 1]
	c.draw_texture_rect(z.shade, Rect2(Vector2.ZERO, z.size), false)
	if z.lines.is_empty(): return
	c.draw_multiline(z.lines, Color(0.04, 0.04, 0.05, 0.55), 3.4)
	c.draw_multiline(z.lines, Color(0.93, 0.82, 0.52, 0.90), 1.5)

func _draw_under(c: Node2D) -> void:
	if sim == null: return
	if sim.deployment != null and not _zone.is_empty(): _draw_zone(c)

	if sim.mission_kind in ["hold_zone", "camp_assault"]:
		var col := Color(0.91, 0.57, 0.35, 0.06) if sim.mission_rom_in_zone > 0 else Color(0.76, 0.83, 0.48, 0.035)
		c.draw_circle(sim.mission_zone, sim.mission_radius, col)
	if sim.mission_kind == "raid_extract" and sim.cart != null:
		var mark_pos := sim.withdrawal_pos if sim.cart.captured else sim.cart.pos
		var text_label := "WITHDRAW" if sim.cart.captured else "SEIZE SUPPLIES"
		var col := Color(0.93, 0.77, 0.45, 0.85)
		c.draw_arc(mark_pos, 16.0, 0.0, TAU, 32, col, 1.5)
		var said := tr(text_label)
		if sim.cart_by_hand() and sim.cart.unload_t > 0.0:
			var part: float = sim.cart.unload_t / HybridSim.CART_UNLOAD_S
			said = tr("UNLOADING %d%%") % int(part * 100.0)
			c.draw_arc(mark_pos, 16.0, -PI * 0.5, -PI * 0.5 + TAU * part, 32, col, 4.0)
		c.draw_string(_font, mark_pos + Vector2(-25, 28), said, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col)

	# Subtle singed ground follows the path, with no dotted circles. Once the
	# ball stops, at most two neighbouring vegetation tiles burn in place.
	for o in sim.objects:
		if o.kind == "fire_roll" and o.used:
			var end := sim.fire_roll_pos(o)
			var lateral := (end - o.pos).normalized().orthogonal()
			if o.pos.distance_to(end) > 2.0:
				c.draw_line(o.pos, end, Color(0.18, 0.14, 0.09, 0.18), 6.0)
				c.draw_line(o.pos + lateral * 2.0, end + lateral * 2.0, Color(0.13, 0.10, 0.07, 0.16), 2.0)
			var tiles := sim.fire_roll_burn_tiles(o)
			var burn_age := HybridSim.FIRE_ROLL_BURN_S - o.active_t
			for i in tiles.size():
				var ignition := 0.35 + i * 0.55
				if burn_age < ignition: continue
				var tile := tiles[i]
				var p := sim.map.tile_to_world(tile.x, tile.y)
				var strength := minf(clampf((burn_age - ignition) / 0.3, 0.0, 1.0), clampf(o.active_t / 1.7, 0.0, 1.0))
				_draw_singed_tile(c, p, burn_age, strength, i)
	for h in sim.fallen_horses:
		if not _view.has_point(h.pos): continue
		c.draw_set_transform(h.pos, 0.0, Vector2(-1.0 if h.left else 1.0, 1.0))
		var dull: Color = VauArt.SKY_TINT[map_renderer.sky] * Color(0.80, 0.77, 0.74)
		if VauArt.borrowed("horse_fallen"): c.draw_texture_rect_region(VauArt.tex("equites"), Rect2(-20.0, -19.0, 56.0, 28.0), Rect2(11 * 72 + 16, 28, 56, 28), dull * (HORSE_TINT if h.side == "lus" else Color.WHITE))
		else: c.draw_texture_rect_region(VauArt.tex("horse_fallen"), Rect2(Vector2(-36, -53) * FIGURE_SCALE, Vector2(72, 56) * FIGURE_SCALE), Rect2(0, 56 if h.side == "lus" else 0, 72, 56), dull)
		c.draw_set_transform(Vector2.ZERO)
	# R5C: a thin bar under every man for as long as his band is chosen; a dark red one under every Roman, so that in the press
	# of a big fight friend and foe can still be told apart, brighter when a chosen band is after him.
	if sim.raid == null or is_paused_view:
		for f in sim.fighters:
			if f.side == "rom" and f.alive and not f.extracted and f.lus_seen and _view.has_point(f.pos): _foot_bar(c, drawn_at(f), Color(0.80, 0.22, 0.16, 0.50))
	var check_squads: Array[HybridSim.Squad] = []
	if (sim.control_mode == HybridSim.ControlMode.MODE_A_TACTICAL or sim.deployment != null) and sim.hero_squad != null:
		check_squads.append(sim.hero_squad)
	for sq in sim.lus_squads:
		check_squads.append(sq)

	for sq in check_squads:
		if sim.deployment != null and sq != sim.hero_squad and not sq.selected and sq.alive_count() > 0:     # R6A.1: which way every band faces
			_draw_front(c, sq.anchor + Vector2.from_angle(sq.heading) * 26.0, sq.heading, Color(0.96, 0.86, 0.60, 0.8))
		if not sq.selected or sq.alive_count() == 0: continue
		for m in sq.alive_members():
			var a := maxf(0.62, clampf(m.order_ack_t / 0.48, 0.0, 1.0))
			_foot_bar(c, drawn_at(m), Color(0.95, 0.86, 0.60, a) if m.is_hero else Color(0.80, 0.90, 0.66, a))
		if sq != sim.hero_squad: _draw_standing_order(c, sq, 0.62)

func _foot_bar(c: Node2D, at: Vector2, col: Color) -> void:
	var p := at + Vector2(0, 3)
	c.draw_line(p + Vector2(-6.5, 0.0), p + Vector2(6.5, 0.0), Color(0.04, 0.04, 0.05, col.a), 3.2)
	c.draw_line(p + Vector2(-5.5, 0.0), p + Vector2(5.5, 0.0), col, 1.9)

## R5C: what a chosen band is about, for as long as it is: where it is going, whom it is after, the front it holds.
func _draw_standing_order(c: Node2D, sq: HybridSim.Squad, a: float) -> void:
	var from := sq.centroid()
	if sq.order == "attack" and sq.target_squad != null and sq.target_squad.alive_count() > 0:
		var red := Color(0.95, 0.36, 0.28, a)
		for m in sq.target_squad.alive_members(): _foot_bar(c, drawn_at(m), red)
		var to := sq.target_squad.centroid()
		if from.distance_to(to) > 60.0: c.draw_dashed_line(from, to, Color(red, a * 0.8), 1.2, 6.0)
	elif sq.order in ["move", "defend"] and sq.path_i < sq.path.size():
		var col := Color(0.95, 0.90, 0.74, a)
		var at := from
		for i in range(sq.path_i, sq.path.size()):
			c.draw_dashed_line(at, sq.path[i], Color(col, a * 0.7), 1.2, 6.0)
			at = sq.path[i]
		_draw_front(c, sq.goal_anchor, sq.target_heading, col)
	elif sq.order == "defend":
		var front := Vector2.from_angle(sq.heading)
		_draw_front(c, sq.anchor + front * 26.0, sq.heading, Color(0.92, 0.80, 0.52, a))

func _draw_front(c: Node2D, at: Vector2, heading: float, col: Color) -> void:
	var fwd := Vector2.from_angle(heading)
	var side := fwd.orthogonal() * 16.0
	var bracket := PackedVector2Array([at - side - fwd * 5.0, at - side, at + side, at + side - fwd * 5.0])
	c.draw_polyline(bracket, Color(0.04, 0.04, 0.05, col.a * 0.7), 3.0)
	c.draw_polyline(bracket, col, 1.6)
	c.draw_line(at, at + fwd * 6.0, col, 1.6)

## The number of each band over its men, and for the chosen ones what they are doing. Always the same size on the screen.
func _draw_band_tags(c: Node2D) -> void:
	var zoom := maxf(0.5, get_viewport().get_canvas_transform().get_scale().x)
	for sq in sim.lus_squads:
		var men := sq.alive_members()
		if men.is_empty() or (sim.raid != null and not is_paused_view and not sq.selected): continue
		var top := INF
		for m in men: top = minf(top, m.pos.y)
		var text := str(sq.key)
		if sq.ally != "": text += "  " + tr("allies")
		elif sq.selected: text += "  " + tr(HybridHud.doing(sq))
		var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 10.0
		c.draw_set_transform(Vector2(sq.centroid().x, top - 44.0), 0.0, Vector2.ONE / zoom)
		var box := Rect2(-w * 0.5, -8.0, w, 16.0)
		c.draw_rect(box, Color(0.06, 0.07, 0.06, 0.80 if sq.selected else 0.55))
		c.draw_rect(box, Color(0.80, 0.90, 0.66, 0.85 if sq.selected else 0.30), false, 1.0)
		c.draw_string(_font, Vector2(-w * 0.5 + 5.0, 4.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ff9d8a") if sq.wavering else Color(0.94, 0.95, 0.86, 1.0 if sq.selected else 0.75))
	c.draw_set_transform(Vector2.ZERO)

func _tag(c: Node2D, at: Vector2, text: String, col: Color) -> void:
	var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 10.0
	c.draw_set_transform(at, 0.0, Vector2.ONE / maxf(0.5, get_viewport().get_canvas_transform().get_scale().x))
	c.draw_rect(Rect2(-w * 0.5, -8.0, w, 16.0), Color(0.06, 0.07, 0.06, 0.85))
	c.draw_string(_font, Vector2(-w * 0.5 + 5.0, 4.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
	c.draw_set_transform(Vector2.ZERO)

## Ground-hugging grass flames, never a campfire sprite or a second ball.
func _draw_singed_tile(c: Node2D, p: Vector2, age: float, strength: float, index: int) -> void:
	var outline := PackedVector2Array([p + Vector2(-7, -1), p + Vector2(-4, -5), p + Vector2(3, -4), p + Vector2(7, 0), p + Vector2(5, 5), p + Vector2(-3, 6), p + Vector2(-6, 3)])
	c.draw_colored_polygon(outline, Color(0.15, 0.12, 0.08, 0.40))
	if strength <= 0.0: return
	for j in 3:
		var base := p + Vector2((j - 1) * 4.0, sin(float(j * 3 + index)) * 2.0 + 1.0)
		var h := (3.2 + 2.2 * (0.5 + 0.5 * sin(age * 14.0 + j * 2.1 + index))) * strength
		var tip := base + Vector2(sin(age * 8.0 + j) * 1.5, -h)
		c.draw_colored_polygon(PackedVector2Array([base + Vector2(-1.6, 1), tip, base + Vector2(1.7, 1)]), Color(0.95, 0.36, 0.07, 0.86 * strength))
		c.draw_colored_polygon(PackedVector2Array([base + Vector2(-0.7, 1), base.lerp(tip, 0.58), base + Vector2(0.9, 1)]), Color(1.0, 0.75, 0.22, 0.9 * strength))

# ─────────────────────────── Over-Layer (Transient Orders, Active Strikes & Block Only) ───────────────────────────

func _draw_over(c: Node2D) -> void:
	if sim == null: return
	if sim.raid != null:
		_draw_raid(c)

	# Armed traps remain discoverable. Full routes are shown in preparation
	# and optionally in battle; otherwise only subdued trigger markers remain.
	for trap in sim.objects:
		if trap.used or trap.kind not in ["stakes", "fire_roll"]: continue
		var col := Color(0.96, 0.76, 0.45, 0.94)
		var planning := is_paused_view and sim.tick_count == 0
		if planning or show_trap_markers:
			_draw_trap_route(c, trap.pos, trap.impact_pos, trap.kind, col, "Ready" if bool(trap.effect.get("prepared", false)) else "Existing", trap.effect.get("axis", Vector2.DOWN))
		elif trap.kind == "fire_roll":
			var p := trap.pos + Vector2(0, -24)
			c.draw_circle(p, 7.0, Color(0.10, 0.09, 0.07, 0.86))
			_draw_interact_glyph(c, trap.kind, p)
	if not trap_preview.is_empty() and is_paused_view and sim.tick_count == 0:
		var target: Vector2 = trap_preview.target
		var trigger: Vector2 = trap_preview.trigger
		var axis := sim.stake_axis(target, float(trap_preview.get("angle", NAN)))
		if trigger != Vector2.INF:
			_draw_trap_route(c, trigger, target, str(trap_preview.kind), Color(0.62, 1.0, 0.62), "Click to place", axis)
		else:
			var red := Color(1.0, 0.36, 0.28)
			if trap_preview.kind == "stakes":
				_draw_trap_route(c, target, target, "stakes", red, str(trap_preview.get("problem", "")), axis)
			else:
				c.draw_arc(target, HybridSim.FIRE_ROLL_CONTACT_R, 0, TAU, 32, red, 1.8)
				_plate(c, target + Vector2(12, -24), str(trap_preview.get("problem", "")), red)
			c.draw_line(target - Vector2(7, 7), target + Vector2(7, 7), red, 2)
			c.draw_line(target + Vector2(-7, 7), target + Vector2(7, -7), red, 2)
	_draw_band_tags(c)
	# 1. Brief, discreet diegetic order confirmations (temporary, never permanent!)
	for o in _order_fx:
		_draw_order_confirmation(c, o)

	# 2. Live formation preview ONLY while actively Right-Dragging in Mode A / Tactical Pause
	for pr in _preview:
		var valid: bool = pr["valid"]
		var col := Color(0.90, 0.84, 0.64, 0.82) if valid else Color(0.88, 0.28, 0.24, 0.82)
		var slots: PackedVector2Array = pr["slots"]
		var wide := maxf(1.0, 1.0 / maxf(0.1, get_viewport().get_canvas_transform().get_scale().x))     # R10-A: seen from as far as a whole army needs
		for s in slots:
			var p := s + Vector2(0, 2)
			c.draw_circle(p, 5.0 * wide, Color(0.04, 0.04, 0.05, 0.75))
			c.draw_circle(p, 3.6 * wide, Color(1.0, 0.95, 0.70) if valid else Color(1.0, 0.36, 0.28))
		# R10-A.5: which band it is, how wide and how deep it would stand, and its front rank in one stroke.
		var front := mini(int(pr.get("files", 0)), slots.size())
		if front > 1:
			c.draw_polyline(slots.slice(0, front), Color(0.04, 0.04, 0.05, 0.75), 5.0 * wide)
			c.draw_polyline(slots.slice(0, front), col, 2.2 * wide)
		if front > 0 and pr.squad != sim.hero_squad:
			var back: Vector2 = pr["anchor"] - Vector2.from_angle(pr["heading"]) * (float(ceili(slots.size() / float(front))) * 15.0 + 20.0 * wide)
			_tag(c, back, "%d   %s" % [pr.squad.key, tr("%d wide, %d deep") % [front, ceili(slots.size() / float(front))]], Color(0.94, 0.95, 0.86) if valid else Color("ff9d8a"))
		if pr.get("problem", "") != "": _plate(c, pr["anchor"] + Vector2(12, -24), pr.problem, Color(1.0, 0.36, 0.28))
		var anc: Vector2 = pr["anchor"]
		var hd: float = float(pr["heading"])
		var fwd := Vector2(cos(hd), sin(hd))
		var tip := anc + fwd * (42.0 + 12.0 * wide)
		var wing := fwd.orthogonal() * 9.0 * wide
		c.draw_colored_polygon(PackedVector2Array([tip, tip - fwd * 15.0 * wide + wing, tip - fwd * 15.0 * wide - wing]), Color(col, 1.0))

	# 3. Active combat cues ONLY (enemy windup steel glint, Viriato active Caetra block, thin micro-HP when hurt)
	for f in sim.fighters:
		if not f.alive or f.extracted or not _view.has_point(f.pos): continue
		var base := drawn_at(f) + f.lunge_off + f.knock_off

		if not f.is_hero and f.windup_t > 0.0:
			var prog := 1.0 - clampf(f.windup_t / maxf(f.windup_max, 0.05), 0.0, 1.0)
			var glint_pos := base + Vector2(-7.0 if f.facing_left else 7.0, -25.0)
			var g_r := lerpf(2.0, 4.8, prog)
			var g_col := Color(0.96, 0.92, 0.80, 0.50 + prog * 0.42) if f.side == "rom" else Color(0.84, 0.90, 0.86, 0.35)
			c.draw_line(glint_pos + Vector2(-g_r, 0), glint_pos + Vector2(g_r, 0), g_col, 1.3)
			c.draw_line(glint_pos + Vector2(0, -g_r), glint_pos + Vector2(0, g_r), g_col, 1.3)

		if f.is_hero and f.blocking:
			var ang := atan2(f.aim_dir.y, f.aim_dir.x)
			var is_parry_win := f.block_hold_t <= HybridSim.PARRY_WINDOW_S
			var sh_col := Color(0.98, 0.90, 0.60, 0.92) if is_parry_win else Color(0.76, 0.72, 0.62, 0.72)
			var sh_c := base + Vector2(0, -13.0)
			c.draw_arc(sh_c, 14.0, ang - 0.78, ang + 0.78, 12, sh_col, 2.8 if is_parry_win else 2.0)

		if f.hp < f.max_hp - 0.5:
			var bw := 16.0 if f.is_hero else (14.0 if f.is_officer else 11.0)
			var frac := clampf(f.hp / f.max_hp, 0.0, 1.0)
			var bp := base + Vector2(-bw * 0.5, -35.0 if f.is_hero else -31.0)
			c.draw_rect(Rect2(bp - Vector2(1, 1), Vector2(bw + 2, 3.5)), Color(0.05, 0.05, 0.05, 0.68))
			var col := Color(0.54, 0.72, 0.46) if f.side == "lus" else Color(0.80, 0.24, 0.20)
			if f.is_hero and frac < 0.38: col = Color(0.88, 0.24, 0.18)
			c.draw_rect(Rect2(bp, Vector2(bw * frac, 1.5)), col)
		if f.mounted and f.horse_hp < f.horse_max - 0.5:     # R10-A: and his horse, in its own colour, below
			var hb := base + Vector2(-8.0, -27.0)
			c.draw_rect(Rect2(hb - Vector2(1, 1), Vector2(18, 3.5)), Color(0.05, 0.05, 0.05, 0.68))
			c.draw_rect(Rect2(hb, Vector2(16.0 * f.horse_hp / f.horse_max, 1.5)), Color(0.86, 0.66, 0.36))

	# A raised spear and narrow ground chevron telegraph a mounted charge.
	for rider in sim.fighters:
		if not rider.mounted or not rider.alive or not rider.charge_windup or rider.extracted: continue
		var forward := rider.windup_dir
		var tip := rider.pos + forward * 29.0
		var side := forward.orthogonal() * 6.0
		c.draw_polyline(PackedVector2Array([tip - forward * 9.0 + side, tip, tip - forward * 9.0 - side]), Color(0.88, 0.48, 0.29, 0.88), 1.8)

	# 4. Active Projectiles
	for p in sim.projectiles:
		var u := clampf(p.t / maxf(p.max_t, 0.05), 0.0, 1.0)
		var arc := sin(u * PI) * p.arc_h
		var pp := p.pos + Vector2(0, -12.0 - arc)
		var dir := p.vel.normalized()
		if p.kind == "javelin":
			c.draw_line(pp - dir * 10.0, pp + dir * 5.0, Color(0.50, 0.34, 0.20, 0.94), 1.9)
			c.draw_line(pp + dir * 4.0, pp + dir * 11.0, Color(0.92, 0.94, 0.98, 0.98), 2.1)
		else:
			c.draw_line(pp - dir * 6.5, pp, Color(0.84, 0.82, 0.76, 0.52), 1.1)
			c.draw_circle(pp, 1.8, Color(0.92, 0.90, 0.84, 0.92))

	# 5. Restrained, Raw Combat VFX (weapon arcs, parry glint, sparks, blood flecks, dust, water splash — ZERO giant rings!)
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
			var r := (23.0 if heavy else 18.0) * sc
			var sweep := 1.24 if heavy else 0.95
			var col := Color(0.90, 0.26, 0.20, a * 0.88) if amb else (Color(0.96, 0.86, 0.56, a * 0.86) if heavy else Color(0.92, 0.93, 0.90, a * 0.78))
			var center := pos - dir * (r * 0.40) + Vector2(0, -13.0)
			c.draw_arc(center, r, ang - sweep * 0.55, ang + sweep * 0.55, 12, col, (3.2 if heavy else 2.2) * (0.4 + 0.6 * a))
		elif kind in ["slash", "flank_crit"]:
			var crit := (kind == "flank_crit")
			var r := (11.5 if crit else 9.0) * sc
			var col := Color(0.88, 0.30, 0.22, a * 0.72) if crit else Color(0.88, 0.90, 0.88, a * 0.48)
			var center := pos - dir * (r * 0.35) + Vector2(0, -12.0)
			c.draw_arc(center, r, ang - 0.48, ang + 0.48, 8, col, (1.8 if crit else 1.3) * a + 0.4)
		elif kind in ["hero_spear", "thrust"]:
			var len_s := (36.0 if kind == "hero_spear" else 21.0) * sc
			var p0 := pos - dir * (len_s * 0.45) + Vector2(0, -13.0)
			var p1 := pos + dir * (len_s * 0.55) + Vector2(0, -13.0)
			c.draw_line(p0, p1, Color(0.94, 0.96, 0.98, a * 0.90), 2.6 * a + 0.7)
		elif kind == "parry":
			# Sharp directional steel deflection sparks + brief crescent (no giant disc!)
			var center := pos + Vector2(0, -12.0)
			c.draw_arc(center, lerpf(12.0, 24.0, u), ang - 1.15, ang + 1.15, 14, Color(0.98, 0.92, 0.66, a * 0.92), 2.8 * a + 0.6)
		elif kind == "splash":
			var center := pos + Vector2(0, 1.0)
			for k in 3:
				var sa := -PI * 0.5 + (float(k) - 1.0) * 0.72
				var sd := Vector2(cos(sa), sin(sa))
				c.draw_circle(center + sd * (3.0 + u * 9.0), 1.6 * a + 0.5, Color(0.76, 0.86, 0.92, a * 0.65))
		elif kind == "horn_inspired":
			# Brief gold upward chevrons by inspired soldiers, no large area halo.
			var center := pos + Vector2(0, -22 - 12 * u)
			var col := Color(1.0, 0.83, 0.43, a * 0.95)
			c.draw_polyline(PackedVector2Array([center + Vector2(-4, 3), center + Vector2(0, -1), center + Vector2(4, 3)]), col, 1.5)
			c.draw_polyline(PackedVector2Array([center + Vector2(-4, -2), center + Vector2(0, -6), center + Vector2(4, -2)]), col, 1.5)
		elif kind in ["trap_trigger", "rock_avalanche"]:
			# Dust & splinter bursts ONLY (no giant artificial circle!)
			for k in 7:
				var sa := float(k) * TAU / 7.0 + u * 1.4
				var sd := Vector2(cos(sa), sin(sa))
				c.draw_circle(pos + sd * (8.0 + u * 34.0), 5.0 * a + 1.8, Color(0.56, 0.52, 0.46, a * 0.42))

	# 6. Minimal contextual [E] + icon ONLY when Viriato stands right next to an interactable
	if show_interact_prompt and sim.control_mode == HybridSim.ControlMode.MODE_B_HYBRID and sim.hero != null and sim.hero.alive:
		var inter := sim.nearest_interactable_for_hero()
		if not inter.is_empty():
			var p: Vector2 = inter["pos"] + Vector2(0, -34.0)
			var rect := Rect2(p.x - 19.0, p.y - 10.0, 38.0, 18.0)
			c.draw_rect(rect, Color(0.06, 0.06, 0.07, 0.86))
			c.draw_rect(rect, Color(0.72, 0.66, 0.52, 0.80), false, 1.0)
			c.draw_string(_font, Vector2(rect.position.x + 5.0, rect.position.y + 13.0), "E", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.92, 0.88, 0.78))
			_draw_interact_glyph(c, str(inter["kind"]), Vector2(rect.position.x + 25.0, rect.position.y + 9.0))

	# 7. Box-selection rectangle
	if _box_active and _box_rect.size.length_squared() > 16.0:
		c.draw_rect(_box_rect, Color(0.80, 0.76, 0.64, 0.10))
		c.draw_rect(_box_rect, Color(0.84, 0.78, 0.64, 0.75), false, 1.1)

## V0.9a raid overlay: only what the Lusitanians can observe. Seen watchers show their sight cone (the distance
## at which an upright raider is noticed; the dashed arc is for a sneaking one) and their state; groups seen
## earlier leave a fading "last seen" mark. Warriors being noticed show a filling eye.
const RAID_STATE_COL: Array[Color] = [Color(0.80, 0.84, 0.78), Color(0.95, 0.83, 0.38), Color(0.98, 0.62, 0.25), Color(0.90, 0.26, 0.22), Color(0.90, 0.26, 0.22)]
func _draw_raid(c: Node2D) -> void:
	var r := sim.raid
	var obj := sim.mission_zone
	var oc := Color(0.62, 0.86, 0.62, 0.85) if r.objective_done() else Color(0.95, 0.83, 0.48, 0.80)
	c.draw_arc(obj, sim.mission_radius, 0, TAU, 40, Color(0, 0, 0, 0.35), 3.0)
	c.draw_arc(obj, sim.mission_radius, 0, TAU, 40, oc, 1.2)
	if r.scout_progress > 0.0:
		c.draw_arc(obj, sim.mission_radius + 4.0, -PI * 0.5, -PI * 0.5 + TAU * r.scout_progress / r.scout_s, 40, oc, 2.4)
	c.draw_string(_font, obj + Vector2(-38, -sim.mission_radius - 6.0), ("★ " if r.priority == r.objective_id else "") + tr(r.objective_label).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, oc)
	_draw_raid_goals(c, r)
	var sight: float = r.t.sight_night if r.night else r.t.sight_day
	var half := deg_to_rad(float(r.t.fov_deg)) * 0.5
	for sq in sim.rom_squads:
		if sq.alive_count() == 0: continue
		var seen := sq.members.any(func(m): return m.alive and m.lus_seen)
		var cpos := sq.centroid()
		if not seen:
			var age := sim.sim_time - sq.lus_seen_at
			if sq.lus_seen_at >= 0.0 and age < 12.0:
				var ga := 0.55 * (1.0 - age / 12.0)
				c.draw_arc(sq.lus_last_pos, 10.0, 0, TAU, 16, Color(0.9, 0.86, 0.75, ga), 1.2)
				c.draw_string(_font, sq.lus_last_pos + Vector2(-20, -14), tr("last seen"), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.9, 0.86, 0.75, ga))
			continue
		var st := r.squad_state(sq)
		if st < 0:
			c.draw_string(_font, cpos + Vector2(-14, -36), "zzz", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.75, 0.80, 0.88, 0.75))
			continue
		var col: Color = RAID_STATE_COL[st]
		if sq.raid_role in ["sentry", "patrol"] and r.alert < RaidWatch.Alert.ALARM:
			var pts := PackedVector2Array([cpos])
			for i in 13:
				var ang := sq.heading - half + 2.0 * half * float(i) / 12.0
				pts.append(cpos + Vector2(cos(ang), sin(ang)) * sight)
			c.draw_colored_polygon(pts, Color(col.r, col.g, col.b, 0.07 + 0.05 * float(st)))
			pts.append(cpos)
			c.draw_polyline(pts, Color(col.r, col.g, col.b, 0.38), 1.0)
			var sneak_r := sight * float(r.t.stealth_range)
			for i in 6:
				var a0 := sq.heading - half + 2.0 * half * float(i) / 6.0
				c.draw_arc(cpos, sneak_r, a0, a0 + half / 6.0, 4, Color(col.r, col.g, col.b, 0.45), 1.0)
		var glyph: String = ["", "?", "!", "!", "!"][st]
		if glyph != "":
			c.draw_string(_font, cpos + Vector2(-3, -38), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0, 0, 0, 0.6))
			c.draw_string(_font, cpos + Vector2(-4, -39), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, col)
	for f in sim.fighters:
		if f.side != "lus" or not f.alive or f.extracted or f.exposure <= 0.0: continue
		var p := drawn_at(f) + Vector2(0, -36 * FIGURE_SCALE)
		var ec := Color(0.98, 0.80, 0.30, 0.9).lerp(Color(0.95, 0.25, 0.2, 0.95), clampf(f.exposure, 0.0, 1.0))
		c.draw_arc(p, 5.0, 0, TAU, 12, Color(0, 0, 0, 0.5), 2.6)
		c.draw_arc(p, 5.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(f.exposure, 0.15, 1.0), 12, ec, 1.8)
		c.draw_circle(p, 1.4, ec)

## V0.9b objectives the band has found: a ring with work progress, the entity's state (burning stores, captives at
## their stakes or following their escort, arms left), and a small bundle over each warrior carrying equipment.
func _draw_raid_goals(c: Node2D, r: RaidWatch) -> void:
	for g in r.goals:
		if not g.known: continue
		var p: Vector2 = g.pos
		var rad: float = g.radius
		var col := Color(0.62, 0.86, 0.62, 0.9) if r.fulfilled(g.id) else (Color(0.6, 0.6, 0.6, 0.7) if g.state == "locked" else Color(0.95, 0.83, 0.48, 0.85))
		c.draw_arc(p, rad, 0, TAU, 32, Color(0, 0, 0, 0.35), 3.0)
		c.draw_arc(p, rad, 0, TAU, 32, col, 1.2)
		var prog: float = g.progress
		if g.kind == "arms": prog = float(g.recovered.size() + int(g.carried)) / maxf(1.0, float(g.get("goal", 1)))
		if prog > 0.0:
			c.draw_arc(p, rad + 4.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(prog, 0.0, 1.0), 32, col, 2.4)
		var title: String = ("★ " if r.priority == g.id else "") + str(g.label).to_upper()
		c.draw_string(_font, p + Vector2(-34, -rad - 6.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col)
		c.draw_string(_font, p + Vector2(-34, rad + 12.0), r.progress_text(g.id), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(col.r, col.g, col.b, 0.8))
		match str(g.kind):
			"stores":
				if g.progress > 0.0:   # smouldering, then burning: simple flame blobs, no fire spread
					var flick := 0.5 + 0.5 * sin(sim.sim_time * 9.0 + p.x)
					for i in 3:
						var o := Vector2(-8 + i * 8, -2 - 3.0 * flick * float(i % 2))
						c.draw_circle(p + o, 3.0 + 4.0 * g.progress, Color(1.0, 0.55 + 0.2 * flick, 0.15, 0.35 + 0.4 * g.progress))
			"prisoners":
				var n := int(g.count)
				if not g.freed:
					for i in n:
						var q := p + Vector2(-9 + i * 6, 4)
						c.draw_line(q, q + Vector2(0, -9), Color(0.45, 0.32, 0.2, 0.9), 1.5)   # stake
						c.draw_circle(q + Vector2(0, -10), 2.2, Color(0.86, 0.80, 0.68, 0.95))
				elif g.escort != null and g.escort.raid_escort > 0:
					var back: Vector2 = g.escort.centroid() - Vector2.from_angle(g.escort.heading) * 18.0
					for i in n:
						c.draw_circle(back + Vector2(-6 + (i % 2) * 8, (i / 2) * 7), 2.4, Color(0.86, 0.80, 0.68, 0.95))
			"arms":
				c.draw_string(_font, p + Vector2(-6, 4), str(g.items.size()), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)
	for f in sim.fighters:
		if f.side == "lus" and f.alive and not f.extracted and not f.raid_carry.is_empty():
			c.draw_rect(Rect2(drawn_at(f) + Vector2(4, -30), Vector2(6, 4)), Color(0.75, 0.75, 0.8, 0.95))

func _draw_order_confirmation(c: Node2D, o: Dictionary) -> void:
	var u := clampf(float(o["t"]) / maxf(float(o["dur"]), 0.01), 0.0, 1.0)
	var a := (1.0 - u) * (1.0 - u * 0.35)
	var kind := str(o.get("kind", "move"))
	var pos: Vector2 = o.get("pos", Vector2.ZERO)
	var hd: float = float(o.get("heading", 0.0))
	var fwd := Vector2(cos(hd), sin(hd))
	var right := Vector2(-fwd.y, fwd.x)
	var origins: Array = o.get("origins", [])
	var sh := Color(0.04, 0.04, 0.05, a * 0.55)

	if kind == "move":
		var col := Color(0.92, 0.88, 0.76, a * 0.88)
		var tip := pos + fwd * (4.0 + u * 7.0)
		var chev := PackedVector2Array([tip - fwd * 6.0 + right * 5.5, tip, tip - fwd * 6.0 - right * 5.5])
		c.draw_polyline(chev, sh, 2.8)
		c.draw_polyline(chev, col, 1.7)
		for org in origins:
			c.draw_dashed_line(org, pos, Color(col.r, col.g, col.b, a * 0.38), 1.1, 6.0)
	elif kind == "defend":
		var col := Color(0.92, 0.80, 0.52, a * 0.90)
		var pL := pos - right * 13.0
		var pR := pos + right * 13.0
		var brk := PackedVector2Array([pL - fwd * 4.5, pL, pR, pR - fwd * 4.5])
		c.draw_polyline(brk, sh, 3.0)
		c.draw_polyline(brk, col, 1.9)
		c.draw_line(pos, pos + fwd * 6.0, col, 1.6)
		for org in origins:
			c.draw_dashed_line(org, pos, Color(col.r, col.g, col.b, a * 0.34), 1.1, 6.0)
	elif kind in ["stealth_on", "stealth_off"]:
		var col := Color(0.62, 0.78, 0.92, a * 0.94) if kind == "stealth_on" else Color(0.94, 0.79, 0.49, a * 0.94)
		c.draw_arc(pos, 9.0, 0, TAU, 20, sh, 3.0)
		c.draw_arc(pos, 9.0, 0, TAU, 20, col, 1.6)
		c.draw_string(_font, pos + Vector2(14, -4), tr("SNEAKING" if kind == "stealth_on" else "UPRIGHT"), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col)
	elif kind in ["ambush_hold", "ambush_release"]:
		var col := Color(0.60, 0.84, 0.64, a * 0.94) if kind == "ambush_hold" else Color(0.94, 0.79, 0.49, a * 0.94)
		var diamond := PackedVector2Array([pos + Vector2(0, -6), pos + Vector2(8, 0), pos + Vector2(0, 6), pos + Vector2(-8, 0), pos + Vector2(0, -6)])
		c.draw_polyline(diamond, sh, 3.0)
		c.draw_polyline(diamond, col, 1.8)
		c.draw_string(_font, pos + Vector2(14, -4), tr("AMBUSH HOLD" if kind == "ambush_hold" else "RELEASED"), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col)
	elif kind == "attack":
		var col := Color(0.92, 0.28, 0.22, a * 0.92)
		var sz := 6.5 + (1.0 - u) * 2.5
		c.draw_line(pos + Vector2(-sz, -sz * 0.7), pos + Vector2(sz, sz * 0.7), sh, 3.0)
		c.draw_line(pos + Vector2(sz, -sz * 0.7), pos + Vector2(-sz, sz * 0.7), sh, 3.0)
		c.draw_line(pos + Vector2(-sz, -sz * 0.7), pos + Vector2(sz, sz * 0.7), col, 1.8)
		c.draw_line(pos + Vector2(sz, -sz * 0.7), pos + Vector2(-sz, sz * 0.7), col, 1.8)
		for org in origins:
			c.draw_dashed_line(org, pos, Color(col.r, col.g, col.b, a * 0.42), 1.2, 6.0)
	elif kind == "retreat":
		var col := Color(0.78, 0.86, 0.92, a * 0.88)
		for s in 2:
			var tip := pos + Vector2(-float(s) * 6.5 - u * 4.0, 0.0)
			var pts := PackedVector2Array([tip + Vector2(5, -4.5), tip, tip + Vector2(5, 4.5)])
			c.draw_polyline(pts, sh, 2.8)
			c.draw_polyline(pts, col, 1.7)
		for org in origins:
			c.draw_dashed_line(org, pos, Color(col.r, col.g, col.b, a * 0.34), 1.1, 6.0)
	elif kind == "follow":
		var col := Color(0.90, 0.86, 0.76, a * 0.85)
		for org in origins:
			var mid := (org as Vector2).lerp(pos, clampf(u * 1.4, 0.0, 1.0))
			c.draw_dashed_line(mid, pos, Color(col.r, col.g, col.b, a * 0.52), 1.3, 5.0)
	elif kind == "form":
		var col := Color(0.90, 0.84, 0.64, a * 0.86)
		var slots: PackedVector2Array = o.get("slots", PackedVector2Array())
		for s in slots:
			var p := s + Vector2(0, 2)
			c.draw_line(p + Vector2(-4.0, 0), p + Vector2(4.0, 0), sh, 2.4)
			c.draw_line(p + Vector2(-3.5, 0), p + Vector2(3.5, 0), col, 1.4)
	elif kind == "interact":
		var col := Color(0.94, 0.72, 0.38, a * 0.88)
		c.draw_line(pos + Vector2(-6, 0), pos + Vector2(6, 0), col, 1.6)
		c.draw_line(pos + Vector2(0, -6), pos + Vector2(0, 6), col, 1.6)

func _draw_stake(c: Node2D) -> void:
	# Two short pointed timbers, based at the exact ground position.
	c.draw_line(Vector2(-5, 2), Vector2(6, 3), Color(0.13, 0.11, 0.08, 0.40), 2.5)
	c.draw_colored_polygon(PackedVector2Array([Vector2(-4, 1), Vector2(-1, -12), Vector2(2, -15), Vector2(2, 1)]), Color("#725136"))
	c.draw_line(Vector2(-1, -12), Vector2(1, -3), Color("#bc925c"), 1.5)
	c.draw_colored_polygon(PackedVector2Array([Vector2(1, 2), Vector2(5, -10), Vector2(8, -12), Vector2(6, 2)]), Color("#89704a"))
	c.draw_line(Vector2(5, -10), Vector2(5, -2), Color("#d0ad73"), 1.0)

func _draw_trap_route(c: Node2D, trigger: Vector2, target: Vector2, kind: String, col: Color, status: String, axis := Vector2.DOWN) -> void:
	if kind == "stakes":
		var offset := axis * HybridSim.STAKE_HALF_LENGTH
		var normal := axis.orthogonal() * HybridSim.STAKE_ZONE_RADIUS
		# the squares it bars, exactly as the men and their paths will find them
		for t in sim.palisade_tiles(target, axis):
			var at := sim.map.tile_to_world(t % sim.map.width_tiles, t / sim.map.width_tiles)
			c.draw_rect(Rect2(at - Vector2(8, 8), Vector2(16, 16)), Color(col.r, col.g, col.b, 0.34))
		c.draw_polyline(PackedVector2Array([target - offset - normal, target + offset - normal, target + offset + normal, target - offset + normal, target - offset - normal]), Color(col.r, col.g, col.b, 0.35), 1.0)
		c.draw_line(target - offset, target + offset, Color(0.04, 0.04, 0.05, 0.8), 5.0)
		c.draw_line(target - offset, target + offset, col, 2.6)
		for i in range(-4, 5):
			var p := target + axis * i * (HybridSim.STAKE_HALF_LENGTH / 4.0)
			c.draw_line(p - normal * 0.3, p + normal * 0.3, col, 1.4)
		_plate(c, target + Vector2(12, -24), status, col)
		return
	var r := HybridSim.FIRE_ROLL_CONTACT_R
	c.draw_circle(target, r, Color(col.r, col.g, col.b, 0.14))
	c.draw_arc(target, r, 0.0, TAU, 48, Color(0.04, 0.04, 0.05, 0.7), 3.6)
	c.draw_arc(target, r, 0.0, TAU, 48, col, 1.8)
	c.draw_line(trigger, target, Color(0.04, 0.04, 0.05, 0.6), 4.0)
	c.draw_dashed_line(trigger, target, col, 2.2, 7.0)
	var dir := trigger.direction_to(target)
	var tip := target - dir * 4.0
	c.draw_colored_polygon(PackedVector2Array([tip, tip - dir * 12.0 + dir.orthogonal() * 5.0, tip - dir * 12.0 - dir.orthogonal() * 5.0]), col)
	if kind == "fire_roll":
		var lateral := dir.orthogonal() * r
		c.draw_dashed_line(trigger + lateral, target + lateral, Color(col.r, col.g, col.b, 0.40), 1.0, 8.0)
		c.draw_dashed_line(trigger - lateral, target - lateral, Color(col.r, col.g, col.b, 0.40), 1.0, 8.0)
	c.draw_circle(trigger, 10.0, Color(0.09, 0.08, 0.06, 0.90))
	c.draw_arc(trigger, 10.0, 0, TAU, 24, col, 1.7)
	_draw_interact_glyph(c, kind, trigger)
	_plate(c, trigger + Vector2(14, -2), "E  Straw ball", col)
	_plate(c, target + Vector2(10, -10), status, col)

## Words on the ground, readable over anything and the same size at any zoom.
func _plate(c: Node2D, at: Vector2, text: String, col: Color) -> void:
	if text == "": return
	var zoom := maxf(0.5, get_viewport().get_canvas_transform().get_scale().x)
	var t := tr(text)
	c.draw_set_transform(at, 0.0, Vector2.ONE / zoom)
	c.draw_rect(Rect2(-5.0, -14.0, _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 10.0, 19.0), Color(0.06, 0.07, 0.06, 0.82))
	c.draw_string(_font, Vector2.ZERO, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)
	c.draw_set_transform(Vector2.ZERO)

func _draw_interact_glyph(c: Node2D, kind: String, p: Vector2) -> void:
	var col := Color(0.90, 0.84, 0.70, 0.95)
	if kind == "javelins":
		c.draw_line(p + Vector2(-5, 4), p + Vector2(5, -4), col, 1.6)
		c.draw_circle(p + Vector2(5, -4), 1.6, col)
	elif kind in ["brazier", "fire_roll"]:
		c.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -5), p + Vector2(4, 3), p + Vector2(0, 1), p + Vector2(-4, 3)]), Color(0.96, 0.58, 0.22))
	elif kind == "withdrawal":
		c.draw_polyline(PackedVector2Array([p + Vector2(3, -4), p + Vector2(-3, 0), p + Vector2(3, 4)]), Color(0.76, 0.84, 0.88), 1.7)
	else:
		c.draw_rect(Rect2(p + Vector2(-5, -4), Vector2(10, 7)), col, false, 1.4)

