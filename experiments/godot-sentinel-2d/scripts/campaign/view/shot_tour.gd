class_name ShotTour
extends RefCounted
## Evidence capture: `godot --path . -- --shots=DIR --seed=147` plays a fixed tour through the real UI and saves one
## PNG per step. The clock is paused and stepped by hand so every run gives the same pictures. For the encounter shot
## the tour moves the company next to a convoy (a scripted shortcut, said here and in the README); the rest is play.

var _main: Node
var _dir: String


func run(main: Node, dir: String) -> void:
	_main = main
	_dir = dir
	DirAccess.make_dir_recursive_absolute(dir)
	var hud: Hud = main.hud
	var s: Dictionary = main.state
	var ctx: SimContext = main.ctx
	hud.paused = true
	await _shot("01_new_campaign")
	main.selected = "vau"
	Commands.move_to(s, ctx, ctx.region.site_pos("vau"))
	_until(func(): return s.company.path.is_empty(), 400)
	await _shot("02_village_vau")
	main._on_command("recruit", ["vau"])
	main._on_command("buy", ["vau"])
	await _shot("03_recruit_and_food")
	hud.toggle_roster()
	await _shot("04_company_roster")
	hud.toggle_roster()
	main.selected = ""
	Commands.move_to(s, ctx, ctx.region.site_pos("fort_aquae") + Vector2(-3, 0))
	_until(func(): return s.company.path.is_empty() or s.encounter.pending != null, 600)
	if s.encounter.pending == null:   # contact can come on the way; then the next shot shows it
		await _shot("05_roman_country")
	var convoy := Rome.party(s, "convoy_1")
	_until(func(): return convoy.goal.kind == "travel" or s.encounter.pending != null, 400)
	if s.encounter.pending == null:
		s.company.pos = convoy.pos.duplicate()
		s.company.path = []
		WorldSim.step(s, ctx, 1)
	await _shot("06_encounter_card")
	main._on_command("fight", [])
	await _shot("07_after_the_fight")
	main.strings.locale = "pt-PT"
	await _shot("08_pt_pt")
	main._on_command("save", [])
	WorldSim.step(s, ctx, 40)
	main._on_command("load", [])
	await _shot("09_loaded")
	# V2: a few days on the road show what the band has heard and read (rumours, traces, known rounds).
	main.strings.locale = "en"
	main._on_command("load", [])
	s = main.state   # loading replaces the state dictionary
	Commands.move_to(s, ctx, ctx.region.site_pos("ribeira"))
	_until(func(): return s.company.path.is_empty(), 600)
	if s.encounter.pending != null:
		Encounters.withdraw(s, ctx)
	main.selected = "ribeira"
	await _shot("10_ribeira_identity_rumours")
	main.selected = ""
	await _shot("11_field_rumours_traces")
	# Scripted shortcut for the shot only: 22 more warriors so the company panel switches to its compact layout.
	for i in 22:
		Company.make_warrior(s, ctx, ["lanceiro", "espadeiro", "fundeiro", "batedor"][i % 4], "ribeira")
	s.revision = int(s.revision) + 1
	hud.toggle_roster()
	await _shot("12_company_compact")
	hud.toggle_roster()
	main.get_tree().quit()


## Steps the world until `done` holds (declining any encounter on the way), at most `limit` ticks.
func _until(done: Callable, limit: int) -> void:
	var s: Dictionary = _main.state
	while limit > 0 and not done.call():
		if s.encounter.pending != null:
			return
		limit -= WorldSim.step(s, _main.ctx, 1)


func _shot(name: String) -> void:
	for i in 3:
		await _main.get_tree().process_frame
	var img := _main.get_viewport().get_texture().get_image()
	img.save_png(_dir.path_join(name + ".png"))
	print("shot ", name)
