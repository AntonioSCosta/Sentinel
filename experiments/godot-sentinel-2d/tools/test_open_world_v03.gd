extends SceneTree
## World -> Battle -> Result -> World -> Save -> Load, on the real simulations (no renderer, no stand-in):
##   campaign requests are frozen by the open world, fought in BattleSim2D by the company's own warriors,
##   turned into canonical results by BattleResultAdapter and applied once by Encounters.apply.
##   godot --headless --path . --script res://tools/test_open_world_v03.gd
## A player is simulated by a fixed script (aggressive / withdrawing / passive): these runs prove the plumbing and
## the conservation rules. They do NOT prove the fights are fun or balanced.

var ctx: SimContext
var map := EaglesRoadMap.new()
var _results: Array[bool] = []

func _check(name: String, cond: bool, detail := "") -> void:
	_results.append(cond)
	print("[%s] %s%s" % ["PASS" if cond else "FAIL", name, (" — " + detail) if not detail.is_empty() else ""])

func _initialize() -> void:
	ctx = SimContext.load_from()
	_run.call_deferred()

# ─── helpers ──────────────────────────────────────────────────────────────────────────────────────────────────────

func _frozen(seed: int, party_id: String, trim_company: int = -1, men: int = -1) -> Dictionary:
	var s := WorldGen.new_campaign(seed, ctx)
	if men > 0:
		Rome.party(s, party_id).men = men
	if trim_company > 0:
		while s.company.warriors.size() > trim_company:
			s.company.warriors.pop_back()
	TestUtil.place_near(s, Rome.party(s, party_id))
	WorldSim.step(s, ctx, 1)
	return s

## Plays the request to its end with a scripted player. plan: "attack" | "withdraw" | "passive".
func _fight(req: Dictionary, plan: String, max_ticks := 7000) -> Dictionary:
	var sc := BattleRequestAdapter.to_scenario(req, map)
	assert(sc.ok, str(sc.errors))
	var nav := Nav2D.new(map)
	var pl := G4Planner2D.new(map)
	var sim := BattleSim2D.new(map, nav, pl)
	sim.start_new(int(req.seed), false, "", sc.scenario)
	if sc.prep_allowed and req.encounter_type != "defesa-aldeia":
		pl.apply_ids(["obstruction_defile", "sling_perch_north"])
		sim._update_concealment()
	sim.begin_battle()
	var t := 0
	while sim.mode == "battle" and t < max_ticks:
		if t == 120 and req.encounter_type != "defesa-aldeia":
			sim.spring_ambush()
		if plan == "raid" and t % 60 == 0 and t >= 120:
			for g in sim.lus_groups:
				if g.alive_count() == 0 or g.phase == "retreat":
					continue
				if g.carrying_count() > 0:
					sim.cmd_withdraw([g])
					continue
				var cart_target: BattleSim2D.SupplyCart = null
				for c in sim.carts:
					if not c.escaped and c.bundles > 0 and sim.cart_status_text(c).contains("RAIDABLE"):
						cart_target = c
				if cart_target != null:
					sim.cmd_loot_cart([g], cart_target)
				else:
					var tgt: BattleSim2D.Group2D = null
					var td := 1.0e9
					for rg in sim.rom_groups:
						if rg.spawned and not rg.routed and rg.alive_count() > 0 and g.centroid().distance_to(rg.centroid()) < td:
							td = g.centroid().distance_to(rg.centroid())
							tgt = rg
					if tgt != null:
						sim.cmd_attack([g], tgt, true)
		if plan == "attack" and t % 90 == 0 and t >= 120:
			for g in sim.lus_groups:
				if g.alive_count() == 0:
					continue
				var best: BattleSim2D.Group2D = null
				var bd := 1.0e9
				for rg in sim.rom_groups:
					if rg.spawned and not rg.routed and rg.alive_count() > 0:
						var d := g.centroid().distance_to(rg.centroid())
						if d < bd:
							bd = d
							best = rg
				if best != null:
					sim.cmd_attack([g], best, true)
		if plan == "withdraw" and t == 240:
			sim.cmd_withdraw(sim.lus_groups)
		sim.step(BattleSim2D.FIXED_DT)
		t += 1
	if sim.mode == "battle":
		sim.finish_raid_early()
	var result := BattleResultAdapter.to_result(sim, req, ctx.rules)
	var summary := {"result": result, "ticks": t, "units": sim.units.size(), "sim": sim}
	return summary

func _men(req: Dictionary) -> int:
	var n := 0
	for g in req.sides[1].groups:
		n += int(g.men)
	return n

