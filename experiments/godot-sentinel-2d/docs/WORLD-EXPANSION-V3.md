# Sentinel — World Expansion V3 (Eagles' Road)

Branch `feature/sentinel-world-expansion-v3`, from V2 (`7695d3b`). Design record:
`design/quick-specs/world-expansion-v3-2026-12-14.md`. Same simulation, same encounter contract v1, same battle. The
save format moves to version 2, with a migration from version 1.

Further documents:

- `docs/HISTORICAL-SOURCES-V3.md`: sources, categories, departures from the record;
- `docs/WORLD-DATA-FORMAT-V3.md`: data and APIs for Astra and Freebuff;
- `contracts/location_visit.v1.md`: the location contract.

## What a player sees now

- **A larger land.** The map is 80×52 km, four times the V2 valley, which is kept as its north-west quarter. To the
  east lie the high serra (Covão, the Cova da Loba, the Berrões, the Cabeço das Ofertas). To the south lie the Roman
  lowlands, Castra Hiberna, Fonte with its smiths, the empty Vale Ermo and Barca at the ford. Beyond the great river
  are Mons Veneris and the Anta. In the south-east are Erisana and the burnt walls of Oxthraca.
- **Slower marching** that depends on the column: the band's size, its fatigue, what it carries, and the terrain.
  Fatigue shows in the company line from 30. Above 70 the chronicle warns that the men will lose heart.
- **Actions beside the site.** Click a site to open a small panel next to it: icons with one English word, such as
  Recruit, Trade, Smith, Treat, Ask, Help, Rest, Search, Shelter, Watch, Free and Leave. A disabled action says why
  in its tooltip. "?" shows the place's line and how historical it is.
- **Places to search.** Each find is taken once and the map marks the place as searched. Finds include gear, silver,
  food, morale, fame, survivors who join, a hidden path, and knowledge of the Roman rounds. The prisoners of Castra
  Hiberna can only be freed at night, and Rome notices.
- **A land that shows what happens.** Smoke over a raided village, burnt roofs, untended fields, refugees on the road
  (they reach another village and stay there), Roman search parties, the marks of a fight, empty roads by the forts
  under *castigo*, an exhausted column, the band's camp.

## Travel and pacing: V2 → V3

Measured with `tools/pacing_report.gd`, 8 seeds × 30 days. The players are crude scripts. The numbers show
tendencies; **they do not show that the game is fun**. Raw output:
`production/qa/evidence/world-expansion-v3/pacing_before_v2.txt` and `pacing_after_v3.txt`.

**Speed.** A fresh band on plain ground: 4.0 → **2.4 km/h (60%)**. The same V2 trips take 1.7× as long: Vau to
Ribeira 3.2 → 5.4 h, Vau to Penedo 6.0 → 10.1 h. The new trips run from 8.7 h (Covão to the Cova da Loba) to 16.6 h
(Vau to Barca).

| Player (8 seeds × 30 days, means) | V2 | V3 |
|---|---|---|
| Careful: encounters | 47.5 | 22.0 |
| Careful: longest quiet stretch | 24.2 h | 23.5 h |
| Careful: days under *castigo* / *pretor* | 7.8 / 1.2 | 3.3 / 0.7 |
| Careful: dead / deserted | 3.0 / 0.4 | 2.4 / 0.9 (max 7) |
| Roamer: encounters | 34.6 | 25.2 |
| Roamer: longest quiet stretch | 30.6 h | 24.7 h |
| Roamer: days under *castigo* / *pretor* | 28.8 / 14.2 | 26.1 / 9.7 |
| Roamer: dead / deserted | 13.0 / 0.4 | 12.1 / 4.0 (max 31, one starving seed) |
| Raids on villages (idle / careful / roamer) | 6 / 3.1 / 6 | 9 / 7.2 / 10.8 |
| Hungry days (careful / roamer) | 1.1 / 3.4 | 1.5 / 3.5 |

The new "explorer" player walks the new land and searches its places. It searches 5 places, finds 2 men, fights 0.6
times and has a 44 h longest quiet stretch. Each seed marches about 900 km and eats 94 food.

What the numbers say:

- **Fewer fights, about the same rhythm.** A careful player meets Rome half as often, a roamer about a quarter less.
  But the longest stretch with nothing happening did not grow (about 24 h), because rumours, sightings, traces,
  refugees and smoke fill the march. Whether 22 fights a month feel too few is a playtest question.
- **Rome presses less on cautious play and as much on reckless play.** The roamer still brings out the praetor in
  8 of 8 seeds.
- **More raids**: 8 settlements instead of 5, a third fort, and its patrol.
- **Fatigue matters, and the cost of ignoring it was measured.** A player who never rests loses 14.5 (careful) to 20
  (explorer) men in 30 days (`pacing_v3_never_rests.txt`). The scripted players now rest at the warning (70). With
  that rule, desertion stays near V2 except in seeds where food ran out: every seed with more than 2 deserters had
  8 or more hungry days. The larger land punishes poor supply. That is intended, but harsh on the crude scripts.
- **Saudoso** (homesick) warriors meet their limit more often in a larger world. This was not measured separately.

## Performance (`tools/perf_campaign.gd`)

