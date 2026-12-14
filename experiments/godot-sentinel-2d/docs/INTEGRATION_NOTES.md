# V2 Integration Notes (Claude Terminal Art Swap & Claude Desktop Campaign)

## 1. Replacing Presentation Art (Claude Terminal / Astra Modular Assets)
The entire V2 gameplay upgrade keeps simulation (`scripts/sim/`) strictly decoupled from rendering (`scripts/world/map_renderer.gd`, `scripts/ui/battle_renderer_2d.gd`).

- **Zero new sprite files were added in V2.** All V2 visual feedback (slash arcs, shield sparks, knockback offsets, dust/blood ground scars, burning roundhouse flames, sight cones, morale badges, officer stars) is rendered procedurally in `BattleRenderer2D` on top of whichever textures are loaded.
- **To swap in Astra's modular tilesets/sprites:**
  1. Replace textures loaded in `MapRenderer2D.setup()` and `BattleRenderer2D.setup()` (or adapt frame size constants `UNIT_W/UNIT_H`, `CART_W/CART_H`).
  2. `BattleSim2D` exposes pure world coordinates (`Soldier.pos`, `Soldier.lunge_off`, `Soldier.knock_off`, `Soldier.facing_left`, `Soldier.atk_anim_t`, `Soldier.hit_flash_t`, `Soldier.stagger_t`, `Soldier.is_officer`, `Soldier.carrying`) and `BattleSim2D.fx_events` (`slash`, `thrust`, `shield_block`, `flank_crit`, `charge_impact`, `kill`, `morale_break`, `rally_wave`, `disengage`, `trap_trigger`, `order_complete`, `building_hit`, `prisoner_freed`).
  3. Any modular map loader from Astra only needs to implement the `EaglesRoadMap` query surface (`tile_kind`, `elevation_at`, `cover_at`, `passable`, `reachable`, `speed_factor_at`, `road_waypoints`, `exits`, `prep_anchors`, `hearth_lights`, `buildings`).

## 2. Consuming Structured Encounter Results (Claude Desktop Campaign)
When any battle ends, `BattleSim2D.battle_ended(result: Dictionary)` emits a pure JSON-serializable dictionary built by `EncounterResult2D.build(...)` (`scripts/sim/encounter_result_2d.gd`):

```json
{
  "schema_version": "sentinel.encounter_result.v1",
  "encounter_id": "convoy_ambush | village_defense | outpost_raid",
  "encounter_name": "Eagles' Road — Convoy Ambush",
  "seed": 147,
  "outcome_code": "decisive_victory | victory | partial | withdrawal | defeat",
  "verdict": "DECISIVE GUERRILLA VICTORY",
  "duration_s": 54.2,
  "consequence_summary": "...",
  "rewards": {
    "provisions": 4,
    "weapons_captured": { "gladii": 8, "scuta": 5, "pila": 6, "total": 19 },
    "equipment_recovered": { "iron_mail": 4, "helmets": 6, "supply_value": 420 },
    "prisoners_freed": 0,
    "villagers_saved": 0,
    "reputation": { "clan_renown": 24, "roman_heat": 18 }
  },
  "roster_aftermath": [
    {
      "id": 1,
      "name": "Viriato",
      "squad": "Wolves",
      "role": "viriato",
      "status": "extracted | alive | wounded | fallen",
      "kills": 4,
      "damage_dealt": 412,
      "xp_gained": 145,
      "leveled_up": true,
      "veterancy": "Seasoned"
    }
  ],
  "tactical_telemetry": {
    "lus_total": 25, "lus_extracted": 18, "lus_wounded": 4, "lus_dead": 3,
    "rom_total": 50, "rom_dead": 22, "rom_routed": 24,
    "officers_slain": 1, "flank_crits": 19, "shield_blocks": 14,
    "traps_used": ["obstruction_defile", "sling_perch_north"],
    "traps_triggered": 1, "viriato_alive": true
  }
}
```

- `BattleSim2D.last_result_json()` also returns the serialized JSON string directly for campaign persistence or bridge handoff.
