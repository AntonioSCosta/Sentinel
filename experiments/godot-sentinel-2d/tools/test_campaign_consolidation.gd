extends SceneTree
## Regression coverage for objective closure, village services and the existing playable ruin.
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("[PASS] " if ok else "[FAIL] ") + label)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = Vector2i(1280, 720)
	await _battles()
	await _campaign()
	print("=== Campaign consolidation: %d checks, %d failed ===" % [checks, failures])
	quit(1 if failures else 0)

func _battles() -> void:
	var main := HybridMain.new()
	root.add_child(main)
	main.set_process(false)
	await process_frame
	var sim := main.sim
	var romans := 0
	for f in sim.fighters:
		if f.side == "rom":
			romans += 1
			f.alive = romans <= 4
	check(sim.cart != null, "Legacy convoy has a cart")
	sim.cart.captured = true
	sim._check_end()
	check(not sim.ended and sim.stats.rom_alive == 4, "Captured cart does not end a battle against four steady Romans")
	for f in sim.fighters:
		if f.side == "rom":
			f.alive = false
	sim._check_end()
	check(sim.ended and sim.stats.verdict == "VICTORY", "Legacy victory when remaining Romans are defeated")

	main.load_scenario("o-vau-raid")
	sim = main.sim
	sim.cart.captured = true
	sim._extract_orderly(sim.hero)
	var extracted := 1
	for f in sim.fighters:
		if f.side == "lus" and not f.is_hero and extracted < sim.mission_required:
			sim._extract_orderly(f)
			extracted += 1
	sim._check_end()
	check(sim.raid_supplies_recovered() and not sim.ended and sim.stats.rom_alive > 0 and sim.stats.lus_alive > 0, "Raid quota secured but combat continues")
	check("Withdraw" in sim.mission_status_text(), "Raid HUD tells players how to finish")
	sim.sim_time = sim.time_limit_s + 2.0
	sim._check_end()
	check(not sim.ended, "A secured raid is not lost to the extraction deadline")
	for f in sim.fighters:
		if f.side == "lus":
			sim._extract_orderly(f)
	sim._check_end()
	check(sim.ended and sim.stats.verdict == "VICTORY", "Raid concludes when survivors withdraw")

	main.load_scenario("mountain-hold")
	sim = main.sim
	sim.mission_hold_progress = sim.mission_hold_s
	sim._check_end()
	check(not sim.ended and sim.stats.rom_alive > 0, "Hold objective does not freeze Romans in combat")
	check("Position held" in sim.mission_status_text(), "Hold HUD explains secured objective")
	sim.sim_time = sim.time_limit_s + 2.0
	sim._check_end()
	check(not sim.ended, "Secured hold does not lose to deadline")
	for f in sim.fighters:
		if f.side == "rom":
			f.alive = false
	sim._check_end()
	check(sim.ended and sim.stats.verdict == "VICTORY", "Hold concludes after Roman assault is defeated")
	main.load_scenario("mountain-hold")
	sim = main.sim
	sim.mission_hold_progress = sim.mission_hold_s
	for f in sim.fighters:
		if f.side == "lus":
			sim._extract_orderly(f)
	sim._check_end()
	check(sim.ended and sim.stats.verdict == "VICTORY" and sim.stats.rom_alive > 0, "Held position can end with an orderly withdrawal instead of exterminating Romans")
	main.load_scenario("mountain-hold")
	sim = main.sim
	sim.mission_hold_progress = sim.mission_hold_s
	for f in sim.fighters:
		if f.side == "lus":
			f.alive = false
	sim._check_end()
	check(sim.ended and sim.stats.verdict == "DEFEAT", "Total loss is not misreported as a hold victory")
	main.queue_free()
	await process_frame

