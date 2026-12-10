class_name AIController
extends AgentController
## Soldier AI inside a squad: keep a formation slot, fight the nearest foe when engaged, follow squad orders
## (move, march, hold, attack, retreat, pry a boulder, take cargo).

func think(a: Agent, dt: float) -> void:
	if a.match_ref != null and a.match_ref.combat_mode == Match.COMBAT_MODE_CORE_CP5 and a.combat != null:
		_think_core(a, dt)
		return
	var sq := a.squad
	var m := a.match_ref
	a.crouch = sq.side == "lus" and sq.hidden and not a.running
	if a.disorder > 0.0:
		a.has_goal = false
		return
	match sq.order:
		"retreat":
			a.target = null
			var g := _trail(a)
			if a._stuck > 2.5 or a.slow_t > 2.5:
				# wedged against rock: find the way from here (the leader's path was drawn from the band's centre)
				var way := m.nav.find_path(a.p2(), sq.exit_point)
				for q in way:
					if q.distance_to(a.p2()) > 1.5: g = q; break
			a.set_goal(g, true)   # in file behind the leader, along the path to the edge
			if not m.on_field(a.p2()): a.leave()
			return
		"pry":
			if sq.target_obj != null and a == sq.worker():
				var sp: Vector2 = (sq.target_obj as Boulder).stand_point()
				a.set_goal(sp if a.p2().distance_to(sp) < 4.0 or sq.path_i >= sq.path.size() else sq.leader, false)
				return
		"take":
			if sq.target_obj != null and sq.detour and not a.carrying:
				a.set_goal(_trail(a), true)   # around the rock first, in file behind the leader
				return
			if sq.target_obj != null:
				var c: Vector2 = (sq.target_obj as Cart).p2()
				if a.carrying: a.set_goal(sq.slot(a.index), false)
				else: a.set_goal(c + Vector2.from_angle(a.index * 1.3) * 1.6, sq.running)
				var close := m.nearest_enemy(a, 2.4)
				if close != null: _fight(a, close)
				return
		"follow":
			var hero := sq.follow_hero
			if hero != null and hero.alive and not hero.gone and a != hero:
				var near := m.nearest_enemy(a, 5.0)
				if near != null and not sq.hidden:
					_fight(a, near)   # a Roman within five metres: each man fights as anywhere else
					return
				a.target = null
				var spot := _follow_spot(a, hero)
				a.set_goal(spot, hero.speed_now > 2.8 or a.p2().distance_to(spot) > 4.0)
				return
		"attack":
			var foe := m.nearest_enemy(a, 2.8)   # whoever is already at sword's length comes first
			if foe == null: foe = a.target if a.target != null and a.target.alive and not a.target.gone else null
			if foe == null or a.p2().distance_to(foe.p2()) > 6.0:
				foe = m.nearest_enemy(a, 60.0, sq.target_squad)
			if foe != null and a.side == "rom" and absf(foe.position.z - m.valley.road_z(foe.position.x)) > (38.0 if foe == a.target else 34.0):
				foe = null   # Romans do not follow into the scrub (a man already on him goes 4 m further: no dithering at the edge)
			if foe != null and sq.detour and a.p2().distance_to(foe.p2()) > 3.0:
				a.target = null
				a.set_goal(_trail(a), true)   # no straight way: in file behind the leader, along its path
				return
			if foe != null:
				_fight(a, foe)
				return
	# formation keeping (move, march, hold, guard), defending itself when an enemy is in its face
	a.set_goal(sq.walk_slot(a.index, m.nav), sq.running)
	if not sq.hidden:
		var close := m.nearest_enemy(a, 2.6 if not a.ranged else 26.0)
		if close != null and (sq.order != "move" or a.ranged):
			if a.ranged: _throw(a, close)
			else: _fight(a, close)
			return
	a.target = null

## On a detour the men walk in file behind the leader (a spread formation would push them into the rock).
func _trail(a: Agent) -> Vector2:
	var sq := a.squad
	var k := sq.alive_members().find(a)
	return sq.leader if k <= 0 else sq.crumb(k)

