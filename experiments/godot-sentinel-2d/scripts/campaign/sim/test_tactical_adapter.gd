class_name TestTacticalAdapter
extends TacticalProvider
## TEST ADAPTER — NOT THE COMBAT SYSTEM. Resolves an encounter request with a coarse, deterministic strength
## comparison so the campaign loop can be validated end to end before Antigravity's tactical engine is connected.
## Every result it writes says `provider.is_test_adapter = true`, and the UI labels it.

var _rules: Dictionary


func _init(world_rules: Dictionary) -> void:
	_rules = world_rules


func info() -> Dictionary:
	return {"id": "test-adapter", "version": 1, "is_test_adapter": true}


## Our strength over theirs, before luck: 1 is an even fight. `sides[0].ground` (R5D) is what the place is worth to its defenders.
static func ratio(request: Dictionary, rules: Dictionary) -> float:
	var ta: Dictionary = rules.test_adapter
	var prepared: bool = request.initiative == "prepared"
	var L := 0.0
	for w in request.sides[0].warriors:
		var p := _power(w, rules)
		if prepared:
			p *= float(rules.archetypes[w.archetype].get("ambush_mult", 1.0)) * float(Company.fighting(w, rules).ambush)
		L += p
	if prepared:
		L *= float(ta.ambush_mult)
	if request.encounter_type == "defesa-aldeia":
		L *= 1.1
	for a in request.sides[0].get("allies", []):
		L += int(a.men) * float(ta.ally_power)
	L *= float(request.sides[0].get("ground", 1.0))
	var R := 0.0
	for g in request.sides[1].groups:
		R += float(g.men) * float(ta.roman_power[g.role])
	if request.initiative == "roman":
		R *= float(ta.roman_initiative_mult)
	return L / maxf(0.1, R)


func resolve(request: Dictionary) -> Dictionary:
	var ta: Dictionary = _rules.test_adapter
	var rng := SimRng.holder(int(request.seed))
	var lus: Dictionary = request.sides[0]
	var rom: Dictionary = request.sides[1]
	var odds := ratio(request, _rules) * (1.0 + float(ta.noise) * (2.0 * SimRng.next(rng) - 1.0))
	var convoy: bool = request.encounter_type == "assalto-coluna"
	var outcome := "retirada"
	if odds >= float(ta.win_ratio):
		outcome = "vitoria"
	elif odds <= float(ta.lose_ratio):
		outcome = "derrota"
	elif convoy:
		outcome = "escapou"
	var risk := clampf(0.35 / maxf(0.1, odds), 0.03, 0.6) * (0.6 if outcome == "vitoria" else 1.4 if outcome == "derrota" else 1.0)
	var warriors := []
	for w in lus.warriors:
		var r := SimRng.next(rng)
		var hp := float(w.health)
		var status := "fit"
		if r < risk * 0.35 and w.archetype != "chefe":
			status = "dead"
			hp = 0.0
		elif r < risk:
			status = "wounded"
			hp = maxf(5.0, hp - SimRng.range_f(rng, 25.0, 55.0))
		else:
			hp = maxf(5.0, hp - SimRng.range_f(rng, 0.0, 10.0))
		var xp := 0
		if status != "dead":
			xp = int(_rules.xp.fight) + (int(_rules.xp.victory) if outcome == "vitoria" else 0) + (int(_rules.xp.survive_wounded) if status == "wounded" else 0)
		warriors.append({"id": w.id, "status": status, "health_after": snappedf(hp, 0.1), "xp_gained": xp})
	var dead_share: Array = {"vitoria": [0.4, 0.7], "derrota": [0.05, 0.2], "retirada": [0.15, 0.35], "escapou": [0.1, 0.25]}[outcome]
	var groups := []
	var legion_dead := 0
	for g in rom.groups:
		var men := int(g.men)
		var dead := mini(men, roundi(men * SimRng.range_f(rng, dead_share[0], dead_share[1])))
		var fled := men - dead if outcome == "vitoria" else 0
		groups.append({"id": g.id, "dead": dead, "fled": fled, "alive_on_field": men - dead - fled})
		if g.role == "legionario":
			legion_dead += dead
	var loot := []
	if outcome == "vitoria":
		for i in legion_dead:
			if SimRng.next(rng) < float(ta.loot_per_dead):
				loot.append({"kind": SimRng.pick(rng, ["gladius", "gladius", "scutum", "pilum", "cota"])})
	if outcome == "vitoria" and Outlaws.is_band(rom.get("source", {})):     # R6A: out of what they had in their hands
		var arms: Array = rom.arms.duplicate()
		for i in groups.reduce(func(n, g): return n + int(g.dead), 0):
			if not arms.is_empty() and SimRng.next(rng) < float(ta.loot_per_dead):
				loot.append({"kind": arms.pop_at(SimRng.int_in(rng, 0, arms.size() - 1))})
	var cargo := "none"
	if rom.cargo != null:
		cargo = "captured" if outcome == "vitoria" else "escaped"
	var evidence := []
	for o in request.objectives:
		evidence.append({"code": o.code, "met": outcome == "vitoria"})
	return {
		"contract": "sentinel.encounter.result", "contract_version": 1,
		"campaign_id": request.campaign_id, "encounter_id": request.encounter_id,
		"snapshot_revision": request.snapshot_revision, "provider": info(),
		"outcome": outcome,
		"elapsed": {"tactical_seconds": roundi(300.0 + SimRng.next(rng) * 900.0), "world_hours": 1.0 if outcome != "vitoria" else 2.0},
		"warriors": warriors, "roman_groups": groups, "cargo": {"disposition": cargo}, "loot": loot,
		"objective_evidence": evidence,
	}


static func _power(w: Dictionary, rules: Dictionary) -> float:
	var rank_power := 0.0
	for r in rules.xp.ranks:
		if r.id == w.rank:
			rank_power = float(r.power)
	return Company.prowess(w, rules, rank_power)
