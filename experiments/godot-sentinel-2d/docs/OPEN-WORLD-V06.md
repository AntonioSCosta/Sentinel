# Sentinel — Campaign V0.6 Foundation (Eagles' Road)

Branch `integration/sentinel-open-world-v06`, built on V0.4 (`integration/sentinel-open-world-v04`, `c019c7b`).
`main` is untouched, Sentinel 3D is untouched, and no Meshy credits were spent. The game is English only; there is no
language selector (the L key and `--lang` are gone). The `pt-PT` catalogue stays in the data for post-launch work.

Launcher: `SENTINEL-OPEN-WORLD-V0.6.bat`. Copy it to the desktop. It plays the checkout in
`C:\Users\joseb\sentinel-2d-v06` and offers to clone the branch there when it is missing. Menu: new campaign, continue,
seed 147, tactical practice, hybrid combat experiment, Oxthraca preview, mountain pass playtest map.

## Merged in

| Source | Commit | What it brings |
|---|---|---|
| `art/sentinel-visual-quality-v05` (Astra) | `c48fd07` | Visual V0.5: ground painting, Oxthraca and upland cutouts, campaign cues, night lighting |
| `feature/sentinel-oxthraca-scenario` (Freebuff) | `365e3c7` | The Oxthraca ruins scenario, its preview scene and checks |

Conflict in `scripts/world/map_renderer.gd`: Astra's ground painting kept in all four hunks, Oxthraca's ruin props kept.
Antigravity's `experiment/sentinel-hybrid-multiscenario` was read, **not merged** (see `BATTLEFIELD-CONTRACT-V06.md`).

## P1 — A larger world (160×104 km)

- `tools/build_region_v6.py` writes `data/campaign/region.json`. The V3 world is the north-west quarter, cell for cell
  (tested against a fixture). Three new quarters are authored, not stretched: the great river runs on east, an upland
  river comes down from the north, a southern tributary and a south-western stream, fords and a bridge placed on the
  river cells, Roman roads south and along the south bank, 21 tracks, three new hidden paths.
- 18 new places (40 in all), every one reachable from the start (tested). New settlements have chiefs, needs and
  recruits; a new Roman fort (`castra_ripae`) with its patrol and convoy.
- Every site carries `history.category`: **attested**, **disputed**, **legendary** or **fictional**, plus a `basis`
  line. The panel always shows the category; uncertainty is never shown as fact. Oxthraca stays *disputed* and a
  speculative reconstruction. Sources and choices: `docs/HISTORICAL-SOURCES-V6.md`.
- Saves: version 3. A V0.4 save (80×52 world) migrates; its explored cells keep their place (`WorldUpgrade`). Saves now
  carry an exact binary copy of the state, because Godot's JSON reader returned about one double in eight one ulp off
  and a reloaded campaign drifted from the original. A hand-edited JSON still wins over the copy.
- Further growth: the builder takes a larger grid and new quarters the same way; the relief renders in chunks.

## P2 — Slower, more natural march

- World hours per real second, `speeds_hours_per_second`: pause 0, slow 0.29, normal 0.87, fast 2.3 (58% of V0.4's
  0.5 / 1.5 / 4.0) and a new **travel** speed, 6.0, on key 4. The simulation per world hour is unchanged, so food,
  fatigue and desertion per day do not change with the on-screen pace (tested: batches of 1, 8 and 64 ticks give the
  same state digest).
- The company sprite eases between ticks over the real time a tick takes at the current speed.
- March speed already depended on terrain, roads, band size, fatigue and food weight; V0.6 adds night (×0.85). A hunger
  slowdown was tried and switched off (`hungry_slow` 1.0): measured, it kept starving bands further from food.
- Camera: follows the company and looks 2.5 km ahead along its path; wheel or +/- zoom at the cursor; arrows pan,
  C follows again; zooming out stops where the whole world fits.

Pacing, 8 seeds × 30 days (`production/qa/evidence/open-world-v06/pacing-*.txt`), the 160×104 world before P2 against
what ships: careful deserted 0.4 → 1.0, hungry days 1.5 → 1.2; roamer deserted 3.9 → 1.1, dead 15 → 9.1; explorer
deserted 0.2 → 0.5. These are within the noise of eight seeds. Starvation and desertion did not rise overall.

## P3 — Contextual place panel

