# R7-B Expanded World Architecture, Settlement & Exploration Catalogues

## 1. Recommended First Expanded Production Region

**World ID:** `beira_herminia_v1` — *Lands of the Herminius (Beira & Zêzere) / Terras do Hermínio*  
**Dimensions:** **48 × 32 km** (`1,536` cells at `1.0 km/cell`) — **12 communities**, **4 subregions**, **3 Roman camps + 2 depots**, **2 rivers**, **4 open crossings + 2 hidden passages/crossings**, **14 exploration POIs**.

### Why 48 × 32 km (12 communities) is the right first production scale
- **~10× the area of `micro.json` (14×11 km)** — room for distinct mountain crests, river valleys, trade crossroads, and a Roman-dominated lowland frontier, while keeping the familiar western valley (`Vau`, `Ribeira`, `Penedo`, `Oxthraca`) as the player's opening foothold.
- **~46× tighter than the legacy 280×256 km R2-H grid** — avoids empty marches and keeps every 3–5 hours of travel packed with meaningful terrain, market, hunting, scouting, or ambush decisions.
- **Measured travel pacing (at standard 2.4 km/h plain march):**
  - Neighbouring settlements: **2.5 – 5.0 in-game hours** (`Vau → Ribeira`: `12.0 km`, `5.0 h`, `0.2 rations`; `Barca → Igaedis`: `7.4 km`, `2.8 h`).
  - Detour impact of closing fords (`Vau → Ribeira`): **`5.0 h → 8.8 h`** (+76%, forcing use of Castra Alta's Roman bridge).
  - Discovery reward of hidden highland pass (`Souto → Lancia`): **`12.8 h → 9.2 h`** (-28%, inaccessible to Roman columns).
  - Cross-region campaign (`Vau → Igaedis`): **`37.2 km`, `15.3 h`** (~1–2 campaign days — requires ration/fatigue planning without excessive waiting).

## 2. Reusable Geographical Data Architecture

All geographical data lives in pure `RefCounted` modules under `scripts/foundation/` with **zero Node, Canvas, Camera, or SceneTree dependencies**:

- **`WorldDefinition` (`scripts/foundation/world_definition.gd`, schema `sentinel.world.region/1`):**
  - Arbitrary `width × height` and `km_per_cell` (never hardcodes valley dimensions).
  - Separate layers: terrain grid (`PackedStringArray`), normalized elevation grid (`PackedFloat32Array`, `140–1,820 m`), subregions, rivers, crossings, roads, strategic passages, settlements, Roman sites, POIs, patrol/convoy routes, and merchant circuits.
  - Full compiled JSON round-trip (`to_compiled_dict()` / `from_compiled_dict()`).
- **`WorldBlueprintLoader` (`scripts/foundation/world_blueprint_loader.gd`):**
  - Hybrid deterministic builder: combines authored JSON blueprints (`data/worlds/*.blueprint.json`) + external catalogues (`data/settlements_catalogue.json`, `data/exploration_catalogue.json`) with seeded procedural minor terrain detail (`WorldRng`).
  - Parametric `build_stress_world()` generator for automated scalability stress testing (`96×64`, `160×104`, etc.).
- **`WorldNavigator` (`scripts/foundation/world_navigator.gd`):**
  - Separate Lusitanian vs Roman `AStarGrid2D` cost layers, dynamic closed-ford detours, discovered hidden paths, route previews (km, hours, rations, fatigue, crossings, Roman road exposure), and cached settlement travel-distance matrix.
- **`WorldValidator` (`scripts/foundation/world_validator.gd`):**
  - Automated invariant verifier checking unique IDs, bounds, settlement passability, crossing bank integrity, Lusitanian & Roman reachability, historical tags, and mandatory gameplay purpose on every POI.

### Coordinate System & Unit Conversions

| Space | Representation | Conversion |
| --- | --- | --- |
| Grid Cell | `Vector2i(cx, cy)` (`0 <= cx < width`, `0 <= cy < height`) | `cx = floori(km.x / km_per_cell)` |
| World Space | `Vector2(x_km, y_km)`, origin `(0, 0)` NW, `+x` East, `+y` South | `cell_center_km(c) = (Vector2(c) + Vector2(0.5, 0.5)) * km_per_cell` |
| Elevation | `float` in `[0.0, 1.0]` | `elevation_meters(c) = roundi(140 + elev * 1680)` |
| Screen / Map Pixels | Rendering layer only (`MapCanvas.CELL_PX = 36.0`) | `px = km * (CELL_PX / km_per_cell)` |

## 3. Settlement Catalogue (12 Communities)

Source of truth: `data/settlements_catalogue.json`. Distinguishes documented historical places (`attested`, `disputed`) from `fictional` communities.

| ID | Name (EN / PT-PT) | Kind | Subregion | Archetype | Historical Status | Families (Youths) | Office | Market Purse & Key Goods (Makes / Wants) |
| --- | --- | --- | --- | --- | --- | ---: | --- | --- |
| `vau` | Vau / Aldeia do Vau | village | Valley of Two Crossings | Trading | Fictional | 25 (12) | `barqueiros` | 16s · makes timber, falcata, lanca, caetra · wants straw |
| `ribeira` | Ribeira / Aldeia da Ribeira | village | Valley of Two Crossings | Farming | Fictional | 70 (35) | `lavradores` | 26s · makes straw, timber, funda · wants lanca |
| `penedo` | Castro do Penedo | castro (T2) | Valley of Two Crossings | Fortified / Livestock | Fictional | 40 (28) | `pastores` | 18s · makes timber, pele, azagaia, caetra · wants falcata, straw |
| `souto` | Souto / Aldeia do Souto | village | Herminius Highlands | Woodland / Mountain | Fictional | 30 (15) | `serra` | 14s · makes timber, funda, azagaia · wants straw, falcata |
| `covao` | Covão / Aldeia do Covão | village | Herminius Highlands | Mountain / Livestock | Fictional (`unknown`) | 22 (13) | `serra` | 12s · makes pele, funda, timber · wants lanca, straw |
| `lancia` | Lancia Oppidana | castro (T3) | Herminius Highlands | Fortified / Mountain | **Disputed** (CIL II 760) (`unknown`) | 60 (36) | `pastores` | 24s · makes falcata, caetra, pele · wants straw |
| `fonte` | Fonte / Aldeia da Fonte | village | Central Hills & Road | Roman Frontier / Smiths | Fictional | 45 (22) | `ferreiros` | 28s · makes falcata, lanca, caetra · wants timber, straw |
| `lameiro` | Lameiro / Aldeia do Lameiro | village | Central Hills & Road | Farming / Livestock | Fictional | 50 (25) | `lavradores` | 22s · makes straw, pele, lanca · wants timber, falcata |
| `barca` | Barca / Aldeia da Barca | village | Central Hills & Road | Trading / Crossing | Fictional | 36 (18) | `barqueiros` | 30s · makes timber, straw, azagaia · wants pele, caetra |
| `igaedis` | Igaedis | castro (T2) | Central Hills & Road | Trading / Fortified | **Attested** (*Civitas Igaeditanorum*, CIL II 760) | 72 (36) | `lavradores` | 36s · makes lanca, caetra, straw, falcata · wants timber, pele |
| `azinhal` | Azinhal / Aldeia do Azinhal | village | Roman Frontier | Woodland / Frontier | Fictional (`unknown`) | 38 (19) | `lavradores` | 18s · makes timber, pele, funda · wants lanca, straw |
| `erisana` | Erisana | castro (T2) | Roman Frontier | Fortified / Frontier | **Disputed** (Appian *Iberica* 69) (`unknown`) | 56 (33) | `pastores` | 24s · makes azagaia, caetra, pele · wants falcata, timber |

## 4. Exploration Location Catalogue (14 POIs + 4 Unknown Communities)

Source of truth: `data/exploration_catalogue.json`. Every location carries a concrete, validator-enforced gameplay purpose (no decorative question marks, no competing quest system):

| Category | Locations | Concrete Gameplay Purpose |
| --- | --- | --- |
| **Discoverable Hunting Areas** | `hunt_bosque_javali` (Boar Thicket), `hunt_charneca_lebre` (Heath of Hares) | Bonus game density (+35% boar / +40% hare) for `Hunting.gd` food provisioning outside villages. |
| **Hidden Refuges** | `refuge_mata_escura` (Dark Wood), `refuge_penha_alta` (High Crag Eyrie) | High cover (0.75), accelerated fatigue/wound rest, hidden timber cutting, eastern sightlines. |
| **Remote Paths** | `path_portela_cabras` (Goatherds' Pass), `path_vau_pedras` (Stone Shallows) | Unlocks hidden mountain ridge & river shortcuts cutting northern travel ~28%, closed to Roman columns. |
| **Trading Opportunities** | `trade_feira_barca` (Drovers' Halt) | Off-village merchant waystation between Barca and Lancia; barter & market rumours. |
| **Abandoned Settlements** | `oxthraca` (**Disputed**, Appian *Iberica* 58), `abandoned_vale_ermo` (Vale Ermo) | Playable ruin hook (`oxthraca-o3.json`: arms, silver, lore); burnt hamlet yielding survivors + 72 h patrol route intel. |
| **Unknown Communities** | `covao`, `lancia`, `azinhal`, `erisana` | Start `unknown` in fog; discovering them unlocks new R6B markets, recruit pools, garrisons, and R9-A political actors. |
| **Bandit Activity** | `bandit_cova_loba` (Wolf's Hollow), `bandit_covil_sul` (Corkwood Den) | Anchors for `Outlaws.gd` bands; clearing protects merchant circuits and recovers stolen cargo/silver. |
| **Strategic Observation** | `watch_torre_granito` (Granite Lookout) | Grants `+3.5 km` sightline over Castra Alta Bridge and Via Romana to spot convoys before setting an ambush (`Waylay`). |
| **Resource Locations** | `resource_pinhal_serra` (Old-Growth Pine Stand), `resource_seara_abandonada` (Untended Grain Terraces) | High-yield (+40%) timber/straw cutting sites for `Works.gd` palisades & fire rolls plus emergency grain foraging. |
