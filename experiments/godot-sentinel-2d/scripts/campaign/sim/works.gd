class_name Works
extends RefCounted
## R5E, R6B: what the company makes with its hands: timber and straw cut where they grow, and the palisades and straw balls
## built from them for a battle. One job at a time, and the whole company stands still for it (`busy_until`), so nobody builds
## and marches, drills or lies in wait. Rules: world_rules.json `materials` and `works`.
##
## company.job = {what: "cut", good, n, from, until}                     n comes in at `until`
##             = {what: "build", kind, left, teams, until, end}          `teams` are done at each `until`; materials already paid
## Finished works go to company.works, are set down from there (Deployment) and leave it when they are lost (Encounters).


## The men who can work: on their feet, and not out hunting.
static func hands(state: Dictionary, ctx: SimContext) -> int:
	var out := Hunting.away(state)
	return state.company.warriors.filter(func(w): return Company.is_fit(ctx, w) and not out.has(w.id)).size()


static func job(state: Dictionary) -> Dictionary:
	return state.company.get("job", {})


static func _cannot(state: Dictionary, ctx: SimContext) -> String:
	if state.get("locations", {}).get("pending") != null or float(state.company.busy_until) > float(state.hours) or not job(state).is_empty():
		return "busy"
	return "hunted" if Company.hunted(state, ctx) else ""


## Whether another `weighs` can be put on the men at all.
static func _bears(state: Dictionary, ctx: SimContext, weighs: float) -> bool:
	return weighs <= 0.0 or Company.carried(state, ctx) + weighs <= Company.capacity(state, ctx) * float(ctx.rules.travel.carry_most)


## Why nobody can go and cut `good` here and now ("" when they can).
static func cut_why(state: Dictionary, ctx: SimContext, good: String) -> String:
	var r: Variant = ctx.rules.materials.get(good)
	if not r is Dictionary:
		return "unknown"
	var why := _cannot(state, ctx)
	if why != "":
		return why
	if not ctx.region.kind_for(Region.cell_of(Vision.company_pos(state)), state.intel.paths) in r.from:
		return "no_" + good
	if Clock.is_night(ctx, float(state.hours)):
		return "dark"
	return "too_heavy" if cut_yield(state, ctx, good) < 1 or not _bears(state, ctx, float(r.load)) else ""


## How much a turn of cutting brings in: what the hands can do and the backs can bear.
static func cut_yield(state: Dictionary, ctx: SimContext, good: String) -> int:
	var r: Dictionary = ctx.rules.materials[good]
	var room := Company.capacity(state, ctx) * float(ctx.rules.travel.carry_most) - Company.carried(state, ctx)
	return maxi(0, mini(floori(hands(state, ctx) * float(r.per_man)), floori(room / float(r.load))))


static func cut(state: Dictionary, ctx: SimContext, good: String) -> Dictionary:
	var r: Dictionary = ctx.rules.materials[good]
	var n := cut_yield(state, ctx, good)
	_start(state, {"what": "cut", "good": good, "n": n, "from": float(state.hours), "until": float(state.hours) + float(r.hours)}, float(r.hours))
	return {"hours": r.hours, "n": n}


## Why `n` of `kind` cannot be built here and now ("" when they can).
static func build_why(state: Dictionary, ctx: SimContext, kind: String, n := 1) -> String:
	var r: Variant = ctx.rules.works.get(kind)
	if not r is Dictionary or n < 1:
		return "unknown"
	var why := _cannot(state, ctx)
	if why != "":
		return why
	if int(state.company.get("works", {}).get(kind, 0)) + n > int(ctx.rules.works.most):
		return "works_full"
	var weighs := n * float(r.load)
	for good in r.needs:
		if int(state.company.get("materials", {}).get(good, 0)) < n * int(r.needs[good]):
			return "short_" + good
		weighs -= n * int(r.needs[good]) * float(ctx.rules.materials[good].load)
	if hands(state, ctx) < int(r.crew):
		return "few_hands"
	return "" if _bears(state, ctx, weighs) else "too_heavy"


## Hours to build `n`: as many at once as there are crews.
static func build_hours(state: Dictionary, ctx: SimContext, kind: String, n: int) -> int:
	return ceili(float(n) / _teams(state, ctx, kind, n)) * int(ctx.rules.works[kind].hours)


static func _teams(state: Dictionary, ctx: SimContext, kind: String, n: int) -> int:
	return clampi(floori(float(hands(state, ctx)) / int(ctx.rules.works[kind].crew)), 1, n)


## The materials are paid now, and the works come in as they are finished.
static func build(state: Dictionary, ctx: SimContext, kind: String, n := 1) -> Dictionary:
	var r: Dictionary = ctx.rules.works[kind]
	for good in r.needs:
		Company.stow(state, good, -n * int(r.needs[good]))
	var hours := build_hours(state, ctx, kind, n)
	_start(state, {"what": "build", "kind": kind, "left": n, "teams": _teams(state, ctx, kind, n), "until": float(state.hours) + float(r.hours), "end": float(state.hours) + hours}, hours)
	return {"hours": hours, "n": n}


static func _start(state: Dictionary, what: Dictionary, hours: float) -> void:
	var c: Dictionary = state.company
	c["job"] = what
	c.path = []
	c.target = null
	c.scout = null
	if c.stance != "rest":
		c.stance = "march"
	c.busy_until = float(state.hours) + hours


static func tick(state: Dictionary, ctx: SimContext) -> void:
	var c: Dictionary = state.company
	if c.has("making"):     # saved by R5E in the middle of building one
		c["job"] = {"what": "build", "kind": c.making.kind, "left": 1, "teams": 1, "until": c.making.until, "end": c.making.until}
		c.erase("making")
	if not c.has("job"):
		return
	var j: Dictionary = c.job
	c.busy_until = maxf(float(c.busy_until), float(j.get("end", j.until)))     # a fight in between does not set them free
	if float(j.until) > float(state.hours):
		return
	if j.what == "cut":
		Company.stow(state, j.good, int(j.n))
		Chronicle.add(state, ctx, "cut_" + str(j.good), {"n": j.n})
		c.erase("job")
		return
	var done := mini(int(j.teams), int(j.left))
	c["works"] = c.get("works", {})
	c.works[j.kind] = int(c.works.get(j.kind, 0)) + done
	Chronicle.add(state, ctx, "built_" + str(j.kind), {"n": done})
	j.left = int(j.left) - done
	j.until = float(j.until) + float(ctx.rules.works[j.kind].hours)
	if int(j.left) <= 0:
		c.erase("job")


## Called off. What was cut so far comes in; what is not built yet gives its materials back, and the hours are lost.
static func stop(state: Dictionary, ctx: SimContext) -> void:
	var c: Dictionary = state.company
	var j := job(state)
	if j.is_empty():
		return
	if j.what == "cut":
		Company.stow(state, j.good, floori(int(j.n) * clampf((float(state.hours) - float(j.from)) / (float(j.until) - float(j.from)), 0.0, 1.0)))
	else:
		for good in ctx.rules.works[j.kind].needs:
			Company.stow(state, good, int(j.left) * int(ctx.rules.works[j.kind].needs[good]))
	c.erase("job")
	c.busy_until = float(state.hours)


## Driven off the ground: what was lying about half made stays there.
static func lost(state: Dictionary) -> void:
	state.company.erase("job")
