extends SceneTree
## Regression for explicit ambush discipline in both control modes, independent of terrain/traps.
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print(("[PASS] " if ok else "[FAIL] ") + label)

func _initialize() -> void:
	var map := EaglesRoadMap.new()
	var sim := HybridSim.new(map, Nav2D.new(map))
	for mode in [HybridSim.ControlMode.MODE_A_TACTICAL, HybridSim.ControlMode.MODE_B_HYBRID]:
		sim.start_skirmish(mode, 147)
		map.kind.fill(EaglesRoadMap.TileKind.GRASS)
		map.cost.fill(1.0)
		map.cover.fill(0.0)
		map.elev.fill(0)
		map.reach.fill(1)
		var slingers := sim.lus_squads[2]
		var blades := sim.lus_squads[0]
		var sling := slingers.members[0]
		var enemy := sim.rom_squads[0].members[0]
		for f in sim.fighters:
			f.pos = Vector2(900, 520)
		for i in slingers.members.size():
			slingers.members[i].pos = Vector2(260, 260 + 24 * i)
		for i in blades.members.size():
			blades.members[i].pos = Vector2(150, 260 + 24 * i)
		enemy.pos = sling.pos + Vector2(100, 0)
		var label := "Mode A: " if mode == HybridSim.ControlMode.MODE_A_TACTICAL else "Mode B: "
		check(not slingers.ambush_hold and not sim.cmd_toggle_ambush([sim.hero_squad]), label + "normal default; direct hero never affected")
		sling.throw_windup_t = 0.1
		sling.throwing = true
		sling.throw_target = enemy
		slingers.order = "attack"
		slingers.target_squad = enemy.group
		slingers.path = PackedVector2Array([enemy.pos])
		check(sim.cmd_toggle_ambush([slingers]) and slingers.ambush_hold and not blades.ambush_hold, label + "only selected squad holds")
		check(slingers.order == "defend" and slingers.path.is_empty() and slingers.target_squad == null and sling.throw_windup_t == 0.0 and not sling.throwing, label + "cancels old pursuit and unreleased throw")
		var ammo := sling.ammo
		sim._step_squad(slingers, HybridSim.FIXED_DT)
		check(sling.target == null and not sling.running, label + "does not pursue distant enemy")
		# Force a distant target to check the attack layer as well as target choice.
		sling.target = enemy
		sim._try_start_ai_attack(sling)
		sim._release_ai_throw(sling)
		check(sling.throw_windup_t == 0.0 and sling.ammo == ammo and sim.projectiles.is_empty(), label + "never releases ranged fire while holding")
		# A Roman in immediate contact can still be attacked in melee.
		enemy.pos = sling.pos + Vector2(25, 0)
		enemy.cohesion = 0.0
		sim._step_squad(slingers, HybridSim.FIXED_DT)
		sim._try_start_ai_attack(sling)
		check(sling.target == enemy and sling.windup_t > 0.0 and sling.throw_windup_t == 0.0, label + "self-defends only in melee range")
		enemy.pos = Vector2(510, 300)
		var dest := Vector2(310, 350)
		check(sim.cmd_move_or_defend([slingers], dest, 0.0, true) and slingers.ambush_hold, label + "explicit relocation preserves stance")
		check(sim.cmd_toggle_ambush([slingers, blades]) and slingers.ambush_hold and blades.ambush_hold, label + "mixed selection holds all")
		check(sim.cmd_toggle_ambush([slingers, blades]) and not slingers.ambush_hold and not blades.ambush_hold, label + "second toggle releases all")
		sim.cmd_toggle_ambush([slingers])
		check(sim.cmd_attack_nearest([slingers]) and not slingers.ambush_hold and slingers.order == "attack", label + "attack explicitly releases ambush")
		sling.target = enemy
		enemy.pos = sling.pos + Vector2(100, 0)
		sling.cooldown_t = 0.0
		sling.windup_t = 0.0
		sim._try_start_ai_attack(sling)
		check(sling.throw_windup_t > 0.0, label + "released slingers can fire")
		sim.cmd_toggle_ambush([slingers])
		sim.cmd_follow_hero([slingers])
		check(not slingers.ambush_hold and slingers.order == "follow", label + "follow releases ambush")
		sim.cmd_toggle_ambush([slingers])
		sim.cmd_retreat([slingers])
		check(not slingers.ambush_hold and slingers.order == "retreat", label + "retreat still supersedes ambush")
	# Real simulation ticks, not only isolated controller calls. A waiting
	# slinger squad must keep all ammunition while the Romans advance.
	sim.start_skirmish(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	var waiting := sim.lus_squads[2]
	var total_ammo := 0
	for m in waiting.members: total_ammo += m.ammo
	sim.cmd_toggle_ambush([waiting])
	for _tick in 180:
		sim.step()
	var after_ammo := 0
	for m in waiting.members: after_ammo += m.ammo
	check(after_ammo == total_ammo and waiting.ambush_hold and sim.tick_count == 180, "Live battle: waiting slingers conserve all ammunition for three seconds")
	sim.start_skirmish(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	check(not sim.lus_squads[2].ambush_hold, "Replay resets the stance")
	sim.dispose()
	print("=== Ambush hold: %d checks, %d failed ===" % [checks, failures])
	quit(1 if failures else 0)
