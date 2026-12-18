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
	check(walls.size() >= 145 and gates.size() == 1, "One continuous irregular perimeter and one fortified gate")
	check(map.props.filter(func(p): return p.kind == "ruin_field_wall").is_empty(), "No scattered agricultural wall fragments")
	check(map.props.filter(func(p): return p.kind == "ruin_outcrop").size() >= 8, "Natural escarpment outcrops replace isolated defensive wall fragments")
	var gate: Dictionary = gates[0]
	var gate_dir := Vector2.from_angle(float(gate.rot))
	for side in [-1, 1]:
		var expected: Vector2 = gate.pos + gate_dir * (side * float(gate.length) * .5)
		var nearest := 9999.0
		for p: Dictionary in walls:
			var v := Vector2.from_angle(float(p.rot)) * float(p.length) * .5
			nearest = minf(nearest, minf(expected.distance_to(p.pos-v),expected.distance_to(p.pos+v)))
		check(nearest < 2.0, "Gate pier meets its adjoining wall endpoint")
	check(map.passable(gate.pos), "The fortified gateway remains passable through the central opening")
	check(map.elevation_at(Vector2(65*16,50*16)) > map.elevation_at(Vector2(83*16,114*16)), "The city is on elevated terrain above the southern approach")
	# Seal one opening at a time; each remaining approach must work, and
	# sealing both must disconnect the inner hillfort from outside completely.
	var spawn := ScenarioMapLoader.vec2(data.exploration.spawn)
	var hearth := ScenarioMapLoader.vec2(data.discoveries[0].px)
	var original_cost := map.cost.duplicate()
	for mode in [0,1,2]:
		map.cost = original_cost.duplicate()
		for i in [0,1]:
			if mode != i and mode != 2:
				continue
			var opening := ScenarioMapLoader.vec2(data.metadata.fortress_portals[i])
			for y in range(int(opening.y)-4,int(opening.y)+5):
				for x in range(int(opening.x)-4,int(opening.x)+5):
					if Vector2(x+.5,y+.5).distance_to(opening)<3.15:
						map.cost[map.idx(x,y)]=0
		var route := Walker.route(map,spawn,hearth)
		check(route.is_empty() if mode == 2 else not route.is_empty(),
			"No unintended north/east entrance" if mode == 2 else "Each landward approach works independently")
	map.cost = original_cost
	var water := 0
	var ford := 0
	var cliffs := 0
	var consistent := true
	for i in map.kind.size():
		if map.kind[i] == EaglesRoadMap.TileKind.WATER:
			water += 1
			consistent = consistent and map.cost[i] <= 0
		elif map.kind[i] == EaglesRoadMap.TileKind.FORD:
			ford += 1
			consistent = consistent and map.cost[i] > 0
		elif map.kind[i] == EaglesRoadMap.TileKind.CLIFF_FACE:
			cliffs += 1
			consistent = consistent and map.cost[i] <= 0
	check(water > 220 and ford > 5 and cliffs > 80 and consistent, "Stream, ford and eastern/northern cliffs have real terrain and consistent collision")
	check(not Walker.route(map, spawn, map.tile_to_world(151,98)).is_empty(), "Far-bank abandoned fields can be reached through the southern ford")
	var blocked := 0
	for c in map.cost: 
		if c <= 0.0: blocked += 1
	check(blocked > 650, "Terrain banks and walls have real collision")
	check(data.discoveries.size() == 13 and data.exits.map(func(ex): return ex.id) == ["west-track","south-track"], "Thirteen discoveries and west/south exit ids")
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
			check(scene.avatar.position.x > 1550.0 and scene.cam.position.x > 1300.0, "Camera follows Viriato beyond original map bounds")
	check(scene.visit.total_found() == 13, "All thirteen discoveries earned during one walking tour")
	for id in ["west-track","south-track"]:
		var e: Dictionary = scene.map.exits.filter(func(ex): return ex.id == id)[0]
		check(Walker.walk(scene, e.center, func(): return scene.exit_under_player().get("id","") == id), "Walked to "+id+" exit")
	var out := scene.try_interact()
	check(scene.ended and out.provider.discovered.size() == 13 and out.provider.exit == "south-track", "Real exit produces one canonical visit result for thirteen discoveries")
	scene.queue_free()
	await process_frame
	print("=== Oxthraca O3: %d passed, %d failed ===" % [passed, failed])
	quit(1 if failed else 0)
