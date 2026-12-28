class_name Hunting
extends RefCounted
## R6A: the game of the country, and the men who go after it.
##
## The land is divided into grounds of `hunting.ground_km` a side. What a full ground holds comes from its terrain and is
## worked out, never stored; `state.game` keeps only what has been taken: {"x,y": {h, hare, deer, boar}}. What was taken comes
## back day by day from the country round it, however often anybody looks. Nothing here is drawn from the campaign's
## dice until men actually go out, so a campaign without a hunt is the same campaign as before.
##
## A hunt sends up to `most` fit men out for some hours, while the rest wait where they stand (company.busy_until, like a drill).
## Men who are out are in no battle, no drill and no garrison. Numbers: data/campaign/world_rules.json `hunting`.

const LEVELS := ["none", "few", "some", "plenty"]


static func on(ctx: SimContext) -> bool:
	return ctx.rules.has("hunting")


static func ground_of(ctx: SimContext, p: Vector2) -> Vector2i:
	return Vector2i(p / float(ctx.rules.hunting.ground_km))


static func key(g: Vector2i) -> String:
	return "%d,%d" % [g.x, g.y]


## How many animals of a kind a ground holds when nobody has hunted it: from its land, and more pigs where there is water.
static func full(ctx: SimContext, g: Vector2i, kind: String) -> float:
	var r: Dictionary = ctx.rules.hunting
	var sp: Dictionary = r.species[kind]
	var side := int(r.ground_km)
	var n := 0.0
	var water := false
	for y in range(g.y * side, (g.y + 1) * side):
		for x in range(g.x * side, (g.x + 1) * side):
			var c := Vector2i(x, y)
			if x < 0 or y < 0 or x >= ctx.region.width or y >= ctx.region.height:
				continue
			var k := ctx.region.kind_at(c)
			water = water or k in ["river", "ford", "bridge"]
			n += float(sp.land.get(k, 0.0))
	return n * (float(sp.get("water", 1.0)) if water else 1.0)


## How many are there now. A pure reading: it changes nothing.
static func stock(state: Dictionary, ctx: SimContext, g: Vector2i, kind: String) -> float:
	var cap := full(ctx, g, kind)
	var row: Dictionary = state.get("game", {}).get(key(g), {})
	if row.is_empty():
		return cap
	var back := cap * (float(state.hours) - float(row.h)) / 24.0 / float(ctx.rules.hunting.recover_days)
	return clampf(cap - maxf(0.0, float(row.get(kind, 0.0)) - back), 0.0, cap)


## What the signs say, in words: "plenty" | "some" | "few" | "none".
static func level(state: Dictionary, ctx: SimContext, g: Vector2i, kind: String) -> String:
	var left := stock(state, ctx, g, kind)
	if left < 0.5:     # not one left to find
		return "none"
	var n := left / float(ctx.rules.hunting.species[kind].plenty)
	return "plenty" if n >= 1.0 else ("some" if n >= 0.5 else ("few" if n >= 0.2 else "none"))


static func _take(state: Dictionary, ctx: SimContext, g: Vector2i, kind: String, n: float) -> void:
	var row := {"h": state.hours}
	for k in ctx.rules.hunting.species:     # every kind is brought up to today before the row is stamped with it
		row[k] = full(ctx, g, k) - stock(state, ctx, g, k)
	row[kind] = float(row[kind]) + n
	if not state.has("game"):
		state.game = {}
	state.game[key(g)] = row


## What the company has read of the ground it stands on (and, with a man who knows how to look, of those beside it).
## Kept in intel.game as it was that day: what is remembered of a place is not what is there now.
static func read_signs(state: Dictionary, ctx: SimContext) -> void:
	if not on(ctx):
		return
	var here := ground_of(ctx, Vision.company_pos(state))
	if state.intel.get("game_at", "") == key(here) and int(state.ticks) % 24 != 0:
		return
	state.intel["game_at"] = key(here)
	var seen: Dictionary = state.intel.get_or_add("game", {})
	var told := false
	var far := 1 if keen(state, ctx) else 0
	for dy in range(-far, far + 1):
		for dx in range(-far, far + 1):
			var g := here + Vector2i(dx, dy)
			var row := {"h": state.hours}
			var any := false
			for kind in ctx.rules.hunting.species:
				row[kind] = level(state, ctx, g, kind)
				any = any or full(ctx, g, kind) > 0.0
			if not any:
				continue
			var new := not seen.has(key(g))
			seen[key(g)] = row
			if new and g == here and not told:
				for kind in ["boar", "deer"]:
					if row[kind] == "plenty" and not told:
						told = true
						Chronicle.add(state, ctx, "game_signs", {"game": kind})


