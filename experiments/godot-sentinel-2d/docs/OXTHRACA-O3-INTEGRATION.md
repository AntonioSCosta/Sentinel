# Oxthraca — The Broken Saddle (O3)

## Playable integration
The authored visual design in `docs/visual-v07/data/o3_layout.json` replaces
the small ruins in both the campaign's Oxthraca visit and the standalone
exploration scene. The original `oxthraca-ruins.json` and preview are preserved.

* Grid: 192 × 120 tiles (23,040 cells), versus 64 × 40 (2,560) before.
  The playable extent is 3072 × 1920 world pixels. Larger dimensions apply
  only to exploration exports; combat still uses the original grid.
* The two fortified heights, ravine, causeway, five wall rings, eight gates,
  61 original structures, roads and tracks come from the O3 design. A rock-cut altar and six abandoned field parcels are added. Wall segments
  and steep banks have collision; no complete city bitmap is used as a prop.
* The color terrain texture is baked using the visual design's terrain
  painting approach; all structures and other props are separate map entities.
  The original concept atlas was unavailable; the first adaptation used
  provisional in-engine ruins. The second pass replaces them with 22 original
  O3-specific weathered ruin textures and projected masonry. A later landmark pass adds six dedicated architectural textures, a continuous 176px terrain apron and the expanded points of interest. See
  [art sources and production notes](oxthraca-art/README.md).
* One short approach road connects the southern route to the saddle.
  Interactions are placed on nearby reachable tiles rather than within
  solid structures.
* Start at the southern approach. Walk with the usual exploration movement
  controls; interact with thirteen discoveries and three existing exits. The original ten discovery IDs, indices, existing rewards and exit IDs are preserved; three new sites are lore only. No new loot or campaign time costs are introduced.

## Build
From the Godot project root (Python with NumPy and Pillow):
```sh
python tools/build_oxthraca_o3.py
```
This regenerates the scenario and ground texture from checked-in sources.
The generated files are included for normal players; Python is not needed
to play. Import new assets with Godot before starting the game.

## Regression checks
```sh
godot --headless --path . --script tools/test_oxthraca_landmarks.gd
godot --headless --path . --script tools/test_oxthraca_o3.gd
godot --headless --path . --script tools/test_oxthraca_exploration.gd
godot --headless --path . --script tools/test_oxthraca_campaign.gd
godot --headless --path . --script tools/test_oxthraca_scenario.gd
```
O3 checks walk the full route using the real movement controller, interact
with all thirteen discoveries, traverse to all three exits, verify camera movement
beyond the legacy bounds and check the returned visit contract. The legacy
scenario and the battle regression scripts remain available.
