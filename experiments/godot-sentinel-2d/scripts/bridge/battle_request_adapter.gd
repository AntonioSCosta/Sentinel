class_name BattleRequestAdapter
extends RefCounted
## Canonical encounter request (`sentinel.encounter.request` v1, owned by the campaign) -> a tactical scenario
## dictionary for BattleSim2D. EXPLICIT ADAPTER: every translation the two sides do not share is made here and nowhere
## else (docs/CONTRACT.md lists them). The campaign's warriors become the Lusitanian soldiers one for one, with their
## persistent ids; the Roman side is built from the request's group sizes, never from a fixed roster.
##
## The simulation never sees the request, and the campaign never sees a Soldier.

const ARCHETYPE_ROLE := {"chefe": "viriato", "espadeiro": "espadeiro", "lanceiro": "lanceiro", "fundeiro": "fundeiro",
	"batedor": "lanceiro"}   # no javelin skirmisher in the tactical roster: the scout fights as a spearman
const TYPES := ["assalto-coluna", "defesa-aldeia", "emboscada", "campo-aberto", "assalto-acampamento", "assalto-forte"]
const LOADS_PER_CART := 3
## Squad anchors of the base scenarios, by what the squad is made of (Wolves, Bears, Lynx, Hawks, Stags).
const SPAWN_PREFERENCE := {"viriato": [0, 2], "fundeiro": [3, 1], "lanceiro": [1, 4, 2], "espadeiro": [2, 0, 1]}


## Returns {ok, errors, scenario, prep_allowed, sky, type, cargo_loads}.
static func to_scenario(req: Dictionary, map: EaglesRoadMap) -> Dictionary:
	var errors := validate(req)
	if not errors.is_empty():
		return {"ok": false, "errors": errors}
	var type: String = req.encounter_type
	if type in ["assalto-acampamento", "assalto-forte"]:
		return {"ok": false, "errors": ["Roman camp requires Hybrid Combat"]}
	var village := type == "defesa-aldeia"
	var sc := ScenarioConfig2D.get_scenario("village_defense" if village else "convoy_ambush", map)
	var lus_sides: Dictionary = req.sides[0]
	var rom_side: Dictionary = req.sides[1]
	sc["lus_spawns"] = _lusitanians(lus_sides, sc["lus_spawns"])
	var legio := 0
	var velites := 0
	for g in rom_side.groups:
		if g.role == "legionario":
			legio += int(g.men)
		else:
			velites += int(g.men)
	var cargo: Variant = rom_side.get("cargo")
	var carts := 0
	if type == "assalto-coluna":
		carts = 2 if (float(cargo.get("food", 0)) + float(cargo.get("silver", 0))) >= 60.0 else 1
		sc["carts"] = (sc["carts"] as Array).slice(0, carts)
		for c: Dictionary in sc["carts"]:
			c["bundles"] = LOADS_PER_CART
		sc["rom_groups"] = _convoy_romans(legio, velites, carts)
	elif village:
		sc["carts"] = []
		sc["rom_groups"] = _raiders(sc["rom_groups"], legio, velites)
	else:
		sc["carts"] = []
		sc["rom_groups"] = _patrol(legio, velites)
	if not village:
		sc["end_mode"] = "clear" if type != "assalto-coluna" else ""
	if type == "emboscada":
		sc["type"] = "patrol_ambush"
		sc["id"] = "convoy_ambush"     # the road scenario: anchors, camera and presets of the Eagles' Road
		sc["title"] = "Eagles' Road — Patrol Ambush"
		sc["subtitle"] = "Spring the trap on the Roman patrol, then break away."
		sc["briefing"] = "A Roman patrol marches down the road into your prepared ground."
		sc["time_limit_s"] = 150.0
	elif type == "campo-aberto":
		sc["type"] = "open_field"
		sc["id"] = "convoy_ambush"
		sc["title"] = "Eagles' Road — Meeting Engagement"
		sc["subtitle"] = "The two bands meet on the road."
		sc["briefing"] = "No ambush was laid. Hold your ground or break away."
		sc["time_limit_s"] = 150.0
	elif type == "assalto-coluna":
		sc["title"] = "Eagles' Road — Convoy Assault"
	else:
		sc["title"] = "Castro da Serra — Village Defense"
	var init: String = req.initiative
	# a prepared ground or a chosen fight leaves time to place traps; a surprise does not (the village always has it)
	var prep := village or init == "prepared" or init == "player"
	var w: Dictionary = req.weather
	var sky := VauArt.SKY_DAY
	if req.world_time.night:
		sky = VauArt.SKY_NIGHT
	elif w.id == "rain":
		sky = VauArt.SKY_RAIN
	var total_loads := carts * LOADS_PER_CART
	return {"ok": true, "errors": [], "scenario": sc, "prep_allowed": prep, "sky": sky, "type": type, "cargo_loads": total_loads}


