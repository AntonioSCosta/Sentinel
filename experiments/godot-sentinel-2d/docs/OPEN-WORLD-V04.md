# Sentinel — Open World V0.4 Integration (Eagles' Road)

Branch `integration/sentinel-open-world-v04`, built from three branches that all start at V0.3 (`f98276f`):

| Source | Commit | What it brings |
|---|---|---|
| `feature/sentinel-world-expansion-v3` | `f1a5f00` | The 80×52 world, slower marching, location contract, rewards, atmosphere, save v2 with migration |
| `art/sentinel-regional-world-map` | `4188859` | Astra's regional relief (`regional_landscape.gd`, `regional_light.gdshader`, `assets/region/`) |
| `experiment/sentinel-2d-hybrid-combat-v2` | `070cb95` | Hybrid Combat V2 (`scripts/hybrid/`, `scenes/hybrid_combat.tscn`), with the shadow-disc fix |

The source branches are untouched. `main` is untouched, and Sentinel 3D is untouched. No Meshy credits were spent.

Launcher: `SENTINEL-OPEN-WORLD-V0.4.bat`. Copy it to the desktop. It plays the checkout in
`C:\Users\joseb\sentinel-2d-v04`. If that folder is missing, it offers to clone the branch there. The menu has five
entries: new campaign, continue, seed 147, tactical practice, and the standalone hybrid experiment.

## 1. Expanded campaign on the regional art

- The relief from the art branch now paints the whole 80×52 world. Nothing is stretched or tiled; every cell is
  drawn from the region's own terrain:
  - River chains are traced on the real water cells (8-neighbourhood, never off the map) and drawn as ribbons.
  - Pools sit at junctions and river ends.
  - Bridges are grouped and turned to their road.
  - Each kind of site has its own landmark: village, castro, fort, depot, refuge, cave, ruin, sacred, abandoned.
    Ruins and abandoned places are tinted, and sacred sites get a ring of stones.
  - The forest belt is placed relative to the map size.
- Unknown sites are not painted. Rumoured sites show a "?" and a faded name. The relief cache repaints when a site
  becomes known, when the region changes, or when damage changes.
- Everything from V3 is kept: hidden routes, rumours, traces, cues, searched places, settlement actions beside the
  site, company management, rewards, Roman reactions, refugees, and the save v1→v2 migration.
- The atlas keys from the art branch (M atlas veil, N light study, V names) are still there. Their line moved into the
  keys panel.

## 2. Contextual interface (P2)

- The map fills the window under one thin top bar. A world smaller than the window, when zoomed far out, is centred.
- The company is one line, right of the top bar: stance, fit men, food (days), fatigue, overload, silver, fame and
  Rome. Food turns amber at 5 days or fewer and red at 2 or fewer. Fatigue turns amber from 30 and red from 70.
- The place panel shows only while a place is selected or the company stands at one. It holds the place's identity,
  needs, posture, trade and "What we have heard". The action panel beside the site is unchanged.
- Field orders (Rest, Lie in ambush, Halt, The company) sit as one row bottom right. "?" or F1 opens the keys.
- The chronicle shows 3 lines, bottom left. The permanent help paragraph and atlas line are gone.

## 3. Hybrid combat in real encounters (P3) — experimental, opt-in per fight

The encounter card keeps **Fight** (the default tactical engine, BattleSim2D) and adds
**Fight — hybrid (experimental)**. Nothing changes unless the player presses the second button. The default
engine, its adapters and its tests are unchanged.

`scripts/bridge/hybrid_campaign_adapter.gd` is the border, in the same pattern as the default engine's adapters:

- **In:** the canonical `sentinel.encounter.request` v1, checked by `BattleRequestAdapter.validate`. The hybrid sim
  receives `HybridSim.campaign_setup` and spawns one fighter per campaign warrior, with the warrior's id, health and
  kit. The Romans are the request's own legionaries and velites, in squads of up to 5 on the four O Vau posts, with
  one centurion when there are legionaries. The seed is the campaign's.
- **Out:** the canonical `sentinel.encounter.result` v1, applied once by `Encounters.apply` with a receipt. The
  provider is `hybrid_combat_v2` and the result carries `experimental: true`.

| Hybrid end | Campaign outcome |
|---|---|
| VICTORY | `vitoria` |
| Everyone dead | `derrota` |
| Some men withdrew at the cairn | `retirada` |
| Convoy assault where the cart was not taken | `escapou` |

Translations made only in that adapter:

- **Groups:** groups beyond the third are folded into squads 1–3, because the hybrid HUD has keys 1–3.
- **Hero:** Viriato (the chief) when he is fit; otherwise the most experienced warrior.
- **Kit:** weapon power multiplies the damage dealt by (1+p); shield power multiplies the damage taken by (1−p);
  armour power multiplies max hp by (1+p). This is a provisional mapping that needs a balance pass.

Changes inside the hybrid sim:

- It is purely additive. The free skirmish, the 13-vs-20 roster and its 26 checks are unchanged.
- In a campaign battle, the hero may always break away at the cairn.
- A captured cart wins once the Romans still standing are at most 20% of their force (at least 1). That is 4 of 20,
  as before. The old fixed "4" made a patrol of 8 trivial.
