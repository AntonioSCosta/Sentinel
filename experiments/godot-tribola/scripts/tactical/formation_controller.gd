class_name FormationController
extends RefCounted
## Collective movement, formation layout, corridor adaptation, arrival reorganization,
## Viriato escort positioning, and anti-overlap steering for 5-fighter tactical groups.

const SLOT_SPACE_X := 1.75
const SLOT_SPACE_Z := 1.70
const GROUP_LINE_SPACING := 7.2
const PERSONAL_RADIUS := 0.92
const REORG_SETTLE_DIST := 0.72
const REORG_MAX_SEC := 7.5

## Computes local offsets for `n` fighters (default 5) given formation type and corridor squeeze (0 open -> 1 narrow).
## Returns offsets in local space where +Y is forward and +X is right.
static func local_offsets(n: int, formation: int, squeeze := 0.0) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var lat_k := lerpf(1.0, 0.28, clampf(squeeze, 0.0, 1.0))
	var file_k := clampf(squeeze, 0.0, 1.0)
	for i in n:
		var jitter := Vector2(sin(float(i) * 2.17) * 0.14, cos(float(i) * 3.11) * 0.12) * (1.0 - 0.6 * file_k)
		var open_off := Vector2.ZERO
		match formation:
			TacticalTypes.FormationType.WEDGE:
				# 1 point, 2 mid-flanks, 2 rear-flanks
				var wedge_pts := [
					Vector2(0.0, 1.45),
					Vector2(-1.45, 0.2),
					Vector2(1.45, 0.2),
					Vector2(-2.35, -1.15),
					Vector2(2.35, -1.15),
				]
				open_off = wedge_pts[i] if i < wedge_pts.size() else Vector2(float((i % 2) * 2 - 1) * 1.5, -float(i / 2) * 1.4)
			TacticalTypes.FormationType.COLUMN:
				var col_pts := [
					Vector2(0.0, 1.3),
					Vector2(-0.85, 0.1),
					Vector2(0.85, -0.35),
					Vector2(-0.85, -1.55),
					Vector2(0.85, -2.0),
				]
				open_off = col_pts[i] if i < col_pts.size() else Vector2(float((i % 2) * 2 - 1) * 0.85, -float(i / 2) * 1.4)
			_:
				# Default LINE: natural loose 3-front, 2-staggered-rear Lusitanian crescent
				var line_pts := [
					Vector2(-SLOT_SPACE_X, 0.65),
					Vector2(0.0, 0.95),
					Vector2(SLOT_SPACE_X, 0.65),
					Vector2(-SLOT_SPACE_X * 0.58, -SLOT_SPACE_Z * 0.62),
					Vector2(SLOT_SPACE_X * 0.58, -SLOT_SPACE_Z * 0.62),
				]
				open_off = line_pts[i] if i < line_pts.size() else Vector2(float(i - n * 0.5) * 1.5, -1.2)
		# Column shape used when squeezing through narrow corridors
		var col_narrow := Vector2(float((i % 2) * 2 - 1) * 0.42, 0.8 - float(i) * 1.35)
		var p := open_off.lerp(col_narrow, file_k)
		p.x *= lat_k
		out.append(p + jitter)
	return out

## World-space slot positions for `n` fighters around `anchor`, facing `heading`, adapted to `corridor_width` and `nav`.
static func compute_slots(n: int, anchor: Vector2, heading: float, formation: int, corridor_width: float, nav: TacticalNavigation) -> PackedVector2Array:
	var fwd := Vector2(sin(heading), cos(heading))
	var right := Vector2(fwd.y, -fwd.x)
	var squeeze := clampf((6.2 - corridor_width) / 4.2, 0.0, 1.0)
	var locs := local_offsets(n, formation, squeeze)
	var slots := PackedVector2Array()
	for i in n:
		var world_p := anchor + right * locs[i].x + fwd * locs[i].y
		if nav != null:
			world_p = nav.project_passable(world_p, anchor)
		slots.append(world_p)
	return slots

