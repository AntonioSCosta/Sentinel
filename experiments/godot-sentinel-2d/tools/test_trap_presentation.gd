extends SceneTree
## Run from the Godot project: godot --headless --path . --script tools/test_trap_presentation.gd
const Visual = preload("res://scripts/hybrid/trap_visual.gd")
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print(("[PASS] " if ok else "[FAIL] ") + label)

func _initialize() -> void:
	call_deferred("_run")

func _click(main: HybridMain, p: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = p
	ev.button_index = button
	ev.pressed = true
	main._unhandled_input(ev)

func _valid_point(main: HybridMain, kind: String) -> Vector2:
	for road in main.map.road_waypoints:
		for x in [-32, 0, 32]:
			for y in [-32, 0, 32]:
				var tile := main.map.world_to_tile(road + Vector2(x, y))
				var p := main.map.tile_to_world(tile.x, tile.y)
				if main.sim.preparation_trigger(kind, p) != Vector2.INF:
					return p
	return Vector2.INF

func _run() -> void:
	root.size = Vector2i(1600, 900)
	var main := HybridMain.new()
	root.add_child(main)
	main.set_process(false)
	await process_frame
	for scenario in ["o-vau", "mountain-pass"]:
		main.load_scenario(scenario)
		main.hud.mode_chosen.emit(HybridSim.ControlMode.MODE_B_HYBRID)
		await process_frame
		check(main._paused and main.sim.tick_count == 0 and main.hud._prep_panel.visible, scenario + ": preparation panel opens")
		check(not main.sim.objects.any(func(o): return o.kind == "log_trap"), scenario + ": no timber")
		main.hud._prep_rock.pressed.emit()
		check(main._trap_selection == "rock_trap", "Rockfall button selects without placing")
		var p := _valid_point(main, "rock_trap")
		check(p != Vector2.INF, scenario + ": legal rockfall target")
		if p == Vector2.INF: continue
		main.cam.frame(p, 1.45)
		var screen_p := main.cam.world_to_screen(p)
		main._update_trap_preview(screen_p)
		var preview := main.battle_renderer.trap_preview
		check(not preview.is_empty() and preview.trigger != Vector2.INF and main.sim.prepared_trap() == null, "Hover preview is legal and nonmutating")
		_click(main, screen_p)
		var rock := main.sim.prepared_trap()
		check(rock != null and rock.kind == "rock_trap" and rock.impact_pos.is_equal_approx(p), "Left click places exactly the previewed rockfall")
		if rock == null: continue
		var a := Visual.stone_ground(0, rock.pos, rock.impact_pos, 0.6)
		var b := Visual.stone_ground(1, rock.pos, rock.impact_pos, 0.6)
		check(a.distance_to(b) > 2.0 and not is_equal_approx(Visual.stone_progress(0, 0.6), Visual.stone_progress(1, 0.6)), "Rocks have independent positions and timings")
		main.hud._prep_fire.pressed.emit()
		_click(main, screen_p, MOUSE_BUTTON_RIGHT)
		check(main._trap_selection == "" and main.sim.prepared_trap() == rock, "Right click cancels without losing placement")
		main.hud._prep_remove.pressed.emit()
		check(main.sim.prepared_trap() == null, "Remove restores preparation slot")
		main.hud._prep_fire.pressed.emit()
		p = _valid_point(main, "fire_roll")
		check(p != Vector2.INF, scenario + ": legal straw ball target")
		if p == Vector2.INF: continue
		main.cam.frame(p, 1.45)
		_click(main, main.cam.world_to_screen(p))
		var roll := main.sim.prepared_trap()
		check(roll != null and roll.kind == "fire_roll", "Straw ball can be selected and placed")
		if roll == null: continue
		main._toggle_pause()
		check(not main.hud._prep_panel.visible and main._trap_selection == "", "Start closes preparation UI")
		main.sim.hero.pos = roll.pos
		main.sim.queue_hero_interact()
		main.sim.step()
		check(roll.used and roll.active_t > HybridSim.FIRE_ROLL_BURN_S, "E releases armed straw ball")
		var initial_pos := main.sim.fire_roll_pos(roll)
		# Evaluate mid-roll and settled visuals at simulation timestamps.
		roll.active_t = HybridSim.FIRE_ROLL_BURN_S + HybridSim.FIRE_ROLL_TRAVEL_S * 0.5
		main.battle_renderer.step_visuals(0.016)
		check(main.sim.fire_roll_pos(roll).distance_to(initial_pos) > 10.0, "Roll travels towards confirmed impact")
		await process_frame
		roll.active_t = 0.0
		main.battle_renderer.step_visuals(0.016)
		check(main.sim.fire_roll_pos(roll).is_equal_approx(roll.impact_pos), "Burnt ball remains at landing point")
		check(not main.sim.remove_preparation(), "No edit after combat starts")
		await process_frame
	# All fixed imported rockfalls have a real launch-to-impact distance.
	for trap in main.sim.objects:
		if trap.kind == "rock_trap":
			check(trap.pos.distance_to(trap.impact_pos) >= 48.0 and main.map.elevation_at(trap.pos) >= 2, "Imported rockfall launches from actual ridge")
	main.queue_free()
	await process_frame
	print("=== Trap presentation: %d checks, %d failed ===" % [checks, failures])
	quit(1 if failures else 0)
