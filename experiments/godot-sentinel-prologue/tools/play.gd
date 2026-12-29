extends SceneTree
## Plays the prologue through its keys, from the title to the end, as a check and to take pictures. Not a human playtest.
##   godot --path . -s res://tools/play.gd -- [--style=alone|some|all] [--shots=DIR] [--read=WORDS_PER_MINUTE] [--fall]
## alone: saves himself. some: the boy, and those who can fight. all: tries to reach everybody, and stays too long.

var g: Prologue
var style := "all"
var shots := ""
var read := 0.0
var fall := false
var each := ""                   ## only the plain, once for every person on it: go straight to them, and out
var fails := 0
var clock := 0.0
var entered := 0.0                  ## when this beat began
var took := {}
var tried := {}
var stuck := 0
var frames: Array[float] = []        ## milliseconds of each, meaningful only in a window without --fixed-fps
var hunted_frames: Array[float] = []
var _last := 0
var _burst := {}
## what each of them answers
const ANSWERS := {"alone": {"council": "hunger", "knife": "give", "voice": "still", "hearth": "none", "bread": "self", "lead": "live"},
	"some": {"council": "caution", "knife": "hide", "voice": "still", "hearth": "small", "bread": "weak", "lead": "remember"},
	"all": {"council": "together", "knife": "give", "voice": "answer", "hearth": "small", "bread": "equal", "lead": "find"}}
## whom they stop for, what they do besides what the story waits for, and how long they stay on the plain
const HELPS := {"alone": [], "some": ["f_apano", "f_tongius", "n_lure0", "n_free", "n_mule", "n_rope", "c_tend", "g_cumelius"], "all": ["f_", "n_free", "n_mule", "n_voice", "n_rope", "n_strangers", "c_", "g_camira", "o_stone", "w_"]}
const STAYS := {"alone": 0.0, "some": 75.0, "all": 80.0}
const TALKS := {"alone": ["t_sunua", "t_doquirus", "t_camira", "e_camira", "e_arantonius", "p_bread", "p_blankets"], "some": ["t_sunua", "t_cumelius", "g_cumelius", "t_tongius", "e_cumelius", "e_sunua", "p_rope", "p_herbs"], "all": ["t_sunua", "t_camira", "g_camira", "t_tritia", "e_arantonius", "e_sunua", "p_bread", "p_rope"]}
const PICTURES := {"title": "01-title", "card:1": "02-chapter-card", "walk:morning": "03-village-dawn", "say:sunua_grain.0": "04-grain", "say:tongius_first.1": "05-beam", "walk:fire": "06-gathering", "choose:council": "07-council", "walk:pack": "08-leaving",
	"walk:wait": "09-plain", "say:disarm.0": "10-disarm", "choose:knife": "11-knife", "say:ditch.0": "12-ditch", "walk:flight": "13-betrayal", "walk:wood": "14-wood", "choose:voice": "15-voice", "choose:hearth": "17-hearth", "walk:torches": "18-torches",
	"walk:care": "19-care", "choose:bread": "20-bread", "walk:stones": "21-stones", "choose:lead": "22-lead", "say:rome_news.0": "23-rome", "say:ships.0": "24-third-year", "say:overlook.0": "25-overlook", "end": "26-end", "fell": "27-fell", "menu": "28-pause"}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--style="): style = a.substr(8)
		if a.begins_with("--shots="): shots = a.substr(8)
		if a.begins_with("--read="): read = float(a.substr(7))
		if a == "--fall": fall = true
		if a.begins_with("--each="): each = a.get_slice("=", 1)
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
	if _last > 0:
		frames.append((now - _last) / 1000.0)
		if g.danger and g.danger.on(): hunted_frames.append((now - _last) / 1000.0)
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


