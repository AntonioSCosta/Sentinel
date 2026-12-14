class_name Formation2D
extends RefCounted
## Reused FormationController logic from Tactical Command Lab V1 (commit 2337e0d), adapted to 2D.
## Supports Line, Wedge, Column, dynamic narrow-corridor compression, multi-group side-by-side line
## layout, arrival reorganization, and anti-overlap steering for 75 soldiers.

enum FormationType {
	LINE,
	WEDGE,
	COLUMN,
}

const GROUP_LINE_SPACING := 44.0
const PERSONAL_RADIUS := 10.5

static func formation_name(f: int) -> String:
	match f:
		FormationType.LINE: return "Shield Wall"
		FormationType.WEDGE: return "Wedge Charge"
		FormationType.COLUMN: return "Loose Skirmish"
	return "Shield Wall"

## Real mechanical trade-offs per formation (eliminates dominant single-formation play):
## - LINE (Shield Wall): strong frontal block, resists knockback, holds passes, slower.
## - WEDGE (Assault Spearhead): massive charge impact & shield-break shock, burns stamina, exposed flanks.
## - COLUMN (Loose Skirmish): fastest move, low fatigue burn, dodges projectiles, weak in sustained melee.
const MODS_LINE := {
	"speed_mult": 0.88,
	"front_block_bonus": 0.26,
	"flank_vuln": 1.0,
	"charge_dmg_mult": 1.0,
	"charge_morale_shock": 5.0,
	"knockback_resist": 1.55,
	"ranged_dmg_mult": 0.88,
	"fatigue_mult": 0.92,
	"morale_regen": 1.6,
	"short_desc": "+26% Front Block · Holds Chokepoints · Slower",
}
const MODS_WEDGE := {
	"speed_mult": 1.06,
	"front_block_bonus": 0.0,
	"flank_vuln": 1.18,
	"charge_dmg_mult": 1.48,
	"charge_morale_shock": 14.0,
	"knockback_resist": 0.85,
	"ranged_dmg_mult": 1.05,
	"fatigue_mult": 1.24,
	"morale_regen": 0.0,
	"short_desc": "+48% Charge · Breaks Shields · High Fatigue",
}
const MODS_COLUMN := {
	"speed_mult": 1.16,
	"front_block_bonus": -0.14,
	"flank_vuln": 1.12,
	"charge_dmg_mult": 1.05,
	"charge_morale_shock": 4.0,
	"knockback_resist": 0.75,
	"ranged_dmg_mult": 0.62,
	"fatigue_mult": 0.65,
	"morale_regen": 0.5,
	"short_desc": "+16% Speed · -38% Ranged Dmg · Low Fatigue",
}

static func formation_mods(f: int) -> Dictionary:
	match f:
		FormationType.WEDGE: return MODS_WEDGE
		FormationType.COLUMN: return MODS_COLUMN
		_: return MODS_LINE

## Local offsets (+X forward, +Y right) for `n` fighters.
static func local_offsets(n: int, formation: int, squeeze := 0.0) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var lat_k := lerpf(1.0, 0.30, clampf(squeeze, 0.0, 1.0))
	var file_k := clampf(squeeze, 0.0, 1.0)
	for i in n:
		var jitter := Vector2(sin(float(i) * 2.17) * 1.1, cos(float(i) * 3.11) * 1.1) * (1.0 - 0.6 * file_k)
		var open_off := Vector2.ZERO
		if n <= 5:
			match formation:
				FormationType.WEDGE:
					var wpts := [Vector2(10.0, 0.0), Vector2(1.0, -10.5), Vector2(1.0, 10.5), Vector2(-9.0, -16.5), Vector2(-9.0, 16.5)]
					open_off = wpts[i]
				FormationType.COLUMN:
					var cpts := [Vector2(10.0, 0.0), Vector2(2.0, -6.5), Vector2(-2.0, 6.5), Vector2(-10.0, -6.5), Vector2(-14.0, 6.5)]
					open_off = cpts[i]
				_:
					var lpts := [Vector2(5.5, -13.0), Vector2(7.5, 0.0), Vector2(5.5, 13.0), Vector2(-6.5, -7.5), Vector2(-6.5, 7.5)]
					open_off = lpts[i]
		else:
			# Larger Roman cohorts (6-12 men): tight 2-file marching column or deep shield wall
			if formation == FormationType.COLUMN:
				var col_i := i % 2
				var row_i := i / 2
				open_off = Vector2(10.0 - float(row_i) * 10.5, (float(col_i) - 0.5) * 11.5)
			else:
				var cols := 4 if n >= 8 else 3
				var c := i % cols
				var r := i / cols
				open_off = Vector2(7.0 - float(r) * 10.5, (float(c) - float(cols - 1) * 0.5) * 11.5)
		var narrow_off := Vector2(8.0 - float(i) * 9.5, float((i % 2) * 2 - 1) * 3.2)
		var p := open_off.lerp(narrow_off, file_k)
		p.y *= lat_k
		out.append(p + jitter)
	return out

static func compute_slots(n: int, anchor: Vector2, heading: float, formation: int, corridor_w: float, nav: Nav2D) -> PackedVector2Array:
	var fwd := Vector2(cos(heading), sin(heading))
	var right := Vector2(-fwd.y, fwd.x)
	var squeeze := clampf((44.0 - corridor_w) / 28.0, 0.0, 1.0)
	var locs := local_offsets(n, formation, squeeze)
	var slots := PackedVector2Array()
	for i in n:
		var wp := anchor + fwd * locs[i].x + right * locs[i].y
		if nav != null:
			wp = nav.project_passable(wp, anchor)
		slots.append(wp)
	return slots

