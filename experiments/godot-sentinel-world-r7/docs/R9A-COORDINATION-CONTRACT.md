# R9-A Coordination Contract — Headless World API for Regional Resistance & Politics

**Contract ID:** `sentinel.r9a.world_contract/1`  
**Implementation:** `experiments/godot-sentinel-world-r7/scripts/integration/r9a_world_contract.gd` (`R9AWorldContract`)  
**Audience:** Claude Code (R9-A regional resistance and political systems)

## 1. Architectural Boundary

- **Zero visual dependency:** `R9AWorldContract` depends ONLY on `WorldDefinition` and `WorldNavigator` (`RefCounted`). It can be instantiated in headless tests or simulation modules without loading `MapCanvas`, `Camera2D`, shaders, or any Godot `Node`.
- **No competing diplomacy rules:** This module exposes **geographical, demographic, economic, logistical, and discovery facts only**. It does **not** implement factions, alliances, pacts, political stance transitions, rumours/propaganda mechanics, or regional resistance meters — all political authority remains exclusively in R9-A.
- **Stable identifiers:** Every `region_id`, `subregion_id`, `settlement_id`, `crossing_id`, `strategic_location.id`, and `entity_id` is deterministic and invariant across seeds.

## 2. GDScript Query API

```gdscript
var world := WorldBlueprintLoader.load_default(seed)
var nav := WorldNavigator.new(world)
var api := R9AWorldContract.new(world, nav)

var region: Dictionary = api.get_region_descriptor()
var subregions: Array[Dictionary] = api.get_subregions()
var settlements: Array[Dictionary] = api.get_settlements(discovery_state)
var connections: Array[Dictionary] = api.get_geographical_connections(open_paths, 17.5)
var distances: Dictionary = nav.settlement_travel_matrix(open_paths)
var locations: Dictionary = api.get_community_locations(discovery_state)
var strategic: Array[Dictionary] = api.get_strategic_locations(discovery_state)
var entities: Dictionary = api.get_world_entity_references()
var discovery: Dictionary = api.get_discovery_summary(discovery_state, open_paths)
var snapshot: Dictionary = api.export_snapshot(discovery_state, open_paths)
```

## 3. Data Schema Reference

### 3.1 `region` & `subregions`
```json
{
  "region_id": "beira_herminia_v1",
  "world_version": 1,
  "display_name": {"en": "Lands of the Herminius (Beira & Zêzere)", "pt-PT": "Terras do Hermínio (Beira e Zêzere)"},
  "dimensions_km": [48.0, 32.0],
  "km_per_cell": 1.0,
  "seed": 147
}
```
Each `subregion` exposes `subregion_id`, `name` (`en`/`pt-PT`), `biome`, `bounds_km`, and `baseline_roman_control` (`"free"` | `"contested"` | `"roman_dominated"`).

### 3.2 `settlements[]`
Each settlement entry exposes:
- **Identifiers & location:** `settlement_id`, `region_id`, `subregion_id`, `name` (`en`/`pt-PT`), `kind` (`"village"` | `"castro"`), `location_km` `[x, y]`, `cell` `[cx, cy]`, `elevation_m`
- **Geographical & military context:** `economy_archetype`, `tags[]`, `historical_category` (`"attested"` | `"disputed"` | `"legendary"` | `"fictional"`), `fortification_tier` (`0..3`), `roman_proximity` (`"low"` | `"moderate"` | `"high"`)
- **Population:** `population: {families, youth_rate, baseline_youth_cap}`
- **Production & market:** `production: {office, makes, wants, baseline_purse, has_smith, haven}`
- **Discovery:** `discovery_state` (`"unknown"` | `"rumoured"` | `"known"`)

### 3.3 `geographical_connections[]` & `travel_distances`
- `geographical_connections`: Undirected adjacency edges between neighbouring communities within `max_direct_km` (26 edges on `beira_herminia_v1`), carrying `{from, to, distance_km, lus_hours, rom_hours, crossings[], same_subregion}`.
- `travel_distances[from_id][to_id]`: Complete 12×12 travel matrix (`reachable`, `distance_km`, `lus_hours`, `rom_hours`, `crossings[]`) allowing R9-A to model messenger delay, news spread, military reinforcement radius, and Roman coercion reach accurately.

### 3.4 `strategic_locations[]` & `world_entity_references`
- `strategic_locations`: All Roman forts/depots (`garrison_base`), river crossings (`river_id`, `controllable_by`, `roman_usable`, `hidden`), and tactical POIs (`strategic_observation`, `hidden_refuge`, `remote_path`, `bandit_activity`).
- `world_entity_references`: Stable IDs for `patrols[]` (`entity_id`, `home_site_id`, `route_id`, `baseline_men`), `convoys[]` (`entity_id`, `from_site_id`, `to_site_id`), `merchants[]` (`entity_id`, `stops[]`), and `bandit_lairs[]` (`entity_id`, `subregion_id`).

### 3.5 `discovery`
```json
{
  "sites": {"vau": "known", "lancia": "unknown", "...": "..."},
  "open_hidden_paths": ["pass_herminio"]
}
```
Allows R9-A to gate diplomatic outreach or rumour propagation on whether Viriato's company has discovered a community or heard of it.