## Arranges 1..N selected groups side-by-side in a coherent battle line around `anchor`, facing `heading`.
## Returns Array of {group: GroupState, valid: bool, reason: String, anchor: Vector2, path: PackedVector2Array, slots: PackedVector2Array}.
static func layout_multi_group(groups: Array, anchor: Vector2, heading: float, nav: TacticalNavigation) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var n := groups.size()
	if n == 0:
		return out
	var fwd := Vector2(sin(heading), cos(heading))
	var right := Vector2(fwd.y, -fwd.x)
	for idx in n:
		var g: GroupState = groups[idx]
		var lateral := (float(idx) - float(n - 1) * 0.5) * GROUP_LINE_SPACING
		var desired := anchor + right * lateral
		var chk := nav.validate_destination(g.centroid(), desired)
		if not chk["valid"] and n > 1:
			# Try shifting slightly inward/forward if a flank falls on a rock/cliff
			for alt_off: Vector2 in [Vector2(0, 2.5), Vector2(0, -2.5), right * (-lateral * 0.45), right * (-lateral * 0.85)]:
				var alt_pos: Vector2 = desired + alt_off
				var alt_chk := nav.validate_destination(g.centroid(), alt_pos)
				if alt_chk["valid"]:
					chk = alt_chk
					break
		var target_pt: Vector2 = chk["point"] if chk["valid"] else desired
		var cw := nav.corridor_width_at(target_pt, heading) if chk["valid"] else 7.0
		var form := TacticalTypes.FormationType.COLUMN if g.phase == TacticalTypes.GroupPhase.RETREATING else g.formation
		var slots := compute_slots(maxi(g.count(), 1), target_pt, heading, form, cw, nav if chk["valid"] else null)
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

## Computes escort anchor point and facing for a group following Viriato (never blocking the behind-shoulder 3rd-person camera).
static func follow_anchor_for(group_slot_idx: int, total_following: int, viriato_pos: Vector2, viriato_yaw: float, nav: TacticalNavigation) -> Dictionary:
	var fwd := Vector2(sin(viriato_yaw), cos(viriato_yaw))
	var right := Vector2(fwd.y, -fwd.x)
	var rel := Vector2.ZERO
	if total_following <= 1:
		rel = right * 4.2 + fwd * 1.4
	elif total_following == 2:
		rel = (right * (-4.5 if group_slot_idx == 0 else 4.5)) + fwd * 1.5
	else:
		match group_slot_idx % 3:
			0: rel = -right * 4.8 + fwd * 1.4
			1: rel = right * 4.8 + fwd * 1.4
			_: rel = -fwd * 5.2 + right * 2.2   # offset from dead-center camera boom
	var desired := viriato_pos + rel
	if nav != null:
		desired = nav.project_passable(desired, viriato_pos)
	return {"anchor": desired, "heading": viriato_yaw}

