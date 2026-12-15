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
	# 08 (pt-PT) is gone: V0.6 launches in English only; the pt-PT catalogue stays as data for after launch.
	main._on_command("save", [])
	WorldSim.step(s, ctx, 40)
	main._on_command("load", [])
	await _shot("09_loaded")
	# V2: a few days on the road show what the band has heard and read (rumours, traces, known rounds).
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


## V3 tour (`-- --shots=DIR --seed=147 --tour=v3`): the wider world, the action panel beside a site, a place searched
## through the location contract, the camp's prisoners at night, and what the land shows. Two shots are STAGED and
## named so: the revealed overview (fog lifted on a copy of the state) and the atmosphere shot (a punishment and its
## refugees set by hand on a copy, so every cue appears at once). The rest is play, encounters withdrawn.
func run_v3(main: Node, dir: String) -> void:
	_main = main
	_dir = dir
	DirAccess.make_dir_recursive_absolute(dir)
	var hud: Hud = main.hud
	var ctx: SimContext = main.ctx
	var s: Dictionary = main.state
	hud.paused = true
	main.map.scale = Vector2(0.45, 0.45)
	await _shot("13_start_zoomed_out")
	var staged: Dictionary = s.duplicate(true)
	staged.intel.explored = "1".repeat(ctx.region.width * ctx.region.height)
	for id in ctx.region.sites:
		staged.intel.sites[id] = "known"
	main._start(staged)
	main._follow = false
	main.map.position = Vector2(16, 40)
	await _shot("14_world_revealed_STAGED")
	main._start(s)
	main._follow = true
	main.map.scale = Vector2(0.75, 0.75)
	_walk_to("vau")
	main.selected = "vau"
	await _shot("15_vau_action_panel")
	_walk_to("vale_ermo")
	main.selected = "vale_ermo"
	await main.get_tree().process_frame
	hud._acts._toggle_info()   # the "?" button: the place's story only on request
	await _shot("16_place_on_request")
	main._on_command("act", ["vale_ermo", "investigate"])
	await _shot("17_search_result")
	_walk_to("castra_hiberna", 1.5)
	_until(func(): return Clock.is_night(ctx, s.hours), 200)
	Commands.move_to(s, ctx, ctx.region.site_pos("castra_hiberna"))
	_until(func(): return s.company.path.is_empty(), 40)
	if s.encounter.pending != null:
		Encounters.withdraw(s, ctx)
	main.selected = "castra_hiberna"
	await _shot("18_camp_at_night")
	main._on_command("act", ["castra_hiberna", "free"])
	await _shot("19_prisoners_freed")
	# V0.6: a far place of the new world previewed beside it (actions disabled until we are there, its sources named),
	# then the march at travel speed (key 4) towards it.
	main._start(s)
	Exploration.reveal(s, ctx, "igaedis", "seen")
	main.selected = "igaedis"
	main._follow = false
	main.map.scale = Vector2(0.75, 0.75)
	main.map.position = main.VIEW.get_center() - main.map.to_px(ctx.region.site_pos("igaedis")) * 0.75 - Vector2(200, 0)
	await _shot("21_far_place_preview")
	Commands.move_to(s, ctx, ctx.region.site_pos("igaedis"))
	main._follow = true
	hud.paused = false
	hud.speed = 4
	for i in 90:
		await main.get_tree().process_frame
	await _shot("22_travel_speed")
	hud.paused = true
	var grim: Dictionary = s.duplicate(true)
	var souto := Settlements.by_id(grim, "souto")
	souto.situation = "punished"
	souto.until = Clock.day_of(grim.hours) + 6
	Atmosphere.flee(grim, ctx, souto, 4)
	Settlements.by_id(grim, "ribeira").hungry = true
	grim.company.fatigue = 80.0
	grim.company.pos = [27.5, 17.5]
	grim.intel.explored = "1".repeat(ctx.region.width * ctx.region.height)
	main._start(grim)
	main.selected = ""
	main.map.scale = Vector2(1.2, 1.2)
	WorldSim.step(grim, ctx, 8)
	await _shot("20_atmosphere_STAGED")
	main.get_tree().quit()


## Walks the company to a site (withdrawing from any encounter on the way), stopping `short` km before it.
func _walk_to(id: String, short: float = 0.0) -> void:
	var s: Dictionary = _main.state
	var ctx: SimContext = _main.ctx
	var to := ctx.region.site_pos(id)
	for attempt in 6:
		var here := Vision.company_pos(s)
		var goal := to if short <= 0.0 else to + (here - to).normalized() * short
		Commands.move_to(s, ctx, goal)
		_until(func(): return s.company.path.is_empty(), 3000)
		if s.encounter.pending != null:
			Encounters.withdraw(s, ctx)
			continue
		if Vision.company_pos(s).distance_to(goal) <= 1.0:
			return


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
