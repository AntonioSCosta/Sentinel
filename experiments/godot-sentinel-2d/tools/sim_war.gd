extends SceneTree
## R2 measurement: plays the first campaign with scripted captains, one per strategy, on several seeds, and prints how
## each ends, when, and how the time went. Fights use the labelled test adapter, so results say what the campaign
## allows, never how a battle feels. Options after `--`: --seeds=N --plan=NAME
## --guards=N (R5D): any plan, leaving N men (the greenest) in every village that will have them, while 8 can still march
## --hunt (R6A): any plan, sending four men after the likeliest game whenever the food is short of four days
## --bands=fight|pay|leave (R6A): what is done about bandits: fought when the odds are fair, paid when they are not, or left alone
## --trade (R6B): any plan, dealing with whoever is beside the company: spare arms sold, bread bought for five days, timber for a palisade
## --resist=keep|refuse|lean (R9-A): what is done about the communities' requests: promised and kept when the company can, refused, or
##   kept and then called in (food when short, a warband from every sworn community); without it nobody answers them
## --nohelp (R9-A): the talkers never lend a hand with the work
## host (R9-B.1): the arms plan until Vetilius is here; then calls out every sworn village that will come, gathers them and goes
##   after him when the numbers are fair. Its friends die in the same proportion as the company, which the plain test adapter leaves out.
## --captain=fair|greedy|generous|open (R4): how the spoils are divided, with a drill or a skill whenever there is time

const PLANS := ["idle", "diplomat", "road", "guerrilla", "refusal", "arms", "hunger", "wanderer", "newcomer", "carer", "reckless", "warden", "envoy", "helper", "host"]     # helper (R9-A): lends its backs to one village after another and says nothing else to anybody
const NEWS := ["war_levy", "war_target", "war_demand", "war_arrived", "war_refused", "war_submitted", "convoy_left", "threat",
	"war_band_home", "war_band_struck", "war_band_held", "overrun", "war_pact_broken", "war_hurried", "war_hungry"]
const WALK := 0.4       ## h/s while marching (speed 3)
const ADVANCE := 1.0    ## h/s while waiting ("until something happens")
const THINK := 6.0      ## seconds a player spends on one decision
const FIGHT := 150.0    ## seconds a real battle takes

var ctx: SimContext
var trace := false
var words := Strings.new()
var captain := ""
var guards := 0
var hunting := false
var bands := "leave"
var trading := false
var resist := ""
var backs := true


func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	ctx = SimContext.micro_valley()
	trace = args.has("trace")
	captain = str(args.get("captain", ""))
	guards = int(args.get("guards", 0))
	hunting = args.has("hunt")
	bands = str(args.get("bands", "leave"))
	trading = args.has("trade")
	backs = not args.has("nohelp")
	resist = str(args.get("resist", ""))
	var seeds := int(args.get("seeds", 8))
	for plan in PLANS:
		if args.has("plan") and args.plan != plan:
			continue
		var tally := {}
		var hill := {}
		var sums := {"min": 0.0, "acts": 0, "fights": 0, "wait": 0.0, "first": 0.0}
		for i in seeds:
			var r := play(plan, 101 + i * 37)
			tally[r.end] = int(tally.get(r.end, 0)) + 1
			for k in sums:
				sums[k] += r[k]
			for k in r.hills: if k != "with": hill[k] = float(hill.get(k, 0.0)) + float(r.hills[k])
			if args.has("v"):
				print("  ", plan, " ", r)
		print("%-10s %s | min %.0f acts %.0f fights %.1f longest wait %.0fs first act %.0fs" % [plan, tally, sums.min / seeds,
			sums.acts / float(seeds), sums.fights / float(seeds), sums.wait / seeds, sums.first / seeds])
		print("%-10s hills: %s" % [plan, " ".join(["hunts", "food", "hurt", "met", "beaten", "settled", "stole", "seen", "deals", "earned", "spent", "built"].map(func(k): return "%s %.1f" % [k, float(hill.get(k, 0.0)) / seeds]))])
	quit()


