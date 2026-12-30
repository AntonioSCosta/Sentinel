class_name BattlefieldGeographyBridge
extends RefCounted
## Translates WorldDefinition coordinates and encounter types into the exact encounter site
## and battlefield selection contract used by experiments/godot-sentinel-2d (encounters.gd &
## battlefield_generator.gd + data/campaign/fields.json).
## Does NOT rewrite battlefield generation or deployment; explicitly reports missing contracts.

const FIELD_FAMILIES := {
	"forest": "woodland",
	"refuge": "woodland",
	"hills": "rocky",
	"mountain": "rocky",
	"pass": "rocky",
	"plain": "open",
}

const WAYS := ["road", "track", "bridge", "ford"]


## Builds the exact 7x7 terrain patch and battlefield contract payload for a given world position.
static func build_battle_geography(world: WorldDefinition, pos_km: Vector2, encounter_type: String = "campo-aberto",
		site_id: String = "", open_paths: Dictionary = {}) -> Dictionary:
	var cell := world.km_to_cell(pos_km)
	var center_kind := world.kind_for(cell, open_paths)
	var patch_rows: Array[String] = []
	for dy in range(-3, 4):
		var row := ""
		for dx in range(-3, 4):
			var c := cell + Vector2i(dx, dy)
			if world.in_bounds(c):
				var k := world.kind_for(c, open_paths)
				row += str(WorldDefinition.TERRAIN_RULES[k].symbol)
			else:
				row += " "
		patch_rows.append(row)

	# Compute family using exact BattlefieldGenerator.spec_of weighting (center=9, cardinal=1, diagonal=0.7)
	var weight := {"woodland": 0.0, "open": 0.0, "rocky": 0.0}
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var k := world.kind_for(cell + Vector2i(dx, dy), open_paths)
			var fam := str(FIELD_FAMILIES.get(k, ""))
			if fam != "":
				weight[fam] += 9.0 if (dx == 0 and dy == 0) else (1.0 if (dx == 0 or dy == 0) else 0.7)
	var family := "open"
	for fam in ["woodland", "rocky", "open"]:
		if weight[fam] > weight[family]:
			family = fam

	var road_near := world.near_road(pos_km, 1.0)
	var river_near := world.near_river(pos_km, 1.5)
	var battlefield := _select_battlefield(world, encounter_type, center_kind, site_id, pos_km)
	var missing := _detect_missing_contracts(world, pos_km, encounter_type, center_kind, site_id, river_near, open_paths)

	return {
		"world_id": world.world_id,
		"anchor_km": [snappedf(pos_km.x, 0.01), snappedf(pos_km.y, 0.01)],
		"cell": [cell.x, cell.y],
		"terrain": center_kind,
		"elevation_m": world.elevation_meters(cell),
		"road_near": road_near,
		"river_near": river_near,
		"settlement_id": site_id if world.settlements_by_id.has(site_id) else null,
		"patch": {
			"radius": 3,
			"legend": WorldDefinition.SYMBOL_TO_KIND.duplicate(),
			"rows": patch_rows,
		},
		"resolved_family": family,
		"battlefield": battlefield,
		"missing_contracts": missing,
	}


static func _select_battlefield(world: WorldDefinition, encounter_type: String, center_kind: String,
		site_id: String, pos_km: Vector2) -> Dictionary:
	if encounter_type == "assalto-forte":
		return {"id": "roman_fort", "scenario": "res://data/scenarios/roman-fort.json", "mode": "authored_fort"}
	if encounter_type == "assalto-acampamento":
		return {"id": "roman_camp", "scenario": "res://data/scenarios/roman-camp.json", "mode": "authored_camp"}
	if encounter_type == "defesa-aldeia" and site_id != "" and world.settlements_by_id.has(site_id):
		if pos_km.distance_to(world.site_pos_km(site_id)) <= 1.2:
			return {"id": "village", "scenario": "", "mode": "village_defence"}
	if center_kind in ["ford", "bridge", "river", "shallows"]:
		return {"id": "o_vau", "scenario": "", "mode": "crossing_map"}
	return {"id": "field", "scenario": "", "mode": "procedural_field"}


static func _detect_missing_contracts(world: WorldDefinition, pos_km: Vector2, encounter_type: String,
		center_kind: String, site_id: String, river_near: bool, open_paths: Dictionary) -> Array[String]:
	var gaps: Array[String] = []
	# 1. River-adjacent encounters outside an actual ford/bridge cell have no river-flank generator parameter yet
	if river_near and not (center_kind in ["ford", "bridge", "river", "shallows"]):
		gaps.append("river_flank_contract: BattlefieldGenerator lacks a river-edge barrier parameter for non-crossing river-adjacent fights")
	# 2. Fortified hilltop castros currently reuse the open village defence layout
	if encounter_type == "defesa-aldeia" and site_id != "" and world.settlements_by_id.has(site_id):
		if str(world.settlements_by_id[site_id].kind) == "castro":
			gaps.append("castro_defence_contract: VillageWatch/village_layout models open aldeias; dry-stone ring-wall castro defence layout is not yet distinct")
	# 3. Mountain pass vs general rocky hills share one 'rocky' family without elevation gradient or slope vector
	if center_kind in ["mountain", "pass"]:
		gaps.append("elevation_slope_contract: fields.json maps hills/mountain/pass to one 'rocky' family without passing macro slope direction or altitude")
	# 4. Hidden paths vs paved Roman roads share road/track binary without surface/width distinction for carts
	var c := world.km_to_cell(pos_km)
	if world.hidden_cells.has(c) and open_paths.has(world.hidden_cells[c].id):
		gaps.append("hidden_path_battlefield_contract: BattlefieldGenerator._road_of treats narrow secret passes/shallows like generic tracks/crossings")
	# 5. Subregion biome palette (mountain pine vs southern corkwood/holm-oak vs river meadow) not yet forwarded
	if not world.subregions.is_empty():
		gaps.append("biome_palette_contract: encounter request does not yet carry subregion biome id for regional visual ground dressing")
	return gaps