## Everything the adapter needs, checked once at the border. Returns the reasons it refuses (empty = fine).
static func validate(req: Dictionary) -> Array[String]:
	var e: Array[String] = []
	if req.get("contract") != "sentinel.encounter.request" or int(req.get("contract_version", 0)) != 1:
		e.append("contract")
		return e
	for k in ["campaign_id", "encounter_id", "snapshot_revision", "seed", "encounter_type", "initiative", "world_time", "weather", "sides"]:
		if not req.has(k):
			e.append("missing:" + k)
	if not e.is_empty():
		return e
	if not (req.encounter_type in TYPES):
		e.append("encounter_type:" + str(req.encounter_type))
	if int(req.seed) <= 0:
		e.append("seed")
	if not (req.sides is Array) or req.sides.size() != 2:
		e.append("sides")
		return e
	var seen := {}
	for w in req.sides[0].warriors:
		if not ARCHETYPE_ROLE.has(w.archetype):
			e.append("archetype:" + str(w.archetype))
		if seen.has(w.id):
			e.append("duplicate_warrior:" + str(w.id))
		seen[w.id] = true
	if seen.is_empty():
		e.append("no_warriors")
	for g in req.sides[1].groups:
		if not (g.role in ["legionario", "velite", "espadeiro", "lanceiro", "fundeiro"]) or int(g.men) < 0:
			e.append("roman_group:" + str(g.get("id")))
	return e


# ─── Lusitanians: the company, as organised by the player ────────────────────────────────────────────────────────────

static func _lusitanians(side: Dictionary, base_spawns: Array) -> Array:
	var by_id := {}
	for w in side.warriors:
		by_id[w.id] = w
	var out := []
	var used := {}
	var uid := 1
	for grp in side.groups:
		var members := []
		var roles := []
		var counts := {}
		for wid in grp.warrior_ids:
			var w: Dictionary = by_id[wid]
			var role: String = ARCHETYPE_ROLE[w.archetype]
			roles.append(role)
			counts[role] = int(counts.get(role, 0)) + 1
			members.append({"warrior_id": w.id, "name": w.name, "uid": uid, "health": w.health})
			uid += 1
		var spawn := _pick_spawn(counts, used, base_spawns.size())
		used[spawn] = true
		var base: Dictionary = base_spawns[spawn]
		var gnum := int(str(grp.id).trim_prefix("g"))
		out.append({"id": gnum, "key": gnum, "name": "Company %d" % gnum, "role_label": _label(counts),
			"pos": base["pos"], "heading": base["heading"], "roles": roles, "members": members})
	return out


static func _pick_spawn(counts: Dictionary, used: Dictionary, n: int) -> int:
	var dominant := "espadeiro"
	var best := -1
	if counts.has("viriato"):
		dominant = "viriato"
	else:
		for r in counts:
			if int(counts[r]) > best:
				best = int(counts[r])
				dominant = r
	for i: int in SPAWN_PREFERENCE[dominant]:
		if not used.has(i) and i < n:
			return i
	for i in n:
		if not used.has(i):
			return i
	return 0


static func _label(counts: Dictionary) -> String:
	var parts := []
	for r in ["viriato", "espadeiro", "lanceiro", "fundeiro"]:
		if counts.has(r):
			parts.append("%d %s" % [counts[r], r])
	return ", ".join(parts)


# ─── Romans: sizes come from the request ──────────────────────────────────────────────────────────────────────────

