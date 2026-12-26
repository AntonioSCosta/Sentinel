extends SceneTree
## R4: the men as persistent people, what they learn, what they carry, who gets the spoils, and the windows over the map.
##   godot --headless --path . -s res://tools/test_management.gd

var checks := 0
var failed := 0
var ctx: SimContext
var say := Strings.new()
var fighter: TestTacticalAdapter


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
	print("[%s] %s" % ["PASS" if ok else "FAIL", what])


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	ctx = SimContext.micro_valley()
	fighter = TestTacticalAdapter.new(ctx.rules)
	identity()
	experience()
	drill()
	skills()
	kit()
	wounds()
	death()
	desertion()
	real_battle_numbers()
	spoils()
	spoils_and_villages()
	waiting()
	saves()
	words()
	await windows()
	print("=== Management: %d checks, %d failed ===" % [checks, failed])
	quit(1 if failed else 0)


func fresh(seed := 147) -> Dictionary:
	var s := WorldGen.new_campaign(seed, ctx)
	for p in s.romans:
		p.active = false
	s.company.food = 30.0
	return s


func men(s: Dictionary) -> Array:
	return s.company.warriors.filter(func(w): return w.archetype != "chefe")


## A fight against patrol_1, waiting on the map.
func meet(s: Dictionary, romans := 6) -> Dictionary:
	var p := Rome.party(s, "patrol_1")
	p.active = true
	p.men = romans
	return Encounters.freeze(s, ctx, p, "prepared")


## Its result, won, nobody hurt and nothing found, for a check to change what it is about.
func won(req: Dictionary) -> Dictionary:
	var r := fighter.resolve(req)
	r.outcome = "vitoria"
	r.loot = []
	r.field_held = true
	for w in r.warriors:
		w.merge({"status": "fit", "health_after": 100.0, "xp_gained": 14, "fought": true, "kills": 0}, true)
	for g in r.roman_groups:
		g.merge({"dead": int(g.dead) + int(g.fled) + int(g.alive_on_field), "fled": 0, "alive_on_field": 0}, true)
	return r


## Everything a company owns, and who holds it: each piece exactly once.
func sound(s: Dictionary) -> bool:
	var ids := {}
	for it in s.company.items:
		if ids.has(it.id): return false
		ids[it.id] = true
	var held := {}
	for w in s.company.warriors + Company.mending(s):
		for slot in w.equipment:
			var id: String = w.equipment[slot]
			if id != "":
				if held.has(id) or not ids.has(id) or ctx.rules.items[Company.item(s, id).kind].slot != slot: return false
				held[id] = true
	return true


func kinds(s: Dictionary) -> Array:
	var out: Array = s.company.items.map(func(it): return it.kind)
	out.sort()
	return out


# --- who they are -----------------------------------------------------------------------------------------------------

func identity() -> void:
	var s := fresh()
	var ids := {}
	for w in s.company.warriors: ids[w.id] = w.name
	check(ids.size() == s.company.warriors.size(), "every man has an id of his own")
	check(men(s).all(func(w): return w.name != "" and ctx.region.sites.has(w.origin) and w.has("loyalty") and w.has("path") and w.service.battles == 0),
		"a name, a home, a loyalty and an empty record")
	var home := Settlements.by_id(s, "vau")
	home.trust = 80.0
	var friend := Company.make_warrior(s, ctx, "lanceiro", "vau")
	home.trust = 10.0
	check(float(friend.loyalty) > float(Company.make_warrior(s, ctx, "lanceiro", "vau").loyalty), "a man from a village that trusts us arrives more loyal")
	var r := won(meet(s))
	var before: Array = s.company.warriors.map(func(w): return w.id)
	check(Encounters.apply(s, ctx, r).ok, "a battle closes")
	check(s.company.warriors.map(func(w): return w.id) == before and s.company.warriors.all(func(w): return not ids.has(w.id) or ids[w.id] == w.name),
		"the same men come back from it, in the same order, with the same names")
	for i in 5: Company.make_warrior(s, ctx, "batedor", "souto" if ctx.region.sites.has("souto") else "vau")
	var all := {}
	for w in s.company.warriors: all[w.id] = true
	check(all.size() == s.company.warriors.size(), "recruits never take an id that was used")


func experience() -> void:
	var s := fresh()
	var r := won(meet(s))
	var idle: Dictionary = r.warriors.filter(func(w): return w.id == men(s)[0].id)[0]
	idle.merge({"fought": false, "xp_gained": 0}, true)
	var green: Dictionary = men(s)[1]
	green.xp = 10
	r.warriors.filter(func(w): return w.id == green.id)[0].kills = 2
	var xp0 := int(men(s)[0].xp)
	Encounters.apply(s, ctx, r)
	check(int(men(s)[0].xp) == xp0 and men(s)[0].service.battles == 0, "a man who never struck or was struck learns nothing and it is no battle of his")
	check(int(green.xp) == 24 and green.service.battles == 1 and green.service.won == 1 and green.service.kills == 2, "one who fought has it on his record")
	check(green.service.log.any(func(e): return e.c == "battle" and e.a.kills == 2) and green.service.log.any(func(e): return e.c == "promoted" and e.a.rank == "guerreiro"),
		"with the battle and the promotion, dated")
	var raw := fresh()
	var old: Dictionary = men(raw)[0]
	old.xp = 5000
	var new: Dictionary = men(raw)[1]
	new.merge({"xp": 0, "archetype": old.archetype, "equipment": old.equipment.duplicate()}, true)
	check(Company.power(raw, ctx, old) < Company.power(raw, ctx, new) * 1.5, "however long he has served, a veteran is still a man: under half as good again")