func play(plan: String, seed: int) -> Dictionary:
	var s := WorldGen.new_campaign(seed, ctx)
	var fighter := Friends.new(ctx.rules) if plan == "host" else TestTacticalAdapter.new(ctx.rules)
	var hosts := {"called": 0, "most": 0, "fell": 0, "largest": 0, "host": 0}     # R9-B.1
	var t := 0.0
	var quiet := 0.0
	var longest := 0.0
	var first := -1.0
	var acts := 0
	var fights := 0
	var places := {"raids": 0, "defended": 0, "held": 0, "assaults": 0, "stormed": 0}     # R5B
	var terms := {}     # R5E: how often there would have been time to form up, and why
	var seen: int = s.chronicle.size()
	var hills := {"hunts": 0, "food": 0.0, "hurt": 0, "met": 0, "beaten": 0, "settled": 0, "stole": 0, "seen": 0.0}     # R6A
	while s.over == null and t < 3 * 3600.0:
		if s.encounter.pending != null:
			var strong: bool = int(s.encounter.pending.sides[1].at_start) <= Company.fit_count(s, ctx) * (1.3 if s.encounter.pending.initiative == "prepared" else 0.9)
			var place := str(s.encounter.pending.battlefield.id)
			terms[s.encounter.pending.deployment.why] = int(terms.get(s.encounter.pending.deployment.why, 0)) + 1
			var wild: bool = Outlaws.is_band(s.encounter.pending.sides[1].source)
			hills.met += int(wild)
			if wild and not strong:
				var o := Outlaws.terms(s, ctx, Rome.party(s, s.encounter.pending.sides[1].source.id))
				for how in ["warn", "silver", "pay"]:
					if s.encounter.pending != null and o[how].why == "" and Commands.settle(s, ctx, how).ok: hills.settled += 1
				if s.encounter.pending == null:
					t += THINK
					continue
			if plan == "host":
				strong = TestTacticalAdapter.ratio(s.encounter.pending, ctx.rules) >= 1.1
				hosts.largest = maxi(hosts.largest, int(s.encounter.pending.sides[1].at_start) + _ours(s.encounter.pending))
			if plan == "reckless" or plan == "warden" and place in ["village", "roman_fort"]:
				strong = true
			if (strong and wild) or (strong and plan in ["road", "guerrilla", "arms", "hunger", "reckless", "newcomer", "warden", "host"]) or not s.encounter.pending.conditions.withdrawal_allowed:
				if Commands.fight(s, ctx, fighter).ok:
					fights += 1
					var won: bool = s.encounter.receipts.values()[-1].outcome == "vitoria"
					hills.beaten += int(won and wild)
					if place == "village":
						places.defended += 1
						places.held += int(won)
					elif place == "roman_fort":
						places.assaults += 1
						places.stormed += int(won)
					t += FIGHT
			else:
				Encounters.withdraw(s, ctx)
			t += THINK
			longest = maxf(longest, quiet)
			quiet = 0.0
			continue
		if (plan == "host" and _gather(s)) or (captain != "" and _manage(s)) or (guards > 0 and _post(s)) or (hunting and _forage(s, hills)) or (trading and _trade(s, hills)) or (bands == "fight" and _clear(s)) or (resist != "" and _answer(s)) or _decide(plan, s):
			acts += 1
			if trace: print(snappedf(s.hours / 24.0 - 167, 0.01), " ", s.company.pos, " ", s.company.stance, " food ", s.company.food, " ", s.chronicle[-1].code, " ", Warbands.all(s))
			t += THINK
			if first < 0.0:
				first = t
			longest = maxf(longest, quiet)
			quiet = 0.0
		WorldSim.step(s, ctx, 1)
		if plan == "host":
			hosts.most = maxi(hosts.most, Warbands.all(s).reduce(func(n, b): return n + (int(b.men) if b.task == "with" else 0), 0))
			if s.war.get("host", {}).get("state", "") == "with": hosts.host = 1
		if hills.seen == 0.0 and s.intel.known.values().any(func(k): return k.get("kind", "") == "bandit"): hills.seen = t / 60.0     # minutes of play
		if trace and int(s.ticks) % 96 == 0:
			var p := Rome.party(s, "praetor")
			print("DAY ", Clock.day_of(s.hours) - 167, " fort ", int(s.forts[0].food), "/", s.forts[0].garrison, " depot ", int(s.rome.depot_food), " att ", int(s.rome.attention), " V ", p.men if p.active else 0,
				" food ", int(Rome.supply(ctx, p).food), " aut ", snappedf(Rome.autonomy(ctx, p), 0.1), " ", p.goal.kind, " losses ", s.war.losses, " trust ", s.settlements.map(func(x): return [x.id, int(x.trust), int(x.fear), int(x.food)]),
				" ", s.chronicle.slice(-5).map(func(e): return e.code))
		var fast: bool = quiet > float(ctx.rules.valley.get("wait_hours", INF)) / ADVANCE   # GameRoot does the same
		var dt := 0.25 / (WALK if not s.company.path.is_empty() else ADVANCE * (float(ctx.rules.valley.wait_mult) if fast else 1.0))
		t += dt
		quiet += dt
		if s.chronicle.size() != seen:
			hills.stole += s.chronicle.slice(seen).filter(func(e): return e.code == "bandits_stole").size()
			places.raids += s.chronicle.slice(seen).filter(func(e): return e.code == "threat").size()
			if s.chronicle.slice(maxi(0, s.chronicle.size() - 3)).any(func(e): return e.h == s.hours and e.code in NEWS):
				longest = maxf(longest, quiet)
				quiet = 0.0
			seen = s.chronicle.size()
	var e: Variant = s.war.ending
	hosts.called = s.chronicle.filter(func(x): return x.code == "favour_muster").size()
	hosts.fell = s.chronicle.filter(func(x): return x.code == "muster_home").reduce(func(n, x): return n + int(x.args.dead), 0)
	return {"end": e.id if e != null else str(s.over), "min": t / 60.0, "acts": acts, "fights": fights, "wait": longest,
		"first": maxf(0.0, first), "day": Clock.day_of(s.hours) - 167, "pacts": s.war.pacts.keys(), "sub": s.war.submitted.keys(),
		"men0": s.war.men0, "men": s.company.warriors.size(), "fail": s.war.failures, "hungry": s.war.hungry, "food": int(s.company.food),
		"silver": int(s.company.silver), "left": s.company.get("deserted", []).size(), "dead": s.company.fallen.size(), "places": places, "hills": hills, "hosts": hosts, "terms": terms, "asks": _asks(s), "lent": s.settlements.map(func(x): return int(x.away)), "bands": Warbands.all(s).map(func(b): return [b.home, b.men, b.fallen]), "posts": s.chronicle.filter(func(x): return x.code == "posted").size(), "stood": ["held", "broken", "hid"].map(func(k): return s.chronicle.filter(func(x): return x.code == "garrison_" + k).size()), "skills": s.company.warriors.filter(func(x): return x.path != "").size(),
		"veterans": s.company.warriors.filter(func(x): return Company.rank(ctx, x).id == "veterano").size(),
		"loyal": roundi(s.company.warriors.reduce(func(a, x): return a + float(x.loyalty), 0.0) / maxf(1.0, s.company.warriors.size()))}


