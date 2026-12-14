class_name EncounterResult2D
extends RefCounted
## Structured, JSON-serializable encounter outcome contract (P4) designed for direct consumption
## by Claude Desktop's strategic campaign system (zero campaign logic duplicated here).

const SCHEMA_VERSION := "sentinel.encounter_result.v1"

static func build(sim: BattleSim2D) -> Dictionary:
	var sup := int(sim.stats.get("supplies_secured", 0))
	var arms_secured := int(sim.stats.get("arms_secured", 0))
	var prisoners_freed := int(sim.stats.get("prisoners_freed", 0))
	var villagers_saved := int(sim.stats.get("villagers_saved", 0))
	var bld_saved := int(sim.stats.get("buildings_saved", 0))
	var bld_total := int(sim.stats.get("buildings_total", 0))
	var ext := int(sim.stats.get("lus_extracted", 0))
	var dead := int(sim.stats.get("lus_dead", 0))
	var rom_dead := int(sim.stats.get("rom_dead", 0))
	var rom_routed := int(sim.stats.get("rom_routed", 0))
	var officers_slain := int(sim.stats.get("officers_slain", 0))
	var vir_ok := bool(sim.stats.get("viriato_alive", true))

	# Count living/wounded survivors & build named warrior roster aftermath (Battle Brothers DNA!)
	var roster: Array[Dictionary] = []
	var alive_total := 0
	var wounded_total := 0
	var leveled_count := 0
	for g in sim.lus_groups:
		for s in g.members:
			var st := "fallen"
			if s.alive:
				alive_total += 1
				if s.extracted:
					st = "extracted"
				elif s.hp < s.max_hp * 0.55:
					st = "wounded"
					wounded_total += 1
				else:
					st = "alive"
				if s.extracted and s.hp < s.max_hp * 0.50:
					wounded_total += 1
			var xp := 0
			if s.alive:
				xp = 25 + s.kills * 30 + int(s.damage_dealt / 18.0) + (20 if s.extracted else 0) + (15 if s.carried_secured else 0)
			var lvl_up := s.alive and xp >= 75
			if lvl_up:
				leveled_count += 1
			var vet := "Veteran" if xp >= 110 else ("Seasoned" if xp >= 75 else "Band Fighter")
			roster.append({
				"id": s.id,
				"name": s.warrior_name,
				"squad": g.name,
				"role": s.role,
				"status": st,
				"hp_pct": int(round(clampf(s.hp / maxf(s.max_hp, 1.0), 0.0, 1.0) * 100.0)) if s.alive else 0,
				"kills": s.kills,
				"damage_dealt": int(round(s.damage_dealt)),
				"xp_gained": xp,
				"leveled_up": lvl_up,
				"veterancy": vet,
			})

	# Concrete battlefield salvage & weapons captured (scales with victory/control + arms caches + slain Romans)
	var sc := str(sim.scenario.get("type", "convoy_ambush"))
	var outcome := _evaluate_outcome(sc, sup, arms_secured, prisoners_freed, bld_saved, bld_total, ext, alive_total, dead, rom_dead, rom_routed, vir_ok)
	if str(sim.scenario.get("end_mode", "")) == "clear":
		outcome = _evaluate_clear(int(sim.stats.get("rom_total", 0)), ext, alive_total, dead, rom_dead, rom_routed, vir_ok)
	var salvaged_ratio := 0.55 if str(outcome["code"]) in ["decisive_victory", "victory"] else (0.25 if str(outcome["code"]) == "partial" else 0.0)
	var gladii := int(round(float(rom_dead) * 0.35 * salvaged_ratio)) + arms_secured * 3
	var scuta := int(round(float(rom_dead) * 0.25 * salvaged_ratio)) + arms_secured * 2
	var pila := int(round(float(rom_dead) * 0.40 * salvaged_ratio)) + arms_secured * 4
	var iron_mail := int(round(float(rom_dead) * 0.16 * salvaged_ratio)) + arms_secured
	var helmets := int(round(float(rom_dead) * 0.28 * salvaged_ratio)) + arms_secured
	var supply_val := sup * 85 + (gladii + scuta) * 18 + iron_mail * 35 + prisoners_freed * 40 + villagers_saved * 25

	# Reputation: Clan Renown (positive inspires tribes) & Roman Heat (draws imperial retaliation)
	var clan_renown := sup * 5 + arms_secured * 6 + prisoners_freed * 7 + villagers_saved * 4 + officers_slain * 8
	if str(outcome["code"]) == "decisive_victory": clan_renown += 15
	elif str(outcome["code"]) == "victory": clan_renown += 8
	elif str(outcome["code"]) == "defeat": clan_renown = maxi(-10, clan_renown - 12)
	var roman_heat := int(round(float(rom_dead) * 0.6)) + officers_slain * 8 + sup * 3 + arms_secured * 4

	var traps_used: Array[String] = []
	for aid in sim.planner.selected:
		traps_used.append(str(aid))

	return {
		"schema_version": SCHEMA_VERSION,
		"encounter_id": str(sim.scenario.get("id", "convoy_ambush")),
		"encounter_type": sc,
		"encounter_name": str(sim.scenario.get("title", "Eagles' Road")),
		"seed": sim.seed_v,
		"outcome_code": outcome["code"],
		"verdict": outcome["verdict"],
		"consequence": outcome["consequence"],
		"duration_s": snappedf(sim.sim_time, 0.1),
		# Flat legacy-compatible summary keys + rich V2 nested campaign payload
		"supplies_secured": sup,
		"supplies_total": int(sim.stats.get("supplies_total", 6)),
		"lus_total": int(sim.stats.get("lus_total", 25)),
		"lus_extracted": ext,
		"lus_alive": alive_total,
		"lus_wounded": wounded_total,
		"lus_dead": dead,
		"rom_total": int(sim.stats.get("rom_total", 50)),
		"rom_dead": rom_dead,
		"rom_routed": rom_routed,
		"carts_escaped": int(sim.stats.get("carts_escaped", 0)),
		"viriato_alive": vir_ok,
		"traps_triggered": int(sim.stats.get("traps_triggered", 0)),
		"rewards": {
			"provisions": sup,
			"weapons_captured": {
				"gladii": gladii,
				"scuta": scuta,
				"pila": pila,
				"total": gladii + scuta + pila,
			},
			"equipment_recovered": {
				"iron_mail": iron_mail,
				"helmets": helmets,
				"supply_value": supply_val,
			},
			"prisoners_freed": prisoners_freed,
			"villagers_saved": villagers_saved,
			"buildings_saved": bld_saved,
			"buildings_total": bld_total,
			"warriors_leveled": leveled_count,
			"reputation": {
				"clan_renown": clan_renown,
				"roman_heat": roman_heat,
			},
		},
		"roster_aftermath": roster,
		"tactical_telemetry": {
			"traps_used": traps_used,
			"traps_triggered": int(sim.stats.get("traps_triggered", 0)),
			"officers_slain": officers_slain,
			"flank_crits": int(sim.stats.get("flank_crits", 0)),
			"shield_blocks": int(sim.stats.get("shield_blocks", 0)),
			"charge_impacts": int(sim.stats.get("charge_impacts", 0)),
			"enemy_routs": int(sim.stats.get("enemy_routs", 0)),
			"disengages_used": int(sim.stats.get("disengages_used", 0)),
			"rallies_used": int(sim.stats.get("rallies_used", 0)),
		},
	}

