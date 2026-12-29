extends RefCounted
## Campaign V0.6 (docs/OPEN-WORLD-V06.md): the 160x104 world keeps the V3 world as its north-west quarter, every site
## is classified (attested, disputed, legendary, fictional), every new place has its data, a V3 save migrates, and a
## save reloads to exactly the same doubles.

var ctx: SimContext
const CATEGORIES := ["attested", "disputed", "legendary", "fictional"]


func _decline(s: Dictionary) -> void:
	if not Encounters.withdraw(s, ctx).ok:
		Commands.fight(s, ctx, TestTacticalAdapter.new(ctx.rules))


func test_world_is_160x104_and_keeps_the_v3_world_cell_for_cell() -> String:
	# R2-H replaced the invented V3 grid, so "cell for cell" became "every V3 place survives" (carried by region_v06_anchors).
	var r := ctx.region
	if r.width < 160 or r.height < 104:
		return "world is %dx%d" % [r.width, r.height]
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/campaign/fixtures/region_v3_rows.json"))
	if old.rows.size() != 52:
		return "fixture is not the V3 world"
	for id in ["vau", "ribeira", "souto", "fonte", "lancia", "igaedis", "conistorgis", "monsanto", "oxthraca", "depot", "fort_aquae", "fort_alta", "castra_hiberna", "castra_ripae"]:
		if not r.sites.has(id):
			return "V3 place %s is gone" % id
	return ""


func test_new_quarters_are_authored_not_stretched() -> String:
	# Each quarter of R2-H holds its own water, relief and places. The north is sparse by design (poorly controlled by Rome).
	var r := ctx.region
	var hw := r.width / 2
	var hh := r.height / 2
	var quarters := {"north_west": Rect2i(0, 0, hw, hh), "north_east": Rect2i(hw, 0, hw, hh), "south_west": Rect2i(0, hh, hw, hh), "south_east": Rect2i(hw, hh, hw, hh)}
	for q in quarters:
		var rect: Rect2i = quarters[q]
		var seen := {}
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				seen[r.rows[y][x]] = true
		for ch in ["~", ".", "f", "h"]:
			if not seen.has(ch):
				return "%s has no '%s'" % [q, ch]
		if not (seen.has("=") or seen.has(":")):
			return q + " has no road or track"
		var places := r.sites.values().filter(func(s): return rect.has_point(Vector2i(s.cell[0], s.cell[1])))
		if places.size() < 2:
			return "%s has only %d places" % [q, places.size()]
	return ""


func test_every_site_is_classified_and_uncertainty_is_not_certainty() -> String:
	var seen := {}
	for id in ctx.region.sites:
		var h: Variant = ctx.region.sites[id].get("history")
		if not (h is Dictionary) or not h.get("category") in CATEGORIES:
			return id + " has no history category"
		seen[h.category] = true
		if h.category in ["attested", "disputed", "legendary"] and str(h.get("basis", "")) == "":
			return id + " is %s without a basis" % h.category
	for c in CATEGORIES:
		if not seen.has(c):
			return "no site is " + c
	var ox: Dictionary = ctx.region.sites.oxthraca.history
	if ox.category != "disputed" or not "speculative" in str(ox.basis):
		return "Oxthraca is not a disputed, speculative reconstruction"
	if Locations.spec(ctx, "oxthraca").era != "attested_uncertain":
		return "Oxthraca's V3 era code changed"
	return ""


func test_every_site_can_be_reached_from_the_start() -> String:
	var start := ctx.region.company_start
	for id in ctx.region.sites:
		var p := ctx.region.path(start, ctx.region.site_pos(id), "lus")
		if p.is_empty():
			return "no path to " + id
	return ""


