extends SceneTree
## V0.5C: pre-battle orders, signal-gated ambush plans and reserves.
var failed := 0

func check(ok: bool, label: String) -> void:
	print(("[PASS] " if ok else "[FAIL] ") + label)
	if not ok: failed += 1

func _initialize() -> void:
	var map := EaglesRoadMap.new()
	var sim := HybridSim.new(map, Nav2D.new(map))
	sim.start_skirmish(HybridSim.ControlMode.MODE_B_HYBRID, 147)
	var sq: HybridSim.Squad = sim.lus_squads[0]
	var start := sq.centroid()
	var dest := start + Vector2(160, 0)

	# 1. Orders before the battle: the simulation does not advance.
	var t0 := sim.tick_count
	sim.cmd_move_or_defend([sq], dest, NAN, false)
	check(sim.tick_count == t0 and sq.order == "move", "pre-battle order issued, tick_count unchanged")

	# 2. Ambush plan holds until the signal.
	sim.ambush_mode = true
	sim.issue_move([sq], dest, NAN, false)
	check(sq.wait_signal and sq.order == "defend" and sim.waiting_count() == 1, "ambush plan stored, squad waits")
	for i in 120: sim.step()
	check(sq.centroid().distance_to(start) < 40.0, "waiting squad does not advance")
	check(sim.give_signal() == 1 and not sq.wait_signal and sq.order == "move", "signal executes the plan")
	for i in 240: sim.step()
	check(sq.centroid().distance_to(start) > 80.0, "squad moves after signal")
	check(sim.give_signal() == 0, "signal with nothing waiting is a no-op")

	# 3. Reserve holds, a new order clears it.
	sim.ambush_mode = false
	sim.set_reserve([sq])
	var hold := sq.centroid()
	check(sq.reserve and sq.order == "defend", "reserve defends in place")
	for i in 120: sim.step()
	check(sq.centroid().distance_to(hold) < 40.0, "reserve holds position")
	sim.cmd_move_or_defend([sq], hold + Vector2(80, 0), NAN, false)
	sim.cmd_move_or_defend([sq], dest, NAN, false)
	check(not sq.reserve, "new order clears reserve")

	# Manual order cancels a pending ambush; signal skips dead squads.
	sim.ambush_mode = true
	sim.issue_move([sq], dest, NAN, false)
	sim.cmd_move_or_defend([sq], hold, NAN, false)
	check(not sq.wait_signal and sim.give_signal() == 0, "manual order cancels pending ambush")
	sim.ambush_mode = false

	# 4. Normal mode is unchanged.
	sim.issue_move([sq], hold, NAN, false)
	check(not sq.wait_signal and sq.order == "move", "issue_move outside ambush mode is a plain order")
	sim.ambush_mode = true
	sim.issue_move([sq], dest, NAN, false)
	for m in sq.members: m.alive = false
	check(sim.give_signal() == 0 and sim.waiting_count() == 0 and sq.wait_signal, "signal ignores defeated squads")
	print("tactical depth: %s" % ("OK" if failed == 0 else "%d FAILED" % failed))
	quit(failed)
