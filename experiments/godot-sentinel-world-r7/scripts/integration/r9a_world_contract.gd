class_name R9AWorldContract
extends RefCounted
## Pure headless read-only world query contract for R9-A regional resistance and political systems
## (being developed in parallel by Claude Code).
##
## Guarantees:
## - Zero dependency on MapCanvas, Camera2D, shaders, or Godot SceneTree.
## - Exposes stable region, settlement, strategic location, entity, connection, distance, and
##   discovery data without implementing any competing diplomacy or faction-relationship rules.

const CONTRACT_ID := "sentinel.r9a.world_contract/1"

var world: WorldDefinition
var navigator: WorldNavigator


func _init(p_world: WorldDefinition, p_navigator: WorldNavigator = null) -> void:
	world = p_world
	navigator = p_navigator if p_navigator != null else WorldNavigator.new(p_world)


## Complete serializable snapshot of the geographical world for R9-A initialization or tests.
func export_snapshot(discovery_state: Dictionary = {}, open_paths: Dictionary = {}) -> Dictionary:
	return {
		"contract": CONTRACT_ID,
		"region": get_region_descriptor(),
		"subregions": get_subregions(),
		"settlements": get_settlements(discovery_state),
		"geographical_connections": get_geographical_connections(open_paths),
		"travel_distances": navigator.settlement_travel_matrix(open_paths),
		"community_locations": get_community_locations(discovery_state),
		"strategic_locations": get_strategic_locations(discovery_state),
		"world_entity_references": get_world_entity_references(),
		"discovery": get_discovery_summary(discovery_state, open_paths),
	}


func get_region_descriptor() -> Dictionary:
	return {
		"region_id": world.world_id,
		"world_version": world.world_version,
		"display_name": world.display_name.duplicate(true),
		"dimensions_km": [float(world.width) * world.km_per_cell, float(world.height) * world.km_per_cell],
		"km_per_cell": world.km_per_cell,
		"seed": world.seed_value,
	}


func get_subregions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sr in world.subregions:
		out.append({
			"subregion_id": str(sr.id),
			"name": sr.get("name", {}).duplicate(true),
			"biome": str(sr.get("biome", "")),
			"bounds_km": sr.get("bounds_km", []).duplicate(),
			"baseline_roman_control": str(sr.get("roman_control", "contested")),
		})
	return out


## Settlement identifiers, production attributes, population, historical status, and geographical traits.
func get_settlements(discovery_state: Dictionary = {}) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in world.settlements:
		var sid := str(s.id)
		var pop: Dictionary = s.get("population", {})
		var families := int(pop.get("families", 30))
		var youth_rate := float(pop.get("youth_rate", 0.5))
		var ident: Dictionary = s.get("identity", {})
		var mkt: Dictionary = s.get("market", {})
		var pos := world.site_pos_km(sid)
		out.append({
			"settlement_id": sid,
			"region_id": world.world_id,
			"subregion_id": str(s.get("subregion", "")),
			"name": s.get("name", {}).duplicate(true),
			"kind": str(s.kind),
			"economy_archetype": str(s.get("economy_archetype", "")),
			"tags": s.get("tags", []).duplicate(),
			"historical_category": str(s.get("historical", {}).get("category", "fictional")),
			"location_km": [pos.x, pos.y],
			"cell": [int(s.cell[0]), int(s.cell[1])],
			"elevation_m": world.elevation_meters(Vector2i(int(s.cell[0]), int(s.cell[1]))),
			"fortification_tier": int(s.get("fortification_tier", 0)),
			"roman_proximity": str(s.get("roman_proximity", "moderate")),
			"population": {
				"families": families,
				"youth_rate": youth_rate,
				"baseline_youth_cap": floori(float(families) * youth_rate),
			},
			"production": {
				"office": str(ident.get("office", "lavradores")),
				"makes": mkt.get("makes", {}).duplicate(true),
				"wants": mkt.get("wants", {}).duplicate(true),
				"baseline_purse": int(mkt.get("purse", 16)),
				"has_smith": s.get("profile", {}).has("smith"),
				"haven": bool(s.get("profile", {}).get("haven", false)),
			},
			"discovery_state": str(discovery_state.get(sid, s.get("default_intel", "unknown"))),
		})
	return out


func get_community_locations(discovery_state: Dictionary = {}) -> Dictionary:
	var out := {}
	for s in world.settlements:
		var sid := str(s.id)
		var pos := world.site_pos_km(sid)
		out[sid] = {
			"pos_km": [pos.x, pos.y],
			"cell": [int(s.cell[0]), int(s.cell[1])],
			"subregion_id": str(s.get("subregion", "")),
			"discovery_state": str(discovery_state.get(sid, s.get("default_intel", "unknown"))),
		}
	return out