func drill() -> void:
	var s := fresh()
	for w in men(s): w.xp = 0
	var hurt: Dictionary = men(s)[0]
	hurt.health = 40.0
	var food := float(s.company.food)
	var tired := float(s.company.get("fatigue", 0.0))
	var r := Commands.train(s, ctx)
	check(r.ok and r.learnt.size() == men(s).size() - 1 and hurt.xp == 0, "a drill teaches every fit recruit and never a wounded man")
	check(float(s.company.food) == food - ctx.rules.training.food and float(s.company.busy_until) == float(s.hours) + ctx.rules.training.hours and float(s.company.fatigue) > tired,
		"and costs hours, food and breath")
	check(Commands.train_why(s, ctx) == "busy", "nothing else can be drilled meanwhile")
	s.company.pos = [5.5, 6.5]
	check(Commands.ambush(s, ctx).why == "busy", "men at drill are not lying in wait beside a road")
	s.hours = float(s.hours) + ctx.rules.training.hours
	check(Commands.ambush(s, ctx).ok, "until they have done")
	check(Commands.train_why(s, ctx) == "trained_today", "nor a second time the same day")
	var plain := int(men(s)[1].xp)
	s.company.train_day = -1
	men(s)[2].xp = 70
	Commands.train(s, ctx)
	check(int(men(s)[1].xp) - plain == plain + int(ctx.rules.training.teacher_xp), "a veteran who leads it teaches more than an order does")
	for i in 60:
		s.company.train_day = -1
		s.company.busy_until = s.hours
		s.company.food = 30.0
		Commands.train(s, ctx)
	check(men(s).all(func(w): return int(w.xp) <= 20 or int(w.xp) == 70), "sixty drills make warriors, never veterans: past that only battle teaches")
	check(Commands.train_why(s, ctx) == "no_pupils", "and then there is nobody left to drill")
	var hungry := fresh()
	men(hungry)[0].xp = 0
	hungry.company.food = 0.0
	check(Commands.train_why(hungry, ctx) == "no_food", "no food, no drill")
	hungry.company.food = 5.0
	hungry.intel.known["patrol_1"] = {"goal": "pursue", "h": hungry.hours, "pos": hungry.company.pos, "men": 8}
	check(Commands.train_why(hungry, ctx) == "hunted", "nor with a patrol on our heels")


func skills() -> void:
	var s := fresh()
	var w: Dictionary = men(s).filter(func(m): return m.archetype == "espadeiro")[0]
	w.xp = 10
	check(Commands.train(s, ctx, w.id, "swordsman").why == "too_green", "a recruit cannot learn a skill yet")
	w.xp = 25
	check(Commands.train(s, ctx, w.id, "spearman").why == "wrong_weapon", "nor a man without the weapon it is about")
	w.health = 40.0
	check(Commands.train(s, ctx, w.id, "swordsman").why == "man_hurt", "nor a wounded one")
	w.health = 100.0
	var plain := Company.fighting(w, ctx.rules, s)
	check(Commands.train(s, ctx, w.id, "swordsman").ok and w.path == "swordsman", "a warrior with a sword becomes a swordsman")
	var f := Company.fighting(w, ctx.rules, s)
	check(f.damage > plain.damage and f.pierce > plain.pierce and f.stamina > plain.stamina, "he strikes harder and tires sooner")
	s.company.train_day = -1
	s.company.busy_until = s.hours
	check(Commands.train(s, ctx, w.id, "scout").why == "has_path", "one skill, for good")
	Commands.unequip(s, w.id, "weapon")
	check(not Company.path_active(w, ctx.rules, s) and Company.fighting(w, ctx.rules, s).damage < plain.damage, "without a sword in his hand it is worth nothing")
	for p in ctx.rules.paths:
		if ctx.rules.paths[p] is Dictionary:
			var b: Dictionary = ctx.rules.paths[p].battle
			var good := 0
			var bad := 0
			for k in b:
				var by := float(b[k]) - (0.0 if k in ["block", "pierce", "ammo"] else 1.0)
				if (by < 0.0) == (k in ["taken", "stamina"]): good += 1
				else: bad += 1
			check(good > 0 and bad > 0, "%s has something to gain and something to lose" % p)
	var sight := Company.sight_km(s, ctx)
	men(s)[3].path = "scout"
	check(Company.sight_km(s, ctx) > sight, "a scout sees farther for everybody")
	men(s)[3].health = 20.0
	check(Company.sight_km(s, ctx) == sight, "while he is fit")


# --- what they carry --------------------------------------------------------------------------------------------------

