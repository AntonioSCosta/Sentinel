class_name CampaignAdapter
extends RefCounted
## Isolated compatibility adapter mapping any WorldDefinition into the exact data contracts
## consumed by experiments/godot-sentinel-2d (R6B production campaign: Region, WorldGen,
## Settlements, Trade, Hunting, Outlaws, Works, Garrison, Rome, Exploration, Encounters).
## Does NOT duplicate or overwrite authoritative production simulation rules.

const R6B_VALID_MATERIALS := ["timber", "straw"]
const R6B_VALID_ITEMS := ["falcata", "lanca", "funda", "azagaia", "gladius", "pilum", "caetra", "scutum", "pele", "cota"]
const R6B_VALID_OFFICES := ["lavradores", "pastores", "serra", "barqueiros", "ferreiros"]


## Produces the exact region dictionary consumed by godot-sentinel-2d/scripts/campaign/sim/region.gd.
static func to_region_dict(world: WorldDefinition) -> Dictionary:
	var sites_arr := []
	for s in world.settlements:
		sites_arr.append({
			"id": str(s.id),
			"kind": str(s.kind),
			"cell": [int(s.cell[0]), int(s.cell[1])],
			"name": world.localized_name(s, "pt-PT"),
			"history": s.get("historical", {"category": "fictional", "basis": ""}),
		})
	for rs in world.roman_sites:
		var out_id := "depot" if str(rs.id) == "depot_west" else str(rs.id)
		sites_arr.append({
			"id": out_id,
			"kind": str(rs.kind),
			"cell": [int(rs.cell[0]), int(rs.cell[1])],
			"name": world.localized_name(rs, "pt-PT"),
			"history": rs.get("historical", {"category": "fictional", "basis": ""}),
		})
	for p in world.pois:
		var kind_map := {
			"hidden_refuge": "refuge",
			"abandoned_settlement": "ruin" if str(p.id) == "oxthraca" else "abandoned",
			"bandit_activity": "cave",
			"strategic_observation": "sacred",
			"hunting_area": "hunting",
			"resource_location": "resource",
			"remote_path": "pass",
			"trading_opportunity": "waystation",
		}
		sites_arr.append({
			"id": str(p.id),
			"kind": str(kind_map.get(str(p.get("category", "")), "poi")),
			"cell": [int(p.cell[0]), int(p.cell[1])],
			"name": world.localized_name(p, "pt-PT"),
			"history": p.get("historical", {"category": "fictional", "basis": ""}),
		})

	var hidden_paths := []
	var grouped := {}
	for c: Vector2i in world.hidden_cells:
		var hp: Dictionary = world.hidden_cells[c]
		var hid := str(hp.id)
		if not grouped.has(hid):
			grouped[hid] = {"id": hid, "kind": str(hp.kind), "cells": []}
		grouped[hid].cells.append([c.x, c.y])
	for hid in grouped:
		hidden_paths.append(grouped[hid])

	var cs := world.km_to_cell(world.company_start_km)
	return {
		"world_id": world.world_id,
		"world_version": world.world_version,
		"name": world.localized_name({"name": world.display_name}, "en"),
		"width": world.width,
		"height": world.height,
		"km_per_cell": world.km_per_cell,
		"legend": WorldDefinition.SYMBOL_TO_KIND.duplicate(),
		"rows": Array(world.ascii_rows()),
		"sites": sites_arr,
		"routes": world.patrol_routes.duplicate(true),
		"hidden_paths": hidden_paths,
		"company_start": [cs.x, cs.y],
	}


