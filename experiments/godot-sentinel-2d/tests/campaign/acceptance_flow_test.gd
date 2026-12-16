extends RefCounted
## The owner's acceptance list, played through the same commands the UI sends:
## new campaign, free travel, visit, recruit, provisions, a patrol, a convoy, an encounter through the contract,
## its consequences, save and load.

var ctx: SimContext
var encounters := []


func _fight(s: Dictionary) -> void:
	var req: Dictionary = s.encounter.pending
	var out := Commands.fight(s, ctx, TestTacticalAdapter.new(ctx.rules))
	encounters.append({"id": req.encounter_id, "type": req.encounter_type, "ok": out.ok, "outcome": out.result.outcome})


func _at(s: Dictionary, id: String) -> bool:
	return Vision.company_pos(s).distance_to(ctx.region.site_pos(id)) <= 1.0


func test_acceptance_flow_from_new_campaign_to_reload() -> String:
	# 1. New campaign.
	var s := WorldGen.new_campaign(147, ctx)
	var villages := ctx.region.sites.values().filter(func(x): return x.kind in ["village", "castro"]).size()
	if s.company.warriors.size() != 13 or s.settlements.size() != villages or s.forts.size() != WorldGen.forts(ctx).size():
		return "1: world not populated"
	# 2-3. Travel freely to Vau and visit it.
	if not Commands.move_to(s, ctx, ctx.region.site_pos("vau")).ok:
		return "2: cannot move"
	TestUtil.run(s, ctx, 4 * 24 * 2, _fight, func(st): return _at(st, "vau"))
	if not _at(s, "vau"):
		return "2: never reached Vau"
	if not s.chronicle.any(func(e): return e.code == "visit" and e.args.id == "vau"):
		return "3: no visit recorded"
	# 4. Recruit under Vau's posture.
	var before: int = s.company.warriors.size()
	var rec := Commands.recruit(s, ctx, "vau", 2)
	if not rec.ok or s.company.warriors.size() <= before:
		return "4: recruit failed: " + str(rec.why)
	# 5. Provisions: buy, sell, and daily consumption.
	var silver: int = s.company.silver
	var buy := Commands.buy_food(s, ctx, "vau", 4)
	if not buy.ok or int(s.company.silver) >= silver:
		return "5: buy failed: " + str(buy.why)
	if not Commands.sell_food(s, ctx, "vau", 1).ok:
		return "5: sell failed"
	var food: float = s.company.food
	Commands.rest(s)
	TestUtil.run(s, ctx, 4 * 24, _fight)
	if float(s.company.food) >= food:
		return "5: no food eaten in a day"
	# 6. A patrol: walk to the road patrol_2 beats between Fort Alta and the summer camp and wait for it.
	var beat: Array = ctx.region.routes["ford_watch"]
	var road := Vector2(beat[2][0] + 0.5, beat[2][1] + 0.5)
	Commands.move_to(s, ctx, road)
	TestUtil.run(s, ctx, 4 * 24 * 40, _fight, func(st): return st.intel.known.has("patrol_2"))
	if not s.intel.known.has("patrol_2"):
		return "6: patrol_2 never seen"
	# 7. A convoy: rest until Fort Alta calls one (around day 50), then wait on its road, as a scout would.
	s.company.food = 4000.0   # fixture: the wait is long; hunger is not what this step tests
	Commands.rest(s)
	TestUtil.run(s, ctx, 4 * 24 * 75, _fight, func(st): return Rome.party(st, "convoy_2").goal.kind == "travel")
	TestUtil.place_near(s, Rome.party(s, "convoy_2"), 0.5)
	Commands.rest(s)
	# V2: an empty convoy going back to the depot is not worth a fight, so wait for a loaded one.
	var is_loaded := func(st, k): return k.begins_with("convoy") and Vision._loaded(Rome.party(st, k))
	TestUtil.run(s, ctx, 4 * 24 * 3, _fight, func(st): return st.intel.known.keys().any(func(k): return is_loaded.call(st, k)))
	var convoy_id := ""
	for k in s.intel.known:
		if is_loaded.call(s, k):
			convoy_id = k
	if convoy_id == "":
		return "7: no convoy discovered"
	# 8-9. Intercept it (or whatever the road brings first) through the contract; consequences are applied.
	var n_before := encounters.size()
	if Rome.party(s, convoy_id).active:
		Commands.follow(s, ctx, convoy_id)
		TestUtil.run(s, ctx, 4 * 24 * 2, _fight, func(st): return encounters.size() > n_before)
	if encounters.is_empty():
		return "8: no encounter was triggered"
	var last: Dictionary = encounters[-1]
	if not last.ok or not s.encounter.receipts.has(last.id):
		return "9: consequences not applied"
	# 10. Save and load: same world, nothing duplicated.
	var text := SaveGame.serialize(s)
	var loaded := SaveGame.deserialize(text)
	if not loaded.ok or TestUtil.digest(loaded.state) != TestUtil.digest(s):
		return "10: reload differs"
	print("     acceptance: %d encounters %s, day %d, %d warriors, food %.1f, silver %d" % [encounters.size(),
		str(encounters.map(func(e): return e.type + ":" + e.outcome)), Clock.day_of(s.hours), s.company.warriors.size(),
		float(s.company.food), int(s.company.silver)])
	return ""
