extends RefCounted
## Encounter contract v1: what a contact freezes, what a result must conserve, and that a result changes the world once.

var ctx: SimContext


func _freeze(seed: int, party_id: String) -> Dictionary:
	var s := WorldGen.new_campaign(seed, ctx)
	TestUtil.place_near(s, Rome.party(s, party_id))
	WorldSim.step(s, ctx, 1)
	return s


func test_contact_freezes_request_with_contract_fields() -> String:
	var s := _freeze(11, "patrol_1")
	var req: Variant = s.encounter.pending
	if req == null:
		return "no request"
	for k in ["contract", "contract_version", "campaign_id", "encounter_id", "snapshot_revision", "seed", "encounter_type",
			"initiative", "world_time", "weather", "site", "sides", "objectives", "conditions"]:
		if not req.has(k):
			return "missing " + k
	if req.contract != "sentinel.encounter.request" or int(req.contract_version) != 1:
		return "contract id"
	if req.sides[0].warriors.size() != Company.fit_count(s, ctx):
		return "warriors in request"
	var men := 0
	for g in req.sides[1].groups:
		men += int(g.men)
	if men != int(Rome.party(s, "patrol_1").men):
		return "roman groups do not add up"
	if req.site.patch.rows.size() != 7 or int(req.seed) <= 0:
		return "site or seed"
	if req.sides[0].warriors[0].equipment.weapon == null:
		return "equipment missing"
	return ""


func test_time_stops_while_encounter_pending() -> String:
	var s := _freeze(11, "patrol_1")
	var h: float = s.hours
	if WorldSim.step(s, ctx, 10) != 0 or float(s.hours) != h:
		return "world advanced with a pending encounter"
	return ""


func test_result_is_applied_once() -> String:
	var s := _freeze(12, "patrol_1")
	var adapter := TestTacticalAdapter.new(ctx.rules)
	var out := Commands.fight(s, ctx, adapter)
	if not out.ok:
		return "first apply failed: " + out.why
	var food: float = s.company.food
	var n: int = s.company.warriors.size()
	var items: int = s.company.items.size()
	var again := Encounters.apply(s, ctx, out.result)
	if again.ok or again.why != "already_applied":
		return "second apply was not rejected: " + str(again)
	if float(s.company.food) != food or s.company.warriors.size() != n or s.company.items.size() != items:
		return "second apply changed the company"
	return ""


func test_rejects_results_that_break_conservation_or_identity() -> String:
	var s := _freeze(13, "patrol_2")
	var good := TestTacticalAdapter.new(ctx.rules).resolve(s.encounter.pending)
	var bad := good.duplicate(true)
	bad.roman_groups[0].dead = int(bad.roman_groups[0].dead) + 1
	if not Encounters.validate(s, bad).begins_with("conservation"):
		return "conservation not checked"
	bad = good.duplicate(true)
	bad.warriors.pop_back()
	if Encounters.validate(s, bad) != "warrior_count":
		return "missing warrior not caught"
	bad = good.duplicate(true)
	bad.snapshot_revision = int(bad.snapshot_revision) + 1
	if Encounters.validate(s, bad) != "stale_revision":
		return "stale revision not caught"
	bad = good.duplicate(true)
	bad.encounter_id = "enc-9999"
	if Encounters.validate(s, bad) != "wrong_encounter":
		return "wrong encounter not caught"
	return ""


func test_adapter_is_labelled_and_deterministic() -> String:
	var s := _freeze(14, "patrol_3")
	var a := TestTacticalAdapter.new(ctx.rules)
	var r1 := a.resolve(s.encounter.pending)
	var r2 := a.resolve(s.encounter.pending)
	if not r1.provider.is_test_adapter:
		return "not labelled as test adapter"
	if JSON.stringify(r1) != JSON.stringify(r2):
		return "not deterministic"
	return ""


func test_withdraw_closes_with_receipt_and_blocks_late_result() -> String:
	var s := _freeze(15, "patrol_1")
	var req: Dictionary = s.encounter.pending
	var late := TestTacticalAdapter.new(ctx.rules).resolve(req)
	var w := Encounters.withdraw(s, ctx)
	if not w.ok:
		if w.why == "cannot_withdraw":
			return ""
		return "withdraw failed: " + w.why
	if not s.encounter.receipts.has(req.encounter_id) or s.encounter.pending != null:
		return "no receipt"
	if Encounters.apply(s, ctx, late).why != "already_applied":
		return "late result accepted"
	return ""


func test_captured_convoy_feeds_company_and_starves_fort() -> String:
	var s := WorldGen.new_campaign(16, ctx)
	var convoy := Rome.party(s, "convoy_1")
	WorldSim.step(s, ctx, 8)
	TestUtil.place_near(s, convoy, 0.0)
	WorldSim.step(s, ctx, 1)
	if s.encounter.pending == null or s.encounter.pending.encounter_type != "assalto-coluna":
		return "no convoy encounter"
	var food: float = s.company.food
	var cargo: Dictionary = s.encounter.pending.sides[1].cargo
	var out := Commands.fight(s, ctx, TestUtil.ScriptedWin.new())
	if not out.ok:
		return out.why
	if float(s.company.food) != food + float(cargo.food):
		return "cargo food not delivered"
	if convoy.active or convoy.goal.kind != "rebuild":
		return "convoy should be destroyed and rebuilding"
	return ""


func test_fast_party_cannot_pass_through_the_company_between_ticks() -> String:
	# Two straight-line moves that cross between samples: both ends are 1 km apart, the paths meet in the middle.
	var d := Encounters.closest_approach(Vector2(0, 0), Vector2(0, 0), Vector2(-0.5, 0.1), Vector2(0.5, 0.1))
	if absf(d - 0.1) > 0.0001:
		return "closest approach %.3f, expected 0.1" % d
	return ""