## Undirected geographical connectivity edges between neighbouring communities (within max_hours_km threshold).
func get_geographical_connections(open_paths: Dictionary = {}, max_direct_km: float = 17.5) -> Array[Dictionary]:
	var edges: Array[Dictionary] = []
	var matrix := navigator.settlement_travel_matrix(open_paths)
	for i in world.settlements.size():
		var aid := str(world.settlements[i].id)
		for j in range(i + 1, world.settlements.size()):
			var bid := str(world.settlements[j].id)
			var cell: Dictionary = matrix[aid][bid]
			if bool(cell.get("reachable", false)) and float(cell.distance_km) <= max_direct_km:
				edges.append({
					"from": aid,
					"to": bid,
					"distance_km": float(cell.distance_km),
					"lus_hours": float(cell.lus_hours),
					"rom_hours": float(cell.rom_hours),
					"crossings": cell.crossings.duplicate(),
					"same_subregion": str(world.settlements[i].get("subregion", "")) == str(world.settlements[j].get("subregion", "")),
				})
	return edges


## Strategic locations: Roman camps, depots, river crossings, mountain passages, watchpoints, refuges.
func get_strategic_locations(discovery_state: Dictionary = {}) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for rs in world.roman_sites:
		var pos := world.site_pos_km(rs.id)
		out.append({
			"id": str(rs.id),
			"kind": str(rs.kind),
			"subregion_id": str(rs.get("subregion", "")),
			"location_km": [pos.x, pos.y],
			"garrison_base": int(rs.get("garrison_base", 0)),
			"discovery_state": str(discovery_state.get(rs.id, rs.get("default_intel", "unknown"))),
		})
	for cr in world.crossings:
		var pos := world.cell_center_km(Vector2i(int(cr.cell[0]), int(cr.cell[1])))
		out.append({
			"id": str(cr.id),
			"kind": "crossing_" + str(cr.kind),
			"river_id": str(cr.get("river_id", "")),
			"controllable_by": str(cr.get("controllable_by", "")),
			"roman_usable": bool(cr.get("roman_usable", true)),
			"hidden": bool(cr.get("hidden", false)),
			"location_km": [pos.x, pos.y],
		})
	for p in world.pois:
		if str(p.get("category", "")) in ["strategic_observation", "hidden_refuge", "remote_path", "bandit_activity"]:
			var pos := world.site_pos_km(p.id)
			out.append({
				"id": str(p.id),
				"kind": str(p.category),
				"subregion_id": str(p.get("subregion", "")),
				"location_km": [pos.x, pos.y],
				"discovery_state": str(discovery_state.get(p.id, p.get("default_intel", "unknown"))),
			})
	return out


## Stable references to recurring dynamic world entities (patrols, convoys, merchants, bandit lairs).
func get_world_entity_references() -> Dictionary:
	var patrol_refs := []
	for pt in world.patrols:
		patrol_refs.append({"entity_id": str(pt.id), "kind": "roman_patrol", "home_site_id": str(pt.home), "route_id": str(pt.route), "baseline_men": int(pt.men)})
	var convoy_refs := []
	for cv in world.convoys:
		convoy_refs.append({"entity_id": str(cv.id), "kind": "roman_convoy", "from_site_id": str(cv.get("from", "depot_west")), "to_site_id": str(cv.to)})
	var merchant_refs := []
	for mc in world.merchant_circuits:
		merchant_refs.append({"entity_id": "merchant_" + str(mc.id), "kind": "merchant", "stops": mc.get("stops", []).duplicate()})
	var lair_refs := []
	for p in world.pois:
		if str(p.get("category", "")) == "bandit_activity":
			lair_refs.append({"entity_id": str(p.id), "kind": "bandit_lair", "subregion_id": str(p.get("subregion", ""))})
	return {
		"patrols": patrol_refs,
		"convoys": convoy_refs,
		"merchants": merchant_refs,
		"bandit_lairs": lair_refs,
	}


func get_discovery_summary(discovery_state: Dictionary = {}, open_paths: Dictionary = {}) -> Dictionary:
	var sites := {}
	for s in world.all_sites:
		sites[str(s.id)] = str(discovery_state.get(s.id, s.get("default_intel", "unknown")))
	return {
		"sites": sites,
		"open_hidden_paths": open_paths.keys(),
	}