## The plain, once for each of them. Whoever is gone straight to can be brought away: nobody is lost by the file.
func _each_one() -> void:
	for id in each.split(","):
		for voice in ["caution", "together", "hunger"]:
			g.start()
			await _wait(1.2)
			g.story.apply(["voice=" + voice, "met.tritia", "helped.tongius", "guide_sent"])
			g.story.enter("flight")
			g._built = ""
			g._enter()
			while g.mode != "walk":
				await _wait(0.3)
				if g.mode == "say": await _tap(KEY_E)
			entered = clock
			var got := false
			for i in 6:
				var mine := g.story.open_things().filter(func(x): return x.get("actor", "") == id)
				if mine.is_empty() or g.mode != "walk": break
				got = await _go(mine[0])
			while g.mode == "fell":
				await _wait(1.0)
				await _tap(KEY_E)
			var out := false
			for i in 3: if g.story.fate(id) == "with" and g.mode == "walk" and not out: out = await _go(g.story.things.filter(func(x): return x.id == "f_reeds")[0])
			var f := g.story.fate(id)
			if id == "cilea": ok(f in ["with", "taken"], "cilea, the first to be taken: %s after %.0f s (%s)" % [f, clock - entered, voice])
			else: ok(f == "with" and g.story.v.b == "wood", "%s can be brought away (%s, %.0f s): %s, %s" % [id, voice, clock - entered, f, g.story.v.b])
	_finish()


## In the middle of things: pictures by what is going on, not by the beat.
func _burst_shot(tag: String, when: bool) -> void:
	if shots == "" or took.has(tag) or not when: return
	took[tag] = 1
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [shots, tag])


func _run() -> void:
	await _wait(0.6)
	if g.mode == "missing":
		ok(false, "the files are whole")
		return _finish()
	await _shot("title")
	ok(g.mode == "title", "starts at the title")
	if each != "":
		await _each_one()
		return
	await _tap(KEY_E)
	var paused := false
	var beats := []
	while g.mode != "end" and clock < 900.0 and stuck < 6:
		if g.story.v.b not in beats:
			beats.append(g.story.v.b)
			entered = clock
			print("  %5.0f s  %s" % [clock, g.story.v.b])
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
				var ids: Array = g.story.choices(g._speaking).map(func(c): return c.id)
				await _tap([KEY_1, KEY_2, KEY_3][ids.find(ANSWERS[style][g._speaking])])
			"walk":
				await _shot("walk:" + g.story.v.b)
				if not paused and g.story.v.b == "morning" and g.story.v.has("met"):
					paused = true
					await _pause_and_back()
				elif fall and g.story.v.b == "flight" and not g.story.v.has("fell"): await _be_struck()
				else: await _next_thing()
			"fell":
				await _shot("fell")
				await _wait(0.8)
				await _tap(KEY_E)
			_: await _frame()
	_steer(Vector2.ZERO, false)
	ok(g.mode == "end", "reaches the end (%s, %s)" % [g.mode, g.story.v.b])
	var passed_over := g.story.beats.keys().filter(func(b): return b not in beats)
	ok(passed_over.is_empty() or passed_over == ["torches"], "through all the beats but %s" % [passed_over])
	await _shot("end")
	var out := g.story.outcome()
	print("  %s: %.0f s of play, struck down %d times" % [style, clock, int(g.story.v.get("fell", 0))])
	print("  PEOPLE ", " ".join(out.people.map(func(p): return "%s=%s%s" % [p.id, p.fate, "(wound)" if p.old_wound else ""])))
	print("  OTHERS %d got out, %s" % [out.strangers_who_got_out, JSON.stringify(out.decisions)])
	if g.mode == "end":
		var file: Variant = JSON.parse_string(FileAccess.get_file_as_string(g.save_path.get_basename() + "_outcome.json"))
		ok(file is Dictionary and file.people.size() == 9 and file.version == 2, "leaves the outcome the campaign would read")
		await _wait(0.4)
		g.start()
		await _wait(1.5)
		ok(g.story.v.b == "morning" and not g.story.v.has("met") and g.mode == "card", "starts again clean")
	_finish()


func _finish() -> void:
	frames.sort()
	if frames.size() > 100: print("  frames: median %.2f ms, 99%% under %.2f ms, worst %.0f ms" % [frames[frames.size() / 2], frames[int(frames.size() * 0.99)], frames[-1]])
	hunted_frames.sort()
	if hunted_frames.size() > 100: print("  with soldiers: median %.2f ms, 99%% under %.2f ms, worst %.0f ms" % [hunted_frames[hunted_frames.size() / 2], hunted_frames[int(hunted_frames.size() * 0.99)], hunted_frames[-1]])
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
	ok(g.story.v.b == "morning" and g.mode == "card", "going back a little keeps the beat")