static func _ours(req: Dictionary) -> int:
	return req.sides[0].warriors.size() + req.sides[0].get("allies", []).reduce(func(n, a): return n + int(a.men), 0)


## The test adapter, with the friends bleeding as the company does.
class Friends extends TestTacticalAdapter:
	func resolve(request: Dictionary) -> Dictionary:
		var out := super(request)
		var asked: Array = request.sides[0].get("allies", [])
		if not asked.is_empty():
			var odds := ratio(request, _rules)
			var risk := clampf(0.35 / maxf(0.1, odds), 0.03, 0.6) * (0.6 if out.outcome == "vitoria" else 1.4 if out.outcome == "derrota" else 1.0) * 0.35
			out["telemetry"] = {"allies": asked.map(func(a): return {"id": a.id, "dead": mini(int(a.men), roundi(int(a.men) * risk))})}
		return out


## R9-B.1: one step of calling the villages out, bringing them together and going after Vetilius.
func _gather(s: Dictionary) -> bool:
	var c: Dictionary = s.company
	var p := Rome.party(s, "praetor")
	if not s.war.came or not p.active or float(c.busy_until) > float(s.hours):
		return false
	var at: String = Company.settlement_here(s, ctx, Vision.company_pos(s)).get("id", "")
	if at != "":
		for o in Resistance.favours(s, ctx, at):
			if o.id == "res_muster" and o.enabled and int(o.args.trust) >= -16: return Resistance.act(s, ctx, at, o.id).ok
	for b in Warbands.all(s):
		if b.has("term") and b.task != "with" and int(b.term) - Clock.day_of(s.hours) > 2 and Warbands.order(s, ctx, b.home, "war_band_with").ok: return true
	var called := Warbands.all(s).filter(func(b): return b.has("term"))
	if c.path.is_empty() and called.size() < 3:
		for id in War.IDS:
			if id != at and War.sworn(s, id) and Warbands.could_call(s, ctx, Settlements.by_id(s, id)).why == "" and not s.resist.get("asked", {}).has(id) and int(s.resist.owed.get(id, 0)) >= 1:
				return Commands.move_to(s, ctx, ctx.region.site_pos(id)).ok
	if called.is_empty() or c.stance == "ambush" or not called.all(func(b): return b.task != "with" or Warbands.beside(s, ctx, b)):
		return false
	var men: int = called.reduce(func(n, b): return n + Warbands.fit(b), 0) + Company.fit_count(s, ctx)
	return c.path.is_empty() and men >= int(p.men) and Vision.company_pos(s).distance_to(Rome.pos_of(p)) > 0.4 and Commands.move_to(s, ctx, Rome.pos_of(p)).ok


