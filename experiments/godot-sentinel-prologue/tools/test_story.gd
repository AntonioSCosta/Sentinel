extends SceneTree
## The story without a screen: its files, its rules, every way through it, and what it does with files and saves that are wrong.
##   godot --headless --path . -s res://tools/test_story.gd

const TMP := "user://broken/"
var fails := 0
var count := 0


func ok(yes: bool, what: String) -> void:
	count += 1
	if not yes:
		fails += 1
		print("  FAIL ", what)


func _initialize() -> void:
	_files()
	_rules()
	_every_way()
	_no_false_promise()
	_saves()
	_broken_files()
	_languages()
	_watch()
	print("test_story: %d checks, %d failed" % [count, fails])
	quit(1 if fails else 0)


func _files() -> void:
	var s := Story.new()
	ok(s.problems.is_empty(), "the story files are whole: %s" % [s.problems])
	ok(s.v.b == "meet" and s.v.c == 1, "it begins before the betrayal")
	var chapters := {}
	for b in s.beats.values(): chapters[int(b.chapter)] = 1
	ok(chapters.size() == 5, "five chapters")
	for k in s.words: ok(str(s.words[k]).strip_edges() != "" or k.begins_with("card."), "text for " + k)
	for p in s.people.values(): ok(p.role in Person.CIVIL or p.role in Person.ARMED, "a figure for " + p.role)
	for m in s.maps:
		for p in s.maps[m].props: ok(p[0] in ["carroca", "estandarte"] or ResourceLoader.exists("res://assets/%s.png" % p[0]), "a picture for " + p[0])


func _rules() -> void:
	var s := Story.new()
	s.apply(["a", "n+1", "n+1", "w=x", "year=2"])
	ok(s.holds(["a", "n>=2", "!n>=3", "n<3", "w=x", "!w=y", "!gone", "year>=2"]), "conditions")
	s.apply(["!a", "!n"])
	ok(s.holds(["!a", "n<1"]), "taking back")
	ok(not s.advance(), "a beat does not end before its goal")


## 300 players who do whatever they please. None of them may ever have nothing to do, and between them they see everything.
func _every_way() -> void:
	var used := {}
	var said := {}
	var chosen := {}
	var ends := {}
	for seed in 300:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		var s := Story.new()
		var steps := 0
		while not s.over() and steps < 400:
			steps += 1
			if s.beat().has("say"): for l in s.lines(s.beat().say): said[l[1]] = 1
			var open := s.open_things()
			if open.is_empty():
				ok(false, "seed %d has nothing to do in %s: %s" % [seed, s.v.b, s.v])
				break
			var x: Dictionary = open[rng.randi() % open.size()]
			used[x.id] = 1
			if x.has("actor"): ok(s.cast().has(x.actor), "%s is there to be spoken to in %s" % [x.actor, s.v.b])
			var ids: Array = [x.say] if x.has("say") else []
			while not ids.is_empty():
				var id: String = ids.pop_front()
				for l in s.lines(id): said[l[1]] = 1
				if not s.choices(id).is_empty():
					var c: Dictionary = s.choices(id)[rng.randi() % s.choices(id).size()]
					chosen[id + c.id] = 1
					s.apply(c.do)
					ids = c.get("then", []) + ids
			s.apply(x.get("do", []))
			s.advance()
		if not s.over(): ok(false, "seed %d did not reach the end: %s" % [seed, s.v])
		ends[JSON.stringify(s.outcome().memory)] = 1
	ok(true, "300 ways through")
	var s := Story.new()
	for x in s.things: ok(used.has(x.id), "somebody can do " + x.id)
	for id in s.dialogue:
		for i in s.dialogue[id].lines.size(): ok(said.has(s.t("%s.%d" % [id, i])), "somebody hears %s.%d" % [id, i])
		for c in s.choices(id): ok(chosen.has(id + c.id), "somebody answers %s.%s" % [id, c.id])
	ok(ends.size() > 100, "what is remembered differs (%d endings of the memory)" % ends.size())


## Whatever is said at the council, the same beats follow: the player shapes a person, not the event.
func _no_false_promise() -> void:
	for voice in ["hunger", "caution", "together"]:
		var s := Story.new()
		s.enter("council")
		for c in s.choices("council"): if c.id == voice: s.apply(c.do)
		ok(s.advance() and s.v.b == "evening", "after '%s' comes the same evening" % voice)
	var s := Story.new()
	s.enter("w1")
	ok(s.v.year == 1 and not s.v.has("with_apano"), "the first winter comes after the plain, not on the same day")
	s.enter("w3")
	ok(s.v.year == 3, "three winters before the campaign")
	ok(s.outcome().company.men == 13, "thirteen, as the campaign begins")


