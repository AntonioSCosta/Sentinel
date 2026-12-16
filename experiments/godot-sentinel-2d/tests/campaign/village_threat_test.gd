extends RefCounted
## Ignoring a threatened village and defending it lead to different worlds.

var ctx: SimContext


func _decline(s: Dictionary) -> void:
	if not Encounters.withdraw(s, ctx).ok:
		Commands.fight(s, ctx, TestTacticalAdapter.new(ctx.rules))


## The village nearest to patrol_3's fort: the raid has to be able to arrive within the test's three days.
func _target() -> String:
	var home := ctx.region.site_pos(Rome.party(WorldGen.new_campaign(31, ctx), "patrol_3").home)
	var best := ""
	for id in ctx.region.sites:
		var site = ctx.region.sites[id]
		if site.kind == "village" and (best == "" or ctx.region.site_pos(id).distance_to(home) < ctx.region.site_pos(best).distance_to(home)):
			best = id
	return best


func _threatened() -> Dictionary:
	var s := WorldGen.new_campaign(31, ctx)
	Rome._send_raid(s, ctx, Rome.party(s, "patrol_3"), Settlements.by_id(s, _target()), "punish")
	return s


func test_ignoring_a_punishment_raid_hurts_the_village() -> String:
	var s := _threatened()
	var souto := Settlements.by_id(s, _target())
	var food: float = souto.food
	var families: int = souto.families
	var fear: float = souto.fear
	Commands.rest(s)   # far away from the village
	TestUtil.run(s, ctx, 4 * 24 * 3, _decline, func(st): return Settlements.by_id(st, _target()).raid == null)
	souto = Settlements.by_id(s, _target())
	if souto.situation != "punished":
		return "raid did not happen: " + str(souto.situation)
	if float(souto.food) >= food or int(souto.families) >= families or float(souto.fear) <= fear:
		return "no losses"
	return ""


func test_defending_the_village_changes_its_fate() -> String:
	var s := _threatened()
	var souto := Settlements.by_id(s, _target())
	var trust: float = souto.trust
	var at := ctx.region.site_pos(_target())
	s.company.pos = [at.x, at.y]
	Commands.rest(s)
	var types := []
	var on := func(st: Dictionary) -> void:
		types.append(st.encounter.pending.encounter_type)
		Commands.fight(st, ctx, TestUtil.ScriptedWin.new())
	TestUtil.run(s, ctx, 4 * 24 * 3, on, func(st): return Settlements.by_id(st, _target()).raid == null)
	souto = Settlements.by_id(s, _target())
	if not ("defesa-aldeia" in types):
		return "no village defence encounter, got " + str(types)
	if souto.situation != "free" or float(souto.trust) <= trust or int(souto.volunteers) <= 0:
		return "defence did not change the village: %s trust %s volunteers %s" % [souto.situation, souto.trust, souto.volunteers]
	return ""


func test_the_two_choices_diverge() -> String:
	var a := _threatened()
	var b := _threatened()
	Commands.rest(a)
	var at := ctx.region.site_pos(_target())
	b.company.pos = [at.x, at.y]
	Commands.rest(b)
	TestUtil.run(a, ctx, 4 * 24 * 3, _decline)
	TestUtil.run(b, ctx, 4 * 24 * 3, func(st): Commands.fight(st, ctx, TestUtil.ScriptedWin.new()))
	var sa := Settlements.by_id(a, _target())
	var sb := Settlements.by_id(b, _target())
	print("     ignored: %s, posture %s, trust %.0f, fear %.0f, families %d | defended: %s, posture %s, trust %.0f, fear %.0f, families %d, volunteers %d" % [
		sa.situation, sa.posture, sa.trust, sa.fear, sa.families, sb.situation, sb.posture, sb.trust, sb.fear, sb.families, sb.volunteers])
	if sa.situation == sb.situation or sa.posture == sb.posture and absf(float(sa.trust) - float(sb.trust)) < 10.0:
		return "outcomes too similar"
	return ""
