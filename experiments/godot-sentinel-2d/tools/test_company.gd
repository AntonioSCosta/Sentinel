extends SceneTree
## V0.10b.1 leading the company: night camps, rations, hospitality, wounded left with friends, what the interface says
## about it, and the save. Scenarios A to G are the seven situations of the design brief.
##   godot --headless --path . --script res://tools/test_company.gd

var checks := 0
var failed := 0
var ctx: SimContext
var say := Strings.new()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
	print("[%s] %s" % ["PASS" if ok else "FAIL", what])


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	ctx = SimContext.load_from()
	night_march()
	rations()
	hospitality()
	wounded_with_friends()
	no_teleport()
	village_rations()
	long_chase()
	outlook_tells_the_truth()
	persistence()
	situations()
	exploits()
	await interface()
	words()
	print("=== Company: %d checks, %d failed ===" % [checks, failed])
	quit(1 if failed else 0)


func fresh(at := "", km := Vector2.ZERO) -> Dictionary:
	var s := WorldGen.new_campaign(147, ctx)
	for p in s.romans:
		p.active = false   # nobody interferes unless the check is about Rome
	if at != "":
		put(s, ctx.region.site_pos(at) + km)
		Exploration.tick(s, ctx)   # it has eyes: it knows the place it stands in
	return s


func put(s: Dictionary, p: Vector2) -> void:
	s.company.pos = [p.x, p.y]
	s.company.path = []
	s.company.target = null


func hurt(s: Dictionary, n: int, health := 40.0) -> void:
	var men: Array = s.company.warriors.filter(func(w): return w.archetype != "chefe")
	for i in n:
		men[i].health = health


func friend(s: Dictionary, id: String, trust := 60.0) -> Dictionary:
	var v := Settlements.by_id(s, id)
	v.trust = trust
	v.fear = 5.0
	v.hungry = false
	v.situation = "free"
	v.food = float(v.families) * 4.0
	v.posture = Settlements.posture_for(ctx, Settlements.margin(ctx, v), v.posture)
	return v


func days(s: Dictionary, n: int) -> void:
	for i in n * 24:
		WorldSim.step(s, ctx, 4)


func morale(s: Dictionary) -> float:
	return s.company.warriors.reduce(func(a, w): return a + float(w.morale), 0.0) / s.company.warriors.size()


func trek(camp: bool) -> Dictionary:
	var s := fresh("vau")
	Commands.standing_order(s, "night_camp", camp)
	var far := Vector2.ZERO
	for id in ctx.region.sites:
		var p := ctx.region.site_pos(id)
		if p.distance_to(ctx.region.site_pos("vau")) > far.distance_to(ctx.region.site_pos("vau")) and Commands.move_to(s.duplicate(true), ctx, p).ok:
			far = p
	Commands.move_to(s, ctx, far)
	var h0 := float(s.hours)
	var worst := 0.0
	var moved_at_night := false
	while not s.company.path.is_empty() and float(s.hours) - h0 < 400.0:
		var before := Vision.company_pos(s)
		var asleep := Company.camped(s, ctx)
		WorldSim.step(s, ctx, 1)
		if asleep and Company.camped(s, ctx) and Vision.company_pos(s) != before:
			moved_at_night = true
		worst = maxf(worst, float(s.company.fatigue))
	return {"hours": float(s.hours) - h0, "worst": worst, "moved": moved_at_night, "left": s.company.path.size()}


func night_march() -> void:
	var on := trek(false)
	var camp := trek(true)
	print("  night march %.0f h, fatigue up to %.0f | camps %.0f h, fatigue up to %.0f" % [on.hours, on.worst, camp.hours, camp.worst])
	check(on.left == 0 and camp.left == 0, "both ways of marching get there")
	check(camp.hours > on.hours, "camping at night costs time, even on a road long enough to tire who never sleeps")
	check(camp.worst < on.worst - 15.0, "marching through the night wears the men out")
	check(not camp.moved, "nobody marches while the company is camped")
	var evening := []
	for camping in [false, true]:
		var e := fresh("vau")
		e.hours = 20.0
		Commands.standing_order(e, "night_camp", camping)
		Commands.move_to(e, ctx, ctx.region.site_pos("mata_escura"))
		while not e.company.path.is_empty() and float(e.hours) < 100.0:
			WorldSim.step(e, ctx, 1)
		evening.append(float(e.hours) - 20.0)
	print("  leaving at 20h: marches %.1f h, camps %.1f h" % evening)
	check(evening[1] > evening[0] + 6.0, "setting out at dusk, the night march is there before the camp breaks up")
	var s := fresh("vau")
	Commands.standing_order(s, "night_camp", true)
	s.hours = 23.0
	Commands.move_to(s, ctx, ctx.region.site_pos("souto"))
	check(Company.camped(s, ctx), "at 23h a company ordered to camp sleeps")
	s.intel.known["x"] = {"goal": "pursue", "h": s.hours, "pos": s.company.pos, "men": 20, "kind": "patrol"}
	check(not Company.camped(s, ctx), "but not with a hunt on its heels")
	s.intel.known.erase("x")
	s.hours = 12.0
	check(not Company.camped(s, ctx), "nor by day")