## Walks into them with somebody by the hand, and does not lift a finger.
func _be_struck() -> void:
	var before := g.story.with().size()
	var t := clock + 60.0
	while not g.story.v.has("fell") and clock < t and g.mode == "walk":
		var man := g.danger._soldier_near(g.me.position)
		_steer(g.me.position.direction_to(man) if man.distance_to(g.me.position) > 14.0 else Vector2.ZERO, false)
		await _frame()
	_steer(Vector2.ZERO, false)
	await _wait(0.8)
	ok(g.story.v.has("fell") and g.mode == "fell", "struck down by standing in front of them (%d with him before, %d after)" % [before, g.story.with().size()])


func _helps(x: Dictionary) -> bool:
	return HELPS[style].any(func(k): return x.id.begins_with(k))


## What this player does next.
func _next_thing() -> void:
	var b: String = g.story.v.b
	var open := g.story.open_things().filter(func(x): return g.place(x) != Vector2.INF and (not x.get("auto", false) or x.id == "n_voice") and int(tried.get(x.id + b, 0)) < 2)
	if b in ["morning", "evening", "pack"]:
		var mine := open.filter(func(x): return x.id in TALKS[style])
		if not mine.is_empty(): open = mine
		elif b == "evening" or b == "morning": pass
	var last := ["f_reeds", "n_rocks", "p_go", "c_sleep0", "c_sleep1", "o_done"]
	var extra := open.filter(func(x): return x.id not in last and _helps(x))
	if b == "flight" and clock - entered > STAYS[style]: extra = []
	if b == "torches":
		if open.is_empty():
			await _wait(0.3)
			return
	elif b == "fire":
		if not open.filter(func(x): return x.id in TALKS[style]).is_empty(): open = open.filter(func(x): return x.id in TALKS[style])
	elif b in ["flight", "wood", "care", "stones"]:
		var must := open.filter(func(x): return x.id in last or x.id in ["c_bread", "c_late"])
		if g.story.v.b == "stones" and not g.story.v.has("stones"): must = open.filter(func(x): return x.id not in last)
		open = extra if not extra.is_empty() else must
	if open.any(func(x): return x.id.begins_with("n_lure")): open = open.filter(func(x): return x.id.begins_with("n_lure"))      # first the guards are called away
	if open.is_empty():
		ok(false, "something to do in " + b)
		stuck = 9
		return
	open.sort_custom(func(p, q): return g.me.position.distance_to(g.place(p)) < g.me.position.distance_to(g.place(q)))
	for x in open.slice(0, 3):
		if b == "wood" and x.id.get_slice(".", 0) in ["n_free", "n_strangers"] and not g.story.v.has("lured"): await _lie_in_wait(x)
		if await _go(x):
			stuck = 0
			return
		if g.mode != "walk" or g.story.v.b != b: return
		if x.id not in last: tried[x.id + b] = int(tried.get(x.id + b, 0)) + 1
	stuck += 1
	if stuck > 4: ok(false, "could not do any of %s in %s" % [open.map(func(x): return x.id), b])


## At the prisoners' fire: in the thicket behind it until the guards are at the far end of their round.
func _lie_in_wait(x: Dictionary) -> void:
	var den := Vector2(1510, 880)
	var until := clock + 40.0
	while clock < until and g.mode == "walk":
		var way := g.world.way(g.me.position, den)
		var far := g.me.position.distance_to(den) > 14.0 and way.size() > 1
		_steer(g.me.position.direction_to(way[1]) if far else Vector2.ZERO, g.danger.men.any(func(m): return m.lost > 0.0))
		await _frame()
		if not far and g.danger.men.all(func(m): return m.lost <= 0.0 and m.seek <= 0.0 and (m.p.position.distance_to(g.place(x)) > 100.0 or m.p.position.distance_to(g.place(x)) > 74.0 and m.face.dot(m.p.position.direction_to(g.place(x))) < -0.3)): break
	_steer(Vector2.ZERO, false)