- In a campaign battle there is no replay, because a result is final. "Return to the map" closes the battle.

**Limits, stated plainly:**

- The only hybrid ground is O Vau, whatever the encounter type. Village defence and convoy assault are not
  recreated, and the cart is always there.
- Hybrid battles give no Roman kit as loot (`loot: []`). Cargo, XP, wounds and deaths are applied.
- Against small patrols the ambush plus morale cascade can end a fight very quickly: about 6 s of sim time in the
  scripted e2e run. This needs a player's opinion before any tuning.

**Recommendation:** keep the default engine as the default. The hybrid engine needs more ground before it can stand
for every encounter type: a second map, village and convoy layouts, and loot. That is a substantial architecture
change, so it is documented here and left for after player feedback.

## 4. Visual regression (P4)

No permanent circles, discs or halos remain under figures:

- **Regional map:**
  - the company's halo and the actors' shadow sprite are gone;
  - the selected-site ring is gone (the gold name tag marks it);
  - the searched ring is now a small tick beside the place;
  - Romans on our trail no longer get a ring; their count blinks red instead.
- **Default tactical engine** (`battle_renderer_2d.gd`): the same `shadow.png` disc fixed in 070cb95 for the hybrid
  was still under every soldier, cart and ox. Also removed there:
  - shadow sprites are hidden;
  - the circular ground scars are gone;
  - selection and hover use a thin bar at the feet;
  - the centurion is marked with a small triangle over his head;
  - the ellipse over a hidden group is gone.
- **Kept:** the natural environmental shadows (trees, cliffs, huts) and the temporary order confirmations.
- The hybrid renderer was already clean and was not changed.

## 5. Pacing (P5): investigated, not rebalanced

`docs/pacing_v04.txt` gives 8 seeds × 30 days × 4 policies. The numbers match V3, because no simulation rule changed.
Mass desertion appears in a few seeds of the roamer and explorer policies (max 31 and 19). As in V3, those seeds have
long hunger: the hungry-days maximum is 10 and 9. Communication was added, not rules:

- "Two days of food left." when the stores fall under three days' need;
- "{n} men talk of going home." one day before a desertion;
- the colour coding of food and fatigue in the status line.

## 6. Validation

| Check | Result |
|---|---|
| `tests/campaign/run_tests.gd` | 68 passed, 0 failed (63 from V3 and 5 new for the hybrid provider) |
| Mutation check | Spawning the fixed 13-vs-20 roster instead of the campaign one makes 3 of the 5 hybrid-provider tests fail |
| `tools/e2e_flow.gd`, default engine, attack and withdraw | 0 failed. The receipt names `antigravity.battle_sim_2d`. Save → play → load comes back exactly |
| `tools/e2e_hybrid.gd`, attack | 0 failed: VICTORY → `vitoria`, receipt `hybrid_combat_v2`, back on the map |
| `tools/e2e_hybrid.gd`, withdraw | 0 failed: withdrawal at the cairn → `retirada` |
| Total defeat (hybrid) | Covered by `test_hybrid_defeat_kills_the_dead`: everyone dead, `derrota`, applied |
| `tools/test_hybrid_combat.gd` | 26 passed (the experiment itself) |
| `test_integration_2d`, `test_open_world_v03`, `test_sentinel_v2` | All pass |
| `test_sentinel_2d` | All pass except the known "Group moves, reorganizes…" failure, which was already there in V0.3 |
| Launcher command lines | The five commands it starts (new, `--continue`, `--seed=147`, practice scene, hybrid scene) run without script errors under Godot 4.7 on Linux. The `.bat` itself was not run: no Windows/cmd here |
| English default | `strings.json` default is `en`. New text is English first, with `pt-PT` kept beside it. The L key still switches |
| Save migration and recovery | Unchanged V3 tests pass: an older save migrates into the wider world and plays on; corrupt saves are rejected; a pending encounter survives a reload and applies once; the e2e save → play → load comes back exactly |

Performance is in `production/qa/evidence/open-world-v04/perf_v04.txt`. It was measured with software rendering
(xvfb + lavapipe), so it shows the CPU side only:

- Scene plus relief cache: about 270 ms on the first two frames. The same repaint runs when a site becomes known.
- Zoomed out (0.45): 14.6 ms mean, 17.8 ms p95.
- Zoomed in (1.0): 20.5 ms mean, 25.8 ms p95.
- Simulation: 0.37 ms per tick. Save round trip: 8 ms (25 KB).

Read the GPU numbers on the target PC.

The evidence is in `production/qa/evidence/open-world-v04/` (JPEG, 1600×900):

- the V3 tour (13–20) on the new interface;
- V2 screens, pt-PT included;
- the default engine with no discs;
- the hybrid engine with the company's own numbers.

Automated tests prove the wiring, not the fun.

## 7. Historical register

The record and its uncertainties are unchanged: see `docs/HISTORICAL-SOURCES-V3.md`. The hybrid ground (O Vau) is an
invented place, as before. Nothing new is claimed as attested.
