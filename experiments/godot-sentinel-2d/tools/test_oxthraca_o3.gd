extends SceneTree
## Walk the actual larger O3 city, from campaign-authored spawn to every discovery and exit.
const Walker := preload("res://tools/location_walker.gd")
const OLD := "res://data/scenarios/oxthraca-ruins.json"
const O3 := "res://data/scenarios/oxthraca-o3.json"
var passed := 0
var failed := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if ok: passed += 1
	else: failed += 1
	print(("[PASS] " if ok else "[FAIL] ") + label)

func _run() -> void:
	var original := ScenarioMapLoader.load_file(OLD)
	var data := ScenarioMapLoader.load_file(O3)
	var map := EaglesRoadMap.new()
	var result := ScenarioMapLoader.apply(map, data)
	check(result.ok and map.width_tiles == 192 and map.height_tiles == 120 and map.kind.size() == 23040, "O3 is a real 192×120 tile map, not a crop or scaled image")
	check(map.width_px == 3072 and map.height_px == 1920 and ResourceLoader.exists(map.ground_texture_path), "Full-size authored terrain texture is present")
	var n := 0
	for p in map.props:
		if p.kind in ["ruin_hut","ruin_footing","ruin_rafters","ruin_store","ruin_forge","ruin_tower","ruin_bath","ruin_hearth"]:
			n += 1
	check(n == 61, "All 61 authored structures exported")
	var walls := map.props.filter(func(p): return p.kind == "ruin_wall")
	var gates := map.props.filter(func(p): return p.kind == "ruin_gate")
	check(walls.size() > 300 and gates.size() == 8, "Five wall courses and eight gates are present")
	var blocked := 0
	for c in map.cost: 
		if c <= 0.0: blocked += 1
	check(blocked > 1000, "Terrain banks and walls have real collision")
	check(data.discoveries.size() == 13 and data.exits.size() == 3, "Thirteen discoveries and three exit ids")
	check(data.discoveries.slice(0,10).map(func(d): return [d.id,d.find]) == original.discoveries.map(func(d): return [d.id,d.find]), "Existing discovery IDs and find indices are unchanged")
	var small_map := EaglesRoadMap.new()
	check(small_map.width_tiles == 64 and small_map.height_tiles == 40 and small_map.kind.size() == 2560, "Default tactical maps remain 64×40")
	var invalid := data.duplicate(true)
	invalid.battle.type = "ambush"
	check(not ScenarioMapLoader.apply(small_map, invalid).ok and small_map.width_tiles == 64, "Larger grids cannot accidentally enter fixed-size combat")
	var ctx := SimContext.micro_valley()
	check(str(Locations.spec(ctx,"oxthraca").local_scene.scenario) == O3, "Campaign uses O3")
	var packed := load("res://scenes/oxthraca_exploration.tscn") as PackedScene
	var scene := packed.instantiate() as LocationScene2D
	scene.state_path = ""
	scene.exit_path = ""
	root.add_child(scene)
	scene.set_process(false)
	await process_frame
	check(scene.map.width_px == 3072 and scene.cam.world_size.x == 3072.0 and scene.avatar.position.y > 1700.0, "Standalone and campaign use correct bounds and the southern approach")
	# Real controller/axis collision; no placing or teleporting between discoveries.
	for key in ["abandoned-cart","abandoned-fields","gate-stone","forge","old-granary","cold-hearth","chief-house","steam-bath","cairn","rock-sanctuary","lookout","overgrown-orchard","hidden-cleft"]:
		var id: String = "oxthraca-ruins.discovery." + str(key)
		var point: Dictionary = scene.discoveries.filter(func(d): return d.id == id)[0]
		var walked := Walker.walk(scene, point.px, func(): return scene.nearest_discovery().get("id","") == id)
		var fresh := scene.try_interact() if walked else {}
		check(walked and fresh.get("id","") == id and fresh.get("new",false), "Walked to "+key+" and read it")
		if key == "lookout":
			check(scene.avatar.position.x > 2500.0 and scene.cam.position.x > 1800.0, "Camera follows Viriato beyond original map bounds")
	check(scene.visit.total_found() == 13, "All thirteen discoveries earned during one walking tour")
	for id in ["hidden-cleft","west-track","east-track"]:
		var e: Dictionary = scene.map.exits.filter(func(ex): return ex.id == id)[0]
		check(Walker.walk(scene, e.center, func(): return scene.exit_under_player().get("id","") == id), "Walked to "+id+" exit")
	var out := scene.try_interact()
	check(scene.ended and out.provider.discovered.size() == 13 and out.provider.exit == "east-track", "Real exit produces one canonical visit result for thirteen discoveries")
	scene.queue_free()
	await process_frame
	print("=== Oxthraca O3: %d passed, %d failed ===" % [passed, failed])
	quit(1 if failed else 0)
