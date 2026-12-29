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
	_choices_matter()
	_people()
	_night()
	_handoff()
	_saves()
	_broken_files()
	_languages()
	print("test_story: %d checks, %d failed" % [count, fails])
	quit(1 if fails else 0)


func _files() -> void:
	var s := Story.new()
	ok(s.problems.is_empty(), "the story files are whole: %s" % [s.problems])
	ok(s.v.b == "morning" and s.v.c == 1, "it begins before the betrayal")
	var chapters := {}
	for b in s.beats.values(): chapters[int(b.chapter)] = 1
	ok(chapters.size() == 5, "five chapters")
	for k in s.words: ok(str(s.words[k]).strip_edges() != "" or k.begins_with("card."), "text for " + k)
	for p in s.people.values(): ok(p.role in Person.CIVIL or p.role in Person.ARMED, "a figure for " + p.role)
	for m in s.maps:
		for p in s.maps[m].props: ok(p[0] in ["carroca", "estandarte"] or ResourceLoader.exists("res://assets/%s.png" % p[0]), "a picture for " + p[0])
	ok(s.survivors().size() == 9, "nine people who can be lost")
	for id in s.survivors():
		ok(s.words.has("later." + id), "what %s is in 147" % id)
		for k in ["call.", "held.", "stone."]: ok(s.words.has("bark." + k + id), "words for %s%s" % [k, id])


func _rules() -> void:
	var s := Story.new()
	s.apply(["a", "n+1", "n+1", "w=x", "year=2"])
	ok(s.holds(["a", "n>=2", "!n>=3", "n<3", "w=x", "!w=y", "!gone", "year>=2"]), "conditions")
	s.apply(["!a", "!n"])
	ok(s.holds(["!a", "n<1"]), "taking back")
	ok(not s.advance(), "a beat does not end before its goal")


## What the soldiers may do to anybody in a beat, at random: wounds, death, capture, and a man let go again.
func _soldiers(s: Story, rng: RandomNumberGenerator) -> void:
	for id in s.survivors():
		var on_plain: bool = s.v.b == "flight" and s.fate(id) == "" and s.people[id].has("left")
		if rng.randf() > 0.08: continue
		if on_plain:
			if s.people[id].get("skill", "") == "axe": s.v[id] = "dead"
			else: s.take(id)
		elif s.fate(id) == "with": s.hurt(id)
	if rng.randf() < 0.2: s.hurt("viriato")
	if s.hp("viriato") == 0:
		var line := s.with()
		if not line.is_empty(): s.take(line[0])
		s.v["hp.viriato"] = 2


## 400 players who do whatever they please, with soldiers who do whatever they can. None of them may ever have nothing to do,
## nobody who is dead or taken for good may come back, and between them they see everything.
func _every_way() -> void:
	var used := {}
	var said := {}
	var chosen := {}
	var ends := {}
	var sizes := {}
	for seed in 400:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		var s := Story.new()
		var steps := 0
		var dead := {}
		while not s.over() and steps < 400:
			steps += 1
			if s.v.b in ["flight", "wood", "torches"]: _soldiers(s, rng)
			if s.v.b == "torches" and rng.randf() < 0.5: s.v.torches_gone = 1
			for id in dead: if s.fate(id) != "dead": ok(false, "seed %d: %s came back from the dead in %s" % [seed, id, s.v.b])
			for id in s.survivors():
				if s.fate(id) == "dead": dead[id] = 1
				if s.fate(id) == "with" and (s.hp(id) < 1 or s.hp(id) > s.whole(id)): ok(false, "seed %d: %s has %d strength" % [seed, id, s.hp(id)])
			if s.beat().has("say"): for l in s.lines(s.beat().say): said[l[1]] = 1
			if s.advance(): continue
			var open := s.open_things()
			if open.is_empty():
				if s.beat().get("by", "") == "danger": continue
				ok(false, "seed %d has nothing to do in %s: %s" % [seed, s.v.b, s.v])
				break
			var x: Dictionary = open[rng.randi() % open.size()]
			used[x.id] = 1
			if x.has("actor") and not s.cast().has(x.actor): ok(false, "%s is there to be spoken to in %s" % [x.actor, s.v.b])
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
		ends[" ".join(s.survivors().map(func(id): return s.fate(id)))] = 1
		sizes[s.with().size()] = 1
	ok(true, "400 ways through")
	var s := Story.new()
	for x in s.things: ok(used.has(x.id), "somebody can do " + x.id)
	for id in s.dialogue:
		for i in s.dialogue[id].lines.size(): ok(said.has(s.t("%s.%d" % [id, i])), "somebody hears %s.%d" % [id, i])
		for c in s.choices(id): ok(chosen.has(id + c.id), "somebody answers %s.%s" % [id, c.id])
	ok(ends.size() > 100, "who comes through differs (%d different companies)" % ends.size())
	ok(sizes.has(0) and sizes.keys().max() >= 6, "from nobody at all to most of them: %s" % [sizes.keys()])


