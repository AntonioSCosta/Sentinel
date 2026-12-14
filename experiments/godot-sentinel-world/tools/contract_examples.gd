extends SceneTree
## Writes contracts/samples/request.json and result.json from a real campaign (seed 147): the company meets the first
## patrol it can reach and the TEST ADAPTER resolves it. Run: godot --headless --path . -s tools/contract_examples.gd


func _init() -> void:
	var ctx := SimContext.load_from()
	var s := WorldGen.new_campaign(147, ctx)
	var p := Rome.party(s, "patrol_1")
	s.company.pos = p.pos.duplicate()   # shortcut: put the company on the patrol so contact happens on the next tick
	WorldSim.step(s, ctx, 1)
	var req: Dictionary = s.encounter.pending
	var res := TestTacticalAdapter.new(ctx.rules).resolve(req)
	assert(Encounters.apply(s, ctx, res).ok)
	for pair in [["request", req], ["result", res]]:
		var f := FileAccess.open("res://contracts/samples/%s.json" % pair[0], FileAccess.WRITE)
		f.store_string(JSON.stringify(pair[1], "  ", false) + "\n")
	print("wrote contracts/samples/request.json and result.json (", req.encounter_type, " → ", res.outcome, ")")
	quit()
