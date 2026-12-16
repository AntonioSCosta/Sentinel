extends RefCounted
## World Expansion V3 (docs/WORLD-EXPANSION-V3.md): the 80x52 world, slower travel and what slows it, alternative
## routes, contextual settlement actions, historical places, the location contract and its persistent finds,
## atmosphere, save migration from version 1, the V2 settlement profile effects left untested, and the tick budget.

var ctx: SimContext


func _decline(s: Dictionary) -> void:
	if not Encounters.withdraw(s, ctx).ok:
		Commands.fight(s, ctx, TestTacticalAdapter.new(ctx.rules))


func _put(s: Dictionary, site: String) -> void:
	var at := ctx.region.site_pos(site)
	s.company.pos = [at.x, at.y]
	s.company.path = []
	s.company.stance = "march"


## Hours to walk `path` from `a` for this company, terrain as the company knows it (hidden paths it found included).
func _hours(s: Dictionary, a: Vector2, path: Array) -> float:
	var h := 0.0
	var prev := a
	for q in path:
		var v := Vector2(q[0], q[1])
		h += prev.distance_to(v) / Company.speed_kmh(s, ctx, ctx.region.kind_for(Region.cell_of(prev.lerp(v, 0.5)), s.intel.paths))
		prev = v
	return h


# --- P1 the world -----------------------------------------------------------------------------------------------------

func test_world_is_four_times_larger_and_keeps_the_v2_valley() -> String:
	var r := ctx.region
	if r.width * r.height < 4 * 40 * 26:
		return "world %dx%d is not 4x the V2 valley" % [r.width, r.height]
	# R2-H replaced the V2 valley's grid; what must survive is each V2 place, still reachable from the start.
	for id in ["vau", "ribeira", "souto", "mata_escura", "fonte", "depot", "fort_aquae", "fort_alta"]:
		if not r.sites.has(id):
			return "V2 place %s is gone" % id
	var old: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tests/campaign/fixtures/region_v2_rows.json"))
	if old.size() != 26:
		return "fixture is not the V2 valley"
	return ""


func test_every_place_is_reachable_and_rome_reaches_its_forts() -> String:
	var start := ctx.region.company_start
	for id in ctx.region.sites:
		if ctx.region.path(start, ctx.region.site_pos(id), "lus").is_empty() and start.distance_to(ctx.region.site_pos(id)) > 1.0:
			return "the band cannot reach " + id
	for id in WorldGen.forts(ctx):
		if ctx.region.path(ctx.region.site_pos("depot"), ctx.region.site_pos(id), "rom").is_empty():
			return "convoys cannot reach " + id
	return ""


func test_the_new_land_has_every_kind_of_place_the_brief_asks_for() -> String:
	var kinds := {}
	for id in ctx.region.sites:
		kinds[ctx.region.sites[id].kind] = true
	for k in ["village", "castro", "fort", "refuge", "ruin", "sacred", "cave", "abandoned"]:
		if not kinds.has(k):
			return "no " + k
	for id in ["tribola", "herders_track", "smugglers_ford"]:
		if not ctx.region.hidden.values().any(func(h): return h.id == id):
			return "no hidden path " + id
	return ""


# --- P3 travel --------------------------------------------------------------------------------------------------------

func test_march_is_slower_than_v2_within_the_asked_band() -> String:
	var s := WorldGen.new_campaign(3, ctx)
	var v2 := float(ctx.rules.company.base_speed_kmh)   # V2: a fresh company on plain ground
	var ratio := Company.speed_kmh(s, ctx, "plain") / v2
	if ratio < 0.5 or ratio > 0.7:
		return "pace ratio %.2f outside 0.5–0.7" % ratio
	return ""


