extends "res://tools/capture_living_world.gd"
## R6A.1 in a real window with real clicks and keys (scripted hands, no human player), one route at a time:
##   convoy   carts seen from Vau, the panel, a place chosen, the wait, the card, the deployment; then one that never comes
##   godot --path . -s res://tools/capture_refinement.gd -- --only=convoy [--out=DIR] [--locale=pt-PT] [--size=1280x720]


## The convoy on the road with the clock running, until `until` holds.
func _run_on(until: Callable, most := 30.0) -> bool:
	g.hud.paused = false
	g.hud.speed = 4
	var t := 0.0
	while not until.call() and t < most:
		await create_timer(0.05).timeout
		t += 0.05
	return until.call()


func _convoy() -> void:
	var s: Dictionary = g.state
	for x in s.romans:
		if x.kind != "convoy": x.active = false
	for b in s.bands: b.active = false
	Settlements.by_id(s, "vau").talk_day = -1
	await shot("rf_convoy_0start")
	check(await _run_on(func(): return s.intel.known.has("convoy_1") and s.intel.known.convoy_1.loaded and s.intel.known.convoy_1.has("dir")), "carts are seen on the road, and which way they go")
	g.hud.paused = true
	for i in 6: await process_frame
	check(labels().has(say("alert.convoy", {"men": s.intel.known.convoy_1.men})), "the alert says so and offers an ambush")
	await shot("rf_convoy_1alert")
	check(await click("Alert_convoy"), "a click on it")
	check(g.hud.convoy.visible and g.hud.paused, "opens what is known of them, and time holds")
	check(clipped().is_empty(), "all of it on the screen %s" % str(clipped()))
	print("    ", " | ".join(Array(g.hud.convoy.find_children("*", "", true, false).filter(func(n): return n is Label or n is Button).map(func(n): return n.text))))
	await shot("rf_convoy_2panel")
	check(g.hud.convoy.spots.size() >= 1, "%d places to wait" % g.hud.convoy.spots.size())
	check(await click("Spot_1") and s.company.has("waylay"), "one is chosen: %s" % g.hud.doing())
	await create_timer(0.2).timeout
	await shot("rf_convoy_3going")
	check(await _run_on(func(): return s.company.stance == "ambush" or s.encounter.pending != null), "the company gets there and hides without another order")
	g.hud.paused = true
	for i in 6: await process_frame
	await shot("rf_convoy_4hidden")
	check(await _run_on(func(): return s.encounter.pending != null), "the carts walk into it")
	check(s.encounter.pending != null and s.encounter.pending.initiative == "prepared", "as a prepared ambush")
	for i in 20: await process_frame
	await shot("rf_convoy_5card")
	g._on_command("withdraw", [])
	check(not s.company.has("waylay"), "let go, the order is over")
	# a second one that turns off its road
	var c := Rome.party(s, "convoy_1")
	Rome.load_convoy(s, g.ctx, c)
	Rome.set_goal(c, {"kind": "travel"})
	s.company.pos = [5.5, 6.5]
	s.company.busy_until = 0.0
	s.company.path = []
	WorldSim.step(s, g.ctx, 3)
	g._on_command("quarry", ["convoy_1"])
	for i in 6: await process_frame
	check(await click("Spot_1"), "another ambush is laid")
	c.active = false     # it goes where nobody sees it
	check(await _run_on(func(): return not s.company.has("waylay"), 40.0) and g.hud.paused, "nobody comes: the company says so and time holds")
	for i in 6: await process_frame
	check(said("waylay_nobody").size() == 1, "and why: %s" % g.hud._toast.text)
	await shot("rf_convoy_6nobody")
