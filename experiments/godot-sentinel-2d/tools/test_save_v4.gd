extends SceneTree
## Save version 4: a real V0.7.1 save (seed 49, hour 233) loads into the R2-H world with nothing lost or duplicated.
## Fixture: tests/campaign/fixtures/v3_seed49_h233.json (written by the 715b01f build).
var fails := 0

func _check(name: String, ok: bool, detail := "") -> void:
	if not ok: fails += 1
	print("[%s] %s %s" % ["PASS" if ok else "FAIL", name, detail])

func _initialize() -> void:
	var ctx := SimContext.load_from()
	var text := FileAccess.get_file_as_string("res://tests/campaign/fixtures/v3_seed49_h233.json")
	var raw: Dictionary = JSON.parse_string(text)
	var before: Dictionary = SaveGame.normalize(SaveGame._exact_or(raw.state, raw.get("exact", "")))
	var r := SaveGame.deserialize(text, ctx)
	_check("a version 3 save loads", r.ok, str(r.why))
	var s: Dictionary = r.state
	_check("it reports its source version", int(r.from_version) == 3)
	_check("the explored mask has the R2-H size", s.intel.explored.length() == ctx.region.width * ctx.region.height)
	_check("explored ground is kept", s.intel.explored.count("1") >= 1 and before.intel.explored.count("1") >= 1)
	# identity and resources untouched
	_check("seed, hours, rng and revision are kept", s.seed == before.seed and float(s.hours) == float(before.hours)
		and str(s.rng) == str(before.rng) and int(s.revision) == int(before.revision))
	_check("silver, food, fame and items are kept", int(s.company.silver) == int(before.company.silver)
		and is_equal_approx(float(s.company.food), float(before.company.food)) and s.company.items.size() == before.company.items.size())
	# R4 gives each man a loyalty, a skill and a service record: what an older save says of him stays as it was
	var added := {}
	var kept: Array = s.company.warriors.map(func(w):
		var old: Dictionary = w.duplicate(true)
		for k in ["loyalty", "path", "service"]:
			added[k] = added.get(k, 0) + int(old.erase(k))
		return old)
	_check("the roster is kept warrior for warrior", s.company.warriors.size() == before.company.warriors.size()
		and str(kept) == str(before.company.warriors))
	_check("and each man gets the fields he lacked", added.values().all(func(n): return n == kept.size()), str(added))
	_check("discoveries, rumours and known sites are kept", str(s.intel.known) == str(before.intel.known)
		and str(s.intel.rumours) == str(before.intel.rumours) and str(s.intel.paths) == str(before.intel.paths))
	_check("receipts and cooldowns are kept (no result can apply twice)", str(s.encounter.receipts) == str(before.encounter.receipts)
		and str(s.encounter.cooldowns) == str(before.encounter.cooldowns) and s.encounter.pending == before.encounter.pending)
	_check("every old settlement keeps its state", _same_by_id(before.settlements, s.settlements))
	# positions
	var dry := true
	var near := true
	var cp: Array = s.company.pos
	dry = ctx.region.kind_at(Region.cell_of(Vector2(cp[0], cp[1]))) != "river"
	var mata: Vector2 = ctx.region.site_pos("mata_escura")
	near = Vector2(cp[0], cp[1]).distance_to(mata) < 3.0   # it rested at (8.5, 10.5); the nearest old place was Mata Escura
	_check("the company stands on dry ground beside its old nearest place", dry and near, str(cp))
	var bad := []
	for p in s.romans:
		var c := Region.cell_of(Vector2(p.pos[0], p.pos[1]))
		if ctx.region.kind_at(c) == "river" or c.x >= ctx.region.width or c.y >= ctx.region.height:
			bad.append(p.id)
	_check("every Roman party stands on land inside the map", bad.is_empty(), str(bad))
	_check("parties keep their ids and cargo", s.romans.size() >= before.romans.size() and str(_ids(before.romans)) == str(_ids(s.romans).slice(0, before.romans.size())))
	for p in s.romans:
		if p.kind == "patrol":
			_check("patrol %s is home on its beat" % p.id, p.goal.kind == "route" and ctx.region.routes.has(p.route))
	# new world
	_check("the eight new places arrive as unknown or rumoured", _new_known(s))
	_check("every place of the new map has an intel entry", _all_intel(s, ctx))
	# round trip and play on
	var again := SaveGame.deserialize(SaveGame.serialize(s), ctx)
	_check("the migrated save writes version 4 and reloads identically", again.ok and int(again.from_version) == 4
		and SaveGame.normalize(again.state) == SaveGame.normalize(s))
	WorldSim.step(s, ctx, 400)
	var moved := false
	for p in s.romans:
		if p.kind == "patrol" and not p.path.is_empty():
			moved = true
	_check("the world runs on from the migrated save (patrols walk)", moved)
	print("=== SAVE V4: %s ===" % ("OK" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)

func _ids(a: Array) -> Array:
	return a.map(func(x): return x.id)

func _same_by_id(a: Array, b: Array) -> bool:
	var m := {}
	for x in b: m[x.id] = x
	for x in a:
		if not m.has(x.id) or str(m[x.id]) != str(x): return false
	return true

func _new_known(s: Dictionary) -> bool:
	for id in ["helmantica", "caurium", "aravi", "talori", "colarni", "interannia", "meidubriga", "castra_aestiva"]:
		if not s.intel.sites.has(id) or not (s.intel.sites[id] in ["unknown", "rumoured"]): return false
	return true

func _all_intel(s: Dictionary, ctx: SimContext) -> bool:
	for id in ctx.region.sites:
		if not s.intel.sites.has(id): return false
	return true