## Whether somebody here reads tracks: a scout by trade or by path, or a born hunter.
static func keen(state: Dictionary, ctx: SimContext) -> bool:
	return state.company.warriors.any(func(w): return Company.is_fit(ctx, w) and _tracker(w))


static func _tracker(w: Dictionary) -> bool:
	return w.archetype == "batedor" or w.get("path", "") == "scout" or w.trait == "cacador"


## What a man is worth after this animal: what he has in his hands, whether he reads tracks, and how he feels today.
static func skill(state: Dictionary, ctx: SimContext, w: Dictionary, kind: String) -> float:
	var r: Dictionary = ctx.rules.hunting
	var s := float(r.species[kind].skill.get(Company.weapon_class(w, ctx.rules, state), 0.3))
	if _tracker(w):
		s *= float(r.tracker)
	return s * clampf(float(w.health) / 100.0, 0.5, 1.0)


## The men who could go now, best first for this animal. Viriato stays with the company.
static func hunters(state: Dictionary, ctx: SimContext, kind: String) -> Array:
	var out: Array = state.company.warriors.filter(func(w): return w.archetype != "chefe" and Company.is_fit(ctx, w))
	out.sort_custom(func(a, b):
		var x := skill(state, ctx, a, kind)
		var y := skill(state, ctx, b, kind)
		return a.id < b.id if x == y else x > y)
	return out


## The men out hunting now.
static func away(state: Dictionary) -> Array:
	return state.company.get("hunt", {}).get("ids", [])


## The chance of finding them, and of bringing down each one found.
static func chances(state: Dictionary, ctx: SimContext, kind: String, ids: Array) -> Dictionary:
	var r: Dictionary = ctx.rules.hunting
	var sp: Dictionary = r.species[kind]
	var men := ids.map(func(id): return Company.warrior(state, id)).filter(func(w): return not w.is_empty())
	var n := stock(state, ctx, ground_of(ctx, Vision.company_pos(state)), kind)
	var find := n / (n + float(sp.shy))
	if men.any(_tracker):
		find += (1.0 - find) * float(r.track_find)
	if state.weather.id != "clear":
		find *= float(r.bad_weather)
	var s: float = men.reduce(func(sum, w): return sum + skill(state, ctx, w, kind), 0.0)
	return {"find": clampf(find, 0.0, 0.95) if n >= 0.5 else 0.0, "kill": 1.0 - exp(-s * float(sp.reach)), "hurt": float(sp.hurt), "found": mini(int(sp.herd), roundi(n))}


## What it should bring in on an ordinary day, for the player's eyes: [least, most] rations, and the odds in words.
static func outlook(state: Dictionary, ctx: SimContext, kind: String, ids: Array) -> Dictionary:
	var c := chances(state, ctx, kind, ids)
	var most := float(c.found) * float(ctx.rules.hunting.species[kind].food)
	var odds := float(c.find) * float(c.kill)
	return {"most": most, "mean": most * odds, "odds": "good" if odds >= 0.55 else ("even" if odds >= 0.3 else "poor"),
		"risk": "none" if float(c.hurt) <= 0.0 else ("low" if float(c.hurt) < 0.05 else "high"), "hours": float(ctx.rules.hunting.species[kind].hours)}


static func why_not(state: Dictionary, ctx: SimContext, kind: String, ids: Array) -> String:
	var r: Dictionary = ctx.rules.hunting
	if not r.species.has(kind):
		return "unknown"
	if state.get("locations", {}).get("pending") != null or float(state.company.busy_until) > float(state.hours):
		return "busy"
	if Clock.is_night(ctx, float(state.hours)):
		return "too_dark"
	if Company.hunted(state, ctx):
		return "hunted"
	if level(state, ctx, ground_of(ctx, Vision.company_pos(state)), kind) == "none":
		return "no_game"
	if ids.is_empty():
		return "no_hunters"
	if ids.size() > int(r.most):
		return "too_many_hunters"
	var able := hunters(state, ctx, kind).map(func(w): return w.id)
	for i in ids.size():
		if not able.has(ids[i]) or ids.find(ids[i]) != i:
			return "man_hurt"
	return ""


