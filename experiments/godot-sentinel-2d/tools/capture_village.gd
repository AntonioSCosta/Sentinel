extends SceneTree
## V0.10a visual evidence: the real VillageScene2D in a real window, for villages in different states.
##   godot --path . --rendering-driver opengl3 -s res://tools/capture_village.gd -- --out=DIR [--id=vau] [--state=calm]
##        [--shots=overview,forge,granary,square,field,chief,keeper,smith,yard,pen,north,south,west,east] [--hour=23] [--lang=pt-PT]
##        [--film="x,y;x,y;..." --zoom=1.9]   walks the company through those points and saves twelve frames a second instead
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

## Points the camera at `at` and lets the village live a moment before the picture.
func look_at(at: Vector2, zoom: float, viriato: Vector2) -> void:
	scene.avatar.place_at(scene._open(viriato))
	for i in 60:
		scene.advance(0.05)
	scene.set_process(false)
	scene.cam.set_zoom_limits(0.5, 4.0)
	scene.cam.frame(at, zoom)

func _run(id: String, mood: String) -> void:
	var shots := "overview,forge,granary,square,field,chief"
	var hour := -1.0
	var lang := "en"
	var film := ""
	var zoom := 1.9
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): shots = a.substr(8)
		elif a.begins_with("--film="): film = a.substr(7)
		elif a.begins_with("--zoom="): zoom = float(a.substr(7))
		elif a.begins_with("--lang="): lang = a.substr(7)
		elif a.begins_with("--hour="): hour = float(a.substr(7))
	var ctx := SimContext.load_from()
	var state := WorldGen.new_campaign(147, ctx)
	var here := ctx.region.site_pos(id)
	state.company.pos = [here.x, here.y]
	if hour >= 0.0:
		state.hours = hour
	stage(ctx, Settlements.by_id(state, id), mood)
	scene = VillageScene2D.new()
	scene.state = state
	scene.ctx = ctx
	scene.strings = Strings.new()
	scene.strings.locale = lang
	scene.settlement_id = id
	var t0 := Time.get_ticks_msec()
	root.add_child(scene)
	print("built in ", Time.get_ticks_msec() - t0, " ms")
	await process_frame
	if film != "":
		await _film(film, zoom)
		quit()
		return
	var sp: Dictionary = scene.plan.spots
	for shot in shots.split(","):
		match shot:
			"overview": look_at(Vector2(576, 440), 1.12, scene.plan.spawn)
			"forge": look_at(sp.forge + Vector2(0, -36), 3.0, sp.forge + Vector2(70, 40))
			"granary": look_at(sp.granary + Vector2(0, -36), 3.0, sp.granary + Vector2(-60, 40))
			"square": look_at(scene.plan.plaza + Vector2(0, -20), 2.4, scene.plan.plaza + Vector2(10, 60))
			"field": look_at(Vector2(scene.plan.fields[0].get_center() * 16) + Vector2(40, 20), 2.6, scene.plan.plaza)
			"yard": look_at(scene.dress.yard.v_quern, 3.0, sp.chief)
			"pen": look_at(Vector2(scene.plan.pen.position * 16) + Vector2(10, 40), 2.4, scene.plan.plaza)
			"north", "south", "west", "east":      # what the player sees standing at the edge, through the game's own camera
				scene.avatar.place_at(scene._open({"north": Vector2(560, 100), "south": Vector2(500, 760), "west": Vector2(110, 470), "east": Vector2(1070, 440)}[shot]))
				scene.cam.set_zoom_limits(0.8, 2.8)
				for i in 80:
					scene.advance(0.05)
				scene.set_process(false)
			"chief", "keeper", "smith":
				var at: Vector2 = {"chief": sp.chief, "keeper": sp.granary, "smith": sp.forge}[shot]
				look_at(at + Vector2(0, -10), 1.9, at)
				scene.talk(shot)
				scene.advance(0.05)
				scene.cam.frame(at + Vector2(0, -10), 1.9)
		await snap("%s_%s_%s" % [id, mood, shot], 6)
	print("mood=", scene.mood(), " folk=", scene.folk.size(), " fps=", Performance.get_monitor(Performance.TIME_FPS), " draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	quit()

## A point may end in ":seconds" to stand there a while.
func _film(points: String, zoom: float) -> void:
	scene.set_process(false)
	scene.hud.show_title("", "")
	var n := 0
	for text in points.split(";"):
		var part := text.split(":")
		var xy := part[0].split(",")
		var to := Vector2(float(xy[0]), float(xy[1]))
		if n == 0:
			scene.avatar.place_at(scene._open(to))
			scene.cam.set_zoom_limits(0.8, 4.0)
			scene.cam.frame(to, zoom)
			for i in 40:
				scene.advance(0.05)
		var wait := float(part[1]) if part.size() > 1 else 0.0
		for i in 120:
			var gap := to - scene.avatar.position
			if gap.length() < 4.0:
				if wait <= 0.0:
					break
				wait -= 1.0 / 12.0
			scene.set_scripted_input(gap.normalized() if gap.length() >= 4.0 else Vector2.ZERO)
			for k in 3:
				scene.advance(1.0 / 36.0)
			await snap("f%04d" % n, 1)
			n += 1