| | V2 (40×26, 10 sites) | V3 (80×52, 22 sites) |
|---|---|---|
| New campaign | 0.9 ms | 1.0 ms |
| Path, corner to corner | 0.12 ms (38 cells) | 0.52 ms (100 cells) |
| Tick average / p95 | 0.31 / 0.45 ms | 0.45 / 0.68 ms |
| Tick worst (960 ticks) | 1.2 ms | 1.2–3.3 ms across runs |
| Save size / round trip | 22 KB / 4.7 ms | 25 KB / 8.7–10.6 ms |

The map draws only the cells on screen. The test suite fails if a tick averages more than 2 ms.

## Validation

| Suite | Result |
|---|---|
| `tests/campaign/run_tests.gd` | **63 / 63** (39 earlier + 24 V3 in `world_expansion_test.gd`) |
| `tools/test_open_world_v03.gd` | 57 / 57 |
| `tools/test_integration_2d.gd` | 23 / 23 |
| `tools/test_sentinel_v2.gd` | 17 / 17 |
| `tools/test_sentinel_2d.gd` | 30 / 31: the same pre-existing failure, in Antigravity's combat (`docs/VALIDATION-V0.3.md`) |
| `tools/e2e_flow.gd` | 0 failed |

The V3 tests cover:

- the world (size, the V2 valley kept, reachability, place kinds);
- travel (pace band; size, fatigue and load; fatigue and the warning; small bands outpace Roman columns);
- alternative routes (the smugglers' ford: 27 h → 11 h; the herders' track: −18%; Rome never uses either);
- actions by kind and state, and service effects;
- Oxthraca's discovery and every place's era and text;
- the location contract (fields, time stops, a pending visit survives a reload, applied once, finds not offered are
  refused);
- persistent finds, prisoners only at night, paths and intel;
- atmosphere (punishment, refugees arriving, nothing shown on unexplored ground);
- the migration of a real V2 save (`fixtures/save_v2_world40.json`, written by the unmodified V2 code), deterministic
  after reload;
- the V2 profile effects left untested before (rumour bonus, haven while neutral, a secret told once);
- the tick budget.

**Watched failing.** Eleven faults were put into the code on purpose, one at a time: pace, receipts, offers, services for
collaborators, haven, rumour bonus, migration, refugees, cue filtering, night, and the time freeze. Each was caught
by its test. Two tests (offers and migration) let their fault through on the first try and were strengthened.

**A runner fix.** A test that hit a script error used to pass: Godot aborts the function and it returns `""`.
`run_tests.gd` now counts script errors through a `Logger` and fails any test during which one occurred. This was
checked with a deliberate error.

Screenshots: `production/qa/evidence/world-expansion-v3/` (`--tour=v3`, seed 147, `--test-adapter`). Shots 14 and 20
are **staged**: the map is revealed, and a punishment and fatigue are set by script, only to show the cues.
`v2tour_08_pt_pt.png` shows the V2 tour still running. In pt-PT the new V3 words fall back to English ("overloaded").

## Compatibility

- **Encounter contract v1 unchanged.** `encounter.receipts` gain `h` (the hour of closing), which is optional.
- **Saves.** `sentinel.world.save` version 2. Version 1 loads through `WorldUpgrade.to_v3`, which is idempotent:
  - the explored mask is laid into 80×52;
  - missing settlements, forts and parties are added;
  - `locations` and `company.fatigue` are created;
  - new places start unknown (rumoured if listed in `start_rumoured`).

  A save newer than the build is refused, as before.
- **Determinism.** The migration draws no random numbers. Refugees and fatigue are deterministic. The determinism,
  reload and fixture tests pass. The region JSON is rebuilt the same way by `tools/build_region_v3.py`.

## Honest limits

- **Tribola** is a thicket track through a short ridge. On every measured trip, finding it changes little (≤ 9%).
  Its value is cover, and that Rome cannot use it. A longer ridge was tried, but the Souto–Erisana track crossed it
  cheaply, so the change was reverted. Make it a real shortcut only if the map is redrawn around it.
- **The action panel is provisional** (`SiteActions`, `ActionIcons`): Astra owns the look. "Enter" stays disabled
  until a profile has a `local_scene`.
- **Location visits use an abstract resolver** that takes everything. No local scene exists yet.
- **English only** for the new text. pt-PT falls back to English for those keys.
- **No playtest.** Whether a slower march feels tense rather than tedious, and whether players read the fatigue
  warning before men desert, are open questions.

## Coordination

- **Astra.** Only documentation (`WORLD-DATA-FORMAT-V3.md`): kinds, cues, actions, icons, strings. Not reviewed by
  Astra.
- **Freebuff.** The same document describes the region format and its generator. Not reviewed.
- **OpenCode, equipment and progression.** V3 adds item sources but no item kinds:
  - Fonte's smiths sell `falcata`, `lanca` and `caetra` at value × 1.5;
  - places give `falcata`, `caetra`, `lanca` and `funda` (`world_rules.places`);
  - survivors join as ordinary archetypes (`Company.make_warrior`).

  New items need only `items.<kind>` and `item.<kind>` strings. Not agreed with OpenCode.
- **Antigravity.** The hybrid engine is not integrated. Combat is untouched.
- **Claude Terminal.** Final integration. This branch is not merged.
