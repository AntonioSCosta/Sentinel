extends SceneTree
## V0.9b visual evidence (STAGED): the real hybrid scene with the raid started from its menu, then two bands are
## placed at the grain stores and the captives' pen and the watch is blinded, so the frames show the objective
## visuals (burning stores, freed captives following their escort, carried arms) rather than a fight.
##   godot --path . --rendering-driver opengl3 -s res://tools/capture_raid_objectives.gd -- --out=DIR

var main: HybridMain
var out_dir := ""

func snap(name: String) -> void:
	await process_frame
	await process_frame
	if out_dir == "": return
	var img := root.get_texture().get_image()
	if img != null: img.save_png(out_dir.path_join(name + ".png"))

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out_dir = a.substr(6)
	if out_dir != "": DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	root.size = Vector2i(1600, 900)
	main = HybridMain.new()
	root.add_child(main)
	_run.call_deferred()

func place(sq: HybridSim.Squad, p: Vector2) -> void:
	for m in sq.members:
		m.pos = p
		m.goal = p
		m.has_goal = false
	sq.anchor = p
	sq.goal_anchor = p
	sq.order = "defend"
	sq.path.clear()

## Real frames (HybridMain._process advances the sim and the renderer) until `s` seconds of game time pass.
func wait_game(s: float) -> void:
	var t0 := main.sim.sim_time
	while main.sim.sim_time - t0 < s:
		await process_frame

func _run() -> void:
	await process_frame
	main.hud._btn_sc_camp_raid.pressed.emit()
	await process_frame
	(main.hud.find_children("*", "Button", true, false).filter(func(b): return b.text.begins_with("MODE A"))[0] as Button).pressed.emit()
	await process_frame
	main.hud.pause_toggled.emit()
	var sim := main.sim
	for k in ["sight_day", "sight_night", "hear_r", "sleeper_hear", "witness_r"]:
		sim.raid.t[k] = 0.0
	var bears: HybridSim.Squad = sim.lus_squads.filter(func(q): return q.name == "Bears")[0]
	var wolves: HybridSim.Squad = sim.lus_squads.filter(func(q): return q.name == "Wolves")[0]
	place(bears, sim.raid.goal("grain_stores").pos)
	place(wolves, sim.raid.goal("captives_pen").pos + Vector2(0, 10))
	sim.raid.goal("captives_pen").known = true
	sim.raid.set_priority("grain_stores")
	Engine.time_scale = 3.0
	await wait_game(3.5)
	main.cam.frame(Vector2(640, 300), 1.9)
	await snap("staged_01_stores_burning_captives_freeing")
	await wait_game(5.0)
	sim.cmd_move_or_defend([wolves], Vector2(856, 440), NAN, false)
	await wait_game(3.0)
	main.cam.frame(Vector2(700, 360), 1.9)
	await snap("staged_02_escort_leading_captives")
	print("staged capture done: stores %d/40, captives freed=%s escort=%d" % [sim.raid.goal("grain_stores").destroyed, str(sim.raid.goal("captives_pen").freed), wolves.raid_escort])
	quit()
