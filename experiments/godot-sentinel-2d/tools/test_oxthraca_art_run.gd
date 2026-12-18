extends SceneTree
## Texture integration, run animation, solid collision, and compatibility checks.
const Art = preload("res://scripts/world/oxthraca_ruin_art.gd")
const Motion = preload("res://scripts/hybrid/warrior_motion.gd")
var passed := 0
var failed := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if ok: passed += 1
	else: failed += 1
	print(("[PASS] " if ok else "[FAIL] ") + label)

func _run() -> void:
	var scene := (load("res://scenes/oxthraca_exploration.tscn") as PackedScene).instantiate() as LocationScene2D
	scene.state_path = ""
	scene.exit_path = ""
	root.add_child(scene)
	scene.set_process(false)
	await process_frame
	var renderer := scene.map_renderer
	var walls := 0
	var ids: Dictionary = {}
	var building_ids: Dictionary = {}
	var burnt := 0
	var regions: Dictionary = {}
	for n in renderer.depth.get_children():
		if n.has_meta("o3_wall"): walls += 1
		if n.has_meta("o3_texture"):
			var id := str(n.get_meta("o3_texture"))
			ids[id] = int(ids.get(id, 0)) + 1
			if n.has_meta("o3_building"):
				building_ids[id] = int(building_ids.get(id,0)) + 1
				if n.get_meta("o3_burned", false): burnt += 1
				if n.texture is AtlasTexture:
					regions[n.texture.region] = true
	check(walls >= 145 and renderer._ruin_walls.is_empty(), "Projected textured wall segments follow the revised irregular hilltop perimeter")
	check(renderer._ruin_footings.is_empty(), "Legacy outlined foundations are not drawn")
	check(building_ids.size() == 62 and building_ids.values().count(1) == 62, "Every one of 62 buildings has its own model, including the two granaries")
	check(regions.size() == 48, "All 48 new sprites use distinct atlas regions")
	check(burnt == 14, "Exactly 14 buildings use fire-damaged art")
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/scenarios/oxthraca-unique-models.json"))
	var ground_img := (load("res://assets/locations/oxthraca-o3-ground.jpg") as Texture2D).get_image()
	var dark_sum := 0.0
	var dark_count := 0
	var clear_sum := 0.0
	var clear_count := 0
	for p: Dictionary in scene.map.props:
		if not Art.STRUCTURES.has(p.kind):
			continue
		var point: Vector2i = Vector2i(p.pos) + Vector2i(176,176)
		for dy in [-18,0,18]:
			for dx in [-26,0,26]:
				var c := ground_img.get_pixelv(point + Vector2i(dx,dy))
				var lum := c.get_luminance()
				if p.burned:
					dark_sum += lum
					dark_count += 1
				else:
					clear_sum += lum
					clear_count += 1
	check(dark_count > 0 and clear_count > 0 and dark_sum/dark_count < clear_sum/clear_count * 0.80, "Burned building yards have significantly darker, baked ash and charcoal")
	for m: Dictionary in manifest.models:
		var variant := Art.tex(str(m.id))
		check(variant is AtlasTexture and building_ids.has(m.id) and variant.get_width() > 0, "Unique model loaded and used once: " + str(m.id))
	check(ids.has("hut_a") and ids.has("hut_b") and ids.has("footing") and ids.has("footing_b") and ids.has("rafters") and ids.has("roofless"), "All ruined dwelling variants are instantiated")
	check(ids.get("grain_store",0) == 1 and ids.get("granary",0) == 1 and ids.get("workshop",0) == 1 and ids.has("tower") and ids.has("cistern") and ids.get("council_house",0) == 1, "Distinct destroyed granaries, workshop and council house are instantiated")
	check(ids.get("steam_bath",0) == 1 and ids.get("rock_altar",0) == 1 and ids.get("field_boundary",0) == 0, "Distinct steam bath and rock-cut altar without isolated field walls")
	check(ids.has("cart") and ids.has("cairn") and ids.has("pottery") and ids.has("debris"),"Bespoke site details replace generic substitutes")
	check(ids.get("gate_left",0) == 1 and ids.get("gate_right",0) == 1, "Exactly one fortified gateway, with two upright piers")
	check(renderer.stream_fx != null and renderer.stream_fx.stream_only and renderer.stream_fx.z_index < renderer.depth.z_index, "Water current is a dedicated layer beneath foliage and units")
	check(scene.map.authored_stream.size() == 241 and renderer.stream_fx.stream_point(420.0,.4).distance_to(renderer.stream_fx.stream_point(430.0,.4)) > 8.0, "Animated ripples follow the sampled river channel")
	check(renderer._o3_ruins and renderer.sky == VauArt.SKY_DAY and bool(renderer.grade.get_shader_parameter("ruin_grade")), "Only standalone O3 uses the neutral day preview and ruin grade")
	for id in ["hut_a","hut_b","footing","rafters","roofless","granary","forge","tower","cistern","gate_left","gate_right","wall_cap","wall_face","rubble","hearth","cart","debris","cairn","pottery","footing_b","stone_a","stone_b","steam_bath","rock_altar","field_boundary","grain_store","workshop","council_house"]:
		var tex := Art.tex(id)
		check(tex != null and tex.get_width() > 0, "Runtime texture available: " + id)
	var spawn := scene.avatar.position
	var direction := Vector2.UP
	scene.set_scripted_input(direction)
	for i in 12: scene.advance(1.0/60.0)
	var walk_dist := scene.avatar.position.distance_to(spawn)
	scene.avatar.place_at(spawn)
	scene.set_scripted_input(direction, true)
	for i in 12: scene.advance(1.0/60.0)
	var run_dist := scene.avatar.position.distance_to(spawn)
	check(run_dist > walk_dist * 1.8 and walk_dist > 9.0, "Shift run moves at roughly twice walking speed: walk %.1f, run %.1f" % [walk_dist,run_dist])
	check(scene.avatar.running and scene.avatar.sprite.texture == Motion.SHEETS.viriato, "Running uses Viriato's dedicated run sprite sheet")
	var frame := scene.avatar.sprite.frame
	for i in 7: scene.advance(1.0/60.0)
	check(scene.avatar.sprite.frame != frame and scene.avatar.sprite.frame >= 24 and scene.avatar.sprite.frame < 32, "The distinct eight-frame run cycle advances")
	scene.set_scripted_input(Vector2.ZERO,true)
	scene.advance(1.0/60.0)
	check(not scene.avatar.running and not scene.avatar.moving and scene.avatar.sprite.texture == VauArt.sheet(32), "Run stops and restores idle sprite on release")
	scene.avatar.place_at(spawn)
	scene.set_scripted_input(Vector2.LEFT,true)
	scene.advance(1.0/30.0)
	check(scene.avatar.sprite.flip_h and scene.avatar.running, "Actual leftward movement faces left while running")
	scene.set_scripted_input(Vector2.RIGHT,true)
	scene.advance(1.0/30.0)
	check(not scene.avatar.sprite.flip_h and scene.avatar.running, "Reversing running direction immediately faces right")
	# Find a solid tile with a clear approach from the south and no alternate path.
	var found := false
	for y in range(3,scene.map.height_tiles-4):
		if found: break
		for x in range(3,scene.map.width_tiles-3):
			if scene.map.passable_tile(x,y) or not scene.map.passable_tile(x,y+1) or not scene.map.passable_tile(x,y+2): continue
			var start := scene.map.tile_to_world(x,y+2)
			if not scene.avatar.place_at(start): continue
			scene.avatar.step(0.7,Vector2.UP,true)
			var limit := float((y+1)*EaglesRoadMap.TILE)+scene.avatar.BODY_RADIUS-0.1
			check(scene.avatar.position.y >= limit and scene.map.passable(scene.avatar.position), "High-speed substeps cannot tunnel through a solid wall")
			scene.avatar.step(0.7,Vector2.UP,true)
			check(not scene.avatar.moving and not scene.avatar.running, "Blocked run does not animate in place")
			found = true
			break
	check(found,"A real blocked wall approach was exercised")
	check(scene.hud.hint.text.contains("Shift: run"),"HUD explains the sprint control in English")
	scene.queue_free()
	await process_frame
	var old_map := EaglesRoadMap.new()
	var old_renderer := MapRenderer2D.new()
	root.add_child(old_renderer)
	old_renderer.setup(old_map)
	check(not old_renderer._o3_ruins and not bool(old_renderer.grade.get_shader_parameter("ruin_grade")),"Standard battlefield rendering is unchanged")
	old_renderer.queue_free()
	await process_frame
	print("=== Oxthraca art and running: %d passed, %d failed ===" % [passed,failed])
	quit(1 if failed else 0)