## One order, or false to let time pass.
func _decide(plan: String, s: Dictionary) -> bool:
	var c: Dictionary = s.company
	if plan == "idle" or float(c.busy_until) > float(s.hours):
		return false
	var w: Dictionary = s.war
	var at: String = Company.settlement_here(s, ctx, Vision.company_pos(s)).get("id", "")
	if plan == "wanderer":   # goes round the villages and answers nothing
		if c.path.is_empty() and int(s.ticks) % 60 == 0:
			return Commands.move_to(s, ctx, ctx.region.site_pos(War.IDS[(int(s.ticks) / 60) % 3])).ok
		return false
	if plan == "helper":
		if at != "" and Commands.help(s, ctx, at).ok:
			return true
		if float(c.food) < 6.0 and at != "" and Commands.buy_food(s, ctx, at, 5).ok:
			return true
		return c.path.is_empty() and Commands.move_to(s, ctx, ctx.region.site_pos(War.IDS[(War.IDS.find(at) + 1) % 3])).ok
	if plan == "reckless":   # after every Roman in sight, wounded or not, and never a word with anybody
		return c.path.is_empty() and c.stance != "ambush" and _hunt(s)
	if plan == "warden":     # R5B: stands in front of whoever Rome comes for, and goes for the camp when it is thinly held
		for v in s.settlements:
			if v.raid != null and v.raid.get("kind") in ["punish", "tribute", "requisition"] and Company.fit_count(s, ctx) >= 8:
				return at != v.id and (c.path.is_empty() or Vector2(c.path[-1][0], c.path[-1][1]).distance_to(ctx.region.site_pos(v.id)) > 0.6) and Commands.move_to(s, ctx, ctx.region.site_pos(v.id)).ok
		if c.path.is_empty() and Company.fit_count(s, ctx) >= 10:
			var camp: Dictionary = s.intel.get("forts", {}).get("fort_alta", {})
			var by := ctx.region.site_pos("fort_alta") + Vector2(1.0, 0.0)
			var fresh: bool = not camp.is_empty() and float(s.hours) - float(camp.h) < 24.0
			if fresh and int(camp.garrison) > 0 and int(camp.garrison) <= Company.fit_count(s, ctx) + 6 or not fresh and int(s.ticks) % 480 < 96:
				if Vision.company_pos(s).distance_to(by) > 0.2: return Commands.move_to(s, ctx, by).ok
				if not fresh: return c.stance != "scout" and Commands.scout(s, ctx, "fort_alta").ok
				return Encounters.assault_why(s, ctx, "fort_alta") == "" and Interactions.run(s, ctx, "fort_alta", "assault").ok
	if plan == "envoy" and at == "penedo" and not w.pacts.has("penedo") and not w.deeds.has("penedo") and Company.spare_items(s, ctx, "weapon").size() < int(ctx.rules.war.arms):
		for x in c.warriors:      # R5E: it never means to fight, so its own arms buy Penedo's oath
			if x.archetype != "chefe" and str(x.equipment.get("weapon", "")) != "": return Commands.unequip(s, x.id, "weapon").ok
	if plan == "carer" and at != "":   # men first: rest until all are fit, half rations when short, wounded left in good hands
		var short: bool = float(c.food) < 6.0
		if bool(c.get("short_rations", false)) != short:
			return Commands.standing_order(s, "short_rations", short).ok
		if s.war.levy == null and s.war.target != at and Company.fit_count(s, ctx) < c.warriors.size():
			return c.stance != "rest" and Commands.rest(s).ok
	if at != "":
		for o in War.options(s, ctx, at):
			if o.enabled and _wants(plan, s, o.id, at):
				return War.act(s, ctx, at, o.id).ok
		if float(c.food) < 10.0 and Commands.buy_food(s, ctx, at, 5).ok:
			return true
		var here := Settlements.by_id(s, at)
		if int(here.volunteers) > 0 and c.warriors.size() < 18 and Commands.recruit(s, ctx, at, 2).ok:
			return true
		if backs and plan in ["diplomat", "refusal", "envoy"] and c.path.is_empty() and Commands.help(s, ctx, at).ok:
			return true
	for b in Warbands.all(s).filter(func(x): return x.task == ""):
		var want := "war_band_road"
		var danger: String = w.target if w.target != "" else (w.reprisal.id if w.reprisal != null else (w.levy.id if w.levy != null else ""))
		if danger != "" and not plan in ["road", "envoy"]:
			want = "war_band_" + danger
		if Warbands.order(s, ctx, b.home, want).ok:
			return true
	if not c.path.is_empty() or c.stance == "ambush" and plan in ["road", "guerrilla", "arms", "hunger", "newcomer", "host"] and Company.fit_count(s, ctx) >= 8:
		return false
	if Company.fit_count(s, ctx) < c.warriors.size() * 0.7:
		if at in ["vau", "ribeira"]:
			return c.stance != "rest" and Commands.rest(s).ok
		return Commands.move_to(s, ctx, ctx.region.site_pos("vau")).ok
	var goal := _goal(plan, s, at)
	if goal == "road":
		var post := Vector2(5.5, 6.5)
		for at_km in [Vector2(5.5, 6.5), Vector2(2.5, 8.5), Vector2(10.5, 8.5)]:
			if not War.scouted(s, ctx, at_km):
				post = at_km
				break
		if Vision.company_pos(s).distance_to(post) > 0.2:
			return Commands.move_to(s, ctx, post).ok
		return c.stance != "ambush" and Commands.ambush(s, ctx).ok
	if goal != "" and goal != at:
		return Commands.move_to(s, ctx, ctx.region.site_pos(goal)).ok
	return at != "" and c.stance != "rest" and Commands.rest(s).ok


