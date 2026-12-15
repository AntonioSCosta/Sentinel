extends RefCounted
## V0.7 P2: Oxthraca is entered and walked in its playable scene. The campaign save is the only record of what was read;
## a read discovery becomes its find once, under the visit receipt; nothing leaks between campaigns or reloads.
## The scene's exit documents here are built with the scene's own contract builder, as the scene builds them.

var ctx: SimContext
const COLD_HEARTH := "oxthraca-ruins.discovery.cold-hearth"   # find 0: falcata, caetra, lanca
const CHIEF_HOUSE := "oxthraca-ruins.discovery.chief-house"   # find 1: 14 silver
const GATE_STONE := "oxthraca-ruins.discovery.gate-stone"     # find 5: lore


func _at_oxthraca(seed: int) -> Dictionary:
	var s := WorldGen.new_campaign(seed, ctx)
	Exploration.reveal(s, ctx, "oxthraca", "seen")
	var at := ctx.region.site_pos("oxthraca")
	s.company.pos = [at.x, at.y]
	s.company.path = []
	return s


func _data() -> Dictionary:
	return ScenarioMapLoader.load_file(str(Locations.spec(ctx, "oxthraca").local_scene.scenario))


## What the scene returns after the player read `ids` this visit and left by the west track.
func _scene_exit(req: Dictionary, ids: Array) -> Dictionary:
	var entry := LocationSceneAdapter.scene_entry(req, _data())
	return LocationSceneContract.exit_result(entry, "west-track", "done", 1.2, ids, [])


func _visit(s: Dictionary, ids: Array) -> Dictionary:
	var v := Commands.visit(s, ctx, "oxthraca")
	assert(v.ok, "visit refused: " + str(v.why))
	return Locations.apply(s, ctx, LocationSceneAdapter.to_result(v.request, ctx, _scene_exit(v.request, ids)))


func test_oxthraca_is_entered_and_never_searched_by_the_abstract_resolver() -> String:
	var s := _at_oxthraca(147)
	var acts: Array = Interactions.available(s, ctx, "oxthraca").map(func(a): return a.id)
	if not acts.has("enter") or acts.has("investigate"):
		return "Oxthraca actions: %s" % [acts]
	var r := Commands.investigate(s, ctx, "oxthraca", AbstractLocationResolver.new())
	if r.ok or r.why != "needs_scene":
		return "the abstract resolver played Oxthraca (%s)" % [r]
	if s.locations.pending != null or not s.locations.visited.is_empty():
		return "a refused search left state behind"
	return ""


func test_scene_entry_carries_the_real_visit_and_campaign() -> String:
	var s := _at_oxthraca(147)
	var req: Dictionary = Commands.visit(s, ctx, "oxthraca").request
	var e := LocationSceneAdapter.scene_entry(req, _data())
	if e.contract != LocationSceneContract.ENTER or e.entry.visit_id != req.visit_id:
		return "entry visit %s, request %s" % [e.entry.visit_id, req.visit_id]
	if e.entry.campaign_id != req.campaign_id or e.entry.campaign_id == "":
		return "campaign id not carried"
	if (e.persistent_discoveries as Array).size() != Locations.spec(ctx, "oxthraca").finds.size():
		return "discoveries do not match the finds"
	return ""


func test_read_discoveries_become_their_finds_once() -> String:
	var s := _at_oxthraca(147)
	var silver := int(s.company.silver)
	var items: int = s.company.items.size()
	var out := _visit(s, [COLD_HEARTH, GATE_STONE])
	if not out.ok:
		return "refused: " + str(out.why)
	if s.company.items.size() != items + 3 or int(s.company.silver) != silver:
		return "items %d->%d silver %d->%d" % [items, s.company.items.size(), silver, s.company.silver]
	if s.locations.visited.oxthraca.taken != [0, 5]:
		return "taken %s" % [s.locations.visited.oxthraca.taken]
	# Second visit: the cold hearth is known and no longer offered; reading it again grants nothing.
	var v := Commands.visit(s, ctx, "oxthraca")
	var offered: Array = v.request.offers.map(func(o): return int(o.find))
	if offered.has(0) or offered.has(5) or not offered.has(1):
		return "offers after the first visit: %s" % [offered]
	var again := LocationSceneAdapter.to_result(v.request, ctx, _scene_exit(v.request, [COLD_HEARTH, CHIEF_HOUSE]))
	if again.taken != [1]:
		return "second visit takes %s" % [again.taken]
	if not Locations.apply(s, ctx, again).ok or Locations.apply(s, ctx, again).why != "already_applied":
		return "the second visit did not apply exactly once"
	if s.company.items.size() != items + 3 or int(s.company.silver) != silver + 14:
		return "rewards after two visits: items +%d silver +%d" % [s.company.items.size() - items, int(s.company.silver) - silver]
	return ""


func test_leaving_without_reading_takes_nothing_and_unknown_ids_are_ignored() -> String:
	var s := _at_oxthraca(5)
	var before := TestUtil.digest(s)
	var out := _visit(s, ["oxthraca-ruins.discovery.not-a-place"])
	if not out.ok or not (s.locations.visited.oxthraca.taken as Array).is_empty():
		return "an unknown id took a find (%s)" % [out]
	if TestUtil.digest(s) == before or s.locations.pending != null:
		return "the visit was not closed"
	return ""


func test_discoveries_persist_in_the_save_and_never_cross_campaigns() -> String:
	var a := _at_oxthraca(147)
	_visit(a, [CHIEF_HOUSE])
	var b := TestUtil.reloaded(a)
	if LocationSceneAdapter.known(b, ctx, "oxthraca") != [CHIEF_HOUSE]:
		return "reloaded save knows %s" % [LocationSceneAdapter.known(b, ctx, "oxthraca")]
	for other in [_at_oxthraca(147), _at_oxthraca(9)]:   # a new campaign with the same seed, and another seed
		if not LocationSceneAdapter.known(other, ctx, "oxthraca").is_empty():
			return "a new campaign inherited discoveries"
	# A save slot written before the visit stays without it.
	var early := _at_oxthraca(147)
	var slot := TestUtil.reloaded(early)
	_visit(early, [GATE_STONE])
	if not LocationSceneAdapter.known(slot, ctx, "oxthraca").is_empty():
		return "an earlier slot learned a later visit"
	return ""


func test_a_pending_visit_survives_a_reload_and_applies_once() -> String:
	var s := _at_oxthraca(147)
	var req: Dictionary = Commands.visit(s, ctx, "oxthraca").request
	var h := float(s.hours)
	WorldSim.step(s, ctx, 4)
	if float(s.hours) != h:
		return "time ran during the visit"
	var b := TestUtil.reloaded(s)
	if b.locations.pending == null or b.locations.pending.visit_id != req.visit_id:
		return "pending visit lost"
	var res := LocationSceneAdapter.to_result(b.locations.pending, ctx, _scene_exit(b.locations.pending, [COLD_HEARTH]))
	if not Locations.apply(b, ctx, res).ok or Locations.apply(b, ctx, res).ok:
		return "the reloaded visit did not apply exactly once"
	return ""
