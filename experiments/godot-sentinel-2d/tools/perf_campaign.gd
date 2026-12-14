extends SceneTree
## Cost of the campaign simulation on its own (no scene, no rendering): new campaign, one tick, a long path query,
## and a save round trip. Compare runs before and after a world change.
##   godot --headless --path . --script res://tools/perf_campaign.gd


func _initialize() -> void:
	var ctx := SimContext.load_from()
	var t0 := Time.get_ticks_usec()
	var s := WorldGen.new_campaign(147, ctx)
	print("WORLD %dx%d km, %d sites | new campaign %.1f ms" % [ctx.region.width, ctx.region.height, ctx.region.sites.size(),
		(Time.get_ticks_usec() - t0) / 1000.0])
	# The longest walk on the map: corner to corner, both sides.
	var a := Vector2(1.5, 1.5)
	var b := Vector2(ctx.region.width - 1.5, ctx.region.height - 1.5)
	for side in ["lus", "rom"]:
		t0 = Time.get_ticks_usec()
		var n := 0
		for i in 20:
			n = ctx.region.path(a, b, side).size()
		print("PATH %s corner→corner %d cells | %.2f ms per query" % [side, n, (Time.get_ticks_usec() - t0) / 20000.0])
	# Ten days of a marching company: one tick is the unit the clock pays per frame at the fastest speed.
	var ts: Array[float] = []
	var targets := ctx.region.sites.keys()
	targets.sort()
	var k := 0
	for t in 960:
		if s.company.path.is_empty():
			Commands.move_to(s, ctx, ctx.region.site_pos(targets[k % targets.size()]))
			k += 1
		if s.encounter.pending != null:
			Encounters.withdraw(s, ctx)
		t0 = Time.get_ticks_usec()
		WorldSim.step(s, ctx, 1)
		ts.append((Time.get_ticks_usec() - t0) / 1000.0)
	ts.sort()
	var avg := 0.0
	for v in ts:
		avg += v
	avg /= ts.size()
	print("TICK avg %.3f ms | p95 %.3f | worst %.3f | (%d ticks)" % [avg, ts[int(ts.size() * 0.95)], ts[-1], ts.size()])
	t0 = Time.get_ticks_usec()
	var text := SaveGame.serialize(s)
	var ok: bool = SaveGame.deserialize(text).ok
	print("SAVE %d KB | round trip %.1f ms | ok %s" % [text.length() / 1024, (Time.get_ticks_usec() - t0) / 1000.0, ok])
	quit()