func _go(x: Dictionary) -> bool:
	var shy: bool = g.story.v.b == "wood" and x.id.get_slice(".", 0) in ["n_free", "n_strangers"]
	var until := clock + 45.0
	var fresh := 0.0
	var way := PackedVector2Array()
	var beat: String = g.story.v.b
	var best := INF
	var still := 0.0
	while clock < until and g.mode == "walk" and g.story.v.b == beat:
		if OS.has_environment("TRACE") and int(clock * 2.0) != int((clock - root.get_process_delta_time()) * 2.0): print("   %.1f %s me %s to %s near %s busy %s hp %d  %s" % [clock - entered, x.id, g.me.position.round(), g.place(x).round(), g._near.get("id", ""), g.world.people[x.actor].busy if x.has("actor") and g.world.people.has(x.actor) else "-", g.story.hp("viriato"), g.danger.men.filter(func(m): return m.p.position.distance_to(g.me.position) < 60.0).map(func(m): return m.mode)])
		if not g.story.holds(x.when): break
		var to := g.place(x)
		if to == Vector2.INF: break
		if shy and g.danger.men.any(func(m): return m.lost > 0.0 and m.p.position.distance_to(g.me.position) > 27.0): break      # seen: back into the dark
		var man := _threat()
		await _pictures()
		if g._blow <= 0.0 and man != Vector2.INF:      # one of them is on him, or has hold of somebody: throws him off
			_key(KEY_E, false)
			_steer(g.me.position.direction_to(man), true)
			await _frame()
			if man.distance_to(g.me.position) < 27.0: await _tap(KEY_F)
			continue
		if g._near.get("id", "") == x.id and g._since > 0.25:
			_steer(Vector2.ZERO, false)
			if not x.has("hold"):
				await _frame()
				if g._near.get("id", "") == x.id:
					await _tap(KEY_E)
					return true
				continue
			_key(KEY_E, true)
			await _frame()
			if not g.story.holds(x.when) or g.story.v.b != beat or g.mode != "walk":
				_key(KEY_E, false)
				await _frame()
				return true
			continue
		_key(KEY_E, false)
		fresh -= root.get_process_delta_time()
		if fresh <= 0.0 or way.size() < 2:
			fresh = 0.35
			way = g.world.way(g.me.position, to, maxf(12.0, g.reach(x) - 5.0))
			if way.is_empty(): break
		while way.size() > 1 and g.me.position.distance_to(way[0]) < 7.0: way.remove_at(0)
		_steer(g.me.position.direction_to(way[0] if g.me.position.distance_to(way[0]) > 3.0 or way.size() < 2 else way[1]), (g.danger.on() and not shy) or read == 0.0 and not shy)
		var d := g.me.position.distance_to(to)
		still = 0.0 if absf(d - best) > 1.0 else still + root.get_process_delta_time()
		if absf(d - best) > 1.0: best = d
		if still > 6.0: break
		await _frame()
	_key(KEY_E, false)
	_steer(Vector2.ZERO, false)
	await _frame()
	return not g.story.holds(x.when) or g.story.v.b != beat


## The man to deal with now: about to strike, or with his hands on one of ours close by. INF when there is none.
func _threat() -> Vector2:
	var best := Vector2.INF
	for m in g.danger.men:
		var d: float = m.p.position.distance_to(g.me.position)
		var ours: bool = m.mode == "hold" and m.target != null and is_instance_valid(m.target) and (m.target.row.get("follow", false) or not g.story.open_things().filter(func(x): return x.get("actor", "") == m.target.id).is_empty())
		if (ours and d < 130.0 or m.mode in ["go", "wind"] and d < 27.0) and d < best.distance_to(g.me.position): best = m.p.position
	return best


func _pictures() -> void:
	if shots == "": return
	var b: String = g.story.v.b
	var here := func(p): return p.position.distance_to(g.me.position) < 200.0
	await _burst_shot("13b-held", b == "flight" and g.danger.men.any(func(m): return m.mode == "hold" and here.call(m.p) and m.t < 1.4))
	await _burst_shot("13c-companions", b == "flight" and g.world.followers().size() >= 2 and clock - entered > 20.0)
	await _burst_shot("13d-late", b == "flight" and clock - entered > 60.0)
	await _burst_shot("14b-company", b == "wood" and g.world.followers().size() >= 2 and g.me.position.x > 300.0)
	await _burst_shot("16-captives", b == "wood" and g.me.position.distance_to(Vector2(1390, 820)) < 150.0)
	await _burst_shot("16b-untying", b == "wood" and g._held > 0.4 and g._near.get("label", "") == "n_free")
	await _burst_shot("18b-smothered", b == "torches" and g.story.v.has("smothered"))