func test_size_fatigue_and_load_each_slow_the_march() -> String:
	var s := WorldGen.new_campaign(3, ctx)
	var base := Company.speed_kmh(s, ctx, "plain")
	s.company.fatigue = 80.0
	if Company.speed_kmh(s, ctx, "plain") >= base:
		return "fatigue does not slow"
	s.company.fatigue = 0.0
	s.company.food = 500.0
	if Company.speed_kmh(s, ctx, "plain") >= base:
		return "load does not slow"
	s.company.food = 10.0
	for i in 20:
		Company.make_warrior(s, ctx, "lanceiro", "vau")
	if Company.speed_kmh(s, ctx, "plain") >= base:
		return "a column of %d is not slower" % s.company.warriors.size()
	return ""


func test_marching_tires_and_resting_recovers() -> String:
	var s := WorldGen.new_campaign(3, ctx)
	Company.tire(s, ctx, 8.0, true, "mountain")
	var tired := float(s.company.fatigue)
	if tired <= 0.0:
		return "no fatigue after 8 h in the mountains"
	Commands.rest(s)
	Company.tire(s, ctx, 8.0, false, "plain")
	if float(s.company.fatigue) >= tired:
		return "rest does not recover"
	# Crossing the threshold where morale starts to drain is told once, so the player knows why men may leave.
	s.company.fatigue = 65.0
	for i in 8:
		Company.tire(s, ctx, 1.0, true, "hills")
	var told: int = s.chronicle.filter(func(e): return e.code == "worn_out").size()
	if told != 1:
		return "worn-out warning told %d times" % told
	return ""


func test_a_small_band_outpaces_large_roman_columns() -> String:
	var s := WorldGen.new_campaign(3, ctx)
	_put(s, "vau")
	var ours := Company.speed_kmh(s, ctx, "plain")
	for id in ["praetor", "patrol_1"]:
		var p := Rome.party(s, id)
		p.pos = [Vision.company_pos(s).x, Vision.company_pos(s).y]
		if Rome._speed(ctx, p) >= ours:
			return "%s (%d men) is as fast as the band" % [id, p.men]
	return ""


## Found hidden paths are real alternative routes: hours of march with the path closed vs open, same company.
func _saving(s: Dictionary, from: String, to: String, path_id: String) -> Vector2:
	var a := ctx.region.site_pos(from)
	var b := ctx.region.site_pos(to)
	s.intel.paths.erase(path_id)
	var closed := _hours(s, a, ctx.region.path(a, b, "lus", s.intel.paths))
	s.intel.paths[path_id] = true
	var open := _hours(s, a, ctx.region.path(a, b, "lus", s.intel.paths))
	s.intel.paths.erase(path_id)
	return Vector2(closed, open)


func test_found_paths_are_shorter_routes_rome_never_takes() -> String:
	var s := WorldGen.new_campaign(3, ctx)
	var ford := _saving(s, "castra_vetera", "lapa_sul", "smugglers_ford")   # across the great river instead of round by the bridge
	if ford.y > ford.x * 0.6:
		return "the smugglers' ford saves too little: %.1f h vs %.1f h" % [ford.y, ford.x]
	var deep := _saving(s, "cromeleque", "montado", "deep_ford")   # a modest way round the Roman bridge
	if deep.y > deep.x * 0.8:
		return "the deep ford saves too little: %.1f h vs %.1f h" % [deep.y, deep.x]
	# The herders' track runs through rough ground between no two places: measure it end to end.
	var ends := []
	for c in ctx.region.hidden:
		if ctx.region.hidden[c].id == "herders_track":
			ends.append(Vector2(c) + Vector2(0.5, 0.5))
	var far := [ends[0], ends[0]]
	for p in ends:
		for q in ends:
			if p.distance_to(q) > far[0].distance_to(far[1]):
				far = [p, q]
	s.intel.paths.erase("herders_track")
	var closed_h := _hours(s, far[0], ctx.region.path(far[0], far[1], "lus", s.intel.paths))
	s.intel.paths["herders_track"] = true
	var open_h := _hours(s, far[0], ctx.region.path(far[0], far[1], "lus", s.intel.paths))
	s.intel.paths.erase("herders_track")
	var track := Vector2(closed_h, open_h)
	if track.y > track.x * 0.9:
		return "the herders' track saves too little: %.1f h vs %.1f h" % [track.y, track.x]
	# Rome's grid never holds them: a Roman path across the river still goes round.
	var a := ctx.region.site_pos("castra_vetera")
	for q in ctx.region.path(a, ctx.region.site_pos("lapa_sul"), "rom"):
		var c := Vector2i(floori(q[0]), floori(q[1]))
		if ctx.region.hidden.has(c) and ctx.region.hidden[c].id == "smugglers_ford":
			return "a Roman column used the smugglers' ford"
	return ""


