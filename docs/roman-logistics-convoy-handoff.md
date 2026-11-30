# Roman logistics convoy — dimensions and attachment transforms

Handoff for gameplay integration (Codex). The art pack lives in `assets/roman-logistics/` and is **not** wired into the
game yet; `roman-logistics.html` is an isolated preview. Everything below is published by
`node tools/logistics-assets.mjs --check` from the committed GLBs, so the numbers cannot drift from the files.

## Space

glTF convention throughout: **+Y up, +Z forward**, metres. The cart's pivot is the ground point between its wheels
(`y = 0`), so a convoy is placed by its cart pivots and the rest is derived from the transforms below.

## Assembled sizes

| What | LOD0 | LOD1 |
| --- | --- | --- |
| One hitched unit: cart (drawbar included) + yoke + both oxen | 1.870 × 1.497 × 4.961 m | 1.870 × 1.508 × 4.585 m |
| Three-cart line, cart pivots 9.0 m apart | 1.870 × 1.497 × 22.961 m | 1.870 × 1.508 × 22.585 m |
| Triangles, three teams | 17 760 | 9 162 |

`convoy.unit[LOD].bounds` in the manifest gives the same box as `min`/`max`; the width is the yoke (1.870 m), the
length runs from the rear of the cart bed (`z = −1.386`) to the ox muzzles (`z = 3.575`).

## Attachment transforms (`manifest.hitch`)

| Key | Value | Meaning |
| --- | --- | --- |
| `cart.drawbarTip` | `[0, 0.897, 2.975]` | tip of the drawbar, the coupling point |
| `yoke.position` / `yoke.rotation` | `[0, 0.897, 2.975]` / `[0, 0, 0]` | yoke pivot (its coupling ring) sits on the drawbar tip |
| `ox.left` / `ox.right` | `[-0.52, 0, 2.325]` / `[0.52, 0, 2.325]` | ground pivot of each ox, `facing: "+Z"` |
| `cart.wheelRadius` / `cart.wheelAxle` | `0.462` / `"X"` | wheel spin = distance travelled ÷ 0.462 rad, about the local X axis |

The oxen stand 0.65 m behind the yoke with their necks under the beam; the yoke bows are wide enough (±0.215 m) to clear
the necks. The ox walk cycle is in place, so moving the unit forward is the caller's job.

## Convoy layout (`manifest.convoy`)

| Key | Value | Meaning |
| --- | --- | --- |
| `carts` / `oxenPerCart` | `3` / `2` | six animals, one yoke per cart |
| `spacing` | `9.0` | metres between cart ground pivots along the heading |
| `escort` | `{count 8, files 2, ranks 4, gapBehindCart 3.2, fileGap 1.15, rankGap 1.15, firstRankBack 1.2}` | escort placing behind the last cart |
| `triangles[LOD]` | `17760` / `9162` | three teams, both animals each |

The preview follows a road centre-line by arc length and yaws each unit to its tangent:
`yaw = atan2(dx, dz)`. On flat ground no other transform is needed.

## Load states (no duplicated models)

Cargo is child nodes of the cart, one set per LOD: `cargo_sack_1..3`, `cargo_amphora_1..3`, `cargo_crate`, `cargo_rope`.
Hiding nodes is the whole mechanism:

| State | Hidden nodes |
| --- | --- |
| loaded | none |
| partial | `cargo_sack_2`, `cargo_amphora_2`, `cargo_rope` |
| empty | all `cargo_*` |
| abandoned | all `cargo_*`, the yoke and both oxen; the cart tilts 0.30 rad nose-down (drawbar on the ground) and the convoy halts |

Wheels are `wheel_L_L0` / `wheel_R_L0` (and `_L1`) under the cart, pivoting at the hub.

## Animation

`ox.glb` has one skin (20 joints) shared by both LOD branches and two actions, `Idle` and `Walk` (in place). The
legionary escort in the preview uses the game's own character rig (`src/rig.js` plus `assets/chars/*`), so it is not
part of this pack.

## Verification

- `node tools/logistics-assets.mjs --check` — budgets, pivots, single material, texture sizes, no glTF extensions,
  ox skeleton and clips, and the convoy block recomputed from the GLBs.
- `production/qa/evidence/logistics/convoy/` — the assembled scene at three tactical distances, LOD1 and the four load
  states, rendered in the isolated preview page.
- `production/qa/evidence/logistics/godot/report.json` — Godot 4.7.2 import report: eight `PackedScene` imports, cart
  node hierarchy, ox `Skeleton3D` + `Idle`/`Walk`, one `M_logistica_atlas` material per piece with its colour and normal
  atlas.

Not covered: collision or navigation volumes, terrain-following beyond the cart ground pivot, and frame cost with many
convoys on screen.