## No choice is only a line of talk: each option leaves something that another part of the files, or a rule, asks for.
func _choices_matter() -> void:
	var s := Story.new()
	var source := FileAccess.get_file_as_string("res://scripts/story.gd") + FileAccess.get_file_as_string("res://scripts/danger.gd")
	var asked := []
	for x in s.things: asked.append_array(x.when)
	for m in s.actors.values(): for a in m: asked.append_array(a.when)
	for g in s.guards: asked.append_array(g.when)
	for b in s.beats.values(): asked.append_array(b.get("only", []))
	for m in s.maps.values(): for p in m.props: if p.size() > 3: asked.append_array(p[3])
	var matters := func(fact: String) -> bool: return asked.any(func(c): return c.lstrip("!").get_slice(">=", 0).get_slice("<", 0).get_slice("=", 0) == fact) or ("\"%s\"" % fact) in source
	for id in s.dialogue:
		for c in s.choices(id):
			ok(c.do.any(func(e): return matters.call(e.lstrip("!").get_slice("=", 0).get_slice("+", 0)) and not e.ends_with("_done") and e != "led" and e != "knife_down") or c.id == "give", "%s.%s changes something besides the next line" % [id, c.id])
	for fact in ["sling_kept", "gap_known", "boy_told", "guide_sent", "blankets", "herbs", "rope", "knife"]: ok(matters.call(fact), fact + " is asked for later")


func _at(beat: String, facts := []) -> Story:
	var s := Story.new()
	s.apply(facts)
	s.enter(beat)
	return s


func _people() -> void:
	# who is left behind
	var s := _at("flight", ["apano=with"])
	s.apply(["@plain"])
	ok(s.fate("apano") == "with" and s.fate("sunua") == "dead" and s.fate("doquirus") == "fled" and s.fate("camira") == "with", "the plain settles everybody it had")
	ok(s.fate("talabus") == "", "nobody meets a man from another plain there")
	ok(s.v.has("camp.cilea") and s.survivors().filter(func(id): return s.v.has("camp." + id)).size() <= Story.AT_THE_FIRE + 1, "only the last of the taken are still in the wood")
	s = _at("flight", ["grain=cumelius"])
	s.apply(["@plain"])
	ok(s.fate("cumelius") == "late", "who was given the grain comes after them by himself")
	# wounds
	s = _at("wood", ["cumelius=with", "apano=with", "hp.cumelius=2"])
	ok(not s.hurt("cumelius") and s.hp("cumelius") == 1 and s.fate("cumelius") == "with", "a wound")
	ok(s.hurt("cumelius") and s.fate("cumelius") == "dead", "and a death")
	s.hurt("apano")
	ok(s.hurt("apano") and s.fate("apano") == "taken" and s.v.has("camp.apano"), "the boy is taken, never killed")
	ok(s.hurt("viriato") == false and s.hurt("viriato") == false and s.hurt("viriato") == true and not s.v.has("viriato"), "Viriato goes down on the third")
	# untying
	ok(s.open_things().any(func(x): return x.id == "n_free.apano") and not s.open_things().any(func(x): return x.id == "n_free.cumelius"), "one can untie who is there, not who is dead")
	s.apply(s.things.filter(func(x): return x.id == "n_free.apano")[0].do)
	ok(s.fate("apano") == "with" and not s.open_things().any(func(x): return x.id == "n_free.apano"), "once")
	s = _at("care", ["cumelius=late", "slept"])
	ok(s.open_things().all(func(x): return not x.id.begins_with("c_sleep")), "nobody sleeps while somebody is coming up the hill")


func _night() -> void:
	var s := _at("care", ["sunua=with", "camira=with", "tongius=with", "hp.sunua=1", "fire=small", "food=2"])
	ok(s.v.care == 2 and not s.v.has("short"), "hands for two, and bread enough")
	s.apply(["@night"])
	ok(s.fate("sunua") == "dead" and s.v.has("night.sunua") and s.fate("tongius") == "with", "a grave wound nobody saw to kills by morning")
	s = _at("care", ["sunua=with", "hp.sunua=1", "fire=small", "food=2"])
	s.apply(["@treat.sunua", "@night"])
	ok(s.fate("sunua") == "with" and s.v.care == 0, "seen to, she lives, and that was the only care there was")
	s = _at("care", ["sunua=with", "tongius=with", "tritia=with", "cilea=with", "food=1", "grain=camira", "fire=none", "share=weak"])
	ok(s.v.has("short"), "too many mouths")
	s.apply(["@night"])
	ok(s.hp("tongius") == 3 and s.v.has("hungry.tongius"), "the strongest goes without")
	ok(s.survivors().any(func(id): return s.v.has("cold." + id)), "and without fire or blankets the cold takes something too")
	ok(s.with().size() == 4, "neither hunger nor cold kills by itself")
	for facts in [["fire=small"], ["fire=none", "blankets"]]:
		s = _at("care", ["sunua=with", "food=2"] + facts)
		s.apply(["@night"])
		ok(s.hp("sunua") == 2, "warm with %s" % [facts])
	s = _at("stones", [])
	ok(s.with().is_empty() and not s.open_things().is_empty() and s._reaches(), "one can reach the morning alone")
	var small := _at("shelter", ["fire=small"])
	small.advance()
	var dark := _at("shelter", ["fire=none"])
	dark.advance()
	ok(small.v.b == "torches" and dark.v.b == "care", "only a fire is seen from the stream")