## R4: divides what there is to divide in the captain's way, and trains while the company has nothing on its hands.
func _manage(s: Dictionary) -> bool:
	if Spoils.due(s, ctx):
		var here := Spoils.village_here(s, ctx)
		var l := Spoils.left(s, ctx)
		var arms: Array = l["items"].map(func(it): return it.id)
		var plan := {}
		match captain:
			"fair": plan = Spoils.fair(s, ctx)
			"generous": plan = {"men": {"silver": l.silver, "food": 0, "items": arms}}
			"open":   # the men's usual part, and what is left of the arms to a village that needs them, if we stand in one
				plan = Spoils.fair(s, ctx)
				if here.is_empty() and Clock.day_of(s.hours) - int(Spoils.pot(s).day) < int(ctx.rules.spoils.wait_days):
					return false
				if not here.is_empty():
					plan["to"] = here.id
					plan["village"] = {"items": arms.filter(func(id): return not plan.men["items"].has(id))}
		return Commands.divide(s, ctx, plan).ok
	if captain == "greedy" or not s.company.path.is_empty() or s.company.stance == "ambush" or float(s.company.food) < 6.0:
		return false
	for w in s.company.warriors:
		for p in ["swordsman", "spearman", "skirmisher"]:
			if Commands.train_why(s, ctx, w.id, p) == "":
				return Commands.train(s, ctx, w.id, p).ok
	return Company.pupils(s, ctx).size() >= 3 and Commands.train(s, ctx).ok