## Splits n over weights by largest remainder; the shares add up to n.
static func split(n: int, weights: Array) -> Array[int]:
	var out: Array[int] = []
	var total := 0.0
	for w in weights:
		total += float(w)
	var rems := []
	var given := 0
	for i in weights.size():
		var exact := float(n) * float(weights[i]) / total
		out.append(int(floor(exact)))
		given += out[i]
		rems.append({"i": i, "r": exact - floor(exact)})
	rems.sort_custom(func(a, b): return a["r"] > b["r"] or (a["r"] == b["r"] and a["i"] < b["i"]))
	for k in n - given:
		out[int(rems[k]["i"])] += 1
	return out


static func _rep(role: String, n: int) -> Array:
	var a := []
	for i in n:
		a.append(role)
	return a


static func _group(id: int, name: String, dist: float, roles: Array, scout: bool, cart: int, officer: bool) -> Dictionary:
	return {"id": id, "name": name, "dist": dist, "roles": roles, "scout": scout, "escort_cart_id": cart,
		"officer": officer, "ai": "convoy", "wave_t": 0.0}


static func _convoy_romans(legio: int, vel: int, carts: int) -> Array:
	var slots := [{"name": "First Maniple", "dist": 258.0, "cart": 0, "w": 2.0}]
	slots.append({"name": "Cart I Escort", "dist": 210.0, "cart": 1, "w": 1.0})
	if carts >= 2:
		slots.append({"name": "Cart II Escort", "dist": 126.0, "cart": 2, "w": 1.0})
	slots.append({"name": "Rearguard Maniple", "dist": 72.0, "cart": 0, "w": 2.0})
	return _roman_column(legio, vel, slots, true)


static func _patrol(legio: int, vel: int) -> Array:
	var slots := [{"name": "Patrol Vanguard", "dist": 258.0, "cart": 0, "w": 3.0}, {"name": "Patrol Rearguard", "dist": 190.0, "cart": 0, "w": 2.0}]
	return _roman_column(legio, vel, slots, false)


static func _roman_column(legio: int, vel: int, slots: Array, screen: bool) -> Array:
	var out := []
	var id := 101
	var head := vel if not screen else int(ceil(float(vel) / 2.0))
	if head > 0:
		out.append(_group(id, "Vanguard Scouts", 298.0, _rep("velite", head), true, 0, false))
		id += 1
	var rest := vel - head
	var ws := []
	for s in slots:
		ws.append(s["w"])
	var counts := split(legio, ws)
	var first := true
	for i in slots.size():
		if counts[i] > 0:
			var s: Dictionary = slots[i]
			out.append(_group(id, s["name"], s["dist"], _rep("legionario", counts[i]), false, s["cart"], first and legio + vel >= 12))
			id += 1
			first = false
	if rest > 0:
		out.append(_group(id, "Skirmish Screen", 172.0, _rep("velite", rest), true, 0, false))
	return out


## Village raid: the three waves of the base scenario, filled to the request's sizes.
static func _raiders(base: Array, legio: int, vel: int) -> Array:
	var vgroups := []
	var lgroups := []
	for g: Dictionary in base:
		(vgroups if (g["roles"] as Array)[0] == "velite" else lgroups).append(g)
	var vc := split(vel, vgroups.map(func(g): return (g["roles"] as Array).size()))
	var lc := split(legio, lgroups.map(func(g): return (g["roles"] as Array).size()))
	var out := []
	for g: Dictionary in base:
		var n := 0
		if (g["roles"] as Array)[0] == "velite":
			n = vc[vgroups.find(g)]
		else:
			n = lc[lgroups.find(g)]
		if n <= 0:
			continue
		var c := g.duplicate(true)
		c["roles"] = _rep(str((g["roles"] as Array)[0]), n)
		c["officer"] = bool(g["officer"]) and legio + vel >= 12
		out.append(c)
	var t0 := 1.0e9
	for g in out:
		t0 = minf(t0, float(g["wave_t"]))
	for g in out:
		g["wave_t"] = float(g["wave_t"]) - t0     # the first wave that exists arrives at once
	return out