# --- P4 contextual actions --------------------------------------------------------------------------------------------

func _ids(actions: Array, only_enabled: bool = false) -> Array:
	return actions.filter(func(a): return a.enabled or not only_enabled).map(func(a): return a.id)


func test_actions_depend_on_the_kind_of_place() -> String:
	var s := WorldGen.new_campaign(5, ctx)
	for id in ["vau", "castra_hiberna", "oxthraca", "cova_loba"]:
		s.intel.sites[id] = "known"
	_put(s, "vau")
	var village := _ids(Interactions.available(s, ctx, "vau"))
	for a in ["recruit", "trade", "treat", "ask", "help", "enter", "leave"]:
		if not village.has(a):
			return "village lacks " + a
	if _ids(Interactions.available(s, ctx, "castra_hiberna")).has("recruit"):
		return "a fort offers recruits"
	if not _ids(Interactions.available(s, ctx, "oxthraca")).has("enter"):
		return "a ruin with a playable scene cannot be entered"
	if not _ids(Interactions.available(s, ctx, "cova_loba")).has("shelter"):
		return "a cave gives no shelter"
	if not Interactions.available(s, ctx, "erisana").is_empty():
		return "an unknown place shows actions"
	return ""


func test_actions_follow_the_simulation_state() -> String:
	var s := WorldGen.new_campaign(5, ctx)
	s.intel.sites["oxthraca"] = "known"
	_put(s, "vau")
	var far: Dictionary = Interactions.available(s, ctx, "oxthraca").filter(func(a): return a.id == "enter")[0]
	if far.enabled or far.why != "too_far":
		return "a far ruin can be searched (%s)" % far.why
	# A village that collaborates with Rome has no healers, smiths or news for the band.
	s.intel.sites["fonte"] = "known"
	_put(s, "fonte")
	s.company.silver = 60
	var fonte := Settlements.by_id(s, "fonte")
	fonte.trust = 0.0
	fonte.fear = 90.0
	Settlements.refresh_posture(s, ctx, fonte)
	if fonte.posture != "colabora":
		return "setup: Fonte is %s" % fonte.posture
	for a in Interactions.available(s, ctx, "fonte"):
		if a.id in ["treat", "ask", "smith"] and a.enabled:
			return "collaborators offer " + a.id
	fonte.trust = 70.0
	fonte.fear = 10.0
	Settlements.refresh_posture(s, ctx, fonte)
	s.company.warriors[1].health = 30.0
	var open := _ids(Interactions.available(s, ctx, "fonte"), true)
	if not open.has("smith") or not open.has("treat"):
		return "friendly smiths still refuse: %s" % str(open)
	return ""


func test_smith_treat_and_help_change_the_campaign() -> String:
	var s := WorldGen.new_campaign(5, ctx)
	s.intel.sites["fonte"] = "known"
	_put(s, "fonte")
	var fonte := Settlements.by_id(s, "fonte")
	fonte.trust = 70.0
	fonte.fear = 10.0
	Settlements.refresh_posture(s, ctx, fonte)
	s.company.silver = 40
	var items: int = s.company.items.size()
	if not Interactions.run(s, ctx, "fonte", "smith").ok or s.company.items.size() != items + 1:
		return "the smiths sold nothing"
	var w: Dictionary = s.company.warriors[2]
	w.health = 30.0
	if not Interactions.run(s, ctx, "fonte", "treat").ok or float(w.health) <= 30.0:
		return "treatment healed nobody"
	var trust := float(fonte.trust)
	if not Interactions.run(s, ctx, "fonte", "help").ok or float(fonte.trust) <= trust:
		return "help earned no trust"
	if Interactions.run(s, ctx, "fonte", "help").ok:
		return "helped twice in a day"
	return ""