## Patrol ambush and meeting engagement: judged on the enemy party, not on cargo.
static func _evaluate_clear(rom_total: int, ext: int, alive: int, dead: int, rom_dead: int, rom_routed: int, vir_ok: bool) -> Dictionary:
	var gone := rom_dead + rom_routed
	var lus_total := alive + dead
	if rom_total > 0 and gone >= rom_total and alive >= int(ceil(float(lus_total) * 0.75)) and vir_ok:
		return {"code": "decisive_victory", "verdict": "PATROL DESTROYED — DECISIVE VICTORY",
			"consequence": "The Roman party is broken for the loss of %d of ours." % dead}
	if rom_total > 0 and gone >= rom_total:
		return {"code": "victory", "verdict": "FIELD HELD",
			"consequence": "The Romans are dead or running; %d of ours did not come home." % dead}
	if alive > 0 and ext >= int(ceil(float(alive) * 0.5)):
		return {"code": "withdrawal", "verdict": "TACTICAL WITHDRAWAL",
			"consequence": "The band slipped away into the hills with %d men, leaving %d Romans on the field." % [ext, rom_dead]}
	if alive > 0 and gone * 10 >= rom_total * 6:
		return {"code": "partial", "verdict": "ROMANS SHAKEN",
			"consequence": "The Roman party is mauled (%d down or fled) but the field is not clear." % gone}
	return {"code": "defeat", "verdict": "DEFEAT",
		"consequence": "The band was beaten (%d fallen) and the Romans hold the road." % dead}