func _campaign() -> void:
	var game := GameRoot.new()
	game.micro = true
	root.add_child(game)
	game.set_process(false)
	game.autosave_path = "user://test_v08_consolidation.save"
	await process_frame
	var ctx := game.ctx
	var state := game.state
	var village := Settlements.by_id(state, "vau")
	check(ctx.region.sites.has("oxthraca") and Locations.scene_of(ctx, "oxthraca") != "", "Micro campaign references existing playable Oxthraca")
	check(Exploration.status(state, "oxthraca") in ["rumoured", "known"], "Ruin visible on a fresh campaign map")
	var old := state.duplicate(true)
	old.intel.sites.erase("oxthraca")
	var load_old := SaveGame.deserialize(SaveGame.serialize(old), ctx)
	check(load_old.ok and Exploration.status(load_old.state, "oxthraca") == "rumoured", "Existing micro saves discover the new map marker on load")

	# Use an amicable village and a reachable state. A donation of provisions consumes local stock and trust.
	village.trust = 75.0
	village.fear = 0.0
	village.hungry = false
	village.food = float(village.families) + 10.0
	Settlements.refresh_posture(state, ctx, village)
	var before_food := float(state.company.food)
	var before_stock := float(village.food)
	var before_trust := float(village.trust)
	var actions := Interactions.available(state, ctx, "vau")
	check(actions.any(func(a): return a.id == "provisions" and a.enabled), "Friendly village offers provision support")
	var view := SiteActions.new()
	root.add_child(view)
	view.show_for(state, ctx, Strings.new(), "vau", Vector2(640, 350), Rect2(0, 0, 1280, 720))
	await process_frame
	var buttons := view.find_children("*", "Button", true, false)
	check(buttons.any(func(b): return b.text == "Request food" and not b.disabled) and buttons.any(func(b): return b.text == "Council"), "New village actions appear as real contextual buttons")
	check(view.size.y < 720.0, "Village panel remains within test viewport")
	var provision := Interactions.run(state, ctx, "vau", "provisions")
	check(provision.ok and state.company.food == before_food + 4.0 and village.food == before_stock - 4.0 and village.trust == before_trust - 4.0, "Provision support transfers food and costs trust")
	check(not Interactions.run(state, ctx, "vau", "provisions").ok, "No repeated provision request on the same day")
	var again := SaveGame.deserialize(SaveGame.serialize(state), ctx)
	check(again.ok and not Interactions.run(again.state, ctx, "vau", "provisions").ok, "Provision cooldown persists in save")

	for w in state.company.warriors:
		w.morale = 60.0
	before_food = float(state.company.food)
	var council := Interactions.run(state, ctx, "vau", "council")
	check(council.ok and state.company.food == before_food - 2.0 and state.company.warriors[0].morale == 68.0 and state.company.busy_until == state.hours + 2.0, "Council restores morale at real food and time cost")
	check(not Interactions.run(state, ctx, "vau", "council").ok, "Council cannot be repeated while busy")
	state.hours += 2.0
	check(not Interactions.run(state, ctx, "vau", "council").ok, "Council remains limited after the time cost")
	check(not Interactions.run(state, ctx, "ribeira", "council").ok, "Cannot use a remote village service")
	var reserve := float(village.food)
	village.food = village.families
	state.hours += 72.0
	check(not Interactions.run(state, ctx, "vau", "provisions").ok and village.food == village.families, "Food support never drains winter reserve")
	village.food = reserve
	view.queue_free()

	# Follow the real route with the campaign movement system, no teleport to the ruin.
	var at := ctx.region.site_pos("oxthraca")
	check(Commands.move_to(state, ctx, at).ok, "A passable walking route leads from Vau to the ruin")
	# The test isolates traversal from random Roman encounters.
	for p in state.romans:
		p.active = false
	for i in 200:
		WorldSim.step(state, ctx, 1)
		if Vision.company_pos(state).distance_to(at) <= 0.1:
			break
	check(Vision.company_pos(state).distance_to(at) <= 1.0 and Exploration.knows(state, "oxthraca"), "Walking discovers Oxthraca and reaches entry range")
	check(Interactions.available(state, ctx, "oxthraca").any(func(a): return a.id == "enter" and a.enabled), "Oxthraca offers Enter after arrival")
	game._on_command("act", ["oxthraca", "enter"])
	await process_frame
	var place := game.place as LocationScene2D
	check(place != null and place.avatar != null and not game.world.visible and state.locations.pending != null, "Campaign actually opens the existing explorable scene")
	if place != null and place.avatar != null:
		place.set_process(false)
		var visited := place.discoveries[0] as Dictionary
		place.avatar.position = visited.px
		var found := place.try_interact()
		check(found.kind == "discovery" and found.new, "Read an authored discovery in Oxthraca")
		var n_items := int(state.company.items.size())
		var ex := str(place.map.exits[0].id)
		place.leave(ex, 0.0)
		check(state.locations.pending == null and state.locations.visited["oxthraca"].taken.has(0) and state.company.items.size() == n_items + 3, "Exit awards the authored find once and restores campaign state")
		game._close_place()
		await process_frame
		check(game.place == null and game.world.visible, "Return to campaign map")
		var saved := SaveGame.deserialize(SaveGame.serialize(state), ctx)
		check(saved.ok and LocationSceneAdapter.known(saved.state, ctx, "oxthraca").has(found.id), "Discoveries survive campaign save/reload")
		game._on_command("act", ["oxthraca", "enter"])
		await process_frame
		var revisit := game.place as LocationScene2D
		check(revisit != null and revisit.visit.is_discovered(found.id), "Revisit resumes already-read discoveries")
		if revisit != null:
			revisit.leave(str(revisit.map.exits[0].id), 0.0)
			check(state.company.items.size() == n_items + 3, "Revisit cannot duplicate loot")
			game._close_place()
	await create_timer(0.65).timeout
	game.queue_free()
	await process_frame
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_v08_consolidation.save"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_v08_consolidation.save.bak"))