func kit() -> void:
	var s := fresh()
	var had := kinds(s)
	var a: Dictionary = men(s).filter(func(m): return m.archetype == "espadeiro")[0]
	var b: Dictionary = men(s).filter(func(m): return m.archetype == "espadeiro")[1]
	var blade: String = a.equipment.weapon
	check(Commands.unequip(s, a.id, "weapon").ok and a.equipment.weapon == "" and Company.spare_items(s, ctx).any(func(it): return it.id == blade), "taking a sword off puts it in the stores")
	check(not Commands.unequip(s, a.id, "weapon").ok, "an empty hand has nothing to take")
	check(Commands.equip(s, ctx, b.id, blade).ok and b.equipment.weapon == blade and a.equipment.weapon == "", "another man can take it")
	check(Commands.equip(s, ctx, a.id, blade).ok and a.equipment.weapon == blade and b.equipment.weapon == "", "and it passes from hand to hand without being copied")
	check(not Commands.equip(s, ctx, a.id, "i999").ok, "nobody carries what we do not own")
	for i in 300:   # any order of orders
		var w: Dictionary = s.company.warriors[(i * 7) % s.company.warriors.size()]
		if i % 3 == 0: Commands.unequip(s, w.id, ["weapon", "shield", "armor"][i % 9 / 3])
		else: Commands.equip(s, ctx, w.id, s.company.items[(i * 5) % s.company.items.size()].id)
	check(sound(s) and kinds(s) == had, "three hundred changes later every piece is there once, in the right place")
	var away: Dictionary = men(s)[4]
	Commands.equip(s, ctx, away.id, blade)
	s.company.warriors.erase(away)
	away["at"] = "vau"
	s.company["mending"] = [away]
	check(Commands.equip(s, ctx, a.id, blade).why == "item_away", "what a man took with him to mend stays with him")
	s.company.mending = []
	s.company.warriors.append(away)
	meet(s)
	check(Commands.equip(s, ctx, a.id, blade).why == "encounter_pending" and Commands.unequip(s, a.id, "weapon").why == "encounter_pending", "nothing changes hands once a battle is waiting")
	var rules: Dictionary = ctx.rules
	var t := fresh()
	var w2: Dictionary = men(t).filter(func(m): return m.archetype == "espadeiro")[0]
	var with := func(kind: String) -> Dictionary:
		if kind != "": Commands.equip(t, ctx, w2.id, Company.add_item(t, kind).id)
		return Company.fighting(w2, rules, t)
	var bare: Dictionary = w2.equipment
	for slot in bare: bare[slot] = ""
	var none: Dictionary = with.call("")
	var sword: Dictionary = with.call("falcata")
	var better: Dictionary = with.call("gladius")
	check(none.damage < sword.damage and sword.weapon_power < better.weapon_power, "a knife, a falcata, a gladius: each strikes harder than the last")
	var spear: Dictionary = with.call("lanca")
	check(spear.strange and spear.damage < sword.damage and spear.stamina > sword.stamina, "a weapon he never learnt costs him strength")
	var small: Dictionary = with.call("caetra")
	var great: Dictionary = with.call("scutum")
	check(small.has_shield and great.block > small.block and great.speed < small.speed, "the legion's shield stops more and weighs more")
	check(with.call("cota").armor > 0.0, "mail protects")


# --- wounds, death, desertion -----------------------------------------------------------------------------------------

func wounds() -> void:
	var s := fresh()
	var w: Dictionary = men(s)[0]
	w.health = 55.0
	check(not meet(s).sides[0].warriors.any(func(x): return x.id == w.id), "a wounded man stays out of the battle")
	Encounters.withdraw(s, ctx)
	check(Commands.call_up(s, ctx, w.id, true).ok, "unless he is called up")
	var bond := float(w.loyalty)
	var req := meet(s)
	check(req.sides[0].warriors.any(func(x): return x.id == w.id and float(x.health) == 55.0), "then he goes as he is")
	var r := won(req)
	r.warriors.filter(func(x): return x.id == w.id)[0].merge({"status": "wounded", "health_after": 20.0}, true)
	Encounters.apply(s, ctx, r)
	check(float(w.loyalty) < bond and not w.called, "he holds it against us, and is not called up again by himself")
	check(w.service.wounds == 1 and s.company.report.hurt.any(func(h): return h.id == w.id), "the wound is on his record and in the report")
	check(Commands.call_up(s, ctx, w.id, true).why == "too_hurt", "a man who cannot stand cannot be called")
	s.company.pos = [ctx.region.site_pos("vau").x, ctx.region.site_pos("vau").y]
	Commands.rest(s)
	s.company.busy_until = 0.0
	WorldSim.step(s, ctx, 4 * 24 * 3)
	check(float(w.health) >= float(ctx.rules.health.wounded_below) and Company.is_fit(ctx, w), "rest and food in a village put him back on his feet")