The permanent side panel is gone. Selecting a place opens its panel beside it on the map (`SiteActions`):

- name, kind and history category; actions as icon buttons (recruit, trade, smith, treat, ask, help, rest, enter,
  search, scout, free, leave: only those the place offers); identity, chief, needs, recruits; posture and situation;
  families and food; volunteers; a raid in progress; known garrison and weak point of a fort; what we have heard here
  or about this place; sell and give food when the company is there; "?" for the story, era and source basis.
- Before arrival the actions show as a preview, disabled, with the reason on hover ("Far away: march there to act").
- It follows the place through zoom and pan, flips left at the right edge, stays inside the window, and hides when the
  place is panned well out of view.
- It closes when another place is selected, and when the company, having stood at the place, marches somewhere else.
  This selection state lives in the view; the simulation never sees it.
- Field orders stay at the bottom right; the chronicle at the bottom left.

## P4 — Historical and legendary places

See P1 and `docs/HISTORICAL-SOURCES-V6.md`. Oxthraca: Freebuff's scene is registered as `oxthraca_local_scene`,
**pending**. The labelled `AbstractLocationResolver` still plays the visit. Its ten finds match the scenario's ten
discoveries index for index; finds 0 and 1 keep the V3 rewards, the other eight are `lore`.

## P5 — Integration

- Astra V0.5 and the Oxthraca scenario merged (above).
- Encounter requests carry an optional `battlefield {id, scenario, wanted}` chosen from `world_rules.battlefields`.
  Only O Vau is playable, so every fight is still on O Vau; a mountain ambush or a fight at Oxthraca names the map it
  wants. The contract for Antigravity's multi-scenario combat, and what must happen before a map becomes playable:
  `docs/BATTLEFIELD-CONTRACT-V06.md`. No combat balance was integrated.
- The real roster goes into every battle; results are applied once under a receipt (tested again with the new field).

## P6 — Performance

The relief is drawn in chunks of 40×26 cells, each into its own viewport rendered once; sites and farmland are a
separate light layer. A discovery repaints only the sites layer.

Measured with Mesa llvmpipe (software rendering, xvfb), 1600×900 (`perf-regional-*.txt`, `perf_*.txt`):

| | V0.6 before chunks | V0.6 shipped |
|---|---|---|
| first frames (scene + relief) | 1124 ms | 1062–1636 ms, once per session |
| frame, zoom 0.45 / 1.0 | ~22–25 ms | 24.1 / 21.7 ms mean, p95 27.1 / 24.5 ms |
| worst frame after a discovery | 785 ms | 44 ms |
| campaign tick | | 0.66 ms mean, 1.5 ms worst |
| save | | 122 KB, 35 ms round trip |

These are software-rendering numbers. **No GTX 1060 or Windows measurement was possible from this environment.**

## Checks run

Campaign suite 84/84 · integration 23/23 · open world V0.3 transitions 57/57 · V2 validation 17/17 · hybrid 26/26 ·
Oxthraca 22/22 · scenario import 28/28 · toolkit 22/22 and Oxthraca spec valid · landscape ·
`test_sentinel_2d` 30/31 (the reorganise-on-arrival check failed before V0.6 too) · E2E flow (fight and withdraw) and
E2E hybrid, rendered: 0 failures · shot tours v2 and v3.

Evidence: `production/qa/evidence/open-world-v06/` (`p1-*`, `p2-*`, `p3-*`, `*-STAGED` are staged states).

## Limits

- Not tested on Windows or on a GTX 1060; performance is measured in software rendering only. The launcher is untested.
- First frame costs more than before (the chunks are painted up front); later discoveries are much cheaper.
- The new quarters' forests and hills are authored as blocks by the builder and read as rectangles when zoomed out.
- Every battle is still O Vau. Mountain pass and Oxthraca battlefields are registered but pending; hybrid combat stays an
  experiment chosen on the encounter card.
- Oxthraca is prepared but not playable as a local scene; the abstract resolver plays the visit.
- Rumours not tied to the selected place appear only in the chronicle as they arrive.
- The hunger slowdown is off; the 30-day pacing differences are within the noise of eight seeds.
- Appian, *Iberica* 64 and 69 (cited for some V3 places) were not re-verified for V0.6.
- Automatic tests check rules, contracts and determinism. They do not show that the campaign is fun; that needs playtests.
