extends SceneTree
## Regression (V0.9a blocker): the REAL hybrid_combat.tscn must load, and both a conventional encounter and the
## roman-camp-raid must start from its own menu buttons. No other test loads the scene or hybrid_main.gd, so a stale
## .godot/global_script_class_cache.cfg (new class_name such as RaidWatch not registered) went unnoticed.
##   godot --headless --path . --script res://tools/test_hybrid_scene_load.gd
## A failure on the first check means: run `godot --headless --path . --import` (Play-Hybrid-Combat.bat does it).
var failed := 0

func check(ok: bool, label: String) -> void:
	print(("[PASS] " if ok else "[FAIL] ") + label)
	if not ok: failed += 1

## Headless has no pointer: fire the button's own `pressed` signal, which runs the same handler as a click.
func click(ctrl: Control) -> void:
	(ctrl as Button).pressed.emit()
	await process_frame

func find_button(node: Node, prefix: String) -> Button:
	if node is Button and (node as Button).text.begins_with(prefix): return node
	for ch in node.get_children():
		var b := find_button(ch, prefix)
		if b != null: return b
	return null

## Loads the scene afresh, runs the menu path for one scenario button and returns the HybridMain.
func start_from_menu(button_prop: String) -> HybridMain:
	var scene := load("res://scenes/hybrid_combat.tscn") as PackedScene
	var main := scene.instantiate() as HybridMain
	root.add_child(main)
	await process_frame
	await process_frame
	await click(main.hud.get(button_prop))
	await click(find_button(main.hud, "MODE A"))
	for i in 5: await process_frame
	return main

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var registered := ProjectSettings.get_global_class_list().map(func(c): return str(c["class"]))
	for c in ["HybridMain", "HybridSim", "RaidWatch"]:
		check(c in registered, "global class %s is registered (else: godot --import)" % c)
	# A parse error in raid_watch.gd or hybrid_sim.gd also surfaces as "Could not resolve external class member
	# raid" in hybrid_main.gd: check the dependencies first, so the failure names the file that is really broken.
	for path in ["res://scripts/hybrid/raid_watch.gd", "res://scripts/hybrid/hybrid_sim.gd", "res://scripts/hybrid/hybrid_main.gd"]:
		var script := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as GDScript
		check(script != null and script.can_instantiate(), "%s compiles" % path.get_file())
	check(load("res://scenes/hybrid_combat.tscn") is PackedScene, "hybrid_combat.tscn loads")
	if failed > 0: quit(1); return

	var main := await start_from_menu("_btn_sc_camp_raid")
	check(main.current_scenario_id == "roman-camp-raid" and main._started, "roman-camp-raid starts from the menu")
	check(main.sim.raid != null and main.sim.mission_kind == "camp_raid", "raid rules are active")
	check(main._paused and main.sim.raid.goals.size() == 3, "the raid opens paused on its plan, with its camp objectives")
	main.free(); await process_frame

	main = await start_from_menu("_btn_sc_ovau")
	check(main.current_scenario_id == "o-vau" and main._started, "conventional O Vau starts from the menu")
	main._toggle_pause()           # R5E: it opens forming up, and nothing moves until the battle is begun
	for i in 10: main.sim.step()   # a fresh conventional start pauses for trap planning, so advance the sim directly
	check(main.sim.raid == null and main.sim.sim_time > 0.0, "conventional encounter runs without raid rules")
	main.free(); await process_frame
	print("scene-load: %d failed" % failed)
	quit(1 if failed > 0 else 0)