## Produces R6B Trade market overlay (villages, merchants, gate) compatible with trade.gd.
static func to_market_rules(world: WorldDefinition) -> Dictionary:
	var villages := {}
	for s in world.settlements:
		var m: Dictionary = s.get("market", {})
		villages[str(s.id)] = {
			"purse": int(m.get("purse", 18)),
			"makes": m.get("makes", {}).duplicate(true),
			"wants": m.get("wants", {}).duplicate(true),
		}
	var merchants := {}
	for mc in world.merchant_circuits:
		merchants[str(mc.id)] = {
			"men": int(mc.get("men", 4)),
			"first": int(mc.get("first_day", 2)),
			"away": int(mc.get("away_days", 6)),
			"silver": int(mc.get("silver", 35)),
			"food": int(mc.get("food", 12)),
			"goods": mc.get("goods", {}).duplicate(true),
		}
	return {
		"gate": [world.merchant_gate_km.x, world.merchant_gate_km.y],
		"posture": {"comprometida": 1.0, "amiga": 1.1, "neutra": 1.3},
		"supply": {"scarce": 1.2, "usual": 1.0, "plenty": 0.9},
		"cart_timber": 5, "material_paid": 0.4, "food_paid": 0.8,
		"food_room": 40, "room": 2, "use_days": 2, "earn_days": 3,
		"merchant_markup": 1.7, "merchant_food": 1.4, "merchant_pays": 0.65,
		"merchant_room": 36, "stay_hours": 16, "sight_km": 2.2, "keep_km": 1.6,
		"raid_loss": {"tribute": 0.3, "requisition": 0.4, "punish": 0.7},
		"villages": villages,
		"merchants": merchants,
	}


## Produces settlement_identity and settlement_profiles dicts consumed by settlements.gd & world_gen.gd.
static func to_settlement_tables(world: WorldDefinition) -> Dictionary:
	var identities := {}
	var profiles := {}
	for s in world.settlements:
		var sid := str(s.id)
		var pop: Dictionary = s.get("population", {"families": 35, "youth_rate": 0.5})
		var ident: Dictionary = s.get("identity", {})
		var prof: Dictionary = s.get("profile", {})
		identities[sid] = {
			"kind": "castro" if str(s.kind) == "castro" else "aldeia",
			"office": str(ident.get("office", "lavradores")),
			"chief": ident.get("chief", {"name": "Bouto", "trait": "prudente"}).duplicate(true),
			"families": int(pop.get("families", 35)),
			"youthRate": float(pop.get("youth_rate", 0.5)),
			"trust": float(ident.get("trust", 30.0)),
			"fear": float(ident.get("fear", 30.0)),
		}
		profiles[sid] = prof.duplicate(true)
	return {"settlement_identity": identities, "settlement_profiles": profiles}


## Produces Roman forts, patrols, and convoys blocks consumed by world_gen.gd & rome.gd.
static func to_roman_tables(world: WorldDefinition) -> Dictionary:
	var forts := {}
	for rs in world.roman_sites:
		if str(rs.kind) == "fort":
			forts[str(rs.id)] = {
				"garrison": int(rs.get("garrison_base", 36)),
				"food": int(rs.get("food_base", 32)),
			}
	var convoys := []
	for cv in world.convoys:
		convoys.append({
			"id": str(cv.id),
			"to": str(cv.to),
			"men": int(cv.get("men", 10)),
			"food": int(cv.get("food", 36)),
			"silver": int(cv.get("silver", 30)),
			"items": cv.get("items", []).duplicate(),
		})
	return {
		"forts": forts,
		"patrols": world.patrols.duplicate(true),
		"convoys": convoys,
	}


## Produces exploration start_known / start_rumoured lists for exploration.gd.
static func to_exploration_rules(world: WorldDefinition) -> Dictionary:
	var start_known := []
	var start_rumoured := []
	for s in world.all_sites:
		var sid := "depot" if str(s.id) == "depot_west" else str(s.id)
		var st := str(s.get("default_intel", "unknown"))
		if st == "known":
			start_known.append(sid)
		elif st == "rumoured":
			start_rumoured.append(sid)
	return {
		"start_known": start_known,
		"start_rumoured": start_rumoured,
		"path_find_km": 1.2,
		"path_finders": {"archetype": "batedor", "trait": "montanhes"},
	}


