extends SceneTree
## V0.9d Roman logistics: conservation, daily eating, transfers, interception, sabotage, no duplication, accumulated
## consequences, recovery, persistence, determinism and what the company may know.
##   godot --headless --path . --script res://tools/test_roman_logistics.gd

const Lab := preload("res://tools/roman_logistics_lab.gd")

var checks := 0
var failed := 0

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
	print("[%s] %s" % ["PASS" if ok else "FAIL", what])

func world(seed := 7) -> Dictionary:
	return Lab.new_world(seed)

## Puts the praetor in the field at `at`, hunting, with `food` in his stores.
func field(state: Dictionary, ctx: SimContext, food: float, at := Vector2(120.5, 180.5)) -> Dictionary:
	var pr := Rome.party(state, ctx.rules.praetor.id)
	pr.active = true
	pr.pos = [at.x, at.y]
	Rome.supply(ctx, pr).food = food
	Rome.set_goal(pr, {"kind": "hunt", "until_day": 99})
	state.rome.praetor_until = 99
	state.rome.attention = 90.0
	return pr

func ticks(state: Dictionary, ctx: SimContext, n: int) -> void:
	for i in n:
		state.rome.attention = maxf(float(state.rome.attention), 90.0)
		WorldSim.step(state, ctx, 1)
		if state.encounter.pending != null:
			Lab._close_contact(state, ctx)

