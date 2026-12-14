class_name SaveGame
extends RefCounted
## Versioned save: {format, version, state}. The whole world is plain data (including the RNG state, revision,
## pending encounter and receipts), so loading restores it exactly and never re-applies a result.

const FORMAT := "sentinel.world.save"
const VERSION := 1
const REQUIRED := ["seed", "rng", "revision", "hours", "ticks", "weather", "company", "settlements", "forts", "romans",
	"rome", "intel", "encounter", "chronicle"]


static func serialize(state: Dictionary) -> String:
	return JSON.stringify({"format": FORMAT, "version": VERSION, "state": state}, "", true, true)


## Parses and validates a save. Returns {ok, state, why}.
static func deserialize(text: String) -> Dictionary:
	var data: Variant = JSON.parse_string(text)
	if not (data is Dictionary) or data.get("format") != FORMAT:
		return {"ok": false, "why": "format"}
	if int(data.get("version", 0)) != VERSION:
		return {"ok": false, "why": "version"}
	var state: Variant = data.get("state")
	if not (state is Dictionary):
		return {"ok": false, "why": "state"}
	for k in REQUIRED:
		if not state.has(k):
			return {"ok": false, "why": "missing:" + k}
	state = normalize(state)
	var why := _check(state)
	if why != "":
		return {"ok": false, "why": why}
	return {"ok": true, "state": state, "why": ""}


## JSON reads every number as float: integral values become ints again so counters and ids behave as before saving.
static func normalize(v: Variant) -> Variant:
	if v is float and v == floorf(v) and absf(v) < 9.0e15:
		return int(v)
	if v is Array:
		var out := []
		for x in v:
			out.append(normalize(x))
		return out
	if v is Dictionary:
		var out := {}
		for k in v:
			out[k] = normalize(v[k])
		return out
	return v


## Structural checks: unique ids, counts not negative, equipped items exist and are carried once.
static func _check(state: Dictionary) -> String:
	var c: Dictionary = state.company
	var ids := {}
	for w in c.warriors:
		if ids.has(w.id):
			return "duplicate_warrior:" + str(w.id)
		ids[w.id] = true
		if float(w.health) < 0.0 or float(w.health) > 100.0:
			return "health:" + str(w.id)
	var items := {}
	for it in c.items:
		if items.has(it.id):
			return "duplicate_item:" + str(it.id)
		items[it.id] = true
	var carried := {}
	for w in c.warriors:
		for slot in w.equipment:
			var id: String = str(w.equipment[slot])
			if id == "":
				continue
			if not items.has(id) or carried.has(id):
				return "equipment:" + id
			carried[id] = true
	if float(c.food) < 0.0 or int(c.silver) < 0:
		return "resources"
	var rids := {}
	for p in state.romans:
		if rids.has(p.id) or int(p.men) < 0:
			return "roman:" + str(p.id)
		rids[p.id] = true
	var pending: Variant = state.encounter.pending
	if pending != null and state.encounter.receipts.has(pending.encounter_id):
		return "pending_already_applied"
	return ""


static func write(path: String, state: Dictionary) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(serialize(state))
	return true


static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "why": "no_file"}
	return deserialize(FileAccess.get_file_as_string(path))
