class_name Story
extends RefCounted
## What has happened, and what may happen next. Everything the prologue remembers is one flat dictionary of facts (`v`), and
## everything else is data: a beat ends when its `goal` holds, a thing can be used while its `when` holds, a line is said if
## its condition holds. No nodes, no clock, no chance: the same choices give the same story.
##   conditions:  "fact"  "!fact"  "fact=word"  "fact>=2"  "fact<2"     (all must hold)
##   effects:     "fact"  "!fact"  "fact=word"  "fact+1"  "@name" (a rule written here: @plain, @treat.ID, @night, @years)
## People who can be lost have three kinds of facts: ID (with, taken, dead, fled, late, or nothing yet), hp.ID, and what happened to
## them. A thing with "each" stands for one thing for every person it names; * in it is the person.

const DIR := "res://data/"
const VERSION := 2
const AT_THE_FIRE := 2       ## how many of those taken on the plain can still be reached that night, besides Cilea
const FATES := ["with", "taken", "dead", "fled", "late"]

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
	things = _each(things)
	if problems.is_empty():
		problems = check(str(s.get("start", "")))
	if problems.is_empty():
		for id in people: if people[id].has("hp"): v["hp." + id] = int(people[id].hp)
		enter(s.start)


## One thing for each person a line of the file stands for.
func _each(from: Array) -> Array:
	var out := []
	for x in from:
		if not x.has("each"):
			out.append(x)
			continue
		var text := JSON.stringify(x)
		for id in x.each:
			var one: Dictionary = JSON.parse_string(text.replace("*", id))
			one.id = "%s.%s" % [x.id, id]
			one.label = x.id
			one.who = id
			if x.has("spots"): one.at = x.spots[x.each.find(id)]
			out.append(one)
	return out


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
		if e.begins_with("@"): _rule(e.substr(1))
		elif e.begins_with("!"): v.erase(e.substr(1))
		elif "+" in e: v[e.get_slice("+", 0)] = int(v.get(e.get_slice("+", 0), 0)) + int(e.get_slice("+", 1))
		elif "=" in e:
			var word := e.get_slice("=", 1)
			v[e.get_slice("=", 0)] = int(word) if word.is_valid_int() else word
		else: v[e] = 1


# ─────────────────────────── beats, things, words ───────────────────────────

func beat() -> Dictionary:
	return beats[v.b]


## A beat with "only" is passed over when that does not hold.
func enter(id: String) -> void:
	if beats[id].has("only") and beats[id].has("next") and not holds(beats[id].only): return enter(beats[id].next)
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


# ─────────────────────────── people who can be lost ───────────────────────────

func survivors() -> Array:
	return people.keys().filter(func(id): return people[id].has("hp") and id != "viriato")


## What somebody is called: not everyone has given a name.
func called(id: String) -> String:
	return t("name.%s.unknown" % id) if words.has("name.%s.unknown" % id) and not v.has("met." + id) else t("name." + id)


func fate(id: String) -> String:
	return str(v.get(id, ""))


func with() -> Array:
	return survivors().filter(func(id): return fate(id) == "with")


func hp(id: String) -> int:
	return int(v.get("hp." + id, 0))


func whole(id: String) -> int:
	return int(people[id].hp)


## A wound. A child is never killed: whoever would have died of it is taken instead. True when it was the last one.
func hurt(id: String) -> bool:
	v["hp." + id] = maxi(0, hp(id) - 1)
	if hp(id) > 0: return false
	if id == "viriato": return true
	if people[id].has("child"):
		v["hp." + id] = 1
		take(id)
	else: v[id] = "dead"
	return true


## In the soldiers' hands. Who is taken in the wood is brought to the fire there.
func take(id: String) -> void:
	v[id] = "taken"
	v.taken_n = int(v.get("taken_n", 0)) + 1
	v["order." + id] = v.taken_n
	if beat().map == "wood": v["camp." + id] = 1


## The one in the worst state, the first named of them if several are.
func weakest(from: Array) -> String:
	var worst := ""
	for id in from: if worst == "" or hp(id) < hp(worst): worst = id
	return worst


func _rule(name: String) -> void:
	match name.get_slice(".", 0):
		"plain":     # who was not brought away, and got no answer from the soldiers, gets it now
			for id in survivors():
				if fate(id) == "" and people[id].has("left"):
					v[id] = people[id].left
					if people[id].has("left_if") and holds(people[id].left_if[0]): v[id] = people[id].left_if[1]
					if v[id] == "taken": take(id)
			# the first of them have been marched away by night; the last are still in the wood, and with them a girl who would not walk
			var held := survivors().filter(func(id): return fate(id) == "taken" and id != "cilea")
			held.sort_custom(func(a, b): return int(v["order." + a]) > int(v["order." + b]))
			for id in held.slice(0, AT_THE_FIRE): v["camp." + id] = 1
			if fate("cilea") == "taken": v["camp.cilea"] = 1
		"treat":
			var id := name.get_slice(".", 1)
			v.care = int(v.get("care", 0)) - 1
			v["tended." + id] = 1
			v["hp." + id] = mini(whole(id), hp(id) + 1)
		"care":      # hands and herbs for so many wounds; bread for so many mouths
			v.care = 1 + int(fate("camira") == "with") + int(v.has("herbs")) + int(v.get("grain", "") == "camira")
			v.erase("short")
			if v.get("grain", "") == "hand": v.grain = "kept"
			if int(v.get("food", 0)) * 3 + 3 * int(v.get("grain", "") == "kept") < with().size() + 1: v.short = 1
		"night": _night()
		"years":
			for id in with() + ["viriato"]:
				if hp(id) < whole(id): v["scar." + id] = 1
				v["hp." + id] = whole(id)