func rations() -> void:
	var full := fresh("mata_escura", Vector2(3, 0))
	hurt(full, 3)
	full.company.food = 40.0
	var short := full.duplicate(true)
	Commands.standing_order(short, "short_rations", true)
	var need := Company.food_per_day(full, ctx, "plain")
	check(is_equal_approx(Company.food_per_day(short, ctx, "plain"), need * 0.5), "short rations halve what the company eats")
	Commands.rest(full); Commands.rest(short)
	days(full, 2); days(short, 2)
	check(float(short.company.food) > float(full.company.food), "and the food lasts")
	check(morale(short) < morale(full), "spirits pay for it")
	var a: float = full.company.warriors.map(func(w): return float(w.health)).min()
	var b: float = short.company.warriors.map(func(w): return float(w.health)).min()
	check(b < a and b > 40.0, "wounds mend, but slower")
	var starve := fresh("mata_escura", Vector2(3, 0))
	starve.company.food = 0.0
	for i in 12:
		Company.day(starve, ctx)
	check(starve.company.warriors.all(func(w): return float(w.health) >= float(ctx.rules.health.wounded_below)), "hunger alone never leaves a man unable to fight")


func hospitality() -> void:
	var s := fresh("souto")
	var v := friend(s, "souto")
	check(v.posture == "amiga" or v.posture == "comprometida", "a trusted village is a friend")
	Commands.rest(s)
	var mine := float(s.company.food)
	var theirs := float(v.food)
	var trust := float(v.trust)
	Company.day(s, ctx)
	var need := Company.food_per_day(s, ctx, "plain")
	check(mine - float(s.company.food) < need, "a friend puts food on the table")
	check(is_equal_approx(float(v.food) + (need - (mine - float(s.company.food))), theirs), "and it comes out of the village's own store")
	Company.day(s, ctx); Company.day(s, ctx)
	check(float(v.trust) == trust, "three nights are welcome")
	Company.day(s, ctx)
	check(float(v.trust) < trust, "the fourth is a burden")
	check(s.chronicle.any(func(e): return e.code == "overstayed"), "and the player is told once")
	put(s, ctx.region.site_pos("mata_escura"))
	var n := int(v.guest_nights)
	Company.day(s, ctx)
	check(int(v.guest_nights) == n - 1, "nights away are forgiven")
	v.food = Settlements.spare_food(v) * 0.0
	check(Company.host_share(ctx, v) == 0.0, "a village with nothing above its winter store gives nothing")
	v.food = float(v.families) * 4.0
	v.hungry = true
	put(s, ctx.region.site_pos("souto"))
	check(not Company._in_haven(s, ctx, ctx.region.site_pos("souto")), "a hungry village cannot nurse a band")