# --- P2 historical places ---------------------------------------------------------------------------------------------

func test_oxthraca_is_a_sourced_place_found_by_walking_or_by_erisana() -> String:
	var s := WorldGen.new_campaign(7, ctx)
	if ctx.region.sites.oxthraca.kind != "ruin" or Locations.spec(ctx, "oxthraca").era != "attested_uncertain":
		return "Oxthraca is not an attested ruin of uncertain place"
	if Exploration.status(s, "oxthraca") != "unknown":
		return "Oxthraca known at start"
	# Erisana's people show the way once they are friends.
	var e := Settlements.by_id(s, "erisana")
	e.trust = 80.0
	e.fear = 0.0
	Settlements.refresh_posture(s, ctx, e)
	_put(s, "erisana")
	Exploration.talk(s, ctx, e)
	if not Exploration.knows(s, "oxthraca"):
		return "friendly Erisana kept Oxthraca secret"
	# Or the band sees it.
	var t := WorldGen.new_campaign(7, ctx)
	_put(t, "oxthraca")
	Exploration.tick(t, ctx)
	if not Exploration.knows(t, "oxthraca"):
		return "standing at Oxthraca does not reveal it"
	return ""


func test_every_place_with_finds_names_its_era_and_has_a_line_of_text() -> String:
	var strings := Strings.new()
	for id in ctx.rules.places:
		if not ctx.rules.places[id] is Dictionary:
			continue
		if not ctx.rules.places[id].era in ["attested_uncertain", "attested_type", "legendary", "fictional"]:
			return id + " has no era"
		if strings.t("place." + id) == "place." + id or strings.t("place." + id) == "":
			return id + " has no text"
	return ""


# --- P5/P6 the location contract and its finds ------------------------------------------------------------------------

func test_a_search_takes_each_find_once_and_the_land_remembers() -> String:
	var s := WorldGen.new_campaign(9, ctx)
	s.intel.sites["castra_vetera"] = "known"
	_put(s, "castra_vetera")
	var silver: int = s.company.silver
	var items: int = s.company.items.size()
	var r := Commands.investigate(s, ctx, "castra_vetera", AbstractLocationResolver.new())
	if not r.ok:
		return "search refused: " + str(r.why)
	if int(s.company.silver) <= silver or s.company.items.size() <= items:
		return "the search found nothing"
	if float(s.company.busy_until) <= float(s.hours):
		return "the search took no time"
	if Commands.investigate(s, ctx, "castra_vetera", AbstractLocationResolver.new()).why != "searched":
		return "searched twice"
	var b := TestUtil.reloaded(s)
	if Locations.why_not(b, ctx, "castra_vetera") != "searched":
		return "a reload forgot the search"
	return ""


func test_visit_request_freezes_the_company_and_results_apply_once() -> String:
	var s := WorldGen.new_campaign(9, ctx)
	s.intel.sites["oxthraca"] = "known"
	_put(s, "oxthraca")
	var req := Locations.enter(s, ctx, "oxthraca")
	for k in ["contract", "contract_version", "visit_id", "campaign_id", "location", "world_time", "company", "offers", "limits"]:
		if not req.has(k):
			return "request lacks " + k
	if req.company.warriors.size() != s.company.warriors.size() or req.company.items.size() != s.company.items.size():
		return "request does not carry the company"
	# Time stops while the visit is pending, and the pending visit survives a reload.
	var h := float(s.hours)
	WorldSim.step(s, ctx, 4)
	if float(s.hours) != h:
		return "time ran during a visit"
	var b := TestUtil.reloaded(s)
	if b.locations.pending == null or b.locations.pending.visit_id != req.visit_id:
		return "pending visit lost on reload"
	# A result taking what was not offered is refused; a good one applies once.
	var bad := AbstractLocationResolver.new().resolve(req)
	bad.taken = [99]
	if Locations.validate(s, bad) != "not_offered:99":
		return "accepted a find that was not offered"
	var good := AbstractLocationResolver.new().resolve(req)
	if not Locations.apply(s, ctx, good).ok:
		return "good result refused"
	if Locations.apply(s, ctx, good).why != "already_applied":
		return "applied twice"
	return ""