## Verifies hunting grounds (3x3 km cells) and Works.gd resource availability across the world.
static func audit_living_world_resources(world: WorldDefinition, ground_km: int = 3) -> Dictionary:
	var timber_cells := 0
	var straw_cells := 0
	var forest_grounds := 0
	var open_grounds := 0
	var river_grounds := 0
	for y in world.height:
		for x in world.width:
			var k := world.kind_at(Vector2i(x, y))
			if k in ["forest", "refuge"]:
				timber_cells += 1
			elif k == "plain":
				straw_cells += 1
	var gx_count := ceili(float(world.width) / float(ground_km))
	var gy_count := ceili(float(world.height) / float(ground_km))
	for gy in gy_count:
		for gx in gx_count:
			var has_forest := false
			var has_open := false
			var has_water := false
			for dy in ground_km:
				for dx in ground_km:
					var c := Vector2i(gx * ground_km + dx, gy * ground_km + dy)
					if not world.in_bounds(c):
						continue
					var k := world.kind_at(c)
					has_forest = has_forest or (k in ["forest", "refuge"])
					has_open = has_open or (k in ["plain", "hills"])
					has_water = has_water or (k in ["river", "ford", "bridge"])
			if has_forest: forest_grounds += 1
			if has_open: open_grounds += 1
			if has_water: river_grounds += 1
	return {
		"timber_cells": timber_cells,
		"straw_cells": straw_cells,
		"hunting_grounds_total": gx_count * gy_count,
		"deer_boar_grounds": forest_grounds,
		"hare_grounds": open_grounds,
		"boar_water_bonus_grounds": river_grounds,
	}


## Validates all adapted goods, offices, and references against R6B production constraints.
static func validate_r6b_compatibility(world: WorldDefinition) -> Dictionary:
	var errors: Array[String] = []
	var m := to_market_rules(world)
	var st := to_settlement_tables(world)
	var rm := to_roman_tables(world)
	var valid_goods := R6B_VALID_MATERIALS + R6B_VALID_ITEMS

	for sid in st.settlement_identity:
		var office := str(st.settlement_identity[sid].office)
		if not (office in R6B_VALID_OFFICES):
			errors.append("invalid office for R6B campaign_rules: %s -> %s" % [sid, office])

	for sid in m.villages:
		var v: Dictionary = m.villages[sid]
		for good in v.makes:
			if not (good in valid_goods):
				errors.append("unknown R6B market good (makes): %s -> %s" % [sid, good])
		for good in v.wants:
			if not (good in valid_goods):
				errors.append("unknown R6B market good (wants): %s -> %s" % [sid, good])

	for mid in m.merchants:
		for good in m.merchants[mid].goods:
			if not (good in valid_goods):
				errors.append("unknown R6B merchant good: %s -> %s" % [mid, good])

	var res := audit_living_world_resources(world)
	if int(res.timber_cells) < 20:
		errors.append("insufficient timber cells for Works.gd cutting")
	if int(res.straw_cells) < 20:
		errors.append("insufficient straw cells for Works.gd cutting")
	if int(res.deer_boar_grounds) < 4 or int(res.hare_grounds) < 4:
		errors.append("insufficient hunting grounds for Hunting.gd")
	if rm.forts.is_empty():
		errors.append("no Roman forts mapped for Rome.gd")

	return {"ok": errors.is_empty(), "errors": errors, "resources": res}


## Exports a complete overlay JSON file that an isolated harness can load into godot-sentinel-2d.
static func build_r6b_overlay_bundle(world: WorldDefinition) -> Dictionary:
	var st := to_settlement_tables(world)
	var rm := to_roman_tables(world)
	return {
		"schema": "sentinel.r7b.r6b_overlay/1",
		"world_id": world.world_id,
		"world_version": world.world_version,
		"region": to_region_dict(world),
		"market": to_market_rules(world),
		"settlement_identity": st.settlement_identity,
		"settlement_profiles": st.settlement_profiles,
		"forts": rm.forts,
		"patrols": rm.patrols,
		"convoys": rm.convoys,
		"exploration": to_exploration_rules(world),
	}