func test_every_new_place_has_its_data_and_words() -> String:
	var strings := Strings.new()
	var paths := {}
	for hp in ctx.region.hidden.values():
		paths[hp.id] = true
	for id in ctx.region.sites:
		var site: Dictionary = ctx.region.sites[id]
		if site.kind in ["village", "castro"]:
			if Settlements.identity_of(ctx, id).is_empty() or Settlements.profile(ctx, id).is_empty():
				return id + " lacks identity or profile"
			if not strings.has("role." + id):
				return id + " has no role text"
			var sec: Dictionary = Settlements.profile(ctx, id).get("secret", {})
			if sec.get("kind") == "site" and not ctx.region.sites.has(sec.id):
				return id + " keeps a secret about an unknown site"
			if sec.get("kind") == "path" and not paths.has(sec.id):
				return id + " keeps a secret about an unknown path"
		elif site.kind in ["ruin", "sacred", "abandoned", "cave"] and not ctx.rules.places.has(id):
			return id + " has no place rules"
	for id in paths:
		if not strings.has("path." + id):
			return "path %s has no name" % id
	for c in CATEGORIES:
		if not strings.has("history." + c):
			return "no text for history." + c
	return ""


func test_a_v3_save_migrates_into_the_v06_world_and_plays_on() -> String:
	var path := "res://tests/campaign/fixtures/save_v3_world80.json"
	var r := SaveGame.read(path)
	if not r.ok:
		return "V3 save refused: " + str(r.why)
	if int(r.from_version) != 2:
		return "fixture is not version 2"
	var a: Dictionary = r.state
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	if old.state.intel.explored.count("1") > 0 and a.intel.explored.count("1") == 0:
		return "the explored ground was lost"   # the grid changed: to_v4 re-lays it as trails (see test_save_v4)
	if a.intel.explored.length() != ctx.region.width * ctx.region.height:
		return "explored mask not widened"
	for id in ["lancia", "igaedis", "conistorgis", "monsanto"]:
		if not a.intel.sites.has(id) or Exploration.knows(a, id):
			return "migrated save handles %s wrongly" % id
	if Rome.party(a, "patrol_5").is_empty() or not a.forts.any(func(f): return f.id == "castra_ripae"):
		return "the new Roman camp is missing"
	var at := Vision.company_pos(a)
	if at.x < 0.0 or at.y < 0.0 or at.x >= ctx.region.width or at.y >= ctx.region.height:
		return "the company left the map"
	var b := TestUtil.reloaded(a)
	TestUtil.run(a, ctx, 4 * 24 * 2, _decline)
	TestUtil.run(b, ctx, 4 * 24 * 2, _decline)
	if TestUtil.digest(a) != TestUtil.digest(b):
		return "migrated campaign diverged after reload"
	return ""


func test_a_reloaded_save_keeps_every_double_exactly() -> String:
	# Find doubles Godot's JSON reader returns one ulp off (literals cannot be used: they go through the same reader).
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var bad: Array[float] = []
	while bad.size() < 3:
		var x := rng.randf_range(0.0, 200.0) * rng.randf_range(0.5, 1.5)
		if JSON.parse_string(JSON.stringify([x], "", true, true))[0] != x:
			bad.append(x)
	var s := WorldGen.new_campaign(31, ctx)
	s.company.food = bad[0]
	s.company.pos = [bad[1], bad[2]]
	var b := TestUtil.reloaded(s)
	if b.company.food != s.company.food or b.company.pos[0] != s.company.pos[0] or b.company.pos[1] != s.company.pos[1]:
		return "doubles changed on reload"
	# A hand-edited JSON copy wins over the binary copy.
	var data: Dictionary = JSON.parse_string(SaveGame.serialize(s))
	data.state.company.silver = 999
	var edited := SaveGame.deserialize(JSON.stringify(data))
	if not edited.ok or int(edited.state.company.silver) != 999:
		return "an edited save lost the edit"
	return ""


# --- P2 movement -------------------------------------------------------------------------------------------------------

func test_visual_pace_is_slower_and_has_a_travel_speed() -> String:
	var v04 := [0.5, 1.5, 4.0]   # V0.4 world hours per real second: slow, normal, fast
	var now: Array = ctx.rules.speeds_hours_per_second
	if now.size() < 5 or float(now[0]) != 0.0:
		return "no pause and travel tiers: " + str(now)
	for i in 3:
		var share: float = float(now[i + 1]) / float(v04[i])
		if share < 0.5 or share > 0.65:
			return "tier %d is %.0f%% of V0.4" % [i + 1, share * 100.0]
	if float(now[4]) <= float(now[3]):
		return "travel is not faster than fast"
	return ""


