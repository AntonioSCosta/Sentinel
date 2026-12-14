extends RefCounted
## Ignoring a threatened village and defending it lead to different worlds.

var ctx: SimContext


func _decline(s: Dictionary) -> void:
	if not Encounters.withdraw(s, ctx).ok:
		Commands.fight(s, ctx, TestTacticalAdapter.new(ctx.rules))


func _threatened() -> Dictionary:
	var s := WorldGen.new_campaign(31, ctx)
	Rome._send_raid(s, ctx, Rome.party(s, "patrol_3"), Settlements.by_id(s, "souto"), "punish")
	return s


func test_ignoring_a_punishment_raid_hurts_the_village() -> String:
	var s := _threatened()
	var souto := Settlements.by_id(s, "souto")
	var food: float = souto.food
	var families: int = souto.families
	var fear: float = souto.fear
	Commands.rest(s)   # far away in the western wood
	TestUtil.run(s, ctx, 4 * 24 * 3, _decline, func(st): return Settlements.by_id(st, "souto").raid == null)
	souto = Settlements.by_id(s, "souto")
	if souto.situation != "punished":
		return "raid did not happen: " + str(souto.situation)
	if float(souto.food) >= food or int(souto.families) >= families or float(souto.fear) <= fear:
		return "no losses"
	return ""


func test_defending_the_village_changes_its_fate() -> String:
	var s := _threatened()
	var souto := Settlements.by_id(s, "souto")
	var trust: float = souto.trust
	var at := ctx.region.site_pos("souto")
	s.company.pos = [at.x, at.y]
	Commands.rest(s)
	var types := []
	var on := func(st: Dictionary) -> void:
		types.append(st.encounter.pending.encounter_type)
		Commands.fight(st, ctx, TestUtil.ScriptedWin.new())
	TestUtil.run(s, ctx, 4 * 24 * 3, on, func(st): return Settlements.by_id(st, "souto").raid == null)
	souto = Settlements.by_id(s, "souto")
	if not ("defesa-aldeia" in types):
		return "no village defence encounter, got " + str(types)
	if souto.situation != "free" or float(souto.trust) <= trust or int(souto.volunteers) <= 0:
		return "defence did not change the village: %s trust %s volunteers %s" % [souto.situation, souto.trust, souto.volunteers]
	return ""


func test_the_two_choices_diverge() -> String:
	var a := _threatened()
	var b := _threatened()
	Commands.rest(a)
	var at := ctx.region.site_pos("souto")
	b.company.pos = [at.x, at.y]
	Commands.rest(b)
	TestUtil.run(a, ctx, 4 * 24 * 3, _decline)
	TestUtil.run(b, ctx, 4 * 24 * 3, func(st): Commands.fight(st, ctx, TestUtil.ScriptedWin.new()))
	var sa := Settlements.by_id(a, "souto")
	var sb := Settlements.by_id(b, "souto")
	print("     ignored: %s, posture %s, trust %.0f, fear %.0f, families %d | defended: %s, posture %s, trust %.0f, fear %.0f, families %d, volunteers %d" % [
		sa.situation, sa.posture, sa.trust, sa.fear, sa.families, sb.situation, sb.posture, sb.trust, sb.fear, sb.families, sb.volunteers])
	if sa.situation == sb.situation or sa.posture == sb.posture and absf(float(sa.trust) - float(sb.trust)) < 10.0:
		return "outcomes too similar"
	return ""