func wounded_with_friends() -> void:
	var s := fresh("souto")
	var v := friend(s, "souto")
	check(Commands.leave_wounded(s, ctx, "souto").why == "no_wounded", "nobody to leave when all are well")
	hurt(s, 4)
	for w in s.company.warriors:
		if w.archetype == "chefe":
			w.health = 40.0
	var slow := Company.travel_factor(s, ctx)
	var all: int = s.company.warriors.size()
	var acts := Interactions.available(s, ctx, "souto").filter(func(a): return a.id == "leave_wounded")
	check(acts.size() == 1 and acts[0].enabled, "the friendly village offers to take them")
	var kit := Company.equipped_ids(s).size()
	var r := Interactions.run(s, ctx, "souto", "leave_wounded")
	check(r.ok and r.left == 4 and s.company.warriors.size() == all - 4, "the wounded stay, Viriato never does")
	check(s.company.warriors.any(func(w): return w.archetype == "chefe"), "he is still with the company")
	check(Company.equipped_ids(s).size() == kit, "their weapons stay theirs")
	put(s, ctx.region.site_pos("mata_escura"))
	var food := float(v.food)
	Company._mend(s, ctx)
	check(float(v.food) < food, "the village feeds them")
	for i in 6:
		Company._mend(s, ctx)
	check(Company.mending(s).size() == 4, "they wait for the company")
	put(s, ctx.region.site_pos("souto"))
	WorldSim.step(s, ctx, 1)
	check(Company.mending(s).is_empty() and s.company.warriors.size() == all, "and join it when it comes back")
	check(s.company.warriors.all(func(w): return not w.has("at")), "with no trace left on their record")
	hurt(s, 2, 25.0)
	Commands.leave_wounded(s, ctx, "souto")
	var fallen: int = s.company.fallen.size()
	Company.searched(s, ctx, v)
	check(Company.mending(s).is_empty() and s.company.fallen.size() == fallen + 2, "a Roman search kills men this badly hurt")
	put(s, ctx.region.site_pos("souto"))
	hurt(s, 1, 60.0)
	Commands.leave_wounded(s, ctx, "souto")
	v.situation = "burnt"
	Company._mend(s, ctx)
	WorldSim.step(s, ctx, 1)
	check(Company.mending(s).is_empty(), "if the village burns, the company standing there takes them back")
	hurt(s, 1)
	check(not Commands.leave_wounded(s, ctx, "souto").ok, "nobody is left in ashes")
	check(slow <= 1.0, "marching with wounded is never faster")


## Leaves `n` wounded at Souto and walks away.
func left_behind(n: int, health := 40.0) -> Dictionary:
	var s := fresh("souto")
	friend(s, "souto")
	hurt(s, n, health)
	Commands.leave_wounded(s, ctx, "souto")
	put(s, ctx.region.site_pos("mata_escura"))
	return s


## A change in the village never moves a man across the map: the company has to go and get him.
func no_teleport() -> void:
	for turn in ["burnt", "colabora"]:
		var s := left_behind(3)
		var v := Settlements.by_id(s, "souto")
		if turn == "burnt":
			v.situation = "burnt"
		else:
			v.posture = "colabora"
		var men: int = s.company.warriors.size()
		var food := float(v.food)
		var health: Array = Company.mending(s).map(func(w): return w.health)
		Company._mend(s, ctx)
		WorldSim.step(s, ctx, 1)
		check(Company.mending(s).size() == 3 and s.company.warriors.size() == men, "%s: nobody crosses the map on his own" % turn)
		check(float(v.food) <= food + 0.5 and Company.mending(s).map(func(w): return w.health) == health, "%s: in hiding they are neither fed nor healed" % turn)
		var back: Dictionary = SaveGame.deserialize(SaveGame.serialize(s), ctx).state
		check(Company.mending(back).size() == 3, "%s: they are still there after loading" % turn)
		put(back, ctx.region.site_pos("souto"))
		WorldSim.step(back, ctx, 1)
		check(Company.mending(back).is_empty() and back.company.warriors.size() == men + 3, "%s: the company collects them, fit or not" % turn)
	var p := left_behind(3, 80.0 - 40.0)
	var host := Settlements.by_id(p, "souto")
	var n: int = p.company.warriors.size()
	p.rome.attention = 100.0
	Company.searched(p, ctx, host)
	Company._mend(p, ctx)
	check(p.company.warriors.size() == n and Company.mending(p).size() == 3, "a punished village keeps whoever survives the search")