func _fight(a: Agent, foe: Agent) -> void:
	if a.ranged:
		_throw(a, foe); return
	# keep the man he is already fighting unless another is much closer: switching every frame to whoever is nearest
	# made soldiers turn back and forth in a crowd
	var cur := a.target
	if cur != null and cur != foe and cur.alive and not cur.gone and not (a.side == "rom" and cur.squad.hidden):
		var dc := a.p2().distance_to(cur.p2())
		if dc < 3.2 and a.p2().distance_to(foe.p2()) > dc * 0.6: foe = cur
	foe = _spread(a, foe)
	a.target = foe
	var d := a.p2().distance_to(foe.p2())
	# Viriato in the player's hands is fought by two at a time, as in the browser game: the rest circle at three
	# metres and step in as one of the two falls or is knocked back
	if foe.controller is PlayerController and a.windup <= 0.0 and d < 7.0 and _on(a, foe) >= 2:
		a.target = null
		a.set_goal(foe.p2() + Vector2.from_angle((a.p2() - foe.p2()).angle() + 0.55) * 3.4, false)
		return
	if a.wield == "pole" and d < 8.0: a.draw_sword()   # the spear or pilum is let fall before the clash
	if d > 1.9:
		# each man takes his own side of the foe (left, front, right by his place in the band), so a clash reads as
		# separate duels instead of a knot of bodies on one point
		var side := float((a.index % 3) - 1) * 0.85 * clampf((8.0 - d) / 4.0, 0.0, 1.0)   # eased in from 8 to 4 m
		if a.slow_t > 3.0: side += 1.1 if a.index % 2 == 0 else -1.1   # blocked on this side for a while: go round
		var dir := (a.p2() - foe.p2()).normalized().rotated(side)
		a.set_goal(foe.p2() + dir * 1.35, d > 6.0)
	elif a.cooldown > 0.5 and d < 1.5:
		# just struck and in his face: a step back to sword's length (fighters breathe in and out, not hug)
		a.set_goal(foe.p2() + (a.p2() - foe.p2()).normalized() * 1.9, false)
	else:
		a.has_goal = false
		a.attack(foe)

func _throw(a: Agent, foe: Agent) -> void:
	if a.ammo <= 0:
		# out of javelins or stones: draw the sword and close in (before, a velite "swung" his sword from 25 m away)
		a.ranged = false
		_fight(a, foe); return
	a.target = foe
	var d := a.p2().distance_to(foe.p2())
	var threat := a.match_ref.nearest_enemy(a, 6.0)
	if threat != null and not threat.ranged:   # slingers step back from a swordsman
		a.set_goal(a.p2() + (a.p2() - threat.p2()).normalized() * 5.0, true)
	elif d > 30.0:
		a.set_goal(foe.p2() + (a.p2() - foe.p2()).normalized() * 24.0, false)
	else:
		a.has_goal = false
		a.attack(foe)

## Three friends already on a foe are enough: a fourth looks for a free enemy within a few metres instead of queuing
## behind them.
func _spread(a: Agent, foe: Agent) -> Agent:
	var m := a.match_ref
	var on := 0
	for o in m.agents:
		if o != a and o.alive and not o.gone and o.side == a.side and o.target == foe and o.p2().distance_to(foe.p2()) < 2.4: on += 1
	if on < 3 or a.p2().distance_to(foe.p2()) < 1.9: return foe
	var best := foe
	var bd := 5.0
	for e in m.agents:
		if e == foe or not e.alive or e.gone or e.side == a.side: continue
		if a.side == "rom" and e.squad.hidden: continue
		var d := a.p2().distance_to(e.p2())
		if d >= bd: continue
		var busy := 0
		for o in m.agents:
			if o.alive and not o.gone and o.side == a.side and o.target == e: busy += 1
		if busy < 3: bd = d; best = e
	return best

## Friends of `a` already within sword's length of `foe` and set on him.
func _on(a: Agent, foe: Agent) -> int:
	var n := 0
	for o in a.match_ref.agents:
		if o != a and o.alive and not o.gone and o.side == a.side and o.target == foe and o.p2().distance_to(foe.p2()) < 2.6: n += 1
	return n

## Where a man of a band following Viriato stands (T2V.1). Walking or standing: a fan ahead of him and to his sides,
## spread around the way the camera looks, so nobody stands between the camera and him. Running: two loose files on
## his back diagonals. A spot on rock, or with rock between it and him, is pulled in closer, then given up for a place
## behind him: the band squeezes through gullies and round boulders instead of holding a shape.
func _follow_spot(a: Agent, hero: Agent) -> Vector2:
	var sq := a.squad
	var nav := a.match_ref.nav
	var men := sq.alive_members()
	men.erase(hero)
	var k := maxi(men.find(a), 0)
	var h := hero.p2()
	var fwd := Vector2(sin(sq.follow_yaw), cos(sq.follow_yaw))
	var cands: Array[Vector2] = []
	# one shape walking or running (T2V.1 swapped a fan ahead for a file behind, and the men turned round together):
	# ahead of him on both sides, alternately right and left, from 25° to 65° off his heading: a loose spearhead the camera
	# sees past him (wider places put men big in the bottom corners of the view)
	var row := k / 2
	var ang := deg_to_rad(25.0 + 20.0 * float(row % 3)) * (1.0 if k % 2 == 0 else -1.0)
	var r := 3.0 + 0.6 * float(row / 3)
	var dir := fwd.rotated(-ang)
	cands.append(h + dir * r)
	cands.append(h + dir * 1.6)
	cands.append(h - fwd * (1.4 + 0.7 * float(k)) + dir * 0.8)
	for c in cands:
		if nav.passable(c.x, c.y) and nav._clear_line(h, c): return c
	return h - fwd * 1.2