func _handoff() -> void:
	var s := _at("w1", ["apano=with", "cumelius=with", "hp.cumelius=1", "met.cumelius", "from_plain.cumelius", "sunua=dead", "met.sunua", "tritia=taken", "doquirus=fled", "camira=with"])
	ok(s.v.year == 1 and s.hp("cumelius") == 3 and s.v.has("scar.cumelius"), "a year heals the wound and leaves the mark")
	s.enter("w3")
	ok(s.v.year == 3, "three winters before the campaign")
	var o := s.outcome()
	var by := {}
	for p in o.people: by[p.id] = p
	ok(o.version == 2 and o.date == "147 BC, August" and o.people.size() == 9, "everybody is accounted for")
	ok(by.cumelius.fate == "alive" and by.cumelius.old_wound and by.cumelius.in_147 == "warrior" and "brought_from_the_plain" in by.cumelius.bonds, "a warrior, an old wound, a debt")
	ok(by.camira.in_147 == "healer" and by.apano.in_147 == "messenger", "not everybody becomes a fighter")
	ok(by.sunua.fate == "dead" and by.sunua.in_147 == "" and by.tritia.fate == "taken_captive" and by.doquirus.fate == "alive_elsewhere" and by.talabus.fate == "never_met", "the dead, the taken, the ones elsewhere")
	ok(o.people.all(func(p): return p.origin == "fictional") and o.historical == ["viriato"], "who is invented is marked as invented")
	for k in ["equipment", "stores", "decisions", "flags", "strangers_who_got_out", "viriato"]: ok(o.has(k), "the handoff has " + k)
	ok(JSON.parse_string(JSON.stringify(o)) is Dictionary, "and it is plain data")


func _saves() -> void:
	var s := Story.new()
	s.apply(["met.sunua", "met+1", "apano=with", "hp.apano=1"])
	s.advance()
	var text := JSON.stringify(s.to_save())
	var b := Story.new()
	ok(b.from_save(JSON.parse_string(text)) and b.v == s.v, "a save comes back the same")
	var before := b.v.duplicate()
	for bad in [null, [], "x", {}, {"format": "other", "version": 2, "facts": {"b": "morning"}}, {"format": "sentinel.prologue.save", "version": 1, "facts": {"b": "morning"}}, {"format": "sentinel.prologue.save", "version": 99, "facts": {"b": "morning"}},
		{"format": "sentinel.prologue.save", "version": 2, "facts": {"b": "nowhere"}}, {"format": "sentinel.prologue.save", "version": 2, "facts": {"b": "morning", "x": []}},
		{"format": "sentinel.prologue.save", "version": 2, "facts": {"b": "council", "voice": "hunger"}},
		{"format": "sentinel.prologue.save", "version": 2, "facts": {"b": "care", "cumelius": "gone", "short": 1, "share": 0, "cumelius ": 1, "slept": 0, "b ": 1, "x": []}}]:
		ok(not b.from_save(bad) and b.v == before, "refused, and nothing changed: %s" % [bad])
	for id in s.beats:
		var c := Story.new()
		if id == "torches": c.apply(["fire=small"])
		c.enter(id)
		ok(c.v.b == id and Story.new().from_save(c.to_save()), "one can go on from " + id)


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
	for broken in [["story.json", '"council_done"\n', '"council_dome"\n'], ["story.json", '"next": "council"', '"next": "nowhere"'], ["story.json", '"next": "council"', '"next": "morning"'], ["story.json", '"say": "tongius_first"', '"say": "owl"'], ["dialogue.json", '"council_caution"\n', '"council_and"\n'], ["text/en.json", '"obj.morning"', '"obj.mourning"']]:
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
	ok(s.t("obj.morning") == Story.new().t("obj.morning"), "a line not translated yet stays in English")
	for f in ["eb-garamond-latin-400-normal", "cinzel-latin-700-normal"]:
		var font: Font = load("res://assets/%s.woff2" % f)
		for c in "ãõâêôáéíóúàçñü¿¡ÃÕÇÑÁÉ“”«»–": ok(font.has_char(c.unicode_at(0)), "%s can write %s" % [f, c])
	ok(Story.new(TMP, "xx").problems.is_empty(), "an unknown language is no problem")
