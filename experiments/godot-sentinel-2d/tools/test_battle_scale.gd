extends SceneTree
## R5C: larger battles made of men who exist, and what becomes of Viriato when he is struck down.
##   godot --headless --path . -s res://tools/test_battle_scale.gd [-- --part=allies|sizes|fallen|ending]
const Perf := preload("res://tools/perf_battle.gd")
const Places := preload("res://tools/play_places.gd")
var ctx: SimContext
var failures := 0
var checks := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	print(("[PASS] " if ok else "[FAIL] ") + label)
	if not ok: failures += 1


func _initialize() -> void:
	ctx = SimContext.micro_valley()
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="): only = a.get_slice("=", 1)
	for part in ["allies", "sizes", "fallen", "ending"]:
		if only in ["", part]:
			print("\n== " + part)
			call("_" + part)
	print("\n%d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


## A campaign with the company at the gate of `id` and a patrol of `men` beside it.
func _met(id: String, men: int, seed := 147) -> Array:
	var s := Places.campaign(ctx, seed)
	var at := ctx.region.site_pos(id)
	s.company.pos = [at.x, at.y + 0.5]
	var p := Rome.party(s, "patrol_1")
	p.active = true
	p.men = men
	p.pos = [at.x, at.y + 1.1]
	return [s, p]


## The request as a battle, by the same steps as HybridMain, on the ground it names.
func _battle(req: Dictionary, approach := "") -> HybridSim:
	if req.battlefield.id in ["village", "roman_fort"]:
		return Places.battle(ctx, req)
	var map := EaglesRoadMap.new()
	var base: Dictionary
	if req.battlefield.id == "roman_camp":
		base = HybridEncounterAdapter.load_imported_scenario(HybridEncounterAdapter.ROMAN_CAMP_PATH, map).encounter
		if approach == "raid":
			base = HybridEncounterAdapter.apply_raid(base, HybridEncounterAdapter.load_raid_data(), HybridCampaignAdapter.raid_options(req))
	else:
		Perf.place(req, "open", "road")
		var made := BattlefieldGenerator.generate(BattlefieldGenerator.spec_of(req))
		map = made.map
		base = made.encounter
	var adapted := HybridCampaignAdapter.to_encounter(req, ctx.rules, base, approach)
	assert(adapted.ok, str(adapted.errors))
	var sim := HybridSim.new(map, Nav2D.new(map))
	var ok := sim.start_encounter(adapted.encounter, HybridSim.ControlMode.MODE_A_TACTICAL, int(req.seed))
	assert(ok.ok, str(ok.errors))
	return sim


func _strike(f: HybridSim.Fighter) -> void:
	f.hp = 0.0
	f.alive = false


func _save(s: Dictionary) -> Dictionary:
	var back := SaveGame.deserialize(SaveGame.serialize(s), ctx)
	check(back.ok, "it survives a save%s" % ("" if back.ok else ": " + str(back)))
	return back.state


# ─────────────────────────── men who are not the company's ───────────────────────────

func _allies() -> void:
	var m := _met("vau", 30)
	var s: Dictionary = m[0]
	check(not Encounters.freeze(s, ctx, m[1], "meeting").sides[0].has("allies"), "a village that is not sworn to us sends nobody")
	m = _met("vau", 30)
	s = m[0]
	s.war.pacts["vau"] = 1
	var home := Settlements.by_id(s, "vau")
	var young := Settlements.youth(ctx, home)
	var a: Array = Encounters.allies(s, ctx, m[1], Vision.company_pos(s))
	check(a.size() == 1 and a[0].id == "vau" and a[0].men >= 3 and a[0].men <= mini(12, young), "a sworn one with Romans at its door sends some of its young men (%s of %d)" % [str(a), young])
	m[1].men = 6
	check(Encounters.allies(s, ctx, m[1], Vision.company_pos(s)).is_empty(), "but not when the company can do without them")
	m[1].men = 30
	check(Encounters.allies(s, ctx, m[1], Vision.company_pos(s) + Vector2(4, 0)).is_empty(), "nor to a fight far from home")
	home.away = Settlements.youth_cap(ctx, home)
	check(Encounters.allies(s, ctx, m[1], Vision.company_pos(s)).is_empty(), "nor when its young men are gone")
	home.away = 0

	# The warband, sent to march with the company, joins its battles and eats from its stores.
	s.war.pacts["penedo"] = 1
	s.warbands = [_band(s.company.pos)]
	var ate := Company.food_per_day(s, ctx, "plain")
	var at := ctx.region.site_pos("penedo")
	var here: Array = s.company.pos
	s.company.pos = [at.x, at.y]
	var offers := War.options(s, ctx, "penedo").map(func(o): return o.id)
	check("war_band_with" in offers, "Penedo can be asked to march with us (%s)" % str(offers))
	check(War.act(s, ctx, "penedo", "war_band_with").ok and s.warbands[0].task == "with", "and does")
	s.company.pos = here
	check(Company.food_per_day(s, ctx, "plain") > ate, "they eat from the company's stores (%.1f a day against %.1f)" % [Company.food_per_day(s, ctx, "plain"), ate])
	s.company.pos = [here[0] + 1.5, here[1]]
	var gap := Vector2(s.warbands[0].pos[0], s.warbands[0].pos[1]).distance_to(Vision.company_pos(s))
	for i in 12: Warbands.tick(s, ctx, 0.25)
	var after := Vector2(s.warbands[0].pos[0], s.warbands[0].pos[1]).distance_to(Vision.company_pos(s))
	check(after < gap and after < 1.0, "and follow it (%.1f km behind, then %.1f)" % [gap, after])
	s.company.pos = here
	s.warbands[0].pos = here.duplicate()

	var req := Encounters.freeze(s, ctx, m[1], "meeting")
	var mine: int = req.sides[0].at_start
	var theirs: Array = req.sides[0].allies
	check(theirs.map(func(x): return x.id) == ["warband", "vau"], "both stand beside us (%s)" % str(theirs))
	var before := {"band": int(s.warbands[0].men), "away": int(home.away)}
	var sim := _battle(req)
	var bands := sim.lus_squads.filter(func(q): return q.key in [4, 5])
	var men := 0
	for q in bands: men += q.members.size()
	check(men == theirs.reduce(func(n, x): return n + int(x.men), 0) and sim.stats.lus_total == mine + men, "every one of them is on the field, and no more (%d and %d)" % [mine, men])
	check(bands.all(func(q): return q.members.all(func(f): return f.warrior_id == "" and sim.map.passable(f.pos))), "none is a warrior of ours, none stands in a rock")
	var near := INF
	for q in bands:
		for r in sim.rom_squads: near = minf(near, q.centroid().distance_to(r.centroid()))
	check(near > 170.0, "they do not start among the Romans (%d px)" % near)
	check(bands.all(func(q): return not sim.nav.find_path(q.centroid(), sim.hero.pos).is_empty()), "and can reach us")
	sim.cmd_attack_nearest(bands)
	check(bands.all(func(q): return q.order == "attack"), "they take our orders")
	var t := 0
	while not sim.ended and t < 60 * 240:
		if t % 60 == 0: sim.cmd_attack_nearest(([sim.hero_squad] + sim.lus_squads).filter(func(q): return q.alive_count() > 0 and not q.routed and not sim.in_melee(q)))
		sim.step()
		t += 1
	var fallen := {}
	for q in bands: fallen[q.key] = q.members.filter(func(f): return not f.alive).size()
	var res := HybridCampaignAdapter.to_result(sim, req, ctx.rules)
	var told: Array = res.telemetry.allies
	check(told[0].dead == fallen.get(5, fallen.get(4)) and told.size() == 2, "the result counts their dead (%s)" % str(told))
	check(res.warriors.size() == mine, "and none of them among our warriors")
	var lie := res.duplicate(true)
	lie.telemetry.allies[0].dead = 99
	check(Encounters.validate(s, lie) == "allies", "more dead than came is refused")
	told[0].dead = 2
	told[1].dead = 1
	var out := Encounters.apply(s, ctx, res)
	check(out.ok, "the campaign takes it (%s)" % str(out.why))
	check(int(s.warbands[0].men) == before.band - 2 and int(Settlements.by_id(s, "vau").away) >= before.away + 1, "the dead are missing from the warband and from the village")
	_save(s)
	sim.dispose()


# ─────────────────────────── how large the fights are ───────────────────────────

func _sizes() -> void:
	var s := WorldGen.new_campaign(147, ctx)
	var ours: int = s.company.warriors.size()
	check(ours == 19 and s.company.warriors.map(func(w): return w.id).all(func(id): return s.company.warriors.filter(func(w): return w.id == id).size() == 1), "the company starts with nineteen men, each himself")
	check(s.company.warriors.filter(func(w): return w.archetype != "chefe").all(func(w): return not Settlements.by_id(s, w.origin).is_empty()), "and each from somewhere in the valley")
	var by := {}
	for w in s.company.warriors:
		if w.archetype != "chefe": by[int(w.group)] = int(by.get(int(w.group), 0)) + 1
	check(by.size() == 3 and by.values().all(func(n): return n >= 3), "three bands by weapon (%s)" % str(by))
	check(s.company.warriors.filter(func(w): return w.archetype == "fundeiro").all(func(w): return int(w.group) == 3), "the slingers are together")
	# What the campaign itself sends, against the company as it is at the time.
	var patrol := int(Rome.party(s, "patrol_1").men)
	check(ours + patrol >= 10 and ours + patrol <= 34, "a patrol: a small fight (%d)" % (ours + patrol))
	var raid := int(ctx.rules.valley.raid_men.tribute)
	check(ours + raid >= 30 and ours + raid <= 60, "a village raided for tribute: a medium one (%d)" % (ours + raid))
	var v := Places.campaign(ctx, 147)
	v.war.pacts["vau"] = 1
	v.warbands = [_band([ctx.region.site_pos("vau").x, ctx.region.site_pos("vau").y]).merged({"task": "with", "until": 1e9}, true)]
	var req := Places.village(v, ctx, "punish", int(ctx.rules.valley.raid_men.punish), true, "vau")
	var all: int = int(req.sides[0].at_start) + int(req.sides[1].at_start) + int(req.site.village.militia) + int(req.sides[0].allies[0].men)
	check(all >= 60 and all <= 120, "a punitive column at a sworn village, with the warband beside us: a large one (%d)" % all)
	var sim := Places.battle(ctx, req)
	check(sim.fighters.size() == all, "and all of them are on the field (%d)" % sim.fighters.size())
	sim.dispose()
	# Vetilius's column is men and rations that exist: what falls in the field is gone from it.
	v = Places.campaign(ctx, 148)
	var p := Rome.party(v, ctx.rules.praetor.id)
	p.active = true
	p.men = int(ctx.rules.war.vetilius_base)
	p.pos = v.company.pos.duplicate()
	req = Encounters.freeze(v, ctx, p, "meeting")
	check(int(req.sides[0].at_start) + int(p.men) >= 50, "Vetilius's column: %d in the field" % (int(req.sides[0].at_start) + int(p.men)))
	var res: Dictionary = TestTacticalAdapter.new(ctx.rules).resolve(req)
	var dead: int = res.roman_groups.reduce(func(n, g): return n + int(g.dead), 0)
	Encounters.apply(v, ctx, res)
	check(int(p.men) == int(ctx.rules.war.vetilius_base) - dead, "%d of his men fell and he has that many fewer (%d)" % [dead, int(p.men)])
	check(SimContext.load_from().rules.start_archetypes.size() < ctx.rules.start_archetypes.size(), "the older world keeps the size it had")


# ─────────────────────────── when Viriato falls ───────────────────────────

## A campaign and the request of one kind of battle, with the approach it is fought by.
func _kind(kind: String, seed := 147) -> Array:
	var s := Places.campaign(ctx, seed)
	match kind:
		"field":
			var p := Rome.party(s, "patrol_1")
			p.pos = s.company.pos.duplicate()
			return [s, Encounters.freeze(s, ctx, p, "meeting"), ""]
		"village":
			return [s, Places.village(s, ctx), ""]
		"fort":
			return [s, Places.fort(s, ctx, 14), ""]
	var g := Rome.party(s, ctx.rules.praetor.id)
	g.active = true
	g.men = 30
	Rome.supply(ctx, g).food = Rome.supply(ctx, g).carry
	g.pos = s.company.pos.duplicate()
	Rome.set_goal(g, {"kind": "camp", "until": 1e9})
	s.hours = Clock.day_of(s.hours) * 24.0 + 23.0
	return [s, Encounters.freeze(s, ctx, g, "prepared"), "raid" if kind == "raid" else ""]


## Viriato is struck down; then his men win the field, or are driven off it.
func _fall(kind: String, held: bool) -> Array:
	var k := _kind(kind)
	var sim := _battle(k[1], k[2])
	for i in 30: sim.step()
	_strike(sim.hero)
	sim.step()
	if kind != "raid":
		check(not sim.ended, "%s: the fight goes on without him" % kind)
	if held:
		for f in sim.fighters:
			if f.side == "rom": _strike(f)
	elif not sim.ended:     # a night raid is over the moment he falls inside the camp
		sim.cmd_retreat(sim.lus_squads)
		for f in sim.fighters:
			if f.side == "lus" and not f.is_hero and f.idx % 2 == 0: _strike(f)
	var t := 0
	while not sim.ended and t < 60 * 200:
		if held and t % 60 == 0 and sim.mission_kind in ["camp_assault", "fort_assault"]:
			for q in sim.lus_squads.filter(func(q): return q.alive_count() > 0): sim.cmd_move_or_defend([q], sim.mission_zone)
		sim.step()
		t += 1
	var res := HybridCampaignAdapter.to_result(sim, k[1], ctx.rules)
	k.append(res)
	k.append(sim.stats.duplicate(true))
	k.append(sim.ended)
	sim.dispose()
	return k


func _chief(k: Array) -> Dictionary:
	var id: String = k[0].company.warriors.filter(func(w): return w.archetype == "chefe")[0].id
	return k[3].warriors.filter(func(w): return w.id == id)[0]


func _fallen() -> void:
	for kind in ["field", "village", "fort", "camp"]:
		var k := _fall(kind, true)
		var s: Dictionary = k[0]
		var c := _chief(k)
		check(k[5] and k[4].verdict == "VICTORY", "%s: his men can still win it (%s)" % [kind, str(k[4].get("verdict", "unfinished"))])
		check(c.status == "wounded" and c.health_after <= 5.0, "%s: found among the fallen, barely alive" % kind)
		var out := Encounters.apply(s, ctx, k[3])
		check(out.ok and s.over == null, "%s: the campaign goes on (%s)" % [kind, str(out.why)])
		var v: Dictionary = s.company.warriors.filter(func(w): return w.archetype == "chefe")[0]
		check(not Company.is_fit(ctx, v) and Company.grave(ctx, v), "%s: he cannot fight (health %d)" % [kind, v.health])
		check(Company.field_leader(s.company.warriors.filter(func(w): return Company.is_fit(ctx, w))).archetype != "chefe", "%s: somebody else leads until he can" % kind)
	for kind in ["field", "village", "fort", "camp", "raid"]:
		var k := _fall(kind, false)
		var s: Dictionary = k[0]
		check(k[5] and k[4].verdict != "VICTORY" and _chief(k).status == "dead", "%s: on a field that was not held he is dead (%s)" % [kind, str(k[4].get("verdict", "unfinished"))])
		var alive: int = k[3].warriors.filter(func(w): return w.status != "dead").size()
		var out := Encounters.apply(s, ctx, k[3])
		check(out.ok and s.over == "defeat" and s.war.ending.id == "fell", "%s: and the campaign ends there, with %d men still alive (%s)" % [kind, alive, str(out.why)])
	# The old world and the test resolver keep their own rules.
	var old := SimContext.load_from()
	check(not old.rules.health.has("found_alive"), "the older world has no such mercy")


# ─────────────────────────── after his death ───────────────────────────

func _ending() -> void:
	var k := _fall("field", false)
	var s: Dictionary = k[0]
	Encounters.apply(s, ctx, k[3])
	check(s.company.fallen.any(func(f): return str(f.name).begins_with("Viriato")), "he is written among the fallen")
	var ticks: int = s.ticks
	WorldSim.step(s, ctx, 96 * 3)
	check(s.ticks == ticks and s.encounter.pending == null, "nothing moves any more")
	check(not s.company.warriors.any(func(w): return w.archetype == "chefe"), "and he does not come back")
	var back := _save(s)
	check(back.over == "defeat" and back.war.ending.id == "fell" and back.war.ending.kind == "defeat" and not back.company.warriors.any(func(w): return w.archetype == "chefe"), "a save of it is still the end")
	# In a village with his wounds he is not in the battle his men lose, and lives.
	s = Places.campaign(ctx, 150)
	var v: Dictionary = s.company.warriors.filter(func(w): return w.archetype == "chefe")[0]
	v.health = 20.0
	var p := Rome.party(s, "patrol_1")
	p.pos = s.company.pos.duplicate()
	var req := Encounters.freeze(s, ctx, p, "meeting")
	check(not req.sides[0].warriors.any(func(w): return w.id == v.id), "badly hurt, he is not sent to fight")
	var res: Dictionary = TestTacticalAdapter.new(ctx.rules).resolve(req)
	Encounters.apply(s, ctx, res)
	check(s.over == null and s.company.warriors.any(func(w): return w.id == v.id), "and what happens there does not kill him")
	# A grave wound is slower to mend than a common one, by day and under a roof.
	var days := [0, 0]
	for i in 2:
		var w := {"health": [5.0, 30.0][i]}
		while w.health < 75.0 and days[i] < 99:
			w.health += float(ctx.rules.valley.care_heal) * (0.25 if Company.grave(ctx, w) else 1.0)
			days[i] += 1
	check(days[0] > days[1] * 1.4, "found among the dead takes %d nights of care, a wound %d" % days)
	# Left with nobody, he is taken.
	s = Places.campaign(ctx, 151)
	s.company.warriors = s.company.warriors.filter(func(w): return w.archetype == "chefe")
	s.company.warriors[0].health = 10.0
	p = Rome.party(s, "patrol_1")
	p.active = true
	p.pos = s.company.pos.duplicate()
	s.encounter.cooldowns = {}
	for i in 4: WorldSim.step(s, ctx, 1)
	check(s.over == "defeat" and s.war.ending.id == "taken", "alone and unable to stand, he is taken and the war ends (%s)" % str(s.war.ending))
	var text: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/campaign/strings.json")).locales
	for id in ["fell", "taken"]:
		for key in ["war.end.%s.title" % id, "war.end.%s.body" % id, "chr.war_end_" + id]:
			check(text.en.has(key) and text["pt-PT"].has(key), key + " is written in both languages")


## Penedo's twelve, standing at `pos` with no orders.
func _band(pos: Array) -> Dictionary:
	return {"id": "band_penedo", "home": "penedo", "leader": "x", "men": 12, "hurt": 0, "fallen": 0, "food": 9.0, "since": 0, "pos": pos.duplicate(), "path": [], "task": "", "target": "", "until": 0.0}