func test_time_acceleration_never_changes_the_campaign() -> String:
	# The game feeds the simulation more ticks per frame at higher speeds: 1, 8 or 64 per call must give one world.
	var digests := []
	for batch in [1, 8, 64]:
		var s := WorldGen.new_campaign(41, ctx)
		Commands.move_to(s, ctx, ctx.region.site_pos("ribeira"))
		var done := 0
		while done < 4 * 24 * 4:
			done += WorldSim.step(s, ctx, mini(batch, 4 * 24 * 4 - done))
			if s.encounter.pending != null:
				_decline(s)
		digests.append(TestUtil.digest(s))
	if digests[0] != digests[1] or digests[0] != digests[2]:
		return "batch size changed the campaign"
	return ""


func test_night_and_an_empty_larder_slow_the_march() -> String:
	var s := WorldGen.new_campaign(42, ctx)
	s.hours = 12.0   # noon
	var day := Company.travel_factor(s, ctx)
	s.hours = 23.0
	var night := Company.travel_factor(s, ctx)
	s.company.food = 0.0
	var hungry := Company.travel_factor(s, ctx)
	var tr: Dictionary = ctx.rules.travel
	if absf(night - day * float(tr.night_slow)) > 1e-9 or absf(hungry - night * float(tr.hungry_slow)) > 1e-9:
		return "day %.3f night %.3f hungry %.3f" % [day, night, hungry]
	return ""


func _labels(n: Node) -> PackedStringArray:
	var out := PackedStringArray()
	for ch in n.get_children():
		if ch is Label:
			out.append((ch as Label).text)
		out.append_array(_labels(ch))
	return out


func test_place_panel_previews_a_far_place_with_its_sources_and_disabled_actions() -> String:
	var s := WorldGen.new_campaign(42, ctx)
	var strings := Strings.new()
	var far := ""
	for id in ctx.region.sites:
		if ctx.region.sites[id].kind == "village" and Vision.company_pos(s).distance_to(ctx.region.site_pos(id)) > 5.0:
			far = id
			break
	Exploration.reveal(s, ctx, far, "seen")
	var panel: SiteActions = SiteActions.new()
	panel._ready()
	panel.show_for(s, ctx, strings, far, Vector2(800, 400), Rect2(8, 44, 1584, 760))
	var texts := _labels(panel)
	var history := strings.t("history." + str(ctx.region.sites[far].history.category))
	var out := ""
	if not panel.visible:
		out = "panel hidden for a far place"
	elif not texts.has(history):
		out = "no sources line (%s) in %s" % [history, texts]
	else:
		var buttons: Array = panel.find_children("*", "Button", true, false)
		var open: Array = buttons.filter(func(b): return not b.disabled and b.text != "?" and b.name != "Close" and b.text != strings.t("act.leave"))
		var preview: Array = buttons.filter(func(b): return b.disabled)
		if not open.is_empty():
			out = "actions open far away: %s" % [open.map(func(b): return b.text)]
		elif preview.is_empty():
			out = "no previewed actions"
	panel.free()
	return out


func test_place_panel_stays_on_screen_and_hides_when_panned_away() -> String:
	var limit := Rect2(8, 44, 1584, 760)
	var size := Vector2(360, 300)
	for anchor in [Vector2(1590, 50), Vector2(10, 800), Vector2(800, 420), Vector2(1580, 790)]:
		var at: Vector2 = SiteActions.place_beside(anchor, size, limit)
		if not limit.encloses(Rect2(at, size)):
			return "panel off screen at anchor %s: %s" % [anchor, at]
	if SiteActions.place_beside(Vector2(1500, 400), size, limit).x + size.x > 1500:
		return "panel covers its site at the right edge"
	var s := WorldGen.new_campaign(42, ctx)
	var panel: SiteActions = SiteActions.new()
	panel._ready()
	panel.show_for(s, ctx, Strings.new(), str(ctx.region.sites.keys()[0]), Vector2(-900, 400), limit)
	var out := "panel shown for a place panned far out of view" if panel.visible else ""
	panel.free()
	return out


