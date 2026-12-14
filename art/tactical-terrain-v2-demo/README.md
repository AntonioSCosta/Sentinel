# Sentinel tactical terrain demo (Godot 4)

A small read-only viewer for the experimental tactical layouts. It shows the exported height grid, the scenario objects
and the authored routes. The meshes are flat placeholders: this demo proves the scenario data is usable outside the
browser, not that the art is final.

## Run

1. Export the layouts from the repository root:

   ```sh
   node tools/sentinel-map-tool.mjs export --cell 4
   ```

   This writes `data/<scenario>.json` next to this README.

2. Open this folder in Godot 4.3 or newer and press Play. Keys `1`–`4` switch layouts.

No Godot import step is needed beyond opening the project: the scene builds its meshes at run time.

## What it reads

`data/*.json` is the format from `docs/tactical/toolkit/scenario-format.md` (`sentinel.terrain-export/1`): a coarse
height grid in centimetres, ground kinds, a neutral palette, object footprints, routes and campaign metadata. The
simulation keeps its own finer grid; this export is for tools and art review only.

## Not in scope

- No combat, campaign or navigation logic.
- No final terrain art. The Astra environment pass replaces the palette and the blockout.
- No lights, materials or post-processing beyond a neutral sun and fog for readability.
