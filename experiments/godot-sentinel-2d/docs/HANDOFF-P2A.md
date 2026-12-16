# P2A handoff: R2-H Hostile Highlands in the Godot campaign

Branch `feature/sentinel-hostile-highlands-p2a`, from `art/sentinel-hostile-highlands-v07` @ `cc8395b` (which is
`715b01f` + the P1 gallery). Commit: see `git log -1` on this branch. Not merged anywhere.

## Done
- `tools/build_region_r2h.py` writes `data/campaign/region.json` at 280 x 256 km from committed inputs only
  (`tools/r2h/terrain_1km.npz`, `layout.json`, `v06_sites.json`). No temporary paths. `--check` exits 1 if a place
  is unreachable. All 40 place ids kept (fields other than `cell` copied from V0.6); every place reachable.
- Terrain from real elevation: `M`/`h` from relief and height, `f` from the painted woodland, `~` only for the two
  large rivers (drainage >= 12,000 km2, diagonal leaks closed), Roman roads `=` and tracks `:` from the P1 layout.
- Crossings: 5 open (`bridge_aquae` bridge, `ferry_barca`, `ford_ripae`, `ford_vau`, `ford_upper` as fords) plus
  1 hidden (`shallows_hidden` -> hidden path `shallows`). This is the "five vs six" of P1: six crossings, one hidden.
- Penhas Negras moved off the 1974 m summit to rough ground at 1100-1500 m. Conistorgis kept at the south edge;
  its `history.basis` now says it is a direction, not a location.
- Patrol routes (same five names) rebuilt around their home posts; 8 hidden paths re-placed with the same ids/kinds.
- `map_view.gd`: for a 280 x 256 region the ground is one painted texture (`assets/region/r2h_ground.jpg`, same
  layout as the cells) instead of the procedural chunks. Older regions still use the chunks.
- Verified: the campaign boots, HUD and log run, company at Penedo
  (`production/qa/evidence/hostile-highlands-p2a/01-campaign-start-normal-zoom.jpg`, Linux, lavapipe).

## Tests (Linux, headless)
- `test_open_world_v03` 57/57, `test_oxthraca_campaign` 23/23, `test_oxthraca_exploration` 68/68,
  `test_hybrid_combat` 46/46, `test_sentinel_2d`, `test_sentinel_v2` pass. `test_integration_2d` printed no failure
  (not counted). `test_landscape`, `test_scenario_import`, `test_oxthraca_scenario` not run.
- Root cause of the earlier `test_open_world_v03` failure: the 8 new places had no world_rules entries
  (`families`, `posture`); it was not an obsolete geography fixture. With the 8 left out, the suite passes unchanged.
- No save-migration work yet: a V0.7.1 save holds positions on the old 160 x 104 grid and its `intel.explored`
  string has the old length. Do not load old saves on this branch until migration exists.

## Not done / known issues
1. The 8 approved new places are in `tools/r2h/layout.json` and `NEW_SITES` but skipped: they need world_rules
   entries (`families`, posture, communities) or the sim errors on them (this is what broke `test_open_world_v03`).
2. Save migration v4 (`WorldUpgrade`): map old cells to the nearest new place/route; resize `intel.explored`.
3. Re-run the journey seed 49 test on the new map (not run).
4. Visual: fog is now warmer and lighter (`regional_light.gdshader`, evidence 02); settlement fields and icons still
   float; rivers in the texture are drawn from 0.25 km drainage and the `~` cells from 1 km — check alignment at
   crossings. The 125 m/px texture is soft at gameplay zoom (3.5x).
5. No Windows export or launcher, no performance measurement on this branch.
6. The ground texture is produced by the P1 scripts in `docs/visual-v07/tools/` (scratch paths): port
   `r2h_compose.py draw` (`finish(base, 'r2h_ground')`) into `tools/r2h/` to make it reproducible.

## Launch
Godot 4.7, project `experiments/godot-sentinel-2d`: `godot --path experiments/godot-sentinel-2d` (main scene).
Rebuild the region: `python3 experiments/godot-sentinel-2d/tools/build_region_r2h.py`.

## Next concrete step
Add world_rules data for the 8 new places, then write the save v4 migration with a test that loads a V0.7.1 save,
then run the full suite list in `docs/OPEN-WORLD-V071.md`.
