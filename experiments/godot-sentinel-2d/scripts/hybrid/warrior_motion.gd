extends RefCounted
## Pure presentation. All clocks come from HybridSim, including pauses.
const TABLE = preload("res://scripts/hybrid/pose_table.gd").DATA
const UNSHIELDED = preload("res://assets/motion/unshielded.png")
const SHEETS = {
	"velite": preload("res://assets/motion/velite.png"),
	"viriato": preload("res://assets/motion/viriato.png"),
	"lanceiro": preload("res://assets/motion/lanceiro.png"),
	"legionario": preload("res://assets/motion/legionario.png"),
}

static func pose(sp: Sprite2D, role: String, look: int, clip: String, col: int, bare := false) -> void:
	var info: Dictionary = TABLE.clips[clip]
	var sheet: Texture2D = UNSHIELDED if bare else SHEETS[role]
	if sp.texture != sheet:
		sp.frame = 0
		sp.texture = sheet
		sp.hframes = TABLE.columns
		sp.vframes = sheet.get_height() / int(TABLE.cell[1])
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sp.offset = Vector2(0, -25)
	var row: int = (look & 3) * TABLE.clips.size() + info.row
	if bare:
		var variant: int = (TABLE.roles.find(role) - 1) * TABLE.looks + (look & 3)
		row = variant * TABLE.unshielded.size() + TABLE.unshielded.find(clip)
	sp.frame = row * TABLE.columns + clampi(col, 0, info.count - 1)

static func phase(clip: String, u: float, start := 0) -> int:
	return start + int(clampf(u, 0, 0.9999) * (TABLE.clips[clip].count - start))

# V3 events latch transitions. The fighter's own timers are authoritative,
# including cancellations, multiple ticks per render, pauses and fatigue.
static func on_event(d: Dictionary, ev: Dictionary, t: float) -> void:
	match ev.type:
		"throw_windup":
			d.prep = ev.dur
			d.throwing = false
		"throw_release":
			d.prep = 0.0
			d.throwing = true
		"attack_windup", "attack_release", "stagger":
			d.throwing = false
			d.prep = 0.0
		"block_impact":
			d.impact = t
		"fatigue_changed":
			d.fatigue = ev.tier
		"disengage":
			d.prep = 0.0
			d.throwing = false
			d.depart = t
		"shield_drop":
			d.drop_at = t
		"morale_changed":
			if ev.state == "panicking" or ev.state == "rallied":
				d.rallied = ev.state == "rallied"

static func anticipation(d: Dictionary, f: HybridSim.Fighter) -> float:
	if not d.get("v3", false):
		return -1.0
	var left: float = f.get("throw_windup_t")
	if left <= 0.0:
		d.prep = 0.0
		return -1.0
	var duration: float = d.get("prep", 0.0)
	if duration <= 0:
		duration = f.get("throw_windup_max")
	return clampf(1.0 - left / maxf(duration, 0.01), 0.0, 1.0)

static func sync(d: Dictionary, f: HybridSim.Fighter, t: float, tint: Color) -> void:
	var clip := "ready"
	var col := int((t + f.id * 0.19) / 0.35) % 4
	var spear := f.weapon == HybridSim.WeaponKind.SPEAR
	var v3: bool = d.get("v3", false)
	var fatigue: int = d.get("fatigue", 0)
	var coil := anticipation(d, f)
	var bare: bool = f.alive and f.shield_dropped and d.get("rallied", false) and not f.panicking and not f.is_hero
	if f.ammo < d.ammo and not v3:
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
	elif (f.shield_dropped and not bare) or f.panicking:
		if d.has("drop_at") and t - d.drop_at < 0.31:
			clip = "drop"
			col = phase(clip, (t - d.drop_at) / 0.31)
		else:
			clip = "flee"
			col = int(f.anim_t) % 8
	elif f.parry_flash_t > 0:
		clip = "parry"
		col = phase(clip, 1.0 - f.parry_flash_t / 0.28, 1)
	elif f.block_recoil_t > 0 and t - d.get("impact", -1.0) < 0.21:
		clip = "defence"
		col = 6 + clampi(int((1.0 - f.block_recoil_t / 0.20) * 6), 0, 5)
	elif f.block_recoil_t > 0:
		clip = "block"
		col = phase(clip, 1.0 - f.block_recoil_t / 0.20, 2)
	elif f.stagger_t > 0.0:
		clip = "stagger"
		col = phase(clip, 1.0 - f.stagger_t / d.stun)
	elif f.hit_recoil_t > 0:
		clip = "hit"
		col = phase(clip, 1.0 - f.hit_recoil_t / 0.20)
	elif coil >= 0.0:
		clip = "throw"
		col = mini(3, int(4 * coil))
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
	elif v3 and (t - d.get("depart", -1.0) < 0.30 or (f.retreating and f.vel.length_squared() > 24)):
		clip = "retreat"
		col = int(f.anim_t) % int(TABLE.clips.retreat.count)
	elif v3 and f.blocking:
		clip = "defence"
		col = int(f.block_hold_t * (8.0 - fatigue * 1.5)) % 6
	elif f.blocking:
		clip = "block"
		col = mini(2, int(f.block_hold_t * 24))
	elif f.vel.length_squared() > 24.0:
		clip = "retreat" if f.retreating else ("run" if f.running else "walk")
		col = int(f.anim_t) % int(TABLE.clips[clip].count)
	elif fatigue > 0:
		clip = "recovery"
		col = int((t + f.id * 0.17) * (4.0 if fatigue == 2 else 5.5)) % 6
	if bare:
		if clip in ["retreat", "run"]:
			clip = "walk"
		if not TABLE.unshielded.has(clip):
			clip = "recovery"
			col = 6 + int(t * 3.0) % 6
			bare = false
	if f.concealed:
		tint *= Color(0.68, 0.72, 0.74, 0.84)
	if f.hit_flash_t > 0.0:
		tint *= Color(1.12, 0.72, 0.63)
	d.root.z_index = 0 if f.alive else -1
	d.sp.modulate = tint
	pose(d.sp, d.role, int(spear) if f.is_hero else d.look, clip, col, bare)