static func go(state: Dictionary, ctx: SimContext, kind: String, ids: Array) -> void:
	var c: Dictionary = state.company
	var until := float(state.hours) + float(ctx.rules.hunting.species[kind].hours)
	c.path = []
	c.target = null
	c.scout = null
	if c.stance != "rest":
		c.stance = "march"
	c.busy_until = until
	c["hunt"] = {"kind": kind, "ids": ids.duplicate(), "until": until, "ground": key(ground_of(ctx, Vision.company_pos(state)))}


## Called every tick: the men come back when their hours are up, with whatever the country gave them.
static func tick(state: Dictionary, ctx: SimContext) -> void:
	if not on(ctx):
		return
	read_signs(state, ctx)
	var hunt: Dictionary = state.company.get("hunt", {})
	if hunt.is_empty() or float(hunt.until) > float(state.hours):
		return
	state.company.erase("hunt")
	var r: Dictionary = ctx.rules.hunting
	var sp: Dictionary = r.species[hunt.kind]
	var men: Array = hunt.ids.map(func(id): return Company.warrior(state, id)).filter(func(w): return not w.is_empty())
	if men.is_empty():
		return
	var c := chances(state, ctx, hunt.kind, men.map(func(w): return w.id))
	var out := {"kind": hunt.kind, "h": state.hours, "men": men.size(), "found": 0, "killed": 0, "food": 0.0, "hurt": [], "outcome": "none"}
	if SimRng.chance(state, c.find):
		out.found = int(c.found)
		for i in int(c.found):
			if SimRng.chance(state, c.kill):
				out.killed += 1
			if float(c.hurt) > 0.0 and SimRng.chance(state, c.hurt):
				var w: Dictionary = SimRng.pick(state, men)
				if not out.hurt.any(func(x): return x.id == w.id):
					w.health = maxf(float(r.hurt_floor), float(w.health) - SimRng.int_in(state, int(r.hurt_health[0]), int(r.hurt_health[1])))
					Company.remember(state, w, "gored", {"game": hunt.kind})
					out.hurt.append({"id": w.id, "name": w.name, "health": roundi(float(w.health))})
		out.food = float(out.killed) * float(sp.food)
		out.outcome = "escaped" if out.killed == 0 else ("partial" if out.killed < out.found else "good")
		if out.killed > 0:
			_take(state, ctx, _ground(hunt.ground), hunt.kind, out.killed)
	state.company.food = float(state.company.food) + float(out.food)
	state.company.fatigue = minf(100.0, float(state.company.get("fatigue", 0.0)) + float(r.fatigue))
	state.company["hunted_last"] = out
	state.intel["game_at"] = ""     # the ground is read again: it is not what it was
	read_signs(state, ctx)
	state.revision = int(state.revision) + 1
	Chronicle.add(state, ctx, "hunt_" + str(out.outcome), {"game": hunt.kind, "n": out.killed, "food": rations(out.food), "men": men.size()})
	for x in out.hurt:
		Chronicle.add(state, ctx, "hunter_hurt", {"name": x.name, "game": hunt.kind})


## Halves are said, wholes are said whole.
static func rations(n: float) -> Variant:
	return int(n) if n == floorf(n) else snappedf(n, 0.1)


static func _ground(k: String) -> Vector2i:
	return Vector2i(int(k.get_slice(",", 0)), int(k.get_slice(",", 1)))


## The horn, or Rome: they drop what they are doing and come back with nothing.
static func call_back(state: Dictionary, ctx: SimContext) -> void:
	if state.company.get("hunt", {}).is_empty():
		return
	state.company.erase("hunt")
	state.company.busy_until = minf(float(state.company.busy_until), float(state.hours) + float(ctx.rules.hunting.back_hours))
	Chronicle.add(state, ctx, "hunt_called", {})


## The best cell of a ground for an animal, somewhere the company can stand; Vector2.INF when there is none.
static func heart(ctx: SimContext, g: Vector2i, kind: String) -> Vector2:
	var side := int(ctx.rules.hunting.ground_km)
	var best := 0.0
	var at := Vector2.INF
	for y in range(g.y * side, (g.y + 1) * side):
		for x in range(g.x * side, (g.x + 1) * side):
			var c := Vector2i(x, y)
			if x >= ctx.region.width or y >= ctx.region.height or not ctx.region.passable(c):
				continue
			var n := float(ctx.rules.hunting.species[kind].land.get(ctx.region.kind_at(c), 0.0))
			if n > best:
				best = n
				at = Vector2(x + 0.5, y + 0.5)
	return at
