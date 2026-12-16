extends RefCounted
## World Experience V2 (design/quick-specs/world-experience-v2-2026-12-14.md): discovery, rumours, traces, hidden
## paths, tribute collectors, settlement identity, the result strip, V0.3 saves and the pacing guards.

var ctx: SimContext

const QUIET_CODES := ["sighted", "visit", "promoted", "encounter_closed", "posture"]


func _decline(s: Dictionary) -> void:
	if not Encounters.withdraw(s, ctx).ok:
		Commands.fight(s, ctx, TestTacticalAdapter.new(ctx.rules))


func _rest_at(s: Dictionary, site: String) -> void:
	var at := ctx.region.site_pos(site)
	s.company.pos = [at.x, at.y]
	s.company.path = []
	Commands.rest(s)


# --- P1 discovery ----------------------------------------------------------------------------------------------------

func test_unknown_site_is_hidden_until_the_band_sees_it() -> String:
	# Arrange
	var s := WorldGen.new_campaign(41, ctx)
	if Exploration.status(s, "penedo") != "unknown" or Exploration.status(s, "ribeira") != "rumoured":
		return "start intel wrong: penedo %s, ribeira %s" % [Exploration.status(s, "penedo"), Exploration.status(s, "ribeira")]
	# Act
	_rest_at(s, "penedo")
	WorldSim.step(s, ctx, 1)
	# Assert
	if not Exploration.knows(s, "penedo"):
		return "penedo still " + Exploration.status(s, "penedo")
	if not s.chronicle.any(func(e): return e.code == "discovered" and e.args.id == "penedo"):
		return "no discovery in the chronicle"
	return ""


func test_hidden_path_is_closed_until_found_and_never_used_by_rome() -> String:
	# Arrange: both banks of the river next to the shallows cell, on whichever axis crosses the river.
	var cell := Vector2i.ZERO
	for c in ctx.region.hidden:
		if ctx.region.hidden[c].id == "shallows":
			cell = c
	var step := Vector2i(0, 1)
	for d in [Vector2i(0, 1), Vector2i(1, 0)]:
		if ctx.region.kind_at(cell + d) != "river" and ctx.region.kind_at(cell - d) != "river":
			step = d
	var a := Vector2(cell - step) + Vector2(0.5, 0.5)
	var b := Vector2(cell + step) + Vector2(0.5, 0.5)
	var mid := [cell.x + 0.5, cell.y + 0.5]
	# Act
	var closed := ctx.region.path(a, b, "lus")
	var opened := ctx.region.path(a, b, "lus", {"shallows": true})
	var roman := ctx.region.path(a, b, "rom", {"shallows": true})
	# Assert
	if opened.is_empty() or (not closed.is_empty() and closed.size() <= opened.size()):
		return "opening the shallows gave no shorter way: closed %d, open %d" % [closed.size(), opened.size()]
	if not opened.has(mid):
		return "open path does not cross the shallows"
	if roman.has(mid):
		return "Romans walked the secret shallows"
	if ctx.region.kind_at(cell) != "river":
		return "base terrain not restored after pathing"
	return ""


func test_rumours_point_to_real_things_and_expire() -> String:
	# Arrange
	var s := WorldGen.new_campaign(42, ctx)
	_rest_at(s, "vau")
	var vau := Settlements.by_id(s, "vau")
	vau.posture = "amiga"
	# Act
	Exploration.talk(s, ctx, vau)
	var heard: Array = s.intel.rumours.duplicate(true)
	# Assert: every rumour names something that exists in this world
	if heard.is_empty():
		return "a friendly village told nothing"
	for r in heard:
		var about := str(r.args.about)
		var real: bool = ctx.region.sites.has(about) or not Rome.party(s, about).is_empty() \
			or ctx.region.hidden.values().any(func(h): return h.id == about)
		if not real:
			return "rumour about nothing: " + str(r)
	# ...and is forgotten once stale
	_rest_at(s, "mata_escura")
	TestUtil.run(s, ctx, 4 * 24 * (int(ctx.rules.rumours.days) + 1), _decline)
	var ids: Array = s.intel.rumours.map(func(r): return r.id)
	for r in heard:
		if ids.has(r.id):
			return "stale rumour kept: " + str(r)
	return ""


func test_remembered_rumour_is_not_told_again() -> String:
	var s := WorldGen.new_campaign(43, ctx)
	_rest_at(s, "vau")
	var vau := Settlements.by_id(s, "vau")
	vau.posture = "amiga"
	for i in 3:
		vau.talk_day = -1   # talk again the same day
		Exploration.talk(s, ctx, vau)
	var seen := {}
	for r in s.intel.rumours:
		var k := "%s/%s" % [r.kind, r.args.about]
		if seen.has(k):
			return "told twice: " + k
		seen[k] = true
	return ""


