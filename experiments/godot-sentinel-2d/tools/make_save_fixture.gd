extends SceneTree
## Writes a save fixture from the current build: seed 147 played for N days with the company walking between known
## sites. Used to freeze a save of each world version for migration tests.
##   godot --headless --path . --script res://tools/make_save_fixture.gd -- --out=res://tests/campaign/fixtures/x.json --days=6


func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	var ctx := SimContext.load_from()
	var s := WorldGen.new_campaign(147, ctx)
	var provider := TestTacticalAdapter.new(ctx.rules)
	var stops := ["ribeira", "souto", "penedo", "vau"]
	var k := 0
	var end := float(s.hours) + int(args.get("days", "6")) * 24.0
	while float(s.hours) < end and s.over == null:
		if s.encounter.pending != null:
			Commands.fight(s, ctx, provider)
		if s.company.path.is_empty():
			Commands.move_to(s, ctx, ctx.region.site_pos(stops[k % stops.size()]))
			k += 1
		WorldSim.step(s, ctx, 4)
	var f := FileAccess.open(args.get("out", "user://fixture.json"), FileAccess.WRITE)
	f.store_string(SaveGame.serialize(s))
	f.close()
	print("fixture day %d, %d warriors, explored %d" % [Clock.day_of(s.hours), s.company.warriors.size(), s.intel.explored.count("1")])
	quit()
