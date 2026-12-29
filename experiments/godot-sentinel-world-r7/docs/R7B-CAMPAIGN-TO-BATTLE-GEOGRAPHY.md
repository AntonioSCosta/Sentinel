# R7-B Campaign-to-Battle Geography Mapping & Missing Contracts

## 1. Existing Production Battlefield Interface (Audited)

In `experiments/godot-sentinel-2d/`, `Encounters.freeze()` builds a `sentinel.encounter.request` v1 containing:
- `site.terrain`: center cell kind
- `site.patch`: 7×7 ASCII terrain grid (`radius: 3`) + legend
- `site.road_near`: boolean within 1.0 km
- `site.settlement_id` / `site.village` / `site.fort`
- `battlefield`: `{id, scenario, wanted, heading}`

`BattlefieldGenerator.spec_of(req)` reads ONLY `req.site.patch` and `fields.json` (`woodland`, `open`, `rocky`) without touching campaign simulation state. R7-B's `BattlefieldGeographyBridge` (`scripts/integration/battlefield_geography_bridge.gd`) preserves this exact interface without rewriting battlefield generation or deployment.

## 2. Geography-to-Battlefield Mapping Across All 7 Encounter Types

| World Geography Context | Example Location (`beira_herminia_v1`) | Selected `battlefield.id` | `BattlefieldGenerator` Family | Verified Behavior |
| --- | --- | --- | --- | --- |
| **Woodland encounter** | `refuge_mata_escura` `[8, 10]` | `field` | `woodland` | Dense tree canopy (`forest: 0.50`), slow movement `1.3`, tight ambush gap `125 px`. Verified live in `verify_production_r6b_compat.gd` (`64×40` tiles). |
| **Open countryside** | Southern plains `[28, 22]` | `field` | `open` | Low tree cover (`0.05`), dry-stone farm plot walls (`3`), wide engagement gap (`390 px`). Verified live (`64×40` tiles). |
| **Mountain / highland terrain** | Hermínio crest `[23, 5]` | `field` | `rocky` | High crags (`15`), cliffs/scarps (`3`), defile pinch along roads. Verified live (`64×40` tiles). |
| **Road / convoy encounter** | Via Romana `[10, 20]` | `field` (with `road_near: true`, `heading`) | Inherited from flanking terrain (`open`/`woodland`/`rocky`) | Generates aligned road/track across battlefield following enemy march heading; supports R6A.1 two-sided road ambushes. |
| **River / crossing encounter** | Vau Ford `[14, 13]` / Castra Alta Bridge `[15, 20]` | `o_vau` | Authored crossing map | Preserves the authored river-crossing tactical battlefield (`o_vau`) at fords, bridges, and shallows. |
| **Settlement defence** | `ribeira` `[18, 13]` / `lancia` `[29, 7]` | `village` | Authored village defence (`village_layout.gd`) | Fires within `1.2 km` of raided settlement; passes `site.village` (`families`, `look`, `warned`, `militia`). |
| **Roman camp / fort assault** | `fort_alta` `[19, 21]` / `castra_ripae` `[32, 24]` | `roman_fort` / `roman_camp` | Authored Roman fortification scenario | Selects `roman-fort.json` (static fort assault) or `roman-camp.json` (praetor marching camp night raid) with approach direction (`north`/`south`/`east`/`west`). |

## 3. Documented Missing Contracts (Future Production Follow-Up)

`BattlefieldGeographyBridge.build_battle_geography()` programmatically flags five contract gaps where expanded world geography contains useful tactical information that `fields.json` / `encounters.gd` do not yet consume:

1. **`river_flank_contract`:** Fighting *adjacent* to a river (`river_near == true`, not on a ford/bridge cell) currently generates an ordinary dry `field` with no water flank barrier. Adding an optional `site.river_edge: "n"|"s"|"e"|"w"|""` field would allow impassable riverbanks on one flank without changing deployment rules.
2. **`castro_defence_contract`:** Fortified hilltop castros (`penedo`, `lancia`, `igaedis`, `erisana`, `fortification_tier: 2..3`) currently route to the open lowland `village` defence layout. Adding `site.village.fortification_tier` would let future tactical maps dress dry-stone perimeter walls and elevation gates for castros.
3. **`elevation_slope_contract`:** `fields.json` collapses `hills`, `mountain`, and `pass` into one `"rocky"` family with no macro slope vector or altitude (`elevation_m`). Forwarding `site.elevation_m` and `site.slope_dir` would let high-pass battles orient uphill/downhill scarps accurately.
4. **`hidden_path_battlefield_contract`:** Encounters on discovered `pass` or `shallows` cells currently behave like generic `track`/`o_vau` cells. Adding `site.narrow_way: true` would distinguish goat-tracks from cart-width Roman roads.
5. **`biome_palette_contract`:** Subregions span pine highlands (`serra_herminios`), river meadows (`vale_duas_passagens`), and holm-oak/corkwood plains (`raia_romana`). Forwarding `site.subregion_biome` would let the existing renderer select matching tree/ground palettes with zero simulation changes.
