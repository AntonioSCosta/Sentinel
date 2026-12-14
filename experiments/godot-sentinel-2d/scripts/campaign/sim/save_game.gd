class_name SaveGame
extends RefCounted
## Versioned save: {format, version, state}. The whole world is plain data (including the RNG state, revision,
## pending encounter and receipts), so loading restores it exactly and never re-applies a result.
## Version 2 is the V3 world (80x52 km, places, location visits, fatigue). Version 1 saves (V0.3 and V2 builds) load
## through an explicit migration (WorldUpgrade.to_v3); the file on disk is never rewritten until the player saves.

const FORMAT := "sentinel.world.save"
const VERSION := 2
const OLDEST := 1

static var _default_ctx: SimContext = null   ## the shipped data, read once, for loads that do not pass a context
const REQUIRED := ["seed", "rng", "revision", "hours", "ticks", "weather", "company", "settlements", "forts", "romans",
	"rome", "intel", "encounter", "chronicle"]


static func serialize(state: Dictionary) -> String:
	return JSON.stringify({"format": FORMAT, "version": VERSION, "state": state}, "", true, true)


## Parses, migrates and validates a save. Returns {ok, state, why, from_version}. `ctx` is the world the save is
## loaded into (the default data when omitted).
static func deserialize(text: String, ctx: SimContext = null) -> Dictionary:
	var data: Variant = JSON.parse_string(text)
	if not (data is Dictionary) or data.get("format") != FORMAT:
		return {"ok": false, "why": "format"}
	var version := int(data.get("version", 0))
	if version < OLDEST or version > VERSION:
		return {"ok": false, "why": "version"}
	var state: Variant = data.get("state")
	if not (state is Dictionary):
		return {"ok": false, "why": "state"}
	for k in REQUIRED:
		if not state.has(k):
			return {"ok": false, "why": "missing:" + k}
	state = normalize(state)
	Exploration.upgrade(state)   # V2 fields are optional: a V0.3 save loads with their defaults
	if ctx == null:
		if _default_ctx == null:
			_default_ctx = SimContext.load_from()
		ctx = _default_ctx
	WorldUpgrade.to_v3(state, ctx)   # version 1 → 2; a no-op on version 2
	var why := _check(state)
	if why != "":
		return {"ok": false, "why": why}
	return {"ok": true, "state": state, "why": "", "from_version": version}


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


## Crash-safe write: the new save goes to `<path>.tmp`, is read back and validated, the previous good save becomes
## `<path>.bak`, and only then does the new one take the name. A crash at any point leaves a loadable save.
static func write(path: String, state: Dictionary) -> bool:
	var tmp := path + ".tmp"
	var text := serialize(state)
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	if not deserialize(FileAccess.get_file_as_string(tmp)).ok:
		DirAccess.remove_absolute(tmp)
		return false
	if FileAccess.file_exists(path):
		DirAccess.rename_absolute(path, path + ".bak")
	return DirAccess.rename_absolute(tmp, path) == OK


## Reads `path`; if it is missing or corrupt, falls back to the previous good save (`<path>.bak`).
static func read(path: String) -> Dictionary:
	var r := _read_one(path)
	if r.ok:
		return r
	var b := _read_one(path + ".bak")
	if b.ok:
		b["recovered"] = true
		return b
	return r


static func _read_one(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "why": "no_file"}
	return deserialize(FileAccess.get_file_as_string(path))