func _saves() -> void:
	var s := Story.new()
	s.apply(["met_boy"])
	s.advance()
	var text := JSON.stringify(s.to_save())
	var b := Story.new()
	ok(b.from_save(JSON.parse_string(text)) and b.v == s.v, "a save comes back the same")
	var before := b.v.duplicate()
	for bad in [null, [], "x", {}, {"format": "other", "version": 1, "facts": {"b": "meet"}}, {"format": "sentinel.prologue.save", "version": 99, "facts": {"b": "meet"}},
		{"format": "sentinel.prologue.save", "version": 1, "facts": {"b": "nowhere"}}, {"format": "sentinel.prologue.save", "version": 1, "facts": {"b": "meet", "x": []}},
		{"format": "sentinel.prologue.save", "version": 1, "facts": {"b": "council", "voice": "hunger"}},
		{"format": "sentinel.prologue.save", "version": 1, "facts": {"b": "stones", "st1": 1, "st2": 1, "st3": 1}}]:
		ok(not b.from_save(bad) and b.v == before, "refused, and nothing changed: %s" % [bad])
	for id in s.beats:
		var c := Story.new()
		c.enter(id)
		ok(Story.new().from_save(c.to_save()), "one can go on from " + id)


func _copy() -> void:
	DirAccess.make_dir_recursive_absolute(TMP + "text")
	for f in ["story.json", "dialogue.json", "maps.json", "text/en.json"]: _put(f, FileAccess.get_file_as_string("res://data/" + f))


func _put(f: String, text: String) -> void:
	var h := FileAccess.open(TMP + f, FileAccess.WRITE)
	h.store_string(text)


func _broken_files() -> void:
	for f in ["story.json", "dialogue.json", "maps.json", "text/en.json"]:
		_copy()
		DirAccess.remove_absolute(TMP + f)
		var s := Story.new(TMP)
		ok(s.problems.any(func(p): return f in p), "a missing %s is named" % f)
	for broken in [["story.json", '"council_done"\n', '"council_dome"\n'], ["story.json", '"next": "council"', '"next": "nowhere"'], ["story.json", '"next": "council"', '"next": "meet"'], ["story.json", '"say": "ewe"', '"say": "owl"'], ["dialogue.json", '"council_end"', '"council_and"'], ["text/en.json", '"obj.meet"', '"obj.mate"']]:
		_copy()
		var was := FileAccess.get_file_as_string(TMP + broken[0])
		var now: String = was.replace(broken[1].strip_edges(), broken[2].strip_edges()) if broken[0] != "story.json" or "next" in broken[1] or "say" in broken[1] else was.replace('"goal": ["council_done"]', '"goal": ["council_dome"]')
		ok(now != was, "the test did break " + broken[1])
		_put(broken[0], now)
		ok(not Story.new(TMP).problems.is_empty(), "noticed: %s" % [broken[2]])


func _languages() -> void:
	_copy()
	_put("text/es.json", '{"title.sub": "La promesa"}')
	var s := Story.new(TMP, "es")
	ok(s.t("title.sub") == "La promesa", "a translated line is used")
	ok(s.t("obj.meet") == Story.new().t("obj.meet"), "a line not translated yet stays in English")
	for f in ["eb-garamond-latin-400-normal", "cinzel-latin-700-normal"]:
		var font: Font = load("res://assets/%s.woff2" % f)
		for c in "ãõâêôáéíóúàçñü¿¡ÃÕÇÑÁÉ“”«»–": ok(font.has_char(c.unicode_at(0)), "%s can write %s" % [f, c])
	ok(Story.new(TMP, "xx").problems.is_empty(), "an unknown language is no problem")


func _watch() -> void:
	var o := Vector2.ZERO
	ok(Watch.sees(o, Vector2.RIGHT, 90, Vector2(70, 0), false), "seen in front")
	ok(not Watch.sees(o, Vector2.RIGHT, 90, Vector2(-70, 0), false), "not seen behind")
	ok(not Watch.sees(o, Vector2.RIGHT, 90, Vector2(120, 0), false), "not seen from afar")
	ok(not Watch.sees(o, Vector2.RIGHT, 90, Vector2(40, 0), true), "not seen in a thicket")
	ok(Watch.sees(o, Vector2.RIGHT, 90, Vector2(-20, 0), false), "heard up close")
	ok(Watch.CHASE < Prologue.RUN * 0.9, "one can outrun them, even holding up Cumelius")