func test_campfire_ashes_reveal_a_patrol_round() -> String:
	# Arrange
	var s := WorldGen.new_campaign(44, ctx)
	_rest_at(s, "mata_escura")
	Exploration.leave_trace(s, ctx, "campfire", Vision.company_pos(s), {"id": "patrol_1"})
	# Act
	Exploration.tick(s, ctx)
	# Assert
	if not s.intel.routes.has("patrol_1"):
		return "round not learned"
	if not s.traces[-1].read:
		return "trace not marked read"
	if not s.chronicle.any(func(e): return e.code == "trace_campfire"):
		return "no chronicle line"
	return ""


func test_fresh_ruts_reveal_the_convoy() -> String:
	var s := WorldGen.new_campaign(45, ctx)
	var convoy := Rome.party(s, "convoy_1")
	_rest_at(s, "mata_escura")
	Exploration.leave_trace(s, ctx, "ruts", Vision.company_pos(s), {"id": convoy.id})
	Exploration.tick(s, ctx)
	if not s.intel.known.has(convoy.id) or s.intel.known[convoy.id].how != "tracks":
		return "convoy not revealed by its ruts"
	return ""


# --- P1 tribute collectors -------------------------------------------------------------------------------------------

func test_tribute_is_taken_without_the_player_and_can_be_taken_back() -> String:
	# Arrange: the band lies low in the western wood; Rome collects anyway.
	var s := WorldGen.new_campaign(46, ctx)
	_rest_at(s, "mata_escura")
	var collector := func(st): return st.romans.filter(func(p): return p.active and p.kind == "patrol" and Vision._loaded(p))
	TestUtil.run(s, ctx, 4 * 24 * 8, _decline, func(st): return not collector.call(st).is_empty())
	var loaded: Array = collector.call(s)
	if loaded.is_empty():
		return "no tribute collected in 8 days"
	var p: Dictionary = loaded[0]
	var village := Settlements.by_id(s, str(p.cargo.from))
	if not s.chronicle.any(func(e): return e.code == "raid_done" and e.args.id == village.id):
		return "tribute left no mark on " + village.id
	var trust: float = village.trust
	# Act: catch the collector on its way home
	TestUtil.place_near(s, p)
	WorldSim.step(s, ctx, 1)
	if s.encounter.pending == null or s.encounter.pending.encounter_type != "assalto-coluna":
		return "a loaded collector is not a column to assault: " + str(s.encounter.pending)
	if s.encounter.pending.sides[1].cargo == null:
		return "frozen request has no cargo"
	var out := Commands.fight(s, ctx, TestUtil.ScriptedWin.new())
	# Assert
	if not out.ok or not out.consequences.any(func(k): return k.code == "tribute_recovered" and k.id == village.id):
		return "tribute not recovered: " + str(out)
	if float(Settlements.by_id(s, village.id).trust) <= trust:
		return "village not grateful"
	return ""


# --- P2 settlement identity ------------------------------------------------------------------------------------------

func test_settlement_profiles_change_prices_and_recruits() -> String:
	var s := WorldGen.new_campaign(47, ctx)
	var ribeira := Settlements.by_id(s, "ribeira").duplicate(true)
	ribeira.posture = "amiga"   # same posture and stores: only the profile differs
	var penedo := ribeira.duplicate(true)
	penedo.id = "penedo"
	if Settlements.food_price(ctx, ribeira, s.company) >= Settlements.food_price(ctx, penedo, s.company):
		return "the granary is not cheaper than the castro"
	# Penedo trains its youth: recruits arrive with experience and from its own list.
	_rest_at(s, "penedo")
	var pen := Settlements.by_id(s, "penedo")
	pen.posture = "comprometida"
	pen.volunteers = 3
	var before: int = s.company.warriors.size()
	var r := Commands.recruit(s, ctx, "penedo", 3)
	if not r.ok or s.company.warriors.size() == before:
		return "could not recruit at penedo: " + str(r)
	var allowed: Array = Settlements.profile(ctx, "penedo").recruits
	for w in s.company.warriors.slice(before):
		if not allowed.has(w.archetype) or int(w.xp) < int(Settlements.profile(ctx, "penedo").recruit_xp):
			return "penedo recruit off-profile: %s xp %d" % [w.archetype, w.xp]
	return ""


func test_local_scene_hook_is_declared_for_every_settlement() -> String:
	for s in WorldGen.new_campaign(48, ctx).settlements:
		if not Settlements.profile(ctx, s.id).has("local_scene"):
			return s.id + " has no local_scene field"
	return ""


# --- P4 result strip ------------------------------------------------------------------------------------------------