## Advances one group's leader, corridor adaptation, arrival reorganization, and fighter goals.
static func step_group(g: GroupState, dt: float, nav: TacticalNavigation, viriato_pos: Vector2, viriato_yaw: float, follow_idx: int, total_following: int) -> void:
	var al := g.active_members()
	if al.is_empty():
		return

	# Update follow target dynamically
	if g.phase == TacticalTypes.GroupPhase.FOLLOWING:
		var fa := follow_anchor_for(follow_idx, total_following, viriato_pos, viriato_yaw, nav)
		var f_anchor: Vector2 = fa["anchor"]
		var d_lead := g.leader_pos.distance_to(f_anchor)
		if d_lead > 1.2:
			if not nav.clear_line(g.leader_pos, f_anchor):
				if g.path.is_empty() or g.path_index >= g.path.size() or g.path[g.path.size() - 1].distance_to(f_anchor) > 3.5:
					var p := nav.find_path_checked(g.centroid(), f_anchor)
					if not p.is_empty():
						g.leader_pos = g.centroid()
						g.set_path(p)
			else:
				g.set_path(PackedVector2Array([f_anchor]))
			_advance_along_path(g, dt, nav, false)
		else:
			g.heading = lerp_angle(g.heading, float(fa["heading"]), 1.0 - exp(-dt * 4.5))
		g.corridor_width = nav.corridor_width_at(g.leader_pos, g.heading)
		_assign_fighter_goals(g, al, nav)
		return

	# Moving / Retreating along path
	if g.phase == TacticalTypes.GroupPhase.MOVING or g.phase == TacticalTypes.GroupPhase.RETREATING:
		var finished := _advance_along_path(g, dt, nav, true)
		g.corridor_width = nav.corridor_width_at(g.leader_pos, g.heading)
		if finished:
			g.phase = TacticalTypes.GroupPhase.REORGANIZING
			g.reorg_timer = 0.0
			g.has_destination = true
		_assign_fighter_goals(g, al, nav)
		return

	# Reorganizing upon arrival: smoothly turn to commanded facing and settle into formation
	if g.phase == TacticalTypes.GroupPhase.REORGANIZING:
		g.reorg_timer += dt
		g.corridor_width = nav.corridor_width_at(g.leader_pos, g.target_heading)
		g.heading = lerp_angle(g.heading, g.target_heading, 1.0 - exp(-dt * 5.0))
		_assign_fighter_goals(g, al, nav)
		var max_err := 0.0
		var slots := compute_slots(al.size(), g.leader_pos, g.target_heading, g.formation, g.corridor_width, nav)
		for k in al.size():
			max_err = maxf(max_err, g.member_pos(al[k]).distance_to(slots[k]))
		var ang_err := absf(angle_difference(g.heading, g.target_heading))
		if (max_err < REORG_SETTLE_DIST and ang_err < 0.16) or g.reorg_timer >= REORG_MAX_SEC:
			g.heading = g.target_heading
			var next_ord := g.order_queue.advance()
			if not next_ord.is_empty():
				_apply_next_order(g, next_ord, nav)
			else:
				g.phase = TacticalTypes.GroupPhase.IDLE_HOLD
				g.has_destination = false
		return

	# Holding position: gently turn to target_heading and maintain passable slots
	if g.phase == TacticalTypes.GroupPhase.IDLE_HOLD:
		g.corridor_width = nav.corridor_width_at(g.leader_pos, g.heading)
		g.heading = lerp_angle(g.heading, g.target_heading, 1.0 - exp(-dt * 4.0))
		_assign_fighter_goals(g, al, nav)

static func _apply_next_order(g: GroupState, ord: Dictionary, nav: TacticalNavigation) -> void:
	var ot := int(ord.get("type", TacticalTypes.OrderType.HOLD))
	var t_pos: Vector2 = ord.get("target_pos", g.centroid())
	var t_head: float = ord.get("target_heading", NAN)
	match ot:
		TacticalTypes.OrderType.HOLD:
			g.phase = TacticalTypes.GroupPhase.IDLE_HOLD
			g.has_destination = false
			if not is_nan(t_head):
				g.target_heading = t_head
		TacticalTypes.OrderType.FOLLOW:
			g.phase = TacticalTypes.GroupPhase.FOLLOWING
			g.has_destination = false
		TacticalTypes.OrderType.MOVE, TacticalTypes.OrderType.RETREAT:
			var chk := nav.validate_destination(g.centroid(), t_pos)
			if chk["valid"]:
				g.leader_pos = g.centroid()
				g.destination = chk["point"]
				g.has_destination = true
				g.set_path(chk["path"])
				var d_vec := g.destination - g.leader_pos
				g.target_heading = t_head if not is_nan(t_head) else (atan2(d_vec.x, d_vec.y) if d_vec.length() > 0.3 else g.heading)
				g.explicit_heading = not is_nan(t_head)
				g.phase = TacticalTypes.GroupPhase.RETREATING if ot == TacticalTypes.OrderType.RETREAT else TacticalTypes.GroupPhase.MOVING
			else:
				g.phase = TacticalTypes.GroupPhase.IDLE_HOLD
				g.has_destination = false