func test_prisoners_can_only_be_freed_at_night_and_rome_hears_of_it() -> String:
	var s := WorldGen.new_campaign(11, ctx)
	s.intel.sites["castra_hiberna"] = "known"
	_put(s, "castra_hiberna")
	if not Clock.is_night(ctx, s.hours) and Locations.why_not(s, ctx, "castra_hiberna") != "needs_night":
		return "the pen opens by day"
	while not Clock.is_night(ctx, s.hours):
		s.hours = float(s.hours) + 1.0
	var men: int = s.company.warriors.size()
	var att := float(s.rome.attention)
	if not Commands.investigate(s, ctx, "castra_hiberna", AbstractLocationResolver.new()).ok:
		return "could not free the prisoners at night"
	if s.company.warriors.size() != men + 3 or float(s.rome.attention) <= att:
		return "prisoners %d, attention %.1f → %.1f" % [s.company.warriors.size() - men, att, float(s.rome.attention)]
	return ""


func test_found_paths_and_intel_change_the_campaign() -> String:
	var s := WorldGen.new_campaign(13, ctx)
	s.intel.sites["berroes"] = "known"
	_put(s, "berroes")
	Commands.investigate(s, ctx, "berroes", AbstractLocationResolver.new())
	if not s.intel.paths.has("herders_track"):
		return "the boar stones did not show the herders' track"
	var t := WorldGen.new_campaign(13, ctx)
	t.intel.sites["vale_ermo"] = "known"
	_put(t, "vale_ermo")
	Commands.investigate(t, ctx, "vale_ermo", AbstractLocationResolver.new())
	if t.intel.routes.is_empty():
		return "the tally stick told nothing of Roman rounds"
	return ""


# --- P7 atmosphere ----------------------------------------------------------------------------------------------------

func test_the_land_shows_a_punishment_and_its_refugees_walk() -> String:
	var s := WorldGen.new_campaign(15, ctx)
	s.intel.explored = "1".repeat(ctx.region.width * ctx.region.height)
	var souto := Settlements.by_id(s, "souto")
	souto.situation = "punished"
	Atmosphere.flee(s, ctx, souto, 3)
	var kinds: Array = Atmosphere.cues(s, ctx).map(func(c): return c.kind)
	for k in ["smoke", "burned", "refugees"]:
		if not kinds.has(k):
			return "no %s cue: %s" % [k, str(kinds)]
	var to := Settlements.by_id(s, s.refugees[0].to)
	var fam := int(to.families)
	for i in 4 * 24 * 5:
		if s.refugees.is_empty():
			break
		s.hours = float(s.hours) + 0.25
		Atmosphere.tick(s, ctx, 0.25)
	if not s.refugees.is_empty() or int(to.families) != fam + 3:
		return "refugees never arrived (%d left)" % s.refugees.size()
	return ""


func test_cues_stay_hidden_on_ground_the_band_has_not_seen() -> String:
	var s := WorldGen.new_campaign(15, ctx)
	var e := Settlements.by_id(s, "erisana")   # far in the south-east, unexplored at the start
	e.situation = "punished"
	for c in Atmosphere.cues(s, ctx):
		if c.ref == "erisana":
			return "a cue shows unexplored Erisana"
	s.intel.explored = "1".repeat(ctx.region.width * ctx.region.height)
	if not Atmosphere.cues(s, ctx).any(func(c): return c.ref == "erisana"):
		return "no cue for Erisana even once seen"
	return ""


# --- save migration ---------------------------------------------------------------------------------------------------

