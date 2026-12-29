class_name Story
extends RefCounted
## What has happened, and what may happen next. Everything the prologue remembers is one flat dictionary of facts (`v`), and
## everything else is data: a beat ends when its `goal` holds, a thing can be used while its `when` holds, a line is said if
## its condition holds. No nodes, no clock, no chance: the same choices give the same story.
##   conditions:  "fact"  "!fact"  "fact=word"  "fact>=2"  "fact<2"     (all must hold)
##   effects:     "fact"  "!fact"  "fact=word"  "fact+1"

const DIR := "res://data/"
const VERSION := 1

var beats := {}
var things := []
var actors := {}
var guards := []
var people := {}
var dialogue := {}
var maps := {}
var words := {}
var v := {}           ## the facts; "b" is the beat and "c" its chapter
var problems: Array[String] = []     ## what is missing or broken in the files; empty when all is well


func _init(dir := DIR, lang := "en") -> void:
	var s: Dictionary = _read(dir + "story.json")
	beats = s.get("beats", {})
	things = s.get("things", [])
	actors = s.get("actors", {})
	guards = s.get("guards", [])
	people = s.get("people", {})
	dialogue = _read(dir + "dialogue.json")
	maps = _read(dir + "maps.json")
	words = _read(dir + "text/en.json")
	if lang != "en" and FileAccess.file_exists(dir + "text/%s.json" % lang):
		words.merge(_read(dir + "text/%s.json" % lang), true)     # a line not translated yet stays in English
	if problems.is_empty():
		problems = check(str(s.get("start", "")))
	if problems.is_empty():
		enter(s.start)


func _read(path: String) -> Dictionary:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not d is Dictionary:
		problems.append(path)
		return {}
	return d


func t(key: String) -> String:
	return str(words.get(key, key))


# ─────────────────────────── facts ───────────────────────────

func holds(conditions: Array) -> bool:
	return conditions.all(_one)


func _one(c: String) -> bool:
	if c.begins_with("!"): return not _one(c.substr(1))
	if ">=" in c: return int(v.get(c.get_slice(">=", 0), 0)) >= int(c.get_slice(">=", 1))
	if "<" in c: return int(v.get(c.get_slice("<", 0), 0)) < int(c.get_slice("<", 1))
	if "=" in c: return str(v.get(c.get_slice("=", 0), "")) == c.get_slice("=", 1)
	return v.has(c)


func apply(effects: Array) -> void:
	for e: String in effects:
		if e.begins_with("!"): v.erase(e.substr(1))
		elif "+" in e: v[e.get_slice("+", 0)] = int(v.get(e.get_slice("+", 0), 0)) + int(e.get_slice("+", 1))
		elif "=" in e:
			var word := e.get_slice("=", 1)
			v[e.get_slice("=", 0)] = int(word) if word.is_valid_int() else word
		else: v[e] = 1


# ─────────────────────────── beats, things, words ───────────────────────────

func beat() -> Dictionary:
	return beats[v.b]


func enter(id: String) -> void:
	v.b = id
	v.c = int(beats[id].chapter)
	apply(beats[id].get("enter", []))


## Moves on when this beat has what it was waiting for. True when it did.
func advance() -> bool:
	if over() or not holds(beat().goal) or not beat().has("next"): return false
	enter(beat().next)
	return true


func over() -> bool:
	return not beat().has("next") and holds(beat().goal)


func open_things() -> Array:
	return things.filter(func(x): return x.map == beat().map and holds(x.when))


## Who is on this map now: the first row that holds for each of them.
func cast() -> Dictionary:
	var out := {}
	for a in actors.get(beat().map, []):
		if not out.has(a.id) and holds(a.when): out[a.id] = a
	return out


## The lines of a dialogue that are said as things stand: [who, text].
func lines(id: String) -> Array:
	var out := []
	var all: Array = dialogue[id].lines
	for i in all.size():
		if all[i].size() < 2 or holds(all[i][1]): out.append([all[i][0], t("%s.%d" % [id, i])])
	return out


func choices(id: String) -> Array:
	return dialogue[id].get("choices", [])


# ─────────────────────────── saving ───────────────────────────

func to_save() -> Dictionary:
	return {"format": "sentinel.prologue.save", "version": VERSION, "facts": v.duplicate()}


## Takes up a saved story. False, and nothing changed, when it is not one this version can go on from.
func from_save(d: Variant) -> bool:
	if not d is Dictionary or d.get("format") != "sentinel.prologue.save" or int(d.get("version", 0)) != VERSION: return false
	var f: Variant = d.get("facts")
	if not f is Dictionary or not beats.has(f.get("b", "")): return false
	for k in f:
		if not (f[k] is String or f[k] is int or f[k] is float): return false
	var facts := {}
	for k in f: facts[str(k)] = int(f[k]) if f[k] is float else f[k]
	var was := v
	v = facts
	v.c = int(beats[v.b].chapter)
	if not _reaches(): 
		v = was
		return false
	return true


