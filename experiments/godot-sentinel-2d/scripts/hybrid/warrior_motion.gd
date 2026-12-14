extends RefCounted
## Pure presentation. All clocks come from HybridSim, including pauses.
const TABLE = preload("res://scripts/hybrid/pose_table.gd").DATA
const SHEETS = {
	"viriato": preload("res://assets/motion/viriato.png"),
	"lanceiro": preload("res://assets/motion/lanceiro.png"),
	"legionario": preload("res://assets/motion/legionario.png"),
}

static func pose(sp: Sprite2D, role: String, look: int, clip: String, col: int) -> void:
	var info: Dictionary = TABLE.clips[clip]
	if sp.texture != SHEETS[role]:
		sp.frame = 0
		sp.texture = SHEETS[role]
		sp.hframes = TABLE.columns
		sp.vframes = TABLE.clips.size() * TABLE.looks
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sp.offset = Vector2(0, -25)
	sp.frame = ((look & 3) * TABLE.clips.size() + info.row) * TABLE.columns + clampi(col, 0, info.count - 1)

static func phase(clip: String, u: float, start := 0) -> int:
	return start + int(clampf(u, 0, 0.9999) * (TABLE.clips[clip].count - start))

static func sync(d: Dictionary, f: HybridSim.Fighter, t: float, tint: Color) -> void:
	var clip := "ready"
	var col := int((t + f.id * 0.19) / 0.35) % 4
	var spear := f.weapon == HybridSim.WeaponKind.SPEAR
	if f.ammo < d.ammo:
		d.throwing = true
	elif f.strike_anim_t <= 0.0 or f.windup_t > 0.0:
		d.throwing = false
	d.ammo = f.ammo
	if f.shield_dropped and not d.has("drop_at"):
		d.drop_at = t
	d.stun = maxf(d.get("stun", 0.0), f.stagger_t) if f.stagger_t > 0 else 0.0
	if not f.alive:
		clip = "fallen" if f.shield_dropped else "death"
		col = phase(clip, 1.0 - f.death_t / 0.30)
		tint *= Color(0.82, 0.78, 0.75, 0.90)
	elif f.shield_dropped or f.panicking:
		if d.has("drop_at") and t - d.drop_at < 0.31:
			clip = "drop"
			col = phase(clip, (t - d.drop_at) / 0.31)
		else:
			clip = "flee"
			col = int(f.anim_t) % 8
	elif f.parry_flash_t > 0:
		clip = "parry"
		col = phase(clip, 1.0 - f.parry_flash_t / 0.28, 1)
	elif f.block_recoil_t > 0:
		clip = "block"
		col = phase(clip, 1.0 - f.block_recoil_t / 0.20, 2)
	elif f.stagger_t > 0.0:
		clip = "stagger"
		col = phase(clip, 1.0 - f.stagger_t / d.stun)
	elif f.hit_recoil_t > 0:
		clip = "hit"
		col = phase(clip, 1.0 - f.hit_recoil_t / 0.20)
	elif f.windup_t > 0 or f.strike_anim_t > 0:
		if f.is_hero:
			spear = f.windup_weapon == HybridSim.WeaponKind.SPEAR
		clip = "throw" if d.throwing else ("thrust" if spear else ("heavy" if f.windup_heavy else "cut"))
		var contact: int = TABLE.clips[clip].contact
		if f.windup_t > 0:
			col = clampi(int(contact * (1.0 - f.windup_t / f.windup_max)), 0, contact - 1)
		else:
			var duration := 0.26 if f.is_hero and not d.throwing else 0.24
			col = phase(clip, 1.0 - f.strike_anim_t / duration, contact)
	elif f.blocking:
		clip = "block"
		col = mini(2, int(f.block_hold_t * 24))
	elif f.vel.length_squared() > 24.0:
		clip = "retreat" if f.retreating else ("run" if f.running else "walk")
		col = int(f.anim_t) % int(TABLE.clips[clip].count)
	if f.concealed:
		tint *= Color(0.68, 0.72, 0.74, 0.84)
	if f.hit_flash_t > 0.0:
		tint *= Color(1.12, 0.72, 0.63)
	d.root.z_index = 0 if f.alive else -1
	d.sp.modulate = tint
	pose(d.sp, d.role, int(spear) if f.is_hero else d.look, clip, col)
