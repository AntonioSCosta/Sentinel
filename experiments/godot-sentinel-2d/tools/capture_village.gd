extends SceneTree
## V0.10a visual evidence: the real VillageScene2D in a real window, for villages in different states.
##   godot --path . --rendering-driver opengl3 -s res://tools/capture_village.gd -- --out=DIR [--id=vau] [--state=calm]
## `--state` stages the settlement (calm | resistance | fearful | scarce | punished) before entering.

var out_dir := ""
var scene: VillageScene2D

func snap(name: String, frames := 8) -> void:
	for i in frames:
		await process_frame
	if out_dir != "":
		var img := root.get_texture().get_image()
		if img != null:
			img.save_png(out_dir.path_join(name + ".png"))

static func stage(ctx: SimContext, s: Dictionary, mood: String) -> void:
	if mood == "real":
		return
	s.situation = "free"
	s.hungry = false
	s.food = float(s.families) * 2.0
	match mood:
		"calm":
			s.trust = 30.0
			s.fear = 30.0
		"resistance":
			s.trust = 60.0
			s.fear = 10.0
			s.volunteers = 2
		"fearful":
			s.trust = 10.0
			s.fear = 60.0
		"scarce":
			s.food = float(s.families) * 0.3
			s.hungry = true
		"punished":
			s.situation = "punished"
			s.until = 99
			s.fear = 60.0
			s.food = float(s.families) * 0.5
	s.posture = Settlements.posture_for(ctx, Settlements.margin(ctx, s), "")

func _initialize() -> void:
	var id := "vau"
	var mood := "calm"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out_dir = a.substr(6)
		if a.begins_with("--id="): id = a.substr(5)
		if a.begins_with("--state="): mood = a.substr(8)
	if out_dir != "": DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	_run.call_deferred(id, mood)

func _run(id: String, mood: String) -> void:
	var ctx := SimContext.load_from()
	var state := WorldGen.new_campaign(147, ctx)
	var s := Settlements.by_id(state, id)
	stage(ctx, s, mood)
	scene = VillageScene2D.new()
	scene.state = state
	scene.ctx = ctx
	scene.strings = Strings.new()
	scene.settlement_id = id
	root.add_child(scene)
	await snap("%s_%s_arrival" % [id, mood], 20)
	scene.avatar.place_at(scene.plan.plaza + Vector2(0, 60))
	for i in 90:
		scene.advance(0.05)
	await snap("%s_%s_square" % [id, mood], 4)
	scene.avatar.place_at(scene.plan.spots.chief)
	scene.advance(0.05)
	scene.try_interact()
	await snap("%s_%s_chief" % [id, mood], 4)
	print("mood=", scene.mood(), " folk=", scene.folk.size(), " talking=", scene.talking)
	quit()