func _conserves(req: Dictionary, res: Dictionary) -> bool:
	if res.warriors.size() != req.sides[0].warriors.size():
		return false
	var ids := {}
	for w in res.warriors:
		ids[w.id] = true
	for w in req.sides[0].warriors:
		if not ids.has(w.id):
			return false
	for g in req.sides[1].groups:
		for r in res.roman_groups:
			if r.id == g.id and int(r.dead) + int(r.fled) + int(r.alive_on_field) != int(g.men):
				return false
	return true

# ─── tests ────────────────────────────────────────────────────────────────────────────────────────────────────────

func _run() -> void:
	# 1. the border refuses what it cannot play
	var s0 := _frozen(21, "patrol_1")
	var req0: Dictionary = s0.encounter.pending
	_check("Border: a frozen request is accepted", BattleRequestAdapter.validate(req0).is_empty())
	var bad := req0.duplicate(true)
	bad["contract_version"] = 2
	var bad2 := req0.duplicate(true)
	bad2.sides[0].warriors[1]["archetype"] = "elefante"
	var bad3 := req0.duplicate(true)
	bad3.sides[0].warriors.append(bad3.sides[0].warriors[0].duplicate(true))
	_check("Border: a wrong version, an unknown archetype and a duplicated warrior are refused",
		not BattleRequestAdapter.validate(bad).is_empty() and not BattleRequestAdapter.validate(bad2).is_empty() and not BattleRequestAdapter.validate(bad3).is_empty())

	# 2. identity: the company's warriors, one soldier each, never 25 fixed ones
	var sc := BattleRequestAdapter.to_scenario(req0, map)
	var sim0 := BattleSim2D.new(map, Nav2D.new(map), G4Planner2D.new(map))
	sim0.start_new(int(req0.seed), false, "", sc.scenario)
	var by_wid := {}
	for u in sim0.units:
		if u.side == "lus":
			by_wid[u.warrior_id] = u
	var ident_ok: bool = by_wid.size() == req0.sides[0].warriors.size() and sim0.stats["lus_total"] == req0.sides[0].warriors.size()
	for w in req0.sides[0].warriors:
		var u: BattleSim2D.Soldier = by_wid.get(w.id)
		if u == null or u.warrior_name != w.name or absf(u.hp / u.max_hp * 100.0 - float(w.health)) > 0.6:
			ident_ok = false
	_check("Identity: every fit warrior is exactly one soldier with his id, name and health (%d, not 25)" % by_wid.size(), ident_ok)
	var groups_ok := true
	for g in req0.sides[0].groups:
		var found := false
		for lg in sim0.lus_groups:
			if lg.id == int(str(g.id).trim_prefix("g")):
				found = lg.members.size() == g.warrior_ids.size()
		groups_ok = groups_ok and found
	_check("Identity: the player's groups g1..g3 are the battle's squads, member for member", groups_ok)
	var romans := 0
	var roles_ok := true
	for rg in sim0.rom_groups:
		romans += rg.start_count
	_check("Romans: the battle fields exactly the request's men (%d)" % romans, romans == _men(req0))
	var look_a := VauArt.look_of_soldier(by_wid[req0.sides[0].warriors[2].id])
	var s0b := _frozen(21, "patrol_1")
	var sc_b := BattleRequestAdapter.to_scenario(s0b.encounter.pending, map)
	_check("Identity: a warrior's look is stable across battles", look_a == VauArt.look_of(int(str(req0.sides[0].warriors[2].id).substr(1).to_int())) and sc_b.ok)
	sim0.dispose()

	# 3. the other encounter types become battles of the right shape
	var sv := _frozen(22, "convoy_1")
	var rv: Dictionary = sv.encounter.pending
	var scv := BattleRequestAdapter.to_scenario(rv, map)
	var carts: int = (scv.scenario["carts"] as Array).size()
	var cart_ok: bool = rv.encounter_type == "assalto-coluna" and carts >= 1 and scv.cargo_loads == carts * 3
	var rcount := 0
	for g in scv.scenario["rom_groups"]:
		rcount += (g["roles"] as Array).size()
	_check("Convoy: carts follow the cargo (%d carts, %d loads) and the escort is the request's %d men" % [carts, scv.cargo_loads, _men(rv)], cart_ok and rcount == _men(rv))
	var vs := WorldGen.new_campaign(23, ctx)
	var raider := Rome.party(vs, "patrol_1")
	var home := ctx.region.site_pos("vau")
	raider.pos = [home.x + 0.2, home.y]
	Rome._send_raid(vs, ctx, raider, Settlements.by_id(vs, "vau"), "punish")
	TestUtil.place_near(vs, raider)
	WorldSim.step(vs, ctx, 1)
	var rd: Variant = vs.encounter.pending
	var village_ok := false
	if rd != null and rd.encounter_type == "defesa-aldeia":
		var scd := BattleRequestAdapter.to_scenario(rd, map)
		var n := 0
		for g in scd.scenario["rom_groups"]:
			n += (g["roles"] as Array).size()
		village_ok = scd.ok and n == _men(rd) and (scd.scenario["buildings"] as Array).size() == 3 and scd.prep_allowed
	_check("Village defence: raiders are the request's men in the scenario's waves, three roundhouses, preparation allowed", village_ok)

	# 4. full transitions
	await _transition("Victory (patrol ambush, aggressive player)", 31, "patrol_1", "attack", "vitoria")
	await _transition("Defeat (3 warriors against a 24-man column)", 32, "patrol_1", "attack", "derrota", 3, 24)
	await _transition("Retreat (the band breaks off)", 33, "patrol_2", "withdraw", "retirada")
	await _transition("Village defence (the company defends Vau)", 35, "", "attack", "", -1, -1, _village_raid(35))
	await _transition("Convoy assault (a player who raids the carts)", 34, "convoy_1", "raid", "")

	# 5. interrupted encounter: saved with the request pending, reloaded, fought again, applied once
	var si := _frozen(41, "patrol_1")
	var text := SaveGame.serialize(si)
	var reloaded := SaveGame.deserialize(text)
	var same_pending: bool = reloaded.ok and JSON.stringify(reloaded.state.encounter.pending, "", true, true) == JSON.stringify(SaveGame.normalize(JSON.parse_string(text)).state.encounter.pending, "", true, true)
	var run1 := _fight(si.encounter.pending, "attack")
	var run2 := _fight(reloaded.state.encounter.pending, "attack")
	var d1 := JSON.stringify(run1.result, "", true, true).sha256_text()
	var d2 := JSON.stringify(run2.result, "", true, true).sha256_text()
	_check("Recovery: a save with a pending encounter reloads it intact and the same inputs give the same battle", same_pending and d1 == d2)
	var applied1 := Encounters.apply(reloaded.state, ctx, run2.result)
	var applied2 := Encounters.apply(reloaded.state, ctx, run2.result)
	_check("Recovery: the result is applied once; the second delivery is refused and changes nothing",
		applied1.ok and not applied2.ok and applied2.why == "already_applied")
	(run1.sim as BattleSim2D).dispose()
	(run2.sim as BattleSim2D).dispose()

	# 6. a stale or foreign result is refused
	var sj := _frozen(42, "patrol_1")
	var rj := _fight(sj.encounter.pending, "passive", 600)
	var stale: Dictionary = (rj.result as Dictionary).duplicate(true)
	stale["snapshot_revision"] = int(stale["snapshot_revision"]) + 1
	var foreign: Dictionary = (rj.result as Dictionary).duplicate(true)
	foreign["campaign_id"] = "sw-1"
	_check("Contract: a stale revision and a foreign campaign are refused, nothing changes",
		not Encounters.apply(sj, ctx, stale).ok and not Encounters.apply(sj, ctx, foreign).ok and sj.encounter.pending != null)
	(rj.sim as BattleSim2D).dispose()

	# 7. atomic saves
	var sa := WorldGen.new_campaign(51, ctx)
	var path := "user://v03_test.save"
	var ok1 := SaveGame.write(path, sa)
	sa.hours = float(sa.hours) + 8.0
	var ok2 := SaveGame.write(path, sa)
	var f := FileAccess.open(path, FileAccess.WRITE)      # corrupt the newest save: a crash mid-write
	f.store_string("{ broken")
	f.close()
	var rec := SaveGame.read(path)
	_check("Saves: writes are atomic and a corrupt newest save falls back to the previous good one",
		ok1 and ok2 and rec.ok and rec.get("recovered", false) and float(rec.state.hours) < float(sa.hours))
	for p in [path, path + ".bak", path + ".tmp"]:
		DirAccess.remove_absolute(p)

	var passed := _results.count(true)
	print("=== SENTINEL OPEN WORLD V0.3 TRANSITIONS: %d / %d PASSED ===" % [passed, _results.size()])
	quit(0 if passed == _results.size() else 1)