func test_result_strip_lists_what_the_fight_changed() -> String:
	# Arrange
	var s := WorldGen.new_campaign(49, ctx)
	TestUtil.place_near(s, Rome.party(s, "patrol_1"))
	WorldSim.step(s, ctx, 1)
	if s.encounter.pending == null:
		return "no encounter"
	var before := ResultStrip.snapshot(s)
	# Act
	Commands.fight(s, ctx, TestUtil.ScriptedWin.new())
	var chips := ResultStrip.summarize(before, s, ctx)
	# Assert
	var keys: Array = chips.map(func(c): return c.key)
	for k in ["outcome.vitoria", "ui.res.items", "ui.res.fame"]:
		if not keys.has(k):
			return "missing %s in %s" % [k, str(keys)]
	if ResultStrip.summarize(before, s, ctx) != chips:
		return "strip not deterministic"
	return ""


func test_every_chronicle_line_has_text_in_both_languages() -> String:
	# A tour of the valley that meets most V2 codes; a missing key would show as the raw key.
	var s := WorldGen.new_campaign(50, ctx)
	for site in ["vau", "ribeira", "souto", "penedo", "vau"]:
		Commands.move_to(s, ctx, ctx.region.site_pos(site))
		TestUtil.run(s, ctx, 4 * 24 * 2, _decline, func(st): return st.company.path.is_empty())
		TestUtil.run(s, ctx, 4 * 12, _decline)
	var strings := Strings.new()
	for loc in ["en", "pt-PT"]:
		strings.locale = loc
		for e in s.chronicle:
			var line := strings.chronicle(ctx, e)
			if line.begins_with("chr.") or line.contains("{"):
				return "%s: untranslated %s → %s" % [loc, e.code, line]
	return ""


# --- persistence -----------------------------------------------------------------------------------------------------

func test_v03_save_loads_with_everything_known_and_keeps_going() -> String:
	# Arrange: a save written by the V0.3 build (f98276f), before exploration existed.
	var r := SaveGame.read("res://tests/campaign/fixtures/save_v03.json")
	if not r.ok:
		return "V0.3 save refused: " + str(r.why)
	var a: Dictionary = r.state
	# Assert: the old player loses nothing they knew, and the V3 land beyond the valley is still to be found
	for id in ctx.region.sites:
		if not WorldUpgrade._new_place(id) and not Exploration.knows(a, id):
			return "old save forgot " + id
		if WorldUpgrade._new_place(id) and Exploration.knows(a, id):
			return "old save already knows the new place " + id
	if a.encounter.receipts.size() != 4:
		return "receipts lost: %d" % a.encounter.receipts.size()
	# Act: it plays on, and identically after a reload
	var b := TestUtil.reloaded(a)
	TestUtil.run(a, ctx, 4 * 24 * 2, _decline)
	TestUtil.run(b, ctx, 4 * 24 * 2, _decline)
	if TestUtil.digest(a) != TestUtil.digest(b):
		return "V0.3 save diverged after reload"
	return ""


# --- P5 pacing guards ------------------------------------------------------------------------------------------------

func test_a_band_lying_low_still_hears_of_the_world_every_two_days() -> String:
	var s := WorldGen.new_campaign(51, ctx)
	_rest_at(s, "mata_escura")
	var last := float(s.hours)
	var seen := float(s.hours) - 1.0
	var worst := 0.0
	for day in 12:
		TestUtil.run(s, ctx, 4 * 24, _decline)
		for e in Chronicle.since(s, seen):
			if not (e.code in QUIET_CODES):
				worst = maxf(worst, float(e.h) - last)
				last = float(e.h)
		seen = float(s.hours)
	if worst > 48.0:
		return "quiet for %.0f h" % worst
	return ""


func test_being_seen_alone_never_brings_punishment() -> String:
	var s := WorldGen.new_campaign(52, ctx)
	s.rome.attention = 0.0
	for i in 200:
		Rome.sighting_gain(s, ctx)
	if float(s.rome.attention) > float(ctx.rules.rome.sighting_cap) or Rome.band_at_least(ctx, s, "castigo"):
		return "sightings alone reached %.0f" % float(s.rome.attention)
	return ""


func test_an_empty_convoy_going_home_is_not_an_encounter() -> String:
	var s := WorldGen.new_campaign(53, ctx)
	var convoy := Rome.party(s, "convoy_1")
	# Unloaded at the fort and halfway home along the road, still escorted.
	var mid := ctx.region.site_pos("fort_aquae").lerp(ctx.region.site_pos("depot"), 0.5)
	convoy.pos = [mid.x, mid.y]
	convoy.men = 8
	convoy.cargo = {"food": 0, "silver": 0, "items": []}
	Rome.set_goal(convoy, {"kind": "back"})
	TestUtil.place_near(s, convoy)
	WorldSim.step(s, ctx, 1)
	if s.encounter.pending != null and s.encounter.pending.sides[1].source.id == convoy.id:
		return "fought an empty cart"
	return ""
