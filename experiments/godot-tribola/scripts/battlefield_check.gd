extends RefCounted
## Report the instantiated actors, not just files on disk or lifetime factory counters.
## No scene, RNG, gameplay or private file access here.

const REQUIRED := ["roman_heavy_infantry", "roman_javelin_infantry", "lusitanian_spearman",
	"lusitanian_swordsman", "lusitanian_heavy"]

static func inspect(m: Match, factory: UnitFactory, check_roster: bool) -> Dictionary:
	var requested := {}
	var actual := {}
	var legacy := {}
	var issues: Array[String] = []
	for a in m.agents:
		var profile := ""
		if a.outfit == CombatProfiles.LH_OUTFIT:
			profile = UnitFactory.LH_PROFILE
		elif a.role in ["warrior", "velite", "legionary"]:
			profile = factory.catalog.profile_for(a.side, a.role, a.outfit).get("id", "unmapped/" + a.role)
		else:
			# Roles without an approved replacement keep their original Tribola body.
			legacy[a.role] = legacy.get(a.role, 0) + 1
			continue
		requested[profile] = requested.get(profile, 0) + 1
		var body := a.ap.get_parent() if is_instance_valid(a.ap) else null
		var expected := UnitFactory.LusitanianHeavyBody if profile == UnitFactory.LH_PROFILE else UnitFactory.UnitPresentation
		var valid: bool = body != null and body.get_script() == expected and not body.has_meta("fallback")
		if valid and expected == UnitFactory.UnitPresentation:
			var view := body as UnitFactory.UnitPresentation
			valid = view.kind == ("lusitanian" if a.role == "warrior" else a.role)
		if not valid:
			if not issues.has(profile): issues.append(profile)
		else:
			actual[profile] = actual.get(profile, 0) + 1
	for id: String in factory.provisional:
		if not issues.has(id): issues.append(id)
	for entry in factory.fallbacks:
		if not issues.has(entry.profile): issues.append(entry.profile)
	if check_roster:
		for id in REQUIRED:
			if not actual.has(id) and not issues.has(id): issues.append(id)
	var cart := m.cart
	if cart == null:
		if check_roster: issues.append("cart")
	else:
		if cart._model == null or cart._yoke == null or cart._wheels.size() < 2:
			issues.append("cart/yoke")
		if cart.ox_fallback != "" or cart._oxen.size() != 2 or cart._necks.size() != 2:
			issues.append("draft_ox_v1")
		for ox in cart._oxen:
			var ap := ox.find_child("AnimationPlayer", true, false) as AnimationPlayer
			if ap == null or not ap.has_animation("Idle") or not ap.has_animation("Walk"):
				issues.append("ox animation")
				break
	return {"requested": requested, "approved": actual, "original_roles": legacy, "issues": issues,
		"oxen": cart._oxen.size() if cart else 0, "seed": m.seed_v, "mode": String(m.combat_mode)}
