extends SceneTree
## R9-A: what the resistance costs as communities, warbands and armed parties grow. The valley has 3 communities; the large region
## 24, and copies of them stand in for more. Everybody is hungry, and one community in three has a warband on the move.
##   godot --headless --path . -s res://tools/perf_resistance.gd     (alone on the computer; no window)


func _initialize() -> void:
	print("communities  warbands  parties | tick ms (avg/p95)  without R9-A | Warbands.tick  Resistance.day  network (ms) | save+load ms  KB")
	_row(SimContext.micro_valley(), 1, 0)
	_row(SimContext.micro_valley(), 1, 30)     # thirty more bands of outlaws in one valley
	for k in [1, 2, 4]:
		_row(SimContext.load_from(), k, 0)
	quit()


func _row(ctx: SimContext, copies: int, more: int) -> void:
	ctx.rules["resistance"] = SimContext.micro_valley().rules.resistance
	var s := WorldGen.new_campaign(147, ctx)
	Resistance.init(s, ctx)
	for x in s.settlements.duplicate():
		for i in range(1, copies):
			var id := "%s_%d" % [x.id, i]
			ctx.region.sites[id] = ctx.region.sites[x.id]
			ctx.rules.settlement_identity[id] = Settlements.identity(ctx, x)
			s.settlements.append(x.duplicate(true).merged({"id": id}, true))
	if s.has("bands") and more > 0:
		for i in more:
			s.bands.append({"id": "bandit_%d" % (100 + i), "kind": "bandit", "home": [9.5, 9.5], "men": 8, "pos": [9.5 + i % 7, 9.5 + i % 5], "path": [], "dest": null, "active": true,
				"goal": {"kind": "home"}, "food": 9.0, "arms": [], "robbed": [], "truce": 0.0})
	for x in s.settlements:
		s.intel.sites[x.id] = "known"
		x.merge({"food": 40.0, "trust": 80.0, "fear": 5.0}, true)
		Settlements.refresh_posture(s, ctx, x)
	for i in range(0, s.settlements.size(), 3):
		var b := Warbands.raise(s, ctx, s.settlements[i].id)
		if not b.is_empty():
			b.merge({"food": 99.0, "task": "guard", "target": s.settlements[(i + 1) % s.settlements.size()].id, "until": 1e9}, true)
	var bare := s.duplicate(true)
	bare.erase("resist")
	bare.warbands = []
	var with := _ticks(s, ctx)
	var without := _ticks(bare, ctx)
	for x in s.settlements:
		x.merge({"food": 2.0, "hungry": true}, true)
	var band := _ms(func(): Warbands.tick(s, ctx, 0.25), 200)
	var day := _ms(func(): Resistance.day(s, ctx), 20)
	var net := _ms(func(): Resistance.network(s, ctx), 20)
	var text := ""
	var t0 := Time.get_ticks_usec()
	for i in 5:
		text = SaveGame.serialize(s)
		if not SaveGame.deserialize(text, ctx).ok:
			print("SAVE REFUSED")
	print("%11d  %8d  %7d | %.3f / %.3f          %.3f | %.4f        %.3f           %.2f | %.1f  %d" % [s.settlements.size(), s.warbands.size(), s.romans.size() + s.get("bands", []).size(),
		with[0], with[1], without[0], band, day, net, (Time.get_ticks_usec() - t0) / 5000.0, text.length() / 1024])


func _ticks(s: Dictionary, ctx: SimContext) -> Array:
	var ts: Array[float] = []
	var sum := 0.0
	for i in 480:
		if s.encounter.pending != null:
			Encounters.withdraw(s, ctx)
		var t0 := Time.get_ticks_usec()
		WorldSim.step(s, ctx, 1)
		ts.append((Time.get_ticks_usec() - t0) / 1000.0)
		sum += ts[-1]
	ts.sort()
	return [sum / ts.size(), ts[int(ts.size() * 0.95)]]


func _ms(f: Callable, n: int) -> float:
	var t0 := Time.get_ticks_usec()
	for i in n:
		f.call()
	return (Time.get_ticks_usec() - t0) / 1000.0 / n
