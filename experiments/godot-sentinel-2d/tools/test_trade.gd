extends SceneTree
## R6B: the market, the merchants and the works: every good comes from somewhere, every deal adds up, nobody grows rich going
## round in a circle, and what is built is paid for, carried, used and lost once.
##   godot --headless --path . -s res://tools/test_trade.gd [-- --part=deals|prices|stores|merchants|work|field|save|words|screen]

const VAU := Vector2(3.5, 5.5)
const WOODS := Vector2(4.5, 1.5)

var ctx: SimContext
var checks := 0
var failures := 0


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("  [%s] %s" % ["PASS" if ok else "FAIL", what])


func _initialize() -> void:
	var part := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="): part = a.get_slice("=", 1)
	ctx = SimContext.micro_valley()
	for t in [["deals", _deals], ["prices", _prices], ["stores", _stores], ["merchants", _merchants], ["work", _work], ["field", _field], ["save", _save], ["words", _words], ["screen", _screen]]:
		if part in ["", t[0]]:
			print("\n" + str(t[0]))
			await t[1].call()
	print("\nTRADE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


# ─────────────────────────── the scene ───────────────────────────

## A morning with nobody else about, the company at `at`.
func scene(seed := 5, at := VAU) -> Dictionary:
	var s := WorldGen.new_campaign(seed, ctx)
	quiet(s)
	s.company.pos = [at.x, at.y]
	s.company.path = []
	s.company.food = 30.0
	while Clock.hour_of(s.hours) != 9: WorldSim.step(s, ctx, 1)
	return s


func quiet(s: Dictionary) -> void:
	for x in s.romans: x.active = false
	for b in s.bands: b.active = b.kind == "merchant"
	s.bands_pool = 0


func vau(s: Dictionary) -> Dictionary:
	return Settlements.by_id(s, "vau")


func merchant(s: Dictionary, who: String, at: Vector2) -> Dictionary:
	Trade._arrive(s, ctx, who)
	var p: Dictionary = Rome.party(s, "merchant_" + who)
	p.pos = [at.x, at.y]
	return p


## All there is of everything, wherever it lies: {silver, food, good...}.
func all_of(s: Dictionary) -> Dictionary:
	var out := {"silver": int(s.company.silver), "food": float(s.company.food)}
	for good in Trade.goods(ctx):
		if good != "food": out[good] = 0
	for it in s.company.items: out[it.kind] += 1
	for good in s.company.get("materials", {}): out[good] += int(s.company.materials[good])
	for d in s.settlements + s.bands.filter(func(b): return b.active):
		out.silver += int(d.get("silver", 0))
		out.food += float(d.food)
		for good in d.get("goods", {}): out[good] += int(d.goods[good])
	out.food = snappedf(out.food, 0.001)
	return out


# ─────────────────────────── deals ───────────────────────────

func _deals() -> void:
	var s := scene()
	check(Trade.on(s, ctx) and Trade.partners(s, ctx) == ["vau"], "Vau trades, and nobody else is within reach")
	check(Trade.stock(vau(s), "timber") == 14 and Trade.stock(vau(s), "falcata") == 2 and Trade.stock(vau(s), "cota") == 0, "it has what it makes, and nothing it does not")
	s.company.silver = 60
	var had := all_of(s)
	var q := Trade.quote(s, ctx, "vau", {"timber": 8, "falcata": 1, "food": 4})
	check(q.ok and q.silver == 60 - q.cost and q.load > Company.carried(s, ctx) and all_of(s) == had, "a quote says what it would cost (%d) and weigh, and changes nothing" % q.cost)
	var arms: int = s.company.items.size()
	var d := Commands.deal(s, ctx, "vau", {"timber": 8, "falcata": 1, "food": 4})
	check(d.ok and s.company.materials.timber == 8 and s.company.items.size() == arms + 1 and s.company.items[-1].kind == "falcata" and s.company.food == 34.0, "bought: 8 timber, a falcata, 4 rations")
	check(int(s.company.silver) == q.silver and int(vau(s).silver) == 14 + q.cost and all_of(s) == had, "our silver is theirs now, and nothing was made or lost")
	check(Trade.stock(vau(s), "timber") == 6 and Trade.stock(vau(s), "falcata") == 1, "and it is gone from their stores")
	# what cannot be done, and leaves everything as it was
	had = all_of(s)
	var before := var_to_str(s)
	for bad in [[{"falcata": 2}, "no_stock"], [{"timber": -9}, "not_spare"], [{"cota": -1}, "not_spare"], [{"gold": 1}, "unknown"], [{"timber": 1.5}, "unknown"], [{}, "nothing"], [{"timber": 0}, "nothing"]]:
		check(Commands.deal(s, ctx, "vau", bad[0]).why == bad[1], "%s: %s" % [bad[0], bad[1]])
	s.company.silver = 1
	check(Commands.deal(s, ctx, "vau", {"falcata": 1}).why == "no_silver", "one silver buys no falcata")
	s.company.silver = int(q.silver)
	check(Commands.deal(s, ctx, "ribeira", {"straw": 1}).why == "not_here" and Commands.deal(s, ctx, "merchant_boutius", {"straw": 1}).why == "not_here", "nobody deals from far away")
	check(var_to_str(s) == before, "a refused deal changes nothing at all")
	# selling: what is worn stays worn
	var worn: Array = Company.equipped_ids(s).keys()
	var lances: int = s.company.items.filter(func(it): return it.kind == "lanca" and not worn.has(it.id)).size()
	check(Trade.ours(s, ctx, "lanca") == lances, "%d spears nobody carries, of %d" % [lances, s.company.items.filter(func(it): return it.kind == "lanca").size()])
	for i in 4: Company.add_item(s, "pilum")
	had = all_of(s)
	vau(s).silver = 40
	had.silver = all_of(s).silver
	check(Commands.deal(s, ctx, "vau", {"pilum": -4}).why == "enough", "a village takes no more arms than it has a use for")
	d = Commands.deal(s, ctx, "vau", {"pilum": -2, "timber": -3})
	check(d.ok and Trade.ours(s, ctx, "pilum") == 2 and d.gain == floori(2 * 6 * 0.6 + 3 * 0.4 + 0.0001) and all_of(s) == had, "two pila and three timber sold for %d" % d.gain)
	check(Company.equipped_ids(s).keys() == worn and worn.all(func(id): return not Company.item(s, id).is_empty()), "nobody lost what he carries")
	vau(s).silver = 1
	check(Commands.deal(s, ctx, "vau", {"pilum": -2}).why in ["they_no_silver", "enough"] and Commands.deal(s, ctx, "vau", {"food": -8}).why == "they_no_silver", "they cannot pay with silver they do not have")
	d = Commands.deal(s, ctx, "vau", {"food": -8, "timber": 6})
	check(d.ok and d.cost > d.gain and int(vau(s).silver) == 1 + d.cost - d.gain, "but goods for goods, they can")
	# as much as the men can carry, and no more
	s.company.silver = 500
	vau(s).goods.timber = 200
	check(Commands.deal(s, ctx, "vau", {"timber": 150}).why == "too_heavy", "more than the men can lift")
	var w := Trade.quote(s, ctx, "vau", {"timber": 60})
	check(w.ok and w.pace < 1.0, "sixty timber can be carried, slowly (%.0f %%)" % (w.pace * 100.0))
	# who they are matters
	var fond := Trade.buy_price(s, ctx, vau(s), "lanca")
	vau(s).posture = "neutra"
	check(Trade.buy_price(s, ctx, vau(s), "lanca") > fond, "those who only put up with us ask more")
	vau(s).posture = "colabora"
	check(Commands.deal(s, ctx, "vau", {"lanca": 1}).why == "refuses", "and Rome's friends sell us nothing")
	# the old doors open on the same store
	s = scene()
	s.company.silver = 60
	had = all_of(s)
	var kind := Interactions.smith_item(s, ctx, "vau")
	var price := Interactions.smith_price(s, ctx, "vau")
	check(Interactions.run(s, ctx, "vau", "smith").ok and int(s.company.silver) == 60 - price and Trade.stock(vau(s), kind) == 1, "the smith in the village sells from the same store")
	check(Commands.buy_food(s, ctx, "vau", 5).ok and Commands.sell_food(s, ctx, "vau", 5).ok and all_of(s) == had, "so does the keeper of the grain")
	for i in 12:
		s.company.silver = 100
		Interactions.run(s, ctx, "vau", "smith")
	check(["falcata", "lanca", "caetra"].all(func(k): return Trade.stock(vau(s), k) == 0) and not Interactions.available(s, ctx, "vau").any(func(a): return a.id == "smith" and a.enabled), "and when he has sold all he made, there is no more")


# ─────────────────────────── prices ───────────────────────────

## The dearest anybody pays for a good against the cheapest anybody sells it, over every village, posture and state of its
## stores, with a bargainer in the company: buying to sell never pays, anywhere.
func _prices() -> void:
	var s := scene()
	s.company.warriors[1].trait = "negociante"
	merchant(s, "boutius", VAU)
	merchant(s, "reburrus", VAU)
	var worst := INF
	for good in Trade.goods(ctx):
		var low := INF
		var high := 0.0
		for d in s.settlements + s.bands.filter(func(b): return b.kind == "merchant"):
			for posture in (["comprometida", "amiga", "neutra"] if d.has("posture") else [""]):
				if posture != "": d.posture = posture
				for n in [0, 1, 3, 8, 14, 40]:
					if good != "food": d.goods[good] = n
					elif d.has("posture"): d.food = float(d.families) + n
					var p := Trade.buy_price(s, ctx, d, good)
					if p > 0.0: low = minf(low, p)
					high = maxf(high, Trade.sell_price(ctx, d, good))
		worst = minf(worst, low / high)
		if low <= high: check(false, "%s is bought at %.2f and sold at %.2f" % [good, low, high])
	check(worst > 1.0, "nothing can be sold for what it was bought for, anywhere: at best %.0f %% of it is lost" % ((1.0 - 1.0 / worst) * 100.0))
	# and round and round, for real
	s = scene()
	s.company.warriors[1].trait = "negociante"
	s.company.silver = 100
	var worth := 100
	for i in 30:
		Commands.deal(s, ctx, "vau", {"timber": 1 + i % 3, "lanca": i % 2})
		Commands.deal(s, ctx, "vau", {"timber": -1 - i % 3, "lanca": -(i % 2)})
	check(int(s.company.silver) < worth, "thirty times round leaves us poorer: %d of 100" % s.company.silver)
	var a := Trade.buy_price(s, ctx, vau(s), "timber")
	WorldSim.step(s, ctx, 4)
	check(is_equal_approx(a, Trade.buy_price(s, ctx, vau(s), "timber")), "a price does not move by itself")


# ─────────────────────────── the villages' stores ───────────────────────────

func _stores() -> void:
	var s := scene()
	s.company.silver = 500
	Commands.deal(s, ctx, "vau", {"timber": 14, "falcata": 2})
	for i in 40: Trade.stock(vau(s), "timber")
	check(Trade.stock(vau(s), "timber") == 0, "looking at the market fills nothing")
	Trade.day(s, ctx)
	var one := Trade.stock(vau(s), "timber")
	for i in 6: Trade.day(s, ctx)
	check(one == 1 and Trade.stock(vau(s), "timber") == 10 and Trade.stock(vau(s), "falcata") == 1, "seven days later: %d timber and one falcata" % Trade.stock(vau(s), "timber"))
	for i in 60: Trade.day(s, ctx)
	check(Trade.stock(vau(s), "timber") == 14 and Trade.stock(vau(s), "falcata") == 2, "never beyond what it keeps")
	vau(s).goods.timber = 16
	s.hours = 24.0 * 100
	Trade.day(s, ctx)
	check(Trade.stock(vau(s), "timber") == 15, "what is over is used up")
	vau(s).goods.timber = 4
	for how in [["situation", "punished"], ["hungry", true]]:
		var was: Variant = vau(s)[how[0]]
		vau(s)[how[0]] = how[1]
		for i in 5: Trade.day(s, ctx)
		check(Trade.stock(vau(s), "timber") == 4, "%s: nobody cuts wood" % how[1])
		vau(s)[how[0]] = was
	# raided
	s = scene()
	var had: Dictionary = vau(s).duplicate(true)
	Settlements.raid_done(s, ctx, vau(s), "requisition")
	check(Trade.stock(vau(s), "timber") < had.goods.timber and int(vau(s).silver) < had.silver, "a raid leaves less in the stores: %d of %d timber" % [Trade.stock(vau(s), "timber"), had.goods.timber])
	var t := Trade.stock(vau(s), "timber")
	Settlements.raid_done(s, ctx, vau(s), "requisition", {"stores": 0.0, "houses": 0.0, "people": 0.0, "saved": true})
	check(Trade.stock(vau(s), "timber") == t, "a raid beaten off costs it nothing")
	vau(s).situation = "burnt"
	Trade.day(s, ctx)
	check(vau(s).goods.is_empty() and Trade.partners(s, ctx).is_empty(), "nobody trades in the ashes")


# ─────────────────────────── the merchants ───────────────────────────

func _merchants() -> void:
	# left alone: they come, go round, trade, leave and come back
	var s := scene(3)
	var seen := {}
	var most := 0
	var trips := {}
	var gone := 0
	var ok := true
	for i in 24 * 4 * 26:
		quiet(s)
		if s.encounter.pending != null or s.over != null: break
		var was := all_of(s)
		var here: Array = s.bands.filter(func(b): return b.kind == "merchant" and b.active).map(func(b): return b.id)
		var midnight := Clock.day_of(s.hours)
		s.company.path = []
		WorldSim.step(s, ctx, 1)
		var now: Array = s.bands.filter(func(b): return b.kind == "merchant" and b.active)
		most = maxi(most, now.size())
		if now.map(func(b): return b.id) == here and Clock.day_of(s.hours) == midnight:
			var is_ := all_of(s)
			is_.erase("food"); was.erase("food")     # eaten
			ok = ok and is_ == was
		for id in here:
			if not now.any(func(b): return b.id == id): gone += 1
		for b in now:
			seen[b.id] = true
			for v in b.seen: trips["%s %s" % [b.id, v]] = true
	check(seen.size() == 2 and most <= 2, "two merchants, and never a third")
	check(trips.size() == 6, "each of them went to every village: %s" % str(trips.keys()))
	check(gone >= 3 and int(s.market.trips) >= 9, "they left %d times, and came back (%d villages called at)" % [gone, s.market.trips])
	check(ok, "between midnights no silver and no goods are made or lost, only passed on")
	# he moves whether we see him or not, and his stock is the one we meet
	s = scene()
	var m := merchant(s, "boutius", Vector2(2.5, 7.5))
	m.goal = {"kind": "stay", "until": 0.0}
	WorldSim.step(s, ctx, 3)
	check(Rome.pos_of(m).distance_to(Vector2(2.5, 7.5)) > 0.5 and m.goal.kind == "road", "he takes the road on his own")
	m.pos = [VAU.x, VAU.y]
	m.path = []
	m.goal = {"kind": "stay", "until": 9e9}
	check(Trade.partners(s, ctx) == ["vau", "merchant_boutius"], "met in Vau, there are two to deal with")
	var stock := Trade.stock(m, "pele")
	s.company.silver = 60
	check(Commands.deal(s, ctx, m.id, {"pele": stock}).ok and Trade.stock(m, "pele") == 0 and Commands.deal(s, ctx, m.id, {"pele": 1}).why == "no_stock", "all %d of his skins, and then there are none" % stock)
	WorldSim.step(s, ctx, 24 * 4)
	check(Trade.stock(m, "pele") == 0, "nor the next day")
	# trouble
	s = scene(5, Vector2(12.5, 1.5))
	m = merchant(s, "boutius", Vector2(6.5, 3.5))
	m.goal = {"kind": "stay", "until": 0.0}
	var b := {"id": "bandits_9", "kind": "bandit", "home": [5.5, 6.5], "men": 9, "pos": [5.5, 4.0], "path": [], "dest": null, "active": true, "goal": {"kind": "lurk", "until": 9e9}, "food": 5.0, "arms": ["lanca"], "robbed": [], "truce": 0.0}
	s.bands.append(b)
	Trade._onward(s, ctx, m)
	check(m.goal.kind != "road" or m.path.all(func(xy): return Vector2(xy[0], xy[1]).distance_to(Vector2(5.5, 4.0)) > 1.6), "with bandits by the way he stays, or takes another (%s)" % m.goal.kind)
	m.goal = {"kind": "road", "village": "vau"}
	m.path = [[7.5, 3.5], [8.5, 3.5]]
	Trade.merchant(s, ctx, m, 0.25)
	check(m.goal.kind == "run", "seeing them on the road, he makes for the nearest houses")
	m.pos = [5.5, 4.4]
	var had := all_of(s)
	var load: Dictionary = m.goods.duplicate()
	check(Outlaws._rob_road(s, ctx, b) and not m.active and b.goods == load and int(b.silver) == 30 and all_of(s) == had, "caught, he loses all of it to them, and nothing vanishes")
	check(s.market.back.boutius == Clock.day_of(s.hours) + 5, "he will be back, days later")
	# and out of their packs again
	s.company.materials = {}
	var arms: int = s.company.items.size()
	var silver := int(s.company.silver)
	Outlaws.fought(s, ctx, {"loot": []}, b, true, true, [])
	check(int(s.company.silver) == silver + 30 and s.company.materials.straw == 6 and s.company.items.size() == arms + 7 and not b.has("goods"), "whoever beats them has it: 30 silver, 6 straw and 7 pieces")
	# soldiers
	s = scene(5, Vector2(12.5, 1.5))
	m = merchant(s, "boutius", Vector2(6.5, 3.5))
	m.goal = {"kind": "road", "village": "vau"}
	m.path = [[5.5, 3.5]]
	var x: Dictionary = s.romans[0]
	x.active = true
	x.pos = [6.4, 3.5]
	x.goal = {"kind": "raid", "village": "vau", "raid": "requisition", "ends": null}
	Trade.merchant(s, ctx, m, 0.25)
	check(m.food == 0.0 and int(m.silver) == 30, "soldiers out for grain take his, and leave him the rest")
	x.active = false
	m.pos = s.company.pos.duplicate()
	s.company.target = {"party": m.id}
	WorldSim.step(s, ctx, 2)
	check(s.encounter.pending == null, "and nobody fights a merchant")


# ─────────────────────────── the work ───────────────────────────

func until(s: Dictionary, done: Callable, hours: float) -> float:
	var from := float(s.hours)
	while not done.call() and float(s.hours) < from + hours: WorldSim.step(s, ctx, 1)
	return float(s.hours) - from


func _work() -> void:
	var s := scene(5, WOODS)
	var men := Works.hands(s, ctx)
	var food := float(s.company.food)
	check(Commands.make_why(s, ctx, "stakes") == "short_timber" and Commands.make_why(s, ctx, "fire_roll") == "short_straw", "nothing is built out of nothing")
	check(Commands.cut_why(s, ctx, "straw") == "no_straw" and Commands.cut_why(s, ctx, "timber") == "", "timber in the woods, no straw")
	var c := Commands.cut(s, ctx, "timber")
	check(c.ok and c.n == men / 2 and c.hours == 4 and not s.company.has("materials"), "%d men cut %d timber in four hours" % [men, c.n])
	check(Commands.train(s, ctx).why == "busy" and Commands.cut(s, ctx, "timber").why == "busy" and Commands.make(s, ctx, "stakes").why == "busy" and not Commands.ambush(s, ctx).ok and not Commands.hunt(s, ctx, "deer", [s.company.warriors[1].id]).ok, "and meanwhile they do nothing else")
	check(until(s, func(): return not s.company.has("job"), 9.0) in [4.0, 4.25] and s.company.materials.timber == c.n, "then it is in the stores")
	check(float(s.company.food) <= food, "and they ate meanwhile")
	# building: cost, crews, hours
	s.company.materials.timber = 30
	check(Works.build_hours(s, ctx, "stakes", 1) == 4 and Works.build_hours(s, ctx, "stakes", 3) == 4 and men >= 15, "%d men are three crews: three palisades in the time of one" % men)
	for i in range(1, s.company.warriors.size()):
		if i > 7: s.company.warriors[i].health = 20.0
	check(Works.hands(s, ctx) == 8 and Works.build_hours(s, ctx, "stakes", 3) == 12, "eight men are one crew: twelve hours")
	for w in s.company.warriors.slice(4): w.health = 20.0
	check(Commands.make_why(s, ctx, "stakes") == "few_hands" and Commands.make_why(s, ctx, "fire_roll") == "short_straw", "four men build no palisade")
	for w in s.company.warriors: w.health = 100.0
	for w in s.company.warriors.slice(8): w.health = 20.0
	var b := Commands.make(s, ctx, "stakes", 2)
	check(b.ok and b.hours == 8 and s.company.materials.timber == 14 and not s.company.has("works"), "two begun: 16 timber paid, nothing to show yet")
	until(s, func(): return s.company.has("works"), 5.0)
	check(int(s.company.works.stakes) == 1 and s.company.has("job"), "the first after four hours, the second under way")
	var clock := float(s.hours)
	check(Commands.stop_work(s, ctx).ok and s.company.materials.timber == 22 and int(s.company.works.stakes) == 1 and not s.company.has("job") and float(s.company.busy_until) == clock, "called off: the first is kept, the timber of the second comes back")
	check(Commands.stop_work(s, ctx).why == "no_work", "and only once")
	s.company.materials.timber = 24
	check(Commands.make_why(s, ctx, "stakes", 3) == "works_full" and Commands.make_why(s, ctx, "stakes", 2) == "" and Commands.make_why(s, ctx, "stakes", 0) == "unknown" and Commands.make_why(s, ctx, "ballista") == "unknown", "three of a kind at most, and nothing we do not know how to make")
	# cutting called off half way
	s = scene(5, WOODS)
	c = Commands.cut(s, ctx, "timber")
	WorldSim.step(s, ctx, 8)
	Commands.stop_work(s, ctx)
	check(int(s.company.materials.timber) == floori(c.n * 0.5), "half the hours, half the timber")
	# weight
	s.company.materials.timber = 0
	var pace := Company.load_factor(s, ctx)
	s.company["works"] = {"stakes": 3, "fire_roll": 3}
	s.company.materials = {"timber": 24, "straw": 16}
	check(Company.load_factor(s, ctx) < pace, "a full train is slower: %.0f %% of the pace" % (Company.load_factor(s, ctx) * 100.0))
	s.company.food = 200.0
	check(Commands.cut_why(s, ctx, "timber") == "too_heavy", "and there is an end to what can be carried")
	# men away do not build; enemies near stop the work
	s = scene(5, WOODS)
	var hunters: Array = Hunting.hunters(s, ctx, "deer").slice(0, 3).map(func(w): return w.id)
	check(Hunting.why_not(s, ctx, "deer", hunters) == "", "three can go after deer")
	Commands.hunt(s, ctx, "deer", hunters)
	check(Works.hands(s, ctx) == men - 3 and Commands.make_why(s, ctx, "stakes") != "", "three out hunting are three hands fewer")
	s.company["job"] = {"what": "build", "kind": "stakes", "left": 1, "teams": 1, "until": s.hours + 4.0, "end": s.hours + 4.0}
	Encounters._fall_back(s, ctx)
	check(not s.company.has("job"), "driven off, they leave what was half made")
	# straw, in the open
	s = scene(5, Vector2(12.5, 2.5))
	check(Commands.cut_why(s, ctx, "timber") == "no_timber" and Commands.cut(s, ctx, "straw").ok, "straw grows in the open, timber does not")


# ─────────────────────────── to the field and back ───────────────────────────

func _field() -> void:
	for won in [true, false]:
		var s := WorldGen.new_campaign(4, ctx)
		s.company["works"] = {"stakes": 2, "fire_roll": 1}
		s.company["materials"] = {"timber": 3}
		var p := Rome.party(s, "patrol_1")
		var req := Encounters.freeze(s, ctx, p, "prepared")
		check(req.sides[0].works == {"stakes": 2, "fire_roll": 1}, "the battle has what is carried, and no more")
		var res := {}
		var made := BattlefieldGenerator.generate(BattlefieldGenerator.spec_of(req))
		var sim := HybridSim.new(made.map, Nav2D.new(made.map))
		sim.start_encounter(HybridCampaignAdapter.to_encounter(req, ctx.rules, made.encounter).encounter, HybridSim.ControlMode.MODE_A_TACTICAL, 4)
		check(int(sim.works.stakes) == 2, "two palisades to set down")
		var spot := Vector2.INF
		for q in sim.lus_squads:
			for k in 40:
				var at: Vector2 = q.anchor + Vector2.RIGHT.rotated(k * 0.6) * (40.0 + k * 3.0)
				if spot == Vector2.INF and sim.preparation_trigger("stakes", at) != Vector2.INF: spot = at
		check(sim.prepare_guerrilla("stakes", spot) and int(s.company.works.stakes) == 2, "one is set down, and is still ours")
		check(sim.remove_preparation(sim.prepared_works("stakes")[0]) and sim.prepared_works("stakes").is_empty(), "taken up again")
		sim.prepare_guerrilla("stakes", spot)
		for f in sim.fighters:
			if f.side == ("rom" if won else "lus"): sim._damage_fighter(f, 9999.0, null, Vector2.DOWN)
		for i in 60 * 5:
			if not sim.ended: sim.step()
		res = HybridCampaignAdapter.to_result(sim, req, ctx.rules)
		var ok: bool = Encounters.apply(s, ctx, res).ok
		check(ok and int(s.company.works.stakes) == (2 if won else 1), "%s: %d palisades left" % ["won" if won else "lost", s.company.works.stakes])
	# the carts themselves
	var took := {}
	for seed in range(1, 20):
		var s := WorldGen.new_campaign(seed, ctx)
		var p: Dictionary = s.romans.filter(func(x): return x.kind == "convoy" and x.active)[0]
		p.cargo = {"food": 10.0, "silver": 5, "items": ["pilum"]}
		p.men = 6
		s.encounter.pending = Encounters.freeze(s, ctx, p, "prepared")
		if not Commands.fight(s, ctx, TestTacticalAdapter.new(ctx.rules)).ok or s.encounter.receipts.values()[-1].outcome != "vitoria": continue
		took = s.company.get("materials", {})
		break
	check(int(took.get("timber", 0)) > 0 and int(took.timber) <= int(ctx.rules.market.cart_timber), "captured carts are broken up for timber: %s" % str(took))


# ─────────────────────────── saves ───────────────────────────

func _save() -> void:
	var s := scene(7)
	merchant(s, "reburrus", VAU)
	s.company.silver = 80
	Commands.deal(s, ctx, "vau", {"timber": 14})
	Commands.make(s, ctx, "stakes", 1)
	WorldSim.step(s, ctx, 3)
	var back := SaveGame.deserialize(SaveGame.serialize(s), ctx)
	check(back.ok, "a save with a merchant, a market and work under way opens")
	var t: Dictionary = back.state
	for x in [s, t]: WorldSim.step(x, ctx, 24 * 4 * 6)
	check(var_to_str(SaveGame.normalize(s)) == var_to_str(SaveGame.normalize(t)), "and six days later it is the same campaign")
	check(int(t.company.works.stakes) == 1 and int(t.company.materials.timber) == 6, "with its palisade built once")
	# from before
	var old := WorldGen.new_campaign(7, ctx)
	old.erase("market")
	for v in old.settlements:
		v.erase("goods")
		v.erase("silver")
	old.bands = old.bands.filter(func(b): return b.kind != "merchant")
	old.company["making"] = {"kind": "stakes", "until": float(old.hours) + 2.0}
	old.company.busy_until = float(old.hours) + 2.0
	back = SaveGame.deserialize(SaveGame.serialize(old), ctx)
	check(back.ok and Trade.on(back.state, ctx) and Trade.stock(vau(back.state), "timber") == 14, "a save from before the market gets one")
	WorldSim.step(back.state, ctx, 12)
	check(int(back.state.company.get("works", {}).get("stakes", 0)) == 1 and not back.state.company.has("job"), "and the palisade it was building is finished")
	# twice the same
	var a := WorldGen.new_campaign(11, ctx)
	var b := WorldGen.new_campaign(11, ctx)
	for x in [a, b]:
		for i in 24 * 4 * 12:
			if x.encounter.pending != null: Encounters.withdraw(x, ctx)
			WorldSim.step(x, ctx, 1)
	check(SaveGame.serialize(a) == SaveGame.serialize(b), "the same seed, the same markets and merchants")


# ─────────────────────────── words and windows ───────────────────────────

func _words() -> void:
	var say := Strings.new()
	var bad := RegEx.create_from_string("(^| )[a-z]+\\.[a-z_.]+( |$)|\\{\\w+\\}")
	for loc in ["en", "pt-PT"]:
		say.locale = loc
		var said := []
		for good in Trade.goods(ctx) + ["stakes", "fire_roll"]:
			said.append_array([GoodsLook.name_of(say, good), GoodsLook.tip(say, ctx, good)])
		for n in [1, 3]:
			for code in ["cut_timber", "cut_straw", "built_stakes", "built_fire_roll", "merchant_robbed", "merchant_stripped"]:
				said.append(say.chronicle(ctx, {"code": code, "args": {"n": n, "id": "merchant_boutius", "by": "bandits_1", "food": 4}, "h": 0.0}))
		for why in ["not_here", "raided", "refuses", "unknown", "no_stock", "not_spare", "enough", "nothing", "no_silver", "they_no_silver", "too_heavy", "busy", "hunted", "dark", "no_timber", "no_straw", "short_timber", "short_straw", "works_full", "few_hands", "no_work", "none_left"]:
			said.append(say.t("err." + why))
		for why in ["no_stock", "raided", "too_far", "refuses"]: said.append(say.t("why." + why))
		for who in ctx.rules.market.merchants:
			said.append(say.name_of(ctx, "merchant_" + who))
			for key in ["merchant", "merchant.beside"]: said.append(CampaignAlerts.say({"key": key, "args": {"with": "merchant_" + who}}, say, ctx))
		check(said.all(func(x): return x != "" and bad.search(x) == null), "%s: every new sentence is whole %s" % [loc, said.filter(func(x): return x == "" or bad.search(x) != null)])
	# every good has a row for its picture, and something to show while there is none (R6C)
	for good in Trade.goods(ctx) + ["stakes", "fire_roll"]:
		if GoodsLook.row(good).is_empty() or GoodsLook.icon(good) == null: check(false, "%s has no look" % good)
	check(GoodsLook.icon("something new") != null and Trade.goods(ctx).all(func(g): return Trade.category(ctx, g) in ["food", "material", "weapon", "shield", "armor"]), "every good has a kind and a picture, or a sign in its place")


func _screen() -> void:
	root.size = Vector2i(1600, 900)
	var g := GameRoot.new()
	g.micro = true
	g.save_path = "user://t_trade.save"
	g.autosave_path = "user://t_trade_auto.save"
	root.add_child(g)
	g.set_process(false)
	await process_frame
	g.strings.set_locale("en")
	g._start(scene())
	var s: Dictionary = g.state
	g.hud.war.put_away()
	g._on_command("select", ["vau"])
	g.hud.refresh(0.0)
	await process_frame
	var open: Array = g.hud.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree() and b.text == "Trade")
	check(open.size() == 1 and not open[0].disabled and not "act." in open[0].tooltip_text and open[0].tooltip_text != "", "the village's card has one door to its market: %s" % (open[0].tooltip_text if not open.is_empty() else "none"))
	open[0].pressed.emit()
	var w: TradePanel = g.hud._trade
	check(g.hud.window() == w and w.who == "vau", "it opens on Vau")
	var was := var_to_str(s)
	for n in ["timber_p5", "timber_p1", "falcata_p1"]: w.find_child(n, true, false).pressed.emit()
	check(w.lines == {"timber": 6, "falcata": 1} and var_to_str(s) == was, "goods are put on the table, and nothing has changed hands")
	var cost := int(Trade.quote(s, ctx, "vau", w.lines).cost)
	check(not w.find_child("Agree", true, false).disabled and "pay %d," % cost in w.find_child("Sum", true, false).text, "it says what they cost: " + w.find_child("Sum", true, false).text)
	w.find_child("falcata_p1", true, false).pressed.emit()
	check(w.find_child("falcata_p1", true, false).disabled and w.find_child("Agree", true, false).disabled, "two falcatas are all he has, and more than we can pay")
	check("silver" in w.find_child("Agree", true, false).tooltip_text, "and it says so: " + w.find_child("Agree", true, false).tooltip_text)
	w.find_child("falcata_m1", true, false).pressed.emit()
	w.find_child("Agree", true, false).pressed.emit()
	check(int(s.company.materials.timber) == 6 and int(s.company.silver) == 20 - cost and w.lines.is_empty() and g.hud.window() == w, "agreed: 6 timber, %d silver left, and the window stays for more" % s.company.silver)
	# with a merchant there are two
	merchant(s, "boutius", VAU).goal = {"kind": "stay", "until": 9e9}
	Vision.update_intel(s, ctx)
	var a: Array = CampaignAlerts.now(s, ctx).filter(func(x): return x.key == "merchant.beside")
	check(a.size() == 1 and a[0].go == ["market", ["merchant_boutius"]], "an alert says that he is here, and opens his goods")
	g.hud.close_window()
	g._on_command(a[0].go[0], a[0].go[1])
	check(w.who == "merchant_boutius" and w.find_child("With_vau", true, false) != null, "with the village one press away")
	g.hud.close_window()
	# the works
	s.company.materials = {"timber": 24, "straw": 0}
	g.hud.navigate("stores")
	await process_frame
	var three: Button = g.hud.find_child("Make_stakes_3", true, false)
	check(three != null and not three.disabled and g.hud.find_child("Make_fire_roll_1", true, false).disabled, "three palisades in one press; no straw, no ball")
	three.pressed.emit()
	await process_frame
	check(Works.job(s).get("left", 0) == 3 and int(s.company.materials.timber) == 0, "they are begun, and the timber is paid")
	g.hud.refresh(0.0)
	await process_frame
	var stop: Button = g.hud.find_child("Stop_work", true, false)
	check(stop != null, "and can be called off")
	if stop != null:
		stop.pressed.emit()
		check(Works.job(s).is_empty() and int(s.company.materials.timber) == 24, "with the timber back")
	g.queue_free()
	await process_frame
