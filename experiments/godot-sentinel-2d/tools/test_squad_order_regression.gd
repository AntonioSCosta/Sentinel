extends SceneTree
## Isolated, deterministic checks for squad orders and locomotion.
var failures := 0

func check(ok: bool, label: String) -> void:
	print(("[PASS] " if ok else "[FAIL] ") + label)
	if not ok:
		failures += 1

func _initialize() -> void:
	var map := EaglesRoadMap.new()
	var nav := Nav2D.new(map)
	var sim := HybridSim.new(map, nav)
	check(sim.start_skirmish(HybridSim.ControlMode.MODE_B_HYBRID, 147).get("ok", false), "Native O Vau validates")
	# Flat test arena keeps the assertions about commands independent of map geometry.
	map.cost.fill(1.0)
	map.kind.fill(EaglesRoadMap.TileKind.GRASS)
	map.cover.fill(0.0)
	map.elev.fill(0)
	map.reach.fill(1)
	sim.cart = null
	var wolves := sim.lus_squads[0]
	wolves.name = "Wolves"
	wolves.formation = Formation2D.FormationType.COLUMN
	wolves.anchor = Vector2(220, 320)
	var slots := sim._compute_spaced_slots(wolves.members.size(), wolves.anchor, 0.0, wolves.formation)
	for i in wolves.members.size():
		wolves.members[i].pos = slots[i]
		wolves.members[i].vel = Vector2.ZERO
	for f in sim.fighters:
		if f.side == "rom":
			f.pos = Vector2(790, 300 + 24 * (f.id % 5))
			f.group.anchor = f.pos
		elif f.group != wolves and not f.is_hero:
			f.pos = Vector2(100, 100 + 22 * f.id)
			f.group.anchor = f.pos
	sim.hero.pos = Vector2(100, 320)
	sim.input_move = Vector2.ZERO
	sim.input_aim_world = Vector2(40, 320)
	sim.select_squad_key(wolves.key, false)
	sim.select_squad_key(5, false)
	check(sim.selected_squads() == [wolves], "Unused squad key preserves Wolves selection")
	var issued := {}
	sim.order_issued.connect(func(ev: Dictionary): issued.merge(ev, true))
	var before: Array[Vector2] = []
	for f in wolves.members:
		before.append(f.pos)
	var hero_before := sim.hero.pos
	# Nearest attack uses squad position, not hero's opposite aim.
	var ok: bool = sim.cmd_attack_nearest(sim.selected_squads())
	check(ok and wolves.order == "attack" and issued.get("squad_ids", []) == [wolves.id], "Attack acknowledges Wolves only")
	check(not sim.hero_squad.selected and sim.lus_squads[1].order != "attack", "Hero and unselected squad excluded")
	for i in 180:
		sim.step()
	var marched := true
	for i in wolves.members.size():
		marched = marched and wolves.members[i].pos.x > before[i].x + 80.0
	check(marched, "All four Wolves advance toward a distant target")
	check(sim.hero.pos.distance_to(hero_before) < 1.0, "Mode B hero remains in direct control")
	# Move away from the enemy. Even if the target is nearby, locomotion faces travel.
	var retreat_from := wolves.centroid()
	check(sim.cmd_move_or_defend([wolves], retreat_from - Vector2(125, 0), NAN, true), "Move to hold position accepted")
	for i in 90:
		sim.step()
	check(wolves.centroid().x < retreat_from.x - 35.0, "Hold order moves the formation")
	var faces := true
	var left_movers := 0
	for f in wolves.members:
		if f.vel.x < -5.0 and not f.blocking and f.windup_t <= 0.0 and f.strike_anim_t <= 0.0:
			left_movers += 1
			faces = faces and f.facing_left
	check(faces and left_movers > 0, "Leftward marching sprites face left")
	sim.cmd_retreat([wolves])
	sim.cmd_follow_hero([wolves])
	check(wolves.order == "follow" and wolves.path.is_empty() and wolves.members.all(func(f): return f.flee_path.is_empty() and not f.retreating), "Follow supersedes retreat without stale routes")
	sim.dispose()
	quit(1 if failures else 0)
