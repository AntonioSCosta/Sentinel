extends SceneTree
## R6B measurement: companies that live off the market instead of the war, to see whether anybody grows rich doing it. No battles
## (every meeting is walked away from) and no war orders. What they start with is noted, what they end with, and how hungry they went.
##   idle      camps at Vau and buys bread while there is silver
##   cutter    cuts timber or straw all the daylight and goes round the villages selling it
##   butcher   hunts all the daylight and sells what is over two days' food
##   peddler   carries to each village and merchant whatever it is paid most for, bought where it is cheapest
##   godot --headless --path . -s res://tools/sim_trade.gd -- [--plan=NAME] [--seeds=4] [--days=30]

const ROUND := ["vau", "penedo", "ribeira"]

var ctx: SimContext


func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	ctx = SimContext.micro_valley()
	for plan in ["idle", "cutter", "butcher", "peddler"]:
		if args.get("plan", plan) != plan: continue
		for i in int(args.get("seeds", 4)):
			print("%-8s %s" % [plan, play(plan, 101 + i * 37, int(args.get("days", 30)))])
	quit()


func play(plan: String, seed: int, days: int) -> Dictionary:
	var s := WorldGen.new_campaign(seed, ctx)
	var out := {"earned": 0, "spent": 0, "cut": 0, "hungry_h": 0, "most": 0}
	var last := Clock.day_of(s.hours) + days
	var next := 0
	while s.over == null and Clock.day_of(s.hours) < last:
		if s.encounter.pending != null: Encounters.withdraw(s, ctx)
		var c: Dictionary = s.company
		if float(c.busy_until) <= float(s.hours) and Hunting.away(s).is_empty() and c.path.is_empty():
			_deal(plan, s, out)
			if plan != "idle" and not _work(plan, s, out) and int(s.ticks) % 8 == 0:
				var at: String = Company.settlement_here(s, ctx, Vision.company_pos(s)).get("id", "")
				if at == ROUND[next % 3]: next += 1
				Commands.move_to(s, ctx, ctx.region.site_pos(ROUND[next % 3]))
		WorldSim.step(s, ctx, 1)
		out.hungry_h += 0.25 if float(c.food) <= 0.0 else 0.0
		out.most = maxi(out.most, int(c.silver))
	out.merge({"end": "day %d" % (Clock.day_of(s.hours) - 167) if s.over == null else str(s.over), "silver": int(s.company.silver), "food": int(s.company.food), "men": s.company.warriors.size(), "goods": s.company.get("materials", {})})
	return out


func _work(plan: String, s: Dictionary, out: Dictionary) -> bool:
	if plan == "cutter":
		for good in ["timber", "straw"]:
			if int(s.company.get("materials", {}).get(good, 0)) < 20 and Commands.cut(s, ctx, good).ok:
				out.cut += 1
				return true
	if plan == "butcher":
		for kind in ["deer", "boar", "hare"]:
			var men: Array = Hunting.hunters(s, ctx, kind).slice(0, 6).map(func(w): return w.id)
			if Hunting.why_not(s, ctx, kind, men) == "" and float(Hunting.outlook(s, ctx, kind, men).mean) > 0.8 and Commands.hunt(s, ctx, kind, men).ok:
				out.cut += 1
				return true
	return false


## Sells what the plan lives off, one good at a time until they want no more; then buys bread for two days.
func _deal(plan: String, s: Dictionary, out: Dictionary) -> void:
	for who in Trade.partners(s, ctx):
		var d := Trade.partner(s, ctx, who)
		var two := 2.0 * Company.food_per_day(s, ctx, "plain")
		var sell: Array = {"cutter": ["timber", "straw"], "butcher": ["food"], "peddler": Trade.goods(ctx).filter(func(g): return g != "food")}.get(plan, [])
		for good in sell:
			while (good != "food" or float(s.company.food) > two + 1.0) and _one(s, who, good, -1, out): pass
		while float(s.company.food) < two and _one(s, who, Trade.FOOD, 1, out): pass
		if plan == "peddler":     # whatever anybody pays more for than it costs here (nothing, if the prices are sound: then the cheapest)
			for good in sell:
				if Trade.stock(d, good) > 1 and int(s.company.silver) > 12: _one(s, who, good, 1, out)


## shortcut: one unit a deal, the rounding goes against the company; a person puts several on the table and loses less, by less than one silver a deal.
func _one(s: Dictionary, who: String, good: String, n: int, out: Dictionary) -> bool:
	for k in ([5, 1] if n < 0 or good == Trade.FOOD else [1]):
		var r := Commands.deal(s, ctx, who, {good: n * k})
		if r.ok and (n > 0 or r.gain > 0):
			out.earned += r.gain
			out.spent += r.cost
			return true
	return false
