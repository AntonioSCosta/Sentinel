extends SceneTree
## Plays the prologue through its keys, from the title to the end, as a check and to take pictures. Not a human playtest.
##   godot --path . -s res://tools/play.gd -- [--style=kind|alone] [--shots=DIR] [--read=WORDS_PER_MINUTE] [--catch]
## kind: helps everybody and looks at everything. alone: does only what the story asks for.

var g: Prologue
var style := "kind"
var shots := ""
var read := 0.0
var let_catch := false
var fails := 0
var clock := 0.0
var picks := 0
var took := {}
var stuck := 0
var seen_modes := {}
var frames: Array[float] = []        ## milliseconds of each, meaningful only in a window without --fixed-fps
var _last := 0
const PICTURES := {"title": "01-title", "card:1": "02-chapter-card", "walk:meet": "03-village-dawn", "say:sunua_grain.0": "04-grain", "walk:neighbours": "05-village-day", "choose:council": "06-council", "say:cumelius_eve.0": "07-evening",
	"walk:pack": "08-pack", "walk:wait": "09-plain", "say:disarm.1": "10-disarm", "say:signal.0": "11-signal", "walk:flight": "12-flight", "say:sunua_last.2": "13-sunua", "walk:wood": "14-wood", "choose:voice": "15-voice", "say:hearth.0": "16-shelter-night",
	"choose:bread": "17-bread", "walk:stones": "18-stones", "choose:lead": "19-lead", "walk:w1": "20-first-winter", "choose:tell": "21-tell", "walk:w3": "22-third-year", "say:overlook.0": "23-overlook", "end": "24-end", "caught": "25-caught", "menu": "26-pause"}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--style="): style = a.substr(8)
		if a.begins_with("--shots="): shots = a.substr(8)
		if a.begins_with("--read="): read = float(a.substr(7))
		if a == "--catch": let_catch = true
	if shots != "": DirAccess.make_dir_recursive_absolute(shots)
	g = load("res://main.tscn").instantiate()
	g.save_path = "user://autoplay.json"     # never the player's own
	if FileAccess.file_exists(g.save_path): DirAccess.remove_absolute(g.save_path)
	root.add_child(g)
	_run()


func ok(yes: bool, what: String) -> void:
	if not yes: fails += 1
	print("  %s %s" % ["ok  " if yes else "FAIL", what])


func _frame() -> void:
	await process_frame
	var now := Time.get_ticks_usec()
	if _last > 0: frames.append((now - _last) / 1000.0)
	_last = now
	clock += minf(root.get_process_delta_time(), 0.05)


func _wait(s: float) -> void:
	var until := clock + s
	while clock < until: await _frame()


func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func _tap(code: Key) -> void:
	_key(code, true)
	await _frame()
	await _frame()
	_key(code, false)
	await _frame()


func _steer(dir: Vector2, run: bool) -> void:
	_key(KEY_D, dir.x > 0.38); _key(KEY_A, dir.x < -0.38)
	_key(KEY_S, dir.y > 0.38); _key(KEY_W, dir.y < -0.38)
	_key(KEY_SHIFT, run)


func _shot(tag: String) -> void:
	if shots == "" or not PICTURES.has(tag) or took.has(tag): return
	took[tag] = 1
	if tag.begins_with("walk") or tag == "title": await _wait(1.6)
	else: await _wait(0.5)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [shots, PICTURES[tag]])


func _run() -> void:
	await _wait(0.6)
	if g.mode == "missing":
		ok(false, "the files are whole")
		return _finish()
	await _shot("title")
	ok(g.mode == "title", "starts at the title")
	await _tap(KEY_E)
	var paused := false
	var chapter := 0
	var beats := []
	while g.mode != "end" and clock < 1500.0 and stuck < 6:
		seen_modes[g.mode] = 1
		if g.story.v.b not in beats:
			beats.append(g.story.v.b)
			if g.story.v.c != chapter:
				chapter = g.story.v.c
				print("  chapter %d at %.0f s" % [chapter, clock])
		match g.mode:
			"card":
				await _shot("card:" + g.story.beat().card)
				await _read_time(g._card.get_children().map(func(l): return l.text))
				await _wait(0.75)
				await _tap(KEY_E)
			"say":
				await _shot("say:%s.%d" % [g._speaking, g._line])
				await _read_time([g._text.text])
				await _wait(0.2)
				await _tap(KEY_E)
			"choose":
				await _shot("choose:" + g._speaking)
				await _read_time(g._options.get_children().map(func(b): return b.text))
				await _wait(0.3)
				picks += 1
				await _tap([KEY_1, KEY_2, KEY_3][(picks if style == "kind" else 0) % g.story.choices(g._speaking).size()])
			"walk":
				await _shot("walk:" + g.story.v.b)
				if not paused and g.story.v.b == "neighbours":
					paused = true
					await _pause_and_back()
				elif let_catch and g.story.v.b == "flight" and g.caught_times == 0: await _be_caught()
				else: await _next_thing()
			"caught":
				await _shot("caught")
				await _wait(0.8)
				await _tap(KEY_E)
			_: await _frame()
	_steer(Vector2.ZERO, false)
	ok(g.mode == "end", "reaches the end (%s, %s)" % [g.mode, g.story.v.b])
	ok(beats.size() == g.story.beats.size(), "through all %d beats" % beats.size())
	await _shot("end")
	print("  %s: %.0f s of play, caught %d times, helped %d, %s" % [style, clock, g.caught_times, int(g.story.v.get("helped", 0)), JSON.stringify(g.story.outcome().memory)])
	if g.mode == "end":
		var out: Variant = JSON.parse_string(FileAccess.get_file_as_string(g.save_path.get_basename() + "_outcome.json"))
		ok(out is Dictionary and out.company.men == 13, "leaves the outcome the campaign would read")
		await _wait(0.4)
		g.start()
		await _wait(1.5)
		ok(g.story.v.b == "meet" and not g.story.v.has("met_boy") and g.mode == "card", "starts again clean")
	_finish()


