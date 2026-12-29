extends SceneTree
## V0.10a interactive villages: entry from the campaign, the shared state, the five moods, the plan, the people, the
## interface and the save. Drives the real scene (VillageScene2D) and the real GameRoot; nothing is mocked.
##   godot --headless --path . --script res://tools/test_village.gd

var checks := 0
var failed := 0

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
	print("[%s] %s" % ["PASS" if ok else "FAIL", what])

func digest(state: Dictionary) -> String:
	return JSON.stringify(SaveGame.normalize(JSON.parse_string(SaveGame.serialize(state))), "", true, true).sha256_text()

## Puts a village into one of the five moods through its own record (the same fields the simulation moves).
func stage(ctx: SimContext, s: Dictionary, mood: String) -> void:
	s.situation = "free"
	s.hungry = false
	s.food = float(s.families) * 2.0
	s.volunteers = 0
	match mood:
		"calm":
			s.trust = 30.0
			s.fear = 30.0
		"resistance":
			s.trust = 60.0
			s.fear = 10.0
			s.volunteers = 2
		"fearful":
			s.trust = 10.0
			s.fear = 60.0
		"scarce":
			s.trust = 30.0
			s.fear = 30.0
			s.food = float(s.families) * 0.3
			s.hungry = true
		"punished":
			s.trust = 30.0
			s.fear = 60.0
			s.situation = "punished"
			s.until = 99
	s.posture = Settlements.posture_for(ctx, Settlements.margin(ctx, s), "")

func at_village(state: Dictionary, ctx: SimContext, id: String) -> void:
	var p := ctx.region.site_pos(id)
	state.company.pos = [p.x, p.y]
	state.company.path = []
	state.company.target = null

func make_scene(state: Dictionary, ctx: SimContext, id: String) -> VillageScene2D:
	var sc := VillageScene2D.new()
	sc.state = state
	sc.ctx = ctx
	sc.strings = Strings.new()
	sc.settlement_id = id
	root.add_child(sc)
	sc.set_process(false)
	return sc

## Walks from the square in one of sixteen directions until something stops it.
func quiet_map_walk(sc: VillageScene2D, dir: int) -> void:
	sc.avatar.position = sc.plan.plaza + Vector2(0, 30)
	for i in 600:
		sc.avatar.step(0.05, Vector2.from_angle(TAU * float(dir) / 16.0), false)


