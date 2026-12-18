# O3: The scars of Oxthraca

## Design assessment

Visual audit following the Game Visual Debugging and Game Asset Production skill guidelines: compare the same districts and camera scale, inspect silhouettes at play size, distinguish visual changes from simulation changes, and validate the assets after integration. The game-dev capture adapter/CLI was unavailable in the build environment; `unique-review.jpg` is a static composition using actual scenario positions, texture files and approximate projection/colour grading, **not an engine screenshot**. Review the live Godot scene on Windows before final art sign-off.

| Criterion | Previous | Revised |
|---|---|---|
| Architectural repetition | 62 buildings, 13 assigned models; some appeared 8–10 times. Seven same-model pairs within 100 world px. | 62 buildings, 62 different models. Zero repeated-model pairs. |
| Silhouette | Reused circular walls, roof patterns and timber arrangements. | Different collapsed footprints, entrances, wall heights, exposed beams and roof remnants. |
| Fire damage | Little consistent distinction on surrounding soil. | 14 individually fire-damaged ruins, grouped in three historical fire clusters; irregular charcoal and ash mixed into ground texture. |
| Atmosphere | Sunny colour, colourful greenery and ambient golden particles. | O3-only overcast colour grade, muted foliage, no golden pollen. No active flames or smoke at burned sites. |
| Landmark identity | Unique altar, council, steam bath and workshop but both stores shared the same sprite. | Retained special buildings; both stores now distinct. |
| Navigation | Valid routes, collisions, three exits and 13 discoveries. | Exact same grid, props/positions, roads, trails, discoveries, spawn and exits. |

Art direction: weathered Iberian hillfort granite, subdued earth and grey-brown timber. Burned architecture depicts an old disaster rather than an ongoing attack. Deliberately retain some reclaimed vegetation for contrast and avoid excessive darkness that obscures the player. Wall repetitions and small debris props are intentional; building sprites are not repeated. The art aims for historical plausibility, not a reconstruction of a documented city.

## Source and build

Four original generated RGBA sheets are retained as `unique-dwellings.webp`, `unique-footings_a.webp`, `unique-footings_b.webp`, `unique-rafters.webp`. Each has twelve individual ruins in the same three-quarter top-down projection. Prompted for dry-stacked grey olive granite, weathered round/oval hillfort buildings, shattered roofs, burned timbers and transparent backgrounds. No existing game assets copied; preserve the original sheets for future editing. The extraction tool uses per-row silhouette gaps, cleans low-alpha edge pixels, and packs 48 unique image regions into one 704×528 runtime atlas with filter clipping. Fourteen retained existing unique assets complete the settlement.

From the Godot project directory, with Pillow and numpy available:

    python tools/build_oxthraca_unique_art.py
    python tools/build_oxthraca_o3.py

Import Godot resources, then run `tools/test_oxthraca_art_run.gd` and `tools/test_oxthraca_landmarks.gd` headlessly. Art tests assert 62 distinct instantiated models, 48 atlas regions, 14 burned structures and significantly darker terrain at burned yards. The prior authored layout, discovery IDs and campaign return contract are unchanged. Older scenario and battle grading retain their existing look.
