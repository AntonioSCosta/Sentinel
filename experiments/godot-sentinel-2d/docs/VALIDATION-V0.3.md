# Validation V0.3 — what was run, what it shows, what is left

Machine: Windows 10, GTX 1060, Godot 4.7.2. Everything below was run on the final tree.

## Suites
| Suite | Result |
|---|---|
| World (`tests/campaign/run_tests.gd`) | 24 / 24 |
| Bridge and transitions (`tools/test_open_world_v03.gd`) | 57 / 57 |
| Tactical V2 (`tools/test_sentinel_v2.gd`) | 17 / 17 |
| Integration art+sim (`tools/test_integration_2d.gd`) | 23 / 23 |
| Prototype (`tools/test_sentinel_2d.gd`) | **30 / 31** (see below) |
| Windowed end-to-end (`tools/e2e_flow.gd`, real `GameRoot`) | 0 failed (one run, patrol, victory) |

Transitions covered headless on the real simulations: victory (patrol), defeat (3 warriors vs 24 men), retreat, convoy assault
(player who raids the carts, cargo share 0.5), village defence; each with World → Battle → Result → World → Save → Load → keep playing.
Also: refused requests, identity, Roman conservation, double delivery refused, stale/foreign result refused, interrupted
encounter recovery, atomic save with `.bak` fallback.

The scripted "players" are fixed scripts. They show the plumbing and the conservation rules hold. They do **not** show the battles
are fun, balanced or readable; nobody has played this build through yet.

## Performance (windowed, vsync off, GTX 1060; `docs/perf_v03.txt`)
| People | 24 px | 32 px |
|---|---|---|
| 25 | 5.5 ms (182 fps) | 5.9 ms (171 fps) |
| 75 | 13.5 ms (74 fps), p95 23 | 10.5 ms (95 fps), p95 18 |
| 150 | 56 ms (18 fps) | 53 ms (19 fps) |

150 people is not smooth (p95 ≈ 120 ms). A campaign battle fields the company (up to ~25) plus a Roman party of 6–24, so it
lives at the 25–75 rows; 150 is only a stress figure. Not optimised in this phase.

## Remaining incompatibilities and limits
1. `test_sentinel_2d`: "Group moves, reorganizes on arrival, and settles to Hold" fails. It fails identically on the V2 commit
   `22c5597` (the group keeps re-entering reorganise instead of settling), so it comes from V2, not from this integration. Not fixed.
2. **Outpost raid** is not in the campaign: the world has no such encounter, prisoners or fort consequences. Practice scene only.
3. Equipment, rank and traits do not change a warrior's stats in battle. Scout (`batedor`) is fielded as a spearman.
4. The battlefield is always the Eagles' Road; `site.patch` and `max_minutes` are ignored. Roman initiative does not move the start positions.
5. Helmets have no world item and are dropped from spoils.
6. A battle is not saved mid-fight; closing the game during one means fighting that encounter again.
7. The regional map keeps the provisional placeholder art (labelled on screen); Astra's art covers the battle only.
8. `node tools/export-world-rules.mjs --check` reports "stale": line endings only (regenerating changes nothing in git).
9. Units can walk through tree sprites (inherited from V0.2). Leak warnings (ObjectDB) at headless exit are from the test scripts.
10. Right after a battle, another patrol may be in contact at once (the world keeps running); that is the world's rule, not a bug of the bridge.