## R5D: makes up the guard of the village the company stands in, with the men who have least to lose it.
func _post(s: Dictionary) -> bool:
	var here := Company.settlement_here(s, ctx, Vision.company_pos(s))
	if here.is_empty() or Garrison.why_not(s, ctx, here) != "":
		return false
	var want := mini(mini(guards, Garrison.limit(s, ctx, here)) - Garrison.guards(s, here.id).size(), Company.fit_count(s, ctx) - 9)
	var men: Array = s.company.warriors.filter(func(w): return w.archetype != "chefe" and Company.is_fit(ctx, w))
	men.sort_custom(func(a, b): return a.id < b.id if int(a.xp) == int(b.xp) else int(a.xp) < int(b.xp))
	return want > 0 and Commands.station(s, ctx, here.id, men.slice(0, want).map(func(w): return w.id)).ok


## R6A: four men after the best game here, when the stores are low and nothing presses.
func _forage(s: Dictionary, hills: Dictionary) -> bool:
	var l: Dictionary = s.company.get("hunted_last", {})
	if not l.is_empty() and float(l.h) > float(hills.get("h", -1.0)):
		hills["h"] = l.h
		hills.hunts += 1
		hills.food += float(l.food)
		hills.hurt += l.hurt.size()
	if not s.company.path.is_empty() or s.company.stance == "ambush" or not Hunting.away(s).is_empty() or s.war.levy != null or float(s.company.food) >= 4.0 * Company.food_per_day(s, ctx, "plain"):
		return false
	var best := {}
	for k in ctx.rules.hunting.species:
		var men: Array = Hunting.hunters(s, ctx, k).slice(0, 4).map(func(w): return w.id)
		if Hunting.why_not(s, ctx, k, men) == "":
			var worth := float(Hunting.outlook(s, ctx, k, men).mean)
			if worth > float(best.get("worth", 0.4)): best = {"k": k, "men": men, "worth": worth}
	return not best.is_empty() and Commands.hunt(s, ctx, best.k, best.men).ok