static func _evaluate_outcome(sc: String, sup: int, arms: int, prisoners: int, bld_saved: int, bld_total: int, ext: int, alive: int, dead: int, rom_dead: int, rom_routed: int, vir_ok: bool) -> Dictionary:
	if sc == "village_defense":
		if bld_saved >= 3 and alive >= 12 and vir_ok and (rom_dead + rom_routed) >= 24:
			return {
				"code": "decisive_victory",
				"verdict": "CASTRO SAVED — DECISIVE VICTORY",
				"consequence": "All 3 roundhouses stand unburnt and the Roman punitive force is shattered. Neighboring hillforts rally to Viriato's banner.",
			}
		elif bld_saved >= 2 and alive >= 8:
			return {
				"code": "victory",
				"verdict": "VILLAGE DEFENDED",
				"consequence": "%d of %d roundhouses survived the raid (%d fallen). The families endure, and Roman armor litters the passes." % [bld_saved, bld_total, dead],
			}
		elif ext >= 10 and dead < 14:
			return {
				"code": "withdrawal",
				"verdict": "FIGHTING EVACUATION",
				"consequence": "The hamlet could not be held, yet %d warriors escaped into the high Serra with surviving villagers to fight another day." % ext,
			}
		else:
			return {
				"code": "defeat",
				"verdict": "DEFEAT — HAMLET BURNED",
				"consequence": "Roman torches consumed the roundhouses (%d Lusitanian losses). The mountain clans reel from the blow." % dead,
			}
	elif sc == "outpost_raid":
		var score := prisoners * 2 + arms * 2 + sup
		if prisoners >= 4 and (arms + sup) >= 2 and vir_ok and ext >= 10:
			return {
				"code": "decisive_victory",
				"verdict": "DARING RAID — DECISIVE VICTORY",
				"consequence": "All %d Lusitanian captives freed and Roman arms caches emptied before the Relief Column could close the trap!" % prisoners,
			}
		elif (prisoners >= 2 or arms >= 2) and ext >= 8:
			return {
				"code": "victory",
				"verdict": "OUTPOST RAIDED",
				"consequence": "%d captives freed and %d arms loads extracted with %d warriors returning to the Serra." % [prisoners, arms, ext],
			}
		elif score >= 2 and ext >= 5:
			return {
				"code": "partial",
				"verdict": "PARTIAL RAID",
				"consequence": "A hurried strike yielded modest spoils (%d fallen), forcing a scramble before Roman reinforcements closed in." % dead,
			}
		elif ext >= 12 and dead < 10:
			return {
				"code": "withdrawal",
				"verdict": "TACTICAL WITHDRAWAL",
				"consequence": "The watchpost held, yet %d warriors slipped out cleanly before the Relief Column arrived." % ext,
			}
		else:
			return {
				"code": "defeat",
				"verdict": "DEFEAT — RAID BROKEN",
				"consequence": "The Roman garrison and Relief Column crushed the raid (%d fallen). The captives remain in chains." % dead,
			}
	else:
		# convoy_ambush
		if sup >= 4 and vir_ok:
			return {
				"code": "decisive_victory",
				"verdict": "DECISIVE GUERRILLA VICTORY",
				"consequence": "The convoy is gutted. %d provision loads and Roman steel reach the hillforts — winter rations secured and Rome's supply line is broken." % sup,
			}
		elif sup >= 2:
			return {
				"code": "victory",
				"verdict": "VICTORY ON EAGLES' ROAD",
				"consequence": "%d provision loads secured with %d warriors returning to the Serra. Rome's march stalls." % [sup, ext],
			}
		elif sup == 1:
			return {
				"code": "partial",
				"verdict": "PARTIAL RAID",
				"consequence": "Only 1 load of grain brought back (%d fallen). Enough to survive the week, not enough to rally new clans." % dead,
			}
		elif ext >= 12 and dead < 10:
			return {
				"code": "withdrawal",
				"verdict": "TACTICAL WITHDRAWAL",
				"consequence": "The band escaped empty-handed, but %d seasoned fighters live to ambush again." % ext,
			}
		else:
			return {
				"code": "defeat",
				"verdict": "DEFEAT",
				"consequence": "The convoy pushed through Eagles' Road with %d Lusitanian losses. The hillforts face hunger." % dead,
			}