func death() -> void:
	var s := fresh()
	var had: int = s.company.items.size()
	var vet: Dictionary = men(s)[0]
	vet.xp = 80
	vet.path = "spearman"
	vet.service.battles = 6
	var carried: int = vet.equipment.values().filter(func(id): return id != "").size()
	var worth := Company.power(s, ctx, vet)
	var req := meet(s)
	var r := won(req)
	r.warriors.filter(func(x): return x.id == vet.id)[0].merge({"status": "dead", "health_after": 0.0, "xp_gained": 0}, true)
	r.field_held = false
	check(Encounters.apply(s, ctx, r).ok and Company.warrior(s, vet.id).is_empty(), "the dead leave the company")
	var grave: Dictionary = s.company.fallen[-1]
	check(grave.id == vet.id and grave.battles == 7 and grave.path == "spearman" and s.company.report.dead[0].name == vet.name, "remembered with their record")
	check(s.company.items.size() == had - carried and s.company.report.lost.size() == carried and sound(s), "what he carried stays on a field we did not hold")
	var boy := Company.make_warrior(fresh(), ctx, "lanceiro", "vau", "", false)
	check(worth > Company.power(s, ctx, boy) * 1.6, "and the volunteer who takes his place is worth far less")
	check(Encounters.apply(s, ctx, r).why == "already_applied", "the same result cannot be applied again")
	var next := meet(s)
	var ghost := won(next)
	ghost.warriors.append({"id": vet.id, "status": "fit", "health_after": 100.0, "xp_gained": 14})
	check(not Encounters.apply(s, ctx, ghost).ok and Company.warrior(s, vet.id).is_empty(), "nor can a battle bring a dead man back")
	Encounters.withdraw(s, ctx)
	var back := SaveGame.deserialize(SaveGame.serialize(s), ctx)
	check(back.ok and Company.warrior(back.state, vet.id).is_empty() and back.state.company.fallen[-1].id == vet.id, "nor a save")
	check(Company.make_warrior(s, ctx, "lanceiro", "vau").id != vet.id, "nor a recruit with his id")
	var t := fresh()
	var held: int = t.company.items.size()
	var res := won(meet(t))
	res.warriors.filter(func(x): return x.id == men(t)[0].id)[0].merge({"status": "dead", "health_after": 0.0, "xp_gained": 0}, true)
	Encounters.apply(t, ctx, res)
	check(t.company.items.size() == held and t.company.report.lost.is_empty() and sound(t), "on a field we hold, his friends bring his arms home")


func desertion() -> void:
	var s := fresh()
	var had: int = s.company.items.size()
	var steady: Dictionary = men(s)[0]
	var bitter: Dictionary = men(s)[1]
	steady.loyalty = 50.0
	bitter.loyalty = 10.0
	var took: int = bitter.equipment.values().filter(func(id): return id != "").size()
	Company.leave(s, ctx, steady, "deserted")
	check(s.company.items.size() == had and Company.warrior(s, steady.id).is_empty(), "a man who leaves in good terms hands his arms back")
	Company.leave(s, ctx, bitter, "deserted")
	check(s.company.items.size() == had - took and s.company.deserted.size() == 2 and s.company.deserted[1].took.size() == took and sound(s), "a bitter one walks off with them")
	check("with his arms" in say.chronicle(ctx, s.chronicle[-1]), "and the chronicle says so")
	var days := func(loyalty: float) -> int:
		var t := fresh()
		var w: Dictionary = men(t)[2]
		t.company.warriors = [t.company.warriors.filter(func(x): return x.archetype == "chefe")[0], w]
		w.trait = "calado"
		for d in 12:
			w.morale = 20.0
			w.loyalty = loyalty
			if not t.company.warriors.has(w): return d
			Company.day(t, ctx)
		return 99
	check(days.call(80.0) == 99 and days.call(10.0) < 12, "with the same low spirits a loyal man stays and a wavering one goes")


# --- the same man on both sides ---------------------------------------------------------------------------------------

func real_battle_numbers() -> void:
	var s := fresh()
	var w: Dictionary = men(s).filter(func(m): return m.archetype == "espadeiro")[0]
	w.xp = 30
	Commands.train(s, ctx, w.id, "swordsman")
	var thrower: Dictionary = men(s).filter(func(m): return m.archetype == "lanceiro")[0]
	Commands.equip(s, ctx, thrower.id, Company.add_item(s, "pilum").id)
	var bare: Dictionary = men(s).filter(func(m): return m.archetype == "espadeiro")[1]
	for slot in ["weapon", "shield"]: Commands.unequip(s, bare.id, slot)
	var map := EaglesRoadMap.new()
	var req := meet(s)
	req.battlefield = {"id": "o_vau", "scenario": "", "wanted": ""}
	var made := HybridCampaignAdapter.to_encounter(req, ctx.rules, HybridEncounterAdapter.o_vau_encounter(map))
	check(made.ok, "the company opens a real battle %s" % str(made.get("errors", "")))
	var sim := HybridSim.new(map, Nav2D.new(map))
	sim.start_encounter(made.encounter, HybridSim.ControlMode.MODE_A_TACTICAL, 5)
	var by := {}
	for f in sim.fighters:
		if f.warrior_id != "":
			check(not by.has(f.warrior_id), "no man is on the field twice") if by.has(f.warrior_id) else null
			by[f.warrior_id] = f
	check(by.size() == s.company.warriors.size() and s.company.warriors.all(func(x): return by.has(x.id)), "with every man in it, once, by his id")
	var f: HybridSim.Fighter = by[w.id]
	var g: HybridSim.Fighter = by[bare.id]
	check(f.pierce > 0.0 and f.stamina_mult > 1.0, "the swordsman's skill is in his arm")
	check(by[thrower.id].javelins and by[thrower.id].ammo == int(ctx.rules.items.pilum.ammo), "a man given pila throws pila")
	check(not g.has_shield and g.dmg_mult < f.dmg_mult * 0.7, "a man with empty hands fights with empty hands")
	var res := HybridCampaignAdapter.to_result(sim, req, ctx.rules)
	check(res.warriors.all(func(x): return x.xp_gained == 0 and not x.fought), "a battle nobody fought teaches nobody")
	sim._damage_fighter(by[thrower.id], 9999.0, sim.fighters.filter(func(x): return x.side == "rom")[0], Vector2.LEFT)
	res = HybridCampaignAdapter.to_result(sim, req, ctx.rules)
	check(Encounters.apply(s, ctx, res).ok and Company.warrior(s, thrower.id).is_empty() and s.company.fallen[-1].id == thrower.id, "who dies there is dead here")