func _finish() -> void:
	frames.sort()
	if frames.size() > 100: print("  frames: median %.2f ms, 99%% under %.2f ms, worst %.0f ms" % [frames[frames.size() / 2], frames[int(frames.size() * 0.99)], frames[-1]])
	print("play %s: %s" % [style, "PASS" if fails == 0 else "%d FAILED" % fails])
	quit(1 if fails else 0)


func _read_time(texts: Array) -> void:
	if read > 0.0: await _wait(" ".join(texts).split(" ", false).size() * 60.0 / read)


func _pause_and_back() -> void:
	var was := g.story.v.duplicate()
	await _tap(KEY_ESCAPE)
	ok(g.mode == "menu", "Esc pauses")
	await _shot("menu")
	await _wait(0.4)
	await _tap(KEY_E)
	ok(g.mode == "walk" and g.story.v == was, "and goes on where it was")
	# leave and come back, as closing the game would
	g._title()
	await _wait(0.5)
	await _tap(KEY_E)
	await _wait(1.2)
	ok(g.mode == "walk" and g.story.v == was, "a saved prologue goes on from its beat (%s)" % g.mode)
	g.go_back()
	await _wait(1.2)
	ok(g.story.v.b == "neighbours" and g.mode == "walk", "going back a little keeps the beat")


func _be_caught() -> void:
	var was := g.story.v.duplicate()
	var t := clock + 40.0
	while g.caught_times == 0 and clock < t and g.mode == "walk":
		var man: Vector2 = g.watch.men[4].p.position
		var way := g.world.way(g.me.position, man, 40.0)
		if way.size() > 1: _steer(g.me.position.direction_to(way[1]), true)
		await _frame()
	_steer(Vector2.ZERO, false)
	await _wait(0.8)
	ok(g.caught_times == 1 and g.mode == "caught" and g.story.v == was, "caught by walking up to them; nothing done is lost")


## What this player does next: helps and looks first, or goes straight for what the story waits for.
func _next_thing() -> void:
	var open := g.story.open_things().filter(func(x): return x.id != "p_undo" and g.place(x) != Vector2.INF)
	if open.is_empty(): 
		ok(false, "something to do in " + g.story.v.b)
		stuck = 9
		return
	var last := ["f_reeds", "n_rocks", "l_gate", "e_arantonius", "p_ready"]
	if style == "alone":
		var needed := open.filter(func(x): return x.id in ["f_apano", "f_reeds", "n_rocks", "l_gate"])
		if not needed.is_empty(): open = needed
	var early := open.filter(func(x): return x.id not in last)
	if not early.is_empty() and not (style == "alone" and early.size() < open.size() and g.story.v.b in ["flight", "wood", "leave"] and g.story.v.has("with_apano")): open = early
	open.sort_custom(func(a, b): return g.me.position.distance_to(g.place(a)) < g.me.position.distance_to(g.place(b)))
	if style == "alone" and g.story.v.b == "neighbours": open = open.filter(func(x): return not x.id.begins_with("look")) 
	var before := g.story.v.duplicate()
	for x in open:
		if x.get("do", []).is_empty() and x.get("say", "") != "council" and seen_modes.has(x.id): continue     # only something to look at or hear again
		seen_modes[x.id] = 1
		if await _go(x):
			stuck = 0
			return
		if g.mode != "walk": return
	stuck += 1
	ok(false, "could not do any of %s in %s" % [open.map(func(x): return x.id), before.b])


func _go(x: Dictionary) -> bool:
	var until := clock + 60.0
	var fresh := 0.0
	var way := PackedVector2Array()
	var hunted := not g.watch.men.is_empty()
	var best := INF
	var still := 0.0
	while clock < until and g.mode == "walk":
		var to := g.place(x)
		if to == Vector2.INF: break
		if g._near.get("id", "") == x.id and g._since > 0.25:
			_steer(Vector2.ZERO, false)
			await _frame()
			if g._near.get("id", "") == x.id:
				await _tap(KEY_E)
				return true
		fresh -= root.get_process_delta_time()
		if fresh <= 0.0 or way.size() < 2:
			fresh = 0.35
			way = g.world.way(g.me.position, to, g.reach(x) - 5.0)
			if way.is_empty(): break
		while way.size() > 1 and g.me.position.distance_to(way[0]) < 7.0: way.remove_at(0)
		_steer(g.me.position.direction_to(way[0] if g.me.position.distance_to(way[0]) > 3.0 or way.size() < 2 else way[1]), hunted or read == 0.0)
		var d := g.me.position.distance_to(to)
		still = 0.0 if absf(d - best) > 1.0 else still + root.get_process_delta_time()
		if absf(d - best) > 1.0: best = d
		if still > 6.0: break
		await _frame()
	_steer(Vector2.ZERO, false)
	return false
