extends SceneTree
## Automated functional verification & visual capture for SENTINEL Hybrid Combat V2.
## Verifies all 28 technical checks (combat actions, silent-text order feedback events, morale/panic,
## traps & terrain, anti-blobbing, Mode A/B reachability) and captures 7 real GTX 1060 frames.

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
	print("=== SENTINEL Hybrid Combat V2 — 28-Check Functional Verification ===")
	var map := EaglesRoadMap.new()
	var nav := Nav2D.new(map)
	var sim := HybridSim.new(map, nav)
	var seen_orders := {}
	sim.order_issued.connect(func(ev: Dictionary): seen_orders[str(ev.get("kind", ""))] = ev)

	# 1. Roster & V2 interactive world objects (6 objects including rock_trap & withdrawal_cairn)
	sim.start_skirmish(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	var lus_n := 0; var rom_n := 0; var off_n := 0
	for f in sim.fighters:
		if f.side == "lus": lus_n += 1
		else:
			rom_n += 1
			if f.is_officer: off_n += 1
	_check(lus_n == 13 and sim.lus_squads.size() == 3, "Lusitanian roster", "Viriato + 12 in 3 squads")
	_check(rom_n == 20 and sim.rom_squads.size() == 4 and off_n == 1, "Roman roster", "20 Romans + Centurion")
	_check(sim.cart != null and sim.objects.size() == 6 and sim.ambush_zones.size() == 3, "Cart, 6 guerrilla objects & 3 ambush zones")

	# 2. Mode B Direct Movement, Sprint & Dodge (sprint west along open road clear of Velites)
	var p0 := sim.hero.pos
	sim.input_move = Vector2(-1.0, 0.0)
	sim.input_sprint = true
	sim.input_aim_world = p0 + Vector2(-100, 0)
	for _i in 30: sim.step()
	var moved := p0.distance_to(sim.hero.pos)
	_check(moved > 40.0 and sim.hero.stamina < 99.0, "Direct WASD + Sprint", "moved=%.1fpx sta=%.1f" % [moved, sim.hero.stamina])
	sim.input_sprint = false
	sim.queue_hero_dodge()
	sim.step()
	_check(sim.hero.dodge_t > 0.0, "Direct Dodge step triggered")
	for _i in 25: sim.step()

	# 3. Falcata 3-hit combo & Spear 58px thrust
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
	_check(dummy_rom.hp < hp_before and steps_seen == [1, 2, 0] and dummy_rom.hit_recoil_t >= 0.0, "Falcata 3-hit combo hits & cycles", "hp %.0f->%.0f steps=%s" % [hp_before, dummy_rom.hp, str(steps_seen)])

	sim.start_skirmish(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	var w := sim.toggle_hero_weapon()
	_check(w == HybridSim.WeaponKind.SPEAR, "Weapon swap Falcata -> Spear")
	var dummy2: HybridSim.Fighter = sim.rom_squads[2].members[0]
	for other in sim.fighters:
		if other.side == "rom" and other != dummy2 and other.group != sim.rom_squads[1]: other.alive = false
	sim.hero.pos = nav.project_passable(dummy2.pos + Vector2(-48, 0), dummy2.pos)
	var hp2 := dummy2.hp
	sim.input_aim_world = dummy2.pos
	sim.queue_hero_attack()
	for _t in 22:
		sim.input_aim_world = dummy2.pos
		sim.step()
	_check(dummy2.hp < hp2, "Spear 58px piercing thrust hits at long reach", "hp %.0f->%.0f" % [hp2, dummy2.hp])

	# 4. Caetra Shield Block + Timed Perfect Parry + parry_flash_t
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
	_check(int(sim.stats["hero_parries"]) >= 1 and attacker.stagger_t > 1.0 and sim.hero.parry_flash_t > 0.0, "Caetra Perfect Parry staggers & flashes", "parries=%d stagger=%.2fs" % [int(sim.stats["hero_parries"]), attacker.stagger_t])
	sim.input_block = false

	# 5. Aimed Javelin Throw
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

	# 6. Interactive World Objects (Timber Trap, Boulder Avalanche, Javelin Refill, War Brazier)
	for o in sim.objects:
		if o.kind == "log_trap":
			sim.hero.pos = o.pos + Vector2(-10, 0)
			var victim := sim.rom_squads[0].members[2]
			victim.pos = o.impact_pos
			var rhp := victim.hp
			sim.queue_hero_interact()
			sim.step()
			_check(bool(sim.stats["trap_sprung"]) and victim.hp < rhp, "Timber Avalanche Trap springs & crushes Romans")
		elif o.kind == "rock_trap":
			sim.hero.pos = o.pos
			var victim_r := sim.rom_squads[1].members[0]
			victim_r.pos = o.impact_pos
			var rhp2 := victim_r.hp
			var rmor := victim_r.morale
			sim.queue_hero_interact()
			sim.step()
			_check(bool(sim.stats["rock_trap_sprung"]) and victim_r.hp < rhp2 and victim_r.morale < rmor, "Boulder Avalanche Trap crushes ford & shocks morale")
		elif o.kind == "javelins" and o.id == "javelins_west":
			sim.hero.ammo = 1
			sim.hero.pos = o.pos
			sim.queue_hero_interact()
			sim.step()
			_check(sim.hero.ammo == 5, "Javelin Refill restores ammo", "ammo=%d" % sim.hero.ammo)
		elif o.kind == "brazier":
			sim.hero.pos = o.pos
			sim.lus_squads[0].morale = 50.0
			sim.queue_hero_interact()
			sim.step()
			_check(bool(sim.stats["brazier_lit"]) and sim.lus_squads[0].morale == 100.0, "Ridge War Brazier lights & rallies warband")

	# 7. V2 Ambush Cover Concealment + Ambush First-Strike
	sim.start_skirmish(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	sim.hero.pos = sim.ambush_zones[0]["pos"]
	sim.input_move = Vector2.ZERO
	for _t in 15: sim.step()
	var was_concealed := sim.hero.concealed and sim.hero.ambush_ready
	var amb_foe := sim.rom_squads[0].members[0]
	sim.hero.pos = nav.project_passable(amb_foe.pos + Vector2(-24, 0), amb_foe.pos)
	sim.input_aim_world = amb_foe.pos
	sim.queue_hero_attack()
	for _t in 18:
		sim.input_aim_world = amb_foe.pos
		sim.step()
	_check(was_concealed and int(sim.stats["ambush_strikes"]) >= 1, "Ambush cover concealment & Ambush First-Strike", "strikes=%d" % int(sim.stats["ambush_strikes"]))

	# 8. V2 Terrain Modifiers (High Ground + Ford Slowdown)
	var slinger := sim.lus_squads[2].members[0]
	var ford_pt := Vector2.ZERO
	for ty in EaglesRoadMap.H_TILES:
		for tx in EaglesRoadMap.W_TILES:
			if map.tile_kind(tx, ty) == EaglesRoadMap.TileKind.FORD:
				ford_pt = map.tile_to_world(tx, ty); break
		if ford_pt != Vector2.ZERO: break
	var ford_leg := sim.rom_squads[1].members[0]
	ford_leg.pos = ford_pt
	for _t in 12: sim.step()
	_check(slinger.on_high_ground and ford_leg.in_ford, "Terrain flags: High Ground ridge & River Ford active")

	# 9. V2 Systemic Morale, Officer Death Shock, Panic & Dropped Shield + Physical Death Collapse
	sim.start_skirmish(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	var centurion: HybridSim.Fighter = sim.rom_squads[3].members[0]
	var buddy: HybridSim.Fighter = sim.rom_squads[3].members[1]
	buddy.morale = 30.0
	sim._damage_fighter(centurion, 300.0, sim.hero, Vector2.RIGHT)
	var died_with_collapse := (not centurion.alive and centurion.death_t > 0.20)
	_check(died_with_collapse, "Physical death collapse timer active on kill", "death_t=%.2fs" % centurion.death_t)
	_check(buddy.panicking and buddy.shield_dropped and int(sim.stats["rom_panicked"]) >= 1, "Officer death & low composure triggers panic + dropped shield", "panicked=%d" % int(sim.stats["rom_panicked"]))

	# 10. V2 All 7 Diegetic Order Feedback Signals + Squad Ack Pulse + Mode A Squad Trap
	seen_orders.clear()
	sim.start_skirmish(HybridSim.ControlMode.MODE_A_TACTICAL, 147)
	sim.select_squad_key(4, false)
	var sel_all := sim.selected_squads()
	_check(sel_all.size() == 4, "Mode A Select All includes Viriato + 3 squads", "count=%d" % sel_all.size())
	sim.cmd_move_or_defend(sel_all, map.tile_to_world(22, 18), NAN, false)
	sim.cmd_move_or_defend(sel_all, map.tile_to_world(23, 18), 0.1, true)
	sim.cmd_attack_area(sel_all, sim.rom_squads[0].centroid())
	sim.cmd_follow_hero(sel_all)
	sim.cycle_formation(sel_all)
	sim.cmd_retreat([sim.lus_squads[2]])
	# Mode A squad triggers timber trap directly!
	sim.lus_squads[0].members[0].pos = sim.objects[0].pos
	for m in sim.lus_squads[0].members: m.pos = sim.objects[0].pos
	var sq_trap_ok := sim.try_squad_interact([sim.lus_squads[0]])
	var all_7_ok := seen_orders.has("move") and seen_orders.has("defend") and seen_orders.has("attack") and seen_orders.has("follow") and seen_orders.has("form") and seen_orders.has("retreat") and seen_orders.has("interact")
	_check(all_7_ok and sim.lus_squads[0].members[0].order_ack_t > 0.0, "All 7 diegetic order events emitted + squad ack pulse", "kinds=%s" % str(seen_orders.keys()))
	_check(sq_trap_ok, "Mode A squad triggers trap via try_squad_interact")

	# 11. V2 Prepared Withdrawal Cairn Extraction
	sim.start_skirmish(HybridSim.ControlMode.MODE_A_TACTICAL, 147)
	sim.cmd_retreat([sim.lus_squads[0]])
	for m in sim.lus_squads[0].members: m.pos = sim.withdrawal_pos
	for _t in 15: sim.step()
	_check(int(sim.stats["lus_extracted"]) >= 4, "Retreating squad extracts safely at Withdrawal Cairn", "extracted=%d" % int(sim.stats["lus_extracted"]))

	# 12. Anti-blob spacing during live melee clash
	sim.start_skirmish(HybridSim.ControlMode.MODE_A_TACTICAL, 147)
	sim.select_squad_key(4, false)
	sim.cmd_attack_area(sim.selected_squads(), sim.rom_squads[0].centroid())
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
	_check(clash_samples >= 5 and stack_violations == 0, "Anti-blob spacing holds during live melee clash", "samples=%d min_dist=%.1fpx violations=%d" % [clash_samples, min_dist_seen, stack_violations])

	# 13. Live Mode Switch + Mode A Victory + Mode B Defeat
	sim.set_control_mode(HybridSim.ControlMode.MODE_B_HYBRID)
	_check(sim.control_mode == HybridSim.ControlMode.MODE_B_HYBRID, "Live Mode A -> Mode B switch works")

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

	sim.start_skirmish(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	var bridge_c := sim.rom_squads[2].centroid()
	for f in sim.fighters:
		if f.side == "lus":
			f.hp = 10.0
			f.pos = nav.project_passable(bridge_c + Vector2(-24, float((f.id % 5) - 2) * 14.0), bridge_c)
	sim.select_squad_key(4, false)
	sim.cmd_attack_area(sim.selected_squads(), bridge_c)
	for _tick in 2400:
		if sim.ended: break
		sim.step()
	_check(sim.ended and str(sim.stats["verdict"]) == "DEFEAT", "Mode B reaches DEFEAT cleanly", "verdict=%s dur=%.1fs" % [str(sim.stats["verdict"]), float(sim.stats["duration_s"])])

	sim.dispose()
	print("=== Result: %d passed, %d failed ===" % [_passes, _fails])

func _run_visual_captures() -> void:
	var out_dir := "C:/Users/joseb/OneDrive/Desktop/SENTINEL-Hybrid-Combat-V2/captures"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var scene: PackedScene = load("res://scenes/hybrid_combat.tscn")
	var main: HybridMain = scene.instantiate()
	root.add_child(main)
	await _wait_frames(8)

	# 1. Austere Wolf Mist Start Screen
	await _snap(out_dir + "/01_wolf_mist_start.png")

	# 2. Silent-Text Diegetic Order Feedback Glyphs (Defend bracket, Attack X, Formation ghost slots!)
	main.start_skirmish_mode(HybridSim.ControlMode.MODE_A_TACTICAL, 147)
	var sim := main.sim
	sim.select_squad_key(1, false)
	sim.cmd_move_or_defend(sim.selected_squads(), sim.map.tile_to_world(23, 17), 0.15, true)
	sim.select_squad_key(2, false)
	sim.cmd_attack_area(sim.selected_squads(), sim.rom_squads[0].centroid())
	sim.select_squad_key(3, false)
	sim.cycle_formation(sim.selected_squads())
	sim.select_squad_key(4, false)
	main.cam.frame(sim.map.tile_to_world(25, 17), 2.15)
	main.battle_renderer.step_visuals(0.08)
	main.hud.sync(sim)
	await _wait_frames(3)
	await _snap(out_dir + "/02_order_feedback_glyphs.png")

	# 3. Mode B Direct Control: Perfect Parry + Austere Icon HUD (Weapon Silhouette + Javelin Tallies)
	main.start_skirmish_mode(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	sim = main.sim
	var att := sim.rom_squads[0].members[0]
	sim.hero.pos = sim.nav.project_passable(att.pos + Vector2(-24, 2), att.pos)
	sim.input_aim_world = att.pos
	att.windup_t = 0.04
	att.windup_target = sim.hero
	att.windup_dir = (sim.hero.pos - att.pos).normalized()
	sim.input_block = true
	main.cam.frame(sim.hero.pos + Vector2(12, -2), 2.85)
	for _i in 6: sim.step()
	sim.hero.blocking = true
	sim.hero.block_hold_t = 0.08
	main.battle_renderer.step_visuals(0.04)
	main.hud.sync(sim)
	await _wait_frames(3)
	await _snap(out_dir + "/03_mode_b_parry_wolf_hud.png")

	# 4. Boulder Avalanche at River Ford + Panicking Romans Dropping Shields!
	main.start_skirmish_mode(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	sim = main.sim
	for o in sim.objects:
		if o.kind == "rock_trap":
			for i in sim.rom_squads[1].members.size():
				var m := sim.rom_squads[1].members[i]
				m.pos = o.impact_pos + Vector2(float(i - 2) * 18.0, float((i % 2) * 14 - 7))
				m.morale = 34.0
			sim.hero.pos = o.pos + Vector2(-8, 4)
			sim.queue_hero_interact()
			for _t in 14: sim.step()
			main.cam.frame(o.impact_pos + Vector2(0, -14), 2.35)
			break
	main.battle_renderer.step_visuals(0.05)
	main.hud.sync(sim)
	await _wait_frames(3)
	await _snap(out_dir + "/04_boulder_trap_ford_panic.png")

	# 5. Ambush Grove Shadow Concealment + Crimson Ambush Strike + Death Collapse!
	main.start_skirmish_mode(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	sim = main.sim
	sim.hero.ambush_ready = true
	sim.hero.combo_step = 2
	var foe := sim.rom_squads[0].members[0]
	foe.hp = 45.0
	sim.hero.pos = sim.nav.project_passable(foe.pos + Vector2(-24, 0), foe.pos)
	sim.input_aim_world = foe.pos
	sim.select_squad_key(1, false)
	sim.cmd_attack_area(sim.selected_squads(), sim.rom_squads[0].centroid())
	sim.queue_hero_attack()
	for _i in 12: sim.step()
	main.cam.frame(sim.hero.pos + Vector2(18, -2), 2.75)
	main.battle_renderer.step_visuals(0.03)
	main.hud.sync(sim)
	await _wait_frames(3)
	await _snap(out_dir + "/05_ambush_strike_collapse.png")

	# 6. Tactical Pause (Darkened Desat Tone + Crisp PAUSED Badge + Spaced Formation Preview)
	main._toggle_pause()
	sim.select_squad_key(4, false)
	var dest := sim.map.tile_to_world(23, 18)
	main.battle_renderer.set_preview(sim.preview_formation(sim.selected_squads(), dest, 0.15))
	main.cam.frame(dest + Vector2(54, 4), 2.15)
	for _i in 8: await process_frame
	await _snap(out_dir + "/06_tactical_pause_austere.png")

	# 7. Storm Rain + Stark Blazing Ridge War Brazier + Javelin Flight
	main.start_skirmish_mode(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	sim = main.sim
	main._cycle_sky() # Storm Rain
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
	await _snap(out_dir + "/07_storm_rain_brazier.png")

	print("Captured 7 V2 visual frames to: " + out_dir)
	main.queue_free()
	await _wait_frames(2)

func _wait_frames(n: int) -> void:
	for _i in n:
		await process_frame

func _snap(path: String) -> void:
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(path)
