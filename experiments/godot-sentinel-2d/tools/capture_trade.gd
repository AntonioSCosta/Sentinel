extends "res://tools/capture_deployment_campaign.gd"
## R6B in a real window with real clicks and keys (scripted hands, no human player), one route at a time:
##   merchant  a merchant comes into the valley by himself; he is seen, followed, met, bought from and sold to
##   chain     hunt, sell, buy, cut, build, carry, lie in wait, set a palisade down, fight, and carry on with what is left
##   save      a merchant, a market and men at work written to disk and read back
##   godot --path . -s res://tools/capture_trade.gd -- --only=chain [--out=DIR] [--locale=pt-PT] [--size=1280x720]


func _run() -> void:
	var locale := "en"
	var only := "chain"
	var size := Vector2i(1600, 900)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.get_slice("=", 1)
		if a.begins_with("--only="): only = a.get_slice("=", 1)
		if a.begins_with("--locale="): locale = a.get_slice("=", 1)
		if a.begins_with("--size="): size = Vector2i(int(a.get_slice("=", 1).get_slice("x", 0)), int(a.get_slice("x", 1)))
	root.size = size
	g = load("res://scenes/micro.tscn").instantiate()
	g.save_path = "user://trade_ui_%s.save" % only
	g.autosave_path = "user://trade_ui_%s_auto.save" % only
	root.add_child(g)
	for i in 10: await process_frame
	root.size = size
	g.strings.set_locale(locale)
	await begin("start")
	await call("_" + only)
	print("\nCAPTURE_TRADE %s: %d failures" % [only, failed])
	quit(1 if failed > 0 else 0)


func _fits(name: String) -> void:
	var w: Pane = g.hud.window()
	check(w != null and Rect2(Vector2.ZERO, Vector2(1600, 900)).encloses(w.get_global_rect()) and clipped().is_empty(), "%s fits the screen (%s) %s" % [name, str(w.get_global_rect()) if w != null else "not open", str(clipped())])


## The clock of the campaign until `what`; whatever comes up is walked away from.
func _pass(hours: float, what: Callable) -> bool:
	var s: Dictionary = g.state
	var h := float(s.hours) + hours
	while float(s.hours) < h and s.over == null and not what.call():
		if s.encounter.pending != null: Encounters.withdraw(s, g.ctx)
		WorldSim.step(s, g.ctx, 1)
		if int(s.ticks) % 8 == 0: await process_frame
	g.hud.refresh(0.0)
	return what.call()


func _table(good: String, by: int) -> void:
	for i in absi(by) / 5: await click("%s_%s5" % [good, "p" if by > 0 else "m"])
	for i in absi(by) % 5: await click("%s_%s1" % [good, "p" if by > 0 else "m"])


func _merchant() -> void:
	var s: Dictionary = g.state
	s.company.silver = 45     # a company that has been at it for a week
	for kind in ["pilum", "pilum", "gladius"]: Company.add_item(s, kind)
	s.company.food = 60.0
	var known := func(): return s.bands.any(func(b): return b.kind == "merchant" and b.active and Vision.company_pos(s).distance_to(Rome.pos_of(b)) < 3.0)
	check(await _pass(24.0 * 12, known), "on day %d a merchant comes near, by himself" % (Clock.day_of(s.hours) - 167))
	Vision.update_intel(s, g.ctx)
	g.hud.refresh(0.0)
	await shot("tr_merchant_1seen")
	var a: Array = CampaignAlerts.now(s, g.ctx).filter(func(x): return x.key.begins_with("merchant"))
	check(a.size() == 1, "an alert says so")
	if a.is_empty(): return
	var who: String = a[0].args.with
	if a[0].key == "merchant":
		await press(CampaignAlerts.say(a[0], g.strings, g.ctx))
		check(s.company.target != null, "pressed, the company goes to him")
		await _live(func(): return g.hud.window() is TradePanel, 40.0)
	else:
		await press(CampaignAlerts.say(a[0], g.strings, g.ctx))
	check(g.hud.window() is TradePanel and g.hud._trade.who == who, "met on the road, his goods are open")
	if not g.hud.window() is TradePanel: return
	_fits("the merchant's market")
	await shot("tr_merchant_2open")
	var m := Rome.party(s, who)
	var was := {"silver": int(s.company.silver), "his": int(m.silver), "food": float(s.company.food), "arms": int(s.company.items.size())}
	var buy := "pele" if Trade.stock(m, "pele") > 0 else "azagaia"
	await _table("food", mini(6, Trade.stock(m, "food")))
	await _table(buy, 1)
	await _table("pilum", -2)
	var q := Trade.quote(s, g.ctx, who, g.hud._trade.lines)
	await shot("tr_merchant_3table")
	check(q.ok and await click("Agree"), "six rations and a %s against two pila: %d to pay, %d to get" % [buy, q.cost, q.gain])
	check(int(s.company.silver) == was.silver - q.cost + q.gain and int(m.silver) == was.his + q.cost - q.gain and s.company.items.size() == was.arms - 1, "the silver and the goods are where they should be")
	await shot("tr_merchant_4after")
	await click("Close")