## Can this beat still be finished from here? Facts edited by hand can leave it with nothing to do.
func _reaches() -> bool:
	var kept := v.duplicate()
	for i in 24:
		if holds(beat().goal): break
		for x in open_things():
			if x.has("say") and not choices(x.say).is_empty(): apply(choices(x.say)[0].do)
			apply(x.get("do", []))
			if holds(beat().goal): break
	var ok := holds(beat().goal)
	v = kept
	return ok


# ─────────────────────────── what a campaign would receive ───────────────────────────

## docs/integration-contract.md. Plain facts and people; the campaign decides what they are worth.
func outcome() -> Dictionary:
	var bond := func(who: String) -> Array:
		var out := []
		if v.get("grain", "") == who: out.append("fed_in_hunger")
		if who == "cumelius" and v.has("saved_cumelius"): out.append("carried_from_the_plain")
		if who == "cumelius" and v.has("late"): out.append("left_on_the_plain")
		return out
	return {"format": "sentinel.prologue.outcome", "version": VERSION, "date": "147 BC, August",
		"company": {"men": 13, "leader": "viriato", "known": [
			{"id": "cumelius", "origin": "fictional", "suggested_archetype": "fundeiro", "old_wound": "leg", "wound_healed_clean": v.has("herbs") and not v.has("late"), "bonds": bond.call("cumelius")}]},
		"followers": [{"id": "camira", "origin": "fictional", "bonds": bond.call("camira")}, {"id": "apano", "origin": "fictional", "bonds": ["carried_from_the_plain"]}],
		"stores": {"grain": "a little", "note": "The campaign's own opening amounts stand. The prologue gives no numbers."},
		"memory": {"voice": v.get("voice", ""), "vow": v.get("vow", ""), "share": v.get("share", ""), "truth": v.get("truth", ""), "door": v.get("door", ""),
			"others_helped": int(v.get("helped", 0)), "answered_the_voice": v.has("man_met")}}


# ─────────────────────────── the files themselves ───────────────────────────

## Everything a story file can get wrong that would leave a player stuck or a text empty.
func check(start: String) -> Array[String]:
	var bad: Array[String] = []
	var made := {"b": 1, "c": 1}
	var effects := []
	for id in beats: effects.append_array(beats[id].get("enter", []))
	for x in things: effects.append_array(x.get("do", []))
	for id in dialogue:
		for c in dialogue[id].get("choices", []):
			effects.append_array(c.do)
			for n in c.get("then", []): if not dialogue.has(n): bad.append("choice %s.%s leads to no dialogue %s" % [id, c.id, n])
			if not words.has("%s.choice.%s" % [id, c.id]): bad.append("no text for choice %s.%s" % [id, c.id])
		for i in dialogue[id].lines.size():
			if not words.has("%s.%d" % [id, i]): bad.append("no text for %s.%d" % [id, i])
			var who: String = dialogue[id].lines[i][0]
			if who != "" and not words.has("name." + who): bad.append("no name for " + who)
	for e: String in effects: made[e.lstrip("!").get_slice("=", 0).get_slice("+", 0)] = 1
	var known := func(conds: Array, where: String) -> void:
		for c: String in conds:
			var k := c.lstrip("!").get_slice(">=", 0).get_slice("<", 0).get_slice("=", 0)
			if not made.has(k): bad.append("%s waits for %s, which nothing gives" % [where, k])
	if not beats.has(start): bad.append("no first beat " + start)
	var seen := {}
	var at := start
	while beats.has(at) and not seen.has(at):
		seen[at] = 1
		at = beats[at].get("next", "")
	if at != "": bad.append("the beats lead to %s, which is missing or already past" % at)
	for id in beats:
		var b: Dictionary = beats[id]
		if not seen.has(id): bad.append("no beat leads to " + id)
		if not maps.has(b.map): bad.append("%s has no map %s" % [id, b.map])
		if not words.has(b.objective): bad.append("no text for " + b.objective)
		if b.has("say") and not dialogue.has(b.say): bad.append("%s says nothing called %s" % [id, b.say])
		known.call(b.goal, "beat " + id)
	for x in things:
		known.call(x.when, "thing " + x.id)
		if x.has("say") and not dialogue.has(x.say): bad.append("%s says nothing called %s" % [x.id, x.say])
		if not words.has("do." + x.id): bad.append("no text for do." + x.id)
		if x.has("actor") and not actors.get(x.map, []).any(func(a): return a.id == x.actor): bad.append("%s speaks to %s, who is never on %s" % [x.id, x.actor, x.map])
	for m in actors:
		for a in actors[m]:
			known.call(a.when, "actor " + a.id)
			if not a.has("role") and not people.has(a.id): bad.append("nobody knows what %s looks like" % a.id)
	return bad