## The wounded eat from what their hosts have above the winter reserve, and only the fed ones mend.
func village_rations() -> void:
	var ration := float(ctx.rules.care.left_food_day)
	var heal := float(ctx.rules.health.heal_day.haven)
	var mended := func(s, before): return Company.mending(s).filter(func(w): return float(w.health) > before).size()
	for c in [[1, 10.0, 1], [4, 2.0 * ration, 2], [3, 0.0, 0], [3, ration * 0.9, 0]]:
		var s := left_behind(c[0], 20.0)
		var v := Settlements.by_id(s, "souto")
		v.food = float(v.families) + float(c[1])
		var food := float(v.food)
		Company._mend(s, ctx)
		check(mended.call(s, 20.0) == c[2] and is_equal_approx(food - float(v.food), c[2] * ration),
			"%d wounded, %.2f spare: %d fed and healed, the store loses just that" % c)
		check(float(v.food) >= float(v.families), "and the winter reserve is never touched")
	var s := left_behind(2, 20.0)
	var v := Settlements.by_id(s, "souto")
	v.food = float(v.families) + ration
	Company._mend(s, ctx); Company._mend(s, ctx)
	var hp: Array = Company.mending(s).map(func(w): return float(w.health))
	hp.sort()
	check(hp == [20.0, 20.0 + heal], "when the surplus runs out the healing stops")
	v.food = float(v.families) + 10.0
	Company._mend(s, ctx)
	check(Company.mending(s).all(func(w): return float(w.health) > 20.0), "and resumes when the village is resupplied")
	v.hungry = true
	var food := float(v.food)
	hp = Company.mending(s).map(func(w): return w.health)
	Company._mend(s, ctx)
	check(float(v.food) == food and Company.mending(s).map(func(w): return w.health) == hp, "a hungry village feeds and heals nobody")
	var t := left_behind(3, 20.0)
	Settlements.by_id(t, "souto").food = float(Settlements.by_id(t, "souto").families) + ration
	var twin := t.duplicate(true)
	Company._mend(t, ctx); Company._mend(twin, ctx)
	check(str(t) == str(twin), "who eats first is the same every time")


## The company only knows what it last saw, and assumes a chase goes on as long as Rome's parties keep one up.
func long_chase() -> void:
	var s := fresh("vau")
	Commands.standing_order(s, "night_camp", true)
	s.hours = 23.0
	Commands.move_to(s, ctx, ctx.region.site_pos("souto"))
	var give_up := float(ctx.rules.patrol.lose_track_hours)
	s.intel.known["x"] = {"goal": "pursue", "h": s.hours - (give_up - 1.0), "pos": s.company.pos, "men": 20, "kind": "patrol"}
	check(not Company.camped(s, ctx), "a pursuer out of sight for a while is not forgotten")
	s.intel.known.x.h = s.hours - give_up - 0.5
	check(Company.camped(s, ctx), "once Rome would have given up, the men sleep")
	s.intel.known.x.h = s.hours
	s.intel.known.x.goal = "route"
	check(Company.camped(s, ctx), "a party seen turning away no longer keeps them up")
	s.intel.known.erase("x")
	s.romans[0].active = true
	s.romans[0].goal = {"kind": "pursue", "last": s.company.pos, "seen": s.hours}
	check(Company.camped(s, ctx), "and a chase the company knows nothing about changes nothing")


func outlook_tells_the_truth() -> void:
	for id in ["mata_escura", "souto"]:
		var s := fresh(id)
		hurt(s, 3, 30.0)
		s.company.food = 60.0
		s.hours = 12.0
		var o := Company.outlook(s, ctx, Vision.company_pos(s))
		Commands.rest(s)
		var h := 0
		while Company.fit_count(s, ctx) < s.company.warriors.size() and h < 400:
			WorldSim.step(s, ctx, 4)
			h += 1
		var took: float = float(s.hours) - 12.0
		check(o.fit_hours > 0 and absf(took - float(o.fit_hours)) <= 24.0, "%s: promised %d h, took %.0f h" % [id, o.fit_hours, took])
	var region := ctx
	ctx = SimContext.micro_valley()
	var v := WorldGen.new_campaign(147, ctx)
	put(v, ctx.region.site_pos("vau"))
	for r in v.romans:
		r.active = false
	friend(v, "vau")
	hurt(v, 3, 30.0)
	v.company.food = 15.0
	v.hours = 9.0
	var cure := Company.outlook(v, ctx, Vision.company_pos(v))
	Commands.rest(v)
	while Company.fit_count(v, ctx) < v.company.warriors.size() and float(v.hours) < 21.0:
		WorldSim.step(v, ctx, 1)
	check(cure.meals > 0 and absf(15.0 - float(v.company.food) - cure.meals) < 0.01, "in the valley the healing costs what was promised: %d food" % cure.meals)
	check(absf(float(v.hours) - 9.0 - cure.fit_hours) <= 1.0, "and takes the hours it said")
	ctx = region
	var open := fresh("mata_escura", Vector2(4, 0))
	hurt(open, 3, 30.0)
	var there := Company.outlook(open, ctx, Vision.company_pos(open))
	var inn := Company.outlook(open, ctx, ctx.region.site_pos("mata_escura"))
	check(there.fit_hours > inn.fit_hours, "a refuge mends men faster than the open")
	check(not there.better.is_empty() and inn.better.is_empty(), "and the open names a better place")
	var risky := fresh("souto")
	friend(risky, "souto")
	var calm := CompanyWords.camp(risky, ctx, say, Vision.company_pos(risky))
	risky.rome.attention = 100.0
	check(not "punishing" in calm and "punishing" in CompanyWords.camp(risky, ctx, say, Vision.company_pos(risky)), "a hunted band is told what its hosts risk")
	var before := JSON.stringify(open)
	Company.outlook(open, ctx, Vision.company_pos(open))
	check(JSON.stringify(open) == before, "asking changes nothing")


