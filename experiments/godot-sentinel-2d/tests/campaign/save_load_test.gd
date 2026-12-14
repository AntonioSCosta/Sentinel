extends RefCounted
## Versioned save/load: the loaded world is the same world, continues identically, and never re-applies a result.

var ctx: SimContext


func _decline(s: Dictionary) -> void:
	if not Encounters.withdraw(s, ctx).ok:
		Commands.fight(s, ctx, TestTacticalAdapter.new(ctx.rules))


func test_roundtrip_keeps_every_field() -> String:
	var s := WorldGen.new_campaign(21, ctx)
	Commands.move_to(s, ctx, Vector2(12.5, 8.5))
	TestUtil.run(s, ctx, 4 * 24 * 3, _decline)
	var loaded := TestUtil.reloaded(s)
	if TestUtil.digest(loaded) != TestUtil.digest(s):
		return "digest differs after reload"
	return ""


func test_loaded_world_continues_identically() -> String:
	var a := WorldGen.new_campaign(22, ctx)
	Commands.move_to(a, ctx, Vector2(30.5, 15.5))
	TestUtil.run(a, ctx, 4 * 24 * 2, _decline)
	var b := TestUtil.reloaded(a)
	TestUtil.run(a, ctx, 4 * 24 * 3, _decline)
	TestUtil.run(b, ctx, 4 * 24 * 3, _decline)
	if TestUtil.digest(a) != TestUtil.digest(b):
		return "loaded campaign diverged"
	return ""


func test_pending_encounter_survives_reload_and_applies_once() -> String:
	var a := WorldGen.new_campaign(23, ctx)
	TestUtil.place_near(a, Rome.party(a, "patrol_1"))
	WorldSim.step(a, ctx, 1)
	if a.encounter.pending == null:
		return "no encounter"
	var b := TestUtil.reloaded(a)
	if b.encounter.pending == null or b.encounter.pending.encounter_id != a.encounter.pending.encounter_id:
		return "pending lost on reload"
	var result := TestTacticalAdapter.new(ctx.rules).resolve(b.encounter.pending)
	if not Encounters.apply(b, ctx, result).ok:
		return "apply after reload failed"
	var food: float = b.company.food
	var c := TestUtil.reloaded(b)
	if Encounters.apply(c, ctx, result).ok:
		return "result applied twice across a reload"
	if float(c.company.food) != food or c.company.warriors.size() != b.company.warriors.size():
		return "resources duplicated"
	return ""


func test_corrupt_saves_are_rejected() -> String:
	var s := WorldGen.new_campaign(24, ctx)
	var data: Dictionary = JSON.parse_string(SaveGame.serialize(s))
	data.state.company.warriors.append(data.state.company.warriors[0].duplicate(true))
	if SaveGame.deserialize(JSON.stringify(data)).ok:
		return "duplicate warrior accepted"
	data = JSON.parse_string(SaveGame.serialize(s))
	data.version = SaveGame.VERSION + 1
	if SaveGame.deserialize(JSON.stringify(data)).why != "version":
		return "future version accepted"
	if SaveGame.deserialize("{not json").ok:
		return "garbage accepted"
	return ""