func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var ctx := SimContext.load_from()

	# --- entry from the campaign ---------------------------------------------------------------------------------------
	var state := WorldGen.new_campaign(147, ctx)
	at_village(state, ctx, "vau")
	var enter: Array = Interactions.available(state, ctx, "vau").filter(func(a): return a.id == "enter")
	check(enter.size() == 1 and enter[0].enabled, "A village offers Enter when the company stands at it")
	var far := WorldGen.new_campaign(147, ctx)
	check(not Interactions.available(far, ctx, "vau").filter(func(a): return a.id == "enter")[0].enabled, "...and not from afar (%s)" % str(Interactions.available(far, ctx, "vau").filter(func(a): return a.id == "enter")[0].why))
	var castro := WorldGen.new_campaign(147, ctx)
	at_village(castro, ctx, "aravi")
	check(Interactions.available(castro, ctx, "aravi").filter(func(a): return a.id == "enter" and a.enabled).is_empty(), "A castro has no scene yet (villages only)")
	var burnt := WorldGen.new_campaign(147, ctx)
	at_village(burnt, ctx, "vau")
	Settlements.by_id(burnt, "vau").situation = "burnt"
	check(Interactions.available(burnt, ctx, "vau").filter(func(a): return a.id == "enter")[0].why == "destroyed", "A destroyed village cannot be entered")
	var d0 := digest(state)
	var run := Interactions.run(state, ctx, "vau", "enter")
	check(run.ok and run.scene == "village" and digest(state) == d0, "Entering is a view: it changes nothing in the campaign")
	check(int(Settlements.by_id(state, "vau").get("smith_sold", 0)) == 0 and Settlements.profile(ctx, "vau").has("smith"), "Vau has a smith (the village the company starts at)")

	# --- the five moods are read from the settlement, not stored ---------------------------------------------------------
	var seen := {}
	var looks := {}
	for mood in VillageLook.MOODS:
		var s := WorldGen.new_campaign(147, ctx)
		stage(ctx, Settlements.by_id(s, "vau"), mood)
		var l := VillageLook.of(ctx, Settlements.by_id(s, "vau"))
		seen[mood] = l.mood
		looks[mood] = l
	check(VillageLook.MOODS.all(func(m): return seen[m] == m), "Each mood is derived from the village's own record (%s)" % str(seen))
	check(looks.punished.burnt > 0 and looks.punished.oxen == 0 and looks.punished.planted == 0.0 and looks.punished.smoke < looks.calm.smoke, "Punished: burnt roofs, no oxen, dead fields, fewer chimneys")
	check(looks.scarce.stock == 0 and looks.scarce.oxen < looks.calm.oxen and looks.calm.stock == 2, "Scarce: empty granary and thin herd; calm: full")
	check(looks.resistance.greets and looks.resistance.waiting == 2 and not looks.calm.greets, "Resistance: people come out and the young men wait with spears")
	check(looks.fearful.keeps_distance and not looks.resistance.keeps_distance, "Fearful: they keep their distance")
	var rome := WorldGen.new_campaign(147, ctx)
	stage(ctx, Settlements.by_id(rome, "vau"), "fearful")
	Settlements.by_id(rome, "vau").trust = 0.0
	Settlements.by_id(rome, "vau").posture = "colabora"
	check(VillageLook.of(ctx, Settlements.by_id(rome, "vau")).standard, "A village that collaborates plants Rome's standard in its square")

	# --- the plan --------------------------------------------------------------------------------------------------------
	var s0 := Settlements.by_id(state, "vau")
	var look := VillageLook.of(ctx, s0)
	var plan_a := VillageLayout.build(s0, look)
	var plan_b := VillageLayout.build(s0, look)
	check(JSON.stringify(plan_a.scenario).sha256_text() == JSON.stringify(plan_b.scenario).sha256_text(), "The same village always has the same plan")
	var other := VillageLayout.build(Settlements.by_id(state, "souto"), VillageLook.of(ctx, Settlements.by_id(state, "souto")))
	check(JSON.stringify(plan_a.scenario).sha256_text() != JSON.stringify(other.scenario).sha256_text(), "Two villages do not share one plan")
	var plan_ok := true
	var reach_ok := true
	var houses_ok := true
	for s in state.settlements:
		if s.kind != "village":
			continue
		var lk := VillageLook.of(ctx, s)
		var pl := VillageLayout.build(s, lk)
		var m := EaglesRoadMap.new()
		plan_ok = plan_ok and ScenarioMapLoader.apply(m, pl.scenario).ok
		var points: Array = [pl.spawn, pl.spots.chief, pl.spots.granary, pl.spots.forge, pl.plaza]
		for h in pl.houses:
			points.append(h.front)
		for e in m.exits:
			points.append(e.center)
		for p in points:
			reach_ok = reach_ok and m.reachable(p)
		houses_ok = houses_ok and pl.houses.size() == lk.houses
	check(plan_ok, "Every village's plan loads through the existing scenario loader")
	check(reach_ok, "From the spawn, every place, house door, the square and both exits can be walked to")
	check(houses_ok, "A village has as many houses as its families call for (4 to 9)")

	# --- the scene, the people and the words --------------------------------------------------------------------------------
	stage(ctx, s0, "resistance")
	var sc := make_scene(state, ctx, "vau")
	await process_frame
	check(sc.avatar != null and sc.map != null and sc.hud != null and not sc.folk.is_empty(), "The scene builds: ground, figure, camera, people, interface")
	var start := sc.avatar.position
	sc.set_scripted_input(Vector2(0, -1))
	for i in 200:
		sc.advance(0.05)
	check(sc.avatar.position.y < start.y - 100.0 and sc.map.passable(sc.avatar.position), "Viriato walks up the road into the village")
	sc.set_scripted_input(Vector2(1, 0))
	for i in 400:
		sc.advance(0.05)
	check(sc.map.passable(sc.avatar.position) and sc.avatar.position.x < 1152.0, "Walls and edges hold him in")
	sc.use_scripted_input = false
	sc.avatar.place_at(sc.plan.spots.chief)
	sc.advance(0.05)
	check(sc.spot_here() == "chief" and sc.hud.prompt.visible and "Speak with" in sc.hud.prompt.text, "At the chief's door the prompt names the chief (%s)" % sc.hud.prompt.text)
	# what each speaker says follows the mood
	var said := {}
	for mood in VillageLook.MOODS:
		var s2 := WorldGen.new_campaign(147, ctx)
		at_village(s2, ctx, "vau")
		stage(ctx, Settlements.by_id(s2, "vau"), mood)
		var sc2 := make_scene(s2, ctx, "vau")
		sc2.talk("chief")
		said[mood] = sc2.line
		sc2.queue_free()
	var distinct := {}
	for m in said:
		distinct[said[m]] = true
	check(distinct.size() == 5 and said.values().all(func(t): return t != "" and not t.begins_with("vil.")), "The chief says something different in each of the five moods")
	sc.talk("chief")
	check(sc.hud.panel.visible and sc.hud.speaker.text == "Arco" and sc.hud.role.text == "Chief of the village", "Speaking opens one dialogue panel with a name and an office (%s, %s)" % [sc.hud.speaker.text, sc.hud.role.text])
	var opts_n := sc.options("chief").size()
	check(opts_n >= 1 and opts_n <= 4, "At most four things to answer")
	sc.hud.move(1)
	check(sc.hud.options.get_child(1).has_focus(), "The answers can be walked with the keys, and the chosen one is lit")
	sc.choose(opts_n - 1)
	check(sc.talking == "" and not sc.hud.panel.visible, "The last answer is always to take our leave")
	var voices := {}
	for m in VillageLook.MOODS:
		for who in ["chief", "keeper", "smith"]:
			var key: String = "vil.%s.%s" % [who, m] + (".0" if who == "chief" else "")
			for loc in ["en", "pt-PT"]:
				voices[str(sc.strings._all[loc].get(key, ""))] = true
	check(voices.size() == 30 and not voices.has(""), "Chief, keeper and smith never share a line, in either language")
	var vil_en: Array = sc.strings._all["en"].keys().filter(func(k): return k.begins_with("vil."))
	var vil_pt: Array = sc.strings._all["pt-PT"].keys().filter(func(k): return k.begins_with("vil."))
	vil_en.sort()
	vil_pt.sort()
	check(vil_en == vil_pt, "Every village line exists in both languages")

	# --- real decisions, through the campaign's own commands --------------------------------------------------------------------
	at_village(state, ctx, "vau")
	state.company.silver = 100
	state.company.food = 40.0
	s0.food = float(s0.families) * 3.0
	var acted := [0]
	sc.acted.connect(func(): acted[0] += 1)
	var hours0: float = state.hours
	var ticks0: int = state.ticks
	var keys0 := state.keys()
	# the granary: buy
	sc.avatar.place_at(sc.plan.spots.granary)
	sc.advance(0.05)
	check(sc.spot_here() == "keeper", "At the granary the keeper is within reach")
	sc.talk("keeper")
	var silver0: int = state.company.silver
	var food0: float = state.company.food
	var vfood0: float = s0.food
	var bought := sc.choose(0)
	check(bought.ok and state.company.silver < silver0 and float(state.company.food) > food0 and float(s0.food) < vfood0, "Buying grain moves real silver, food and the village's store (%d silver for %s)" % [silver0 - int(state.company.silver), str(bought.get("bought"))])
	check(is_equal_approx(vfood0 - float(s0.food), float(state.company.food) - food0), "What the company gains the village loses: grain is conserved")
	check(sc.line != "" and not sc.line.begins_with("vil."), "The keeper answers in words (%s)" % sc.line)
	# the granary: give
	var trust0: float = s0.trust
	var food1: float = state.company.food
	var gave := sc.choose(1)
	check(gave.ok and float(state.company.food) == food1 - 5.0 and float(s0.trust) > trust0, "Leaving grain costs the company food and earns the village's trust (%.1f -> %.1f)" % [trust0, float(s0.trust)])
	sc.close_dialogue()
	# the forge
	sc.avatar.place_at(sc.plan.spots.forge)
	sc.advance(0.05)
	check(sc.spot_here() == "smith", "At the forge the smith is within reach")
	sc.talk("smith")
	var items0: int = state.company.items.size()
	var silver1: int = state.company.silver
	var price := Interactions.smith_price(state, ctx, "vau")
	var kind := Interactions.smith_item(state, ctx, "vau")
	var forged := sc.choose(0)
	check(forged.ok and state.company.items.size() == items0 + 1 and int(state.company.silver) == silver1 - price and Company.item(state, forged.item).kind == kind, "The smith sells the next piece (%s) for %d silver" % [kind, price])
	check(int(s0.smith_sold) == 1, "The forge remembers what it sold: the next piece differs")
	sc.close_dialogue()
	# the chief: recruit
	sc.avatar.place_at(sc.plan.spots.chief)
	sc.advance(0.05)
	sc.talk("chief")
	var men0: int = state.company.warriors.size()
	var vol0: int = s0.volunteers
	var joined := sc.choose(0)
	check(joined.ok and state.company.warriors.size() > men0 and int(s0.volunteers) < vol0, "The chief sends the young men who were waiting (%d -> %d warriors)" % [men0, state.company.warriors.size()])
	check(acted[0] == 4, "Every deal tells the campaign it changed (autosave hook): %d" % acted[0])
	check(state.hours == hours0 and state.ticks == ticks0 and state.keys() == keys0, "No time passes and no new state is invented by the visit")
	# a refusal changes nothing
	state.company.silver = 0
	sc.close_dialogue()
	sc.talk("chief")
	sc.avatar.place_at(sc.plan.spots.granary)
	sc.talk("keeper")
	var dz := digest(state)
	var refused := sc.choose(0)
	check(not refused.ok and digest(state) == dz and "silver" in sc.line.to_lower(), "Without silver the deal is refused in words and nothing moves (%s)" % sc.line)
	sc.close_dialogue()

	# --- leaving and the save ---------------------------------------------------------------------------------------------------
	var back := [0]
	sc.returned.connect(func(): back[0] += 1)
	sc.avatar.place_at(Vector2(36 * 16 + 8, 50 * 16))
	sc.advance(0.05)
	check(not sc.exit_here().is_empty() and "Leave by the road" in sc.hud.prompt.text, "At the road the prompt offers the way back (%s)" % sc.hud.prompt.text)
	sc.try_interact()
	check(back[0] == 1 and sc.ended, "Leaving returns to the map exactly once")
	var saved := SaveGame.deserialize(SaveGame.serialize(state), ctx)
	check(saved.ok and digest(saved.state) == digest(state), "The deals survive save and load byte for byte")
	var s_after := Settlements.by_id(saved.state, "vau")
	check(int(s_after.smith_sold) == 1 and float(s_after.trust) == float(s0.trust) and saved.state.company.warriors.size() == state.company.warriors.size(), "Loaded: the smith's stock, the village's trust and the new men are all there")
	var sc3 := make_scene(saved.state, ctx, "vau")
	await process_frame
	check(sc3.folk.size() > 0 and sc3.mood() == VillageLook.of(ctx, s_after).mood, "Entering again after loading shows the village as the save has it")
	sc3.queue_free()

	# --- people behave as their mood says ----------------------------------------------------------------------------------------
	var rs := WorldGen.new_campaign(147, ctx)
	at_village(rs, ctx, "vau")
	stage(ctx, Settlements.by_id(rs, "vau"), "resistance")
	var scg := make_scene(rs, ctx, "vau")
	await process_frame
	var greeter: VillageFolk = scg.folk.filter(func(f): return f.steps_out)[0]
	for i in 40:                          # let them get on with it first
		scg.advance(0.05)
	var left_at := greeter.pos
	scg.avatar.position = greeter.pos + Vector2(100, 0)
	var seen_states := {}
	var furthest := 0.0
	for i in 400:
		scg.advance(0.05)
		seen_states[greeter.state] = true
		if greeter.state in ["greet", "wave", "back"]:
			furthest = maxf(furthest, greeter.pos.distance_to(left_at))
	check(seen_states.has("wave") and furthest > 15.0 and furthest <= VillageFolk.GREET_PACES + 2.0, "In a village that backs the cause someone comes a few paces to greet the company (%.0f px)" % furthest)
	check(greeter.state == "busy", "...and goes back to work while the company is still there")
	var greetings := 0
	for lap in 3:                         # leave, stay away, come back, and dog their steps
		scg.avatar.position = Vector2(560, 760)
		for i in 500:
			scg.advance(0.05)
		scg.avatar.position = greeter.pos + Vector2(80, 0)
		for i in 60:
			scg.advance(0.05)
			greetings += int(greeter.state in ["greet", "wave"])
	check(greetings == 0, "Nobody greets the company twice in one visit")
	scg.queue_free()

	# the company walks about for two minutes and drags nobody along
	var walked := {}
	for mood in ["calm", "resistance", "scarce", "fearful", "punished", "night"]:
		var ws := WorldGen.new_campaign(147, ctx)
		at_village(ws, ctx, "vau")
		stage(ctx, Settlements.by_id(ws, "vau"), "resistance" if mood == "night" else mood)
		if mood == "night":
			ws.hours = 23.0
		var w := make_scene(ws, ctx, "vau")
		await process_frame
		var blocked := 0
		var followed := 0
		var turns := 0
		var near := {}
		var last := {}
		var since := {}
		for step in 2400:
			var u := float(step) * 0.05
			w.set_scripted_input(Vector2(cos(u * 0.21), sin(u * 0.34)))
			w.advance(0.05)
			for f in w.folk:
				if not w.map.passable(f.pos):
					blocked += 1
				# following = staying within reach of a moving company for longer than a crossing of paths takes
				near[f] = near.get(f, 0.0) + 0.05 if w.avatar.moving and f.moving and f.pos.distance_to(w.avatar.position) < 60.0 else maxf(0.0, near.get(f, 0.0) - 0.05)
				followed += int(near[f] > 8.0)
				if f.moving and last.has(f) and last[f] != f.facing_left:
					turns += int(u - float(since.get(f, -9.0)) < 0.6)
					since[f] = u
				last[f] = f.facing_left
		walked[mood] = {"blocked": blocked, "followed": followed, "turns": turns, "folk": w.folk.filter(func(f): return not f.role in ["boi", "ovelha"]).size(), "forge": w._hot_forge(), "smith": w._forge_open(),
			"till": w.folk.filter(func(f): return f.act == "till").size(), "rest": w.folk.filter(func(f): return f.act == "rest").size()}
		w.queue_free()
	check(walked.values().all(func(r): return r.blocked == 0), "In two minutes nobody walks through a wall, in any mood or at night")
	check(walked.values().all(func(r): return r.followed == 0), "...nobody follows the company")
	check(walked.values().all(func(r): return r.turns == 0), "...and nobody dithers left and right")
	check(walked.calm.folk >= 12 and walked.calm.folk <= 18 and walked.scarce.folk < walked.calm.folk and walked.fearful.folk < walked.scarce.folk and walked.punished.folk < walked.fearful.folk,
		"People out of doors follow the state: calm %d, scarce %d, fearful %d, punished %d" % [walked.calm.folk, walked.scarce.folk, walked.fearful.folk, walked.punished.folk])
	check(walked.night.folk < walked.calm.folk * 0.6 and walked.night.till == 0 and walked.night.rest >= 2 and not walked.night.forge and walked.night.smith,
		"At night: %d outside, none in the fields, some by the fire, the forge cold but the smith still there" % walked.night.folk)

	# a glance, then back to work, with the company still standing there
	var gs := WorldGen.new_campaign(147, ctx)
	at_village(gs, ctx, "vau")
	stage(ctx, Settlements.by_id(gs, "vau"), "calm")
	var scl := make_scene(gs, ctx, "vau")
	await process_frame
	var looked := true
	for role in ["ferreiro", "lenhador", "moleira", "lavrador"]:
		var worker: VillageFolk = scl.folk.filter(func(f): return f.role == role)[0]
		scl.avatar.position = worker.pos + Vector2(40, 12)
		var states := []
		for i in 120:
			scl.advance(0.05)
			if states.is_empty() or states[-1] != worker.state:
				states.append(worker.state)
		looked = looked and states[-1] == "busy" and "look" in states
	check(looked, "Smith, woodcutter, miller and ploughman look up once and take the work up again beside the company")
	var acts := {}
	for f in scl.folk:
		acts[f.role + "/" + f.act] = true
	check(["ferreiro/craft", "lavrador/till", "portadora/carry", "pastor/beat", "moleira/craft", "sentado/rest"].all(func(a): return acts.has(a)), "The six trades of the day are all to be seen")
	scl.talk("smith")
	for i in 60:
		scl.advance(0.05)
	var smith: VillageFolk = scl.folk.filter(func(f): return f.speaks == "smith")[0]
	check(smith.held and not smith.striking(), "Whoever is being spoken to stops and listens")
	scl.queue_free()

	# doors, the road and the three places stay clear in every village
	var clear_ok := true
	for s in rs.settlements:
		if s.kind != "village":
			continue
		var vs2 := make_scene(rs, ctx, s.id)
		await process_frame
		for f in vs2.folk:
			if f.act in ["carry", "beat", "graze"]:
				if f.legs.any(func(l): return l.is_empty()):
					print("  no way: ", s.id, " ", f.role, f.post)
					clear_ok = false
				continue
			for h in vs2.plan.houses:
				if f.post.distance_to(h.front) < 12.0:
					print("  in a doorway: ", s.id, " ", f.role, f.post)
					clear_ok = false
			for q: Vector2 in vs2.plan.paths[0].points.slice(0, -2):
				if f.post.distance_to(q) < 12.0:
					print("  on the road: ", s.id, " ", f.role, f.post)
					clear_ok = false
		vs2.queue_free()
	check(clear_ok, "Nobody is posted in a doorway or in the middle of the road, and every carrier has a way, in all eleven villages")

	var said_ok := true
	for m in VillageLook.MOODS:
		var ps := WorldGen.new_campaign(147, ctx)
		at_village(ps, ctx, "vau")
		stage(ctx, Settlements.by_id(ps, "vau"), m)
		var pt := make_scene(ps, ctx, "vau")
		pt.strings.locale = "pt-PT"
		for who in ["chief", "keeper", "smith"]:
			for o in pt.options(who):
				if (not o.enabled and not pt.strings._all["pt-PT"].has("why." + str(o.why))) or " 0 " in o.label or " 1 " in o.label:
					print("  ", m, " ", who, " ", o)
					said_ok = false
			pt.talk(who)
			said_ok = said_ok and pt.options(who)[pt.hud._picked].enabled
			pt.close_dialogue()
		pt.queue_free()
	check(said_ok, "Every refusal is given in Portuguese, nothing is sold by the nought, and the first lit answer is one that can be taken")
	var fs := WorldGen.new_campaign(147, ctx)
	at_village(fs, ctx, "vau")
	stage(ctx, Settlements.by_id(fs, "vau"), "fearful")
	var scf := make_scene(fs, ctx, "vau")
	await process_frame
	var shy: VillageFolk = scf.folk.filter(func(f): return f.manner == "shy" and f.act == "craft")[0]
	scf.avatar.position = shy.pos + Vector2(60, 0)
	for i in 400:
		scf.advance(0.05)
	check(shy.pos.distance_to(shy.home) < 5.0 and shy.sprite.modulate.a < 0.05, "In a fearful village they go indoors when the company comes near")
	scf.avatar.position = Vector2(560, 760)
	for i in 700:
		scf.advance(0.05)
	check(shy.pos.distance_to(shy.post) < 5.0 and shy.sprite.modulate.a > 0.95 and shy.state == "busy", "...and come out to their work again once it has gone")
	scf.queue_free()
	var hashes := []
	for k in 2:
		var ds := WorldGen.new_campaign(147, ctx)
		at_village(ds, ctx, "vau")
		var dsc := make_scene(ds, ctx, "vau")
		await process_frame
		dsc.set_scripted_input(Vector2(0.3, -1))
		for i in 150:
			dsc.advance(0.05)
		hashes.append(str(dsc.folk.map(func(f): return f.pos)).sha256_text() + str(dsc.avatar.position))
		dsc.queue_free()
	check(hashes[0] == hashes[1], "Same village, same steps, same people in the same places")
	# --- the edge ---------------------------------------------------------------------------------------------------------------------
	var held_in := true
	for dir in 16:
		quiet_map_walk(sc, dir)
		held_in = held_in and Rect2(16, 16, VillageLayout.W * 16 - 32, VillageLayout.H * 16 - 32).has_point(sc.avatar.position) or not sc.exit_here().is_empty()
	check(held_in, "Whichever way the company walks, wall, rail, thicket or rock stops it, or the road out does")

	# --- what the village shows ------------------------------------------------------------------------------------------------------
	var shown := {}
	for mood in ["calm", "resistance", "fearful", "scarce", "punished"]:
		var ms := WorldGen.new_campaign(147, ctx)
		stage(ctx, Settlements.by_id(ms, "vau"), mood)
		at_village(ms, ctx, "vau")
		var msc := make_scene(ms, ctx, "vau")
		await process_frame
		var pictures := []
		for c in msc.renderer.depth.get_children():
			if c is Sprite2D and c.texture != null:
				pictures.append(c.texture.resource_path.get_file().get_basename())
		shown[mood] = pictures
		check(not pictures.any(func(n): return n.begins_with("ruin")) and msc.folk.all(func(f): return f.role != "fundeiro"), "%s: no borrowed ruins and no slingers standing in for villagers" % mood)
		msc.queue_free()
	check("v_forge_lit" in shown.calm and "v_granary_full" in shown.calm and not shown.calm.any(func(n): return n.ends_with("burnt")), "A healthy village has a roofed forge at work and a full store, and nothing burnt")
	check("v_granary_low" in shown.scarce and not "v_granary_full" in shown.scarce, "Scarcity is read in the open store")
	check(["v_forge_burnt", "v_granary_burnt", "v_hut_burnt"].all(func(n): return n in shown.punished), "After the punishment forge, store and houses stand burnt")

	# --- the interface stays out of the way -----------------------------------------------------------------------------------------
	var quiet := make_scene(WorldGen.new_campaign(147, ctx), ctx, "vau")
	await process_frame
	var labels := 0
	for n in quiet.hud.find_children("*", "Label", true, false):
		if not quiet.hud.panel.is_ancestor_of(n) and n.visible and n.text != "":
			labels += 1
	check(not quiet.hud.panel.visible and labels == 1 and quiet.hud.way_out.is_visible_in_tree(), "After the first village there is only the name and the way out (%d labels, no panel)" % labels)
	quiet.advance(0.05)
	check(not quiet.hud.prompt.visible, "No prompt unless someone is within reach")
	quiet.queue_free()

	# --- R6A.1: leaving, from anywhere -------------------------------------------------------------------------------------------------
	var here := WorldGen.new_campaign(147, ctx)
	at_village(here, ctx, "vau")
	var go := make_scene(here, ctx, "vau")
	await process_frame
	var kept := digest(go.state)
	var gone := [0]
	go.returned.connect(func(): gone[0] += 1)
	var hit := func(code: Key) -> void:
		var e := InputEventKey.new()
		e.keycode = code
		e.pressed = true
		go._unhandled_input(e)
	for code in [KEY_TAB, KEY_ESCAPE]:
		hit.call(code)
		check(go.talking == "leave" and go.hud.panel.visible and go.hud.speaker.text == "Leave Vau?" and gone[0] == 0, "%s asks first" % OS.get_keycode_string(code))
		hit.call(KEY_ESCAPE)
		check(go.talking == "" and not go.hud.panel.visible and gone[0] == 0, "and Escape stays")
	go.hud.way_out.pressed.emit()
	go.choose(1)
	check(go.talking == "" and gone[0] == 0, "the button asks the same, and the second answer stays")
	go.talk("chief")
	hit.call(KEY_TAB)
	check(go.talking == "chief", "in the middle of a conversation Tab does not walk out on it")
	hit.call(KEY_ESCAPE)
	check(go.talking == "" and gone[0] == 0, "Escape ends the conversation, not the visit")
	go.talk("keeper")
	(go.hud.options.get_child(1) as Button).grab_focus()
	hit.call(KEY_ENTER)
	check(go.talking == "keeper" and go.last_reply.get("given", 0) > 0, "Enter gives the answer that is lit: %s" % str(go.last_reply))
	hit.call(KEY_ESCAPE)
	kept = digest(go.state)
	hit.call(KEY_TAB)
	hit.call(KEY_ENTER)
	hit.call(KEY_TAB)
	check(gone[0] == 1 and go.ended and digest(go.state) == kept, "answered, it leaves once and changes nothing in the campaign")
	go.queue_free()

	# --- through the real campaign view ---------------------------------------------------------------------------------------------
	var game := GameRoot.new()
	root.add_child(game)
	game.set_process(false)
	game.autosave_path = "user://test_village.save"
	await process_frame
	game._start(WorldGen.new_campaign(147, game.ctx))
	at_village(game.state, game.ctx, "vau")
	game.state.company.silver = 50
	var h0: float = game.state.hours
	game._on_command("act", ["vau", "enter"])
	await process_frame
	var vs := game.place as VillageScene2D
	check(vs != null and not game.world.visible and not game.hud_layer.visible, "The campaign hands the screen to the village")
	game._process(5.0)
	check(game.state.hours == h0, "The world waits while the company is in the village")
	vs.avatar.place_at(vs.plan.spots.granary)
	vs.advance(0.05)
	vs.talk("keeper")
	vs.choose(0)
	check(FileAccess.file_exists("user://test_village.save"), "A deal is autosaved the moment it is struck")
	var disk := SaveGame.read("user://test_village.save", game.ctx)
	check(disk.ok and int(disk.state.company.silver) == int(game.state.company.silver) and int(disk.state.company.silver) < 50, "...and the file holds the new silver")
	vs.leave()
	await process_frame
	check(game.place == null and game.world.visible and game.hud_layer.visible, "Leaving gives the map back")
	check(Interactions.available(game.state, game.ctx, "vau").any(func(a): return a.id == "recruit"), "The map's own panel still works on the same state")
	game.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_village.save"))

	print("=== Villages: %d checks, %d failed ===" % [checks, failed])
	quit(1 if failed else 0)