## R6B: once a day with each: sells the spare arms beyond two of a kind, buys bread, and a palisade's worth of timber if that is paid for.
func _trade(s: Dictionary, hills: Dictionary) -> bool:
	hills["built"] = s.chronicle.filter(func(e): return str(e.code).begins_with("built_")).size()
	if Commands.make_why(s, ctx, "stakes") == "" and s.war.levy == null and Commands.make(s, ctx, "stakes").ok: return true
	for who in Trade.partners(s, ctx):
		if int(hills.get("with", {}).get(who, 0)) == Clock.day_of(s.hours): continue
		if not hills.has("with"): hills["with"] = {}
		hills["with"][who] = Clock.day_of(s.hours)
		var lines := {}
		var d := Trade.partner(s, ctx, who)
		for kind in ctx.rules.items:
			lines[kind] = -mini(maxi(0, Trade.ours(s, ctx, kind) - (0 if ctx.rules.items[kind].get("roman", false) else 2)), Trade.wants(ctx, d, kind))
			if lines[kind] < 0 and not Trade.quote(s, ctx, who, lines).ok: lines[kind] = 0
		for n in maxi(0, ceili(5.0 * Company.food_per_day(s, ctx, "plain") - float(s.company.food))):
			lines["food"] = int(lines.get("food", 0)) + 1
			if not Trade.quote(s, ctx, who, lines).ok:
				lines.food -= 1
				break
		if float(s.company.food) + int(lines.get("food", 0)) > 12.0 and int(s.company.get("works", {}).get("stakes", 0)) < 1 and Trade.stock(d, "timber") >= 8:
			lines["timber"] = 8
			if not Trade.quote(s, ctx, who, lines).ok: lines.erase("timber")
		var r := Commands.deal(s, ctx, who, lines)
		if r.ok:
			hills["deals"] = int(hills.get("deals", 0)) + 1
			hills["earned"] = int(hills.get("earned", 0)) + r.gain
			hills["spent"] = int(hills.get("spent", 0)) + r.cost
			return true
	return false


## R6A: goes after a band in sight that has robbed somebody and is no stronger than we are.
func _clear(s: Dictionary) -> bool:
	if s.company.target != null or s.war.levy != null or not Hunting.away(s).is_empty(): return false
	for b in s.bands:
		var k: Dictionary = s.intel.known.get(b.id, {})
		if b.active and b.kind == "bandit" and not b.robbed.is_empty() and float(b.truce) <= float(s.hours) and float(k.get("h", -9.0)) == float(s.hours) and int(b.men) <= Company.fit_count(s, ctx) \
				and float(s.encounter.cooldowns.get(b.id, -1.0)) <= float(s.hours):
			return Commands.follow(s, ctx, b.id).ok
	return false


## R9-A: how the requests ended, by outcome.
func _asks(s: Dictionary) -> Dictionary:
	var out := {}
	for e in s.chronicle.filter(func(x): return str(x.code).begins_with("ask_") or str(x.code).begins_with("favour_")):
		var k := str(e.code).trim_prefix("ask_") + (":" + str(e.args.ask) if e.code == "ask_heard" else "")
		out[k] = int(out.get(k, 0)) + 1
	return out


## R9-A: one step towards what the communities asked, or what they owe us.
func _answer(s: Dictionary) -> bool:
	var c: Dictionary = s.company
	if float(c.busy_until) > float(s.hours):
		return false
	var at: String = Company.settlement_here(s, ctx, Vision.company_pos(s)).get("id", "")
	for a in Resistance.heard(s):
		if resist == "refuse":
			return Resistance.act(s, ctx, a.from, "res_refuse").ok
		var can: bool = {"bread": float(c.food) >= int(a.n) - int(a.got) + 4, "guard": Company.fit_count(s, ctx) >= 12, "bandits": Company.fit_count(s, ctx) >= 11, "timber": int(c.get("materials", {}).get("timber", 0)) >= int(a.n)}.get(a.kind, false)
		if a.state == "offered":
			return Resistance.act(s, ctx, a.from, "res_promise" if can else "res_refuse").ok
		if not can:
			continue
		if a.kind in ["bread", "timber", "guard"] and (a.kind != "guard" or Garrison.guards(s, a.from).size() < int(a.n)):
			if at != a.from:
				if c.path.is_empty() and s.war.levy == null and Commands.move_to(s, ctx, ctx.region.site_pos(a.from)).ok: return true
			elif a.kind == "guard":
				var men: Array = c.warriors.filter(func(w): return w.archetype != "chefe" and Company.is_fit(ctx, w)).slice(-int(a.n)).map(func(w): return w.id)
				if Commands.station(s, ctx, at, men).ok: return true
			elif Resistance.act(s, ctx, at, "res_give_" + str(a.kind)).ok: return true
		elif a.kind == "bandits" and _clear(s): return true
	if resist == "lean" and at != "":
		for o in Resistance.favours(s, ctx, at):
			if o.enabled and (o.id == "res_food" and float(c.food) < 8.0 or o.id == "res_band") and int(o.args.trust) >= -5:
				return Resistance.act(s, ctx, at, o.id).ok
	return false