## Advances `leader_pos` along `path` with cohesion pacing; returns true when path ends.
static func _advance_along_path(g: GroupState, dt: float, nav: TacticalNavigation, pace_stragglers: bool) -> bool:
	if g.path_index >= g.path.size():
		return true
	var al := g.active_members()
	var wait_factor := 1.0
	if pace_stragglers and not al.is_empty():
		var nearest := INF
		var avg_lag := 0.0
		var slots := compute_slots(al.size(), g.leader_pos, g.heading, g.formation, g.corridor_width, nav)
		for k in al.size():
			var mp := g.member_pos(al[k])
			nearest = minf(nearest, mp.distance_to(g.leader_pos))
			avg_lag += mp.distance_to(slots[k])
		avg_lag /= float(al.size())
		if g.corridor_width < 3.4:
			if nearest > 5.5:
				wait_factor = 0.25
			elif nearest > 3.5:
				wait_factor = 0.65
		else:
			if nearest > 6.5 or avg_lag > 5.2:
				wait_factor = 0.25
			elif avg_lag > 3.2:
				wait_factor = 0.55
			elif avg_lag > 2.0:
				wait_factor = 0.82
	var sp := g.current_speed() * nav.speed_factor(g.leader_pos) * wait_factor
	var target := g.path[g.path_index]
	var to := target - g.leader_pos
	var d := to.length()
	if d < 0.42:
		g.path_index += 1
		if g.path_index >= g.path.size():
			g.leader_pos = target
			return true
		return false
	var step := minf(sp * dt, d)
	g.leader_pos += (to / d) * step
	g.record_crumb(g.leader_pos)
	var move_yaw := atan2(to.x, to.y)
	g.heading = lerp_angle(g.heading, move_yaw, 1.0 - exp(-dt * 4.5))
	return false

## Assigns each living fighter either a passable slot or breadcrumb trail when passing through a tight bottleneck.
static func _assign_fighter_goals(g: GroupState, al: Array, nav: TacticalNavigation) -> void:
	var form := TacticalTypes.FormationType.COLUMN if g.phase == TacticalTypes.GroupPhase.RETREATING else g.formation
	var use_trail := (g.phase == TacticalTypes.GroupPhase.MOVING or g.phase == TacticalTypes.GroupPhase.RETREATING) and g.corridor_width < 3.4
	var slots := compute_slots(al.size(), g.leader_pos, g.heading, form, g.corridor_width, nav)
	var running := g.is_running()
	for k in al.size():
		var u = al[k]
		var goal := slots[k]
		if use_trail and k > 0:
			var c_pt := g.crumb_behind(k)
			var lateral := Vector2(cos(g.heading), -sin(g.heading)) * (0.38 if k % 2 == 0 else -0.38)
			goal = nav.project_passable(c_pt + lateral, c_pt)
		if u is Object and u.has_method("set_tactical_goal"):
			u.set_tactical_goal(goal, g.heading, running, g.phase == TacticalTypes.GroupPhase.IDLE_HOLD)
		elif u is Dictionary:
			u["goal"] = goal

## Computes smooth separation + tangent slide vector for a single fighter among all active fighters.
static func separation_force(my_pos: Vector2, my_goal: Vector2, all_positions: Array, my_idx: int) -> Vector2:
	var push := Vector2.ZERO
	var desired_dir := (my_goal - my_pos).normalized() if my_goal.distance_to(my_pos) > 0.1 else Vector2.ZERO
	for i in all_positions.size():
		if i == my_idx:
			continue
		var other: Vector2 = all_positions[i]
		var diff := my_pos - other
		var dist := diff.length()
		if dist < PERSONAL_RADIUS and dist > 0.001:
			var strength := (PERSONAL_RADIUS - dist) * 2.2 + maxf(0.0, 0.55 - dist) * 3.5
			var radial := diff / dist
			push += radial * strength
			# Gentle lateral step-aside so units moving head-on or toward the same gap don't stall against each other
			if desired_dir != Vector2.ZERO and desired_dir.dot(-radial) > 0.45:
				var tangent := Vector2(-radial.y, radial.x) * (1.0 if (my_idx % 2 == 0) else -1.0)
				push += tangent * strength * 0.45
	return push
