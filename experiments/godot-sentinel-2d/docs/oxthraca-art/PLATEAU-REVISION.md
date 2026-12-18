# Oxthraca: hillfort and flowing stream

This revision replaces the two mainly elliptical districts of the earlier O3 layout with a compact ruined fortified hill. The original visual-v07 concept remains as provenance. The gameplay layout is now authored in `tools/oxthraca_plateau_layout.py`.

* 62 individually textured buildings, including all of the earlier landmarks and 14 fire-damaged buildings. Buildings are grouped along irregular lanes on the same raised hill; none of the building art is repeated.
* One continuous, irregular masonry perimeter, with exactly two deliberate gaps. The western gap represents a collapsed breach. The southern fortified gate has one pair of piers whose outer edges join their respective wall ends. No detached gate pairs.
* The northern/eastern natural escarpment is impassable terrain, accented by original granite rock shelves under the surviving wall. Both real surface elevation and collision derive from the same authored ground shape. The two entrances do not rely on arbitrary invisible boundaries.
* The old narrow blue stroke is replaced by a sinuous gravel-bed stream with shallows, darker centre, distinct banks and subdued animated flowing highlights. The current is rendered beneath units, walls and vegetation, along exported cross-sections matching the baked channel. One shallow ford in the southern exterior allows exploration of the farmland across the stream; it does not create another entrance to the fortified city.
* All 12 isolated field boundary wall props have been removed. Six expanded abandoned parcels have curved, broken furrows, weathered exposed earth and encroaching weeds, in the same southwestern and southeastern areas.
* The map remains 192×120 tiles (3072×1920 world pixels) with the 176px terrain apron. The west and south routes are the only exits. The former north cleft remains a lore discovery, not an exit. Existing 13 discovery IDs and campaign find indices remain unchanged; old exploration scenario data is untouched. Earlier visit receipts are not rewritten.

## Verification

The map builder rejects a layout from which the inner hill remains reachable after closing the two permitted openings. The O3 walk test separately verifies either entry with the other sealed, seals both to test for unwanted access, verifies the gate joins its walls, checks the stream/ford/scarp collision and walks the real controller to all 13 discoveries and both exits. The campaign integration exercises the southern exit and preservation of finds. Battle maps do not get the O3 current or grading.

`plateau-review.jpg` is a static offline composition using game data and sprite textures; it is not a GPU framebuffer and does not display animated current. The game-dev capture CLI/adapter was unavailable. The live Windows Godot playtest remains the final visual check.

## Rebuilding original new art

The eight granite escarpment variants were generated as an original transparent game-art sheet. The editable source is `plateau-cliffs-source.webp`; the small runtime atlas uses eight 120×112 clipped regions. From the Godot project directory with Python, numpy and Pillow:

    python tools/build_oxthraca_cliffs.py
    python tools/build_oxthraca_unique_art.py
    python tools/build_oxthraca_o3.py

Import in Godot afterwards.