# --- the spoils -------------------------------------------------------------------------------------------------------

## A company with a haul to divide: 12 silver, 9 food, a gladius and a scutum.
func rich(s: Dictionary) -> Dictionary:
	var req := convoy(s)
	var r := won(req)
	r.cargo = {"disposition": "captured", "share": 1.0}
	r.loot = [{"kind": "gladius"}, {"kind": "scutum"}]
	var out := Encounters.apply(s, ctx, r)
	assert(out.ok, str(out))
	return r


func convoy(s: Dictionary) -> Dictionary:
	var p: Dictionary = s.romans.filter(func(r): return r.kind == "convoy")[0]
	p.merge({"active": true, "men": 6, "cargo": {"food": 9, "silver": 12, "items": []}}, true)
	return Encounters.freeze(s, ctx, p, "prepared")


func wealth(s: Dictionary) -> Array:
	return [int(s.company.silver), roundi(float(s.company.food)), s.company.items.size()]


func spoils() -> void:
	var s := fresh()
	var had := wealth(s)
	rich(s)
	var p := Spoils.pot(s)
	var now := wealth(s)
	check(now[0] - had[0] == int(p.silver) and now[1] - had[1] == roundi(float(p.food)) and now[2] - had[2] == p["items"].size() and int(p.silver) == 12,
		"what a battle brings enters the stores once, and the pot only remembers it")
	check(s.company.report.silver == 12 and s.company.report["items"] == ["gladius", "scutum"] and s.company.report.romans == 6, "the report says the same")
	var l := Spoils.left(s, ctx)
	check(Commands.divide(s, ctx, {"men": {"silver": 13}}).why == "not_enough" and Commands.divide(s, ctx, {"men": {"silver": -1}}).why == "not_enough", "nobody gives more than there is, or less than nothing")
	check(Commands.divide(s, ctx, {"men": {"silver": 8}, "village": {"silver": 8}, "to": "vau"}).why == "not_enough", "nor the same silver twice")
	var g: String = l["items"][0].id
	check(Commands.divide(s, ctx, {"men": {"items": [g, g]}}).why == "not_spare" and Commands.divide(s, ctx, {"men": {"items": ["i001"]}}).why == "not_spare", "nor the same sword twice, nor one that is no part of it")
	check(wealth(s) == now and Spoils.due(s, ctx), "a refused division changes nothing")
	var plan := {"men": {"silver": 5, "items": [g]}}
	var said := Spoils.outcome(s, ctx, plan)
	var before := float(men(s)[0].loyalty)
	var saved := SaveGame.serialize(s)
	check(Commands.divide(s, ctx, plan).ok, "a division is made")
	check(is_equal_approx(float(men(s)[0].loyalty) - before, said.loyalty), "and does what the screen said it would")
	check(wealth(s) == [now[0] - 5, now[1], now[2] - 1] and sound(s), "what was given is gone from the stores, and nothing else is")
	check(Commands.divide(s, ctx, plan).why == "no_spoils" and wealth(s)[0] == now[0] - 5, "it cannot be made twice")
	var again := SaveGame.deserialize(SaveGame.serialize(s), ctx)
	check(again.ok and Commands.divide(again.state, ctx, plan).why == "no_spoils", "nor after loading a save made since")
	var undone := SaveGame.deserialize(saved, ctx)
	check(undone.ok and wealth(undone.state) == now and Commands.divide(undone.state, ctx, plan).ok and wealth(undone.state) == wealth(s), "a save made before it comes back whole, and divides the same way")
	var t := fresh()
	rich(t)
	Commands.equip(t, ctx, men(t)[0].id, Spoils.left(t, ctx)["items"][0].id)
	t.company.silver = 3
	check(Spoils.left(t, ctx)["items"].size() == 1 and Spoils.left(t, ctx).silver == 3, "what was put to use or spent since is no longer there to give")
	# context: the same gift, other companies
	var few := fresh()
	rich(few)
	var many := fresh()
	for i in 20: Company.make_warrior(many, ctx, "lanceiro", "vau")
	rich(many)
	var gift := {"men": {"silver": 12, "food": 9}}
	check(Spoils.outcome(few, ctx, gift).loyalty > Spoils.outcome(many, ctx, gift).loyalty, "the same silver means less among thirty men than among twelve")
	check(Spoils.outcome(few, ctx, {}).loyalty < 0.0 and Spoils.outcome(few, ctx, Spoils.fair(few, ctx)).loyalty > 0.0, "the men mind getting nothing and are content with their usual part")
	var small := fresh()
	var r := won(meet(small))
	r.loot = [{"kind": "pilum"}]
	Encounters.apply(small, ctx, r)
	check(not Spoils.due(small, ctx) and not Spoils.pot(small).is_empty(), "a single spear is not worth a council: it waits in the stores for the next haul")