## Multi-group side-by-side line layout for simultaneous orders & live formation previews.
static func layout_multi_group(groups: Array, anchor: Vector2, heading: float, nav: Nav2D) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var n := groups.size()
	if n == 0: return out
	var fwd := Vector2(cos(heading), sin(heading))
	var right := Vector2(-fwd.y, fwd.x)
	for idx in n:
		var g = groups[idx]
		var lat := (float(idx) - float(n - 1) * 0.5) * GROUP_LINE_SPACING
		var desired := anchor + right * lat
		var chk := nav.validate_destination(g.centroid(), desired)
		if not chk["valid"] and n > 1:
			for off: Vector2 in [fwd * 18.0, -fwd * 18.0, right * (-lat * 0.45), right * (-lat * 0.85)]:
				var alt_chk := nav.validate_destination(g.centroid(), desired + off)
				if alt_chk["valid"]:
					chk = alt_chk
					break
		var target_pt: Vector2 = chk["point"] if chk["valid"] else desired
		var cw := nav.corridor_width_at(target_pt, heading) if chk["valid"] else 52.0
		var slots := compute_slots(maxi(g.alive_count(), 1), target_pt, heading, g.formation, cw, nav if chk["valid"] else null)
		out.append({
			"group": g,
			"valid": chk["valid"],
			"reason": chk["reason"],
			"anchor": target_pt,
			"path": chk["path"],
			"slots": slots,
			"heading": heading,
		})
	return out

## O(local cells) deterministic separation using SpatialGrid2D (checks only 1-4 overlapping cells!).
static func separation_force_grid(my_pos: Vector2, my_goal: Vector2, my_side: String, units: Array, my_idx: int, grid: SpatialGrid2D) -> Vector2:
	var push := Vector2.ZERO
	var gx := my_goal.x - my_pos.x
	var gy := my_goal.y - my_pos.y
	var gl2 := gx * gx + gy * gy
	var has_ddir := gl2 > 1.0
	var ddx := 0.0
	var ddy := 0.0
	if has_ddir:
		var inv_gl := 1.0 / sqrt(gl2)
		ddx = gx * inv_gl
		ddy = gy * inv_gl
	var max_r := 11.5
	var cx0 := clampi(int((my_pos.x - max_r) * SpatialGrid2D.INV_CELL), 0, SpatialGrid2D.GRID_W - 1)
	var cx1 := clampi(int((my_pos.x + max_r) * SpatialGrid2D.INV_CELL), 0, SpatialGrid2D.GRID_W - 1)
	var cy0 := clampi(int((my_pos.y - max_r) * SpatialGrid2D.INV_CELL), 0, SpatialGrid2D.GRID_H - 1)
	var cy1 := clampi(int((my_pos.y + max_r) * SpatialGrid2D.INV_CELL), 0, SpatialGrid2D.GRID_H - 1)
	var tan_sign := 1.0 if (my_idx & 1) == 0 else -1.0
	var heads := grid.all_head
	var nexts := grid.all_next
	for cy in range(cy0, cy1 + 1):
		var row := cy * SpatialGrid2D.GRID_W
		for cx in range(cx0, cx1 + 1):
			var i := heads[row + cx]
			while i != -1:
				if i != my_idx:
					var o = units[i]
					var dx: float = my_pos.x - o.pos.x
					var dy: float = my_pos.y - o.pos.y
					var d2 := dx * dx + dy * dy
					var r := PERSONAL_RADIUS if o.side == my_side else 11.5
					if d2 < r * r and d2 >= 0.0004:
						var dist := sqrt(d2)
						var inv_d := 1.0 / dist
						var rx := dx * inv_d
						var ry := dy * inv_d
						var strength := (r - dist) * 2.4 + maxf(0.0, 6.0 - dist) * 3.8
						push.x += rx * strength
						push.y += ry * strength
						if has_ddir and (ddx * (-rx) + ddy * (-ry)) > 0.45:
							var ts := strength * 0.45 * tan_sign
							push.x += (-ry) * ts
							push.y += rx * ts
				i = nexts[i]
	return push

static func separation_force(my_pos: Vector2, my_goal: Vector2, my_side: String, units: Array, my_idx: int) -> Vector2:
	var push := Vector2.ZERO
	var ddir := (my_goal - my_pos).normalized() if my_goal.distance_to(my_pos) > 1.0 else Vector2.ZERO
	for i in units.size():
		if i == my_idx: continue
		var o = units[i]
		if not o.alive or o.extracted: continue
		var diff: Vector2 = my_pos - o.pos
		var d2 := diff.length_squared()
		var r := PERSONAL_RADIUS if o.side == my_side else 11.5
		if d2 >= r * r or d2 < 0.0004: continue
		var dist := sqrt(d2)
		var radial := diff / dist
		var strength := (r - dist) * 2.4 + maxf(0.0, 6.0 - dist) * 3.8
		push += radial * strength
		if ddir != Vector2.ZERO and ddir.dot(-radial) > 0.45:
			var tangent := Vector2(-radial.y, radial.x) * (1.0 if (my_idx % 2 == 0) else -1.0)
			push += tangent * strength * 0.45
	return push