func _hunt(s: Dictionary) -> bool:
	var best := Vector2.ZERO
	var near := 99.0
	var here := Vision.company_pos(s)
	for p in s.romans:
		if p.active and int(p.men) > 0 and here.distance_to(Rome.pos_of(p)) < near:
			near = here.distance_to(Rome.pos_of(p))
			best = Rome.pos_of(p)
	return near < 99.0 and Commands.move_to(s, ctx, best).ok


func _wants(plan: String, s: Dictionary, id: String, _at: String) -> bool:
	if id.begins_with("war_band_"):
		return false   # ordered below, one at a time
	match id:
		"war_pay": return plan in ["diplomat", "hunger", "newcomer", "carer", "envoy"]
		"war_refuse": return plan in ["refusal", "guerrilla", "arms", "host"] or plan in ["diplomat", "envoy"] and int(s.company.silver) < 10
		"war_boats_silver": return plan != "road"
	return true


func _goal(plan: String, s: Dictionary, at: String) -> String:
	var w: Dictionary = s.war
	if plan == "newcomer":   # goes where the line on top of the map points, and waits there
		var text := WarStrip.counsel(s, ctx, words)
		if "Penedo respects" in text and Company.fit_count(s, ctx) >= 10:
			return "road"
		for id in War.IDS:
			if words.name_of(ctx, id) in text:
				return id
		return at
	if plan == "road":
		return "road" if float(s.company.food) >= 4.0 else "vau"
	if plan == "hunger" and w.target != "" and w.came:   # hide the grain ahead of him, then back to the road
		var pit: bool = w.target != "penedo" and not w.hidden.has(w.target) and Settlements.spare_food(Settlements.by_id(s, w.target)) >= 5.0
		return w.target if pit and Settlements.by_id(s, w.target).raid == null else "road"
	if plan == "guerrilla" and w.came:   # wear his column down on the way to whoever he threatens
		return "road" if int(Rome.party(s, "praetor").men) > 24 or w.target == "" else w.target
	var offer: Variant = w.get("offer")   # answer Rome's terms, but not while the praetor stands at a sworn gate, unless time runs out
	if offer != null and (w.target == "" or not War.sworn(s, w.target) or int(offer.day) - Clock.day_of(s.hours) <= 1):
		return offer.id
	if w.target != "" and War.sworn(s, w.target):
		return w.target
	if w.levy != null and plan != "guerrilla":
		return w.levy.id
	if plan == "envoy" and not w.pacts.has("penedo") and not w.submitted.has("penedo"):
		return "penedo"
	for id in ["vau", "ribeira", "penedo"]:
		if War.options(s, ctx, id).any(func(o): return (o.enabled or o.why == "too_far") and o.id in ["war_swear", "war_council", "war_boats_silver", "war_boats_work", "war_rally"]):
			if id != at:
				return id
	if plan in ["guerrilla", "arms", "host"] and not w.came or plan == "hunger" and (w.pacts.size() >= 2 or w.came):
		return "road"
	return at