func spoils_and_villages() -> void:
	var s := fresh()
	rich(s)
	s.company.pos = [ctx.region.site_pos("vau").x + 4.0, ctx.region.site_pos("vau").y]
	var l := Spoils.left(s, ctx)
	var plan := {"men": {}, "village": {"food": 9, "items": [l["items"][1].id]}, "to": "vau"}
	check(Commands.divide(s, ctx, plan).why == "not_here", "a village gets its part from our hands, not from a distance")
	s.company.pos = [ctx.region.site_pos("vau").x, ctx.region.site_pos("vau").y]
	var v := Settlements.by_id(s, "vau")
	var was := [float(v.trust), float(v.fear), float(v.food), float(s.company.food)]
	check(Commands.divide(s, ctx, plan).ok and float(v.trust) > was[0] and float(v.fear) < was[1], "there, food buys trust, and swords in the thatch buy courage")
	check(is_equal_approx(float(v.food) - was[2], 9.0) and is_equal_approx(was[3] - float(s.company.food), 9.0), "and the food moves from one store to the other")
	check(s.chronicle.any(func(e): return e.code == "spoils_shared"), "the chronicle remembers who had a part")


func waiting() -> void:
	var s := fresh()
	rich(s)
	var w: Dictionary = men(s)[0]
	var start := float(w.loyalty)
	var stores := wealth(s)
	var seen := []
	for d in 5:
		s.hours = float(s.hours) + 24.0
		Spoils.day(s, ctx)
		seen.append(roundi(float(w.loyalty) - start))
	check(seen[0] == 0 and seen[1] < 0 and seen[2] < seen[1], "the men wait two days in peace, then grumble %s" % str(seen))
	check(Spoils.pot(s).is_empty() and wealth(s) == stores and seen[4] == seen[3], "after four nobody expects a share any more: it all stays in the stores")


func saves() -> void:
	var s := fresh()
	rich(s)
	men(s)[0].path = "scout"
	men(s)[1]["called"] = true
	Company.leave(s, ctx, men(s)[2], "deserted")
	var back := SaveGame.deserialize(SaveGame.serialize(s), ctx)
	check(back.ok and SaveGame._near(back.state, s), "skills, records, the report, the pot and who left all survive a save")
	var large := SimContext.load_from()
	for name in ["save_v03", "save_v2_world40", "save_v3_world80", "v3_seed49_h233"]:
		var old := SaveGame.deserialize(FileAccess.get_file_as_string("res://tests/campaign/fixtures/%s.json" % name), large)
		check(old.ok and old.state.company.warriors.all(func(w): return w.has("loyalty") and w.path == "" and w.service.battles == 0), "%s: an older save loads, and its men get an empty record" % name)
		if old.ok:
			WorldSim.step(old.state, large, 200)
			check(Spoils.pot(old.state).is_empty() and SaveGame.deserialize(SaveGame.serialize(old.state), large).ok, "%s: and plays on" % name)


# --- the words and the windows ----------------------------------------------------------------------------------------

func words() -> void:
	var need := []
	for p in ["spearman", "swordsman", "skirmisher", "scout"]: need.append_array(["path." + p, "path.%s.why" % p])
	for k in ["damage", "block", "pierce", "taken", "throw", "ambush", "speed", "stamina"]: need.append_array(["fight." + k, "fight.%s.tip" % k])
	for k in ctx.rules.items: need.append("item.%s.tip" % k)
	for k in ["battle", "battle.kills", "wounded", "promoted", "path", "mended"]: need.append("log." + k)
	for k in ["item_away", "has_path", "man_hurt", "too_green", "wrong_weapon", "no_pupils", "busy", "trained_today", "hunted", "no_food", "too_hurt", "no_spoils", "not_enough", "not_spare", "not_here"]: need.append("err." + k)
	for k in ["drilled", "learnt_path", "spoils_divided", "spoils_shared", "spoils_kept", "spoils_wait", "deserted_took"]: need.append("chr." + k)
	var all: Dictionary = say._all
	var missing := need.filter(func(k): return not all.en.has(k) or not all["pt-PT"].has(k))
	check(missing.is_empty(), "every new sentence exists in English and in Portuguese %s" % str(missing))
	var holes := RegEx.create_from_string("\\{\\w+\\}")
	var odd := []
	for k in all.en:
		var a: Array = holes.search_all(all.en[k]).map(func(m): return m.get_string())
		var b: Array = holes.search_all(str(all["pt-PT"].get(k, ""))).map(func(m): return m.get_string())
		a.sort()
		b.sort()
		if a != b: odd.append(k)
	check(odd.is_empty(), "with the same holes in both %s" % str(odd))


func texts(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).map(func(l): return l.text) + n.find_children("*", "Button", true, false).map(func(b): return b.text)


## Words that never got translated look like "ui.something" or still have a hole.
func leaks(n: Node) -> Array:
	var bad := RegEx.create_from_string("^[a-z]+\\.[a-z_.]+$|\\{\\w+\\}")
	var foreign := TranslationServer.get_locale() != "en"   # a name written into a longer line is not translated by itself
	return texts(n).filter(func(t): return bad.search(t) != null or (foreign and Company.GROUP_NAMES.any(func(b): return " " + b in t or t.begins_with(b + ":"))))