func _move_intent(a: Agent, dest: Vector2, run_now: bool, crouch_now := false, stop_dist := 0.35) -> void:
	var intent := a.combat.intent
	intent.reset()
	var delta := dest - a.p2()
	var dist := delta.length()
	if dist > stop_dist:
		var dir := delta / dist
		intent.move_dir = dir
		intent.has_aim = true
		intent.aim_yaw = atan2(dir.x, dir.y)
		if crouch_now and not run_now:
			intent.gait = FighterIntent.Gait.CROUCH
		else:
			intent.gait = FighterIntent.Gait.RUN if run_now else FighterIntent.Gait.WALK
	else:
		intent.gait = FighterIntent.Gait.CROUCH if crouch_now else FighterIntent.Gait.WALK
	a.has_goal = false

func _core_fight(a: Agent, dt: float, max_range: float, prefer_sq: Squad = null) -> bool:
	var m := a.match_ref
	var prefer_ids: Dictionary = {}
	if prefer_sq != null:
		for member: Agent in prefer_sq.alive_members():
			prefer_ids[member.sim_id] = true
	var vis := Callable(m, "core_can_see")
	var opts := {
		"max_range": max_range,
		"visible_check": vis,
		"prefer_ids": prefer_ids,
		"velocity": a.vel,
		"near_boundary": m.is_near_arena_edge(a.p2()),
	}
	m.combat_ai.decide_unit(a.combat, m._core_units_cache, m.combat_weapons, m.combat_director, m.rng, dt, m.combat_difficulty, opts)
	var tid := a.combat.intent.target_id
	a.target = m.agent_by_id(tid) if tid >= 0 else null
	a.has_goal = false
	return tid >= 0

func _think_core(a: Agent, dt: float) -> void:
	var sq := a.squad
	var m := a.match_ref
	var hide_crouch := sq != null and sq.side == "lus" and sq.hidden and not a.running
	if a.combat.state.disorder_t > 0.0:
		a.combat.intent.reset()
		a.target = null
		a.has_goal = false
		return
	if sq == null:
		_core_fight(a, dt, CombatAI.VISION_RANGE_M)
		return
	match sq.order:
		"retreat":
			m.combat_ai.set_target(a.sim_id, -1, m.rng)
			a.target = null
			var g := _trail(a)
			if a._stuck > 2.5 or a.slow_t > 2.5:
				var way := m.nav.find_path(a.p2(), sq.exit_point)
				for q in way:
					if q.distance_to(a.p2()) > 1.5:
						g = q
						break
			_move_intent(a, g, true, false, 0.2)
			if not m.on_field(a.p2()):
				a.leave()
			return
		"pry":
			if sq.target_obj != null and a == sq.worker():
				m.combat_ai.set_target(a.sim_id, -1, m.rng)
				var sp: Vector2 = (sq.target_obj as Boulder).stand_point()
				_move_intent(a, sp if a.p2().distance_to(sp) < 4.0 or sq.path_i >= sq.path.size() else sq.leader, false, hide_crouch)
				return
		"take":
			if sq.target_obj != null and sq.detour and not a.carrying:
				_move_intent(a, _trail(a), true)
				return
			if sq.target_obj != null:
				if _core_fight(a, dt, 2.8):
					return
				var c: Vector2 = (sq.target_obj as Cart).p2()
				var dest := sq.slot(a.index) if a.carrying else c + Vector2.from_angle(a.index * 1.3) * 1.6
				_move_intent(a, dest, sq.running and not a.carrying)
				return
		"follow":
			var hero := sq.follow_hero
			if hero != null and hero.alive and not hero.gone and a != hero:
				if not sq.hidden and _core_fight(a, dt, 6.5):
					return
				m.combat_ai.set_target(a.sim_id, -1, m.rng)
				a.target = null
				var spot := _follow_spot(a, hero)
				var run_follow := hero.speed_now > 2.6 or a.p2().distance_to(spot) > 4.0
				_move_intent(a, spot, run_follow, hero.crouch, 0.45)
				return
		"attack":
			var near_r := 3.5
			if sq.detour:
				if _core_fight(a, dt, near_r, sq.target_squad):
					return
				a.target = null
				_move_intent(a, _trail(a), true)
				return
			if _core_fight(a, dt, 60.0, sq.target_squad):
				return
	if not sq.hidden:
		var w: WeaponProfile = m.combat_weapons.get(a.combat.state.active_weapon_id) as WeaponProfile
		var is_ranged := w != null and w.is_ranged and a.combat.state.ammo > 0
		var react_r := w.ranged_max_range if is_ranged else 3.8
		if (sq.order != "move" or is_ranged) and _core_fight(a, dt, react_r):
			return
	m.combat_ai.set_target(a.sim_id, -1, m.rng)
	a.target = null
	var slot_dest := sq.walk_slot(a.index, m.nav)
	_move_intent(a, slot_dest, sq.running or (not hide_crouch and a.p2().distance_to(slot_dest) > 4.0), hide_crouch)

