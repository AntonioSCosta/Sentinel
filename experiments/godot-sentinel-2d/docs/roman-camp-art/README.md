# Roman Marching Camp — first playable assault
Original fictional marching camp inspired by the project owner's reference. The rectangular earthen bank and ditch, timber stockade, tower silhouettes, three guarded passages, ordered troop tent rows, command pavilion, stores, horse picket and hearth provide distinct tactical landmarks. This is a fixed 64×40 combat grid, not a historically exact reconstruction.

## Campaign
The active praetor camps after nightfall when hunting or returning away from the home fort, unless transporting cargo. At dawn its previous order resumes. A visible camp has a red pavilion icon; click the known Roman party to approach and initiate the assault. The frozen request selects the camp's own battlefield, preserving the campaign's warrior IDs and Roman group counts. Victory sends any surviving Romans home; the camp is dismantled. The older tactical provider does not support this map.

## Free-play
Run `Play-Roman-Camp.bat` or select **Roman Camp — Assault** within Hybrid Combat. Both command and direct-control modes work. The sample army is 16 vs 24; campaign rosters are not fixed. Hold the command courtyard with 3 steady warriors for 15 uncontested seconds (fewer for a smaller campaign force) and defeat the garrison. The timer only applies before the courtyard is secured. The gate and ditch are real navigation constraints. Gates are open passages, not destructible siege entities. Towers and horses are scenery, not new combat units. No invented cargo or reward is transferred.

## Rebuild
`python tools/build_roman_camp.py` (Pillow + NumPy) crops the two original generated sprite sheets, builds a shared alpha atlas, bakes the terrain, and builds the scenario grid from the same layout. The source sheets are stored here in WebP. Art assets are original; the user reference is used only for the camp concept. Godot's existing weather, foliage and characters are reused.

## Validation
`godot --headless --path . --script tools/test_roman_camp.gd` exercises the authored map, gate routing, sprite instances, tactical movement, contested capture, correct victory, night/day transition, persistence, real campaign contact, roster conservation and idempotent result. Other regression scripts were run separately. No interactive Windows playtest yet. The local visual preview used the authored sprites and ground, not a live Godot screenshot (display server unavailable).
