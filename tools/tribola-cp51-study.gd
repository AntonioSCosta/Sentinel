extends "res://scripts/combat/test_combat_cp51.gd"
## External headless probe for commit 8833410 only. Pass this file's absolute
## path to --script with the imported godot-tribola project as --path.
func _run() -> void:
	_valley = Valley.new()
	_terrain = Terrain.new(_valley)
	_terrain.build()
	_nav = NavGrid.new(_valley, _terrain, [])
	_troops = Troops.new()
	_sfx = Sfx.new()
	root.add_child(_terrain)
	root.add_child(_sfx)
	var cfg := ScenarioConfig.load_json(SKIRMISH_PATH)
	var m := _make_match()
	if not m.start_scenario(cfg, 1):
		quit(1)
		return
	var sq := m.lus[0]
	sq.order = "move"
	sq.running = true
	for a in sq.members:
		a.speed_now = 3.0
	var ticks := 0
	while not sq.winded and ticks < 1800:
		m._breath(sq, STEP)
		ticks += 1
	print("DRAIN ", ticks, " can_run=", sq.wants_run(true))
	sq.order = "hold"
	for a in sq.members:
		a.speed_now = 0.0
	ticks = 0
	while sq.winded and ticks < 900:
		m._breath(sq, STEP)
		ticks += 1
	print("REST ", ticks, " can_run=", sq.wants_run(true))
	m.free()
	print("CSV,seed,outcome,time,lus_dead,rom_dead,conserved,guarded,nan,events_hash")
	for s in range(1,33):
		var run := _simulate_skirmish(cfg, s, [STEP])
		var snap: Dictionary = run.snap
		print("CSV,%d,%s,%.4f,%d,%d,%s,%d,%s,%s" % [s, snap.outcome, snap.time,
			snap.lus_dead, snap.rom_dead, run.conserved, run.guarded, run.had_nan, snap.events_hash])
	quit(0)