func _quiet() -> void:
	for x in g.state.romans: x.active = false
	for b in g.state.bands: b.active = b.kind == "merchant" and b.active


## As much bread as the silver on the table allows, up to a week's.
func _provisions() -> void:
	var t: TradePanel = g.hud._trade
	for i in 28:
		var more := t.lines.duplicate()
		more.food = int(more.get("food", 0)) + 1
		if not Trade.quote(g.state, g.ctx, t.who, more).ok or not await click("food_p1"): break


func _chain() -> void:
	var s: Dictionary = g.state
	_quiet()
	print("  begins with %d silver, %.0f food" % [s.company.silver, s.company.food])
	# 1 hunt
	check(Commands.move_to(s, g.ctx, Vector2(4.5, 1.5)).ok and await _pass(24.0, func(): return s.company.path.is_empty()), "to the woods")
	for n in 10:
		if s.company.food >= 26.0: break
		_quiet()
		await _pass(24.0, func(): return Clock.hour_of(s.hours) in [7, 13])
		await key(KEY_G)
		var kind := "deer" if Hunting.level(s, g.ctx, Hunting.ground_of(g.ctx, Vision.company_pos(s)), "deer") != "none" else "boar"
		if not await click("Game_" + kind) or not await click("GoHunt"):
			await click("Close")
			break
		await _pass(10.0, func(): return Hunting.away(s).is_empty())
		print("    day %d: %s, %.0f rations" % [Clock.day_of(s.hours) - 167, s.company.hunted_last.outcome, s.company.hunted_last.food])
	print("  after the hunts: %.0f food" % s.company.food)
	# 2 timber, cut here
	_quiet()
	await _pass(24.0, func(): return Clock.hour_of(s.hours) == 8)
	await key(KEY_I)
	await shot("tr_chain_1stores")
	_fits("Stores")
	check(await click("Cut_timber") and Works.job(s).get("what", "") == "cut", "the men cut timber")
	await shot("tr_chain_2cutting")
	await click("Close")
	check(await _pass(8.0, func(): return Works.job(s).is_empty()) and int(s.company.materials.timber) > 0, "%d timber cut" % int(s.company.get("materials", {}).get("timber", 0)))
	# 3 the market at Vau: meat for timber
	Commands.move_to(s, g.ctx, Vector2(3.5, 5.5))
	check(await _pass(30.0, func(): return s.company.path.is_empty()), "to Vau")
	_quiet()
	await _pass(24.0, func(): return Clock.hour_of(s.hours) == 9)
	g._on_command("select", ["vau"])
	g.hud.refresh(0.0)
	await create_timer(0.8).timeout     # the map moves to the village, and the card with it
	await shot("tr_chain_3village")
	check(await press("Trade"), "its card opens the market")
	_fits("the market")
	await shot("tr_chain_4market")
	var need := 16 - int(s.company.materials.timber)
	await _table("falcata", -2)
	await _table("lanca", -2)
	await _table("timber", need)
	await _provisions()
	await shot("tr_chain_5table")
	var was := [int(s.company.silver), float(s.company.food)]
	check(await click("Agree") and int(s.company.materials.timber) == 16, "four spare arms sold, %d timber and %d rations bought: silver %d, now %d" % [need, int(s.company.food - was[1]), was[0], s.company.silver])
	await click("Close")
	# 4 two palisades
	await key(KEY_I)
	await shot("tr_chain_6before")
	check(await click("Make_stakes_2"), "two palisades ordered in one press")
	await shot("tr_chain_7building")
	await click("Close")
	check(await _pass(12.0, func(): return Works.job(s).is_empty()) and int(s.company.works.stakes) == 2 and int(s.company.materials.timber) == 0, "and built")
	# the rest of the day: the men drill
	await _pass(24.0, func(): return Clock.hour_of(s.hours) == 9)
	await key(KEY_TAB)
	check(await press(say("ui.co.drill.cost", {"hours": g.ctx.rules.training.hours, "food": g.ctx.rules.training.food})) and float(s.company.busy_until) > float(s.hours), "a drill (%s)" % Commands.train_why(s, g.ctx))
	if g.hud.window() != null: await click("Close")
	await _pass(8.0, func(): return float(s.company.busy_until) <= float(s.hours))
	# 5 carried to the road
	_quiet()
	var pace := Company.load_factor(s, g.ctx)
	Commands.move_to(s, g.ctx, Vector2(5.5, 6.5))
	check(await _pass(30.0, func(): return s.company.path.is_empty()), "carried to the road at %.0f %% of the pace" % (pace * 100.0))
	await _pass(24.0, func(): return Clock.hour_of(s.hours) == 9)
	# 6 set down, fought over, and what is left (a patrol is put on the road so that somebody comes)
	await _ambush()
	s = g.state
	if g.hud.window() != null: await click("Close")
	# 7 and it goes on
	var day := Clock.day_of(s.hours)
	g._on_command("save", [])
	await _pass(24.0, func(): return false)
	check(s.over == null and Clock.day_of(s.hours) == day + 1, "the campaign goes on: %d men, %.0f food, %d silver, %s" % [s.company.warriors.size(), s.company.food, s.company.silver, str(s.company.get("works", {}))])
	await key(KEY_I)
	await shot("tr_chain_8after")
	_fits("Stores after the battle")
	await click("Close")
	# 8 what was taken from the dead pays for bread
	_quiet()
	Commands.halt(s)
	Commands.move_to(s, g.ctx, Vector2(3.5, 5.5))
	check(await _pass(40.0, func(): return s.company.path.is_empty() and not Clock.is_night(g.ctx, float(s.hours))), "back to Vau")
	_quiet()
	g._on_command("market", ["vau"])
	for kind in ["gladius", "pilum", "scutum", "cota"]: await _table(kind, -Trade.ours(s, g.ctx, kind))
	await _provisions()
	var q := Trade.quote(s, g.ctx, "vau", g.hud._trade.lines)
	await shot("tr_chain_9loot")
	check(q.gain > 0 and await click("Agree"), "Roman arms sold for %d, bread bought for %d" % [q.gain, q.cost])


func _save() -> void:
	var s: Dictionary = g.state
	_quiet()
	Trade._arrive(s, g.ctx, "boutius")
	var m := Rome.party(s, "merchant_boutius")
	m.pos = s.company.pos.duplicate()
	m.goal = {"kind": "stay", "until": float(s.hours) + 30.0}
	s.company.materials = {"timber": 8, "straw": 8}
	while Clock.hour_of(s.hours) != 9: WorldSim.step(s, g.ctx, 1)
	check(Commands.make(s, g.ctx, "stakes").ok, "a palisade is begun")
	var was := var_to_str(SaveGame.normalize({"b": s.bands, "c": s.company, "m": s.market, "v": s.settlements}))
	await shot("tr_save_1before")
	await key(KEY_F5)
	s.company.materials = {}
	s.bands.clear()
	await key(KEY_F9)
	s = g.state
	check(was == var_to_str(SaveGame.normalize({"b": s.bands, "c": s.company, "m": s.market, "v": s.settlements})), "read back from disk, the merchant, the stores and the work are as they were")
	await shot("tr_save_2after")
