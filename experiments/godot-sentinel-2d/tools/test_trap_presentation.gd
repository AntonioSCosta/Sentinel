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
		var visual = main.battle_renderer._obj_nodes[rock.id].root
		check(visual._stones.size() == Visual.ROCK_COUNT and visual.y_sort_enabled, "Each boulder has its own ground-sorted sprite")
		var stone: Sprite2D = visual._stones[0]
		check(stone.texture != null and stone.texture.get_width() == Visual.ROCK_CELL * Visual.ROCK_FRAME_COUNT, "Baked rolling atlas loads")
		var initial_frame := stone.region_rect
		var initial_ground: Vector2 = visual.position + stone.position
		rock.used = true
		rock.active_t = HybridSim.ROCKFALL_TRAVEL_S + HybridSim.ROCKFALL_SETTLE_S - 1.15
		visual.sync(main.sim, Color.WHITE)
		check(stone.region_rect != initial_frame and is_zero_approx(stone.rotation) and (visual.position + stone.position).distance_to(initial_ground) > 4.0, "Solid stone changes baked frame and moves without spinning a flat sprite")
		rock.active_t = HybridSim.ROCKFALL_SETTLE_S
		visual.sync(main.sim, Color.WHITE)
		var stopped: Vector2 = visual.position + stone.position
		var stopped_frame := stone.region_rect
		rock.active_t = 0.0
		visual.sync(main.sim, Color.WHITE)
		check(stopped.is_equal_approx(visual.position + stone.position) and stopped_frame == stone.region_rect, "Boulders stop rotating and translating when landed")
		rock.used = false
		rock.active_t = 0.0
		visual.sync(main.sim, Color.WHITE)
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
		check(main.sim.fire_roll_burn_tiles(roll).is_empty(), "No ground fire while rolling")
		await process_frame
		roll.active_t = HybridSim.FIRE_ROLL_BURN_S - 1.0
		var center := main.map.world_to_tile(roll.impact_pos)
		var candidates: Array[Vector2i] = [center + Vector2i.RIGHT, center + Vector2i.DOWN, center + Vector2i.LEFT, center + Vector2i.UP]
		var old_kinds: Array[int] = []
		var old_costs: Array[float] = []
		# Controlled four-neighbour fixture independent of the authored terrain.
		for i in candidates.size():
			var q := candidates[i]
			var idx := main.map.idx(q.x, q.y)
			old_kinds.append(main.map.kind[idx])
			old_costs.append(main.map.cost[idx])
			main.map.kind[idx] = [EaglesRoadMap.TileKind.GRASS, EaglesRoadMap.TileKind.HEATHER, EaglesRoadMap.TileKind.ROAD, EaglesRoadMap.TileKind.WATER][i]
			main.map.cost[idx] = 1.0 if i != 3 else 0.0
		var burning := main.sim.fire_roll_burn_tiles(roll)
		check(burning.size() == 2 and candidates[0] in burning and candidates[1] in burning, "Landing lights only the two flammable adjacent tiles")
		main.map.kind[main.map.idx(candidates[2].x, candidates[2].y)] = EaglesRoadMap.TileKind.GRASS
		main.map.cost[main.map.idx(candidates[3].x, candidates[3].y)] = 1.0
		main.map.kind[main.map.idx(candidates[3].x, candidates[3].y)] = EaglesRoadMap.TileKind.GRASS
		check(main.sim.fire_roll_burn_tiles(roll).size() == 2, "Fire cannot spread beyond two tiles even surrounded by grass")
		for i in candidates.size():
			var q := candidates[i]
			var idx := main.map.idx(q.x, q.y)
			main.map.kind[idx] = old_kinds[i]
			main.map.cost[idx] = old_costs[i]
		var final_tiles := main.sim.fire_roll_burn_tiles(roll)
		roll.active_t = 0.0
		main.battle_renderer.step_visuals(0.016)
		check(main.sim.fire_roll_pos(roll).is_equal_approx(roll.impact_pos), "Burnt ball remains at landing point")
		check(main.sim.fire_roll_burn_tiles(roll) == final_tiles, "Burnout preserves only the same scorched tile footprint")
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
