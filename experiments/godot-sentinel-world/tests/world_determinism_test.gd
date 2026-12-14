extends RefCounted
## Same seed and same orders: same world, tick for tick. Different seed: a different roster.

var ctx: SimContext


static func digest(state: Dictionary) -> String:
	return JSON.stringify(SaveGame.normalize(JSON.parse_string(SaveGame.serialize(state))), "", true, true).sha256_text()


func test_same_seed_same_world_after_ten_days() -> String:
	var a := WorldGen.new_campaign(1471, ctx)
	var b := WorldGen.new_campaign(1471, ctx)
	for s in [a, b]:
		Commands.move_to(s, ctx, Vector2(20.5, 12.5))
		_run(s, 24 * 4 * 10)
	if digest(a) != digest(b):
		return "worlds differ"
	return ""


func test_different_seed_changes_roster() -> String:
	var a := WorldGen.new_campaign(1, ctx)
	var b := WorldGen.new_campaign(2, ctx)
	var na: Array = a.company.warriors.map(func(w): return w.name + w.trait)
	var nb: Array = b.company.warriors.map(func(w): return w.name + w.trait)
	if na == nb:
		return "rosters identical"
	if a.company.warriors.size() != 13:
		return "expected Viriato + 12, got %d" % a.company.warriors.size()
	return ""


func test_world_moves_without_the_player() -> String:
	var s := WorldGen.new_campaign(7, ctx)
	var start := {}
	for p in s.romans:
		start[p.id] = p.pos.duplicate()
	var food: float = Settlements.by_id(s, "ribeira").food
	Commands.rest(s)
	var moved_ids := {}
	for hour in 24 * 3:   # patrol loops can bring a party back to its start, so watch the whole run
		_run(s, 4)
		for p in s.romans:
			if p.active and p.pos != start[p.id]:
				moved_ids[p.id] = true
	var moved := moved_ids.size()
	if moved < 3:
		return "only %d Roman parties moved" % moved
	if float(Settlements.by_id(s, "ribeira").food) == food:
		return "village produced nothing"
	return ""


## Runs ticks, declining any encounter so the clock keeps going.
func _run(s: Dictionary, ticks: int) -> void:
	var c := ctx
	while ticks > 0:
		ticks -= WorldSim.step(s, c, ticks)
		if s.encounter.pending != null:
			if not Encounters.withdraw(s, c).ok:
				Commands.fight(s, c, TestTacticalAdapter.new(c.rules))
		if s.over != null:
			return