func persistence() -> void:
	var s := fresh("souto")
	friend(s, "souto")
	hurt(s, 3)
	Commands.leave_wounded(s, ctx, "souto")
	Commands.standing_order(s, "night_camp", true)
	Commands.standing_order(s, "short_rations", true)
	Commands.move_to(s, ctx, ctx.region.site_pos("vau"))
	var back: Dictionary = SaveGame.deserialize(SaveGame.serialize(s), ctx).state
	check(Company.mending(back).size() == 3 and back.company.night_camp and back.company.short_rations, "orders and mending men survive the save")
	WorldSim.step(s, ctx, 400); WorldSim.step(back, ctx, 400)
	check(str(SaveGame.normalize(s)) == str(SaveGame.normalize(back)), "a loaded campaign goes on exactly as the one that was never saved")
	var old := WorldGen.new_campaign(9, ctx)
	for k in ["mending", "night_camp", "short_rations"]:
		old.company.erase(k)
	for v in old.settlements:
		v.erase("guest_nights")
	WorldSim.step(old, ctx, 400)
	check(old.over == null and Company.mending(old).is_empty(), "a save from before V0.10b.1 plays on")
	var twin := fresh("souto")
	twin.company["mending"] = [twin.company.warriors[1].duplicate(true)]
	twin.company.mending[0]["at"] = "souto"
	check(SaveGame._check(twin) != "", "a man cannot be in two places")


## What each situation of the brief leaves the player to weigh.
func situations() -> void:
	var line := func(k, s): print("  %s  %s\n     %s" % [k, CompanyWords.condition(s, ctx, say), CompanyWords.camp(s, ctx, say, Vision.company_pos(s))])
	var a := fresh("vau", Vector2(3, 0))
	line.call("A", a)
	check(Company.outlook(a, ctx, Vision.company_pos(a)).fit_hours == 0 and Company.load_factor(a, ctx) <= 1.0, "A: a healthy company has no reason to stop")
	var b := fresh("vau", Vector2(3, 0))
	b.company.fatigue = 80.0
	line.call("B", b)
	check(Company.travel_factor(b, ctx) < Company.travel_factor(a, ctx), "B: tired men march slower")
	var c := fresh("vau", Vector2(3, 0))
	hurt(c, 5)
	line.call("C", c)
	var co := Company.outlook(c, ctx, Vision.company_pos(c))
	check(co.fit_hours > 24 and not co.better.is_empty(), "C: wounded, the choice is days here or a walk to somebody better")
	var d := fresh("souto")
	friend(d, "souto")
	d.company.food = 3.0
	line.call("D", d)
	var hungry := d.duplicate(true)
	put(hungry, ctx.region.site_pos("souto") + Vector2(4, 0))
	check(Company.outlook(d, ctx, Vision.company_pos(d)).food_days > Company.outlook(hungry, ctx, Vision.company_pos(hungry)).food_days, "D: food goes further at a friend's table")
	var e := fresh("souto")
	var poor := friend(e, "souto")
	poor.hungry = true
	poor.food = float(poor.families) * 0.3
	e.company.food = 3.0
	hurt(e, 3)
	line.call("E", e)
	check(Commands.village_service(e, ctx, "souto", "provisions").why == "no_spare" and Company.outlook(e, ctx, Vision.company_pos(e)).place == "hungry", "E: a hungry village says no, and says why")
	check(not Commands.leave_wounded(e, ctx, "souto").ok, "E: nor can it take the wounded")
	var f := fresh("vau", Vector2(3, 0))
	f.company.fatigue = 75.0
	Commands.standing_order(f, "night_camp", true)
	f.hours = 23.0
	Commands.move_to(f, ctx, ctx.region.site_pos("mata_escura"))
	var pid: String = f.romans[0].id
	f.intel.known[pid] = {"goal": "pursue", "h": f.hours, "pos": [f.company.pos[0] + 2.0, f.company.pos[1]], "men": 30, "kind": f.romans[0].kind}
	line.call("F", f)
	check(not Company.outlook(f, ctx, Vision.company_pos(f)).romans.is_empty() and not Company.camped(f, ctx), "F: the hunt is named and the company does not sleep in front of it")
	var g := fresh("mata_escura")
	hurt(g, 6)
	g.company.fatigue = 90.0
	g.company.food = 30.0
	for w in g.company.warriors:
		w.morale = 35.0
	line.call("G", g)
	Commands.rest(g)
	days(g, 6)
	check(Company.fit_count(g, ctx) >= g.company.warriors.size() - 1 and float(g.company.fatigue) == 0.0 and morale(g) > 40.0, "G: six days in a refuge put a beaten company back on its feet")


