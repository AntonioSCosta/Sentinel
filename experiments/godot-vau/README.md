# Godot study: O Vau (standalone, not production)

Godot 4.7.2 project that replays an export of the Three.js «O Vau» battle. See `docs/godot/vau-study.md` for the study, the
measurements and the recommendation. `data/` and `build/` are generated (git-ignored); regenerate with the commands in §7 of the study.
Variants: `variant=faithful` (same look as the current game) and `variant=presentation` (native Godot rendering). Interactive controls:
wheel = zoom to cursor, left-drag = grab ground, middle-drag = rotate/tilt, WASD = pan, Space = pause the replay, Home = overview, H = toggle HUD.
Assets: CC0 (Quaternius characters/animations, Poly Haven textures); see `assets/CREDITS.md` and `art/LICENSES.md` at the repository root.
