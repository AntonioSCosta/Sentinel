extends SceneTree
## V0.10b.1 visual evidence (STAGED): the situations a captain has to weigh, in the real campaign scene. It only uses
## calls that exist before V0.10b.1 too, so the same script takes the "before" pictures in an older checkout.
##   godot --path . --rendering-driver opengl3 -s res://tools/capture_company.gd -- --out=DIR [--locale=pt-PT] [--valley]

var game: GameRoot
var out_dir := ""
var locale := "en"
var valley := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out_dir = a.substr(6)
		elif a.begins_with("--locale="): locale = a.substr(9)
		elif a == "--valley": valley = true
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	game = load("res://scenes/micro.tscn" if valley else "res://scenes/main.tscn").instantiate()
	game.save_path = "user://capture_company_manual.save"
	game.autosave_path = "user://capture_company_auto.save"
	root.add_child(game)
	_run.call_deferred()


func snap(name: String) -> void:
	for i in 45:   # the camera glides to the company
		await process_frame
	var img := root.get_texture().get_image()
	if img != null:
		img.save_png(out_dir.path_join(name + ".png"))


## A company after a lost fight: five wounded, tired, shaken, at `at`.
func stage(at: String, km: Vector2, hour: float) -> Dictionary:
	var s := WorldGen.new_campaign(147, game.ctx)
	var p: Vector2 = game.ctx.region.site_pos(at) + km
	s.company.pos = [p.x, p.y]
	s.hours = hour
	s.company.fatigue = 58.0
	s.company.food = 9.0
	s.company.silver = 24
	var men: Array = s.company.warriors.filter(func(w): return w.archetype != "chefe")
	for i in 5:
		men[i].health = [22.0, 34.0, 41.0, 45.0, 30.0][i]
	men[6].morale = 24.0
	for r in s.romans:
		r.active = false
	for v in s.settlements:
		if v.id == ("vau" if valley else "souto"):
			v.trust = 60.0
			v.fear = 5.0
			v.food = float(v.families) * 4.0
			v.posture = "comprometida"
	Exploration.tick(s, game.ctx)
	game._start(s)
	game.strings.locale = locale
	if game.hud._roster.visible:
		game._on_command("roster", [])
	game._follow = true
	return game.state


func _run() -> void:
	await process_frame
	await process_frame
	var home := "vau" if valley else "souto"
	var s := stage(home, Vector2(2.5, 1.5), 15.0)
	game._on_command("rest", [])
	await snap("1_rest_in_the_open")
	s = stage(home, Vector2.ZERO, 15.0)
	game._on_map_clicked(game.ctx.region.site_pos(home), MOUSE_BUTTON_LEFT)
	await snap("2_friendly_village")
	game._on_command("act", [home, "leave_wounded"])
	await snap("3_wounded_left")
	game._on_command("roster", [])
	await snap("4_company_after")
	s = stage(home, Vector2(2.5, 1.5), 23.0)
	if not game.hud._roster.visible:
		game._on_command("roster", [])
	await snap("5_company_panel")
	game._on_command("roster", [])
	s.company["night_camp"] = true
	Commands.move_to(s, game.ctx, game.ctx.region.site_pos("penedo" if valley else "vau"))
	await snap("6_night_on_the_road")
	quit()
