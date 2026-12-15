extends SceneTree
## Prints the scene entry document for an exploration export, so integrators can inspect the handoff.
##   godot --headless --path . --script res://tools/dump_location_scene_contract.gd > request.json

func _initialize() -> void:
	var data := ScenarioMapLoader.load_file("res://data/scenarios/oxthraca-ruins.json")
	var doc := LocationSceneContract.entry(data, "visit-0301", "campaign-147")
	print(JSON.stringify(doc, "  "))
	quit()
