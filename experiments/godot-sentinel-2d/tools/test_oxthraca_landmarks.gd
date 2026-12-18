extends SceneTree
## Edge continuity, distinct landmark pixels, collision, and non-economic lore.
const Art = preload("res://scripts/world/oxthraca_ruin_art.gd")
const O3 := "res://data/scenarios/oxthraca-o3.json"
const OLD_COUNT := 10
var passed := 0
var failed := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if ok: passed += 1
	else: failed += 1
	print(("[PASS] " if ok else "[FAIL] ") + label)

func _run() -> void:
	var data := ScenarioMapLoader.load_file(O3)
	var map := EaglesRoadMap.new()
	var result := ScenarioMapLoader.apply(map,data)
	check(result.ok and map.ground_padding == 176, "O3 exports a 176px terrain apron")
	var tex := load(map.ground_texture_path) as Texture2D
	var im := tex.get_image()
	var pad := map.ground_padding
	var expected := Vector2i(map.width_px+2*pad,map.height_px+2*pad)
	check(im.get_size() == expected, "Ground texture includes all four corners and the exact central playable grid")
	var diff := 0.0
	var max_diff := 0.0
	var samples := 0
	for i in 32:
		var y := pad+roundi(float(i)*(map.height_px-1)/31.0)
		var x := pad+roundi(float(i)*(map.width_px-1)/31.0)
		for pair in [[Vector2i(pad-1,y),Vector2i(pad,y)],
				[Vector2i(pad+map.width_px-1,y),Vector2i(pad+map.width_px,y)],
				[Vector2i(x,pad-1),Vector2i(x,pad)],
				[Vector2i(x,pad+map.height_px-1),Vector2i(x,pad+map.height_px)]]:
			var a := im.get_pixelv(pair[0])
			var b := im.get_pixelv(pair[1])
			var delta := (absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b))/3.0
			diff += delta
			max_diff = maxf(max_diff,delta)
			samples += 1
	check(diff/float(samples) < 0.035 and max_diff < 0.14, "No grass colour seam across the four edges (%d samples, mean RGB difference %.4f, max %.4f)" % [samples,diff/float(samples),max_diff])
	var old := EaglesRoadMap.new()
	check(old.ground_padding == 0 and old.width_px == 1024, "Battle map has no authored apron and retains legacy dimensions")
	var cam := TacticalCamera2D.new()
	cam.world_size = Vector2(map.width_px,map.height_px)
	cam.terrain_apron = pad
	cam.min_zoom = .8
	check(cam.visible_min_zoom(Vector2(1280,720)) == .8 and cam.visible_min_zoom(Vector2(7680,4320)) > 2.0,"Normal zoom is preserved; ultrawide view cannot expose the apron edge")
	cam.free()
	var landmarks := ["rock_altar","council_house","steam_bath","grain_store","workshop","field_boundary"]
	for asset in landmarks:
		var pic := Art.tex(asset).get_image()
		var visible := 0
		var transparent := 0
		for y in range(0,pic.get_height(),2):
			for x in range(0,pic.get_width(),2):
				var a := pic.get_pixel(x,y).a
				if a > 0.6: visible += 1
				if a < 0.05: transparent += 1
		check(visible > 200 and transparent > 30, "Nonempty transparent landmark texture: "+asset)
	check(data.metadata.field_plots.size() == 6, "Six abandoned field parcels in two groups")
	var counts := {}
	for p in map.props:
		counts[p.kind] = int(counts.get(p.kind,0))+1
		if p.kind in ["ruin_altar","ruin_hearth","ruin_bath","ruin_store","ruin_forge"]:
			check(not map.passable(p.pos),"Large solid landmark centre is blocked: "+str(p.kind))
	check(counts.get("ruin_altar",0)==1 and counts.get("ruin_field_wall",0)==12,"Altar and broken field terrace remnants are present")
	# Older save indices 0..9 remain valid. New discoveries are appended, not substituted.
	var ctx := SimContext.micro_valley()
	var finds: Array = Locations.spec(ctx,"oxthraca").finds
	check(finds.size()==13 and data.discoveries.size()==13,"Scenario and campaign agree on thirteen finds")
	check(finds.map(func(f):return f.discovery) == data.discoveries.map(func(d):return d.id),"Map discoveries align exactly with campaign find indices")
	var keys := []
	for i in range(OLD_COUNT,13):
		keys.append(str(finds[i].discovery))
		check(finds[i].kind=="lore","New point carries lore only: "+str(finds[i].discovery))
	var state := WorldGen.new_campaign(147,ctx)
	Exploration.reveal(state,ctx,"oxthraca","seen")
	var pos := ctx.region.site_pos("oxthraca")
	state.company.pos = [pos.x,pos.y]
	state.locations.visited["oxthraca"]={"taken":[0,1,7],"day":0}
	var known := LocationSceneAdapter.known(state,ctx,"oxthraca")
	check(known.size()==3 and known.has("oxthraca-ruins.discovery.cold-hearth") and known.has("oxthraca-ruins.discovery.cairn"),"Old save still resolves already-read council and cairn IDs")
	var req := Locations.enter(state,ctx,"oxthraca")
	var entry := LocationSceneAdapter.scene_entry(req,data)
	var inventory: Variant = state.company.items.duplicate(true)
	var food: float = state.company.food
	var silver: int = state.company.silver
	var exit := LocationSceneContract.exit_result(entry,"west-track","done",1.0,keys,[10,11,12])
	var campaign_result := LocationSceneAdapter.to_result(req,ctx,exit)
	check(campaign_result.taken==[10,11,12],"New discoveries convert to exactly the three new lore indices")
	check(Locations.apply(state,ctx,campaign_result).ok and state.company.items==inventory and state.company.food==food and state.company.silver==silver,"Reading lore applies once without granting items, food or silver")
	check(LocationSceneAdapter.known(state,ctx,"oxthraca").size()==6,"New lore persists alongside earlier save discoveries")
	print("=== Oxthraca landmarks: %d passed, %d failed ===" % [passed,failed])
	quit(1 if failed else 0)