## World -> Battle -> Result -> World -> Save -> Load for one encounter.
func _village_raid(seed: int) -> Dictionary:
	var vs := WorldGen.new_campaign(seed, ctx)
	var raider := Rome.party(vs, "patrol_1")
	var home := ctx.region.site_pos("vau")
	raider.pos = [home.x + 0.2, home.y]
	Rome._send_raid(vs, ctx, raider, Settlements.by_id(vs, "vau"), "punish")
	TestUtil.place_near(vs, raider)
	WorldSim.step(vs, ctx, 1)
	return vs

func _transition(label: String, seed: int, party: String, plan: String, want: String, trim := -1, men := -1, preset: Dictionary = {}) -> void:
	var s: Dictionary = preset if not preset.is_empty() else _frozen(seed, party, trim, men)
	var req: Variant = s.encounter.pending
	if req == null:
		_check("%s: contact freezes an encounter" % label, false)
		return
	var hours_before := float(s.hours)
	var pos_before := Vision.company_pos(s)
	var roster_before := {}
	for w in s.company.warriors:
		roster_before[w.id] = {"xp": int(w.xp), "name": w.name}
	var food_before := float(s.company.food)
	var run := _fight(req, plan)
	var res: Dictionary = run.result
	var sim: BattleSim2D = run.sim
	var detail := "%s, %d ticks, %d soldiers" % [res.outcome, run.ticks, run.units]
	var contract_ok: bool = _conserves(req, res) and res.provider.is_test_adapter == false
	_check("%s: the result keeps the contract (every warrior once, every Roman accounted for)" % label, contract_ok, detail)
	if want != "":
		_check("%s: outcome is %s" % [label, want], res.outcome == want, detail)
	var dead_ids := []
	for w in res.warriors:
		if w.status == "dead":
			dead_ids.append(w.id)
	var out := Encounters.apply(s, ctx, res)
	_check("%s: the world applies it" % label, out.ok, str(out.get("why", "")))
	var alive_ok := true
	for id in roster_before:
		var w := Company.warrior(s, id)
		var died := dead_ids.has(id)
		if died and not w.is_empty():
			alive_ok = false
		if not died and w.is_empty():
			alive_ok = false
		if not died and not w.is_empty():
			var rw: Dictionary = {}
			for r in res.warriors:
				if r.id == id:
					rw = r
			if int(w.xp) != int(roster_before[id].xp) + int(rw.xp_gained):
				alive_ok = false
	var fallen_ok := true
	for id in dead_ids:
		fallen_ok = fallen_ok and s.company.fallen.any(func(f): return f.id == id and f.name == roster_before[id].name)
	_check("%s: the dead are gone and remembered by name (%d), the living kept their ids and gained exactly the XP reported" % [label, dead_ids.size()], alive_ok and fallen_ok)
	_check("%s: pending cleared, receipt recorded, time advanced by the result" % label,
		s.encounter.pending == null and s.encounter.receipts.has(req.encounter_id) and float(s.company.busy_until) >= hours_before + float(res.elapsed.world_hours) - 0.001 and float(s.hours) == hours_before)
	var again := Encounters.apply(s, ctx, res)
	_check("%s: a second delivery is refused" % label, not again.ok and again.why == "already_applied")
	if req.encounter_type == "assalto-coluna":
		var share := float(res.cargo.get("share", 0.0))
		var gained := float(s.company.food) - food_before
		_check("%s: cargo share %.2f of the convoy's %d food reaches the company" % [label, share, int(req.sides[1].cargo.food)],
			res.cargo.disposition == "none" or absf(gained - snappedf(float(req.sides[1].cargo.food) * share, 0.1)) < 0.6 + 0.0 * gained)
	if req.encounter_type == "defesa-aldeia" and res.outcome == "vitoria":
		var vil := Settlements.by_id(s, req.site.settlement_id)
		_check("%s: the village is freed from its raid and trusts the company more" % label, vil.raid == null and int(vil.helped_day) >= 0)
	var loot_ok := true
	for l in res.loot:
		loot_ok = loot_ok and ctx.rules.items.has(l.kind) and bool(ctx.rules.items[l.kind].get("roman", false))
	_check("%s: spoils are Roman kit the campaign knows (%d items)" % [label, res.loot.size()], loot_ok)
	# save and load after the encounter, then keep playing the same world
	var loaded := SaveGame.deserialize(SaveGame.serialize(s))
	_check("%s: save and load after the encounter reproduce the world exactly" % label, loaded.ok and TestUtil.digest(loaded.state) == TestUtil.digest(s))
	var a := s.duplicate(true)
	var b: Dictionary = loaded.state
	WorldSim.step(a, ctx, 24)
	WorldSim.step(b, ctx, 24)
	_check("%s: the reloaded world continues identically (positions, time)" % label, TestUtil.digest(a) == TestUtil.digest(b))
	sim.dispose()
