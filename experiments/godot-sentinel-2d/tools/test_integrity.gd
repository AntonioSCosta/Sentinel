extends SceneTree
## R6B validation: nobody makes anything out of nothing. Thousands of random orders, with saves in between, against a
## count of all the silver and goods there are; and battles by day, by night and in the rain counted once.
##   godot --headless --path . -s res://tools/test_integrity.gd [-- --part=orders|days|load|robbers|skies]

const Play := preload("res://tools/play_places.gd")
const VAU := Vector2(3.5, 5.5)
const SEEDS := 40
const ORDERS := 150

var ctx: SimContext
var checks := 0
var failures := 0


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok: failures += 1
	print("  [%s] %s" % ["PASS" if ok else "FAIL", what])


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var part := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="): part = a.get_slice("=", 1)
	ctx = SimContext.micro_valley()
	for t in [["orders", _orders], ["days", _days], ["load", _load], ["robbers", _robbers], ["skies", _skies]]:
		if part in ["", t[0]]:
			print("\n" + str(t[0]))
			await t[1].call()
	print("\nINTEGRITY: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


## All the silver and goods there are, those lying on the works in hand among them. A finished work counts as what it took.
func all_of(s: Dictionary) -> Dictionary:
	var c: Dictionary = s.company
	var out := {"silver": int(c.silver), "food": float(c.food)}
	for good in Trade.goods(ctx):
		if good != "food": out[good] = 0
	for it in c.items: out[it.kind] += 1
	for good in c.get("materials", {}): out[good] += int(c.materials[good])
	var made: Dictionary = c.get("works", {}).duplicate()
	var j := Works.job(s)
	if j.get("what", "") == "build": made[j.kind] = int(made.get(j.kind, 0)) + int(j.left)
	for kind in made:
		for good in ctx.rules.works[kind].needs: out[good] += int(made[kind]) * int(ctx.rules.works[kind].needs[good])
	for d in s.settlements + s.bands.filter(func(b): return b.active):
		out.silver += int(d.get("silver", 0))
		out.food += float(d.food)
		for good in d.get("goods", {}): out[good] += int(d.goods[good])
	out.food = snappedf(out.food, 0.001)
	return out


## The company in Vau with a merchant beside it, a purse and something of everything.
func stall(seed: int) -> Dictionary:
	var s := WorldGen.new_campaign(seed, ctx)
	for x in s.romans: x.active = false
	for b in s.bands: b.active = false
	s.company.pos = [VAU.x, VAU.y]
	s.company.path = []
	s.company.silver = 70
	s.company.food = 30.0
	Company.stow(s, "timber", 10)
	Company.stow(s, "straw", 10)
	for kind in ["pilum", "gladius", "caetra"]: Company.add_item(s, kind)
	Trade._arrive(s, ctx, "reburrus")
	Rome.party(s, "merchant_reburrus").pos = [VAU.x, VAU.y]
	return s


## One order at random, as the windows would send it, sensible or not. What it was.
func order(s: Dictionary, dice: RandomNumberGenerator) -> String:
	var c: Dictionary = s.company
	var who: String = ["vau", "merchant_reburrus"][dice.randi() % 2]
	var man: Dictionary = c.warriors[dice.randi() % c.warriors.size()]
	match dice.randi() % 8:
		0, 1, 2:
			var lines := {}
			for i in 1 + dice.randi() % 3:
				var goods := Trade.goods(ctx)
				lines[goods[dice.randi() % goods.size()]] = dice.randi_range(-6, 8)
			Trade.quote(s, ctx, who, lines)
			return "deal" if Commands.deal(s, ctx, who, lines).ok else "refused"
		3: Commands.make(s, ctx, ["stakes", "fire_roll"][dice.randi() % 2], 1 + dice.randi() % 3)
		4: Commands.stop_work(s, ctx)
		5:
			if not c.items.is_empty(): Commands.equip(s, ctx, man.id, c.items[dice.randi() % c.items.size()].id)
		6: Commands.unequip(s, man.id, ["weapon", "shield", "armor"][dice.randi() % 3])
		7: Interactions.run(s, ctx, "vau", "smith")
	return "other"


func _orders() -> void:
	var made := []
	var broken := []
	var stripped := []
	var heavy := []
	var changed := []
	var deals := 0
	for seed in SEEDS:
		var s := stall(seed)
		var dice := RandomNumberGenerator.new()
		dice.seed = seed
		var had := all_of(s)
		for i in ORDERS:
			var worn := Company.equipped_ids(s)
			var load := Company.carried(s, ctx)
			var was := var_to_str(s)
			var what := order(s, dice)
			if all_of(s) != had: made.append([seed, i, what])
			if SaveGame._check(s) != "": broken.append([seed, i, SaveGame._check(s)])
			if what == "deal":
				deals += 1
				if Company.equipped_ids(s) != worn: stripped.append([seed, i])
				var now := Company.carried(s, ctx)
				if now > load and now > Company.capacity(s, ctx) * float(ctx.rules.travel.carry_most) + 0.001: heavy.append([seed, i])
			elif what == "refused" and was != var_to_str(s): changed.append([seed, i])
			if i % 50 == 49:     # called off, nothing is left lying on the works
				Commands.stop_work(s, ctx)
				if all_of(s) != had: made.append([seed, i, "stop"])
			if i % 10 == 9:
				var back := SaveGame.deserialize(SaveGame.serialize(s), ctx)
				if not back.ok or var_to_str(SaveGame.normalize(back.state)) != var_to_str(SaveGame.normalize(s)): broken.append([seed, i, "save"])
				else: s = back.state     # and go on from the file
	check(made.is_empty(), "%d orders, %d deals: no silver, food, material or weapon made or lost %s" % [SEEDS * ORDERS, deals, made.slice(0, 3)])
	check(broken.is_empty(), "every item is one item, in one pair of hands, before and after a save %s" % str(broken.slice(0, 3)))
	check(stripped.is_empty(), "no deal took what a man was wearing %s" % str(stripped.slice(0, 3)))
	check(changed.is_empty(), "a refused deal changed nothing %s" % str(changed.slice(0, 3)))
	check(heavy.is_empty(), "nobody bought more than the men can lift %s" % str(heavy.slice(0, 3)))
	check(deals > 200, "and there were deals enough to tell")


## Time passes: silver only changes hands, arms only leave with a man, materials only come from work.
func _days() -> void:
	var wrong := []
	var jobs := 0
	for seed in 6:
		var s := stall(seed)
		s.company.pos = [4.5, 1.5]     # the woods
		s.company.food = 100.0
		var dice := RandomNumberGenerator.new()
		dice.seed = seed
		for i in 4 * 24 * 8:
			if s.encounter.pending != null: Encounters.withdraw(s, ctx)
			for b in s.bands: b.active = b.active and b.kind == "merchant"
			if i % 6 == 0:
				match dice.randi() % 5:
					0, 1: Commands.cut(s, ctx, "timber")
					2: Commands.make(s, ctx, "stakes", 1 + dice.randi() % 2)
					3: Commands.stop_work(s, ctx)
					4: Commands.hunt(s, ctx, "deer", Hunting.hunters(s, ctx, "deer").slice(0, 3).map(func(w): return w.id))
			var c: Dictionary = s.company
			var before := [int(c.silver), c.items.size(), _timber(s)]
			var j: Dictionary = Works.job(s).duplicate()
			var men: int = c.warriors.size()
			WorldSim.step(s, ctx, 1)
			var got: int = _timber(s) - before[2]
			var due: int = int(j.n) if j.get("what", "") == "cut" and Works.job(s).is_empty() else 0
			jobs += 1 if due > 0 else 0
			if int(c.silver) != before[0]: wrong.append([seed, i, "silver"])
			if c.items.size() != before[1] and c.warriors.size() == men: wrong.append([seed, i, "arms"])
			if got != due: wrong.append([seed, i, "timber", got, due])
	check(wrong.is_empty(), "eight days, six times over, %d loads of timber cut: each came in once and nothing else did %s" % [jobs, wrong.slice(0, 4)])
	check(jobs > 5, "and there was work enough to tell")


## Our timber, wherever it is: loose, on the works in hand, or built into a palisade.
func _timber(s: Dictionary) -> int:
	var j := Works.job(s)
	var stakes := int(s.company.get("works", {}).get("stakes", 0)) + (int(j.left) if j.get("what", "") == "build" else 0)
	return int(s.company.get("materials", {}).get("timber", 0)) + stakes * int(ctx.rules.works.stakes.needs.timber)


## What lies on the works in hand is still on somebody's back, and what is being cut soon will be.
func _load() -> void:
	var s := stall(3)
	Company.stow(s, "timber", 14)
	var load := Company.carried(s, ctx)
	check(Commands.make(s, ctx, "stakes", 3).ok and is_equal_approx(Company.carried(s, ctx), load), "timber set aside for three palisades weighs what it did: %.0f" % load)
	s.company.silver = 500
	var room := floori(Company.capacity(s, ctx) * float(ctx.rules.travel.carry_most) - load)
	Settlements.by_id(s, "vau").goods.timber = 300
	check(Commands.deal(s, ctx, "vau", {"timber": room + 1}).why == "too_heavy" and Commands.deal(s, ctx, "vau", {"timber": room}).ok, "so there is room for %d more, and not one over" % room)
	Commands.stop_work(s, ctx)
	check(Company.carried(s, ctx) <= Company.capacity(s, ctx) * float(ctx.rules.travel.carry_most), "and calling the work off overloads nobody")
	s = stall(3)
	s.company.pos = [4.5, 1.5]
	while Clock.hour_of(s.hours) != 9: WorldSim.step(s, ctx, 1)
	load = Company.carried(s, ctx)
	var c := Commands.cut(s, ctx, "timber")
	check(c.ok and is_equal_approx(Company.carried(s, ctx), load + c.n), "room is kept for the %d being cut" % c.get("n", 0))


## A merchant robbed, the robbers beaten: everything is somewhere at every step.
func _robbers() -> void:
	var s := stall(5)
	var m := Rome.party(s, "merchant_reburrus")
	m.goal = {"kind": "road", "village": "vau"}
	var b: Dictionary = Outlaws._form(s, ctx, 7)
	if b.is_empty():
		check(false, "no band formed")
		return
	b.pos = m.pos.duplicate()
	var had := all_of(s)
	check(Outlaws._rob_road(s, ctx, b) and all_of(s) == had, "robbed: his load is in their packs")
	var back := SaveGame.deserialize(SaveGame.serialize(s), ctx)
	check(back.ok and all_of(back.state) == had, "and still there after a save")
	s = back.state
	b = Rome.party(s, b.id)
	Outlaws.fought(s, ctx, {"loot": []}, b, true, true, [])
	check(all_of(s) == had and int(b.get("silver", 0)) == 0 and not b.has("goods"), "beaten: all of it is ours, once")
	Outlaws.fought(s, ctx, {"loot": []}, b, true, true, [])
	check(all_of(s) == had, "and not twice")


## Day, night and rain: the same battle is won, walked and told once, and what it brought is in the stores once.
func _skies() -> void:
	for sky in [["day", false, "clear", 0], ["night", true, "clear", 2], ["rain", false, "rain", 1], ["night rain", true, "rain", 2]]:
		var s := Play.campaign(ctx, 147)
		var p := Rome.party(s, "patrol_1")
		p.pos = s.company.pos.duplicate()
		if sky[1]:
			while not Clock.is_night(ctx, float(s.hours)): s.hours = float(s.hours) + 0.25
		s.weather.id = sky[2]
		var req := Encounters.freeze(s, ctx, p, "player")
		check(req.world_time.night == sky[1] and req.weather.id == sky[2], "%s: the battle has the campaign's sky" % sky[0])
		var results := []
		var m := HybridMain.new()
		m.campaign_request = req.duplicate(true)
		m.campaign_rules = ctx.rules
		m.dev = false
		m.encounter_finished.connect(func(r): results.append(r))
		root.add_child(m)
		m.set_process(false)
		await process_frame
		if m.hud._start_overlay.visible: m.hud.mode_chosen.emit(HybridSim.ControlMode.MODE_B_HYBRID)
		if m.sim.deployment != null: m._begin_battle()
		if m._paused: m._toggle_pause()
		var sim := m.sim
		check(m._sky_idx == sky[3], "%s: and shows it" % sky[0])
		for sq in sim.lus_squads: sim.cmd_attack_area([sq], sim.rom_squads[0].centroid())
		var n := 0
		while sim.aftermath.is_empty() and not sim.ended and n < 9000:
			if n % 900 == 899:
				var foes := sim.rom_squads.filter(func(q): return not q.alive_members().is_empty())
				if not foes.is_empty(): sim.cmd_attack_area(sim.lus_squads, foes[0].centroid())
			sim.step()
			n += 1
		if not sim.ended: m._end_battle()
		check(results.size() == 1 and str(sim.stats.reason) != "", "%s: fought to its end in %d s: %s. %s" % [sky[0], roundi(sim.sim_time), HybridHud.outcome_title(sim.stats), sim.stats.reason])
		if results.is_empty():
			m.free()
			continue
		var r: Dictionary = JSON.parse_string(JSON.stringify(results[0]))
		m.free()
		var c: Dictionary = s.company
		var men: int = c.warriors.size()
		var arms: int = c.items.size()
		var xp := {}
		for w in c.warriors: xp[w.id] = int(w.xp)
		var graves: int = c.fallen.size()
		check(Encounters.apply(s, ctx, r).ok, "%s: the campaign takes it" % sky[0])
		var dead: int = r.warriors.filter(func(w): return w.status == "dead").size()
		check(c.warriors.size() == men - dead and c.fallen.size() == graves + dead, "%s: %d fallen, buried once and gone from the company" % [sky[0], dead])
		check(c.items.size() == arms + r.loot.size() - c.report.lost.size(), "%s: %d arms taken, %d lost, and no others" % [sky[0], r.loot.size(), c.report.lost.size()])
		var learnt: bool = r.warriors.all(func(w): return w.status == "dead" or int(Company.warrior(s, w.id).xp) == int(xp[w.id]) + int(w.xp_gained))
		check(learnt, "%s: each man learnt what he learnt, once" % sky[0])
		var after := JSON.stringify(s)
		check(not Encounters.apply(s, ctx, r).ok and JSON.stringify(s) == after, "%s: and never twice" % sky[0])