func test_a_v2_save_migrates_into_the_wider_world_and_plays_on() -> String:
	var r := SaveGame.read("res://tests/campaign/fixtures/save_v2_world40.json")
	if not r.ok:
		return "V2 save refused: " + str(r.why)
	if int(r.from_version) != 1:
		return "fixture is not version 1"
	var a: Dictionary = r.state
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/campaign/fixtures/save_v2_world40.json"))
	if old.state.intel.explored.count("1") > 0 and a.intel.explored.count("1") == 0:
		return "the explored ground was lost"   # the grid changed: to_v4 re-lays it as trails (see test_save_v4)
	var villages := ctx.region.sites.values().filter(func(x): return x.kind in ["village", "castro"]).size()
	if a.settlements.size() != villages or a.forts.size() != WorldGen.forts(ctx).size() or Rome.party(a, "patrol_4").is_empty():
		return "the old world did not grow"
	if not a.has("locations") or not a.company.has("fatigue"):
		return "migrated save lacks the V3 company and location state"
	for id in ["oxthraca", "covao", "erisana"]:
		if Exploration.knows(a, id):
			return "migrated save already knows " + id
	var b := TestUtil.reloaded(a)
	TestUtil.run(a, ctx, 4 * 24 * 3, _decline)
	TestUtil.run(b, ctx, 4 * 24 * 3, _decline)
	if TestUtil.digest(a) != TestUtil.digest(b):
		return "migrated save diverged after reload"
	return ""


# --- V2 profile effects not covered before ----------------------------------------------------------------------------

func test_rumour_bonus_makes_a_village_tell_more() -> String:
	# Vau (rumours_bonus 1) and Ribeira (0) at the same posture tell per_posture + bonus rumours on arrival.
	var told := {}
	for id in ["vau", "ribeira"]:
		var s := WorldGen.new_campaign(17, ctx)
		var v := Settlements.by_id(s, id)
		v.trust = 50.0
		v.fear = 20.0
		Settlements.refresh_posture(s, ctx, v)
		v.secret_given = true   # count rumours only
		Exploration.talk(s, ctx, v)
		told[id] = s.intel.rumours.size()
	if int(told.vau) != int(told.ribeira) + 1:
		return "vau told %d, ribeira %d" % [told.vau, told.ribeira]
	return ""


func test_a_haven_village_hides_the_band_before_it_is_a_friend() -> String:
	var s := WorldGen.new_campaign(17, ctx)
	for id in ["souto", "ribeira"]:
		var v := Settlements.by_id(s, id)
		v.trust = 30.0
		v.fear = 30.0
		Settlements.refresh_posture(s, ctx, v)
		if v.posture in ["amiga", "comprometida", "colabora"]:
			return "setup: %s is %s" % [id, v.posture]
	if not Company._in_haven(s, ctx, ctx.region.site_pos("souto")):
		return "Souto (haven) does not hide a band it does not trust yet"
	if Company._in_haven(s, ctx, ctx.region.site_pos("ribeira")):
		return "Ribeira (no haven) hides a stranger band"
	return ""


func test_a_friendly_village_shares_its_secret_once() -> String:
	var s := WorldGen.new_campaign(17, ctx)
	var r := Settlements.by_id(s, "ribeira")
	r.trust = 80.0
	r.fear = 0.0
	Settlements.refresh_posture(s, ctx, r)
	Exploration.talk(s, ctx, r)
	if not Exploration.knows(s, "penhas"):
		return "Ribeira did not show Penhas Negras"
	var n: int = s.chronicle.filter(func(e): return e.code == "discovered").size()
	r.talk_day = -1
	Exploration.talk(s, ctx, r)
	if s.chronicle.filter(func(e): return e.code == "discovered").size() != n:
		return "the secret was told twice"
	return ""


# --- performance ------------------------------------------------------------------------------------------------------

func test_a_tick_of_the_larger_world_stays_under_two_ms() -> String:
	var s := WorldGen.new_campaign(19, ctx)
	Commands.move_to(s, ctx, ctx.region.site_pos("oxthraca"))
	var t0 := Time.get_ticks_usec()
	var n := TestUtil.run(s, ctx, 400, _decline)
	var avg := (Time.get_ticks_usec() - t0) / 1000.0 / maxf(1.0, n)
	if avg > 2.0:
		return "%.2f ms per tick (budget 2 ms)" % avg
	return ""