func test_place_panel_closes_when_the_company_marches_away_not_before() -> String:
	var site := Vector2(10, 10)
	var keep := GameRoot.keep_selection
	if keep.call(Vector2(30, 30), [[10.0, 10.0]], site, "a", "")[0] != "a":
		return "closed while marching towards the place"
	var at: Array = keep.call(Vector2(10.2, 10), [], site, "a", "")
	if at != ["a", "a"]:
		return "not marked as stood at: %s" % [at]
	if keep.call(Vector2(10.5, 10), [], site, "a", "a")[0] != "a":
		return "closed while still at the place"
	if keep.call(Vector2(14, 10), [[20.0, 10.0]], site, "a", "a")[0] != "":
		return "still open after marching away"
	if keep.call(Vector2(14, 10), [[20.0, 10.0]], Vector2(20, 10), "b", "a")[0] != "b":
		return "a newly selected place closed at once"
	return ""


func test_battlefield_follows_type_and_terrain_and_records_the_wanted_map() -> String:
	var plain := Encounters.battlefield(ctx, "campo-aberto", "plain", "")
	if plain.id != "o_vau" or plain.wanted != "":
		return "open field on a plain: %s" % [plain]
	var pass_ := Encounters.battlefield(ctx, "emboscada", "mountain", "")
	if pass_.id != "mountain_pass" or pass_.wanted != "":
		return "ambush in the mountains should be fought on the pass (V0.7): %s" % [pass_]
	var column := Encounters.battlefield(ctx, "assalto-coluna", "mountain", "")
	if column.id != "o_vau":
		return "a column assault needs the cart's road at O Vau: %s" % [column]
	var ox := Encounters.battlefield(ctx, "campo-aberto", "hills", "oxthraca")
	if ox.wanted != "oxthraca_ruins" or ox.id != "mountain_pass":
		return "a fight at Oxthraca should want its ruins and be fought on the pass meanwhile: %s" % [ox]
	for b in ctx.rules.battlefields.list:
		if str(b.scenario) != "" and not FileAccess.file_exists(str(b.scenario)):
			return "battlefield %s names a missing scenario" % b.id
	return ""


func test_a_frozen_request_carries_its_battlefield_and_still_resolves_once() -> String:
	var s := WorldGen.new_campaign(42, ctx)
	for p in s.romans:
		if p.active:
			var req := Encounters.freeze(s, ctx, p, "prepared")
			if not req.has("battlefield") or str(req.battlefield.id) == "":
				return "request without a battlefield"
			var out := Commands.fight(s, ctx, TestTacticalAdapter.new(ctx.rules))
			if not out.ok:
				return "adapter refused a request with a battlefield: %s" % out.why
			if Encounters.apply(s, ctx, out.result).ok:
				return "result applied twice"
			return ""
	return "no active Roman party"


func test_oxthraca_finds_match_the_scenario_discoveries_and_the_scene_is_playable() -> String:
	var sp := Locations.spec(ctx, "oxthraca")
	var scene: Dictionary = sp.get("local_scene", {})
	if scene.get("id") != "oxthraca_local_scene" or Locations.scene_of(ctx, "oxthraca") != "res://scenes/oxthraca_exploration.tscn":
		return "local scene not registered as playable: %s" % [scene]
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(str(scene.scenario)))
	var disc: Array = data.discoveries
	if sp.finds.size() != disc.size():
		return "%d finds for %d discoveries" % [sp.finds.size(), disc.size()]
	for i in disc.size():
		if int(disc[i].find) != i or str(sp.finds[i].get("discovery", "")) != str(disc[i].id):
			return "find %d is not discovery %s" % [i, disc[i].id]
	# finds 0 and 1 keep the V3 rewards, so a save that took them stays right
	if sp.finds[0].kind != "items" or sp.finds[1].kind != "silver":
		return "V3 rewards moved"
	# V0.7: the player walks the place; the abstract resolver no longer plays it (oxthraca_visit_test.gd)
	var s := WorldGen.new_campaign(42, ctx)
	Exploration.reveal(s, ctx, "oxthraca", "seen")
	var pos := ctx.region.site_pos("oxthraca")
	s.company.pos = [pos.x, pos.y]
	if Commands.investigate(s, ctx, "oxthraca", AbstractLocationResolver.new()).why != "needs_scene":
		return "the abstract resolver still plays Oxthraca"
	return ""