## What the first night does. Hunger and cold come to one person each, never the last of anybody's strength; a grave wound that
## nobody saw to is what kills.
func _night() -> void:
	var here := with()
	var dying := here.filter(func(id): return hp(id) == 1 and not v.has("tended." + id) and not people[id].has("child"))
	if v.has("short"):
		var goes := {"equal": weakest(here), "weak": _strongest(here), "self": "viriato"}
		var id: String = goes.get(v.get("share", "equal"), "viriato")
		if id != "" and hp(id) > 1:
			v["hp." + id] = hp(id) - 1
			v["hungry." + id] = 1
	if v.get("fire", "") != "small" and not v.has("blankets") and not here.is_empty():
		var id := weakest(here.filter(func(i): return hp(i) > 1))
		if id != "":
			v["hp." + id] = hp(id) - 1
			v["cold." + id] = 1
	for id in dying:
		v[id] = "dead"
		v["night." + id] = 1


func _strongest(from: Array) -> String:
	var best := ""
	for id in from: if best == "" or hp(id) > hp(best): best = id
	return best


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
		if holds(beat().goal) or beat().get("by", "") == "danger": break
		for x in open_things():
			if x.has("say") and not choices(x.say).is_empty(): apply(choices(x.say)[0].do)
			apply(x.get("do", []))
			if holds(beat().goal): break
	var ok: bool = holds(beat().goal) or beat().get("by", "") == "danger"     # the soldiers end that one themselves
	v = kept
	return ok


# ─────────────────────────── what a campaign would receive ───────────────────────────

## docs/architecture.md, "The handoff". Who came through, in what state, and what is remembered. Plain facts: no amounts of food,
## silver or experience, because the campaign decides what they are worth.
func outcome() -> Dictionary:
	var folk := []
	for id in survivors():
		var p: Dictionary = people[id]
		var f := fate(id)
		folk.append({"id": id, "name": t("name." + id), "origin": "fictional", "fate": {"with": "alive", "late": "alive", "fled": "alive_elsewhere", "taken": "taken_captive", "": "never_met"}.get(f, "dead"),
			"skill": p.get("skill", ""), "old_wound": v.has("scar." + id), "bonds": bonds(id), "in_147": p.get("later", "") if f == "with" else ("contact" if f == "fled" else "")})
	var gear := []
	for k in ["knife", "rope", "blankets"]: if v.has(k): gear.append(k)
	if v.has("sling_kept") and fate("cumelius") == "with": gear.append("sling")
	if fate("tongius") == "with": gear.append("axe")
	gear.append("falcata")
	return {"format": "sentinel.prologue.outcome", "version": VERSION, "from": "150 BC", "date": "147 BC, August", "historical": ["viriato"],
		"viriato": {"old_wound": v.has("scar.viriato"), "times_struck_down": int(v.get("fell", 0))},
		"people": folk, "equipment": gear,
		"stores": {"ate_well": not v.has("short"), "note": "The campaign's own opening amounts stand. The prologue gives no numbers."},
		"strangers_who_got_out": int(v.get("others", 0)), "strangers_untied": v.has("strangers_free"),
		"decisions": {"grain": v.get("grain", "kept"), "voice": v.get("voice", ""), "knife": "hidden" if v.has("knife") else "given_up", "fire": v.get("fire", ""), "share": v.get("share", "enough"), "vow": v.get("vow", "")},
		"flags": {"sisters_together": fate("tritia") == "with" and fate("cilea") == "with", "boy_and_grandmother": fate("apano") == "with" and fate("sunua") == "with", "captives_seen": v.has("camp_seen"), "captives_left": v.has("camp_seen") and survivors().any(func(id): return fate(id) == "taken"), "heard_of_rome": true}}


## What there is between them and Viriato, in words a campaign can use.
func bonds(id: String) -> Array:
	var out := []
	for k in [["grain=" + id, "fed_in_hunger"], ["helped." + id, "helped_before"], ["from_plain." + id, "brought_from_the_plain"], ["freed." + id, "untied_in_the_wood"], ["tended." + id, "wound_seen_to"], ["pulled." + id, "pulled_from_their_hands"]]:
		if holds([k[0]]): out.append(k[1])
	if v.has("took." + id): out.append("taken_while_helping_him")
	elif fate(id) in ["taken", "dead"] and v.has("met." + id) and not v.has("from_plain." + id): out.append("not_reached")
	return out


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
	for id in people:      # given by the rules above and by the soldiers
		for k in ["%s", "hp.%s", "tended.%s", "night.%s", "cold.%s", "hungry.%s", "scar.%s", "pulled.%s", "camp.%s"]: made[k % id] = 1
	for k in ["others", "fell", "torches_gone", "short", "care"]: made[k] = 1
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
		known.call(b.goal + b.get("only", []), "beat " + id)
	for x in things:
		known.call(x.when, "thing " + x.id)
		if x.has("say") and not dialogue.has(x.say): bad.append("%s says nothing called %s" % [x.id, x.say])
		if not words.has("do." + x.get("label", x.id)): bad.append("no text for do." + x.get("label", x.id))
		if x.has("bark") and not words.has("bark." + x.bark): bad.append("no text for bark." + x.bark)
		if x.has("actor") and not actors.get(x.map, []).any(func(a): return a.id == x.actor): bad.append("%s speaks to %s, who is never on %s" % [x.id, x.actor, x.map])
	for m in actors:
		for a in actors[m]:
			known.call(a.when, "actor " + a.id)
			if not a.has("role") and not people.has(a.id): bad.append("nobody knows what %s looks like" % a.id)
			for k in [a.get("hail", ""), a.get("call", "")]: if k != "" and not words.has("bark." + k): bad.append("no text for bark." + k)
	return bad
