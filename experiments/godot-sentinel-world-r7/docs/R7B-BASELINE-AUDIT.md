# R7-B Baseline Audit — Production Campaign (`develop` @ `7b64ada`)

## 1. Audited Commit & Environment

- **Branch / SHA:** `origin/develop` at `7b64ada7d328236fb04bff054222fafa221cee75` (Merge PR #89 `feat/r6b-trade-construction`).
- **Active Production Campaign:** `experiments/godot-sentinel-2d/` (`scenes/micro.tscn` → `SimContext.micro_valley()`).
- **Godot Version:** `4.7.2.stable.official.ed1daf0bf` (`gl_compatibility`, 1600×900).
- **Baseline Test Verification (unmodified `develop`):**
  - `tests/campaign/run_tests.gd`: **96 passed, 0 failed**
  - `tools/test_trade.gd`: **110 checks, 0 failures**
  - `tools/test_integrity.gd`: **48 checks, 0 failures**
- **Parallel Work Verified:** Draft PR #90 (`prototype/r8a-galba-prologue` → `develop`) touches exclusively `experiments/godot-sentinel-prologue/`. No files in `experiments/godot-sentinel-2d/` are modified by PR #90 or by R7-B.

## 2. Production System Audit (All 15 Areas)

| System | Production Files | Current State on `develop` (post-R6B) | Integration Implications for Expanded World |
| --- | --- | --- | --- |
| **Merchants** | `trade.gd`, `outlaws.gd`, `micro.json` | 2 named merchants (`boutius`, `reburrus`) enter via `market.gate`, visit safe villages in distance order, barter finite stock, flee danger (`sight_km: 2.2`, `keep_km: 1.6`), leave and return after `away` days. Drawn with civilian sprites (`civil32.png`). | Expanded world scales cleanly to 3 merchant circuits (`boutius`, `reburrus`, `tanginus`) using `market.villages` and `market.gate` without changing `trade.gd` rules. |
| **Village markets** | `trade.gd`, `micro.json` | Finite inventory per village (`makes` up to `par`, `wants`, `purse` silver). Prices driven by posture (`comprometida`/`amiga`/`neutra`), supply (`scarce`/`usual`/`plenty`), `negociante` trait; no arbitrage. | Every one of the 12 expanded communities defines a distinct `purse`/`makes`/`wants` profile aligned to its geography and archetype. |
| **Community production** | `settlements.gd`, `trade.gd`, `campaign_rules.json` | Seasonal food production by `office` (`lavradores`, `pastores`, `serra`, `barqueiros`, `ferreiros`) reduced by `away` youths and `punished` status; daily craft production in `trade.gd` halted when `punished`, `hungry`, or raided. | All 12 expanded settlements use valid `campaign_rules.json` offices and finite R6B goods (`timber`, `straw`, Lusitanian arms/shields/armour). |
| **Resource transport** | `company.gd`, `trade.gd`, `works.gd` | Unified inventory on `state.company`: `food`, `silver`, `items`, `materials` (`timber`, `straw`), and built `works` (`stakes`, `fire_roll`). Captured convoy carts break up for `cart_timber: 5`. | Larger distances make cargo planning meaningful: hauling timber from mountain woods to lowland plains imposes real travel-pace trade-offs. |
| **Carrying capacity** | `company.gd`, `world_rules.json`, `micro.json` | `carry_per_man: 4.0` (scaled valley), hard ceiling `carry_most: 1.6×` capacity, speed penalty `load_slow: 0.25` down to `load_min: 0.75`. Includes materials reserved for in-progress construction. | `WorldNavigator.preview_route()` exposes load-adjusted travel hours and fatigue estimates before committing to a march. |
| **Construction materials** | `works.gd`, `world_rules.json` | `timber` cut in `["forest", "refuge"]` (4 h, 0.5/man, load 1.0); `straw` cut in `["plain"]` (2 h, 0.8/man, load 0.5). Builds `stakes` (8 timber) and `fire_roll` (8 straw), max 3 each. | Expanded world audits abundant timber & straw terrain cells plus dedicated high-yield resource POIs (`resource_pinhal_serra`, `resource_seara_abandonada`). |
| **Hunting** | `hunting.gd`, `micro.json` | 3×3 km hunting grounds (`ground_km: 3`), terrain-derived capacity for `hare`, `deer`, `boar` (+40% boar near water), 16-day recovery, tracker bonuses (`batedor`/`scout`/`cacador`), zero RNG draws unless hunting. | 48×32 km expands hunting from 20 valley grounds to **176 grounds** across river bends, woodland, and upland heaths, plus 2 dedicated hunting POIs. |
| **Bandits** | `outlaws.gd`, `micro.json` | Seed-isolated RNG (`bands_rng`), finite `bands_pool`, lairs in `["forest", "hills", "refuge"]` ≥ `lair_km` from sites, robs merchants/travellers, flees stronger forces. | **Key compatibility note:** `outlaws.gd:79` currently checks reachability to hardcoded `"vau"`. Preserving `"vau"` in `beira_herminia_v1` keeps `outlaws.gd` working with zero changes! |
| **Garrisons** | `garrison.gd`, `world_rules.json` | Company men posted to friendly/committed villages (`max: 5/10`), fed from village `spare_food`, defend automatically against raids or join battles within `near_km: 1.2`. | 12 communities make garrison allocation a genuine regional strategic decision rather than trivial coverage of 3 villages. |
| **Roman patrols** | `rome.gd`, `micro.json` | Fort-homed patrols follow named waypoint `routes` using Roman A* costs (`roman_cost`, preferring paved `road` 0.6 and avoiding `mountain` 4.0). | 6 patrols across 3 Roman camps (`fort_alta`, `castra_ripae`, `castra_hiberna`) patrol the Via Romana and river crossings. |
| **Convoys** | `rome.gd`, `world_rules.json`, `micro.json` | Supply convoys load at `depot` and march to forts (`to`) carrying food, silver, items, and `cart_timber`. Praetor column requests convoys when low on food. | 3 convoys supply the 3 forts along the southern Roman road network; `depot_west` maps to `"depot"` for direct `rome.gd` compatibility. |
| **Campaign travel** | `company.gd`, `region.gd`, `world_sim.gd` | Fixed 0.25 h ticks, `AStarGrid2D` on 1 km cells, speed = `base × terrain × weather × pace(0.6) × size × fatigue × load × night(0.85)`. | `Region.new(dict, terrain)` already accepts arbitrary `width`×`height` without hardcoded 14×11 dimensions. |
| **Save/load** | `save_game.gd`, `world_upgrade.gd` | Version 4 (`sentinel.world.save`) with readable JSON + exact binary base64 copy. Enforces `state.get("scenario", "r2h") != ctx.scenario`. | Existing `scenario` guard naturally isolates `micro04` saves; R7-B recommends explicit `world_id` + `world_version` fields with zero silent migration. |
| **Intelligence** | `vision.gd`, `exploration.gd` | Explored cell bitstring, `unknown → rumoured → known` site states, hidden paths discovered by scouts (`batedor`/`montanhes`), rumours, traces, and friendly village news. | Directly supports unknown highland communities (`covao`, `lancia`), hidden crossings (`shallows_north`), and hidden passes (`pass_herminio`). |
| **Battle transitions** | `encounters.gd`, `battlefield_generator.gd`, `fields.json` | Freezes `sentinel.encounter.request` v1 with 7×7 terrain `patch`, `battlefield` selector (`roman_fort`, `roman_camp`, `village`, `o_vau`, `field`), and deployment terms (`R5E`). | Verified live: `Encounters.freeze()` + `BattlefieldGenerator.generate()` build valid woodland, open, and rocky battlefields directly from our 48×32 world. |

## 3. Changes Since Original R7-A Era (Legacy V0.6/R2-H → Current R6B)

1. **Active campaign migrated to `micro.json` (14×11 km, `micro04`):** R2 through R6B developed war, company progression (R4), procedural battlefields (R5A–R5E), hunting/outlaws (R6A/R6A.1), and finite-stock trade/construction (R6B) specifically on `SimContext.micro_valley()`.
2. **Legacy `region.json` (280×256 km R2-H) became unmaintained for R6A/R6B:** `micro.json` holds the `hunting`, `outlaws`, `market`, `scale`, and `battlefields` tuning blocks that `region.json` lacks.
3. **Production-specific hardcoded site IDs to respect during future integration:**
   - `outlaws.gd:79` checks `ctx.region.site_pos("vau")` when picking bandit lairs.
   - `war.gd:8` hardcodes `IDS := ["ribeira", "vau", "penedo"]` for the Two Crossings autumn scenario.
   - `rome.gd:92` checks `War.sworn(state, "vau")` to shut `"ford"` cells to Rome.
   - `world_gen.gd:113` hardcodes `"depot"` as convoy home.
   - Preserving `"vau"`, `"ribeira"`, `"penedo"`, `"fort_alta"`, and `"depot"` inside `beira_herminia_v1`'s western valley guarantees immediate compatibility while allowing clean future generalization when R9-A replaces `war.gd`.