func exploits() -> void:
	var s := fresh("souto")
	friend(s, "souto", 90.0)
	s.company.food = 0.0
	Commands.rest(s)
	var v := Settlements.by_id(s, "souto")
	var keep := float(v.food) - Settlements.spare_food(v)
	for i in 60:
		Company.day(s, ctx)
	check(float(v.food) >= keep - 0.01, "sixty nights as guests never touch the winter store")
	check(float(v.trust) < 40.0, "and wear the friendship out")
	var t := fresh("souto")
	friend(t, "souto")
	hurt(t, 3)
	Commands.leave_wounded(t, ctx, "souto")
	var n: int = t.company.warriors.size()
	WorldSim.step(t, ctx, 1)
	check(t.company.warriors.size() == n, "leaving and calling them back does not mend anyone")
	t.encounter.pending = {"x": 1}
	check(not Commands.standing_order(t, "night_camp", true).ok and not Commands.leave_wounded(t, ctx, "souto").ok, "no orders of the road in the middle of a fight")
	check(not Commands.standing_order(fresh(), "fly", true).ok, "unknown orders are refused")


func interface() -> void:
	var g := GameRoot.new()
	root.add_child(g)
	g.set_process(false)
	await process_frame
	var s := fresh("souto")
	friend(s, "souto")
	hurt(s, 3)
	g._start(s)
	await process_frame
	g._on_command("order", ["night_camp", true])
	check(g.state.company.night_camp, "the company panel gives the standing order through the real game root")
	g.hud._toast_left = 0.0
	g.hud.refresh(0.0)
	await process_frame
	g._on_command("rest", [])
	check("Souto" in g.hud._toast.text and "wounded" in g.hud._toast.text.to_lower(), "resting tells what this place means: " + g.hud._toast.text)
	for i in 3:
		g.hud.refresh(0.0)
		await process_frame
	check(g.hud._toast.size.y < 110.0 and g.hud._toast.size.x < 700.0, "in a few lines, not over half the map: %s" % g.hud._toast.size)
	g._on_command("act", ["souto", "leave_wounded"])
	check(Company.mending(g.state).size() == 3, "the place panel leaves the wounded")
	g.hud.toggle_roster()
	g.hud.refresh(0.0)
	await process_frame
	var panel: Node = g.hud.find_children("*", "CompanyPanel", true, false)[0] if not g.hud.find_children("*", "CompanyPanel", true, false).is_empty() else g.hud
	check(panel.find_children("*", "ProgressBar", true, false).is_empty(), "the company panel has no bars")
	check(panel.find_children("*", "Label", true, false).any(func(l): return "mending at" in l.text), "and says who is away")
	g.queue_free()


## Every sentence exists in both languages with the same holes, and none leaks its key.
func words() -> void:
	var keep := say.locale
	for loc in ["en", "pt-PT"]:
		say.locale = loc
		for id in ["mata_escura", "souto", "vau"]:
			var s := fresh(id, Vector2(0.0, 0.0))
			hurt(s, 2)
			s.company.fatigue = 50.0
			s.company.food = 2.0
			var t: String = CompanyWords.condition(s, ctx, say) + " " + CompanyWords.camp(s, ctx, say, Vision.company_pos(s))
			check(not "camp." in t and not "cond." in t and not "{" in t, "%s %s: %s" % [loc, id, t])
	say.locale = keep