func _initialize() -> void:
	var ctx: SimContext
	var state: Dictionary
	var pr: Dictionary

	# 1. Conservation: food only enters from the province and the villages, and leaves eaten, burnt or captured.
	for plan in [{}, {"raid_every": 2, "intercept": true}, {"intercept_all": true}]:
		var w := world()
		var before: float = Lab.roman_food(w.state)
		var m: Dictionary = Lab.run(w.state, w.ctx, 30, plan)
		var flow: float = m.province + m.taken - m.eaten - m.lost
		check(absf(Lab.roman_food(w.state) - before - flow) < 0.01, "Food conserved over 30 days %s (Δ %.2f = in %.1f + taken %.1f - eaten %.1f - lost %.1f)" % [JSON.stringify(plan), Lab.roman_food(w.state) - before, m.province, m.taken, m.eaten, m.lost])

	# 2. Daily eating depends on the men and what they do; camping or waiting never refills anything.
	var w2 := world()
	ctx = w2.ctx
	state = w2.state
	pr = field(state, ctx, 20.0)
	var eat := Rome.party_eat(ctx, pr)
	check(is_equal_approx(eat, float(pr.men) / 10.0 * 1.25), "A hunting column of %d eats %.2f a day" % [int(pr.men), eat])
	Rome._logistics_day(state, ctx)
	check(is_equal_approx(float(pr.supply.food), 20.0 - eat), "One day in the field: 20 -> %.2f" % float(pr.supply.food))
	pr.men = 12
	check(is_equal_approx(Rome.party_eat(ctx, pr), eat / 2.0), "Half the men, half the food")
	pr.men = 24
	Rome.set_goal(pr, {"kind": "camp", "until": float(state.hours) + 8.0, "resume": {"kind": "hunt", "until_day": 99}})
	var f0 := float(pr.supply.food)
	Rome._logistics_day(state, ctx)
	check(float(pr.supply.food) < f0, "Camping eats too (%.2f -> %.2f), it never regenerates stores" % [f0, float(pr.supply.food)])

	# 3. A sortie loads from the home fort: what the column gains, the fort loses.
	var w3 := world()
	ctx = w3.ctx
	state = w3.state
	pr = Rome.party(state, ctx.rules.praetor.id)
	var fort := Rome.fort(state, pr.home)
	var fort_before := float(fort.food)
	state.rome.attention = 90.0
	Rome._praetor(state, ctx)
	check(pr.active and float(pr.supply.food) > 0.0 and is_equal_approx(fort_before - float(fort.food), float(pr.supply.food)), "Sortie draws %.1f from %s (fort %.1f -> %.1f)" % [float(pr.supply.food), fort.id, fort_before, float(fort.food)])
	check(float(fort.food) >= float(ctx.rules.logistics.fort_keep_days) * Rome.fort_eat(ctx, fort) - 0.01, "The fort keeps its own %d days" % int(ctx.rules.logistics.fort_keep_days))
	var w3b := world()
	var empty := Rome.fort(w3b.state, pr.home)
	empty.food = 1.0
	w3b.state.rome.attention = 90.0
	Rome._praetor(w3b.state, w3b.ctx)
	check(not Rome.party(w3b.state, w3b.ctx.rules.praetor.id).active, "An empty fort cannot send the column out")

	# 4. Low stores: Rome orders a supply convoy and waits; the cargo comes out of the depot and reaches the column.
	var w4 := world()
	ctx = w4.ctx
	state = w4.state
	pr = field(state, ctx, 7.5, Vector2(150.5, 230.5))   # 2.5 days: under low_days, over critical_days
	var cv := Rome.party(state, "convoy_1")
	_idle(state, ctx, cv)
	var depot_before := Rome.depot_food(state, ctx)
	Rome.logistics(state, ctx, pr)
	check(pr.supply.convoy == "convoy_1" and pr.goal.kind == "await" and str(cv.get("for", "")) == pr.id, "Low stores: the column waits for convoy_1 (%s)" % pr.goal.kind)
	check(is_equal_approx(float(cv.cargo.food), ceilf(float(pr.supply.carry) - 7.5)) and is_equal_approx(depot_before - Rome.depot_food(state, ctx), float(cv.cargo.food)), "The convoy carries what the column lacks (%.0f), taken from the depot" % float(cv.cargo.food))
	var load := float(cv.cargo.food)
	var food_at_order := float(pr.supply.food)
	var delivered_before := Lab.ledger(state, "delivered")
	_until(state, ctx, func(): return cv.goal.kind != "prepare" and cv.goal.kind != "travel", 24 * 4 * 6)
	var got := Lab.ledger(state, "delivered") - delivered_before
	check(got > 0.0 and float(cv.cargo.food) == 0.0, "The convoy hands over %.1f of %.1f and goes back empty" % [got, load])
	check(float(pr.supply.food) > food_at_order and pr.supply.convoy == "", "The column is fed (%.1f)" % float(pr.supply.food))
	ticks(state, ctx, 96)
	check(pr.goal.kind in ["hunt", "camp", "pursue", "investigate"] and pr.supply.state == "supplied", "Fed again, it resumes the hunt (%s)" % pr.goal.kind)

	# 5. Interception: the column never gets a lost convoy; Rome learns it and guards that road.
	var w5 := world()
	ctx = w5.ctx
	state = w5.state
	pr = field(state, ctx, 7.5, Vector2(150.5, 230.5))
	cv = Rome.party(state, "convoy_1")
	_idle(state, ctx, cv)
	Rome.logistics(state, ctx, pr)
	_until(state, ctx, func(): return cv.goal.kind == "travel", 24 * 4 * 2)
	var lost_food := float(cv.cargo.food)
	var col_food := float(pr.supply.food)
	Rome.convoy_lost(state, ctx, cv)
	cv.cargo = {"food": 0, "silver": 0, "items": []}
	Rome.set_goal(cv, {"kind": "back"})
	ticks(state, ctx, 4)
	check(Lab.ledger(state, "delivered") == 0.0 and float(pr.supply.food) <= col_food, "The column receives nothing from the captured convoy (%.1f lost)" % lost_food)
	check(int(state.rome.route_guard_until) > Clock.day_of(state.hours) and float(state.intel.praetor_losses) >= lost_food, "Rome guards the road; the company counts the loss")
	var cv2 := Rome.party(state, "convoy_2")
	_idle(state, ctx, cv2)
	var men_before := int(ctx.rules.convoys[1].men) + int(ctx.rules.convoy.escort_bonus.get(Rome.band(ctx, float(state.rome.attention)), 0))
	Rome.load_convoy(state, ctx, cv2)
	check(int(cv2.men) == men_before + int(ctx.rules.logistics.route_guard_bonus), "Next convoy marches with %d more men" % int(ctx.rules.logistics.route_guard_bonus))
	Rome._logistics_day(state, ctx)
	check(pr.goal.kind in ["raid", "return"] or (pr.goal.kind == "camp" and pr.goal.resume.kind in ["raid", "return"]), "Its convoy lost, the column forages or turns back (%s)" % JSON.stringify(pr.goal))

	# 6. Sabotage: never more than the stores hold, so the same rations cannot burn twice.
	var w6 := world()
	ctx = w6.ctx
	state = w6.state
	pr = field(state, ctx, 30.0)
	var stores := Rome.camp_stores(ctx, pr)
	check(stores == 15, "Camp stores: half of 30 rations (%d)" % stores)
	check(is_equal_approx(Rome.supplies_burnt(state, ctx, pr, 15.0), 15.0) and Rome.camp_stores(ctx, pr) == 7, "Burnt 15; the next night's stores hold only what is left (%d)" % Rome.camp_stores(ctx, pr))
	check(is_equal_approx(Rome.supplies_burnt(state, ctx, pr, 999.0), 15.0) and float(pr.supply.food) == 0.0, "A claim larger than the stores burns only what exists")

	# 7. Accumulated consequences: one raid hurts, several change the plan; the order of events is Rome's own.
	var w7 := world()
	ctx = w7.ctx
	state = w7.state
	pr = field(state, ctx, 30.0)
	Rome.supplies_burnt(state, ctx, pr, float(Rome.camp_stores(ctx, pr)))
	check(pr.goal.kind == "hunt" and pr.supply.state == "supplied", "After one raid the column hunts on (%.1f left)" % float(pr.supply.food))
	for k in 2:
		Rome.supplies_burnt(state, ctx, pr, float(Rome.camp_stores(ctx, pr)))
	check(pr.goal.kind in ["await", "raid", "return"], "After three raids it must seek supplies (%s, %.1f left)" % [pr.goal.kind, float(pr.supply.food)])

	# 8. Foraging: with no convoy free, the column takes food from a village, which really loses it.
	var w8 := world()
	ctx = w8.ctx
	state = w8.state
	pr = field(state, ctx, 7.5, Vector2(90.5, 214.5))   # by Barca (castros are never foraged)
	for o in state.romans:
		if o.kind == "convoy":
			o.active = false
			Rome.set_goal(o, {"kind": "rebuild", "until_day": 99})
	Rome.logistics(state, ctx, pr)
	check(pr.goal.kind == "raid" and pr.goal.raid == "requisition" and pr.supply.state == "foraging", "No convoy free: the column forages %s" % str(pr.goal.get("village", "")))
	var village := Settlements.by_id(state, str(pr.goal.get("village", "")))
	var v_food := float(village.food)
	var c_food := float(pr.supply.food)
	var taken_before := Lab.ledger(state, "taken")
	_until(state, ctx, func(): return pr.goal.kind != "raid" and not (pr.goal.kind == "camp" and pr.goal.resume.kind == "raid"), 24 * 4 * 3)
	var taken := Lab.ledger(state, "taken") - taken_before
	check(taken > 0.0 and float(village.food) < v_food and float(pr.supply.food) > c_food - 3.0 * Rome.party_eat(ctx, pr), "%s loses food (%.1f -> %.1f); the column takes %.1f" % [village.id, v_food, float(village.food), taken])
	check(village.motives.any(func(mv): return mv.code == "requisitioned"), "The village remembers it (fear)")

	# 9. Recovery: attacks stop, the column goes home, reloads, and the praetor takes the field again.
	var w9 := world()
	var m9: Dictionary = Lab.run(w9.state, w9.ctx, 45, {"raid_every": 2, "intercept": true, "attack_until": 15})
	check(m9.breakoffs >= 1.0 and m9.recovery_days >= 0, "Coordinated attacks break the sortie off; Rome recovers %d days after they stop" % int(m9.recovery_days))

	# 10. Persistence: a column waiting for its convoy saves and loads mid-wait and runs on identically.
	var w10 := world()
	ctx = w10.ctx
	state = w10.state
	pr = field(state, ctx, 7.5, Vector2(150.5, 230.5))
	_idle(state, ctx, Rome.party(state, "convoy_1"))
	Rome.logistics(state, ctx, pr)
	ticks(state, ctx, 40)
	var re := SaveGame.deserialize(SaveGame.serialize(state), ctx)
	var rs: Dictionary = Rome.party(re.state, "praetor").supply
	check(re.ok and is_equal_approx(float(rs.food), float(pr.supply.food)) and rs.convoy == pr.supply.convoy and rs.state == pr.supply.state \
		and is_equal_approx(float(re.state.rome.depot_food), float(state.rome.depot_food)), "Stores, convoy order and depot survive save and load (%s / %s)" % [JSON.stringify(rs), JSON.stringify(pr.supply)])
	ticks(state, ctx, 300)
	ticks(re.state, ctx, 300)
	check(_digest(state) == _digest(re.state), "Loaded and unloaded worlds run on identically")

	# 11. Determinism: same seed and same attacks, same world.
	var da := world(31)
	var db := world(31)
	Lab.run(da.state, da.ctx, 20, {"raid_every": 3, "intercept": true})
	Lab.run(db.state, db.ctx, 20, {"raid_every": 3, "intercept": true})
	check(_digest(da.state) == _digest(db.state), "Same seed, same logistic war, same world")

	# 12. What the company knows: qualitative, confirmed only when seen, never the stores.
	var w12 := world()
	ctx = w12.ctx
	state = w12.state
	pr = field(state, ctx, 30.0, Vector2(93.5, 58.5))   # next to the company
	Vision.update_intel(state, ctx)
	var known: Dictionary = state.intel.known.get(pr.id, {})
	check(known.supply == {"id": "well_supplied", "sure": false}, "A fresh column reads 'well supplied (estimate)'")
	check(not JSON.stringify(known).contains("food") and not JSON.stringify(known).contains("carry"), "The intel record holds no stores, carry or food figure")
	Rome.supplies_burnt(state, ctx, pr, 15.0)
	Vision.update_intel(state, ctx)
	check(state.intel.known[pr.id].supply == {"id": "reduced", "sure": false}, "After a raid the company estimates 'supplies seem low'")
	var w12b := world()
	var hidden := field(w12b.state, w12b.ctx, 4.0, Vector2(93.5, 58.5))
	Vision.update_intel(w12b.state, w12b.ctx)
	check(w12b.state.intel.known[hidden.id].supply.id == "well_supplied", "Losses the company did not cause stay hidden: still 'well supplied'")
	Rome.set_goal(hidden, {"kind": "raid", "village": "vau", "raid": "requisition", "ends": null})
	Vision.update_intel(w12b.state, w12b.ctx)
	check(w12b.state.intel.known[hidden.id].supply == {"id": "foraging", "sure": true}, "Seen foraging: confirmed")

	# 13. A save from before V0.9d (no stores, no depot, no ledger) loads and runs.
	var w13 := world()
	ctx = w13.ctx
	state = w13.state
	ticks(state, ctx, 24 * 4 * 2)
	state.rome.erase("depot_food")
	state.rome.erase("ledger")
	for p in state.romans:
		p.erase("supply")
	var old := SaveGame.deserialize(SaveGame.serialize(state), ctx)
	check(old.ok, "Pre-V0.9d save loads")
	ticks(old.state, ctx, 24 * 4 * 5)
	check(Rome.depot_food(old.state, ctx) > 0.0 and old.state.over == null, "...and the world runs on with a depot and stores")

	print("=== Roman logistics: %d checks, %d failed ===" % [checks, failed])
	quit(failed)

func _idle(state: Dictionary, ctx: SimContext, cv: Dictionary) -> void:
	cv.active = true
	cv.cargo = {"food": 0, "silver": 0, "items": []}
	cv.pos = [ctx.region.site_pos("depot").x, ctx.region.site_pos("depot").y]
	Rome.set_goal(cv, {"kind": "idle"})

func _until(state: Dictionary, ctx: SimContext, done: Callable, limit: int) -> void:
	for i in limit:
		if done.call():
			return
		ticks(state, ctx, 1)

func _digest(state: Dictionary) -> String:
	return JSON.stringify(SaveGame.normalize(JSON.parse_string(SaveGame.serialize(state))), "", true, true).sha256_text()
