class_name Atmosphere
extends RefCounted
## What the land shows of what is happening (V3 P7), so the map can tell it without the chronicle: smoke over a
## raided village, burnt roofs, untended fields, refugees on the move, soldiers combing the hills, the marks of a
## fight, empty roads, an exhausted column, the band's own camp.
##
## `cues` is a pure reading of the simulation (no state, no RNG); only refugees are simulated, because they carry
## families from a punished village to another one (a real consequence). Cues sit only where the band has been or can
## see, so the map never shows what the band could not know. Astra draws them; MapView draws them provisionally.
##
## A cue: {kind, pos: [x, y] in km, intensity: 0..1, ref: id of what caused it}.

const KINDS := ["smoke", "burned", "abandoned_fields", "refugees", "search_patrol", "battle_trace", "missing_travellers",
	"exhausted_company", "guerrilla_camp"]


static func cues(state: Dictionary, ctx: SimContext) -> Array:
	var a: Dictionary = ctx.rules.atmosphere
	var h := float(state.hours)
	var out := []
	for s in state.settlements:
		var at := ctx.region.site_pos(s.id)
		if s.raid != null:
			out.append(_cue("smoke", at, 1.0 if s.raid.state == "underway" else 0.5, s.id))
		elif s.situation == "punished":
			out.append(_cue("smoke", at, 0.3, s.id))
			out.append(_cue("burned", at, 1.0, s.id))
		if s.hungry:
			out.append(_cue("abandoned_fields", at + Vector2(0.8, 0.6), 1.0, s.id))
	for id in ctx.region.sites:   # places that were emptied before the campaign began
		if ctx.region.sites[id].kind == "abandoned":
			out.append(_cue("burned", ctx.region.site_pos(id), 0.6, id))
			out.append(_cue("abandoned_fields", ctx.region.site_pos(id) + Vector2(0.8, 0.6), 0.8, id))
	for r in state.get("refugees", []):
		out.append(_cue("refugees", Vector2(r.pos[0], r.pos[1]), clampf(float(r.families) / 6.0, 0.3, 1.0), r.from))
	for pid in state.intel.known:
		var k: Dictionary = state.intel.known[pid]
		if k.kind != "bandit" and str(k.get("goal", "")) in ["investigate", "pursue", "hunt"] and h - float(k.h) <= 12.0:
			out.append(_cue("search_patrol", Vector2(k.pos[0], k.pos[1]), 1.0 - (h - float(k.h)) / 12.0, pid))
	for eid in state.encounter.receipts:
		var rc: Dictionary = state.encounter.receipts[eid]
		if rc.has("h") and rc.has("at") and h - float(rc.h) <= float(a.battle_hours):
			out.append(_cue("battle_trace", Vector2(rc.at[0], rc.at[1]), 1.0 - (h - float(rc.h)) / float(a.battle_hours), eid))
	if Rome.band_at_least(ctx, state, str(a.missing_band)):
		for f in state.forts:   # nobody takes the roads by the forts any more
			if Exploration.knows(state, f.id):
				out.append(_cue("missing_travellers", ctx.region.site_pos(f.id) + Vector2(-1.5, 1.5), 0.7, f.id))
	var cp := Vision.company_pos(state)
	if float(state.company.get("fatigue", 0.0)) >= float(a.exhausted_fatigue):
		out.append(_cue("exhausted_company", cp, float(state.company.fatigue) / 100.0, "company"))
	if state.company.stance == "rest" and Company._in_haven(state, ctx, cp):
		out.append(_cue("guerrilla_camp", cp, 1.0, "company"))
	return out.filter(func(c): return c.ref == "company" or _known_ground(state, ctx, c.pos))


static func _cue(kind: String, pos: Vector2, intensity: float, ref: String) -> Dictionary:
	return {"kind": kind, "pos": [snappedf(pos.x, 0.01), snappedf(pos.y, 0.01)], "intensity": snappedf(intensity, 0.01), "ref": ref}


static func _known_ground(state: Dictionary, ctx: SimContext, pos: Array) -> bool:
	var c := Region.cell_of(Vector2(pos[0], pos[1]))
	if c.x < 0 or c.y < 0 or c.x >= ctx.region.width or c.y >= ctx.region.height:
		return false
	return state.intel.explored[c.y * ctx.region.width + c.x] == "1"


# --- refugees ---------------------------------------------------------------------------------------------------------

## Families driven from `s` walk to the nearest other settlement that is neither raided nor punished.
static func flee(state: Dictionary, ctx: SimContext, s: Dictionary, families: int) -> void:
	if families <= 0:
		return
	var from := ctx.region.site_pos(s.id)
	var best := {}
	var bd := INF
	for o in state.settlements:
		if o.id == s.id or o.raid != null or o.situation != "free":
			continue
		var d := from.distance_to(ctx.region.site_pos(o.id))
		if d < bd:
			bd = d
			best = o
	if best.is_empty():
		return
	if not state.has("refugees"):
		state.refugees = []
	state.refugees.append({"from": s.id, "to": best.id, "families": families, "pos": [from.x, from.y],
		"path": ctx.region.path(from, ctx.region.site_pos(best.id), "lus"), "h": state.hours})
	Chronicle.add(state, ctx, "refugees_left", {"id": s.id, "to": best.id, "n": families})


## Every tick: refugees walk; on arrival the families join the other settlement (more mouths, more hands).
static func tick(state: Dictionary, ctx: SimContext, dt: float) -> void:
	if not state.has("refugees") or state.refugees.is_empty():
		return
	var a: Dictionary = ctx.rules.atmosphere
	var pace := float(ctx.rules.get("travel", {}).get("pace", 1.0))
	var arrived := []
	for r in state.refugees:
		var v := float(a.refugee_speed_kmh) * pace * float(ctx.region.terrain_at(Vector2(r.pos[0], r.pos[1])).speed)
		if Rome.walk(ctx, r, dt, maxf(0.2, v)) or float(state.hours) - float(r.h) > float(a.refugee_days) * 24.0:
			arrived.append(r)
	for r in arrived:
		state.refugees.erase(r)
		var to := Settlements.by_id(state, r.to)
		to.families = int(to.families) + int(r.families)
		Chronicle.add(state, ctx, "refugees_arrived", {"id": r.to, "from": r.from, "n": r.families})
