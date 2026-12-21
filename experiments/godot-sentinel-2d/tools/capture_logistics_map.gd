extends SceneTree
## V0.9d visual evidence (STAGED): the real campaign scene with the praetor's column placed near the company, so the
## map tag shows what the company can tell of its supplies: seen foraging at Vau (confirmed), then marching after a
## raid that burnt its stores (estimate).
##   godot --path . --rendering-driver opengl3 -s res://tools/capture_logistics_map.gd -- --out=DIR

var game: GameRoot
var out_dir := ""

func snap(name: String) -> void:
	for i in 6:
		await process_frame
	if out_dir == "": return
	var img := root.get_texture().get_image()
	if img != null: img.save_png(out_dir.path_join(name + ".png"))

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out_dir = a.substr(6)
	if out_dir != "": DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	game = load("res://scenes/main.tscn").instantiate()
	game.save_path = "user://capture_logistics_manual.save"
	game.autosave_path = "user://capture_logistics_auto.save"
	root.add_child(game)
	_run.call_deferred()

func _run() -> void:
	await process_frame
	await process_frame
	var s: Dictionary = game.state
	var ctx: SimContext = game.ctx
	s.hours = 14.0
	var pr := Rome.party(s, ctx.rules.praetor.id)
	pr.active = true
	pr.pos = [float(s.company.pos[0]) + 2.5, float(s.company.pos[1]) - 1.0]
	Rome.supply(ctx, pr).food = 6.0
	Rome.set_goal(pr, {"kind": "raid", "village": "vau", "raid": "requisition", "ends": null})
	Vision.update_intel(s, ctx)
	var a := Hud.supply_text(game.strings, s.intel.known[pr.id])
	await snap("l01_praetor_seen_foraging")
	Rome.supply(ctx, pr).food = 30.0
	Rome.set_goal(pr, {"kind": "hunt", "until_day": 9})
	s.intel.praetor_losses = 15.0   # the stores the company burnt the night before
	Vision.update_intel(s, ctx)
	var b := Hud.supply_text(game.strings, s.intel.known[pr.id])
	await snap("l02_praetor_estimate_after_raid")
	print("staged map capture: '%s' then '%s'" % [a, b])
	quit()
