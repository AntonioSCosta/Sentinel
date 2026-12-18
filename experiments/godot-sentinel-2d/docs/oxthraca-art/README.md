# Oxthraca O3 — ruin art, second pass

This replaces the provisional standing huts and pale rectangular masonry from the first playable O3 integration. The 192 × 120 scenario, 61 authored structures, 450 wall segments, eight gates, navigation grid, discovery IDs, exits and campaign rewards remain unchanged.

## Production sources

Original ImageGen art created for Sentinel: Eagles' Road. The normalized source sheets are preserved here for regenerating the 22 runtime textures. Their alpha and matte characteristics were validated and the files cropped/downsampled to fit the existing pixel-art scale; they are not sourced from another game. The two prompts follow.

### Building and wall sheet
Create an ORIGINAL transparent-background spritesheet of 12 distinct environmental game sprites for Sentinel: Eagles' Road, an ancient Iron Age Lusitanian hillfort in northwestern Iberia, abandoned and weathered. These are production textures for a top-down 2D game: painted pixel art, high-angle orthographic three-quarter view with visible interiors, subdued warm olive-gray/brown dark weathered granite dry-stone masonry, uneven small angular stones, lichen and sparse moss, cracked earth, scattered dark broken timber, muted ochre straw; realistic proportions, not cartoon, not medieval castles, no Roman columns, no bright beige outlines, no clean geometric blocks. Uniform light direction upper left, strong but subtle occlusion, no long baked cast shadows. Layout a STRICT 4 COLUMN x 3 ROW grid of 12 equally spaced isolated sprites, centered in their cells, all fully within their cells with large fully transparent gutters, no text, no labels, no border, no ground rectangles. Row 1: (1) round Lusitanian dwelling with half collapsed conical thatched roof exposing stone interior, (2) roofless round stone hut with tall irregular remaining curved wall and doorway, (3) low collapsed roundhouse foundations with uneven piles of rubble and dirt interior, (4) ruined roundhouse with fallen broken charred timber roof rafters and partly crumbled stone wall. Row 2: (5) second variant of heavily damaged roundhouse with remnant of torn roof and doorway, (6) rectangular abandoned granary with broken dry-stone walls and wooden floor remnant, (7) abandoned ancient small forge with dark spent hearth and ruined stone walls, (8) collapsed round dry-stone defensive watchtower with heavily eroded tall broken walls, open roof. Row 3: (9) old low mossy irregular dry-stone wall horizontal strip seen from above with rough broken edges, (10) thicker crumbling horizontal stretch of weathered defensive wall with irregular dark rubble and broken top, (11) short ruined dry-stone gate pier with scattered rubble, (12) shallow stone-lined ancient cistern with broken irregular rim and overgrown empty interior. Every object isolated on genuine transparency. Match rich detailed pixel art with restrained earthy natural colors, small stones, hand-crafted texture; coherent collection. No UI, names, grids, snow, characters, weapons or watermarks.

### Ruin details sheet
Original matching asset sheet for the abandoned Iron Age Lusitanian hillfort of Oxthraca in the game Sentinel: Eagles' Road. 6 separate props, a STRICT 3-column 2-row layout with very generous gutters, each isolated on transparent background, no text, no labels. High-angle orthographic three-quarter view from above, suitable for top-down 2D game with visible ground and upper surfaces; detailed painterly pixel-art source, earthy aged muted olive-gray local irregular granite, lichen and ochre/brown rotten wood; NOT fantasy or medieval, no modern stuff. Top row left: circular open-air ancient communal hearth, ring of uneven mossy granite stones and dark cold charcoal with collapsed low surrounding curved wall and no fire; top middle: genuinely wrecked old Iron Age wooden ox-cart, broken axle, fallen damaged spoked wooden wheel, rotten tilted wooden planks, no horse; top right: scattered small irregular stones and piles of broken dry-stone wall debris, some small moss. Bottom left: weathered partially collapsed simple stone cairn, stacked rough granite, no modern objects; bottom middle: ancient shattered brown terracotta vessels and scattered fragments in a tiny grouping, no bright colors; bottom right: different very low and fragmentary ruined circular Lusitanian dry-stone house foundation, almost completely collapsed, with irregular earth interior and several wall breaks plus scrub growing in joints. Keep sprites fully inside their cell; no rectangular ground patches or long cast shadows. Consistent natural palette and material, subtle light from upper left. Production artwork, not concept scenery.

## Runtime

- Broken-thatched circular houses, roofless houses, low footings, destroyed rafters, granary, forge, watchtower, cistern, abandoned communal hearth, ruined cart, cairn, pottery, rubble and gate piers.
- Wall faces and caps are actual masonry texture samples projected along each authored wall segment. Uneven crests, variable width, scattered debris and loose stones break the clean stripe silhouette. All receive the same grade as nearby scenery, not the old ungraded bright blocks.
- Standalone preview opens in clear weather. Campaign visits retain their entry weather; O3 rain uses an earthier palette rather than the strong blue cast. Other battle map grades are unchanged.
- The ground art was rebuilt with soft worn granite paths, eroded terrace lines, trampled courtyards, grain and small stones. The underlying collision/discovery/exit data did not change.
- Shift while moving runs using Viriato's dedicated existing combat run clip (126 compared with 62 world pixels/s before terrain modifiers). Collision substeps prevent tunnelling; walking/running animation follows actual travel, not requested movement.

## Rebuild and QA

Python with Pillow and NumPy, from the Godot project root:

```sh
python tools/build_oxthraca_ruin_art.py
python tools/build_oxthraca_o3.py
```

The generated textures and scenario are versioned, so no Python is required for play. Import new assets in Godot.

```sh
godot --headless --path . --script tools/test_oxthraca_art_run.gd
godot --headless --path . --script tools/test_oxthraca_o3.gd
godot --headless --path . --script tools/test_oxthraca_exploration.gd
godot --headless --path . --script tools/test_oxthraca_campaign.gd
```

The enhanced art was inspected as transparent sprites and as an offline composition using the actual O3 placements and terrain (not a GPU-rendered game screenshot). Headless scene tests verify loading, actual instantiated ruin sprites/walls, movement, collision, run cycle and preserved campaign integration. In-game graphics/performance on Windows need playtest.