func press(g: GameRoot, k: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.pressed = down
		root.push_input(e)
	g.hud.refresh(0.0)


func crosses(n: Node) -> Array:
	return n.find_children("Close", "Button", true, false).filter(func(b): return b.is_visible_in_tree())


func windows() -> void:
	root.size = Vector2i(1600, 900)
	var g := GameRoot.new()
	g.micro = true
	g.save_path = "user://t_management.save"
	g.autosave_path = "user://t_management_auto.save"
	root.add_child(g)
	g.set_process(false)
	g.use_real_battle = false
	await process_frame
	g.strings.set_locale("en")
	var s := fresh()
	s.ticks = 0
	g._start(s)
	g.hud.refresh(0.0)
	var digest := func() -> String: return str(SaveGame.normalize(g.state)).sha256_text()
	var was: String = digest.call()
	check(g.hud.war.reading() and crosses(g.hud.war).size() == 1, "the opening page has a cross")
	crosses(g.hud.war)[0].pressed.emit()
	g.selected = "vau"
	g.hud.selected = "vau"
	g.hud.site_anchor = Vector2(500, 500)
	g.hud.refresh(0.0)
	check(not g.hud.war.reading() and g.hud._acts.visible and crosses(g.hud._acts).size() == 1, "behind it, the place panel, with its own")
	press(g, KEY_ESCAPE)
	check(g.selected == "", "Escape closes the place panel")
	g.hud.selected = ""
	g.hud.toggle_help()
	check(crosses(g.hud.get_node("Help")).size() == 1, "the help has a cross")
	press(g, KEY_ESCAPE)
	check(not g.hud.get_node("Help").visible, "and Escape closes it")
	g.hud.paused = false
	press(g, KEY_TAB)
	check(g.hud.window() is CompanyPanel and g.hud.paused, "Tab opens the company and time holds")
	g._on_map_clicked(Vector2(8.0, 8.0), MOUSE_BUTTON_LEFT)
	g._on_map_clicked(Vector2(8.0, 8.0), MOUSE_BUTTON_RIGHT)
	check(digest.call() == was and g.hud._shade.visible and g.hud._shade.mouse_filter == Control.MOUSE_FILTER_STOP, "the map under a window takes no orders")
	press(g, KEY_ESCAPE)
	check(g.hud.window() == null and not g.hud.paused and not g.hud._shade.visible, "Escape closes it and time goes on")
	g.hud.paused = true
	g.hud.toggle_roster()
	g.hud.toggle_spoils()
	check(not g.hud._roster.visible and g.hud._spoils.visible, "one window at a time")
	g.hud.close_window()
	check(digest.call() == was, "after all that opening and closing nothing in the campaign has changed")
	await fits(g)
	# a real encounter waits: it is a decision, not a window
	g.hud.close_window()
	convoy(g.state)
	g.hud.refresh(0.0)
	check(g.hud._card.visible and crosses(g.hud._card).is_empty(), "a waiting battle has no cross")
	press(g, KEY_ESCAPE)
	check(g.hud._card.visible and g.state.encounter.pending != null, "and Escape does not run from it")
	var req: Dictionary = g.state.encounter.pending
	var r := won(req)
	r.cargo = {"disposition": "captured", "share": 1.0}
	r.loot = [{"kind": "gladius"}]
	g._on_encounter_finished(r)
	g.hud.refresh(0.0)
	check(g.hud.window() is SpoilsPanel, "after the battle its report opens by itself")
	check(texts(g.hud._spoils).any(func(t): return "What it cost" in t) and texts(g.hud._spoils).any(func(t): return "Who gets the spoils?" in t), "with what it cost and what there is to divide")
	for loc in ["en", "pt-PT"]:
		g.strings.set_locale(loc)
		g.hud.refresh(0.0)
		check(leaks(g.hud._spoils).is_empty(), "%s: no broken words in the report %s" % [loc, str(leaks(g.hud._spoils))])
	g.strings.set_locale("en")
	g.hud.refresh(0.0)
	var had := wealth(g.state)
	for i in 6:
		if i % 2 == 0: crosses(g.hud._spoils)[0].pressed.emit()
		else: g._on_command("spoils", [])
		g.hud.refresh(0.0)
	g._on_encounter_finished(r)   # a repeated signal
	check(wealth(g.state) == had and Spoils.due(g.state, ctx), "closing and opening the report gives nothing and takes nothing")
	g._on_command("spoils", [])
	g.hud._spoils.plan = {"men": {"silver": 6}, "village": {}}
	g.hud._spoils.rebuild()
	var divide: Button = g.hud._spoils.find_children("*", "Button", true, false).filter(func(b): return b.text == "Divide it like this")[0]
	divide.pressed.emit()
	divide.pressed.emit()
	check(wealth(g.state)[0] == had[0] - 6 and g.hud.window() == null, "two quick clicks divide it once")
	var disk := SaveGame.read(g.autosave_path, ctx)
	check(disk.ok and Spoils.pot(disk.state).is_empty(), "and the save on disk already knows")
	g.queue_free()
	await village()


## The windows stay on the screen, with a handful of men and with dozens, in both languages.
func fits(g: GameRoot) -> void:
	for n in [0, 45]:
		for i in n:
			var w := Company.make_warrior(g.state, ctx, ["lanceiro", "espadeiro", "fundeiro", "batedor"][i % 4], "vau")
			w.group = 1 + i % 3
			if i % 6 == 0: w.health = 30.0
		g.state.company.fallen.append({"id": "w900", "name": "Aius", "origin": "vau", "day": 170, "encounter": "e", "archetype": "lanceiro", "xp": 5})   # an old grave, without a record
		for loc in ["en", "pt-PT"]:
			g.strings.set_locale(loc)
			for tab in ["men", "stores", "gone"]:
				g.hud._roster.tab = tab
				if g.hud.window() == null: g.hud.toggle_roster()
				g.hud._roster.rebuild()
				await process_frame
				await process_frame
				var box := g.hud._roster.get_global_rect()
				var x: Rect2 = crosses(g.hud._roster)[0].get_global_rect()
				check(Rect2(0, 40, 1600, 812).encloses(box) and box.end.x - x.end.x < 40.0 and x.position.y - box.position.y < 40.0 and leaks(g.hud._roster).is_empty(),
					"%d men, %s, %s: on the screen, cross at the top right, words whole %s" % [g.state.company.warriors.size(), loc, tab, str(leaks(g.hud._roster))])
	g.strings.set_locale("en")
	# the worst morning after: dozens of names, ten graves, one of every kind of arms to share out
	g.state.company["report"] = {"encounter": "x", "type": "emboscada", "outcome": "vitoria", "day": 170, "with": "patrol_1", "food": 9.0, "silver": 30, "romans": 20, "fame": 5.0, "field": false,
		"dead": range(10).map(func(i): return {"id": "x%d" % i, "name": "Talabaro", "rank": "veterano", "battles": 9}),
		"hurt": range(12).map(func(i): return {"id": "y%d" % i, "name": "Vironio", "health": 30}), "lost": ctx.rules.items.keys(), "items": ctx.rules.items.keys(),
		"xp": range(45).map(func(i): return {"id": "z%d" % i, "name": "Reburro", "xp": 14, "kills": i % 2, "rank": ""})}
	var all := []
	for i in 3:
		for k in ctx.rules.items: all.append(Company.add_item(g.state, k).id)
	g.state.company.silver = 60
	g.state.company["spoils"] = {"silver": 30, "food": 9.0, "items": all, "men": men(g.state).map(func(w): return w.id), "day": Clock.day_of(g.state.hours), "encounters": ["x"]}
	for loc in ["en", "pt-PT"]:
		g.strings.set_locale(loc)
		g.hud.open_window(g.hud._spoils)
		for i in 4: await process_frame
		var box := g.hud._spoils.get_global_rect()
		var ok: Rect2 = g.hud._spoils.find_children("*", "Button", true, false).filter(func(b): return b.text == g.strings.t("ui.sp.confirm"))[0].get_global_rect()
		check(Rect2(0, 40, 1600, 812).encloses(box) and box.encloses(ok) and leaks(g.hud._spoils).is_empty(), "%s: the biggest report still fits, with its buttons in sight %s" % [loc, box])
	g.strings.set_locale("en")
	g.hud._spoils.plan = {"men": {}, "village": {}}
	g.hud._spoils._share("gladius", "men", 2)
	check(g.hud._spoils.plan.men["items"].size() == 2 and Spoils.why(g.state, ctx, g.hud._spoils.plan) == "", "two swords of three to the men, by the number")
	g.hud._spoils._share("gladius", "men", 9)
	check(g.hud._spoils.plan.men["items"].size() == 3, "never more than there are")
	g.hud.close_window()
	g.state.company.erase("spoils")
	g.state.company.erase("report")
	g.hud.toggle_roster()
	var panel: CompanyPanel = g.hud._roster
	panel.tab = "men"
	for f in CompanyPanel.FILTERS:
		panel.filter = f
		for by in CompanyPanel.SORTS:
			panel.sort = by
			panel.rebuild()
			if f == "wounded" and by == "health":
				var h: Array = panel._order.map(func(id): return float(Company.warrior(g.state, id).health))
				var sorted := h.duplicate()
				sorted.sort()
				check(h.size() == 8 and h == sorted, "wounded men, worst first: %d" % h.size())
	panel.filter = "all"
	panel.sort = "band"
	panel.rebuild()
	var first: String = panel.who
	press(g, KEY_DOWN)
	check(panel.who != first and panel.who == panel._order[1], "the arrow keys go down the list")


func village() -> void:
	var hud := VillageHud.new()
	root.add_child(hud)
	await process_frame
	var said := []
	hud.chosen.connect(func(i): said.append(i))
	hud.dismissed.connect(func(): said.append("closed"))
	hud.show_dialogue("Arco", "chief", "Speak.", [{"label": "Pay", "enabled": true}, {"label": "Leave", "enabled": true}])
	check(crosses(hud).size() == 1, "a conversation has a cross")
	crosses(hud)[0].pressed.emit()
	check(said == ["closed"], "and closing it answers nothing")
	hud.queue_free()
