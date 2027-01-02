class_name SaveGame
extends RefCounted
## Versioned save: {format, version, state}. The whole world is plain data (including the RNG state, revision,
## pending encounter and receipts), so loading restores it exactly and never re-applies a result.
## Version 4 is the R2-H world (280x256 km); versions 1-3 load through WorldUpgrade.to_v4. Version 3 was the V0.6
## world (160x104 km). Version 2 (the V3 80x52 world) and version 1 (V0.3 and V2 builds, the
## 40x26 valley) load through an explicit migration (WorldUpgrade.to_v3); the file on disk is never rewritten until
## the player saves.

const FORMAT := "sentinel.world.save"
const VERSION := 4
const OLDEST := 1

static var _default_ctx: SimContext = null   ## the shipped data, read once, for loads that do not pass a context
const REQUIRED := ["seed", "rng", "revision", "hours", "ticks", "weather", "company", "settlements", "forts", "romans",
	"rome", "intel", "encounter", "chronicle"]


## `state` is the readable JSON copy. `exact` is the same state as Godot binary (base64): Godot's JSON reader does not
## return every double exactly (about one in eight comes back one ulp off), which made a reloaded campaign drift from
## the one that was saved. A loader without `exact`, or a hand-edited `state`, still loads from the JSON copy.
static func serialize(state: Dictionary) -> String:
	return JSON.stringify({"format": FORMAT, "version": VERSION, "state": state,
		"exact": Marshalls.raw_to_base64(var_to_bytes(normalize(state)))}, "", true, true)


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
	state = _exact_or(state, data.get("exact", ""))
	state = normalize(state)
	for w in state.company.warriors + state.company.get("mending", []):
		Company.complete(w)   # R4 fields, for a company saved before them
		if w.has("at") and not w.has("word"):
			Garrison.note(state, w)   # R5D: saved before anybody kept count of what the company had heard of him
	Exploration.upgrade(state)   # V2 fields are optional: a V0.3 save loads with their defaults
	if ctx == null:
		if _default_ctx == null:
			_default_ctx = SimContext.load_from()
		ctx = _default_ctx
	if state.get("scenario", "r2h") != ctx.scenario:
		return {"ok": false, "why": "scenario"}
	if version < 4:
		WorldUpgrade.to_v4(state, ctx)   # positions and the explored mask move to the R2-H map first
	WorldUpgrade.to_v3(state, ctx)   # then fills what the world lacks; a no-op on a current save
	Outlaws.init(state, ctx)
	Trade.init(state, ctx)
	Resistance.init(state, ctx)
	if not state.intel.has("game"):
		Hunting.read_signs(state, ctx)     # R6A: a campaign saved before there was anybody in the hills
	var why := _check(state)
	if why != "":
		return {"ok": false, "why": why}
	return {"ok": true, "state": state, "why": "", "from_version": version}


## The exact binary copy when it holds the same campaign as the JSON copy (numbers may differ only by the reader's
## last-digit noise); otherwise the JSON copy, which is what a person or tool would have edited.
static func _exact_or(state: Dictionary, exact: Variant) -> Dictionary:
	if not (exact is String) or exact == "":
		return state
	var raw := Marshalls.base64_to_raw(exact)
	if raw.size() < 4:
		return state
	var copy: Variant = bytes_to_var(raw)
	if not (copy is Dictionary):
		return state
	return copy if _near(copy, state) else state


## Same structure and values, numbers equal to 1e-12 relative (the JSON reader is off by at most an ulp or two).
static func _near(a: Variant, b: Variant) -> bool:
	if (a is float or a is int) and (b is float or b is int):
		return absf(float(a) - float(b)) <= 1e-12 * maxf(1.0, absf(float(a)))
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size():
			return false
		for k in a:
			if not b.has(k) or not _near(a[k], b[k]):
				return false
		return true
	if a is Array and b is Array:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not _near(a[i], b[i]):
				return false
		return true
	return typeof(a) == typeof(b) and a == b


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
	var all: Array = c.warriors + c.get("mending", [])
	for w in all:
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
	for w in all:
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
	for p in state.romans + Outlaws.all(state):
		if rids.has(p.id) or int(p.men) < 0:
			return "roman:" + str(p.id)
		rids[p.id] = true
	for b in Warbands.all(state):
		if rids.has(b.id) or int(b.men) < 0 or int(b.hurt) < 0 or int(b.hurt) > int(b.men):
			return "warband:" + str(b.id)
		rids[b.id] = true
	var pending: Variant = state.encounter.pending
	if pending != null and state.encounter.receipts.has(pending.encounter_id):
		return "pending_already_applied"
	return ""


## Crash-safe write: the new save goes to `<path>.tmp`, is read back and validated, the previous good save becomes
## `<path>.bak`, and only then does the new one take the name. A crash at any point leaves a loadable save.
static func write(path: String, state: Dictionary, ctx: SimContext = null) -> bool:
	var tmp := path + ".tmp"
	var text := serialize(state)
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	if not deserialize(FileAccess.get_file_as_string(tmp), ctx).ok:
		DirAccess.remove_absolute(tmp)
		return false
	if FileAccess.file_exists(path):
		DirAccess.rename_absolute(path, path + ".bak")
	return DirAccess.rename_absolute(tmp, path) == OK


## Reads `path`; if it is missing or corrupt, falls back to the previous good save (`<path>.bak`).
static func read(path: String, ctx: SimContext = null) -> Dictionary:
	var r := _read_one(path, ctx)
	if r.ok:
		return r
	var b := _read_one(path + ".bak", ctx)
	if b.ok:
		b["recovered"] = true
		return b
	return r


static func _read_one(path: String, ctx: SimContext) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "why": "no_file"}
	return deserialize(FileAccess.get_file_as_string(path), ctx)
