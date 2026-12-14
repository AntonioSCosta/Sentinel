extends SceneTree
## Automated functional verification & visual capture for SENTINEL Hybrid Combat Experiment.
## Strictly tests mechanics, anti-blobbing, tactical commands, interactions, and win/loss reachability.
## Does NOT evaluate or declare which mode (A or B) is more fun — that is exclusively for human playtesting.

var _fails := 0
var _passes := 0

func _check(cond: bool, label: String, detail := "") -> void:
	if cond:
		_passes += 1
		print("  [PASS] %s%s" % [label, (" — " + detail) if detail != "" else ""])
	else:
		_fails += 1
		print("  [FAIL] %s%s" % [label, (" — " + detail) if detail != "" else ""])

func _initialize() -> void:
	var capture_mode := "--capture" in OS.get_cmdline_user_args()
	if capture_mode:
		await _run_visual_captures()
	else:
		_run_headless_tests()
	quit(0 if _fails == 0 else 1)

func _run_headless_tests() -> void:
	print("=== SENTINEL Hybrid Combat — Functional Verification ===")
	var map := EaglesRoadMap.new()
	var nav := Nav2D.new(map)
	var sim := HybridSim.new(map, nav)

	# 1. Roster & scenario setup
	sim.start_skirmish(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	var lus_n := 0; var rom_n := 0; var off_n := 0
	for f in sim.fighters:
		if f.side == "lus": lus_n += 1
		else:
			rom_n += 1
			if f.is_officer: off_n += 1
	_check(lus_n == 13 and sim.lus_squads.size() == 3, "Lusitanian roster", "Viriato + 12 in 3 squads of 4")
	_check(rom_n == 20 and sim.rom_squads.size() == 4 and off_n == 1, "Roman roster", "20 Romans in 4 squads + Centurion")
	_check(sim.cart != null and sim.objects.size() == 4, "Cart & 4 interactive world objects spawned")

	# 2. Mode B Direct Movement, Sprint & Dodge
	var p0 := sim.hero.pos
	sim.input_move = Vector2(1.0, 0.0)
	sim.input_sprint = true
	sim.input_aim_world = p0 + Vector2(100, 0)
	for _i in 30: sim.step()
	var moved := p0.distance_to(sim.hero.pos)
	_check(moved > 40.0 and sim.hero.stamina < 99.0, "Direct WASD + Sprint", "moved=%.1fpx sta=%.1f" % [moved, sim.hero.stamina])
	sim.input_sprint = false
	sim.queue_hero_dodge()
	sim.step()
	_check(sim.hero.dodge_t > 0.0, "Direct Dodge step triggered")
	for _i in 25: sim.step()

	# 3. Falcata 3-hit combo & Spear swap (clean isolated 1v1 checks; keep distant squad alive so battle stays active)
	sim.start_skirmish(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	var dummy_rom: HybridSim.Fighter = sim.rom_squads[3].members[0]
	for other in sim.fighters:
		if other.side == "rom" and other != dummy_rom and other.group != sim.rom_squads[2]: other.alive = false
	sim.hero.pos = nav.project_passable(dummy_rom.pos + Vector2(-26, 0), dummy_rom.pos)
	sim.input_move = Vector2.ZERO
	var hp_before := dummy_rom.hp
	var steps_seen: Array[int] = []
	for hit_i in 3:
		sim.input_aim_world = dummy_rom.pos
		sim.queue_hero_attack()
		for _t in 32:
			sim.input_aim_world = dummy_rom.pos
			sim.step()
		steps_seen.append(sim.hero.combo_step)
	_check(dummy_rom.hp < hp_before and steps_seen == [1, 2, 0], "Falcata 3-hit combo hits & cycles", "hp %.0f->%.0f steps=%s" % [hp_before, dummy_rom.hp, str(steps_seen)])

	sim.start_skirmish(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	var w := sim.toggle_hero_weapon()
	_check(w == HybridSim.WeaponKind.SPEAR, "Weapon swap Falcata -> Spear")
	var dummy2: HybridSim.Fighter = sim.rom_squads[2].members[0]
	for other in sim.fighters:
		if other.side == "rom" and other != dummy2 and other.group != sim.rom_squads[1]: other.alive = false
	sim.hero.pos = nav.project_passable(dummy2.pos + Vector2(-46, 0), dummy2.pos)
	var hp2 := dummy2.hp
	sim.input_aim_world = dummy2.pos
	sim.queue_hero_attack()
	for _t in 22:
		sim.input_aim_world = dummy2.pos
		sim.step()
	_check(dummy2.hp < hp2, "Spear 56px piercing thrust hits at long reach", "hp %.0f->%.0f" % [hp2, dummy2.hp])

	# 4. Caetra Shield Block + Timed Perfect Parry!
	sim.start_skirmish(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	var attacker: HybridSim.Fighter = sim.rom_squads[0].members[0]
	sim.hero.pos = nav.project_passable(attacker.pos + Vector2(-22, 0), attacker.pos)
	sim.input_move = Vector2.ZERO
	sim.input_aim_world = attacker.pos
	attacker.windup_t = 0.05
	attacker.windup_target = sim.hero
	attacker.windup_dir = (sim.hero.pos - attacker.pos).normalized()
	sim.input_block = true
	for _t in 10: sim.step()
	_check(int(sim.stats["hero_parries"]) >= 1 and attacker.stagger_t > 0.8, "Caetra timed Perfect Parry staggers attacker", "parries=%d stagger=%.2fs" % [int(sim.stats["hero_parries"]), attacker.stagger_t])
	sim.input_block = false

	# 5. Aimed Javelin Throw (open road shot at 72px)
	sim.start_skirmish(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	var jtgt: HybridSim.Fighter = sim.rom_squads[0].members[0]
	sim.hero.pos = nav.project_passable(jtgt.pos + Vector2(-72, 0), jtgt.pos)
	sim.input_aim_world = jtgt.pos
	var ammo0 := sim.hero.ammo
	sim.queue_hero_throw()
	for _t in 30:
		sim.input_aim_world = jtgt.pos
		sim.step()
	_check(sim.hero.ammo == ammo0 - 1 and int(sim.stats["hero_throws_hit"]) >= 1, "Aimed Javelin throw consumes ammo & hits", "hits=%d" % int(sim.stats["hero_throws_hit"]))

	# 6. Interactive World Objects (Timber Trap, Javelin Refill, War Brazier)
	for o in sim.objects:
		if o.kind == "log_trap":
			sim.hero.pos = o.pos + Vector2(-10, 0)
			sim.rom_squads[0].members[2].pos = o.pos + Vector2(0, 32)
			var rhp := sim.rom_squads[0].members[2].hp
			sim.queue_hero_interact()
			sim.step()
			_check(bool(sim.stats["trap_sprung"]) and sim.rom_squads[0].members[2].hp < rhp, "Interactive Timber Trap springs & damages Romans")
		elif o.kind == "javelins" and o.id == "javelins_west":
			sim.hero.ammo = 1
			sim.hero.pos = o.pos
			sim.queue_hero_interact()
			sim.step()
			_check(sim.hero.ammo == 5, "Interactive Javelin Refill restores ammo", "ammo=%d" % sim.hero.ammo)
		elif o.kind == "brazier":
			sim.hero.pos = o.pos
			sim.lus_squads[0].morale = 50.0
			sim.queue_hero_interact()
			sim.step()
			_check(bool(sim.stats["brazier_lit"]) and sim.lus_squads[0].morale == 100.0, "Interactive War Brazier lights & rallies warband")

	# 7. Tactical Orders + Anti-Blob Front Line Clash Check
	sim.start_skirmish(HybridSim.ControlMode.MODE_A_TACTICAL, 147)
	sim.select_squad_key(4, false)
	var sel_all := sim.selected_squads()
	_check(sel_all.size() == 4, "Mode A Select All includes Viriato + 3 squads", "count=%d" % sel_all.size())
	var f_next := sim.cycle_formation(sel_all)
	_check(f_next == Formation2D.FormationType.WEDGE or f_next == Formation2D.FormationType.COLUMN or f_next == Formation2D.FormationType.LINE, "Formation cycle works")
	sim.cmd_attack_area(sel_all, sim.rom_squads[0].centroid())

	var min_dist_seen := 999.0
	var stack_violations := 0
	var clash_samples := 0
	for t in 900:
		sim.step()
		if sim.ended: break
		if t >= 120 and (t % 15) == 0:
			var alive: Array[HybridSim.Fighter] = []
			for f in sim.fighters:
				if f.alive and not f.extracted: alive.append(f)
			var engaging := 0
			for f in alive:
				if f.target != null: engaging += 1
			if engaging >= 6:
				clash_samples += 1
				for i in alive.size():
					for j in range(i + 1, alive.size()):
						var d := alive[i].pos.distance_to(alive[j].pos)
						if d < min_dist_seen: min_dist_seen = d
						if d < 13.5: stack_violations += 1
	_check(clash_samples >= 5 and stack_violations == 0, "Anti-blob spacing holds during live melee clash", "samples=%d min_dist=%.1fpx violations(<13.5px)=%d" % [clash_samples, min_dist_seen, stack_violations])

	# 8. Mode A Retreat + Mode Switching + Victory & Defeat Reachability
	sim.cmd_retreat([sim.lus_squads[2]])
	_check(sim.lus_squads[2].order == "retreat", "Retreat order issued cleanly")
	sim.set_control_mode(HybridSim.ControlMode.MODE_B_HYBRID)
	_check(sim.control_mode == HybridSim.ControlMode.MODE_B_HYBRID, "Live Mode A -> Mode B switch works")

	# Verify Mode A can reach VICTORY
	sim.start_skirmish(HybridSim.ControlMode.MODE_A_TACTICAL, 147)
	sim.select_squad_key(4, false)
	for f in sim.fighters:
		if f.side == "lus": f.max_hp = 240.0; f.hp = 240.0
	for _tick in 3600:
		if sim.ended: break
		if (_tick % 120) == 0:
			var tgt_sq: HybridSim.Squad = null
			for rsq in sim.rom_squads:
				if not rsq.routed and rsq.alive_count() > 0:
					tgt_sq = rsq; break
			if tgt_sq != null:
				sim.cmd_attack_area(sim.selected_squads(), tgt_sq.centroid())
		sim.step()
	_check(sim.ended and str(sim.stats["verdict"]) == "VICTORY", "Mode A reaches VICTORY cleanly", "dur=%.1fs" % float(sim.stats["duration_s"]))

	# Verify Mode B reaches DEFEAT cleanly when overwhelmed (including Viriato falling)
	sim.start_skirmish(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	for f in sim.fighters:
		if f.side == "lus": f.hp = 12.0
	sim.select_squad_key(4, false)
	sim.cmd_attack_area(sim.selected_squads(), sim.rom_squads[0].centroid())
	sim.hero.pos = nav.project_passable(sim.rom_squads[0].centroid() + Vector2(-24, 0), sim.rom_squads[0].centroid())
	for _tick in 2400:
		if sim.ended: break
		sim.step()
	_check(sim.ended and str(sim.stats["verdict"]) == "DEFEAT", "Mode B reaches DEFEAT cleanly when overwhelmed", "dur=%.1fs" % float(sim.stats["duration_s"]))

	sim.dispose()
	print("=== Result: %d passed, %d failed ===" % [_passes, _fails])

func _run_visual_captures() -> void:
	var out_dir := "C:/Users/joseb/OneDrive/Desktop/SENTINEL-Hybrid-Combat-Experiment/captures"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var scene: PackedScene = load("res://scenes/hybrid_combat.tscn")
	var main: HybridMain = scene.instantiate()
	root.add_child(main)
	await _wait_frames(8)

	# 1. Opening Mode A / Mode B Picker over Astra's live O Vau valley
	await _snap(out_dir + "/01_mode_select.png")

	# 2. Mode B Direct Control: Viriato mid-Falcata heavy cleave in skirmish on the gorge road!
	main.start_skirmish_mode(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	var sim := main.sim
	sim.select_squad_key(1, false)
	sim.cmd_follow_hero(sim.selected_squads())
	sim.select_squad_key(2, false)
	sim.cmd_attack_area(sim.selected_squads(), sim.rom_squads[0].centroid())
	# Advance Viriato right into Road Velites/Legionaries for an active cleave
	var v_target := sim.rom_squads[0].members[0]
	sim.hero.pos = sim.nav.project_passable(v_target.pos + Vector2(-28, 4), v_target.pos)
	sim.input_aim_world = v_target.pos
	sim.hero.combo_step = 2
	main.cam.frame(sim.hero.pos + Vector2(18, -4), 2.85)
	for _i in 35: sim.step()
	sim.input_aim_world = v_target.pos
	sim.queue_hero_attack()
	for _i in 10: sim.step()
	main.battle_renderer.step_visuals(0.016)
	main.hud.sync(sim)
	await _wait_frames(3)
	await _snap(out_dir + "/02_mode_b_direct_falcata.png")

	# 3. Mode B Perfect Parry shockwave + raised Caetra shield + Spear ready
	main.start_skirmish_mode(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	sim = main.sim
	sim.toggle_hero_weapon()
	var att := sim.rom_squads[0].members[0]
	sim.hero.pos = sim.nav.project_passable(att.pos + Vector2(-24, 2), att.pos)
	sim.input_aim_world = att.pos
	att.windup_t = 0.04
	att.windup_target = sim.hero
	att.windup_dir = (sim.hero.pos - att.pos).normalized()
	sim.input_block = true
	main.cam.frame(sim.hero.pos + Vector2(12, -2), 2.95)
	for _i in 6: sim.step()
	# Keep block raised right as parry ring blooms
	sim.hero.blocking = true
	sim.hero.block_hold_t = 0.08
	main.battle_renderer.step_visuals(0.04)
	main.hud.sync(sim)
	await _wait_frames(3)
	await _snap(out_dir + "/03_mode_b_parry_caetra.png")

	# 4. Tactical Pause with live spaced Right-Drag formation preview on open meadow
	main._toggle_pause()
	sim.select_squad_key(4, false)
	var dest := sim.map.tile_to_world(22, 18)
	main.battle_renderer.set_preview(sim.preview_formation(sim.selected_squads(), dest, 0.15))
	main.cam.frame(dest + Vector2(68, 6), 2.15)
	main.battle_renderer.step_visuals(0.016)
	main.hud.sync(sim)
	await _wait_frames(3)
	await _snap(out_dir + "/04_tactical_pause_formation.png")

	# 5. Mode A Pure Tactical Command — natural anti-blob front lines on the gorge & ford
	main.start_skirmish_mode(HybridSim.ControlMode.MODE_A_TACTICAL, 147)
	sim = main.sim
	sim.select_squad_key(1, false)
	sim.cmd_attack_area(sim.selected_squads(), sim.rom_squads[0].centroid())
	sim.select_squad_key(2, false)
	sim.cmd_attack_area(sim.selected_squads(), sim.rom_squads[3].centroid())
	sim.select_squad_key(3, false)
	sim.cmd_move_or_defend(sim.selected_squads(), sim.map.tile_to_world(26, 11), PI * 0.45, true)
	for _i in 240: sim.step()
	sim.select_squad_key(4, false)
	main.cam.frame(sim.rom_squads[0].centroid() + Vector2(-10, 4), 2.15)
	main.battle_renderer.step_visuals(0.03)
	main.hud.sync(sim)
	await _wait_frames(3)
	await _snap(out_dir + "/05_mode_a_natural_frontlines.png")

	# 6. Rain Atmosphere + Lit War Brazier + Javelin in flight!
	main.start_skirmish_mode(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	sim = main.sim
	main._cycle_sky() # Rain
	for o in sim.objects:
		if o.kind == "brazier":
			sim.hero.pos = o.pos + Vector2(-12, 8)
			sim.queue_hero_interact()
			sim.step()
			break
	sim.input_aim_world = sim.hero.pos + Vector2(140, 80)
	sim.queue_hero_throw()
	for _i in 10: sim.step()
	main.cam.frame(sim.hero.pos + Vector2(26, 18), 2.45)
	main.battle_renderer.step_visuals(0.06)
	main.hud.sync(sim)
	await _wait_frames(4)
	await _snap(out_dir + "/06_rain_brazier_javelin.png")

	print("Captured 6 visual frames to: " + out_dir)
	main.queue_free()
	await _wait_frames(2)

func _wait_frames(n: int) -> void:
	for _i in n:
		await process_frame

func _snap(path: String) -> void:
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(path)
